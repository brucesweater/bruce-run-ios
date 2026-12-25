// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit
import simd

// Each city from the ground up. The course is the same three lanes everywhere, but what it runs through is not: New York's is the roofs
// of towers a hundred metres over the avenues, Des Moines' the roofs of barns standing in cornfields, Beijing's the top of the old city
// wall above grey hutong courtyards and palace halls, Paris' the zinc roofs beside the Seine... A city says how far below him the
// ground lies (`drop`), what the ground is, and what stands on it, in rows either side of the course that are laid again ahead of him
// as he leaves them behind.

extension Theme {
    /// How far below the start of the course the ground lies.
    var drop: Float { [96, 40, 6.5, 11, 23, 16, 14, 9.5, 70, 26, 10, 12, 14, 34, 34, 30, 14, 20, 12, 30, 26, 28, 24, 30][place.rawValue] }
    /// How far the course may climb or fall from where it began: over low ground it must stay near it.
    var band: ClosedRange<Float> { drop < 12 ? -1.2...4.5 : drop < 30 ? -3...8 : -8...16 }
    /// A river or a harbour on his left, beginning this far from the middle of the course.
    var waterAt: Float? { place == .london ? 31 : place == .paris ? 33 : nil }
    /// Where the haze begins and where it has swallowed everything: open country is seen much further than a city street.
    var haze: (CGFloat, CGFloat) {
        switch place {
        case .desMoines: return (150, 560); case .cairo: return (90, 460); case .beijing: return (90, 400)
        case .newYork, .paris: return (90, 430); case .tokyo: return (70, 320); case .london: return (55, 280)
        case .starryNight: return (110, 460); case .codeCity: return (60, 380); case .lineCity: return (90, 380)
        case .ukiyoe: return (120, 470); case .moon: return (160, 600); case .inkWash: return (85, 430); case .glass: return (110, 480)
        case .upsideDown: return (120, 560); case .broken: return (100, 440)
        case .tube: return (100, 420); case .song: return (90, 420); case .timeTravel: return (110, 480); case .blueprint: return (90, 440); case .silhouette: return (30, 380)
        case .thermal: return (60, 360); case .comic: return (110, 520); case .lastRun: return (110, 520)
        }
    }
}

final class Scenery {
    let root = SCNNode()                    // stands on the ground: y = 0 here is street level - or the fields, or the sand
    private let turn = SCNNode(), mirror = SCNNode(), mirrorGround = SCNNode()      // everything hangs from `turn` (the Upside-Down City swings it round); `mirror` holds that world's other city
    private lazy var holder: SCNNode = turn                               // where new rows of buildings go
    private typealias Proto = (node: SCNNode, w: Float, h: Float)      // something to stand beside the course: how much of the street it takes up, and how high its roof is
    private final class Item { let node: SCNNode, w: Float, h: Float; var ad: SCNNode?; init(_ n: SCNNode, _ p: Proto) { node = n; w = p.w; h = p.h } }
    private final class Lane {
        let dist: Float, wobble: Float, gap: ClosedRange<Float>, side: Float; var items: [Item] = [], end: Float = 0
        init(_ d: Float, _ w: Float, _ g: ClosedRange<Float>, _ s: Float) { dist = d; wobble = w; gap = g; side = s }
    }
    private var lanes: [Lane] = [], tinted: [SCNMaterial] = [], windows: [SCNMaterial] = [], made: [String: SCNMaterial] = [:]
    private let theme: Theme, drop: Float
    /// Which place it is the streets of.
    var place: Place { theme.place }
    private let ground = SCNNode(), water = SCNNode(), traffic = SCNNode()
    private var groundTile: Float = 60, waterMat: SCNMaterial?, trafficMat: SCNMaterial?, flow: Float = 0
    private var photoTurn = 0, used = Set<ObjectIdentifier>()
    private var buildAs: Place?                                            // the Last Run's world: whose builder is at work just now (its faces are that world's)

    /// A city's surroundings, built off the main thread (and waited for, if asked for on it). At launch nothing has been drawn yet, so
    /// SceneKit has only stand-ins for its shapes and the city is left unmerged (TrueMesh); Game.remakeCity builds it again later.
    static func make(_ t: Theme) -> Scenery {
        guard Thread.isMainThread else { return built(t) }
        var made: Scenery?; let done = DispatchSemaphore(value: 0)             // (a real hop to another thread: `sync` would run it right here)
        DispatchQueue.global(qos: .userInitiated).async { made = built(t, wait: false); done.signal() }      // (the main thread waiting on it, it does not wait on the drawing thread)
        done.wait(); return made!
    }
    /// Built, and counted how much of it could not be merged.
    static func built(_ t: Theme, wait: Bool = true) -> Scenery { let (s, n) = TrueMesh.building(wait: wait) { Scenery(t) }; s.standIns = n; return s }
    /// How many of its pieces are left unmerged for want of their true meshes (built before anything was drawn: the first city of a
    /// launch). Such a city is built again once drawing has begun (Game.remakeCity).
    private(set) var standIns = 0
    /// Builds the whole of a city's surroundings. Safe to call off the render thread: nothing here is in the scene yet.
    init(_ t: Theme) {
        theme = t; drop = t.drop
        root.addChildNode(turn)
        buildGround()
        switch t.place {
        case .newYork: newYork()
        case .tokyo: tokyo()
        case .desMoines: desMoines()
        case .beijing: beijing()
        case .paris: paris()
        case .london: london()
        case .cairo: cairo()
        case .starryNight: starryNight()
        case .codeCity: codeCity()
        case .lineCity: lineCity()
        case .ukiyoe: ukiyoe()
        case .moon: moonBase()
        case .inkWash: inkWash()
        case .glass: glassWorld()
        case .upsideDown: upsideDown()
        case .broken: broken()
        case .tube: tubeWorld()
        case .song: songWorld()
        case .timeTravel: timeWorld()
        case .blueprint: blueprintWorld()
        case .silhouette: silhouetteWorld()
        case .thermal: thermalWorld()
        case .comic: comicWorld()
        case .lastRun: lastWorld()
        }
        lay(from: 0)
        #if DEBUG
        var nodes = 0, calls = 0, tris = 0, mats = Set<ObjectIdentifier>()
        root.enumerateHierarchy { n, _ in guard let g = n.geometry, !n.isHidden else { return }; nodes += 1; calls += g.elements.count; tris += g.elements.reduce(0) { $0 + $1.primitiveCount }; for m in g.materials { mats.insert(ObjectIdentifier(m)) } }
        NSLog("BR scenery %@: %d nodes, %d draws, %d tris, %d materials%@", t.name, nodes, calls, tris, mats.count, Thread.isMainThread ? " (main)" : "")
        #endif
    }

    // MARK: Keeping it going

    /// Sets everything out afresh, as for the start of a run at z.
    func lay(from z: Float) { for l in lanes { l.end = z - 170 - rnd(0, 16); for it in l.items { put(it, l) } } }

    private func put(_ it: Item, _ l: Lane) {
        let d = l.dist + (l.wobble > 0 ? rnd(0, l.wobble) : 0), z = l.end + it.w / 2
        it.node.simdPosition = V3(l.side * d, 0, z)
        if theme.place == .timeTravel, it.node.childNodes.count == Era.allCases.count { let e = Era.at(z).rawValue; for (i, c) in it.node.childNodes.enumerated() { c.isHidden = i != e } }      // Through Time: what it was in the age it stands in
        if let ad = it.ad { ad.simdPosition = V3(l.side * (d + 3), it.h, z); ad.simdEulerAngles = V3(0, .pi + l.side * 0.55, 0) }
        l.end += it.w + rnd(l.gap.lowerBound, l.gap.upperBound)
    }

