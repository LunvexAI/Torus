import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// 外接显示器分辨率与刷新率公开模式选项
public struct OmniDisplayModeOption: Sendable, Equatable, Hashable, Identifiable {
    public let width: Int
    public let height: Int
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let refreshRateHz: Int
    public let isHiDPI: Bool
    public let isCurrent: Bool

    public init(
        width: Int,
        height: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        refreshRateHz: Int,
        isHiDPI: Bool,
        isCurrent: Bool = false
    ) {
        self.width = width
        self.height = height
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.refreshRateHz = refreshRateHz
        self.isHiDPI = isHiDPI
        self.isCurrent = isCurrent
    }

    public var id: String {
        "\(width)x\(height)@\(refreshRateHz)Hz-\(isHiDPI ? "hidpi" : "lo")"
    }

    public var resolutionLabel: String {
        isHiDPI ? "\(width)×\(height) HiDPI" : "\(width)×\(height)"
    }

    public var displaySummary: String {
        OmniDisplayModeCatalog.formatSummary(
            width: width,
            height: height,
            refreshRateHz: refreshRateHz,
            isHiDPI: isHiDPI
        )
    }
}

/// 外接显示器旋转方向四档枚举（0° / 90° / 180° / 270°）
public enum OmniDisplayRotation: Int, CaseIterable, Sendable, Equatable, Hashable, Codable, Identifiable {
    case standard = 0
    case quarter = 90
    case half = 180
    case threeQuarter = 270

    public var id: Int { rawValue }

    /// 按 90° 倍数安全归一化（兼容负数与浮点误差角度）
    public init(degrees: Double) {
        let valid = degrees.isFinite ? degrees : 0.0
        let quarters = Int((valid / 90.0).rounded())
        let normalized = ((quarters % 4 + 4) % 4) * 90
        self = Self(rawValue: normalized) ?? .standard
    }

    public var shortLabel: String {
        "\(rawValue)°"
    }
}

/// 纯函数显示模式去重、HiDPI 择优与排序目录（可脱离 CoreGraphics 单测）
public enum OmniDisplayModeCatalog: Sendable {
    public static func formatSummary(
        width: Int,
        height: Int,
        refreshRateHz: Int,
        isHiDPI: Bool
    ) -> String {
        let base = isHiDPI ? "\(width)×\(height) HiDPI" : "\(width)×\(height)"
        if refreshRateHz > 0 {
            return "\(base) · \(refreshRateHz)Hz"
        }
        return base
    }

    public static func normalizeAndDeduplicate(
        _ rawModes: [OmniDisplayModeOption],
        limit: Int = 14
    ) -> [OmniDisplayModeOption] {
        guard limit > 0 else { return [] }
        let filtered = rawModes.filter { mode in
            mode.isCurrent || (mode.width >= 1024 && mode.height >= 640)
        }

        struct GroupKey: Hashable {
            let width: Int
            let height: Int
            let refreshRateHz: Int
        }

        var grouped: [GroupKey: OmniDisplayModeOption] = [:]
        for candidate in filtered {
            let key = GroupKey(width: candidate.width, height: candidate.height, refreshRateHz: candidate.refreshRateHz)
            guard let existing = grouped[key] else {
                grouped[key] = candidate
                continue
            }
            if isPreferred(candidate, over: existing) {
                grouped[key] = candidate
            }
        }

        let sorted = grouped.values.sorted { lhs, rhs in
            if lhs.width != rhs.width { return lhs.width > rhs.width }
            if lhs.height != rhs.height { return lhs.height > rhs.height }
            if lhs.isHiDPI != rhs.isHiDPI { return lhs.isHiDPI && !rhs.isHiDPI }
            if lhs.refreshRateHz != rhs.refreshRateHz { return lhs.refreshRateHz > rhs.refreshRateHz }
            if lhs.isCurrent != rhs.isCurrent { return lhs.isCurrent && !rhs.isCurrent }
            return lhs.pixelWidth > rhs.pixelWidth
        }

        guard sorted.count > limit else { return sorted }
        var clipped = Array(sorted.prefix(limit))
        if !clipped.contains(where: \.isCurrent),
           let currentOption = sorted.first(where: \.isCurrent) {
            clipped[limit - 1] = currentOption
        }
        return clipped
    }

    private static func isPreferred(_ candidate: OmniDisplayModeOption, over existing: OmniDisplayModeOption) -> Bool {
        if candidate.isCurrent != existing.isCurrent {
            return candidate.isCurrent
        }
        if candidate.isHiDPI != existing.isHiDPI {
            return candidate.isHiDPI
        }
        let candPixels = candidate.pixelWidth * candidate.pixelHeight
        let existPixels = existing.pixelWidth * existing.pixelHeight
        if candPixels != existPixels {
            return candPixels > existPixels
        }
        return false
    }
}

/// 基于 CoreGraphics 公开 API 的分辨率与刷新率切换服务（零私有 API、零管理员密码）
public enum OmniDisplayModeProvider {
    public static func currentModeSummary(for displayID: UInt32) -> String? {
        #if canImport(CoreGraphics) && os(macOS)
        guard let mode = CGDisplayCopyDisplayMode(displayID) else { return nil }
        let w = mode.width
        let h = mode.height
        guard w > 0, h > 0 else { return nil }
        let pw = mode.pixelWidth
        let hz = mode.refreshRate > 0 ? Int(mode.refreshRate.rounded()) : 0
        let hiDPI = pw >= w * 2
        return OmniDisplayModeCatalog.formatSummary(width: w, height: h, refreshRateHz: hz, isHiDPI: hiDPI)
        #else
        return nil
        #endif
    }

