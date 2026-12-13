import SwiftUI
import TorusCore

/// 下拉面板模块「丝滑拖拽排序 + 显隐」编辑器（纯 SwiftUI 手势驱动，绝不触发 NSPanel 失焦关闭）。
///
/// 主面板「槽位与设置」页与独立 4 栏设置窗口的「面板与监控」页共用本组件，
/// 拖排基于 `OmniPopupSectionOrder.moved(_:section:toIndex:)` 纯函数计算，保证两处 UI 与偏好数据共用同一真值源。
@MainActor
public struct OmniPopupSectionOrderEditor: View {
    @ObservedObject public var viewModel: OmniConsoleViewModel
    @Environment(\.colorScheme) private var colorScheme

    @State private var liveOrder: [OmniPopupSection] = []
    @State private var draggingSection: OmniPopupSection? = nil
    @State private var draggingOffsetY: CGFloat = 0
    @State private var lastDragTranslationY: CGFloat = 0

    private let rowHeight: CGFloat = 32
    private let rowSpacing: CGFloat = 4
    private var rowStride: CGFloat { rowHeight + rowSpacing }

    public init(viewModel: OmniConsoleViewModel) {
        self.viewModel = viewModel
    }

    private var sceneOrder: [OmniPopupSection] {
        OmniPopupSectionOrder.normalized(
            OmniPopupSectionOrder.rawValues(viewModel.scene.popupSectionOrder)
        )
    }

    private var brandAccent: Color {
        OmniDesign.accent(
            for: viewModel.scene.accentTheme,
            visualTheme: viewModel.scene.visualTheme,
            colorScheme: colorScheme
        )
    }

    public var body: some View {
        let displayOrder = liveOrder.isEmpty ? sceneOrder : liveOrder
        let enabledSet = Set(viewModel.scene.enabledPopupSections)
        let dormantCount = max(0, OmniBackgroundServiceKind.allCases.count - viewModel.activeBackgroundServices.count)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(OmniL10n.tr("sectionOrder.title"), systemImage: "arrow.up.arrow.down")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button(OmniL10n.tr("sectionOrder.reset")) {
                    draggingSection = nil
                    draggingOffsetY = 0
                    lastDragTranslationY = 0
                    viewModel.onResetPopupSectionOrder()
                }
                .controlSize(.mini)
            }

