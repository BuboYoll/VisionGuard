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

    // 休息窗口的宽高比 (约 5:6)
    private let targetAspectRatio: CGFloat = 5.0 / 6.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // 说明文字
                Text("遵循 20-20-20 规则：每工作一段时间后提醒您休息，看向远处让眼睛放松。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                // 启用开关
                Toggle("启用休息提醒", isOn: $preferencesService.breakReminderEnabled)
                    .toggleStyle(.switch)

                // 工作间隔
                GroupBox("工作间隔") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("每隔多长时间提醒休息")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(preferencesService.workInterval) 分钟")
                                .font(.body)
                                .monospacedDigit()
                        }
                        Slider(
                            value: Binding(
                                get: { Double(preferencesService.workInterval) },
                                set: { preferencesService.workInterval = Int($0) }
                            ),
                            in: Double(Constants.minWorkInterval)...Double(Constants.maxWorkInterval),
                            step: 5
                        )
                    }
                    .padding(.vertical, 4)
                }

                // 休息时长
                GroupBox("休息时长") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("每次休息的持续时间")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text(formatDuration(preferencesService.breakDuration))
                                .font(.body)
                                .monospacedDigit()
                        }
                        Slider(
                            value: Binding(
                                get: { Double(preferencesService.breakDuration) },
                                set: { preferencesService.breakDuration = Int($0) }
                            ),
                            in: Double(Constants.minBreakDuration)...Double(Constants.maxBreakDuration),
                            step: 10
                        )
                        HStack {
                            Text("30 秒")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("2 分钟")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                // 计时器样式
                GroupBox("计时器样式") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("选择休息提醒时显示的计时器样式")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        HStack(spacing: 16) {
                            TimerStyleButton(
                                title: "圆形进度",
                                systemImage: "circle.dashed",
                                isSelected: preferencesService.timerStyle == "circle",
                                action: { preferencesService.timerStyle = "circle" }
                            )

                            TimerStyleButton(
                                title: "翻页时钟",
                                systemImage: "clock.fill",
                                isSelected: preferencesService.timerStyle == "flipClock",
                                action: { preferencesService.timerStyle = "flipClock" }
                            )
                        }
                    }
                    .padding(.vertical, 4)
                }

                Divider()

                // 自定义内容标题
                Text("自定义提醒内容")
                    .font(.headline)

                // 自定义标语
                GroupBox("标题") {
                    TextField("休息时显示的标题", text: $preferencesService.breakReminderTitle)
                        .textFieldStyle(.roundedBorder)
                }

                GroupBox("副标题") {
                    TextField("休息时显示的副标题", text: $preferencesService.breakReminderSubtitle)
                        .textFieldStyle(.roundedBorder)
                }

                // 自定义背景图片
                GroupBox("自定义背景图片") {
                    VStack(spacing: 12) {
                        // 图片预览区域（支持拖拽）
                        ImageDropView(
                            imagePath: $preferencesService.breakReminderImagePath,
                            customImage: $customImage,
                            onImageDropped: { image in
                                imageToCrop = image
                                showingCropView = true
                            }
                        )

                        HStack(spacing: 12) {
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
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Spacer()
            }
            .padding()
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

// MARK: - Timer Style Button

struct TimerStyleButton: View {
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

        // 将裁剪框坐标转换为原始图片坐标
        let scaleX = imageSize.width / displayedImageRect.width
        let scaleY = imageSize.height / displayedImageRect.height

        let sourceX = (cropRect.minX - displayedImageRect.minX) * scaleX
        let sourceY = (cropRect.minY - displayedImageRect.minY) * scaleY
        let sourceWidth = cropRect.width * scaleX
        let sourceHeight = cropRect.height * scaleY

        let sourceRect = CGRect(x: sourceX, y: sourceY, width: sourceWidth, height: sourceHeight)

        // 创建裁剪后的图片
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            onCrop(image)
            return
        }

        // 注意：CGImage 的 Y 轴方向与 NSImage 相反
        let flippedY = imageSize.height - sourceY - sourceHeight
        let flippedRect = CGRect(x: sourceX, y: flippedY, width: sourceWidth, height: sourceHeight)

        guard let croppedCGImage = cgImage.cropping(to: flippedRect) else {
            onCrop(image)
            return
        }

        let croppedImage = NSImage(cgImage: croppedCGImage, size: NSSize(width: sourceWidth, height: sourceHeight))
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

    private var previewDuration: Int {
        min(preferencesService.breakDuration, 60) // 预览最多60秒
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

            // 预览内容
            ZStack {
                // 背景层
                if let image = customImage {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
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

                    // 倒计时（根据样式显示）
                    if preferencesService.timerStyle == "flipClock" {
                        PreviewFlipClockView(remainingSeconds: remainingSeconds, totalSeconds: previewDuration)
                    } else {
                        ZStack {
                            Circle()
                                .stroke(Color.white.opacity(0.15), lineWidth: 6)
                                .frame(width: 140, height: 140)

                            Circle()
                                .trim(from: 0, to: CGFloat(remainingSeconds) / CGFloat(previewDuration))
                                .stroke(
                                    Color.white,
                                    style: StrokeStyle(lineWidth: 6, lineCap: .round)
                                )
                                .frame(width: 140, height: 140)
                                .rotationEffect(.degrees(-90))

                            Text(formatTime(remainingSeconds))
                                .font(.system(size: 36, weight: .medium, design: .monospaced))
                                .foregroundColor(.white)
                        }
                    }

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
            .clipped()
        }
        .frame(width: 400, height: 520)
        .onAppear {
            startTimer()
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

    private func formatTime(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let secs = seconds % 60
        if minutes > 0 {
            return String(format: "%d:%02d", minutes, secs)
        } else {
            return "\(secs)"
        }
    }
}

// MARK: - Preview Flip Clock View (简化版翻页时钟)

struct PreviewFlipClockView: View {
    let remainingSeconds: Int
    let totalSeconds: Int

    var body: some View {
        HStack(spacing: 12) {
            if totalSeconds >= 60 {
                // Minutes
                PreviewFlipDigitView(value: remainingSeconds / 60)

                Text(":")
                    .font(.system(size: 48, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.8))
            }

            // Seconds tens
            PreviewFlipDigitView(value: (remainingSeconds % 60) / 10)

            // Seconds ones
            PreviewFlipDigitView(value: remainingSeconds % 10)
        }
    }
}

struct PreviewFlipDigitView: View {
    let value: Int

    private let digitWidth: CGFloat = 56
    private let digitHeight: CGFloat = 80
    private let halfHeight: CGFloat = 39
    private let fontSize: CGFloat = 52

    var body: some View {
        ZStack {
            // Shadow
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.black.opacity(0.3))
                .frame(width: digitWidth, height: digitHeight)
                .offset(y: 2)
                .blur(radius: 4)

            VStack(spacing: 2) {
                // Top half
                ZStack {
                    UnevenRoundedRectangle(
                        topLeadingRadius: 8,
                        bottomLeadingRadius: 2,
                        bottomTrailingRadius: 2,
                        topTrailingRadius: 8
                    )
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.18), Color(white: 0.12)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    Text("\(value)")
                        .font(.system(size: fontSize, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                        .frame(width: digitWidth, height: digitHeight)
                        .offset(y: halfHeight / 2 + 1)
                }
                .frame(width: digitWidth, height: halfHeight)
                .clipped()

                // Bottom half
                ZStack {
                    UnevenRoundedRectangle(
                        topLeadingRadius: 2,
                        bottomLeadingRadius: 8,
                        bottomTrailingRadius: 8,
                        topTrailingRadius: 2
                    )
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.10), Color(white: 0.08)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    Text("\(value)")
                        .font(.system(size: fontSize, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                        .frame(width: digitWidth, height: digitHeight)
                        .offset(y: -halfHeight / 2 - 1)
                }
                .frame(width: digitWidth, height: halfHeight)
                .clipped()
            }
        }
        .frame(width: digitWidth, height: digitHeight)
    }
}

#Preview {
    BreakReminderSettingsView(preferencesService: PreferencesService.shared)
        .frame(width: 500, height: 700)
}
