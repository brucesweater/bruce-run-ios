// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Moon Base: the course runs over the modules of a base on the Moon. The sky is black and thick with stars, the Earth hangs blue and
// white straight ahead, the Sun is a hard white disc, and everything is lit by it alone - bright faces, black shadows. The ground is
// grey dust pocked with craters. And it is the Moon: he is lighter here, and jumps higher and further (Runner, World.lowGravity).

extension Art {
    enum MN { static let white: UInt32 = 0xe6e8ec, seam: UInt32 = 0xa8acb4, grey: UInt32 = 0x8a8e96, dust: UInt32 = 0x8a8a8c, hazard: UInt32 = 0xf2b01a, cyan: UInt32 = 0x3ad8ff }
    private static func mnFill(_ g: CGContext, _ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }
    private static func mnText(_ s: String, _ r: CGRect, _ size: CGFloat, _ hex: UInt32) {
        let ps = NSMutableParagraphStyle(); ps.alignment = .center
        (s as NSString).draw(in: r, withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: size, weight: .heavy), .foregroundColor: UIColor(hex: hex), .paragraphStyle: ps])
    }
    private static func hazard(_ g: CGContext, _ r: CGRect) {
        mnFill(g, 0x1a1a1c, r); g.saveGState(); g.clip(to: r); g.setFillColor(UIColor(hex: MN.hazard).cgColor)
        var x = r.minX - r.height; while x < r.maxX { g.move(to: CGPoint(x: x, y: r.maxY)); g.addLine(to: CGPoint(x: x + r.height, y: r.minY)); g.addLine(to: CGPoint(x: x + r.height + 14, y: r.minY)); g.addLine(to: CGPoint(x: x + 14, y: r.maxY)); g.closePath(); g.fillPath(); x += 28 }
        g.restoreGState()
    }

    /// The Earth as it hangs over the Moon: oceans, the land in greens and browns, clouds, and night across one side of it.
    static func earthDisc(_ g: CGContext, _ c: CGPoint, _ r: CGFloat) {
        g.saveGState(); g.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)); g.clip()
        let sea = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0x4a9ae8).cgColor, UIColor(hex: 0x1a4aa8).cgColor] as CFArray, locations: [0, 1])!
        g.drawRadialGradient(sea, startCenter: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.3), startRadius: 0, endCenter: c, endRadius: r, options: [])
        let step = max(1, r / 40)
        var y = c.y - r; while y < c.y + r { var x = c.x - r; while x < c.x + r {
            let n = vnoise(x / r * 2.4, y / r * 2.4, 3) + 0.5 * vnoise(x / r * 6, y / r * 6, 4)
            if n > 0.78 { g.setFillColor(UIColor(hex: n > 0.95 ? 0xb89a6a : 0x4a8a4a).cgColor); g.fill(CGRect(x: x, y: y, width: step + 0.5, height: step + 0.5)) }
            let cl = vnoise(x / r * 4 + 9, y / r * 1.6, 7)
            if cl > 0.62 { g.setFillColor(UIColor(white: 1, alpha: min(0.9, (cl - 0.62) * 3)).cgColor); g.fill(CGRect(x: x, y: y, width: step + 0.5, height: step + 0.5)) }
            x += step } ; y += step }
        let night = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: 0.85).cgColor] as CFArray, locations: [0.45, 0.8])!
        g.drawLinearGradient(night, start: CGPoint(x: c.x - r, y: c.y), end: CGPoint(x: c.x + r, y: c.y), options: [])
        g.restoreGState()
        g.setStrokeColor(UIColor(hex: 0x8ac8ff, alpha: 0.6).cgColor); g.setLineWidth(max(2, r * 0.05)); g.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }
    /// The sky: black, the stars thick, the Milky Way across it, the Sun, and the Earth ahead.
    static func moonSky() -> UIImage {
        once("moonsky") { image(2048, 1024) { g, w, h in
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            mnFill(g, 0x02030a, CGRect(x: 0, y: 0, width: w, height: h))
            var d = PaintDice(27)
            for _ in 0..<1400 {                                              // the Milky Way: a band of faint light across the sky
                let t = d.next(), x = t * w, y = h * (0.18 + 0.2 * sin(t * 6.283)) + d.r(-60, 60)
                g.setFillColor(UIColor(hex: d.next() < 0.5 ? 0x6a5a9a : 0x9aa8d8, alpha: 0.05).cgColor); g.fillEllipse(in: CGRect(x: x, y: y, width: d.r(10, 40), height: d.r(6, 24)))
            }
            for _ in 0..<2600 { let p = CGPoint(x: d.next() * w, y: d.next() * h * 0.5), s = d.next() < 0.06 ? 2.6 : d.r(0.8, 1.7); g.setFillColor(UIColor(white: 1, alpha: d.r(0.35, 1)).cgColor); g.fillEllipse(in: CGRect(x: p.x, y: p.y, width: s, height: s)) }
            let sun = at(118, 34)
            for (r, a) in [(60, 0.05), (36, 0.12), (22, 0.3)] as [(CGFloat, CGFloat)] { g.setFillColor(UIColor(white: 1, alpha: a).cgColor); g.fillEllipse(in: CGRect(x: sun.x - r, y: sun.y - r, width: r * 2, height: r * 2)) }
            g.setFillColor(UIColor.white.cgColor); g.fillEllipse(in: CGRect(x: sun.x - 14, y: sun.y - 14, width: 28, height: 28))
            earthDisc(g, at(170, 22), 66)
            let ground = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0x5a5a5e).cgColor, UIColor(hex: 0x2a2a2e).cgColor] as CFArray, locations: [0, 1])!
            g.drawLinearGradient(ground, start: CGPoint(x: 0, y: h / 2), end: CGPoint(x: 0, y: h), options: [])
        } }
    }
    static func moonLight() -> UIImage { once("moonlight") { image(128, 64) { g, w, h in g.setFillColor(UIColor(hex: 0x6a6e7a).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) } } }

    /// The base's walls: white panels with portholes and a hazard band, a wall of solar cells, and grey plating with pipes.
    static func moonFacade(_ v: Int, lit: Bool) -> UIImage {
        once("facade\(Place.moon.rawValue).\(v).\(lit)") { image(512, 512) { g, w, h in
            mnFill(g, lit ? 0x000000 : [MN.white, 0x1a2a4a, MN.grey][v % 3], CGRect(x: 0, y: 0, width: w, height: h))
            switch v % 3 {
            case 0:
                if !lit { for k in 0...4 { mnFill(g, MN.seam, CGRect(x: 0, y: CGFloat(k) * 128, width: w, height: 3)); mnFill(g, MN.seam, CGRect(x: CGFloat(k) * 128, y: 0, width: 3, height: h)) } }
                for r in 0..<2 { for c in 0..<4 {
                    let rr = CGRect(x: 30 + CGFloat(c) * 128, y: 60 + CGFloat(r) * 190, width: 68, height: 68)
                    if lit { if (r + c) % 3 != 1 { g.setFillColor(UIColor(hex: 0xfff2c8).cgColor); g.fillEllipse(in: rr.insetBy(dx: 8, dy: 8)) } }
                    else { g.setFillColor(UIColor(hex: 0x5a5e66).cgColor); g.fillEllipse(in: rr); g.setFillColor(UIColor(hex: 0x14182a).cgColor); g.fillEllipse(in: rr.insetBy(dx: 8, dy: 8)) }
                } }
                if !lit { hazard(g, CGRect(x: 0, y: h - 52, width: w, height: 30)); mnText("BRUCE BASE 27", CGRect(x: 0, y: 440, width: w, height: 30), 22, 0x3a3e48) }
            case 1:
                if !lit { for r in 0..<8 { for c in 0..<8 { mnFill(g, (r + c) % 2 == 0 ? 0x23365e : 0x1d2e52, CGRect(x: 8 + CGFloat(c) * 62, y: 8 + CGFloat(r) * 62, width: 58, height: 58)); mnFill(g, 0x4a6aa8, CGRect(x: 8 + CGFloat(c) * 62, y: 8 + CGFloat(r) * 62, width: 58, height: 3), 0.6) } } }
            default:
                if !lit { for k in 0..<5 { mnFill(g, 0x6a6e76, CGRect(x: 0, y: 40 + CGFloat(k) * 96, width: w, height: 18)); mnFill(g, 0xb8bcc4, CGRect(x: 0, y: 42 + CGFloat(k) * 96, width: w, height: 4)) }
                    for k in 0..<6 { mnFill(g, 0x5a5e66, CGRect(x: 20 + CGFloat(k) * 84, y: 0, width: 10, height: h)) } }
                for k in 0..<4 { let r = CGRect(x: 60 + CGFloat(k) * 110, y: 250, width: 60, height: 22); mnFill(g, lit ? 0x8ae8ff : 0x14182a, r) }
            }
        } }
    }
    /// The horizon: grey crater walls and mountains, domes of the base with their masts, lights blinking on them at night.
    static func moonHorizon(lit: Bool) -> UIImage {
        once("horizon\(Place.moon.rawValue).\(lit)") { image(2048, 256, opaque: false) { g, w, h in
            var d = PaintDice(61), x: CGFloat = 0, ridge: [CGPoint] = [CGPoint(x: 0, y: h)]
            if !lit {
                while x <= w { ridge.append(CGPoint(x: x, y: h - 70 - 46 * abs(sin(x / 230)) - 18 * sin(x / 53))); x += 16 }
                ridge.append(CGPoint(x: w, y: h)); g.move(to: ridge[0]); for p in ridge.dropFirst() { g.addLine(to: p) }; g.closePath(); g.setFillColor(UIColor(hex: 0x6a6a70).cgColor); g.fillPath()
                g.setStrokeColor(UIColor(hex: 0xb8b8bc).cgColor); g.setLineWidth(2); g.move(to: ridge[1]); for p in ridge.dropFirst(2).dropLast() { g.addLine(to: p) }; g.strokePath()      // the sunlit rim
            }
            x = 40
            while x < w {
                let r = d.r(18, 46)
                if lit { g.setFillColor(UIColor(hex: d.next() < 0.5 ? 0xff3a3a : 0xffffff).cgColor); g.fillEllipse(in: CGRect(x: x - 3, y: h - r - 64, width: 6, height: 6)) }
                else {
                    g.setFillColor(UIColor(hex: 0xc8ccd4).cgColor); g.addArc(center: CGPoint(x: x, y: h - 4), radius: r, startAngle: .pi, endAngle: 2 * .pi, clockwise: false); g.closePath(); g.fillPath()
                    mnFill(g, 0x9a9ea6, CGRect(x: x - 1.5, y: h - r - 62, width: 3, height: 60))
                }
                x += d.r(90, 220)
            }
        } }
    }
    /// The deck: steel plates with a tread, the lanes picked out in cyan lights, hazard stripes along the edges.
    static func moonDeck() -> UIImage {
        once("deck\(Place.moon.rawValue)") { image(1024, 1024) { g, w, h in
            mnFill(g, 0x7a7e86, CGRect(x: 0, y: 0, width: w, height: h))
            for r in 0..<32 { for c in 0..<32 where (r + c) % 2 == 0 { mnFill(g, 0x8a8e96, CGRect(x: CGFloat(c) * 32 + 8, y: CGFloat(r) * 32 + 12, width: 16, height: 5)) } }
            for k in 0...4 { mnFill(g, 0x5a5e66, CGRect(x: 0, y: CGFloat(k) * 256, width: w, height: 4)) }
            for u in [0.383, 0.617] as [CGFloat] { var y: CGFloat = 0; while y < h { mnFill(g, MN.cyan, CGRect(x: u * w - 6, y: y + 30, width: 12, height: 70)); y += 128 } }
            for u in [0.118, 0.882] as [CGFloat] { hazard(g, CGRect(x: u * w - 18, y: 0, width: 36, height: h)) }
        } }
    }
    /// Grey dust, pocked with craters large and small, as far as he can see.
    static let moonGround: UIImage = image(512, 512) { g, w, h in
        mnFill(g, MN.dust, CGRect(x: 0, y: 0, width: w, height: h))
        var d = PaintDice(13)
        for _ in 0..<3000 { g.setFillColor(UIColor(white: d.next() < 0.5 ? 0.42 : 0.62, alpha: 0.25).cgColor); g.fill(CGRect(x: d.next() * w, y: d.next() * h, width: 2, height: 2)) }
        for _ in 0..<26 {
            let r = d.next() < 0.2 ? d.r(30, 60) : d.r(6, 20), c = CGPoint(x: d.next() * w, y: d.next() * h)
            g.setFillColor(UIColor(white: 0.36, alpha: 0.7).cgColor); g.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            g.setFillColor(UIColor(white: 0.66, alpha: 0.8).cgColor); g.fillEllipse(in: CGRect(x: c.x - r * 0.9, y: c.y - r * 0.75, width: r * 1.8, height: r * 1.7))
            g.setFillColor(UIColor(white: 0.5, alpha: 1).cgColor); g.fillEllipse(in: CGRect(x: c.x - r * 0.8, y: c.y - r * 0.8, width: r * 1.6, height: r * 1.6))
        }
    }
    /// A supply crate: white, banded in orange, stencilled.
    static func moonCrate() -> UIImage {
        once("crate\(Place.moon.rawValue)") { image(256, 256) { g, w, h in
            mnFill(g, 0xeeeff2, CGRect(x: 0, y: 0, width: w, height: h)); mnFill(g, 0xf2701a, CGRect(x: 0, y: 30, width: w, height: 24)); mnFill(g, 0xf2701a, CGRect(x: 0, y: h - 54, width: w, height: 24))
            mnText("SUPPLY", CGRect(x: 0, y: 96, width: w, height: 40), 34, 0x2a2e38); mnText("O₂ · H₂O · B", CGRect(x: 0, y: 138, width: w, height: 30), 20, 0x5a5e68)
            g.setStrokeColor(UIColor(hex: 0x9a9ea6).cgColor); g.setLineWidth(8); g.stroke(CGRect(x: 4, y: 4, width: w - 8, height: h - 8))
        } }
    }
    /// The block he goes round: an airlock, its door ringed in hazard stripes, a lamp over it that burns red at night.
    static func moonWall(lit: Bool) -> UIImage {
        once("wall\(Place.moon.rawValue).\(lit)") { image(256, 512) { g, w, h in
            if lit { mnFill(g, 0, CGRect(x: 0, y: 0, width: w, height: h)); g.setFillColor(UIColor(hex: 0xff3a2a).cgColor); g.fillEllipse(in: CGRect(x: w / 2 - 18, y: 20, width: 36, height: 24)); return }
            mnFill(g, 0xc8ccd4, CGRect(x: 0, y: 0, width: w, height: h)); hazard(g, CGRect(x: 14, y: 70, width: w - 28, height: h - 90))
            mnFill(g, 0x8a8e96, CGRect(x: 34, y: 90, width: w - 68, height: h - 130))
            g.setFillColor(UIColor(hex: 0x14182a).cgColor); g.fillEllipse(in: CGRect(x: w / 2 - 40, y: 130, width: 80, height: 80)); g.setStrokeColor(UIColor(hex: 0x5a5e66).cgColor); g.setLineWidth(8); g.strokeEllipse(in: CGRect(x: w / 2 - 40, y: 130, width: 80, height: 80))
            mnText("AIRLOCK", CGRect(x: 0, y: 260, width: w, height: 40), 28, 0x2a2e38)
            g.setFillColor(UIColor(hex: 0x6a2a2a).cgColor); g.fillEllipse(in: CGRect(x: w / 2 - 18, y: 20, width: 36, height: 24))
        } }
    }
}
