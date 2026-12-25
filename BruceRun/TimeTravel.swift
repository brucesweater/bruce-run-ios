// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Through Time: every 120 metres, centuries go by. The road runs on through the ages and the city beside it changes with them - the
// huts and standing stones of the Stone Age, the marble temples of the ancient world, castles and timbered houses, brick mills and
// smoking chimneys, the towers of today, the white towers of the future, and then ruins, vines over everything - and round again.
// Each thing beside the course carries all seven of its ages and shows the one for where it stands (Scenery.timeWorld, put); the haze
// changes colour with the age and the year comes up as he passes into it (Game.timeLife). The course itself is a road of time: a
// ruler down both edges, and the rock it is cut through laid down in layers. The pictures are here.

enum Era: Int, CaseIterable {
    case stone, ancient, medieval, steam, today, future, ruins
    static let length: Float = 300                                          // metres of road to each age (it was 120: the ages went by too fast)
    static func at(_ z: Float) -> Era { Era(rawValue: ((Int(floor(z / length)) % 7) + 7) % 7)! }
    /// Through Time is London's other half (Theme.pairs): London is the present, and the ages are its own past and future.
    var title: String { ["10,000 BC · STONE AGE", "AD 50 · ROMAN LONDINIUM", "1200 · MEDIEVAL LONDON", "1850 · VICTORIAN LONDON", "2026 · LONDON TODAY", "2300 · FUTURE LONDON", "3000 · RUINS OF LONDON"][rawValue] }
    /// The haze of the age: dust, bright marble air, cool northern grey, smoke, clear blue, violet, and green over everything.
    var fog: UInt32 { [0xd8c8a8, 0xe4dfd2, 0xc6ccd2, 0xb6a68e, 0xc8d4e0, 0xcab8e8, 0xbccbae][rawValue] }
}

extension Art {
    private static func ttFill(_ g: CGContext, _ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }

