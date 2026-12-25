// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit
import ImageIO

// Photographed surfaces and skies. The files in Real/ are CC0 (public domain) scans: materials from ambientCG - each a colour map,
// a normal map for relief, a roughness map, some with a metalness map or an emission map of lit windows - and sky panoramas from
// Poly Haven, each with a small HDR copy that lights the scene. Materials dressed here are lit physically, so stone, brick, glass and
// tile each answer the sun and the sky the way the real thing does.

extension Theme {
    /// The sky photographed for this city, the haze at its horizon, how high its sun stands (degrees) and how strongly it lights the scene.
    var sky: (file: String, haze: UInt32, sun: Float, light: CGFloat) {
        switch place {
        case .newYork: return ("sky_belfast_sunset", 0xb9aca1, 2, 1.5)
        case .tokyo: return ("sky_qwantani_dusk_2", 0xbea3aa, 11, 1.3)
        case .desMoines: return ("sky_kloofendal_48d_partly_cloudy", 0xa6b0c0, 48, 2.2)
        case .beijing: return ("sky_drackenstein_quarry", 0xc1b7a0, 6, 1.5)
        case .paris: return ("sky_rosendal_park_sunset", 0xd8cccf, 1, 1.5)
        case .london: return ("sky_kloofendal_overcast", 0x898e98, 23, 1.5)
        case .cairo: return ("sky_syferfontein_6d_clear", 0xd3ded0, 6, 2.2)
        case .starryNight: return ("painted:starry", 0x24387a, 20, 1.5)          // no photograph: the sky is painted (Art.starrySky)
        case .codeCity: return ("painted:code", 0x02140a, 30, 0.9)                // nor here: the sky is falling code (Art.codeSky)
        case .lineCity: return ("painted:line", 0xf6f4ee, 40, 1.0)                // the paper itself (Art.lineSky)
        case .ukiyoe: return ("painted:uki", 0xe6dcc4, 30, 1.2)                   // and the five worlds after it (Worlds.swift)
        case .moon: return ("painted:moon", 0x05060c, 34, 1.5)
        case .inkWash: return ("painted:ink", 0xece6da, 30, 1.0)
        case .glass: return ("painted:glass", 0xc2d7e8, 30, 1.0)      // haze the pale blue of the sky at the horizon, so far things fade into the sky
        case .upsideDown: return ("painted:ud", 0xe8a878, 8, 1.2)
        case .broken: return ("painted:broken", 0xb8c4d8, 40, 1.1)
        case .tube: return ("painted:tube", 0xcfdbe4, 40, 1.2)
        case .song: return ("painted:song", 0x1c0f3e, 30, 1.0)
        case .timeTravel: return ("painted:time", 0xd8d2c6, 30, 1.2)
        case .blueprint: return ("painted:blueprint", 0x143a80, 40, 1.0)
        case .silhouette: return ("painted:silhouette", 0xf6a070, 30, 1.0)
        case .thermal: return ("painted:thermal", 0x0a0a0a, 30, 1.0)
        case .comic: return ("painted:comic", 0xbfe4ff, 40, 1.2)
        case .lastRun: return ("painted:lastrun", 0x4a2470, 30, 1.3)      // the end of the world (LastWorld.swift)
        }
    }
}

extension Art {
    static func realFile(_ name: String, _ ext: String = "jpg") -> String? { Bundle.main.path(forResource: name, ofType: ext) }
    static func realImage(_ name: String) -> UIImage? { realFile(name).flatMap { UIImage(contentsOfFile: $0) } }

