//
//  FadeService.swift
//  VisionGuard
//
//  护眼卫士 - macOS护眼应用
//  屏幕渐变服务 - 用于眨眼提醒
//

import Foundation
import SwiftUI
import Combine

class FadeService: ObservableObject {
    static let shared = FadeService()

    /// 渐变用途：眨眼提醒 / 颈前伸姿势提醒（颜色不同以便用户区分）
    enum Mode {
        case blink
        case posture
    }

    @Published var isFaded: Bool = false
    private(set) var currentMode: Mode = .blink
    private var fadeWindows: [NSWindow] = []
    private let fadeViewModel = FadeViewModel()
    private var preferencesService = PreferencesService.shared
    private var cancellables = Set<AnyCancellable>()
    private var screenChangeDebounceTimer: Timer?
    private let screenChangeDebounceInterval: TimeInterval = 0.5

    // Timeout timer for extended fade states
    private var fadeTimeoutTimer: Timer?
    private let fadeTimeoutInterval: TimeInterval = Constants.fadeTimeoutDuration

    private init() {
        setupFadeWindows()

        // Listen for screen configuration changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        // Listen for system wake
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSystemWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )

        // Listen for workspace changes (including fullscreen transitions)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWorkspaceChange),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )

        // Listen for active application changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAppChange),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )

        // 当颜色、覆盖范围或透明度变化时，实时更新已显示的渐变
        Publishers.CombineLatest3(
            preferencesService.$fadeColor,
            preferencesService.$fadeCoverage,
            preferencesService.$fadeOpacity
        )
        .dropFirst()
        .sink { [weak self] _, _, _ in
            guard let self, self.isFaded else { return }
            self.updateFadeAppearance()
        }
        .store(in: &cancellables)

