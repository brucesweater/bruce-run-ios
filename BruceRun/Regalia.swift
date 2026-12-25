// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit
import simd

// The three legendary sets of the realms, built properly: the Angel (found in Heaven), the Demon (Hell) and King Bruce (his own
// world). Game.buildOutfits hands a Dresser over and calls angel(), demon() and king(); what moves by itself (wings that fold as he
// runs and open when he jumps, the Demon's tail) is driven each frame from Game.updateGear through `tick`.

/// One frame of him, for gear that moves by itself.
struct GearFrame {
    let menu: Bool, running: Bool, grounded: Bool
    let speed: Float, vy: Float, t: Float, dt: Float
}

/// Where Game lets the builders in this file hang things on him.
struct Dresser {
    let rig: Rig
    let top: Float, eyes: Float
    /// A node on his head at a height on him standing, in metres.
    let onHead: (Outfit, Float) -> SCNNode
    /// A node riding on one of his bones whose own space is his space standing (feet at 0, facing +z), so points on him can be used as they are.
    let onBone: (Outfit, SCNNode) -> SCNNode
    let cloak: (Outfit, Cloth) -> Void
    /// A particle emitter and its birth rate while worn: on a node of his (nil: the holder he runs in), at a point there.
    let emit: (Outfit, SCNParticleSystem, CGFloat, SCNNode?, V3) -> Void
    let tick: (Outfit, @escaping (GearFrame) -> Void) -> Void
}

// MARK: - Materials

enum Regalia {
    static func gold(rough: CGFloat = 0.26) -> SCNMaterial {
        let m = SCNMaterial(); m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(hex: 0xf5c542); m.metalness.contents = 1.0; m.roughness.contents = rough
        m.emission.contents = UIColor(hex: 0x4a3200); m.emission.intensity = 0.5      // never dull brown in the shade
        return m
    }
    static func plain(_ hex: UInt32, rough: CGFloat = 0.8, metal: CGFloat = 0, glow: UInt32? = nil, glowK: CGFloat = 1) -> SCNMaterial {
        let m = SCNMaterial(); m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(hex: hex); m.roughness.contents = rough; m.metalness.contents = metal
        if let glow { m.emission.contents = UIColor(hex: glow); m.emission.intensity = glowK }
        return m
    }
    static func gem(_ hex: UInt32) -> SCNMaterial { plain(hex, rough: 0.06, glow: hex, glowK: 0.55) }
    static func pearl() -> SCNMaterial { plain(0xf6f1e6, rough: 0.22, glow: 0x3a3630, glowK: 1) }
    static func textured(_ img: UIImage, glow: UIImage? = nil, glowK: CGFloat = 1, rough: CGFloat = 0.85, metal: CGFloat = 0, repeatU: Float = 1, repeatV: Float = 1) -> SCNMaterial {
        let m = SCNMaterial(); m.lightingModel = .physicallyBased
        m.diffuse.contents = img; m.roughness.contents = rough; m.metalness.contents = metal
        if let glow { m.emission.contents = glow; m.emission.intensity = glowK }
        if repeatU != 1 || repeatV != 1 {
            for p in [m.diffuse, m.emission] { p.wrapS = .repeat; p.wrapT = .repeat; p.contentsTransform = SCNMatrix4MakeScale(repeatU, repeatV, 1) }
        }
        return m
    }
    /// Where the picture is clear there is nothing: the fragment is thrown away (feathers, the edges of things cut out of a card).
    static func cutOut(_ m: SCNMaterial, below a: Float = 0.45) { m.shaderModifiers = [.surface: "if (_surface.diffuse.a < \(a)) { discard_fragment(); }"] }

    /// Fire: soft puffs born white-hot and yellow that redden, shrink and go dark as they rise. Painted over what is behind them (not
    /// added to it), so the flames still show on a pale road in daylight.
    static func fire(size: CGFloat, life: CGFloat, speed: CGFloat, spread: CGFloat = 25, radius: CGFloat = 0.06) -> SCNParticleSystem {
        let ps = SCNParticleSystem(); ps.particleImage = Art.puff; ps.birthRate = 0; ps.particleLifeSpan = life; ps.particleLifeSpanVariation = life * 0.3
        ps.particleSize = size; ps.particleSizeVariation = size * 0.3; ps.particleVelocity = speed; ps.particleVelocityVariation = speed * 0.5
        ps.spreadingAngle = spread; ps.emittingDirection = SCNVector3(0, 1, 0); ps.acceleration = SCNVector3(0, 1.2, 0)
        ps.blendMode = .alpha; ps.isLightingEnabled = false; ps.isLocal = false; ps.emitterShape = SCNSphere(radius: radius)
        ps.particleAngularVelocity = 90; ps.particleAngularVelocityVariation = 180
        let c = CAKeyframeAnimation(keyPath: "color")
        c.values = [UIColor(hex: 0xfff4b0, alpha: 0.95), UIColor(hex: 0xffa424, alpha: 0.95), UIColor(hex: 0xe8400c, alpha: 0.8), UIColor(hex: 0x3a0c06, alpha: 0)].map { $0.cgColor }
        c.keyTimes = [0, 0.22, 0.6, 1]
        let z = CAKeyframeAnimation(keyPath: "size"); z.values = [size, size * 0.85, size * 0.4]; z.keyTimes = [0, 0.5, 1]
        ps.propertyControllers = [.color: SCNParticlePropertyController(animation: c), .size: SCNParticlePropertyController(animation: z)]
        return ps
    }

    /// Glowing bits that drift off him; they fade as they go.
    static func sparks(_ img: UIImage, _ hex: UInt32, alpha: CGFloat, size: CGFloat, life: CGFloat, speed: CGFloat, spread: CGFloat = 180, additive: Bool = true,
                       fall: Float = 0, spin: CGFloat = 0, up: Bool = false, radius: CGFloat = 0.16) -> SCNParticleSystem {
        let ps = SCNParticleSystem(); ps.particleImage = img; ps.birthRate = 0; ps.particleLifeSpan = life; ps.particleLifeSpanVariation = life * 0.3
        ps.particleSize = size; ps.particleSizeVariation = size * 0.35; ps.particleVelocity = speed; ps.particleVelocityVariation = speed * 0.6
        ps.spreadingAngle = spread; ps.emittingDirection = SCNVector3(0, up ? 1 : 0, up ? 0 : -1)
        ps.particleColor = UIColor(hex: hex, alpha: alpha); ps.blendMode = additive ? .additive : .alpha; ps.isLightingEnabled = false; ps.isLocal = false
        ps.emitterShape = SCNSphere(radius: radius)
        if fall != 0 { ps.acceleration = SCNVector3(0, fall, 0) }
        if spin != 0 { ps.particleAngularVelocity = spin; ps.particleAngularVelocityVariation = spin }
        let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 1.0; a.toValue = 0.0
        ps.propertyControllers = [.opacity: SCNParticlePropertyController(animation: a)]
        return ps
    }
}

// MARK: - Building meshes

/// Collects triangles for one geometry, in parts that each take their own material.
struct MeshKit {
    private(set) var pos: [V3] = [], nor: [V3] = [], uv: [CGPoint] = []
    private(set) var parts: [[Int32]] = [[]]
    private var part = 0
    mutating func use(_ p: Int) { while parts.count <= p { parts.append([]) }; part = p }
    @discardableResult mutating func vert(_ p: V3, _ n: V3, _ u: Float, _ v: Float) -> Int32 {
        pos.append(p); nor.append(n); uv.append(CGPoint(x: CGFloat(u), y: CGFloat(v))); return Int32(pos.count - 1)
    }
    mutating func tri(_ a: Int32, _ b: Int32, _ c: Int32) { parts[part] += [a, b, c] }

    /// A sheet through a grid of points (rows i, columns j) with both of its sides made, each lit the right way round.
    mutating func sheet(_ g: [[V3]], uv: (Int, Int) -> (Float, Float)) {
        let rows = g.count, cols = g[0].count
        var n = [[V3]](repeating: [V3](repeating: V3(0, 0, 0), count: cols), count: rows)
        for i in 0..<rows { for j in 0..<cols {
            let du = g[min(rows - 1, i + 1)][j] - g[max(0, i - 1)][j], dv = g[i][min(cols - 1, j + 1)] - g[i][max(0, j - 1)]
            let c = simd_cross(du, dv); if simd_length(c) > 1e-10 { n[i][j] = simd_normalize(c) }
        } }
        for i in stride(from: rows - 2, through: 0, by: -1) { for j in 0..<cols where n[i][j] == V3(0, 0, 0) { n[i][j] = n[i + 1][j] } }      // where the grid closes to a point
        for side in [Float(1), -1] {
            let base = Int32(pos.count)
            for i in 0..<rows { for j in 0..<cols { let t = uv(i, j); vert(g[i][j], n[i][j] * side, t.0, t.1) } }
            for i in 0..<(rows - 1) { for j in 0..<(cols - 1) {
                let a = base + Int32(i * cols + j), b = a + Int32(cols), c = a + 1, d = b + 1
                if side > 0 { tri(a, b, c); tri(b, d, c) } else { tri(a, c, b); tri(b, c, d) }
            } }
        }
    }

