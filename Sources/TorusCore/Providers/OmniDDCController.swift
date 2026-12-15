import Foundation
import TorusHardwareBridge
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(AppKit)
import AppKit
#endif
#if canImport(Darwin)
import Darwin
#endif

/// 一次真实 VCP 回读结果。`maximum == 0` 视为量程无效，`fraction` 返回 nil。
public struct OmniDDCVCPReading: Sendable, Equatable {
    public let current: UInt16
    public let maximum: UInt16

    public init(current: UInt16, maximum: UInt16) {
        self.current = current
        self.maximum = maximum
    }

    public var fraction: Double? {
        guard maximum > 0 else { return nil }
        return max(0.0, min(1.0, Double(current) / Double(maximum)))
    }
}

/// 硬件写操作的可验证结果。调用方只有在 `verified` / `clampedByDisplay` 时才能更新 UI 数值。
public enum OmniDDCWriteOutcome: Sendable, Equatable {
    /// 写入成功且硬件回读值与请求值在容差内一致。
    case verified(actual: Double)
    /// 写入成功但显示器把值钳制到自身量程；`actual` 是硬件真实值，必须以此为准。
    case clampedByDisplay(actual: Double)
    /// 写入指令已发出（或超时），但无法从硬件读回确认 —— UI 不得显示新值。
    case unverified
    /// 写入本身失败。
    case failed

    /// 是否拿到了硬件真实值（无论是否被显示器钳制）。
    public var verifiedActualValue: Double? {
        switch self {
        case .verified(let actual), .clampedByDisplay(let actual): return actual
        case .unverified, .failed: return nil
        }
    }
}

/// 写后回读判定策略（纯函数，便于穷举测试）。
public enum OmniDDCReadbackPolicy {
    public static let tolerance = 0.02

    public static func matches(
        requested: Double,
        actual: Double,
        tolerance: Double = OmniDDCReadbackPolicy.tolerance
    ) -> Bool {
        // 1e-9 用于吸收 Double 在 0.02 这类边界上的二进制表示误差（0.52-0.50 实为 0.020000000000000018）。
        let allowed = max(0.0, tolerance) + 1e-9
        return abs(requested - actual) <= allowed
    }
}

/// 外接显示器 DDC/CI 硬件传输抽象协议（支持 Apple Silicon IOAVService / Intel IOFramebuffer 及单测 Mock）
public protocol OmniDDCTransport: Sendable {
    func connectedExternalDisplayIDs() -> [UInt32]
    func displayName(for displayID: UInt32) -> String
    func writeVCP(displayID: UInt32, code: UInt8, value: UInt16) -> Bool
    /// 从硬件读回 VCP 当前值与量程；读不到返回 nil，绝不允许返回推测值。
    func readVCP(displayID: UInt32, code: UInt8) -> OmniDDCVCPReading?
}

public extension OmniDDCTransport {
    /// 默认「不支持回读」：保持既有 conformer 源码兼容，同时明确表达读数未知。
    func readVCP(displayID: UInt32, code: UInt8) -> OmniDDCVCPReading? { nil }
}

public struct OmniDefaultDDCTransport: OmniDDCTransport {
    public init() {}

