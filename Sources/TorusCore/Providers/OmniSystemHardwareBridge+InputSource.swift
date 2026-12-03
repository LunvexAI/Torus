import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(Carbon)
import Carbon
#endif

// MARK: - 键盘输入法读取与切换 (Carbon TIS + Caps Lock 大小写感知)
extension OmniSystemHardwareBridge {
    public static func isCapsLockEnabled() -> Bool {
        #if canImport(CoreGraphics) && os(macOS)
        let flags = CGEventSource.flagsState(.hidSystemState)
        return flags.contains(.maskAlphaShift)
        #else
        return false
        #endif
    }

    public static func readInputSources(
        usesZhongForPinyin: Bool = false,
        capsLockOverride: Bool? = nil
    ) -> (currentLabel: String, currentName: String, list: [OmniInputSourceItem]) {
        #if canImport(Carbon) && os(macOS)
        var currentID: String?
        let currentSourceRef = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
        if let currentSourceRef {
            currentID = tisString(currentSourceRef, kTISPropertyInputSourceID)
        }
        let capsLock = capsLockOverride ?? isCapsLockEnabled()
        let defaultAsciiLabel = capsLock ? "A" : "a"

        let filter = [kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource] as CFDictionary
        guard let cfList = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource] else {
            return (
                defaultAsciiLabel,
                "ABC",
                [OmniInputSourceItem(id: "com.apple.keylayout.ABC", localizedName: "ABC", shortLabel: defaultAsciiLabel, isCurrent: true)]
            )
        }

        var items: [OmniInputSourceItem] = []
        var seenIDs = Set<String>()
        var activeLabel = defaultAsciiLabel
        var activeName = "ABC"

        for src in cfList {
            guard let id = tisString(src, kTISPropertyInputSourceID),
                  !seenIDs.contains(id) else { continue }
            let enabled = tisBool(src, kTISPropertyInputSourceIsEnabled)
            let selectable = tisBool(src, kTISPropertyInputSourceIsSelectCapable)
            guard enabled && selectable else { continue }
            seenIDs.insert(id)

            let name = tisString(src, kTISPropertyLocalizedName) ?? id
            let langs = (tisProperty(src, kTISPropertyInputSourceLanguages) as? [String]) ?? []
            let shortLabel = makeInputSourceShortLabel(
                id: id,
                name: name,
                languages: langs,
                capsLockEnabled: capsLock,
                usesZhongForPinyin: usesZhongForPinyin
            )
            let isCurr = (id == currentID)
            if isCurr {
                activeLabel = shortLabel
                activeName = name
            }
            items.append(OmniInputSourceItem(id: id, localizedName: name, shortLabel: shortLabel, isCurrent: isCurr))
        }

        if !items.contains(where: { $0.isCurrent }), let currentSourceRef {
            let cID = currentID ?? (tisString(currentSourceRef, kTISPropertyInputSourceID) ?? "current")
            let cName = tisString(currentSourceRef, kTISPropertyLocalizedName) ?? cID
            let cLangs = (tisProperty(currentSourceRef, kTISPropertyInputSourceLanguages) as? [String]) ?? []
            activeLabel = makeInputSourceShortLabel(
                id: cID,
                name: cName,
                languages: cLangs,
                capsLockEnabled: capsLock,
                usesZhongForPinyin: usesZhongForPinyin
            )
            activeName = cName
        }

        if items.isEmpty {
            items.append(OmniInputSourceItem(id: "com.apple.keylayout.ABC", localizedName: "ABC", shortLabel: defaultAsciiLabel, isCurrent: true))
        }
        return (activeLabel, activeName, items)
        #else
        return ("a", "ABC", [OmniInputSourceItem(id: "com.apple.keylayout.ABC", localizedName: "ABC", shortLabel: "a", isCurrent: true)])
        #endif
    }

    @discardableResult
    public static func selectInputSource(id: String) -> Bool {
        #if canImport(Carbon) && os(macOS)
        let filter = [kTISPropertyInputSourceID: id] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource],
              let target = list.first else {
            return false
        }
        return TISSelectInputSource(target) == noErr
        #else
        return false
        #endif
    }

    public static func makeInputSourceShortLabel(
        id: String,
        name: String,
        languages: [String],
        capsLockEnabled: Bool = true,
        usesZhongForPinyin: Bool = false
    ) -> String {
        let lower = id.lowercased()
        if lower.hasPrefix("com.apple.keylayout.") {
            let suffix = String(lower.dropFirst("com.apple.keylayout.".count))
            if suffix == "abc" || suffix == "us" || suffix == "usextended" || suffix == "british" || suffix == "australian" {
                return capsLockEnabled ? "A" : "a"
            }
            if let firstASCII = suffix.first(where: { $0.isASCII && $0.isLetter }) {
                return capsLockEnabled ? String(firstASCII).uppercased() : String(firstASCII).lowercased()
            }
        }
        if lower.contains("pinyin") || name.contains("拼音") {
            if usesZhongForPinyin { return "中" }
            let joined = (languages + [id, name]).joined(separator: " ").lowercased()
            if joined.contains("zh-hant") || joined.contains("traditional")
                || name.contains("繁体") || name.contains("繁體") || name.contains("注音") {
                return "繁"
            }
            if joined.contains("zh-hans") || joined.contains("simplified")
                || name.contains("简体") || name.contains("簡體") {
                return "简"
            }
            return "拼"
        }
        if lower.contains("shuangpin") || name.contains("双拼") { return "双" }
        if lower.contains("wubi") || name.contains("五笔") { return "五" }
        if lower.contains("zhuyin") || name.contains("注音") { return "注" }
        if lower.contains("cangjie") || name.contains("仓颉") || name.contains("倉頡") { return "倉" }
        if lower.contains("japanese") || languages.contains("ja") { return "あ" }
        if lower.contains("korean") || languages.contains("ko") { return "한" }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.first.map { String($0) } ?? (capsLockEnabled ? "A" : "a")
    }

    #if canImport(Carbon) && os(macOS)
    private static func tisProperty(_ source: TISInputSource, _ key: CFString) -> AnyObject? {
        guard let ptr = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<AnyObject>.fromOpaque(ptr).takeUnretainedValue()
    }

    private static func tisString(_ source: TISInputSource, _ key: CFString) -> String? {
        tisProperty(source, key) as? String
    }

    private static func tisBool(_ source: TISInputSource, _ key: CFString) -> Bool {
        (tisProperty(source, key) as? NSNumber)?.boolValue ?? false
    }
    #endif
}
