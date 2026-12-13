import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// 文本标量安全清洗与特殊空白符号格式化器
public enum OmniClipboardTextSanitizer: Sendable {
    public static func containsUnsafeTitleScalars(_ text: String) -> Bool {
        text.unicodeScalars.contains { isUnsafeTitleScalar($0) }
    }

    /// 过滤可能导致排版引擎卡死或错乱的异常双向控制符与非字符标量
    public static func removingUnsafeTitleScalars(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        scalars.reserveCapacity(text.unicodeScalars.count)
        for scalar in text.unicodeScalars where !isUnsafeTitleScalar(scalar) {
            scalars.append(scalar)
        }
        return String(scalars)
    }

    /// 将首尾空格、换行与制表符转换为可视占位符号（· / ⏎ / ⇥）
    public static func applyingSpecialSymbols(_ text: String) -> String {
        var result = text
        if let leadingRange = result.range(of: "^ +", options: .regularExpression) {
            let count = result.distance(from: leadingRange.lowerBound, to: leadingRange.upperBound)
            result.replaceSubrange(leadingRange, with: String(repeating: "·", count: count))
        }
        if let trailingRange = result.range(of: " +$", options: .regularExpression) {
            let count = result.distance(from: trailingRange.lowerBound, to: trailingRange.upperBound)
            result.replaceSubrange(trailingRange, with: String(repeating: "·", count: count))
        }
        result = result
            .replacingOccurrences(of: "\r\n", with: "⏎")
            .replacingOccurrences(of: "\n", with: "⏎")
            .replacingOccurrences(of: "\t", with: "⇥")
        return result
    }

    private static func isUnsafeTitleScalar(_ scalar: Unicode.Scalar) -> Bool {
        let v = scalar.value
        if (0x202A...0x202E).contains(v) || (0x2066...0x2069).contains(v) {
            return true
        }
        if v == 0xFEFF || v == 0xFFFC || v == 0xFFFD || (v & 0xFFFF) >= 0xFFFE {
            return true
        }
        if v < 0x20 && v != 0x09 && v != 0x0A && v != 0x0D {
            return true
        }
        if (0x7F...0x9F).contains(v) {
            return true
        }
        return false
    }
}

/// HEX 颜色代码解析器（支持 #RGB / #RGBA / #RRGGBB / #RRGGBBAA）
public enum OmniHexColorParser: Sendable {
    public static func parse(_ raw: String) -> OmniRGBAColor? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("#") else { return nil }
        let hex = String(trimmed.dropFirst())
        guard hex.allSatisfy({ $0.isHexDigit }) else { return nil }

        let expanded: String
        switch hex.count {
        case 3:
            expanded = hex.map { "\($0)\($0)" }.joined() + "FF"
        case 4:
            expanded = hex.map { "\($0)\($0)" }.joined()
        case 6:
            expanded = hex + "FF"
        case 8:
            expanded = hex
        default:
            return nil
        }

        guard let rgba = UInt32(expanded, radix: 16) else { return nil }
        return OmniRGBAColor(
            red: Double((rgba >> 24) & 0xFF) / 255.0,
            green: Double((rgba >> 16) & 0xFF) / 255.0,
            blue: Double((rgba >> 8) & 0xFF) / 255.0,
            alpha: Double(rgba & 0xFF) / 255.0
        )
    }
}

/// 永久置顶快捷键候选池与顺序协调器（避开保留热键 a/q/v/w/z 及用户已设功能快捷键）
public enum OmniClipboardPinPool: Sendable {
    public static let candidateKeys: [String] = [
        "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l",
        "m", "n", "o", "p", "r", "s", "t", "u", "x", "y",
        "[", "]", ";", "'", ".", "/", "-", "=", "\\"
    ]

    public static func sortedPins(_ pins: some Sequence<String>) -> [String] {
        pins.sorted { lhs, rhs in
            let lIsLetter = lhs.first?.isLetter ?? false
            let rIsLetter = rhs.first?.isLetter ?? false
            if lIsLetter != rIsLetter {
                return lIsLetter
            }
            return lhs < rhs
        }
    }

    public static func availablePins(
        assignedPins: Set<String>,
        excludedKeys: Set<String> = []
    ) -> [String] {
        let normalizedExcluded = Set(excludedKeys.map { $0.lowercased() })
        let remaining = candidateKeys.filter { key in
            !assignedPins.contains(key) && !normalizedExcluded.contains(key)
        }
        return sortedPins(remaining)
    }