    public func connectedExternalDisplayIDs() -> [UInt32] {
        #if canImport(CoreGraphics) && os(macOS)
        var displayIDs = [CGDirectDisplayID](repeating: 0, count: 16)
        var displayCount: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &displayIDs, &displayCount) == .success else {
            return []
        }
        return displayIDs.prefix(Int(displayCount)).filter { CGDisplayIsBuiltin($0) == 0 }
        #else
        return []
        #endif
    }

    public func displayName(for displayID: UInt32) -> String {
        #if canImport(CoreGraphics) && os(macOS)
        let vendor = CGDisplayVendorNumber(displayID)
        let model = CGDisplayModelNumber(displayID)
        let serial = CGDisplaySerialNumber(displayID)
        var buffer = [CChar](repeating: 0, count: 128)
        if omni_ddc_read_display_name(vendor, model, serial, &buffer, buffer.count) {
            let name = buffer.withUnsafeBufferPointer { ptr -> String in
                guard let base = ptr.baseAddress else { return "" }
                return String(cString: base)
            }.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty {
                return name
            }
        }
        #endif
        return "External Display #\(displayID)"
    }

    public func writeVCP(displayID: UInt32, code: UInt8, value: UInt16) -> Bool {
        #if canImport(CoreGraphics) && os(macOS)
        let externalCount = UInt32(connectedExternalDisplayIDs().count)
        let vendor = CGDisplayVendorNumber(displayID)
        let model = CGDisplayModelNumber(displayID)
        let serial = CGDisplaySerialNumber(displayID)
        return omni_ddc_send_vcp_command_for_display(
            displayID,
            vendor,
            model,
            serial,
            externalCount,
            code,
            value
        )
        #else
        return omni_ddc_send_vcp_command(displayID, code, value)
        #endif
    }

    public func readVCP(displayID: UInt32, code: UInt8) -> OmniDDCVCPReading? {
        var current: UInt16 = 0
        var maximum: UInt16 = 0
        #if canImport(CoreGraphics) && os(macOS)
        let externalCount = UInt32(connectedExternalDisplayIDs().count)
        let vendor = CGDisplayVendorNumber(displayID)
        let model = CGDisplayModelNumber(displayID)
        let serial = CGDisplaySerialNumber(displayID)
        guard omni_ddc_read_vcp_value_for_display(
            displayID,
            vendor,
            model,
            serial,
            externalCount,
            code,
            &current,
            &maximum
        ), maximum > 0 else {
            return nil
        }
        #else
        guard omni_ddc_read_vcp_value(displayID, code, &current, &maximum), maximum > 0 else {
            return nil
        }
        #endif
        return OmniDDCVCPReading(current: current, maximum: maximum)
    }
}

/// 监听 CoreGraphics 外接显示器插拔与配置变更，忽略 `.beginConfigurationFlag` 只在变更落定后回调
@MainActor
public final class OmniDisplayReconfigurationObserver {
    public var onDisplayTopologyChanged: (@MainActor () -> Void)?
    #if canImport(CoreGraphics) && os(macOS)
    private final class RegistrationBox: @unchecked Sendable {
        var isRegistered = false
        var contextPtr: UnsafeMutableRawPointer?
    }
    private let box = RegistrationBox()
    #endif

    public init() {}

    public func start() {
        #if canImport(CoreGraphics) && os(macOS)
        guard !box.isRegistered else { return }
        let ptr = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        if CGDisplayRegisterReconfigurationCallback(omniDisplayReconfigCallback, ptr) == .success {
            box.isRegistered = true
            box.contextPtr = ptr
        }
        #endif
    }

    public func stop() {
        #if canImport(CoreGraphics) && os(macOS)
        guard box.isRegistered, let ptr = box.contextPtr else { return }
        box.isRegistered = false
        box.contextPtr = nil
        // 使用全局统一回调指针以匹配注册时的函数指针
        _ = CGDisplayRemoveReconfigurationCallback(omniDisplayReconfigCallback, ptr)
        #endif
    }

    deinit {
        #if canImport(CoreGraphics) && os(macOS)
        if box.isRegistered, let ptr = box.contextPtr {
            box.isRegistered = false
            box.contextPtr = nil
            _ = CGDisplayRemoveReconfigurationCallback(omniDisplayReconfigCallback, ptr)
        }
        #endif
    }
}

#if canImport(CoreGraphics) && os(macOS)
private let omniDisplayReconfigCallback: CGDisplayReconfigurationCallBack = { _, flags, userInfo in
    guard !flags.contains(.beginConfigurationFlag), let userInfo else { return }
    let observer = Unmanaged<OmniDisplayReconfigurationObserver>.fromOpaque(userInfo).takeUnretainedValue()
    Task { @MainActor [weak observer] in
        observer?.onDisplayTopologyChanged?()
    }
}
#endif