    public static func availableModes(for displayID: UInt32, limit: Int = 14) -> [OmniDisplayModeOption] {
        #if canImport(CoreGraphics) && os(macOS)
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        guard let rawArray = CGDisplayCopyAllDisplayModes(displayID, options) as? [CGDisplayMode] else {
            return []
        }
        let currentMode = CGDisplayCopyDisplayMode(displayID)
        let curW = currentMode?.width ?? -1
        let curH = currentMode?.height ?? -1
        let curPW = currentMode?.pixelWidth ?? -1
        let curPH = currentMode?.pixelHeight ?? -1
        let curHz = currentMode.map { $0.refreshRate > 0 ? Int($0.refreshRate.rounded()) : 0 } ?? -1

        let mapped: [OmniDisplayModeOption] = rawArray.compactMap { mode in
            guard mode.isUsableForDesktopGUI() else { return nil }
            let w = mode.width
            let h = mode.height
            let pw = mode.pixelWidth
            let ph = mode.pixelHeight
            guard w > 0, h > 0, pw > 0, ph > 0 else { return nil }
            let hz = mode.refreshRate > 0 ? Int(mode.refreshRate.rounded()) : 0
            let hiDPI = pw >= w * 2
            let isCur = (w == curW && h == curH && pw == curPW && ph == curPH && hz == curHz)
            return OmniDisplayModeOption(
                width: w,
                height: h,
                pixelWidth: pw,
                pixelHeight: ph,
                refreshRateHz: hz,
                isHiDPI: hiDPI,
                isCurrent: isCur
            )
        }
        return OmniDisplayModeCatalog.normalizeAndDeduplicate(mapped, limit: limit)
        #else
        return []
        #endif
    }

    public static func applyMode(_ option: OmniDisplayModeOption, to displayID: UInt32) -> Bool {
        #if canImport(CoreGraphics) && os(macOS)
        let queryOptions = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        guard let rawArray = CGDisplayCopyAllDisplayModes(displayID, queryOptions) as? [CGDisplayMode] else {
            return false
        }
        let candidates = rawArray.filter { mode in
            guard mode.isUsableForDesktopGUI() else { return false }
            let hz = mode.refreshRate > 0 ? Int(mode.refreshRate.rounded()) : 0
            let hiDPI = mode.pixelWidth >= mode.width * 2
            return mode.width == option.width
                && mode.height == option.height
                && hiDPI == option.isHiDPI
                && hz == option.refreshRateHz
        }
        guard let matched = candidates.max(by: { $0.pixelWidth < $1.pixelWidth }) else {
            return false
        }
        let status = CGDisplaySetDisplayMode(displayID, matched, nil)
        guard status == .success else {
            return false
        }
        // 回读系统实际生效的显示模式，绝不返回假成功
        guard let verified = CGDisplayCopyDisplayMode(displayID) else {
            return false
        }
        let verifiedHiDPI = verified.pixelWidth >= verified.width * 2
        return verified.width == option.width
            && verified.height == option.height
            && verifiedHiDPI == option.isHiDPI
        #else
        return false
        #endif
    }

    private typealias SLSSetDisplayRotationFn = @convention(c) (UInt32, Int32) -> Int32

    private static let slsSetDisplayRotation: SLSSetDisplayRotationFn? = {
        #if canImport(CoreGraphics) && os(macOS)
        let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
        guard let handle = dlopen(path, RTLD_LAZY),
              let sym = dlsym(handle, "SLSSetDisplayRotation") else {
            return nil
        }
        return unsafeBitCast(sym, to: SLSSetDisplayRotationFn.self)
        #else
        return nil
        #endif
    }()

    public static func currentRotation(for displayID: UInt32) -> OmniDisplayRotation {
        #if canImport(CoreGraphics) && os(macOS)
        return OmniDisplayRotation(degrees: CGDisplayRotation(displayID))
        #else
        return .standard
        #endif
    }

    public static func canRotateDisplay(_ displayID: UInt32) -> Bool {
        #if arch(arm64) && canImport(CoreGraphics) && os(macOS)
        return CGDisplayIsBuiltin(displayID) == 0
            && CGDisplayMirrorsDisplay(displayID) == kCGNullDirectDisplay
            && slsSetDisplayRotation != nil
        #else
        return false
        #endif
    }

    public static func applyRotation(_ rotation: OmniDisplayRotation, to displayID: UInt32) -> Bool {
        #if arch(arm64) && canImport(CoreGraphics) && os(macOS)
        guard canRotateDisplay(displayID), let fn = slsSetDisplayRotation else {
            return false
        }
        let status = fn(displayID, Int32(rotation.rawValue))
        guard status == CGError.success.rawValue else {
            return false
        }
        // 回读验证旋转角度真实生效，绝不假成功
        return currentRotation(for: displayID) == rotation
        #else
        return false
        #endif
    }
}
