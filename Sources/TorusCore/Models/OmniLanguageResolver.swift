import Foundation

/// 把「系统/用户语言标识」解析为资源包里**真实存在**的 .lproj 目录名。
///
/// 背景：SwiftPM 的 `resources: [.process("Localization")]` 会把 `zh-Hans.lproj` 规范化成
/// 全小写 `zh-hans.lproj`。Foundation 的自动本地化匹配（`NSLocalizedString(key:bundle:)`）
/// 对大小写敏感，于是系统的 `zh-Hans-US` / `zh-Hans` 无法命中 `zh-hans`，静默回退到 `en.lproj`。
/// 这就是「系统语言是中文但应用显示英文」的根因。
///
/// 这里不再依赖 Foundation 的隐式匹配，而是显式、大小写与连字符不敏感地选出目标目录名，
/// 让「跟随系统」与「用户显式指定」两条路径走完全相同的逻辑。
public enum OmniLanguageResolver {

    /// 统一为小写 + 下划线转连字符，消除 SwiftPM 小写化与 BCP-47 写法差异。
    public static func normalize(_ identifier: String) -> String {
        identifier
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
    }

    /// 从精确到宽泛生成候选：`zh-Hans-US` → `["zh-hans-us", "zh-hans", "zh"]`
    public static func candidates(for identifier: String) -> [String] {
        var parts = normalize(identifier).split(separator: "-").map(String.init)
        var result: [String] = []
        while !parts.isEmpty {
            result.append(parts.joined(separator: "-"))
            parts.removeLast()
        }
        return result
    }

    /// 返回 `availableLocalizations` 中**原样**的目录名（便于直接传给 path(forResource:)）。
    /// 匹配优先级：完整标识 → 逐级去后缀 → 语言主码兜底 → nil。
    public static func resolve(
        preferredLanguages: [String],
        availableLocalizations: [String]
    ) -> String? {
        guard !availableLocalizations.isEmpty else { return nil }
        let available = availableLocalizations.map { (original: $0, normalized: normalize($0)) }

        // 第一轮：精确/逐级匹配，保证 zh-Hans 命中的是 zh-hans 而不是别的中文变体
        for language in preferredLanguages {
            for candidate in candidates(for: language) {
                if let match = available.first(where: { $0.normalized == candidate }) {
                    return match.original
                }
            }
        }

        // 第二轮：仅按语言主码兜底（如 zh-Hant-TW → zh-hans、en-GB → en），
        // 避免地区变体用户被直接扔回英文。
        for language in preferredLanguages {
            guard let primary = normalize(language).split(separator: "-").first else { continue }
            if let match = available.first(where: {
                $0.normalized.split(separator: "-").first == primary
            }) {
                return match.original
            }
        }
        return nil
    }
}
