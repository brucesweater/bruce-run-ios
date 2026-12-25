// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import Metal
import simd

/// A cape that hangs from his shoulders and moves like cloth: a grid of points tied together by sticks of fixed length, its top row
/// pinned along the tops of his shoulders (read from his shoulder bones every frame), pulled down by its weight and back by the air
/// he runs through, fluttering, and kept off his back. It lives in his own space (the hero's root), so it grows with Mega Bruce and
/// turns with him. Its points are written each frame straight into the buffer the GPU draws it from (2026-10-23: it used to be a new
/// mesh every frame - over two-fifths of the game's own work each frame with a cape or streamers on).
final class Cloth {
    let node = SCNNode()
    private let cols: Int, rows: Int
    private var p: [V3], q: [V3]                         // where each point is, and where it was a step ago
    private let restX: [Float], restY: Float             // the length of a stick across, row by row (it widens to the hem), and down
    private let uv: [CGPoint], tris: SCNGeometryElement
    private let material: SCNMaterial
    private var placed = false
    private let buffer: MTLBuffer?                       // where it is drawn from: each point's place and the way it faces, six floats a point
    private static let device = MTLCreateSystemDefaultDevice()

    init(top: Float, bottom: Float, length: Float, cols: Int = 7, rows: Int = 12, material: SCNMaterial) {
        self.cols = cols; self.rows = rows; self.material = material
        restX = (0..<rows).map { r in (top + (bottom - top) * Float(r) / Float(rows - 1)) / Float(cols - 1) }
        restY = length / Float(rows - 1)
        p = Array(repeating: V3(0, 0, 0), count: cols * rows); q = p
        var t: [CGPoint] = [], idx: [Int32] = []
        for r in 0..<rows { for c in 0..<cols { t.append(CGPoint(x: CGFloat(c) / CGFloat(cols - 1), y: CGFloat(r) / CGFloat(rows - 1))) } }
        for r in 0..<(rows - 1) { for c in 0..<(cols - 1) {
            let a = Int32(r * cols + c), b = a + 1, d = a + Int32(cols), e = d + 1
            idx += [a, d, b, b, d, e]
        } }
        uv = t; tris = SCNGeometryElement(indices: idx, primitiveType: .triangles)
        material.isDoubleSided = true
        node.castsShadow = false
        let count = cols * rows
        buffer = Cloth.device?.makeBuffer(length: count * 24, options: .storageModeShared)
        if let buffer {
            let g = SCNGeometry(sources: [SCNGeometrySource(buffer: buffer, vertexFormat: .float3, semantic: .vertex, vertexCount: count, dataOffset: 0, dataStride: 24),
                                          SCNGeometrySource(buffer: buffer, vertexFormat: .float3, semantic: .normal, vertexCount: count, dataOffset: 12, dataStride: 24),
                                          SCNGeometrySource(textureCoordinates: t)], elements: [tris])
            g.materials = [material]
            g.boundingBox = (SCNVector3(-3, -4, -4), SCNVector3(3, 3, 3))   // (its points move every frame: room enough wherever they fly, so it is never culled)
            node.geometry = g
        }
    }

    /// Hangs it straight down from the shoulders, still.
    private func place(_ top: [V3]) {
        for r in 0..<rows { for c in 0..<cols { let v = top[c] + V3(0, -restY * Float(r), -0.02 * Float(r)); p[r * cols + c] = v; q[r * cols + c] = v } }
        placed = true
    }
    func forget() { placed = false }

    /// One frame: `top` the pinned row (his shoulders, left to right), `wind` the air against him (his own speed, backwards), `back`
    /// the plane of his back (a point on it and the way it faces), `t` the clock for the flutter.
    func step(top: [V3], dt: Float, wind: V3, back: (point: V3, normal: V3, low: Float, high: Float), t: Float) {
        guard top.count == cols else { return }
        if !placed { place(top) }
        let n = 3, h = min(dt, 1 / 30) / Float(n), g = V3(0, -9.8, 0), keep: Float = 0.975
        for _ in 0..<n {
            for r in 1..<rows { for c in 0..<cols {
                let i = r * cols + c, v = (p[i] - q[i]) * keep, k = Float(r) / Float(rows - 1)
                let flutter = V3(0.9 * sin(t * 7.3 + Float(r) * 0.9 + Float(c) * 1.7), 1.2 * sin(t * 9.1 + Float(r) * 1.3 - Float(c)), 0.5 * sin(t * 5.7 + Float(c) * 2.1)) * (0.6 + simd_length(wind) * 0.12) * k
                q[i] = p[i]; p[i] += v + (g + wind * (0.35 + 0.65 * k) + flutter) * h * h
            } }
            for c in 0..<cols { p[c] = top[c]; q[c] = top[c] }
            for _ in 0..<4 {
                for r in 0..<rows { for c in 0..<cols {
                    let i = r * cols + c
                    if c + 1 < cols { tie(i, i + 1, restX[r]) }
                    if r + 1 < rows {
                        tie(i, i + cols, restY)
                        if c + 1 < cols { let d = sqrt(restY * restY + restX[r] * restX[r]); tie(i, i + cols + 1, d); tie(i + 1, i + cols, d) }
                    }
                } }
                for i in cols..<p.count {                                   // never through his back
                    let s = simd_dot(p[i] - back.point, back.normal)
                    if s < 0.03 && p[i].y > back.low && p[i].y < back.high { p[i] += back.normal * (0.03 - s) }
                }
            }
        }
        mesh()
    }
    /// Pulls two points to their stick's length; a point of the top row is pinned and never moves.
    private func tie(_ a: Int, _ b: Int, _ rest: Float) {
        let pa = a < cols, pb = b < cols
        if pa && pb { return }
        let d = p[b] - p[a], l = simd_length(d)
        guard l > 1e-5 else { return }
        let fix = d * ((l - rest) / l)
        if pa { p[b] -= fix } else if pb { p[a] += fix } else { p[a] += fix * 0.5; p[b] -= fix * 0.5 }
    }
    private func mesh() {
        var nor = [V3](repeating: V3(0, 0, 0), count: p.count)
        for r in 0..<rows { for c in 0..<cols {
            let i = r * cols + c
            let dx = p[r * cols + min(cols - 1, c + 1)] - p[r * cols + max(0, c - 1)], dy = p[min(rows - 1, r + 1) * cols + c] - p[max(0, r - 1) * cols + c]
            let nn = simd_cross(dy, dx); nor[i] = simd_length(nn) > 1e-6 ? simd_normalize(nn) : V3(0, 0, -1)
        } }
        if let buffer {                                                     // written in place (this runs in the renderer's update, where that is safe)
            let f = buffer.contents().bindMemory(to: Float.self, capacity: p.count * 6)
            for i in 0..<p.count { f[i * 6] = p[i].x; f[i * 6 + 1] = p[i].y; f[i * 6 + 2] = p[i].z; f[i * 6 + 3] = nor[i].x; f[i * 6 + 4] = nor[i].y; f[i * 6 + 5] = nor[i].z }
            return
        }
        let g = SCNGeometry(sources: [SCNGeometrySource(vertices: p.map { SCNVector3($0.x, $0.y, $0.z) }), SCNGeometrySource(normals: nor.map { SCNVector3($0.x, $0.y, $0.z) }), SCNGeometrySource(textureCoordinates: uv)], elements: [tris])
        g.materials = [material]; node.geometry = g
    }
}