    /// What he has left well behind is stood up again ahead; the ground slides along under him a tile at a time; the river runs and the traffic moves.
    func update(cam: V3, dt: Float) {
        let ahead = Float(theme.haze.1) + 40
        if lanes.contains(where: { l in l.items.first.map { $0.node.simdPosition.z - $0.w / 2 > cam.z - 20 } ?? false }) { lay(from: cam.z) }      // he is back behind them all (a new run in the same city: they were left where the last one ended): set out round him again, or the street is empty until he catches them up
        for l in lanes { while let first = l.items.first, first.node.simdPosition.z + first.w / 2 < cam.z - 95, l.end < cam.z + ahead { l.items.removeFirst(); put(first, l); l.items.append(first) } }
        let gx = (cam.x / groundTile).rounded() * groundTile, gz = (cam.z / groundTile).rounded() * groundTile
        ground.simdPosition = V3(gx, 0, gz); traffic.simdPosition = V3(gx, 0.3, gz); mirrorGround.simdPosition = V3(-gx, 0, gz)
        if theme.place == .tube {                                       // the tube and its sun-line go along with him (the map a whole tile at a time, so it never slides)
            tubeShell.simdPosition = V3(0, Art.TB.axis, (cam.z / 88).rounded() * 88); sunLine.simdPosition = V3(0, Art.TB.axis, cam.z)
        }
        if theme.place == .upsideDown { riseMat.diffuse.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(1, 6, 1), SCNMatrix4MakeTranslation(0, flow * 0.6, 0)); riseMat.emission.contentsTransform = riseMat.diffuse.contentsTransform }
        if let at = theme.waterAt { water.simdPosition = V3(at + 46, 0.25, (cam.z / 30).rounded() * 30) }
        flow += dt
        waterMat?.diffuse.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(3, 40, 1), SCNMatrix4MakeTranslation(flow * 0.02, flow * 0.05, 0))
        trafficMat?.emission.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(24, 24, 1), SCNMatrix4MakeTranslation(0, (flow * 0.035).truncatingRemainder(dividingBy: 1), 0))
    }

    /// Code City: the code on every tower runs down its face.
    func scrollCode(_ t: Float) {
        guard theme.place == .codeCity else { return }
        let m = SCNMatrix4MakeTranslation(0, -t * 0.12, 0)
        for w in windows { w.emission.contentsTransform = m }
    }
    /// The hour of the day: everything takes its tint, and the windows come on as it darkens.
    func setLook(tint: UIColor, glow: CGFloat, night: Float) {
        for m in tinted { m.multiply.contents = tint }
        for m in windows { m.emission.intensity = theme.place == .codeCity ? 1.25 : max(0, glow - 0.3) * 1.5 }        // by day no window is lit; they come on with the dusk (in Code City the code always runs)
        traffic.opacity = CGFloat(0.25 + 0.75 * night)
        if theme.place == .tube { sunLineMat.emission.intensity = CGFloat(1.6 - 1.2 * night); sunLineMat.diffuse.contents = UIColor(hex: 0xfff6e2).mixed(UIColor(hex: 0x8a9ad8), CGFloat(night)) }      // the colony's night: the sun-line turns to a moon
    }

    // MARK: Materials

    private func keep(_ key: String, _ make: () -> SCNMaterial) -> SCNMaterial {
        if let m = made[key] { return m }
        let m = make(); made[key] = m; tinted.append(m); return m
    }
    /// One of the painted surfaces (Art.skin), tiled; `bump` gives it relief under the sun.
    private func skin(_ name: String, bump: Float = 0, shine: CGFloat = 0) -> SCNMaterial {
        keep("s." + name) {
            let photo = SCNMaterial()
            if Art.real(photo, skin: name) { return photo }                 // a photographed surface where there is one; otherwise the painted one
            let img = Art.skin(name), m = Art.material(img, lighting: shine > 0 ? .blinn : .lambert, repeats: true)
            if bump > 0 { m.normal.contents = Art.relief(name, img, depth: bump); m.normal.wrapS = .repeat; m.normal.wrapT = .repeat }
            if shine > 0 { m.specular.contents = UIColor(white: shine, alpha: 1); m.shininess = 0.4 }
            return m
        }
    }
    /// One of the city's own facades, whose windows light up at night.
    private func face(_ v: Int) -> SCNMaterial {
        let p = buildAs ?? theme.place
        return keep("f\(p.rawValue).\(v)") { let m = SCNMaterial(); Art.facade(m, p, v); windows.append(m); return m }
    }
    private func col(_ hex: UInt32) -> SCNMaterial { keep("c\(hex)") { let m = SCNMaterial(); Art.solid(m, hex, metal: Art.isGold(hex)); return m } }
    /// Foliage: cards of photographed leaves with ragged edges, cut out where the picture is clear.
    private func leaves(_ kind: Int) -> SCNMaterial {
        keep("leaves\(kind)") {
            let m = SCNMaterial(); m.lightingModel = .physicallyBased; m.diffuse.contents = Art.leafCard(kind); m.roughness.contents = 1.0; m.metalness.contents = 0.0; m.diffuse.intensity = 0.8      // leaves are matt: any shine and a tree looks frosted
            m.isDoubleSided = true; m.writesToDepthBuffer = true
            m.shaderModifiers = [.surface: "if (_surface.diffuse.a < 0.4) { discard_fragment(); }"]       // where the card is clear there is no leaf: nothing is drawn
            return m
        }
    }
    /// Something that gives its own light: neon, lamps, warning lights. It is not dimmed with the day.
    private func lit(_ hex: UInt32, _ glow: CGFloat = 1.6) -> SCNMaterial {
        if let m = made["l\(hex)"] { return m }
        let m = Art.material(UIColor(hex: hex), lighting: .constant, emission: UIColor(hex: hex), glow: glow); made["l\(hex)"] = m; return m
    }
    private func glass() -> SCNMaterial {
        keep("glass") {
            let photo = SCNMaterial()
            if Art.real(photo, theme.place == .tokyo ? "Facade005" : "Facade001", per: 13) { return photo }      // a photographed curtain wall: its metalness map makes the glass mirror the sky
            let img = Art.skin("glassA"), m = Art.material(img, lighting: .blinn, emission: Art.facade(.desMoines, 2, lit: true), glow: 0.3, repeats: true)
            m.specular.contents = UIColor(white: 0.9, alpha: 1); m.shininess = 0.7; m.fresnelExponent = 2.4
            m.reflective.contents = Art.sky(theme.a); m.reflective.intensity = 0.45
            windows.append(m); return m
        }
    }

    // MARK: Shapes

    /// A box standing on the ground at `p`: its front (towards the course) at z = p.z, running back l metres. Its walls repeat every `tile` metres.
    private func slab(_ w: Float, _ h: Float, _ l: Float, _ wall: SCNMaterial, _ top: SCNMaterial, tile: Float = 8, at p: V3 = V3(0, 0, 0)) -> SCNNode {
        let n = SCNNode(geometry: Art.block(w: w, h: h, l: l, top: top, side: wall, tile: tile, topTile: tile)); n.simdPosition = p + V3(0, h, 0); n.castsShadow = false; return n
    }
    /// A roof with its eaves at `p`: a rectangle w by l rising h to a smaller one, `tx` by `tz` across (a ridge if one of them is 0):
    /// gabled, hipped or mansard according to those. It overhangs the walls by `over`.
    private func hat(_ w: Float, _ l: Float, _ h: Float, tx: Float, tz: Float, _ m: SCNMaterial, tile: Float = 8, over: Float = 0.4, at p: V3 = V3(0, 0, 0)) -> SCNNode {
        let bx = w / 2 + over, bz = l / 2 + over, ax = tx / 2, az = tz / 2
        var pos: [SCNVector3] = [], nor: [SCNVector3] = [], uv: [CGPoint] = [], idx: [UInt32] = []
        func quad(_ a: V3, _ b: V3, _ c: V3, _ d: V3) {
            let n = simd_normalize(simd_cross(b - a, d - a)), i = UInt32(pos.count), run = simd_length(b - a), rise = simd_length(d - a), slip = simd_dot(d - a, simd_normalize(b - a))
            for (q, t) in [(a, (Float(0), Float(0))), (b, (run, 0)), (c, (slip + simd_length(c - d), rise)), (d, (slip, rise))] {
                pos.append(SCNVector3(q.x, q.y, q.z)); nor.append(SCNVector3(n.x, n.y, n.z)); uv.append(CGPoint(x: CGFloat(t.0 / tile), y: CGFloat(t.1 / tile)))
            }
            idx += [i, i + 1, i + 2, i, i + 2, i + 3]
        }
        quad(V3(bx, 0, -bz), V3(-bx, 0, -bz), V3(-ax, h, -az), V3(ax, h, -az)); quad(V3(-bx, 0, bz), V3(bx, 0, bz), V3(ax, h, az), V3(-ax, h, az))
        quad(V3(-bx, 0, -bz), V3(-bx, 0, bz), V3(-ax, h, az), V3(-ax, h, -az)); quad(V3(bx, 0, bz), V3(bx, 0, -bz), V3(ax, h, -az), V3(ax, h, az))
        if tx > 0 && tz > 0 { quad(V3(ax, h, -az), V3(-ax, h, -az), V3(-ax, h, az), V3(ax, h, az)) }
        let g = SCNGeometry(sources: [SCNGeometrySource(vertices: pos), SCNGeometrySource(normals: nor), SCNGeometrySource(textureCoordinates: uv)], elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
        m.isDoubleSided = true; g.materials = [m]
        let n = SCNNode(geometry: g); n.simdPosition = p + V3(0, 0, l / 2); n.castsShadow = false; return n
    }
    @discardableResult private func add(_ g: SCNGeometry, _ m: SCNMaterial, to n: SCNNode, at p: V3, turn: V3 = V3(0, 0, 0), scale: V3 = V3(1, 1, 1)) -> SCNNode {
        g.materials = [m]; let c = SCNNode(geometry: g); c.simdPosition = p; c.simdEulerAngles = turn; c.simdScale = scale; c.castsShadow = false; n.addChildNode(c); return c
    }
    private func cyl(_ r: Float, _ h: Float, segs: Int = 14) -> SCNCylinder { let c = SCNCylinder(radius: CGFloat(r), height: CGFloat(h)); c.radialSegmentCount = segs; return c }
    private func cone(_ r0: Float, _ r1: Float, _ h: Float, segs: Int = 12) -> SCNCone { let c = SCNCone(topRadius: CGFloat(r1), bottomRadius: CGFloat(r0), height: CGFloat(h)); c.radialSegmentCount = segs; return c }
    private func ball(_ r: Float, segs: Int = 12) -> SCNSphere { let s = SCNSphere(radius: CGFloat(r)); s.segmentCount = segs; return s }
    private func flat(_ n: SCNNode) -> SCNNode {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "noMerge") { n.enumerateHierarchy { k, _ in k.castsShadow = false }; return n }      // `-noMerge YES` (testing): the pieces as they are, to compare
        #endif
        let f = n.mergedOnCPU() ?? n.flattenedSafely(); f.castsShadow = false
        if f === n { n.enumerateHierarchy { k, _ in k.castsShadow = false } }
        return f
    }

    /// A tree. 0: a broad crown, 1: a pine, 2: a palm, 3: a poplar or cypress. The trunk is solid; the foliage is dozens of leaf cards.
    private func tree(_ kind: Int, _ s: Float) -> SCNNode {
        let n = SCNNode(), bark = skin("bark"), leaf = leaves(kind)
        func card(_ w: Float, _ h: Float, at p: V3, turn: V3) { add(SCNPlane(width: CGFloat(w * s), height: CGFloat(h * s)), leaf, to: n, at: p * s, turn: turn) }
        switch kind {
        case 1:
            add(cone(0.2 * s, 0.06 * s, 7.4 * s, segs: 6), bark, to: n, at: V3(0, 3.7 * s, 0))
            for tier in 0..<6 { let w = 3.6 - Float(tier) * 0.5, y = 2.2 + Float(tier) * 0.95; for k in 0..<3 { card(w, 1.9, at: V3(0, y, 0), turn: V3(0, Float(k) * 1.047 + Float(tier) * 0.5, 0)) } }
        case 2:
            add(cyl(0.2 * s, 7 * s, segs: 6), bark, to: n, at: V3(0, 3.5 * s, 0), turn: V3(0, 0, 0.06))
            for i in 0..<10 { let a = Float(i) * 0.628 + 0.2, droop: Float = i % 2 == 0 ? 0.55 : 0.2; card(3.8, 1.5, at: V3(cos(a) * 1.6 - 0.2, 6.9 - droop * 0.9, sin(a) * 1.6), turn: V3(0, -a, -droop)) }
        case 3:
            add(cyl(0.14 * s, 2.4 * s, segs: 6), bark, to: n, at: V3(0, 1.2 * s, 0))
            for k in 0..<4 { card(2.3, 8.6, at: V3(0, 5.6, 0), turn: V3(0, Float(k) * 0.785, 0)) }
        default:
            add(cone(0.3 * s, 0.14 * s, 4.2 * s, segs: 7), bark, to: n, at: V3(0, 2.1 * s, 0))
            for (dx, dz) in [(0.5, 0.2), (-0.4, 0.35), (0.1, -0.5)] as [(Float, Float)] { add(cyl(0.09 * s, 2.4 * s, segs: 5), bark, to: n, at: V3(dx * 1.6 * s, 4.4 * s, dz * 1.6 * s), turn: V3(dz * 1.1, 0, -dx * 1.1)) }
            for i in 0..<14 {                                               // boughs all through the crown, facing every way
                let a = Float(i) * 2.4, r: Float = i < 4 ? 0.5 : 1.75, y = 4.3 + Float((i * 7) % 5) * 0.5
                card(3.3, 3.0, at: V3(cos(a) * r, y, sin(a) * r), turn: V3(Float((i * 5) % 3 - 1) * 0.45, a * 1.7, 0))
            }
        }
        return n
    }
    /// A group of trees as one thing to stand beside the course.
    /// Real shrubs (photoscans) along a field edge, and a big stone at the end of the row.
    private func brush(_ count: Int, rock: Bool) -> Proto {
        let n = SCNNode()
        for i in 0..<count {
            guard let s = Models.node(["shrub_a", "shrub_b", "shrub_c"][i % 3], height: rnd(1.5, 2.4), yaw: rnd(0, 6.28)) else { continue }
            s.simdPosition = V3(Float(i) * 2.4 + rnd(-0.6, 0.6), 0, rnd(0, 3)); n.addChildNode(s)
        }
        if rock, let b = Models.node("boulder", height: rnd(1.3, 2.2), yaw: rnd(0, 6.28)) { b.simdPosition = V3(Float(count) * 2.4 + 1, 0, rnd(1, 4)); n.addChildNode(b) }
        return (flat(n), Float(count) * 2.4 + 3, 2)
    }
    /// Palm-like trees (photoscanned) standing in a group in front of the flats.
    private func palms(_ count: Int) -> Proto {
        let n = SCNNode()
        for i in 0..<count {
            guard let t = Models.node("quiver", height: rnd(5, 8), yaw: rnd(0, 6.28)) else { continue }
            t.simdPosition = V3(Float(i) * 3.5 + rnd(-1, 1), 0, rnd(0, 4)); n.addChildNode(t)
        }
        return (flat(n), Float(count) * 3.5 + 2, 7)
    }
    private func grove(_ kind: Int, _ count: Int, _ s: Float, spread: Float) -> Proto {
        let n = SCNNode()
        for i in 0..<count { let t = tree(kind, s * rnd(0.8, 1.25)); t.simdPosition = V3((Float(i) - Float(count - 1) / 2) * spread + rnd(-1, 1), 0, rnd(0, spread)); n.addChildNode(t) }
        return (flat(n), Float(count) * spread, 6 * s)
    }

    /// One of his photos up on posts, turned to face him as he runs up. `lift`: how far the posts go down below it.
    private func billboard(lift: Float) -> SCNNode {
        let n = SCNNode()
        guard let ph = Art.openPhoto(photoTurn * 7 + theme.place.rawValue * 13) else { return n }      // one he has unlocked
        photoTurn += 1
        let (fw, fh) = Art.photoSize(ph.aspect, 9), steel = theme.place == .glass || theme.place == .blueprint, hue: UInt32 = steel ? (theme.place == .blueprint ? 0xe8f4ff : 0xe2e8ea) : [0x7df9ff, 0xff5fa8, 0xffc61a][photoTurn % 3]      // in Glass World a plain steel frame: nothing there is coloured
        let f = Art.framed(ph, size: 9, frame: lit(hue, steel ? 0.5 : 1.1), bothSides: true); f.simdPosition = V3(0, 1.6 + fh / 2, 0); n.addChildNode(f)
        for dx in [-fw * 0.36, fw * 0.36] { add(cyl(0.2, lift + 1.8, segs: 6), col(0x23263a), to: n, at: V3(dx, 0.9 - lift / 2, -0.15)) }
        return n
    }

    private func lane(_ dist: Float, wobble: Float = 0, gap: ClosedRange<Float>, sides: [Float] = [1, -1], span: Float = 470, ads every: Int = 0, _ pick: (Int) -> Proto) {
        let span = max(span, Float(theme.haze.1) + 140)                   // reach past where the haze swallows everything, or the row is seen to end and buildings pop up out of nothing
        for s in sides {
            let l = Lane(dist, wobble, gap, s); var covered: Float = 0, i = s > 0 ? 0 : 5
            while covered < span {
                let p = pick(i), fresh = used.insert(ObjectIdentifier(p.node)).inserted         // the first of each kind is the thing itself; the rest are copies of it
                let it = Item(fresh ? p.node : p.node.clone(), p); it.node.simdEulerAngles = V3(0, s * .pi / 2, 0); holder.addChildNode(it.node)
                if drop < 30, dist < 62 { it.node.castsShadow = true; it.node.enumerateChildNodes { c, _ in c.castsShadow = true } }      // near enough, and the ground close enough below, for its shadow to be seen
                if every > 0, i % every == every - 1, it.h > drop - 12, it.h < drop + 14 {
                    let alone = it.node.geometry == nil && it.node.childNodes.isEmpty, ad = billboard(lift: alone ? it.h : 0); it.ad = ad; holder.addChildNode(ad)
                }
                l.items.append(it); covered += it.w + (gap.lowerBound + gap.upperBound) / 2; i += 1
            }
            lanes.append(l)
        }
    }
    /// Billboards of him on tall posts, for places with nothing as high as the course to stand them on.
    private func roadsideAds(_ dist: Float) {
        lane(dist - 3, gap: 70...130, span: 400, ads: 1) { [self] _ in (SCNNode(), 8, drop + 1) }
    }

    // MARK: The ground

    private func buildGround() {
        let p = theme.place
        let (name, tile): (String, Float) = p == .desMoines ? ("field", 128) : p == .cairo ? ("sand", 90) : p == .beijing ? ("paving", 28) : p == .starryNight ? ("vgfield", 36) : ("asphalt", 64)
        groundTile = tile
        let plane = SCNPlane(width: 2200, height: 2200), reps = SCNMatrix4MakeScale(2200 / tile, 2200 / tile, 1)
        let m: SCNMaterial
        if p.world, let img = Art.worldGround(p) {                         // the five worlds: the sea, the dust, the lake, the grass, the desk
            m = keep("ground") { let g = Art.material(img, lighting: p.flat ? .constant : .lambert, repeats: true); g.diffuse.contentsTransform = reps; Art.worldStyle(g, p); return g }
        } else if p == .lineCity {                                          // paper, the streets drawn as lines
            m = keep("ground") { let g = Art.material(Art.lineGround, lighting: .constant, repeats: true); g.diffuse.contentsTransform = reps; return g }
        } else if p == .codeCity {                                          // the streets far below: a green grid on black, glowing
            m = keep("ground") { let g = Art.material(Art.codeGround, lighting: .constant, emission: Art.codeGround, glow: 0.8, repeats: true); g.diffuse.contentsTransform = reps; g.emission.contentsTransform = reps; return g }
        } else if name == "field", Art.realFile("Grass004_c") != nil {            // real grass close to, and the pattern of the fields laid over it as a stain
            m = SCNMaterial(); Art.real(m, skin: "grass", unit: 2200)
            let fields = Art.once("fieldstain") { Art.image(1024, 1024) { g, w, h in Art.skin("field").draw(in: CGRect(x: 0, y: 0, width: w, height: h)); g.setFillColor(UIColor(white: 1, alpha: 0.5).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) } }
            m.multiply.contents = fields; m.multiply.wrapS = .repeat; m.multiply.wrapT = .repeat; m.multiply.mipFilter = .linear; m.multiply.contentsTransform = reps
        } else if name == "asphalt" {                                       // the street plan is painted; real tarmac gives it its grain
            m = keep("ground") { Art.material(Art.skin(name), repeats: true) }
            m.lightingModel = .physicallyBased; m.roughness.contents = 0.85; m.metalness.contents = 0.0
            m.normal.contents = Art.realFile("Asphalt025C_n"); m.normal.wrapS = .repeat; m.normal.wrapT = .repeat; m.normal.mipFilter = .linear
            m.diffuse.contentsTransform = reps; m.normal.contentsTransform = SCNMatrix4MakeScale(2200 / 5, 2200 / 5, 1)
        } else {
            m = keep("ground") { let g = SCNMaterial(); if !Art.real(g, skin: name, unit: 2200) { g.diffuse.contents = Art.skin(name); g.diffuse.wrapS = .repeat; g.diffuse.wrapT = .repeat; g.diffuse.contentsTransform = reps }; return g }
        }
        plane.materials = [m]; ground.geometry = plane; ground.simdEulerAngles = V3(-.pi / 2, 0, 0); ground.castsShadow = false; turn.addChildNode(ground)
        if name == "asphalt" {                                             // headlights and tail lights moving along the avenues
            let cars = SCNPlane(width: 2200, height: 2200), tm = SCNMaterial()
            tm.lightingModel = .constant; tm.diffuse.contents = UIColor.black; tm.emission.contents = Art.traffic; tm.emission.intensity = 1.5
            tm.emission.wrapS = .repeat; tm.emission.wrapT = .repeat; tm.blendMode = .add; tm.writesToDepthBuffer = false
            cars.materials = [tm]; traffic.geometry = cars; traffic.simdEulerAngles = V3(-.pi / 2, 0, 0); traffic.castsShadow = false; turn.addChildNode(traffic); trafficMat = tm
        }
        if theme.waterAt != nil {
            let wide: CGFloat = 92, wp = SCNPlane(width: wide, height: 1200), wm = Art.material(Art.skin("water"), lighting: .blinn, repeats: true)
            wm.specular.contents = UIColor(white: 0.85, alpha: 1); wm.shininess = 0.9; wm.reflective.contents = Art.sky(theme.a); wm.reflective.intensity = 0.55; wm.fresnelExponent = 1.6
            wp.materials = [wm]; water.geometry = wp; water.simdEulerAngles = V3(-.pi / 2, 0, 0); water.castsShadow = false; turn.addChildNode(water)
            waterMat = wm; tinted.append(wm)
        }
    }

    // MARK: The cities

    /// Roof-top clutter that goes with most cities: a block of plant, vents.
    private func plant(on n: SCNNode, w: Float, l: Float, at y: Float) {
        n.addChildNode(slab(w * 0.3, 1.6, l * 0.25, col(0x8d9299), col(0x6a6f76), at: V3(-w * 0.2, y, l * 0.5)))
        for i in 0..<2 { add(cyl(0.5, 1.2, segs: 8), col(0xb4b9bd), to: n, at: V3(w * 0.2 + Float(i) * 1.6, y + 0.6, l * 0.3)) }
    }

    private func newYork() {
        let tar = skin("tar"), brick = skin("brickNY", bump: 1.5)
        func tank(at p: V3) -> SCNNode {                                    // the wooden water tank every old New York roof carries
            let n = SCNNode(); n.simdPosition = p
            for (dx, dz) in [(-1, -1), (1, -1), (-1, 1), (1, 1)] as [(Float, Float)] { add(cyl(0.1, 3, segs: 5), col(0x2a2c30), to: n, at: V3(dx, 1.5, dz)) }
            add(cyl(1.6, 3.2), skin("tank"), to: n, at: V3(0, 4.6, 0)); add(cone(1.75, 0.05, 1.3), col(0x4a3a2c), to: n, at: V3(0, 6.85, 0)); return n
        }
        func tower(_ w: Float, _ l: Float, _ h: Float, _ m: SCNMaterial, steps: Int, spire: Bool = false, tanks: Bool = false) -> Proto {
            let n = SCNNode(); n.addChildNode(slab(w, h, l, m, tar))
            var top = h, cw = w, cl = l
            for _ in 0..<steps { let sh = cw * 0.85; cw *= 0.7; cl *= 0.7; n.addChildNode(slab(cw, sh, cl, m, tar, at: V3(0, top, (l - cl) / 2))); top += sh }
            if spire { add(cone(cw * 0.2, 0.08, cw * 1.8, segs: 8), col(0xaab3bd), to: n, at: V3(0, top + cw * 0.9, l / 2)) }
            if tanks { n.addChildNode(tank(at: V3(w * 0.22, top, l * 0.4))) } else { plant(on: n, w: cw, l: cl, at: top) }
            return (flat(n), w, h)
        }
        let near: [Proto] = [tower(18, 22, drop - 7, brick, steps: 0, tanks: true), tower(22, 24, drop + 3, face(0), steps: 1), tower(16, 20, drop - 2, face(1), steps: 0, tanks: true),
                             tower(24, 26, drop + 22, glass(), steps: 0), tower(20, 22, drop + 9, face(2), steps: 1, tanks: true), tower(18, 22, drop + 46, face(0), steps: 2)]
        lane(13, gap: 2.5...7, ads: 2) { near[$0 % near.count] }
        let mid: [Proto] = [tower(28, 30, drop + 30, face(1), steps: 2), tower(26, 28, drop + 85, glass(), steps: 1), tower(30, 30, drop + 55, face(0), steps: 3, spire: true), tower(24, 26, drop + 12, brick, steps: 0, tanks: true)]
        lane(48, gap: 5...12) { mid[$0 % mid.count] }
        let far: [Proto] = [tower(40, 40, drop + 120, face(0), steps: 3, spire: true), tower(36, 36, drop + 190, glass(), steps: 1), tower(44, 40, drop + 70, face(2), steps: 2), tower(34, 34, drop + 150, face(1), steps: 2, spire: true)]
        lane(104, wobble: 30, gap: 8...26) { far[$0 % far.count] }
    }

    private func tokyo() {
        let tar = skin("tar")
        func sign(_ k: Int, on n: SCNNode, at p: V3, h: Float) {             // a neon sign hung out from the front, one character under another
            let img = Art.skin("vsign\(k % 4)"), m = Art.material(img, lighting: .constant, emission: img, glow: 1.1); m.isDoubleSided = true
            let chars = Float(img.size.height / img.size.width), sw = h / chars
            add(SCNPlane(width: CGFloat(sw), height: CGFloat(h)), m, to: n, at: V3(p.x, p.y, -sw / 2 - 0.15), turn: V3(0, .pi / 2, 0))
        }
        func block(_ w: Float, _ l: Float, _ h: Float, _ v: Int, signs: Int) -> Proto {
            let n = SCNNode(); n.addChildNode(slab(w, h, l, v < 3 ? face(v) : glass(), tar)); plant(on: n, w: w, l: l, at: h)
            for i in 0..<signs { sign(v + i, on: n, at: V3((i == 0 ? -1 : 1) * (w / 2 - 0.2), h - 8 - Float(i) * 3, -0.9), h: 9) }
            if signs > 0 { add(SCNBox(width: CGFloat(w + 0.3), height: 0.4, length: 0.4, chamferRadius: 0), lit([0xff5fa8, 0x7df9ff, 0xffc61a][v % 3], 1.5), to: n, at: V3(0, h - 0.4, -0.1)) }
            return (flat(n), w, h)
        }
        let near: [Proto] = [block(11, 14, drop - 6, 0, signs: 2), block(14, 16, drop + 4, 1, signs: 1), block(9, 13, drop - 2, 2, signs: 2), block(13, 15, drop + 13, 0, signs: 1), block(10, 14, drop - 10, 1, signs: 2), block(12, 16, drop + 1, 2, signs: 2)]
        lane(12.5, gap: 1...3.5, ads: 2) { near[$0 % near.count] }
        let mid: [Proto] = [block(20, 22, drop + 14, 1, signs: 1), block(18, 20, drop + 2, 0, signs: 2), block(24, 24, drop + 40, 3, signs: 0), block(16, 20, drop + 22, 2, signs: 1)]
        lane(40, gap: 3...9) { mid[$0 % mid.count] }
        func high(_ w: Float, _ h: Float) -> Proto {                         // the towers of Shinjuku, a red light winking on each
            let n = SCNNode(); n.addChildNode(slab(w, h, w, glass(), tar)); n.addChildNode(slab(w * 0.5, h * 0.12, w * 0.5, glass(), tar, at: V3(0, h, w * 0.25)))
            add(ball(0.7, segs: 6), lit(0xff3a2a, 2.2), to: n, at: V3(0, h * 1.12 + 1, w / 2)); return (flat(n), w, h)
        }
        let far: [Proto] = [high(30, drop + 110), high(34, drop + 150), high(28, drop + 70)]
        lane(92, wobble: 26, gap: 10...30) { far[$0 % far.count] }
    }

    private func desMoines() {
        let barnSkin = skin("barn", bump: 1.2), tin = skin("tin", bump: 2), bin = skin("bin", bump: 1.5, shine: 0.3), shingle = skin("shingle", bump: 1.5), white = skin("siding", bump: 0.8)
        func barn(_ w: Float) -> Proto {                                    // a red barn under a gambrel roof, with its silo
            let n = SCNNode(), l: Float = 11
            n.addChildNode(slab(w, 4.6, l, barnSkin, tin)); n.addChildNode(hat(w, l, 2.6, tx: w, tz: l * 0.56, tin, at: V3(0, 4.6, 0)))
            n.addChildNode(hat(w, l * 0.56, 1.5, tx: w, tz: 0, tin, over: 0.05, at: V3(0, 7.2, l * 0.22)))
            add(cyl(2.3, 11, segs: 16), bin, to: n, at: V3(w / 2 + 3.4, 5.5, 4)); add(ball(2.3), col(0xb9bec2), to: n, at: V3(w / 2 + 3.4, 11, 4), scale: V3(1, 0.5, 1))
            return (flat(n), w + 9, 8.7)
        }
        func house() -> Proto {                                             // a white farmhouse with a porch, and the shade trees it stands in
            let n = SCNNode()
            n.addChildNode(slab(9, 5.6, 8, white, shingle, tile: 5.6)); n.addChildNode(hat(9, 8, 2.8, tx: 9, tz: 0, shingle, at: V3(0, 5.6, 0)))
            n.addChildNode(slab(9.6, 0.25, 2.4, col(0xe8e4da), col(0x9a9a92), at: V3(0, 2.7, -2.4))); for dx in [-4.4, -1.5, 1.5, 4.4] as [Float] { add(cyl(0.1, 2.7, segs: 5), col(0xf2efe6), to: n, at: V3(dx, 1.35, -2.2)) }
            add(SCNBox(width: 0.8, height: 2.2, length: 0.8, chamferRadius: 0), skin("brickNY"), to: n, at: V3(2.5, 8.2, 4))
            for (dx, dz, s) in [(-9, 3, 1.4), (9, 9, 1.7), (-6, 13, 1.2)] as [(Float, Float, Float)] { let t = tree(0, s); t.simdPosition = V3(dx, 0, dz); n.addChildNode(t) }
            return (flat(n), 22, 8.4)
        }
        func bins() -> Proto {                                              // a row of steel grain bins with the leg that fills them
            let n = SCNNode()
            for i in 0..<3 { let r: Float = i == 1 ? 3.6 : 2.9, h: Float = i == 1 ? 9 : 7, x = Float(i - 1) * 7.6
                add(cyl(r, h, segs: 18), bin, to: n, at: V3(x, h / 2, 5)); add(cone(r + 0.15, 0.3, r * 0.55, segs: 18), col(0xb4b9bd), to: n, at: V3(x, h + r * 0.275, 5)) }
            add(SCNBox(width: 0.5, height: 15, length: 0.5, chamferRadius: 0), col(0x9aa0a6), to: n, at: V3(0, 7.5, 9.5)); add(SCNBox(width: 15.5, height: 0.3, length: 0.3, chamferRadius: 0), col(0x9aa0a6), to: n, at: V3(0, 12.5, 7.5), turn: V3(0.2, 0, 0))
            return (flat(n), 24, 9)
        }
        func bales() -> Proto {
            let n = SCNNode(); for i in 0..<5 { add(cyl(0.9, 1.5, segs: 10), col(0xc9a94e), to: n, at: V3(Float(i) * 3.1 + rnd(-0.4, 0.4), 0.9, rnd(0, 6)), turn: V3(0, rnd(0, 3), .pi / 2)) }
            return (flat(n), 16, 2)
        }
        let near: [Proto] = [barn(13), grove(0, 3, 1.5, spread: 6), brush(4, rock: true), house(), bales(), bins(), grove(0, 2, 1.8, spread: 7), brush(3, rock: false), barn(11), grove(1, 4, 1.4, spread: 4)]
        lane(15, wobble: 9, gap: 10...34) { near[$0 % near.count] }
        func elevator() -> Proto {                                          // the co-op grain elevator: concrete silos shoulder to shoulder, the head house on top
            let n = SCNNode(), c = skin("concrete")
            for i in 0..<5 { add(cyl(4, 30, segs: 16), c, to: n, at: V3(Float(i - 2) * 7.6, 15, 6)) }
            n.addChildNode(slab(38, 5, 7, c, col(0x8a8a86), at: V3(0, 30, 2.5))); n.addChildNode(slab(7, 14, 7, c, col(0x8a8a86), at: V3(-12, 30, 2.5)))
            return (flat(n), 44, 30)
        }
        func waterTower() -> Proto {
            let n = SCNNode(); for a in 0..<4 { let t = Float(a) * .pi / 2 + 0.78; add(cyl(0.3, 26, segs: 6), col(0xd8dce0), to: n, at: V3(cos(t) * 4, 13, 6 + sin(t) * 4)) }
            add(cyl(0.9, 26, segs: 8), col(0xd8dce0), to: n, at: V3(0, 13, 6)); add(ball(1, segs: 18), col(0xe8ecf0), to: n, at: V3(0, 29, 6), scale: V3(6.5, 4.2, 6.5))
            return (flat(n), 16, 0)
        }
        let mid: [Proto] = [grove(0, 5, 1.7, spread: 7), elevator(), barn(14), grove(3, 6, 1.6, spread: 4), waterTower(), house(), grove(0, 4, 2.0, spread: 8), bins()]
        lane(58, wobble: 34, gap: 18...52) { mid[$0 % mid.count] }
        // wind turbines out across the fields, turning
        lane(150, wobble: 90, gap: 50...110, span: 620) { _ in
            let n = SCNNode(), w = col(0xeef1f4); add(cone(1.6, 0.9, 70, segs: 10), w, to: n, at: V3(0, 35, 0)); add(SCNBox(width: 2.2, height: 2.4, length: 6, chamferRadius: 0.4), w, to: n, at: V3(0, 70.5, 0))
            let hub = SCNNode(); hub.simdPosition = V3(0, 70.5, -3.4); hub.simdEulerAngles = V3(0, 0, rnd(0, 6)); n.addChildNode(hub)
            for b in 0..<3 { add(SCNBox(width: 1.6, height: 34, length: 0.4, chamferRadius: 0.2), w, to: hub, at: V3(sin(Float(b) * 2.094) * -17, cos(Float(b) * 2.094) * 17, 0), turn: V3(0, 0, Float(b) * 2.094)) }
            hub.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 6.283, duration: Double(rnd(5, 8))))); n.simdScale = V3(repeating: rnd(0.85, 1.15))
            return (n, 12, 0)
        }
        roadsideAds(10.5)
    }

    private func beijing() {
        let red = skin("redwall"), gold = skin("glazed", bump: 2.5, shine: 0.5), grey = skin("hutongroof", bump: 2.5), brick = skin("greybrick", bump: 1.5), marble = skin("marble", bump: 1)
        /// A hip roof with deep eaves, turned up a little at the corners by a second, shallower skirt.
        func eaves(_ w: Float, _ l: Float, _ h: Float, _ m: SCNMaterial, on n: SCNNode, at y: Float, z: Float) {
            n.addChildNode(hat(w, l, h * 0.34, tx: w * 0.86, tz: l * 0.7, m, over: 1.5, at: V3(0, y, z))); n.addChildNode(hat(w * 0.86, l * 0.7, h * 0.66, tx: w * 0.5, tz: 0, m, over: 0.1, at: V3(0, y + h * 0.34, z + l * 0.15)))
            add(SCNBox(width: CGFloat(w * 0.5 + 0.6), height: 0.5, length: 0.5, chamferRadius: 0.1), m, to: n, at: V3(0, y + h + 0.1, z + l / 2))
        }
        func hall(_ w: Float, _ wallH: Float, tiers: Int) -> Proto {          // a palace hall on its marble terrace, red walls, yellow roofs
            let n = SCNNode(), l: Float = w * 0.5
            n.addChildNode(slab(w + 5, 1.4, l + 5, marble, marble, tile: 4, at: V3(0, 0, 0)))
            n.addChildNode(slab(w, wallH, l, red, col(0x7a1f14), tile: wallH, at: V3(0, 1.4, 2.5)))
            var y = 1.4 + wallH
            eaves(w, l, w * 0.2, gold, on: n, at: y, z: 2.5)
            if tiers > 1 { y += w * 0.07; n.addChildNode(slab(w * 0.8, 2.6, l * 0.72, red, col(0x7a1f14), tile: 2.6, at: V3(0, y, 2.5 + l * 0.14))); y += 2.6; eaves(w * 0.8, l * 0.72, w * 0.19, gold, on: n, at: y, z: 2.5 + l * 0.14) }
            return (flat(n), w + 6, y + w * 0.2)
        }
        func courtyard(_ w: Float) -> Proto {                               // a hutong courtyard house: grey brick, grey tiles, a tree in the yard, a red door
            let n = SCNNode(), l: Float = 15
            for z in [0, l - 4.5] as [Float] { n.addChildNode(slab(w, 3.3, 4.5, brick, col(0x55585d), tile: 3.3, at: V3(0, 0, z))); n.addChildNode(hat(w, 4.5, 1.7, tx: w, tz: 0, grey, at: V3(0, 3.3, z))) }
            for x in [-w / 2 + 2, w / 2 - 2] as [Float] { n.addChildNode(slab(4, 3, l - 9, brick, col(0x55585d), tile: 3, at: V3(x, 0, 4.5))); n.addChildNode(hat(4, l - 9, 1.4, tx: 0, tz: l - 9, grey, at: V3(x, 3, 4.5))) }
            add(SCNBox(width: 1.6, height: 2.3, length: 0.2, chamferRadius: 0), col(0x9a2a1c), to: n, at: V3(w * 0.28, 1.15, -0.1))
            let t = tree(0, 1.0); t.simdPosition = V3(0, 0, l / 2); n.addChildNode(t)
            return (flat(n), w + 1.2, 5)
        }
        let near: [Proto] = [courtyard(17), courtyard(21), hall(24, 6.5, tiers: 1), courtyard(18), grove(3, 4, 1.3, spread: 3.2), courtyard(20), hall(28, 7, tiers: 2), courtyard(16)]
        lane(12.5, gap: 0.8...2.4) { near[$0 % near.count] }
        let mid: [Proto] = [hall(40, 9, tiers: 2), courtyard(22), grove(0, 5, 1.6, spread: 6), hall(30, 7, tiers: 1), courtyard(19), grove(3, 6, 1.5, spread: 3.4)]
        lane(40, wobble: 6, gap: 2...7) { mid[$0 % mid.count] }
        func gate() -> Proto {                                              // a gate tower of the old walls: a brick base with an arch, two storeys of red and green above
            let n = SCNNode(), wall = skin("citywall", bump: 2)
            n.addChildNode(slab(46, 13, 22, wall, col(0x6a6c70))); add(SCNBox(width: 8, height: 9, length: 0.4, chamferRadius: 3.9), col(0x1a1a1e), to: n, at: V3(0, 4.5, -0.15))
            n.addChildNode(slab(38, 6, 15, red, col(0x7a1f14), tile: 6, at: V3(0, 13, 3.5))); eaves(38, 15, 6.5, skin("hutongroof"), on: n, at: 19, z: 3.5)
            n.addChildNode(slab(30, 4, 11, red, col(0x7a1f14), tile: 4, at: V3(0, 22, 5.5))); eaves(30, 11, 6, skin("hutongroof"), on: n, at: 26, z: 5.5)
            return (flat(n), 50, 30)
        }
        let far: [Proto] = [grove(0, 7, 2.2, spread: 8), gate(), grove(0, 6, 2.4, spread: 9), hall(46, 10, tiers: 2), grove(3, 8, 2, spread: 4)]
        lane(88, wobble: 30, gap: 6...22) { far[$0 % far.count] }
        roadsideAds(10)
    }

    /// A terrace of a European street: walls with the city's facade, and a roof of the given shape with chimney stacks along it.
    private func terrace(_ w: Float, _ l: Float, _ wallH: Float, _ v: Int, roof: SCNMaterial, rise: Float, mansard: Bool, pots: UInt32) -> Proto {
        let n = SCNNode(); n.addChildNode(slab(w, wallH, l, face(v), roof))
        n.addChildNode(hat(w, l, rise, tx: w - (mansard ? 2.4 : 0), tz: mansard ? l - 5.4 : 0, roof, over: mansard ? 0.1 : 0.35, at: V3(0, wallH, 0)))
        var x = -w / 2 + 3
        while x < w / 2 - 2 {                                               // a chimney stack every house or two, a row of pots on each
            add(SCNBox(width: 2.2, height: CGFloat(rise + 1.4), length: 0.9, chamferRadius: 0), col(mansard ? 0xcfc4ae : 0x7a4a36), to: n, at: V3(x, wallH + (rise + 1.4) / 2, l / 2))
            for k in 0..<4 { add(cyl(0.16, 0.6, segs: 6), col(pots), to: n, at: V3(x - 0.75 + Float(k) * 0.5, wallH + rise + 1.7, l / 2)) }
            if mansard { for z in [0.9, l - 0.9] as [Float] { add(SCNBox(width: 1.3, height: 1.6, length: 1.2, chamferRadius: 0), roof, to: n, at: V3(x + 3.2, wallH + 1.2, z)) } }      // dormer windows in the slope
            x += rnd(6, 9)
        }
        return (flat(n), w, wallH + rise)
    }
    /// A stone bridge of arches across the river: `l` is how far it reaches.
    private func bridge(_ l: Float, _ stone: SCNMaterial, arches: Int, h: Float) -> Proto {
        let n = SCNNode(); n.addChildNode(slab(11, 1.8, l, stone, col(0x4a4c52), tile: 4, at: V3(0, h - 1.8, 0)))
        for i in 0...arches { n.addChildNode(slab(9, h - 1.8, 4, stone, stone, tile: 4, at: V3(0, 0, Float(i) * (l - 4) / Float(arches)))) }
        for s in [-1, 1] as [Float] { n.addChildNode(slab(0.5, 1.1, l, stone, stone, tile: 4, at: V3(s * 5.4, h, 0))) }
        return (flat(n), 12, 0)
    }

    private func paris() {
        let zinc = skin("zinc", bump: 1.6, shine: 0.25), wallH = drop - 3.2
        let blocks: [Proto] = [terrace(38, 13, wallH, 0, roof: zinc, rise: 3.6, mansard: true, pots: 0xc8653a), terrace(46, 13, wallH + 0.6, 1, roof: zinc, rise: 3.6, mansard: true, pots: 0xc8653a),
                               terrace(32, 13, wallH - 0.5, 2, roof: zinc, rise: 3.4, mansard: true, pots: 0xc8653a), terrace(42, 13, wallH, 1, roof: zinc, rise: 3.8, mansard: true, pots: 0xc8653a)]
        lane(13, gap: 0...0.2, ads: 3) { blocks[$0 % blocks.count] }
        let planes = (0..<4).map { flat(tree(0, 1.5 + Float($0) * 0.13)) }, quay = (0..<4).map { flat(tree(0, 1.2 + Float($0) * 0.13)) }      // (four of each, each one piece: 18 pieces a tree, a hundred trees, had made Paris 3443 draw calls)
        lane(29.5, gap: 2.5...4, sides: [-1]) { (planes[$0 % 4], 5, 0) }                              // plane trees down the boulevard
        lane(45, gap: 0...14, sides: [-1]) { blocks[($0 + 1) % blocks.count] }
        lane(80, gap: 0...16, sides: [-1]) { blocks[($0 + 2) % blocks.count] }
        lane(128, gap: 0...10, sides: [1], span: 520) { blocks[($0 + 3) % blocks.count] }                              // the far bank of the Seine
        let stone = skin("stone", bump: 1.2)
        lane(31, gap: 150...260, sides: [1], span: 560) { [self] _ in bridge(98, stone, arches: 5, h: 8) }
        lane(27.8, gap: 3...5, sides: [1]) { (quay[$0 % 4], 5, 0) }                                    // and along the quay
    }

    private func london() {
        let slate = skin("slate", bump: 1.8), stone = skin("stone", bump: 1.2), tar = skin("tar")
        let rows: [Proto] = [terrace(34, 11, drop - 5, 0, roof: slate, rise: 4, mansard: false, pots: 0xb8653a), terrace(28, 11, drop - 6, 1, roof: slate, rise: 3.8, mansard: false, pots: 0xb8653a),
                             terrace(36, 12, drop - 4.5, 0, roof: slate, rise: 4.2, mansard: false, pots: 0xb8653a), terrace(30, 11, drop - 5.5, 2, roof: slate, rise: 4, mansard: false, pots: 0xb8653a)]
        func office(_ w: Float, _ h: Float, _ v: Int) -> Proto { let n = SCNNode(); n.addChildNode(slab(w, h, w * 0.8, v < 3 ? face(v) : glass(), tar)); plant(on: n, w: w, l: w * 0.8, at: h); return (flat(n), w, h) }
        lane(12, gap: 0...1.2, ads: 3) { $0 % 5 == 4 ? office(20, self.drop + 4, 2) : rows[$0 % rows.count] }
        lane(38, gap: 1...8, sides: [-1]) { $0 % 3 == 2 ? office(24, self.drop + 16, 1) : rows[($0 + 1) % rows.count] }
        func gherkin(_ h: Float) -> Proto { let n = SCNNode(); add(ball(1, segs: 20), glass(), to: n, at: V3(0, h * 0.5, 14), scale: V3(13, h * 0.5, 13)); return (n, 30, 0) }
        lane(86, wobble: 24, gap: 6...22, sides: [-1]) { $0 % 4 == 1 ? gherkin(self.drop + 150) : $0 % 4 == 3 ? office(30, self.drop + 120, 3) : office(28, self.drop + rnd(30, 70), $0 % 3) }
        lane(127, gap: 0...12, sides: [1], span: 520) { $0 % 4 == 2 ? office(26, self.drop + 60, 3) : rows[$0 % rows.count] }      // the South Bank
        func towerBridge() -> Proto {                                       // two stone towers, the road between them, the walkways high above
            let n = SCNNode(), l: Float = 96; n.addChildNode(slab(11, 1.6, l, stone, col(0x4a4c52), tile: 4, at: V3(0, 7.5, 0)))
            for z in [l * 0.32, l * 0.68] as [Float] { n.addChildNode(slab(10, 34, 10, stone, stone, tile: 5, at: V3(0, 0, z - 5))); add(cone(7, 0.2, 9, segs: 4), col(0x4a5a6a), to: n, at: V3(0, 38.5, z), turn: V3(0, .pi / 4, 0)) }
            n.addChildNode(slab(4, 1.6, l * 0.36, col(0x6a9ab8), col(0x6a9ab8), at: V3(0, 28, l * 0.32)))
            for z in [0, l - 6] as [Float] { n.addChildNode(slab(9, 7.5, 6, stone, stone, tile: 4, at: V3(0, 0, z))) }
            return (flat(n), 12, 0)
        }
        lane(29.5, gap: 240...360, sides: [1], span: 640) { [self] i in i % 2 == 0 ? towerBridge() : bridge(96, stone, arches: 4, h: 8) }
    }

    private func cairo() {
        let plaster = skin("plaster", bump: 1.2), dust = col(0xb8a27a)
        func block(_ w: Float, _ h: Float, _ v: Int, unfinished: Bool) -> Proto {     // sand-coloured flats: dishes and tanks on the roof, the next storey always about to be built
            let n = SCNNode(), l: Float = 14; n.addChildNode(slab(w, h, l, face(v), dust))
            if unfinished { for x in stride(from: -w / 2 + 0.6, through: w / 2 - 0.6, by: (w - 1.2) / 3) { for z in [0.6, l - 0.6] as [Float] { add(SCNBox(width: 0.5, height: 2.8, length: 0.5, chamferRadius: 0), col(0x9a8a72), to: n, at: V3(x, h + 1.4, z)); add(cyl(0.04, 1.2, segs: 4), col(0x5a3a2a), to: n, at: V3(x, h + 3.3, z)) } } }
            for i in 0..<3 { add(cyl(0.7, 0.08, segs: 10), col(0xe8e4dc), to: n, at: V3(-w / 2 + 2 + Float(i) * 2.6, h + 0.9, l * 0.5), turn: V3(1.0, Float(i), 0)); add(cyl(0.05, 0.9, segs: 4), col(0x6a6a6a), to: n, at: V3(-w / 2 + 2 + Float(i) * 2.6, h + 0.45, l * 0.5)) }
            add(cyl(0.8, 1.6, segs: 10), col(0x3a3d44), to: n, at: V3(w / 2 - 2, h + 0.8, l * 0.75))
            return (flat(n), w, h)
        }
        func mosque() -> Proto {                                            // a dome and its minaret
            let n = SCNNode(); n.addChildNode(slab(18, 9, 16, plaster, dust, tile: 6)); add(ball(1, segs: 18), plaster, to: n, at: V3(0, 9, 8), scale: V3(6.5, 6, 6.5)); add(cone(0.4, 0.02, 2.4, segs: 6), col(0xc8a83a), to: n, at: V3(0, 16.2, 8))
            add(cyl(1.5, 30, segs: 10), plaster, to: n, at: V3(11.5, 15, 3)); for y in [16, 24] as [Float] { add(cyl(2.2, 0.6, segs: 10), col(0xbfa77a), to: n, at: V3(11.5, y, 3)) }
            add(cone(1.6, 0.05, 5, segs: 10), col(0x6f8f7a), to: n, at: V3(11.5, 32.5, 3))
            return (flat(n), 28, 9)
        }
        let near: [Proto] = [block(14, drop - 4, 0, unfinished: true), block(17, drop + 2, 1, unfinished: false), block(12, drop - 7, 2, unfinished: true), mosque(), block(16, drop + 7, 0, unfinished: true), block(13, drop - 2, 1, unfinished: true), grove(2, 3, 1.4, spread: 4)]
        lane(12, gap: 0.6...3.5, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = [block(18, drop + 8, 1, unfinished: true), block(15, drop + 1, 2, unfinished: true), block(20, drop + 16, 0, unfinished: false), grove(2, 4, 1.6, spread: 4), block(16, drop + 4, 0, unfinished: true)]
        let groves = [palms(3), palms(2)]
        lane(38, wobble: 5, gap: 1...6) { $0 % 4 == 2 ? groves[$0 % 2] : mid[$0 % mid.count] }
        lane(70, wobble: 16, gap: 3...14) { $0 % 6 == 3 ? mosque() : mid[($0 + 2) % mid.count] }
        // beyond the last houses, the desert: dunes rolling away to the pyramids
        let sand = keep("dune") { let d = SCNMaterial(); if !Art.real(d, skin: "sand", unit: 1) { d.diffuse.contents = UIColor(hex: 0xd9bb86) }; return d }
        lane(140, wobble: 120, gap: 10...60, span: 620) { [self] _ in let n = SCNNode(), r = rnd(30, 70); add(ball(1, segs: 14), sand, to: n, at: V3(0, -r * 0.1, r), scale: V3(r, r * rnd(0.16, 0.3), r * 1.5)); return (n, r * 1.6, 0) }
    }

    // MARK: The five worlds (Worlds.swift)

    /// A flat material (no shading) in one colour, or a picture: for the printed and painted worlds.
    private func paintOf(_ hex: UInt32) -> SCNMaterial { keep("p\(hex)") { Art.material(UIColor(hex: hex), lighting: theme.place.flat ? .constant : .lambert) } }
    /// A picture stood up in the world, turned always to face him: a wave, a clump of bamboo, a crane.
    /// `lift`: how far above the street it hangs - a sign or a sound effect up at the height of the roofs, where he can see it.
    private func standee(_ img: UIImage, _ key: String, _ size: Float, aspect: Float = 1, lift: Float = 0) -> Proto {
        let n = SCNNode(), m = keep("standee." + key) { let x = Art.material(img, lighting: .constant); x.isDoubleSided = true; x.writesToDepthBuffer = true; x.shaderModifiers = [.surface: "if (_surface.diffuse.a < 0.3) { discard_fragment(); }"]; return x }
        let p = add(SCNPlane(width: CGFloat(size), height: CGFloat(size * aspect)), m, to: n, at: V3(0, lift + size * aspect / 2, 0)); let c = SCNBillboardConstraint(); c.freeAxes = .Y; p.constraints = [c]
        return (n, size * 0.7, lift + size * aspect)
    }

    /// The Great Wave: an Edo town of shops and white storehouses under dark tiled roofs, on the edge of a sea patterned like the
    /// printers' waves; umbrella pines, a five-storeyed pagoda, and out on the water the waves themselves rearing up, claws of foam
    /// and all, higher than the houses.
    private func ukiyoe() {
        let tiles = paintOf(0x4a4a52), wood = paintOf(0x6a4a32), red = paintOf(0xc8402a), pine = paintOf(0x2f4a3a), trunk = paintOf(0x3a2a1e)
        func machiya(_ w: Float, _ h: Float, _ v: Int) -> Proto {
            let n = SCNNode(), l: Float = 8
            n.addChildNode(slab(w, h, l, face(v), tiles)); n.addChildNode(hat(w, l, 2.2, tx: w * 0.75, tz: 0, tiles, over: 0.9, at: V3(0, h, 0)))
            n.addChildNode(slab(w + 0.6, 0.5, 1.6, wood, tiles, at: V3(0, h * 0.42, -1.2)))           // the little roof over the shop front
            return (flat(n), w, h + 2.2)
        }
        func umbrellaPine(_ s: Float) -> Proto {
            let n = SCNNode()
            add(cyl(0.35 * s, 7 * s, segs: 6), trunk, to: n, at: V3(0, 3.5 * s, 0), turn: V3(0, 0, 0.18))
            for (k, (dx, dy, r)) in [(0.6, 7.2, 3.4), (-1.6, 6.0, 2.4), (2.4, 6.4, 2.2)].enumerated() { add(ball(Float(r) * s, segs: 10), pine, to: n, at: V3(Float(dx) * s, Float(dy) * s, Float(k) * 0.4), scale: V3(1, 0.32, 1)) }
            return (flat(n), 6 * s, 7.5 * s)
        }
        func pagoda() -> Proto {
            let n = SCNNode(); var y: Float = 0
            for k in 0..<5 { let s = 7 - Float(k) * 1.0; n.addChildNode(slab(s, 2.6, s, face(2), tiles, at: V3(0, y, 0))); n.addChildNode(hat(s, s, 1.3, tx: s * 0.3, tz: s * 0.3, tiles, over: 1.6, at: V3(0, y + 2.6, 0))); y += 3.9 }
            add(cyl(0.16, 6, segs: 6), paintOf(0xb89a3a), to: n, at: V3(0, y + 3, 3)); return (flat(n), 9, y + 6)
        }
        let near: [Proto] = [machiya(12, drop - 2, 0), machiya(10, drop + 1, 1), machiya(14, drop - 4, 2), umbrellaPine(1), machiya(11, drop + 3, 0), machiya(13, drop - 1, 1)]
        lane(13, gap: 0.4...2, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = [machiya(14, drop + 2, 1), umbrellaPine(1.4), machiya(12, drop - 3, 0), pagoda(), machiya(16, drop + 5, 2), umbrellaPine(1.2)]
        lane(36, wobble: 6, gap: 1...6) { mid[$0 % mid.count] }
        let wave = Art.hokusaiWave ?? Art.ukCut("wave"), aspect: Float = Art.hokusaiWave.map { Float($0.size.height / $0.size.width) } ?? 1      // Hokusai's own wave
        lane(80, wobble: 30, gap: 8...30) { [self] i in i % 3 == 1 ? umbrellaPine(rnd(1.6, 2.2)) : standee(wave, "hwave", rnd(30, 46), aspect: aspect) }      // out on the water, the waves rear up
        lane(170, wobble: 80, gap: 10...50, span: 640) { [self] _ in standee(wave, "hwave", rnd(70, 120), aspect: aspect) }
        _ = red
    }

    /// Moon Base: white modules and domes, fields of solar panels, tanks, a radio dish, a lander on its pad, boulders and the rims of
    /// craters, and grey mountains standing up out of the dust far off.
    private func moonBase() {
        let white = col(0xe6e8ec), grey = col(0x8a8e96), gold = col(0xd8b84a), dust = col(0x8a8a8c), panel = keep("moon.panel") { let m = Art.material(UIColor(hex: 0x1d2e52)); m.specular.contents = UIColor(white: 0.7, alpha: 1); m.shininess = 0.6; return m }
        func module(_ w: Float, _ h: Float, _ v: Int) -> Proto {
            let n = SCNNode(); n.addChildNode(slab(w, h, w * 0.8, face(v), grey))
            add(cyl(0.12, 6, segs: 6), grey, to: n, at: V3(w * 0.3, h + 3, w * 0.4)); add(ball(0.3, segs: 8), lit(0xff3a3a, 2.2), to: n, at: V3(w * 0.3, h + 6, w * 0.4))
            return (flat(n), w, h)
        }
        func dome(_ r: Float) -> Proto { let n = SCNNode(); add(ball(r, segs: 20), white, to: n, at: V3(0, 0, r), scale: V3(1, 0.7, 1)); add(SCNTorus(ringRadius: CGFloat(r), pipeRadius: CGFloat(r * 0.06)), grey, to: n, at: V3(0, 0.2, r)); return (flat(n), r * 2, r * 0.7) }
        func tank(_ r: Float) -> Proto { let n = SCNNode(); add(cyl(r, r * 3, segs: 16), white, to: n, at: V3(0, r * 1.5, r), turn: V3(0, 0, .pi / 2)); for x in [-r, r] { add(SCNBox(width: 0.4, height: CGFloat(r), length: CGFloat(r * 1.4), chamferRadius: 0), grey, to: n, at: V3(x, r * 0.5, r)) }; return (flat(n), r * 3.2, r * 2) }
        func solar(_ w: Float) -> Proto {
            let n = SCNNode()
            for k in 0..<Int(w / 4) { add(SCNBox(width: 3.6, height: 0.1, length: 5, chamferRadius: 0), panel, to: n, at: V3(-w / 2 + 2 + Float(k) * 4, 1.6, 3), turn: V3(-0.5, 0, 0)); add(cyl(0.08, 1.6, segs: 5), grey, to: n, at: V3(-w / 2 + 2 + Float(k) * 4, 0.8, 3)) }
            return (flat(n), w, 2.6)
        }
        func dish() -> Proto { let n = SCNNode(); add(cyl(0.4, 10, segs: 8), grey, to: n, at: V3(0, 5, 4)); add(cone(6, 0.6, 2.2, segs: 20), white, to: n, at: V3(0, 11, 4), turn: V3(-2.3, 0, 0)); return (flat(n), 12, 14) }
        func lander() -> Proto {
            let n = SCNNode(); add(cyl(6, 0.3, segs: 20), col(0x5a5e66), to: n, at: V3(0, 0.15, 6))
            add(SCNBox(width: 4, height: 3, length: 4, chamferRadius: 0.2), gold, to: n, at: V3(0, 3.2, 6)); add(cone(1.8, 0.4, 3, segs: 10), white, to: n, at: V3(0, 6.2, 6))
            for k in 0..<4 { let a = Float(k) * .pi / 2 + .pi / 4; add(cyl(0.1, 3.6, segs: 5), grey, to: n, at: V3(cos(a) * 2.6, 1.6, 6 + sin(a) * 2.6), turn: V3(sin(a) * 0.5, 0, -cos(a) * 0.5)) }
            return (flat(n), 12, 7.7)
        }
        func rim(_ r: Float) -> Proto { let n = SCNNode(); add(SCNTorus(ringRadius: CGFloat(r), pipeRadius: CGFloat(r * 0.18)), dust, to: n, at: V3(0, 0, r), scale: V3(1, 0.35, 1)); return (flat(n), r * 2.2, r * 0.1) }
        let near: [Proto] = [module(14, drop - 2, 0), tank(2.2), module(12, drop + 2, 2), dome(7), module(16, drop - 4, 1), solar(16), module(13, drop + 4, 0)]
        lane(13, gap: 0.8...3, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = [dome(11), solar(24), dish(), module(18, drop + 6, 2), lander(), rim(10), tank(3)]
        lane(40, wobble: 10, gap: 2...10) { mid[$0 % mid.count] }
        lane(100, wobble: 40, gap: 8...30) { [self] i in i % 3 == 0 ? rim(rnd(14, 26)) : i % 3 == 1 ? dome(rnd(12, 20)) : { let n = SCNNode(), r = rnd(3, 8); add(ball(r, segs: 8), dust, to: n, at: V3(0, r * 0.3, r), scale: V3(1.3, 0.7, 1)); return (flat(n), r * 2.6, r) }() }
        lane(220, wobble: 120, gap: 0...40, span: 760) { [self] _ in let n = SCNNode(), r = rnd(60, 120), h = rnd(40, 110); add(cone(r, r * 0.12, h, segs: 10), dust, to: n, at: V3(0, h / 2 - 4, r)); return (n, r * 1.6, h) }
    }

    /// Ink Mountains: white-walled houses under dark tiles with their stepped gable walls, pavilions, pines, clumps of bamboo, and the
    /// peaks standing up out of the mist, near and far, painted in wash.
    private func inkWash() {
        let tiles = paintOf(0x3a3a3e), plaster = paintOf(0xf0ece4), ink = paintOf(0x1e1e20)
        func house(_ w: Float, _ h: Float, _ v: Int) -> Proto {
            let n = SCNNode(), l: Float = 9
            n.addChildNode(slab(w, h, l, face(v), tiles)); n.addChildNode(hat(w, l, 2.0, tx: w, tz: 0, tiles, over: 0.7, at: V3(0, h, 0)))
            for x in [-w / 2, w / 2] {                                       // the horse-head walls: the gables built up in steps, capped in tile
                for k in 0..<3 { let sh = 1.2 + Float(k) * 0.9; n.addChildNode(slab(0.6, sh, l - Float(k) * 2.6, plaster, tiles, at: V3(x, h, Float(k) * 1.3))); add(SCNBox(width: 1.0, height: 0.3, length: CGFloat(l - Float(k) * 2.6), chamferRadius: 0), tiles, to: n, at: V3(x, h + sh + 0.15, Float(k) * 1.3 + (l - Float(k) * 2.6) / 2)) }
            }
            return (flat(n), w, h + 3.6)
        }
        func pavilion() -> Proto {
            let n = SCNNode(); for (x, z) in [(-2.2, 1), (2.2, 1), (-2.2, 5.4), (2.2, 5.4)] as [(Float, Float)] { add(cyl(0.18, 4, segs: 6), ink, to: n, at: V3(x, 2, z)) }
            n.addChildNode(hat(5.4, 5.4, 2.4, tx: 0.4, tz: 0.4, tiles, over: 1.4, at: V3(0, 4, 0.5))); return (flat(n), 8, 6.4)
        }
        func pine(_ s: Float) -> Proto { let n = SCNNode(); add(cyl(0.3 * s, 6 * s, segs: 5), ink, to: n, at: V3(0, 3 * s, 0), turn: V3(0, 0, -0.2)); for k in 0..<3 { add(ball(2.4 * s - Float(k) * 0.4 * s, segs: 8), ink, to: n, at: V3(Float(k) * 0.9 * s - 0.6 * s, 4.5 * s + Float(k) * 1.4 * s, 0), scale: V3(1, 0.3, 0.8)) }; return (flat(n), 5 * s, 7 * s) }
        let peaks = [Art.inkCut("peaks"), Art.inkCut("peaks2")]
        func peak(_ r: Float, _ h: Float) -> Proto { let k = Int(r) % 2; return standee(peaks[k], "peaks\(k)", h) }      // a cluster of peaks, painted in wash
        let bamboo = Art.inkCut("bamboo"), inkPine = Art.inkCut("pine"), falls = Art.inkCut("falls")
        func painted(_ img: UIImage, _ key: String, _ size: Float) -> Proto { standee(img, key, size) }      // brushed on paper, stood up in the mist
        let near: [Proto] = [house(14, drop - 2, 0), standee(bamboo, "bamboo", 9), house(12, drop + 2, 1), painted(inkPine, "pine", 10), house(16, drop - 4, 2), pine(1), house(13, drop, 0), pavilion()]
        lane(13, gap: 0.5...3, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = [house(16, drop + 4, 1), standee(bamboo, "bamboo", 14), pine(1.5), house(14, drop - 2, 2), pavilion(), standee(bamboo, "bamboo", 11)]
        lane(38, wobble: 8, gap: 2...8) { mid[$0 % mid.count] }
        lane(70, wobble: 20, gap: 8...24) { [self] i in i % 2 == 0 ? painted(inkPine, "pine", rnd(16, 24)) : painted(falls, "falls", rnd(40, 60)) }      // pines, and water falling between cliffs
        lane(100, wobble: 40, gap: 10...40) { [self] i in i % 3 == 2 ? painted(inkPine, "pine", rnd(22, 30)) : peak(rnd(14, 24), rnd(60, 120)) }
        lane(170, wobble: 90, gap: 0...30, span: 700) { _ in peak(rnd(26, 46), rnd(120, 240)) }
    }

    /// Glass World: towers of mirror glass on steel, their corners catching the light, some crowned with clear glass; clusters of quartz
    /// as big as houses, clear and smoky; trees of frosted glass; domes and a pyramid of clear glass; a wine glass of water, a vase and a
    /// bottle as tall as the towers; and far off, more towers. All of it colourless (Art.glassTint).
    private func glassWorld() {
        let clear = { [self] (hex: UInt32) -> SCNMaterial in keep("glass.\(hex)") { Art.clearGlass(hex) } }
        let crystal = { [self] (hex: UInt32) -> SCNMaterial in keep("crystal.\(hex)") { Art.clearGlass(hex, base: 0.34, edge: 0.95, glow: 0.06) } }
        let edgeLit = lit(0xeef4f4, 0.4), stemGlass = clear(Art.GL.clear)
        func tower(_ w: Float, _ h: Float, _ v: Int, point: Bool) -> Proto {
            let n = SCNNode(), l = w * 0.9
            n.addChildNode(slab(w, h, l, face(v), face(v)))
            for x in [-w / 2, w / 2] { add(SCNBox(width: 0.18, height: CGFloat(h), length: 0.18, chamferRadius: 0), edgeLit, to: n, at: V3(x, h / 2, 0)) }
            if point { add(SCNPyramid(width: CGFloat(w), height: CGFloat(w * 0.9), length: CGFloat(l)), crystal(Art.GL.clear), to: n, at: V3(0, h, l / 2)) }
            return (flat(n), w, h + (point ? w * 0.9 : 0))
        }
        func cluster(_ s: Float, _ hex: UInt32) -> Proto {
            let n = SCNNode(), m = crystal(hex)
            for k in 0..<7 {
                let a = Float(k) * 2.4, r = k == 0 ? 0 : s * rnd(0.5, 1.1), hgt = s * (k == 0 ? 4.2 : rnd(1.6, 3.2)), rad = s * (k == 0 ? 0.75 : rnd(0.35, 0.6)), lean: Float = k == 0 ? 0 : 0.35
                let p = SCNNode(); p.simdPosition = V3(cos(a) * r, 0, s * 1.4 + sin(a) * r); p.simdEulerAngles = V3(sin(a) * lean, 0, cos(a) * lean); n.addChildNode(p)
                add(cyl(rad, hgt, segs: 6), m, to: p, at: V3(0, hgt / 2, 0)); add(cone(rad, 0, rad * 1.6, segs: 6), m, to: p, at: V3(0, hgt + rad * 0.8, 0))
            }
            return (flat(n), s * 2.8, s * 4.5)
        }
        func tree(_ s: Float, _ hex: UInt32) -> Proto {
            let n = SCNNode(), leaf = crystal(hex)
            add(cyl(0.22 * s, 4 * s, segs: 6), stemGlass, to: n, at: V3(0, 2 * s, s * 1.6))
            for (dx, dy, r) in [(0.0, 5.0, 1.8), (-1.0, 4.2, 1.2), (1.1, 4.4, 1.3), (0.2, 6.2, 1.1)] as [(Float, Float, Float)] { add(ball(r * s, segs: 6), leaf, to: n, at: V3(dx * s, dy * s, s * 1.6)) }
            return (flat(n), 3.6 * s, 7 * s)
        }
        func dome(_ r: Float) -> Proto {
            let n = SCNNode()
            add(ball(r, segs: 14), clear(Art.GL.clear), to: n, at: V3(0, 0, r)); add(SCNTorus(ringRadius: CGFloat(r), pipeRadius: CGFloat(r * 0.03)), edgeLit, to: n, at: V3(0, 0.1, r))
            for k in 0..<3 { add(ball(r * 0.22, segs: 6), crystal(Art.GL.tints[(k + 1) % Art.GL.tints.count]), to: n, at: V3(Float(k - 1) * r * 0.4, r * 0.2, r)) }       // glass shrubs under it
            return (flat(n), r * 2, r)
        }
        func pyramid(_ s: Float) -> Proto { let n = SCNNode(); add(SCNPyramid(width: CGFloat(s), height: CGFloat(s * 0.64), length: CGFloat(s)), crystal(Art.GL.clear), to: n, at: V3(0, 0, s / 2)); return (flat(n), s, s * 0.64) }
        func wineGlass(_ s: Float) -> Proto {
            let n = SCNNode(), m = clear(Art.GL.frost)
            add(cyl(1.4 * s, 0.14 * s, segs: 20), m, to: n, at: V3(0, 0.07 * s, 1.6 * s)); add(cyl(0.12 * s, 3.2 * s, segs: 8), m, to: n, at: V3(0, 1.7 * s, 1.6 * s))
            add(cone(0.3 * s, 1.6 * s, 3.0 * s, segs: 20), m, to: n, at: V3(0, 4.8 * s, 1.6 * s))
            add(cone(0.3 * s, 1.05 * s, 1.5 * s, segs: 20), keep("glass.water") { Art.clearGlass(0xdfeeee, base: 0.42, edge: 0.95, glow: 0.05) }, to: n, at: V3(0, 4.05 * s, 1.6 * s))      // water in it
            return (flat(n), 3.2 * s, 6.3 * s)
        }
        func vase(_ s: Float) -> Proto {
            let n = SCNNode(), m = crystal(Art.GL.edge)
            add(ball(1.6 * s, segs: 16), m, to: n, at: V3(0, 1.6 * s, 1.7 * s), scale: V3(1, 1.1, 1)); add(cyl(0.6 * s, 2.2 * s, segs: 16), m, to: n, at: V3(0, 4.0 * s, 1.7 * s)); add(cone(0.6 * s, 1.0 * s, 0.6 * s, segs: 16), m, to: n, at: V3(0, 5.4 * s, 1.7 * s))
            return (flat(n), 3.4 * s, 5.7 * s)
        }
        func bottle(_ s: Float) -> Proto {
            let n = SCNNode(), m = crystal(Art.GL.smoke)
            add(cyl(1.0 * s, 4.0 * s, segs: 16), m, to: n, at: V3(0, 2.0 * s, 1.1 * s)); add(cone(1.0 * s, 0.35 * s, 1.0 * s, segs: 16), m, to: n, at: V3(0, 4.5 * s, 1.1 * s)); add(cyl(0.35 * s, 1.4 * s, segs: 12), m, to: n, at: V3(0, 5.7 * s, 1.1 * s))
            return (flat(n), 2.2 * s, 6.4 * s)
        }
        let near: [Proto] = [tower(12, drop - 2, 0, point: false), cluster(1.6, Art.GL.clear), tower(10, drop + 4, 1, point: true), tree(1.1, Art.GL.frost), tower(14, drop - 5, 2, point: false), wineGlass(1.2), tower(11, drop + 1, 0, point: true), tree(1.3, Art.GL.clear)]
        lane(13, gap: 0.6...3, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = [tower(16, drop + 14, 2, point: true), dome(9), tower(14, drop + 6, 1, point: false), cluster(2.6, Art.GL.smoke), vase(2.2), tower(18, drop + 22, 0, point: true), pyramid(16), bottle(2.0)]
        lane(38, wobble: 8, gap: 2...8) { mid[$0 % mid.count] }
        lane(90, wobble: 30, gap: 6...20) { [self] i in [tower(rnd(16, 24), self.drop + rnd(20, 60), i % 3, point: i % 2 == 0), cluster(rnd(4, 6), Art.GL.tints[i % Art.GL.tints.count]), dome(rnd(12, 18)), wineGlass(rnd(3, 4.5))][i % 4] }
        lane(180, wobble: 80, gap: 14...50, span: 700) { [self] i in tower(rnd(20, 34), self.drop + rnd(24, 70), i % 3, point: false) }      // far off, the rest of the city: mirror towers with the sky between them (the mountains are painted on the horizon)
    }

    /// The Upside-Down City (UpsideDown.swift): the city of gold here, and over it, hung head-down from a ground of its own, the city of
    /// night, its towers reaching down; the sun between them. Water falls upwards from one to the other. A gravity gate swings the
    /// whole of it round him (flip) so that the other city comes under his feet.
    static let udGap: Float = 22                                            // from the roofs of one city to the roofs of the other, near the course
    private func upsideDown() {
        let pivot = drop + Scenery.udGap / 2                                // halfway between the cities: the line the world swings round
        turn.simdPosition = V3(0, pivot, 0); turn.pivot = SCNMatrix4MakeTranslation(0, pivot, 0)
        mirror.simdPosition = V3(0, pivot, 0); mirror.pivot = SCNMatrix4MakeTranslation(0, pivot, 0); mirror.simdEulerAngles = V3(0, 0, .pi); turn.addChildNode(mirror)
        let nightGround = SCNPlane(width: 2200, height: 2200), ng = keep("udnightground") { let g = Art.material(Art.udGround(night: true), lighting: .constant, emission: Art.udGround(night: true), glow: 0.9, repeats: true); g.diffuse.contentsTransform = SCNMatrix4MakeScale(2200 / 60, 2200 / 60, 1); g.emission.contentsTransform = g.diffuse.contentsTransform; return g }
        nightGround.materials = [ng]; mirrorGround.geometry = nightGround; mirrorGround.simdEulerAngles = V3(-.pi / 2, 0, 0); mirrorGround.castsShadow = false; mirror.addChildNode(mirrorGround)
        func wall(_ v: Int, _ night: Bool) -> SCNMaterial { keep("udw\(v)\(night)") { let m = Art.material(Art.udFacade(v, night: night, lit: false), emission: Art.udFacade(v, night: night, lit: true), glow: night ? 1.5 : 0.7, repeats: true); m.lightingModel = .lambert; return m } }
        let goldRoof = col(0xb8862a), nightRoof = col(0x0a0e24), gold = lit(0xffd27a, 1.1), neonC = lit(0x3ae8ff, 2.2), neonP = lit(0xff4ac8, 2.2), red = lit(0xff3a3a, 2.4)
        func dayTower(_ w: Float, _ h: Float, _ v: Int, spire: Bool) -> Proto {
            let n = SCNNode(); n.addChildNode(slab(w, h, w * 0.85, wall(v, false), goldRoof))
            if spire { add(cone(w * 0.32, 0.05, w * 1.1, segs: 8), gold, to: n, at: V3(0, h + w * 0.55, w * 0.42)) }
            else { n.addChildNode(slab(w * 0.6, w * 0.3, w * 0.5, wall(v, false), goldRoof, at: V3(0, h, w * 0.18))) }
            return (flat(n), w, h + (spire ? w * 1.1 : w * 0.3))
        }
        func nightTower(_ w: Float, _ h: Float, _ v: Int) -> Proto {
            let n = SCNNode(), l = w * 0.85; n.addChildNode(slab(w, h, l, wall(v, true), nightRoof))
            for (k, x) in [-w / 2, w / 2].enumerated() { add(SCNBox(width: 0.3, height: CGFloat(h), length: 0.3, chamferRadius: 0), k == 0 ? neonC : neonP, to: n, at: V3(x, h / 2, 0)) }      // its edges, in neon
            add(SCNBox(width: CGFloat(w), height: 0.3, length: 0.3, chamferRadius: 0), neonC, to: n, at: V3(0, h, 0))
            add(cyl(0.15, 7, segs: 6), nightRoof, to: n, at: V3(0, h + 3.5, l / 2)); add(ball(0.4, segs: 8), red, to: n, at: V3(0, h + 7, l / 2))
            return (flat(n), w, h)
        }
        func risingFalls() -> Proto {                                       // a river that falls upwards, from the gold city into the night one
            let n = SCNNode()
            let p = add(SCNPlane(width: 7, height: CGFloat(pivot * 2)), riseMat, to: n, at: V3(0, pivot, 4)); p.castsShadow = false
            add(SCNTorus(ringRadius: 4.5, pipeRadius: 0.6), lit(0xf2f8ff, 0.8), to: n, at: V3(0, 0.3, 4), scale: V3(1, 0.3, 1))      // the spray where it leaves the ground
            return (n, 8, 0)
        }
        let dayNear: [Proto] = [dayTower(14, drop - 3, 0, spire: false), dayTower(12, drop + 6, 1, spire: true), dayTower(16, drop - 6, 2, spire: false), dayTower(13, drop + 2, 1, spire: false), dayTower(15, drop + 12, 0, spire: true)]
        lane(13, gap: 0.6...3, ads: 3) { dayNear[$0 % dayNear.count] }
        let dayMid: [Proto] = [dayTower(18, drop + 20, 1, spire: true), dayTower(20, drop + 6, 2, spire: false), risingFalls(), dayTower(16, drop + 30, 0, spire: true)]
        lane(40, wobble: 8, gap: 3...10) { dayMid[$0 % dayMid.count] }
        lane(95, wobble: 30, gap: 6...20) { [self] i in dayTower(rnd(18, 30), self.drop + rnd(20, 70), i % 3, spire: i % 2 == 0) }
        holder = mirror                                                    // and the night city, hanging over it
        let nightNear: [Proto] = [nightTower(14, drop - 4, 0), nightTower(12, drop + 4, 1), nightTower(16, drop - 7, 2), nightTower(13, drop + 1, 0)]
        lane(13, gap: 0.6...3) { nightNear[$0 % nightNear.count] }
        let nightMid: [Proto] = [nightTower(18, drop + 18, 1), nightTower(20, drop + 4, 2), nightTower(16, drop + 28, 0)]
        lane(40, wobble: 8, gap: 3...10) { nightMid[$0 % nightMid.count] }
        lane(95, wobble: 30, gap: 6...20) { [self] i in nightTower(rnd(18, 30), self.drop + rnd(20, 70), i % 3) }
        holder = turn
    }
    /// The rising water: streaks scrolling upwards (update moves them).
    private lazy var riseMat: SCNMaterial = {
        let img = Art.image(64, 256, opaque: false) { g, w, h in
            var d = Art.PaintDice(7)
            for _ in 0..<60 { g.setFillColor(UIColor(hex: d.next() < 0.5 ? 0xf2f8ff : 0x8ac8f0, alpha: d.r(0.3, 0.8)).cgColor); g.fill(CGRect(x: d.next() * w, y: d.next() * h, width: d.r(2, 6), height: d.r(20, 70))) }
        }
        let m = Art.material(img, lighting: .constant, emission: img, glow: 0.5, repeats: true); m.isDoubleSided = true; m.writesToDepthBuffer = false
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(1, 6, 1); return m
    }()
    /// Tube World (Tube.swift): the land is the inside of a cylinder round him. Everything hangs from `turn`, swung about the tube's axis
    /// when he changes lanes (flip, Game.tubeLife). Ten strips of the inner wall each carry a row of city blocks standing in towards
    /// the axis - houses, terraces, labs, parks - so the city climbs both sides and meets over his head. Down the axis runs the sun-line;
    /// clouds drift round it; rings brace the tube. There is no ground: the course floats.
    private func tubeWorld() {
        let R = Art.TB.radius, A = Art.TB.axis
        ground.isHidden = true; traffic.isHidden = true
        turn.simdPosition = V3(0, A, 0); turn.pivot = SCNMatrix4MakeTranslation(0, A, 0)
        let shell = SCNCylinder(radius: CGFloat(R + 2), height: CGFloat(Scenery.tubeLength)); shell.radialSegmentCount = 72
        let map = keep("tubemap") {
            let m = Art.material(Art.tubeMap(lit: false), emission: Art.tubeMap(lit: true), glow: 0, repeats: true); m.lightingModel = .lambert; m.cullMode = .front
            let reps = SCNMatrix4MakeScale(5, Scenery.tubeLength / 88, 1); m.diffuse.contentsTransform = reps; m.emission.contentsTransform = reps; return m
        }
        windows.append(map)                                                // its streets and windows come on at night, with everything else's
        shell.materials = [map, map, map]; tubeShell.geometry = shell; tubeShell.simdEulerAngles = V3(.pi / 2, 0, 0); tubeShell.castsShadow = false; turn.addChildNode(tubeShell)
        let line = SCNCylinder(radius: 0.9, height: CGFloat(Scenery.tubeLength)); line.radialSegmentCount = 16; line.materials = [sunLineMat]
        sunLine.geometry = line; sunLine.simdEulerAngles = V3(.pi / 2, 0, 0); sunLine.castsShadow = false; turn.addChildNode(sunLine)
        let halo = SCNCylinder(radius: 3.2, height: CGFloat(Scenery.tubeLength)); halo.radialSegmentCount = 24
        halo.materials = [keep("tubehalo") { let m = Art.material(UIColor(hex: 0xfff4dc), lighting: .constant); m.transparency = 0.18; m.writesToDepthBuffer = false; m.blendMode = .add; return m }]
        let hn = SCNNode(geometry: halo); hn.castsShadow = false; sunLine.addChildNode(hn)

        let roofs = [col(0xd8dcd8), col(0xc8d0d8), col(0x9ab88a)], leaf = col(0x5a9a5a)
        /// A city block standing on the inner wall: a few buildings of one kind and some trees across a strip about 24 m wide, the lot
        /// of it one shape of three materials (there are a lot of them, all the way round).
        func block(_ seed: Int) -> Proto {
            let n = SCNNode(); var d = Art.PaintDice(UInt64(seed * 7 + 1)); let wall = face(seed % 3), roof = roofs[seed % 3]
            for k in 0..<Int(d.r(3, 6)) {
                let w = Float(d.r(5, 9)), h = Float(d.r(6, 24)) * (k == 0 ? 1.2 : 1), x = Float(d.r(-9, 9)), z = Float(d.r(-10, 6))
                n.addChildNode(slab(w, h + 2, w * 0.9, wall, roof, at: V3(x, -2, z)))      // two metres sunk into the wall, so the curve never shows under them
            }
            for _ in 0..<Int(d.r(2, 6)) {
                let x = Float(d.r(-11, 11)), z = Float(d.r(-11, 11)), s = Float(d.r(0.8, 1.4))
                add(cyl(0.3 * s, 3 * s, segs: 5), leaf, to: n, at: V3(x, 1.5 * s - 0.5, z)); add(ball(1.6 * s, segs: 7), leaf, to: n, at: V3(x, 3.6 * s - 0.5, z))
            }
            return (flat(n), 26, 26)
        }
        let blocks: [Proto] = (0..<9).map { block($0) }
        for k in 0..<10 {
            let sector = SCNNode(); sector.simdPosition = V3(0, A, 0); sector.simdEulerAngles = V3(0, 0, Float(k) / 10 * 2 * .pi + .pi / 10); turn.addChildNode(sector)
            let floor = SCNNode(); floor.simdPosition = V3(0, -R, 0); sector.addChildNode(floor)
            holder = floor
            lane(0, gap: 2...7, sides: [1], span: 420) { blocks[($0 + k * 4) % blocks.count] }
        }
        holder = turn
        let ringMat = keep("tubering") { let m = SCNMaterial(); Art.solid(m, 0xc8ced4, metal: true); return m }, lamp = lit(0xfff4dc, 1.8)
        func ring() -> Proto {                                              // a rib of the tube, its lamps round it
            let n = SCNNode(), r = R - 1
            add(SCNTorus(ringRadius: CGFloat(r), pipeRadius: 1.4), ringMat, to: n, at: V3(0, A, 0), turn: V3(.pi / 2, 0, 0))
            for j in 0..<24 { let a = Float(j) / 24 * 2 * .pi; add(ball(0.7, segs: 6), lamp, to: n, at: V3(cos(a) * (r - 1.6), A + sin(a) * (r - 1.6), 0)) }
            return (flat(n), 4, 0)
        }
        lane(0, gap: 140...180, sides: [1], span: 420) { _ in ring() }
        let cloud = keep("tubecloud") { let m = Art.material(Art.cloud, lighting: .constant); m.isDoubleSided = true; m.writesToDepthBuffer = false; m.transparency = 0.85; return m }
        func clouds(_ seed: Int) -> Proto {                                 // clouds drifting round the sun-line
            let n = SCNNode(); var d = Art.PaintDice(UInt64(seed + 40))
            for _ in 0..<3 {
                let a = Float(d.r(0, 6.28)), r = Float(d.r(10, 26)), w = CGFloat(d.r(18, 34))
                let c = add(SCNPlane(width: w, height: w * 0.45), cloud, to: n, at: V3(cos(a) * r, A + sin(a) * r, Float(d.r(-20, 20)))); c.constraints = [SCNBillboardConstraint()]
            }
            return (n, 60, 0)
        }
        lane(0, gap: 10...40, sides: [1], span: 420) { clouds($0) }
    }
    /// The Song Is the World (Song.swift): banks of equaliser towers close together like the bars of a spectrum - their LEDs leaping
    /// on the beat (Art.songify) - with speaker stacks, microphones and bass drums as big as houses in among them.
    private func songWorld() {
        let top = col(0x1a1622), black = col(0x16141c), steel = keep("songsteel") { let m = SCNMaterial(); Art.solid(m, 0x9aa0a8, metal: true); return m }
        let cab = keep("songcab") { Art.material(Art.songCrate()) }, head = keep("songdrum") { Art.material(Art.songDrumHead(), lighting: .constant) }
        /// A bank of equaliser bars, six of them shoulder to shoulder, one colour: one shape.
        func bank(_ seed: Int, _ lo: Float, _ hi: Float) -> Proto {
            let n = SCNNode(); var d = Art.PaintDice(UInt64(seed * 13 + 5)); let wall = face(seed % 3), bw: Float = 4.4
            for k in 0..<6 { let h = Float(d.r(CGFloat(lo), CGFloat(hi))); n.addChildNode(slab(bw, h, bw, wall, top, tile: 4, at: V3((Float(k) - 2.5) * (bw + 0.6), 0, 0))) }
            return (flat(n), 6 * (bw + 0.6), hi)
        }
        func stack(_ s: Float) -> Proto {                                   // a stack of speaker cabinets, two wide and three high
            let n = SCNNode()
            for r in 0..<3 { for c in 0..<2 { add(SCNBox(width: CGFloat(3 * s), height: CGFloat(3 * s), length: CGFloat(2.4 * s), chamferRadius: CGFloat(0.1 * s)), cab, to: n, at: V3((Float(c) - 0.5) * 3.1 * s, (Float(r) + 0.5) * 3.05 * s, 1.4 * s)) } }
            return (flat(n), 6.4 * s, 9.2 * s)
        }
        func mic(_ s: Float) -> Proto {                                     // a microphone on its stand, as tall as a house
            let n = SCNNode()
            add(cyl(1.4 * s, 0.3 * s, segs: 16), steel, to: n, at: V3(0, 0.15 * s, 1.5 * s)); add(cyl(0.16 * s, 9 * s, segs: 8), steel, to: n, at: V3(0, 4.6 * s, 1.5 * s))
            add(cyl(0.5 * s, 2.2 * s, segs: 12), black, to: n, at: V3(0, 9.6 * s, 1.5 * s))
            add(ball(1.15 * s, segs: 16), steel, to: n, at: V3(0, 11.4 * s, 1.5 * s), scale: V3(1, 1.2, 1))
            add(SCNTorus(ringRadius: CGFloat(1.0 * s), pipeRadius: CGFloat(0.09 * s)), lit(Art.SG.pink, 1.8), to: n, at: V3(0, 10.7 * s, 1.5 * s))
            return (flat(n), 3.2 * s, 12.8 * s)
        }
        func drum(_ s: Float) -> Proto {                                    // a bass drum on its side, his name on its skin
            let n = SCNNode()
            add(cyl(4 * s, 3.2 * s, segs: 28), col(0xa0183a), to: n, at: V3(0, 4.1 * s, 1.8 * s), turn: V3(.pi / 2, 0, 0))
            add(SCNPlane(width: CGFloat(7.8 * s), height: CGFloat(7.8 * s)), head, to: n, at: V3(0, 4.1 * s, 0.18 * s), turn: V3(0, .pi, 0))
            for dz in [0.2, 3.4] as [Float] { add(SCNTorus(ringRadius: CGFloat(4.02 * s), pipeRadius: CGFloat(0.16 * s)), steel, to: n, at: V3(0, 4.1 * s, dz * s), turn: V3(.pi / 2, 0, 0)) }
            return (flat(n), 8.4 * s, 8.2 * s)
        }
        let near: [Proto] = [bank(0, drop - 6, drop + 18), stack(1.6), bank(1, drop - 2, drop + 26), mic(1.5), bank(2, drop - 8, drop + 12), drum(1.3), bank(3, drop, drop + 30)]
        lane(13, gap: 0.6...2.5, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = [bank(4, drop + 10, drop + 46), stack(2.4), bank(5, drop + 4, drop + 40), mic(2.6), bank(6, drop + 16, drop + 52)]
        lane(40, wobble: 6, gap: 1...5) { mid[$0 % mid.count] }
        lane(95, wobble: 20, gap: 2...10) { [self] i in bank(7 + i % 5, self.drop + 20, self.drop + 70) }
        lane(180, wobble: 50, gap: 4...16, span: 640) { [self] i in bank(12 + i % 4, self.drop + 30, self.drop + 110) }
    }
    /// Through Time (TimeTravel.swift): everything beside the road is built in all seven of its ages, and shows the one for the stretch of
    /// road it stands beside (put) - so as he runs the city goes from huts to temples to castles to mills to towers to the future to
    /// ruins, and round again.
    private func timeWorld() {
        func tex(_ key: String, _ img: UIImage) -> SCNMaterial { keep("tt." + key) { Art.material(img, repeats: true) } }
        let thatch = col(0xa8824a), hide = col(0x8a6a4a), rock = col(0x8a8478), fire = lit(0xffa040, 2.2), pine = col(0x3a5a32), leaf = col(0x4a7a3a)
        let marble = col(0xeee8dc), sandstone = col(0xd8c8a8), cypress = col(0x2e4a2a), bronze = keep("tt.bronze") { let m = SCNMaterial(); Art.solid(m, 0xb08840, metal: true); return m }
        let castle = tex("stone", Art.timeStone), slate = col(0x4a4e5a), timber = tex("timber", Art.timeTimber), tiles = col(0x7a4a32)
        let brick = tex("brick", Art.timeBrick), brickC = col(0x8a4a3a), iron = col(0x3a3a3e), smoke = keep("tt.smoke") { let m = Art.material(UIColor(hex: 0xb8b4ac)); m.transparency = 0.75; return m }
        let gherkin = keep("tt.gherkin") { let m = Art.material(Art.facade(.desMoines, 2, lit: false), repeats: true); m.diffuse.contentsTransform = SCNMatrix4MakeScale(3, 4, 1); return m }
        let glassT = keep("tt.glass") { Art.material(Art.facade(.desMoines, 2, lit: false), emission: Art.facade(.desMoines, 2, lit: true), glow: 0, repeats: true) }, concrete = col(0xb8bcc0)
        let future = tex("future", Art.timeFuture), white = col(0xeef0f6), neon = lit(0x9ae8ff, 1.8)
        let ruin = tex("ruin", Art.timeRuin), vine = col(0x4a7a3a)
        windows.append(glassT)

        /// One plot beside the road, as it is in each age (scale s: 1 near the road, bigger further off).
        func plot(_ seed: Int, _ s: Float) -> Proto {
            let n = SCNNode(); var d = Art.PaintDice(UInt64(seed * 31 + 7))
            func r(_ a: Float, _ b: Float) -> Float { Float(d.r(CGFloat(a), CGFloat(b))) }
            func age(_ build: (SCNNode) -> Void) { let a = SCNNode(); build(a); n.addChildNode(flat(a)) }
            age { a in                                                      // the Stone Age: huts of hide and thatch round a fire, standing stones, pines
                for k in 0..<3 { let x = r(-8, 8) * s, z = r(-6, 6) * s, hs = r(0.8, 1.2) * s
                    add(cone(3 * hs, 0.1, 4.5 * hs, segs: 9), k % 2 == 0 ? thatch : hide, to: a, at: V3(x, 2.25 * hs, z + 6 * s)) }
                add(cone(0.6 * s, 0.05, 1.2 * s, segs: 6), fire, to: a, at: V3(0, 0.6 * s, 6 * s))
                for k in 0..<5 { let ang = Float(k) / 5 * 6.28; add(SCNBox(width: CGFloat(1.2 * s), height: CGFloat(r(3, 5) * s), length: CGFloat(0.8 * s), chamferRadius: 0.2), rock, to: a, at: V3(9 * s + cos(ang) * 3 * s, 1.8 * s, 14 * s + sin(ang) * 3 * s), turn: V3(0, ang, 0)) }
                for _ in 0..<2 { let x = r(-10, 10) * s; add(cone(2.4 * s, 0, 9 * s, segs: 7), pine, to: a, at: V3(x, 4.5 * s, r(14, 20) * s)) }
            }
            age { a in                                                      // the ancient world: a marble temple on its steps, an obelisk, cypresses
                let tw = 14 * s, tl = 10 * s
                add(SCNBox(width: CGFloat(tw + 2 * s), height: CGFloat(1.4 * s), length: CGFloat(tl + 2 * s), chamferRadius: 0), marble, to: a, at: V3(0, 0.7 * s, tl / 2 + 2 * s))
                for k in 0..<6 { for row in [0, 1] as [Float] { add(cyl(0.5 * s, 7 * s, segs: 10), marble, to: a, at: V3((Float(k) - 2.5) * tw / 6, 4.9 * s, 2 * s + row * tl)) } }
                add(SCNBox(width: CGFloat(tw + 1 * s), height: CGFloat(1.2 * s), length: CGFloat(tl + 1 * s), chamferRadius: 0), marble, to: a, at: V3(0, 9 * s, tl / 2 + 2 * s))
                add(SCNPyramid(width: CGFloat(tw + 1 * s), height: CGFloat(2.6 * s), length: CGFloat(tl + 1 * s)), sandstone, to: a, at: V3(0, 9.6 * s, tl / 2 + 2 * s), scale: V3(1, 1, 1))
                add(SCNPyramid(width: CGFloat(1.6 * s), height: CGFloat(12 * s), length: CGFloat(1.6 * s)), sandstone, to: a, at: V3(9 * s, 0, 16 * s))
                for k in 0..<3 { add(cone(0.9 * s, 0.1, 8 * s, segs: 7), cypress, to: a, at: V3(-9 * s + Float(k) * 2.4 * s, 4 * s, 15 * s)) }
                add(SCNSphere(radius: CGFloat(0.5 * s)), bronze, to: a, at: V3(0, 13 * s, 7 * s))
            }
            age { a in                                                      // the Middle Ages: a castle tower and its wall, a timbered house
                let tr = 3.2 * s, th = r(12, 18) * s
                add(cyl(tr, th, segs: 12), castle, to: a, at: V3(-6 * s, th / 2, 9 * s)); add(cone(tr + 0.6 * s, 0.1, 5 * s, segs: 12), slate, to: a, at: V3(-6 * s, th + 2.5 * s, 9 * s))
                add(SCNBox(width: CGFloat(10 * s), height: CGFloat(7 * s), length: CGFloat(2 * s), chamferRadius: 0), castle, to: a, at: V3(2 * s, 3.5 * s, 12 * s))
                for k in 0..<5 { add(SCNBox(width: CGFloat(1.2 * s), height: CGFloat(1.2 * s), length: CGFloat(2 * s), chamferRadius: 0), castle, to: a, at: V3(-2 * s + Float(k) * 2 * s, 7.6 * s, 12 * s)) }
                a.addChildNode(slab(7 * s, 7 * s, 6 * s, timber, tiles, tile: 4, at: V3(6 * s, 0, 2 * s)))
                a.addChildNode(hat(7 * s, 6 * s, 3.5 * s, tx: 0, tz: 6 * s, tiles, at: V3(6 * s, 7 * s, 2 * s)))
            }
            age { a in                                                      // the Age of Steam: a brick mill, its chimneys smoking, an iron water tank
                let mw = 16 * s, mh = r(8, 12) * s
                a.addChildNode(slab(mw, mh, 10 * s, brick, iron, tile: 6, at: V3(0, 0, 4 * s)))
                for k in 0..<2 { let x = Float(k) * 8 * s - 4 * s, ch = mh + r(10, 16) * s
                    add(cyl(0.9 * s, ch, segs: 10), brickC, to: a, at: V3(x, ch / 2, 16 * s))
                    for j in 0..<3 { add(ball(Float(1.4 + Double(j) * 0.6) * s, segs: 8), smoke, to: a, at: V3(x + Float(j) * 1.5 * s, ch + Float(j) * 2.2 * s + 1.4 * s, 16 * s)) } }
                add(cyl(2.2 * s, 3 * s, segs: 12), iron, to: a, at: V3(10 * s, mh + 1.5 * s, 8 * s))
            }
            age { a in                                                      // London today: the Shard, the Gherkin, a tower of glass and concrete
                let tw = r(7, 10) * s, th = r(18, 30) * s
                switch seed % 3 {
                case 0: add(SCNPyramid(width: CGFloat(tw * 1.1), height: CGFloat(th * 1.6), length: CGFloat(tw * 1.1)), glassT, to: a, at: V3(-3 * s, 0, 6 * s))      // the Shard, a splinter of glass
                case 1: add(ball(tw * 0.55, segs: 18), gherkin, to: a, at: V3(2 * s, th * 0.55, 6 * s), scale: V3(1, 2.3, 1))      // the Gherkin
                default: a.addChildNode(slab(tw, th, tw * 0.9, glassT, concrete, at: V3(0, 0, r(2, 8) * s)))
                }
                add(SCNPyramid(width: CGFloat(4 * s), height: CGFloat(3 * s), length: CGFloat(4 * s)), concrete, to: a, at: V3(9 * s, 0, 14 * s))
            }
            age { a in                                                      // the future: white towers curving up, a ring of light round each, a sphere on a stalk
                for k in 0..<2 { let tr = r(2.6, 3.6) * s, th = r(22, 40) * s, x = Float(k) * 12 * s - 6 * s, z = r(6, 12) * s
                    add(cyl(tr, th, segs: 14), future, to: a, at: V3(x, th / 2, z)); add(ball(tr, segs: 14), white, to: a, at: V3(x, th, z))
                    add(SCNTorus(ringRadius: CGFloat(tr + 1.6 * s), pipeRadius: CGFloat(0.18 * s)), neon, to: a, at: V3(x, th * 0.7, z)) }
                add(cyl(0.3 * s, 14 * s, segs: 6), white, to: a, at: V3(0, 7 * s, 18 * s)); add(ball(3 * s, segs: 14), white, to: a, at: V3(0, 16 * s, 18 * s))
            }
            age { a in                                                      // the ruins: broken towers gone green, trees growing out of them
                let tw = r(8, 11) * s, th = r(10, 20) * s
                a.addChildNode(slab(tw, th, tw * 0.9, ruin, rock, at: V3(-4 * s, 0, 4 * s)))
                add(SCNBox(width: CGFloat(tw), height: CGFloat(4 * s), length: CGFloat(tw * 0.9), chamferRadius: 0), ruin, to: a, at: V3(-4 * s + 1, th + 1 * s, 4 * s + tw * 0.45), turn: V3(0.3, 0, 0.4))
                for k in 0..<6 { add(ball(r(1.4, 2.6) * s, segs: 7), vine, to: a, at: V3(r(-9, 9) * s, r(0, th) , r(2, 14) * s)) }
                for _ in 0..<2 { let x = r(4, 10) * s; add(cyl(0.3 * s, 6 * s, segs: 5), hide, to: a, at: V3(x, 3 * s, 14 * s)); add(ball(3 * s, segs: 8), leaf, to: a, at: V3(x, 7 * s, 14 * s)) }
                add(SCNBox(width: CGFloat(3 * s), height: CGFloat(1.5 * s), length: CGFloat(2 * s), chamferRadius: 0.3), rock, to: a, at: V3(6 * s, 0.7 * s, 4 * s), turn: V3(0.2, 0.5, 0.1))
            }
            return (n, 24 * s, 30 * s)
        }
        let near: [Proto] = (0..<6).map { plot($0, 1) }
        lane(14, gap: 1...5, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = (6..<10).map { plot($0, 1.5) }
        lane(42, wobble: 8, gap: 3...10) { mid[$0 % mid.count] }
        let far: [Proto] = (10..<13).map { plot($0, 2.4) }
        lane(100, wobble: 30, gap: 6...20) { far[$0 % far.count] }
        let hills = keep("tt.hill") { let m = SCNMaterial(); Art.solid(m, 0x8a9a6a, metal: false); return m }
        lane(190, wobble: 60, gap: 0...30, span: 640) { [self] _ in let nd = SCNNode(), r = rnd(50, 90), hh = rnd(30, 70); add(cone(r, r * 0.3, hh, segs: 9), hills, to: nd, at: V3(0, hh / 2 - 2, r)); return (flat(nd), r * 1.6, hh) }
    }
    /// Blueprint City (Blueprint.swift): towers, terraces and houses drawn in white line, nothing between the lines until the print line
    /// reaches them (Art.blueprintify); dimension lines, section marks, labels and a north arrow stood up among them; wireframe spheres.
    private func blueprintWorld() {
        let roof = keep("bp.roof") { let m = Art.material(Art.blueprintRoof, repeats: true); Art.blueprintify(m); return m }
        let wire = keep("bp.wire") { let m = Art.material(UIColor(hex: Art.BP.line), lighting: .constant, emission: UIColor(hex: Art.BP.line), glow: 0.8); m.fillMode = .lines; m.isDoubleSided = true; return m }
        func tower(_ w: Float, _ h: Float, _ v: Int, setback: Bool) -> Proto {
            let n = SCNNode(); n.addChildNode(slab(w, h, w * 0.85, face(v), roof))
            if setback { n.addChildNode(slab(w * 0.6, h * 0.25, w * 0.5, face(v), roof, at: V3(0, h, w * 0.18))) }
            return (flat(n), w, h * (setback ? 1.25 : 1))
        }
        func note(_ kind: String, _ size: Float) -> Proto { standee(Art.blueprintCut(kind), "bp." + kind, size, lift: drop - size * 0.3) }      // up among the towers' tops, where he sees them (on the street they were below the roofs)
        func globe(_ r: Float) -> Proto { let n = SCNNode(); let s = SCNSphere(radius: CGFloat(r)); s.segmentCount = 12; add(s, wire, to: n, at: V3(0, r, r)); return (flat(n), r * 2, r * 2) }
        let near: [Proto] = [tower(14, drop - 4, 0, setback: false), note("dim", 10), tower(12, drop + 6, 1, setback: true), tower(16, drop - 8, 2, setback: false), note("section", 7), tower(13, drop + 2, 0, setback: true), globe(5)]
        lane(13, gap: 0.6...3, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = [tower(18, drop + 18, 1, setback: true), note("label", 16), tower(20, drop + 6, 0, setback: false), globe(9), tower(16, drop + 30, 2, setback: true), note("north", 12)]
        lane(40, wobble: 8, gap: 3...10) { mid[$0 % mid.count] }
        lane(95, wobble: 30, gap: 6...20) { [self] i in i % 6 == 3 ? globe(rnd(12, 18)) : tower(rnd(18, 30), self.drop + rnd(20, 80), i % 3, setback: i % 2 == 0) }
        lane(180, wobble: 60, gap: 10...40, span: 640) { [self] i in tower(rnd(26, 40), self.drop + rnd(60, 150), i % 3, setback: i % 3 == 0) }
    }
    /// Silhouette City (Silhouette.swift): black shapes only - towers, cranes, palms, pylons strung with wire, a Ferris wheel, birds
    /// going over - standing in the haze of the sunset, so that each row back is a paler layer than the one before it.
    private func silhouetteWorld() {
        let ink = keep("sil.ink") { Art.material(UIColor.black, lighting: .constant) }
        let bird = keep("sil.bird") { let m = Art.material(Art.silhouetteBird, lighting: .constant); m.isDoubleSided = true; return m }
        func tower(_ w: Float, _ h: Float, mast: Bool) -> Proto {
            let n = SCNNode(); add(SCNBox(width: CGFloat(w), height: CGFloat(h), length: CGFloat(w * 0.8), chamferRadius: 0), ink, to: n, at: V3(0, h / 2, w * 0.4))
            if mast { add(cyl(0.25, 9, segs: 5), ink, to: n, at: V3(0, h + 4.5, w * 0.4)) } else { add(SCNBox(width: CGFloat(w * 0.5), height: CGFloat(w * 0.4), length: CGFloat(w * 0.4), chamferRadius: 0), ink, to: n, at: V3(w * 0.15, h + w * 0.2, w * 0.4)) }
            return (flat(n), w, h + (mast ? 9 : w * 0.4))
        }
        func crane(_ h: Float) -> Proto {                                   // a tower crane, its jib out over the street
            let n = SCNNode()
            add(SCNBox(width: 1.4, height: CGFloat(h), length: 1.4, chamferRadius: 0), ink, to: n, at: V3(0, h / 2, 3))
            add(SCNBox(width: CGFloat(h * 0.9), height: 0.9, length: 0.9, chamferRadius: 0), ink, to: n, at: V3(h * 0.2, h, 3))
            add(SCNBox(width: 3, height: 2, length: 1.6, chamferRadius: 0), ink, to: n, at: V3(-h * 0.2, h - 0.6, 3))
            add(cyl(0.06, h * 0.3, segs: 4), ink, to: n, at: V3(h * 0.5, h * 0.85, 3)); add(SCNBox(width: 1, height: 0.8, length: 1, chamferRadius: 0), ink, to: n, at: V3(h * 0.5, h * 0.7, 3))
            return (flat(n), h * 0.9, h)
        }
        func palm(_ s: Float) -> Proto {                                    // a palm tree, leaning
            let n = SCNNode(); var x: Float = 0
            for k in 0..<6 { add(cyl(0.35 * s, 2.2 * s, segs: 5), ink, to: n, at: V3(x, (Float(k) + 0.5) * 2.1 * s, 2), turn: V3(0, 0, -0.08 * Float(k))); x += 0.18 * s * Float(k) }
            for k in 0..<7 { let a = Float(k) / 7 * 6.28; add(SCNBox(width: CGFloat(4.6 * s), height: 0.12, length: CGFloat(0.8 * s), chamferRadius: 0), ink, to: n, at: V3(x + cos(a) * 2 * s, 12.8 * s - 0.6 * s, 2 + sin(a) * 2 * s), turn: V3(0, -a, -0.45)) }
            return (flat(n), 6 * s, 13 * s)
        }
        func pylon(_ h: Float) -> Proto {                                   // a pylon, its arms and wires
            let n = SCNNode()
            add(SCNPyramid(width: 5, height: CGFloat(h), length: 5), ink, to: n, at: V3(0, 0, 3))
            for y in [h * 0.72, h * 0.88] { add(SCNBox(width: 10, height: 0.4, length: 0.4, chamferRadius: 0), ink, to: n, at: V3(0, y, 3)) }
            for x in [-4.6, 4.6] as [Float] { add(cyl(0.04, 40, segs: 3), ink, to: n, at: V3(x, h * 0.72 - 0.8, 3), turn: V3(.pi / 2, 0, 0)) }
            return (flat(n), 10, h)
        }
        func wheel(_ r: Float) -> Proto {                                   // a Ferris wheel
            let n = SCNNode()
            add(SCNTorus(ringRadius: CGFloat(r), pipeRadius: CGFloat(r * 0.03)), ink, to: n, at: V3(0, r + 2, 3), turn: V3(.pi / 2, 0, 0))
            for k in 0..<12 { let a = Float(k) / 12 * 6.28; add(SCNBox(width: 0.25, height: CGFloat(r * 2), length: 0.25, chamferRadius: 0), ink, to: n, at: V3(0, r + 2, 3), turn: V3(0, 0, a / 2))
                add(SCNBox(width: CGFloat(r * 0.14), height: CGFloat(r * 0.16), length: CGFloat(r * 0.14), chamferRadius: 0), ink, to: n, at: V3(cos(a) * r, r + 2 + sin(a) * r - r * 0.1, 3)) }
            for s in [-1, 1] as [Float] { add(SCNBox(width: 0.6, height: CGFloat(r + 2), length: 0.6, chamferRadius: 0), ink, to: n, at: V3(s * r * 0.3, (r + 2) / 2, 3), turn: V3(0, 0, s * 0.3)) }
            return (flat(n), r * 2.2, r * 2 + 2)
        }
        func birds(_ seed: Int) -> Proto {                                  // birds going over, high up
            let n = SCNNode(); var d = Art.PaintDice(UInt64(seed + 9))
            for _ in 0..<5 { let p = add(SCNPlane(width: 2.4, height: 1.2), bird, to: n, at: V3(Float(d.r(-10, 10)), drop + Float(d.r(16, 40)), Float(d.r(-10, 10)))); p.constraints = [SCNBillboardConstraint()] }
            return (n, 30, 0)
        }
        let near: [Proto] = [tower(14, drop - 4, mast: false), palm(1.2), tower(12, drop + 6, mast: true), pylon(drop + 10), tower(16, drop - 8, mast: false), palm(1.4), crane(drop + 16), tower(13, drop + 2, mast: false)]
        lane(13, gap: 0.6...3) { near[$0 % near.count] }
        let mid: [Proto] = [tower(18, drop + 18, mast: true), wheel(14), tower(20, drop + 6, mast: false), crane(drop + 30), tower(16, drop + 30, mast: true), palm(2.2)]
        lane(40, wobble: 8, gap: 3...10) { mid[$0 % mid.count] }
        lane(95, wobble: 30, gap: 6...20) { [self] i in i % 5 == 2 ? crane(self.drop + rnd(30, 50)) : tower(rnd(18, 30), self.drop + rnd(20, 80), mast: i % 2 == 0) }
        lane(180, wobble: 60, gap: 10...40, span: 640) { [self] i in tower(rnd(26, 40), self.drop + rnd(60, 150), mast: i % 3 == 0) }
        lane(60, gap: 30...80, sides: [1]) { birds($0) }
    }
    /// Thermal City (Thermal.swift): towers seen as heat - cool walls, warm windows, hot machines on every roof - chimneys and the
    /// stacks of a works pouring hot plumes straight up, substations humming hot, water tanks cold and black, and steam from the vents.
    private func thermalWorld() {
        let roof = keep("th.roof") { Art.material(Art.heat(0.07)) }
        let cold = keep("th.cold") { Art.material(Art.heat(0.05)) }, warm = keep("th.warm") { Art.material(Art.heat(0.24)) }
        func hot(_ h: CGFloat) -> SCNMaterial { keep("th.hot\(Int(h * 100))") { Art.heatMat(h) } }
        let plume = keep("th.plume") { let m = Art.material(Art.heat(0.26), lighting: .constant); m.transparency = 0.2; m.writesToDepthBuffer = false; m.blendMode = .add; return m }
        func machine(_ n: SCNNode, at p: V3) {                              // an air-conditioning unit: a box, its fan burning
            add(SCNBox(width: 2.4, height: 1.4, length: 2.0, chamferRadius: 0), warm, to: n, at: p + V3(0, 0.7, 0))
            add(cyl(0.75, 0.12, segs: 16), hot(0.85), to: n, at: p + V3(0, 1.46, 0))
        }
        func stack(_ n: SCNNode, at p: V3, h: Float, r: Float) {            // a chimney, warm, its plume rising hot and cooling as it goes
            add(cyl(r, h, segs: 10), warm, to: n, at: p + V3(0, h / 2, 0)); add(cyl(r * 1.05, 1.2, segs: 10), hot(0.7), to: n, at: p + V3(0, h - 0.6, 0))
            for k in 0..<4 { let f = Float(k); add(ball(r * (1.0 + f * 0.35), segs: 8), plume, to: n, at: p + V3(f * 0.9, h + 1.2 + f * r * 1.6, 0)) }      // drifting off on the wind
        }
        func tower(_ w: Float, _ h: Float, _ v: Int, top: Int) -> Proto {
            let n = SCNNode(); n.addChildNode(slab(w, h, w * 0.85, face(v), roof))
            switch top {
            case 0: machine(n, at: V3(-w * 0.2, h, w * 0.3)); machine(n, at: V3(w * 0.2, h, w * 0.55))
            case 1: stack(n, at: V3(w * 0.25, h, w * 0.4), h: 7, r: 0.7)
            case 2: add(cyl(2.0, 3.2, segs: 14), cold, to: n, at: V3(-w * 0.15, h + 3.6, w * 0.4)); for s in [-1, 1] as [Float] { add(cyl(0.15, 2.4, segs: 5), cold, to: n, at: V3(-w * 0.15 + s * 1.4, h + 1.2, w * 0.4)) }      // a water tank: cold, black against the sky
            default: break
            }
            return (flat(n), w, h + (top == 1 ? 12 : top == 2 ? 5 : 1.5))
        }
        func works(_ s: Float) -> Proto {                                   // a works: a long shed and three tall stacks
            let n = SCNNode(); n.addChildNode(slab(20 * s, 7 * s, 12 * s, face(1), roof))
            for k in 0..<3 { stack(n, at: V3((Float(k) - 1) * 5 * s, 0, 14 * s), h: (24 + Float(k) * 6) * s, r: 0.9 * s) }
            return (flat(n), 20 * s, 42 * s)
        }
        func substation(_ s: Float) -> Proto {                              // a substation: transformers, hot, in a cold steel frame
            let n = SCNNode()
            for k in 0..<3 { let x = (Float(k) - 1) * 3.4 * s; add(SCNBox(width: CGFloat(2.4 * s), height: CGFloat(2.6 * s), length: CGFloat(2 * s), chamferRadius: 0), hot(0.62), to: n, at: V3(x, 1.3 * s, 3))
                for f in 0..<4 { add(SCNBox(width: CGFloat(0.12 * s), height: CGFloat(2.2 * s), length: CGFloat(2.2 * s), chamferRadius: 0), warm, to: n, at: V3(x - 1.3 * s - Float(f) * 0.2 * s, 1.3 * s, 3)) } }
            for x in [-5.4, 5.4] as [Float] { add(cyl(0.2 * s, 9 * s, segs: 5), cold, to: n, at: V3(x * s, 4.5 * s, 3)) }
            add(SCNBox(width: CGFloat(11.2 * s), height: CGFloat(0.3 * s), length: CGFloat(0.3 * s), chamferRadius: 0), cold, to: n, at: V3(0, 9 * s, 3))
            return (flat(n), 12 * s, 9 * s)
        }
        let near: [Proto] = [tower(14, drop - 4, 0, top: 0), tower(12, drop + 6, 2, top: 3), substation(1), tower(16, drop - 8, 1, top: 2), tower(13, drop + 2, 0, top: 0), tower(15, drop + 8, 2, top: 1), tower(14, drop - 2, 1, top: 3)]
        lane(13, gap: 0.6...3, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = [tower(18, drop + 18, 2, top: 1), works(1), tower(20, drop + 6, 0, top: 0), tower(16, drop + 30, 1, top: 2), substation(1.6)]
        lane(40, wobble: 8, gap: 3...10) { mid[$0 % mid.count] }
        lane(95, wobble: 30, gap: 6...20) { [self] i in i % 6 == 3 ? works(1.6) : tower(rnd(18, 30), self.drop + rnd(20, 80), i % 3, top: i % 4) }
        lane(180, wobble: 60, gap: 10...40, span: 640) { [self] i in tower(rnd(26, 40), self.drop + rnd(60, 150), i % 3, top: i % 2 == 0 ? 1 : 3) }
    }
    /// Comic Pop City (Comic.swift): towers in red brick, yellow and blue glass, wooden water tanks on their roofs as in every comic
    /// ever drawn, and the words of the fight standing up among them - POW!, ZAP!, BOOM! - and the captions.
    private func comicWorld() {
        let roof = keep("cm.roof") { Art.material(UIColor(hex: 0x3a3a44)) }
        let wood = keep("cm.wood") { Art.material(UIColor(hex: 0xb85a2a)) }, ink = keep("cm.ink") { Art.material(UIColor(hex: Art.CM.ink)) }
        let red = keep("cm.red") { Art.material(UIColor(hex: Art.CM.red)) }, yellow = keep("cm.yellow") { Art.material(UIColor(hex: Art.CM.yellow)) }
        func tank(_ n: SCNNode, at p: V3) {                                 // a wooden water tank on legs, its cone of a lid
            add(cyl(1.5, 2.6, segs: 14), wood, to: n, at: p + V3(0, 3.3, 0)); add(cone(1.7, 0.1, 1.2, segs: 14), ink, to: n, at: p + V3(0, 5.2, 0))
            for (dx, dz) in [(-1, -1), (1, -1), (-1, 1), (1, 1)] as [(Float, Float)] { add(cyl(0.1, 2.0, segs: 5), ink, to: n, at: p + V3(dx * 1.1, 1.0, dz * 1.1)) }
        }
        func tower(_ w: Float, _ h: Float, _ v: Int, top: Int) -> Proto {
            let n = SCNNode(); n.addChildNode(slab(w, h, w * 0.85, face(v), roof))
            switch top {
            case 0: tank(n, at: V3(w * 0.2, h, w * 0.4))
            case 1: add(SCNBox(width: CGFloat(w * 0.5), height: 3, length: CGFloat(w * 0.4), chamferRadius: 0), red, to: n, at: V3(-w * 0.1, h + 1.5, w * 0.4)); add(cyl(0.12, 7, segs: 5), ink, to: n, at: V3(w * 0.3, h + 3.5, w * 0.3)); add(ball(0.4, segs: 8), yellow, to: n, at: V3(w * 0.3, h + 7, w * 0.3))
            default: break
            }
            return (flat(n), w, h + (top == 0 ? 6 : top == 1 ? 7 : 0))
        }
        func word(_ kind: String, _ size: Float, up: Float = 2) -> Proto { standee(Art.comicCut(kind), "cm." + kind, size, lift: drop + up) }      // the sound effects hang in the air over the roofs
        let near: [Proto] = [tower(14, drop - 4, 0, top: 0), word("pow", 8), tower(12, drop + 6, 1, top: 1), tower(16, drop - 8, 2, top: 2), word("meanwhile", 10), tower(13, drop + 2, 0, top: 0), word("zap", 7), tower(15, drop + 8, 1, top: 0)]
        lane(13, gap: 0.6...3, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = [tower(18, drop + 18, 1, top: 0), word("boom", 15, up: 8), tower(20, drop + 6, 2, top: 1), word("wham", 13, up: 6), tower(16, drop + 30, 0, top: 0), word("thought", 12, up: 10)]
        lane(40, wobble: 8, gap: 3...10) { mid[$0 % mid.count] }
        lane(95, wobble: 30, gap: 6...20) { [self] i in i % 5 == 2 ? word(["kapow", "bam", "pow"][i % 3], 22, up: 14) : tower(rnd(18, 30), self.drop + rnd(20, 80), i % 3, top: i % 3) }
        lane(180, wobble: 60, gap: 10...40, span: 640) { [self] i in tower(rnd(26, 40), self.drop + rnd(60, 150), i % 3, top: i % 2 == 0 ? 0 : 2) }
    }
    static let tubeLength: Float = 1056                                    // twelve map tiles: enough to reach the haze ahead and behind
    private let tubeShell = SCNNode(), sunLine = SCNNode()
    private lazy var sunLineMat: SCNMaterial = Art.material(UIColor(hex: 0xfff6e2), lighting: .constant, emission: UIColor(hex: 0xfff6e2), glow: 1.6)

    /// Swings the whole city round him about the line of the course: 0 as built, pi with the other city underfoot.
    func flip(_ angle: Float) { turn.simdEulerAngles = V3(0, 0, angle) }

    /// Broken Game (Broken.swift): towers in developer grid, one or two only their wireframe, debug labels left standing about, and
    /// things that never loaded. All of it shakes itself apart as the level goes on (glitchy materials, Game.brokenLife).
    private func broken() {
        func grid(_ v: Int) -> SCNMaterial { keep("bg\(v)") { let m = Art.material(Art.brokenFacade(v), repeats: true); m.lightingModel = .lambert; Art.glitchify(m); return m } }
        let top = keep("bgtop") { let m = Art.material(Art.protoGrid(256, base: 0x8a8c92, line: 0x3a3c42), repeats: true); Art.glitchify(m); return m }
        let wire = keep("bgwire") { let m = Art.material(UIColor(hex: Art.BG.wire), lighting: .constant, emission: UIColor(hex: Art.BG.wire), glow: 1.2); m.fillMode = .lines; m.isDoubleSided = true; return m }
        func tower(_ w: Float, _ h: Float, _ v: Int, wired: Bool = false) -> Proto {
            let n = SCNNode()
            if wired { let b = SCNBox(width: CGFloat(w), height: CGFloat(h), length: CGFloat(w * 0.85), chamferRadius: 0); b.widthSegmentCount = 4; b.heightSegmentCount = max(2, Int(h / 6)); b.lengthSegmentCount = 4; add(b, wire, to: n, at: V3(0, h / 2, w * 0.42)) }
            else { n.addChildNode(slab(w, h, w * 0.85, grid(v), top)) }
            return (flat(n), w, h)
        }
        func label(_ text: String, _ size: Float) -> Proto { standee(Art.brokenCut("label:" + text), "lbl" + text, size, aspect: 0.19, lift: drop + 1) }      // left floating in mid-air, as debug labels are
        func missingBlock(_ s: Float) -> Proto { let n = SCNNode(), m = keep("bgmissing") { let x = Art.material(Art.bgMissing); Art.glitchify(x); return x }; add(SCNBox(width: CGFloat(s), height: CGFloat(s), length: CGFloat(s), chamferRadius: 0), m, to: n, at: V3(0, s / 2 + 2, s), turn: V3(0.3, 0.6, 0.2)); return (flat(n), s * 1.4, s) }
        let near: [Proto] = [tower(14, drop - 3, 0), tower(12, drop + 4, 1), label("TODO: building", 9), tower(16, drop - 6, 2), tower(13, drop + 2, 0, wired: true), tower(15, drop + 8, 1), missingBlock(6)]
        lane(13, gap: 0.6...3, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = [tower(18, drop + 20, 1), tower(20, drop + 6, 0, wired: true), label("placeholder_final_FINAL_v2", 14), tower(16, drop + 30, 2), missingBlock(10), tower(22, drop + 12, 0)]
        lane(40, wobble: 8, gap: 3...10) { mid[$0 % mid.count] }
        lane(95, wobble: 30, gap: 6...20) { [self] i in i % 5 == 2 ? label(["x: NaN", "LOD missing", "asset not found", "NullReference", "fps: 3"][i % 5], 22) : tower(rnd(18, 30), self.drop + rnd(20, 80), i % 3, wired: i % 4 == 1) }
        lane(180, wobble: 60, gap: 10...40, span: 640) { [self] i in tower(rnd(26, 40), self.drop + rnd(60, 160), i % 3, wired: i % 3 == 0) }
    }

    /// Code City: a city of black glass towers, very tall and close together, the green code pouring down every face of them (it scrolls,
    /// see scrollCode), lights along their edges and on their masts, data halls between them, and beams of green light standing up
    /// into the falling sky.
    /// Line City: white blocks outlined in ink with their windows drawn on, and drawings stood up among them - trees like lollipops,
    /// lamp-posts, signs with a little running man - turned always to face him, flat as the page they came from.
    private func lineCity() {
        let top = keep("paper") { Art.material(UIColor(hex: Art.LN.paper), lighting: .constant) }
        func block(_ w: Float, _ h: Float, _ v: Int) -> Proto { let n = SCNNode(); n.addChildNode(slab(w, h, w * 0.8, face(v), top)); return (flat(n), w, h) }
        func cut(_ kind: String, _ size: Float) -> Proto {
            let n = SCNNode(), m = keep("cut." + kind) { let x = Art.material(Art.lineCut(kind), lighting: .constant); x.isDoubleSided = true; return x }
            let p = add(SCNPlane(width: CGFloat(size), height: CGFloat(size)), m, to: n, at: V3(0, size / 2, 0)); let c = SCNBillboardConstraint(); c.freeAxes = .Y; p.constraints = [c]
            return (n, size * 0.7, size)
        }
        let near: [Proto] = [block(14, drop - 3, 0), cut("tree", 8), block(18, drop + 6, 1), block(12, drop - 7, 2), cut("lamp", 7), block(16, drop + 1, 0), cut("sign", 6), block(13, drop + 12, 2)]
        lane(13, gap: 1...5, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = [block(20, drop + 20, 1), cut("tree", 12), block(16, drop + 40, 2), block(22, drop + 8, 0)]
        lane(40, wobble: 8, gap: 3...12) { mid[$0 % mid.count] }
        lane(95, wobble: 30, gap: 8...24) { $0 % 4 == 1 ? cut("tree", 18) : block(rnd(18, 30), self.drop + rnd(40, 110), $0 % 3) }
        lane(180, wobble: 60, gap: 10...50, span: 640) { [self] i in i % 2 == 0 ? cut("mountain", rnd(70, 120)) : block(rnd(24, 36), drop + rnd(60, 160), i % 3) }
    }

    private func codeCity() {
        let roofTop = col(0x030a06)
        func tower(_ w: Float, _ h: Float, _ v: Int, mast: Bool) -> Proto {
            let n = SCNNode(), l = w * 0.9; n.addChildNode(slab(w, h, l, face(v), roofTop))
            for x in [-w / 2, w / 2] { add(SCNBox(width: 0.25, height: CGFloat(h), length: 0.25, chamferRadius: 0), lit(0x14b83a, 1.4), to: n, at: V3(x, h / 2, 0)) }      // its edges, lit
            add(SCNBox(width: CGFloat(w), height: 0.25, length: 0.25, chamferRadius: 0), lit(0x3aff6a, 1.6), to: n, at: V3(0, h, 0))
            if mast { add(cyl(0.12, 9, segs: 6), col(0x0a1a0e), to: n, at: V3(0, h + 4.5, l / 2)); add(ball(0.35, segs: 8), lit(0xff3a3a, 2.4), to: n, at: V3(0, h + 9, l / 2)) }
            return (flat(n), w, h)
        }
        func hall(_ w: Float, _ h: Float) -> Proto {                         // a data hall: low and long, a band of green light along it
            let n = SCNNode(); n.addChildNode(slab(w, h, 18, face(1), roofTop))
            add(SCNBox(width: CGFloat(w), height: 0.6, length: 0.1, chamferRadius: 0), lit(0x3aff6a, 1.4), to: n, at: V3(0, h * 0.7, -0.05))
            for k in 0..<Int(w / 6) { add(cyl(1.2, 1.4, segs: 10), col(0x101814), to: n, at: V3(-w / 2 + 3 + Float(k) * 6, h + 0.7, 9)) }      // coolers on the roof
            return (flat(n), w, h)
        }
        func beam() -> Proto {                                              // a beam of green light standing up into the sky
            let n = SCNNode(), m = lit(0x3aff6a, 0.5); m.transparency = 0.35; m.blendMode = .add; m.writesToDepthBuffer = false
            add(cyl(1.6, 400, segs: 10), m, to: n, at: V3(0, 200, 4)); return (n, 6, 0)
        }
        let near: [Proto] = [tower(14, drop - 4, 0, mast: false), tower(12, drop + 16, 1, mast: true), tower(16, drop - 8, 2, mast: false), hall(30, drop - 12),
                             tower(13, drop + 34, 0, mast: true), tower(15, drop + 4, 2, mast: false)]
        lane(13, gap: 1...4, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = [tower(18, drop + 60, 1, mast: true), tower(16, drop + 20, 0, mast: false), tower(20, drop + 95, 2, mast: true), hall(40, drop - 10)]
        lane(42, wobble: 8, gap: 3...10) { mid[$0 % mid.count] }
        lane(90, wobble: 30, gap: 6...20) { $0 % 6 == 3 ? beam() : tower(rnd(18, 30), self.drop + rnd(90, 220), $0 % 3, mast: true) }
        lane(170, wobble: 60, gap: 10...40, span: 640) { $0 % 4 == 1 ? beam() : tower(rnd(26, 40), self.drop + rnd(150, 320), $0 % 3, mast: $0 % 2 == 0) }
    }

    /// The Starry Night: Saint-Rémy as he painted it. The course runs over the roofs of the village - blue houses with a few windows
    /// lit, dark roofs, chimneys - between cypresses like black-green flames, olive trees and haystacks in the fields, the church with
    /// its needle of a steeple, and the Alpilles rolling blue and violet beyond. Every surface is laid on in strokes (Starry.swift).
    private func starryNight() {
        let roof = skin("vgroof", bump: 1.4), stone = skin("vgstone", bump: 1.2), cyp = skin("vgcypress", bump: 1.6), olive = skin("vgolive", bump: 1.2)
        let hill = skin("vghill", bump: 1.4), bark = skin("vgbark"), wheat = skin("vgwheat", bump: 1.2)
        func cottage(_ w: Float, _ h: Float, _ v: Int, chimney: Bool) -> Proto {
            let n = SCNNode(), l: Float = 9, rise = w * 0.32
            n.addChildNode(slab(w, h, l, face(v), roof))
            n.addChildNode(hat(w, l, rise, tx: 0, tz: l, roof, tile: 4, over: 0.45, at: V3(0, h, 0)))           // a gable to the lane
            if chimney { n.addChildNode(slab(0.9, rise + 1.4, 0.9, stone, roof, tile: 2, at: V3(w * 0.26, h, l * 0.55))) }
            return (flat(n), w, h + rise)
        }
        func cypress(_ hgt: Float, _ seed: Float) -> SCNNode {               // a dark flame: blobs stacked and leaning, wavering up to a point
            let n = SCNNode(), r = hgt * 0.12
            for k in 0..<8 {
                let t = Float(k) / 7, rr = r * (1 - t * 0.8) * (k == 0 ? 0.85 : 1)
                add(ball(1, segs: 9), cyp, to: n, at: V3(sin(t * 4.5 + seed) * r * 0.35 * t, hgt * (0.1 + t * 0.78), cos(t * 3.7 + seed) * r * 0.2 * t), scale: V3(rr, hgt * 0.15, rr * 0.92))
            }
            add(cone(r * 0.22, 0.02, hgt * 0.18, segs: 6), cyp, to: n, at: V3(sin(4.5 + seed) * r * 0.35, hgt * 0.95, 0), turn: V3(0, 0, sin(seed) * 0.2))
            return n
        }
        func cypresses(_ count: Int, _ s: Float) -> Proto {
            let n = SCNNode()
            for i in 0..<count { let c = cypress(rnd(9, 15) * s, rnd(0, 6)); c.simdPosition = V3(Float(i) * 3.2 + rnd(-0.6, 0.6), 0, rnd(0, 3)); n.addChildNode(c) }
            return (flat(n), Float(count) * 3.2 + 1, 13 * s)
        }
        func olives(_ count: Int) -> Proto {                                // olive trees, low and round, their trunks twisted
            let n = SCNNode()
            for i in 0..<count {
                let x = Float(i) * 5.5 + rnd(-1, 1), z = rnd(0, 4), s = rnd(0.8, 1.2)
                add(cyl(0.22 * s, 2.2 * s, segs: 6), bark, to: n, at: V3(x, 1.1 * s, z), turn: V3(0, 0, rnd(-0.25, 0.25)))
                for (dx, dy, dz, r) in [(0, 2.9, 0, 1.7), (-1.1, 2.5, 0.5, 1.2), (1.0, 2.6, -0.4, 1.3), (0.2, 3.6, 0.2, 1.1)] as [(Float, Float, Float, Float)] { add(ball(1, segs: 9), olive, to: n, at: V3(x + dx * s, dy * s, z + dz * s), scale: V3(r * s, r * s * 0.75, r * s)) }
            }
            return (flat(n), Float(count) * 5.5 + 2, 4)
        }
        func haystacks(_ count: Int) -> Proto {
            let n = SCNNode()
            for i in 0..<count { let s = rnd(1.4, 2.2); add(ball(1, segs: 10), wheat, to: n, at: V3(Float(i) * 6 + rnd(-1, 1), s * 0.55, rnd(0, 5)), scale: V3(s, s * 1.25, s)); add(cone(s * 0.5, 0.05, s * 0.8, segs: 8), wheat, to: n, at: V3(Float(i) * 6, s * 1.6, 2)) }
            return (flat(n), Float(count) * 6 + 2, 3)
        }
        func church() -> Proto {                                            // the nave, the tower, and the steeple thin as a needle: a memory of the churches of the north
            let n = SCNNode(), h = drop - 1
            n.addChildNode(slab(9, h, 22, stone, roof, tile: 6)); n.addChildNode(hat(9, 22, 4.5, tx: 0, tz: 22, roof, tile: 4, over: 0.4, at: V3(0, h, 0)))
            n.addChildNode(slab(4.2, h + 9, 4.2, stone, roof, tile: 6, at: V3(0, 0, -1)))
            add(cone(2.6, 0.04, 16, segs: 8), col(0x1e4a57), to: n, at: V3(0, h + 9 + 8, 1.1))
            add(ball(0.22, segs: 8), lit(0xf4c84a, 1.4), to: n, at: V3(0, h + 9 + 16.2, 1.1))
            return (flat(n), 24, h + 25)
        }
        let near: [Proto] = [cottage(10, drop - 1.5, 0, chimney: true), cottage(8, drop - 2.5, 1, chimney: false), cypresses(2, 1), cottage(11, drop - 1, 2, chimney: true),
                             olives(2), cottage(9, drop - 2, 0, chimney: false), cottage(12, drop - 0.5, 1, chimney: true), cypresses(1, 1.2)]
        lane(12.5, gap: 0.8...3.5, ads: 3) { near[$0 % near.count] }
        let mid: [Proto] = [cottage(10, drop - 2, 1, chimney: true), olives(3), cottage(9, drop + 1, 2, chimney: false), haystacks(3), cypresses(3, 1.3), cottage(11, drop - 1, 0, chimney: true), church()]
        lane(30, wobble: 6, gap: 2...7) { mid[$0 % mid.count] }
        lane(58, wobble: 14, gap: 4...14) { $0 % 5 == 2 ? church() : $0 % 3 == 0 ? cypresses(2, 1.6) : mid[($0 + 3) % mid.count] }
        lane(96, wobble: 30, gap: 6...26, span: 560) { $0 % 2 == 0 ? haystacks(4) : cypresses(3, 1.8) }
        // the Alpilles, blue and violet, rolling round the valley
        lane(175, wobble: 90, gap: 0...30, span: 720) { [self] _ in let n = SCNNode(), r = rnd(60, 110), h = rnd(40, 85); add(ball(1, segs: 14), hill, to: n, at: V3(0, -h * 0.15, r), scale: V3(r, h, r * 1.2)); return (n, r * 1.6, 0) }
    }

}


// MARK: The Last Run's world

extension Scenery {
    /// Every world's streets, district by district (his wish, 2026-10-20: "all the past worlds' elements"): each world's own builder lays its
    /// rows as it always does, and then the rows at the same distance on the same side are made one - a stretch of New York, then of the
    /// Ink Mountains, then of Comic Pop City... - in an order of its own on each side, so every glance sideways is another world.
    fileprivate func lastWorld() {
        let builders: [(Place, () -> Void)] = [(.newYork, newYork), (.tokyo, tokyo), (.beijing, beijing), (.paris, paris), (.london, london), (.cairo, cairo),
                                               (.desMoines, desMoines), (.starryNight, starryNight), (.codeCity, codeCity), (.lineCity, lineCity), (.ukiyoe, ukiyoe),
                                               (.moon, moonBase), (.inkWash, inkWash), (.glass, glassWorld), (.blueprint, blueprintWorld), (.comic, comicWorld), (.silhouette, silhouetteWorld)]
        var groups: [[Lane]] = []
        for (p, build) in builders { let before = lanes.count; buildAs = p; build(); buildAs = nil; groups.append(Array(lanes[before...])) }
        lanes = []
        let edges: [Float] = [26, 70, 140]
        func band(_ d: Float) -> Int { edges.firstIndex { d < $0 } ?? edges.count }
        var dice = UInt64(0x1A57)
        func roll(_ n: Int) -> Int { dice = dice &* 6364136223846793005 &+ 1442695040888963407; return Int((dice >> 33) % UInt64(max(1, n))) }
        var spare: [Item] = []
        for side: Float in [1, -1] { for b in 0...edges.count {
            var pools: [[Item]] = groups.map { group in group.filter { $0.side == side && band($0.dist) == b }.flatMap { $0.items } }.filter { !$0.isEmpty }
            let from = groups.flatMap { $0 }.filter { $0.side == side && band($0.dist) == b }
            guard !pools.isEmpty, !from.isEmpty else { continue }
            for k in stride(from: pools.count - 1, to: 0, by: -1) { pools.swapAt(k, roll(k + 1)) }      // each side, each band: its own order of worlds
            let dists = from.map(\.dist).sorted(), dist = dists[dists.count / 2]
            let gap = (from.map(\.gap.lowerBound).min() ?? 1)...(from.map(\.gap.upperBound).max() ?? 8)
            let merged = Lane(dist, from.map(\.wobble).max() ?? 0, gap, side)
            let span = max(b == edges.count ? 640 : 470, Float(theme.haze.1) + 140), run = b == 0 ? 2 : 3
            var next = [Int](repeating: 0, count: pools.count), covered: Float = 0, round = 0, seen = Set<Int>()
            while (covered < span || seen.count < pools.count) && round < 400 {
                let k = round % pools.count; round += 1
                for _ in 0..<run where next[k] < pools[k].count { let it = pools[k][next[k]]; next[k] += 1; merged.items.append(it); covered += it.w + (gap.lowerBound + gap.upperBound) / 2; seen.insert(k) }
                if next.enumerated().allSatisfy({ $0.element >= pools[$0.offset].count }) { break }
            }
            for k in pools.indices where next[k] < pools[k].count { spare += pools[k][next[k]...] }
            lanes.append(merged)
        } }
        for it in spare { it.node.removeFromParentNode(); it.ad?.removeFromParentNode() }      // what was not wanted
    }
}

/// SceneKit makes the true mesh of a box, a tube, a ball - any of its own shapes - only on its drawing thread. Anywhere else, the main
/// thread or the threads cities are built on, it hands back a stand-in a metre across whatever the size asked for (found 2026-10-23:
/// merged from those, King Bruce's crown came out a metre wide). So a city built on another thread asks the drawing thread for them:
/// it hands them over at the start of each frame, a few milliseconds' worth at a time, while the builder waits.
enum TrueMesh {
    typealias Mesh = (sources: [SCNGeometrySource], elements: [SCNGeometryElement])
    private final class Ask {
        let shapes: [SCNGeometry]; var got: [ObjectIdentifier: Mesh] = [:], next = 0; let done = DispatchSemaphore(value: 0)
        init(_ s: [SCNGeometry]) { shapes = s }
    }
    private static let lock = NSLock()
    private static var asks: [Ask] = [], drawing: Thread?, servedAt: CFAbsoluteTime = 0
    private static let waitKey = "BR.trueMesh.wait", standInKey = "BR.trueMesh.standIns"
    /// On the drawing thread: a shape's true mesh. Read from a copy made here, since a shape whose mesh was once asked for on another
    /// thread keeps the stand-in it was handed there.
    private static func truly(_ g: SCNGeometry) -> Mesh { let c = (g.copy() as? SCNGeometry) ?? g; return (c.sources, c.elements) }
    /// Called by the renderer at the start of every frame, on its own thread.
    static func serve() {
        lock.lock(); drawing = Thread.current; servedAt = CFAbsoluteTimeGetCurrent(); let todo = asks; lock.unlock()
        let start = CFAbsoluteTimeGetCurrent()
        for a in todo {
            while a.next < a.shapes.count {
                let g = a.shapes[a.next]; a.got[ObjectIdentifier(g)] = truly(g); a.next += 1
                if CFAbsoluteTimeGetCurrent() - start > 0.003 { return }    // the rest next frame
            }
            lock.lock(); asks.removeAll { $0 === a }; lock.unlock(); a.done.signal()
        }
    }
    /// The true meshes of these shapes. Read straight off on the drawing thread; asked for from a thread that builds a city (`waiting`)
    /// while the drawing thread is at work; otherwise nil - at launch, before anything is drawn, or on the main thread, never kept waiting.
    static func of(_ shapes: [SCNGeometry]) -> [ObjectIdentifier: Mesh]? {
        if shapes.isEmpty { return [:] }
        lock.lock(); let here = Thread.current === drawing, live = CFAbsoluteTimeGetCurrent() - servedAt < 0.5; lock.unlock()
        if here { return shapes.reduce(into: [:]) { $0[ObjectIdentifier($1)] = truly($1) } }
        guard live, !Thread.isMainThread, Thread.current.threadDictionary[waitKey] != nil else { return nil }
        let a = Ask(shapes); lock.lock(); asks.append(a); lock.unlock()
        guard a.done.wait(timeout: .now() + 3) == .success else { lock.lock(); asks.removeAll { $0 === a }; lock.unlock()
            #if DEBUG
            NSLog("BR true meshes not handed over in time (%d of %d)", a.next, shapes.count)
            #endif
            return nil }
        return a.got
    }
    /// Runs `build` letting it wait for the drawing thread (only off the main thread and off the drawing thread itself), and counts
    /// how many things in it could not be merged for want of a true mesh.
    static func building<T>(wait: Bool = true, _ build: () -> T) -> (T, standIns: Int) {
        let t = Thread.current, mine = wait && !Thread.isMainThread && t !== { lock.lock(); defer { lock.unlock() }; return drawing }()
        if mine { t.threadDictionary[waitKey] = true }
        t.threadDictionary[standInKey] = 0
        let made = build()
        let n = t.threadDictionary[standInKey] as? Int ?? 0
        t.threadDictionary[waitKey] = nil; t.threadDictionary[standInKey] = nil
        return (made, n)
    }
    /// Its parts as one. Made at launch, before anything is drawn (King Bruce's crown, his chain, the sceptre, the unicorn's horn), it
    /// is handed back as it is and merged in its place once drawing has begun: its parts swapped for the one merged piece, so whatever
    /// holds it still holds it.
    static func merged(_ c: SCNNode) -> SCNNode {
        if World.noMerge { return c.flattenedSafely() }
        if let m = c.mergedOnCPU() { return m }
        let f = c.flattenedSafely(); if f === c { lock.lock(); later.append(c); lock.unlock() }
        return f
    }
    private static var later: [SCNNode] = []
    /// On the drawing thread, a frame at a time: one of those merged.
    static func mergeOneLater() {
        lock.lock(); let n = later.popLast(); lock.unlock()
        guard let n, let m = n.mergedOnCPU() else { return }
        n.childNodes.forEach { $0.removeFromParentNode() }; n.geometry = nil
        m.simdTransform = matrix_identity_float4x4; m.name = nil; m.castsShadow = n.castsShadow; n.addChildNode(m)
        #if DEBUG
        NSLog("BR merged later: %d draws", m.geometry?.elements.count ?? 0)
        #endif
    }
    static func noteStandIn() { let d = Thread.current.threadDictionary; if let n = d[standInKey] as? Int { d[standInKey] = n + 1 } }
}

extension SCNNode {
    /// Everything under this node as one geometry, put together here on the CPU (2026-10-22): each piece's triangles carried into this
    /// node's space, and every piece that shares a material drawn as one - a draw call for each material, not for each piece. SceneKit's
    /// own flattenedClone() handed back nothing at launch (every building of the first city came out empty) and could not be trusted
    /// from the threads cities are built on. The triangles and materials are the very same, so it looks just as it did. Nil (and the
    /// caller keeps the pieces as they are) for anything this does not know how to read: an animated or emitting piece, a strip, a skin.
    func mergedOnCPU() -> SCNNode? {
        struct Part { let mat: SCNMaterial; var idx: [UInt32] }
        var shapes: [SCNGeometry] = []                                      // SceneKit's own shapes, whose true meshes only its drawing thread has
        enumerateHierarchy { n, _ in if !n.isHidden, let g = n.geometry, type(of: g) != SCNGeometry.self { shapes.append(g) } }
        let truth = TrueMesh.of(shapes) ?? [:]
        var pos: [Float] = [], nor: [Float] = [], uv: [Float] = [], col: [Float] = [], anyColour = false
        var parts: [Part] = [], byMat: [ObjectIdentifier: Int] = [:], failed = false, pieces = 0
        func readVectors(_ s: SCNGeometrySource, _ comps: Int) -> [Float]? {
            guard s.usesFloatComponents, s.bytesPerComponent == 4 || s.bytesPerComponent == 8 else { return nil }
            let n = s.vectorCount, c = s.componentsPerVector, stride = s.dataStride, off = s.dataOffset
            var out = [Float](repeating: 0, count: n * comps)
            s.data.withUnsafeBytes { raw in
                for v in 0..<n { for k in 0..<min(c, comps) {
                    let at = off + v * stride + k * s.bytesPerComponent
                    guard at + s.bytesPerComponent <= raw.count else { continue }
                    out[v * comps + k] = s.bytesPerComponent == 4 ? raw.loadUnaligned(fromByteOffset: at, as: Float.self) : Float(raw.loadUnaligned(fromByteOffset: at, as: Double.self))
                } }
            }
            return out
        }
        // SceneKit makes the mesh of a box, a tube, a ball only once it is drawing; before that (at launch) it hands back a stand-in a
        // metre across, whatever the size asked for (2026-10-23: merged at launch, King Bruce's crown came out a metre wide). So only a
        // mesh as big as the thing itself is merged; anything else is left as it is.
        func real(_ p: [Float], _ g: SCNGeometry) -> Bool {
            guard p.count >= 3 else { return true }
            var lo = SIMD3<Float>(repeating: .infinity), hi = SIMD3<Float>(repeating: -.infinity)
            for v in stride(from: 0, to: p.count - 2, by: 3) { let q = SIMD3(p[v], p[v + 1], p[v + 2]); lo = simd_min(lo, q); hi = simd_max(hi, q) }
            let (bl, bh) = g.boundingBox, blo = SIMD3(Float(bl.x), Float(bl.y), Float(bl.z)), bhi = SIMD3(Float(bh.x), Float(bh.y), Float(bh.z))
            let size = bhi - blo, span = hi - lo, tol = simd_reduce_max(size) * 0.02 + 1e-4
            if simd_reduce_max(blo - lo) > tol || simd_reduce_max(hi - bhi) > tol { return false }      // never outside its bounds
            for k in 0..<3 where size[k] > 1e-3 && span[k] < size[k] * 0.6 { return false }      // nor much smaller (a six-sided tube is a little narrower one way than its round bounds)
            let unit = (0..<3).allSatisfy { span[$0] < 1e-4 || (abs(hi[$0] - 0.5) < 1e-3 && abs(lo[$0] + 0.5) < 1e-3) }
            return !(unit && simd_reduce_max(simd_abs(size - span)) > tol)                  // nor the stand-in itself: a unit shape, whatever was asked for
        }
        func transform(of n: SCNNode) -> simd_float4x4 {                    // this piece's place, in the merged node's space
            var m = matrix_identity_float4x4, k: SCNNode? = n
            while let c = k, c !== self { m = c.simdTransform * m; k = c.parent }
            return m
        }
        enumerateHierarchy { n, stop in
            if n.particleSystems?.isEmpty == false || n.light != nil || n.hasActions || n.skinner != nil || n.morpher != nil || n.constraints?.isEmpty == false { failed = true; stop.pointee = true; return }
            guard !n.isHidden, let g = n.geometry else { return }
            let mesh = truth[ObjectIdentifier(g)], sources = mesh?.sources ?? g.sources, elements = mesh?.elements ?? g.elements
            func source(_ s: SCNGeometrySource.Semantic) -> SCNGeometrySource? { sources.first { $0.semantic == s } }
            guard let vs = source(.vertex), let p = readVectors(vs, 3) else { failed = true; stop.pointee = true; return }
            guard real(p, g) else { TrueMesh.noteStandIn(); failed = true; stop.pointee = true; return }
            let count = vs.vectorCount, base = UInt32(pos.count / 3), m = transform(of: n)
            let nm = simd_transpose(simd_inverse(simd_float3x3(SIMD3(m.columns.0.x, m.columns.0.y, m.columns.0.z), SIMD3(m.columns.1.x, m.columns.1.y, m.columns.1.z), SIMD3(m.columns.2.x, m.columns.2.y, m.columns.2.z))))
            let normals = source(.normal).flatMap { readVectors($0, 3) }, coords = source(.texcoord).flatMap { readVectors($0, 2) }
            let colours = source(.color).flatMap { readVectors($0, 4) }
            if colours != nil && !anyColour { anyColour = true; col = [Float](repeating: 1, count: pos.count / 3 * 4) }      // (the pieces before had none: white)
            for v in 0..<count {
                let q = m * SIMD4(p[v * 3], p[v * 3 + 1], p[v * 3 + 2], 1); pos += [q.x, q.y, q.z]
                if let normals, normals.count >= (v + 1) * 3 { let w = simd_normalize(nm * SIMD3(normals[v * 3], normals[v * 3 + 1], normals[v * 3 + 2])); nor += [w.x, w.y, w.z] } else { nor += [0, 1, 0] }
                if let coords, coords.count >= (v + 1) * 2 { uv += [coords[v * 2], coords[v * 2 + 1]] } else { uv += [0, 0] }
                if anyColour { if let colours, colours.count >= (v + 1) * 4, source(.color)?.componentsPerVector == 4 { col += Array(colours[(v * 4)..<(v * 4 + 4)]) } else if let colours, let cs = source(.color), cs.componentsPerVector == 3 { col += [colours[v * 4], colours[v * 4 + 1], colours[v * 4 + 2], 1] } else { col += [1, 1, 1, 1] } }
            }
            let mats = g.materials.isEmpty ? [SCNMaterial()] : g.materials
            for (k, e) in elements.enumerated() where e.primitiveCount > 0 {      // (a rounded box comes with some of its faces empty)
                guard e.primitiveType == .triangles, [1, 2, 4].contains(e.bytesPerIndex) else { failed = true; stop.pointee = true; return }
                var idx = [UInt32](); idx.reserveCapacity(e.primitiveCount * 3)
                e.data.withUnsafeBytes { raw in
                    let n = min(e.primitiveCount * 3, raw.count / e.bytesPerIndex)
                    for i in 0..<n {
                        let v: UInt32 = e.bytesPerIndex == 1 ? UInt32(raw.load(fromByteOffset: i, as: UInt8.self)) : e.bytesPerIndex == 2 ? UInt32(raw.loadUnaligned(fromByteOffset: i * 2, as: UInt16.self)) : raw.loadUnaligned(fromByteOffset: i * 4, as: UInt32.self)
                        idx.append(base + v)
                    }
                }
                let mat = mats[k % mats.count], key = ObjectIdentifier(mat)
                let seeThrough = mat.transparency < 1 || mat.blendMode != .alpha || (mat.transparent.contents.map { !($0 is UIColor) } ?? false)      // (a colour there - white, by default - lets everything through: only a picture makes it see-through)
                if !seeThrough, let at = byMat[key] { parts[at].idx += idx } else { if !seeThrough { byMat[key] = parts.count }; parts.append(Part(mat: mat, idx: idx)) }
            }
            pieces += 1
        }
        guard !failed, pieces > 0, !parts.isEmpty else { return nil }
        let vertexCount = pos.count / 3
        func source(_ a: [Float], _ semantic: SCNGeometrySource.Semantic, _ comps: Int) -> SCNGeometrySource {
            SCNGeometrySource(data: a.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: semantic, vectorCount: vertexCount, usesFloatComponents: true, componentsPerVector: comps, bytesPerComponent: 4, dataOffset: 0, dataStride: comps * 4)
        }
        var sources = [source(pos, .vertex, 3), source(nor, .normal, 3), source(uv, .texcoord, 2)]
        if anyColour { sources.append(source(col, .color, 4)) }
        let elements = parts.map { p in vertexCount < 65_536 ? SCNGeometryElement(indices: p.idx.map { UInt16($0) }, primitiveType: .triangles) : SCNGeometryElement(indices: p.idx, primitiveType: .triangles) }
        let g = SCNGeometry(sources: sources, elements: elements); g.materials = parts.map(\.mat)
        let out = SCNNode(geometry: g); out.simdTransform = simdTransform; out.name = name; out.castsShadow = castsShadow
        return out
    }
    /// Flattened into one - or, when SceneKit hands back nothing (it cannot flatten until its renderer is running: at launch every
    /// flatten came out empty, found 2026-10-22), this node itself, unflattened, so that nothing goes missing.
    func flattenedSafely() -> SCNNode {
        let f = flattenedClone()
        if let g = f.geometry, !g.elements.isEmpty { return f }
        var any = false; enumerateHierarchy { k, stop in if k.geometry.map({ !$0.elements.isEmpty }) ?? false { any = true; stop.pointee = true } }
        return any ? self : f
    }
}
