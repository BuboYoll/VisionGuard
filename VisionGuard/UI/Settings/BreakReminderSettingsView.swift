//
//  BreakReminderSettingsView.swift
//  VisionGuard
//
//  护眼卫士 - 休息提醒设置面板
//

import SwiftUI
import UniformTypeIdentifiers

struct BreakReminderSettingsView: View {
    @ObservedObject var preferencesService: PreferencesService
    @State private var showingImagePicker = false
    @State private var customImage: NSImage? = nil
    @State private var showingCropView = false
    @State private var imageToCrop: NSImage? = nil
    @State private var showingPreview = false
    @State private var showDurationLimitsSettings = false

    // 休息窗口的宽高比 (约 5:6)
    private let targetAspectRatio: CGFloat = 5.0 / 6.0

    // 休息时长的绝对范围限制
    private let absoluteMinDuration: Int = 10  // 最小10秒
    private let absoluteMaxDuration: Int = 600 // 最大10分钟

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

                // 保留原有的自定义范围设置（折叠）
                GroupBox {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("高级设置")
                            .font(.callout)
                            .foregroundColor(.secondary)

                        // 自定义范围设置
                        DisclosureGroup("自定义时长范围", isExpanded: $showDurationLimitsSettings) {
                            VStack(alignment: .leading, spacing: 12) {
                                // 最小时长
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("最小休息时长")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                        Spacer()
                                        Text(formatDuration(preferencesService.customMinBreakDuration))
                                            .font(.caption)
                                            .fontWeight(.medium)
                                            .monospacedDigit()
                                    }
                                    Slider(
                                        value: Binding(
                                            get: { Double(preferencesService.customMinBreakDuration) },
                                            set: { newValue in
                                                let intValue = Int(newValue)
                                                // 确保最小值不超过最大值
                                                if intValue < preferencesService.customMaxBreakDuration {
                                                    preferencesService.customMinBreakDuration = intValue
                                                    // 如果当前值小于新的最小值，调整当前值
                                                    if preferencesService.breakDuration < intValue {
                                                        preferencesService.breakDuration = intValue
                                                    }
                                                }
                                            }
                                        ),
                                        in: Double(absoluteMinDuration)...Double(preferencesService.customMaxBreakDuration - 10),
                                        step: 10
                                    )
                                }

                                // 最大时长
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("最大休息时长")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                        Spacer()
                                        Text(formatDuration(preferencesService.customMaxBreakDuration))
                                            .font(.caption)
                                            .fontWeight(.medium)
                                            .monospacedDigit()
                                    }
                                    Slider(
                                        value: Binding(
                                            get: { Double(preferencesService.customMaxBreakDuration) },
                                            set: { newValue in
                                                let intValue = Int(newValue)
                                                // 确保最大值不小于最小值
                                                if intValue > preferencesService.customMinBreakDuration {
                                                    preferencesService.customMaxBreakDuration = intValue
                                                    // 如果当前值大于新的最大值，调整当前值
                                                    if preferencesService.breakDuration > intValue {
                                                        preferencesService.breakDuration = intValue
                                                    }
                                                }
                                            }
                                        ),
                                        in: Double(preferencesService.customMinBreakDuration + 10)...Double(absoluteMaxDuration),
                                        step: 10
                                    )
                                }

                                // 重置按钮
                                Button(action: {
                                    preferencesService.customMinBreakDuration = Constants.minBreakDuration
                                    preferencesService.customMaxBreakDuration = Constants.maxBreakDuration
                                    // 确保当前值在新范围内
                                    preferencesService.breakDuration = max(
                                        Constants.minBreakDuration,
                                        min(Constants.maxBreakDuration, preferencesService.breakDuration)
                                    )
                                }) {
                                    Label("恢复默认范围 (30秒 - 2分钟)", systemImage: "arrow.counterclockwise")
                                        .font(.caption)
                                }
                                .buttonStyle(.link)
                            }
                            .padding(.top, 8)
                        }
                        .font(.callout)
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

                // 自定义背景图片
                GroupBox("自定义背景图片") {
                    VStack(spacing: 14) {
                        // 图片预览区域（支持拖拽）
                        ImageDropView(
                            imagePath: $preferencesService.breakReminderImagePath,
                            customImage: $customImage,
                            onImageDropped: { image in
                                imageToCrop = image
                                showingCropView = true
                            }
                        )

                        HStack(spacing: 14) {
                            Button("选择图片...") {
                                showingImagePicker = true
                            }

                            Button("预览效果") {
                                showingPreview = true
                            }
                            .buttonStyle(.borderedProminent)

                            if preferencesService.breakReminderImagePath != nil {
                                Button("恢复默认") {
                                    preferencesService.breakReminderImagePath = nil
                                    customImage = nil
                                }
                                .foregroundColor(.red)
                            }
                        }

                        Text("图片将作为休息提醒的背景，选择后可裁剪适合的区域")
                            .font(.callout)
                            .foregroundColor(.secondary)
                    }
                    .padding(10)
                }

                Spacer()
            }
            .padding(20)
        }
        .fileImporter(
            isPresented: $showingImagePicker,
            allowedContentTypes: [.png, .jpeg, .heic],
            allowsMultipleSelection: false
        ) { result in
            handleImageSelection(result)
        }
        .sheet(isPresented: $showingCropView) {
            if let image = imageToCrop {
                ImageCropView(
                    image: image,
                    targetAspectRatio: targetAspectRatio,
                    onCrop: { croppedImage in
                        saveCroppedImage(croppedImage)
                        showingCropView = false
                        imageToCrop = nil
                    },
                    onCancel: {
                        showingCropView = false
                        imageToCrop = nil
                    }
                )
            }
        }
        .sheet(isPresented: $showingPreview) {
            BreakReminderPreviewView(
                preferencesService: preferencesService,
                customImage: customImage,
                onDismiss: {
                    showingPreview = false
                }
            )
        }
        .onAppear {
            loadCustomImage()
        }
    }

    private func handleImageSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            loadImageForCropping(from: url)
        case .failure(let error):
            print("Image selection failed: \(error.localizedDescription)")
        }
    }

    private func loadImageForCropping(from url: URL) {
        guard url.startAccessingSecurityScopedResource() else { return }
        defer { url.stopAccessingSecurityScopedResource() }

        guard let image = NSImage(contentsOf: url) else { return }

        // 显示裁剪视图
        imageToCrop = image
        showingCropView = true
    }

    private func saveCroppedImage(_ image: NSImage) {
        // 保存到 App Support 目录
        if let appSupportURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let visionGuardDir = appSupportURL.appendingPathComponent("VisionGuard")

            // 创建目录
            try? FileManager.default.createDirectory(at: visionGuardDir, withIntermediateDirectories: true)

            let imagePath = visionGuardDir.appendingPathComponent("break_reminder_image.png")

            // 保存图片
            if let tiffData = image.tiffRepresentation,
               let bitmapImage = NSBitmapImageRep(data: tiffData),
               let pngData = bitmapImage.representation(using: .png, properties: [:]) {
                try? pngData.write(to: imagePath)
                preferencesService.breakReminderImagePath = imagePath.path
                customImage = image
            }
        }
    }

    private func loadCustomImage() {
        guard let path = preferencesService.breakReminderImagePath else { return }
        customImage = NSImage(contentsOfFile: path)
    }

    private func formatDuration(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let secs = seconds % 60
        if minutes > 0 && secs > 0 {
            return "\(minutes) 分 \(secs) 秒"
        } else if minutes > 0 {
            return "\(minutes) 分钟"
        } else {
            return "\(secs) 秒"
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

// MARK: - Image Drop View

struct ImageDropView: View {
    @Binding var imagePath: String?
    @Binding var customImage: NSImage?
    var onImageDropped: ((NSImage) -> Void)?
    @State private var isTargeted = false

    // 休息窗口的宽高比 (5:6)
    private let targetAspectRatio: CGFloat = 5.0 / 6.0
    private let previewHeight: CGFloat = 180

    var body: some View {
        HStack {
            Spacer()

            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(isTargeted ? Color.accentColor.opacity(0.1) : Color.gray.opacity(0.1))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(
                                isTargeted ? Color.accentColor : Color.gray.opacity(0.3),
                                style: StrokeStyle(lineWidth: 2, dash: [8])
                            )
                    )

                if let image = customImage {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: previewHeight * targetAspectRatio - 20, height: previewHeight - 20)
                        .clipped()
                        .cornerRadius(8)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.largeTitle)
                            .foregroundColor(.secondary)
                        Text("拖拽图片到此处")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .frame(width: previewHeight * targetAspectRatio, height: previewHeight)
            .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
                handleDrop(providers: providers)
            }

            Spacer()
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }

        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, error in
            guard error == nil,
                  let data = item as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil) else {
                return
            }

            // 检查是否是图片文件
            let imageExtensions = ["png", "jpg", "jpeg", "heic"]
            guard imageExtensions.contains(url.pathExtension.lowercased()) else { return }

            DispatchQueue.main.async {
                loadDroppedImage(from: url)
            }
        }

        return true
    }

    private func loadDroppedImage(from url: URL) {
        guard let image = NSImage(contentsOf: url) else { return }

        // 如果有回调，触发裁剪流程
        if let onImageDropped = onImageDropped {
            onImageDropped(image)
        }
    }
}

