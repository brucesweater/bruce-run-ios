// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Surfaces for the cities' own buildings and ground: barn boards, city-wall brick, glazed tiles, zinc, slate, crops, sand, water and
// the rest. Each is painted once (on a background queue if a door is in sight, see Art.warm) and kept while its city is in use.

extension Art {
    /// The surfaces each city needs besides its facades, so that they can be painted before he arrives.
    static func skinNames(_ p: Place) -> [String] {
        let shared = ["leaf", "bark", "glassA", "concrete"]
        switch p {
        case .newYork: return shared + ["asphalt", "tar", "brickNY", "tank"]
        case .tokyo: return shared + ["asphalt", "tar", "vsign0", "vsign1", "vsign2", "vsign3"]
        case .desMoines: return shared + ["field", "barn", "tin", "bin", "siding", "shingle", "pine"]
        case .beijing: return shared + ["paving", "citywall", "redwall", "glazed", "hutongroof", "greybrick", "pine", "marble"]
        case .paris: return shared + ["asphalt", "zinc", "water", "stone"]
        case .london: return shared + ["asphalt", "slate", "water", "stone", "brickLDN"]
        case .cairo: return shared + ["sand", "plaster", "palm"]
        case .starryNight: return ["vgfield", "vgroof", "vgcypress", "vghill", "vgolive", "vgstone", "vgbark", "vgwheat", "vgcanvas", "vgcanvaslit"]
        case .codeCity: return []                                           // all of it is drawn in CodeCity.swift
        case .lineCity, .ukiyoe, .moon, .inkWash, .glass, .upsideDown, .broken, .tube, .song, .timeTravel, .blueprint, .silhouette, .thermal, .comic: return []
        case .lastRun:                                                      // every city's own surfaces: its streets are built by all of them (Scenery.lastWorld)
            var all: [String] = []
            for c in [Place.newYork, .tokyo, .desMoines, .beijing, .paris, .london, .cairo, .starryNight] { for k in skinNames(c) where !all.contains(k) { all.append(k) } }
            return all
        }
    }

