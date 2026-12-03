import Foundation
#if canImport(CoreAudio) && canImport(AudioToolbox)
import CoreAudio
import AudioToolbox
#endif

/// 音频输出设备与主音量不可变快照 (OB-M1-04)
public struct OmniAudioSnapshot: Sendable, Equatable, Hashable {
    public let volume: Double                   // 0.0 ~ 1.0
    public let isMuted: Bool
    public let outputDeviceName: String
    public let isBluetoothOutput: Bool

    public init(
        volume: Double,
        isMuted: Bool,
        outputDeviceName: String = "Built-in Output",
        isBluetoothOutput: Bool = false
    ) {
        self.volume = max(0.0, min(1.0, volume))
        self.isMuted = isMuted
        self.outputDeviceName = outputDeviceName
        self.isBluetoothOutput = isBluetoothOutput
    }
}

/// macOS CoreAudio 真实硬件音频读写桥接器
public enum OmniSystemAudioBridge {
    #if canImport(CoreAudio) && canImport(AudioToolbox) && os(macOS)
    /// 获取指定输出设备的全部声道 Element（主声道 Element 0 + 各物理输出声道 1...N），
    /// 自动枚举并聚合 CoreAudio 主通道与左右立体声子通道元素，兼容内置扬声器、AirPods、HDMI/DP 与 USB 外置声卡。
    public static func outputChannelElements(for deviceID: AudioObjectID) -> [AudioObjectPropertyElement] {
        var elements: [AudioObjectPropertyElement] = [kAudioObjectPropertyElementMain]
        var streamAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &streamAddress, 0, nil, &dataSize) == noErr,
              dataSize >= UInt32(MemoryLayout<AudioBufferList>.size) else {
            return [kAudioObjectPropertyElementMain, 1, 2]
        }

        let rawPtr = UnsafeMutableRawPointer.allocate(
            byteCount: Int(dataSize),
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { rawPtr.deallocate() }

        guard AudioObjectGetPropertyData(deviceID, &streamAddress, 0, nil, &dataSize, rawPtr) == noErr else {
            return [kAudioObjectPropertyElementMain, 1, 2]
        }

        let bufferListPtr = rawPtr.assumingMemoryBound(to: AudioBufferList.self)
        let buffers = UnsafeMutableAudioBufferListPointer(bufferListPtr)
        let totalChannels = buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
        guard totalChannels > 0 else {
            return [kAudioObjectPropertyElementMain, 1, 2]
        }
        for ch in 1...min(totalChannels, 8) {
            elements.append(AudioObjectPropertyElement(ch))
        }
        return elements
    }

