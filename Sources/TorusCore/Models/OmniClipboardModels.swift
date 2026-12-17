import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(AppKit)
import AppKit
#endif
#if canImport(CryptoKit)
import CryptoKit
#endif

/// 剪贴板历史条目内容类型
public enum OmniClipboardContentKind: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case text
    case link
    case image
    case file

    public var id: String { rawValue }
}

/// 剪贴板检索模式（混合 / 精确 / 模糊 / 正则）
public enum OmniClipboardSearchMode: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case mixed
    case exact
    case fuzzy
    case regexp

    public var id: String { rawValue }
}

/// 剪贴板浮窗内部分类过滤栏
public enum OmniClipboardCategoryFilter: String, CaseIterable, Identifiable, Sendable, Hashable {
    case all
    case pinned
    case text
    case image
    case file
    case link
    case snippets

    public var id: String { rawValue }
}

/// 剪贴板非置顶条目排序方式
public enum OmniClipboardSortOrder: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case lastCopiedAt
    case firstCopiedAt
    case numberOfCopies

    public var id: String { rawValue }
}

/// 剪贴板浮窗弹出位置模式
public enum OmniClipboardPopupPosition: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case cursor
    case statusItem
    case window
    case center
    case lastPosition

    public var id: String { rawValue }
}

/// 置顶条目在历史列表中的展示位置
public enum OmniClipboardPinsPosition: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case top
    case bottom

    public var id: String { rawValue }
}

/// 浮窗搜索框显示策略
public enum OmniClipboardSearchVisibility: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case always
    case duringSearch
    case hidden

    public var id: String { rawValue }
}

/// 搜索命中关键词视觉高亮样式
public enum OmniClipboardHighlightStyle: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case bold
    case color
    case italic
    case underline

    public var id: String { rawValue }
}

/// 菜单栏独立剪贴板胶囊图标样式
public enum OmniClipboardMenuIconStyle: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case board
    case scissors
    case paperclip

    public var id: String { rawValue }
}

/// 侧滑预览面板相对主列表的展开方向
public enum OmniSlideoutPlacement: String, Sendable, Equatable, Hashable, Codable {
    case left
    case right
}

/// 选定历史条目时的执行动作类型
public enum OmniClipboardAction: String, Sendable, Equatable, Hashable {
    case copy
    case paste
    case pasteWithoutFormatting
    case unknown
}

/// 独立于 AppKit 的跨层修饰键位掩码（用于动作映射与单测校验）
public struct OmniClipboardModifierMask: OptionSet, Sendable, Equatable, Hashable, Codable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static let command = OmniClipboardModifierMask(rawValue: 1 << 0)
    public static let option = OmniClipboardModifierMask(rawValue: 1 << 1)
    public static let shift = OmniClipboardModifierMask(rawValue: 1 << 2)
    public static let control = OmniClipboardModifierMask(rawValue: 1 << 3)

    public var displaySymbols: String {
        var result = ""
        if contains(.control) { result += "⌃" }
        if contains(.option) { result += "⌥" }
        if contains(.shift) { result += "⇧" }
        if contains(.command) { result += "⌘" }
        return result
    }

    #if canImport(AppKit)
    public init(nsFlags: NSEvent.ModifierFlags) {
        var mask: OmniClipboardModifierMask = []
        let clean = nsFlags.intersection(.deviceIndependentFlagsMask)
        if clean.contains(.command) { mask.insert(.command) }
        if clean.contains(.option) { mask.insert(.option) }
        if clean.contains(.shift) { mask.insert(.shift) }
        if clean.contains(.control) { mask.insert(.control) }
        self = mask
    }
    #endif
}

/// 剪贴板默认行为与修饰键互补解析器
public enum OmniClipboardActionResolver: Sendable {
    /// 根据按下的修饰键及「默认自动粘贴」「默认纯文本」偏好解析实际动作
    public static func resolveAction(
        modifiers: OmniClipboardModifierMask,
        pasteByDefault: Bool,
        removeFormattingByDefault: Bool
    ) -> OmniClipboardAction {
        let clean = modifiers.intersection([.command, .option, .shift, .control])
        if clean.isEmpty {
            if pasteByDefault {
                return removeFormattingByDefault ? .pasteWithoutFormatting : .paste
            }
            return .copy
        }

        switch (clean, pasteByDefault, removeFormattingByDefault) {
        case (.command, false, _):
            return .copy
        case (.command, true, false):
            return .paste
        case (.command, true, true):
            return .pasteWithoutFormatting
        case (.option, false, false):
            return .paste
        case (.option, false, true):
            return .pasteWithoutFormatting
        case (.option, true, _):
            return .copy
        case ([.option, .shift], false, false):
            return .pasteWithoutFormatting
        case ([.option, .shift], false, true):
            return .paste
        case ([.command, .shift], true, false):
            return .pasteWithoutFormatting
        case ([.command, .shift], true, true):
            return .paste
        default:
            return .unknown
        }
    }

