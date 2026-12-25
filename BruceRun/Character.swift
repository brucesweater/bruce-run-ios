// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit
import simd

// The runner himself: one baked model (Models/real.*). His head is a 3D scan made from photos taken all round him; the body is generated
// to his measurements. Both come from Tools/model/build_model.py: real.json is the node tree and materials, real.bin the vertex data,
// plus textures. Run that script again to change him.

private struct BakedMesh: Decodable { let count: Int; let pos: Int; let nor: Int; let uv: Int?; let col: Int?; let idx: Int; let icount: Int }
private struct BakedMat: Decodable { let kind: String; let color: [Float]; let map: String?; let ramp: String?; let outline: Float? }
private struct BakedNode: Decodable { let name: String; let parent: Int; let p: [Float]; let q: [Float]; let s: [Float]; let mesh: BakedMesh?; let mat: BakedMat? }
private struct BakedPart: Decodable { let idx: Int; let icount: Int; let mat: BakedMat }
/// His body below the neck as one skinned mesh: each vertex tied to up to four of the joints (`bones`, by name) with weights.
private struct BakedSkin: Decodable { let count: Int; let pos: Int; let nor: Int; let uv: Int; let bi: Int; let bw: Int; let col: Int?; let bones: [String]; let parts: [BakedPart] }
private struct BakedModel: Decodable { let id: String; let height: Float; let eyeY: Float; let hipH: Float; let nodes: [BakedNode]; let faceNode: Int; let blinkShut: String?; let faces: [String: String]?; let skin: BakedSkin? }

final class Character {

    let root = SCNNode()                 // feet on the ground, facing +z
    let height: Float, eyeY: Float
    let anim: Animator
    /// The pieces of him each joint carries, in the model's order ("spine": his shirt; "shL": sleeve, upper arm; "elL": forearm, hand;
    /// "pelvis": shorts; "hipL": shorts leg, thigh; "knL": shin, sock; "ftL": sole, shoe - and the same on the right): an outfit that
    /// dresses him himself (the suit) repaints them.
    private(set) var meshes: [String: [SCNNode]] = [:]
    private var faceMaterial: SCNMaterial?
    private var eyesOpen: UIImage?, eyesShut: UIImage?
    private var blinkIn: Float = 2.5
    private var faces: [String: UIImage] = [:], wearing: String?        // the other faces he can pull, and the one he has on (nil: his own)
    private let faceLock = NSLock()

    // Cel shading: light arrives in flat bands instead of a smooth falloff.
    private static let toonSoft = "float d = dot(_surface.normal, _light.direction);\nfloat band = d > 0.5 ? 1.0 : (d > 0.0 ? 0.8 : 0.58);\n_lightingContribution.diffuse += _light.intensity.rgb * band;"
    private static let toonHard = "float d = dot(_surface.normal, _light.direction);\nfloat band = d > 0.12 ? 1.0 : 0.64;\n_lightingContribution.diffuse += _light.intensity.rgb * band;"

    /// His face photo, reused on the city's billboards.
    static var faceImage: UIImage? { texture("real_tex1.jpg") }

    /// Skin, cloth or rubber, lit by the same sky as the city.
    private static func material(_ mat: BakedMat) -> SCNMaterial {
        let sm = SCNMaterial(); sm.lightingModel = .physicallyBased
        let dark = mat.color.max() ?? 1 < 0.2
        sm.metalness.contents = 0.0; sm.roughness.contents = mat.map != nil || dark ? 0.92 : 0.6
        let tint = UIColor(red: CGFloat(mat.color[0]), green: CGFloat(mat.color[1]), blue: CGFloat(mat.color[2]), alpha: 1)
        if let map = mat.map, let img = texture(map) { sm.diffuse.contents = img } else { sm.diffuse.contents = tint }
        sm.diffuse.intensity = 0.9; sm.isDoubleSided = mat.map != nil || dark          // cloth: the inside of a sleeve or a hem shows its own side
        if mat.kind == "skin" { sm.emission.contents = tint; sm.emission.intensity = 0.14 }      // light carried under the skin: his neck in the shadow of his chin stays warm, not brown
        return sm
    }
    private static func texture(_ name: String) -> UIImage? {
        let ns = name as NSString
        guard let path = Bundle.main.path(forResource: ns.deletingPathExtension, ofType: ns.pathExtension) else { return nil }
        return UIImage(contentsOfFile: path)
    }

