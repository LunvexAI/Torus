import Foundation
#if canImport(AppKit)
import AppKit
#endif

/// 单个外置/可移动存储卷安全弹出的执行结果
public struct OmniVolumeEjectOutcome: Sendable, Equatable {
    public let volumeName: String
    public let mountPath: String
    public let succeeded: Bool
    public let errorMessage: String?

    public init(
        volumeName: String,
        mountPath: String,
        succeeded: Bool,
        errorMessage: String? = nil
    ) {
        self.volumeName = volumeName
        self.mountPath = mountPath
        self.succeeded = succeeded
        self.errorMessage = errorMessage
    }
}

/// 外置存储卷与可移动磁盘安全弹出引擎：严格区分只读根卷与 `/Volumes/` 下的外置卷，并返回系统底层真实卸载结果
public enum OmniVolumeEjector: Sendable {
    public static func ejectableVolumes(from volumes: [OmniMountedVolumeInfo]) -> [OmniMountedVolumeInfo] {
        volumes.filter(\.isEjectable)
    }

    public static func ejectVolume(mountPath: String, volumeName: String) -> OmniVolumeEjectOutcome {
        let trimmedPath = mountPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedPath.hasPrefix("/Volumes/"), trimmedPath != "/" else {
            return OmniVolumeEjectOutcome(
                volumeName: volumeName,
                mountPath: mountPath,
                succeeded: false,
                errorMessage: "Protected or non-external volume path."
            )
        }
        guard FileManager.default.fileExists(atPath: trimmedPath) else {
            return OmniVolumeEjectOutcome(
                volumeName: volumeName,
                mountPath: trimmedPath,
                succeeded: false,
                errorMessage: "Volume is no longer mounted."
            )
        }
        #if canImport(AppKit) && os(macOS)
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: URL(fileURLWithPath: trimmedPath))
            return OmniVolumeEjectOutcome(
                volumeName: volumeName,
                mountPath: trimmedPath,
                succeeded: true,
                errorMessage: nil
            )
        } catch {
            return OmniVolumeEjectOutcome(
                volumeName: volumeName,
                mountPath: trimmedPath,
                succeeded: false,
                errorMessage: error.localizedDescription
            )
        }
        #else
        return OmniVolumeEjectOutcome(
            volumeName: volumeName,
            mountPath: trimmedPath,
            succeeded: false,
            errorMessage: "Unsupported platform."
        )
        #endif
    }

    public static func ejectAll(_ volumes: [OmniMountedVolumeInfo]) -> [OmniVolumeEjectOutcome] {
        let targets = ejectableVolumes(from: volumes)
        return targets.map { vol in
            ejectVolume(mountPath: vol.mountPath, volumeName: vol.name)
        }
    }
}