    /// 计算某一目标动作当前对应的触发修饰键组合
    public static func modifierMask(
        for action: OmniClipboardAction,
        pasteByDefault: Bool,
        removeFormattingByDefault: Bool
    ) -> OmniClipboardModifierMask {
        switch (action, pasteByDefault, removeFormattingByDefault) {
        case (.copy, false, _):
            return .command
        case (.paste, true, false):
            return .command
        case (.pasteWithoutFormatting, true, true):
            return .command
        case (.paste, false, false):
            return .option
        case (.pasteWithoutFormatting, false, true):
            return .option
        case (.copy, true, _):
            return .option
        case (.pasteWithoutFormatting, false, false):
            return [.option, .shift]
        case (.paste, false, true):
            return [.option, .shift]
        case (.pasteWithoutFormatting, true, false):
            return [.command, .shift]
        case (.paste, true, true):
            return [.command, .shift]
        default:
            return []
        }
    }
}

/// 纯值 RGBA 颜色描述（用于 HEX 色值行首色块预览）
public struct OmniRGBAColor: Sendable, Equatable, Hashable, Codable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = max(0, min(1, red))
        self.green = max(0, min(1, green))
        self.blue = max(0, min(1, blue))
        self.alpha = max(0, min(1, alpha))
    }
}

/// 剪贴板色值互转格式器（HEX / RGB / HSL）
public enum OmniColorFormatConverter: Sendable {
    public static func hexString(from color: OmniRGBAColor) -> String {
        let r = Int((color.red * 255.0).rounded())
        let g = Int((color.green * 255.0).rounded())
        let b = Int((color.blue * 255.0).rounded())
        let a = Int((color.alpha * 255.0).rounded())
        if a < 255 {
            return String(format: "#%02X%02X%02X%02X", r, g, b, a)
        }
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    public static func rgbString(from color: OmniRGBAColor) -> String {
        let r = Int((color.red * 255.0).rounded())
        let g = Int((color.green * 255.0).rounded())
        let b = Int((color.blue * 255.0).rounded())
        if color.alpha < 0.999 {
            return String(format: "rgba(%d, %d, %d, %.2f)", r, g, b, color.alpha)
        }
        return "rgb(\(r), \(g), \(b))"
    }

    public static func hslString(from color: OmniRGBAColor) -> String {
        let r = color.red
        let g = color.green
        let b = color.blue
        let maxC = max(r, g, b)
        let minC = min(r, g, b)
        let delta = maxC - minC
        let l = (maxC + minC) / 2.0

        var h: Double = 0
        var s: Double = 0
        if delta > 1e-6 {
            s = delta / (1.0 - abs(2.0 * l - 1.0))
            if maxC == r {
                h = 60.0 * (((g - b) / delta).truncatingRemainder(dividingBy: 6.0))
            } else if maxC == g {
                h = 60.0 * (((b - r) / delta) + 2.0)
            } else {
                h = 60.0 * (((r - g) / delta) + 4.0)
            }
        }
        if h < 0 { h += 360.0 }
        let hDeg = Int(h.rounded()) % 360
        let sPct = Int((max(0, min(1, s)) * 100.0).rounded())
        let lPct = Int((max(0, min(1, l)) * 100.0).rounded())
        if color.alpha < 0.999 {
            return String(format: "hsla(%d, %d%%, %d%%, %.2f)", hDeg, sPct, lPct, color.alpha)
        }
        return "hsl(\(hDeg), \(sPct)%, \(lPct)%)"
    }
}

/// 单条剪贴板负载的原生 UTI 数据片段（对应数据库 payloads 表）
public struct OmniClipboardPayload: Sendable, Equatable, Hashable, Codable {
    public let type: String
    public let data: Data

    public init(type: String, data: Data) {
        self.type = type
        self.data = data
    }
}

/// 进行中的多选顺序粘贴队列快照
public struct OmniClipboardPasteStackSnapshot: Sendable, Equatable, Hashable {
    public let id: UUID
    public var entryIDs: [UUID]
    public let removeFormatting: Bool

