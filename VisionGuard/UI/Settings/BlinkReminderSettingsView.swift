//
//  BlinkReminderSettingsView.swift
//  VisionGuard
//
//  护眼卫士 - 眨眼提醒设置面板
//

import SwiftUI
import AVFoundation

struct BlinkReminderSettingsView: View {
    @ObservedObject var preferencesService: PreferencesService
    @State private var availableCameras: [(id: String, name: String)] = []
    @State private var isLoadingCameras = true

    // 预定义颜色
    private let predefinedColors: [(name: String, color: Color)] = [
        ("黑色", .black),
        ("灰色", .gray),
        ("白色", .white),
        ("红色", Color(red: 0.9, green: 0.2, blue: 0.2)),
        ("紫色", Color(red: 0.6, green: 0.2, blue: 0.8)),
        ("蓝色", Color(red: 0.2, green: 0.4, blue: 0.9)),
        ("绿色", Color(red: 0.2, green: 0.7, blue: 0.3)),
        ("黄色", Color(red: 0.9, green: 0.8, blue: 0.2)),
        ("橙色", Color(red: 0.9, green: 0.5, blue: 0.1))
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // 说明文字
                Text("使用摄像头检测眨眼频率，当您长时间不眨眼时，屏幕会渐变提醒您眨眼。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                // 启用开关
                Toggle("启用眨眼提醒", isOn: $preferencesService.blinkReminderEnabled)
                    .toggleStyle(.switch)

                // 眨眼间隔
                GroupBox("眨眼间隔") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("超过此时间不眨眼将触发提醒")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(Int(preferencesService.blinkThreshold)) 秒")
                                .font(.body)
                                .monospacedDigit()
                        }
                        Slider(
                            value: $preferencesService.blinkThreshold,
                            in: Constants.minBlinkThreshold...Constants.maxBlinkThreshold,
                            step: 1
                        )
                    }
                    .padding(.vertical, 4)
                }

                // 渐变时间
                GroupBox("渐变时间") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("屏幕渐变动画的持续时间")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(Int(preferencesService.fadeSpeed)) 秒")
                                .font(.body)
                                .monospacedDigit()
                        }
                        Slider(
                            value: $preferencesService.fadeSpeed,
                            in: Constants.minFadeSpeed...Constants.maxFadeSpeed,
                            step: 1
                        )
                    }
                    .padding(.vertical, 4)
                }

                // 眨眼灵敏度
                GroupBox("眨眼灵敏度") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("调整眨眼检测的灵敏度")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        Picker("灵敏度", selection: $preferencesService.earSensitivity) {
                            Text("高").tag(Constants.minEARSensitivity)
                            Text("中").tag(Constants.minEARSensitivity + (Constants.maxEARSensitivity - Constants.minEARSensitivity) / 2)
                            Text("低").tag(Constants.maxEARSensitivity)
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(.vertical, 4)
                }

                // 渐变颜色
                GroupBox("渐变颜色") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 60))], spacing: 10) {
                        ForEach(predefinedColors, id: \.name) { item in
                            ColorButton(
                                color: item.color,
                                name: item.name,
                                isSelected: isColorSelected(item.color),
                                action: {
                                    preferencesService.fadeColor = NSColor(item.color)
                                }
                            )
                        }
                    }
                    .padding(.vertical, 4)
                }

                // 状态栏图标样式
                GroupBox("状态栏图标") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("选择眨眼提醒时状态栏显示的图标样式")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        HStack(spacing: 16) {
                            BlinkIconStyleButton(
                                title: "眼睛",
                                systemImage: "eye",
                                isSelected: preferencesService.blinkIconStyle == "eye",
                                action: { preferencesService.blinkIconStyle = "eye" }
                            )

                            BlinkIconStyleButton(
                                title: "小猫",
                                systemImage: "cat",
                                isSelected: preferencesService.blinkIconStyle == "cat",
                                action: { preferencesService.blinkIconStyle = "cat" }
                            )

                            BlinkIconStyleButton(
                                title: "奔跑",
                                systemImage: "figure.run",
                                isSelected: preferencesService.blinkIconStyle == "runner",
                                action: { preferencesService.blinkIconStyle = "runner" }
                            )
                        }

                        Text("图标会在检测到眨眼时显示动画效果")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                // 摄像头选择
                GroupBox("摄像头") {
                    VStack(alignment: .leading, spacing: 8) {
                        if isLoadingCameras {
                            HStack {
                                ProgressView()
                                    .scaleEffect(0.7)
                                Text("正在检测摄像头...")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        } else if availableCameras.isEmpty {
                            Text("未检测到摄像头")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        } else {
                            Picker("选择摄像头", selection: Binding(
                                get: { preferencesService.selectedCameraID ?? "" },
                                set: { preferencesService.selectedCameraID = $0.isEmpty ? nil : $0 }
                            )) {
                                ForEach(availableCameras, id: \.id) { camera in
                                    Text(camera.name).tag(camera.id)
                                }
                            }
                            .pickerStyle(.menu)

                            Text("已检测到 \(availableCameras.count) 个摄像头")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }

                        Button(action: {
                            discoverCameras()
                        }) {
                            Label("刷新摄像头列表", systemImage: "arrow.clockwise")
                                .font(.caption)
                        }
                        .buttonStyle(.link)
                    }
                    .padding(.vertical, 4)
                }

                Spacer()
            }
            .padding()
        }
        .onAppear {
            discoverCameras()
        }
    }

    private func discoverCameras() {
        isLoadingCameras = true
        DispatchQueue.global(qos: .userInitiated).async {
            let discoverySession = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInWideAngleCamera, .external],
                mediaType: .video,
                position: .unspecified
            )

            let cameras = discoverySession.devices.map { device in
                (id: device.uniqueID, name: device.localizedName)
            }

            DispatchQueue.main.async {
                self.availableCameras = cameras
                self.isLoadingCameras = false
            }
        }
    }

    private func isColorSelected(_ color: Color) -> Bool {
        let nsColor = NSColor(color)
        return preferencesService.fadeColor.isClose(to: nsColor)
    }
}

// MARK: - Blink Icon Style Button

struct BlinkIconStyleButton: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 24))
                    .foregroundColor(isSelected ? .accentColor : .secondary)

                Text(title)
                    .font(.caption)
                    .fontWeight(isSelected ? .semibold : .regular)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(isSelected ? Color.accentColor.opacity(0.1) : Color.gray.opacity(0.05))
            .cornerRadius(10)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Color Button

struct ColorButton: View {
    let color: Color
    let name: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Circle()
                    .fill(color)
                    .frame(width: 30, height: 30)
                    .overlay(
                        Circle()
                            .stroke(isSelected ? Color.accentColor : Color.gray.opacity(0.3), lineWidth: isSelected ? 3 : 1)
                    )
                    .shadow(color: color.opacity(0.3), radius: 2)

                Text(name)
                    .font(.caption2)
                    .foregroundColor(.primary)
            }
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    BlinkReminderSettingsView(preferencesService: PreferencesService.shared)
        .frame(width: 500, height: 600)
}
