//
//  ColorTemperatureSettingsView.swift
//  VisionGuard
//
//  护眼卫士 - 色温设置面板
//  支持手动模式和自动模式
//

import SwiftUI

struct ColorTemperatureSettingsView: View {
    @ObservedObject var preferencesService: PreferencesService
    @ObservedObject var colorTemperatureService: ColorTemperatureService

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // 启用开关 - 使用 HStack 保持左对齐
                HStack {
                    Toggle("启用护眼色温", isOn: $preferencesService.colorTempEnabled)
                        .toggleStyle(.switch)
                        .font(.body)
                    Spacer()
                }

                if preferencesService.colorTempEnabled {
                    // 当前状态卡片
                    CurrentStatusCard(
                        preferencesService: preferencesService,
                        colorTemperatureService: colorTemperatureService
                    )

                    // 模式切换
                    GroupBox {
                        HStack {
                            Text(preferencesService.colorTempAutoMode ? "自动模式" : "手动模式")
                                .font(.headline)
                            Spacer()
                            Toggle("", isOn: $preferencesService.colorTempAutoMode)
                                .toggleStyle(.switch)
                                .labelsHidden()
                        }
                        .padding(4)
                    }

                    // 根据模式显示不同的设置内容
                    if preferencesService.colorTempAutoMode {
                        // 自动模式设置
                        AutoModeSettingsView(
                            preferencesService: preferencesService,
                            colorTemperatureService: colorTemperatureService
                        )
                    } else {
                        // 手动模式设置
                        ManualModeSettingsView(
                            preferencesService: preferencesService,
                            colorTemperatureService: colorTemperatureService
                        )
                    }
                }

                Spacer()
            }
            .padding(20)
        }
    }
}

// MARK: - Current Status Card

struct CurrentStatusCard: View {
    @ObservedObject var preferencesService: PreferencesService
    @ObservedObject var colorTemperatureService: ColorTemperatureService

    private var statusInfo: (text: String, icon: String, color: Color) {
        if !preferencesService.colorTempEnabled {
            return ("已禁用", "power", .secondary)
        }

        if !preferencesService.colorTempAutoMode {
            return ("手动模式", "slider.horizontal.3", .blue)
        }

        if colorTemperatureService.isTransitioning {
            return ("正在过渡...", "arrow.right.circle", .orange)
        }

        let now = Date()
        let sunrise = preferencesService.sunriseTime
        let sunset = preferencesService.sunsetTime

        if now < sunrise || now > sunset {
            return ("夜间模式", "moon.stars.fill", .indigo)
        } else {
            return ("日间模式", "sun.max.fill", .orange)
        }
    }

    private var transitionInfo: String? {
        guard preferencesService.colorTempEnabled && preferencesService.colorTempAutoMode else { return nil }
        guard colorTemperatureService.isTransitioning else { return nil }

        let now = Date()
        let sunset = preferencesService.sunsetTime
        let transitionMinutes = preferencesService.transitionDuration

        // 计算过渡完成时间
        if now >= sunset {
            if let endTime = Calendar.current.date(byAdding: .minute, value: transitionMinutes, to: sunset) {
                let formatter = DateFormatter()
                formatter.dateFormat = "HH:mm"
                return "目标 2700K 将在 \(formatter.string(from: endTime)) 达到"
            }
        }
        return nil
    }

    var body: some View {
        GroupBox {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: statusInfo.icon)
                            .foregroundColor(statusInfo.color)
                            .font(.title2)
                        Text(statusInfo.text)
                            .font(.headline)
                    }

                    if let info = transitionInfo {
                        Text(info)
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                }

                Spacer()

                HStack(spacing: 4) {
                    Text("当前色温:")
                        .font(.callout)
                        .foregroundColor(.secondary)
                    Text("\(colorTemperatureService.currentTemperature)K")
                        .font(.callout)
                        .fontWeight(.medium)
                        .foregroundColor(temperatureDisplayColor)
                        .monospacedDigit()
                }
            }
            .padding(12)
        }
    }

    private var temperatureDisplayColor: Color {
        let temp = colorTemperatureService.currentTemperature
        if temp >= 5500 {
            return .blue
        } else if temp >= 4000 {
            return .primary
        } else {
            return .orange
        }
    }
}