    public init(id: UUID = UUID(), entryIDs: [UUID], removeFormatting: Bool = false) {
        self.id = id
        self.entryIDs = entryIDs
        self.removeFormatting = removeFormatting
    }
}

/// 剪贴板核心偏好全集（完全兼容历史离散字段的 JSON 解码回填）
public struct OmniClipboardPreferences: Sendable, Equatable, Hashable, Codable {
    public static let defaultWindowWidth: Double = 420.0
    public static let defaultWindowHeight: Double = 700.0
    public static let defaultPreviewWidth: Double = 360.0

    public static let defaultIgnoredAppBundleIDs: [String] = [
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.bitwarden.desktop",
        "org.keepassxc.keepassxc",
        "com.apple.passwords",
        "com.apple.keychainaccess"
    ]

    public static let defaultIgnoredPasteboardTypes: [String] = [
        "Pasteboard generator type",
        "com.agilebits.onepassword",
        "com.typeit4me.clipping",
        "de.petermaurer.TransientPasteboardType",
        "net.antelle.keeweb"
    ]

    // 1. 存储与排序
    public var saveFiles: Bool
    public var saveImages: Bool
    public var saveText: Bool
    public var historyLimit: Int                    // 1...999, 默认 200
    public var sortOrder: OmniClipboardSortOrder
    public var checkIntervalSeconds: Double         // 0.1...5.0, 默认 0.5

    // 2. 检索与粘贴行为
    public var searchMode: OmniClipboardSearchMode
    public var pasteByDefault: Bool
    public var removeFormattingByDefault: Bool
    public var playSoundOnCopy: Bool
    public var enablePasteStack: Bool               // 默认开启多选顺序粘贴栈

    // 3. 外观、弹出位置与侧滑预览
    public var popupPosition: OmniClipboardPopupPosition
    public var popupScreenIndex: Int                // 0 表示跟随当前活跃屏幕
    public var pinsPosition: OmniClipboardPinsPosition
    public var imageMaxHeightPt: Double             // 16...200, 默认 40
    public var openPreviewAutomatically: Bool
    public var previewDelayMilliseconds: Int        // 200...10000, 默认 1200
    public var highlightStyle: OmniClipboardHighlightStyle
    public var showSpecialSymbols: Bool
    public var showApplicationIcons: Bool
    public var showHexColorSwatch: Bool
    public var showSearchField: Bool
    public var searchVisibility: OmniClipboardSearchVisibility
    public var showTitleHeader: Bool
    public var showFooterBar: Bool
    public var menuIconStyle: OmniClipboardMenuIconStyle
    public var showRecentCopyInMenuBar: Bool
    public var windowWidth: Double                  // 320...760, 默认 420
    public var windowHeight: Double                 // 280...1080, 默认 700
    public var previewWidth: Double                 // 240...600, 默认 360
    public var savedRelativeWindowX: Double
    public var savedRelativeWindowY: Double

    // 4. 三维忽略规则与高级策略
    public var ignoreAllAppsExceptListed: Bool
    public var ignoredAppBundleIDs: [String]
    public var ignoredPasteboardTypes: [String]
    public var ignoresRemoteClipboard: Bool
    public var ignoredRegexPatterns: [String]
    public var clearOnQuit: Bool
    public var clearSystemClipboardOnClear: Bool
    public var suppressClearAlert: Bool

    // 5. 浮窗内交互快捷键与置顶排序顺序
    public var pinShortcut: OmniHotKeyCombo?
    public var deleteShortcut: OmniHotKeyCombo?
    public var togglePreviewShortcut: OmniHotKeyCombo?
    public var pinOrder: [String]
    // 6. 截屏自动收拢防桌面凌乱与安全策略
    public var autoCollectScreenshots: Bool
    public var movesCollectedScreenshotsToTrash: Bool
    public var moveReusedToTop: Bool
    public var encryptLocalStorage: Bool