    /// A tube swept along `path`, `radius(t)` thick (t 0 at its start, 1 at its end). Its rings keep their turn from one to the next,
    /// or stay square to `up` if given (a loop round his neck). u runs round it, v along it (`vScale` copies of the picture).
    mutating func tube(_ path: [V3], sides: Int = 8, closed: Bool = false, up: V3? = nil, vScale: Float = 1, radius: (Float) -> Float) {
        let pts = closed ? path + [path[0]] : path
        let n = pts.count
        guard n >= 2 else { return }
        var T: [V3] = []
        for i in 0..<n {
            var a = pts[max(0, i - 1)], b = pts[min(n - 1, i + 1)]
            if closed && (i == 0 || i == n - 1) { a = path[path.count - 1]; b = path[1] }
            let d = b - a; T.append(simd_length(d) > 1e-8 ? simd_normalize(d) : V3(0, 1, 0))
        }
        var N = simd_cross(T[0], abs(T[0].y) < 0.9 ? V3(0, 1, 0) : V3(1, 0, 0))
        if let up { N = up }
        let base = Int32(pos.count), ring = Int32(sides + 1)
        var len: Float = 0
        for i in 0..<n {
            if i > 0 { len += simd_distance(pts[i], pts[i - 1]) }
            if let up { N = up }
            N = N - simd_dot(N, T[i]) * T[i]; N = simd_length(N) > 1e-6 ? simd_normalize(N) : simd_normalize(simd_cross(T[i], V3(1, 0, 0)))
            let B = simd_cross(T[i], N), t = Float(i) / Float(n - 1), r = radius(t)
            for k in 0...sides {
                let a = Float(k) / Float(sides) * 2 * .pi, d = N * cos(a) + B * sin(a)
                vert(pts[i] + d * r, d, Float(k) / Float(sides), t * vScale)
            }
        }
        for i in 0..<(n - 1) { for k in 0..<sides {
            let a = base + Int32(i) * ring + Int32(k), b = a + 1, c = a + ring, d = c + 1
            tri(a, b, c); tri(b, d, c)
        } }
        if !closed && radius(1) > 0.001 {                                    // a blunt end is closed off
            let c = vert(pts[n - 1], T[n - 1], 0.5, vScale), start = base + Int32(n - 1) * ring
            for k in 0..<Int32(sides) { tri(start + k, start + k + 1, c) }
        }
    }

    var isEmpty: Bool { pos.isEmpty }
    func geometry(_ mats: [SCNMaterial]) -> SCNGeometry {
        let src = [SCNGeometrySource(vertices: pos.map { SCNVector3($0.x, $0.y, $0.z) }), SCNGeometrySource(normals: nor.map { SCNVector3($0.x, $0.y, $0.z) }), SCNGeometrySource(textureCoordinates: uv)]
        var els: [SCNGeometryElement] = [], ms: [SCNMaterial] = []
        for (i, p) in parts.enumerated() where !p.isEmpty { els.append(SCNGeometryElement(indices: p, primitiveType: .triangles)); ms.append(mats[min(i, mats.count - 1)]) }
        let g = SCNGeometry(sources: src, elements: els); g.materials = ms; return g
    }
}

/// A smooth curve through points (Catmull-Rom), t 0...1 over all of it.
func catmull(_ p: [V3], _ t: Float) -> V3 {
    let n = p.count - 1, x = clamp(t, 0, 1) * Float(n), i = min(n - 1, Int(x)), u = x - Float(i)
    let p0 = p[max(0, i - 1)], p1 = p[i], p2 = p[i + 1], p3 = p[min(n, i + 2)]
    let u2: Float = u * u, u3: Float = u2 * u
    let a: V3 = p1 * 2
    let b: V3 = (p2 - p0) * u
    var c: V3 = p0 * 2 - p1 * 5; c += p2 * 4 - p3
    var d: V3 = p1 * 3 - p0; d += p3 - p2 * 3
    let sum: V3 = a + b + c * u2 + d * u3
    return sum * 0.5
}
/// A value read off a few (position, value) knots, straight between them.
func knots(_ k: [(Float, Float)], _ x: Float) -> Float {
    if x <= k[0].0 { return k[0].1 }
    for i in 1..<k.count where x <= k[i].0 { let t = (x - k[i - 1].0) / (k[i].0 - k[i - 1].0); return lerp(k[i - 1].1, k[i].1, t) }
    return k[k.count - 1].1
}
private func turned(_ a: Float, _ axis: V3) -> simd_quatf { simd_quatf(angle: a, axis: axis) }

// MARK: - The Angel's wing

/// An angel's wing of single feathers, in rows as on a bird: long flight feathers, and three rows of coverts over their roots that
/// make the rounded leading edge. `fold` 0 spreads it wide, 1 closes it into a narrow blade down his back; it is rebuilt only when
/// the fold changes. Its own space: x out from his spine, y up, z backwards (mapped onto his side with `s`).
final class FeatherWing {
    let node = SCNNode()
    private let s: Float, material: SCNMaterial
    private var built: Float = -1
    private struct Feather { let u: Float; let len: Float; let width: Float; let layer: Float; let lift: Float; let flight: Bool; let along: Float }
    private var feathers: [Feather] = []
    private static let open: [V3] = [V3(0, 0, 0), V3(0.25, 0.22, 0.03), V3(0.52, 0.42, 0.07), V3(0.75, 0.40, 0.11)]
    private static let shut: [V3] = [V3(0, 0, 0), V3(0.10, 0.24, 0.02), V3(0.16, 0.44, 0.04), V3(0.19, 0.38, 0.05)]

    init(side s: Float, material: SCNMaterial) {
        self.s = s; self.material = material
        let length: [(Float, Float)] = [(0, 0.40), (0.33, 0.50), (0.36, 0.53), (0.68, 0.57), (0.70, 0.62), (0.86, 0.86), (1, 0.70)]
        func row(_ n: Int, from a: Float, to b: Float, len: (Float) -> Float, width: Float, layer: Float, lift: Float, flight: Bool, step: Float = 0, along: Float = 0) {
            for k in 0..<n { let u = a + (b - a) * Float(k) / Float(max(1, n - 1)); feathers.append(Feather(u: u, len: len(u), width: width, layer: layer + step * Float(k), lift: lift, flight: flight, along: along)) }
        }
        row(5, from: 0.02, to: 0.31, len: { knots(length, $0) }, width: 0.095, layer: 0, lift: 0, flight: true, step: 0.0015)          // tertials
        row(9, from: 0.36, to: 0.68, len: { knots(length, $0) }, width: 0.088, layer: 0.008, lift: 0, flight: true, step: 0.0015)      // secondaries
        row(10, from: 0.70, to: 1.0, len: { knots(length, $0) }, width: 0.078, layer: 0.022, lift: 0, flight: true, step: 0.0016)      // primaries
        row(20, from: 0.02, to: 0.97, len: { min(0.30, knots(length, $0) * 0.46) }, width: 0.072, layer: 0.042, lift: 0.0, flight: false)      // greater coverts
        row(18, from: 0.0, to: 0.95, len: { _ in 0.15 }, width: 0.064, layer: 0.052, lift: 0.0, flight: false, along: 0.35)              // median coverts
        row(24, from: 0.0, to: 1.0, len: { _ in 0.1 }, width: 0.055, layer: 0.06, lift: -0.012, flight: false, along: 0.8)              // the little coverts that lie along the leading edge like scales
        node.castsShadow = false
        build(0)
    }
    func set(fold f: Float) { if abs(f - built) > 0.012 || (f == 0 && built != 0) || (f == 1 && built != 1) { build(f) } }

    private func build(_ f: Float) {
        built = f
        var edge: [V3] = []
        for i in 0..<4 { edge.append(FeatherWing.open[i] + (FeatherWing.shut[i] - FeatherWing.open[i]) * f) }
        let spreadAngle: [(Float, Float)] = [(0, -88), (0.33, -98), (0.36, -100), (0.68, -108), (0.70, -112), (0.80, -96), (0.90, -72), (1, -42)]
        let shutAngle: [(Float, Float)] = [(0, -92), (0.7, -97), (1, -101)]
        var mk = MeshKit()
        for ft in feathers {
            var deg = lerp(knots(spreadAngle, ft.u), knots(shutAngle, ft.u), f)
            let root0 = catmull(edge, ft.u), ahead = catmull(edge, min(1, ft.u + 0.02)) - catmull(edge, max(0, ft.u - 0.02))
            var out = V3(-ahead.y, ahead.x, 0); out = simd_length(out) > 1e-6 ? simd_normalize(out) : V3(0, 1, 0); if out.y < 0 { out = -out }
            if ft.along > 0 { let edgeDeg = atan2(ahead.y, ahead.x) * 180 / .pi - 28; deg = lerp(deg, edgeDeg, ft.along) }      // coverts on the leading edge lie along it, toward the tip
            let a = deg * .pi / 180, cup = lerp(0.14 * ft.u, 0.04, f)
            let d = simd_normalize(V3(cos(a), sin(a), cup)), w = simd_normalize(simd_cross(V3(0, 0, 1), d)), back = simd_normalize(simd_cross(d, w))
            let root = root0 + out * ft.lift + V3(0, 0, ft.layer * (1 - 0.35 * f))
            let len = ft.len * (ft.flight ? lerp(1, 0.92, f) : 1)
            var g: [[V3]] = []
            for i in 0..<4 {
                let v = Float(i) / 3
                var r: [V3] = []
                for j in 0..<3 {
                    let x = Float(j) / 2, ridge = 0.004 * (1 - abs(2 * x - 1)), curl = -0.035 * v * v
                    let p = root + d * (len * v) + w * (ft.width * (x - 0.5)) + back * (ridge + curl)
                    r.append(V3(s * p.x, p.y, -p.z))
                }
                g.append(r)
            }
            mk.sheet(g) { i, j in (Float(j) / 2, Float(i) / 3) }
        }
        node.geometry = mk.geometry([material])
    }
}