// MARK: - Manual Mode Settings

struct ManualModeSettingsView: View {
    @ObservedObject var preferencesService: PreferencesService
    @ObservedObject var colorTemperatureService: ColorTemperatureService

    var body: some View {
        GroupBox("色温调节") {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("拖动滑块调节屏幕色温")
                        .font(.callout)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(preferencesService.manualTemperature)K")
                        .font(.title2)
                        .fontWeight(.semibold)
                        .foregroundColor(temperatureColor(preferencesService.manualTemperature))
                        .monospacedDigit()
                }

                // 简洁的滑动条（无刻度）
                SimpleTemperatureSlider(
                    value: Binding(
                        get: { Double(preferencesService.manualTemperature) },
                        set: { preferencesService.manualTemperature = Int($0) }
                    ),
                    range: 2700...6500
                )

                // 色温说明
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 4) {
                        Image(systemName: "lightbulb.fill")
                            .font(.caption)
                        Text("色温建议")
                            .font(.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundColor(.secondary)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("6500K - 标准日光，适合白天工作")
                        Text("4000K - 暖白光，减少眼疲劳")
                        Text("2700K - 暖光，适合夜间使用")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
            .padding(12)
        }
    }

    private func temperatureColor(_ temp: Int) -> Color {
        if temp >= 5500 {
            return .blue
        } else if temp >= 4000 {
            return .primary
        } else {
            return .orange
        }
    }
}

// MARK: - Simple Temperature Slider (无刻度)

struct SimpleTemperatureSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        VStack(spacing: 8) {
            Slider(value: $value, in: range, step: 100)
                .tint(sliderTint)

            // 只显示两端标签
            HStack {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.orange)
                        .frame(width: 8, height: 8)
                    Text("2700K 暖色")
                        .font(.caption2)
                }
                Spacer()
                HStack(spacing: 4) {
                    Text("6500K 冷色")
                        .font(.caption2)
                    Circle()
                        .fill(Color.blue)
                        .frame(width: 8, height: 8)
                }
            }
            .foregroundColor(.secondary)
        }
    }

    private var sliderTint: Color {
        if value >= 5500 {
            return .blue
        } else if value >= 4000 {
            return .gray
        } else {
            return .orange
        }
    }
}

// MARK: - Auto Mode Settings

struct AutoModeSettingsView: View {
    @ObservedObject var preferencesService: PreferencesService
    @ObservedObject var colorTemperatureService: ColorTemperatureService
    @State private var showingLocationHelp = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 说明
            HStack(spacing: 4) {
                Image(systemName: "info.circle")
                    .font(.caption)
                Text("日间保持 6500K，日落后自动过渡到 2700K")
                    .font(.caption)
            }
            .foregroundColor(.secondary)

            // 24小时色温曲线图
            TemperatureCurveView(
                preferencesService: preferencesService,
                colorTemperatureService: colorTemperatureService
            )

            // 日出日落时间设置
            GroupBox("日出日落时间") {
                VStack(alignment: .leading, spacing: 12) {
                    // 自动获取位置 - macOS 风格开关 + 帮助按钮
                    HStack {
                        Toggle("自动获取位置", isOn: $preferencesService.useAutoLocation)
                            .toggleStyle(.switch)
                            .font(.body)
                            .onChange(of: preferencesService.useAutoLocation) { _, newValue in
                                if newValue {
                                    colorTemperatureService.requestLocation()
                                }
                            }

                        Spacer()

                        // 帮助按钮
                        Button(action: { showingLocationHelp = true }) {
                            Image(systemName: "questionmark.circle")
                                .font(.body)
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                        .popover(isPresented: $showingLocationHelp, arrowEdge: .bottom) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("位置信息用途")
                                    .font(.headline)
                                Text("您的位置信息仅用于计算当地的日出和日落时间，以便自动调整屏幕色温。位置数据不会被上传或分享。")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding()
                            .frame(width: 250)
                        }
                    }

                    if !preferencesService.useAutoLocation {
                        // 手动设置日出日落时间
                        HStack(spacing: 20) {
                            SunTimePickerView(
                                title: "日出",
                                icon: "sunrise.fill",
                                iconColor: .orange,
                                hour: $preferencesService.sunriseHour,
                                minute: $preferencesService.sunriseMinute
                            )

                            SunTimePickerView(
                                title: "日落",
                                icon: "sunset.fill",
                                iconColor: .orange,
                                hour: $preferencesService.sunsetHour,
                                minute: $preferencesService.sunsetMinute
                            )
                        }
                    }
                }
                .padding(10)
            }

