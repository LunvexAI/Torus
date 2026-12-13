import Foundation
#if canImport(Darwin)
import Darwin
#endif
#if canImport(CoreAudio) && canImport(AudioToolbox)
import CoreAudio
import AudioToolbox
#endif

/// CoreAudio 活跃音频输出进程纯值快照
public struct OmniActiveAudioProcess: Sendable, Equatable, Hashable {
    public let pid: pid_t
    public let bundleID: String
    public let isRunningOutput: Bool

    public init(pid: pid_t, bundleID: String, isRunningOutput: Bool) {
        self.pid = pid
        self.bundleID = bundleID
        self.isRunningOutput = isRunningOutput
    }
}

// MARK: - CoreAudio 全部输出设备、麦克风输入设备与 AirPods 降噪切换 (`lstm`/`lsms`)
extension OmniSystemHardwareBridge {
    public static func enumerateAudioDevices() -> (
        outputs: [OmniAudioOutputDevice],
        inputs: [OmniAudioInputDevice],
        inputVolume: Double,
        inputMuted: Bool,
        currentInputName: String,
        isInputInUse: Bool
    ) {
        #if canImport(CoreAudio) && canImport(AudioToolbox) && os(macOS)
        let defaultInputFallback = "Built-in Microphone"
        let sysObj = AudioObjectID(kAudioObjectSystemObject)
        let defaultOut = readDefaultDevice(selector: kAudioHardwarePropertyDefaultOutputDevice) ?? AudioObjectID(kAudioObjectUnknown)
        let defaultIn = readDefaultDevice(selector: kAudioHardwarePropertyDefaultInputDevice) ?? AudioObjectID(kAudioObjectUnknown)

        var devAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(sysObj, &devAddr, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return ([], [], 0.75, false, defaultInputFallback, false)
        }
        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var deviceIDs = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(sysObj, &devAddr, 0, nil, &dataSize, &deviceIDs) == noErr else {
            return ([], [], 0.75, false, defaultInputFallback, false)
        }

        var outputs: [OmniAudioOutputDevice] = []
        var inputs: [OmniAudioInputDevice] = []
        var currentInVol: Double = 0.75
        var currentInMuted = false
        var currentInName = defaultInputFallback
        var anyInputRunning = false

        for id in deviceIDs {
            let name = readDeviceString(id: id, selector: kAudioObjectPropertyName) ?? "Audio Device #\(id)"
            let uid = readDeviceString(id: id, selector: kAudioDevicePropertyDeviceUID) ?? "\(id)"
            let transport = readDeviceUInt32(id: id, selector: kAudioDevicePropertyTransportType, scope: kAudioObjectPropertyScopeGlobal) ?? 0
            let isBT = (transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE || name.lowercased().contains("airpods") || name.lowercased().contains("edifier") || name.lowercased().contains("beats"))
            let isDisp = (transport == kAudioDeviceTransportTypeDisplayPort || transport == kAudioDeviceTransportTypeHDMI)

            if hasStreams(id: id, scope: kAudioObjectPropertyScopeOutput) {
                let vol = readDeviceVolume(id: id, scope: kAudioObjectPropertyScopeOutput) ?? 0.5
                var (curMode, supModes) = readListeningMode(deviceID: id)
                if supModes.isEmpty && isBT {
                    let brand = OmniHeadphoneBrand.detect(deviceName: name)
                    if brand.supportsRFCOMMListeningMode {
                        supModes = brand.supportedListeningModes
                    }
                }
                outputs.append(
                    OmniAudioOutputDevice(
                        id: id,
                        uid: uid,
                        name: name,
                        isCurrent: id == defaultOut,
                        volume: vol,
                        isBluetooth: isBT,
                        isDisplayOutput: isDisp,
                        currentListeningMode: curMode,
                        supportedListeningModes: supModes
                    )
                )
            }

            if hasStreams(id: id, scope: kAudioObjectPropertyScopeInput) {
                let isCurrIn = (id == defaultIn)
                if let runningVal = readDeviceUInt32(
                    id: id,
                    selector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                    scope: kAudioObjectPropertyScopeGlobal
                ), runningVal != 0 {
                    anyInputRunning = true
                }
                if isCurrIn {
                    currentInName = name
                    currentInVol = readDeviceVolume(id: id, scope: kAudioObjectPropertyScopeInput) ?? 0.75
                    currentInMuted = readDeviceMuted(id: id, scope: kAudioObjectPropertyScopeInput) || currentInVol <= 0.0001
                }
                inputs.append(
                    OmniAudioInputDevice(
                        id: id,
                        uid: uid,
                        name: name,
                        isCurrent: isCurrIn
                    )
                )
            }
        }

        outputs.sort { lhs, rhs in
            if lhs.isCurrent != rhs.isCurrent { return lhs.isCurrent }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
        inputs.sort { lhs, rhs in
            if lhs.isCurrent != rhs.isCurrent { return lhs.isCurrent }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }

        return (outputs, inputs, currentInVol, currentInMuted, currentInName, anyInputRunning)
        #else
        return ([], [], 0.75, false, "Built-in Microphone", false)
        #endif
    }

    /// 枚举当前系统正在输出音频的 CoreAudio 进程列表（macOS 14.2+ 公开 HAL 属性；低版本返回空数组）
    public static func enumerateActiveAudioOutputProcesses() -> [OmniActiveAudioProcess] {
        #if canImport(CoreAudio) && os(macOS)
        if #available(macOS 14.2, *) {
            let sysObj = AudioObjectID(kAudioObjectSystemObject)
            var listAddr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyProcessObjectList,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            guard AudioObjectHasProperty(sysObj, &listAddr) else { return [] }
            var dataSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(sysObj, &listAddr, 0, nil, &dataSize) == noErr,
                  dataSize > 0 else {
                return []
            }
            let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
            var procObjectIDs = [AudioObjectID](repeating: 0, count: count)
            guard AudioObjectGetPropertyData(sysObj, &listAddr, 0, nil, &dataSize, &procObjectIDs) == noErr else {
                return []
            }

            var results: [OmniActiveAudioProcess] = []
            results.reserveCapacity(procObjectIDs.count)

            for procObjID in procObjectIDs {
                let runningOutput = readDeviceUInt32(
                    id: procObjID,
                    selector: kAudioProcessPropertyIsRunningOutput,
                    scope: kAudioObjectPropertyScopeGlobal
                ) ?? 0
                guard runningOutput != 0 else { continue }

                guard let pid = readProcessPID(id: procObjID), pid > 0 else { continue }
                let bundleID = readDeviceString(id: procObjID, selector: kAudioProcessPropertyBundleID) ?? ""
                results.append(
                    OmniActiveAudioProcess(
                        pid: pid,
                        bundleID: bundleID,
                        isRunningOutput: true
                    )
                )
            }
            return results
        }
        #endif
        return []
    }

