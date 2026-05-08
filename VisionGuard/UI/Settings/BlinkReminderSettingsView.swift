//
//  BlinkReminderSettingsView.swift
//  VisionGuard
//
//  护眼卫士 - 眨眼提醒设置面板
//

import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

struct BlinkReminderSettingsView: View {
    @ObservedObject var preferencesService: PreferencesService
    @State private var availableCameras: [(id: String, name: String)] = []
    @State private var isLoadingCameras = true
    @State private var showingOpenEyeIconPicker = false
    @State private var showingClosedEyeIconPicker = false
    @State private var customOpenEyeIcon: NSImage? = nil
    @State private var customClosedEyeIcon: NSImage? = nil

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
            VStack(alignment: .leading, spacing: 24) {
                // 说明文字
                Text("使用摄像头检测眨眼频率，当您长时间不眨眼时，屏幕会渐变提醒您眨眼。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.bottom, 4)

                // 启用开关
                Toggle("启用眨眼提醒", isOn: $preferencesService.blinkReminderEnabled)
                    .toggleStyle(.switch)
                    .font(.body)

                // 眨眼间隔
                GroupBox("眨眼间隔") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("超过此时间不眨眼将触发提醒")
                                .font(.callout)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(Int(preferencesService.blinkThreshold)) 秒")
                                .font(.body)
                                .fontWeight(.medium)
                                .monospacedDigit()
                        }
                        Slider(
                            value: $preferencesService.blinkThreshold,
                            in: Constants.minBlinkThreshold...Constants.maxBlinkThreshold,
                            step: 1
                        )
                    }
                    .padding(10)
                }

                // 渐变时间
                GroupBox("渐变时间") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("边缘向内推进动画的持续时间")
                                .font(.callout)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(Int(preferencesService.fadeSpeed)) 秒")
                                .font(.body)
                                .fontWeight(.medium)
                                .monospacedDigit()
                        }
                        Slider(
                            value: $preferencesService.fadeSpeed,
                            in: Constants.minFadeSpeed...Constants.maxFadeSpeed,
                            step: 1
                        )
                    }
                    .padding(10)
                }

                // 渐变效果
                GroupBox("渐变效果") {
                    VStack(alignment: .leading, spacing: 14) {
                        // 覆盖范围
                        HStack {
                            Text("边缘覆盖范围")
                                .font(.callout)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(Int(preferencesService.fadeCoverage * 100))%")
                                .font(.body)
                                .fontWeight(.medium)
                                .monospacedDigit()
                        }
                        Slider(
                            value: $preferencesService.fadeCoverage,
                            in: Constants.minFadeCoverage...Constants.maxFadeCoverage,
                            step: 0.05
                        )
                        Text("颜色从边缘向内推进的最大范围，中心 \(Int((1 - preferencesService.fadeCoverage * 2) * 100))% 始终清晰")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        Divider()

                        // 透明度
                        HStack {
                            Text("渐变强度")
                                .font(.callout)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(Int(preferencesService.fadeOpacity * 100))%")
                                .font(.body)
                                .fontWeight(.medium)
                                .monospacedDigit()
                        }
                        Slider(
                            value: $preferencesService.fadeOpacity,
                            in: Constants.minFadeOpacity...Constants.maxFadeOpacity,
                            step: 0.1
                        )
                        Text("推进区域的不透明度，数值越低越柔和")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(10)
                }

                // 眨眼灵敏度
                GroupBox("眨眼灵敏度") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("调整眨眼检测的灵敏度")
                            .font(.callout)
                            .foregroundColor(.secondary)

                        Picker("灵敏度", selection: $preferencesService.earSensitivity) {
                            Text("高").tag(Constants.minEARSensitivity)
                            Text("中").tag(Constants.minEARSensitivity + (Constants.maxEARSensitivity - Constants.minEARSensitivity) / 2)
                            Text("低").tag(Constants.maxEARSensitivity)
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(10)
                }

                // 渐变颜色
                GroupBox("渐变颜色") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 70))], spacing: 12) {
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
                    .padding(10)
                }

                // 状态栏图标样式
                GroupBox("状态栏图标") {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("选择眨眼提醒时状态栏显示的图标样式")
                            .font(.callout)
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
                                title: "鹦鹉",
                                systemImage: "bird.fill",
                                isSelected: preferencesService.blinkIconStyle == "parrot",
                                action: { preferencesService.blinkIconStyle = "parrot" }
                            )

                            BlinkIconStyleButton(
                                title: "自定义",
                                systemImage: "photo",
                                isSelected: preferencesService.blinkIconStyle == "custom",
                                action: { preferencesService.blinkIconStyle = "custom" }
                            )
                        }

                        Text("鹦鹉会在眨眼时戴上墨镜")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        // 自定义图标上传区域
                        if preferencesService.blinkIconStyle == "custom" {
                            Divider()
                                .padding(.vertical, 4)

                            CustomIconUploadView(
                                openEyeIconPath: $preferencesService.customOpenEyeIconPath,
                                closedEyeIconPath: $preferencesService.customClosedEyeIconPath,
                                openEyeIcon: $customOpenEyeIcon,
                                closedEyeIcon: $customClosedEyeIcon
                            )
                        }
                    }
                    .padding(10)
                }

                // 摄像头选择
                GroupBox("摄像头") {
                    VStack(alignment: .leading, spacing: 10) {
                        if isLoadingCameras {
                            HStack {
                                ProgressView()
                                    .scaleEffect(0.7)
                                Text("正在检测摄像头...")
                                    .font(.callout)
                                    .foregroundColor(.secondary)
                            }
                        } else if availableCameras.isEmpty {
                            Text("未检测到摄像头")
                                .font(.callout)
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
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Button(action: {
                            discoverCameras()
                        }) {
                            Label("刷新摄像头列表", systemImage: "arrow.clockwise")
                                .font(.callout)
                        }
                        .buttonStyle(.link)
                    }
                    .padding(10)
                }

                Spacer()
            }
            .padding(20)
        }
        .onAppear {
            discoverCameras()
            loadCustomIcons()
        }
    }

    private func loadCustomIcons() {
        if let path = preferencesService.customOpenEyeIconPath {
            customOpenEyeIcon = NSImage(contentsOfFile: path)
        }
        if let path = preferencesService.customClosedEyeIconPath {
            customClosedEyeIcon = NSImage(contentsOfFile: path)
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

// MARK: - Custom Icon Upload View

struct CustomIconUploadView: View {
    @Binding var openEyeIconPath: String?
    @Binding var closedEyeIconPath: String?
    @Binding var openEyeIcon: NSImage?
    @Binding var closedEyeIcon: NSImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("自定义图标")
                .font(.callout)
                .fontWeight(.medium)

            Text("上传透明背景的 PNG 图片 (建议 36×36 像素)")
                .font(.caption)
                .foregroundColor(.secondary)

            HStack(spacing: 20) {
                // 睁眼图标 - 使用独立的包装视图
                SingleIconUploadButton(
                    title: "睁眼",
                    icon: $openEyeIcon,
                    iconPath: $openEyeIconPath,
                    fileName: "custom_open_eye_icon.png"
                )

                // 闭眼图标 - 使用独立的包装视图
                SingleIconUploadButton(
                    title: "闭眼",
                    icon: $closedEyeIcon,
                    iconPath: $closedEyeIconPath,
                    fileName: "custom_closed_eye_icon.png"
                )
            }

            if openEyeIcon == nil || closedEyeIcon == nil {
                HStack(spacing: 4) {
                    Image(systemName: "info.circle")
                        .font(.caption)
                    Text("请上传睁眼和闭眼两个图标才能使用自定义样式")
                        .font(.caption)
                }
                .foregroundColor(.orange)
            }
        }
    }
}

