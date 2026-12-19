import SwiftUI
import TorusCore
#if canImport(ServiceManagement)
import ServiceManagement
#endif

/// 独立设置窗口内承载的新手引导视图（遵循 Apple HIG 与《Develop in Swift Tutorials》Onboarding 规范）。
///
/// 核心流程与交互契约（用户明确要求）：
/// 1. 首次启动（或两项核心权限尚未全部授权完成）时，**不弹出菜单栏下拉框**、**不自动触发任何系统 TCC 权限弹窗**，
///    而是先打开独立设置窗口进入本新手引导页；
/// 2. 顶部预留充足的左上角红黄绿窗口控制按钮安全间距（`topTrafficLightSafeInset = 44pt`），将头部与分隔线显著下移，杜绝黑线紧贴按钮；
/// 3. 引导用户按清晰步骤依次开启 **步骤 1：蓝牙权限** 和 **步骤 2：Wi-Fi 定位权限**；
/// 4. 蓝牙权限与定位权限状态均与 macOS 系统真实 TCC 授权状态严格绑定（拒绝时如实显示橙色「已拒绝」并提供打开系统设置入口，绝不伪造已授权）；
/// 5. **仅当两项权限均授权完成且状态均变为绿色「已授权」后**，底部「确认并开始使用」按钮才解锁可点击；点击后关闭引导页并自动打开菜单栏下拉框展示完整控制台。
@MainActor
public struct OmniOnboardingView: View {
    @ObservedObject public var viewModel: OmniConsoleViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var launchAtLoginEnabled = false

    /// 左上角红黄绿窗口控制按钮下方的顶部呼吸安全区高度，确保内容与分隔线绝不紧贴窗口按钮。
    public static let topTrafficLightSafeInset: CGFloat = OmniSettingsWindowGeometry.titlebarSafeInset

    private var scene: OmniSceneState { viewModel.scene }
    private var brandAccent: Color {
        OmniDesign.accent(for: scene.accentTheme, visualTheme: scene.visualTheme, colorScheme: colorScheme)
    }
    private var btAuth: OmniBluetoothAuthorization { scene.bluetoothAuthorization }
    private var btGranted: Bool { btAuth.isGranted }
    private var wifiAuth: OmniWiFiLocationAuthorization { scene.wifiScanState.locationAuthorization }
    private var wifiGranted: Bool { wifiAuth.isUsableForWiFiScan }

    /// 仅当蓝牙权限与 Wi-Fi 定位权限两项均真实授权完成（双绿）时，才允许点击确认开始使用。
    private var allPermissionsGranted: Bool {
        btGranted && wifiGranted
    }

    public init(viewModel: OmniConsoleViewModel) {
        self.viewModel = viewModel
    }

    private var btStateKey: String {
        switch btAuth {
        case .allowedAlways:
            return "onboarding.state.granted"
        case .denied, .restricted:
            return "onboarding.state.denied"
        case .notDetermined:
            return "onboarding.state.pending"
        }
    }

    private var btStateTint: Color {
        switch btAuth {
        case .allowedAlways:
            return .green
        case .denied, .restricted:
            return .orange
        case .notDetermined:
            return .secondary
        }
    }

    private var wifiStateKey: String {
        if wifiGranted { return "onboarding.state.granted" }
        if wifiAuth == .denied || wifiAuth == .restricted { return "onboarding.state.denied" }
        return "onboarding.state.pending"
    }

    private var wifiStateTint: Color {
        if wifiGranted { return .green }
        if wifiAuth == .denied || wifiAuth == .restricted { return .orange }
        return .secondary
    }

    public var body: some View {
        VStack(spacing: 0) {
            // 顶部红黄绿窗口控制按钮安全区与浏览器式窗口拖动条：彻底拉开顶部区域与窗口控制按钮的距离
            OmniWindowTitlebarDragStrip(height: Self.topTrafficLightSafeInset)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 12) {
                    brandHeader

                    OmniBrandDivider()
                        .opacity(0.55)
                        .padding(.vertical, 1)

                    permissionsSection

                    optionalPermissionsAndFeaturesSection

                    optionalModulesSection

                    anatomySection

                    menuBarTipCard

                    dockIconTipCard
                }
                .frame(maxWidth: 820, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity)
            }
            .omniSoftScrollEdge(.vertical)
            .scrollBounceBehavior(.basedOnSize)

            OmniChromeDivider()

