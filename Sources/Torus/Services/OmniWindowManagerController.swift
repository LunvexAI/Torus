import Foundation
import TorusCore
#if canImport(AppKit)
import AppKit
#endif
#if canImport(ApplicationServices)
import ApplicationServices
#endif

/// 命令面板窗口切换与 AX 基础分屏定位控制器（复用辅助功能权限）
@MainActor
public enum OmniWindowManagerController {
    #if canImport(AppKit)
    public static func listSwitchableWindows(limit: Int = 24) -> [OmniSwitchableWindowItem] {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let regularApps = Dictionary(
            uniqueKeysWithValues: NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier != selfPID }
                .map { ($0.processIdentifier, $0.localizedName ?? $0.bundleIdentifier ?? "App") }
        )

        guard let infoList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }

        var items: [OmniSwitchableWindowItem] = []
        var seenKeys = Set<String>()

        for entry in infoList {
            let layer = (entry[kCGWindowLayer as String] as? Int) ?? -1
            guard layer == 0,
                  let pid = entry[kCGWindowOwnerPID as String] as? Int32,
                  let appName = regularApps[pid] else {
                continue
            }
            let rawTitle = (entry[kCGWindowName as String] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let title = rawTitle.isEmpty ? appName : rawTitle
            if let boundsDict = entry[kCGWindowBounds as String] as? [String: Any],
               let w = boundsDict["Width"] as? Double,
               let h = boundsDict["Height"] as? Double,
               (w < 80 || h < 60) {
                continue
            }
            let key = "\(pid):\(title)"
            guard seenKeys.insert(key).inserted else { continue }
            items.append(OmniSwitchableWindowItem(pid: pid, ownerName: appName, windowTitle: title))
            if items.count >= limit { break }
        }
        return items
    }

    @discardableResult
    public static func focusWindow(pid: Int32, title: String) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else {
            return false
        }
        let activated = app.activate(options: [.activateAllWindows])
        #if canImport(ApplicationServices)
        if AXIsProcessTrusted() {
            let appEl = AXUIElementCreateApplication(pid)
            var windowsRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(appEl, kAXWindowsAttribute as CFString, &windowsRef) == .success,
               let axWindows = windowsRef as? [AXUIElement] {
                for win in axWindows {
                    var titleRef: CFTypeRef?
                    let winTitle = (AXUIElementCopyAttributeValue(win, kAXTitleAttribute as CFString, &titleRef) == .success)
                        ? (titleRef as? String)
                        : nil
                    if winTitle == title || title == app.localizedName {
                        AXUIElementPerformAction(win, kAXRaiseAction as CFString)
                        break
                    }
                }
            }
        }
        #endif
        return activated
    }

    public enum LayoutOutcome: Sendable, Equatable {
        case applied
        case missingAccessibilityPermission
        case noTargetWindow
    }

    public static func applyLayout(
        _ preset: OmniWindowLayoutPreset,
        preferredPID: Int32? = nil
    ) -> LayoutOutcome {
        #if canImport(ApplicationServices)
        guard AXIsProcessTrusted() else {
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            return .missingAccessibilityPermission
        }
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let targetPID: Int32? = {
            if let preferredPID, preferredPID != selfPID {
                return preferredPID
            }
            if let front = NSWorkspace.shared.frontmostApplication,
               front.processIdentifier != selfPID,
               front.activationPolicy == .regular {
                return front.processIdentifier
            }
            return listSwitchableWindows(limit: 1).first?.pid
        }()
        guard let pid = targetPID else {
            return .noTargetWindow
        }

        let appEl = AXUIElementCreateApplication(pid)
        var focusedRef: CFTypeRef?
        var targetWindow: AXUIElement?
        if AXUIElementCopyAttributeValue(appEl, kAXFocusedWindowAttribute as CFString, &focusedRef) == .success,
           let focused = focusedRef {
            targetWindow = unsafeDowncast(focused, to: AXUIElement.self)
        } else {
            var windowsRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(appEl, kAXWindowsAttribute as CFString, &windowsRef) == .success,
               let axWindows = windowsRef as? [AXUIElement],
               let first = axWindows.first {
                targetWindow = first
            }
        }
        guard let window = targetWindow else {
            return .noTargetWindow
        }

        let screen = screenContainingWindow(window) ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return .noTargetWindow }
        let targetRect = OmniWindowLayoutCalculator.targetFrame(for: preset, in: screen.visibleFrame)

        // AppKit 坐标系（左下角原点） -> Accessibility 坐标系（主屏左上角原点）
        let primaryScreenHeight = NSScreen.screens.first?.frame.height ?? screen.frame.maxY
        var axPosition = CGPoint(x: targetRect.minX, y: primaryScreenHeight - targetRect.maxY)
        var axSize = CGSize(width: targetRect.width, height: targetRect.height)

        if let posVal = AXValueCreate(.cgPoint, &axPosition) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, posVal)
        }
        if let sizeVal = AXValueCreate(.cgSize, &axSize) {
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeVal)
        }
        if let posVal = AXValueCreate(.cgPoint, &axPosition) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, posVal)
        }
        if let app = NSRunningApplication(processIdentifier: pid) {
            app.activate()
        }
        return .applied
        #else
        return .missingAccessibilityPermission
        #endif
    }

    #if canImport(ApplicationServices)
    private static func screenContainingWindow(_ window: AXUIElement) -> NSScreen? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posRef,
              let sizeRef else {
            return nil
        }
        var pt = CGPoint.zero
        var sz = CGSize.zero
        let posAX = unsafeDowncast(posRef, to: AXValue.self)
        let sizeAX = unsafeDowncast(sizeRef, to: AXValue.self)
        guard AXValueGetValue(posAX, .cgPoint, &pt),
              AXValueGetValue(sizeAX, .cgSize, &sz) else {
            return nil
        }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 900
        let centerX = pt.x + sz.width / 2.0
        let centerYAppKit = primaryHeight - (pt.y + sz.height / 2.0)
        let mid = CGPoint(x: centerX, y: centerYAppKit)
        return NSScreen.screens.first { $0.frame.contains(mid) }
    }
    #endif
    #endif
}
