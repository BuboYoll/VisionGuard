//
//  PermissionsService.swift
//  VisionGuard
//
//  护眼卫士 - macOS护眼应用
//

import Foundation
import AVFoundation
import Combine
import AppKit

class PermissionsService: NSObject, ObservableObject {
    static let shared = PermissionsService()

    @Published var cameraAuthorizationStatus: AVAuthorizationStatus = .notDetermined

    private var pendingCameraCompletions: [(Bool) -> Void] = []

    private override init() {
        super.init()
        updateCurrentStatus()
    }

    private func updateCurrentStatus() {
        let cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        DispatchQueue.main.async { [weak self] in
            self?.cameraAuthorizationStatus = cameraStatus
        }
    }

    // MARK: - Camera Permissions

    func requestCameraAccess(completion: @escaping (Bool) -> Void) {
        let currentStatus = AVCaptureDevice.authorizationStatus(for: .video)

        switch currentStatus {
        case .authorized:
            DispatchQueue.main.async {
                completion(true)
            }
            return
        case .denied, .restricted:
            DispatchQueue.main.async {
                completion(false)
            }
            return
        case .notDetermined:
            pendingCameraCompletions.append(completion)

            if pendingCameraCompletions.count == 1 {
                AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                    DispatchQueue.main.async {
                        self?.cameraAuthorizationStatus = granted ? .authorized : .denied
                        self?.pendingCameraCompletions.forEach { $0(granted) }
                        self?.pendingCameraCompletions.removeAll()
                    }
                }
            }
        @unknown default:
            DispatchQueue.main.async {
                completion(false)
            }
        }
    }

    func checkCameraAccess(completion: @escaping (Bool) -> Void) {
        let status = AVCaptureDevice.authorizationStatus(for: .video)

        DispatchQueue.main.async { [weak self] in
            self?.cameraAuthorizationStatus = status
        }

        switch status {
        case .authorized:
            DispatchQueue.main.async {
                completion(true)
            }
        case .notDetermined:
            requestCameraAccess(completion: completion)
        case .denied, .restricted:
            DispatchQueue.main.async {
                completion(false)
            }
        @unknown default:
            DispatchQueue.main.async {
                completion(false)
            }
        }
    }

    // MARK: - Open System Preferences

    func openCameraPreferences() {
        guard let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") else {
            return
        }

        if NSWorkspace.shared.open(settingsURL) {
            print("Opened Camera Privacy Settings")
        } else {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:")!)
        }
    }

    func openSystemPreferences() {
        openCameraPreferences()
    }
}