    private static func speckle(_ g: CGContext, _ w: CGFloat, _ h: CGFloat, _ n: Int, _ a: CGFloat, _ size: ClosedRange<CGFloat> = 1...4) {
        for _ in 0..<n {
            let v = CGFloat.random(in: -a...a)
            g.setFillColor(UIColor(white: v > 0 ? 1 : 0, alpha: abs(v)).cgColor)
            g.fill(CGRect(x: .random(in: 0..<w), y: .random(in: 0..<h), width: .random(in: size), height: .random(in: size)))
        }
    }
    /// Rain streaks and grime running down a wall.
    private static func streaks(_ g: CGContext, _ w: CGFloat, _ h: CGFloat, _ n: Int, _ a: CGFloat) {
        for _ in 0..<n {
            g.setFillColor(UIColor(white: 0, alpha: .random(in: 0...a)).cgColor)
            g.fill(CGRect(x: .random(in: 0..<w), y: .random(in: 0..<h * 0.6), width: .random(in: 2...9), height: .random(in: h * 0.1...h * 0.5)))
        }
    }
    private static func bricks(_ g: CGContext, _ w: CGFloat, _ h: CGFloat, base: UInt32, mortar: UInt32, bw: CGFloat, bh: CGFloat, vary: CGFloat) {
        g.setFillColor(UIColor(hex: mortar).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        var row = 0, y: CGFloat = 0
        while y < h {
            var x: CGFloat = row % 2 == 0 ? 0 : -bw / 2
            while x < w {
                g.setFillColor(UIColor(hex: base).mixed(Bool.random() ? .black : .white, .random(in: 0...vary)).cgColor)
                g.fill(CGRect(x: x + 1, y: y + 1, width: bw - 2, height: bh - 2)); x += bw
            }
            y += bh; row += 1
        }
    }

    static func skin(_ k: String) -> UIImage {
        once("skin." + k) {
            if k.hasPrefix("vg") { return vgSkin(k) }                       // the Starry Night's painted surfaces
            switch k {
            case "barn":                                                    // red boards, white trim, a hay door
                return image(512, 512) { g, w, h in
                    g.setFillColor(UIColor(hex: 0x8e2a22).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    for i in 0..<32 { let x = CGFloat(i) * 16; g.setFillColor(UIColor(hex: 0x8e2a22).mixed(i % 3 == 0 ? .black : .white, .random(in: 0.02...0.14)).cgColor); g.fill(CGRect(x: x + 1, y: 0, width: 14, height: h)) }
                    streaks(g, w, h, 40, 0.14); speckle(g, w, h, 1500, 0.06)
                    g.setFillColor(UIColor(hex: 0xf1ece0).cgColor)
                    for r in [CGRect(x: 0, y: 0, width: w, height: 14), CGRect(x: 0, y: h - 12, width: w, height: 12)] { g.fill(r) }
                    for x in [96, 352] as [CGFloat] {                       // a white-framed door with a cross-brace, and a small window
                        g.setStrokeColor(UIColor(hex: 0xf1ece0).cgColor); g.setLineWidth(9)
                        let d = CGRect(x: x, y: h * 0.42, width: 96, height: h * 0.58 - 12); g.stroke(d)
                        g.move(to: CGPoint(x: d.minX, y: d.minY)); g.addLine(to: CGPoint(x: d.maxX, y: d.maxY)); g.move(to: CGPoint(x: d.maxX, y: d.minY)); g.addLine(to: CGPoint(x: d.minX, y: d.maxY)); g.strokePath()
                        g.setFillColor(UIColor(hex: 0x1c2230).cgColor); g.fill(CGRect(x: x + 20, y: h * 0.14, width: 56, height: 62)); g.stroke(CGRect(x: x + 20, y: h * 0.14, width: 56, height: 62))
                    }
                }
            case "tin", "bin":                                              // corrugated sheet: ribs (down a roof, or round a grain bin), a few rusty sheets
                let round = k == "bin"
                return image(512, 512) { g, w, h in
                    g.setFillColor(UIColor(hex: round ? 0xc4c9cc : 0xb4b9bd).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    for i in 0..<64 {
                        let t = CGFloat(i) * 8
                        g.setFillColor(UIColor(white: 1, alpha: 0.22).cgColor); g.fill(round ? CGRect(x: 0, y: t, width: w, height: 3) : CGRect(x: t, y: 0, width: 3, height: h))
                        g.setFillColor(UIColor(white: 0, alpha: 0.2).cgColor); g.fill(round ? CGRect(x: 0, y: t + 4, width: w, height: 3) : CGRect(x: t + 4, y: 0, width: 3, height: h))
                    }
                    for i in 0..<4 { g.setFillColor(UIColor(white: 0, alpha: 0.18).cgColor); g.fill(round ? CGRect(x: CGFloat(i) * 128, y: 0, width: 2, height: h) : CGRect(x: 0, y: CGFloat(i) * 128, width: w, height: 2)) }
                    for _ in 0..<(round ? 3 : 9) { g.setFillColor(UIColor(hex: 0x8a4a22, alpha: .random(in: 0.08...0.3)).cgColor); g.fill(CGRect(x: .random(in: 0..<w), y: .random(in: 0..<h), width: .random(in: 20...110), height: .random(in: 30...160))) }
                    speckle(g, w, h, 900, 0.05)
                }
            case "siding":                                                  // a white farmhouse: clapboards and green-shuttered windows
                return image(512, 512) { g, w, h in
                    g.setFillColor(UIColor(hex: 0xf2efe6).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    for i in 0..<32 { g.setFillColor(UIColor(white: 0, alpha: 0.1).cgColor); g.fill(CGRect(x: 0, y: CGFloat(i) * 16 + 13, width: w, height: 3)) }
                    for r in 0..<2 { for c in 0..<3 {
                        let x = 50 + CGFloat(c) * 170, y = 56 + CGFloat(r) * 250
                        g.setFillColor(UIColor(hex: 0x2f5a3c).cgColor); g.fill(CGRect(x: x - 22, y: y, width: 20, height: 120)); g.fill(CGRect(x: x + 72, y: y, width: 20, height: 120))
                        g.setFillColor(UIColor(hex: 0x27313f).cgColor); g.fill(CGRect(x: x, y: y, width: 70, height: 120))
                        g.setStrokeColor(UIColor.white.cgColor); g.setLineWidth(5); g.stroke(CGRect(x: x, y: y, width: 70, height: 120)); g.move(to: CGPoint(x: x, y: y + 60)); g.addLine(to: CGPoint(x: x + 70, y: y + 60)); g.strokePath()
                    } }
                    streaks(g, w, h, 14, 0.06)
                }
            case "shingle", "slate", "redtile":                             // small overlapping tiles
                let base: UInt32 = k == "shingle" ? 0x4a4744 : k == "slate" ? 0x3d4450 : 0xa8452e
                return image(512, 512) { g, w, h in
                    g.setFillColor(UIColor(hex: base).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    for r in 0..<32 { for c in 0..<17 {
                        let x = CGFloat(c) * 32 - (r % 2 == 0 ? 0 : 16), y = CGFloat(r) * 16
                        g.setFillColor(UIColor(hex: base).mixed(Bool.random() ? .black : .white, .random(in: 0...0.2)).cgColor); g.fill(CGRect(x: x + 1, y: y, width: 30, height: 15))
                        g.setFillColor(UIColor(white: 0, alpha: 0.3).cgColor); g.fill(CGRect(x: x, y: y + 13, width: 32, height: 3))
                    } }
                }
            case "citywall", "greybrick", "brickNY", "brickLDN":
                let (base, mortar, bw, bh): (UInt32, UInt32, CGFloat, CGFloat) = k == "citywall" ? (0x7d8086, 0x5c5e62, 64, 26) : k == "greybrick" ? (0x74777d, 0x9a9c9f, 32, 13) : k == "brickNY" ? (0x8d4a3a, 0x5a3a32, 32, 12) : (0x9a6a4c, 0x6a5a4c, 32, 12)
                return image(512, 512) { g, w, h in
                    bricks(g, w, h, base: base, mortar: mortar, bw: bw, bh: bh, vary: 0.22)
                    streaks(g, w, h, k == "citywall" ? 46 : 22, 0.18); speckle(g, w, h, 2200, 0.07)
                    if k == "citywall" { let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 0, alpha: 0).cgColor, UIColor(hex: 0x2a3028, alpha: 0.45).cgColor] as CFArray, locations: [0.55, 1])!
                        g.drawLinearGradient(fade, start: .zero, end: CGPoint(x: 0, y: h), options: []) }      // damp and moss towards the foot of the wall
                }
            case "redwall":                                                 // palace wall: vermilion plaster on a pale stone base, a painted beam under the eaves
                return image(512, 512) { g, w, h in
                    g.setFillColor(UIColor(hex: 0xa5301f).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    speckle(g, w, h, 2600, 0.06, 2...9); streaks(g, w, h, 26, 0.12)
                    g.setFillColor(UIColor(hex: 0x1f5f6a).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: 46))
                    for i in 0..<16 { g.setFillColor(UIColor(hex: i % 2 == 0 ? 0xe0b040 : 0x2a8a5a).cgColor); g.fill(CGRect(x: CGFloat(i) * 32 + 6, y: 10, width: 20, height: 26)) }
                    g.setFillColor(UIColor(hex: 0xe0b040).cgColor); g.fill(CGRect(x: 0, y: 44, width: w, height: 5))
                    for c in 0..<4 {                                        // red pillars and gold lattice doors
                        let x = CGFloat(c) * 128
                        g.setFillColor(UIColor(hex: 0x7a1f14).cgColor); g.fill(CGRect(x: x, y: 49, width: 14, height: h - 49 - 70))
                        g.setFillColor(UIColor(hex: 0x5a1a12).cgColor); g.fill(CGRect(x: x + 30, y: 130, width: 82, height: h - 130 - 70))
                        g.setStrokeColor(UIColor(hex: 0xd8a83a).cgColor); g.setLineWidth(2)
                        for i in 0..<5 { for j in 0..<9 { g.stroke(CGRect(x: x + 34 + CGFloat(i) * 15, y: 136 + CGFloat(j) * 20, width: 13, height: 18)) } }
                    }
                    g.setFillColor(UIColor(hex: 0xd9d4c6).cgColor); g.fill(CGRect(x: 0, y: h - 70, width: w, height: 70))
                    g.setFillColor(UIColor(white: 0, alpha: 0.14).cgColor); for i in 0..<9 { g.fill(CGRect(x: CGFloat(i) * 64, y: h - 70, width: 2, height: 70)) }; g.fill(CGRect(x: 0, y: h - 70, width: w, height: 4))
                }
            case "glazed", "hutongroof", "giwa":                            // Chinese / Korean roof tiles: rounded ridges running down the slope
                let base: UInt32 = k == "glazed" ? 0xd9a02a : k == "giwa" ? 0x2f3338 : 0x5d6066
                return image(512, 512) { g, w, h in
                    g.setFillColor(UIColor(hex: base).mixed(.black, 0.35).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    for i in 0..<16 {
                        let x = CGFloat(i) * 32
                        let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: base).mixed(.black, 0.3).cgColor, UIColor(hex: base).mixed(.white, k == "glazed" ? 0.35 : 0.18).cgColor, UIColor(hex: base).mixed(.black, 0.3).cgColor] as CFArray, locations: [0, 0.45, 1])!
                        g.saveGState(); g.clip(to: CGRect(x: x + 3, y: 0, width: 20, height: h)); g.drawLinearGradient(grad, start: CGPoint(x: x + 3, y: 0), end: CGPoint(x: x + 23, y: 0), options: []); g.restoreGState()
                    }
                    for r in 0..<16 { g.setFillColor(UIColor(white: 0, alpha: 0.22).cgColor); g.fill(CGRect(x: 0, y: CGFloat(r) * 32 + 28, width: w, height: 4)) }
                    speckle(g, w, h, 700, 0.06)
                }
            case "hanok":                                                   // white plaster between dark timbers, paper-screen windows, a stone footing
                return image(512, 512) { g, w, h in
                    g.setFillColor(UIColor(hex: 0xece6d8).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)); speckle(g, w, h, 900, 0.04)
                    g.setFillColor(UIColor(hex: 0x4a3526).cgColor)
                    g.fill(CGRect(x: 0, y: 0, width: w, height: 30)); g.fill(CGRect(x: 0, y: h * 0.56, width: w, height: 14))
                    for c in 0..<5 { g.fill(CGRect(x: CGFloat(c) * 128 - 9, y: 0, width: 18, height: h)) }
                    for c in 0..<4 {
                        let r = CGRect(x: CGFloat(c) * 128 + 26, y: 70, width: 76, height: 190)
                        g.setFillColor(UIColor(hex: 0xf6ecd0).cgColor); g.fill(r); g.setStrokeColor(UIColor(hex: 0x5a4030).cgColor); g.setLineWidth(3)
                        for i in 0...4 { g.move(to: CGPoint(x: r.minX + CGFloat(i) * 19, y: r.minY)); g.addLine(to: CGPoint(x: r.minX + CGFloat(i) * 19, y: r.maxY)) }
                        for j in 0...6 { g.move(to: CGPoint(x: r.minX, y: r.minY + CGFloat(j) * 31.6)); g.addLine(to: CGPoint(x: r.maxX, y: r.minY + CGFloat(j) * 31.6)) }
                        g.strokePath()
                    }
                    g.setFillColor(UIColor(hex: 0x8a8880).cgColor); g.fill(CGRect(x: 0, y: h - 90, width: w, height: 90))
                    for _ in 0..<70 { g.setFillColor(UIColor(white: .random(in: 0.35...0.7), alpha: 1).cgColor); g.fillEllipse(in: CGRect(x: .random(in: -10..<w), y: h - 88 + .random(in: 0...70), width: .random(in: 22...46), height: .random(in: 14...24))) }
                }
            case "zinc":                                                    // Paris: blue-grey zinc sheet with standing seams
                return image(512, 512) { g, w, h in
                    g.setFillColor(UIColor(hex: 0x7f8c98).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    for i in 0..<8 { g.setFillColor(UIColor(hex: 0x7f8c98).mixed(i % 2 == 0 ? .white : .black, .random(in: 0.02...0.1)).cgColor); g.fill(CGRect(x: CGFloat(i) * 64, y: 0, width: 64, height: h)) }
                    for i in 0..<8 { let x = CGFloat(i) * 64; g.setFillColor(UIColor(white: 1, alpha: 0.35).cgColor); g.fill(CGRect(x: x, y: 0, width: 3, height: h)); g.setFillColor(UIColor(white: 0, alpha: 0.3).cgColor); g.fill(CGRect(x: x + 3, y: 0, width: 3, height: h)) }
                    for j in 0..<3 { g.setFillColor(UIColor(white: 0, alpha: 0.16).cgColor); g.fill(CGRect(x: 0, y: CGFloat(j) * 170 + 80, width: w, height: 2)) }
                    streaks(g, w, h, 18, 0.1); speckle(g, w, h, 900, 0.05)
                }
            case "stone", "marble", "plaster", "concrete", "tar", "tank", "rock", "greenroof":
                let (base, grit, cracks): (UInt32, CGFloat, Int) = k == "stone" ? (0xd8cdb4, 0.06, 10) : k == "marble" ? (0xe9e6de, 0.04, 6) : k == "plaster" ? (0xd9c39a, 0.07, 14) : k == "concrete" ? (0x9a9a96, 0.07, 8)
                    : k == "tar" ? (0x3a3d44, 0.08, 4) : k == "tank" ? (0x6a4a32, 0.06, 0) : k == "rock" ? (0x6d7468, 0.12, 30) : (0x3f7a5a, 0.07, 6)
                return image(512, 512) { g, w, h in
                    g.setFillColor(UIColor(hex: base).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    speckle(g, w, h, 3200, grit, 2...14)
                    if k == "stone" || k == "marble" { g.setFillColor(UIColor(white: 0, alpha: 0.13).cgColor); for j in 0..<8 { g.fill(CGRect(x: 0, y: CGFloat(j) * 64, width: w, height: 2)); for i in 0..<5 { g.fill(CGRect(x: CGFloat(i) * 128 + (j % 2 == 0 ? 0 : 64), y: CGFloat(j) * 64, width: 2, height: 64)) } } }
                    if k == "tank" { for i in 0..<32 { g.setFillColor(UIColor(white: 0, alpha: 0.22).cgColor); g.fill(CGRect(x: CGFloat(i) * 16, y: 0, width: 2, height: h)) }; for j in 0..<3 { g.setFillColor(UIColor(hex: 0x2a2a2e).cgColor); g.fill(CGRect(x: 0, y: CGFloat(j) * 180 + 60, width: w, height: 9)) } }
                    g.setStrokeColor(UIColor(white: 0, alpha: 0.2).cgColor); g.setLineWidth(1.5)
                    for _ in 0..<cracks { var p = CGPoint(x: .random(in: 0..<w), y: .random(in: 0..<h)); g.move(to: p); for _ in 0..<6 { p.x += .random(in: -30...30); p.y += .random(in: 8...40); g.addLine(to: p) } }
                    g.strokePath(); streaks(g, w, h, k == "tar" || k == "rock" ? 0 : 16, 0.1)
                }
            case "glassA":                                                  // curtain wall: mullions over glass that takes the colour of the sky
                return image(512, 512) { g, w, h in
                    let sky = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0x9fc4dc).cgColor, UIColor(hex: 0x3f6a8c).cgColor, UIColor(hex: 0x2a4a66).cgColor] as CFArray, locations: [0, 0.6, 1])!
                    g.drawLinearGradient(sky, start: .zero, end: CGPoint(x: w * 0.3, y: h), options: [])
                    for r in 0..<8 { for c in 0..<8 { g.setFillColor(UIColor(white: Bool.random() ? 1 : 0, alpha: .random(in: 0...0.16)).cgColor); g.fill(CGRect(x: CGFloat(c) * 64, y: CGFloat(r) * 64, width: 64, height: 64)) } }
                    g.setFillColor(UIColor(hex: 0x1e2a36).cgColor)
                    for i in 0..<8 { g.fill(CGRect(x: CGFloat(i) * 64, y: 0, width: 4, height: h)); g.fill(CGRect(x: 0, y: CGFloat(i) * 64, width: w, height: 7)) }
                }
            case "solar":                                                   // a rooftop solar water heater seen from above: dark tubes on a frame
                return image(256, 256) { g, w, h in
                    g.setFillColor(UIColor(hex: 0x1a2440).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    for i in 0..<16 { g.setFillColor(UIColor(hex: 0x3a5a9a).cgColor); g.fill(CGRect(x: CGFloat(i) * 16 + 3, y: 6, width: 9, height: h - 12)); g.setFillColor(UIColor(white: 1, alpha: 0.35).cgColor); g.fill(CGRect(x: CGFloat(i) * 16 + 5, y: 6, width: 2, height: h - 12)) }
                    g.setStrokeColor(UIColor(hex: 0xc8ccd2).cgColor); g.setLineWidth(8); g.stroke(CGRect(x: 0, y: 0, width: w, height: h))
                }
            case "leaf", "pine", "palm":                                    // a mass of foliage: clumps of lighter and darker green
                let base: UInt32 = k == "leaf" ? 0x4f7f3a : k == "pine" ? 0x2f5a3a : 0x5a8a3a
                return image(256, 256) { g, w, h in
                    g.setFillColor(UIColor(hex: base).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    for _ in 0..<900 { g.setFillColor(UIColor(hex: base).mixed(Int.random(in: 0..<20) < 11 ? .black : UIColor(hex: 0xd8e86a), .random(in: 0.05...0.45)).cgColor)
                        let s = CGFloat.random(in: 5...20); g.fillEllipse(in: CGRect(x: .random(in: -10..<w), y: .random(in: -10..<h), width: s, height: s * .random(in: 0.5...1.2))) }
                }
            case "bark":
                return image(128, 128) { g, w, h in
                    g.setFillColor(UIColor(hex: 0x5a4636).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    for _ in 0..<70 { g.setFillColor(UIColor(white: Bool.random() ? 0 : 1, alpha: .random(in: 0.05...0.25)).cgColor); g.fill(CGRect(x: .random(in: 0..<w), y: .random(in: 0..<h), width: .random(in: 2...5), height: .random(in: 14...50))) }
                }
            case "field":                                                   // Iowa from the air: corn, soybeans, stubble and pasture in square fields, gravel roads between
                return image(1024, 1024) { g, w, h in
                    let crops: [(UInt32, UInt32, CGFloat)] = [(0x4f7a2a, 0x2f5a1f, 10), (0x7a9a3a, 0x5f8030, 7), (0xc9a94e, 0xa98a3a, 12), (0x5f8a44, 0x4f7a3a, 40)]
                    for q in 0..<4 {
                        let r = CGRect(x: CGFloat(q % 2) * 512, y: CGFloat(q / 2) * 512, width: 512, height: 512), c = crops[q]
                        g.setFillColor(UIColor(hex: c.0).cgColor); g.fill(r)
                        g.setFillColor(UIColor(hex: c.1).cgColor)
                        var t: CGFloat = 0
                        while t < 512 { if q % 2 == 0 { g.fill(CGRect(x: r.minX + t, y: r.minY, width: c.2 * 0.45, height: 512)) } else { g.fill(CGRect(x: r.minX, y: r.minY + t, width: 512, height: c.2 * 0.45)) }; t += c.2 }
                        g.saveGState(); g.clip(to: r)
                        for _ in 0..<26 { g.setFillColor(UIColor(white: Bool.random() ? 0 : 1, alpha: .random(in: 0.03...0.1)).cgColor); let s = CGFloat.random(in: 40...170); g.fillEllipse(in: CGRect(x: r.minX + .random(in: -40...512), y: r.minY + .random(in: -40...512), width: s, height: s * 0.7)) }
                        g.restoreGState()
                    }
                    g.setFillColor(UIColor(hex: 0xc9bfa6).cgColor)                 // gravel roads on the section lines, with a grass verge
                    for r in [CGRect(x: 0, y: 500, width: w, height: 24), CGRect(x: 500, y: 0, width: 24, height: h)] { g.setFillColor(UIColor(hex: 0x6f9a4a).cgColor); g.fill(r.insetBy(dx: r.width > 100 ? 0 : -8, dy: r.height > 100 ? 0 : -8)); g.setFillColor(UIColor(hex: 0xc9bfa6).cgColor); g.fill(r) }
                    speckle(g, w, h, 5000, 0.05, 2...6)
                }
            case "sand":                                                    // desert floor: wind ripples and the odd track
                return image(1024, 1024) { g, w, h in
                    g.setFillColor(UIColor(hex: 0xd9bb86).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    for i in 0..<90 { g.setStrokeColor(UIColor(hex: i % 2 == 0 ? 0xb8975f : 0xf0d8a8, alpha: 0.35).cgColor); g.setLineWidth(.random(in: 2...6))
                        let y = CGFloat(i) * 11.4; g.move(to: CGPoint(x: 0, y: y)); g.addCurve(to: CGPoint(x: w, y: y), control1: CGPoint(x: w * 0.3, y: y + .random(in: -26...26)), control2: CGPoint(x: w * 0.7, y: y + .random(in: -26...26))); g.strokePath() }
                    g.setFillColor(UIColor(hex: 0xa89068, alpha: 0.5).cgColor); g.fill(CGRect(x: 470, y: 0, width: 84, height: h)); g.fill(CGRect(x: 0, y: 470, width: w, height: 84))      // packed-earth streets
                    speckle(g, w, h, 6000, 0.05, 2...5)
                }
            case "paving":                                                  // grey flagstones, a lane of them worn pale
                return image(1024, 1024) { g, w, h in
                    bricks(g, w, h, base: 0x8a8c8e, mortar: 0x5f6164, bw: 64, bh: 40, vary: 0.16)
                    g.setFillColor(UIColor(white: 1, alpha: 0.1).cgColor); g.fill(CGRect(x: 440, y: 0, width: 144, height: h)); g.fill(CGRect(x: 0, y: 440, width: w, height: 144))
                    speckle(g, w, h, 5000, 0.06, 2...8)
                }
            case "asphalt":                                                 // a city block from above: avenues, lane lines, crossings, pavements, parked cars
                return image(1024, 1024) { g, w, h in
                    g.setFillColor(UIColor(hex: 0x54575c).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))                              // paving of the block itself
                    speckle(g, w, h, 4000, 0.05, 3...12)
                    for vertical in [true, false] {
                        let road = vertical ? CGRect(x: 432, y: 0, width: 160, height: h) : CGRect(x: 0, y: 432, width: w, height: 160)
                        g.setFillColor(UIColor(hex: 0x8a8d90).cgColor); g.fill(road.insetBy(dx: vertical ? -22 : 0, dy: vertical ? 0 : -22))           // pavement
                        g.setFillColor(UIColor(hex: 0x2c2e33).cgColor); g.fill(road)
                    }
                    g.setFillColor(UIColor(hex: 0xe8e4d6).cgColor)
                    for i in 0..<16 where !(6...9).contains(i) { g.fill(CGRect(x: 509, y: CGFloat(i) * 64 + 12, width: 6, height: 36)); g.fill(CGRect(x: CGFloat(i) * 64 + 12, y: 509, width: 36, height: 6)) }
                    for i in 0..<9 { let t = 438 + CGFloat(i) * 17; for r in [CGRect(x: t, y: 400, width: 9, height: 26), CGRect(x: t, y: 598, width: 9, height: 26), CGRect(x: 400, y: t, width: 26, height: 9), CGRect(x: 598, y: t, width: 26, height: 9)] { g.fill(r) } }
                    let paint: [UInt32] = [0xc23a2a, 0xe8e8e8, 0x2a4a8a, 0x1a1a1e, 0xd8b030, 0x8a8f96]
                    for i in 0..<22 where !(8...12).contains(i) { g.setFillColor(UIColor(hex: paint[Int.random(in: 0..<paint.count)]).cgColor)
                        if Bool.random() { g.fill(CGRect(x: i % 2 == 0 ? 438 : 566, y: CGFloat(i) * 46 + 6, width: 20, height: 36)) } else { g.fill(CGRect(x: CGFloat(i) * 46 + 6, y: i % 2 == 0 ? 438 : 566, width: 36, height: 20)) } }
                }
            case "water":                                                   // open water: deep green-blue broken by lighter ripples
                return image(512, 512) { g, w, h in
                    g.setFillColor(UIColor(hex: 0x2f5560).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    for _ in 0..<520 { g.setFillColor(UIColor(hex: Bool.random() ? 0x9fc8d0 : 0x16303a, alpha: .random(in: 0.06...0.3)).cgColor)
                        g.fillEllipse(in: CGRect(x: .random(in: -30..<w), y: .random(in: 0..<h), width: .random(in: 16...70), height: .random(in: 2...6))) }
                }
            default:
                if k.hasPrefix("vsign") || k.hasPrefix("hksign") {          // a neon sign hung down a building: one character under another
                    let n = Int(String(k.last!)) ?? 0, hk = k.hasPrefix("hk")
                    let words = hk ? ["茶餐廳", "大押", "酒家", "麻雀"] : ["カラオケ", "ラーメン", "居酒屋", "ホテル"], hues: [UInt32] = [0xff3a5a, 0x4ad8ff, 0xffd23f, 0x6aff8a]
                    let chars = Array(words[n % 4])
                    return image(128, 128 * chars.count) { g, w, h in
                        g.setFillColor(UIColor(hex: 0x0e0f1a).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                        g.setStrokeColor(UIColor(hex: hues[(n + 1) % 4]).cgColor); g.setLineWidth(7); g.stroke(CGRect(x: 5, y: 5, width: w - 10, height: h - 10))
                        let p = NSMutableParagraphStyle(); p.alignment = .center
                        for (i, c) in chars.enumerated() { (String(c) as NSString).draw(in: CGRect(x: 0, y: CGFloat(i) * 128 + 12, width: w, height: 110), withAttributes: [.font: UIFont.systemFont(ofSize: 88, weight: .black), .foregroundColor: UIColor(hex: hues[n % 4]), .paragraphStyle: p]) }
                    }
                }
                return image(8, 8) { g, w, h in g.setFillColor(UIColor.magenta.cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) }      // a name that is not known: loud, so it is noticed
            }
        }
    }

    /// The surface he runs on, different in every city: tar, planks, flagstones, zinc... with the three lanes marked on it.
    static func deck(_ t: Theme) -> UIImage {
        if t.place == .starryNight { return starryDeck(t) }                 // the same cache key: the painted cobbles must be the only picture under it
        if t.place == .codeCity { return codeDeck() }
        if t.place == .lineCity { return lineDeck() }
        if let d = worldDeck(t.place) { return d }
        return once("deck\(t.place.rawValue)") { image(1024, 1024) { g, w, h in
            g.setFillColor(UIColor(hex: t.roof).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            switch t.place {
            case .desMoines:                                                // barn-roof boards laid across
                for j in 0..<16 { g.setFillColor(UIColor(hex: t.roof).mixed(j % 2 == 0 ? .black : .white, .random(in: 0.04...0.14)).cgColor); g.fill(CGRect(x: 0, y: CGFloat(j) * 64 + 2, width: w, height: 60))
                    for _ in 0..<5 { g.setFillColor(UIColor(white: 0, alpha: 0.5).cgColor); g.fillEllipse(in: CGRect(x: .random(in: 0..<w), y: CGFloat(j) * 64 + .random(in: 10...50), width: 5, height: 5)) } }
            case .beijing:                                                  // the walk along the top of the city wall: big grey bricks
                bricks(g, w, h, base: t.roof, mortar: 0x4f4f54, bw: 128, bh: 64, vary: 0.14)
            case .paris:                                                    // zinc sheet, seams running along
                for i in 0..<8 { let x = CGFloat(i) * 128; g.setFillColor(UIColor(white: 1, alpha: 0.2).cgColor); g.fill(CGRect(x: x, y: 0, width: 4, height: h)); g.setFillColor(UIColor(white: 0, alpha: 0.2).cgColor); g.fill(CGRect(x: x + 4, y: 0, width: 4, height: h)) }
            case .cairo:                                           // square concrete tiles
                g.setFillColor(UIColor(white: 0, alpha: 0.16).cgColor); for i in 0..<8 { g.fill(CGRect(x: CGFloat(i) * 128, y: 0, width: 3, height: h)); g.fill(CGRect(x: 0, y: CGFloat(i) * 128, width: w, height: 3)) }
            default: break                                                  // tar, felt or painted concrete: just the grit below
            }
            speckle(g, w, h, 7000, 0.07, 2...9)
            g.setStrokeColor(UIColor(white: 0, alpha: 0.2).cgColor); g.setLineWidth(1.5)
            for _ in 0..<7 { var p = CGPoint(x: .random(in: 0..<w), y: .random(in: 0..<h)); g.move(to: p); for _ in 0..<7 { p.x += .random(in: -40...40); p.y += .random(in: -40...40); g.addLine(to: p) } }
            g.strokePath()
            g.setStrokeColor(UIColor(hex: t.line, alpha: 0.6).cgColor); g.setLineWidth(10); g.setLineDash(phase: 0, lengths: [140, 116])
            for u in [0.383, 0.617] as [CGFloat] { g.move(to: CGPoint(x: u * w, y: 0)); g.addLine(to: CGPoint(x: u * w, y: h)) }     // between the three lanes
            g.strokePath()
            g.setLineDash(phase: 0, lengths: []); g.setStrokeColor(UIColor(hex: 0xff8a2a, alpha: 0.8).cgColor); g.setLineWidth(14)
            for u in [0.118, 0.882] as [CGFloat] { g.move(to: CGPoint(x: u * w, y: 0)); g.addLine(to: CGPoint(x: u * w, y: h)) }
            g.strokePath()
        } }
    }

    /// A normal map made from a picture's light and shade, so that bricks, boards and tiles catch the sun like relief instead of lying flat.
    static func relief(_ key: String, _ img: UIImage, depth: Float = 2) -> UIImage {
        once("relief." + key) {
            guard let cg = img.cgImage else { return img }
            let w = min(512, cg.width), h = min(512, cg.height)
            var grey = [UInt8](repeating: 0, count: w * h)
            guard let ctx = CGContext(data: &grey, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return img }
            ctx.interpolationQuality = .medium; ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            var out = [UInt8](repeating: 255, count: w * h * 4)
            for y in 0..<h { for x in 0..<w {
                let l = Float(grey[y * w + (x + w - 1) % w]), r = Float(grey[y * w + (x + 1) % w]), u = Float(grey[((y + h - 1) % h) * w + x]), d = Float(grey[((y + 1) % h) * w + x])
                var nx = (l - r) / 255 * depth, ny = (d - u) / 255 * depth; let k = 1 / (nx * nx + ny * ny + 1).squareRoot(); nx *= k; ny *= k
                let i = (y * w + x) * 4; out[i] = UInt8((nx * 0.5 + 0.5) * 255); out[i + 1] = UInt8((ny * 0.5 + 0.5) * 255); out[i + 2] = UInt8((k * 0.5 + 0.5) * 255)
            } }
            guard let made = CGContext(data: &out, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage() else { return img }
            return UIImage(cgImage: made)
        }
    }
}
