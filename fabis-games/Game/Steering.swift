//
//  Steering.swift
//  fabis-games
//

import CoreMotion
import UIKit

/// How the player steers the car. Chosen in the menu and remembered.
enum SteeringMode: String, CaseIterable, Identifiable {
    case buttons
    case wheel
    case tilt

    /// Key for `@AppStorage`.
    static let storageKey = "steeringMode"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .buttons: "Pfeile"
        case .wheel: "Lenkrad"
        case .tilt: "Neigen"
        }
    }

    var systemImage: String {
        switch self {
        case .buttons: "arrow.left.arrow.right"
        case .wheel: "steeringwheel"
        case .tilt: "iphone.landscape"
        }
    }
}

/// Turns tilting the device (like a steering wheel) into steering.
final class TiltSteering {
    private let motion = CMMotionManager()
    /// Tilt in radians that gives full steering lock (about 26°).
    private let fullLock: Double = 0.45
    /// Small tilts are ignored so the car drives straight when held roughly level.
    private let deadZone: Double = 0.04

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1 / 60
        motion.startDeviceMotionUpdates()
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
    }

    /// Current steering from -1 (left) to 1 (right), or `nil` without motion data.
    var steering: Float? {
        guard let gravity = motion.deviceMotion?.gravity else { return nil }
        // In landscape the device's y axis runs along the long edge. Which way is "right"
        // depends on which side the camera is on.
        let orientation = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?
            .effectiveGeometry.interfaceOrientation ?? .landscapeRight
        let sign: Double = orientation == .landscapeLeft ? 1 : -1
        let angle = atan2(gravity.y * sign, (gravity.x * gravity.x + gravity.z * gravity.z).squareRoot())
        guard abs(angle) > deadZone else { return 0 }
        let adjusted = angle - deadZone * (angle > 0 ? 1 : -1)
        return Float(min(max(adjusted / (fullLock - deadZone), -1), 1))
    }
}
