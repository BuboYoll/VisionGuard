//
//  BreakReminderView.swift
//  VisionGuard
//
//  护眼卫士 - 休息提醒弹窗
//
//  极简学术风计时器：白色半透明磨砂玻璃面板 + 科研图表经典蓝
//  (matplotlib #1F77B4) + Georgia 衬线数字时钟(旧式数字，复古但克制)。
//  纯键盘交互（无按钮）：
//    Q           跳过本次休息
//    {数字}J      vim 风格计数：如 5J = 5 分钟后再提醒（esc 清除计数）
//  按键监听在 BreakReminderService 中实现（NSEvent local monitor），
//  本视图只负责展示，包括稍后提醒的输入回显。
//

import SwiftUI

struct BreakReminderView: View {
    @ObservedObject var service: BreakReminderService
    @ObservedObject var preferencesService = PreferencesService.shared
    @State private var appeared = false

    // 科研图表经典蓝（matplotlib 默认色 C0）
    private let sciBlue = Color(red: 31 / 255, green: 119 / 255, blue: 180 / 255)

    var body: some View {
        VStack(spacing: 13) {
            // 标题（自定义）
            Text(preferencesService.breakReminderTitle)
                .font(.custom("Georgia", size: 13))
                .tracking(4)
                .foregroundColor(.black.opacity(0.5))

            // Georgia 衬线数字时钟
            Text(timeString)
                .font(.custom("Georgia", size: 58).weight(.bold))
                .foregroundColor(sciBlue)
                // Georgia 数字非等宽，固定整体宽度居中，减轻跳动
                .frame(width: 230)
                .lineLimit(1)

            // 细进度条
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.black.opacity(0.08))
                    Capsule()
                        .fill(sciBlue.opacity(0.85))
                        .frame(width: max(0, geo.size.width * service.breakProgressPercentage))
                        .animation(.linear(duration: 1), value: service.breakProgressPercentage)
                }
            }
            .frame(height: 3)
            .padding(.horizontal, 18)

            // 副标题（自定义），衬线斜体呼应学术风
            Text(preferencesService.breakReminderSubtitle)
                .font(.custom("Georgia", size: 12).italic())
                .foregroundColor(.black.opacity(0.4))
                .lineLimit(1)

            // 眨眼统计（如果启用）
            if preferencesService.showBlinkStatistics && service.lastValidTrackingMinutes > 0 {
                BlinkStatisticsView(
                    blinkCount: service.lastBlinkCount,
                    blinksPerMinute: service.lastBlinksPerMinute,
                    validMinutes: service.lastValidTrackingMinutes,
                    accentColor: sciBlue
                )
            }

            Rectangle()
                .fill(Color.black.opacity(0.08))
                .frame(height: 1)
                .padding(.horizontal, 10)

            // 键盘提示 / vim 计数前缀回显
            if let input = service.snoozeInput, !input.isEmpty {
                Text("\(input)j → \(input) 分钟后再提醒 · ESC 取消")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(sciBlue)
            } else {
                Text("[Q] 跳过    [数字]+[J] 稍后提醒 · 如 5J = 5分钟")
                    .font(.system(size: 11))
                    .foregroundColor(.black.opacity(0.35))
            }
        }
        .padding(.vertical, 22)
        .padding(.horizontal, 26)
        .frame(width: 340)
        .background(
            // 白色半透明磨砂玻璃
            RoundedRectangle(cornerRadius: 16)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color.white.opacity(0.35))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Color.white.opacity(0.6), lineWidth: 1)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
        // 固定浅色渲染：磨砂材质不随系统深色模式变暗，保持"白色玻璃"质感
        .environment(\.colorScheme, .light)
        .scaleEffect(appeared ? 1 : 0.95)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(.easeOut(duration: 0.25)) {
                appeared = true
            }
        }
    }

    private var timeString: String {
        let minutes = service.remainingBreakSeconds / 60
        let seconds = service.remainingBreakSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

// MARK: - Blink Statistics View

struct BlinkStatisticsView: View {
    let blinkCount: Int
    let blinksPerMinute: Double
    let validMinutes: Double
    var accentColor: Color = .blue

    var body: some View {
        HStack(spacing: 16) {
            // 眨眼次数
            statItem(value: "\(blinkCount)", label: "次眨眼")

            dot

            // 每分钟眨眼次数
            statItem(value: String(format: "%.1f", blinksPerMinute), label: "次/分钟")

            dot

            // 追踪时长
            statItem(value: formatMinutes(validMinutes), label: "追踪")
        }
        .font(.system(size: 11))
        .foregroundColor(.black.opacity(0.45))
    }

    private func statItem(value: String, label: String) -> some View {
        HStack(spacing: 3) {
            Text(value)
                .fontWeight(.semibold)
                .foregroundColor(accentColor)
            Text(label)
        }
    }

    private var dot: some View {
        Circle()
            .fill(Color.black.opacity(0.2))
            .frame(width: 3, height: 3)
    }

    private func formatMinutes(_ minutes: Double) -> String {
        if minutes >= 60 {
            let hours = Int(minutes) / 60
            let mins = Int(minutes) % 60
            return "\(hours)h\(mins)m"
        } else {
            return "\(Int(minutes))m"
        }
    }
}

// MARK: - Preview

#Preview {
    BreakReminderView(service: BreakReminderService.shared)
        .padding(40)
        .background(Color.gray.opacity(0.3))
}