    init?(id: String) {
        guard let jsonURL = Bundle.main.url(forResource: id, withExtension: "json"), let binURL = Bundle.main.url(forResource: id, withExtension: "bin"),
              let json = try? Data(contentsOf: jsonURL), let bin = try? Data(contentsOf: binURL),
              let model = try? JSONDecoder().decode(BakedModel.self, from: json) else { return nil }
        height = model.height; eyeY = model.eyeY
        var nodes: [SCNNode] = [], joints: [String: SCNNode] = [:]
        for (i, b) in model.nodes.enumerated() {
            let n = SCNNode()
            n.name = b.name
            n.simdPosition = V3(b.p[0], b.p[1], b.p[2])
            n.simdOrientation = simd_quatf(ix: b.q[0], iy: b.q[1], iz: b.q[2], r: b.q[3])
            n.simdScale = V3(b.s[0], b.s[1], b.s[2])
            if let m = b.mesh, let mat = b.mat {
                func source(_ at: Int, _ semantic: SCNGeometrySource.Semantic, _ comps: Int) -> SCNGeometrySource {
                    SCNGeometrySource(data: bin.subdata(in: at..<(at + m.count * comps * 4)), semantic: semantic, vectorCount: m.count, usesFloatComponents: true,
                                      componentsPerVector: comps, bytesPerComponent: 4, dataOffset: 0, dataStride: comps * 4)
                }
                var sources = [source(m.pos, .vertex, 3), source(m.nor, .normal, 3)]
                if let uv = m.uv { sources.append(source(uv, .texcoord, 2)) }
                if let c = m.col { sources.append(source(c, .color, 3)) }
                let element = SCNGeometryElement(data: bin.subdata(in: m.idx..<(m.idx + m.icount * 4)), primitiveType: .triangles, primitiveCount: m.icount / 3, bytesPerIndex: 4)
                let g = SCNGeometry(sources: sources, elements: [element])
                let sm = SCNMaterial()
                sm.lightingModel = .physicallyBased                          // lit by the same sky and sun as the city he runs through
                let dark = mat.color.max() ?? 1 < 0.2, head = mat.map?.hasPrefix("real_head") ?? false
                sm.metalness.contents = 0.0; sm.roughness.contents = head ? 0.86 : mat.map != nil || dark ? 0.92 : 0.6       // his head is one texture, hair and all: any sheen there turns dark hair grey. His arms and legs have a little; cloth has none
                let tint = UIColor(red: CGFloat(mat.color[0]), green: CGFloat(mat.color[1]), blue: CGFloat(mat.color[2]), alpha: 1)
                if let map = mat.map, let img = Character.texture(map) { sm.diffuse.contents = img; sm.multiply.contents = tint } else { sm.diffuse.contents = tint }
                if mat.kind == "hair" { sm.specular.contents = UIColor(white: 0.22, alpha: 1); sm.shininess = 0.25 }
                sm.diffuse.intensity = 0.9                                    // the city is lit hot; at full strength his skin burned out and bloomed
                if mat.kind == "toon" { sm.shaderModifiers = [.lightingModel: mat.ramp == "hard" ? Character.toonHard : Character.toonSoft] }
                g.materials = [sm]
                n.geometry = g
                n.castsShadow = true
                if b.parent >= 0 { meshes[model.nodes[b.parent].name, default: []].append(n) }
                if i == model.faceNode {
                    faceMaterial = sm; eyesOpen = sm.diffuse.contents as? UIImage
                    if let shut = model.blinkShut { eyesShut = Character.texture(shut) }
                }
                if let t = mat.outline {                                   // ink line: the same mesh again, inside-out and slightly inflated
                    let lg = g.copy() as! SCNGeometry
                    let lm = SCNMaterial()
                    lm.lightingModel = .constant; lm.diffuse.contents = UIColor(hex: 0x1a1412); lm.cullMode = .front
                    lm.shaderModifiers = [.geometry: "_geometry.position.xyz += normalize(_geometry.normal) * \(t);"]
                    lg.materials = [lm]
                    let line = SCNNode(geometry: lg); line.castsShadow = false
                    n.addChildNode(line)
                }
            }
            if b.parent >= 0 { nodes[b.parent].addChildNode(n) } else { root.addChildNode(n) }
            if !b.name.isEmpty { joints[b.name] = n }
            nodes.append(n)
        }
        if let sk = model.skin {                                            // the body: one smooth skin that bends at every joint instead of rigid parts
            func source(_ at: Int, _ semantic: SCNGeometrySource.Semantic, _ comps: Int) -> SCNGeometrySource {
                SCNGeometrySource(data: bin.subdata(in: at..<(at + sk.count * comps * 4)), semantic: semantic, vectorCount: sk.count, usesFloatComponents: true,
                                  componentsPerVector: comps, bytesPerComponent: 4, dataOffset: 0, dataStride: comps * 4)
            }
            let which = SCNGeometrySource(data: bin.subdata(in: sk.bi..<(sk.bi + sk.count * 4)), semantic: .boneIndices, vectorCount: sk.count, usesFloatComponents: false,
                                          componentsPerVector: 4, bytesPerComponent: 1, dataOffset: 0, dataStride: 4)
            let elements = sk.parts.map { SCNGeometryElement(data: bin.subdata(in: $0.idx..<($0.idx + $0.icount * 4)), primitiveType: .triangles, primitiveCount: $0.icount / 3, bytesPerIndex: 4) }
            var sources = [source(sk.pos, .vertex, 3), source(sk.nor, .normal, 3), source(sk.uv, .texcoord, 2)]
            if let c = sk.col { sources.append(source(c, .color, 3)) }                // his own skin's colours carried down his neck
            let g = SCNGeometry(sources: sources, elements: elements)
            g.materials = sk.parts.map { Character.material($0.mat) }
            let bones = sk.bones.compactMap { joints[$0] }
            if bones.count == sk.bones.count {
                let binds = bones.map { NSValue(scnMatrix4: SCNMatrix4Invert($0.worldTransform)) }       // where each joint stands now, in the rest pose
                let skinner = SCNSkinner(baseGeometry: g, bones: bones, boneInverseBindTransforms: binds, boneWeights: source(sk.bw, .boneWeights, 4), boneIndices: which)
                let body = SCNNode(geometry: g); body.name = "body"; body.skinner = skinner; skinner.skeleton = root; body.castsShadow = true
                root.addChildNode(body)
            }
        }
        guard let rig = Rig(joints, hipH: model.hipH) else { return nil }
        anim = Animator(rig)
        if let extra = model.faces {                                        // decoded off to one side, so the first change of face does not cost a frame
            DispatchQueue.global(qos: .utility).async { [weak self] in
                var made: [String: UIImage] = [:]
                for (name, file) in extra { if let img = Character.texture(file) { made[name] = img.preparingForDisplay() ?? img } }
                guard let self else { return }
                self.faceLock.lock(); self.faces = made; self.faceLock.unlock()
            }
        }
    }