    public static func defaultOutputDeviceID() -> AudioObjectID? {
        var defaultDeviceID = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &defaultDeviceID
        ) == noErr, defaultDeviceID != kAudioObjectUnknown else {
            return nil
        }
        return defaultDeviceID
    }

    public static func defaultInputDeviceID() -> AudioObjectID? {
        var defaultDeviceID = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &defaultDeviceID
        ) == noErr, defaultDeviceID != kAudioObjectUnknown else {
            return nil
        }
        return defaultDeviceID
    }

    private static func readOutputVolume(deviceID: AudioObjectID, elements: [AudioObjectPropertyElement]) -> Float32 {
        // 优先读取 VirtualMainVolume（macOS Control Center 与媒体键同步使用的主音量标量）
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &volAddr) {
            var volume: Float32 = 0.0
            var volSize = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &volSize, &volume) == noErr,
               volume.isFinite {
                return max(0.0, min(1.0, volume))
            }
        }

        // 回退读取各声道 VolumeScalar（主声道优先，否则取全部可读声道均值）
        var channelValues: [Float32] = []
        for element in elements {
            var chAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            guard AudioObjectHasProperty(deviceID, &chAddr) else { continue }
            var scalar: Float32 = 0.0
            var scalarSize = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(deviceID, &chAddr, 0, nil, &scalarSize, &scalar) == noErr,
               scalar.isFinite {
                let clamped = max(0.0, min(1.0, scalar))
                if element == kAudioObjectPropertyElementMain {
                    return clamped
                }
                channelValues.append(clamped)
            }
        }
        if !channelValues.isEmpty {
            let sum = channelValues.reduce(0, +)
            return max(0.0, min(1.0, sum / Float32(channelValues.count)))
        }
        return 0.5
    }

    private static func readOutputMuted(deviceID: AudioObjectID, elements: [AudioObjectPropertyElement]) -> Bool {
        var channelMutes: [Bool] = []
        for element in elements {
            var muteAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            guard AudioObjectHasProperty(deviceID, &muteAddr) else { continue }
            var muteVal: UInt32 = 0
            var muteSize = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &muteSize, &muteVal) == noErr {
                let muted = (muteVal != 0)
                if element == kAudioObjectPropertyElementMain {
                    if muted { return true }
                } else {
                    channelMutes.append(muted)
                }
            }
        }
        if !channelMutes.isEmpty && channelMutes.allSatisfy({ $0 }) {
            return true
        }
        return false
    }
    #endif

    public static func readCurrentHardwareAudio() -> OmniAudioSnapshot? {
        #if canImport(CoreAudio) && canImport(AudioToolbox) && os(macOS)
        guard let defaultDeviceID = defaultOutputDeviceID() else {
            return nil
        }

        // 1. 读取设备名称
        var deviceName = "Mac Audio Output"
        var nameAddress = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfName: Unmanaged<CFString>?
        var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        if AudioObjectGetPropertyData(defaultDeviceID, &nameAddress, 0, nil, &nameSize, &cfName) == noErr,
           let unwrapped = cfName?.takeRetainedValue() {
            deviceName = unwrapped as String
        }

        // 2. 判断是否为蓝牙输出设备
        var transportType: UInt32 = 0
        var transportSize = UInt32(MemoryLayout<UInt32>.size)
        var transportAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var isBT = false
        if AudioObjectGetPropertyData(defaultDeviceID, &transportAddr, 0, nil, &transportSize, &transportType) == noErr {
            isBT = (transportType == kAudioDeviceTransportTypeBluetooth || transportType == kAudioDeviceTransportTypeBluetoothLE)
        }
        if !isBT && (deviceName.lowercased().contains("airpods") || deviceName.lowercased().contains("beats")) {
            isBT = true
        }

        // 3. 读取主音量与多声道回退标量
        let elements = outputChannelElements(for: defaultDeviceID)
        let volume = readOutputVolume(deviceID: defaultDeviceID, elements: elements)

        // 4. 读取静音状态（主声道 + 左右声道兜底）
        let hwMuted = readOutputMuted(deviceID: defaultDeviceID, elements: elements)
        let isMuted = hwMuted || volume <= 0.0001

        return OmniAudioSnapshot(
            volume: Double(max(0.0, min(1.0, volume))),
            isMuted: isMuted,
            outputDeviceName: deviceName,
            isBluetoothOutput: isBT
        )
        #else
        return nil
        #endif
    }

    public static func writeHardwareVolume(_ volume: Double, muted: Bool? = nil) {
        #if canImport(CoreAudio) && canImport(AudioToolbox) && os(macOS)
        guard let defaultDeviceID = defaultOutputDeviceID() else {
            return
        }

        var floatVol = Float32(max(0.0, min(1.0, volume)))
        let volSize = UInt32(MemoryLayout<Float32>.size)
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(defaultDeviceID, &volAddr) {
            _ = AudioObjectSetPropertyData(defaultDeviceID, &volAddr, 0, nil, volSize, &floatVol)
        }

        // 同时向全部输出声道写入 VolumeScalar，确保蓝牙音箱与外置声卡 100% 响应
        let elements = outputChannelElements(for: defaultDeviceID)
        for channel in elements {
            var chAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: channel
            )
            if AudioObjectHasProperty(defaultDeviceID, &chAddr) {
                _ = AudioObjectSetPropertyData(defaultDeviceID, &chAddr, 0, nil, volSize, &floatVol)
            }
        }

        if let muted {
            var muteVal: UInt32 = muted ? 1 : 0
            let muteSize = UInt32(MemoryLayout<UInt32>.size)
            for channel in elements {
                var muteAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyMute,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: channel
                )
                if AudioObjectHasProperty(defaultDeviceID, &muteAddr) {
                    _ = AudioObjectSetPropertyData(defaultDeviceID, &muteAddr, 0, nil, muteSize, &muteVal)
                }
            }
        }
        #endif
    }
}

