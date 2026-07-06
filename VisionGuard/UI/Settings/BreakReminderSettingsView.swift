//
//  BreakReminderSettingsView.swift
//  VisionGuard
//
//  护眼卫士 - 休息提醒设置面板
//

import SwiftUI

struct BreakReminderSettingsView: View {
    @ObservedObject var preferencesService: PreferencesService

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // 说明文字
                Text("遵循 20-20-20 规则：每工作一段时间后提醒您休息，看向远处让眼睛放松。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.bottom, 4)

                // 启用开关
                Toggle("启用休息提醒", isOn: $preferencesService.breakReminderEnabled)
                    .toggleStyle(.switch)
                    .font(.body)

                // 工作间隔
                GroupBox("工作间隔") {
                    HStack(spacing: 8) {
                        Text("每隔多长时间提醒休息")
                            .font(.callout)
                            .foregroundColor(.secondary)

                        Spacer()

                        HStack(spacing: 4) {
                            NumberInputField(
                                value: Binding(
                                    get: { preferencesService.workInterval },
                                    set: { preferencesService.workInterval = max(1, $0) }
                                ),
                                range: 1...999
                            )
                            Text("分钟")
                                .font(.callout)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(10)
                }

                // 休息时长
                GroupBox("休息时长") {
                    HStack(spacing: 8) {
                        Text("每次休息的持续时间")
                            .font(.callout)
                            .foregroundColor(.secondary)

                        Spacer()

                        HStack(spacing: 4) {
                            NumberInputField(
                                value: Binding(
                                    get: { preferencesService.breakDuration / 60 },
                                    set: { newMinutes in
                                        let currentSeconds = preferencesService.breakDuration % 60
                                        preferencesService.breakDuration = max(0, newMinutes) * 60 + currentSeconds
                                    }
                                ),
                                range: 0...999
                            )
                            Text("分")
                                .font(.callout)
                                .foregroundColor(.secondary)

                            NumberInputField(
                                value: Binding(
                                    get: { preferencesService.breakDuration % 60 },
                                    set: { newSeconds in
                                        let currentMinutes = preferencesService.breakDuration / 60
                                        preferencesService.breakDuration = currentMinutes * 60 + newSeconds
                                    }
                                ),
                                range: 0...59,
                                snapToNearest: [0, 30]
                            )
                            Text("秒")
                                .font(.callout)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(10)
                }

                // 眨眼统计
                GroupBox("眨眼统计") {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("在休息时显示眨眼频率统计", isOn: $preferencesService.showBlinkStatistics)
                            .toggleStyle(.switch)
                        Text("记录工作期间的眨眼次数和频率，帮助您了解用眼习惯。需要启用眨眼提醒功能才能统计。")
                            .font(.callout)
                            .foregroundColor(.secondary)
                    }
                    .padding(10)
                }

                Divider()
                    .padding(.vertical, 4)

                // 自定义内容标题
                Text("自定义提醒内容")
                    .font(.headline)

                // 自定义标语
                GroupBox("标题") {
                    TextField("休息时显示的标题", text: $preferencesService.breakReminderTitle)
                        .textFieldStyle(.roundedBorder)
                        .padding(6)
                }

                GroupBox("副标题") {
                    TextField("休息时显示的副标题", text: $preferencesService.breakReminderSubtitle)
                        .textFieldStyle(.roundedBorder)
                        .padding(6)
                }

                Spacer()
            }
            .padding(20)
        }
    }


}

// MARK: - Number Input Field

struct NumberInputField: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    var snapToNearest: [Int]? = nil  // 可选：失焦时吸附到最近的值

    @State private var textValue: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("", text: $textValue)
            .focused($isFocused)
            .textFieldStyle(.plain)
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .multilineTextAlignment(.center)
            .frame(width: 32, height: 22)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(NSColor.controlBackgroundColor).opacity(0.6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(Color.secondary.opacity(0.2), lineWidth: 1)
                    )
            )
            .foregroundColor(.primary)
            .onAppear {
                textValue = "\(value)"
            }
            .onChange(of: value) { _, newValue in
                if !isFocused {
                    textValue = "\(newValue)"
                }
            }
            .onSubmit {
                commitValue()
            }
            .onChange(of: isFocused) { _, focused in
                if !focused {
                    commitValue()
                }
            }
    }

    private func commitValue() {
        guard let intValue = Int(textValue) else {
            textValue = "\(value)"
            return
        }

        var finalValue = max(range.lowerBound, min(range.upperBound, intValue))

        // 如果指定了 snapToNearest，则吸附到最近的值
        if let snapValues = snapToNearest, !snapValues.isEmpty {
            finalValue = snapValues.min(by: { abs($0 - finalValue) < abs($1 - finalValue) }) ?? finalValue
        }

        value = finalValue
        textValue = "\(finalValue)"
    }
}

#Preview {
    BreakReminderSettingsView(preferencesService: PreferencesService.shared)
        .frame(width: 500, height: 700)
}
