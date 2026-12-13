import Foundation

/// 下拉面板模块自由排序的纯函数工具。
///
/// 所有方法均为值语义：不修改入参、无全局可变状态、无 `@MainActor` 隔离，
/// 因此天然满足 Swift 6 严格并发下的 `Sendable` 要求。
/// 维护一条「全序」（每个 `OmniPopupSection` 恰好出现一次）与一条「显隐集合」，
/// UI 侧由 `visible(_:hidden:)` 得到实际渲染顺序。
public enum OmniPopupSectionOrder: Sendable {

    /// Normalize a persisted rawValue list into a full order containing every case exactly once.
    /// Unknown raw values are dropped; duplicates are removed (first occurrence wins);
    /// missing cases are appended in OmniPopupSection.defaultOrder order.
    /// An empty input returns OmniPopupSection.defaultOrder.
    public static func normalized(_ rawValues: [String]) -> [OmniPopupSection] {
        var result: [OmniPopupSection] = []
        result.reserveCapacity(OmniPopupSection.allCases.count)
        var seen: Set<OmniPopupSection> = []

        for raw in rawValues {
            // 未知字符串（含大小写不匹配）直接丢弃；重复项仅保留首次出现的位置。
            guard let section = OmniPopupSection(rawValue: raw),
                  !seen.contains(section) else {
                continue
            }
            result.append(section)
            seen.insert(section)
        }

        // 缺失的 case 按 defaultOrder 的默认顺序补齐，保证结果恒为「全序」。
        for section in OmniPopupSection.defaultOrder where !seen.contains(section) {
            result.append(section)
        }
        return result
    }

    /// The actual dropdown render order: full order minus hidden sections, preserving full-order positions.
    public static func visible(_ order: [OmniPopupSection], hidden: Set<OmniPopupSection>) -> [OmniPopupSection] {
        order.filter { !hidden.contains($0) }
    }

    /// Move `section` by `offset` positions (e.g. -1 = up, +1 = down).
    /// Out-of-range, zero offset, or a section not present returns the input unchanged.
    public static func moving(_ order: [OmniPopupSection], section: OmniPopupSection, offset: Int) -> [OmniPopupSection] {
        guard offset != 0,
              let source = order.firstIndex(of: section) else {
            return order
        }
        let destination = source + offset
        // 目标位置必须落在移除前的有效索引范围内，越界则视为无效操作。
        guard destination >= 0, destination < order.count else {
            return order
        }
        var result = order
        result.remove(at: source)
        result.insert(section, at: destination)
        return result
    }

    /// Move `section` directly to clamped `targetIndex` within `order` (used by direct gesture drag reordering).
    public static func moved(_ order: [OmniPopupSection], section: OmniPopupSection, toIndex targetIndex: Int) -> [OmniPopupSection] {
        guard !order.isEmpty,
              let source = order.firstIndex(of: section) else {
            return order
        }
        let clamped = min(max(0, targetIndex), order.count - 1)
        guard clamped != source else {
            return order
        }
        var result = order
        result.remove(at: source)
        result.insert(section, at: clamped)
        return result
    }

    /// SwiftUI .onMove semantics (IndexSet of source offsets + destination offset).
    /// Invalid input returns the input unchanged. This matches macOS SwiftUI's
    /// `Array.move(fromOffsets:toOffset:)`:
    /// 1. collect the moved elements in ascending source order;
    /// 2. remove every selected index from the array;
    /// 3. insert the collected block at `min(toOffset, count)` adjusted downward by
    ///    how many removed indices were below (numerically less than) the destination.
    ///
    /// The adjustment is required because `toOffset` is expressed in the ORIGINAL
    /// array: removing elements before the insertion point shifts that point left.
    public static func moving(_ order: [OmniPopupSection], fromOffsets: IndexSet, toOffset: Int) -> [OmniPopupSection] {
        let indices = fromOffsets.sorted() // 升序，保证被移动块内部顺序不变
        guard !indices.isEmpty,
              indices.allSatisfy({ $0 >= 0 && $0 < order.count }),
              toOffset >= 0 else {
            return order
        }

        let moved = indices.map { order[$0] }

        var result: [OmniPopupSection] = []
        result.reserveCapacity(order.count - indices.count)
        for (index, element) in order.enumerated() where !fromOffsets.contains(index) {
            result.append(element)
        }

        let destination = min(toOffset, order.count)
        let belowDestination = indices.filter { $0 < destination }.count
        let insertIndex = destination - belowDestination
        // 防御性钳制：公式上 insertIndex 恒在 0...result.count，避免极端输入越界崩溃。
        let clampedInsertIndex = min(max(insertIndex, 0), result.count)
        result.insert(contentsOf: moved, at: clampedInsertIndex)
        return result
    }

    /// The persisted representation of a full order: one rawValue per section, in order.
    public static func rawValues(_ order: [OmniPopupSection]) -> [String] {
        order.map(\.rawValue)
    }
}