    public init(
        saveFiles: Bool = true,
        saveImages: Bool = true,
        saveText: Bool = true,
        historyLimit: Int = 200,
        sortOrder: OmniClipboardSortOrder = .lastCopiedAt,
        checkIntervalSeconds: Double = 0.5,
        searchMode: OmniClipboardSearchMode = .mixed,
        pasteByDefault: Bool = false,
        removeFormattingByDefault: Bool = false,
        playSoundOnCopy: Bool = false,
        enablePasteStack: Bool = true,
        popupPosition: OmniClipboardPopupPosition = .cursor,
        popupScreenIndex: Int = 0,
        pinsPosition: OmniClipboardPinsPosition = .top,
        imageMaxHeightPt: Double = 40.0,
        openPreviewAutomatically: Bool = true,
        previewDelayMilliseconds: Int = 250,
        highlightStyle: OmniClipboardHighlightStyle = .bold,
        showSpecialSymbols: Bool = true,
        showApplicationIcons: Bool = true,
        showHexColorSwatch: Bool = true,
        showSearchField: Bool = true,
        searchVisibility: OmniClipboardSearchVisibility = .always,
        showTitleHeader: Bool = true,
        showFooterBar: Bool = true,
        menuIconStyle: OmniClipboardMenuIconStyle = .board,
        showRecentCopyInMenuBar: Bool = false,
        windowWidth: Double = OmniClipboardPreferences.defaultWindowWidth,
        windowHeight: Double = OmniClipboardPreferences.defaultWindowHeight,
        previewWidth: Double = OmniClipboardPreferences.defaultPreviewWidth,
        savedRelativeWindowX: Double = 0.5,
        savedRelativeWindowY: Double = 0.8,
        ignoreAllAppsExceptListed: Bool = false,
        ignoredAppBundleIDs: [String] = OmniClipboardPreferences.defaultIgnoredAppBundleIDs,
        ignoredPasteboardTypes: [String] = OmniClipboardPreferences.defaultIgnoredPasteboardTypes,
        ignoresRemoteClipboard: Bool = false,
        ignoredRegexPatterns: [String] = [],
        clearOnQuit: Bool = false,
        clearSystemClipboardOnClear: Bool = false,
        suppressClearAlert: Bool = false,
        pinShortcut: OmniHotKeyCombo? = OmniHotKeyCombo(keyCode: 35, modifiers: OmniHotKeyCombo.optionMask),
        deleteShortcut: OmniHotKeyCombo? = OmniHotKeyCombo(keyCode: 51, modifiers: OmniHotKeyCombo.optionMask),
        togglePreviewShortcut: OmniHotKeyCombo? = OmniHotKeyCombo(keyCode: 49, modifiers: OmniHotKeyCombo.controlMask),
        pinOrder: [String] = [],
        autoCollectScreenshots: Bool = false,
        movesCollectedScreenshotsToTrash: Bool = false,
        moveReusedToTop: Bool = true,
        encryptLocalStorage: Bool = false
    ) {
        self.saveFiles = saveFiles
        self.saveImages = saveImages
        self.saveText = saveText
        self.historyLimit = max(1, min(999, historyLimit))
        self.sortOrder = sortOrder
        self.checkIntervalSeconds = max(0.1, min(5.0, checkIntervalSeconds))
        self.searchMode = searchMode
        self.pasteByDefault = pasteByDefault
        self.removeFormattingByDefault = removeFormattingByDefault
        self.playSoundOnCopy = playSoundOnCopy
        self.enablePasteStack = enablePasteStack
        self.popupPosition = popupPosition
        self.popupScreenIndex = max(0, popupScreenIndex)
        self.pinsPosition = pinsPosition
        self.imageMaxHeightPt = max(16.0, min(200.0, imageMaxHeightPt))
        self.openPreviewAutomatically = openPreviewAutomatically
        self.previewDelayMilliseconds = max(0, min(10_000, previewDelayMilliseconds))
        self.highlightStyle = highlightStyle
        self.showSpecialSymbols = showSpecialSymbols
        self.showApplicationIcons = showApplicationIcons
        self.showHexColorSwatch = showHexColorSwatch
        self.showSearchField = showSearchField
        self.searchVisibility = searchVisibility
        self.showTitleHeader = showTitleHeader
        self.showFooterBar = showFooterBar
        self.menuIconStyle = menuIconStyle
        self.showRecentCopyInMenuBar = showRecentCopyInMenuBar
        self.windowWidth = max(320.0, min(760.0, windowWidth))
        self.windowHeight = max(280.0, min(1080.0, windowHeight))
        self.previewWidth = max(240.0, min(600.0, previewWidth))
        self.savedRelativeWindowX = max(0.0, min(1.0, savedRelativeWindowX))
        self.savedRelativeWindowY = max(0.0, min(1.0, savedRelativeWindowY))
        self.ignoreAllAppsExceptListed = ignoreAllAppsExceptListed
        self.ignoredAppBundleIDs = ignoredAppBundleIDs
        self.ignoredPasteboardTypes = ignoredPasteboardTypes
        self.ignoresRemoteClipboard = ignoresRemoteClipboard
        self.ignoredRegexPatterns = ignoredRegexPatterns
        self.clearOnQuit = clearOnQuit
        self.clearSystemClipboardOnClear = clearSystemClipboardOnClear
        self.suppressClearAlert = suppressClearAlert
        self.pinShortcut = pinShortcut
        self.deleteShortcut = deleteShortcut
        self.togglePreviewShortcut = togglePreviewShortcut
        self.pinOrder = pinOrder
        self.autoCollectScreenshots = autoCollectScreenshots
        self.movesCollectedScreenshotsToTrash = movesCollectedScreenshotsToTrash
        self.moveReusedToTop = moveReusedToTop
        self.encryptLocalStorage = encryptLocalStorage
    }

