//
//  ColorTemperatureSettingsView.swift
//  VisionGuard
//
//  护眼卫士 - 色温设置面板
//

import SwiftUI

struct ColorTemperatureSettingsView: View {
    @ObservedObject var preferencesService: PreferencesService
    @ObservedObject var colorTemperatureService: ColorTemperatureService

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // 标题
                Text("护眼色温")
                    .font(.title)
                    .fontWeight(.bold)

                Text("根据日出日落自动调整屏幕色温，减少蓝光对眼睛和睡眠的影响。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                Divider()

                // 启用开关
                Toggle("启用护眼色温", isOn: $preferencesService.colorTempEnabled)
                    .toggleStyle(.switch)

                // 算法说明
                if preferencesService.colorTempEnabled {
                    GroupBox {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("智能色温调节", systemImage: "sparkles")
                                .font(.subheadline)
                                .fontWeight(.medium)

                            Text("开启后，VisionGuard 将根据日出日落时间自动调整屏幕色温：")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "sun.max.fill")
                                        .foregroundColor(.orange)
                                        .frame(width: 16)
                                    Text("日出后：逐渐过渡到日间色温，保持清醒")
                                        .font(.caption)
                                }
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "sunset.fill")
                                        .foregroundColor(.orange)
                                        .frame(width: 16)
                                    Text("日落时：平滑过渡到夜间暖色温，减少蓝光")
                                        .font(.caption)
                                }
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "moon.stars.fill")
                                        .foregroundColor(.indigo)
                                        .frame(width: 16)
                                    Text("夜间：维持暖色温，保护褪黑素分泌，改善睡眠")
                                        .font(.caption)
                                }
                            }
                            .padding(.leading, 4)

                            Text("色温每秒自动微调，过渡平滑自然，类似 f.lux 的体验。")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .italic()
                        }
                        .padding(.vertical, 4)
                    }
                    .background(Color.accentColor.opacity(0.05))
                }

                // 当前状态
                GroupBox {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("当前状态")
                                .font(.headline)
                            Text(currentStatusText)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Text("\(colorTemperatureService.currentTemperature)K")
                            .font(.title)
                            .fontWeight(.semibold)
                            .foregroundColor(temperatureColor)
                    }
                    .padding(.vertical, 4)
                }

                // 日间色温
                GroupBox("日间色温") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("白天使用的色温")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(preferencesService.dayTemperature)K")
                                .font(.body)
                                .monospacedDigit()
                        }
                        Slider(
                            value: Binding(
                                get: { Double(preferencesService.dayTemperature) },
                                set: { preferencesService.dayTemperature = Int($0) }
                            ),
                            in: Double(Constants.minTemperature)...Double(Constants.maxTemperature),
                            step: 100
                        )
                        HStack {
                            Text("暖色 2700K")
                                .font(.caption2)
                                .foregroundColor(.orange)
                            Spacer()
                            Text("冷色 6500K")
                                .font(.caption2)
                                .foregroundColor(.blue)
                        }
                    }
                    .padding(.vertical, 4)
                }

                // 夜间色温
                GroupBox("夜间色温") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("夜间使用的色温（日落后）")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(preferencesService.nightTemperature)K")
                                .font(.body)
                                .monospacedDigit()
                        }
                        Slider(
                            value: Binding(
                                get: { Double(preferencesService.nightTemperature) },
                                set: { preferencesService.nightTemperature = Int($0) }
                            ),
                            in: Double(Constants.minTemperature)...Double(Constants.maxTemperature),
                            step: 100
                        )
                    }
                    .padding(.vertical, 4)
                }

                // 色温预设
                GroupBox("快速预设") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))], spacing: 10) {
                        ForEach(ColorTemperaturePreset.allCases.filter { $0 != .custom }, id: \.id) { preset in
                            PresetButton(
                                preset: preset,
                                isSelected: colorTemperatureService.currentPreset == preset,
                                action: {
                                    colorTemperatureService.applyPreset(preset)
                                    preferencesService.dayTemperature = preset.temperature
                                }
                            )
                        }
                    }
                    .padding(.vertical, 4)
                }

                Divider()

                // 日出日落设置
                Text("日出日落时间")
                    .font(.headline)

                Toggle("自动获取（需要位置权限）", isOn: $preferencesService.useAutoLocation)
                    .onChange(of: preferencesService.useAutoLocation) { _, newValue in
                        if newValue {
                            colorTemperatureService.requestLocation()
                        }
                    }

                if !preferencesService.useAutoLocation {
                    HStack(spacing: 20) {
                        // 日出时间
                        GroupBox("日出") {
                            HStack {
                                Picker("时", selection: $preferencesService.sunriseHour) {
                                    ForEach(0..<24, id: \.self) { hour in
                                        Text(String(format: "%02d", hour)).tag(hour)
                                    }
                                }
                                .frame(width: 60)
                                Text(":")
                                Picker("分", selection: $preferencesService.sunriseMinute) {
                                    ForEach([0, 15, 30, 45], id: \.self) { minute in
                                        Text(String(format: "%02d", minute)).tag(minute)
                                    }
                                }
                                .frame(width: 60)
                            }
                        }

                        // 日落时间
                        GroupBox("日落") {
                            HStack {
                                Picker("时", selection: $preferencesService.sunsetHour) {
                                    ForEach(0..<24, id: \.self) { hour in
                                        Text(String(format: "%02d", hour)).tag(hour)
                                    }
                                }
                                .frame(width: 60)
                                Text(":")
                                Picker("分", selection: $preferencesService.sunsetMinute) {
                                    ForEach([0, 15, 30, 45], id: \.self) { minute in
                                        Text(String(format: "%02d", minute)).tag(minute)
                                    }
                                }
                                .frame(width: 60)
                            }
                        }
                    }
                }

                // 过渡时长
                GroupBox("过渡时长") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("日出/日落时色温变化所需时间")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(preferencesService.transitionDuration) 分钟")
                                .font(.body)
                                .monospacedDigit()
                        }
                        Slider(
                            value: Binding(
                                get: { Double(preferencesService.transitionDuration) },
                                set: { preferencesService.transitionDuration = Int($0) }
                            ),
                            in: 15...120,
                            step: 15
                        )
                    }
                    .padding(.vertical, 4)
                }

                // Gamma 校准按钮
                Button("高级 Gamma 校准...") {
                    showGammaSettings()
                }
                .buttonStyle(.link)

                Spacer()
            }
            .padding()
        }
    }

    // MARK: - Computed Properties

    private var currentStatusText: String {
        if !preferencesService.colorTempEnabled {
            return "已禁用"
        }
        if colorTemperatureService.isTransitioning {
            return "正在过渡中..."
        }
        let now = Date()
        let sunrise = preferencesService.sunriseTime
        let sunset = preferencesService.sunsetTime

        if now < sunrise || now > sunset {
            return "夜间模式"
        } else {
            return "日间模式"
        }
    }

    private var temperatureColor: Color {
        let temp = colorTemperatureService.currentTemperature
        if temp >= 5500 {
            return .blue
        } else if temp >= 4000 {
            return .primary
        } else {
            return .orange
        }
    }

    private func showGammaSettings() {
        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 450),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )

        window.title = "自定义 Gamma 校准"
        window.level = .floating

        let contentView = NSHostingView(rootView: CustomGammaSettingsView(service: colorTemperatureService))
        window.contentView = contentView

        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

// MARK: - Preset Button

struct PresetButton: View {
    let preset: ColorTemperaturePreset
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(preset.rawValue)
                    .font(.caption)
                    .fontWeight(isSelected ? .semibold : .regular)
                Text("\(preset.temperature)K")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(isSelected ? Color.accentColor.opacity(0.2) : Color.gray.opacity(0.1))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .help(preset.description)
    }
}

#Preview {
    ColorTemperatureSettingsView(
        preferencesService: PreferencesService.shared,
        colorTemperatureService: ColorTemperatureService.shared
    )
    .frame(width: 500, height: 800)
}
