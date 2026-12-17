import Foundation
import CoreGraphics

/// 基础窗口分屏布局预设
public enum OmniWindowLayoutPreset: String, CaseIterable, Identifiable, Sendable, Codable, Hashable {
    case leftHalf
    case rightHalf
    case topHalf
    case bottomHalf
    case center80
    case maximize

    public var id: String { rawValue }
}

/// 可在 `⌘K` 命令面板快速检索激活的当前运行窗口
public struct OmniSwitchableWindowItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let pid: Int32
    public let ownerName: String
    public let windowTitle: String

    public init(pid: Int32, ownerName: String, windowTitle: String) {
        self.pid = pid
        self.ownerName = ownerName
        self.windowTitle = windowTitle
        self.id = "\(pid):\(ownerName):\(windowTitle)"
    }
}

/// 纯函数窗口分屏几何计算器（基于 AppKit 屏幕坐标系 visibleFrame）
public enum OmniWindowLayoutCalculator: Sendable {
    public static func targetFrame(
        for preset: OmniWindowLayoutPreset,
        in visibleFrame: CGRect
    ) -> CGRect {
        let minX = visibleFrame.minX.rounded()
        let minY = visibleFrame.minY.rounded()
        let width = max(120, visibleFrame.width.rounded())
        let height = max(120, visibleFrame.height.rounded())

        switch preset {
        case .leftHalf:
            let w = (width / 2.0).rounded()
            return CGRect(x: minX, y: minY, width: w, height: height)
        case .rightHalf:
            let w = (width / 2.0).rounded()
            return CGRect(x: minX + width - w, y: minY, width: w, height: height)
        case .topHalf:
            let h = (height / 2.0).rounded()
            return CGRect(x: minX, y: minY + height - h, width: width, height: h)
        case .bottomHalf:
            let h = (height / 2.0).rounded()
            return CGRect(x: minX, y: minY, width: width, height: h)
        case .center80:
            let w = (width * 0.80).rounded()
            let h = (height * 0.80).rounded()
            let x = (minX + (width - w) / 2.0).rounded()
            let y = (minY + (height - h) / 2.0).rounded()
            return CGRect(x: x, y: y, width: w, height: h)
        case .maximize:
            return CGRect(x: minX, y: minY, width: width, height: height)
        }
    }
}
