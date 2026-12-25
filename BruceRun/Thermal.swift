// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Thermal City: the city at night, seen through a heat camera. The whole picture is turned from light into heat (Post.swift: black and
// indigo for the cold, through magenta, red, orange and yellow, to white for the hottest), so everything here is painted in heat rather
// than colour - a grey for how warm it is. The sky is the coldest thing there is. Walls are cool, the glass of the towers colder still
// (it mirrors the sky), the windows of heated rooms warm, and every floor shows as a warm line where its slab leaks heat through the
// wall; radiators glow through the walls under the windows. Air-conditioners, chimneys, transformers and the machines on the roofs
// burn; the streets far below are still warm from the day, the cars' engines hot. And he is the hottest thing in the city: white
// (Game.heatHeroShader). The pictures are here; the shapes are in Scenery (thermalWorld), World (its obstacles) and Game.

extension Art {
    /// How warm things are, as the grey they are painted in.
    enum TH {
        static let sky: CGFloat = 0.03, cold: CGFloat = 0.09, wall: CGFloat = 0.15, warm: CGFloat = 0.3, hot: CGFloat = 0.6, burning: CGFloat = 0.9
    }
    static func heat(_ h: CGFloat, _ a: CGFloat = 1) -> UIColor { UIColor(red: h, green: h, blue: h, alpha: a) }
    private static func thFill(_ g: CGContext, _ h: CGFloat, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(heat(h, a).cgColor); g.fill(r) }
    /// A soft spot of heat, fading out from its middle; `sx` stretches it sideways.
    private static func thGlow(_ g: CGContext, _ c: CGPoint, _ r: CGFloat, _ h: CGFloat, _ a: CGFloat = 1, sx: CGFloat = 1) {
        let cols = [heat(h, a).cgColor, heat(h, 0).cgColor] as CFArray
        guard let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 1]) else { return }
        g.saveGState(); g.translateBy(x: c.x, y: c.y); g.scaleBy(x: sx, y: 1)
        g.drawRadialGradient(gr, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: r, options: [])
        g.restoreGState()
    }
    private static func thStroke(_ g: CGContext, _ h: CGFloat, _ r: CGRect, _ lw: CGFloat) { g.setStrokeColor(heat(h).cgColor); g.setLineWidth(lw); g.stroke(r) }

    /// The night sky as heat: cold overhead, warming a little down to the haze of the city's heat at the horizon, clouds a shade warmer
    /// than the clear sky round them, an airliner going over - the two hot cores of its engines and its contrail still warm behind it.
    static func thermalSky() -> UIImage {
        once("thsky") { image(2048, 1024) { g, w, h in
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            g.saveGState(); g.clip(to: CGRect(x: 0, y: 0, width: w, height: h / 2))
            let cols = [heat(0.015), heat(0.03), heat(0.07), heat(0.16)].map { $0.cgColor } as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.5, 0.86, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h / 2), options: []) }
            g.restoreGState()
            thFill(g, 0.08, CGRect(x: 0, y: h / 2, width: w, height: h / 2))
            var d = PaintDice(71)
            for _ in 0..<46 { thGlow(g, at(d.r(0, 360), d.r(10, 48)), d.r(40, 120), d.r(0.05, 0.09), 0.7, sx: d.r(2, 4)) }      // clouds
            let p = at(204, 30)
            for k in 0..<90 { let u = CGFloat(k) / 90; thGlow(g, CGPoint(x: p.x - 12 - u * 520, y: p.y + u * 70), 5 + u * 10, 0.12, 0.5 * (1 - u)) }      // its contrail, two lines that spread and fade
            g.setFillColor(heat(0.14).cgColor); g.fillEllipse(in: CGRect(x: p.x - 18, y: p.y - 3, width: 36, height: 7))
            for dy in [-5, 5] as [CGFloat] { thGlow(g, CGPoint(x: p.x - 4, y: p.y + dy), 7, 0.95); thGlow(g, CGPoint(x: p.x - 4, y: p.y + dy), 3, 1) }
        } }
    }
    static func thermalLight() -> UIImage {
        once("thlight") { image(128, 64) { g, w, h in
            let cols = [heat(0.3).cgColor, heat(0.24).cgColor, heat(0.14).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.5, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h), options: []) }
        } }
    }

    /// A wall as heat. 0: an office block - dark glass in warm frames, each floor's slab a warm line, air-conditioners burning under
    /// some windows. 1: flats - small windows, the glow of a radiator through the wall under each, balconies. 2: a glass tower - the
    /// glass coldest of all (it mirrors the sky), its frame and spandrels warmer.
    static func thermalFacade(_ v: Int) -> UIImage {
        once("facade\(Place.thermal.rawValue).\(v)") { image(256, 256) { g, w, h in
            var d = PaintDice(UInt64(300 + v))
            switch v % 3 {
            case 0:
                thFill(g, 0.14, CGRect(x: 0, y: 0, width: w, height: h))
                for r in 0..<4 {
                    let y = CGFloat(r) * 64
                    thFill(g, 0.21, CGRect(x: 0, y: y + 56, width: w, height: 8)); thFill(g, 0.18, CGRect(x: 0, y: y + 53, width: w, height: 14), 0.5)
                    for c in 0..<4 {
                        let x = CGFloat(c) * 64, win = CGRect(x: x + 10, y: y + 8, width: 44, height: 40), lit = d.next() < 0.3
                        thFill(g, lit ? d.r(0.3, 0.42) : d.r(0.07, 0.12), win)
                        if lit { thGlow(g, CGPoint(x: win.midX, y: win.maxY - 6), 22, 0.45, 0.6, sx: 1.4) }
                        thStroke(g, 0.25, win.insetBy(dx: -1.5, dy: -1.5), 3)
                        if d.next() < 0.18 { let ac = CGRect(x: x + 22, y: y + 49, width: 20, height: 6); thGlow(g, CGPoint(x: ac.midX, y: ac.midY), 16, 0.5, 0.8); thFill(g, 0.72, ac) }
                    }
                }
            case 1:
                thFill(g, 0.16, CGRect(x: 0, y: 0, width: w, height: h))
                for _ in 0..<160 { thFill(g, d.r(0.14, 0.18), CGRect(x: d.r(0, w), y: d.r(0, h), width: d.r(6, 18), height: d.r(3, 6))) }      // brick by brick, no two quite the same
                for r in 0..<4 {
                    let y = CGFloat(r) * 64
                    for c in 0..<3 {
                        let x = CGFloat(c) * 85 + 20, win = CGRect(x: x + 8, y: y + 10, width: 30, height: 34)
                        thGlow(g, CGPoint(x: win.midX, y: win.maxY + 12), 20, 0.3, 0.9, sx: 1.6)      // the radiator under it, warm through the wall
                        thFill(g, d.next() < 0.35 ? d.r(0.28, 0.4) : d.r(0.08, 0.12), win); thStroke(g, 0.23, win, 2.5)
                    }
                    thFill(g, 0.24, CGRect(x: 0, y: y + 58, width: w, height: 6))      // the balconies' slabs
                }
            default:
                thFill(g, 0.065, CGRect(x: 0, y: 0, width: w, height: h))
                for k in 0...8 { thFill(g, 0.17, CGRect(x: CGFloat(k) * 32 - 1.5, y: 0, width: 3, height: h)) }
                for r in 0..<4 { let y = CGFloat(r) * 64; thFill(g, 0.2, CGRect(x: 0, y: y + 50, width: w, height: 14)); thFill(g, 0.24, CGRect(x: 0, y: y + 56, width: w, height: 3)) }
                for _ in 0..<5 { let c = CGPoint(x: d.r(0, w), y: d.r(0, h)); thGlow(g, c, 30, 0.14, 0.7) }      // rooms behind the glass, a little warm
            }
        } }
    }
    /// The course's own sides: concrete, a warm line at each floor, a pipe run up it burning.
    static func thermalSlab() -> UIImage {
        once("thslab") { image(256, 256) { g, w, h in
            thFill(g, 0.13, CGRect(x: 0, y: 0, width: w, height: h))
            for r in 0..<4 { thFill(g, 0.2, CGRect(x: 0, y: CGFloat(r) * 64 + 58, width: w, height: 6)) }
            thGlow(g, CGPoint(x: 200, y: h / 2), 18, 0.35, 0.8); thFill(g, 0.5, CGRect(x: 196, y: 0, width: 8, height: h))
            thFill(g, 0.22, CGRect(x: 0, y: 0, width: w, height: 5))
        } }
    }
    /// The last of the city at the horizon: blocks barely warmer than the sky, a few warm windows, the plumes of chimneys and the cooling
    /// towers of the power station, warm, going straight up in the still air.
    static func thermalHorizon(lit: Bool) -> UIImage {
        if lit { return clearPixel }
        return once("horizon\(Place.thermal.rawValue)") { image(2048, 256, opaque: false) { g, w, h in
            var d = PaintDice(52), x: CGFloat = 0
            while x < w {
                let bw = d.r(16, 50), bh = d.r(24, 140) * (0.6 + 0.4 * abs(sin(x / 260)))
                thFill(g, d.r(0.1, 0.13), CGRect(x: x, y: h - bh, width: bw, height: bh))
                for _ in 0..<Int(bw * bh / 500) where d.next() < 0.35 { thFill(g, d.r(0.22, 0.32), CGRect(x: x + d.r(2, bw - 4), y: h - bh + d.r(4, bh - 4), width: 2, height: 2)) }
                if d.next() < 0.12 { let cx = x + bw / 2; thFill(g, 0.18, CGRect(x: cx - 2, y: h - bh - 26, width: 4, height: 26)); for k in 0..<10 { thGlow(g, CGPoint(x: cx + CGFloat(k) * 1.5, y: h - bh - 30 - CGFloat(k) * 9), 6 + CGFloat(k) * 1.2, 0.26, 0.5 * (1 - CGFloat(k) / 10)) } }
                x += bw + d.r(0, 8)
            }
            for cx in [w * 0.31, w * 0.31 + 40] as [CGFloat] {                 // the power station's cooling towers, their plumes
                let path = UIBezierPath(); path.move(to: CGPoint(x: cx - 22, y: h)); path.addQuadCurve(to: CGPoint(x: cx - 13, y: h - 70), controlPoint: CGPoint(x: cx - 10, y: h - 40))
                path.addLine(to: CGPoint(x: cx + 13, y: h - 70)); path.addQuadCurve(to: CGPoint(x: cx + 22, y: h), controlPoint: CGPoint(x: cx + 10, y: h - 40)); path.close()
                g.setFillColor(heat(0.17).cgColor); g.addPath(path.cgPath); g.fillPath()
                for k in 0..<14 { thGlow(g, CGPoint(x: cx + CGFloat(k) * 2, y: h - 76 - CGFloat(k) * 10), 12 + CGFloat(k) * 1.6, 0.3, 0.55 * (1 - CGFloat(k) / 14)) }
            }
        } }
    }
    /// The roof he runs on: cool membrane in sheets, the lane lines a shade warmer (paint holds heat differently), and a hot pipe
    /// along each edge.
    static func thermalDeck() -> UIImage {
        once("deck\(Place.thermal.rawValue)") { image(512, 512) { g, w, h in
            thFill(g, 0.11, CGRect(x: 0, y: 0, width: w, height: h))
            var d = PaintDice(61)
            for _ in 0..<12 { thGlow(g, CGPoint(x: d.r(0, w), y: d.r(0, h)), d.r(30, 80), 0.14, 0.6) }      // where the day's warmth has stayed
            for k in 0..<4 { thFill(g, 0.13, CGRect(x: 0, y: CGFloat(k) * 128, width: w, height: 3)) }
            for u in [0.383, 0.617] as [CGFloat] { var y: CGFloat = 10; while y < h { thFill(g, 0.2, CGRect(x: u * w - 4, y: y, width: 8, height: 70)); y += 128 } }
            for u in [0.118, 0.882] as [CGFloat] { thGlow(g, CGPoint(x: u * w, y: h / 2), 24, 0.32, 0.8, sx: 1); thFill(g, 0.32, CGRect(x: u * w - 14, y: 0, width: 28, height: h), 0.5); thFill(g, 0.55, CGRect(x: u * w - 5, y: 0, width: 10, height: h)) }
        } }
    }
    /// The streets far below: the blocks cool, the roads still warm from the day, the hot engines of the cars in them.
    static let thermalGround: UIImage = image(256, 256) { g, w, h in
        thFill(g, 0.17, CGRect(x: 0, y: 0, width: w, height: h))
        var d = PaintDice(17)
        for (bx, by) in [(0, 0), (128, 0), (0, 128), (128, 128)] as [(CGFloat, CGFloat)] {
            thFill(g, 0.07, CGRect(x: bx + 14, y: by + 14, width: 100, height: 100))
            for _ in 0..<4 { thFill(g, d.r(0.08, 0.12), CGRect(x: bx + d.r(18, 80), y: by + d.r(18, 80), width: d.r(14, 30), height: d.r(14, 30))) }
        }
        for _ in 0..<10 { let c = d.next() < 0.5 ? CGPoint(x: d.r(0, w), y: CGFloat(Int(d.r(0, 2))) * 128 + 7) : CGPoint(x: CGFloat(Int(d.r(0, 2))) * 128 + 7, y: d.r(0, h)); thGlow(g, c, 5, 0.75) }
    }
    /// The box he hurdles: an equipment cabinet, its louvres warm and the motor inside it burning through.
    static func thermalCrate() -> UIImage {
        once("crate\(Place.thermal.rawValue)") { image(128, 128) { g, w, h in
            thFill(g, 0.13, CGRect(x: 0, y: 0, width: w, height: h))
            thGlow(g, CGPoint(x: w / 2, y: h * 0.55), 46, 0.55)
            for k in 0..<5 { thFill(g, 0.3, CGRect(x: 22, y: 18 + CGFloat(k) * 9, width: w - 44, height: 3)) }
            thStroke(g, 0.22, CGRect(x: 3, y: 3, width: w - 6, height: h - 6), 6)
        } }
    }
    /// The wall he goes round: a radiator as big as a door, its fins hot.
    static func thermalWall(lit: Bool) -> UIImage {
        if lit { return blank }
        return once("wall\(Place.thermal.rawValue)") { image(128, 256) { g, w, h in
            thFill(g, 0.12, CGRect(x: 0, y: 0, width: w, height: h))
            for k in 0..<9 { let x = 12 + CGFloat(k) * 12; thFill(g, k % 2 == 0 ? 0.5 : 0.38, CGRect(x: x, y: 30, width: 8, height: h - 50)) }
            thFill(g, 0.68, CGRect(x: 8, y: 18, width: w - 16, height: 12)); thGlow(g, CGPoint(x: w / 2, y: 24), 40, 0.4, 0.6, sx: 1.6)
            thStroke(g, 0.2, CGRect(x: 3, y: 3, width: w - 6, height: h - 6), 6)
        } }
    }
    /// A boiler drum's skin: hot all over, hotter round its bands, white-hot along its seams.
    static func thermalDrum() -> UIImage {
        once("thdrum") { image(256, 128) { g, w, h in
            thFill(g, 0.55, CGRect(x: 0, y: 0, width: w, height: h))
            for x in [0.1, 0.5, 0.9] as [CGFloat] { thFill(g, 0.8, CGRect(x: x * w - 8, y: 0, width: 16, height: h)); thFill(g, 1, CGRect(x: x * w - 2, y: 0, width: 4, height: h)) }
            var d = PaintDice(9); for _ in 0..<8 { thGlow(g, CGPoint(x: d.r(0, w), y: d.r(0, h)), d.r(10, 24), 0.75, 0.7) }
        } }
    }
    /// A hot-air balloon's envelope: the hot air rising inside it, so hottest at the crown and cooling down to the mouth.
    static func thermalBalloon() -> UIImage {
        once("thballoon") { image(64, 128) { g, w, h in
            let cols = [heat(0.82).cgColor, heat(0.5).cgColor, heat(0.3).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.5, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h), options: []) }
            for k in 0..<8 { thFill(g, 0.2, CGRect(x: CGFloat(k) * 8, y: 0, width: 1.5, height: h), 0.5) }
        } }
    }
    /// Something giving off heat of its own, unchanged by the light: `h` above 1 is white-hot and blooms.
    static func heatMat(_ h: CGFloat) -> SCNMaterial {
        let m = Art.material(heat(min(1, h)), lighting: .constant, emission: h > 1 ? heat(1) : nil, glow: max(0, h - 1) * 2)
        return m
    }
}
