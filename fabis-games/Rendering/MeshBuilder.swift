//
//  MeshBuilder.swift
//  fabis-games
//
//  Collects triangles from many simple shapes into one mesh, so hundreds of
//  trees or rocks render with a single draw call.
//

import RealityKit
import simd

struct MeshBuilder {
    private(set) var positions: [SIMD3<Float>] = []
    private(set) var normals: [SIMD3<Float>] = []
    private(set) var uvs: [SIMD2<Float>] = []
    private(set) var indices: [UInt32] = []

    var isEmpty: Bool { indices.isEmpty }

    @discardableResult
    mutating func addVertex(_ position: SIMD3<Float>, normal: SIMD3<Float>, uv: SIMD2<Float> = .zero) -> UInt32 {
        positions.append(position)
        normals.append(normal)
        uvs.append(uv)
        return UInt32(positions.count - 1)
    }

    /// Adds a triangle and fixes the winding order so the front face points along `facing`.
    mutating func addTriangle(_ a: UInt32, _ b: UInt32, _ c: UInt32, facing: SIMD3<Float>) {
        let pa = positions[Int(a)]
        let pb = positions[Int(b)]
        let pc = positions[Int(c)]
        if dot(cross(pb - pa, pc - pa), facing) >= 0 {
            indices += [a, b, c]
        } else {
            indices += [a, c, b]
        }
    }

    /// Adds a quad (p0, p1, p2, p3 in order around the edge) with one flat normal.
    mutating func addQuad(_ p0: SIMD3<Float>, _ p1: SIMD3<Float>, _ p2: SIMD3<Float>, _ p3: SIMD3<Float>,
                          normal: SIMD3<Float>, uvs quadUVs: [SIMD2<Float>] = [[0, 0], [1, 0], [1, 1], [0, 1]]) {
        let v0 = addVertex(p0, normal: normal, uv: quadUVs[0])
        let v1 = addVertex(p1, normal: normal, uv: quadUVs[1])
        let v2 = addVertex(p2, normal: normal, uv: quadUVs[2])
        let v3 = addVertex(p3, normal: normal, uv: quadUVs[3])
        addTriangle(v0, v1, v2, facing: normal)
        addTriangle(v0, v2, v3, facing: normal)
    }

    /// Adds a cone standing on `base`, with a bottom cap.
    mutating func addCone(base: SIMD3<Float>, radius: Float, height: Float, segments: Int = 9, rotation: Float = 0) {
        let apex = base + [0, height, 0]
        let slope = radius / height
        let center = addVertex(base, normal: [0, -1, 0])
        for i in 0..<segments {
            let a0 = rotation + Float(i) / Float(segments) * 2 * .pi
            let a1 = rotation + Float(i + 1) / Float(segments) * 2 * .pi
            let d0 = SIMD3<Float>(cos(a0), 0, sin(a0))
            let d1 = SIMD3<Float>(cos(a1), 0, sin(a1))
            let n0 = normalize(SIMD3<Float>(d0.x, slope, d0.z))
            let n1 = normalize(SIMD3<Float>(d1.x, slope, d1.z))
            let v0 = addVertex(base + d0 * radius, normal: n0)
            let v1 = addVertex(base + d1 * radius, normal: n1)
            let v2 = addVertex(apex, normal: normalize(n0 + n1))
            addTriangle(v0, v1, v2, facing: n0 + n1)

            // Bottom cap.
            let b0 = addVertex(base + d0 * radius, normal: [0, -1, 0])
            let b1 = addVertex(base + d1 * radius, normal: [0, -1, 0])
            addTriangle(center, b0, b1, facing: [0, -1, 0])
        }
    }

    /// Adds a vertical cylinder standing on `base`, with a top cap.
    mutating func addCylinder(base: SIMD3<Float>, radius: Float, height: Float, segments: Int = 8) {
        let top = base + [0, height, 0]
        let topCenter = addVertex(top, normal: [0, 1, 0])
        for i in 0..<segments {
            let a0 = Float(i) / Float(segments) * 2 * .pi
            let a1 = Float(i + 1) / Float(segments) * 2 * .pi
            let d0 = SIMD3<Float>(cos(a0), 0, sin(a0))
            let d1 = SIMD3<Float>(cos(a1), 0, sin(a1))
            let v0 = addVertex(base + d0 * radius, normal: d0)
            let v1 = addVertex(base + d1 * radius, normal: d1)
            let v2 = addVertex(top + d1 * radius, normal: d1)
            let v3 = addVertex(top + d0 * radius, normal: d0)
            addTriangle(v0, v1, v2, facing: d0 + d1)
            addTriangle(v0, v2, v3, facing: d0 + d1)

            let t0 = addVertex(top + d0 * radius, normal: [0, 1, 0])
            let t1 = addVertex(top + d1 * radius, normal: [0, 1, 0])
            addTriangle(topCenter, t0, t1, facing: [0, 1, 0])
        }
    }

