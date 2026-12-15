//
//  DeformableMesh.swift
//  fabis-games
//
//  A finely subdivided rounded box whose vertices can be pushed in, so a car body
//  gets real dents where it hits something.
//

import RealityKit
import simd

final class DeformableMesh {
    let entity: ModelEntity
    private var positions: [SIMD3<Float>]
    private let indices: [UInt32]
    private let uvs: [SIMD2<Float>]
    private let size: SIMD3<Float>
    private var isDirty = false

    /// Replaces the mesh of `entity` (a rounded box of `size`) with a deformable copy.
    init?(replacing entity: ModelEntity, size: SIMD3<Float>, corner: Float) {
        self.entity = entity
        self.size = size
        var positions: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        var uvs: [SIMD2<Float>] = []
        let half = size / 2
        // Each face is a grid; points are pulled in near the edges to round them off.
        let faces: [(normal: SIMD3<Float>, u: SIMD3<Float>, v: SIMD3<Float>)] = [
            ([1, 0, 0], [0, 0, -1], [0, 1, 0]), ([-1, 0, 0], [0, 0, 1], [0, 1, 0]),
            ([0, 1, 0], [1, 0, 0], [0, 0, -1]), ([0, -1, 0], [1, 0, 0], [0, 0, 1]),
            ([0, 0, 1], [1, 0, 0], [0, 1, 0]), ([0, 0, -1], [-1, 0, 0], [0, 1, 0]),
        ]
        let steps = 14
        for face in faces {
            let start = UInt32(positions.count)
            for j in 0...steps {
                for i in 0...steps {
                    let a = Float(i) / Float(steps) * 2 - 1
                    let b = Float(j) / Float(steps) * 2 - 1
                    var p = (face.normal + face.u * a + face.v * b) * half
                    // Round the corners: move points inside the inner box towards its surface.
                    let inner = half - SIMD3(repeating: corner)
                    let clamped = simd_clamp(p, -inner, inner)
                    let offset = p - clamped
                    if length(offset) > 1e-5 { p = clamped + normalize(offset) * corner }
                    positions.append(p)
                    uvs.append([Float(i) / Float(steps), Float(j) / Float(steps)])
                }
            }
            for j in 0..<steps {
                for i in 0..<steps {
                    let i0 = start + UInt32(j * (steps + 1) + i)
                    let i1 = i0 + 1
                    let i2 = i0 + UInt32(steps + 1)
                    let i3 = i2 + 1
                    // Wind so the triangles face outwards.
                    let p0 = positions[Int(i0)], p1 = positions[Int(i1)], p2 = positions[Int(i2)]
                    if dot(cross(p1 - p0, p2 - p0), face.normal) > 0 {
                        indices += [i0, i1, i2, i1, i3, i2]
                    } else {
                        indices += [i0, i2, i1, i1, i2, i3]
                    }
                }
            }
        }
        self.positions = positions
        self.indices = indices
        self.uvs = uvs
        guard rebuild() else { return nil }
    }

    /// Pushes the surface in around `point` (in the entity's space) along `direction`.
    /// Returns how much the surface moved, as a measure of damage.
    @discardableResult
    func dent(at point: SIMD3<Float>, direction: SIMD3<Float>, depth: Float, radius: Float, rng: inout SeededRandom) -> Float {
        guard depth > 0.001 else { return 0 }
        // Hits are measured on the car's outer box; move them onto this part's surface.
        let point = simd_clamp(point, -size / 2, size / 2)
        var moved: Float = 0
        let wobble = SIMD3<Float>(rng.float(-1...1), rng.float(-1...1), rng.float(-1...1)) * 0.25
        let push = normalize(direction + wobble)
        let limit = size / 2
        for index in positions.indices {
            let d = distance(positions[index], point)
            guard d < radius else { continue }
            // Smooth falloff with a bit of crumpled noise.
            let t = 1 - d / radius
            let noise = 0.75 + 0.5 * sin(positions[index].x * 23 + positions[index].z * 17 + positions[index].y * 11)
            let amount = depth * t * t * noise
            var p = positions[index] + push * amount
            // Never push through to the other side.
            p = simd_clamp(p, -limit * 0.95, limit * 0.95)
            moved += length(p - positions[index])
            positions[index] = p
        }
        isDirty = true
        return moved
    }

    /// Uploads the changed shape; called at most once per frame.
    func flush() {
        guard isDirty else { return }
        isDirty = false
        _ = rebuild()
    }

    @discardableResult
    private func rebuild() -> Bool {
        // Smooth normals from the surrounding triangles.
        var normals = [SIMD3<Float>](repeating: .zero, count: positions.count)
        for t in stride(from: 0, to: indices.count, by: 3) {
            let a = Int(indices[t]), b = Int(indices[t + 1]), c = Int(indices[t + 2])
            let n = cross(positions[b] - positions[a], positions[c] - positions[a])
            normals[a] += n
            normals[b] += n
            normals[c] += n
        }
        normals = normals.map { length($0) > 1e-8 ? normalize($0) : [0, 1, 0] }
        var descriptor = MeshDescriptor(name: "dented")
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(uvs)
        descriptor.primitives = .triangles(indices)
        guard let mesh = try? MeshResource.generate(from: [descriptor]) else { return false }
        entity.model?.mesh = mesh
        return true
    }
}
