//
//  OnboardingView.swift
//  VisionGuard
//
//  护眼卫士 - macOS护眼应用
//

import SwiftUI
import AppKit

struct OnboardingView: View {
    var onComplete: () -> Void

    @State private var currentPage = 0
    @State private var cameraPermissionGranted = false

    private let pages = [
        OnboardingPage(
            title: "欢迎使用 VisionGuard",
            subtitle: "护眼卫士",
            description: "VisionGuard 是一款专为长时间使用电脑的用户设计的护眼应用，帮助您保护眼睛健康。",
            imageName: "eye",
            isSystemImage: true
        ),
        OnboardingPage(
            title: "眨眼提醒",
            subtitle: "减少干眼症",
            description: "长时间盯着屏幕会导致眨眼频率下降。VisionGuard 会在您长时间不眨眼时，通过屏幕渐变提醒您眨眼。",
            imageName: "eye.slash",
            isSystemImage: true
        ),
        OnboardingPage(
            title: "摄像头权限",
            subtitle: "需要您的授权",
            description: "为了检测眨眼，VisionGuard 需要访问您的摄像头。所有处理都在本地完成，不会上传任何数据。",
            imageName: "camera",
            isSystemImage: true
        )
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Page content
            TabView(selection: $currentPage) {
                ForEach(0..<pages.count, id: \.self) { index in
                    pageView(for: pages[index], isLastPage: index == pages.count - 1)
                        .tag(index)
                }
            }
            .tabViewStyle(.automatic)

            // Navigation
            HStack {
                // Page indicators
                HStack(spacing: 8) {
                    ForEach(0..<pages.count, id: \.self) { index in
                        Circle()
                            .fill(index == currentPage ? Color.accentColor : Color.gray.opacity(0.3))
                            .frame(width: 8, height: 8)
                    }
                }

                Spacer()

                // Buttons
                if currentPage < pages.count - 1 {
                    Button("下一步") {
                        withAnimation {
                            currentPage += 1
                        }
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button(cameraPermissionGranted ? "开始使用" : "授权摄像头") {
                        if cameraPermissionGranted {
                            completeOnboarding()
                        } else {
                            requestCameraPermission()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding()
        }
        .frame(width: 500, height: 400)
    }

    @ViewBuilder
    private func pageView(for page: OnboardingPage, isLastPage: Bool) -> some View {
        VStack(spacing: 20) {
            Spacer()

            // Icon
            if page.isSystemImage {
                Image(systemName: page.imageName)
                    .font(.system(size: 60))
                    .foregroundColor(.accentColor)
            } else {
                Image(page.imageName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 80, height: 80)
            }

            // Title
            Text(page.title)
                .font(.title)
                .fontWeight(.bold)

            // Subtitle
            Text(page.subtitle)
                .font(.title3)
                .foregroundColor(.secondary)

            // Description
            Text(page.description)
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .padding(.horizontal, 40)

            // Permission status for last page
            if isLastPage {
                HStack {
                    Image(systemName: cameraPermissionGranted ? "checkmark.circle.fill" : "xmark.circle")
                        .foregroundColor(cameraPermissionGranted ? .green : .orange)
                    Text(cameraPermissionGranted ? "已授权摄像头访问" : "等待授权摄像头")
                        .foregroundColor(cameraPermissionGranted ? .green : .orange)
                }
                .padding(.top, 10)
            }

            Spacer()
        }
    }

    private func requestCameraPermission() {
        PermissionsService.shared.requestCameraAccess { granted in
            DispatchQueue.main.async {
                cameraPermissionGranted = granted
                if !granted {
                    // Show alert if permission denied
                    let alert = NSAlert()
                    alert.messageText = "需要摄像头权限"
                    alert.informativeText = "请在系统设置中授权 VisionGuard 访问摄像头。"
                    alert.addButton(withTitle: "打开设置")
                    alert.addButton(withTitle: "稍后")

                    if alert.runModal() == .alertFirstButtonReturn {
                        PermissionsService.shared.openSystemPreferences()
                    }
                }
            }
        }
    }

    private func completeOnboarding() {
        PreferencesService.shared.hasShownOnboarding = true
        onComplete()
    }
}

struct OnboardingPage {
    let title: String
    let subtitle: String
    let description: String
    let imageName: String
    let isSystemImage: Bool
}

// MARK: - Onboarding Window Controller

class OnboardingWindowController {
    private static var window: NSWindow?
    private static var completionHandler: (() -> Void)?

    static func show(completion: @escaping () -> Void) {
        completionHandler = completion

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 400),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )

        window.title = "欢迎使用 VisionGuard"
        window.center()
        window.isReleasedWhenClosed = false

        let onboardingView = OnboardingView(onComplete: {
            self.window?.close()
            self.completionHandler?()
        })

        window.contentView = NSHostingView(rootView: onboardingView)

        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        self.window = window
    }
}

#Preview {
    OnboardingView(onComplete: {})
}