    public static func nextAvailablePin(
        assignedPins: Set<String>,
        excludedKeys: Set<String> = []
    ) -> String? {
        availablePins(assignedPins: assignedPins, excludedKeys: excludedKeys).randomElement()
    }

    /// 对齐用户持久化置顶顺序与当前实际存在置顶键集合
    public static func reconcilePinOrder(_ existingOrder: [String], assignedPins: [String]) -> [String] {
        let assignedUnique = uniquePreservingOrder(assignedPins)
        let assignedSet = Set(assignedUnique)
        var reconciled = uniquePreservingOrder(existingOrder).filter { assignedSet.contains($0) }
        for pin in assignedUnique where !reconciled.contains(pin) {
            reconciled.append(pin)
        }
        return reconciled
    }

    public static func uniquePreservingOrder(_ keys: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for k in keys where !k.isEmpty && seen.insert(k).inserted {
            out.append(k)
        }
        return out
    }
}

/// 剪贴板条目综合排序器
public enum OmniClipboardSorter: Sendable {
    public static func sort(
        _ entries: [OmniClipboardEntry],
        by sortOrder: OmniClipboardSortOrder,
        pinOrder: [String],
        pinsPosition: OmniClipboardPinsPosition
    ) -> [OmniClipboardEntry] {
        let pinned = entries.filter(\.isPinned)
        let unpinned = entries.filter { !$0.isPinned }.sorted { lhs, rhs in
            switch sortOrder {
            case .lastCopiedAt:
                if lhs.capturedAt != rhs.capturedAt { return lhs.capturedAt > rhs.capturedAt }
                return lhs.id.uuidString < rhs.id.uuidString
            case .firstCopiedAt:
                if lhs.firstCapturedAt != rhs.firstCapturedAt { return lhs.firstCapturedAt > rhs.firstCapturedAt }
                return lhs.capturedAt > rhs.capturedAt
            case .numberOfCopies:
                if lhs.copyCount != rhs.copyCount { return lhs.copyCount > rhs.copyCount }
                return lhs.capturedAt > rhs.capturedAt
            }
        }

        let orderIndex = Dictionary(
            pinOrder.enumerated().map { ($0.element, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )
        let sortedPinned = pinned.sorted { lhs, rhs in
            let lIdx = lhs.pinKey.flatMap { orderIndex[$0] } ?? Int.max
            let rIdx = rhs.pinKey.flatMap { orderIndex[$0] } ?? Int.max
            if lIdx != rIdx { return lIdx < rIdx }
            return lhs.capturedAt > rhs.capturedAt
        }

        switch pinsPosition {
        case .top:
            return sortedPinned + unpinned
        case .bottom:
            return unpinned + sortedPinned
        }
    }
}

/// 搜索命中结果（携带显示标题内匹配字符区间用于 UI 样式高亮）
public struct OmniClipboardSearchHit: Sendable, Equatable {
    public let entry: OmniClipboardEntry
    public let titleRanges: [Range<String.Index>]
    public let score: Int

    public init(entry: OmniClipboardEntry, titleRanges: [Range<String.Index>] = [], score: Int = 0) {
        self.entry = entry
        self.titleRanges = titleRanges
        self.score = score
    }
}

/// 纯值剪贴板搜索引擎（精确 / 模糊评分与区间 / 正则 / 混合 + 分类过滤）
public enum OmniClipboardSearchEngine: Sendable {
    private static let fuzzyTitleLimit = 5_000

    public static func filter(
        _ entries: [OmniClipboardEntry],
        query: String,
        mode: OmniClipboardSearchMode,
        category: OmniClipboardCategoryFilter
    ) -> [OmniClipboardEntry] {
        search(
            entries,
            query: query,
            mode: mode,
            category: category,
            showSpecialSymbols: false
        ).map(\.entry)
    }

    public static func search(
        _ entries: [OmniClipboardEntry],
        query: String,
        mode: OmniClipboardSearchMode,
        category: OmniClipboardCategoryFilter = .all,
        showSpecialSymbols: Bool = true
    ) -> [OmniClipboardSearchHit] {
        let categoryMatched = entries.filter { entry in
            switch category {
            case .all: return true
            case .pinned: return entry.isPinned
            case .text: return entry.contentKind == .text
            case .image: return entry.contentKind == .image
            case .file: return entry.contentKind == .file
            case .link: return entry.contentKind == .link
            case .snippets: return false
            }
        }

        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            return categoryMatched.map { OmniClipboardSearchHit(entry: $0) }
        }

        switch mode {
        case .exact:
            return categoryMatched.compactMap { exactHit(entry: $0, query: trimmedQuery, showSpecialSymbols: showSpecialSymbols) }
        case .fuzzy:
            return fuzzySorted(categoryMatched, query: trimmedQuery, showSpecialSymbols: showSpecialSymbols)
        case .regexp:
            return regexpFiltered(categoryMatched, pattern: trimmedQuery, showSpecialSymbols: showSpecialSymbols)
        case .mixed:
            if trimmedQuery.hasPrefix("/") && trimmedQuery.count > 2 {
                let rawPattern = String(trimmedQuery.dropFirst())
                let pattern = rawPattern.hasSuffix("/") ? String(rawPattern.dropLast()) : rawPattern
                if !pattern.isEmpty {
                    return regexpFiltered(categoryMatched, pattern: pattern, showSpecialSymbols: showSpecialSymbols)
                }
            }
            let exactHits = categoryMatched.compactMap { exactHit(entry: $0, query: trimmedQuery, showSpecialSymbols: showSpecialSymbols) }
            if !exactHits.isEmpty {
                return exactHits
            }
            let regexpHits = regexpFiltered(categoryMatched, pattern: trimmedQuery, showSpecialSymbols: showSpecialSymbols)
            if !regexpHits.isEmpty {
                return regexpHits
            }
            return fuzzySorted(categoryMatched, query: trimmedQuery, showSpecialSymbols: showSpecialSymbols)
        }
    }

    private static func searchableAuxFields(for entry: OmniClipboardEntry) -> [String] {
        var fields = [entry.text]
        if let custom = entry.customTitle, !custom.isEmpty {
            fields.append(custom)
        }
        if let ocr = entry.ocrText, !ocr.isEmpty {
            fields.append(ocr)
        }
        if let app = entry.sourceAppName, !app.isEmpty {
            fields.append(app)
        }
        if !entry.filePaths.isEmpty {
            fields.append(contentsOf: entry.filePaths)
        }
        return fields
    }

    private static func exactHit(
        entry: OmniClipboardEntry,
        query: String,
        showSpecialSymbols: Bool
    ) -> OmniClipboardSearchHit? {
        let title = entry.displayTitle(showSpecialSymbols: showSpecialSymbols)
        if let titleRange = title.range(of: query, options: [.caseInsensitive]) {
            return OmniClipboardSearchHit(entry: entry, titleRanges: [titleRange], score: 100)
        }
        for field in searchableAuxFields(for: entry) where field.localizedCaseInsensitiveContains(query) {
            return OmniClipboardSearchHit(entry: entry, titleRanges: [], score: 80)
        }
        return nil
    }

    private static func regexpFiltered(
        _ entries: [OmniClipboardEntry],
        pattern: String,
        showSpecialSymbols: Bool
    ) -> [OmniClipboardSearchHit] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        return entries.compactMap { entry in
            let title = entry.displayTitle(showSpecialSymbols: showSpecialSymbols)
            let titleRange = NSRange(title.startIndex..<title.endIndex, in: title)
            if let match = regex.firstMatch(in: title, options: [], range: titleRange),
               let swiftRange = Range(match.range, in: title) {
                return OmniClipboardSearchHit(entry: entry, titleRanges: [swiftRange], score: 90)
            }
            for field in searchableAuxFields(for: entry) {
                let range = NSRange(field.startIndex..<field.endIndex, in: field)
                if regex.firstMatch(in: field, options: [], range: range) != nil {
                    return OmniClipboardSearchHit(entry: entry, titleRanges: [], score: 70)
                }
            }
            return nil
        }
    }