    /// 读取指定进程的父进程 PID（用于将 Chromium Helper / WebContent 等子进程归属至宿主应用）
    public static func parentProcessID(of pid: pid_t) -> pid_t? {
        #if canImport(Darwin) && os(macOS)
        guard pid > 1 else { return nil }
        var bsdInfo = proc_bsdinfo()
        let expectedSize = Int32(MemoryLayout<proc_bsdinfo>.stride)
        let bytesRead = Darwin.proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, expectedSize)
        guard bytesRead == expectedSize else { return nil }
        let ppid = pid_t(bsdInfo.pbi_ppid)
        return ppid > 0 ? ppid : nil
        #else
        return nil
        #endif
    }

    @discardableResult
    public static func selectOutputDevice(id: UInt32) -> Bool {
        #if canImport(CoreAudio) && os(macOS)
        var devID = AudioObjectID(id)
        let size = UInt32(MemoryLayout<AudioObjectID>.size)
        var outAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &outAddr, 0, nil, size, &devID)
        var sfxAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &sfxAddr, 0, nil, size, &devID)
        return status == noErr
        #else
        return false
        #endif
    }

    @discardableResult
    public static func selectInputDevice(id: UInt32) -> Bool {
        #if canImport(CoreAudio) && os(macOS)
        var devID = AudioObjectID(id)
        let size = UInt32(MemoryLayout<AudioObjectID>.size)
        var inAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        return AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &inAddr, 0, nil, size, &devID) == noErr
        #else
        return false
        #endif
    }

    public static func setInputVolume(_ volume: Double, muted: Bool? = nil) {
        #if canImport(CoreAudio) && canImport(AudioToolbox) && os(macOS)
        guard let id = readDefaultDevice(selector: kAudioHardwarePropertyDefaultInputDevice) else { return }
        var wroteHardwareMute = false
        if let muted {
            var muteVal: UInt32 = muted ? 1 : 0
            let muteSize = UInt32(MemoryLayout<UInt32>.size)
            for ch: UInt32 in [0, 1, 2] {
                var mAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyMute,
                    mScope: kAudioDevicePropertyScopeInput,
                    mElement: ch
                )
                var isSettable: DarwinBoolean = false
                if AudioObjectHasProperty(id, &mAddr),
                   AudioObjectIsPropertySettable(id, &mAddr, &isSettable) == noErr,
                   isSettable.boolValue {
                    if AudioObjectSetPropertyData(id, &mAddr, 0, nil, muteSize, &muteVal) == noErr {
                        wroteHardwareMute = true
                    }
                }
            }
        }
        var effectiveVol = max(0.0, min(1.0, volume))
        if muted == true && !wroteHardwareMute {
            effectiveVol = 0.0
        }
        var floatVol = Float32(effectiveVol)
        let volSize = UInt32(MemoryLayout<Float32>.size)
        var vAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(id, &vAddr) {
            _ = AudioObjectSetPropertyData(id, &vAddr, 0, nil, volSize, &floatVol)
        }
        for ch: UInt32 in [0, 1, 2] {
            var chAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: ch
            )
            if AudioObjectHasProperty(id, &chAddr) {
                _ = AudioObjectSetPropertyData(id, &chAddr, 0, nil, volSize, &floatVol)
            }
        }
        #endif
    }

    /// 切换耳机降噪/通透/自适应/关闭模式（优先 CoreAudio HAL `lstm`，非 Apple 设备回落多品牌 IOBluetooth RFCOMM 私有协议）
    @discardableResult
    public static func setBluetoothListeningMode(
        deviceID: UInt32,
        deviceName: String? = nil,
        deviceAddress: String? = nil,
        mode: OmniPeripheralInfo.ListeningMode
    ) -> Bool {
        #if canImport(CoreAudio) && os(macOS)
        let rawMode: UInt32 = {
            switch mode {
            case .off: return 1
            case .noiseCancellation: return 2
            case .transparency: return 3
            case .adaptive: return 4
            }
        }()
        var addr = AudioObjectPropertyAddress(
            mSelector: 0x6C73_746D, // 'lstm'
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let id = AudioObjectID(deviceID)
        if AudioObjectHasProperty(id, &addr) {
            var val = rawMode
            if AudioObjectSetPropertyData(id, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &val) == noErr {
                return true
            }
        }
        let resolvedName = deviceName ?? readDeviceString(id: id, selector: kAudioObjectPropertyName)
        if let resolvedName,
           OmniHeadphoneBrand.detect(deviceName: resolvedName).supportsRFCOMMListeningMode {
            return OmniBluetoothRFCOMMListeningModeController.sendListeningMode(
                deviceName: resolvedName,
                preferredAddress: deviceAddress,
                mode: mode
            )
        }
        return false
        #else
        return false
        #endif
    }

    #if canImport(CoreAudio) && canImport(AudioToolbox) && os(macOS)
    private static func readDefaultDevice(selector: AudioObjectPropertySelector) -> AudioObjectID? {
        var devID = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &devID) == noErr,
              devID != kAudioObjectUnknown else {
            return nil
        }
        return devID
    }

    private static func hasStreams(id: AudioObjectID, scope: AudioObjectPropertyScope) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size) == noErr && size >= UInt32(MemoryLayout<AudioStreamID>.size)
    }

    private static func readProcessPID(id: AudioObjectID) -> pid_t? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyPID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(id, &addr) else { return nil }
        var pid: pid_t = 0
        var size = UInt32(MemoryLayout<pid_t>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &pid) == noErr else { return nil }
        return pid
    }

    private static func readDeviceString(id: AudioObjectID, selector: AudioObjectPropertySelector) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(id, &addr) else { return nil }
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &cfStr) == noErr,
              let val = cfStr?.takeRetainedValue() else {
            return nil
        }
        return val as String
    }

    private static func readDeviceUInt32(
        id: AudioObjectID,
        selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope
    ) -> UInt32? {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(id, &addr) else { return nil }
        var val: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &val) == noErr else { return nil }
        return val
    }

    private static func readDeviceVolume(id: AudioObjectID, scope: AudioObjectPropertyScope) -> Double? {
        var vAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var val: Float32 = 0.5
        var size = UInt32(MemoryLayout<Float32>.size)
        if AudioObjectHasProperty(id, &vAddr),
           AudioObjectGetPropertyData(id, &vAddr, 0, nil, &size, &val) == noErr {
            return Double(max(0.0, min(1.0, val)))
        }
        for ch: UInt32 in [0, 1, 2] {
            var chAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: scope,
                mElement: ch
            )
            if AudioObjectHasProperty(id, &chAddr),
               AudioObjectGetPropertyData(id, &chAddr, 0, nil, &size, &val) == noErr {
                return Double(max(0.0, min(1.0, val)))
            }
        }
        return nil
    }

    private static func readDeviceMuted(id: AudioObjectID, scope: AudioObjectPropertyScope) -> Bool {
        for ch: UInt32 in [0, 1, 2] {
            var mAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: scope,
                mElement: ch
            )
            var val: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectHasProperty(id, &mAddr),
               AudioObjectGetPropertyData(id, &mAddr, 0, nil, &size, &val) == noErr {
                return val != 0
            }
        }
        return false
    }

    private static func readListeningMode(
        deviceID: AudioObjectID
    ) -> (OmniPeripheralInfo.ListeningMode?, [OmniPeripheralInfo.ListeningMode]) {
        guard let rawMode = readDeviceUInt32(id: deviceID, selector: 0x6C73_746D, scope: kAudioObjectPropertyScopeGlobal),
              let mask = readDeviceUInt32(id: deviceID, selector: 0x6C73_6D73, scope: kAudioObjectPropertyScopeGlobal) else {
            return (nil, [])
        }
        var modes: [OmniPeripheralInfo.ListeningMode] = []
        if (mask & (1 << 0)) != 0 { modes.append(.noiseCancellation) }
        if (mask & (1 << 1)) != 0 { modes.append(.transparency) }
        if (mask & (1 << 2)) != 0 { modes.append(.adaptive) }
        let current: OmniPeripheralInfo.ListeningMode? = {
            switch rawMode {
            case 1: return .off
            case 2: return .noiseCancellation
            case 3: return .transparency
            case 4: return .adaptive
            default: return nil
            }
        }()
        return (current, modes)
    }
    #endif
}