            Text(OmniL10n.tr("sectionOrder.hint"))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(OmniL10n.tr("sectionOrder.presetLabel"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    ForEach(OmniFeatureSuitePreset.allCases) { preset in
                        let isMatched = (enabledSet == Set(preset.enabledSections))
                        Button {
                            viewModel.onApplyFeatureSuitePreset(preset)
                        } label: {
                            Text(OmniL10n.tr("sectionOrder.preset." + preset.rawValue))
                                .font(.system(size: 10, weight: isMatched ? .semibold : .medium))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(isMatched ? brandAccent.opacity(0.16) : Color.primary.opacity(0.06))
                                .foregroundStyle(isMatched ? brandAccent : Color.primary.opacity(0.85))
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(isMatched ? brandAccent.opacity(0.42) : Color.clear, lineWidth: 0.8)
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 5) {
                    Circle()
                        .fill(dormantCount > 0 ? brandAccent : Color.secondary.opacity(0.5))
                        .frame(width: 6, height: 6)
                    Text(
                        OmniL10n.trFormat(
                            "sectionOrder.serviceSummary",
                            enabledSet.count,
                            OmniPopupSection.allCases.count,
                            dormantCount
                        )
                    )
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }

            Divider()

            VStack(spacing: rowSpacing) {
                ForEach(displayOrder, id: \.self) { sec in
                    sectionRow(sec)
                }
            }
            .coordinateSpace(name: "omniSectionOrderList")
            .animation(.spring(response: 0.22, dampingFraction: 0.86), value: liveOrder)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .omniGlassCard(cornerRadius: 12)
        .onAppear {
            if liveOrder != sceneOrder {
                liveOrder = sceneOrder
            }
        }
        .onChange(of: sceneOrder) { _, next in
            if draggingSection == nil {
                liveOrder = next
            }
        }
    }

    @ViewBuilder
    private func sectionRow(_ sec: OmniPopupSection) -> some View {
        let isDragging = (draggingSection == sec)
        let isHalf = OmniBentoRowPacker.isHalfWidth(sec)

        HStack(spacing: 8) {
            Toggle("", isOn: Binding(
                get: { viewModel.scene.enabledPopupSections.contains(sec) },
                set: { viewModel.onTogglePopupSection(sec, $0) }
            ))
            .labelsHidden()
            .toggleStyle(OmniCheckboxToggleStyle(theme: viewModel.scene.accentTheme))

            HStack(spacing: 7) {
                Image(systemName: sec.systemImage)
                    .font(.system(size: 11.5, weight: .medium))
                    .frame(width: 16)
                    .foregroundStyle(isDragging ? brandAccent : Color.secondary)

                Text(OmniL10n.tr("section." + sec.rawValue))
                    .font(.system(size: 11.5, weight: isDragging ? .semibold : .regular))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 4)

                let serviceStatus = OmniModuleResourcePolicy.sectionServiceStatus(
                    for: sec,
                    scene: viewModel.scene,
                    hotKeys: viewModel.hotKeys
                )
                serviceStatusPill(serviceStatus)

                Text(OmniL10n.tr(isHalf ? "sectionOrder.badge.half" : "sectionOrder.badge.full"))
                    .font(.system(size: 9, weight: .medium))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        isHalf
                            ? Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.06)
                            : brandAccent.opacity(0.14)
                    )
                    .foregroundStyle(isHalf ? Color.secondary : brandAccent)
                    .clipShape(Capsule())

                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isDragging ? brandAccent : Color.secondary.opacity(0.75))
                    .frame(width: 20, height: rowHeight)
            }
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 3, coordinateSpace: .named("omniSectionOrderList"))
                    .onChanged { value in
                        handleDragChanged(for: sec, translationY: value.translation.height)
                    }
                    .onEnded { _ in
                        handleDragEnded()
                    }
            )
        }
        .padding(.horizontal, 8)
        .frame(height: rowHeight)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    isDragging
                        ? (colorScheme == .dark ? Color(white: 0.19) : Color.white)
                        : Color.primary.opacity(colorScheme == .dark ? 0.04 : 0.025)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isDragging ? brandAccent.opacity(0.75) : Color.primary.opacity(0.05),
                    lineWidth: isDragging ? 1.2 : 0.6
                )
        )
        .shadow(color: Color.black.opacity(isDragging ? 0.18 : 0.0), radius: isDragging ? 8 : 0, y: isDragging ? 3 : 0)
        .scaleEffect(isDragging ? 1.018 : 1.0)
        .offset(y: isDragging ? draggingOffsetY : 0)
        .zIndex(isDragging ? 10 : 0)
        .accessibilityAction(named: OmniL10n.tr("sectionOrder.moveUp")) {
            let next = OmniPopupSectionOrder.moving(sceneOrder, section: sec, offset: -1)
            liveOrder = next
            viewModel.onUpdatePopupSectionOrder(next)
        }
        .accessibilityAction(named: OmniL10n.tr("sectionOrder.moveDown")) {
            let next = OmniPopupSectionOrder.moving(sceneOrder, section: sec, offset: 1)
            liveOrder = next
            viewModel.onUpdatePopupSectionOrder(next)
        }
    }

    private func handleDragChanged(for sec: OmniPopupSection, translationY: CGFloat) {
        if draggingSection != sec {
            liveOrder = sceneOrder
            draggingSection = sec
            draggingOffsetY = 0
            lastDragTranslationY = 0
        }
        let deltaY = translationY - lastDragTranslationY
        lastDragTranslationY = translationY
        draggingOffsetY += deltaY

        let threshold = rowStride * 0.55
        while draggingOffsetY > threshold,
              let idx = liveOrder.firstIndex(of: sec),
              idx < liveOrder.count - 1 {
            let nextOrder = OmniPopupSectionOrder.moved(liveOrder, section: sec, toIndex: idx + 1)
            withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                liveOrder = nextOrder
            }
            draggingOffsetY -= rowStride
        }
        while draggingOffsetY < -threshold,
              let idx = liveOrder.firstIndex(of: sec),
              idx > 0 {
            let nextOrder = OmniPopupSectionOrder.moved(liveOrder, section: sec, toIndex: idx - 1)
            withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                liveOrder = nextOrder
            }
            draggingOffsetY += rowStride
        }
    }

    private func handleDragEnded() {
        let committed = liveOrder.isEmpty ? sceneOrder : liveOrder
        withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
            draggingSection = nil
            draggingOffsetY = 0
            lastDragTranslationY = 0
        }
        if committed != sceneOrder {
            viewModel.onUpdatePopupSectionOrder(committed)
        }
    }

    @ViewBuilder
    private func serviceStatusPill(_ status: OmniSectionServiceStatus) -> some View {
        let tint: Color = {
            switch status {
            case .active:
                return brandAccent
            case .keptAliveByMenuBar:
                return .orange
            case .dormant:
                return .secondary
            }
        }()
        let key: String = {
            switch status {
            case .active:
                return "sectionOrder.service.active"
            case .keptAliveByMenuBar:
                return "sectionOrder.service.keptByMenuBar"
            case .dormant:
                return "sectionOrder.service.dormant"
            }
        }()
        HStack(spacing: 3) {
            Circle()
                .fill(tint.opacity(status == .dormant ? 0.45 : 0.9))
                .frame(width: 4.5, height: 4.5)
            Text(OmniL10n.tr(key))
                .font(.system(size: 8.5, weight: .medium))
                .lineLimit(1)
        }
        .fixedSize()
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background(tint.opacity(status == .dormant ? 0.08 : 0.12))
        .foregroundStyle(status == .dormant ? Color.secondary : tint)
        .clipShape(Capsule())
    }
}
