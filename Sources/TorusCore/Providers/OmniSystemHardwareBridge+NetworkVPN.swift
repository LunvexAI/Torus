import Foundation
#if canImport(Darwin)
import Darwin
#endif
#if canImport(SystemConfiguration)
import SystemConfiguration
#endif

// MARK: - VPN、系统全局代理与路由/DNS 配置读取 (SystemConfiguration)
extension OmniSystemHardwareBridge {
    /// 通过 Darwin proc_listallpids / proc_name 枚举活跃进程名（纯系统调用、无子进程派生）
    private static func snapshotRunningProcessNames() -> [String] {
        #if canImport(Darwin) && os(macOS)
        let byteCapacity = proc_listallpids(nil, 0)
        guard byteCapacity > 0 else { return [] }
        let pidCapacity = Int(byteCapacity) / MemoryLayout<pid_t>.size + 16
        var pids = [pid_t](repeating: 0, count: pidCapacity)
        let bytesFilled = pids.withUnsafeMutableBytes { buf in
            proc_listallpids(buf.baseAddress, Int32(buf.count))
        }
        guard bytesFilled > 0 else { return [] }
        let count = Int(bytesFilled) / MemoryLayout<pid_t>.size
        var names: [String] = []
        names.reserveCapacity(min(count, 256))
        var nameBuf = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        for idx in 0..<min(count, pids.count) {
            let pid = pids[idx]
            guard pid > 0 else { continue }
            let len = proc_name(pid, &nameBuf, UInt32(nameBuf.count))
            if len > 0 {
                let procName = nameBuf.withUnsafeBufferPointer { ptr -> String in
                    guard let base = ptr.baseAddress else { return "" }
                    return String(cString: base)
                }
                if !procName.isEmpty {
                    names.append(procName)
                }
            }
        }
        return names
        #else
        return []
        #endif
    }

    public static func readVPNAndProxyStatus(tunnelInterfaces: [String]) -> OmniVPNProxyDetails {
        #if canImport(SystemConfiguration) && os(macOS)
        var serviceName: String?
        var serviceConnected = false
        var serviceIDString: String?
        var fallbackServiceName: String?
        var fallbackServiceID: String?

        if let prefs = SCPreferencesCreate(nil, "Torus.VPN" as CFString, nil),
           let services = SCNetworkServiceCopyAll(prefs) as? [SCNetworkService] {
            let vpnTypes: Set<String> = [
                kSCNetworkInterfaceTypePPP as String,
                kSCNetworkInterfaceTypeIPSec as String,
                kSCNetworkInterfaceTypeL2TP as String
            ]
            for svc in services where SCNetworkServiceGetEnabled(svc) {
                guard let iface = SCNetworkServiceGetInterface(svc),
                      let type = SCNetworkInterfaceGetInterfaceType(iface) as String?,
                      vpnTypes.contains(type),
                      let serviceID = SCNetworkServiceGetServiceID(svc),
                      let conn = SCNetworkConnectionCreateWithServiceID(nil, serviceID, nil, nil) else {
                    continue
                }
                let svcName = SCNetworkServiceGetName(svc) as String?
                let sid = serviceID as String
                if SCNetworkConnectionGetStatus(conn) == .connected {
                    serviceConnected = true
                    serviceName = svcName
                    serviceIDString = sid
                    break
                } else if fallbackServiceID == nil {
                    fallbackServiceID = sid
                    fallbackServiceName = svcName
                }
            }
        }
        if serviceIDString == nil {
            serviceIDString = fallbackServiceID
            if serviceName == nil {
                serviceName = fallbackServiceName
            }
        }

        var proxyKind: String?
        var proxyHost: String?
        var proxyPort: Int?

        if let store = SCDynamicStoreCreate(nil, "Torus.Proxy" as CFString, nil, nil),
           let dict = SCDynamicStoreCopyValue(store, "State:/Network/Global/Proxies" as CFString) as? [String: Any] {
            if (dict["SOCKSEnable"] as? NSNumber)?.intValue == 1 {
                proxyKind = "SOCKS5"
                proxyHost = dict["SOCKSProxy"] as? String
                proxyPort = (dict["SOCKSPort"] as? NSNumber)?.intValue
            } else if (dict["HTTPSEnable"] as? NSNumber)?.intValue == 1 {
                proxyKind = "HTTPS"
                proxyHost = dict["HTTPSProxy"] as? String
                proxyPort = (dict["HTTPSPort"] as? NSNumber)?.intValue
            } else if (dict["HTTPEnable"] as? NSNumber)?.intValue == 1 {
                proxyKind = "HTTP"
                proxyHost = dict["HTTPProxy"] as? String
                proxyPort = (dict["HTTPPort"] as? NSNumber)?.intValue
            } else if (dict["ProxyAutoConfigEnable"] as? NSNumber)?.intValue == 1 {
                proxyKind = "PAC"
                proxyHost = dict["ProxyAutoConfigURLString"] as? String
            }
        }

        let isActive = serviceConnected || !tunnelInterfaces.isEmpty || (proxyKind != nil)
        let detectedClient = (!tunnelInterfaces.isEmpty || proxyKind != nil)
            ? OmniTUNClientIdentifier.identify(runningProcessNames: snapshotRunningProcessNames())
            : nil
        return OmniVPNProxyDetails(
            isConnected: isActive,
            serviceName: serviceName,
            tunnelInterfaces: tunnelInterfaces,
            proxyKind: proxyKind,
            proxyHost: proxyHost,
            proxyPort: proxyPort,
            tunClientName: detectedClient,
            systemVPNServiceID: serviceIDString,
            systemVPNConnected: serviceConnected
        )
        #else
        return OmniVPNProxyDetails(isConnected: !tunnelInterfaces.isEmpty, tunnelInterfaces: tunnelInterfaces)
        #endif
    }

