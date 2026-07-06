//
//  BreakReminderService.swift
//  VisionGuard
//
//  护眼卫士 - 休息提醒服务
//  实现 20-20-20 规则：每工作 n 分钟，提醒休息 m 秒
//

import Foundation
import Combine
import AppKit

class BreakReminderService: NSObject, ObservableObject {
    static let shared = BreakReminderService()

    // MARK: - Published Properties
    @Published var isEnabled: Bool = false
    @Published var isBreakTime: Bool = false
    @Published var remainingWorkSeconds: Int = 0
    @Published var remainingBreakSeconds: Int = 0
    @Published var isPaused: Bool = false

    // MARK: - Blink Statistics (上一个工作周期的眨眼统计)
    @Published var lastBlinkCount: Int = 0
    @Published var lastBlinksPerMinute: Double = 0
    @Published var lastValidTrackingMinutes: Double = 0

    /// 稍后提醒的键盘输入缓冲：nil = 未在输入；"" 或数字串 = 按过 L 正在输入分钟数。
    /// 由休息弹窗回显
    @Published var snoozeInput: String? = nil

    // MARK: - Private Properties
    private var workTimer: Timer?
    private var breakTimer: Timer?
    private var preferencesService = PreferencesService.shared
    private var cancellables = Set<AnyCancellable>()

    // Break window
    private var breakWindow: NSWindow?

    // 休息弹窗期间的本地键盘监听（Q 跳过 / L+数字+⏎ 稍后提醒）
    private var keyMonitor: Any?

    // Snooze tracking
    private var snoozeTimer: Timer?
    private var isSnoozing: Bool = false

    // EyeTrackingService reference (set by StatusBarController)
    weak var eyeTrackingService: EyeTrackingService?

    // MARK: - Computed Properties
    var workIntervalMinutes: Int {
        preferencesService.workInterval
    }

    var breakDurationSeconds: Int {
        preferencesService.breakDuration
    }

    var workProgressPercentage: Double {
        let totalSeconds = workIntervalMinutes * 60
        guard totalSeconds > 0 else { return 0 }
        return Double(totalSeconds - remainingWorkSeconds) / Double(totalSeconds)
    }

    var breakProgressPercentage: Double {
        guard breakDurationSeconds > 0 else { return 0 }
        return Double(breakDurationSeconds - remainingBreakSeconds) / Double(breakDurationSeconds)
    }

    // MARK: - Initialization
    private override init() {
        super.init()
        setupPreferenceObservers()
    }

    deinit {
        stopAll()
        cancellables.removeAll()
    }

    // MARK: - Setup
    private func setupPreferenceObservers() {
        // Listen for break reminder enabled changes
        preferencesService.$breakReminderEnabled
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                if enabled {
                    self?.startWorkTimer()
                } else {
                    self?.stopAll()
                }
                self?.isEnabled = enabled
            }
            .store(in: &cancellables)