// MARK: - The Demon's wing and tail

/// A bat's wing: an arm and four long fingers of bone with skin stretched between them, scalloped between the finger tips, claws at
/// the wrist and elbow. `fold` 0 spreads it, 1 folds it up behind his shoulder like a cloak; rebuilt only when the fold changes.
final class BatWing {
    let node = SCNNode()
    private let s: Float, mats: [SCNMaterial]
    private var built: Float = -1
    init(side s: Float, skin: SCNMaterial, bone: SCNMaterial, claw: SCNMaterial) { self.s = s; mats = [skin, bone, claw]; node.castsShadow = false; build(0) }
    func set(fold f: Float) { if abs(f - built) > 0.012 || (f == 0 && built != 0) || (f == 1 && built != 1) { build(f) } }

    private func build(_ f: Float) {
        built = f
        func at(_ a: V3, _ b: V3) -> V3 { a + (b - a) * f }
        func M(_ p: V3) -> V3 { V3(s * p.x, p.y, -p.z) }
        let R = V3(0, 0, 0), E = at(V3(0.23, 0.21, 0.05), V3(0.14, 0.30, 0.04)), W = at(V3(0.46, 0.46, 0.10), V3(0.22, 0.56, 0.07))
        let reach: [(V3, V3)] = [(V3(0.42, 0.24, 0.05), V3(0.08, -0.20, 0.03)), (V3(0.62, -0.06, 0.09), V3(0.11, -0.52, 0.05)),
                                 (V3(0.50, -0.44, 0.11), V3(0.07, -0.76, 0.06)), (V3(0.20, -0.72, 0.09), V3(0.01, -0.90, 0.05))]
        let tips = reach.map { W + at($0.0, $0.1) }
        let B = at(V3(0.03, -0.50, 0.0), V3(0.03, -0.42, 0.0))
        let billow: Float = lerp(0.035, 0.012, f)
        var mk = MeshKit()
        mk.use(0)
        // the skin between the forearm and each pair of fingers: fans out from the wrist, its free edge drawn in between the tips
        let fans: [(V3, V3, Float)] = [(E, tips[0], 0.12), (tips[0], tips[1], 0.24), (tips[1], tips[2], 0.26), (tips[2], tips[3], 0.22)]
        for (a, b, sc) in fans {
            var g: [[V3]] = []
            for i in 0..<6 {
                let u = Float(i) / 5
                var r: [V3] = []
                for j in 0..<7 {
                    let v = Float(j) / 6, e0 = a + (b - a) * v, e = e0 - (e0 - W) * (sc * sin(.pi * v))
                    r.append(M(W + (e - W) * u + V3(0, 0, billow * sin(.pi * v) * sin(.pi * u))))
                }
                g.append(r)
            }
            mk.sheet(g) { i, j in (Float(j) / 6, Float(i) / 5) }
        }
        // the big inner panel: from his arm down to a line from his back to the last finger's tip, drawn up between them
        var g: [[V3]] = []
        for i in 0..<9 {
            let u = Float(i) / 8, arm = u < 0.5 ? R + (E - R) * (u * 2) : E + (W - E) * ((u - 0.5) * 2)
            let low0 = B + (tips[3] - B) * u, low = low0 + (arm - low0) * (0.2 * sin(.pi * u))
            var r: [V3] = []
            for j in 0..<6 { let v = Float(j) / 5; r.append(M(arm + (low - arm) * v + V3(0, 0, billow * sin(.pi * u) * sin(.pi * v)))) }
            g.append(r)
        }
        mk.sheet(g) { i, j in (Float(i) / 8, Float(j) / 5) }
        // the bones
        mk.use(1)
        mk.tube([R, E, W].map(M), sides: 7) { t in 0.024 - 0.01 * t }
        for tip in tips { mk.tube([W, W + (tip - W) * 0.5, tip].map(M), sides: 6) { t in 0.013 - 0.008 * t } }
        // claws: a hook at the wrist, a spur at the elbow, a point past each finger's tip
        mk.use(2)
        let hook = [W, W + V3(0.0, 0.07, -0.02), W + V3(-0.03, 0.11, -0.05)]
        mk.tube(hook.map(M), sides: 6) { t in 0.016 * (1 - t) }
        mk.tube([E, E + V3(0.02, 0.03, 0.06), E + V3(0.02, 0.02, 0.11)].map(M), sides: 6) { t in 0.013 * (1 - t) }
        for tip in tips { let d = simd_normalize(tip - W); mk.tube([tip, tip + d * 0.05].map(M), sides: 5) { t in 0.006 * (1 - t) } }
        node.geometry = mk.geometry(mats)
    }
}

/// The Demon's tail: a long whip of dark skin from the base of his spine that hangs and curls up at rest, streams out behind him
/// as he runs and swings as it goes, with a glowing spade at its tip. The tube is rebuilt every frame; it lives on his pelvis.
final class DemonTail {
    let node = SCNNode()
    private let spade = SCNNode(), skin: SCNMaterial
    private var run: Float = 0
    private static let base = V3(0, 1.0, -0.115)
    init(skin: SCNMaterial, tip: SCNMaterial) {
        self.skin = skin
        node.castsShadow = false
        let p = UIBezierPath(); p.flatness = 0.002
        p.move(to: CGPoint(x: 0, y: 0.125))
        p.addQuadCurve(to: CGPoint(x: 0.058, y: 0.024), controlPoint: CGPoint(x: 0.058, y: 0.08))
        p.addQuadCurve(to: CGPoint(x: 0, y: 0.028), controlPoint: CGPoint(x: 0.034, y: -0.012))
        p.addQuadCurve(to: CGPoint(x: -0.058, y: 0.024), controlPoint: CGPoint(x: -0.034, y: -0.012))
        p.addQuadCurve(to: CGPoint(x: 0, y: 0.125), controlPoint: CGPoint(x: -0.058, y: 0.08))
        p.close()
        let sh = SCNShape(path: p, extrusionDepth: 0.014); sh.chamferRadius = 0.005; sh.chamferMode = .both; sh.materials = [tip]
        let sn = SCNNode(geometry: sh); sn.simdPosition = V3(0, -0.02, 0); sn.castsShadow = false; spade.addChildNode(sn)
        node.addChildNode(spade)
    }
    func step(_ g: GearFrame) {
        run += ((g.running && !g.menu ? 1 : 0) - run) * min(1, g.dt * 4)
        let n = 20, seg: Float = 0.05
        var p = DemonTail.base, pts = [p], dir = V3(0, -1, 0)
        for i in 1..<n {
            let k = Float(i) / Float(n - 1)
            let restPitch = -1.2 + 2.0 * k * k, runPitch = -0.5 + 0.55 * k + 0.16 * sin(g.t * 7 - Float(i) * 0.5) * k
            let restYaw = 0.45 * sin(g.t * 1.3 - Float(i) * 0.22) * k, runYaw = 0.3 * sin(g.t * 5.5 - Float(i) * 0.42) * k
            let pitch = lerp(restPitch, runPitch, run), yaw = lerp(restYaw, runYaw, run)
            dir = V3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
            p += dir * seg; pts.append(p)
        }
        var mk = MeshKit()
        mk.tube(pts, sides: 8) { t in 0.026 - 0.018 * t }
        node.geometry = mk.geometry([skin])
        spade.simdPosition = p
        spade.simdOrientation = simd_quatf(from: V3(0, 1, 0), to: simd_normalize(dir))
    }
}

// MARK: - The three sets