            footerBar
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
        }
        .tint(brandAccent)
        .onAppear {
            syncOnboardingLaunchAtLoginStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            syncOnboardingLaunchAtLoginStatus()
        }
    }

    private func syncOnboardingLaunchAtLoginStatus() {
        #if canImport(ServiceManagement)
        if #available(macOS 13.0, *) {
            launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
        }
        #endif
    }

    // MARK: - 1. 品牌欢迎头部
    private var brandHeader: some View {
        HStack(spacing: 14) {
            Image(nsImage: OmniWidgetRenderer.renderDockIcon(
                scene: OmniSceneState(
                    batteryLevel: 0.86,
                    isCharging: true,
                    isPluggedIn: true,
                    masterVolume: 0.75,
                    dockBackgroundStyle: .brand,
                    volumeIndicatorStyle: .dots
                ),
                pixelSize: 128
            ))
            .resizable()
            .frame(width: 58, height: 58)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(OmniL10n.tr("onboarding.title"))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    Text(OmniL10n.tr("app.edition"))
                        .font(.system(size: 10, weight: .bold).monospaced())
                        .foregroundStyle(brandAccent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(brandAccent.opacity(0.14))
                        .clipShape(Capsule())
                }
                Text(OmniL10n.tr("onboarding.subtitle"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - 2. 依次开启蓝牙权限与 Wi-Fi 定位权限双步骤卡片
    private var permissionsSection: some View {
        let grantedCount = (btGranted ? 1 : 0) + (wifiGranted ? 1 : 0)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionTitle(OmniL10n.tr("onboarding.section.permissions"))
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: allPermissionsGranted ? "checkmark.seal.fill" : "shield.lefthalf.filled")
                        .font(.system(size: 11, weight: .semibold))
                    Text("\(grantedCount) / 2")
                        .font(.caption2.monospacedDigit().weight(.bold))
                }
                .foregroundStyle(allPermissionsGranted ? Color.green : brandAccent)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background((allPermissionsGranted ? Color.green : brandAccent).opacity(0.12))
                .clipShape(Capsule())
            }

            HStack(alignment: .top, spacing: 12) {
                bluetoothPermissionCard
                wifiPermissionCard
            }
        }
    }

    private var bluetoothPermissionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill((btGranted ? Color.green : brandAccent).opacity(0.16))
                    .frame(width: 30, height: 30)
                    .overlay(
                        Image(systemName: btGranted ? "checkmark" : "dot.radiowaves.left.and.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(btGranted ? Color.green : brandAccent)
                    )
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("STEP 1")
                            .font(.system(size: 9, weight: .heavy).monospaced())
                            .foregroundStyle(btGranted ? Color.green : brandAccent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background((btGranted ? Color.green : brandAccent).opacity(0.14))
                            .clipShape(Capsule())
                        Text(OmniL10n.tr("onboarding.permission.bluetooth.title"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(OmniL10n.tr("onboarding.permission.bluetooth.desc"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: btGranted ? "checkmark.circle.fill" : (btAuth == .denied || btAuth == .restricted ? "exclamationmark.triangle.fill" : "circle.dotted"))
                        .font(.system(size: 10, weight: .semibold))
                    Text(OmniL10n.tr(btStateKey))
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(btStateTint)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(btStateTint.opacity(0.14))
                .clipShape(Capsule())

                Spacer()

                if !btGranted {
                    if btAuth == .denied || btAuth == .restricted {
                        Button(OmniL10n.tr("onboarding.btn.openSettings")) {
                            viewModel.onOpenOnboardingSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth")
                        }
                        .omniGlassActionButton(prominent: true, tint: .orange)
                        .controlSize(.small)
                    } else {
                        Button(OmniL10n.tr("onboarding.btn.grant")) {
                            viewModel.onRequestBluetoothPermission()
                        }
                        .omniGlassActionButton(prominent: true, tint: brandAccent)
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius, tint: btGranted ? Color.green.opacity(0.14) : nil, emphasized: btGranted)
    }

    private var wifiPermissionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill((wifiGranted ? Color.green : brandAccent).opacity(0.16))
                    .frame(width: 30, height: 30)
                    .overlay(
                        Image(systemName: wifiGranted ? "checkmark" : "location.fill.viewfinder")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(wifiGranted ? Color.green : brandAccent)
                    )
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("STEP 2")
                            .font(.system(size: 9, weight: .heavy).monospaced())
                            .foregroundStyle(wifiGranted ? Color.green : brandAccent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background((wifiGranted ? Color.green : brandAccent).opacity(0.14))
                            .clipShape(Capsule())
                        Text(OmniL10n.tr("onboarding.permission.wifi.title"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(OmniL10n.tr("onboarding.permission.wifi.desc"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: wifiGranted ? "checkmark.circle.fill" : (wifiAuth == .denied || wifiAuth == .restricted ? "exclamationmark.triangle.fill" : "circle.dotted"))
                        .font(.system(size: 10, weight: .semibold))
                    Text(OmniL10n.tr(wifiStateKey))
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(wifiStateTint)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(wifiStateTint.opacity(0.14))
                .clipShape(Capsule())

                Spacer()

                if !wifiGranted {
                    if wifiAuth == .denied || wifiAuth == .restricted {
                        Button(OmniL10n.tr("console.drill.wifi.scan.btn.locationSettings")) {
                            viewModel.onOpenOnboardingSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")
                        }
                        .omniGlassActionButton(prominent: true, tint: .orange)
                        .controlSize(.small)
                    } else {
                        Button(OmniL10n.tr("onboarding.btn.grant")) {
                            viewModel.onRequestWiFiLocationPermission()
                        }
                        .omniGlassActionButton(prominent: true, tint: brandAccent)
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius, tint: wifiGranted ? Color.green.opacity(0.14) : nil, emphasized: wifiGranted)
    }

    // MARK: - 2.5 可选授权与按需功能推荐（引导开启曲目同步、辅助功能、截图自动收纳、开机启动）
    private var optionalPermissionsAndFeaturesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(OmniL10n.tr("onboarding.section.optionalPermissions"))

            VStack(spacing: 8) {
                // 1. 辅助功能权限（剪贴板自动粘贴 / 全局媒体控制回退）
                HStack(spacing: 10) {
                    Image(systemName: viewModel.isAccessibilityTrusted ? "checkmark.shield.fill" : "hand.raised.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(viewModel.isAccessibilityTrusted ? Color.green : .orange)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(OmniL10n.tr("onboarding.optPerm.accessibility.title"))
                                .font(.system(size: 12, weight: .semibold))
                            Text(OmniL10n.tr(viewModel.isAccessibilityTrusted ? "onboarding.state.granted" : "onboarding.state.optionalPending"))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(viewModel.isAccessibilityTrusted ? Color.green : .orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background((viewModel.isAccessibilityTrusted ? Color.green : Color.orange).opacity(0.14))
                                .clipShape(Capsule())
                        }
                        Text(OmniL10n.tr("onboarding.optPerm.accessibility.desc"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    if !viewModel.isAccessibilityTrusted {
                        Button(OmniL10n.tr("onboarding.btn.grant")) {
                            viewModel.onRequestAccessibilityPermission()
                        }
                        .omniGlassActionButton(prominent: true, tint: brandAccent)
                        .controlSize(.small)
                    }
                }
                .padding(10)
                .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)

                // 2. 正在播放曲目同步与精准控制（Apple Music / Spotify）
                HStack(spacing: 10) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(scene.readsRunningMediaTrackInfo ? brandAccent : .secondary)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(OmniL10n.tr("onboarding.optPerm.nowPlaying.title"))
                            .font(.system(size: 12, weight: .semibold))
                        Text(OmniL10n.tr("onboarding.optPerm.nowPlaying.desc"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { scene.readsRunningMediaTrackInfo },
                            set: { enabled in
                                viewModel.onUpdateReadsRunningMediaTrackInfo(enabled)
                            }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
                }
                .padding(10)
                .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius, tint: scene.readsRunningMediaTrackInfo ? brandAccent.opacity(0.10) : nil, emphasized: scene.readsRunningMediaTrackInfo)

                // 3. 系统截图自动收纳 + 开机启动（双列紧凑卡）
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(scene.clipboardPreferences.autoCollectScreenshots ? brandAccent : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(OmniL10n.tr("onboarding.optPerm.screenshots.title"))
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(OmniL10n.tr("onboarding.optPerm.screenshots.desc"))
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 4)
                        Toggle(
                            "",
                            isOn: Binding(
                                get: { scene.clipboardPreferences.autoCollectScreenshots },
                                set: { enabled in
                                    var next = scene.clipboardPreferences
                                    next.autoCollectScreenshots = enabled
                                    viewModel.onUpdateClipboardPreferences(next)
                                }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)

                    HStack(spacing: 8) {
                        Image(systemName: "power")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(launchAtLoginEnabled ? brandAccent : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(OmniL10n.tr("settings.general.toggle.launchAtLogin"))
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(OmniL10n.tr("onboarding.optPerm.launchAtLogin.desc"))
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 4)
                        Toggle(
                            "",
                            isOn: Binding(
                                get: { launchAtLoginEnabled },
                                set: { enabled in
                                    #if canImport(ServiceManagement)
                                    if #available(macOS 13.0, *) {
                                        do {
                                            if enabled {
                                                try SMAppService.mainApp.register()
                                            } else {
                                                try SMAppService.mainApp.unregister()
                                            }
                                            launchAtLoginEnabled = (SMAppService.mainApp.status == .enabled)
                                        } catch {
                                            syncOnboardingLaunchAtLoginStatus()
                                        }
                                    }
                                    #endif
                                }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
                }
            }
        }
    }

    // MARK: - 3. 可选多胶囊状态栏引导（默认全部关闭，不阻塞开始使用）
    private var optionalModulesSection: some View {
        let visibleCapsules = OmniMenuBarCapsuleKind.optionalKinds.filter { $0 != .plugin }
        let enabledCount = visibleCapsules.filter { scene.isCapsuleEnabled($0) }.count
        let columns = [
            GridItem(.adaptive(minimum: 196), spacing: 8)
        ]
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    sectionTitle(OmniL10n.tr("onboarding.section.featurePreset"))
                    Spacer()
                    let enabledSet = Set(scene.enabledPopupSections)
                    ForEach(OmniFeatureSuitePreset.allCases) { preset in
                        let isMatched = (enabledSet == Set(preset.enabledSections))
                        Button {
                            viewModel.onApplyFeatureSuitePreset(preset)
                        } label: {
                            Text(OmniL10n.tr("sectionOrder.preset." + preset.rawValue))
                                .font(.system(size: 11, weight: isMatched ? .semibold : .medium))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(isMatched ? brandAccent.opacity(0.16) : Color.primary.opacity(0.06))
                                .foregroundStyle(isMatched ? brandAccent : Color.primary.opacity(0.86))
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(isMatched ? brandAccent.opacity(0.42) : Color.clear, lineWidth: 0.9)
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text(OmniL10n.tr("onboarding.featurePreset.subtitle"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)

            HStack {
                sectionTitle(OmniL10n.tr("onboarding.section.optional"))
                Spacer()
                Text(
                    enabledCount > 0
                        ? OmniL10n.trFormat("onboarding.optional.enabledCount", enabledCount)
                        : OmniL10n.tr("onboarding.state.disabledByDefault")
                )
                .font(.caption2.weight(.semibold))
                .foregroundStyle(enabledCount > 0 ? brandAccent : .secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background((enabledCount > 0 ? brandAccent : Color.secondary).opacity(0.12))
                .clipShape(Capsule())
            }

            Text(OmniL10n.tr("onboarding.optional.subtitle"))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(visibleCapsules) { kind in
                    optionalCapsuleTile(kind)
                }
            }
        }
    }

    private func optionalCapsuleTile(_ kind: OmniMenuBarCapsuleKind) -> some View {
        let enabled = scene.isCapsuleEnabled(kind)
        let badgeTint = enabled ? brandAccent : Color.secondary
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                onboardingCapsuleBadge(for: kind, tint: badgeTint)
                Text(OmniL10n.tr("capsule.title." + kind.rawValue))
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 4)
                Toggle(
                    "",
                    isOn: Binding(
                        get: { scene.isCapsuleEnabled(kind) },
                        set: { viewModel.onUpdateCapsuleEnabled(kind, $0) }
                    )
                )
                .labelsHidden()
                .toggleStyle(OmniSwitchToggleStyle(theme: scene.accentTheme))
            }
            Text(OmniL10n.tr("capsule.shortDesc." + kind.rawValue))
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .omniGlassCard(
            cornerRadius: 11,
            tint: enabled ? brandAccent.opacity(0.10) : nil,
            emphasized: enabled
        )
    }

    @ViewBuilder
    private func onboardingCapsuleBadge(for kind: OmniMenuBarCapsuleKind, tint: Color) -> some View {
        Group {
            switch kind {
            case .cpu: Text("CPU")
            case .gpu: Text("GPU")
            case .memory: Text("RAM")
            case .network: Text("NET")
            case .temperature: Text("TEMP")
            case .fps: Text("FPS")
            case .disk: Text("SSD")
            case .power: Text("PWR")
            case .plugin: Text("JSON")
            case .clipboard: Image(systemName: "doc.on.clipboard")
            case .focusMic: Image(systemName: "mic.fill")
            case .vitals: Image(systemName: "gauge.with.dots.needle.33percent")
            case .nowPlaying: Image(systemName: "music.note")
            case .workBreak: Image(systemName: "cup.and.saucer.fill")
            case .primary: Image(systemName: "circle.dotted")
            }
        }
        .font(.system(size: 9, weight: .bold).monospaced())
        .foregroundStyle(tint)
        .padding(.horizontal, 5)
        .frame(height: 18)
        .background(tint.opacity(0.15))
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }

    // MARK: - 4. 三合一状态图标图解
    private var anatomySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle(OmniL10n.tr("onboarding.section.anatomy"))

            HStack(alignment: .top, spacing: 10) {
                anatomyCard(
                    icon: "circle.dashed.inset.filled",
                    tint: .green,
                    title: OmniL10n.tr("onboarding.anatomy.outer.title"),
                    desc: OmniL10n.tr("onboarding.anatomy.outer.desc")
                )
                anatomyCard(
                    icon: "wifi",
                    tint: brandAccent,
                    title: OmniL10n.tr("onboarding.anatomy.center.title"),
                    desc: OmniL10n.tr("onboarding.anatomy.center.desc")
                )
                anatomyCard(
                    icon: "four_dots",
                    tint: Color.omniCyan,
                    title: OmniL10n.tr("onboarding.anatomy.bottom.title"),
                    desc: OmniL10n.tr("onboarding.anatomy.bottom.desc")
                )
            }
        }
    }

    private func anatomyCard(icon: String, tint: Color, title: String, desc: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(0.16))
                    .frame(width: 28, height: 28)
                    .overlay {
                        if icon == "four_dots" {
                            HStack(spacing: 2.2) {
                                ForEach(0..<4, id: \.self) { _ in
                                    Circle()
                                        .fill(tint)
                                        .frame(width: 3.2, height: 3.2)
                                }
                            }
                        } else {
                            Image(systemName: icon)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(tint)
                        }
                    }
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(desc)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    // MARK: - 5. 菜单栏与程序坞使用贴士
    private var menuBarTipCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "menubar.rectangle")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(brandAccent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(OmniL10n.tr("onboarding.menubar.tip.title"))
                    .font(.system(size: 12, weight: .semibold))
                Text(OmniL10n.tr("onboarding.menubar.tip.desc"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    private var dockIconTipCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "dock.rectangle")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(brandAccent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(OmniL10n.tr("onboarding.dock.tip.title"))
                    .font(.system(size: 12, weight: .semibold))
                Text(OmniL10n.tr("onboarding.dock.tip.desc"))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .omniGlassCard(cornerRadius: OmniDesign.cardCornerRadius)
    }

    // MARK: - 6. 底部动作栏（提供稍后设置出口防止权限受限时死锁；双权限均变绿后解锁确认按钮）
    private var footerBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: allPermissionsGranted ? "checkmark.circle.fill" : "info.circle.fill")
                    .foregroundStyle(allPermissionsGranted ? Color.green : Color.secondary)
                Text(OmniL10n.tr("onboarding.hint"))
                    .font(.caption)
                    .foregroundStyle(allPermissionsGranted ? Color.primary : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            OmniGlassControlGroup(spacing: 10) {
                HStack(spacing: 10) {
                    if !allPermissionsGranted {
                        Button(OmniL10n.tr("onboarding.btn.skip")) {
                            viewModel.onSkipOnboarding()
                        }
                        .omniGlassActionButton(prominent: false)
                        .controlSize(.regular)
                    }

                    Button(OmniL10n.tr("onboarding.btn.done")) {
                        viewModel.onCompleteOnboarding()
                    }
                    .omniGlassActionButton(
                        prominent: true,
                        tint: allPermissionsGranted ? Color.green : brandAccent
                    )
                    .controlSize(.regular)
                    .disabled(!allPermissionsGranted)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        HStack(spacing: 6) {
            Capsule()
                .fill(brandAccent)
                .frame(width: 3, height: 12)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
        }
    }
}
