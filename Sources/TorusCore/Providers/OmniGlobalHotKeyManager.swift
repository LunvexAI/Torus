import Foundation
#if canImport(Carbon) && os(macOS)
import Carbon
#endif
#if canImport(AppKit) && os(macOS)
import AppKit
#endif

/// 全局快捷键动作枚举
public enum OmniHotKeyAction: String, CaseIterable, Sendable, Equatable, Hashable, Codable {
    case togglePanel
    case toggleAwake
    case toggleMicMute
    case toggleClipboard
    case captureRegionToPin
    case captureRegionToOCR

    public var numericID: UInt32 {
        switch self {
        case .togglePanel: return 1
        case .toggleAwake: return 2
        case .toggleMicMute: return 3
        case .toggleClipboard: return 4
        case .captureRegionToPin: return 5
        case .captureRegionToOCR: return 6
        }
    }

    public init?(numericID: UInt32) {
        switch numericID {
        case 1: self = .togglePanel
        case 2: self = .toggleAwake
        case 3: self = .toggleMicMute
        case 4: self = .toggleClipboard
        case 5: self = .captureRegionToPin
        case 6: self = .captureRegionToOCR
        default: return nil
        }
    }
}

/// 跨进程可持久化的快捷键组合（Carbon keyCode + 修饰键掩码）
public struct OmniHotKeyCombo: Sendable, Equatable, Hashable, Codable {
    public var keyCode: UInt32
    /// Carbon modifier flags (cmdKey = 256, shiftKey = 512, optionKey = 2048, controlKey = 4096)
    public var modifiers: UInt32

    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public var isValid: Bool {
        modifiers != 0
    }

    /// 供设置面板展示的快捷键组合文本（如 ⌥⌘O）
    public var displayString: String {
        var parts = ""
        if (modifiers & Self.controlMask) != 0 { parts += "⌃" }
        if (modifiers & Self.optionMask) != 0 { parts += "⌥" }
        if (modifiers & Self.shiftMask) != 0 { parts += "⇧" }
        if (modifiers & Self.commandMask) != 0 { parts += "⌘" }
        parts += Self.keyLabel(for: keyCode)
        return parts
    }

    public static let commandMask: UInt32 = 1 << 8   // cmdKey
    public static let shiftMask: UInt32 = 1 << 9     // shiftKey
    public static let optionMask: UInt32 = 1 << 11   // optionKey
    public static let controlMask: UInt32 = 1 << 12  // controlKey

    #if canImport(AppKit) && os(macOS)
    public static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var mask: UInt32 = 0
        if flags.contains(.command) { mask |= commandMask }
        if flags.contains(.shift) { mask |= shiftMask }
        if flags.contains(.option) { mask |= optionMask }
        if flags.contains(.control) { mask |= controlMask }
        return mask
    }
    #endif

    public static func keyLabel(for keyCode: UInt32) -> String {
        let table: [UInt32: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
            11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
            18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7",
            27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P",
            36: "Return", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",",
            44: "/", 45: "N", 46: "M", 47: ".", 48: "Tab", 49: "Space", 50: "`", 51: "Delete",
            53: "Esc", 96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9",
            103: "F11", 109: "F10", 111: "F12", 118: "F4", 120: "F2", 122: "F1",
            123: "←", 124: "→", 125: "↓", 126: "↑"
        ]
        return table[keyCode] ?? "Key(\(keyCode))"
    }
}

#if canImport(Carbon) && os(macOS)
private let omniHotKeySignature: OSType = 0x4F4D4E49 // "OMNI"

private func omniCarbonHotKeyHandler(
    nextHandler: EventHandlerCallRef?,
    event: EventRef?,
    userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event else { return OSStatus(eventNotHandledErr) }
    var hkID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hkID
    )
    guard status == noErr, hkID.signature == omniHotKeySignature else {
        return OSStatus(eventNotHandledErr)
    }
    let rawID = hkID.id
    Task { @MainActor in
        OmniGlobalHotKeyManager.shared.handleHotKeyID(rawID)
    }
    return noErr
}
#endif

/// 全局快捷键管理器（基于 Carbon RegisterEventHotKey，无需辅助功能权限即可响应系统任意前台状态）
@MainActor
public final class OmniGlobalHotKeyManager {
    public static let shared = OmniGlobalHotKeyManager()

    public var onActionTriggered: (@MainActor (OmniHotKeyAction) -> Void)?

    #if canImport(Carbon) && os(macOS)
    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [OmniHotKeyAction: EventHotKeyRef] = [:]
    #endif
    private var registeredCombos: [OmniHotKeyAction: OmniHotKeyCombo] = [:]

    private init() {}

    /// 注册或更新指定动作的全局快捷键；若传 nil 则注销该动作热键。
    /// 失败（如热键已被系统或其他 App 占用）诚实返回 false 并保持未注册状态，不伪造成功。
    @discardableResult
    public func register(combo: OmniHotKeyCombo?, for action: OmniHotKeyAction) -> Bool {
        unregister(action)
        guard let combo, combo.isValid else {
            return true
        }
        #if canImport(Carbon) && os(macOS)
        installHandlerIfNeeded()
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: omniHotKeySignature, id: action.numericID)
        let status = RegisterEventHotKey(
            combo.keyCode,
            combo.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        guard status == noErr, let ref else {
            return false
        }
        hotKeyRefs[action] = ref
        registeredCombos[action] = combo
        return true
        #else
        registeredCombos[action] = combo
        return false
        #endif
    }

    public func unregister(_ action: OmniHotKeyAction) {
        #if canImport(Carbon) && os(macOS)
        if let ref = hotKeyRefs.removeValue(forKey: action) {
            UnregisterEventHotKey(ref)
        }
        #endif
        registeredCombos.removeValue(forKey: action)
    }

    public func unregisterAll() {
        for action in OmniHotKeyAction.allCases {
            unregister(action)
        }
    }

    public func combo(for action: OmniHotKeyAction) -> OmniHotKeyCombo? {
        registeredCombos[action]
    }

    fileprivate func handleHotKeyID(_ numericID: UInt32) {
        guard let action = OmniHotKeyAction(numericID: numericID) else { return }
        onActionTriggered?(action)
    }

    #if canImport(Carbon) && os(macOS)
    private func installHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(
            GetApplicationEventTarget(),
            omniCarbonHotKeyHandler,
            1,
            &eventSpec,
            nil,
            &eventHandlerRef
        )
    }
    #endif
}