/// CoreAudio 硬件属性零延迟事件监听器（监听主音量、静音及默认输入/输出设备变更）
/// 监听系统默认输入/输出设备切换、设备热插拔，以及当前输出设备全声道的音量、静音与数据源变化，
/// 确保用户按下键盘媒体键、TouchBar 或系统控制中心滑块时，菜单栏四段圆点与下拉面板滑块毫秒级实时联动。
@MainActor
public final class OmniCoreAudioHardwareMonitor {
    public var onAudioSnapshotChanged: (@MainActor (OmniAudioSnapshot) -> Void)?
    public var onDeviceTopologyChanged: (@MainActor () -> Void)?

    #if canImport(CoreAudio) && canImport(AudioToolbox) && os(macOS)
    private struct ListenerRegistration {
        let objectID: AudioObjectID
        var address: AudioObjectPropertyAddress
        let block: AudioObjectPropertyListenerBlock
    }

    private let listenerQueue = DispatchQueue(label: "com.torus.coreaudio.listener", qos: .userInteractive)
    private var systemRegistrations: [ListenerRegistration] = []
    private var deviceRegistrations: [ListenerRegistration] = []
    private var monitoredOutputDeviceID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var monitoredInputDeviceID: AudioObjectID = AudioObjectID(kAudioObjectUnknown)
    private var isRunning = false
    #endif

    public init() {}

    public func start() {
        #if canImport(CoreAudio) && canImport(AudioToolbox) && os(macOS)
        guard !isRunning else { return }
        isRunning = true
        registerSystemListeners()
        rebindDeviceListeners()
        emitCurrentSnapshot(topologyChanged: false)
        #endif
    }

    public func stop() {
        #if canImport(CoreAudio) && canImport(AudioToolbox) && os(macOS)
        guard isRunning else { return }
        isRunning = false
        unregisterAll(&deviceRegistrations)
        unregisterAll(&systemRegistrations)
        monitoredOutputDeviceID = AudioObjectID(kAudioObjectUnknown)
        monitoredInputDeviceID = AudioObjectID(kAudioObjectUnknown)
        #endif
    }

