//
//  PostureReminderSettingsView.swift
//  VisionGuard
//
//  护眼卫士 - 颈前伸提醒设置面板
//

import SwiftUI
import AVFoundation

struct PostureReminderSettingsView: View {
    @ObservedObject var preferencesService: PreferencesService
    @ObservedObject var postureService = PostureDetectionService.shared

    // 预定义提醒颜色（与眨眼提醒的黑色区分，默认橙色系警示色）
    private let predefinedColors: [(name: String, color: NSColor)] = [
        ("橙色", .systemOrange),
        ("红色", .systemRed),
        ("黄色", .systemYellow),
        ("紫色", .systemPurple),
        ("蓝色", .systemBlue),
        ("青色", .systemTeal)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // 说明文字
                Text("使用摄像头检测颈前伸（头部前倾凑近屏幕）。校准良好坐姿后，当检测到您明显凑近屏幕并保持数秒，屏幕边缘会以独立颜色脉冲提醒您调整姿势。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.bottom, 4)

                // 启用开关
                Toggle("启用颈前伸提醒", isOn: enableBinding)
                    .toggleStyle(.switch)
                    .font(.body)

                // 姿势校准
                GroupBox("姿势校准") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("请坐直、保持良好坐姿并正对摄像头，然后点击校准。应用会用 \(Int(Constants.postureCalibrationSeconds)) 秒采集您的基准姿势。")
                            .font(.callout)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 12) {
                            Button(calibrateButtonTitle) {
                                postureService.startCalibration()
                            }
                            .disabled(isCalibrating)

                            if postureService.isCalibrated {
                                Button("清除校准") {
                                    postureService.clearCalibration()
                                }
                            }

                            Spacer()

                            calibrationStatusView
                        }

                        if case .collecting(let progress) = postureService.calibrationState {
                            ProgressView(value: progress)
                        }

                        if !postureService.isCalibrated {
                            Label("尚未校准。校准前颈前伸检测不会工作。", systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundColor(.orange)
                        } else {
                            // 校准时根据鼻尖偏移自动识别摄像头方位
                            Label(
                                postureService.detectionMode == .side
                                    ? "摄像头方位: 侧置（按水平前伸位移检测）"
                                    : "摄像头方位: 正对屏幕（按面部放大检测）",
                                systemImage: postureService.detectionMode == .side
                                    ? "camera.on.rectangle" : "camera"
                            )
                            .font(.caption)
                            .foregroundColor(.secondary)

                            Text("移动摄像头位置或更换座位后请重新校准。侧置模式需要摄像头仍能看到双眼（约 60° 以内），完全正侧面无法检测。")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(10)
                }

                // 检测灵敏度
                GroupBox("检测灵敏度") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("头部前伸多少后触发提醒")
                                .font(.callout)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text(sensitivityLabel)
                                .font(.body)
                                .fontWeight(.medium)
                        }
                        // 阈值越小越灵敏，滑杆反向显示为"灵敏度"
                        Slider(
                            value: $preferencesService.postureSensitivity,
                            in: Constants.minPostureSensitivity...Constants.maxPostureSensitivity,
                            step: 0.05
                        )
                        HStack {
                            Text("灵敏（轻微前伸即提醒）")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("宽松（明显凑近才提醒）")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(10)
                }

                // 提醒颜色
                GroupBox("提醒颜色") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("颈前伸提醒使用独立颜色的边缘脉冲，与眨眼提醒区分")
                            .font(.callout)
                            .foregroundColor(.secondary)

                        HStack(spacing: 10) {
                            ForEach(predefinedColors, id: \.name) { item in
                                Button {
                                    preferencesService.postureFadeColor = item.color
                                } label: {
                                    Circle()
                                        .fill(Color(item.color))
                                        .frame(width: 26, height: 26)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(
                                                    preferencesService.postureFadeColor.isClose(to: item.color) ? Color.accentColor : Color.gray.opacity(0.3),
                                                    lineWidth: preferencesService.postureFadeColor.isClose(to: item.color) ? 3 : 1
                                                )
                                        )
                                }
                                .buttonStyle(.plain)
                                .help(item.name)
                            }
                        }
                    }
                    .padding(10)
                }

                // 实时状态（调试/反馈）
                if preferencesService.postureReminderEnabled && postureService.isCalibrated {
                    GroupBox("实时状态") {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("当前距离比例（瞳距 / 基线）")
                                    .font(.callout)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text(postureService.currentRatio > 0
                                     ? String(format: "%.2f", postureService.currentRatio)
                                     : "未检测到人脸")
                                    .font(.body)
                                    .monospacedDigit()
                            }
                            if postureService.detectionMode == .side {
                                HStack {
                                    Text("前伸位移（头高单位）")
                                        .font(.callout)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text(postureService.currentRatio > 0
                                         ? String(format: "%+.2f", postureService.currentForwardDisplacement)
                                         : "—")
                                        .font(.body)
                                        .monospacedDigit()
                                }
                            }
                            HStack {
                                Text("姿势状态")
                                    .font(.callout)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Label(
                                    postureService.isPoorPosture ? "颈前伸" : "正常",
                                    systemImage: postureService.isPoorPosture ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
                                )
                                .foregroundColor(postureService.isPoorPosture ? .orange : .green)
                            }
                        }
                        .padding(10)
                    }
                }

                // 工作原理说明
                GroupBox("工作原理") {
                    Text("本功能采用基线对比法，并在校准时自动识别摄像头方位：摄像头正对时，颈前伸会使头部靠近摄像头，以双眼间距的放大为主信号——瞳距对抬头、低头、歪头等头部旋转不敏感，只反映真实的距离变化；摄像头侧置时（如多屏场景 MacBook 放在主显示器旁），颈前伸表现为头部沿面部朝向的水平移动，此时以位移为主信号。该检测复用眨眼检测的人脸数据，不增加额外耗电。建议在常用坐姿和屏幕距离下校准；更换座位、显示器或摄像头摆位后请重新校准。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(10)
                }
            }
            .padding(24)
        }
    }

    // MARK: - Helpers

    /// 启用开关绑定：打开时先检查摄像头权限
    private var enableBinding: Binding<Bool> {
        Binding(
            get: { preferencesService.postureReminderEnabled },
            set: { newValue in
                if newValue {
                    PermissionsService.shared.checkCameraAccess { granted in
                        DispatchQueue.main.async {
                            if granted {
                                preferencesService.postureReminderEnabled = true
                            } else {
                                preferencesService.postureReminderEnabled = false
                                PermissionsService.shared.openSystemPreferences()
                            }
                        }
                    }
                } else {
                    preferencesService.postureReminderEnabled = false
                }
            }
        )
    }

    /// 把阈值比例显示为"面部放大百分比"，比裸比例更直观
    private var sensitivityLabel: String {
        let percent = Int(round((preferencesService.postureSensitivity - 1.0) * 100))
        return "面部放大 \(percent)%"
    }

    private var isCalibrating: Bool {
        if case .collecting = postureService.calibrationState { return true }
        return false
    }

    private var calibrateButtonTitle: String {
        if isCalibrating { return "校准中..." }
        return postureService.isCalibrated ? "重新校准" : "开始校准"
    }

    @ViewBuilder
    private var calibrationStatusView: some View {
        switch postureService.calibrationState {
        case .idle:
            if postureService.isCalibrated {
                Label("已校准", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundColor(.green)
            }
        case .collecting:
            Text("请保持良好坐姿...")
                .font(.caption)
                .foregroundColor(.secondary)
        case .done:
            Label("校准完成", systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundColor(.green)
        case .failed(let message):
            Label(message, systemImage: "xmark.circle.fill")
                .font(.caption)
                .foregroundColor(.red)
        }
    }
}

// MARK: - Preview

#Preview {
    PostureReminderSettingsView(preferencesService: PreferencesService.shared)
}