    private enum CodingKeys: String, CodingKey {
        case saveFiles, saveImages, saveText, historyLimit, sortOrder, checkIntervalSeconds
        case searchMode, pasteByDefault, removeFormattingByDefault, playSoundOnCopy, enablePasteStack
        case popupPosition, popupScreenIndex, pinsPosition, imageMaxHeightPt
        case openPreviewAutomatically, previewDelayMilliseconds, highlightStyle
        case showSpecialSymbols, showApplicationIcons, showHexColorSwatch
        case showSearchField, searchVisibility, showTitleHeader, showFooterBar
        case menuIconStyle, showRecentCopyInMenuBar
        case windowWidth, windowHeight, previewWidth, savedRelativeWindowX, savedRelativeWindowY
        case ignoreAllAppsExceptListed, ignoredAppBundleIDs, ignoredPasteboardTypes
        case ignoresRemoteClipboard, ignoredRegexPatterns
        case clearOnQuit, clearSystemClipboardOnClear, suppressClearAlert
        case pinShortcut, deleteShortcut, togglePreviewShortcut, pinOrder
        case autoCollectScreenshots, movesCollectedScreenshotsToTrash
        case moveReusedToTop, encryptLocalStorage
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = OmniClipboardPreferences()
        self.init(
            saveFiles: try c.decodeIfPresent(Bool.self, forKey: .saveFiles) ?? d.saveFiles,
            saveImages: try c.decodeIfPresent(Bool.self, forKey: .saveImages) ?? d.saveImages,
            saveText: try c.decodeIfPresent(Bool.self, forKey: .saveText) ?? d.saveText,
            historyLimit: try c.decodeIfPresent(Int.self, forKey: .historyLimit) ?? d.historyLimit,
            sortOrder: try c.decodeIfPresent(OmniClipboardSortOrder.self, forKey: .sortOrder) ?? d.sortOrder,
            checkIntervalSeconds: try c.decodeIfPresent(Double.self, forKey: .checkIntervalSeconds) ?? d.checkIntervalSeconds,
            searchMode: try c.decodeIfPresent(OmniClipboardSearchMode.self, forKey: .searchMode) ?? d.searchMode,
            pasteByDefault: try c.decodeIfPresent(Bool.self, forKey: .pasteByDefault) ?? d.pasteByDefault,
            removeFormattingByDefault: try c.decodeIfPresent(Bool.self, forKey: .removeFormattingByDefault) ?? d.removeFormattingByDefault,
            playSoundOnCopy: try c.decodeIfPresent(Bool.self, forKey: .playSoundOnCopy) ?? d.playSoundOnCopy,
            enablePasteStack: try c.decodeIfPresent(Bool.self, forKey: .enablePasteStack) ?? d.enablePasteStack,
            popupPosition: try c.decodeIfPresent(OmniClipboardPopupPosition.self, forKey: .popupPosition) ?? d.popupPosition,
            popupScreenIndex: try c.decodeIfPresent(Int.self, forKey: .popupScreenIndex) ?? d.popupScreenIndex,
            pinsPosition: try c.decodeIfPresent(OmniClipboardPinsPosition.self, forKey: .pinsPosition) ?? d.pinsPosition,
            imageMaxHeightPt: try c.decodeIfPresent(Double.self, forKey: .imageMaxHeightPt) ?? d.imageMaxHeightPt,
            openPreviewAutomatically: try c.decodeIfPresent(Bool.self, forKey: .openPreviewAutomatically) ?? d.openPreviewAutomatically,
            previewDelayMilliseconds: try c.decodeIfPresent(Int.self, forKey: .previewDelayMilliseconds) ?? d.previewDelayMilliseconds,
            highlightStyle: try c.decodeIfPresent(OmniClipboardHighlightStyle.self, forKey: .highlightStyle) ?? d.highlightStyle,
            showSpecialSymbols: try c.decodeIfPresent(Bool.self, forKey: .showSpecialSymbols) ?? d.showSpecialSymbols,
            showApplicationIcons: try c.decodeIfPresent(Bool.self, forKey: .showApplicationIcons) ?? d.showApplicationIcons,
            showHexColorSwatch: try c.decodeIfPresent(Bool.self, forKey: .showHexColorSwatch) ?? d.showHexColorSwatch,
            showSearchField: try c.decodeIfPresent(Bool.self, forKey: .showSearchField) ?? d.showSearchField,
            searchVisibility: try c.decodeIfPresent(OmniClipboardSearchVisibility.self, forKey: .searchVisibility) ?? d.searchVisibility,
            showTitleHeader: try c.decodeIfPresent(Bool.self, forKey: .showTitleHeader) ?? d.showTitleHeader,
            showFooterBar: try c.decodeIfPresent(Bool.self, forKey: .showFooterBar) ?? d.showFooterBar,
            menuIconStyle: try c.decodeIfPresent(OmniClipboardMenuIconStyle.self, forKey: .menuIconStyle) ?? d.menuIconStyle,
            showRecentCopyInMenuBar: try c.decodeIfPresent(Bool.self, forKey: .showRecentCopyInMenuBar) ?? d.showRecentCopyInMenuBar,
            windowWidth: try c.decodeIfPresent(Double.self, forKey: .windowWidth) ?? d.windowWidth,
            windowHeight: try c.decodeIfPresent(Double.self, forKey: .windowHeight) ?? d.windowHeight,
            previewWidth: try c.decodeIfPresent(Double.self, forKey: .previewWidth) ?? d.previewWidth,
            savedRelativeWindowX: try c.decodeIfPresent(Double.self, forKey: .savedRelativeWindowX) ?? d.savedRelativeWindowX,
            savedRelativeWindowY: try c.decodeIfPresent(Double.self, forKey: .savedRelativeWindowY) ?? d.savedRelativeWindowY,
            ignoreAllAppsExceptListed: try c.decodeIfPresent(Bool.self, forKey: .ignoreAllAppsExceptListed) ?? d.ignoreAllAppsExceptListed,
            ignoredAppBundleIDs: try c.decodeIfPresent([String].self, forKey: .ignoredAppBundleIDs) ?? d.ignoredAppBundleIDs,
            ignoredPasteboardTypes: try c.decodeIfPresent([String].self, forKey: .ignoredPasteboardTypes) ?? d.ignoredPasteboardTypes,
            ignoresRemoteClipboard: try c.decodeIfPresent(Bool.self, forKey: .ignoresRemoteClipboard) ?? d.ignoresRemoteClipboard,
            ignoredRegexPatterns: try c.decodeIfPresent([String].self, forKey: .ignoredRegexPatterns) ?? d.ignoredRegexPatterns,
            clearOnQuit: try c.decodeIfPresent(Bool.self, forKey: .clearOnQuit) ?? d.clearOnQuit,
            clearSystemClipboardOnClear: try c.decodeIfPresent(Bool.self, forKey: .clearSystemClipboardOnClear) ?? d.clearSystemClipboardOnClear,
            suppressClearAlert: try c.decodeIfPresent(Bool.self, forKey: .suppressClearAlert) ?? d.suppressClearAlert,
            pinShortcut: c.contains(.pinShortcut) ? try c.decodeIfPresent(OmniHotKeyCombo.self, forKey: .pinShortcut) : d.pinShortcut,
            deleteShortcut: c.contains(.deleteShortcut) ? try c.decodeIfPresent(OmniHotKeyCombo.self, forKey: .deleteShortcut) : d.deleteShortcut,
            togglePreviewShortcut: c.contains(.togglePreviewShortcut) ? try c.decodeIfPresent(OmniHotKeyCombo.self, forKey: .togglePreviewShortcut) : d.togglePreviewShortcut,
            pinOrder: try c.decodeIfPresent([String].self, forKey: .pinOrder) ?? d.pinOrder,
            autoCollectScreenshots: try c.decodeIfPresent(Bool.self, forKey: .autoCollectScreenshots) ?? d.autoCollectScreenshots,
            movesCollectedScreenshotsToTrash: try c.decodeIfPresent(Bool.self, forKey: .movesCollectedScreenshotsToTrash) ?? d.movesCollectedScreenshotsToTrash,
            moveReusedToTop: try c.decodeIfPresent(Bool.self, forKey: .moveReusedToTop) ?? d.moveReusedToTop,
            encryptLocalStorage: try c.decodeIfPresent(Bool.self, forKey: .encryptLocalStorage) ?? d.encryptLocalStorage
        )
    }
}

/// 单条剪贴板历史元数据实体（兼容历史 JSON 并支持 SQLite 多格式按需负载）
public struct OmniClipboardEntry: Sendable, Equatable, Hashable, Codable, Identifiable {
    public var id: UUID
    public var text: String
    public var capturedAt: Date
    public var firstCapturedAt: Date
    public var copyCount: Int
    public var isPinned: Bool
    public var contentKind: OmniClipboardContentKind
    public var sourceAppName: String?
    public var sourceAppBundleID: String?
    public var imageFilename: String?
    public var imagePixelWidth: Int?
    public var imagePixelHeight: Int?
    public var rtfFilename: String?
    public var filePaths: [String]
    public var hasRichFormatting: Bool
    public var contentDigest: String?
    public var customTitle: String?
    public var pinKey: String?
    public var ocrText: String?
    public var payloadByteCount: Int