        // Listen for work interval changes
        preferencesService.$workInterval
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self, self.isEnabled, !self.isBreakTime else { return }
                // Restart work timer with new interval
                self.startWorkTimer()
            }
            .store(in: &cancellables)

        // Listen for break duration changes
        preferencesService.$breakDuration
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                // Will apply to next break
            }
            .store(in: &cancellables)
    }

    // MARK: - Public Methods

    /// Start the break reminder service
    func start() {
        guard !isEnabled else { return }
        preferencesService.breakReminderEnabled = true
    }

    /// Stop the break reminder service
    func stop() {
        preferencesService.breakReminderEnabled = false
    }

    /// Skip the current break
    func skipBreak() {
        print("Skipping current break")
        endBreak()
        startWorkTimer()
    }

    /// Snooze the break for specified minutes
    func snoozeBreak(minutes: Int) {
        print("Snoozing break for \(minutes) minutes")
        endBreak()
        isSnoozing = true

        // Start a snooze timer
        snoozeTimer?.invalidate()
        snoozeTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(minutes * 60), repeats: false) { [weak self] _ in
            self?.isSnoozing = false
            self?.triggerBreak()
        }

        // Also update remaining work seconds to show snooze countdown
        remainingWorkSeconds = minutes * 60
        startSnoozeCountdown()
    }

    #if DEBUG
    /// 测试辅助：`defaults write io.github.VisionGuard debugTriggerBreak -bool true`
    /// 后启动，数秒后直接弹出休息窗口，便于调试弹窗 UI 与键盘交互
    /// （标志为一次性，AppDelegate 读取后即清除）
    func debugTriggerBreakSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.triggerBreak()
        }
    }
    #endif

    /// Pause the work timer (e.g., when user is away)
    func pause() {
        guard isEnabled, !isPaused else { return }
        isPaused = true
        workTimer?.invalidate()
        workTimer = nil
        print("Break reminder paused")
    }

    /// Resume the work timer
    func resume() {
        guard isEnabled, isPaused else { return }
        isPaused = false
        startWorkTimerWithRemainingTime()
        print("Break reminder resumed")
    }

    // MARK: - Private Methods

    private func startWorkTimer() {
        // Cancel any existing timers
        workTimer?.invalidate()
        snoozeTimer?.invalidate()
        isSnoozing = false
        isPaused = false

        // 重置眨眼统计数据，开始新的工作周期
        eyeTrackingService?.resetBlinkStatistics()

        // Set remaining time
        remainingWorkSeconds = workIntervalMinutes * 60

        // Start countdown timer
        workTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.workTimerTick()
        }
        workTimer?.tolerance = 0.2

        print("Work timer started: \(workIntervalMinutes) minutes")
    }

    private func startWorkTimerWithRemainingTime() {
        guard remainingWorkSeconds > 0 else {
            startWorkTimer()
            return
        }

        workTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.workTimerTick()
        }
        workTimer?.tolerance = 0.2

        print("Work timer resumed with \(remainingWorkSeconds) seconds remaining")
    }

    private func startSnoozeCountdown() {
        workTimer?.invalidate()
        workTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if self.remainingWorkSeconds > 0 {
                self.remainingWorkSeconds -= 1
            }
        }
        workTimer?.tolerance = 0.2
    }

    private func workTimerTick() {
        guard remainingWorkSeconds > 0 else {
            triggerBreak()
            return
        }
        remainingWorkSeconds -= 1
    }

    private func triggerBreak() {
        workTimer?.invalidate()
        workTimer = nil

        isBreakTime = true
        remainingBreakSeconds = breakDurationSeconds

        // 获取并保存眨眼统计数据
        if let trackingService = eyeTrackingService {
            let stats = trackingService.getBlinkStatistics()
            lastBlinkCount = stats.blinkCount
            lastBlinksPerMinute = stats.blinksPerMinute
            lastValidTrackingMinutes = stats.validMinutes
            print("Blink statistics for this work period: \(stats.blinkCount) blinks, \(String(format: "%.1f", stats.blinksPerMinute)) blinks/min")
        }

        print("Break time! Duration: \(breakDurationSeconds) seconds")

        // Show break reminder window
        showBreakWindow()

        // Start break timer
        breakTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.breakTimerTick()
        }
        breakTimer?.tolerance = 0.2
    }

    private func breakTimerTick() {
        guard remainingBreakSeconds > 0 else {
            endBreak()
            startWorkTimer()
            return
        }
        remainingBreakSeconds -= 1
    }

    private func endBreak() {
        breakTimer?.invalidate()
        breakTimer = nil
        isBreakTime = false
        remainingBreakSeconds = 0

        // Hide break window
        hideBreakWindow()

        print("Break ended")
    }

    private func stopAll() {
        workTimer?.invalidate()
        workTimer = nil
        breakTimer?.invalidate()
        breakTimer = nil
        snoozeTimer?.invalidate()
        snoozeTimer = nil

        isBreakTime = false
        isPaused = false
        isSnoozing = false
        remainingWorkSeconds = 0
        remainingBreakSeconds = 0

        cleanupBreakWindow()

        print("Break reminder service stopped")
    }

    // MARK: - Break Window Management

    private func showBreakWindow() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            // Close existing window if any
            self.cleanupBreakWindow()

            // Get the main screen
            guard let screen = NSScreen.main else { return }

            // 极简弹窗：固定紧凑尺寸，水平居中，位于屏幕上部约 1/4 处
            let windowWidth: CGFloat = 340
            let windowHeight: CGFloat = 240

            let visibleFrame = screen.visibleFrame
            let windowX = visibleFrame.origin.x + (visibleFrame.width - windowWidth) / 2
            let windowY = visibleFrame.origin.y + visibleFrame.height * 0.72 - windowHeight / 2

            let windowRect = NSRect(x: windowX, y: windowY, width: windowWidth, height: windowHeight)

            // 无边框面板，视图自带圆角深色背景（复古计时器）
            let window = KeyableBreakPanel(
                contentRect: windowRect,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )

            window.level = .floating  // Stay on top but not intrusive
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.isReleasedWhenClosed = false
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = true
            window.isMovableByWindowBackground = true
            window.delegate = self

            // Set initial alpha to 0 for fade-in animation
            window.alphaValue = 0

            // Create the break reminder view
            let breakView = BreakReminderView(service: self)
            window.contentView = NSHostingView(rootView: breakView)

            // Show the window (需要成为 key window 才能接收键盘输入)
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)

            self.breakWindow = window
            self.installKeyMonitor()

            // Animate fade-in
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.3
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                window.animator().alphaValue = 1
            }

            print("Break window shown")
        }
    }

    // MARK: - Keyboard Handling (Q 跳过 / L+数字+⏎ 稍后提醒)

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }
            return self.handleBreakKeyEvent(event) ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        snoozeInput = nil
    }

    /// 返回 true 表示按键已处理（吞掉事件）
    private func handleBreakKeyEvent(_ event: NSEvent) -> Bool {
        guard isBreakTime, breakWindow != nil else { return false }

        // Return / keypad Enter
        if event.keyCode == 36 || event.keyCode == 76 {
            guard let input = snoozeInput, let minutes = Int(input), minutes > 0 else {
                return snoozeInput != nil  // 输入为空时按 ⏎ 不做事但吞掉
            }
            let clamped = min(minutes, 480)  // 最多 8 小时
            print("Snooze via keyboard: \(clamped) min")
            snoozeInput = nil
            snoozeBreak(minutes: clamped)
            return true
        }

        // Esc：取消稍后输入；未在输入时也当作跳过（保留旧习惯）
        if event.keyCode == 53 {
            if snoozeInput != nil {
                snoozeInput = nil
            } else {
                skipBreak()
            }
            return true
        }

        guard let chars = event.charactersIgnoringModifiers?.lowercased(), !chars.isEmpty else {
            return false
        }

        // 数字：追加到稍后提醒输入
        if snoozeInput != nil, chars.count == 1, chars.first!.isNumber {
            if snoozeInput!.count < 3 {
                snoozeInput! += chars
            }
            return true
        }

        switch chars {
        case "q":
            skipBreak()
            return true
        case "l":
            snoozeInput = ""
            return true
        default:
            return false
        }
    }

    private func hideBreakWindow() {
        DispatchQueue.main.async { [weak self] in
            self?.animateAndCleanupBreakWindow()
        }
    }

    private func animateAndCleanupBreakWindow() {
        guard let window = breakWindow else { return }

        // Animate fade-out
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            window.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.cleanupBreakWindow()
            print("Break window hidden")
        })
    }

    private func cleanupBreakWindow() {
        removeKeyMonitor()

        guard let window = breakWindow else { return }

        // Remove delegate
        window.delegate = nil

        // Remove content view to release SwiftUI view hierarchy
        window.contentView = nil

        // Order out first (hide without closing)
        window.orderOut(nil)

        // Then close
        window.close()

        // Clear reference
        breakWindow = nil
    }

    // MARK: - Helper Methods

    /// Format seconds to MM:SS string
    static func formatTime(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let secs = seconds % 60
        return String(format: "%02d:%02d", minutes, secs)
    }
}

// MARK: - NSHostingView import
import SwiftUI

// MARK: - Keyable Break Panel

/// 无边框窗口默认不能成为 key window，休息弹窗需要接收键盘输入
/// （Q 跳过 / L+数字+⏎ 稍后提醒），因此显式允许
final class KeyableBreakPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

// MARK: - NSWindowDelegate
extension BreakReminderService: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        // User clicked the close button - treat as skip
        guard let closingWindow = notification.object as? NSWindow,
              closingWindow === breakWindow else { return }

        // Skip the current break when user closes the window
        breakTimer?.invalidate()
        breakTimer = nil
        isBreakTime = false
        remainingBreakSeconds = 0
        breakWindow = nil

        // Start next work cycle
        startWorkTimer()

        print("Break skipped via window close button")
    }
}