    #if canImport(CoreAudio) && canImport(AudioToolbox) && os(macOS)
    private func registerSystemListeners() {
        let sysObj = AudioObjectID(kAudioObjectSystemObject)
        let systemAddresses: [AudioObjectPropertyAddress] = [
            AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            ),
            AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultInputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            ),
            AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDevices,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
        ]

        let callbackBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor [weak self] in
                guard let self, self.isRunning else { return }
                self.rebindDeviceListeners()
                self.emitCurrentSnapshot(topologyChanged: true)
            }
        }

        for addr in systemAddresses {
            addListener(objectID: sysObj, address: addr, into: &systemRegistrations, block: callbackBlock)
        }
    }

    private func rebindDeviceListeners() {
        unregisterAll(&deviceRegistrations)

        if let outID = OmniSystemAudioBridge.defaultOutputDeviceID() {
            monitoredOutputDeviceID = outID
            let elements = OmniSystemAudioBridge.outputChannelElements(for: outID)

            let volumeChangeBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self, self.isRunning else { return }
                    self.emitCurrentSnapshot(topologyChanged: false)
                }
            }

            let dataSourceChangeBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self, self.isRunning else { return }
                    self.emitCurrentSnapshot(topologyChanged: true)
                }
            }

            addListener(
                objectID: outID,
                address: AudioObjectPropertyAddress(
                    mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: kAudioObjectPropertyElementMain
                ),
                into: &deviceRegistrations,
                block: volumeChangeBlock
            )

            addListener(
                objectID: outID,
                address: AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyDataSource,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: kAudioObjectPropertyElementMain
                ),
                into: &deviceRegistrations,
                block: dataSourceChangeBlock
            )

            for element in elements {
                addListener(
                    objectID: outID,
                    address: AudioObjectPropertyAddress(
                        mSelector: kAudioDevicePropertyVolumeScalar,
                        mScope: kAudioDevicePropertyScopeOutput,
                        mElement: element
                    ),
                    into: &deviceRegistrations,
                    block: volumeChangeBlock
                )
                addListener(
                    objectID: outID,
                    address: AudioObjectPropertyAddress(
                        mSelector: kAudioDevicePropertyMute,
                        mScope: kAudioDevicePropertyScopeOutput,
                        mElement: element
                    ),
                    into: &deviceRegistrations,
                    block: volumeChangeBlock
                )
            }
        } else {
            monitoredOutputDeviceID = AudioObjectID(kAudioObjectUnknown)
        }

        if let inID = OmniSystemAudioBridge.defaultInputDeviceID() {
            monitoredInputDeviceID = inID
            let inputChangeBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self, self.isRunning else { return }
                    self.onDeviceTopologyChanged?()
                }
            }
            addListener(
                objectID: inID,
                address: AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                ),
                into: &deviceRegistrations,
                block: inputChangeBlock
            )
            addListener(
                objectID: inID,
                address: AudioObjectPropertyAddress(
                    mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                    mScope: kAudioDevicePropertyScopeInput,
                    mElement: kAudioObjectPropertyElementMain
                ),
                into: &deviceRegistrations,
                block: inputChangeBlock
            )
            for element: AudioObjectPropertyElement in [kAudioObjectPropertyElementMain, 1, 2] {
                addListener(
                    objectID: inID,
                    address: AudioObjectPropertyAddress(
                        mSelector: kAudioDevicePropertyVolumeScalar,
                        mScope: kAudioDevicePropertyScopeInput,
                        mElement: element
                    ),
                    into: &deviceRegistrations,
                    block: inputChangeBlock
                )
                addListener(
                    objectID: inID,
                    address: AudioObjectPropertyAddress(
                        mSelector: kAudioDevicePropertyMute,
                        mScope: kAudioDevicePropertyScopeInput,
                        mElement: element
                    ),
                    into: &deviceRegistrations,
                    block: inputChangeBlock
                )
            }
        } else {
            monitoredInputDeviceID = AudioObjectID(kAudioObjectUnknown)
        }
    }

    private func addListener(
        objectID: AudioObjectID,
        address: AudioObjectPropertyAddress,
        into list: inout [ListenerRegistration],
        block: @escaping AudioObjectPropertyListenerBlock
    ) {
        var mutableAddr = address
        guard AudioObjectHasProperty(objectID, &mutableAddr) else { return }
        if AudioObjectAddPropertyListenerBlock(objectID, &mutableAddr, listenerQueue, block) == noErr {
            list.append(ListenerRegistration(objectID: objectID, address: mutableAddr, block: block))
        }
    }

    private func unregisterAll(_ list: inout [ListenerRegistration]) {
        for var reg in list {
            _ = AudioObjectRemovePropertyListenerBlock(reg.objectID, &reg.address, listenerQueue, reg.block)
        }
        list.removeAll()
    }

    private func emitCurrentSnapshot(topologyChanged: Bool) {
        if let snapshot = OmniSystemAudioBridge.readCurrentHardwareAudio() {
            onAudioSnapshotChanged?(snapshot)
        }
        if topologyChanged {
            onDeviceTopologyChanged?()
        }
    }
    #endif
}

