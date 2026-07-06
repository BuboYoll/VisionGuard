//
//  BreakReminderView.swift
//  VisionGuard
//
//  护眼卫士 - 休息提醒弹窗
//
//  极简复古计时器风格：深色圆角面板 + 琥珀色 LED 数字。
//  纯键盘交互（无按钮）：
//    Q            跳过本次休息
//    F + 数字 + ⏎  N 分钟后再次提醒（esc 取消输入）
//  按键监听在 BreakReminderService 中实现（NSEvent local monitor），
//  本视图只负责展示，包括稍后提醒的输入回显。
//

import SwiftUI

struct BreakReminderView: View {
    @ObservedObject var service: BreakReminderService
    @ObservedObject var preferencesService = PreferencesService.shared
    @State private var appeared = false

    // 复古 LED 琥珀色
    private let ledColor = Color(red: 1.0, green: 0.68, blue: 0.24)
    private let panelColor = Color(red: 0.07, green: 0.07, blue: 0.085)

    var body: some View {
        VStack(spacing: 14) {
            // 标题（自定义），复古等宽字距
            Text(preferencesService.breakReminderTitle)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .tracking(5)
                .foregroundColor(.white.opacity(0.5))

            // LED 倒计时
            Text(timeString)
                .font(.system(size: 62, weight: .bold, design: .monospaced))
                .foregroundColor(ledColor)
                .shadow(color: ledColor.opacity(0.55), radius: 14)
                .shadow(color: ledColor.opacity(0.25), radius: 3)

            // 细进度条
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(ledColor.opacity(0.8))
                        .frame(width: max(0, geo.size.width * service.breakProgressPercentage))
                        .animation(.linear(duration: 1), value: service.breakProgressPercentage)
                }
            }
            .frame(height: 3)
            .padding(.horizontal, 18)

            // 副标题（自定义）
            Text(preferencesService.breakReminderSubtitle)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.white.opacity(0.35))
                .lineLimit(1)

            // 眨眼统计（如果启用）
            if preferencesService.showBlinkStatistics && service.lastValidTrackingMinutes > 0 {
                BlinkStatisticsView(
                    blinkCount: service.lastBlinkCount,
                    blinksPerMinute: service.lastBlinksPerMinute,
                    validMinutes: service.lastValidTrackingMinutes
                )
            }

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
                .padding(.horizontal, 10)

            // 键盘提示 / 稍后提醒输入回显
            if let input = service.snoozeInput {
                Text("稍后提醒: \(input.isEmpty ? "_" : input) 分钟    ⏎ 确认 · ESC 取消")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundColor(ledColor.opacity(0.9))
            } else {
                Text("[Q] 跳过    [F]+分钟+[⏎] 稍后提醒")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.white.opacity(0.3))
            }
        }
        .padding(.vertical, 22)
        .padding(.horizontal, 26)
        .frame(width: 340)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(panelColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
        )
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
        .font(.system(size: 11, design: .monospaced))
        .foregroundColor(.white.opacity(0.5))
    }

    private func statItem(value: String, label: String) -> some View {
        HStack(spacing: 3) {
            Text(value)
                .fontWeight(.medium)
                .foregroundColor(.white.opacity(0.75))
            Text(label)
        }
    }

    private var dot: some View {
        Circle()
            .fill(Color.white.opacity(0.3))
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