    /// The sky: morning to evening at once, a great clock dial drawn faintly across it, the sun on one side and the moon on the other.
    static func timeSky() -> UIImage {
        once("timesky") { image(2048, 1024) { g, w, h in
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            let up = [UIColor(hex: 0x4a6ea8).cgColor, UIColor(hex: 0x8ab0d0).cgColor, UIColor(hex: 0xf0d8b8).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: up, locations: [0, 0.7, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h / 2), options: []) }
            ttFill(g, 0xb8a888, CGRect(x: 0, y: h / 2, width: w, height: h / 2))
            let c = at(180, 32), R: CGFloat = 230                                   // the dial, straight ahead
            g.setStrokeColor(UIColor(white: 1, alpha: 0.22).cgColor); g.setLineWidth(6); g.strokeEllipse(in: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2))
            g.setLineWidth(2); g.strokeEllipse(in: CGRect(x: c.x - R + 26, y: c.y - R + 26, width: (R - 26) * 2, height: (R - 26) * 2))
            let numerals = ["XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI"], ps = NSMutableParagraphStyle(); ps.alignment = .center
            for (k, n) in numerals.enumerated() {
                let a = CGFloat(k) / 12 * 2 * .pi - .pi / 2, p = CGPoint(x: c.x + cos(a) * (R - 52), y: c.y + sin(a) * (R - 52))
                skyWrite(g, CGRect(x: p.x - 40, y: p.y - 18, width: 80, height: 36)) { (n as NSString).draw(in: CGRect(x: p.x - 40, y: p.y - 18, width: 80, height: 36), withAttributes: [.font: UIFont(name: "Georgia-Bold", size: 30) ?? UIFont.boldSystemFont(ofSize: 30), .foregroundColor: UIColor(white: 1, alpha: 0.3), .paragraphStyle: ps]) }
            }
            g.setStrokeColor(UIColor(white: 1, alpha: 0.3).cgColor); g.setLineWidth(8); g.setLineCap(.round)
            g.move(to: c); g.addLine(to: CGPoint(x: c.x + 120, y: c.y - 60)); g.move(to: c); g.addLine(to: CGPoint(x: c.x - 30, y: c.y - 170)); g.strokePath()
            let sun = at(120, 22), moon = at(240, 40)
            for (p, r, hex) in [(sun, 30.0, 0xfff2d0), (moon, 20.0, 0xf2f4ff)] as [(CGPoint, CGFloat, UInt32)] {
                let cols = [UIColor(hex: hex, alpha: 0.6).cgColor, UIColor(hex: hex, alpha: 0).cgColor] as CFArray
                if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 1]) { g.drawRadialGradient(gr, startCenter: p, startRadius: 0, endCenter: p, endRadius: r * 4, options: []) }
                g.setFillColor(UIColor(hex: hex).cgColor); g.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            }
            var d = PaintDice(12)
            for _ in 0..<20 { let p = at(d.r(0, 360), d.r(4, 18)), s = d.r(0.6, 1.4); for k in 0..<5 { let r = d.r(14, 24) * s; g.setFillColor(UIColor(white: 1, alpha: 0.7).cgColor); g.fillEllipse(in: CGRect(x: p.x + CGFloat(k - 2) * 18 * s - r, y: p.y - r * 0.6, width: r * 2, height: r * 1.2)) } }
        } }
    }
    static func timeLight() -> UIImage {
        once("timelight") { image(256, 128) { g, w, h in
            let cols = [UIColor(hex: 0x6a8ab8).cgColor, UIColor(hex: 0xf0dcc0).cgColor, UIColor(hex: 0x8a7a60).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.5, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h), options: []) }
        } }
    }
    /// The far edge of the world: all of history along the horizon - pyramids, a castle, mill chimneys, towers, the spires of the future.
    static func timeHorizon(lit: Bool) -> UIImage {
        once("horizon\(Place.timeTravel.rawValue).\(lit)") { image(2048, 256, opaque: false) { g, w, h in
            var d = PaintDice(77), x: CGFloat = 0, k = 0
            let ink = UIColor(hex: 0x9a9888)
            while x < w {
                let kind = k % 6, s = d.r(0.7, 1.2)
                if lit { if kind >= 3 { for _ in 0..<6 { ttFill(g, 0xffe0a8, CGRect(x: x + d.r(4, 40), y: h - d.r(20, 120) * s, width: 3, height: 3)) } }; x += 70 * s + d.r(10, 40); k += 1; continue }
                g.setFillColor(ink.cgColor)
                switch kind {
                case 0: g.move(to: CGPoint(x: x, y: h)); g.addLine(to: CGPoint(x: x + 40 * s, y: h - 50 * s)); g.addLine(to: CGPoint(x: x + 80 * s, y: h)); g.fillPath()      // a pyramid
                case 1: ttFill(g, 0x9a9888, CGRect(x: x, y: h - 40 * s, width: 70 * s, height: 40 * s)); for t in 0..<3 { ttFill(g, 0x9a9888, CGRect(x: x + CGFloat(t) * 28 * s, y: h - 70 * s, width: 14 * s, height: 30 * s)); g.move(to: CGPoint(x: x + CGFloat(t) * 28 * s - 3, y: h - 70 * s)); g.addLine(to: CGPoint(x: x + CGFloat(t) * 28 * s + 7 * s, y: h - 92 * s)); g.addLine(to: CGPoint(x: x + CGFloat(t) * 28 * s + 17 * s, y: h - 70 * s)); g.fillPath() }      // a castle
                case 2: ttFill(g, 0x9a9888, CGRect(x: x, y: h - 30 * s, width: 80 * s, height: 30 * s)); for t in 0..<2 { ttFill(g, 0x9a9888, CGRect(x: x + 14 * s + CGFloat(t) * 40 * s, y: h - 110 * s, width: 8 * s, height: 80 * s)) }      // mill chimneys
                case 3: for t in 0..<3 { let bh = d.r(80, 170) * s; ttFill(g, 0x9a9888, CGRect(x: x + CGFloat(t) * 22 * s, y: h - bh, width: 18 * s, height: bh)) }      // towers
                case 4: for t in 0..<2 { let bh = d.r(120, 200) * s; g.move(to: CGPoint(x: x + CGFloat(t) * 36 * s, y: h)); g.addQuadCurve(to: CGPoint(x: x + CGFloat(t) * 36 * s + 12 * s, y: h - bh), control: CGPoint(x: x + CGFloat(t) * 36 * s - 4, y: h - bh * 0.6)); g.addQuadCurve(to: CGPoint(x: x + CGFloat(t) * 36 * s + 24 * s, y: h), control: CGPoint(x: x + CGFloat(t) * 36 * s + 30 * s, y: h - bh * 0.6)); g.fillPath() }      // spires of the future
                default: ttFill(g, 0x9a9888, CGRect(x: x, y: h - 60 * s, width: 22 * s, height: 60 * s)); g.move(to: CGPoint(x: x, y: h - 60 * s)); g.addLine(to: CGPoint(x: x + 22 * s, y: h - 76 * s)); g.addLine(to: CGPoint(x: x + 22 * s, y: h - 60 * s)); g.fillPath()      // a broken tower
                }
                x += 90 * s + d.r(10, 40); k += 1
            }
        } }
    }
    /// The road of time: worn flagstones, a ruler of bronze down each edge marked off in centuries, the lanes in dotted bronze.
    static func timeDeck() -> UIImage {
        once("deck\(Place.timeTravel.rawValue)") { image(1024, 1024) { g, w, h in
            var d = PaintDice(23)
            ttFill(g, 0x8a8070, CGRect(x: 0, y: 0, width: w, height: h))
            for r in 0..<6 { var x: CGFloat = 0; while x < w { let fw = d.r(120, 220); ttFill(g, d.pick([0x948a78, 0x8a8070, 0x9e9482, 0x847a68]), CGRect(x: x + 3, y: CGFloat(r) * 171 + 3, width: fw - 6, height: 165)); x += fw } }
            for u in [0.383, 0.617] as [CGFloat] { var y: CGFloat = 10; while y < h { g.setFillColor(UIColor(hex: 0xc8a050).cgColor); g.fillEllipse(in: CGRect(x: u * w - 8, y: y, width: 16, height: 16)); y += 64 } }
            for u in [0.118, 0.882] as [CGFloat] {
                ttFill(g, 0xc8a050, CGRect(x: u * w - 22, y: 0, width: 44, height: h)); ttFill(g, 0x8a6a2a, CGRect(x: u * w - 22, y: 0, width: 3, height: h)); ttFill(g, 0x8a6a2a, CGRect(x: u * w + 19, y: 0, width: 3, height: h))
                for k in 0..<64 { let y = CGFloat(k) * 16, long = k % 8 == 0; ttFill(g, 0x3a2a14, CGRect(x: u * w - 20, y: y, width: long ? 30 : k % 4 == 0 ? 20 : 12, height: 3)) }      // centuries, decades, years
            }
        } }
    }
    /// The sides of the course: the rock it is cut through, laid down in layers - sandstone, clay, chalk, coal - a fossil here and there.
    static func timeStrata() -> UIImage {
        once("timestrata") { image(512, 512) { g, w, h in
            var d = PaintDice(41), y: CGFloat = 0
            while y < h { let lh = d.r(18, 60); ttFill(g, d.pick([0xb89a6a, 0xa8865a, 0xd8c8a0, 0x8a6a4a, 0x5a4a3a, 0xc8b088, 0x9a8a72]), CGRect(x: 0, y: y, width: w, height: lh)); ttFill(g, 0x000000, CGRect(x: 0, y: y, width: w, height: 2), 0.15); y += lh }
            for _ in 0..<5 {                                                // ammonites
                let c = CGPoint(x: d.r(30, w - 30), y: d.r(30, h - 30)), r = d.r(10, 20)
                g.setStrokeColor(UIColor(hex: 0x4a3a2a, alpha: 0.7).cgColor); g.setLineWidth(2)
                var a: CGFloat = 0; g.move(to: c); while a < 12 { let rr = r * a / 12; g.addLine(to: CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)); a += 0.2 }; g.strokePath()
            }
        } }
    }
    static let timeGround: UIImage = image(256, 256) { g, w, h in
        g.setFillColor(UIColor(hex: 0x8a8a5a).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        var d = PaintDice(3); for _ in 0..<120 { g.setFillColor(UIColor(hex: d.pick([0x7a7a4a, 0x9a9a6a, 0x6a7a4a]), alpha: 0.6).cgColor); g.fill(CGRect(x: d.r(0, w), y: d.r(0, h), width: d.r(4, 20), height: d.r(4, 20))) }
    }
    /// The box he hurdles: a time capsule - riveted brass, a little clock on its lid.
    static func timeCrate() -> UIImage {
        once("crate\(Place.timeTravel.rawValue)") { image(256, 256) { g, w, h in
            ttFill(g, 0xb8904a, CGRect(x: 0, y: 0, width: w, height: h)); ttFill(g, 0x8a6a2a, CGRect(x: 0, y: 0, width: w, height: 16)); ttFill(g, 0x8a6a2a, CGRect(x: 0, y: h - 16, width: w, height: 16))
            for x in stride(from: CGFloat(14), to: w, by: 38) { for y in [8.0, h - 8] as [CGFloat] { g.setFillColor(UIColor(hex: 0xe8c878).cgColor); g.fillEllipse(in: CGRect(x: x - 4, y: y - 4, width: 8, height: 8)) } }
            clockFace(g, CGRect(x: w / 2 - 60, y: h / 2 - 60, width: 120, height: 120))
        } }
    }
    /// The block he goes round: a standing stone with a clock set in its face.
    static func timeWall(lit: Bool) -> UIImage {
        once("wall\(Place.timeTravel.rawValue).\(lit)") { image(256, 512) { g, w, h in
            if lit { ttFill(g, 0x000000, CGRect(x: 0, y: 0, width: w, height: h)); return }
            ttFill(g, 0x8a8478, CGRect(x: 0, y: 0, width: w, height: h))
            var d = PaintDice(8); for _ in 0..<60 { ttFill(g, d.pick([0x7a7468, 0x9a9488, 0x6a645a]), CGRect(x: d.r(0, w), y: d.r(0, h), width: d.r(10, 40), height: d.r(4, 14)), 0.6) }
            clockFace(g, CGRect(x: w / 2 - 80, y: 40, width: 160, height: 160))
            let ps = NSMutableParagraphStyle(); ps.alignment = .center
            ("BRUCE" as NSString).draw(in: CGRect(x: 0, y: h * 0.7, width: w, height: 50), withAttributes: [.font: UIFont(name: "Georgia-Bold", size: 40) ?? UIFont.boldSystemFont(ofSize: 40), .foregroundColor: UIColor(hex: 0x3a3428), .paragraphStyle: ps])
        } }
    }
    static func clockFace(_ g: CGContext, _ r: CGRect) {
        g.setFillColor(UIColor(hex: 0xf4ecd8).cgColor); g.fillEllipse(in: r)
        g.setStrokeColor(UIColor(hex: 0x8a6a2a).cgColor); g.setLineWidth(r.width * 0.06); g.strokeEllipse(in: r.insetBy(dx: r.width * 0.03, dy: r.width * 0.03))
        let c = CGPoint(x: r.midX, y: r.midY), R = r.width / 2
        g.setFillColor(UIColor(hex: 0x2a2014).cgColor)
        for k in 0..<12 { let a = CGFloat(k) / 12 * 2 * .pi; g.fillEllipse(in: CGRect(x: c.x + cos(a) * R * 0.78 - 3, y: c.y + sin(a) * R * 0.78 - 3, width: 6, height: 6)) }
        g.setStrokeColor(UIColor(hex: 0x2a2014).cgColor); g.setLineCap(.round)
        g.setLineWidth(R * 0.08); g.move(to: c); g.addLine(to: CGPoint(x: c.x + R * 0.35, y: c.y - R * 0.3)); g.strokePath()
        g.setLineWidth(R * 0.05); g.move(to: c); g.addLine(to: CGPoint(x: c.x - R * 0.1, y: c.y - R * 0.62)); g.strokePath()
    }
    /// A clock face on its own, for the crests and the clock tower.
    static let timeClock: UIImage = image(256, 256, opaque: false) { g, w, h in clockFace(g, CGRect(x: 4, y: 4, width: w - 8, height: h - 8)) }

    // MARK: The ages' own walls

    /// Brick, with tall mill windows: the Age of Steam.
    static let timeBrick: UIImage = image(256, 256) { g, w, h in
        ttFill(g, 0x8a4a3a, CGRect(x: 0, y: 0, width: w, height: h))
        for r in 0..<32 { for c in 0..<9 { ttFill(g, [0x9a5442, 0x7e4434, 0x8e4c3c][(r * 3 + c) % 3], CGRect(x: CGFloat(c) * 30 + (r % 2 == 0 ? 0 : 15) - 15, y: CGFloat(r) * 8, width: 28, height: 6)) } }
        for c in 0..<2 { let win = CGRect(x: CGFloat(c) * 128 + 34, y: 30, width: 60, height: 160); ttFill(g, 0x2a2420, win); for k in 1..<4 { ttFill(g, 0x5a4a3a, CGRect(x: win.minX, y: win.minY + CGFloat(k) * 40, width: win.width, height: 3)) }; ttFill(g, 0x5a4a3a, CGRect(x: win.midX - 1, y: win.minY, width: 3, height: win.height)) }
    }
    /// White plaster and dark oak beams: a medieval house.
    static let timeTimber: UIImage = image(256, 256) { g, w, h in
        ttFill(g, 0xece2cc, CGRect(x: 0, y: 0, width: w, height: h))
        g.setStrokeColor(UIColor(hex: 0x4a3420).cgColor); g.setLineWidth(12)
        for x in [0, 128, 256] as [CGFloat] { g.move(to: CGPoint(x: x, y: 0)); g.addLine(to: CGPoint(x: x, y: h)) }
        for y in [0, 128, 256] as [CGFloat] { g.move(to: CGPoint(x: 0, y: y)); g.addLine(to: CGPoint(x: w, y: y)) }
        g.move(to: CGPoint(x: 0, y: 128)); g.addLine(to: CGPoint(x: 128, y: 0)); g.move(to: CGPoint(x: 128, y: 256)); g.addLine(to: CGPoint(x: 256, y: 128)); g.strokePath()
        for c in [CGPoint(x: 64, y: 190), CGPoint(x: 192, y: 64)] { ttFill(g, 0x3a3a48, CGRect(x: c.x - 18, y: c.y - 24, width: 36, height: 48)); ttFill(g, 0x4a3420, CGRect(x: c.x - 1.5, y: c.y - 24, width: 3, height: 48)) }
    }
    /// Grey stone in courses: a castle.
    static let timeStone: UIImage = image(256, 256) { g, w, h in
        ttFill(g, 0x8a8a84, CGRect(x: 0, y: 0, width: w, height: h)); var d = PaintDice(4)
        for r in 0..<8 { var x: CGFloat = (r % 2 == 0) ? 0 : -24; while x < w { let bw = d.r(36, 60); ttFill(g, d.pick([0x96968e, 0x82827c, 0x9e9c94, 0x8e8c84]), CGRect(x: x + 2, y: CGFloat(r) * 32 + 2, width: bw - 4, height: 28)); x += bw } }
        ttFill(g, 0x1e1e22, CGRect(x: 118, y: 80, width: 20, height: 56))                                      // an arrow slit
    }
    /// Concrete gone to ruin: empty windows, cracks, and vines climbing.
    static let timeRuin: UIImage = image(256, 256) { g, w, h in
        ttFill(g, 0x9a988c, CGRect(x: 0, y: 0, width: w, height: h)); var d = PaintDice(17)
        for r in 0..<4 { for c in 0..<4 { ttFill(g, 0x2a2a26, CGRect(x: CGFloat(c) * 64 + 14, y: CGFloat(r) * 64 + 14, width: 36, height: 40)) } }
        g.setStrokeColor(UIColor(hex: 0x4a483e).cgColor); g.setLineWidth(2); for _ in 0..<5 { var p = CGPoint(x: d.r(0, w), y: 0); g.move(to: p); while p.y < h { p = CGPoint(x: p.x + d.r(-14, 14), y: p.y + d.r(10, 30)); g.addLine(to: p) } }; g.strokePath()
        for _ in 0..<14 { var p = CGPoint(x: d.r(0, w), y: h); for _ in 0..<12 { let r = d.r(6, 14); g.setFillColor(UIColor(hex: d.pick([0x4a7a3a, 0x5a8a42, 0x3a6a32])).cgColor); g.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)); p = CGPoint(x: p.x + d.r(-10, 10), y: p.y - d.r(10, 22)) } }
    }
    /// White and curved, a seam of light at every floor: the future.
    static let timeFuture: UIImage = image(256, 256) { g, w, h in
        ttFill(g, 0xeef0f6, CGRect(x: 0, y: 0, width: w, height: h))
        for r in 0..<4 { ttFill(g, 0x7a8ad8, CGRect(x: 0, y: CGFloat(r) * 64 + 20, width: w, height: 26)); ttFill(g, 0x9ae8ff, CGRect(x: 0, y: CGFloat(r) * 64 + 50, width: w, height: 4)) }
    }
}
