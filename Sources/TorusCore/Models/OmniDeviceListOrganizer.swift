import Foundation

/// 音频输出/输入与蓝牙外设列表个性化整理器（隐藏与自定义排序）
///
/// 诚实与安全边界：
/// - 用户当前正在使用的活跃音频输出或输入设备绝不会被隐藏，避免误操作后无法切回设备；
/// - 未出现在自定义顺序中的新接入设备，按原始检测顺序追加到列表末尾。
public enum OmniDeviceListOrganizer: Sendable {
    public static func organizeAudioOutputs(
        _ devices: [OmniAudioOutputDevice],
        orderUIDs: [String],
        hiddenUIDs: Set<String>
    ) -> [OmniAudioOutputDevice] {
        let visible = devices.filter { $0.isCurrent || !hiddenUIDs.contains($0.uid) }
        return sortedByPreferredOrder(visible, orderIDs: orderUIDs, id: \.uid)
    }

    public static func organizeAudioInputs(
        _ devices: [OmniAudioInputDevice],
        orderUIDs: [String],
        hiddenUIDs: Set<String>
    ) -> [OmniAudioInputDevice] {
        let visible = devices.filter { $0.isCurrent || !hiddenUIDs.contains($0.uid) }
        return sortedByPreferredOrder(visible, orderIDs: orderUIDs, id: \.uid)
    }

    public static func organizeBluetoothDevices(
        _ devices: [OmniPeripheralInfo],
        orderIDs: [String],
        hiddenIDs: Set<String>
    ) -> [OmniPeripheralInfo] {
        let visible = devices.filter { !hiddenIDs.contains($0.id) }
        return sortedByPreferredOrder(visible, orderIDs: orderIDs, id: \.id)
    }

    /// 安全移动指定设备 ID 在有序列表中的位置（delta = -1 上移 / +1 下移），自动去重并钳制越界。
    public static func moved(_ currentIDs: [String], id: String, delta: Int) -> [String] {
        var deduplicated: [String] = []
        var seen = Set<String>()
        for item in currentIDs where seen.insert(item).inserted {
            deduplicated.append(item)
        }
        guard delta != 0, let sourceIndex = deduplicated.firstIndex(of: id) else {
            return deduplicated
        }
        let targetIndex = max(0, min(deduplicated.count - 1, sourceIndex + delta))
        guard targetIndex != sourceIndex else {
            return deduplicated
        }
        let moving = deduplicated.remove(at: sourceIndex)
        deduplicated.insert(moving, at: targetIndex)
        return deduplicated
    }

    private static func sortedByPreferredOrder<Element>(
        _ items: [Element],
        orderIDs: [String],
        id keyPath: KeyPath<Element, String>
    ) -> [Element] {
        guard !orderIDs.isEmpty else { return items }
        var rankByID: [String: Int] = [:]
        for (idx, itemID) in orderIDs.enumerated() where rankByID[itemID] == nil {
            rankByID[itemID] = idx
        }
        return items.enumerated().sorted { lhs, rhs in
            let lhsRank = rankByID[lhs.element[keyPath: keyPath]]
            let rhsRank = rankByID[rhs.element[keyPath: keyPath]]
            switch (lhsRank, rhsRank) {
            case let (l?, r?):
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return lhs.offset < rhs.offset
            }
        }.map(\.element)
    }
}