extension Dresser {
    /// ANGEL - a halo of gold light that floats and turns over him, great white wings of real feathers (gold at their tips) that
    /// fold down his back while he runs, open as he jumps and beat as he rises, and gold motes, sparkles and feathers drifting behind.
    func angel() {
        let h = onHead(.angel, top + 0.1)
        let halo = SCNNode(); halo.simdEulerAngles = V3(-0.22, 0, 0); h.addChildNode(halo)
        let ring = SCNTorus(ringRadius: 0.15, pipeRadius: 0.0105); ring.ringSegmentCount = 48; ring.pipeSegmentCount = 8
        let gm = Regalia.gold(rough: 0.2); gm.emission.contents = UIColor(hex: 0xffd86a); gm.emission.intensity = 1.1
        ring.materials = [gm]; let rn = SCNNode(geometry: ring); rn.castsShadow = false; halo.addChildNode(rn)
        let glow = SCNPlane(width: 0.52, height: 0.52)
        let lm = Art.material(Art.haloGlow, lighting: .constant); lm.blendMode = .add; lm.writesToDepthBuffer = false; lm.isDoubleSided = true
        glow.materials = [lm]; let gn = SCNNode(geometry: glow); gn.simdEulerAngles = V3(-.pi / 2, 0, 0); gn.castsShadow = false; halo.addChildNode(gn)
        let motes = SCNNode(); halo.addChildNode(motes)
        for k in 0..<8 {
            let a = Float(k) / 8 * 2 * .pi, d = SCNSphere(radius: 0.007); d.segmentCount = 6
            d.materials = [Regalia.plain(0xffffff, glow: 0xfff3c0, glowK: 2.5)]
            let dn = SCNNode(geometry: d); dn.simdPosition = V3(cos(a) * 0.15, 0.012 * sin(a * 3), sin(a) * 0.15); motes.addChildNode(dn)
        }
        motes.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 4)))
        halo.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.018, z: 0, duration: 1.1), .moveBy(x: 0, y: -0.018, z: 0, duration: 1.1)])))

        let back = onBone(.angel, rig.spine)
        let fm = Regalia.textured(Art.plume, glow: Art.plume, glowK: 0.09, rough: 0.95); fm.diffuse.intensity = 0.86; Regalia.cutOut(fm)
        var wings: [(FeatherWing, Float)] = []
        for s in [Float(1), -1] {
            let w = FeatherWing(side: s, material: fm); w.node.simdPosition = V3(s * 0.065, 1.40, -0.15); back.addChildNode(w.node); wings.append((w, s))
        }
        var fold: Float = 0, flap: Float = 0, sweep: Float = 0.1
        tick(.angel) { g in
            let want: Float = g.menu ? 0 : g.running ? (g.grounded ? 0.86 : 0.3) : 0.12
            fold += (want - fold) * min(1, g.dt * 7)
            let beat: Float = g.menu ? 0.07 * sin(g.t * 1.7) : !g.grounded ? (g.vy > 1 ? 0.32 * sin(g.t * 10) : -0.1) : 0.04 * sin(g.t * 4)
            flap += (beat - flap) * min(1, g.dt * 12)
            sweep += ((g.running && g.grounded ? 0.32 : 0.12) - sweep) * min(1, g.dt * 6)
            for (w, s) in wings { w.set(fold: fold); w.node.simdOrientation = turned(s * sweep, V3(0, 1, 0)) * turned(s * flap, V3(0, 0, 1)) }
        }

        let waist = V3(0, 0.95, -0.25), shoulders = V3(0, 1.4, -0.3)
        emit(.angel, Regalia.sparks(Art.dot, 0xfff1c8, alpha: 0.5, size: 0.05, life: 0.9, speed: 0.25, radius: 0.3), 50, nil, waist)
        emit(.angel, Regalia.sparks(Art.plumeSmall, 0xffffff, alpha: 0.95, size: 0.13, life: 2.2, speed: 0.6, spread: 120, additive: false, fall: -0.45, spin: 90), 7, nil, shoulders)
        emit(.angel, Regalia.sparks(Art.star, 0xffe27a, alpha: 0.6, size: 0.08, life: 1.0, speed: 0.5, radius: 0.35), 18, nil, waist)
    }

    /// DEMON - great curved horns of black and blood red, ridged and burning at their tips, bat wings with glowing veins that fold
    /// round his shoulders as he runs and spread as he leaps, a long tail with a spade that swings behind him, fire in both hands,
    /// and flame, embers and smoke left where he ran.
    func demon() {
        let h = onHead(.demon, top - 0.065)
        var hm = MeshKit()
        for s in [Float(1), -1] {
            let ctl = [V3(0.062, -0.03, 0.05), V3(0.085, 0.05, 0.045), V3(0.13, 0.115, 0.01), V3(0.19, 0.15, -0.05), V3(0.245, 0.18, -0.07), V3(0.275, 0.25, -0.04), V3(0.27, 0.31, 0.01)]
            let path = (0...40).map { i -> V3 in let p = catmull(ctl, Float(i) / 40); return V3(s * p.x, p.y, p.z) }
            hm.tube(path, sides: 12) { t in (0.042 * pow(1 - t, 0.85) + 0.0025) * (1 + 0.13 * sin(t * .pi * 2 * 8) * (1 - t)) }
        }
        let horn = Regalia.textured(Art.hornSkin, glow: Art.hornGlow, glowK: 1.6, rough: 0.42, metal: 0.05)
        let hn = SCNNode(geometry: hm.geometry([horn])); hn.castsShadow = false; h.addChildNode(hn)

        let back = onBone(.demon, rig.spine)
        let skin = Regalia.textured(Art.membrane, glow: Art.membraneGlow, glowK: 0.9, rough: 0.62)
        let bone = Regalia.plain(0x1e0707, rough: 0.45), claw = Regalia.plain(0x2a0a04, rough: 0.3, glow: 0xff5a14, glowK: 1.2)
        var wings: [(BatWing, Float)] = []
        for s in [Float(1), -1] {
            let w = BatWing(side: s, skin: skin, bone: bone, claw: claw); w.node.simdPosition = V3(s * 0.07, 1.40, -0.14); back.addChildNode(w.node); wings.append((w, s))
        }
        let hips = onBone(.demon, rig.pelvis)
        let tail = DemonTail(skin: Regalia.textured(Art.hornSkin, rough: 0.5), tip: Regalia.plain(0x4a0806, rough: 0.35, glow: 0xff4a12, glowK: 0.9))
        hips.addChildNode(tail.node)
        var fold: Float = 0, flap: Float = 0, sweep: Float = 0.15
        tick(.demon) { g in
            let want: Float = g.menu ? 0 : g.running ? (g.grounded ? 0.88 : 0.25) : 0.15
            fold += (want - fold) * min(1, g.dt * 7)
            let beat: Float = g.menu ? 0.1 * sin(g.t * 2.1) : !g.grounded ? (g.vy > 1 ? 0.4 * sin(g.t * 11) : -0.12) : 0.05 * sin(g.t * 5)
            flap += (beat - flap) * min(1, g.dt * 12)
            sweep += ((g.running && g.grounded ? 0.3 : 0.16) - sweep) * min(1, g.dt * 6)
            for (w, s) in wings { w.set(fold: fold); w.node.simdOrientation = turned(s * sweep, V3(0, 1, 0)) * turned(s * flap, V3(0, 0, 1)) }
            tail.step(g)
        }

        for (s, el) in [(Float(1), rig.elL), (-1, rig.elR)] {                // fire in his hands
            let hand = onBone(.demon, el)
            emit(.demon, Regalia.fire(size: 0.11, life: 0.4, speed: 0.6, radius: 0.035), 60, hand, V3(s * 0.195, 0.8, 0.02))
            emit(.demon, Regalia.sparks(Art.dot, 0xffb040, alpha: 0.8, size: 0.025, life: 0.7, speed: 0.9, spread: 50, up: true, radius: 0.04), 14, hand, V3(s * 0.195, 0.82, 0.02))
        }
        let waist = V3(0, 0.95, -0.25), heels = V3(0, 0.12, -0.15)
        emit(.demon, Regalia.fire(size: 0.2, life: 0.45, speed: 0.8, radius: 0.14), 90, nil, heels)
        emit(.demon, Regalia.sparks(Art.dot, 0xff8a2a, alpha: 0.8, size: 0.04, life: 1.2, speed: 1.3, spread: 60, up: true, radius: 0.3), 40, nil, waist)
        emit(.demon, Regalia.sparks(Art.dot, 0x1e0e0e, alpha: 0.35, size: 0.55, life: 1.0, speed: 0.5, additive: false, up: true), 14, nil, heels)
    }

    /// KING BRUCE - an imperial crown (gold band set with rubies, sapphires and emeralds between rows of pearls, crosses and
    /// fleurs-de-lis, two pearled arches over crimson velvet, the orb and cross on top, ermine round its rim), his sunglasses, a long
    /// velvet mantle edged with ermine and gold braid with his crest on the back, an ermine collar, a gold chain with his medal, a
    /// sceptre in his right hand, and gold coins, gold glitter and rose petals behind.
    func king() {
        let h = onHead(.king, top - 0.035)
        let crown = Dresser.crown(); crown.simdPosition = V3(0, 0, 0.014); crown.simdEulerAngles = V3(-0.07, 0, 0); h.addChildNode(crown)

        let mantle = Regalia.textured(Art.mantle, rough: 0.9); mantle.isDoubleSided = true
        cloak(.king, Cloth(top: 0.36, bottom: 0.84, length: 1.12, rows: 14, material: mantle))

        let chest = onBone(.king, rig.spine)
        // the ermine collar, round the base of his neck and over the top of the cape
        var cm = MeshKit()
        let loop = (0..<32).map { i -> V3 in
            let a = Float(i) / 32 * 2 * .pi, sa = sin(a), ca = cos(a)
            return V3(0.185 * sa, 1.535 + 0.055 * sa * sa, -0.025 + (ca > 0 ? 0.13 : 0.155) * ca)
        }
        cm.tube(loop, sides: 10, closed: true, up: V3(0, 1, 0), vScale: 7) { _ in 0.043 }
        let fur = Regalia.textured(Art.ermine, rough: 1, repeatU: 1, repeatV: 1)
        fur.diffuse.wrapS = .repeat; fur.diffuse.wrapT = .repeat
        let collar = SCNNode(geometry: cm.geometry([fur])); collar.castsShadow = false; chest.addChildNode(collar)
        // the chain of office down his chest, and his medal at its foot
        chest.addChildNode(Dresser.chain())

        let hand = onBone(.king, rig.elR)
        let sceptre = Dresser.sceptre(); sceptre.simdPosition = V3(-0.195, 0.80, 0.015)
        sceptre.simdOrientation = simd_quatf(from: V3(0, 1, 0), to: simd_normalize(V3(-0.08, 0.55, 0.83)))
        hand.addChildNode(sceptre)

        let waist = V3(0, 0.95, -0.25), shoulders = V3(0, 1.4, -0.3)
        emit(.king, Regalia.sparks(Art.coin, 0xffffff, alpha: 1, size: 0.13, life: 1.3, speed: 1.2, spread: 70, additive: false, fall: -4, spin: 300, up: true), 6, nil, waist)
        emit(.king, Regalia.sparks(Art.star, 0xffd23f, alpha: 0.7, size: 0.07, life: 0.9, speed: 0.5, radius: 0.35), 26, nil, waist)
        emit(.king, Regalia.sparks(Art.petal, 0xffffff, alpha: 1, size: 0.07, life: 2.0, speed: 0.8, spread: 120, additive: false, fall: -0.7, spin: 160), 9, nil, shoulders)
    }

    /// The imperial crown, as one flattened node (a few draw calls): its centre is the middle of the band.
    static func crown() -> SCNNode {
        let c = SCNNode()
        let gold = Regalia.gold(), velvet = Regalia.plain(0x8a0c1c, rough: 0.95, glow: 0x2a0006, glowK: 1), pearl = Regalia.pearl()
        let fur = Regalia.textured(Art.ermine, rough: 1, repeatU: 6, repeatV: 1)
        let ruby = Regalia.gem(0xe0103a), sapphire = Regalia.gem(0x1a4ae8), emerald = Regalia.gem(0x10b860)
        @discardableResult func put(_ g: SCNGeometry, _ m: SCNMaterial, _ p: V3, turn a: Float = 0, scale: V3 = V3(1, 1, 1)) -> SCNNode {
            g.materials = [m]; let n = SCNNode(geometry: g); n.simdPosition = p; n.simdOrientation = turned(a, V3(0, 1, 0)); n.simdScale = scale; c.addChildNode(n); return n
        }
        func round(_ r: Float, _ a: Float, _ y: Float) -> V3 { V3(sin(a) * r, y, cos(a) * r) }
        let band = SCNTube(innerRadius: 0.127, outerRadius: 0.137, height: 0.05); band.radialSegmentCount = 48
        put(band, gold, V3(0, 0, 0))
        let rim = SCNTorus(ringRadius: 0.137, pipeRadius: 0.019); rim.ringSegmentCount = 48; rim.pipeSegmentCount = 10
        put(rim, fur, V3(0, -0.031, 0), scale: V3(1, 0.8, 1))
        for k in 0..<40 { let a = Float(k) / 40 * 2 * .pi; let p = SCNSphere(radius: 0.0052); p.segmentCount = 8; put(p, pearl, round(0.139, a, 0.022)) }
        for k in 0..<8 {                                                      // the jewels round the band, in their settings
            let a = Float(k) / 8 * 2 * .pi, big = k == 0
            let g = SCNSphere(radius: big ? 0.017 : 0.0125); g.segmentCount = 10
            put(g, k == 0 ? ruby : (k % 2 == 1 ? sapphire : (k == 4 ? ruby : emerald)), round(0.139, a, -0.002), turn: a, scale: V3(1, 1.3, 0.5))
            let st = SCNTorus(ringRadius: big ? 0.019 : 0.0145, pipeRadius: 0.0028); st.ringSegmentCount = 18; st.pipeSegmentCount = 5
            let sn = put(st, gold, round(0.1395, a, -0.002), turn: a); sn.simdOrientation = turned(a, V3(0, 1, 0)) * turned(.pi / 2, V3(1, 0, 0))
        }
        for k in 0..<8 {                                                      // crosses on the four quarters, fleurs-de-lis between
            let a = Float(k) / 8 * 2 * .pi
            if k % 2 == 0 {
                let x = SCNShape(path: Dresser.crossPattee(0.027), extrusionDepth: 0.009); x.chamferRadius = 0.0022; x.chamferMode = .both
                put(x, gold, round(0.133, a, 0.052), turn: a)
                let gm = SCNSphere(radius: 0.0062); gm.segmentCount = 8; put(gm, k == 0 || k == 4 ? sapphire : ruby, round(0.1395, a, 0.052))
            } else {
                for (i, part) in Dresser.fleur().enumerated() {
                    let sh = SCNShape(path: part, extrusionDepth: i == 3 ? 0.012 : 0.008); sh.chamferRadius = 0.0018; sh.chamferMode = .both
                    put(sh, gold, round(0.133, a, 0.024), turn: a)
                }
            }
        }
        var am = MeshKit()                                                    // two arches over the top, pearled, dipping where they cross
        let arch: [(Float, Float)] = [(0.137, 0.07), (0.133, 0.115), (0.113, 0.152), (0.072, 0.171), (0.032, 0.164), (0.0, 0.15)]
        for k in 0..<4 {
            let a = Float(k) / 4 * 2 * .pi
            let ctl = arch.map { round($0.0, a, $0.1) }, path = (0...18).map { catmull(ctl, Float($0) / 18) }
            am.tube(path, sides: 8) { _ in 0.0075 }
            for i in 1...6 {
                let t = Float(i) / 7, p = catmull(ctl, t), d = catmull(ctl, t + 0.02) - catmull(ctl, t - 0.02)
                let radial = V3(sin(a), 0, cos(a)), dr = simd_dot(d, radial), out = simd_normalize(radial * d.y - V3(0, 1, 0) * dr)
                let pe = SCNSphere(radius: 0.0062); pe.segmentCount = 8; put(pe, pearl, p + out * 0.011)
            }
        }
        let an = SCNNode(geometry: am.geometry([gold])); c.addChildNode(an)
        let cap = SCNSphere(radius: 0.124); cap.segmentCount = 28; put(cap, velvet, V3(0, 0.022, 0), scale: V3(1, 0.95, 1))
        let orb = SCNSphere(radius: 0.022); orb.segmentCount = 16; put(orb, gold, V3(0, 0.172, 0))
        let girdle = SCNTorus(ringRadius: 0.022, pipeRadius: 0.0035); girdle.ringSegmentCount = 20; put(girdle, gold, V3(0, 0.172, 0))
        let x = SCNShape(path: Dresser.crossPattee(0.02), extrusionDepth: 0.008); x.chamferRadius = 0.002; x.chamferMode = .both
        put(x, gold, V3(0, 0.212, 0))
        let gm = SCNSphere(radius: 0.0055); gm.segmentCount = 8; put(gm, ruby, V3(0, 0.212, 0.006))
        let flat = TrueMesh.merged(c); flat.castsShadow = false
        return flat
    }
    /// A cross pattée (arms flaring out to their ends), `r` from its centre to the end of an arm, in the XY plane.
    static func crossPattee(_ r: Float) -> UIBezierPath {
        let a = CGFloat(r) * 0.17, b = CGFloat(r) * 0.5, l = CGFloat(r)
        let arm: [CGPoint] = [CGPoint(x: -a, y: a), CGPoint(x: -b, y: l), CGPoint(x: b, y: l), CGPoint(x: a, y: a)]
        let p = UIBezierPath(); p.flatness = 0.001
        for k in 0..<4 {
            let ang = -CGFloat(k) * .pi / 2, c = cos(ang), s = sin(ang)
            for (i, q) in arm.enumerated() {
                let pt = CGPoint(x: q.x * c - q.y * s, y: q.x * s + q.y * c)
                if k == 0 && i == 0 { p.move(to: pt) } else if i > 0 { p.addLine(to: pt) }
            }
        }
        p.close(); return p
    }
    /// A fleur-de-lis standing on its base (y 0), about 5 cm tall: its three petals, and the band that ties them.
    static func fleur() -> [UIBezierPath] {
        let mid = UIBezierPath(); mid.flatness = 0.001
        mid.move(to: CGPoint(x: 0, y: 0.056)); mid.addQuadCurve(to: CGPoint(x: 0.0075, y: 0.012), controlPoint: CGPoint(x: 0.017, y: 0.03))
        mid.addLine(to: CGPoint(x: -0.0075, y: 0.012)); mid.addQuadCurve(to: CGPoint(x: 0, y: 0.056), controlPoint: CGPoint(x: -0.017, y: 0.03)); mid.close()
        func side(_ s: CGFloat) -> UIBezierPath {
            let p = UIBezierPath(); p.flatness = 0.001
            p.move(to: CGPoint(x: s * 0.004, y: 0.016))
            p.addQuadCurve(to: CGPoint(x: s * 0.025, y: 0.038), controlPoint: CGPoint(x: s * 0.03, y: 0.016))
            p.addQuadCurve(to: CGPoint(x: s * 0.016, y: 0.016), controlPoint: CGPoint(x: s * 0.012, y: 0.03))
            p.addQuadCurve(to: CGPoint(x: s * 0.006, y: 0.004), controlPoint: CGPoint(x: s * 0.016, y: 0.006))
            p.close(); return p
        }
        let tie = UIBezierPath(roundedRect: CGRect(x: -0.014, y: 0.009, width: 0.028, height: 0.007), cornerRadius: 0.002)
        let foot = UIBezierPath(); foot.move(to: CGPoint(x: -0.006, y: 0.0)); foot.addLine(to: CGPoint(x: 0.006, y: 0)); foot.addLine(to: CGPoint(x: 0.003, y: 0.01)); foot.addLine(to: CGPoint(x: -0.003, y: 0.01)); foot.close()
        return [mid, side(1), side(-1), tie, foot]
    }
    /// His chain of office: gold links lying on his chest from shoulder to shoulder, his medal hanging at the foot of the V.
    static func chain() -> SCNNode {
        let c = SCNNode(), gold = Regalia.gold(rough: 0.22)
        let front: [(Float, Float)] = [(1.25, 0.118), (1.30, 0.127), (1.35, 0.132), (1.40, 0.124), (1.45, 0.106), (1.51, 0.082), (1.55, 0.07), (1.58, 0.05)]
        func on(_ x: Float, _ y: Float) -> V3 { V3(x, y, knots(front, y) * sqrt(max(0.2, 1 - (x / 0.27) * (x / 0.27))) + 0.017) }
        let n = 30
        var pts: [V3] = []
        for i in 0...n { let t = Float(i) / Float(n) * 2 - 1; pts.append(on(0.14 * t * (0.75 + 0.25 * t * t), 1.31 + 0.25 * t * t)) }
        for i in 0...n {
            let p = pts[i], d = simd_normalize(pts[min(n, i + 1)] - pts[max(0, i - 1)])
            let l = SCNTorus(ringRadius: 0.0095, pipeRadius: 0.0028); l.ringSegmentCount = 12; l.pipeSegmentCount = 5; l.materials = [gold]
            let ln = SCNNode(geometry: l); ln.simdPosition = p
            ln.simdOrientation = simd_quatf(from: V3(1, 0, 0), to: d) * turned(i % 2 == 0 ? 0 : .pi / 2, V3(1, 0, 0))
            c.addChildNode(ln)
        }
        let flat = TrueMesh.merged(c); flat.castsShadow = false
        let medal = SCNCylinder(radius: 0.048, height: 0.01); medal.radialSegmentCount = 32
        let face = Regalia.textured(Art.royalMedal, rough: 0.3, metal: 0.85); face.emission.contents = UIColor(hex: 0x3a2800); face.emission.intensity = 0.6
        medal.materials = [gold, face, gold]
        let mn = SCNNode(geometry: medal); mn.simdPosition = on(0, 1.255) + V3(0, 0, 0.004); mn.simdEulerAngles = V3(.pi / 2 - 0.12, 0, 0); mn.castsShadow = false
        let bail = SCNTorus(ringRadius: 0.009, pipeRadius: 0.0032); bail.materials = [gold]
        let bn = SCNNode(geometry: bail); bn.simdPosition = on(0, 1.305); bn.simdEulerAngles = V3(0, .pi / 2, 0)
        let all = SCNNode(); all.addChildNode(flat); all.addChildNode(mn); all.addChildNode(bn)
        return all
    }
    /// The sceptre: a gold rod with knops along it, a sapphire orb in a cage of gold at its head under a little cross, a gold ball at its foot.
    /// Its axis is +y, held at its middle.
    static func sceptre() -> SCNNode {
        let c = SCNNode(), gold = Regalia.gold(rough: 0.2)
        func put(_ g: SCNGeometry, _ m: SCNMaterial, _ y: Float, scale: V3 = V3(1, 1, 1)) { g.materials = [m]; let n = SCNNode(geometry: g); n.simdPosition = V3(0, y, 0); n.simdScale = scale; c.addChildNode(n) }
        let rod = SCNCylinder(radius: 0.0085, height: 0.5); rod.radialSegmentCount = 10; put(rod, gold, 0.13)
        for y in [Float(-0.04), 0.06, 0.24, 0.34] { let k = SCNSphere(radius: 0.015); k.segmentCount = 10; put(k, gold, y, scale: V3(1, 0.6, 1)) }
        let foot = SCNSphere(radius: 0.017); foot.segmentCount = 10; put(foot, gold, -0.125)
        let collar = SCNCone(topRadius: 0.026, bottomRadius: 0.009, height: 0.04); collar.radialSegmentCount = 14; put(collar, gold, 0.39)
        let orb = SCNSphere(radius: 0.032); orb.segmentCount = 18; put(orb, Regalia.gem(0x1a52f0), 0.435)
        for a in [Float(0), .pi / 2] {
            let r = SCNTorus(ringRadius: 0.033, pipeRadius: 0.0035); r.ringSegmentCount = 24; r.pipeSegmentCount = 5; r.materials = [gold]
            let n = SCNNode(geometry: r); n.simdPosition = V3(0, 0.435, 0); n.simdOrientation = turned(a, V3(0, 1, 0)) * turned(.pi / 2, V3(1, 0, 0)); c.addChildNode(n)
        }
        let x = SCNShape(path: Dresser.crossPattee(0.022), extrusionDepth: 0.008); x.chamferRadius = 0.002; x.chamferMode = .both; put(x, gold, 0.49)
        let gem = SCNSphere(radius: 0.006); gem.segmentCount = 8; gem.materials = [Regalia.gem(0xe0103a)]
        let gn = SCNNode(geometry: gem); gn.simdPosition = V3(0, 0.49, 0.006); c.addChildNode(gn)
        let flat = TrueMesh.merged(c); flat.castsShadow = false
        return flat
    }
}