    /// Changes the face he is wearing: "smile", "cry" or "shock" - photos of him pulling each one, painted onto the same head - or nil for his own.
    func setFace(_ name: String?) {
        guard name != wearing, let m = faceMaterial else { return }
        faceLock.lock(); let img = name.flatMap { faces[$0] }; faceLock.unlock()
        if name != nil && img == nil { return }                             // not loaded yet: he keeps the face he has
        wearing = name; m.diffuse.contents = img ?? eyesOpen
    }

    func update(dt: Float, _ input: AnimInput) {
        anim.update(dt: dt, input)
        guard let shut = eyesShut, let open = eyesOpen, let m = faceMaterial else { return }
        blinkIn -= dt
        let want = blinkIn < 0.11 ? shut : open
        if (m.diffuse.contents as? UIImage) !== want { m.diffuse.contents = want }
        if blinkIn < 0 { blinkIn = Float.random(in: 2.2...5.5) }
    }
}

// MARK: - Animation

struct Rig {
    let flip, pelvis, spine, head, shL, elL, shR, elR, hipL, knL, ftL, hipR, knR, ftR: SCNNode
    let hipH: Float, pelvisY: Float, flipY: Float
    init?(_ j: [String: SCNNode], hipH: Float) {
        guard let flip = j["flip"], let pelvis = j["pelvis"], let spine = j["spine"], let head = j["head"], let shL = j["shL"], let elL = j["elL"], let shR = j["shR"], let elR = j["elR"],
              let hipL = j["hipL"], let knL = j["knL"], let ftL = j["ftL"], let hipR = j["hipR"], let knR = j["knR"], let ftR = j["ftR"] else { return nil }
        self.flip = flip; self.pelvis = pelvis; self.spine = spine; self.head = head; self.shL = shL; self.elL = elL; self.shR = shR; self.elR = elR
        self.hipL = hipL; self.knL = knL; self.ftL = ftL; self.hipR = hipR; self.knR = knR; self.ftR = ftR
        self.hipH = hipH; pelvisY = pelvis.simdPosition.y; flipY = flip.simdPosition.y
    }
}

