//
//  SettingsView.swift
//  VisionGuard
//
//  护眼卫士 - 设置窗口
//
//  使用方法:
//  1. 调用 SettingsWindowController.show() 打开设置窗口
//  2. 左侧导航选择功能模块，右侧显示详细设置
//

import SwiftUI
import AppKit

// MARK: - Settings Tab Enum

enum SettingsTab: String, CaseIterable, Identifiable {
    case blinkReminder = "眨眼提醒"
    case breakReminder = "休息提醒"
    case colorTemperature = "护眼色温"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .blinkReminder: return "eye"
        case .breakReminder: return "cup.and.saucer"
        case .colorTemperature: return "thermometer.sun"
        }
    }
}

// MARK: - Settings View

struct SettingsView: View {
    @ObservedObject var preferencesService = PreferencesService.shared
    @ObservedObject var colorTemperatureService = ColorTemperatureService.shared
    @State private var selectedTab: SettingsTab = .blinkReminder

    var body: some View {
        NavigationSplitView {
            // 左侧导航栏
            List(SettingsTab.allCases, selection: $selectedTab) { tab in
                NavigationLink(value: tab) {
                    Label(tab.rawValue, systemImage: tab.icon)
                }
            }
            .listStyle(.sidebar)
            .frame(minWidth: 180)
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 250)
        } detail: {
            // 右侧内容区
            Group {
                switch selectedTab {
                case .blinkReminder:
                    BlinkReminderSettingsView(preferencesService: preferencesService)
                case .breakReminder:
                    BreakReminderSettingsView(preferencesService: preferencesService)
                case .colorTemperature:
                    ColorTemperatureSettingsView(
                        preferencesService: preferencesService,
                        colorTemperatureService: colorTemperatureService
                    )
                }
            }
            .navigationTitle(selectedTab.rawValue)
            .navigationSubtitle("VisionGuard")
        }
        .frame(minWidth: 650, minHeight: 450)
    }
}

// MARK: - Settings Window Controller

// MARK: - Settings Window Controller

class SettingsWindowController {
    private static var settingsWindow: NSWindow?

    static func show() {
        if let window = settingsWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        // 1. 修改 styleMask，添加 .fullSizeContentView
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: 500),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        window.title = "VisionGuard 设置"
        window.center()
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 650, height: 450)

        // 2. 关键设置：让标题栏透明，通过 toolbarStyle 统一风格
        window.titlebarAppearsTransparent = false
        
        // 这一步是为了让侧边栏背景能正确延伸到红绿灯按钮后面
        // 并且让 SwiftUI 正确计算顶部安全距离
        window.toolbarStyle = .unified
        
        // 可选：如果你想要更现代的无标题栏风格（仅保留红绿灯），可以取消注释下面这行
        // window.titleVisibility = .hidden

        let contentView = NSHostingView(rootView: SettingsView())
        
        // 3. 确保 contentView 能够利用全尺寸布局
        window.contentView = contentView

        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { _ in
            settingsWindow = nil
        }

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        settingsWindow = window
    }
}

// MARK: - Preview

#Preview {
    SettingsView()
}
