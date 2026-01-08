//
//  BreakReminderView.swift
//  VisionGuard
//
//  护眼卫士 - 休息提醒窗口界面
//

import SwiftUI

struct BreakReminderView: View {
    @ObservedObject var service: BreakReminderService
    @ObservedObject var preferencesService = PreferencesService.shared
    @State private var showSnoozeOptions = false
    @State private var appeared = false
    @State private var backgroundImage: NSImage? = nil
    @State private var extractedColors: (primary: Color, secondary: Color) = (.white, .white.opacity(0.7))

    var body: some View {
        ZStack {
            // 背景层
            if let image = backgroundImage {
                // 自定义背景图片
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .ignoresSafeArea()
                    .overlay(
                        // 半透明遮罩确保文字可读
                        Color.black.opacity(0.5)
                    )
            } else {
                // 默认渐变背景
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
                if backgroundImage == nil {
                    Image(systemName: "eye")
                        .font(.system(size: 50))
                        .foregroundColor(.white)
                        .symbolEffect(.pulse, options: .repeating)
                        .scaleEffect(appeared ? 1 : 0.5)
                        .opacity(appeared ? 1 : 0)
                } else {
                    // 有背景图片时不显示图标，留出空间
                    Spacer()
                        .frame(height: 20)
                }

                // Title (自定义标题)
                Text(preferencesService.breakReminderTitle)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(.white)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 10)

                // Subtitle (自定义副标题)
                Text(preferencesService.breakReminderSubtitle)
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.7))
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 10)

                // Countdown timer - 根据样式显示
                if preferencesService.timerStyle == "flipClock" {
                    FlipClockTimerView(
                        remainingSeconds: service.remainingBreakSeconds,
                        totalSeconds: preferencesService.breakDuration
                    )
                    .scaleEffect(appeared ? 1 : 0.8)
                    .opacity(appeared ? 1 : 0)
                } else {
                    // 默认圆形进度条样式
                    CircleTimerView(
                        remainingSeconds: service.remainingBreakSeconds,
                        progress: service.breakProgressPercentage,
                        primaryColor: extractedColors.primary,
                        secondaryColor: extractedColors.secondary
                    )
                    .scaleEffect(appeared ? 1 : 0.8)
                    .opacity(appeared ? 1 : 0)
                }

                Spacer()
                    .frame(height: 8)

                // Action buttons
                HStack(spacing: 16) {
                    // Skip button
                    Button(action: {
                        service.skipBreak()
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 12))
                            Text("跳过")
                        }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.15))
                        .cornerRadius(20)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .opacity(appeared ? 1 : 0)

                    // Snooze button
                    Button(action: {
                        showSnoozeOptions.toggle()
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 12))
                            Text("稍后提醒")
                        }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.blue.opacity(0.5))
                        .cornerRadius(20)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .popover(isPresented: $showSnoozeOptions) {
                        SnoozeOptionsView(service: service, isPresented: $showSnoozeOptions)
                    }
                    .opacity(appeared ? 1 : 0)
                }

                // Keyboard hint
                Text("按 Esc 键跳过")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.3))
                    .padding(.top, 8)
                    .opacity(appeared ? 1 : 0)
            }
            .padding(.vertical, 30)
            .padding(.horizontal, 20)
        }
        .onKeyPress(.escape) {
            service.skipBreak()
            return .handled
        }
        .onAppear {
            // 加载自定义图片
            loadCustomImage()

            // Trigger content animations
            withAnimation(.easeOut(duration: 0.4)) {
                appeared = true
            }
        }
    }

    private func loadCustomImage() {
        guard let imagePath = preferencesService.breakReminderImagePath else {
            backgroundImage = nil
            extractedColors = (.white, .white.opacity(0.7))
            return
        }
        backgroundImage = NSImage(contentsOfFile: imagePath)

        // 提取图片主色调用于进度条
        if let image = backgroundImage {
            extractedColors = extractDominantColors(from: image)
        }
    }

    /// 从图片中提取主色调（选择明亮的颜色用于进度条显示）
    private func extractDominantColors(from image: NSImage) -> (primary: Color, secondary: Color) {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return (.white, .white.opacity(0.7))
        }

        let width = 50
        let height = 50
        let bytesPerPixel = 4
        let bytesPerRow = bytesPerPixel * width
        var pixelData = [UInt8](repeating: 0, count: width * height * bytesPerPixel)

        guard let context = CGContext(
            data: &pixelData,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return (.white, .white.opacity(0.7))
        }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        // 收集颜色样本
        var colorSamples: [(r: CGFloat, g: CGFloat, b: CGFloat, brightness: CGFloat)] = []

        for y in stride(from: 0, to: height, by: 5) {
            for x in stride(from: 0, to: width, by: 5) {
                let offset = (y * width + x) * bytesPerPixel
                let r = CGFloat(pixelData[offset]) / 255.0
                let g = CGFloat(pixelData[offset + 1]) / 255.0
                let b = CGFloat(pixelData[offset + 2]) / 255.0

                // 计算亮度 (luminance)
                let brightness = 0.299 * r + 0.587 * g + 0.114 * b

                // 计算饱和度
                let maxC = max(r, g, b)
                let minC = min(r, g, b)
                let saturation = maxC > 0 ? (maxC - minC) / maxC : 0

                // 只选择较亮且有一定饱和度的颜色
                if brightness > 0.3 && saturation > 0.15 {
                    colorSamples.append((r, g, b, brightness))
                }
            }
        }

        // 如果没有找到合适的颜色，返回默认白色
        guard !colorSamples.isEmpty else {
            return (.white, .white.opacity(0.7))
        }

        // 按亮度排序，取较亮的颜色
        let sortedColors = colorSamples.sorted { $0.brightness > $1.brightness }

        // 主色：取最亮的颜色
        let primary = sortedColors.first!
        let primaryColor = Color(red: primary.r, green: primary.g, blue: primary.b)

        // 次色：取中等亮度的颜色（如果有的话）
        let middleIndex = sortedColors.count / 3
        let secondary = sortedColors[min(middleIndex, sortedColors.count - 1)]
        let secondaryColor = Color(red: secondary.r, green: secondary.g, blue: secondary.b)

        return (primaryColor, secondaryColor)
    }
}

