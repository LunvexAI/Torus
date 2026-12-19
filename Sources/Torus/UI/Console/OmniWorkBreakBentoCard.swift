import SwiftUI
import TorusCore

/// 驾驶舱可选「工作休息提醒」轻量 Bento 卡片（支持快捷开始休息 / 推迟 5m / 饮水 +1）
struct OmniWorkBreakBentoCard: View {
    @ObservedObject private var controller = OmniWorkBreakController.shared
    @Environment(\.colorScheme) private var colorScheme
    let accentTheme: OmniAccentTheme
    let visualTheme: OmniVisualTheme

    private var accentColor: Color {
        OmniDesign.accent(for: accentTheme, visualTheme: visualTheme, colorScheme: colorScheme)
    }

    var body: some View {
        if controller.config.isEnabled {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: controller.snapshot.phase == .resting ? "figure.walk" : "cup.and.saucer.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(accentColor)
                    Text(OmniL10n.tr("workBreak.title"))
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer(minLength: 4)
                    Text(controller.snapshot.formattedRemaining())
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(accentColor)
                }

                ProgressView(value: controller.snapshot.progress())
                    .progressViewStyle(.linear)
                    .tint(accentColor)

                HStack(spacing: 8) {
                    Text(OmniL10n.trFormat("workBreak.card.summary", controller.snapshot.todayCompletedBreaks, controller.config.dailyBreakGoal, controller.snapshot.todayWaterCount))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Button(OmniL10n.tr("workBreak.action.startBreak")) {
                        controller.startBreakFullScreenNow()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.mini)
                    .tint(accentColor)

                    Button(OmniL10n.tr("workBreak.action.snooze")) {
                        controller.snooze()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)

                    Button(OmniL10n.tr("workBreak.action.logWater")) {
                        controller.logWater()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
        }
    }
}