    /// Photographs a material is about to be switched to, decoded on a background thread while he runs up to a city door, so that
    /// stepping through decodes nothing. Handed over at the switch and then let go (the materials keep what they use).
    /// Each kept with the cities (by number) it was decoded for: a paired city keeps both halves' (Game.cityPair), so switching back
    /// and forth decodes nothing (2026-10-20: switching back to London decoded its sky again, 70 ms on the render thread).
    private static var ahead: [String: (img: UIImage, tags: Set<Int>)] = [:]
    private static let aheadLock = NSLock()
    /// Runs `work` with every photograph it asks for (through `pic`) decoded there and then, and kept for the switch to city `tag`.
    static func decodingAhead<R>(for tag: Int = -1, _ work: () -> R) -> R {
        Thread.current.threadDictionary["BRahead"] = tag; defer { Thread.current.threadDictionary["BRahead"] = nil }
        return work()
    }
    /// Lets go of the photographs decoded ahead, but those of the cities named.
    static func letGoAhead(keeping: Set<Int> = []) { aheadLock.lock(); ahead = ahead.filter { !$0.value.tags.isDisjoint(with: keeping) }; aheadLock.unlock() }
    /// The lighting a sky photograph gives (its .hdr), as one object per file: handed over again, SceneKit can keep what it worked out
    /// from it (a fresh path each time made it load and filter the whole file again, mid-run).
    private static var lights: [String: NSURL] = [:]
    static func light(_ name: String) -> NSURL? {
        guard let path = realFile(name, "hdr") else { return nil }
        aheadLock.lock(); defer { aheadLock.unlock() }
        if let have = lights[path] { return have }
        let u = NSURL(fileURLWithPath: path); lights[path] = u; return u
    }
    /// A photograph for a material: the decoded picture if it was made ready ahead, otherwise its file (loaded when first drawn).
    static func pic(_ name: String, _ ext: String = "jpg") -> Any? {
        guard let path = realFile(name, ext) else { return nil }
        let tag = Thread.current.threadDictionary["BRahead"] as? Int
        aheadLock.lock(); let have = ahead[path]; if let tag, have != nil { ahead[path]?.tags.insert(tag) }; aheadLock.unlock()
        if let have { return have.img }
        guard let tag, let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { return path }
        let img = UIImage(cgImage: cg)
        aheadLock.lock(); ahead[path] = (img, [tag]); aheadLock.unlock()
        return img
    }

    /// Which photographed material stands for each of the surfaces the cities ask for by name, how many metres one copy of it covers,
    /// and a colour to stain it (yellow glaze and grey clay are the same tiles, fired differently).
    static let realSkins: [String: (id: String, per: Float, tint: UInt32?)] = [
        "tar": ("Asphalt025C", 4, nil), "concrete": ("Concrete031", 5, nil), "brickNY": ("Bricks097", 2.2, nil), "brickLDN": ("Bricks059", 2.2, nil),
        "citywall": ("Bricks066", 3.2, 0xb4b6b8), "greybrick": ("Bricks066", 1.6, 0xa9abad), "tin": ("CorrugatedSteel005", 3, nil), "bin": ("CorrugatedSteel005", 3, nil),
        "barn": ("WoodSiding002", 3, 0xe07a66), "siding": ("WoodSiding009", 3, nil), "shingle": ("RoofingTiles015A", 2.4, nil), "slate": ("RoofingTiles003", 2.4, nil),
        "redtile": ("RoofingTiles012A", 2.4, nil), "zinc": ("RoofingTiles010", 3, 0xc6d2de), "giwa": ("RoofingTiles013A", 2.4, nil), "hutongroof": ("RoofingTiles014A", 2.4, 0x8f959c),
        "glazed": ("RoofingTiles014A", 2.4, 0xf2c21e), "stone": ("Travertine009", 3, nil), "marble": ("Marble012", 3, nil), "plaster": ("Plaster007", 3, 0xe6cfa4),
        "rock": ("Rock030", 9, nil), "bark": ("Bark012", 1.6, nil), "solar": ("SolarPanel001", 2, nil), "greenroof": ("Concrete031", 5, 0x62a884), "leaf": ("Moss001", 3.5, 0xb8d890),
        "pine": ("Moss001", 3.5, 0x6f9a6a), "sand": ("Ground054", 6, nil), "paving": ("PavingStones128", 3.2, nil), "grass": ("Grass004", 5, nil), "soil": ("Ground103", 5, nil), "gravel": ("Gravel032", 4, nil)]

