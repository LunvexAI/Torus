import Foundation
#if canImport(CoreWLAN)
import CoreWLAN
#endif
#if canImport(SystemConfiguration)
import SystemConfiguration
#endif

public enum OmniWiFiConnectResult: Sendable, Equatable {
    case connected(ssid: String)
    case requiresPassword(ssid: String)
    case failed(reason: String)
}

// MARK: - CoreWLAN Wi-Fi 状态、扫描与链路详情
extension OmniSystemHardwareBridge {
    /// 读取 SCDynamicStore 的 `com.apple.nat` → `NAT.Enabled`，判断「互联网共享」是否开启。
    /// 返回 nil 表示无法判定，调用方按「未开启」处理；必须在后台串行队列调用。
    public static func readInternetSharingActive() -> Bool? {
        #if canImport(SystemConfiguration) && os(macOS)
        guard let store = SCDynamicStoreCreate(
            nil, "Torus.WiFiSharing" as CFString, nil, nil
        ), let value = SCDynamicStoreCopyValue(store, "com.apple.nat" as CFString)
            as? [String: Any], let nat = value["NAT"] as? [String: Any]
        else { return nil }

        switch nat["Enabled"] {
        case let flag as Bool: return flag
        case let number as NSNumber: return number.boolValue
        case let integer as Int: return integer == 1
        default: return nil
        }
        #else
        return nil
        #endif
    }