enum Move: CaseIterable { case idle, wave, cheer, ready, run, air, flip, slide, roll, mantle, vault, grind, wallL, wallR, stumble, crash, fall, fly, cry, why, tantrum, dizzy, shrug }

struct AnimInput {
    var move: Move = .idle
    var phase: Float = 0          // run cycle
    var k: Float = 0              // 0 jog ... 1 flat-out sprint
    var vy: Float = 0
    var spin: Float = -1          // 0...1 through a somersault or roll, -1 when not spinning
    var spinDir: Float = 1        // -1 for a backflip
    var twist: Float = 0          // turns about the vertical, 0...1 through a 360 (signed)
    var still: Float = 0          // 1 holds the head steady (menu close-up)
    var lean: Float = 0           // sideways lean into a lane change
    var lookY: Float = 0          // extra head turn (menu: look at the camera)
}

/// Joint channels. Limbs hang straight down at 0; negative x swings a limb forward, knees bend with +x, elbows with -x,
/// z lifts an arm out to the side (+ for his left arm).
enum J: Int, CaseIterable { case py, px, sx, sy, sz, hx, hy, aLx, aLz, eL, aRx, aRz, eR, lLx, kL, fL, lRx, kR, fR, drop, tilt }

final class Animator {
    let rig: Rig
    private var weight: [Move: Float] = [:]
    private var squash: Float = 0, squashV: Float = 0
    private var t = Float.random(in: 0...10)

    init(_ rig: Rig) { self.rig = rig; for m in Move.allCases { weight[m] = m == .idle ? 1 : 0 } }

    func land(_ speed: Float) { squashV -= clamp(speed * 0.035, 0.05, 0.5) }
    func snap(to m: Move) { for k in Move.allCases { weight[k] = k == m ? 1 : 0 } }