    private static func fuzzySorted(
        _ entries: [OmniClipboardEntry],
        query: String,
        showSpecialSymbols: Bool
    ) -> [OmniClipboardSearchHit] {
        entries.compactMap { entry -> OmniClipboardSearchHit? in
            let title = entry.displayTitle(showSpecialSymbols: showSpecialSymbols)
            let boundedTitle = title.count > fuzzyTitleLimit ? String(title.prefix(fuzzyTitleLimit)) : title
            if let (score, ranges) = fuzzyScoreAndRanges(text: boundedTitle, query: query) {
                let validRanges = ranges.filter { $0.upperBound <= title.endIndex }
                return OmniClipboardSearchHit(entry: entry, titleRanges: validRanges, score: score)
            }
            for field in searchableAuxFields(for: entry) {
                if let score = fuzzyScore(text: field, query: query) {
                    return OmniClipboardSearchHit(entry: entry, titleRanges: [], score: max(1, score - 5))
                }
            }
            return nil
        }
        .sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.entry.capturedAt > rhs.entry.capturedAt
        }
    }

    /// 顺序子序列模糊匹配：连续命中与前缀命中给予更高分值，兼容忽略空格打法
    public static func fuzzyScore(text: String, query: String) -> Int? {
        fuzzyScoreAndRanges(text: text, query: query)?.score
    }

    /// 返回模糊匹配分值与原字符串内连续高亮区间列表
    public static func fuzzyScoreAndRanges(
        text: String,
        query: String
    ) -> (score: Int, ranges: [Range<String.Index>])? {
        let queryScalars = Array(query.lowercased().filter { !$0.isWhitespace })
        guard !queryScalars.isEmpty else { return (0, []) }

        var indexedChars: [(index: String.Index, lower: Character)] = []
        indexedChars.reserveCapacity(text.count)
        var cur = text.startIndex
        while cur < text.endIndex {
            let next = text.index(after: cur)
            let ch = Character(text[cur].lowercased())
            indexedChars.append((cur, ch))
            cur = next
        }
        guard queryScalars.count <= indexedChars.count else { return nil }

        var qIdx = 0
        var lastPos = -2
        var score = 0
        var matchedPositions: [Int] = []
        matchedPositions.reserveCapacity(queryScalars.count)

        for (pos, item) in indexedChars.enumerated() {
            if item.lower == queryScalars[qIdx] {
                if pos == 0 {
                    score += 12
                }
                if pos == lastPos + 1 {
                    score += 10
                } else {
                    score += 3
                }
                lastPos = pos
                matchedPositions.append(pos)
                qIdx += 1
                if qIdx == queryScalars.count {
                    var ranges: [Range<String.Index>] = []
                    var runStart = matchedPositions[0]
                    var runEnd = matchedPositions[0]
                    for p in matchedPositions.dropFirst() {
                        if p == runEnd + 1 {
                            runEnd = p
                        } else {
                            let s = indexedChars[runStart].index
                            let e = text.index(after: indexedChars[runEnd].index)
                            ranges.append(s..<e)
                            runStart = p
                            runEnd = p
                        }
                    }
                    let s = indexedChars[runStart].index
                    let e = text.index(after: indexedChars[runEnd].index)
                    ranges.append(s..<e)
                    return (score, ranges)
                }
            }
        }
        return nil
    }

    /// 常用片段过滤与检索（按简码 keyword / 标题 / 正文匹配，并按匹配权重与使用次数排序）
    public static func filterSnippets(
        _ snippets: [OmniClipboardSnippet],
        query: String
    ) -> [OmniClipboardSnippet] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return snippets.sorted {
                if $0.useCount != $1.useCount { return $0.useCount > $1.useCount }
                return $0.updatedAt > $1.updatedAt
            }
        }
        let lowerQuery = trimmed.lowercased()
        let scored: [(snippet: OmniClipboardSnippet, rank: Int)] = snippets.compactMap { snippet in
            let titleLower = snippet.title.lowercased()
            let keyLower = snippet.keyword.lowercased()
            let bodyLower = snippet.content.lowercased()
            if !keyLower.isEmpty && keyLower == lowerQuery {
                return (snippet, 300)
            }
            if !keyLower.isEmpty && keyLower.contains(lowerQuery) {
                return (snippet, 240)
            }
            if titleLower.contains(lowerQuery) {
                return (snippet, 200)
            }
            if bodyLower.contains(lowerQuery) {
                return (snippet, 120)
            }
            return nil
        }
        return scored.sorted {
            if $0.rank != $1.rank { return $0.rank > $1.rank }
            if $0.snippet.useCount != $1.snippet.useCount { return $0.snippet.useCount > $1.snippet.useCount }
            return $0.snippet.updatedAt > $1.snippet.updatedAt
        }.map(\.snippet)
    }
}

