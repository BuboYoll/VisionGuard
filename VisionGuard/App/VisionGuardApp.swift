//
//  VisionGuardApp.swift
//  VisionGuard
//
//  护眼卫士 - macOS护眼应用
//

import SwiftUI

@main
struct VisionGuardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    init() {
        // Pre-initialize services to ensure they're ready before UI appears
        _ = PreferencesService.shared
        _ = PermissionsService.shared
    }

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