    /// 返回结构化 Wi-Fi 探针结果。未授予定位权限时不读取 currentSSID，但照常保留扫描条数与脱敏统计。
    public static func readWiFiDetails(
        performScan: Bool = false,
        wifiNameAuthorized: Bool = false
    ) -> OmniWiFiProbeResult {
        #if canImport(CoreWLAN) && os(macOS)
        guard let iface = CWWiFiClient.shared().interface() else {
            return OmniWiFiProbeResult(
                hasInterface: false,
                powerOn: false,
                performedScan: performScan,
                failureMessage: "No Wi-Fi interface is available on this Mac."
            )
        }
        let powerOn = iface.powerOn()
        let serviceActive = iface.serviceActive()
        let interfaceMode: OmniWiFiInterfaceMode = {
            switch iface.interfaceMode().rawValue {
            case 1: return .station
            case 2: return .ibss
            case 3: return .hostAP
            default: return .unknown
            }
        }()

        let path = OmniWiFiPathMonitor.shared.snapshot
        let sharingActive = powerOn && serviceActive && Self.readInternetSharingActive() == true
        let linkState = OmniWiFiClassifier.classify(
            OmniWiFiClassificationInput(
                powerOn: powerOn,
                serviceActive: serviceActive,
                mode: interfaceMode,
                pathSatisfied: path.satisfied,
                pathUsesWiFi: path.usesWiFi,
                pathExpensive: path.expensive,
                sharingActive: sharingActive
            )
        )
        let ifName = iface.interfaceName ?? "en0"
        let (currentSSID, currentBSSID): (String?, String?)
        if wifiNameAuthorized {
            currentSSID = iface.ssid()
            currentBSSID = iface.bssid()
        } else {
            currentSSID = nil
            currentBSSID = nil
        }

        let rssiVal = iface.rssiValue()
        let validRSSI: Int? = (rssiVal < 0 && rssiVal > -120) ? rssiVal : nil
        let noiseVal = iface.noiseMeasurement()
        let validNoise: Int? = (noiseVal < 0 && noiseVal > -120) ? noiseVal : nil
        let txRate = iface.transmitRate()
        let ch = iface.wlanChannel()

        let bandStr: String? = {
            guard let b = ch?.channelBand else { return nil }
            switch b {
            case .band2GHz: return "2.4 GHz"
            case .band5GHz: return "5 GHz"
            case .band6GHz: return "6 GHz"
            case .bandUnknown: return nil
            @unknown default: return nil
            }
        }()

        let widthStr: String? = {
            guard let w = ch?.channelWidth else { return nil }
            switch w {
            case .width20MHz: return "20 MHz"
            case .width40MHz: return "40 MHz"
            case .width80MHz: return "80 MHz"
            case .width160MHz: return "160 MHz"
            case .widthUnknown: return nil
            @unknown default: return nil
            }
        }()

        let phyStr: String? = {
            switch iface.activePHYMode() {
            case .modeNone: return nil
            case .mode11a: return "802.11a"
            case .mode11b: return "802.11b"
            case .mode11g: return "802.11g"
            case .mode11n: return "802.11n (Wi-Fi 4)"
            case .mode11ac: return "802.11ac (Wi-Fi 5)"
            case .mode11ax: return "802.11ax (Wi-Fi 6)"
            default: return "802.11be (Wi-Fi 7)"
            }
        }()

        let securityStr: String = {
            switch iface.security() {
            case .none: return "Open"
            case .wpaPersonal, .wpaPersonalMixed: return "WPA Personal"
            case .wpa2Personal: return "WPA2 Personal"
            case .wpa3Personal, .wpa3Transition: return "WPA3 Personal"
            case .wpaEnterprise, .wpa2Enterprise, .wpa3Enterprise: return "WPA Enterprise"
            default: return "WPA2/WPA3"
            }
        }()

        let netConfig = readSystemNetworkConfig(interfaceName: ifName)

        let link = OmniNetworkLinkDetails(
            interfaceName: ifName,
            ssid: currentSSID,
            bssid: currentBSSID,
            band: bandStr,
            channel: ch?.channelNumber,
            channelWidth: widthStr,
            phyMode: phyStr,
            transmitRateMbps: txRate > 0 ? txRate : nil,
            rssi: validRSSI,
            noise: validNoise,
            security: securityStr,
            countryCode: iface.countryCode(),
            hardwareMAC: iface.hardwareAddress(),
            ipv4Addresses: netConfig.ipv4,
            ipv6Addresses: netConfig.ipv6,
            router: netConfig.router,
            dnsServers: netConfig.dns
        )

        let connectedItem: OmniWiFiNetworkItem? = {
            guard let curr = currentSSID, !curr.isEmpty else { return nil }
            return OmniWiFiNetworkItem(
                id: "connected-\(curr)",
                ssid: curr,
                bssid: currentBSSID,
                rssi: rssiVal,
                channel: ch?.channelNumber,
                band: bandStr,
                isSecure: iface.security() != .none,
                isConnected: true,
                isKnown: true,
                isIBSS: false
            )
        }()

        var scannedAPs: [OmniWiFiScannedAccessPoint] = []
        var failureMessage: String?
        if performScan && powerOn {
            do {
                let scanned = try iface.scanForNetworks(withSSID: nil)
                for net in scanned {
                    let netBand: String? = {
                        guard let b = net.wlanChannel?.channelBand else { return nil }
                        switch b {
                        case .band2GHz: return "2.4G"
                        case .band5GHz: return "5G"
                        case .band6GHz: return "6G"
                        case .bandUnknown: return nil
                        @unknown default: return nil
                        }
                    }()
                    scannedAPs.append(
                        OmniWiFiScannedAccessPoint(
                            ssid: net.ssid,
                            bssid: net.bssid,
                            rssi: net.rssiValue,
                            channel: net.wlanChannel?.channelNumber,
                            band: netBand,
                            isSecure: !net.supportsSecurity(.none),
                            isIBSS: net.ibss == true
                        )
                    )
                }
            } catch {
                failureMessage = (error as NSError).localizedDescription
            }
        }

        let outcome = OmniWiFiScanReducer.reduce(connected: connectedItem, scanned: scannedAPs)
        let knownSSIDs: Set<String> = performScan
            ? OmniWiFiKnownNetworkProvider.preferredSSIDs(interfaceName: ifName)
            : []
        return OmniWiFiProbeResult(
            hasInterface: true,
            powerOn: powerOn,
            serviceActive: serviceActive,
            linkState: linkState,
            ssid: currentSSID,
            rssi: validRSSI,
            networks: outcome.networks,
            link: link,
            performedScan: performScan,
            rawScanCount: outcome.rawScanCount,
            redactedCount: outcome.redactedCount,
            knownSSIDs: knownSSIDs,
            failureMessage: failureMessage
        )
        #else
        return OmniWiFiProbeResult(performedScan: performScan)
        #endif
    }

    @discardableResult
    public static func setWiFiPower(_ enabled: Bool) -> Bool {
        #if canImport(CoreWLAN) && os(macOS)
        guard let iface = CWWiFiClient.shared().interface() else { return false }
        do {
            try iface.setPower(enabled)
            return true
        } catch {
            return false
        }
        #else
        return false
        #endif
    }