// MARK: - Circle Timer View

struct CircleTimerView: View {
    let remainingSeconds: Int
    let progress: Double
    var primaryColor: Color = .white
    var secondaryColor: Color = .white.opacity(0.7)

    var body: some View {
        ZStack {
            // Background circle
            Circle()
                .stroke(primaryColor.opacity(0.2), lineWidth: 8)
                .frame(width: 140, height: 140)

            // Progress circle with gradient
            Circle()
                .trim(from: 0, to: CGFloat(progress))
                .stroke(
                    AngularGradient(
                        colors: [secondaryColor, primaryColor, primaryColor],
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360)
                    ),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .frame(width: 140, height: 140)
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: progress)

            // Time text
            Text(timeString)
                .font(.system(size: 36, weight: .medium, design: .monospaced))
                .foregroundColor(.white)
        }
    }

    private var timeString: String {
        let minutes = remainingSeconds / 60
        let seconds = remainingSeconds % 60
        if minutes > 0 {
            return String(format: "%d:%02d", minutes, seconds)
        } else {
            return "\(seconds)"
        }
    }
}

// MARK: - Flip Clock Timer View

struct FlipClockTimerView: View {
    let remainingSeconds: Int
    let totalSeconds: Int

    @State private var animatingMinutes = false
    @State private var animatingSeconds = false
    @State private var previousMinutes = -1
    @State private var previousSeconds = -1

    var body: some View {
        HStack(spacing: 12) {
            if totalSeconds >= 60 {
                // Minutes
                FlipDigitView(
                    value: minutes,
                    isAnimating: animatingMinutes
                )

                // Separator
                Text(":")
                    .font(.system(size: 48, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.8))
            }

            // Seconds (tens)
            FlipDigitView(
                value: secondsTens,
                isAnimating: animatingSeconds && (seconds % 10 == 9 || previousSeconds % 10 == 9)
            )

            // Seconds (ones)
            FlipDigitView(
                value: secondsOnes,
                isAnimating: animatingSeconds
            )
        }
        .onChange(of: remainingSeconds) { oldValue, newValue in
            let oldMins = oldValue / 60
            let newMins = newValue / 60
            let oldSecs = oldValue % 60
            let newSecs = newValue % 60

            if oldMins != newMins {
                previousMinutes = oldMins
                withAnimation(.easeInOut(duration: 0.3)) {
                    animatingMinutes = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    animatingMinutes = false
                }
            }

            if oldSecs != newSecs {
                previousSeconds = oldSecs
                withAnimation(.easeInOut(duration: 0.3)) {
                    animatingSeconds = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    animatingSeconds = false
                }
            }
        }
    }

    private var minutes: Int {
        remainingSeconds / 60
    }

    private var seconds: Int {
        remainingSeconds % 60
    }

    private var secondsTens: Int {
        seconds / 10
    }

    private var secondsOnes: Int {
        seconds % 10
    }
}

// MARK: - Flip Digit View

struct FlipDigitView: View {
    let value: Int
    let isAnimating: Bool

    private let digitWidth: CGFloat = 56
    private let digitHeight: CGFloat = 80
    private let halfHeight: CGFloat = 39
    private let fontSize: CGFloat = 52

    var body: some View {
        ZStack {
            // Card background shadow
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.black.opacity(0.3))
                .frame(width: digitWidth, height: digitHeight)
                .offset(y: 2)
                .blur(radius: 4)

            VStack(spacing: 2) {
                // Top half card
                topHalfCard

                // Bottom half card
                bottomHalfCard
            }
        }
        .frame(width: digitWidth, height: digitHeight)
    }

    private var topHalfCard: some View {
        ZStack {
            // Background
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

            // Digit - show only top half
            Text("\(value)")
                .font(.system(size: fontSize, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
                .frame(width: digitWidth, height: digitHeight)
                .offset(y: halfHeight / 2 + 1)
        }
        .frame(width: digitWidth, height: halfHeight)
        .clipped()
    }

    private var bottomHalfCard: some View {
        ZStack {
            // Background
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

            // Digit - show only bottom half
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

// MARK: - Snooze Options View

struct SnoozeOptionsView: View {
    @ObservedObject var service: BreakReminderService
    @Binding var isPresented: Bool

    let snoozeOptions = [1, 3, 5, 10, 15]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("稍后提醒")
                .font(.headline)
                .padding(.bottom, 2)

            ForEach(snoozeOptions, id: \.self) { minutes in
                Button(action: {
                    service.snoozeBreak(minutes: minutes)
                    isPresented = false
                }) {
                    HStack {
                        Image(systemName: "clock")
                            .font(.system(size: 12))
                        Text("\(minutes) 分钟后")
                        Spacer()
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 10)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(6)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(12)
        .frame(width: 160)
    }
}

// MARK: - Preview

#Preview {
    BreakReminderView(service: BreakReminderService.shared)
        .frame(width: 400, height: 480)
}
