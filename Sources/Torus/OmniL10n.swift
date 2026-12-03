import Foundation
import TorusCore

/// 轻量本地化辅助：统一从 Torus 模块资源包读取 `Localizable.strings`。
///
/// 支持用户在偏好设置中显式指定语言（"zh-Hans" / "en"），或默认跟随系统语言。
/// 新增语言只需在 `Sources/Torus/Localization/` 下新增 `<lang>.lproj/Localizable.strings`，
/// 并保持与现有文件完全相同的键集合（由 `LocalizationParityTests` 自动校验防漂移）。
@MainActor
public enum OmniL10n {
    /// 用户显式指定的语言（nil 表示跟随 macOS 系统首选项）
    public static var overrideLanguage: String? = nil {
        didSet {
            cachedBundle = nil
        }
    }

    private static var cachedBundle: Bundle? = nil

    /// SwiftPM 生成的 `Bundle.module` 只在「裸二进制 + 构建机绝对路径」下可靠：
    /// 打成 .app 后它查的是 `.app` 根目录，而资源按 Apple 规范应放在 `Contents/Resources`；
    /// 它的备用路径又是硬编码的构建机绝对路径，发布后必然 fatalError。
    /// 把资源挪到 .app 根目录虽能命中，却会让 codesign 判定 "unsealed contents present in the
    /// bundle root" 而破坏签名与公证。因此这里统一按标准布局显式解析，永不触碰 Bundle.module。
    private static var localizedResourceBundle: Bundle {
        let fileName = "Torus_Torus.bundle"
        if let url = Bundle.main.url(forResource: "Torus_Torus", withExtension: "bundle"),
           let bundle = Bundle(url: url) {
            return bundle
        }
        let sibling = Bundle.main.bundleURL.appendingPathComponent(fileName)
        if let bundle = Bundle(url: sibling) { return bundle }
        let inResources = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Resources/\(fileName)")
        if let bundle = Bundle(url: inResources) { return bundle }
        return Bundle.main
    }

    private static var didRegisterLocaleObserver = false

    private static var effectiveBundle: Bundle {
        registerLocaleObserverIfNeeded()
        if let cached = cachedBundle {
            return cached
        }
        let baseBundle = localizedResourceBundle
        let available = baseBundle.localizations

        // 「跟随系统」与「用户显式指定」统一走显式解析。
        // 关键：SwiftPM 的 .process 把 zh-Hans.lproj 小写化为 zh-hans.lproj，而系统的
        // 语言标识是 zh-Hans-US / zh-Hans；Foundation 的 NSLocalizedString 自动匹配对大小写敏感，
        // 无法命中，于是静默回退 en.lproj —— 这正是「系统是中文但界面是英文」的根因。
        let preferences: [String]
        if let lang = overrideLanguage {
            preferences = [lang]
        } else {
            preferences = Locale.preferredLanguages
        }

        let target = OmniLanguageResolver.resolve(
            preferredLanguages: preferences,
            availableLocalizations: available
        )
        if let target,
           let path = baseBundle.path(forResource: target, ofType: "lproj"),
           let langBundle = Bundle(path: path) {
            cachedBundle = langBundle
            return langBundle
        }
        cachedBundle = baseBundle
        return baseBundle
    }

    /// 系统语言在运行期间变化时，让下一次 tr() 重新解析，确保「跟随系统」名副其实。
    private static func registerLocaleObserverIfNeeded() {
        guard !didRegisterLocaleObserver else { return }
        didRegisterLocaleObserver = true
        NotificationCenter.default.addObserver(
            forName: NSLocale.currentLocaleDidChangeNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                OmniL10n.cachedBundle = nil
            }
        }
    }

    public static func tr(_ key: String, _ comment: String = "") -> String {
        NSLocalizedString(key, bundle: effectiveBundle, comment: comment)
    }

    public static func trFormat(_ key: String, _ args: CVarArg...) -> String {
        let format = NSLocalizedString(key, bundle: effectiveBundle, comment: "")
        return String(format: format, arguments: args)
    }
}