    /// The photographed facades each city's modern buildings wear (nil: that one is painted, over a photographed wall), and what its glass towers wear.
    static func realFacade(_ p: Place, _ v: Int) -> (id: String, per: Float)? {
        let set: [(String, Float)?]
        switch p {
        case .newYork: set = [("Facade018", 11), nil, ("Facade013", 16)]
        case .tokyo: set = [("Facade019", 11), ("Facade006", 14), ("Facade020", 11)]
        case .london: set = [nil, nil, ("Facade018", 11)]
        default: set = [nil, nil, nil]
        }
        return set[v % 3].map { (id: $0.0, per: $0.1) }
    }
    /// The photographed wall that gives a painted facade its grain and its relief.
    static func wallUnder(_ p: Place) -> (id: String, reps: CGFloat) {
        switch p {
        case .paris: return ("Travertine009", 3); case .london, .desMoines: return ("Bricks059", 4); case .newYork: return ("Bricks097", 4)
        case .cairo: return ("PaintedPlaster010", 3); case .beijing: return ("Plaster007", 3); case .tokyo: return ("Concrete031", 2); case .starryNight: return ("Plaster007", 2); case .codeCity: return ("Concrete031", 2); case .lineCity: return ("Plaster007", 2)
        case .moon: return ("Concrete031", 2); default: return ("Plaster007", 2)      // the worlds
        }
    }

    /// A photograph stained a colour, made once.
    static func stained(_ id: String, _ tint: UInt32) -> UIImage? {
        guard let img = realImage(id + "_c") else { return nil }
        return once("stain.\(id).\(tint)") { image(Int(img.size.width), Int(img.size.height)) { g, w, h in
            let all = CGRect(x: 0, y: 0, width: w, height: h)                 // the stain's hue over the photograph's light and shade, then a little of its darkness
            img.draw(in: all); g.setFillColor(UIColor(hex: tint).cgColor); g.setBlendMode(.color); g.setAlpha(0.85); g.fill(all)
            g.setBlendMode(.multiply); g.setAlpha(0.45); g.fill(all)
        } }
    }

    private static func tile(_ p: SCNMaterialProperty, _ scale: Float) {
        p.wrapS = .repeat; p.wrapT = .repeat; p.mipFilter = .linear; p.maxAnisotropy = 8; p.contentsTransform = SCNMatrix4MakeScale(scale, scale, 1)
    }

    /// Dresses a material in a photographed surface. `unit`: how many metres one unit of the geometry's texture coordinates is.
    /// Returns false (and leaves the material alone) if the files are not there.
    @discardableResult static func real(_ m: SCNMaterial, _ id: String, per: Float, unit: Float = 8, tint: UInt32? = nil) -> Bool {
        guard let colour = pic(id + "_c") else { return false }
        m.lightingModel = .physicallyBased
        m.diffuse.contents = tint.flatMap { stained(id, $0) } ?? colour
        m.normal.contents = pic(id + "_n")
        if let r = pic(id + "_r") { m.roughness.contents = r } else { m.roughness.contents = 0.8 }
        if let metal = pic(id + "_m") { m.metalness.contents = metal } else { m.metalness.contents = 0.0 }
        if let glow = pic(id + "_e") { m.emission.contents = glow; m.emission.intensity = 0 } else { m.emission.contents = UIColor.black }
        for p in [m.diffuse, m.normal, m.roughness, m.metalness, m.emission] { tile(p, unit / per) }
        return true
    }
    /// The same for one of the surfaces the cities ask for by name.
    @discardableResult static func real(_ m: SCNMaterial, skin name: String, unit: Float = 8) -> Bool {
        guard let s = realSkins[name] else { return false }
        return real(m, s.id, per: s.per, unit: unit, tint: s.tint)
    }
    /// A facade: a photographed one where the city has one, otherwise the painted one laid over a photographed wall, whose relief it keeps.
    static func facade(_ m: SCNMaterial, _ p: Place, _ v: Int) {
        if p != .broken { unglitch(m) }                                     // a material that was Broken Game's goes back to being whole
        if p != .song { unsong(m) }
        if p != .blueprint { unprint(m) }
        if let f = realFacade(p, v), real(m, f.id, per: f.per) { return }
        if p == .lineCity {                                                 // drawn, and lit flat like a drawing
            m.lightingModel = .constant; m.diffuse.contents = lineFacade(v); m.emission.contents = nil; m.normal.contents = nil; tile(m.diffuse, 1); return
        }
        if p == .glass {                                                    // mirror glass: the painting is the tint of its panes
            m.diffuse.contents = glassFacade(v, lit: false); m.emission.contents = glassFacade(v, lit: true); m.emission.intensity = 0
            tile(m.diffuse, 1); tile(m.emission, 1); glassFinish(m); return
        }
        if p.world && p != .moon {                                          // printed, painted, pixelled or shelved: no stone under the paint
            m.lightingModel = .lambert; m.diffuse.contents = facade(p, v, lit: false); m.emission.contents = facade(p, v, lit: true); m.emission.intensity = 0; m.normal.contents = nil
            tile(m.diffuse, 1); tile(m.emission, 1); worldStyle(m, p)
            if p == .song { songify(m) } else { unsong(m) }                  // The Song Is the World: every tower an equaliser
            if p == .blueprint { blueprintify(m) }                           // Blueprint City: a drawing, until it is printed
            return
        }
        let under = wallUnder(p)
        m.lightingModel = .physicallyBased
        m.diffuse.contents = facade(p, v, lit: false); m.emission.contents = facade(p, v, lit: true); m.emission.intensity = 0
        m.normal.contents = pic(under.id + "_n"); m.normal.intensity = 0.7; m.metalness.contents = 0.0
        if let r = pic(under.id + "_r") { m.roughness.contents = r } else { m.roughness.contents = 0.8 }
        for q in [m.diffuse, m.emission] { tile(q, 1) }
        for q in [m.normal, m.roughness] { tile(q, Float(under.reps)) }
    }