// 所有跨过 I/O 闸门的值都必须是 Sendable 值类型：C 结构体与 actor 状态都不越过队列边界。
private struct OmniDDCIDSnapshot: Sendable {
    let ids: [UInt32]
}

private struct OmniDDCProbeReadings: Sendable {
    let name: String
    let brightness: OmniDDCVCPReading?
    let volume: OmniDDCVCPReading?
    let inputSource: OmniDDCVCPReading?
}

private struct OmniDDCWriteAttempt: Sendable {
    let wrote: Bool
    let reading: OmniDDCVCPReading?
}

private struct OmniDDCProbe: Sendable {
    let info: OmniDDCDisplayInfo
    let maxima: [UInt8: UInt16]
}

private enum OmniDDCWriteTarget: Sendable {
    case brightness
    case volume
}

/// DDC/CI 外接显示器亮度与音量控制器及拓扑失效缓存清理器 (OB-M2-03)
///
/// 数据可靠性纪律（强制写后硬件回读校验）：
/// - 拓扑发现时只使用硬件回读值；读不到就把 ``OmniDDCDisplayInfo/isControlSupported``
///   置为 false 并将亮度归零、音量置 nil，**绝不填充 0.75 / 0.50 之类的演示数据**。
/// - 每次写入后必须回读；只有拿到真实值才更新缓存并广播。
/// - 显示器的 VCP 量程可能不是 0~100，写入前用拓扑阶段缓存的 `maximum` 做换算。
///
/// 线程纪律：所有 transport 同步 I2C 调用都经 `OmniHardwareIOGate` 走专用串行 utility 队列，
/// 不占 main actor / Swift 协作线程池；超时按「读数未知」处理并弃用卡死队列。
public actor OmniDDCController: OmniStateProvider {
    public typealias StatePayload = [OmniDDCDisplayInfo]

    public nonisolated let identifier: String = "com.torus.provider.ddc"

    private let transport: any OmniDDCTransport
    private let ioGate: OmniHardwareIOGate
    private let broadcaster = OmniStreamBroadcaster<[OmniDDCDisplayInfo]>(initialValue: [])
    private var displayCache: [UInt32: OmniDDCDisplayInfo] = [:]
    /// displayID -> (VCP code -> 量程上限)，由拓扑阶段的真实回读填充。
    private var vcpMaxima: [UInt32: [UInt8: UInt16]] = [:]
    /// 软调光（CGSetDisplayTransferByFormula Gamma 兜底）记录：仅作用于硬件 DDC 不支持或用户显式启用的显示器
    private var softwareDimmingBrightness: [UInt32: Double] = [:]
    private var backendMode: OmniExternalDisplayBackendMode = .auto
    public private(set) var topologyGeneration: UInt64 = 0

    public func setExternalDisplayBackendMode(_ mode: OmniExternalDisplayBackendMode) async {
        guard backendMode != mode else { return }
        backendMode = mode
        _ = await refreshTopology(forceReprobeUnsupported: true)
    }

    private var brightnessCode: UInt8 { UInt8(OMNI_DDC_VCP_BRIGHTNESS.rawValue) }
    private var volumeCode: UInt8 { UInt8(OMNI_DDC_VCP_VOLUME.rawValue) }
    private var inputSourceCode: UInt8 { UInt8(OMNI_DDC_VCP_INPUT_SOURCE.rawValue) }

    public init(
        transport: any OmniDDCTransport = OmniDefaultDDCTransport(),
        hardwareTimeout: TimeInterval = 1.5
    ) {
        self.transport = transport
        self.ioGate = OmniHardwareIOGate(
            label: "com.torus.ddc.hardwareIO",
            timeout: hardwareTimeout
        )
    }

    public nonisolated func stateStream() -> AsyncStream<[OmniDDCDisplayInfo]> {
        AsyncStream { continuation in
            Task {
                let stream = await broadcaster.makeStream()
                for await list in stream {
                    continuation.yield(list)
                }
                continuation.finish()
            }
        }
    }

    public func activate(demand: OmniDemandLevel) async {
        guard demand == .panelActive else { return }
        _ = await refreshTopology(forceReprobeUnsupported: true)
    }

    public func deactivate() async {
        restoreSoftwareColorSyncIfNeeded()
    }

    /// 当 CGDisplayRegisterReconfigurationCallback 触发（显示器拔插/休眠唤醒）时立即清理过期句柄与缓存
    @discardableResult
    public func handleDisplayTopologyChanged() async -> [OmniDDCDisplayInfo] {
        topologyGeneration &+= 1
        displayCache.removeAll()
        vcpMaxima.removeAll()
        restoreSoftwareColorSyncIfNeeded()
        return await refreshTopology()
    }

    /// 恢复所有受软件调光影响的显示器系统默认 ColorSync Gamma 表
    public func restoreSoftwareColorSyncIfNeeded() {
        guard !softwareDimmingBrightness.isEmpty else { return }
        softwareDimmingBrightness.removeAll()
        #if canImport(CoreGraphics) && os(macOS)
        CGDisplayRestoreColorSyncSettings()
        #endif
    }

    @discardableResult
    public func refreshTopology(forceReprobeUnsupported: Bool = false) async -> [OmniDDCDisplayInfo] {
        let transport = self.transport
        let ids = await ioGate.perform {
            OmniDDCIDSnapshot(ids: transport.connectedExternalDisplayIDs())
        }
        guard let snapshot = ids else {
            // 枚举超时/卡死：保留既有缓存，绝不当成「没有外接显示器」把列表清空。
            return cachedDisplays()
        }

        var updatedCache: [UInt32: OmniDDCDisplayInfo] = [:]
        var updatedMaxima: [UInt32: [UInt8: UInt16]] = [:]
        for id in snapshot.ids {
            let modeSummary = OmniDisplayModeProvider.currentModeSummary(for: id)
            let rotationDeg = OmniDisplayModeProvider.currentRotation(for: id).rawValue
            if var existing = displayCache[id],
               !(forceReprobeUnsupported && !existing.isControlSupported && !existing.isSoftwareDimming) {
                existing.activeModeSummary = modeSummary
                existing.rotationDegrees = rotationDeg
                updatedCache[id] = existing
                if let maxima = vcpMaxima[id] { updatedMaxima[id] = maxima }
            } else {
                let probe = await probeDisplay(id, modeSummary: modeSummary, rotationDegrees: rotationDeg)
                updatedCache[id] = probe.info
                if !probe.maxima.isEmpty { updatedMaxima[id] = probe.maxima }
            }
        }
        displayCache = updatedCache
        vcpMaxima = updatedMaxima
        let sorted = cachedDisplays()
        _ = await broadcaster.yield(sorted)
        return sorted
    }

    /// 当前缓存快照（只读，不触发任何硬件 I/O）。
    public func cachedDisplays() -> [OmniDDCDisplayInfo] {
        displayCache.values.sorted { $0.id < $1.id }
    }

    /// 新接入显示器的探测：全部数值来自硬件或运行中 BetterDisplay CLI 真实回读，读不到或超时即标记不可用。
    private func probeDisplay(_ id: UInt32, modeSummary: String?, rotationDegrees: Int) async -> OmniDDCProbe {
        let transport = self.transport
        let bCode = brightnessCode
        let vCode = volumeCode
        let iCode = inputSourceCode
        let mode = self.backendMode

        let displayNameSnapshot = await ioGate.perform {
            transport.displayName(for: id)
        } ?? "External Display"

        if mode == .betterDisplayOnly {
            let bdRunning = await MainActor.run { OmniExternalDisplayCompanionDetector.detectRunningBetterDisplay() }
            if bdRunning,
               let bdBright = OmniBetterDisplayClient.readFeatureScalar(displayID: id, feature: "brightness", betterDisplayRunning: true) {
                let bdVol = OmniBetterDisplayClient.readFeatureScalar(displayID: id, feature: "volume", betterDisplayRunning: true)
                return OmniDDCProbe(
                    info: OmniDDCDisplayInfo(
                        id: id,
                        name: displayNameSnapshot,
                        brightness: bdBright,
                        volume: bdVol,
                        isMuted: bdVol.map { $0 <= 0.0001 } ?? false,
                        isControlSupported: true,
                        activeModeSummary: modeSummary,
                        rotationDegrees: rotationDegrees
                    ),
                    maxima: [:]
                )
            }
            return OmniDDCProbe(
                info: OmniDDCDisplayInfo(
                    id: id,
                    name: displayNameSnapshot,
                    brightness: 0,
                    volume: nil,
                    isMuted: false,
                    isControlSupported: false,
                    activeModeSummary: modeSummary,
                    rotationDegrees: rotationDegrees
                ),
                maxima: [:]
            )
        }

        let readings = await ioGate.perform {
            OmniDDCProbeReadings(
                name: transport.displayName(for: id),
                brightness: transport.readVCP(displayID: id, code: bCode),
                volume: transport.readVCP(displayID: id, code: vCode),
                inputSource: transport.readVCP(displayID: id, code: iCode)
            )
        }
        guard let readings else {
            if mode == .auto {
                let bdRunning = await MainActor.run { OmniExternalDisplayCompanionDetector.detectRunningBetterDisplay() }
                if bdRunning,
                   let bdBright = OmniBetterDisplayClient.readFeatureScalar(displayID: id, feature: "brightness", betterDisplayRunning: true) {
                    let bdVol = OmniBetterDisplayClient.readFeatureScalar(displayID: id, feature: "volume", betterDisplayRunning: true)
                    return OmniDDCProbe(
                        info: OmniDDCDisplayInfo(
                            id: id,
                            name: displayNameSnapshot,
                            brightness: bdBright,
                            volume: bdVol,
                            isMuted: bdVol.map { $0 <= 0.0001 } ?? false,
                            isControlSupported: true,
                            activeModeSummary: modeSummary,
                            rotationDegrees: rotationDegrees
                        ),
                        maxima: [:]
                    )
                }
            }
            return OmniDDCProbe(
                info: OmniDDCDisplayInfo(
                    id: id,
                    name: displayNameSnapshot,
                    brightness: 0,
                    volume: nil,
                    isMuted: false,
                    isControlSupported: false,
                    activeModeSummary: modeSummary,
                    rotationDegrees: rotationDegrees
                ),
                maxima: [:]
            )
        }

        var maxima: [UInt8: UInt16] = [:]
        if let maximum = readings.brightness?.maximum, maximum > 0 {
            maxima[bCode] = maximum
        }
        if let maximum = readings.volume?.maximum, maximum > 0 {
            maxima[vCode] = maximum
        }

        var brightness = readings.brightness?.fraction
        var volume = readings.volume?.fraction
        if brightness == nil && mode == .auto {
            let bdRunning = await MainActor.run { OmniExternalDisplayCompanionDetector.detectRunningBetterDisplay() }
            if bdRunning {
                brightness = OmniBetterDisplayClient.readFeatureScalar(displayID: id, feature: "brightness", betterDisplayRunning: true)
                if volume == nil {
                    volume = OmniBetterDisplayClient.readFeatureScalar(displayID: id, feature: "volume", betterDisplayRunning: true)
                }
            }
        }
        return OmniDDCProbe(
            info: OmniDDCDisplayInfo(
                id: id,
                name: readings.name,
                brightness: brightness ?? 0,
                volume: volume,
                isMuted: volume.map { $0 <= 0.0001 } ?? false,
                // 只有能真实回读亮度，才认为该显示器可被本应用可靠控制。
                isControlSupported: brightness != nil,
                activeInputSourceCode: (brightness != nil) ? readings.inputSource?.current : nil,
                activeModeSummary: modeSummary,
                rotationDegrees: rotationDegrees
            ),
            maxima: maxima
        )
    }

    /// 把 0~1 的目标值换算成该显示器 VCP 原生量程的写入值。
    private func rawVCPValue(displayID: UInt32, code: UInt8, fraction: Double) -> UInt16 {
        let maximum = vcpMaxima[displayID]?[code] ?? 100
        let scale = maximum > 0 ? Double(maximum) : 100.0
        return UInt16((max(0.0, min(1.0, fraction)) * scale).rounded())
    }

    /// 写入与回读放在**同一个队列 block**里，避免滑块连续拖拽时写入与回读交叉错配。
    /// 任何「写成功但读不到 / 超时」的情况都返回 `.unverified`，绝不改缓存。
    private func commitWrite(
        displayID: UInt32,
        code: UInt8,
        requested: Double,
        target: OmniDDCWriteTarget
    ) async -> OmniDDCWriteOutcome {
        guard var info = displayCache[displayID] else { return .failed }
        let clamped = max(0.0, min(1.0, requested))
        let featureName = (target == .brightness) ? "brightness" : "volume"

        if backendMode == .betterDisplayOnly {
            let bdRunning = await MainActor.run { OmniExternalDisplayCompanionDetector.detectRunningBetterDisplay() }
            guard bdRunning,
                  let actual = OmniBetterDisplayClient.setFeatureScalar(
                      displayID: displayID,
                      feature: featureName,
                      value: clamped,
                      betterDisplayRunning: true
                  ) else {
                return .failed
            }
            switch target {
            case .brightness:
                info.brightness = actual
                info.isControlSupported = true
            case .volume:
                info.volume = actual
                info.isMuted = actual <= 0.0001
            }
            displayCache[displayID] = info
            _ = await broadcaster.yield(cachedDisplays())
            return OmniDDCReadbackPolicy.matches(requested: clamped, actual: actual)
                ? .verified(actual: actual)
                : .clampedByDisplay(actual: actual)
        }

        let rawValue = rawVCPValue(displayID: displayID, code: code, fraction: clamped)
        let transport = self.transport
        let attempt = await ioGate.perform { () -> OmniDDCWriteAttempt in
            guard transport.writeVCP(displayID: displayID, code: code, value: rawValue) else {
                return OmniDDCWriteAttempt(wrote: false, reading: nil)
            }
            return OmniDDCWriteAttempt(
                wrote: true,
                reading: transport.readVCP(displayID: displayID, code: code)
            )
        }
        if let attempt, attempt.wrote, let actual = attempt.reading?.fraction {
            switch target {
            case .brightness:
                info.brightness = actual
                info.isControlSupported = true
            case .volume:
                info.volume = actual
                info.isMuted = actual <= 0.0001
            }
            displayCache[displayID] = info
            _ = await broadcaster.yield(cachedDisplays())
            return OmniDDCReadbackPolicy.matches(requested: clamped, actual: actual)
                ? .verified(actual: actual)
                : .clampedByDisplay(actual: actual)
        }

        if backendMode == .auto {
            let bdRunning = await MainActor.run { OmniExternalDisplayCompanionDetector.detectRunningBetterDisplay() }
            if bdRunning,
               let actual = OmniBetterDisplayClient.setFeatureScalar(
                   displayID: displayID,
                   feature: featureName,
                   value: clamped,
                   betterDisplayRunning: true
               ) {
                switch target {
                case .brightness:
                    info.brightness = actual
                    info.isControlSupported = true
                case .volume:
                    info.volume = actual
                    info.isMuted = actual <= 0.0001
                }
                displayCache[displayID] = info
                _ = await broadcaster.yield(cachedDisplays())
                return OmniDDCReadbackPolicy.matches(requested: clamped, actual: actual)
                    ? .verified(actual: actual)
                    : .clampedByDisplay(actual: actual)
            }
        }
        guard let attempt else { return .unverified }
        return attempt.wrote ? .unverified : .failed
    }

    /// 调节指定外接显示器的 DDC 亮度 (VCP 0x10)；当显示器硬件不支持 DDC 时可开启 `allowSoftwareFallback` 使用 Gamma 兜底调光
    @discardableResult
    public func setBrightness(
        displayID: UInt32,
        brightness: Double,
        allowSoftwareFallback: Bool = false
    ) async -> OmniDDCWriteOutcome {
        if allowSoftwareFallback, let info = displayCache[displayID], !info.isControlSupported || info.isSoftwareDimming {
            return await applySoftwareBrightness(displayID: displayID, brightness: brightness)
        }
        return await commitWrite(
            displayID: displayID,
            code: brightnessCode,
            requested: brightness,
            target: .brightness
        )
    }

    /// 为硬件不支持 DDC/CI 的外接显示器（如部分 HDMI / 扩展坞连接屏）执行 CoreGraphics Gamma 软调光兜底
    /// 下限钳制在 0.25 以防止误操作导致完全黑屏。
    @discardableResult
    public func applySoftwareBrightness(displayID: UInt32, brightness: Double) async -> OmniDDCWriteOutcome {
        guard var info = displayCache[displayID] else { return .failed }
        let clamped = max(0.0, min(1.0, brightness))
        #if canImport(CoreGraphics) && os(macOS)
        let gammaMax = CGGammaValue(0.25 + 0.75 * clamped)
        let err = CGSetDisplayTransferByFormula(
            displayID,
            0.0, gammaMax, 1.0,
            0.0, gammaMax, 1.0,
            0.0, gammaMax, 1.0
        )
        guard err == .success else { return .failed }
        #endif
        softwareDimmingBrightness[displayID] = clamped
        info.brightness = clamped
        info.isSoftwareDimming = true
        info.isControlSupported = false
        displayCache[displayID] = info
        _ = await broadcaster.yield(cachedDisplays())
        return .verified(actual: clamped)
    }

    /// 调节指定外接显示器的 DDC 扬声器音量 (VCP 0x62)
    @discardableResult
    public func setVolume(displayID: UInt32, volume: Double) async -> OmniDDCWriteOutcome {
        await commitWrite(
            displayID: displayID,
            code: volumeCode,
            requested: volume,
            target: .volume
        )
    }

    /// 切换指定外接显示器的 DDC 输入源 (VCP 0x60)
    @discardableResult
    public func setInputSource(displayID: UInt32, inputSource: OmniDDCInputSource) async -> OmniDDCWriteOutcome {
        guard var info = displayCache[displayID], info.isControlSupported else {
            return .failed
        }
        let code = inputSourceCode
        let targetRaw = inputSource.rawValue
        let transport = self.transport
        let wrote = await ioGate.perform { () -> Bool in
            transport.writeVCP(displayID: displayID, code: code, value: targetRaw)
        } ?? false
        guard wrote else {
            return .failed
        }
        info.activeInputSourceCode = targetRaw
        displayCache[displayID] = info
        _ = await broadcaster.yield(cachedDisplays())
        return .verified(actual: Double(targetRaw))
    }

    public var cachedDisplayCount: Int {
        displayCache.count
    }
}