        // 姿势提醒颜色变化时同样实时更新（仅当当前显示的是姿势渐变）
        preferencesService.$postureFadeColor
            .dropFirst()
            .sink { [weak self] _ in
                guard let self, self.isFaded, self.currentMode == .posture else { return }
                self.updateFadeAppearance()
            }
            .store(in: &cancellables)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        cancellables.removeAll()
        screenChangeDebounceTimer?.invalidate()
        fadeTimeoutTimer?.invalidate()
    }

    @objc private func screensChanged() {
        screenChangeDebounceTimer?.invalidate()

        screenChangeDebounceTimer = Timer.scheduledTimer(withTimeInterval: screenChangeDebounceInterval, repeats: false) { [weak self] _ in
            self?.handleScreenChangeDebounced()
        }
    }

    private func handleScreenChangeDebounced() {
        guard let mainScreen = NSScreen.screens.first else { return }

        let needsRecreation = fadeWindows.isEmpty ||
                             (fadeWindows.count == 1 && fadeWindows[0].screen != mainScreen)

        if needsRecreation {
            let wasVisible = isFaded

            fadeWindows.forEach { $0.close() }
            fadeWindows.removeAll()
            createFadeWindowForMainScreen()

            if wasVisible {
                applyFade(mode: currentMode, immediately: true)
            }
        } else if isFaded {
            if let window = fadeWindows.first, window.frame != mainScreen.frame {
                window.setFrame(mainScreen.frame, display: true, animate: false)
            }
        }
    }

    private func setupFadeWindows() {
        createFadeWindowForMainScreen()
    }

    private func createFadeWindowForMainScreen() {
        guard let mainScreen = NSScreen.screens.first else { return }

        // Use NSPanel + .nonactivatingPanel so the overlay can render above
        // fullscreen apps without stealing focus.
        let panel = NSPanel(
            contentRect: mainScreen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false,
            screen: mainScreen
        )

        // .screenSaver is the highest commonly-safe level that also draws above
        // fullscreen apps; combined with .canJoinAllSpaces + .fullScreenAuxiliary
        // this makes the fade visible on every Space, including fullscreen ones.
        panel.level = .screenSaver
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .fullScreenAuxiliary,
            .ignoresCycle
        ]
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false

        let fadeView = FadeView(viewModel: fadeViewModel)
        panel.contentView = NSHostingView(rootView: fadeView)

        fadeWindows.append(panel)
    }

    func applyFade(mode: Mode = .blink, immediately: Bool = false) {
        currentMode = mode
        isFaded = true

        let fadeDuration = immediately ? 0.1 : preferencesService.fadeSpeed

        ensureFadeWindowsAreProperlyPositioned()

        // 同步 viewModel 外观参数（颜色按模式区分）
        fadeViewModel.color = fadeColor(for: mode)
        fadeViewModel.coverage = preferencesService.fadeCoverage
        fadeViewModel.maxOpacity = preferencesService.fadeOpacity

        fadeWindows.forEach { window in
            if !window.isVisible {
                window.orderFrontRegardless()
            }
            window.level = .screenSaver
        }

        // windowOpacity 立即设为 1（覆盖层可见）
        fadeViewModel.windowOpacity = 1.0
        // 重置 progress，然后用 SwiftUI 动画驱动到 1.0
        fadeViewModel.progress = 0
        withAnimation(.easeInOut(duration: fadeDuration)) {
            fadeViewModel.progress = 1.0
        }

        startFadeTimeoutTimer()

        print("Applying fade with duration \(fadeDuration)")
    }

    /// 移除渐变。传入 mode 时仅当当前渐变属于该模式才移除，
    /// 避免姿势脉冲的熄灭动作误杀刚显示的眨眼渐变（反之亦然）。
    func removeFade(mode: Mode? = nil) {
        if let mode = mode, mode != currentMode {
            return
        }
        isFaded = false
        cancelFadeTimeoutTimer()

        // 快速淡出：直接设置 windowOpacity = 0，SwiftUI .animation 处理淡出
        fadeViewModel.windowOpacity = 0

        // 淡出完成后隐藏窗口并重置 progress
        let fadeOutDelay = Constants.fadeOutDuration + 0.05
        DispatchQueue.main.asyncAfter(deadline: .now() + fadeOutDelay) { [weak self] in
            guard let self, !self.isFaded else { return }
            self.fadeViewModel.progress = 0
            self.fadeWindows.forEach { window in
                window.level = NSWindow.Level(Int(CGWindowLevelForKey(.normalWindow)) - 1)
                if window.isVisible {
                    window.orderOut(nil)
                }
            }
            print("Fade window hidden after fade-out")
        }

        print("Removing fade with duration \(Constants.fadeOutDuration)")
    }

    /// 实时更新渐变外观（颜色、覆盖范围、透明度）
    private func updateFadeAppearance() {
        fadeViewModel.color = fadeColor(for: currentMode)
        fadeViewModel.coverage = preferencesService.fadeCoverage
        fadeViewModel.maxOpacity = preferencesService.fadeOpacity
    }

    private func fadeColor(for mode: Mode) -> NSColor {
        switch mode {
        case .blink:
            return preferencesService.fadeColor
        case .posture:
            return preferencesService.postureFadeColor
        }
    }

    @objc private func handleSystemWake() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.ensureFadeWindowsAreProperlyPositioned()

            if let self = self, self.isFaded {
                self.applyFade(mode: self.currentMode, immediately: true)
            }
        }
    }

    @objc private func handleWorkspaceChange() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self else { return }

            if self.isFaded {
                self.fadeWindows.forEach { window in
                    window.level = .screenSaver
                    if !window.isVisible {
                        window.orderFrontRegardless()
                    }
                }
            }
        }
    }

    @objc private func handleAppChange() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            if self?.isFaded == true {
                self?.ensureFadeWindowsAreProperlyPositioned()
            }
        }
    }

    private func ensureFadeWindowsAreProperlyPositioned() {
        guard let mainScreen = NSScreen.screens.first else { return }

        if let window = fadeWindows.first {
            if window.frame != mainScreen.frame {
                window.setFrame(mainScreen.frame, display: true, animate: false)
            }

            if window.screen != mainScreen {
                if !isFaded {
                    window.close()
                    fadeWindows.removeFirst()
                    createFadeWindowForMainScreen()
                }
            }

            if isFaded {
                window.level = .screenSaver
                if !window.isVisible {
                    window.orderFrontRegardless()
                }
            }
        }
    }

    // MARK: - Fade Timeout Handling

    private func startFadeTimeoutTimer() {
        cancelFadeTimeoutTimer()

        fadeTimeoutTimer = Timer.scheduledTimer(withTimeInterval: fadeTimeoutInterval, repeats: false) { [weak self] _ in
            self?.handleFadeTimeout()
        }

        print("Started fade timeout timer (\(fadeTimeoutInterval)s)")
    }

    private func cancelFadeTimeoutTimer() {
        if let timer = fadeTimeoutTimer, timer.isValid {
            timer.invalidate()
            fadeTimeoutTimer = nil
            print("Cancelled fade timeout timer")
        }
    }

    private func handleFadeTimeout() {
        print("Fade timeout reached after \(fadeTimeoutInterval)s - disabling eye tracking")

        removeFade()

//        DispatchQueue.main.async {
//            self.preferencesService.blinkReminderEnabled = false
//        }
    }
}

