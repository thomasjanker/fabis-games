//
//  CarPhysics.swift
//  fabis-games
//
//  A simple arcade car model. The car's velocity doesn't instantly follow its
//  heading, so it slides through corners on loose gravel like a rally car.
//

import simd

struct DriverInput {
    var throttle = false
    var brake = false
    var steerLeft = false
    var steerRight = false
    /// Continuous steering from the steering wheel or tilting, -1 … 1. Overrides the buttons when set.
    var analogSteering: Float?
    /// Cruise control as a fraction of the top speed (0 = off): the engine keeps this speed by itself.
    var cruise: Float = 0

    /// -1 (left) … 1 (right).
    var steering: Float {
        if let analogSteering {
            return min(max(analogSteering, -1), 1)
        }
        return (steerRight ? 1 : 0) - (steerLeft ? 1 : 0)
    }
}

/// Properties of the ground under the car.
struct Surface {
    var grip: Float
    var drag: Float
    var speedFactor: Float
}

struct CarPhysics {
    let spec: CarSpec

    /// Position on the ground plane (x, z).
    var position: SIMD2<Float> = .zero
    /// Heading angle around Y; 0 means driving towards +Z.
    var heading: Float = 0
    var velocity: SIMD2<Float> = .zero
    var yawRate: Float = 0
    /// Current front wheel angle in radians (for the visuals).
    var steerAngle: Float = 0
    /// Accumulated wheel rotation in radians.
    var wheelRotation: Float = 0
    /// Smoothed sideways acceleration, used for body roll.
    var lateralAcceleration: Float = 0
    /// Smoothed forward acceleration, used for body pitch.
    var longitudinalAcceleration: Float = 0

    init(spec: CarSpec) {
        self.spec = spec
    }

    var forward: SIMD2<Float> { SIMD2(sin(heading), cos(heading)) }
    /// Points to the driver's right.
    var right: SIMD2<Float> { SIMD2(-cos(heading), sin(heading)) }
    var forwardSpeed: Float { dot(velocity, forward) }
    var speed: Float { length(velocity) }
    /// How much the car is sliding sideways (m/s).
    var slip: Float { abs(dot(velocity, right)) }

    /// Height above the road while jumping.
    var height: Float = 0
    var verticalVelocity: Float = 0
    var isAirborne: Bool { height > 0.01 || verticalVelocity > 0 }

    /// Hops into the air; only possible with all four wheels on the ground.
    mutating func jump() {
        guard !isAirborne else { return }
        verticalVelocity = 7
    }

    mutating func update(dt: Float, input: DriverInput, surface: Surface) {
        var vf = dot(velocity, forward)
        var vl = dot(velocity, right)
        let previousForward = vf
        let topSpeed = spec.topSpeed * surface.speedFactor
        // Cruise control accelerates by itself until the chosen speed is reached.
        let throttle = input.throttle || (input.cruise > 0 && vf < input.cruise * spec.topSpeed - 0.3)

        // Engine.
        if throttle, vf < topSpeed {
            let ratio = max(vf, 0) / topSpeed
            vf += spec.acceleration * (1 - ratio * ratio) * dt
        }
        // Brakes, or reverse when (almost) standing still.
        if input.brake {
            if vf > 0.5 {
                vf -= 16 * dt
            } else {
                vf = max(vf - 5 * dt, -8)
            }
        }
        // Rolling resistance, air drag and engine braking.
        vf -= vf * (0.08 + surface.drag) * dt
        if !throttle && !input.brake {
            vf -= min(abs(vf), 1.5 * dt) * (vf > 0 ? 1 : -1)
        }
        // Too fast for the surface (e.g. driving into the grass).
        if vf > topSpeed {
            vf -= (vf - topSpeed) * 1.5 * dt
        }

        // Steering: the wheels turn smoothly, the car rotates depending on speed.
        let targetSteer = input.steering * 0.55
        // Wheel and tilt are already smooth, so they can follow more directly than the buttons.
        let isAnalog = input.analogSteering != nil
        steerAngle += (targetSteer - steerAngle) * min(1, (isAnalog ? 22 : 10) * dt)
        let speedAbs = abs(vf)
        let lowSpeedFactor = min(speedAbs / 5, 1)
        let highSpeedFactor = 1 - 0.4 * min(speedAbs / spec.topSpeed, 1)
        let direction: Float = vf >= 0 ? 1 : -1
        let targetYawRate = -(steerAngle / 0.55) * spec.steering * lowSpeedFactor * highSpeedFactor * direction
        yawRate += (targetYawRate - yawRate) * min(1, (isAnalog ? 9 : 6) * dt)

        // Rotate the car. The velocity stays world-aligned, which creates slip...
        let worldVelocity = forward * vf + right * vl
        heading += yawRate * dt
        vf = dot(worldVelocity, forward)
        vl = dot(worldVelocity, right)

        // ...which the tyres then reduce depending on their grip.
        vl *= exp(-spec.grip * surface.grip * dt)

        velocity = forward * vf + right * vl
        position += velocity * dt

        // Jumping: simple gravity, landing back on the road.
        if isAirborne {
            height += verticalVelocity * dt
            verticalVelocity -= 20 * dt
            if height <= 0 {
                height = 0
                verticalVelocity = 0
            }
        }

        // Values for the visual effects.
        wheelRotation += vf * dt
        let sideways = yawRate * vf
        lateralAcceleration += (sideways - lateralAcceleration) * min(1, 5 * dt)
        let accel = (vf - previousForward) / max(dt, 0.0001)
        longitudinalAcceleration += (accel - longitudinalAcceleration) * min(1, 5 * dt)
    }

    /// Bounces the car off a round obstacle and returns `true` on impact.
    mutating func collide(with obstacle: Obstacle, carRadius: Float = 1.1) -> Bool {
        let offset = position - obstacle.position
        let minimum = carRadius + obstacle.radius
        let distanceSquared = length_squared(offset)
        guard distanceSquared < minimum * minimum, distanceSquared > 1e-6 else { return false }
        let distance = distanceSquared.squareRoot()
        let normal = offset / distance
        position = obstacle.position + normal * minimum
        // Remove the velocity towards the obstacle and lose a lot of speed.
        let into = dot(velocity, normal)
        if into < 0 {
            velocity -= normal * into * 1.3
        }
        velocity *= 0.55
        return true
    }
}
