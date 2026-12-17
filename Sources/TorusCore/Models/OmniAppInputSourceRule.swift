import Foundation

/// 按前台应用自动切换系统键盘输入法的单条规则
public struct OmniAppInputSourceRule: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: UUID
    public var bundleIdentifier: String
    public var appName: String
    public var inputSourceID: String
    public var inputSourceName: String
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        bundleIdentifier: String,
        appName: String,
        inputSourceID: String,
        inputSourceName: String,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.bundleIdentifier = OmniAppInputSourceMatcher.normalizeBundleID(bundleIdentifier)
        self.appName = appName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.inputSourceID = inputSourceID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.inputSourceName = inputSourceName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.isEnabled = isEnabled
    }
}

/// 按应用自动切换输入法纯函数匹配器：隔离边界判定、避免自身窗口及同输入法重复切换抖动
public enum OmniAppInputSourceMatcher: Sendable {
    public static func normalizeBundleID(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public static func resolveTargetInputSource(
        forBundleID bundleID: String,
        rules: [OmniAppInputSourceRule],
        currentInputSourceID: String?,
        autoSwitchEnabled: Bool,
        excludedBundleIDs: Set<String> = []
    ) -> OmniAppInputSourceRule? {
        guard autoSwitchEnabled else { return nil }
        let normalizedTarget = normalizeBundleID(bundleID)
        guard !normalizedTarget.isEmpty else { return nil }

        let normalizedExcluded = Set(excludedBundleIDs.map(normalizeBundleID))
        guard !normalizedExcluded.contains(normalizedTarget) else { return nil }

        guard let matched = rules.first(where: { rule in
            rule.isEnabled
                && !rule.inputSourceID.isEmpty
                && normalizeBundleID(rule.bundleIdentifier) == normalizedTarget
        }) else {
            return nil
        }

        if let currentInputSourceID, currentInputSourceID == matched.inputSourceID {
            return nil
        }
        return matched
    }

    public static func upsertRule(
        _ rule: OmniAppInputSourceRule,
        in rules: [OmniAppInputSourceRule]
    ) -> [OmniAppInputSourceRule] {
        let normalizedTarget = normalizeBundleID(rule.bundleIdentifier)
        guard !normalizedTarget.isEmpty, !rule.inputSourceID.isEmpty else {
            return rules
        }
        var updated = rules
        if let existingIndex = updated.firstIndex(where: { normalizeBundleID($0.bundleIdentifier) == normalizedTarget }) {
            let preservedID = updated[existingIndex].id
            var replacement = rule
            replacement.id = preservedID
            replacement.bundleIdentifier = normalizedTarget
            updated[existingIndex] = replacement
        } else {
            var inserted = rule
            inserted.bundleIdentifier = normalizedTarget
            updated.append(inserted)
        }
        return updated
    }
}