// MARK: - FadeViewModel
// 使用 ObservableObject 作为共享状态，FadeService 直接修改属性，
// SwiftUI 检测到 @Published 变化后自动触发动画。

class FadeViewModel: ObservableObject {
    @Published var progress: Double = 0
    @Published var windowOpacity: Double = 0
    @Published var color: NSColor = Constants.defaultFadeColor
    @Published var coverage: Double = Constants.defaultFadeCoverage
    @Published var maxOpacity: Double = Constants.defaultFadeOpacity
}

// MARK: - FadeView
// 用一张全屏纯色层 + alpha 蒙版 (4 条 LinearGradient 用 .lighten 合成) 做 vignette。
// 与之前 ZStack 4 条彩色渐变的关键区别：
//   1. 合成发生在 alpha 通道上，corner 处相邻两条渐变取 max(α₁, α₂)，
//      而不是 sourceOver 时的 (α₁ + α₂·(1-α₁))，因此消除了 corner 的"X"形带状伪影。
//   2. 整体由 GPU 一次性渲染（compositingGroup + luminanceToAlpha），无 banding。
//   3. 仍是矩形 vignette，长宽比匹配屏幕，视觉上和原来一致。
//
// 参考 BlinkMore 的 FadeService.swift —— BlinkMore 用单层纯色 + 整体 opacity 动画，
// 没有形状层的合成问题；这里我们保留边缘 vignette 的"提示感"，但合成方式贴近其简洁性。

struct FadeView: View {
    @ObservedObject var viewModel: FadeViewModel

    var body: some View {
        FadeGradientView(
            progress: viewModel.progress,
            color: viewModel.color,
            coverage: viewModel.coverage,
            maxOpacity: viewModel.maxOpacity
        )
        .edgesIgnoringSafeArea(.all)
        .allowsHitTesting(false)
        .opacity(viewModel.windowOpacity)
        .animation(.easeOut(duration: Constants.fadeOutDuration), value: viewModel.windowOpacity)
    }
}

// 单独的 View，方便 SwiftUI 通过 animatableData 平滑插值 progress。
struct FadeGradientView: View, Animatable {
    var progress: Double
    var color: NSColor
    var coverage: Double
    var maxOpacity: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let tint = Color(color).opacity(maxOpacity * progress)

        return GeometryReader { geo in
            // 边缘渐变带的厚度，随 progress 由内向外推进
            let bandH = geo.size.height * coverage * progress
            let bandW = geo.size.width * coverage * progress

            // 纯色全屏层，可见性由灰度蒙版的 luminance 决定
            tint
                .mask(
                    // 每层都是不透明的 white→black 灰度图（alpha 都是 1，
                    // 信息编码在 RGB 上）。blendMode(.lighten) 取每个通道的 max，
                    // 因此 corner 处两条渐变取 max(白度) 而不是 sourceOver 的
                    // (α₁ + α₂·(1-α₁)) —— 彻底消除"X"形 corner 过亮带。
                    // 最后用 .luminanceToAlpha() 把灰度转为 alpha。
                    ZStack {
                        Color.black

                        // 上边
                        VStack(spacing: 0) {
                            LinearGradient(
                                colors: [.white, .black],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: bandH)
                            Color.black
                        }
                        .blendMode(.lighten)

                        // 下边
                        VStack(spacing: 0) {
                            Color.black
                            LinearGradient(
                                colors: [.black, .white],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: bandH)
                        }
                        .blendMode(.lighten)

                        // 左边
                        HStack(spacing: 0) {
                            LinearGradient(
                                colors: [.white, .black],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: bandW)
                            Color.black
                        }
                        .blendMode(.lighten)

                        // 右边
                        HStack(spacing: 0) {
                            Color.black
                            LinearGradient(
                                colors: [.black, .white],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: bandW)
                        }
                        .blendMode(.lighten)
                    }
                    .compositingGroup()
                    .luminanceToAlpha()
                )
        }
    }
}
