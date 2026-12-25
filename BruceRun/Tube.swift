// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Tube World: the inside of a turning space colony. The land is the inner wall of a cylinder seventy metres across, so the city goes
// up both sides of him and over the top - looking up, he sees streets, parks and a canal hanging upside down above him - and when he
// changes lanes the whole tube turns round him (Game.tubeLife). A line of sunlight runs down the axis; clouds drift round it; great
// rings brace the tube every hundred and fifty metres. The course is a chain of floating platforms, white, lit cyan, crossing the
// air above the bottom of the tube. Later the sun-line dims to night and every window round the tube comes on. The pictures are here;
// the shapes are in Scenery (tubeWorld), World (its obstacles) and Game (tubeLife).

extension Art {
    enum TB {
        static let white: UInt32 = 0xeef0f0, cream: UInt32 = 0xf2ead8, grey: UInt32 = 0xd8dde2, cyan: UInt32 = 0x3ad8ff, green: UInt32 = 0x6aa86a
        static let glass: UInt32 = 0x8fb8d0, dark: UInt32 = 0x2a3440, warm: [UInt32] = [0xfff1d6, 0xfff8ec, 0xffe6c0]
        /// The tube: its radius, and how high its axis stands over the scenery's floor (the course platforms are drop = 14 up).
        static let radius: Float = 70, axis: Float = 44
    }
    private static func tbFill(_ g: CGContext, _ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }
    private static func tbGlow(_ g: CGContext, _ c: CGPoint, _ r: CGFloat, _ hex: UInt32, _ a: CGFloat) {
        let cols = [UIColor(hex: hex, alpha: a).cgColor, UIColor(hex: hex, alpha: 0).cgColor] as CFArray
        if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 1]) { g.drawRadialGradient(gr, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: []) }
    }

    /// What shows past the ends of the tube, ahead and behind: the light of the far end, white-gold, in a pale haze.
    static func tubeSky() -> UIImage {
        once("tubesky") { image(1024, 512) { g, w, h in
            g.setFillColor(UIColor(hex: 0xcfdbe4).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            for lon in [0, 180, 360] as [CGFloat] { tbGlow(g, CGPoint(x: lon / 360 * w, y: h / 2), 160, 0xfff8e8, 0.9); tbGlow(g, CGPoint(x: lon / 360 * w, y: h / 2), 40, 0xffffff, 1) }
        } }
    }
    /// The light the colony is lit by: the sun-line overhead, and the city all round.
    static func tubeLight() -> UIImage {
        once("tubelight") { image(256, 128) { g, w, h in
            g.setFillColor(UIColor(hex: 0x9aa8a0).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            tbFill(g, 0xc8d0cc, CGRect(x: 0, y: h * 0.3, width: w, height: h * 0.4))
            tbFill(g, 0xfffaf0, CGRect(x: 0, y: 0, width: w, height: h * 0.08))                         // the sun-line, straight up
            for k in 0..<40 { tbFill(g, [0x6aa86a, 0xe8e6e0, 0x5a9ac8, 0xd8dcd8][k % 4], CGRect(x: CGFloat(k) * w / 40, y: h * 0.2 + CGFloat(k % 5) * 6, width: w / 40, height: h * 0.6), 0.5) }
        } }
    }

    /// A building of the colony, 8 m square. 0: a white tower, each floor a ribbon of blue glass over a planter of green. 1: cream
    /// terraces, square windows with balconies and plants hanging over. 2: a lab: grey panels, tall strips of blue glass, a cyan light
    /// line. `lit`: the windows at night.
    static func tubeFacade(_ v: Int, lit: Bool) -> UIImage {
        once("facade\(Place.tube.rawValue).\(v).\(lit)") { image(512, 512) { g, w, h in
            var d = PaintDice(UInt64(v * 17 + 3))
            tbFill(g, lit ? 0x000000 : [TB.white, TB.cream, TB.grey][v % 3], CGRect(x: 0, y: 0, width: w, height: h))
            switch v % 3 {
            case 0:
                for r in 0..<4 {
                    let y = CGFloat(r) * 128, band = CGRect(x: 0, y: y + 30, width: w, height: 60)
                    if lit { var x: CGFloat = 0; while x < w { let bw = d.r(40, 110); if d.next() < 0.5 { tbFill(g, d.pick(TB.warm), CGRect(x: x, y: band.minY + 6, width: bw, height: band.height - 12), 0.9) }; x += bw + d.r(6, 30) }; continue }
                    tbFill(g, TB.glass, band); tbFill(g, 0xffffff, CGRect(x: 0, y: band.minY, width: w, height: 5), 0.5)
                    for c in 0..<8 { tbFill(g, 0xd0d6da, CGRect(x: CGFloat(c) * 64, y: band.minY, width: 4, height: band.height)) }
                    tbFill(g, TB.green, CGRect(x: 0, y: band.maxY + 6, width: w, height: 14))           // the planters
                    for _ in 0..<26 { let x = d.r(0, w); g.setFillColor(UIColor(hex: d.pick([0x5a9a5a, 0x7ab86a, 0x4a8a4a])).cgColor); g.fillEllipse(in: CGRect(x: x, y: band.maxY - 2, width: d.r(10, 22), height: d.r(10, 18))) }
                }
            case 1:
                for r in 0..<4 { for c in 0..<4 {
                    let win = CGRect(x: CGFloat(c) * 128 + 26, y: CGFloat(r) * 128 + 20, width: 76, height: 70)
                    if lit { if d.next() < 0.45 { tbFill(g, d.pick(TB.warm), win, 0.9) }; continue }
                    tbFill(g, 0x6a8aa0, win); tbFill(g, 0xffffff, CGRect(x: win.minX, y: win.minY, width: win.width, height: 6), 0.4)
                    tbFill(g, 0xb8b0a0, CGRect(x: win.minX - 10, y: win.maxY, width: win.width + 20, height: 10))      // the balcony
                    for _ in 0..<5 { g.setFillColor(UIColor(hex: d.pick([0x5a9a5a, 0x7ab86a, 0x8ac87a])).cgColor); g.fillEllipse(in: CGRect(x: d.r(win.minX - 8, win.maxX), y: win.maxY - 6, width: d.r(10, 18), height: d.r(14, 30))) }
                } }
            default:
                for c in 0..<8 {
                    let strip = CGRect(x: CGFloat(c) * 64 + 14, y: 0, width: 30, height: h)
                    if lit { if c % 2 == 0 { for r in 0..<8 where d.next() < 0.5 { tbFill(g, 0xe8f4ff, CGRect(x: strip.minX + 2, y: CGFloat(r) * 64 + 8, width: 26, height: 50), 0.85) } }; continue }
                    tbFill(g, 0x5a8ab0, strip); tbFill(g, 0xffffff, CGRect(x: strip.minX, y: 0, width: 4, height: h), 0.35)
                }
                if !lit { for r in 0..<8 { tbFill(g, 0xc0c6cc, CGRect(x: 0, y: CGFloat(r) * 64, width: w, height: 3)) } }
                tbFill(g, TB.cyan, CGRect(x: 0, y: 250, width: w, height: 8), lit ? 1 : 0.9)
            }
        } }
    }
    /// The floor of the colony seen from inside its tube: blocks of houses and gardens between streets, parks of trees, and a canal -
    /// what stands up from the inner wall all the way round. One tile is 88 m square (the tube's circumference is five of them).
    static func tubeMap(lit: Bool) -> UIImage {
        once("tubemap.\(lit)") { image(1024, 1024) { g, w, h in
            var d = PaintDice(61)
            tbFill(g, lit ? 0x000000 : 0xb8c2b2, CGRect(x: 0, y: 0, width: w, height: h))
            let street: CGFloat = 26
            for gy in 0..<4 { for gx in 0..<4 {
                let cell = CGRect(x: CGFloat(gx) * 256 + street / 2, y: CGFloat(gy) * 256 + street / 2, width: 256 - street, height: 256 - street)
                if gx == 2 {                                                // the canal, running the length of the colony
                    if lit { tbFill(g, 0x0a1a2a, cell) } else {
                        tbFill(g, 0x5a9ac8, cell); for _ in 0..<14 { tbFill(g, 0xffffff, CGRect(x: d.r(cell.minX, cell.maxX - 30), y: d.r(cell.minY, cell.maxY), width: d.r(10, 40), height: 2), 0.5) }
                    }
                    continue
                }
                if (gx + gy) % 3 == 0 {                                     // a park
                    if lit { for _ in 0..<6 { tbFill(g, 0xffd8a0, CGRect(x: d.r(cell.minX, cell.maxX), y: d.r(cell.minY, cell.maxY), width: 3, height: 3)) }; continue }
                    tbFill(g, 0x7aae6a, cell)
                    for _ in 0..<40 { let r = d.r(6, 14), p = CGPoint(x: d.r(cell.minX + r, cell.maxX - r), y: d.r(cell.minY + r, cell.maxY - r)); g.setFillColor(UIColor(hex: d.pick([0x4a8a4a, 0x5a9a5a, 0x3a7a42])).cgColor); g.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)) }
                    continue
                }
                for _ in 0..<7 {                                            // the roofs of a block
                    let rw = d.r(40, 110), rh = d.r(40, 100), r = CGRect(x: d.r(cell.minX, cell.maxX - rw), y: d.r(cell.minY, cell.maxY - rh), width: rw, height: rh)
                    if lit { for _ in 0..<Int(rw * rh / 900) where d.next() < 0.5 { tbFill(g, d.pick(TB.warm), CGRect(x: d.r(r.minX, r.maxX - 4), y: d.r(r.minY, r.maxY - 4), width: 4, height: 4), 0.9) }; continue }
                    tbFill(g, 0x7a8478, r.offsetBy(dx: 4, dy: 4), 0.5)
                    tbFill(g, d.pick([0xe8e6e0, 0xd8dcd8, 0xc8d0d8, 0xe0d8c8, 0x9ab88a]), r)
                }
            } }
            for k in 0...4 {                                                // the streets, and their lights at night
                let p = CGFloat(k) * 256
                if lit { var t: CGFloat = 8; while t < w { tbFill(g, 0xffb860, CGRect(x: p - 2, y: t, width: 4, height: 4)); tbFill(g, 0xffb860, CGRect(x: t, y: p - 2, width: 4, height: 4)); t += 32 }; continue }
                tbFill(g, 0x9aa0a4, CGRect(x: p - street / 2, y: 0, width: street, height: h)); tbFill(g, 0x9aa0a4, CGRect(x: 0, y: p - street / 2, width: w, height: street))
                tbFill(g, 0xffffff, CGRect(x: p - 1, y: 0, width: 2, height: h), 0.5); tbFill(g, 0xffffff, CGRect(x: 0, y: p - 1, width: w, height: 2), 0.5)
            }
        } }
    }
    /// The top of a course platform: white panels, lanes marked in cyan light, the edges lit.
    static func tubeDeck() -> UIImage {
        once("deck\(Place.tube.rawValue)") { image(1024, 1024) { g, w, h in
            tbFill(g, 0xe6eaee, CGRect(x: 0, y: 0, width: w, height: h))
            for k in 0..<8 { for j in 0..<8 { let r = CGRect(x: CGFloat(k) * 128 + 3, y: CGFloat(j) * 128 + 3, width: 122, height: 122); tbFill(g, (k + j) % 2 == 0 ? 0xf2f4f6 : 0xdde2e6, r) } }
            for k in 0...8 { tbFill(g, 0xb8c0c8, CGRect(x: CGFloat(k) * 128 - 2, y: 0, width: 4, height: h)); tbFill(g, 0xb8c0c8, CGRect(x: 0, y: CGFloat(k) * 128 - 2, width: w, height: 4)) }
            for u in [0.383, 0.617] as [CGFloat] { var y: CGFloat = 20; while y < h { tbFill(g, TB.cyan, CGRect(x: u * w - 6, y: y, width: 12, height: 150)); y += 256 } }
            for u in [0.118, 0.882] as [CGFloat] { tbFill(g, 0x9ae8ff, CGRect(x: u * w - 16, y: 0, width: 32, height: h), 0.5); tbFill(g, TB.cyan, CGRect(x: u * w - 5, y: 0, width: 10, height: h)) }
        } }
    }
    /// The side of a course platform: a hull of white panels, a band of cyan light along the top, its underside fading dark.
    static func tubeHull() -> UIImage {
        once("tubehull") { image(512, 512) { g, w, h in
            tbFill(g, 0xe2e6ea, CGRect(x: 0, y: 0, width: w, height: h))
            for k in 0..<4 { tbFill(g, 0xc4ccd2, CGRect(x: CGFloat(k) * 128, y: 0, width: 3, height: h)); tbFill(g, 0xc4ccd2, CGRect(x: 0, y: CGFloat(k) * 128, width: w, height: 3)) }
            for k in 0..<4 { tbFill(g, TB.cyan, CGRect(x: 0, y: CGFloat(k) * 128 + 10, width: w, height: 6), 0.9) }
            for k in 0..<8 { tbFill(g, 0x8a96a0, CGRect(x: CGFloat(k) * 64 + 24, y: 60, width: 16, height: 40), 0.5) }      // vents
        } }
    }
    static let tubeGround: UIImage = image(64, 64) { g, w, h in g.setFillColor(UIColor(hex: 0xb8c2b2).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
    /// The box he hurdles: a cargo pod, white, a cyan band round it and the colony's number on it.
    static func tubeCrate() -> UIImage {
        once("crate\(Place.tube.rawValue)") { image(256, 256) { g, w, h in
            tbFill(g, 0xf0f2f4, CGRect(x: 0, y: 0, width: w, height: h))
            tbFill(g, 0xc8d0d6, CGRect(x: 0, y: 0, width: w, height: 14)); tbFill(g, 0xc8d0d6, CGRect(x: 0, y: h - 14, width: w, height: 14))
            tbFill(g, TB.cyan, CGRect(x: 0, y: h * 0.42, width: w, height: 30))
            let ps = NSMutableParagraphStyle(); ps.alignment = .center
            ("C-7" as NSString).draw(in: CGRect(x: 0, y: 40, width: w, height: 60), withAttributes: [.font: UIFont.systemFont(ofSize: 46, weight: .heavy), .foregroundColor: UIColor(hex: TB.dark), .paragraphStyle: ps])
            g.setStrokeColor(UIColor(hex: 0xb0b8c0).cgColor); g.setLineWidth(4); g.stroke(CGRect(x: 8, y: 8, width: w - 16, height: h - 16))
        } }
    }
    /// The block he goes round: a pressure door, white, a cyan ring of light round its porthole.
    static func tubeWall(lit: Bool) -> UIImage {
        once("wall\(Place.tube.rawValue).\(lit)") { image(256, 512) { g, w, h in
            tbFill(g, lit ? 0x000000 : 0xe6eaee, CGRect(x: 0, y: 0, width: w, height: h))
            if !lit {
                tbFill(g, 0xc4ccd2, CGRect(x: w / 2 - 2, y: 0, width: 4, height: h))
                for k in 0..<6 { tbFill(g, 0xd0d6dc, CGRect(x: 16, y: CGFloat(k) * 80 + 20, width: w - 32, height: 4)) }
                g.setFillColor(UIColor(hex: TB.dark).cgColor); g.fillEllipse(in: CGRect(x: w / 2 - 54, y: h * 0.62, width: 108, height: 108))
            }
            g.setStrokeColor(UIColor(hex: TB.cyan).cgColor); g.setLineWidth(10); g.strokeEllipse(in: CGRect(x: w / 2 - 58, y: h * 0.62 - 4, width: 116, height: 116))
            tbFill(g, TB.cyan, CGRect(x: 10, y: 10, width: w - 20, height: 8)); tbFill(g, TB.cyan, CGRect(x: 10, y: h - 18, width: w - 20, height: 8))
        } }
    }
}