    /// 在应用内直接连接或切换 Wi-Fi 网络（绝不阻塞主线程，必须在后台队列调用）。
    /// - 已知网络未提供明文密码时，优先委托系统 `/usr/sbin/networksetup -setairportnetwork` 复用系统保存的凭据，
    ///   绝不主动读取或缓存用户钥匙串密码；若无法自动认证，诚实返回 `.requiresPassword` 触发应用内密码输入。
    public static func connectToWiFi(
        ssid: String,
        password: String? = nil,
        isSecure: Bool = true,
        isKnown: Bool = false,
        bssid: String? = nil
    ) -> OmniWiFiConnectResult {
        #if canImport(CoreWLAN) && os(macOS)
        let trimmedSSID = ssid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSSID.isEmpty else {
            return .failed(reason: "Empty SSID")
        }
        guard let iface = CWWiFiClient.shared().interface() else {
            return .failed(reason: "No Wi-Fi interface is available.")
        }
        if !iface.powerOn() {
            do {
                try iface.setPower(true)
                Thread.sleep(forTimeInterval: 0.4)
            } catch {
                return .failed(reason: (error as NSError).localizedDescription)
            }
            if !iface.powerOn() {
                return .failed(reason: "Wi-Fi radio is powered off.")
            }
        }

        let ifName = iface.interfaceName ?? "en0"
        let trimmedPassword: String? = {
            guard let password, !password.isEmpty else { return nil }
            return password
        }()

        // 1. 已知加密网络且未输入密码：优先交由系统 networksetup 复用已保存凭据
        if trimmedPassword == nil && isSecure && isKnown {
            let nsResult = OmniBoundedProcessRunner.run(
                executablePath: OmniWiFiKnownNetworkProvider.executablePath,
                arguments: ["-setairportnetwork", ifName, trimmedSSID],
                timeout: 8.0
            )
            if nsResult != nil {
                for _ in 0..<4 {
                    if iface.ssid() == trimmedSSID {
                        return .connected(ssid: trimmedSSID)
                    }
                    Thread.sleep(forTimeInterval: 0.15)
                }
            }
            return .requiresPassword(ssid: trimmedSSID)
        }

        // 2. 未知加密网络且未提供密码：直接原地要求密码
        if trimmedPassword == nil && isSecure {
            return .requiresPassword(ssid: trimmedSSID)
        }

        // 3. 开放网络或用户输入了密码：通过 CoreWLAN CWInterface.associate 直连并回读校验
        do {
            let candidates: Set<CWNetwork>
            if let targeted = try? iface.scanForNetworks(withSSID: trimmedSSID.data(using: .utf8)), !targeted.isEmpty {
                candidates = targeted
            } else {
                let all = try iface.scanForNetworks(withSSID: nil)
                candidates = all.filter { $0.ssid == trimmedSSID }
            }

            let targetNetwork: CWNetwork? = {
                if let bssid, !bssid.isEmpty,
                   let exactBSSID = candidates.first(where: { $0.bssid?.caseInsensitiveCompare(bssid) == .orderedSame }) {
                    return exactBSSID
                }
                return candidates
                    .filter { $0.ssid == trimmedSSID }
                    .max(by: { $0.rssiValue < $1.rssiValue })
            }()

            guard let network = targetNetwork else {
                return .failed(reason: "Network '\(trimmedSSID)' not found in range.")
            }

            try iface.associate(to: network, password: trimmedPassword)
            for _ in 0..<5 {
                if iface.ssid() == trimmedSSID {
                    return .connected(ssid: trimmedSSID)
                }
                Thread.sleep(forTimeInterval: 0.15)
            }
            return iface.serviceActive() ? .connected(ssid: trimmedSSID) : .failed(reason: "Association was not confirmed.")
        } catch {
            return .failed(reason: (error as NSError).localizedDescription)
        }
        #else
        return .failed(reason: "Unsupported platform")
        #endif
    }

    @discardableResult
    public static func disconnectWiFi() -> Bool {
        #if canImport(CoreWLAN) && os(macOS)
        guard let iface = CWWiFiClient.shared().interface() else { return false }
        iface.disassociate()
        Thread.sleep(forTimeInterval: 0.25)
        return iface.ssid() == nil || !iface.serviceActive()
        #else
        return false
        #endif
    }
}
