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

    @Published var isFaded: Bool = false
    private var fadeWindows: [NSWindow] = []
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

        // Listen for color changes
        preferencesService.$fadeColor
            .dropFirst()
            .sink { [weak self] newColor in
                if self?.isFaded == true {
                    self?.updateFadeColor(newColor)
                }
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
                applyFade(immediately: true)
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

        let window = NSWindow(
            contentRect: mainScreen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: mainScreen
        )

        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.maximumWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = true

        let fadeView = FadeView(opacity: .constant(0.0), color: preferencesService.fadeColor)
        window.contentView = NSHostingView(rootView: fadeView)

        fadeWindows.append(window)
    }

    func applyFade(immediately: Bool = false) {
        isFaded = true

        let fadeColor = preferencesService.fadeColor
        let fadeDuration = immediately ? 0.1 : preferencesService.fadeSpeed

        ensureFadeWindowsAreProperlyPositioned()

        fadeWindows.forEach { window in
            if !window.isVisible {
                window.orderFront(nil)
            }

            window.level = NSWindow.Level(Int(CGWindowLevelForKey(.maximumWindow)))

            if let hostingView = window.contentView as? NSHostingView<FadeView> {
                let newView = FadeView(
                    opacity: .constant(1.0),
                    color: fadeColor,
                    animationDuration: fadeDuration
                )
                hostingView.rootView = newView
            }
        }

        startFadeTimeoutTimer()

        print("Applying fade with color \(fadeColor) and duration \(fadeDuration)")
    }

    func removeFade() {
        isFaded = false

        cancelFadeTimeoutTimer()

        fadeWindows.forEach { window in
            if let hostingView = window.contentView as? NSHostingView<FadeView> {
                let newView = FadeView(
                    opacity: .constant(0.0),
                    color: preferencesService.fadeColor,
                    animationDuration: Constants.fadeOutDuration,
                    onAnimationComplete: { [weak self, weak window] in
                        guard let self = self, !self.isFaded, let window = window else { return }

                        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.normalWindow)) - 1)

                        if window.isVisible {
                            window.orderOut(nil)
                            print("Fade window hidden after animation completed")
                        }
                    }
                )
                hostingView.rootView = newView
            } else {
                print("Warning: Could not access FadeView - forcing window to hide")
                window.alphaValue = 0
                window.orderOut(nil)
            }
        }

        print("Removing fade with duration \(Constants.fadeOutDuration)")
    }

    func updateFadeColor(_ color: NSColor, animated: Bool = true) {
        fadeWindows.forEach { window in
            if let hostingView = window.contentView as? NSHostingView<FadeView> {
                let currentOpacity = hostingView.rootView.opacity

                let animationDuration: Double
                if animated {
                    animationDuration = isFaded ? 0.2 : 0.0
                } else {
                    animationDuration = 0.0
                }

                let newView = FadeView(
                    opacity: .constant(currentOpacity),
                    color: color,
                    animationDuration: animationDuration
                )
                hostingView.rootView = newView
            }
        }

        print("Updated fade color to \(color), animated: \(animated)")
    }

    @objc private func handleSystemWake() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.ensureFadeWindowsAreProperlyPositioned()

            if self?.isFaded == true {
                self?.applyFade(immediately: true)
            }
        }
    }

    @objc private func handleWorkspaceChange() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self else { return }

            if self.isFaded {
                self.fadeWindows.forEach { window in
                    window.level = NSWindow.Level(Int(CGWindowLevelForKey(.maximumWindow)))
                    if !window.isVisible {
                        window.orderFront(nil)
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
                window.level = NSWindow.Level(Int(CGWindowLevelForKey(.maximumWindow)))
                if !window.isVisible {
                    window.orderFront(nil)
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

// MARK: - FadeView

struct FadeView: View {
    @Binding var opacity: Double
    var color: NSColor
    var animationDuration: Double = 1.0
    var onAnimationComplete: (() -> Void)? = nil

    var body: some View {
        Color(color)
            .opacity(opacity)
            .edgesIgnoringSafeArea(.all)
            .animation(.easeInOut(duration: animationDuration), value: opacity)
            .onChange(of: opacity) { oldValue, newValue in
                if let completion = onAnimationComplete {
                    DispatchQueue.main.asyncAfter(deadline: .now() + animationDuration + 0.05) {
                        completion()
                    }
                }
            }
    }
}