// MARK: - Image Crop View

struct ImageCropView: View {
    let image: NSImage
    let targetAspectRatio: CGFloat  // 宽/高
    let onCrop: (NSImage) -> Void
    let onCancel: () -> Void

    @State private var cropRect: CGRect = .zero
    @State private var imageSize: CGSize = .zero
    @State private var viewSize: CGSize = .zero
    @State private var displayedImageRect: CGRect = .zero
    @State private var isDragging = false
    @State private var dragOffset: CGSize = .zero

    private let minCropSize: CGFloat = 100

    var body: some View {
        VStack(spacing: 0) {
            // 标题栏
            HStack {
                Button("取消") {
                    onCancel()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Text("裁剪图片")
                    .font(.headline)

                Spacer()

                Button("完成") {
                    cropImage()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .padding()

            Divider()

            // 图片和裁剪区域
            GeometryReader { geometry in
                ZStack {
                    // 原始图片
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .background(
                            GeometryReader { imageGeometry in
                                Color.clear.onAppear {
                                    updateImageLayout(in: geometry.size, imageGeometry: imageGeometry)
                                }
                            }
                        )

                    // 暗色遮罩（裁剪区域外）
                    if cropRect != .zero {
                        CropOverlayView(cropRect: cropRect, viewSize: geometry.size)
                    }

                    // 裁剪框
                    if cropRect != .zero {
                        CropFrameView(
                            cropRect: $cropRect,
                            displayedImageRect: displayedImageRect,
                            targetAspectRatio: targetAspectRatio,
                            minCropSize: minCropSize
                        )
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
                .onAppear {
                    viewSize = geometry.size
                }
                .onChange(of: geometry.size) { _, newSize in
                    viewSize = newSize
                    updateImageLayout(in: newSize, imageGeometry: nil)
                }
            }

            Divider()

            // 提示文字
            Text("拖动裁剪框或拖动角落调整大小")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding()
        }
        .frame(width: 600, height: 500)
        .background(Color(NSColor.windowBackgroundColor))
    }

    private func updateImageLayout(in containerSize: CGSize, imageGeometry: GeometryProxy?) {
        imageSize = image.size

        // 计算图片在视图中的实际显示大小和位置
        let imageAspect = imageSize.width / imageSize.height
        let containerAspect = containerSize.width / containerSize.height

        var displayWidth: CGFloat
        var displayHeight: CGFloat

        if imageAspect > containerAspect {
            displayWidth = containerSize.width
            displayHeight = containerSize.width / imageAspect
        } else {
            displayHeight = containerSize.height
            displayWidth = containerSize.height * imageAspect
        }

        let x = (containerSize.width - displayWidth) / 2
        let y = (containerSize.height - displayHeight) / 2

        displayedImageRect = CGRect(x: x, y: y, width: displayWidth, height: displayHeight)

        // 初始化裁剪框（居中，占图片80%）
        if cropRect == .zero {
            initializeCropRect()
        }
    }

    private func initializeCropRect() {
        guard displayedImageRect.width > 0, displayedImageRect.height > 0 else { return }

        // 计算符合目标比例的最大裁剪区域
        let maxWidth = displayedImageRect.width * 0.8
        let maxHeight = displayedImageRect.height * 0.8

        var cropWidth: CGFloat
        var cropHeight: CGFloat

        if maxWidth / maxHeight > targetAspectRatio {
            // 高度受限
            cropHeight = maxHeight
            cropWidth = cropHeight * targetAspectRatio
        } else {
            // 宽度受限
            cropWidth = maxWidth
            cropHeight = cropWidth / targetAspectRatio
        }

        let cropX = displayedImageRect.midX - cropWidth / 2
        let cropY = displayedImageRect.midY - cropHeight / 2

        cropRect = CGRect(x: cropX, y: cropY, width: cropWidth, height: cropHeight)
    }

    private func cropImage() {
        guard displayedImageRect.width > 0, displayedImageRect.height > 0 else {
            onCrop(image)
            return
        }

        // 创建裁剪后的图片
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            onCrop(image)
            return
        }

        // 使用 CGImage 的实际像素尺寸（Retina 屏幕上可能是 NSImage 逻辑尺寸的 2 倍）
        let cgImageWidth = CGFloat(cgImage.width)
        let cgImageHeight = CGFloat(cgImage.height)

        // 将裁剪框坐标转换为 CGImage 的像素坐标
        let scaleX = cgImageWidth / displayedImageRect.width
        let scaleY = cgImageHeight / displayedImageRect.height

        let sourceX = (cropRect.minX - displayedImageRect.minX) * scaleX
        let sourceY = (cropRect.minY - displayedImageRect.minY) * scaleY
        let sourceWidth = cropRect.width * scaleX
        let sourceHeight = cropRect.height * scaleY

        // 注意：CGImage 的 Y 轴方向与显示坐标相反
        let flippedY = cgImageHeight - sourceY - sourceHeight
        let flippedRect = CGRect(x: sourceX, y: flippedY, width: sourceWidth, height: sourceHeight)

        // 确保裁剪区域在有效范围内
        let clampedRect = CGRect(
            x: max(0, flippedRect.minX),
            y: max(0, flippedRect.minY),
            width: min(flippedRect.width, cgImageWidth - max(0, flippedRect.minX)),
            height: min(flippedRect.height, cgImageHeight - max(0, flippedRect.minY))
        )

        guard clampedRect.width > 0, clampedRect.height > 0,
              let croppedCGImage = cgImage.cropping(to: clampedRect) else {
            onCrop(image)
            return
        }

        // 使用裁剪后的像素尺寸创建 NSImage
        let croppedImage = NSImage(cgImage: croppedCGImage, size: NSSize(width: croppedCGImage.width, height: croppedCGImage.height))
        onCrop(croppedImage)
    }
}

// MARK: - Crop Overlay View

struct CropOverlayView: View {
    let cropRect: CGRect
    let viewSize: CGSize

    var body: some View {
        Path { path in
            // 外部矩形
            path.addRect(CGRect(origin: .zero, size: viewSize))
            // 内部裁剪区域（反向绘制以创建孔洞）
            path.addRect(cropRect)
        }
        .fill(Color.black.opacity(0.5), style: FillStyle(eoFill: true))
        .allowsHitTesting(false)
    }
}

// MARK: - Crop Frame View

struct CropFrameView: View {
    @Binding var cropRect: CGRect
    let displayedImageRect: CGRect
    let targetAspectRatio: CGFloat
    let minCropSize: CGFloat

    @State private var dragStart: CGPoint = .zero
    @State private var initialRect: CGRect = .zero
    @State private var isDraggingFrame = false

    private let handleSize: CGFloat = 24
    private let borderWidth: CGFloat = 2

    var body: some View {
        ZStack {
            // 裁剪框边框
            Rectangle()
                .stroke(Color.white, lineWidth: borderWidth)
                .frame(width: cropRect.width, height: cropRect.height)
                .position(x: cropRect.midX, y: cropRect.midY)
                .shadow(color: .black.opacity(0.3), radius: 2)

            // 网格线
            GridLinesView(rect: cropRect)

            // 拖动整个框的区域 - 使用更大的可点击区域
            Rectangle()
                .fill(Color.white.opacity(0.001)) // 几乎透明但可点击
                .frame(width: max(cropRect.width - handleSize, 50), height: max(cropRect.height - handleSize, 50))
                .position(x: cropRect.midX, y: cropRect.midY)
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            if !isDraggingFrame {
                                isDraggingFrame = true
                                initialRect = cropRect
                            }

                            let translation = value.translation

                            var newX = initialRect.minX + translation.width
                            var newY = initialRect.minY + translation.height

                            // 限制在图片范围内
                            newX = max(displayedImageRect.minX, min(newX, displayedImageRect.maxX - cropRect.width))
                            newY = max(displayedImageRect.minY, min(newY, displayedImageRect.maxY - cropRect.height))

                            cropRect = CGRect(x: newX, y: newY, width: cropRect.width, height: cropRect.height)
                        }
                        .onEnded { _ in
                            isDraggingFrame = false
                            initialRect = .zero
                        }
                )
                .contentShape(Rectangle())

            // 四个角的调整手柄
            cornerHandle(at: .topLeft)
            cornerHandle(at: .topRight)
            cornerHandle(at: .bottomLeft)
            cornerHandle(at: .bottomRight)
        }
    }

    enum Corner {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    @ViewBuilder
    private func cornerHandle(at corner: Corner) -> some View {
        let position: CGPoint = {
            switch corner {
            case .topLeft: return CGPoint(x: cropRect.minX, y: cropRect.minY)
            case .topRight: return CGPoint(x: cropRect.maxX, y: cropRect.minY)
            case .bottomLeft: return CGPoint(x: cropRect.minX, y: cropRect.maxY)
            case .bottomRight: return CGPoint(x: cropRect.maxX, y: cropRect.maxY)
            }
        }()

        Circle()
            .fill(Color.white)
            .frame(width: handleSize, height: handleSize)
            .shadow(color: .black.opacity(0.3), radius: 2)
            .position(position)
            .gesture(resizeGesture(corner: corner))
    }

    private func resizeGesture(corner: Corner) -> some Gesture {
        DragGesture()
            .onChanged { value in
                if dragStart == .zero {
                    dragStart = value.startLocation
                    initialRect = cropRect
                }

                let translation = CGSize(
                    width: value.location.x - dragStart.x,
                    height: value.location.y - dragStart.y
                )

                resizeCropRect(corner: corner, translation: translation)
            }
            .onEnded { _ in
                dragStart = .zero
                initialRect = .zero
            }
    }

    private func resizeCropRect(corner: Corner, translation: CGSize) {
        var newRect = initialRect

        switch corner {
        case .topLeft:
            let deltaWidth = -translation.width
            let deltaHeight = deltaWidth / targetAspectRatio
            newRect.origin.x = initialRect.minX + translation.width
            newRect.origin.y = initialRect.minY - deltaHeight + translation.width / targetAspectRatio
            newRect.size.width = initialRect.width + deltaWidth
            newRect.size.height = newRect.size.width / targetAspectRatio

        case .topRight:
            let deltaWidth = translation.width
            let deltaHeight = deltaWidth / targetAspectRatio
            newRect.origin.y = initialRect.minY - deltaHeight + translation.width / targetAspectRatio
            newRect.origin.y = initialRect.maxY - (initialRect.width + deltaWidth) / targetAspectRatio
            newRect.size.width = initialRect.width + deltaWidth
            newRect.size.height = newRect.size.width / targetAspectRatio

        case .bottomLeft:
            let deltaWidth = -translation.width
            newRect.origin.x = initialRect.minX + translation.width
            newRect.size.width = initialRect.width + deltaWidth
            newRect.size.height = newRect.size.width / targetAspectRatio

        case .bottomRight:
            let deltaWidth = translation.width
            newRect.size.width = initialRect.width + deltaWidth
            newRect.size.height = newRect.size.width / targetAspectRatio
        }

        // 确保最小尺寸
        guard newRect.width >= minCropSize, newRect.height >= minCropSize else { return }

        // 确保在图片范围内
        guard newRect.minX >= displayedImageRect.minX,
              newRect.minY >= displayedImageRect.minY,
              newRect.maxX <= displayedImageRect.maxX,
              newRect.maxY <= displayedImageRect.maxY else { return }

        cropRect = newRect
    }
}

// MARK: - Grid Lines View

struct GridLinesView: View {
    let rect: CGRect

    var body: some View {
        Path { path in
            // 垂直线
            let thirdWidth = rect.width / 3
            path.move(to: CGPoint(x: rect.minX + thirdWidth, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + thirdWidth, y: rect.maxY))
            path.move(to: CGPoint(x: rect.minX + thirdWidth * 2, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + thirdWidth * 2, y: rect.maxY))

            // 水平线
            let thirdHeight = rect.height / 3
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + thirdHeight))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + thirdHeight))
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + thirdHeight * 2))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + thirdHeight * 2))
        }
        .stroke(Color.white.opacity(0.5), lineWidth: 1)
        .allowsHitTesting(false)
    }
}