    /// Adds a box centred at `center`, rotated by `yaw` around the vertical axis.
    mutating func addBox(center: SIMD3<Float>, size: SIMD3<Float>, yaw: Float = 0) {
        let rotation = simd_quatf(angle: yaw, axis: [0, 1, 0])
        let h = size / 2
        let faces: [(normal: SIMD3<Float>, u: SIMD3<Float>, v: SIMD3<Float>)] = [
            ([1, 0, 0], [0, 0, 1], [0, 1, 0]),
            ([-1, 0, 0], [0, 0, 1], [0, 1, 0]),
            ([0, 1, 0], [1, 0, 0], [0, 0, 1]),
            ([0, -1, 0], [1, 0, 0], [0, 0, 1]),
            ([0, 0, 1], [1, 0, 0], [0, 1, 0]),
            ([0, 0, -1], [1, 0, 0], [0, 1, 0]),
        ]
        for face in faces {
            let c = face.normal * h
            let du = face.u * h
            let dv = face.v * h
            let corners = [c - du - dv, c + du - dv, c + du + dv, c - du + dv].map { center + rotation.act($0) }
            addQuad(corners[0], corners[1], corners[2], corners[3], normal: rotation.act(face.normal))
        }
    }

    /// Adds a lumpy low-poly rock.
    mutating func addRock(center: SIMD3<Float>, size: SIMD3<Float>, rng: inout SeededRandom) {
        let rings = 5
        let segments = 8
        var grid: [[SIMD3<Float>]] = []
        for ring in 0...rings {
            let theta = Float(ring) / Float(rings) * .pi
            var row: [SIMD3<Float>] = []
            for segment in 0..<segments {
                let phi = Float(segment) / Float(segments) * 2 * .pi
                // The poles must stay put, otherwise the mesh gets holes.
                let jitter = (ring == 0 || ring == rings) ? 1 : rng.float(0.75...1.2)
                var p = SIMD3<Float>(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi)) * jitter
                p.y = max(p.y, -0.3)
                row.append(center + p * size)
            }
            grid.append(row)
        }
        for ring in 0..<rings {
            for segment in 0..<segments {
                let next = (segment + 1) % segments
                let p0 = grid[ring][segment]
                let p1 = grid[ring][next]
                let p2 = grid[ring + 1][next]
                let p3 = grid[ring + 1][segment]
                // Faceted shading looks more like real stone.
                let mid = (p0 + p1 + p2 + p3) / 4
                var normal = cross(p1 - p0, p3 - p0)
                if length(normal) < 1e-5 { normal = cross(p2 - p1, p3 - p1) }
                normal = normalize(normal)
                if dot(normal, mid - center) < 0 { normal = -normal }
                addQuad(p0, p1, p2, p3, normal: normal)
            }
        }
    }

    /// Adds a ring lying in the XY plane around `center` (facing ±Z).
    mutating func addTorus(center: SIMD3<Float>, radius: Float, tube: Float, segments: Int = 40, sides: Int = 10) {
        var grid: [[UInt32]] = []
        for i in 0...segments {
            let a = Float(i) / Float(segments) * 2 * .pi
            let ringCenter = SIMD3<Float>(cos(a), sin(a), 0) * radius
            var row: [UInt32] = []
            for j in 0...sides {
                let b = Float(j) / Float(sides) * 2 * .pi
                let normal = SIMD3<Float>(cos(a) * cos(b), sin(a) * cos(b), sin(b))
                row.append(addVertex(center + ringCenter + normal * tube, normal: normal))
            }
            grid.append(row)
        }
        for i in 0..<segments {
            for j in 0..<sides {
                let a = grid[i][j], b = grid[i + 1][j], c = grid[i + 1][j + 1], d = grid[i][j + 1]
                let facing = normals[Int(a)] + normals[Int(c)]
                addTriangle(a, b, c, facing: facing)
                addTriangle(a, c, d, facing: facing)
            }
        }
    }

    func makeMesh(name: String = "mesh") throws -> MeshResource {
        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffers.Positions(positions)
        descriptor.normals = MeshBuffers.Normals(normals)
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(uvs)
        descriptor.primitives = .triangles(indices)
        return try MeshResource.generate(from: [descriptor])
    }

    /// Creates a model entity, or `nil` when nothing was added.
    func makeEntity(material: any Material, name: String = "mesh") -> ModelEntity? {
        guard !isEmpty, let mesh = try? makeMesh(name: name) else { return nil }
        return ModelEntity(mesh: mesh, materials: [material])
    }
}