    /// 启停原生 macOS 系统配置 VPN（PPP / IPSec / L2TP）；第三方 TUN 客户端受系统沙盒边界限制不直接启停。
    @discardableResult
    public static func setSystemVPNConnected(_ connect: Bool, serviceID: String) -> Bool {
        #if canImport(SystemConfiguration) && os(macOS)
        guard !serviceID.isEmpty,
              let conn = SCNetworkConnectionCreateWithServiceID(nil, serviceID as CFString, nil, nil) else {
            return false
        }
        if connect {
            return SCNetworkConnectionStart(conn, nil, true)
        } else {
            return SCNetworkConnectionStop(conn, true)
        }
        #else
        return false
        #endif
    }

    public static func readSystemNetworkConfig(
        interfaceName: String
    ) -> (ipv4: [String], ipv6: [String], router: String?, dns: [String]) {
        #if canImport(SystemConfiguration) && os(macOS)
        guard let store = SCDynamicStoreCreate(nil, "Torus.NetConfig" as CFString, nil, nil) else {
            return ([], [], nil, [])
        }
        var ipv4: [String] = []
        var ipv6: [String] = []
        var router: String?
        var dns: [String] = []

        if let ifIPv4 = SCDynamicStoreCopyValue(store, "State:/Network/Interface/\(interfaceName)/IPv4" as CFString) as? [String: Any],
           let addrs = ifIPv4["Addresses"] as? [String],
           !addrs.isEmpty {
            ipv4 = addrs
        }

        if let serviceKeys = SCDynamicStoreCopyKeyList(store, "State:/Network/Service/.*/IPv4" as CFString) as? [String] {
            for key in serviceKeys {
                guard let svcIPv4 = SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any],
                      (svcIPv4["InterfaceName"] as? String) == interfaceName else {
                    continue
                }
                if ipv4.isEmpty, let addrs = svcIPv4["Addresses"] as? [String] {
                    ipv4 = addrs
                }
                if router == nil, let r = svcIPv4["Router"] as? String {
                    router = r
                }
                if key.hasSuffix("/IPv4") {
                    let dnsKey = String(key.dropLast(5)) + "/DNS"
                    if let svcDNS = SCDynamicStoreCopyValue(store, dnsKey as CFString) as? [String: Any],
                       let servers = svcDNS["ServerAddresses"] as? [String] {
                        dns = servers
                    }
                }
                break
            }
        }

        if ipv4.isEmpty || router == nil || dns.isEmpty,
           let globalIPv4 = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any] {
            if router == nil {
                router = globalIPv4["Router"] as? String
            }
            if let primaryService = globalIPv4["PrimaryService"] as? String {
                if ipv4.isEmpty,
                   let svcIPv4 = SCDynamicStoreCopyValue(store, "State:/Network/Service/\(primaryService)/IPv4" as CFString) as? [String: Any],
                   let addrs = svcIPv4["Addresses"] as? [String] {
                    ipv4 = addrs
                }
                if dns.isEmpty,
                   let svcDNS = SCDynamicStoreCopyValue(store, "State:/Network/Service/\(primaryService)/DNS" as CFString) as? [String: Any],
                   let servers = svcDNS["ServerAddresses"] as? [String] {
                    dns = servers
                }
            }
        }

        if dns.isEmpty,
           let globalDNS = SCDynamicStoreCopyValue(store, "State:/Network/Global/DNS" as CFString) as? [String: Any],
           let servers = globalDNS["ServerAddresses"] as? [String] {
            dns = servers
        }

        if let ifIPv6 = SCDynamicStoreCopyValue(store, "State:/Network/Interface/\(interfaceName)/IPv6" as CFString) as? [String: Any],
           let addrs = ifIPv6["Addresses"] as? [String] {
            ipv6 = addrs
        }
        return (ipv4, ipv6, router, dns)
        #else
        return ([], [], nil, [])
        #endif
    }
}