// MARK: - Break Reminder Preview View

struct BreakReminderPreviewView: View {
    @ObservedObject var preferencesService: PreferencesService
    let customImage: NSImage?
    let onDismiss: () -> Void

    @State private var remainingSeconds: Int = 20
    @State private var timer: Timer?
    @State private var extractedColors: (primary: Color, secondary: Color) = (.white, .white.opacity(0.7))

    // 预览窗口尺寸与实际休息窗口一致 (宽:高 = 1:1.2 = 5:6)
    private let previewWidth: CGFloat = 400
    private var previewHeight: CGFloat { previewWidth * 1.2 }

    private var previewDuration: Int {
        min(preferencesService.breakDuration, 60) // 预览最多60秒
    }

    private var progress: Double {
        Double(remainingSeconds) / Double(previewDuration)
    }

    var body: some View {
        VStack(spacing: 0) {
            // 标题栏
            HStack {
                Text("休息提醒预览")
                    .font(.headline)

                Spacer()

                Button("关闭") {
                    timer?.invalidate()
                    onDismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding()
            .background(Color(NSColor.windowBackgroundColor))

            Divider()

            // 预览内容 - 与实际休息窗口一致
            ZStack {
                // 背景层
                if let image = customImage {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: previewWidth, height: previewHeight)
                        .clipped()
                        .overlay(Color.black.opacity(0.5))
                } else {
                    LinearGradient(
                        colors: [
                            Color(red: 0.1, green: 0.1, blue: 0.2),
                            Color(red: 0.15, green: 0.2, blue: 0.3)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }

                VStack(spacing: 24) {
                    // 当没有背景图片时显示默认眼睛图标
                    if customImage == nil {
                        Image(systemName: "eye")
                            .font(.system(size: 50))
                            .foregroundColor(.white)
                            .symbolEffect(.pulse, options: .repeating)
                    } else {
                        Spacer()
                            .frame(height: 20)
                    }

                    // 标题
                    Text(preferencesService.breakReminderTitle)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(.white)

                    // 副标题
                    Text(preferencesService.breakReminderSubtitle)
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.7))

                    // 倒计时 - 使用与实际视图相同的 CircleTimerView
                    CircleTimerView(
                        remainingSeconds: remainingSeconds,
                        progress: progress,
                        primaryColor: extractedColors.primary,
                        secondaryColor: extractedColors.secondary
                    )

                    Spacer()
                        .frame(height: 8)

                    // 按钮（仅预览，不可操作）
                    HStack(spacing: 16) {
                        Text("跳过")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.15))
                            .cornerRadius(20)

                        Text("稍后提醒")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .background(Color.blue.opacity(0.5))
                            .cornerRadius(20)
                    }

                    Text("按 Esc 键跳过")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.3))
                        .padding(.top, 8)
                }
                .padding(.vertical, 30)
                .padding(.horizontal, 20)
            }
            .frame(width: previewWidth, height: previewHeight)
            .clipped()
        }
        .frame(width: previewWidth, height: previewHeight + 60) // 加上标题栏高度
        .onAppear {
            startTimer()
            extractColorsFromImage()
        }
        .onDisappear {
            timer?.invalidate()
        }
    }

    private func startTimer() {
        remainingSeconds = previewDuration
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            if remainingSeconds > 0 {
                remainingSeconds -= 1
            } else {
                remainingSeconds = previewDuration
            }
        }
    }

    private func extractColorsFromImage() {
        guard let image = customImage else {
            extractedColors = (.white, .white.opacity(0.7))
            return
        }
        extractedColors = extractDominantColors(from: image)
    }

    private func extractDominantColors(from image: NSImage) -> (primary: Color, secondary: Color) {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return (.white, .white.opacity(0.7))
        }

        let width = min(cgImage.width, 50)
        let height = min(cgImage.height, 50)

        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return (.white, .white.opacity(0.7))
        }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        guard let data = context.data else {
            return (.white, .white.opacity(0.7))
        }

        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)

        var brightColors: [(r: Double, g: Double, b: Double, brightness: Double)] = []

        for y in stride(from: 0, to: height, by: 2) {
            for x in stride(from: 0, to: width, by: 2) {
                let offset = (y * width + x) * 4
                let r = Double(pixels[offset]) / 255.0
                let g = Double(pixels[offset + 1]) / 255.0
                let b = Double(pixels[offset + 2]) / 255.0

                let brightness = (r + g + b) / 3.0
                let saturation = max(r, g, b) - min(r, g, b)

                if brightness > 0.4 && saturation > 0.1 {
                    brightColors.append((r, g, b, brightness))
                }
            }
        }

        if brightColors.isEmpty {
            return (.white, .white.opacity(0.7))
        }

        brightColors.sort { $0.brightness > $1.brightness }
        let topColors = Array(brightColors.prefix(10))

        if let primary = topColors.first {
            let primaryColor = Color(red: primary.r, green: primary.g, blue: primary.b)
            let secondaryColor = Color(red: primary.r, green: primary.g, blue: primary.b).opacity(0.7)
            return (primaryColor, secondaryColor)
        }

        return (.white, .white.opacity(0.7))
    }
}

#Preview {
    BreakReminderSettingsView(preferencesService: PreferencesService.shared)
        .frame(width: 500, height: 700)
}