    public init(
        id: UUID = UUID(),
        text: String,
        capturedAt: Date = Date(),
        firstCapturedAt: Date? = nil,
        copyCount: Int = 1,
        isPinned: Bool = false,
        contentKind: OmniClipboardContentKind = .text,
        sourceAppName: String? = nil,
        sourceAppBundleID: String? = nil,
        imageFilename: String? = nil,
        imagePixelWidth: Int? = nil,
        imagePixelHeight: Int? = nil,
        rtfFilename: String? = nil,
        filePaths: [String] = [],
        hasRichFormatting: Bool = false,
        contentDigest: String? = nil,
        customTitle: String? = nil,
        pinKey: String? = nil,
        ocrText: String? = nil,
        payloadByteCount: Int = 0
    ) {
        self.id = id
        self.text = text
        self.capturedAt = capturedAt
        self.firstCapturedAt = firstCapturedAt ?? capturedAt
        self.copyCount = max(1, copyCount)
        self.isPinned = isPinned || (pinKey != nil && !(pinKey?.isEmpty ?? true))
        self.contentKind = contentKind
        self.sourceAppName = sourceAppName
        self.sourceAppBundleID = sourceAppBundleID
        self.imageFilename = imageFilename
        self.imagePixelWidth = imagePixelWidth
        self.imagePixelHeight = imagePixelHeight
        self.rtfFilename = rtfFilename
        self.filePaths = filePaths
        self.hasRichFormatting = hasRichFormatting
        self.contentDigest = contentDigest
        self.customTitle = customTitle
        self.pinKey = pinKey
        self.ocrText = ocrText
        self.payloadByteCount = max(0, payloadByteCount)
    }

