import Foundation
#if canImport(CoreAudio) && canImport(AudioToolbox)
import CoreAudio
import AudioToolbox
#endif
#if canImport(CoreMediaIO)
import CoreMediaIO
#endif

/// 麦克风与摄像头实时硬件占用隐私状态
public struct OmniPrivacyHardwareState: Sendable, Equatable, Hashable {
    public var isMicrophoneInUse: Bool
    public var isCameraInUse: Bool
    public var activeMicrophoneName: String?
    public var activeCameraName: String?

    public init(
        isMicrophoneInUse: Bool = false,
        isCameraInUse: Bool = false,
        activeMicrophoneName: String? = nil,
        activeCameraName: String? = nil
    ) {
        self.isMicrophoneInUse = isMicrophoneInUse
        self.isCameraInUse = isCameraInUse
        self.activeMicrophoneName = activeMicrophoneName
        self.activeCameraName = activeCameraName
    }

    public var isAnyActive: Bool {
        isMicrophoneInUse || isCameraInUse
    }
}

/// 零轮询隐私硬件监听器：基于 CoreAudio 与 CoreMediaIO 事件监听回调检测麦克风/摄像头实时占用状态
public final class OmniPrivacyIndicatorMonitor: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.torus.privacy-indicator-monitor", qos: .utility)
    private var isStarted = false
    private var onChangeHandler: (@MainActor @Sendable (OmniPrivacyHardwareState) -> Void)?
    private var lastPublishedState = OmniPrivacyHardwareState()

    #if canImport(CoreAudio) && os(macOS)
    private var trackedAudioDeviceIDs: [AudioDeviceID] = []
    private var audioSystemBlock: AudioObjectPropertyListenerBlock?
    private var audioDeviceBlock: AudioObjectPropertyListenerBlock?
    #endif

    #if canImport(CoreMediaIO) && os(macOS)
    private var trackedCameraDeviceIDs: [CMIODeviceID] = []
    private var cameraSystemBlock: CMIOObjectPropertyListenerBlock?
    private var cameraDeviceBlock: CMIOObjectPropertyListenerBlock?
    #endif

    public init() {}

    deinit {
        stop()
    }

    public func start(onChange: @escaping @MainActor @Sendable (OmniPrivacyHardwareState) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            self.onChangeHandler = onChange
            if !self.isStarted {
                self.isStarted = true
                self.installSystemListeners()
                self.reinstallDeviceListeners()
            }
            self.evaluateAndPublishCurrentState(force: true)
        }
    }

    public func refreshNow() {
        queue.async { [weak self] in
            guard let self, self.isStarted else { return }
            self.evaluateAndPublishCurrentState(force: false)
        }
    }

    public func stop() {
        queue.sync {
            guard self.isStarted else { return }
            self.isStarted = false
            self.removeDeviceListeners()
            self.removeSystemListeners()
            self.onChangeHandler = nil
        }
    }

    private func evaluateAndPublishCurrentState(force: Bool) {
        let next = Self.sampleCurrentHardwareState()
        guard force || next != lastPublishedState else { return }
        lastPublishedState = next
        guard let handler = onChangeHandler else { return }
        Task { @MainActor in
            handler(next)
        }
    }

    public static func sampleCurrentHardwareState() -> OmniPrivacyHardwareState {
        let mic = sampleRunningMicrophone()
        let cam = sampleRunningCamera()
        return OmniPrivacyHardwareState(
            isMicrophoneInUse: mic.inUse,
            isCameraInUse: cam.inUse,
            activeMicrophoneName: mic.name,
            activeCameraName: cam.name
        )
    }

    // MARK: - CoreAudio 麦克风状态探测与事件监听

    private static func sampleRunningMicrophone() -> (inUse: Bool, name: String?) {
        #if canImport(CoreAudio) && os(macOS)
        for deviceID in enumerateInputAudioDevices() {
            if readAudioUInt32(id: deviceID, selector: kAudioDevicePropertyDeviceIsRunningSomewhere, scope: kAudioObjectPropertyScopeGlobal) != 0 {
                let name = readAudioString(id: deviceID, selector: kAudioObjectPropertyName)
                return (true, name)
            }
        }
        #endif
        return (false, nil)
    }

    // MARK: - CoreMediaIO 摄像头状态探测与事件监听

    private static func sampleRunningCamera() -> (inUse: Bool, name: String?) {
        #if canImport(CoreMediaIO) && os(macOS)
        for deviceID in enumerateCameraDevices() {
            if readCMIOUInt32(id: deviceID, selector: UInt32(kCMIODevicePropertyDeviceIsRunningSomewhere)) != 0 {
                let name = readCMIOString(id: deviceID, selector: UInt32(kCMIOObjectPropertyName))
                return (true, name)
            }
        }
        #endif
        return (false, nil)
    }

    private func installSystemListeners() {
        #if canImport(CoreAudio) && os(macOS)
        let sysObj = AudioObjectID(kAudioObjectSystemObject)
        var audioDevicesAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let audioBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.isStarted else { return }
            self.reinstallAudioDeviceListeners()
            self.evaluateAndPublishCurrentState(force: false)
        }
        audioSystemBlock = audioBlock
        AudioObjectAddPropertyListenerBlock(sysObj, &audioDevicesAddr, queue, audioBlock)
        #endif

        #if canImport(CoreMediaIO) && os(macOS)
        let cmioSys = CMIOObjectID(kCMIOObjectSystemObject)
        var camDevicesAddr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        let camBlock: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.isStarted else { return }
            self.reinstallCameraDeviceListeners()
            self.evaluateAndPublishCurrentState(force: false)
        }
        cameraSystemBlock = camBlock
        CMIOObjectAddPropertyListenerBlock(cmioSys, &camDevicesAddr, queue, camBlock)
        #endif
    }

    private func removeSystemListeners() {
        #if canImport(CoreAudio) && os(macOS)
        if let block = audioSystemBlock {
            let sysObj = AudioObjectID(kAudioObjectSystemObject)
            var audioDevicesAddr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDevices,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(sysObj, &audioDevicesAddr, queue, block)
            audioSystemBlock = nil
        }
        #endif

        #if canImport(CoreMediaIO) && os(macOS)
        if let block = cameraSystemBlock {
            let cmioSys = CMIOObjectID(kCMIOObjectSystemObject)
            var camDevicesAddr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            CMIOObjectRemovePropertyListenerBlock(cmioSys, &camDevicesAddr, queue, block)
            cameraSystemBlock = nil
        }
        #endif
    }

    private func reinstallDeviceListeners() {
        reinstallAudioDeviceListeners()
        reinstallCameraDeviceListeners()
    }

    private func removeDeviceListeners() {
        removeAudioDeviceListeners()
        removeCameraDeviceListeners()
    }

    private func reinstallAudioDeviceListeners() {
        #if canImport(CoreAudio) && os(macOS)
        removeAudioDeviceListeners()
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.isStarted else { return }
            self.evaluateAndPublishCurrentState(force: false)
        }
        audioDeviceBlock = block
        var runningAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let devices = Self.enumerateInputAudioDevices()
        trackedAudioDeviceIDs = devices
        for id in devices {
            AudioObjectAddPropertyListenerBlock(id, &runningAddr, queue, block)
        }
        #endif
    }

    private func removeAudioDeviceListeners() {
        #if canImport(CoreAudio) && os(macOS)
        guard let block = audioDeviceBlock else { return }
        var runningAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        for id in trackedAudioDeviceIDs {
            AudioObjectRemovePropertyListenerBlock(id, &runningAddr, queue, block)
        }
        trackedAudioDeviceIDs.removeAll()
        audioDeviceBlock = nil
        #endif
    }

    private func reinstallCameraDeviceListeners() {
        #if canImport(CoreMediaIO) && os(macOS)
        removeCameraDeviceListeners()
        let block: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self, self.isStarted else { return }
            self.evaluateAndPublishCurrentState(force: false)
        }
        cameraDeviceBlock = block
        var runningAddr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        let devices = Self.enumerateCameraDevices()
        trackedCameraDeviceIDs = devices
        for id in devices {
            CMIOObjectAddPropertyListenerBlock(id, &runningAddr, queue, block)
        }
        #endif
    }

    private func removeCameraDeviceListeners() {
        #if canImport(CoreMediaIO) && os(macOS)
        guard let block = cameraDeviceBlock else { return }
        var runningAddr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        for id in trackedCameraDeviceIDs {
            CMIOObjectRemovePropertyListenerBlock(id, &runningAddr, queue, block)
        }
        trackedCameraDeviceIDs.removeAll()
        cameraDeviceBlock = nil
        #endif
    }

    #if canImport(CoreAudio) && os(macOS)
    private static func enumerateInputAudioDevices() -> [AudioDeviceID] {
        let sysObj = AudioObjectID(kAudioObjectSystemObject)
        var devAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(sysObj, &devAddr, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return []
        }
        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var ids = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(sysObj, &devAddr, 0, nil, &dataSize, &ids) == noErr else {
            return []
        }
        return ids.filter { id in
            var streamAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioObjectPropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamSize: UInt32 = 0
            return AudioObjectGetPropertyDataSize(id, &streamAddr, 0, nil, &streamSize) == noErr && streamSize > 0
        }
    }

    private static func readAudioUInt32(id: AudioObjectID, selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope) -> UInt32 {
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr else { return 0 }
        return value
    }

    private static func readAudioString(id: AudioObjectID, selector: AudioObjectPropertySelector) -> String? {
        var addr = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &cfStr) == noErr,
              let cfStr else { return nil }
        return cfStr.takeRetainedValue() as String
    }
    #endif

    #if canImport(CoreMediaIO) && os(macOS)
    private static func enumerateCameraDevices() -> [CMIODeviceID] {
        let sysObj = CMIOObjectID(kCMIOObjectSystemObject)
        var addr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var dataSize: UInt32 = 0
        var dataUsed: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(sysObj, &addr, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return []
        }
        let count = Int(dataSize) / MemoryLayout<CMIODeviceID>.size
        var ids = [CMIODeviceID](repeating: 0, count: count)
        guard CMIOObjectGetPropertyData(sysObj, &addr, 0, nil, dataSize, &dataUsed, &ids) == noErr else {
            return []
        }
        return ids
    }

    private static func readCMIOUInt32(id: CMIODeviceID, selector: UInt32) -> UInt32 {
        var addr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(selector),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        guard CMIOObjectHasProperty(id, &addr) else { return 0 }
        var value: UInt32 = 0
        var dataUsed: UInt32 = 0
        guard CMIOObjectGetPropertyData(id, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &dataUsed, &value) == noErr else {
            return 0
        }
        return value
    }

    private static func readCMIOString(id: CMIODeviceID, selector: UInt32) -> String? {
        var addr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(selector),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        guard CMIOObjectHasProperty(id, &addr) else { return nil }
        var cfStr: Unmanaged<CFString>?
        var dataUsed: UInt32 = 0
        guard CMIOObjectGetPropertyData(id, &addr, 0, nil, UInt32(MemoryLayout<Unmanaged<CFString>?>.size), &dataUsed, &cfStr) == noErr,
              let cfStr else {
            return nil
        }
        return cfStr.takeRetainedValue() as String
    }
    #endif
}