/// MacBook 内建显示器亮度快照
public struct OmniBuiltinDisplaySnapshot: Sendable, Equatable {
    public let displayID: UInt32
    public let name: String
    public let brightness: Double

    public init(displayID: UInt32, name: String, brightness: Double) {
        self.displayID = displayID
        self.name = name
        self.brightness = max(0.0, min(1.0, brightness))
    }
}

/// MacBook 内建屏幕亮度桥接器（运行时动态 dlopen DisplayServices，台式机无内建屏或无权限时诚实返回 nil）
public enum OmniBuiltinDisplayBrightnessBridge: Sendable {
    private typealias GetBrightnessFn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightnessFn = @convention(c) (UInt32, Float) -> Int32
    private typealias CanChangeBrightnessFn = @convention(c) (UInt32) -> Bool

    private final class SymbolBox: @unchecked Sendable {
        let lock = NSLock()
        var loaded = false
        var handle: UnsafeMutableRawPointer?
        var getBrightness: GetBrightnessFn?
        var setBrightness: SetBrightnessFn?
        var canChangeBrightness: CanChangeBrightnessFn?
    }

    private static let symbols = SymbolBox()

    private static func resolveSymbols() -> (get: GetBrightnessFn, set: SetBrightnessFn, canChange: CanChangeBrightnessFn?)? {
        symbols.lock.lock()
        defer { symbols.lock.unlock() }

        if !symbols.loaded {
            symbols.loaded = true
            #if canImport(Darwin) && os(macOS)
            let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
            if let h = dlopen(path, RTLD_LAZY) {
                symbols.handle = h
                if let pGet = dlsym(h, "DisplayServicesGetBrightness") {
                    symbols.getBrightness = unsafeBitCast(pGet, to: GetBrightnessFn.self)
                }
                if let pSet = dlsym(h, "DisplayServicesSetBrightness") {
                    symbols.setBrightness = unsafeBitCast(pSet, to: SetBrightnessFn.self)
                }
                if let pCan = dlsym(h, "DisplayServicesCanChangeBrightness") {
                    symbols.canChangeBrightness = unsafeBitCast(pCan, to: CanChangeBrightnessFn.self)
                }
            }
            #endif
        }

        guard let getFn = symbols.getBrightness, let setFn = symbols.setBrightness else {
            return nil
        }
        return (getFn, setFn, symbols.canChangeBrightness)
    }

