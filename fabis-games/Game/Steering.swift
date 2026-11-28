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
    /// Tilt in radians that gives full steering lock (about 15°).
    private let fullLock: Double = 0.26
    /// Small tilts are ignored so the car drives straight when held roughly level.
    private let deadZone: Double = 0.03

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1 / 60
        motion.startDeviceMotionUpdates()
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
    }

    /// Forward/backward tilt that counts as "level", taken from how the device is held at the start.
    private var neutralPitch: Double?
    /// Tilt forward/back in radians for full pitch input (about 20°).
    private let fullPitch: Double = 0.35

    /// Makes the current way of holding the device the neutral position for `pitch`.
    func calibrate() {
        neutralPitch = currentPitchAngle
    }

    /// Nose up (positive) or down (negative) from tilting the top edge towards or away from the player,
    /// -1 … 1, or `nil` without motion data.
    var pitch: Float? {
        guard let angle = currentPitchAngle else { return nil }
        if neutralPitch == nil { neutralPitch = angle }
        let delta = angle - (neutralPitch ?? angle)
        guard abs(delta) > deadZone else { return 0 }
        let adjusted = delta - deadZone * (delta > 0 ? 1 : -1)
        // Tilting the top away (device flatter) pushes the nose down, like a joystick.
        return Float(min(max(-adjusted / (fullPitch - deadZone), -1), 1))
    }

    /// 0 when held upright, π/2 when lying flat on its back.
    private var currentPitchAngle: Double? {
        guard let gravity = motion.deviceMotion?.gravity else { return nil }
        return atan2(-gravity.z, abs(gravity.x))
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