    private enum CodingKeys: String, CodingKey {
        case id, text, capturedAt, firstCapturedAt, copyCount, isPinned, contentKind
        case sourceAppName, sourceAppBundleID, imageFilename, imagePixelWidth, imagePixelHeight
        case rtfFilename, filePaths, hasRichFormatting, contentDigest
        case customTitle, pinKey, ocrText, payloadByteCount
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        text = try c.decode(String.self, forKey: .text)
        let captured = try c.decode(Date.self, forKey: .capturedAt)
        capturedAt = captured
        firstCapturedAt = try c.decodeIfPresent(Date.self, forKey: .firstCapturedAt) ?? captured
        copyCount = max(1, try c.decodeIfPresent(Int.self, forKey: .copyCount) ?? 1)
        let decodedPinKey = try c.decodeIfPresent(String.self, forKey: .pinKey)
        pinKey = decodedPinKey
        isPinned = (try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false) || (decodedPinKey != nil)
        contentKind = try c.decodeIfPresent(OmniClipboardContentKind.self, forKey: .contentKind)
            ?? OmniClipboardTextClassifier.detectKind(for: text)
        sourceAppName = try c.decodeIfPresent(String.self, forKey: .sourceAppName)
        sourceAppBundleID = try c.decodeIfPresent(String.self, forKey: .sourceAppBundleID)
        imageFilename = try c.decodeIfPresent(String.self, forKey: .imageFilename)
        imagePixelWidth = try c.decodeIfPresent(Int.self, forKey: .imagePixelWidth)
        imagePixelHeight = try c.decodeIfPresent(Int.self, forKey: .imagePixelHeight)
        rtfFilename = try c.decodeIfPresent(String.self, forKey: .rtfFilename)
        filePaths = try c.decodeIfPresent([String].self, forKey: .filePaths) ?? []
        hasRichFormatting = try c.decodeIfPresent(Bool.self, forKey: .hasRichFormatting) ?? false
        contentDigest = try c.decodeIfPresent(String.self, forKey: .contentDigest)
        customTitle = try c.decodeIfPresent(String.self, forKey: .customTitle)
        ocrText = try c.decodeIfPresent(String.self, forKey: .ocrText)
        payloadByteCount = max(0, try c.decodeIfPresent(Int.self, forKey: .payloadByteCount) ?? 0)
    }

