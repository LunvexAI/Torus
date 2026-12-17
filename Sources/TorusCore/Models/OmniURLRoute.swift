import Foundation

/// Torus 原生 `torus://` URL Scheme 路由动作（供终端脚本、Raycast/Alfred 及本地工作流调用）
public enum OmniURLRoute: Sendable, Equatable {
    case openPanel(OmniPanelRoute?)
    case openClipboard
    case openSettings
    case engageAwake(mode: OmniAwakeMode, durationSeconds: Int?)
    case disengageAwake
    case applySceneProfile(OmniSceneProfile)
    case toggleDarkMode
    case toggleNightShift
    case toggleTrueTone
    case toggleMicMute
    case toggleOutputMute
    case lockScreen
    case sleepDisplay
    case startScreenCleaning
    case toggleKeyboardCleaning
    case pickScreenColor
    case toggleStageManager
    case toggleHiddenFiles
    case toggleDockAutoHide
    case emptyTrash
    case quitAllApps
    case ejectAllExternalVolumes
    case startFocusTimer(minutes: Int)
    case pauseFocusTimer
    case resumeFocusTimer
    case extendFocusTimer(minutes: Int)
    case stopFocusTimer
    case applyWindowLayout(OmniWindowLayoutPreset)
    case showLiveHUD(OmniLocalHUDPushPayload)
}

/// 确定性 URL Scheme 解析器（`torus://<host>/<action>?...`）
public enum OmniURLRouteParser: Sendable {
    public static func parse(_ url: URL) -> OmniURLRoute? {
        guard url.scheme?.lowercased() == "torus",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }

        let host = (components.host ?? "").lowercased()
        let pathParts = components.path
            .split(separator: "/")
            .map { $0.lowercased() }
        let queryItems = Dictionary(
            (components.queryItems ?? []).map { ($0.name.lowercased(), $0.value ?? "") },
            uniquingKeysWith: { _, latest in latest }
        )

        switch host {
        case "", "open", "panel":
            let tab = (pathParts.first ?? queryItems["route"] ?? "").lowercased()
            switch tab {
            case "": return .openPanel(nil)
            case "summary": return .openPanel(.summary)
            case "battery": return .openPanel(.batteryDetails)
            case "wifi": return .openPanel(.wifiDetails)
            case "ethernet": return .openPanel(.ethernetDetails)
            case "audio": return .openPanel(.audioDetails)
            case "nowplaying", "media": return .openPanel(.nowPlayingDetails)
            case "input": return .openPanel(.inputSourceList)
            case "vitals": return .openPanel(.systemVitalsDetails)
            case "plugin": return .openPanel(.pluginDetails)
            default: return nil
            }
        case "clipboard":
            return .openClipboard
        case "settings":
            return .openSettings
        case "awake":
            let action = pathParts.first ?? (queryItems["state"] ?? "on")
            if action == "off" || action == "stop" || action == "disable" {
                return .disengageAwake
            }
            if action == "on" || action == "start" || action == "enable" || action == "lock" || action == "display" {
                let rawMode = (queryItems["mode"] ?? (action == "display" ? "display" : "lock")).lowercased()
                let mode: OmniAwakeMode = (rawMode == "display" || rawMode == "displayalwayson")
                    ? .displayAlwaysOn
                    : .lockScreenAllowed
                let durationSeconds: Int? = {
                    guard let rawMin = queryItems["minutes"], let mins = Int(rawMin) else {
                        return nil
                    }
                    let clamped = max(1, min(1440, mins))
                    return clamped * 60
                }()
                return .engageAwake(mode: mode, durationSeconds: durationSeconds)
            }
            return nil
        case "profile":
            guard let target = (pathParts.first ?? queryItems["name"])?.lowercased() else {
                return nil
            }
            switch target {
            case "desk": return .applySceneProfile(.desk)
            case "eco", "batterysaver", "battery": return .applySceneProfile(.batterySaver)
            case "presentation", "meeting": return .applySceneProfile(.presentation)
            default: return nil
            }
        case "toggle":
            guard let target = pathParts.first?.lowercased() else { return nil }
            switch target {
            case "darkmode", "appearance": return .toggleDarkMode
            case "nightshift": return .toggleNightShift
            case "truetone": return .toggleTrueTone
            case "mic", "micmute": return .toggleMicMute
            case "mute", "outputmute": return .toggleOutputMute
            case "stagemanager": return .toggleStageManager
            case "hiddenfiles": return .toggleHiddenFiles
            case "dockautohide": return .toggleDockAutoHide
            default: return nil
            }
        case "action":
            guard let target = pathParts.first?.lowercased() else { return nil }
            switch target {
            case "lock", "lockscreen": return .lockScreen
            case "sleepdisplay", "displaysleep": return .sleepDisplay
            case "cleanscreen": return .startScreenCleaning
            case "cleankeyboard", "keyboardclean": return .toggleKeyboardCleaning
            case "colorpicker", "pickcolor": return .pickScreenColor
            case "emptytrash": return .emptyTrash
            case "quitallapps": return .quitAllApps
            case "ejectall", "eject": return .ejectAllExternalVolumes
            default: return nil
            }
        case "timer":
            let action = (pathParts.first ?? "start").lowercased()
            switch action {
            case "start", "on":
                let mins = Int(queryItems["minutes"] ?? "") ?? 25
                return .startFocusTimer(minutes: max(1, min(360, mins)))
            case "pause":
                return .pauseFocusTimer
            case "resume":
                return .resumeFocusTimer
            case "add", "extend":
                let mins = Int(queryItems["minutes"] ?? "") ?? 5
                return .extendFocusTimer(minutes: max(1, min(120, mins)))
            case "stop", "reset", "off":
                return .stopFocusTimer
            default:
                return nil
            }
        case "window":
            guard let target = pathParts.first?.lowercased() else { return nil }
            switch target {
            case "left", "lefthalf": return .applyWindowLayout(.leftHalf)
            case "right", "righthalf": return .applyWindowLayout(.rightHalf)
            case "top", "tophalf": return .applyWindowLayout(.topHalf)
            case "bottom", "bottomhalf": return .applyWindowLayout(.bottomHalf)
            case "center", "center80": return .applyWindowLayout(.center80)
            case "max", "maximize", "full": return .applyWindowLayout(.maximize)
            default: return nil
            }
        case "hud":
            let action = (pathParts.first ?? "show").lowercased()
            guard action == "show", let rawTitle = queryItems["title"] else { return nil }
            let progressVal = queryItems["progress"].flatMap(Double.init)
            let durationVal = queryItems["duration"].flatMap(Double.init)
            let payload = OmniLocalHUDPushPayload(
                symbolName: queryItems["symbol"],
                title: rawTitle,
                detail: queryItems["detail"],
                tint: queryItems["tint"],
                progress: progressVal,
                durationSeconds: durationVal,
                timestamp: Date().timeIntervalSince1970
            )
            guard let clean = payload.sanitized() else { return nil }
            return .showLiveHUD(clean)
        default:
            return nil
        }
    }
}