    /// Lays a photographed wall over a painted facade, so that the paint has the grain of real stone, brick or plaster.
    static func grain(_ g: CGContext, _ w: CGFloat, _ h: CGFloat, _ p: Place) {
        let under = wallUnder(p)
        guard let img = realImage(under.id + "_c")?.cgImage else { return }
        g.saveGState(); g.setBlendMode(.softLight); g.setAlpha(0.9)
        let s = w / under.reps
        for i in 0..<Int(under.reps) { for j in 0..<Int(under.reps) { g.draw(img, in: CGRect(x: CGFloat(i) * s, y: CGFloat(j) * s, width: s, height: s)) } }
        g.restoreGState()
    }

    /// The surface he runs on: a photographed one (planks in Iowa, flagstones on the wall at Beijing, gravel on a London roof...) with the three lanes marked on it.
    static func deck(_ m: SCNMaterial, _ t: Theme) {
        if t.place == .lineCity {                                           // paper, the lanes ruled in ink, lit flat
            m.lightingModel = .constant; m.diffuse.contents = lineDeck(); m.emission.contents = nil; m.normal.contents = nil; tile(m.diffuse, 1); return
        }
        if t.place == .glass {                                              // slabs of glass, a little mirror, the lanes glowing in them
            let img = glassDeck(); m.diffuse.contents = img; m.emission.contents = img; m.emission.intensity = 0.06
            tile(m.diffuse, 1); tile(m.emission, 1); glassFinish(m, metal: 0.3, rough: 0.05); return
        }
        if t.place.world, let img = worldDeck(t.place) {                   // the five worlds: their own floors
            m.lightingModel = t.place == .moon ? .physicallyBased : .lambert; m.diffuse.contents = img; m.emission.contents = nil; m.normal.contents = nil
            if t.place == .moon { m.metalness.contents = 0.55; m.roughness.contents = 0.45; m.emission.contents = img; m.emission.intensity = 0.15 }
            tile(m.diffuse, 1); tile(m.emission, 1); worldStyle(m, t.place); unglitch(m); return      // the way he runs never breaks up: he has to see his lanes
        }
        if t.place == .codeCity {                                           // a black floor ruled in green, with the code faint in it
            m.lightingModel = .physicallyBased; m.diffuse.contents = codeDeck(); m.metalness.contents = 0.3; m.roughness.contents = 0.35
            m.normal.contents = nil; m.emission.contents = codeDeck(); m.emission.intensity = 0.55
            tile(m.diffuse, 1); tile(m.emission, 1); return
        }
        if t.place == .starryNight {                                        // painted cobbles, standing up in ridges of paint
            m.lightingModel = .physicallyBased; m.diffuse.contents = starryDeck(t); m.metalness.contents = 0.0; m.roughness.contents = 0.85
            m.normal.contents = relief("deck-starry", starryDeck(t), depth: 2.2); m.normal.intensity = 1
            tile(m.diffuse, 1); tile(m.normal, 1); return
        }
        let pick: (id: String, per: Float, own: Bool)
        switch t.place {
        case .newYork: pick = ("Asphalt031", 3, false); case .tokyo: pick = ("Asphalt025C", 3, false); case .desMoines: pick = ("Planks012", 2.35, true)
        case .beijing: pick = ("PavingStones128", 3.13, true); case .london: pick = ("Gravel040", 2.35, false)
        default: pick = ("Concrete031", 4.7, false)
        }
        let reps = CGFloat((World.width / pick.per).rounded())
        guard let photo = realImage(pick.id + "_c")?.cgImage else { m.diffuse.contents = deck(t); return }
        let img = once("realdeck\(t.place.rawValue)") { image(2048, 2048) { g, w, h in
            let s = w / reps
            for i in 0..<Int(reps) { for j in 0..<Int(reps) { g.draw(photo, in: CGRect(x: CGFloat(i) * s, y: CGFloat(j) * s, width: s, height: s)) } }
            if !pick.own {                                                  // the city's own colour over the photograph's light and shade
                g.setBlendMode(.color); g.setAlpha(0.85); g.setFillColor(UIColor(hex: t.roof).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                g.setBlendMode(.softLight); g.setAlpha(0.5); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            }
            g.setBlendMode(.normal); g.setAlpha(1)
            if t.place == .paris { for i in 0..<8 { let x = CGFloat(i) * w / 8; g.setFillColor(UIColor(white: 1, alpha: 0.22).cgColor); g.fill(CGRect(x: x, y: 0, width: 6, height: h)); g.setFillColor(UIColor(white: 0, alpha: 0.25).cgColor); g.fill(CGRect(x: x + 6, y: 0, width: 6, height: h)) } }      // the seams of the zinc
            g.setStrokeColor(UIColor(hex: t.line, alpha: 0.72).cgColor); g.setLineWidth(18); g.setLineDash(phase: 0, lengths: [280, 232])
            for u in [0.383, 0.617] as [CGFloat] { g.move(to: CGPoint(x: u * w, y: 0)); g.addLine(to: CGPoint(x: u * w, y: h)) }     // between the three lanes
            g.strokePath()
            g.setLineDash(phase: 0, lengths: []); g.setStrokeColor(UIColor(hex: 0xff8a2a, alpha: 0.85).cgColor); g.setLineWidth(26)
            for u in [0.118, 0.882] as [CGFloat] { g.move(to: CGPoint(x: u * w, y: 0)); g.addLine(to: CGPoint(x: u * w, y: h)) }
            g.strokePath()
        } }
        m.lightingModel = .physicallyBased
        m.diffuse.contents = img; m.normal.contents = pic(pick.id + "_n"); m.metalness.contents = 0.0
        if let r = pic(pick.id + "_r") { m.roughness.contents = r } else { m.roughness.contents = 0.8 }
        tile(m.diffuse, 1); tile(m.normal, Float(reps)); tile(m.roughness, Float(reps))
    }

    /// A plain-coloured part, lit physically like everything round it. Its colour is flat, but it takes its grain and the way light
    /// lies on it from photographed plaster; `metal` makes it bare metal - gold leaf, steel, a brass rail - that mirrors the sky.
    static func solid(_ m: SCNMaterial, _ hex: UInt32, metal: Bool = false, rough: Double = 0.8) {
        m.lightingModel = .physicallyBased; m.diffuse.contents = UIColor(hex: hex)
        if metal { m.metalness.contents = 0.92; m.roughness.contents = 0.32; return }
        m.metalness.contents = 0.0
        if let r = realFile("Plaster007_r"), rough >= 0.8 { m.roughness.contents = r; tile(m.roughness, 2) } else { m.roughness.contents = rough }
        if let n = realFile("Plaster007_n") { m.normal.contents = n; m.normal.intensity = 0.5; tile(m.normal, 2) }
    }
    /// Which of the plain colours the cities use are gold: domes, finials, the trim of a palace.
    static func isGold(_ hex: UInt32) -> Bool { [0xe0b040, 0xffd23f, 0xd8a83a, 0xc8a83a, 0xe8b830, 0xffc61a, 0xd9a02a, 0xf2c21e, 0xe8c040, 0xd8b030].contains(hex) }

    /// Gives a painted surface (a crate, a wall across the lanes) the relief and sheen of a photographed one, and lights it physically.
    static func grained(_ m: SCNMaterial, like id: String, reps: Float, rough: Double = 0.8) {
        m.lightingModel = .physicallyBased; m.metalness.contents = 0.0
        if let r = realFile(id + "_r") { m.roughness.contents = r; tile(m.roughness, reps) } else { m.roughness.contents = rough }
        if let n = realFile(id + "_n") { m.normal.contents = n; m.normal.intensity = 0.8; tile(m.normal, reps) }
    }

    /// A spray of leaves on a flat card: photographed foliage cut to the ragged shape of a bough, to be stood in dozens through a tree's crown.
    /// 0: a broad-leaved bough, 1: a pine bough, 2: a palm frond, 3: the tall close foliage of a poplar or cypress.
    static func leafCard(_ kind: Int) -> UIImage {
        once("leafcard\(kind)") {
            let n = 256, stain: UInt32 = [0x8fb65c, 0x466f48, 0x86a84a, 0x5f8f4c][kind % 4]
            let mask = image(n, n, opaque: false) { g, w, h in
                g.setFillColor(UIColor.white.cgColor)
                func leaf(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ l: CGFloat, _ t: CGFloat) { g.saveGState(); g.translateBy(x: x, y: y); g.rotate(by: a); g.fillEllipse(in: CGRect(x: -l / 2, y: -t / 2, width: l, height: t)); g.restoreGState() }
                switch kind % 4 {
                case 1:                                                     // needles standing off a bough that droops to either side
                    for i in 0..<420 { let u = CGFloat.random(in: -1...1), x = w / 2 + u * w * 0.46, y = h * 0.34 + abs(u) * h * 0.3 + .random(in: -8...8); leaf(x, y + .random(in: 0...h * 0.2) * (1 - abs(u)), .random(in: 1.0...2.1), .random(in: 14...30), 2.6) }
                case 2:                                                     // leaflets either side of a frond's rib
                    for i in 0..<70 { let u = CGFloat(i) / 69, x = 10 + u * (w - 20), l = 26 + 50 * sin(u * .pi); for s in [-1, 1] as [CGFloat] { leaf(x + 8, h / 2 + s * l * 0.42, s * 1.15, l, 5) } }
                    g.fill(CGRect(x: 6, y: h / 2 - 2.5, width: w - 12, height: 5))
                case 3:                                                     // a tall flame of small leaves
                    for _ in 0..<520 { let v = CGFloat.random(in: 0...1), half = w * 0.2 * sin(pow(v, 0.7) * .pi) + 6; leaf(w / 2 + .random(in: -half...half), 8 + v * (h - 16), .random(in: 0...3.1), .random(in: 10...17), .random(in: 6...10)) }
                default:                                                    // a rounded bough, thick in the middle and ragged at the edge
                    for _ in 0..<330 { let r = w * 0.46 * pow(CGFloat.random(in: 0...1), 0.62), a = CGFloat.random(in: 0...6.283); leaf(w / 2 + cos(a) * r, h / 2 + sin(a) * r * 0.86, .random(in: 0...3.1), .random(in: 16...28), .random(in: 9...15)) }
                }
            }
            return image(n, n, opaque: false) { g, w, h in
                let all = CGRect(x: 0, y: 0, width: w, height: h)
                if let photo = stained("Moss001", stain) { photo.draw(in: all) } else { g.setFillColor(UIColor(hex: stain).cgColor); g.fill(all) }
                for _ in 0..<90 {                                           // light catching some sprays, others in the shade of the ones above
                    g.setFillColor((Bool.random() ? UIColor(hex: 0xd8e86a, alpha: .random(in: 0.04...0.14)) : UIColor(white: 0, alpha: .random(in: 0.08...0.3))).cgColor); let d = CGFloat.random(in: 18...54)
                    g.fillEllipse(in: CGRect(x: .random(in: 0..<w), y: .random(in: 0..<h), width: d, height: d * 0.7))
                }
                mask.draw(in: all, blendMode: .destinationIn, alpha: 1)      // keep the picture only where the bough is (UIImage.draw ignores the context's own blend mode, so it is given here)
            }
        }
    }
}