    public var plainTextRepresentation: String {
        if contentKind == .file && !filePaths.isEmpty {
            return filePaths.joined(separator: "\n")
        }
        return text
    }

    /// 供列表渲染的安全显示标题（支持自定义别名、OCR 文本与特殊符号标记）
    public func displayTitle(showSpecialSymbols: Bool) -> String {
        if let customTitle = customTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !customTitle.isEmpty {
            return OmniClipboardTextSanitizer.removingUnsafeTitleScalars(String(customTitle.prefix(1000)))
        }
        let base: String
        if contentKind == .image, let ocr = ocrText?.trimmingCharacters(in: .whitespacesAndNewlines), !ocr.isEmpty {
            base = ocr
        } else if contentKind == .file, let first = filePaths.first {
            let name = URL(fileURLWithPath: first).lastPathComponent
            base = filePaths.count > 1 ? "\(name) (+\(filePaths.count - 1))" : name
        } else {
            base = text
        }
        let safe = OmniClipboardTextSanitizer.removingUnsafeTitleScalars(String(base.prefix(1000)))
        if showSpecialSymbols {
            return OmniClipboardTextSanitizer.applyingSpecialSymbols(safe)
        }
        return safe.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 若文本或标题本身是有效 HEX 色值，则返回可绘制颜色模型
    public var hexColor: OmniRGBAColor? {
        guard contentKind == .text else { return nil }
        return OmniHexColorParser.parse(customTitle ?? text)
    }

    /// 按类型与摘要生成唯一去重标识（保留相同内容的置顶状态与复制计数）
    public var deduplicationKey: String {
        if let contentDigest, !contentDigest.isEmpty {
            return "\(contentKind.rawValue):\(contentDigest)"
        }
        switch contentKind {
        case .image:
            return "image:\(imageFilename ?? id.uuidString)"
        case .file:
            if !filePaths.isEmpty {
                return "file:\(filePaths.joined(separator: "|"))"
            }
            return "file:\(text)"
        case .text, .link:
            return "text:\(text)"
        }
    }
}

/// 常用剪贴板文本片段（Snippets）：独立持久化于 SQLite，不随历史清理丢失
public struct OmniClipboardSnippet: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: UUID
    public var title: String
    public var keyword: String
    public var content: String
    public var createdAt: Date
    public var updatedAt: Date
    public var useCount: Int

    public init(
        id: UUID = UUID(),
        title: String,
        keyword: String = "",
        content: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        useCount: Int = 0
    ) {
        self.id = id
        self.title = title
        self.keyword = keyword
        self.content = content
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.useCount = max(0, useCount)
    }

    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let line = content
            .split(whereSeparator: \.isNewline)
            .first
            .map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return line.isEmpty ? "Snippet" : String(line.prefix(48))
    }
}

/// 文本类型与安全标量处理器
public enum OmniClipboardTextClassifier: Sendable {
    public static func detectKind(for text: String) -> OmniClipboardContentKind {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains(where: { $0.isNewline || $0.isWhitespace }) else {
            return .text
        }
        let lower = trimmed.lowercased()
        guard lower.hasPrefix("https://") || lower.hasPrefix("http://"),
              let url = URL(string: trimmed),
              let host = url.host,
              !host.isEmpty else {
            return .text
        }
        return .link
    }
}