            // 过渡时长
            GroupBox("过渡时长") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("从日落开始过渡到夜间色温的时间")
                            .font(.callout)
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(formatDuration(preferencesService.transitionDuration))
                            .font(.body)
                            .fontWeight(.medium)
                            .monospacedDigit()
                    }
                    Slider(
                        value: Binding(
                            get: { Double(preferencesService.transitionDuration) },
                            set: { preferencesService.transitionDuration = Int($0) }
                        ),
                        in: 30...180,
                        step: 30
                    )

                    // 过渡速度说明
                    let ratePerMinute = Double(6500 - 2700) / Double(preferencesService.transitionDuration)
                    Text("过渡速度: 每分钟降低约 \(Int(ratePerMinute))K")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding(10)
            }
        }
    }

    private func formatDuration(_ minutes: Int) -> String {
        if minutes >= 60 {
            let hours = minutes / 60
            let mins = minutes % 60
            if mins == 0 {
                return "\(hours) 小时"
            } else {
                return "\(hours) 小时 \(mins) 分钟"
            }
        } else {
            return "\(minutes) 分钟"
        }
    }
}

// MARK: - Temperature Curve View (色温曲线图)

struct TemperatureCurveView: View {
    @ObservedObject var preferencesService: PreferencesService
    @ObservedObject var colorTemperatureService: ColorTemperatureService

    private let chartHeight: CGFloat = 120
    private let minTemp: CGFloat = 2700
    private let maxTemp: CGFloat = 6500

    var body: some View {
        GroupBox("24小时色温变化") {
            VStack(spacing: 4) {
                HStack(alignment: .top, spacing: 8) {
                    // Y轴标签
                    VStack {
                        Text("6500K")
                            .font(.caption2)
                        Spacer()
                        Text("4600K")
                            .font(.caption2)
                        Spacer()
                        Text("2700K")
                            .font(.caption2)
                    }
                    .foregroundColor(.secondary)
                    .frame(height: chartHeight)

                    // 曲线图
                    GeometryReader { geometry in
                        ZStack {
                            // 背景网格
                            Path { path in
                                // 水平线
                                for i in 0...2 {
                                    let y = CGFloat(i) * chartHeight / 2
                                    path.move(to: CGPoint(x: 0, y: y))
                                    path.addLine(to: CGPoint(x: geometry.size.width, y: y))
                                }
                            }
                            .stroke(Color.gray.opacity(0.2), lineWidth: 1)

                            // 色温曲线
                            TemperatureCurvePath(
                                sunriseHour: preferencesService.sunriseHour,
                                sunsetHour: preferencesService.sunsetHour,
                                transitionMinutes: preferencesService.transitionDuration,
                                width: geometry.size.width,
                                height: chartHeight,
                                minTemp: minTemp,
                                maxTemp: maxTemp
                            )
                            .stroke(
                                LinearGradient(
                                    colors: [.orange, .blue, .orange],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                            )

                            // 当前时间指示器
                            let currentX = currentTimeX(in: geometry.size.width)
                            let currentY = currentTemperatureY(in: chartHeight)

                            // 垂直线
                            Path { path in
                                path.move(to: CGPoint(x: currentX, y: 0))
                                path.addLine(to: CGPoint(x: currentX, y: chartHeight))
                            }
                            .stroke(Color.red.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 2]))

                            // 当前点
                            Circle()
                                .fill(Color.red)
                                .frame(width: 8, height: 8)
                                .position(x: currentX, y: currentY)
                        }
                    }
                    .frame(height: chartHeight)
                }

                // X轴标签
                HStack {
                    Text("0:00")
                    Spacer()
                    Text("6:00")
                    Spacer()
                    Text("12:00")
                    Spacer()
                    Text("18:00")
                    Spacer()
                    Text("24:00")
                }
                .font(.caption2)
                .foregroundColor(.secondary)
                .padding(.leading, 40)
            }
            .padding(10)
        }
    }

    private func currentTimeX(in width: CGFloat) -> CGFloat {
        let calendar = Calendar.current
        let now = Date()
        let hour = calendar.component(.hour, from: now)
        let minute = calendar.component(.minute, from: now)
        let totalHours = Double(hour) + Double(minute) / 60.0
        return CGFloat(totalHours / 24.0) * width
    }

    private func currentTemperatureY(in height: CGFloat) -> CGFloat {
        let temp = CGFloat(colorTemperatureService.currentTemperature)
        let normalized = (temp - minTemp) / (maxTemp - minTemp)
        return height * (1 - normalized)  // Y轴反转
    }
}

