// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

/// Real models instead of boxes and balls: photoscanned props and plants from Poly Haven (CC0) and the landmarks from Sketchfab
/// (CC-BY, credited in Settings), converted by Tools/models/convert into small scenes with their maps beside them.
/// A material's name says how to dress it: "<tag>|ds|mask|c=rrggbb|t=rrggbb|r=0.8|m=0"; its maps are <tag>_c, _n and _a (ao, roughness,
/// metalness in red, green and blue).
enum Models {
    private static var protos: [String: SCNNode] = [:]
    private static let lock = NSLock()

    /// A copy of a model (sharing geometry and materials with every other copy), centred and standing on y = 0. Nil if the app lacks it.
    static func node(_ name: String) -> SCNNode? {
        lock.lock(); defer { lock.unlock() }
        if let p = protos[name] { return p.clone() }
        guard let url = Bundle.main.url(forResource: name, withExtension: "scn"), let s = try? SCNScene(url: url, options: nil) else { return nil }
        let root = SCNNode(); root.name = name
        for c in s.rootNode.childNodes { root.addChildNode(c.clone()) }      // copies: moving them out, or dressing materials still in use there, would change the scene read from disk, which SceneKit forbids while it draws another scene (this can run on the drawing thread - a city remade after a run that went through doors)
        root.enumerateHierarchy { n, _ in                                   // ...with geometry and materials of their own (the vertex data is still shared)
            guard let g = n.geometry?.copy() as? SCNGeometry else { return }
            g.materials = g.materials.map { ($0.copy() as? SCNMaterial) ?? $0 }; n.geometry = g
        }
        dress(root)
        protos[name] = root
        return root.clone()
    }
    /// A copy scaled to a height (or to fit a box, stretching if `stretch`), turned to `yaw`.
    static func node(_ name: String, height: Float? = nil, fit box: V3? = nil, stretch: Bool = false, yaw: Float = 0) -> SCNNode? {
        guard let n = node(name) else { return nil }
        let (lo, hi) = n.boundingBox
        let size = V3(Float(hi.x - lo.x), Float(hi.y - lo.y), Float(hi.z - lo.z))
        if let box {
            let turned = abs(sin(yaw)) > 0.7 ? V3(size.z, size.y, size.x) : size
            var k = box / simd_max(turned, V3(repeating: 0.001))
            if !stretch { k = V3(repeating: k.min()) } else if abs(sin(yaw)) > 0.7 { k = V3(k.z, k.y, k.x) }
            n.simdScale = k
        } else if let height { n.simdScale = V3(repeating: height / max(size.y, 0.001)) }
        n.simdEulerAngles.y = yaw
        let holder = SCNNode(); holder.addChildNode(n); holder.name = name
        return holder
    }
    /// A place's props read from disk ahead of time, off the drawing thread (2026-10-23: the first crate, plant or air conditioner
    /// of a city was read and dressed in the middle of a frame - a fifth of a second when a run began).
    static func warm(_ p: Place) {
        let names = used(by: p).subtracting(landmarks(p))
        DispatchQueue.global(qos: .utility).async { for n in names.sorted() { _ = node(n) } }
    }
    static func has(_ name: String) -> Bool { Bundle.main.path(forResource: name, ofType: "scn") != nil }

    /// Lets go of every model not in `keep`, so a city's props leave memory with the city.
    static func forget(allBut keep: Set<String>) {
        lock.lock(); for k in protos.keys where !keep.contains(k) { protos[k] = nil }; lock.unlock()
    }