#if canImport(CoreGraphics)
/// 独立剪贴板浮窗 5 种定位模式与侧滑左右自动避让几何计算器
public enum OmniClipboardPopupGeometry: Sendable {
    public static func origin(
        position: OmniClipboardPopupPosition,
        panelSize: CGSize,
        screenVisibleFrame: CGRect,
        cursorLocation: CGPoint? = nil,
        statusAnchorRect: CGRect? = nil,
        activeWindowFrame: CGRect? = nil,
        savedRelativeOrigin: CGPoint = CGPoint(x: 0.5, y: 0.8)
    ) -> CGPoint {
        let rawOrigin: CGPoint
        switch position {
        case .cursor:
            let cursor = cursorLocation ?? CGPoint(x: screenVisibleFrame.midX, y: screenVisibleFrame.midY)
            rawOrigin = CGPoint(x: cursor.x, y: cursor.y - panelSize.height)
        case .statusItem:
            if let anchor = statusAnchorRect, anchor.width > 0 {
                rawOrigin = CGPoint(x: anchor.minX, y: anchor.minY - panelSize.height - 4.0)
            } else {
                rawOrigin = CGPoint(
                    x: screenVisibleFrame.maxX - panelSize.width - 12.0,
                    y: screenVisibleFrame.maxY - panelSize.height - 6.0
                )
            }
        case .window:
            if let win = activeWindowFrame, win.width > 0, win.height > 0 {
                rawOrigin = CGPoint(
                    x: win.midX - panelSize.width / 2.0,
                    y: win.midY - panelSize.height / 2.0
                )
            } else {
                rawOrigin = CGPoint(
                    x: screenVisibleFrame.midX - panelSize.width / 2.0,
                    y: screenVisibleFrame.midY - panelSize.height / 2.0
                )
            }
        case .center:
            rawOrigin = CGPoint(
                x: screenVisibleFrame.midX - panelSize.width / 2.0,
                y: screenVisibleFrame.midY - panelSize.height / 2.0
            )
        case .lastPosition:
            let rx = max(0.0, min(1.0, savedRelativeOrigin.x))
            let ry = max(0.0, min(1.0, savedRelativeOrigin.y))
            let anchorX = screenVisibleFrame.minX + screenVisibleFrame.width * rx
            let anchorY = screenVisibleFrame.minY + screenVisibleFrame.height * ry
            rawOrigin = CGPoint(x: anchorX - panelSize.width / 2.0, y: anchorY - panelSize.height)
        }
        return clampOrigin(rawOrigin, panelSize: panelSize, toVisibleFrame: screenVisibleFrame)
    }

