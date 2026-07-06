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
    case postureReminder = "颈前伸提醒"
    case breakReminder = "休息提醒"
    case colorTemperature = "护眼色温"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .blinkReminder: return "eye"
        case .postureReminder: return "figure.seated.side"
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
                case .postureReminder:
                    PostureReminderSettingsView(preferencesService: preferencesService)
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
    private static var savedMainMenu: NSMenu?

    static func show() {
        if let window = settingsWindow {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        // 保存原始菜单并设置设置窗口菜单
        setupSettingsMenu()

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

        window.titlebarAppearsTransparent = false
        window.toolbarStyle = .unified

        let contentView = NSHostingView(rootView: SettingsView())
        window.contentView = contentView

        NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { _ in
            settingsWindow = nil
            restoreMainMenu()
        }

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        settingsWindow = window
    }

    private static func setupSettingsMenu() {
        // 保存当前菜单
        savedMainMenu = NSApp.mainMenu

        // 创建设置窗口的菜单栏
        let mainMenu = NSMenu()

        // App 菜单
        let appMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        appMenuItem.submenu = appMenu

        appMenu.addItem(withTitle: "关于 VisionGuard", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "隐藏 VisionGuard", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")

        let hideOthersItem = NSMenuItem(title: "隐藏其他", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthersItem.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthersItem)

        appMenu.addItem(withTitle: "显示全部", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "退出 VisionGuard", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        mainMenu.addItem(appMenuItem)

        // 文件菜单
        let fileMenu = NSMenu(title: "文件")
        let fileMenuItem = NSMenuItem()
        fileMenuItem.submenu = fileMenu

        fileMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        mainMenu.addItem(fileMenuItem)

        // 编辑菜单
        let editMenu = NSMenu(title: "编辑")
        let editMenuItem = NSMenuItem()
        editMenuItem.submenu = editMenu

        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        mainMenu.addItem(editMenuItem)

        // 窗口菜单
        let windowMenu = NSMenu(title: "窗口")
        let windowMenuItem = NSMenuItem()
        windowMenuItem.submenu = windowMenu

        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "缩放", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")

        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    private static func restoreMainMenu() {
        if let savedMenu = savedMainMenu {
            NSApp.mainMenu = savedMenu
            savedMainMenu = nil
        }
    }
}

// MARK: - Preview

#Preview {
    SettingsView()
}
