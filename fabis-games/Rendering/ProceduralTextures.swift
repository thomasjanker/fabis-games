//
//  ProceduralTextures.swift
//  fabis-games
//
//  All textures in the game are generated at runtime, so the project
//  doesn't need any image assets.
//

import CoreGraphics
import Foundation
import RealityKit
import simd
import UIKit

// MARK: - Random numbers and noise

/// A small deterministic random generator (SplitMix64), so every track
/// looks the same each time it's loaded.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func float(_ range: ClosedRange<Float>) -> Float {
        Float.random(in: range, using: &self)
    }
}

/// Smooth 2D value noise on a lattice that wraps every `size` units.
struct ValueNoise {
    private let size: Int
    private let values: [Float]

    init(size: Int, seed: UInt64) {
        var rng = SeededRandom(seed: seed)
        self.size = size
        self.values = (0..<(size * size)).map { _ in rng.float(0...1) }
    }

    /// Returns a value in 0…1 for lattice coordinates `x`, `y`.
    func sample(_ x: Float, _ y: Float) -> Float {
        let xf = x.rounded(.down)
        let yf = y.rounded(.down)
        let tx = x - xf
        let ty = y - yf
        let x0 = wrap(Int(xf))
        let y0 = wrap(Int(yf))
        let x1 = wrap(x0 + 1)
        let y1 = wrap(y0 + 1)
        // Smoothstep fade for soft transitions between lattice points.
        let sx = tx * tx * (3 - 2 * tx)
        let sy = ty * ty * (3 - 2 * ty)
        let a = values[y0 * size + x0]
        let b = values[y0 * size + x1]
        let c = values[y1 * size + x0]
        let d = values[y1 * size + x1]
        return simd_mix(simd_mix(a, b, sx), simd_mix(c, d, sx), sy)
    }

    private func wrap(_ i: Int) -> Int {
        ((i % size) + size) % size
    }
}

/// Several octaves of value noise that tile seamlessly over the unit square.
struct FractalNoise {
    /// Each octave doubles the lattice size; the lattice size equals the
    /// sampling frequency so the result tiles every 1.0.
    private let octaves: [(noise: ValueNoise, frequency: Float)]

    init(baseSize: Int, octaves count: Int, seed: UInt64) {
        octaves = (0..<count).map { i in
            let size = baseSize << i
            return (ValueNoise(size: size, seed: seed &+ UInt64(i) &* 7919), Float(size))
        }
    }

    /// Returns a value in roughly 0…1 for texture coordinates `u`, `v` (tiling every 1.0).
    func sample(_ u: Float, _ v: Float) -> Float {
        var total: Float = 0
        var amplitude: Float = 0.5
        var weight: Float = 0
        for octave in octaves {
            total += octave.noise.sample(u * octave.frequency, v * octave.frequency) * amplitude
            weight += amplitude
            amplitude *= 0.5
        }
        return total / weight
    }
}

// MARK: - Image generation