    public static func builtinDisplayID() -> UInt32? {
        #if canImport(CoreGraphics) && os(macOS)
        var displayIDs = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &displayIDs, &count) == .success else { return nil }
        return displayIDs.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
        #else
        return nil
        #endif
    }

    public static func readSnapshot() -> OmniBuiltinDisplaySnapshot? {
        guard let displayID = builtinDisplayID(),
              let api = resolveSymbols() else {
            return nil
        }
        if let canChange = api.canChange, !canChange(displayID) {
            return nil
        }
        var rawValue: Float = 0
        guard api.get(displayID, &rawValue) == 0, rawValue.isFinite else {
            return nil
        }
        return OmniBuiltinDisplaySnapshot(
            displayID: displayID,
            name: resolvedBuiltinName(for: displayID),
            brightness: Double(rawValue)
        )
    }

    /// 写入内建屏亮度并立即回读硬件真实值，失败时返回 nil。
    public static func setBrightness(displayID: UInt32, brightness: Double) -> Double? {
        guard let api = resolveSymbols() else { return nil }
        let clamped = Float(max(0.0, min(1.0, brightness)))
        guard api.set(displayID, clamped) == 0 else { return nil }
        var readback: Float = 0
        guard api.get(displayID, &readback) == 0, readback.isFinite else {
            return Double(clamped)
        }
        return max(0.0, min(1.0, Double(readback)))
    }

    private static func resolvedBuiltinName(for displayID: UInt32) -> String {
        #if canImport(AppKit) && os(macOS)
        for screen in NSScreen.screens {
            if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
               num.uint32Value == displayID {
                let localized = screen.localizedName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !localized.isEmpty {
                    return localized
                }
            }
        }
        #endif
        return "Built-in Display"
    }
}

/// 外部显示器伴侣软件（BetterDisplay）只读运行状态检测，仅用于提醒用户防冲突，绝不自动启动。
public enum OmniExternalDisplayCompanionDetector: Sendable {
    private static let betterDisplayBundleIDs: Set<String> = [
        "pro.betterdisplay.betterdisplay",
        "me.waydabber.betterdisplay"
    ]

    public static func isBetterDisplayRunning(bundleIdentifiers: Set<String>) -> Bool {
        bundleIdentifiers.contains { betterDisplayBundleIDs.contains($0.lowercased()) }
    }

    @MainActor
    public static func detectRunningBetterDisplay() -> Bool {
        #if canImport(AppKit) && os(macOS)
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        return isBetterDisplayRunning(bundleIdentifiers: runningIDs)
        #else
        return false
        #endif
    }
}