    private static func dress(_ root: SCNNode) {
        root.enumerateHierarchy { n, _ in
            guard let g = n.geometry else { return }
            for m in g.materials {
                let f = (m.name ?? "").split(separator: "|").map(String.init)
                guard let tag = f.first else { continue }
                func v(_ k: String) -> String? { f.first { $0.hasPrefix(k + "=") }.map { String($0.dropFirst(k.count + 1)) } }
                func color(_ s: String) -> UIColor { UIColor(hex: UInt32(s, radix: 16) ?? 0xffffff) }
                func image(_ suffix: String) -> UIImage? { Art.realImage(tag + suffix) }
                m.lightingModel = .physicallyBased
                if let c = Art.realFile(tag + "_c", "png").flatMap(UIImage.init(contentsOfFile:)) ?? image("_c") {
                    m.diffuse.contents = c
                    if let t = v("t") { m.multiply.contents = color(t) }
                } else { m.diffuse.contents = color(v("c") ?? "ffffff") }
                if let nm = image("_n") { m.normal.contents = nm }
                if let arm = image("_a") {
                    m.roughness.contents = arm; m.roughness.textureComponents = .green
                    m.metalness.contents = arm; m.metalness.textureComponents = .blue
                    m.ambientOcclusion.contents = arm; m.ambientOcclusion.textureComponents = .red
                } else {
                    m.roughness.contents = NSNumber(value: Double(v("r") ?? "0.8") ?? 0.8)
                    m.metalness.contents = NSNumber(value: Double(v("m") ?? "0") ?? 0)
                }
                if let e = v("e") { m.emission.contents = color(e) }
                for p in [m.diffuse, m.normal, m.roughness, m.metalness, m.ambientOcclusion] { p.wrapS = .repeat; p.wrapT = .repeat; p.mipFilter = .linear }
                m.isDoubleSided = f.contains("ds")
                if f.contains("mask") { m.shaderModifiers = [.surface: "if (_surface.diffuse.a < 0.5) { discard_fragment(); }"] }
                if f.contains("blend") { m.blendMode = .alpha; m.writesToDepthBuffer = false }
            }
        }
    }

    /// What clutters a roof in each city, besides the things only that city has.
    static func clutter(_ p: Place) -> [String] {
        switch p {
        case .newYork: return ["aircon", "aircon_rust", "bin", "ubox", "barrel"]
        case .tokyo: return ["aircon", "pcrate", "potted", "ubox"]
        case .desMoines: return ["barrel_wood", "crate_small", "bench", "propane"]
        case .beijing: return ["aircon_rust", "pcrate", "potted", "pachira_b", "propane"]
        case .paris: return ["potted", "pachira", "bench", "bin"]
        case .london: return ["bin", "ubox_wide", "potted", "bench"]
        case .cairo: return ["aircon_rust", "barrel_wood", "propane", "pcrate"]
        case .starryNight: return []                                        // everything there is painted
        case .codeCity: return []                                           // and everything here is code
        case .lineCity: return []                                           // and here, drawn
        case .ukiyoe, .moon, .inkWash, .glass, .upsideDown, .broken, .tube, .song, .timeTravel, .blueprint, .silhouette, .thermal, .comic: return []            // the worlds make their own
        case .lastRun: return ["aircon", "pcrate", "potted", "barrel_wood", "bench", "propane", "ubox"]      // a bit of every city's
        }
    }
    /// Every model a city might show, so the rest can be let go.
    static func used(by p: Place) -> Set<String> {
        var s = Set(clutter(p)).union(["crate", "lamp", "cafe", "quiver", "pachira", "pachira_b", "potted"])
        if p == .desMoines { s.formUnion(["shrub_a", "shrub_b", "shrub_c", "boulder"]) }
        s.formUnion(landmarks(p))
        return s
    }
    static func landmarks(_ p: Place) -> [String] {
        switch p {
        case .newYork: return ["lm_empire"]
        case .tokyo: return ["lm_fuji", "lm_tokyo"]
        case .desMoines: return []
        case .beijing: return ["lm_heaven"]
        case .paris: return ["lm_arc", "lm_eiffel"]
        case .london: return ["lm_eye", "lm_bigben"]
        case .cairo: return ["lm_pyramid", "lm_mosque", "lm_cairotw"]
        case .starryNight, .codeCity, .lineCity, .ukiyoe, .moon, .inkWash, .glass, .upsideDown, .broken, .tube, .song, .timeTravel, .blueprint, .silhouette, .thermal, .comic: return []
        case .lastRun: return LastRun.landmarks.map(\.name) + ["lm_pyramid"]      // every city's landmark at once
        }
    }

    /// Who made the models that ask to be credited (CC-BY), from credits.json, written by Tools/models/landmarks.sh from each model's license.
    struct Credit: Decodable { let title: String; let author: String; let license: String; let url: String; let changed: Bool }
    static let credits: [Credit] = {
        guard let u = Bundle.main.url(forResource: "credits", withExtension: "json"), let d = try? Data(contentsOf: u) else { return [] }
        return (try? JSONDecoder().decode([Credit].self, from: d)) ?? []
    }()
}