/// CoreAudio HAL 状态提供者与悬停滚轮增量步进控制器 (OB-M1-04 & OB-M3-02)
public actor OmniAudioProvider: OmniStateProvider {
    public typealias StatePayload = OmniAudioSnapshot

    public nonisolated let identifier: String = "com.torus.provider.audio"

    private let broadcaster = OmniStreamBroadcaster<OmniAudioSnapshot>(
        initialValue: OmniAudioSnapshot(volume: 0.5, isMuted: false)
    )
    private var currentSnapshot = OmniAudioSnapshot(volume: 0.5, isMuted: false)
    private var accumulatedScrollDelta: Double = 0.0
    /// 默认步进按每格 10% 计算（支持用户在设置中调节 1%~20% 步进比例）。
    public static let defaultStepScalar: Double = 0.10
    /// 触控板连续滚动累计多少点才算一格。机械滚轮每个刻度直接算一格。
    public static let preciseScrollPointsPerStep: Double = 6.0

    /// 把设置里的百分比步长收成 1%~20%，再换成 0~1 音量标量。
    public static func clampedStepScalar(percent: Int) -> Double {
        Double(max(1, min(20, percent))) / 100.0
    }

    public init() {}

    public nonisolated func stateStream() -> AsyncStream<OmniAudioSnapshot> {
        AsyncStream { continuation in
            Task {
                let stream = await broadcaster.makeStream()
                for await item in stream {
                    continuation.yield(item)
                }
                continuation.finish()
            }
        }
    }

    public func activate(demand: OmniDemandLevel) async {
        _ = await broadcaster.advanceGeneration()
        if let hw = OmniSystemAudioBridge.readCurrentHardwareAudio() {
            currentSnapshot = hw
            _ = await broadcaster.yield(hw)
        }
    }

    public func deactivate() async {
        _ = await broadcaster.advanceGeneration()
    }

    public func syncFromHardware() async -> OmniAudioSnapshot {
        if let hw = OmniSystemAudioBridge.readCurrentHardwareAudio() {
            currentSnapshot = hw
            _ = await broadcaster.yield(hw)
        }
        return currentSnapshot
    }

    /// 处理 CoreAudio 属性监听回调或外部音量写入
    @discardableResult
    public func updateAudioState(
        volume: Double,
        isMuted: Bool,
        outputDeviceName: String? = nil,
        isBluetoothOutput: Bool? = nil,
        writeToHardware: Bool = false
    ) async -> OmniAudioSnapshot {
        let clamped = max(0.0, min(1.0, volume))
        if writeToHardware {
            OmniSystemAudioBridge.writeHardwareVolume(clamped, muted: isMuted)
        }
        let next = OmniAudioSnapshot(
            volume: clamped,
            isMuted: isMuted,
            outputDeviceName: outputDeviceName ?? currentSnapshot.outputDeviceName,
            isBluetoothOutput: isBluetoothOutput ?? currentSnapshot.isBluetoothOutput
        )
        currentSnapshot = next
        _ = await broadcaster.yield(next)
        return next
    }

    /// 处理状态栏微件悬停滚轮事件（兼容触控板高精度连续滚动阈值累积与鼠标离散滚轮）
    @discardableResult
    public func applyScrollWheelDelta(
        scrollingDeltaY: Double,
        hasPreciseScrollingDeltas: Bool,
        writeToHardware: Bool = false,
        stepScalar: Double = OmniAudioProvider.defaultStepScalar
    ) async -> OmniAudioSnapshot {
        let steps: Int
        if hasPreciseScrollingDeltas {
            // 触控板连续滚动：每累积 6.0pt 才算一格，避免手指轻触就大幅跳变。
            accumulatedScrollDelta += scrollingDeltaY
            let threshold = Self.preciseScrollPointsPerStep
            steps = Int(accumulatedScrollDelta / threshold)
            if steps != 0 {
                accumulatedScrollDelta -= Double(steps) * threshold
            }
        } else {
            // 机械滚轮：一个刻度就是一格，格的大小由 stepScalar 决定。
            steps = scrollingDeltaY > 0 ? 1 : (scrollingDeltaY < 0 ? -1 : 0)
        }

        guard steps != 0 else { return currentSnapshot }
        let step = min(0.20, max(0.01, stepScalar))
        let newVolume = max(0.0, min(1.0, currentSnapshot.volume + Double(steps) * step))
        let newMuted = newVolume <= 0.0001
        return await updateAudioState(
            volume: newVolume,
            isMuted: newMuted,
            writeToHardware: writeToHardware
        )
    }
}