    private func pose(_ m: Move, _ c: AnimInput) -> [J: Float] {
        switch m {
        case .idle:
            let b = sin(t * 1.7)
            return [.py: 0.004 * b, .sx: 0.02 + 0.012 * b, .sy: 0.03 * sin(t * 0.6) * (1 - c.still), .hx: -0.02, .hy: 0.2 * sin(t * 0.45) * (1 - c.still), .aLx: 0.04 * b, .aLz: 0.11, .eL: -0.2, .aRx: -0.04 * b, .aRz: -0.11, .eR: -0.2,
                    .lLx: -0.03, .kL: 0.06, .fL: -0.03, .lRx: -0.03, .kR: 0.06, .fR: -0.03]
        case .wave:
            var p = pose(.idle, c)
            p[.aRz] = -2.45 + 0.28 * sin(t * 9); p[.aRx] = -0.15; p[.eR] = -0.45; p[.hy] = 0; p[.hx] = -0.05
            return p
        case .cheer:
            let b = abs(sin(t * 6))
            return [.py: -0.03 + 0.05 * b, .sx: -0.08, .hx: -0.2, .aLz: 2.5 + 0.2 * b, .aRz: -2.5 - 0.2 * b, .eL: -0.5, .eR: -0.5, .lLx: -0.1, .kL: 0.2 + 0.2 * b, .lRx: -0.1, .kR: 0.2 + 0.2 * b]
        case .ready:
            return [.py: -0.2, .sx: 0.55, .hx: -0.45, .aLx: 0.7, .aLz: 0.15, .eL: -1.4, .aRx: -0.7, .aRz: -0.15, .eR: -1.4, .lLx: -1.15, .kL: 1.5, .fL: -0.2, .lRx: -0.15, .kR: 1.0, .fR: 0.5]
        case .run:
            let k = c.k, s = sin(c.phase), co = cos(c.phase), A = lerp(0.5, 1.05, k), B = lerp(0.45, 1.05, k), K = lerp(0.8, 1.7, k)
            let kL = 0.2 + K * pow(max(0, co), 0.8), kR = 0.2 + K * pow(max(0, -co), 0.8)
            let lL = -0.2 - A * s, lR = -0.2 + A * s
            return [.py: -lerp(0.012, 0.04, k) + 0.03 * cos(2 * c.phase), .sx: lerp(0.07, 0.3, k), .sy: 0.2 * s * lerp(0.5, 1, k), .hx: -lerp(0.04, 0.2, k), .hy: -0.1 * s,
                    .aLx: 0.12 + B * s, .aLz: 0.13, .eL: -lerp(0.7, 1.55, k) + 0.3 * s, .aRx: 0.12 - B * s, .aRz: -0.13, .eR: -lerp(0.7, 1.55, k) - 0.3 * s,
                    .lLx: lL, .kL: kL, .fL: clamp(-(lL + kL) * 0.45, -0.5, 0.7), .lRx: lR, .kR: kR, .fR: clamp(-(lR + kR) * 0.45, -0.5, 0.7)]
        case .air:
            let up = smooth(-2.5, 3, c.vy)
            return [.sx: lerp(0.16, 0.08, up), .hx: lerp(-0.05, -0.1, up), .aLx: lerp(-0.3, -2.2, up), .aLz: lerp(1.15, 0.25, up), .eL: lerp(-0.35, -0.55, up),
                    .aRx: lerp(-0.3, -1.5, up), .aRz: lerp(-1.15, -0.25, up), .eR: lerp(-0.35, -0.7, up),
                    .lLx: lerp(-0.4, -1.15, up), .kL: lerp(0.55, 1.5, up), .fL: 0.3, .lRx: lerp(-0.12, 0.3, up), .kR: lerp(0.4, 0.85, up), .fR: 0.45]
        case .flip:
            return [.sx: 0.55, .hx: 0.35, .aLx: -1.15, .aLz: 0.15, .eL: -1.7, .aRx: -1.15, .aRz: -0.15, .eR: -1.7, .lLx: -1.95, .kL: 2.15, .fL: 0.2, .lRx: -1.95, .kR: 2.15, .fR: 0.2]
        case .roll:
            return [.sx: 0.7, .hx: 0.5, .aLx: -1.3, .aLz: 0.2, .eL: -1.8, .aRx: -1.3, .aRz: -0.2, .eR: -1.8, .lLx: -2.0, .kL: 2.2, .fL: 0.2, .lRx: -2.0, .kR: 2.2, .fR: 0.2, .drop: -0.52]
        case .slide:
            return [.py: -0.72, .px: -1.02, .sx: 0.4, .hx: 0.5, .aLx: 0.75, .aLz: 0.5, .eL: -0.25, .aRx: -0.75, .aRz: -0.35, .eR: -0.7, .lLx: -0.5, .kL: 0.12, .fL: 0.5, .lRx: -1.45, .kR: 1.95, .fR: -0.2]
        case .mantle:
            return [.sx: 0.5, .hx: -0.3, .aLx: -1.0, .aLz: 0.2, .eL: -0.9, .aRx: -1.0, .aRz: -0.2, .eR: -0.9, .lLx: -1.5, .kL: 1.7, .lRx: 0.3, .kR: 0.5, .fR: 0.4]
        case .vault:                                                  // hands down on the crate, legs swung through to one side
            return [.tilt: 0.55, .sx: 0.75, .hx: -0.4, .aLx: -0.85, .aLz: 0.1, .eL: -0.15, .aRx: -0.85, .aRz: -0.5, .eR: -0.15, .lLx: -1.55, .kL: 1.2, .fL: 0.3, .lRx: -1.3, .kR: 1.5, .fR: 0.3]
        case .grind:                                                  // side-on, knees soft, arms out for balance
            let w = sin(t * 6)
            return [.py: -0.15, .sy: 0.95, .hy: -0.8, .sx: 0.1, .aLx: -0.2, .aLz: 1.25 + 0.12 * w, .eL: -0.25, .aRx: 0.2, .aRz: -1.25 + 0.12 * w, .eR: -0.25,
                    .lLx: -0.55, .kL: 0.95, .fL: -0.2, .lRx: 0.25, .kR: 0.75, .fR: 0.3, .tilt: 0.06 * w]
        case .wallL, .wallR:                                          // feet on the wall, body leaning away from it
            let s = sin(c.phase), co = cos(c.phase), side: Float = m == .wallL ? 1 : -1
            let lL = -0.25 - 0.9 * s, lR = -0.25 + 0.9 * s
            return [.tilt: 0.55 * side, .sx: 0.22, .hx: -0.15, .aLx: 0.9 * s, .aLz: side > 0 ? 1.5 : 0.35, .eL: -0.5, .aRx: -0.9 * s, .aRz: side > 0 ? -0.35 : -1.5, .eR: -0.5,
                    .lLx: lL, .kL: 0.3 + 1.4 * max(0, co), .lRx: lR, .kR: 0.3 + 1.4 * max(0, -co)]
        case .stumble:
            let w = sin(t * 22)
            return [.sx: 0.75, .hx: -0.3, .aLx: -1.6 + 0.4 * w, .aLz: 0.9, .eL: -0.4, .aRx: -1.2 - 0.4 * w, .aRz: -0.9, .eR: -0.4, .lLx: -0.9, .kL: 1.2, .lRx: 0.5, .kR: 0.9, .py: -0.08]
        case .crash:                                                  // flat on his back
            return [.sx: -0.15, .hx: 0.3, .aLz: 1.35, .aLx: -0.2, .eL: -0.5, .aRz: -1.2, .aRx: 0.2, .eR: -0.9, .lLx: -0.35, .kL: 0.7, .lRx: 0.15, .kR: 0.25, .px: -1.5, .drop: -0.86]
        case .fly:                                                    // hanging from the hijacked police drone: both hands up on its bar, legs swinging
            let w = sin(t * 4)
            return [.px: 0.12, .hx: -0.15, .aLz: 2.85, .aRz: -2.85, .eL: -0.2, .eR: -0.2,
                    .lLx: 0.3 * w, .kL: 0.35, .fL: 0.4, .lRx: -0.3 * w, .kR: 0.35, .fR: 0.4, .py: 0.02 * w]
        case .cry:                                                    // on his knees, face in his hands, shoulders shaking
            let w = sin(t * 13), b = sin(t * 2.3)
            return [.py: -0.47, .sx: 0.48 + 0.05 * b + 0.022 * w, .hx: 0.5 + 0.04 * b, .aLx: -1.7 + 0.02 * w, .aLz: 0.36, .eL: -2.4, .aRx: -1.7 - 0.02 * w, .aRz: -0.36, .eR: -2.4,
                    .lLx: -0.14, .kL: 2.3, .fL: 0.9, .lRx: -0.14, .kR: 2.3, .fR: 0.9]
        // The other ways he takes a lost run (the game picks one each time):
        case .why:                                                    // on his knees, fists shaken at the sky: "why me?!"
            let w = sin(t * 11), b = sin(t * 2.1)
            return [.py: -0.47, .sx: -0.2 + 0.04 * b, .hx: -0.5 + 0.05 * b, .aLz: 2.72 + 0.06 * w, .aLx: -0.2, .eL: -0.55 - 0.3 * w, .aRz: -2.72 - 0.06 * w, .aRx: -0.2, .eR: -0.55 + 0.3 * w,
                    .lLx: -0.05, .kL: 2.3, .fL: 0.9, .lRx: -0.05, .kR: 2.3, .fR: 0.9]
        case .tantrum:                                                // flat on his back, heels drumming and fists pounding
            let a = sin(t * 15)
            return [.px: -1.5, .drop: -0.86, .sx: -0.1, .hx: 0.3 + 0.08 * sin(t * 7.5), .hy: 0.4 * sin(t * 5),
                    .aLz: 0.85, .aLx: -0.75 + 0.7 * a, .eL: -1.2 - 0.45 * a, .aRz: -0.85, .aRx: -0.75 - 0.7 * a, .eR: -1.2 + 0.45 * a,
                    .lLx: -0.95 + 0.6 * a, .kL: 1.0 - 0.8 * a, .fL: 0.3, .lRx: -0.95 - 0.6 * a, .kR: 1.0 + 0.8 * a, .fR: 0.3]
        case .dizzy:                                                  // sat where he landed, propped on his hands, head going round
            let a = t * 3.2
            return [.py: -0.86, .px: -0.25 + 0.05 * sin(a), .sx: 0.22 + 0.1 * sin(a), .sz: 0.17 * cos(a), .hx: 0.1 + 0.16 * sin(a + 1), .hy: 0.32 * cos(a + 1),
                    .aLz: 0.35, .aLx: 0.5, .eL: -0.2, .aRz: -0.35, .aRx: 0.5, .eR: -0.2, .lLx: -1.35, .kL: 0.3, .fL: -0.35, .lRx: -1.22, .kR: 0.12, .fR: -0.35]
        case .shrug:                                                  // back on his feet, scratching his head: "well, that happened"
            let w = sin(t * 9), b = sin(t * 2.2)
            return [.py: 0.004 * b, .sx: 0.04, .sz: 0.05 * b, .hx: 0.1, .hy: 0.14 * sin(t * 1.3), .aRx: -2.6, .aRz: 0.3, .eR: -2.2 + 0.16 * w,       // right arm up and folded back over: his hand at the back of his head
                    .aLz: 0.5 + 0.12 * b, .aLx: 0.05, .eL: -1.3, .lLx: -0.03, .kL: 0.06, .fL: -0.03, .lRx: -0.03, .kR: 0.06, .fR: -0.03]
        case .fall:
            let w = sin(t * 17)
            return [.sx: -0.2, .hx: -0.3, .aLx: -2.2 + 0.5 * w, .aLz: 1.0, .eL: -0.3, .aRx: -2.2 - 0.5 * w, .aRz: -1.0, .eR: -0.3, .lLx: -0.5 + 0.5 * w, .kL: 0.9, .lRx: -0.5 - 0.5 * w, .kR: 0.9, .px: -0.35]
        }
    }