    public static func clampOrigin(
        _ origin: CGPoint,
        panelSize: CGSize,
        toVisibleFrame visibleFrame: CGRect
    ) -> CGPoint {
        guard visibleFrame.width > 0, visibleFrame.height > 0 else { return origin }
        let maxX = max(visibleFrame.minX, visibleFrame.maxX - panelSize.width)
        let maxY = max(visibleFrame.minY, visibleFrame.maxY - panelSize.height)
        return CGPoint(
            x: min(max(origin.x, visibleFrame.minX), maxX),
            y: min(max(origin.y, visibleFrame.minY), maxY)
        )
    }

    /// 优先向右展开侧滑预览；右侧超出当前屏幕边界时自动改为向左展开
    public static func preferredSlideoutPlacement(
        panelFrame: CGRect,
        slideoutWidth: CGFloat,
        screenFrame: CGRect
    ) -> OmniSlideoutPlacement {
        if panelFrame.maxX + slideoutWidth <= screenFrame.maxX {
            return .right
        }
        if panelFrame.minX - slideoutWidth >= screenFrame.minX {
            return .left
        }
        let rightOverflow = (panelFrame.maxX + slideoutWidth) - screenFrame.maxX
        let leftOverflow = screenFrame.minX - (panelFrame.minX - slideoutWidth)
        return rightOverflow <= leftOverflow ? .right : .left
    }
}
#endif