// MARK: - Pictures

extension Art {
    /// A little random number source, the same every time, for painting.
    private struct Dice { var s: UInt64; mutating func next() -> CGFloat { s = s &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((s >> 33) % 100000) / 100000 } }

    /// One white feather on a clear card, its quill at the top and its tip at the bottom: barbs, a pale shaft, a couple of splits
    /// in the vane, and the end of it touched with gold.
    static let plume: UIImage = feather(64, 256, gold: true)
    static let plumeSmall: UIImage = feather(32, 96, gold: false)
    private static func feather(_ W: Int, _ H: Int, gold: Bool) -> UIImage {
        image(W, H, opaque: false) { g, w, h in
            let cx = w * 0.5
            func half(_ t: CGFloat) -> CGFloat {                             // narrow at the quill, full by a quarter of the way, a rounded tip
                if t < 0.06 { return w * 0.045 }
                let k = (t - 0.06) / 0.94, rise = min(1, k / 0.28), body = 0.05 + 0.40 * sin(rise * .pi / 2)
                let end = k > 0.72 ? sqrt(max(0, 1 - pow((k - 0.72) / 0.28, 2))) : 1
                return w * body * (0.35 + 0.65 * end) * (k > 0.995 ? 0 : 1)
            }
            let path = UIBezierPath()
            path.move(to: CGPoint(x: cx, y: 0))
            for i in 0...40 { let t = CGFloat(i) / 40; path.addLine(to: CGPoint(x: cx + half(t), y: t * (h - 2))) }
            for i in stride(from: 40, through: 0, by: -1) { let t = CGFloat(i) / 40; path.addLine(to: CGPoint(x: cx - half(t) * 0.8, y: t * (h - 2))) }
            path.close()
            g.saveGState(); g.addPath(path.cgPath); g.clip()
            let cs = CGColorSpaceCreateDeviceRGB()
            let tipCol = gold ? UIColor(hex: 0xf8e6b0) : UIColor(hex: 0xffffff)
            if let grad = CGGradient(colorsSpace: cs, colors: [UIColor(hex: 0xece4d6).cgColor, UIColor.white.cgColor, UIColor.white.cgColor, tipCol.cgColor] as CFArray, locations: [0, 0.3, 0.8, 1]) {
                g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [])
            }
            g.setFillColor(UIColor(hex: 0xb8b0a8, alpha: 0.22).cgColor); g.fill(CGRect(x: 0, y: 0, width: cx, height: h))      // the inner vane a shade darker
            g.setStrokeColor(UIColor(white: 0.62, alpha: 0.22).cgColor); g.setLineWidth(max(1, w / 48))
            var y = h * 0.1
            while y < h { g.move(to: CGPoint(x: cx, y: y)); g.addLine(to: CGPoint(x: cx + w * 0.5, y: y + w * 0.42)); g.move(to: CGPoint(x: cx, y: y)); g.addLine(to: CGPoint(x: cx - w * 0.5, y: y + w * 0.42)); y += max(3, h / 52) }
            g.strokePath()
            if gold {                                                         // light catching the edge of the tip
                g.setStrokeColor(UIColor(hex: 0xe8c060, alpha: 0.45).cgColor); g.setLineWidth(2.5); g.clip(to: CGRect(x: 0, y: h * 0.78, width: w, height: h * 0.22))
                g.addPath(path.cgPath); g.strokePath()
            }
            g.restoreGState()
            g.setStrokeColor(UIColor(hex: 0xd8cdb8).cgColor); g.setLineWidth(max(1.2, w / 26)); g.setLineCap(.round)
            g.move(to: CGPoint(x: cx, y: 1)); g.addLine(to: CGPoint(x: cx + 0.5, y: h * 0.95)); g.strokePath()
            g.setBlendMode(.clear)                                            // two splits in the vane
            for (t, side) in [(CGFloat(0.5), CGFloat(1)), (0.68, -0.8)] {
                let yy = t * h, x0 = cx + side * half(t) * 1.05
                g.move(to: CGPoint(x: x0, y: yy)); g.addLine(to: CGPoint(x: cx + side * half(t) * 0.45, y: yy + w * 0.2)); g.addLine(to: CGPoint(x: x0, y: yy + w * 0.06)); g.fillPath()
            }
            g.setBlendMode(.normal)
        }
    }

    /// A ring of soft gold light, for under the halo.
    static let haloGlow: UIImage = image(128, 128, opaque: false) { g, w, h in
        let c = CGPoint(x: w / 2, y: h / 2), gold = UIColor(hex: 0xffd86a)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [gold.withAlphaComponent(0).cgColor, gold.withAlphaComponent(0.35).cgColor, UIColor(hex: 0xfff6d8).cgColor, gold.withAlphaComponent(0.35).cgColor, gold.withAlphaComponent(0).cgColor] as CFArray, locations: [0.38, 0.52, 0.58, 0.66, 0.92]) {
            g.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: w / 2, options: [])
        }
    }

    /// The Demon's horn, from root (top of the picture) to tip: black, darkening to blood red, rings worn into it.
    static let hornSkin: UIImage = image(32, 256) { g, w, h in
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0x120a0a).cgColor, UIColor(hex: 0x1e0909).cgColor, UIColor(hex: 0x4a0d08).cgColor, UIColor(hex: 0x8a1c08).cgColor] as CFArray, locations: [0, 0.45, 0.8, 1]) {
            g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        }
        for k in 0..<16 { let y = h * CGFloat(k) / 16; g.setFillColor(UIColor(white: 0, alpha: 0.35).cgColor); g.fill(CGRect(x: 0, y: y, width: w, height: 3)) }
        var d = Dice(s: 7)
        g.setStrokeColor(UIColor(white: 1, alpha: 0.06).cgColor); g.setLineWidth(1)
        for _ in 0..<40 { let x = d.next() * w, y = d.next() * h; g.move(to: CGPoint(x: x, y: y)); g.addLine(to: CGPoint(x: x + (d.next() - 0.5) * 3, y: y + 6 + d.next() * 14)) }
        g.strokePath()
    }
    /// The horn's glow: nothing at the root, cracks of fire up the last third, and the tip burning.
    static let hornGlow: UIImage = image(32, 256) { g, w, h in
        g.setFillColor(UIColor.black.cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        var d = Dice(s: 11)
        g.setStrokeColor(UIColor(hex: 0xff4a10).cgColor); g.setLineWidth(1.4)
        for _ in 0..<7 {
            var x = d.next() * w, y = h * (0.55 + d.next() * 0.15)
            g.move(to: CGPoint(x: x, y: y))
            while y < h { x += (d.next() - 0.5) * 5; y += 5 + d.next() * 6; g.addLine(to: CGPoint(x: x, y: y)) }
        }
        g.strokePath()
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0xff3a08, alpha: 0).cgColor, UIColor(hex: 0xff5a10).cgColor, UIColor(hex: 0xffc050).cgColor] as CFArray, locations: [0, 0.6, 1]) {
            g.drawLinearGradient(grad, start: CGPoint(x: 0, y: h * 0.84), end: CGPoint(x: 0, y: h), options: [])
        }
    }

    private static func veins(_ g: CGContext, _ w: CGFloat, _ h: CGFloat, _ col: UIColor, _ width: CGFloat) {
        var d = Dice(s: 3)
        g.setStrokeColor(col.cgColor); g.setLineCap(.round)
        for k in 0..<5 {
            var x = w * (0.12 + 0.19 * CGFloat(k)), y: CGFloat = 0
            g.setLineWidth(width)
            g.move(to: CGPoint(x: x, y: y))
            while y < h {
                x += (d.next() - 0.5) * 9; y += 10 + d.next() * 12; g.addLine(to: CGPoint(x: x, y: y))
                if d.next() < 0.22 {                                           // a branch
                    let bx = x, by = y; g.strokePath(); g.setLineWidth(width * 0.6)
                    g.move(to: CGPoint(x: bx, y: by)); var cx = bx, cy = by
                    for _ in 0..<4 { cx += (d.next() - 0.3) * 14 * (k < 2 ? -1 : 1); cy += 8 + d.next() * 8; g.addLine(to: CGPoint(x: cx, y: cy)) }
                    g.strokePath(); g.setLineWidth(width); g.move(to: CGPoint(x: x, y: y))
                }
            }
            g.strokePath()
        }
    }
    /// Bat-wing skin, from the wrist (top) to the free edge (bottom): dark red, thinner and redder in the middle, darker along the
    /// bones at its sides, with veins running out through it.
    static let membrane: UIImage = image(128, 256) { g, w, h in
        let cs = CGColorSpaceCreateDeviceRGB()
        if let grad = CGGradient(colorsSpace: cs, colors: [UIColor(hex: 0x2a0406).cgColor, UIColor(hex: 0x5e0a0e).cgColor, UIColor(hex: 0x4a070a).cgColor, UIColor(hex: 0x1c0204).cgColor] as CFArray, locations: [0, 0.4, 0.85, 1]) {
            g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        }
        if let side = CGGradient(colorsSpace: cs, colors: [UIColor(white: 0, alpha: 0.5).cgColor, UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: 0.5).cgColor] as CFArray, locations: [0, 0.2, 0.8, 1]) {
            g.drawLinearGradient(side, start: .zero, end: CGPoint(x: w, y: 0), options: [])
        }
        veins(g, w, h, UIColor(hex: 0x1a0203, alpha: 0.75), 2.2)
    }
    /// Its glow: the veins faintly alight, and a little red coming through where the skin is thin.
    static let membraneGlow: UIImage = image(128, 256) { g, w, h in
        g.setFillColor(UIColor.black.cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0x000000).cgColor, UIColor(hex: 0x3a0604).cgColor, UIColor(hex: 0x000000).cgColor] as CFArray, locations: [0.1, 0.5, 0.95]) {
            g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        }
        veins(g, w, h, UIColor(hex: 0xff3a0e, alpha: 0.85), 1.6)
    }

    /// Ermine: white winter fur, fine hairs, and the little black tail-tips sewn in rows.
    private static func drawErmine(_ g: CGContext, _ r: CGRect, seed: UInt64, spot: CGFloat) {
        g.saveGState(); g.clip(to: r)
        g.setFillColor(UIColor(hex: 0xf6f2e8).cgColor); g.fill(r)
        var d = Dice(s: seed)
        g.setLineWidth(1); g.setLineCap(.round)
        for _ in 0..<Int(r.width * r.height / 30) {
            let x = r.minX + d.next() * r.width, y = r.minY + d.next() * r.height, a = (d.next() - 0.5) * 0.9 + .pi / 2, l = 3 + d.next() * 5
            g.setStrokeColor(UIColor(white: 0.78 + d.next() * 0.2, alpha: 0.55).cgColor)
            g.move(to: CGPoint(x: x, y: y)); g.addLine(to: CGPoint(x: x + cos(a) * l, y: y + sin(a) * l)); g.strokePath()
        }
        var row = 0
        var y = r.minY + spot * 0.8
        while y < r.maxY {
            var x = r.minX + (row % 2 == 0 ? spot * 0.6 : spot * 1.6)
            while x < r.maxX {
                g.setFillColor(UIColor(hex: 0x111111).cgColor)
                let t = UIBezierPath(); t.move(to: CGPoint(x: x, y: y - spot * 0.28)); t.addQuadCurve(to: CGPoint(x: x, y: y + spot * 0.42), controlPoint: CGPoint(x: x + spot * 0.3, y: y + spot * 0.05))
                t.addQuadCurve(to: CGPoint(x: x, y: y - spot * 0.28), controlPoint: CGPoint(x: x - spot * 0.3, y: y + spot * 0.05)); g.addPath(t.cgPath); g.fillPath()
                for k in -1...1 { g.setStrokeColor(UIColor(hex: 0x111111, alpha: 0.8).cgColor); g.setLineWidth(1.2); g.move(to: CGPoint(x: x, y: y + spot * 0.3)); g.addLine(to: CGPoint(x: x + CGFloat(k) * spot * 0.16, y: y + spot * 0.62)); g.strokePath() }
                x += spot * 2
            }
            y += spot * 1.3; row += 1
        }
        g.restoreGState()
    }
    static let ermine: UIImage = image(256, 128) { g, w, h in drawErmine(g, CGRect(x: 0, y: 0, width: w, height: h), seed: 5, spot: 26) }

    /// A crown drawn small, for embroidery and the medal.
    private static func crownGlyph(_ g: CGContext, _ c: CGPoint, _ s: CGFloat, _ col: UIColor) {
        g.setFillColor(col.cgColor)
        g.fill(CGRect(x: c.x - s * 0.5, y: c.y + s * 0.12, width: s, height: s * 0.2))
        let p = UIBezierPath()
        p.move(to: CGPoint(x: c.x - s * 0.5, y: c.y + s * 0.14)); p.addLine(to: CGPoint(x: c.x - s * 0.52, y: c.y - s * 0.28)); p.addLine(to: CGPoint(x: c.x - s * 0.25, y: c.y - s * 0.02))
        p.addLine(to: CGPoint(x: c.x, y: c.y - s * 0.38)); p.addLine(to: CGPoint(x: c.x + s * 0.25, y: c.y - s * 0.02)); p.addLine(to: CGPoint(x: c.x + s * 0.52, y: c.y - s * 0.28))
        p.addLine(to: CGPoint(x: c.x + s * 0.5, y: c.y + s * 0.14)); p.close(); g.addPath(p.cgPath); g.fillPath()
        for x in [-0.52, 0, 0.52] as [CGFloat] { g.fillEllipse(in: CGRect(x: c.x + s * x - s * 0.07, y: c.y - s * (x == 0 ? 0.5 : 0.4), width: s * 0.14, height: s * 0.14)) }
    }
    private static func goldText(_ s: String, _ r: CGRect, _ size: CGFloat) {
        let p = NSMutableParagraphStyle(); p.alignment = .center
        let font = UIFont(name: "Didot-Bold", size: size) ?? UIFont(name: "Georgia-Bold", size: size) ?? UIFont.systemFont(ofSize: size, weight: .black)
        (s as NSString).draw(in: r.offsetBy(dx: 2, dy: 3), withAttributes: [.font: font, .foregroundColor: UIColor(hex: 0x3a1a00, alpha: 0.7), .paragraphStyle: p])
        (s as NSString).draw(in: r, withAttributes: [.font: font, .foregroundColor: UIColor(hex: 0xe8b83a), .paragraphStyle: p])
        (s as NSString).draw(in: r.offsetBy(dx: -1, dy: -1), withAttributes: [.font: font, .foregroundColor: UIColor.clear, .strokeColor: UIColor(hex: 0xfff0b0, alpha: 0.8), .strokeWidth: 2, .paragraphStyle: p])
    }

    /// The King's mantle: crimson velvet in deep folds strewn with little gold crowns, a gold braid, a wide border of ermine down
    /// both sides and along the hem, and his crest embroidered high on the back: a crowned B in a laurel wreath.
    static let mantle: UIImage = image(512, 768) { g, w, h in
        let cs = CGColorSpaceCreateDeviceRGB()
        if let v = CGGradient(colorsSpace: cs, colors: [UIColor(hex: 0x58040f).cgColor, UIColor(hex: 0xa0142a).cgColor, UIColor(hex: 0x68061a).cgColor] as CFArray, locations: [0, 0.5, 1]) {
            let folds = 7, fw = w / CGFloat(folds)
            for k in 0..<folds { let x0 = CGFloat(k) * fw; g.saveGState(); g.clip(to: CGRect(x: x0, y: 0, width: fw + 1, height: h)); g.drawLinearGradient(v, start: CGPoint(x: x0, y: 0), end: CGPoint(x: x0 + fw, y: 0), options: []); g.restoreGState() }
        }
        if let sheen = CGGradient(colorsSpace: cs, colors: [UIColor(white: 1, alpha: 0.1).cgColor, UIColor(white: 1, alpha: 0).cgColor, UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: 0.28).cgColor] as CFArray, locations: [0, 0.35, 0.7, 1]) {
            g.drawLinearGradient(sheen, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        }
        let side: CGFloat = 58, hem: CGFloat = 84, braid: CGFloat = 10
        var row = 0, y: CGFloat = 40
        while y < h - hem - 20 {                                              // the little crowns strewn over it
            var x: CGFloat = side + 34 + (row % 2 == 0 ? 0 : 30)
            while x < w - side - 20 { if !(abs(x - w / 2) < 120 && y > 120 && y < 470) { crownGlyph(g, CGPoint(x: x, y: y), 16, UIColor(hex: 0xd8a640, alpha: 0.5)) }; x += 60 }
            y += 56; row += 1
        }
        // the crest: a laurel wreath, the crown, his B
        let c = CGPoint(x: w / 2, y: 300), R: CGFloat = 112
        for s in [CGFloat(-1), 1] {
            for i in 0..<15 {
                let t = CGFloat(i) / 14, a = .pi / 2 + s * (0.25 + t * 2.3), p = CGPoint(x: c.x + cos(a) * R, y: c.y + sin(a) * R)
                g.saveGState(); g.translateBy(x: p.x, y: p.y); g.rotate(by: a + s * 0.9)
                g.setFillColor(UIColor(hex: i % 2 == 0 ? 0xe2b440 : 0xc89a2a).cgColor); g.fillEllipse(in: CGRect(x: -15, y: -6, width: 30, height: 12))
                g.setStrokeColor(UIColor(hex: 0x7a5410, alpha: 0.8).cgColor); g.setLineWidth(1.2); g.move(to: CGPoint(x: -13, y: 0)); g.addLine(to: CGPoint(x: 13, y: 0)); g.strokePath()
                g.restoreGState()
            }
        }
        crownGlyph(g, CGPoint(x: c.x + 2, y: c.y - 150), 86, UIColor(hex: 0x3a1a00, alpha: 0.6))
        crownGlyph(g, CGPoint(x: c.x, y: c.y - 152), 86, UIColor(hex: 0xe8b83a))
        g.setFillColor(UIColor(hex: 0xd01030).cgColor); g.fillEllipse(in: CGRect(x: c.x - 7, y: c.y - 147, width: 14, height: 14))
        goldText("B", CGRect(x: c.x - 100, y: c.y - 104, width: 200, height: 200), 168)
        // gold braid, then ermine down both sides and along the hem
        g.setFillColor(UIColor(hex: 0xd8a83a).cgColor)
        g.fill(CGRect(x: side, y: 0, width: braid, height: h - hem)); g.fill(CGRect(x: w - side - braid, y: 0, width: braid, height: h - hem)); g.fill(CGRect(x: side, y: h - hem - braid, width: w - side * 2, height: braid))
        g.setStrokeColor(UIColor(hex: 0x8a6010, alpha: 0.8).cgColor); g.setLineWidth(1.5)
        var k: CGFloat = 0
        while k < h { for x in [side, w - side - braid] { g.move(to: CGPoint(x: x, y: k)); g.addLine(to: CGPoint(x: x + braid, y: k + 6)) }; k += 7 }
        k = side; while k < w - side { g.move(to: CGPoint(x: k, y: h - hem - braid)); g.addLine(to: CGPoint(x: k + 6, y: h - hem)); k += 7 }
        g.strokePath()
        drawErmine(g, CGRect(x: 0, y: 0, width: side, height: h), seed: 21, spot: 24)
        drawErmine(g, CGRect(x: w - side, y: 0, width: side, height: h), seed: 22, spot: 24)
        drawErmine(g, CGRect(x: 0, y: h - hem, width: w, height: hem), seed: 23, spot: 24)
    }
    /// The face of his medal: gold struck with a crown over his B, a beaded rim.
    static let royalMedal: UIImage = image(128, 128) { g, w, h in
        let c = CGPoint(x: w / 2, y: h / 2)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0xfff0a8).cgColor, UIColor(hex: 0xe8b83a).cgColor, UIColor(hex: 0xa8741a).cgColor] as CFArray, locations: [0, 0.6, 1]) {
            g.drawRadialGradient(grad, startCenter: CGPoint(x: c.x - 20, y: c.y - 24), startRadius: 0, endCenter: c, endRadius: w * 0.72, options: [.drawsAfterEndLocation])
        }
        g.setStrokeColor(UIColor(hex: 0x8a5a10).cgColor); g.setLineWidth(4); g.strokeEllipse(in: CGRect(x: 8, y: 8, width: w - 16, height: h - 16))
        for i in 0..<36 { let a = CGFloat(i) / 36 * 2 * .pi; g.setFillColor(UIColor(hex: 0xfff3c0).cgColor); g.fillEllipse(in: CGRect(x: c.x + cos(a) * 52 - 2.2, y: c.y + sin(a) * 52 - 2.2, width: 4.4, height: 4.4)) }
        crownGlyph(g, CGPoint(x: c.x + 1, y: c.y - 30), 38, UIColor(hex: 0x6a4008, alpha: 0.7)); crownGlyph(g, CGPoint(x: c.x, y: c.y - 31), 38, UIColor(hex: 0xfff0b0))
        let p = NSMutableParagraphStyle(); p.alignment = .center
        let font = UIFont(name: "Didot-Bold", size: 60) ?? UIFont.systemFont(ofSize: 60, weight: .black)
        ("B" as NSString).draw(in: CGRect(x: 1.5, y: 34 + 2, width: w, height: 80), withAttributes: [.font: font, .foregroundColor: UIColor(hex: 0x6a4008, alpha: 0.75), .paragraphStyle: p])
        ("B" as NSString).draw(in: CGRect(x: 0, y: 34, width: w, height: 80), withAttributes: [.font: font, .foregroundColor: UIColor(hex: 0xfff0b0), .paragraphStyle: p])
    }
    /// A soft round puff, white, clear at its edge: fire and smoke are made of these.
    static let puff: UIImage = image(64, 64, opaque: false) { g, w, h in
        let c = CGPoint(x: w / 2, y: h / 2)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0.75).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 0.4, 1]) {
            g.drawRadialGradient(grad, startCenter: c, startRadius: 0, endCenter: c, endRadius: w / 2, options: [])
        }
    }
    /// A red rose petal, for the King's trail.
    static let petal: UIImage = image(48, 64, opaque: false) { g, w, h in
        let p = UIBezierPath(); p.move(to: CGPoint(x: w / 2, y: h - 4))
        p.addCurve(to: CGPoint(x: w / 2, y: 6), controlPoint1: CGPoint(x: -w * 0.1, y: h * 0.55), controlPoint2: CGPoint(x: w * 0.12, y: 0))
        p.addCurve(to: CGPoint(x: w / 2, y: h - 4), controlPoint1: CGPoint(x: w * 0.88, y: 0), controlPoint2: CGPoint(x: w * 1.1, y: h * 0.55)); p.close()
        g.addPath(p.cgPath); g.clip()
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0xe8203a).cgColor, UIColor(hex: 0xa00a20).cgColor, UIColor(hex: 0x60040e).cgColor] as CFArray, locations: [0, 0.6, 1]) {
            g.drawRadialGradient(grad, startCenter: CGPoint(x: w / 2, y: h * 0.35), startRadius: 0, endCenter: CGPoint(x: w / 2, y: h * 0.5), endRadius: h * 0.6, options: [.drawsAfterEndLocation])
        }
    }
}