    func update(dt: Float, _ c: AnimInput) {
        t += dt
        var sum: Float = 0
        for m in Move.allCases {
            let rate: Float = (m == .idle || m == .wave || m == .cheer) ? 9 : (m == .why || m == .dizzy || m == .shrug) ? 7 : 17      // he picks himself up off the roof a little more slowly
            let w = weight[m]! + ((m == c.move ? 1 : 0) - weight[m]!) * (1 - exp(-dt * rate))
            weight[m] = w; sum += w
        }
        var p = [Float](repeating: 0, count: J.allCases.count)
        for m in Move.allCases {
            let w = weight[m]! / sum
            if w < 0.002 { continue }
            for (j, v) in pose(m, c) { p[j.rawValue] += v * w }
        }
        func v(_ j: J) -> Float { p[j.rawValue] }
        squashV += (-squash * 190 - squashV * 17) * dt; squash += squashV * dt     // landing: quick springy crouch
        let sq = min(0, squash), r = rig
        r.pelvis.simdPosition.y = r.pelvisY * (1 + v(.py) + sq)
        r.pelvis.simdEulerAngles = V3(v(.px), 0, 0)
        r.spine.simdEulerAngles = V3(v(.sx) - sq * 0.7, v(.sy), v(.sz) - c.lean * 0.5)
        r.head.simdEulerAngles = V3(v(.hx), v(.hy) + c.lookY, 0)
        let out: Float = 0.08                                               // his arms are carried a little out from his sides: with some muscle on them they would otherwise sink into his ribs
        r.shL.simdEulerAngles = V3(v(.aLx), 0, v(.aLz) + out); r.elL.simdEulerAngles = V3(v(.eL), 0, 0)
        r.shR.simdEulerAngles = V3(v(.aRx), 0, v(.aRz) - out); r.elR.simdEulerAngles = V3(v(.eR), 0, 0)
        r.hipL.simdEulerAngles = V3(v(.lLx) + sq * 1.6, 0, 0); r.knL.simdEulerAngles = V3(v(.kL) - sq * 3, 0, 0); r.ftL.simdEulerAngles = V3(v(.fL) + sq * 1.4, 0, 0)
        r.hipR.simdEulerAngles = V3(v(.lRx) + sq * 1.6, 0, 0); r.knR.simdEulerAngles = V3(v(.kR) - sq * 3, 0, 0); r.ftR.simdEulerAngles = V3(v(.fR) + sq * 1.4, 0, 0)
        let spin = c.spin >= 0 ? (c.spin * c.spin * (3 - 2 * c.spin)) * 2 * Float.pi * c.spinDir : 0
        r.flip.simdEulerAngles = V3(spin, c.twist * 2 * Float.pi, v(.tilt) + c.lean)
        r.flip.simdPosition.y = r.flipY * (1 + v(.drop))
    }
}