enum ProceduralTextures {
    /// Creates an sRGB image by evaluating `pixel` for every pixel (x, y), with y = 0 at the top.
    static func makeImage(width: Int, height: Int, pixel: (Int, Int) -> SIMD3<Float>) -> CGImage? {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let color = simd_clamp(pixel(x, y), SIMD3<Float>(repeating: 0), SIMD3<Float>(repeating: 1))
                let index = (y * width + x) * 4
                bytes[index] = UInt8(color.x * 255)
                bytes[index + 1] = UInt8(color.y * 255)
                bytes[index + 2] = UInt8(color.z * 255)
            }
        }
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes) as CFData)
        else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    /// Grass, sand or snow ground texture that tiles seamlessly.
    static func groundImage(for theme: TrackTheme) -> CGImage? {
        let size = 256
        let noise = FractalNoise(baseSize: 4, octaves: 6, seed: 11)
        let patches = FractalNoise(baseSize: 2, octaves: 3, seed: 23)
        var rng = SeededRandom(seed: 5)
        let base = theme.groundColor
        let patch = theme.groundPatchColor

        return makeImage(width: size, height: size) { x, y in
            let u = Float(x) / Float(size)
            let v = Float(y) / Float(size)
            let n = noise.sample(u, v)
            let p = smoothstep(0.5, 0.7, patches.sample(u, v))
            let grain = rng.float(0...1)
            var color = simd_mix(base, patch, SIMD3<Float>(repeating: p * 0.8))
            switch theme {
            case .forest:
                // Blades of grass: strong per-pixel variation.
                color *= 0.7 + 0.5 * n
                color *= 0.85 + 0.3 * grain
            case .desert:
                // Wind ripples in the sand.
                let ripple = sin((v * 14 + n * 2.5) * 2 * .pi) * 0.04
                color *= 0.9 + 0.2 * n + ripple
                color *= 0.96 + 0.08 * grain
            case .snow:
                color *= 0.94 + 0.08 * n
                if grain > 0.995 { color = [1, 1, 1] }
            }
            return color
        }
    }

    /// Gravel/snow road texture. `u` runs across the road, `v` along it (tiling).
    static func roadImage(for theme: TrackTheme) -> CGImage? {
        let size = 256
        let noise = FractalNoise(baseSize: 4, octaves: 6, seed: 42)
        var rng = SeededRandom(seed: 9)
        let base = theme.roadColor
        let rut = theme.rutColor
        let ground = theme.groundColor

        return makeImage(width: size, height: size) { x, y in
            let u = Float(x) / Float(size - 1)
            let v = Float(y) / Float(size)
            let n = noise.sample(u, v)
            let grain = rng.float(0...1)

            // Two compacted wheel tracks.
            let rutAmount = gaussian(u, center: 0.3, width: 0.07) + gaussian(u, center: 0.7, width: 0.07)
            var color = simd_mix(base, rut, SIMD3<Float>(repeating: min(rutAmount, 1) * 0.7))
            color *= 0.82 + 0.36 * n

            // Loose pebbles, fewer inside the ruts.
            if grain > 0.9 + rutAmount * 0.08 {
                color *= grain > 0.95 ? 1.25 : 0.7
            }

            // Fray the edges into the surrounding ground.
            let edge = smoothstep(0.12, 0.0, u) + smoothstep(0.88, 1.0, u)
            color = simd_mix(color, ground * (0.8 + 0.3 * n), SIMD3<Float>(repeating: min(edge * (0.5 + 0.5 * n), 1)))
            return color
        }
    }

    /// Black-and-white checkered pattern for the start/finish line.
    static func checkerImage() -> CGImage? {
        makeImage(width: 64, height: 64) { x, y in
            ((x / 16) + (y / 16)).isMultiple(of: 2) ? [0.95, 0.95, 0.95] : [0.05, 0.05, 0.05]
        }
    }

    /// Equirectangular sky with gradient, sun glow and clouds.
    static func skyImage(for theme: TrackTheme) -> CGImage? {
        let width = 1024
        let height = 512
        let clouds = FractalNoise(baseSize: 4, octaves: 5, seed: 77)
        let zenith = theme.skyZenith
        let horizon = theme.skyHorizon
        let groundTone = theme.groundColor * 0.55
        let sun = sunDirection
        let cloudCover = theme.cloudiness

        return makeImage(width: width, height: height) { x, y in
            let u = Float(x) / Float(width)
            let v = Float(y) / Float(height - 1)
            let elevation = (0.5 - v) * .pi
            let azimuth = u * 2 * .pi
            let direction = SIMD3<Float>(cos(elevation) * sin(azimuth), sin(elevation), cos(elevation) * cos(azimuth))
            let height01 = sin(elevation)

            if height01 < 0 {
                // Below the horizon: hazy ground colour so reflections look natural.
                return simd_mix(horizon * 0.85, groundTone, SIMD3<Float>(repeating: smoothstep(0, 0.25, -height01)))
            }

            var color = simd_mix(horizon, zenith, SIMD3<Float>(repeating: pow(height01, 0.6)))

            // Soft sun glow plus a bright core.
            let sunDot = max(dot(direction, sun), 0)
            color += SIMD3<Float>(1.0, 0.92, 0.75) * (pow(sunDot, 64) * 0.5 + pow(sunDot, 1500) * 2)

            // Clouds, flattened towards the horizon.
            let cloudNoise = clouds.sample(u, min(v * 2.2, 1.0))
            let threshold = 0.72 - cloudCover * 0.25
            let cloud = smoothstep(threshold, threshold + 0.18, cloudNoise) * smoothstep(0.02, 0.15, height01)
            let cloudColor = SIMD3<Float>(repeating: 0.97) * (0.85 + 0.15 * height01)
            color = simd_mix(color, cloudColor, SIMD3<Float>(repeating: cloud * 0.9))
            return color
        }
    }

    /// Direction towards the sun, shared by the sky image and the directional light.
    static let sunDirection: SIMD3<Float> = {
        let elevation: Float = 38 * .pi / 180
        let azimuth: Float = 0.8 * .pi
        return SIMD3<Float>(cos(elevation) * sin(azimuth), sin(elevation), cos(elevation) * cos(azimuth))
    }()

    // MARK: RealityKit resources

    static func texture(from image: CGImage) async throws -> TextureResource {
        try await TextureResource(image: image, options: .init(semantic: .color))
    }

    /// A non-metallic material using a generated colour texture.
    static func texturedMaterial(_ image: CGImage?, roughness: Float) async -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        if let image, let texture = try? await texture(from: image) {
            material.baseColor = .init(tint: .white, texture: .init(texture))
        }
        material.roughness = .init(floatLiteral: roughness)
        material.metallic = .init(floatLiteral: 0)
        return material
    }

    /// Sky environment used both as background and for image-based lighting.
    static func environment(for theme: TrackTheme) async throws -> EnvironmentResource {
        guard let image = skyImage(for: theme) else {
            throw CocoaError(.featureUnsupported)
        }
        let cube = try await TextureResource(
            cubeFromEquirectangular: image,
            quality: .normal,
            options: .init(semantic: .color)
        )
        return try await EnvironmentResource(cube: cube, options: .init())
    }

    // MARK: Helpers

    private static func gaussian(_ x: Float, center: Float, width: Float) -> Float {
        let d = (x - center) / width
        return exp(-d * d)
    }
}

/// Hermite interpolation between `edge0` and `edge1` (also works with edge0 > edge1).
func smoothstep(_ edge0: Float, _ edge1: Float, _ x: Float) -> Float {
    let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
    return t * t * (3 - 2 * t)
}
