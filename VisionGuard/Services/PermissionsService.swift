//
//  PermissionsService.swift
//  VisionGuard
//
//  护眼卫士 - macOS护眼应用
//

import Foundation
import AVFoundation
import CoreLocation
import Combine
import AppKit

class PermissionsService: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = PermissionsService()

    @Published var cameraAuthorizationStatus: AVAuthorizationStatus = .notDetermined
    @Published var locationAuthorizationStatus: CLAuthorizationStatus = .notDetermined

    private var pendingCameraCompletions: [(Bool) -> Void] = []
    private var pendingLocationCompletions: [(Bool) -> Void] = []

    private lazy var locationManager: CLLocationManager = {
        let manager = CLLocationManager()
        manager.delegate = self
        return manager
    }()

    private override init() {
        super.init()
        updateCurrentStatus()
    }

    private func updateCurrentStatus() {
        let cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        DispatchQueue.main.async { [weak self] in
            self?.cameraAuthorizationStatus = cameraStatus
            self?.locationAuthorizationStatus = self?.locationManager.authorizationStatus ?? .notDetermined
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

    // MARK: - Location Permissions

    func requestLocationAccess(completion: @escaping (Bool) -> Void) {
        let currentStatus = locationManager.authorizationStatus

        switch currentStatus {
        case .authorizedAlways, .authorized:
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
            pendingLocationCompletions.append(completion)

            if pendingLocationCompletions.count == 1 {
                locationManager.requestWhenInUseAuthorization()
            }
        @unknown default:
            DispatchQueue.main.async {
                completion(false)
            }
        }
    }

    func checkLocationAccess(completion: @escaping (Bool) -> Void) {
        let status = locationManager.authorizationStatus

        DispatchQueue.main.async { [weak self] in
            self?.locationAuthorizationStatus = status
        }

        switch status {
        case .authorizedAlways, .authorized:
            DispatchQueue.main.async {
                completion(true)
            }
        case .notDetermined:
            requestLocationAccess(completion: completion)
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

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus

        DispatchQueue.main.async { [weak self] in
            self?.locationAuthorizationStatus = status

            let granted = (status == .authorizedAlways || status == .authorized)
            self?.pendingLocationCompletions.forEach { $0(granted) }
            self?.pendingLocationCompletions.removeAll()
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

    func openLocationPreferences() {
        guard let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") else {
            return
        }

        if NSWorkspace.shared.open(settingsURL) {
            print("Opened Location Privacy Settings")
        } else {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:")!)
        }
    }

    func openSystemPreferences() {
        openCameraPreferences()
    }
}