#if DEBUG
extension Game {
    /// `-dressCam deg` (testing): on the menu, a full-length look at his outfit from that side (0 his front, 180 his back);
    /// `-dressZoom YES` comes in on his head instead, `-dressRun YES` has him running on the spot. While it is on, a file
    /// Documents/dress.txt ("deg [zoom]") turns him live, read twice a second.
    static var dressCam: Float? { DressCam.shared.read(); return DressCam.shared.angle }
    static var dressZoom: Bool { DressCam.shared.zoom }
    static let dressRun = UserDefaults.standard.bool(forKey: "dressRun")
}

final class DressCam {
    static let shared = DressCam()
    var angle: Float? = UserDefaults.standard.string(forKey: "dressCam").flatMap { Float($0) }
    var zoom = UserDefaults.standard.bool(forKey: "dressZoom")
    private var last = Date.distantPast
    private let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("dress.txt")
    func read() {
        guard angle != nil, Date().timeIntervalSince(last) > 0.5 else { return }
        last = Date()
        guard let s = try? String(contentsOf: file, encoding: .utf8) else { return }
        let w = s.split(whereSeparator: { $0 == " " || $0 == "\n" })
        if let a = w.first.flatMap({ Float($0) }) { angle = a }
        zoom = w.count > 1 && w[1] != "0"
    }
}
#endif
