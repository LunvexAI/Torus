import Foundation
import Combine
import TorusCore

/// 逐项设备状态采集开关运行时控制器（统一持久化、同步 Provider 与联动关闭对应菜单栏胶囊）
@MainActor
public final class OmniVitalsCollectorController: ObservableObject {
    public static let shared = OmniVitalsCollectorController()

    @Published public private(set) var flags: OmniVitalsCollectorFlags
    private let store: OmniVitalsCollectorStore

    /// 由宿主 App 注入，用于将最新开关下发给 `OmniSystemVitalsProvider` 并联动关闭对应菜单栏胶囊
    public var onFlagsChanged: ((OmniVitalsCollectorFlags) -> Void)?

    private init(store: OmniVitalsCollectorStore = OmniVitalsCollectorStore()) {
        self.store = store
        self.flags = store.load()
    }

    public func setEnabled(_ enabled: Bool, for kind: OmniVitalsCollectorKind) {
        var next = flags
        next.setEnabled(enabled, for: kind)
        apply(next)
    }

    public func applyPreset(_ preset: OmniVitalsCollectorPreset) {
        apply(preset.flags)
    }

    private func apply(_ next: OmniVitalsCollectorFlags) {
        guard next != flags else { return }
        flags = next
        store.save(next)
        onFlagsChanged?(next)
    }
}