// MARK: - Single Icon Upload Button
// 每个按钮有自己独立的 fileImporter，避免冲突

struct SingleIconUploadButton: View {
    let title: String
    @Binding var icon: NSImage?
    @Binding var iconPath: String?
    let fileName: String

    @State private var showingFilePicker = false

    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)

            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.gray.opacity(0.1))

                if let icon = icon {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 40, height: 40)
                } else {
                    Image(systemName: "plus")
                        .font(.title2)
                        .foregroundColor(.secondary)
                }
            }
            .frame(width: 60, height: 60)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
            )
            .contentShape(Rectangle())
            .onTapGesture {
                showingFilePicker = true
            }

            if icon != nil {
                Button(action: clearIcon) {
                    Text("清除")
                        .font(.caption2)
                        .foregroundColor(.red)
                }
                .buttonStyle(.plain)
            } else {
                Text("点击上传")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .fileImporter(
            isPresented: $showingFilePicker,
            allowedContentTypes: [.png],
            allowsMultipleSelection: false
        ) { result in
            handleIconSelection(result)
        }
    }

    private func clearIcon() {
        iconPath = nil
        icon = nil
    }

    private func handleIconSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            saveIcon(from: url)
        case .failure(let error):
            print("Icon selection failed: \(error.localizedDescription)")
        }
    }

    private func saveIcon(from url: URL) {
        guard url.startAccessingSecurityScopedResource() else { return }
        defer { url.stopAccessingSecurityScopedResource() }

        guard let image = NSImage(contentsOf: url) else { return }

        // 保存到 App Support 目录
        if let appSupportURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let visionGuardDir = appSupportURL.appendingPathComponent("VisionGuard")

            // 创建目录
            try? FileManager.default.createDirectory(at: visionGuardDir, withIntermediateDirectories: true)

            let imagePath = visionGuardDir.appendingPathComponent(fileName)

            // 保存图片
            if let tiffData = image.tiffRepresentation,
               let bitmapImage = NSBitmapImageRep(data: tiffData),
               let pngData = bitmapImage.representation(using: .png, properties: [:]) {
                try? pngData.write(to: imagePath)

                iconPath = imagePath.path
                icon = image
            }
        }
    }
}

#Preview {
    BlinkReminderSettingsView(preferencesService: PreferencesService.shared)
        .frame(width: 500, height: 700)
}
