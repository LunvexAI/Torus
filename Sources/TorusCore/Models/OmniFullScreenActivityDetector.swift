import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(AppKit)
import AppKit
#endif

/// 全屏前台应用探测器（用于全屏游戏/视频/演示期间抑制自动更新弹窗抢焦）
public enum OmniFullScreenActivityDetector: Sendable {
    private static let ignoredOwnerNames: Set<String> = [
        "Window Server",
        "Dock",
        "Finder",
        "Control Center",
        "NotificationCenter",
        "Spotlight",
        "SystemUIServer"
    ]

    /// 纯值几何判断：检查窗口矩形是否以容差比例覆盖整个屏幕区域
    public static func isWindowCoveringScreen(
        windowBounds: CGRect,
        screenFrame: CGRect,
        tolerance: CGFloat = 0.98
    ) -> Bool {
        guard windowBounds.width > 0, windowBounds.height > 0,
              screenFrame.width > 0, screenFrame.height > 0 else {
            return false
        }
        let ratio = max(0.5, min(1.0, tolerance))
        let intersection = windowBounds.intersection(screenFrame)
        guard !intersection.isNull else { return false }
        return intersection.width >= screenFrame.width * ratio
            && intersection.height >= screenFrame.height * ratio
    }

    /// 查询当前桌面是否存在其他进程的全屏全遮挡窗口
    @MainActor
    public static func isAnotherAppInFullScreen(
        currentProcessID: Int32 = ProcessInfo.processInfo.processIdentifier
    ) -> Bool {
        #if canImport(AppKit) && canImport(CoreGraphics)
        let screens = NSScreen.screens
        guard !screens.isEmpty,
              let rawList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        let mainScreenHeight = screens.first?.frame.maxY ?? 0

        for entry in rawList {
            let layer = (entry[kCGWindowLayer as String] as? Int) ?? -1
            guard layer == 0 else { continue }
            guard let ownerPID = entry[kCGWindowOwnerPID as String] as? Int32,
                  ownerPID != currentProcessID else {
                continue
            }
            let ownerName = (entry[kCGWindowOwnerName as String] as? String) ?? ""
            if ignoredOwnerNames.contains(ownerName) {
                continue
            }
            if let alpha = entry[kCGWindowAlpha as String] as? Double, alpha <= 0.01 {
                continue
            }
            guard let boundsDict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let cgBounds = CGRect(dictionaryRepresentation: boundsDict) else {
                continue
            }
            // CGWindowBounds 原点在主屏左上角，转换为 AppKit 全局屏幕坐标系再做重叠比例核验
            let convertedRect = CGRect(
                x: cgBounds.origin.x,
                y: mainScreenHeight - cgBounds.origin.y - cgBounds.height,
                width: cgBounds.width,
                height: cgBounds.height
            )
            for screen in screens {
                if isWindowCoveringScreen(windowBounds: convertedRect, screenFrame: screen.frame)
                    || isWindowCoveringScreen(windowBounds: cgBounds, screenFrame: screen.frame) {
                    return true
                }
            }
        }
        return false
        #else
        _ = currentProcessID
        return false
        #endif
    }
}
