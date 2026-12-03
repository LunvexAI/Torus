import SwiftUI
import TorusCore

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

    /// 左上角红黄绿窗口控制按钮下方的顶部呼吸安全区高度，确保内容与分隔线绝不紧贴窗口按钮。
    public static let topTrafficLightSafeInset: CGFloat = OmniSettingsWindowGeometry.titlebarSafeInset

    private var scene: OmniSceneState { viewModel.scene }
    private var brandAccent: Color { OmniDesign.accent(for: scene.accentTheme, colorScheme: colorScheme) }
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

                    optionalModulesSection

                    anatomySection

                    menuBarTipCard
                }
                .frame(maxWidth: 820, alignment: .leading)
                .padding(.horizontal, 28)
                .padding(.top, 4)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity)
            }
            .omniSoftScrollEdge(.vertical)
            .scrollBounceBehavior(.basedOnSize)

            OmniChromeDivider()

            footerBar
                .padding(.horizontal, 28)
                .padding(.vertical, 12)
        }
        .tint(brandAccent)
    }

    // MARK: - 1. 品牌欢迎头部
    private var brandHeader: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(white: 0.14))
                    .frame(width: 58, height: 58)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(OmniDesign.brandStroke, lineWidth: 1)
                    )
                Image(nsImage: OmniWidgetRenderer.renderDockIcon(
                    scene: OmniSceneState(
                        batteryLevel: 0.86,
                        isCharging: true,
                        isPluggedIn: true,
                        masterVolume: 0.75,
                        volumeIndicatorStyle: .dots
                    ),
                    pixelSize: 48
                ))
                .resizable()
                .frame(width: 46, height: 46)
            }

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

    // MARK: - 3. 可选多胶囊状态栏引导（默认全部关闭，不阻塞开始使用）
    private var optionalModulesSection: some View {
        let enabledCount = OmniMenuBarCapsuleKind.optionalKinds.filter { scene.isCapsuleEnabled($0) }.count
        let columns = [
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8),
            GridItem(.flexible(), spacing: 8)
        ]
        return VStack(alignment: .leading, spacing: 6) {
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
                ForEach(OmniMenuBarCapsuleKind.optionalKinds) { kind in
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
                    icon: "ellipsis",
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
                    .overlay(
                        Image(systemName: icon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(tint)
                    )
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

    // MARK: - 5. 菜单栏使用贴士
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