// MARK: - Temperature Curve Path

struct TemperatureCurvePath: Shape {
    let sunriseHour: Int
    let sunsetHour: Int
    let transitionMinutes: Int
    let width: CGFloat
    let height: CGFloat
    let minTemp: CGFloat
    let maxTemp: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()

        let sunriseX = CGFloat(sunriseHour) / 24.0 * width
        let sunsetX = CGFloat(sunsetHour) / 24.0 * width
        let transitionEndX = min(width, sunsetX + CGFloat(transitionMinutes) / 60.0 / 24.0 * width)

        let nightY = height  // 2700K 在底部
        let dayY: CGFloat = 0  // 6500K 在顶部

        // 从0点开始（夜间）
        path.move(to: CGPoint(x: 0, y: nightY))

        // 到日出前保持夜间色温
        path.addLine(to: CGPoint(x: max(0, sunriseX - 10), y: nightY))

        // 日出过渡（30分钟，快速上升到日间色温）
        let sunriseEndX = sunriseX + 30.0 / 60.0 / 24.0 * width
        path.addQuadCurve(
            to: CGPoint(x: sunriseEndX, y: dayY),
            control: CGPoint(x: sunriseX, y: nightY * 0.3)
        )

        // 日间保持高色温
        path.addLine(to: CGPoint(x: sunsetX, y: dayY))

        // 日落过渡（平滑下降到夜间色温）
        path.addQuadCurve(
            to: CGPoint(x: transitionEndX, y: nightY),
            control: CGPoint(x: (sunsetX + transitionEndX) / 2, y: dayY + (nightY - dayY) * 0.3)
        )

        // 到24点保持夜间色温
        path.addLine(to: CGPoint(x: width, y: nightY))

        return path
    }
}

// MARK: - Sun Time Picker View

struct SunTimePickerView: View {
    let title: String
    let icon: String
    let iconColor: Color
    @Binding var hour: Int
    @Binding var minute: Int

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .foregroundColor(iconColor)
                    Text(title)
                        .font(.subheadline)
                        .fontWeight(.medium)
                }

                HStack(spacing: 4) {
                    Picker("", selection: $hour) {
                        ForEach(0..<24, id: \.self) { h in
                            Text(String(format: "%02d", h)).tag(h)
                        }
                    }
                    .frame(width: 60)

                    Text(":")
                        .font(.headline)

                    Picker("", selection: $minute) {
                        ForEach([0, 15, 30, 45], id: \.self) { m in
                            Text(String(format: "%02d", m)).tag(m)
                        }
                    }
                    .frame(width: 60)
                }
            }
            .padding(8)
        }
    }
}

#Preview {
    ColorTemperatureSettingsView(
        preferencesService: PreferencesService.shared,
        colorTemperatureService: ColorTemperatureService.shared
    )
    .frame(width: 500, height: 700)
}
