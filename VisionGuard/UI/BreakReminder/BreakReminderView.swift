//
//  BreakReminderView.swift
//  VisionGuard
//
//  护眼卫士 - 休息提醒窗口界面
//

import SwiftUI

struct BreakReminderView: View {
    @ObservedObject var service: BreakReminderService
    @State private var showSnoozeOptions = false
    @State private var appeared = false

    var body: some View {
        ZStack {
            // Gradient background
            LinearGradient(
                colors: [
                    Color(red: 0.1, green: 0.1, blue: 0.2),
                    Color(red: 0.15, green: 0.2, blue: 0.3)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 24) {
                // Eye icon with animation
                Image(systemName: "eye")
                    .font(.system(size: 50))
                    .foregroundColor(.white)
                    .symbolEffect(.pulse, options: .repeating)
                    .scaleEffect(appeared ? 1 : 0.5)
                    .opacity(appeared ? 1 : 0)

                // Title
                Text("休息一下")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(.white)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 10)

                // Subtitle
                Text("请看向远处，让眼睛放松")
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.7))
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 10)

                // Countdown timer
                ZStack {
                    // Background circle
                    Circle()
                        .stroke(Color.white.opacity(0.15), lineWidth: 6)
                        .frame(width: 140, height: 140)

                    // Progress circle
                    Circle()
                        .trim(from: 0, to: service.breakProgressPercentage)
                        .stroke(
                            LinearGradient(
                                colors: [Color.green, Color.teal],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            style: StrokeStyle(lineWidth: 6, lineCap: .round)
                        )
                        .frame(width: 140, height: 140)
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1), value: service.breakProgressPercentage)

                    // Time text
                    Text(BreakReminderService.formatTime(service.remainingBreakSeconds))
                        .font(.system(size: 36, weight: .medium, design: .monospaced))
                        .foregroundColor(.white)
                }
                .scaleEffect(appeared ? 1 : 0.8)
                .opacity(appeared ? 1 : 0)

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
            // Trigger content animations
            withAnimation(.easeOut(duration: 0.4)) {
                appeared = true
            }
        }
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
