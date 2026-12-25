// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// The Upside-Down City: two cities facing each other across the sky. Below him a city of gold - warm stone and glass burning in an
// endless sunset; above him, hanging head-down, a city of night - black glass and neon - its towers reaching down at him, its streets
// full of traffic upside down. The sun sits on the horizon between them, straight ahead. Every few hundred metres he runs through a
// gravity gate and the whole world swings round him: the city overhead comes down under his feet and the one he was on goes up over
// his head (Game.gravityFlip). Which city is under him is `Art.udNight`; the course takes that city's look.

extension Art {
    /// Whether the night city is the one under him now.
    static var udNight = false
    enum UD { static let gold: UInt32 = 0xf2b84a, stone: UInt32 = 0xe8d2a8, ink: UInt32 = 0x0a0e24, cyan: UInt32 = 0x3ae8ff, pink: UInt32 = 0xff4ac8, violet: UInt32 = 0x7a4aff }
    private static func udFill(_ g: CGContext, _ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }

    /// The sky between the cities: the sun sitting on the horizon dead ahead in a blaze of gold, the light going violet and then the
    /// deep blue of night towards the top, stars there, and gold haze towards the bottom.
    static func udSky() -> UIImage {
        once("udsky") { image(2048, 1024) { g, w, h in
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0x060a24).cgColor, UIColor(hex: 0x24206a).cgColor, UIColor(hex: 0xb84a8a).cgColor, UIColor(hex: 0xffb85a).cgColor,
                                                                                         UIColor(hex: 0xfff0c8).cgColor, UIColor(hex: 0xffb85a).cgColor, UIColor(hex: 0xc86a3a).cgColor, UIColor(hex: 0x5a2a2a).cgColor] as CFArray,
                                  locations: [0, 0.25, 0.4, 0.47, 0.5, 0.53, 0.65, 1])!
            g.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: h), options: [])
            var d = PaintDice(18)
            for _ in 0..<900 { let p = CGPoint(x: d.next() * w, y: d.next() * h * 0.3); g.setFillColor(UIColor(white: 1, alpha: d.r(0.3, 0.95)).cgColor); let s = d.r(0.8, 2.2); g.fillEllipse(in: CGRect(x: p.x, y: p.y, width: s, height: s)) }
            let sun = CGPoint(x: 170 / 360 * w, y: h / 2)                    // the sun, on the horizon straight ahead
            for (r, a) in [(220, 0.08), (130, 0.16), (70, 0.35)] as [(CGFloat, CGFloat)] { g.setFillColor(UIColor(hex: 0xfff2c8, alpha: a).cgColor); g.fillEllipse(in: CGRect(x: sun.x - r * 1.6, y: sun.y - r * 0.5, width: r * 3.2, height: r)) }
            g.setFillColor(UIColor(hex: 0xfffaf0).cgColor); g.fillEllipse(in: CGRect(x: sun.x - 30, y: sun.y - 30, width: 60, height: 60))
            for k in 0..<10 { let y = h / 2 + (k % 2 == 0 ? -1 : 1) * CGFloat(k / 2 + 1) * 14; udFill(g, k % 2 == 0 ? 0x8a6ad8 : 0xff8a4a, CGRect(x: 0, y: y, width: w, height: 2), 0.25) }      // streaks of cloud along the horizon
        } }
    }
    static func udLight() -> UIImage { once("udlight") { image(128, 64) { g, w, h in g.setFillColor(UIColor(hex: 0xd8b8a8).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) } } }

    /// A wall of the gold city or of the night city; `lit` is what glows.
    static func udFacade(_ v: Int, night: Bool, lit: Bool) -> UIImage {
        once("facade\(Place.upsideDown.rawValue).\(v + (night ? 10 : 0)).\(lit)") { image(512, 512) { g, w, h in
            var d = PaintDice(UInt64(v * 7 + (night ? 50 : 1)))
            if !night {
                switch v % 3 {
                case 0:                                                      // cream stone, tall arched windows full of the sunset
                    udFill(g, lit ? 0 : UD.stone, CGRect(x: 0, y: 0, width: w, height: h))
                    for r in 0..<3 { if !lit { udFill(g, 0xc8a878, CGRect(x: 0, y: CGFloat(r) * 170 + 150, width: w, height: 12)) }
                        for c in 0..<5 { let rr = CGRect(x: 22 + CGFloat(c) * 100, y: CGFloat(r) * 170 + 22, width: 56, height: 112)
                            let p = UIBezierPath(roundedRect: rr, byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: 28, height: 28))
                            g.addPath(p.cgPath); g.setFillColor(UIColor(hex: lit ? 0xffc86a : 0x8a5a2a).cgColor); g.fillPath()
                            if !lit { let gg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0xfff0b8).cgColor, UIColor(hex: 0xe8883a).cgColor] as CFArray, locations: [0, 1])!; g.saveGState(); g.addPath(p.cgPath); g.clip(); g.drawLinearGradient(gg, start: CGPoint(x: rr.minX, y: rr.minY), end: CGPoint(x: rr.maxX, y: rr.maxY), options: []); g.restoreGState() } } }
                case 1:                                                      // a glass tower with the sunset sliding down it
                    if lit { udFill(g, 0, CGRect(x: 0, y: 0, width: w, height: h)); for _ in 0..<26 { udFill(g, 0xffd890, CGRect(x: CGFloat(Int(d.next() * 8)) * 64 + 6, y: CGFloat(Int(d.next() * 16)) * 32 + 4, width: 52, height: 24)) } }
                    else { let gg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0xfff0c8).cgColor, UIColor(hex: 0xf2a84a).cgColor, UIColor(hex: 0x8a3a4a).cgColor] as CFArray, locations: [0, 0.5, 1])!
                        g.drawLinearGradient(gg, start: CGPoint(x: 0, y: 0), end: CGPoint(x: w, y: h), options: [])
                        for k in 0...8 { udFill(g, 0x3a2418, CGRect(x: CGFloat(k) * 64 - 2, y: 0, width: 4, height: h)) }; for k in 0...16 { udFill(g, 0x3a2418, CGRect(x: 0, y: CGFloat(k) * 32 - 1.5, width: w, height: 3)) } }
                default:                                                     // ochre, with balconies
                    udFill(g, lit ? 0 : 0xd88a4a, CGRect(x: 0, y: 0, width: w, height: h))
                    for r in 0..<4 { for c in 0..<4 { let rr = CGRect(x: 30 + CGFloat(c) * 122, y: 24 + CGFloat(r) * 124, width: 70, height: 84)
                        udFill(g, lit ? (d.next() < 0.6 ? 0xffd890 : 0) : 0x4a2a1a, rr); if !lit { udFill(g, 0xf2e2c0, CGRect(x: rr.minX - 8, y: rr.maxY, width: rr.width + 16, height: 10)) } } }
                }
            } else {
                udFill(g, lit ? 0 : [UD.ink, 0x05060e, 0x14103a][v % 3], CGRect(x: 0, y: 0, width: w, height: h))
                switch v % 3 {
                case 0: for r in 0..<16 { for c in 0..<8 where d.next() < 0.55 { udFill(g, lit ? d.pick([UD.cyan, UD.pink, 0xf8f4ff, UD.violet]) : 0x1a2450, CGRect(x: CGFloat(c) * 64 + 8, y: CGFloat(r) * 32 + 6, width: 48, height: 20)) } }
                case 1: for k in 0..<6 { let x = CGFloat(k) * 86 + 30; udFill(g, lit ? (k % 2 == 0 ? UD.cyan : UD.pink) : 0x1a1a3a, CGRect(x: x, y: 0, width: 10, height: h)) }
                    if !lit { for k in 0...16 { udFill(g, 0x14183a, CGRect(x: 0, y: CGFloat(k) * 32, width: w, height: 2)) } }
                default: for k in 0..<7 { udFill(g, lit ? (k % 3 == 0 ? UD.pink : UD.violet) : 0x241a5a, CGRect(x: 0, y: CGFloat(k) * 74 + 30, width: w, height: 8)) }
                    for r in 0..<7 { for c in 0..<10 where d.next() < 0.4 { udFill(g, lit ? 0xf8f4ff : 0x2a2050, CGRect(x: CGFloat(c) * 51 + 6, y: CGFloat(r) * 74 + 44, width: 36, height: 18)) } }
                }
            }
        } }
    }
    /// The way he runs, in whichever city he is in: polished sandstone ruled in gold, or black glass ruled in cyan light.
    static func udDeck(night: Bool) -> UIImage {
        once("deck\(Place.upsideDown.rawValue)\(night ? "n" : "d")") { image(1024, 1024) { g, w, h in
            udFill(g, night ? 0x0c1028 : 0xd8b888, CGRect(x: 0, y: 0, width: w, height: h))
            for r in 0..<8 { for c in 0..<8 { udFill(g, night ? ((r + c) % 2 == 0 ? 0x10163a : 0x0a0e24) : ((r + c) % 2 == 0 ? 0xe2c498 : 0xd2b07c), CGRect(x: CGFloat(c) * 128 + 2, y: CGFloat(r) * 128 + 2, width: 124, height: 124)) } }
            let lane: UInt32 = night ? UD.cyan : 0xb8862a
            for u in [0.383, 0.617] as [CGFloat] { var y: CGFloat = 0; while y < h { udFill(g, lane, CGRect(x: u * w - 7, y: y + 30, width: 14, height: 160)); y += 256 } }
            for u in [0.118, 0.882] as [CGFloat] { udFill(g, night ? UD.pink : 0xb8862a, CGRect(x: u * w - 9, y: 0, width: 18, height: h)) }
        } }
    }
    static func udGround(night: Bool) -> UIImage {
        once("udground\(night)") { image(512, 512) { g, w, h in
            udFill(g, night ? 0x05060e : 0x8a6a4a, CGRect(x: 0, y: 0, width: w, height: h))
            for k in 0...4 { let p = CGFloat(k) * w / 4; udFill(g, night ? UD.cyan : 0x5a3a24, CGRect(x: p - 9, y: 0, width: 18, height: h), night ? 0.45 : 1); udFill(g, night ? UD.pink : 0x5a3a24, CGRect(x: 0, y: p - 9, width: w, height: 18), night ? 0.35 : 1) }      // the streets
            var d = PaintDice(night ? 3 : 4); for _ in 0..<60 { udFill(g, night ? d.pick([UD.cyan, UD.pink, 0xffffff]) : 0x6a4a30, CGRect(x: d.next() * w, y: d.next() * h, width: 6, height: 6), night ? 0.8 : 0.5) }
        } }
    }
    static func udCrate(night: Bool) -> UIImage {
        once("crate\(Place.upsideDown.rawValue)\(night)") { image(256, 256) { g, w, h in
            if night { udFill(g, 0x0a0e24, CGRect(x: 0, y: 0, width: w, height: h)); g.setStrokeColor(UIColor(hex: UD.cyan).cgColor); g.setLineWidth(10); g.stroke(CGRect(x: 8, y: 8, width: w - 16, height: h - 16)); g.setStrokeColor(UIColor(hex: UD.pink).cgColor); g.setLineWidth(4); g.stroke(CGRect(x: 30, y: 30, width: w - 60, height: h - 60)) }
            else { udFill(g, 0xc8923a, CGRect(x: 0, y: 0, width: w, height: h)); udFill(g, 0xf2c86a, CGRect(x: 0, y: 0, width: w, height: 14)); udFill(g, 0x8a5a1a, CGRect(x: 0, y: h - 14, width: w, height: 14)); g.setStrokeColor(UIColor(hex: 0x8a5a1a).cgColor); g.setLineWidth(10); g.stroke(CGRect(x: 6, y: 6, width: w - 12, height: h - 12)) }
            let ps = NSMutableParagraphStyle(); ps.alignment = .center
            ("⇅" as NSString).draw(in: CGRect(x: 0, y: 70, width: w, height: 120), withAttributes: [.font: UIFont.systemFont(ofSize: 96, weight: .black), .foregroundColor: UIColor(hex: night ? UD.cyan : 0x5a3a1a), .paragraphStyle: ps])
        } }
    }
    static func udWall(night: Bool, lit: Bool) -> UIImage {
        once("wall\(Place.upsideDown.rawValue)\(night).\(lit)") { image(256, 512) { g, w, h in
            if lit { udFill(g, 0, CGRect(x: 0, y: 0, width: w, height: h)); if night { for k in 0..<8 { udFill(g, k % 2 == 0 ? UD.cyan : UD.pink, CGRect(x: 20, y: 40 + CGFloat(k) * 56, width: w - 40, height: 6)) } }; return }
            udFill(g, night ? 0x0a0e24 : 0xe8d2a8, CGRect(x: 0, y: 0, width: w, height: h))
            g.setStrokeColor(UIColor(hex: night ? UD.violet : 0xb8862a).cgColor); g.setLineWidth(10); g.stroke(CGRect(x: 10, y: 10, width: w - 20, height: h - 20))
            for k in 0..<8 { udFill(g, night ? 0x1a2450 : 0xc8a878, CGRect(x: 20, y: 40 + CGFloat(k) * 56, width: w - 40, height: 6)) }
        } }
    }
    /// The gravity gate's face: two arrows chasing each other round.
    static let gravityGate: UIImage = image(512, 512, opaque: false) { g, w, h in
        g.setLineCap(.round)
        for (k, hex) in [UD.cyan, UD.pink].enumerated() {
            let a0 = CGFloat(k) * .pi + 0.3, a1 = a0 + .pi - 0.6
            g.setStrokeColor(UIColor(hex: hex).cgColor); g.setLineWidth(26)
            g.addArc(center: CGPoint(x: 256, y: 256), radius: 180, startAngle: a0, endAngle: a1, clockwise: false); g.strokePath()
            let tip = CGPoint(x: 256 + cos(a1) * 180, y: 256 + sin(a1) * 180), dir = a1 + .pi / 2
            g.setFillColor(UIColor(hex: hex).cgColor); g.move(to: CGPoint(x: tip.x + cos(dir) * 46, y: tip.y + sin(dir) * 46)); g.addLine(to: CGPoint(x: tip.x + cos(dir + 2.3) * 40, y: tip.y + sin(dir + 2.3) * 40)); g.addLine(to: CGPoint(x: tip.x + cos(dir - 2.3) * 40, y: tip.y + sin(dir - 2.3) * 40)); g.closePath(); g.fillPath()
        }
        let ps = NSMutableParagraphStyle(); ps.alignment = .center
        ("GRAVITY" as NSString).draw(in: CGRect(x: 0, y: 228, width: w, height: 60), withAttributes: [.font: UIFont.systemFont(ofSize: 46, weight: .black), .foregroundColor: UIColor.white, .paragraphStyle: ps])
    }
}
