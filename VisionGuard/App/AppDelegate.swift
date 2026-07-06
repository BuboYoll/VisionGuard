//
//  AppDelegate.swift
//  VisionGuard
//
//  护眼卫士 - macOS护眼应用
//

import Foundation
import AppKit
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusBarController: StatusBarController!
    private var preferencesService = PreferencesService.shared
    private var permissionsService = PermissionsService.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Make sure permissions service is initialized first
        _ = PermissionsService.shared

        #if DEBUG
        // 一次性调试标志：`defaults write io.github.VisionGuard debugTriggerBreak -bool true`
        // 后启动即弹出休息窗口（比环境变量可靠，GUI app 从 open/Finder 启动也生效）
        if UserDefaults.standard.bool(forKey: "debugTriggerBreak") {
            UserDefaults.standard.removeObject(forKey: "debugTriggerBreak")
            BreakReminderService.shared.debugTriggerBreakSoon()
        }
        #endif

        // Initialize status bar controller
        statusBarController = StatusBarController()

        // Show onboarding for first-time users
        if !preferencesService.hasShownOnboarding {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.showOnboarding()
            }
        } else {
            // If onboarding already completed, verify camera permission status
            verifyPermissions {
                // Only initialize eye tracking after permissions have been verified
                self.statusBarController.initializeEyeTrackingIfEnabled()
            }
        }
    }

    private func verifyPermissions(completion: @escaping () -> Void = {}) {
        // Check if any camera-based feature is enabled but camera permission is not granted
        if preferencesService.blinkReminderEnabled || preferencesService.postureReminderEnabled {
            permissionsService.checkCameraAccess { [weak self] granted in
                if !granted {
                    // Update preferences to disable camera-based features if permissions not granted
                    DispatchQueue.main.async {
                        self?.preferencesService.blinkReminderEnabled = false
                        self?.preferencesService.postureReminderEnabled = false
                    }
                }

                // Call completion handler regardless of permission state
                DispatchQueue.main.async {
                    completion()
                }
            }
        } else {
            // If eye tracking is not enabled, still call completion
            DispatchQueue.main.async {
                completion()
            }
        }
    }

    private func showOnboarding() {
        OnboardingWindowController.show { [weak self] in
            // Onboarding completed or dismissed
            self?.verifyPermissions {
                // Initialize eye tracking after permissions verified
                self?.statusBarController.initializeEyeTrackingIfEnabled()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        print("Application will terminate - starting cleanup")

        // Give status bar controller a chance to clean up resources
        statusBarController.prepareForAppTermination()

        // Wait briefly to allow cleanup to complete
        Thread.sleep(forTimeInterval: 0.2)

        print("Application termination cleanup completed")
    }
}
