// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Line City: a city drawn, not built - black lines on white paper and nothing else. Buildings are white blocks outlined in ink with
// their windows drawn on; the sky is the paper itself with a few clouds and a sun sketched in; whatever is in his way is drawn flat,
// like a page of a sketchbook come to life. Everything is lit flat (no shading), and the camera drains the colour out of him too.

extension Art {
    enum LN { static let paper: UInt32 = 0xf6f4ee, ink: UInt32 = 0x161616, grey: UInt32 = 0xc8c6c0 }

    /// A wobbly ink line through the points, as if drawn by hand.
    static func inkLine(_ g: CGContext, _ pts: [CGPoint], width: CGFloat, seed: UInt64, close: Bool = false) {
        guard pts.count > 1 else { return }
        var d = PaintDice(seed)
        g.setStrokeColor(UIColor(hex: LN.ink).cgColor); g.setLineWidth(width); g.setLineCap(.round); g.setLineJoin(.round)
        g.move(to: pts[0])
        for i in 1..<pts.count + (close ? 1 : 0) {
            let a = pts[i - 1], b = pts[i % pts.count], m = CGPoint(x: (a.x + b.x) / 2 + d.r(-1.5, 1.5), y: (a.y + b.y) / 2 + d.r(-1.5, 1.5))
            g.addQuadCurve(to: b, control: m)
        }
        g.strokePath()
    }
    static func inkRect(_ g: CGContext, _ r: CGRect, width: CGFloat, seed: UInt64) {
        inkLine(g, [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)], width: width, seed: seed, close: true)
    }
    static func inkCircle(_ g: CGContext, _ c: CGPoint, _ r: CGFloat, width: CGFloat, seed: UInt64) {
        inkLine(g, (0..<24).map { k in let a = CGFloat(k) / 24 * 2 * .pi; return CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r) }, width: width, seed: seed, close: true)
    }
    private static func paper(_ g: CGContext, _ w: CGFloat, _ h: CGFloat, seed: UInt64) {
        g.setFillColor(UIColor(hex: LN.paper).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        var d = PaintDice(seed)
        for _ in 0..<Int(w * h / 900) { g.setFillColor(UIColor(white: d.next() < 0.5 ? 0 : 1, alpha: 0.025).cgColor); g.fill(CGRect(x: d.next() * w, y: d.next() * h, width: d.r(1, 3), height: d.r(1, 3))) }      // its grain
    }

    /// The sky: the paper, with a sun and some clouds sketched ahead of him (he runs towards 170 degrees round), birds, and more clouds
    /// all the way round.
    static func lineSky() -> UIImage {
        once("linesky") { image(2048, 1024) { g, w, h in
            paper(g, w, h, seed: 3)
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            var d = PaintDice(12)
            let sun = at(158, 26)
            inkCircle(g, sun, 26, width: 3, seed: 1)
            for k in 0..<12 { let a = CGFloat(k) / 12 * 2 * .pi; inkLine(g, [CGPoint(x: sun.x + cos(a) * 34, y: sun.y + sin(a) * 34), CGPoint(x: sun.x + cos(a) * 46, y: sun.y + sin(a) * 46)], width: 2.5, seed: UInt64(k)) }
            for k in 0..<26 {                                                // clouds: a row of bumps on a flat bottom
                let lon = k < 6 ? 150 + CGFloat(k) * 8 + d.r(-3, 3) : d.r(0, 360), el = d.r(10, 34), c = at(lon, el), s = d.r(16, 30)
                var pts: [CGPoint] = [CGPoint(x: c.x - s * 2.2, y: c.y)]
                for b in 0..<4 { let x = c.x - s * 2.2 + CGFloat(b) * s * 1.1 + s * 0.55; pts.append(CGPoint(x: x - s * 0.5, y: c.y - s * (b % 2 == 0 ? 0.7 : 1.0))); pts.append(CGPoint(x: x + s * 0.5, y: c.y - s * (b % 2 == 0 ? 0.7 : 1.0))) }
                pts.append(CGPoint(x: c.x + s * 2.2, y: c.y))
                inkLine(g, pts, width: 2.5, seed: UInt64(k + 40), close: true)
            }
            for k in 0..<14 { let c = at(150 + d.r(0, 50), d.r(14, 34)); inkLine(g, [CGPoint(x: c.x - 7, y: c.y - 4), CGPoint(x: c.x, y: c.y + 1), CGPoint(x: c.x + 7, y: c.y - 4)], width: 2, seed: UInt64(k + 90)) }      // birds
        } }
    }
    static func lineLight() -> UIImage {
        once("linelight") { image(128, 64) { g, w, h in g.setFillColor(UIColor(hex: 0xebebe8).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) } }      // RGB, not grey: a grey picture comes out with one channel, which the lighting cannot use
    }

    /// A building's face: paper, outlined, its windows drawn in. Three kinds: a grid of windows, bands, and tall narrow ones.
    static func lineFacade(_ v: Int) -> UIImage {
        once("facade\(Place.lineCity.rawValue).\(v).false") { image(512, 512) { g, w, h in
            paper(g, w, h, seed: UInt64(v))
            inkRect(g, CGRect(x: 3, y: 3, width: w - 6, height: h - 6), width: 6, seed: UInt64(v))
            var d = PaintDice(UInt64(50 + v))
            switch v % 3 {
            case 0: for r in 0..<4 { for c in 0..<4 { let rr = CGRect(x: CGFloat(c) * 128 + 34, y: CGFloat(r) * 128 + 30, width: 60, height: 70); inkRect(g, rr, width: 4, seed: UInt64(r * 4 + c)); if d.next() < 0.35 { inkLine(g, [CGPoint(x: rr.midX, y: rr.minY), CGPoint(x: rr.midX, y: rr.maxY)], width: 3, seed: 7) } } }
            case 1: for r in 0..<5 { let y = CGFloat(r) * 102 + 36; inkLine(g, [CGPoint(x: 20, y: y), CGPoint(x: w - 20, y: y)], width: 4, seed: UInt64(r)); inkLine(g, [CGPoint(x: 20, y: y + 40), CGPoint(x: w - 20, y: y + 40)], width: 4, seed: UInt64(r + 9)); for c in 0..<8 { inkLine(g, [CGPoint(x: 20 + CGFloat(c) * 67, y: y), CGPoint(x: 20 + CGFloat(c) * 67, y: y + 40)], width: 2.5, seed: UInt64(c)) } }
            default: for c in 0..<6 { let rr = CGRect(x: CGFloat(c) * 84 + 24, y: 30, width: 36, height: h - 60); inkRect(g, rr, width: 4, seed: UInt64(c)); for k in 1..<6 { inkLine(g, [CGPoint(x: rr.minX, y: rr.minY + CGFloat(k) * rr.height / 6), CGPoint(x: rr.maxX, y: rr.minY + CGFloat(k) * rr.height / 6)], width: 2, seed: UInt64(k)) } }
            }
        } }
    }
    /// The skyline: building outlines and the outline of a far range of hills, black on clear.
    static func lineHorizon() -> UIImage {
        once("horizon\(Place.lineCity.rawValue).false") { image(2048, 256, opaque: false) { g, w, h in
            var d = PaintDice(77), hill: [CGPoint] = [], x: CGFloat = 0
            while x <= w { hill.append(CGPoint(x: x, y: h - 70 - 40 * sin(x / 210) - 20 * sin(x / 77 + 1))); x += 30 }
            inkLine(g, hill, width: 2.5, seed: 5)
            x = 0
            var top: [CGPoint] = [CGPoint(x: 0, y: h)]
            while x < w {
                let bw = d.r(20, 60), bh = d.next() < 0.25 ? d.r(90, 170) : d.r(30, 80)
                top += [CGPoint(x: x, y: h - bh), CGPoint(x: x + bw, y: h - bh)]
                for c in 0..<Int(bw / 12) { for r in 0..<Int(bh / 16) where d.next() < 0.45 { g.setStrokeColor(UIColor(hex: LN.ink).cgColor); g.setLineWidth(1.4); g.stroke(CGRect(x: x + 4 + CGFloat(c) * 12, y: h - bh + 6 + CGFloat(r) * 16, width: 5, height: 7)) } }
                x += bw
                top.append(CGPoint(x: x, y: h - d.r(0, 20)))
            }
            g.setFillColor(UIColor(hex: LN.paper).cgColor)                 // white inside the outline, so the hills behind are hidden
            g.move(to: top[0]); for p in top.dropFirst() { g.addLine(to: p) }; g.addLine(to: CGPoint(x: w, y: h)); g.closePath(); g.fillPath()
            inkLine(g, top, width: 3, seed: 9)
        } }
    }
    /// The roof he runs on: paper, the lanes ruled in ink.
    static func lineDeck() -> UIImage {
        once("deck\(Place.lineCity.rawValue)") { image(1024, 1024) { g, w, h in
            paper(g, w, h, seed: 8)
            for u in [0.383, 0.617] as [CGFloat] { var y: CGFloat = 0; while y < h { inkLine(g, [CGPoint(x: u * w, y: y + 20), CGPoint(x: u * w, y: y + 180)], width: 7, seed: UInt64(y)); y += 256 } }
            for u in [0.118, 0.882] as [CGFloat] { inkLine(g, [CGPoint(x: u * w, y: 0), CGPoint(x: u * w, y: h)], width: 9, seed: 3) }
            var d = PaintDice(2)
            for _ in 0..<40 { let p = CGPoint(x: d.next() * w, y: d.next() * h); inkLine(g, [p, CGPoint(x: p.x + 14, y: p.y + 6)], width: 1.5, seed: 4) }      // a few marks of the pen
        } }
    }
    /// The ground far below: paper, streets drawn as lines.
    static let lineGround: UIImage = image(512, 512) { g, w, h in
        paper(g, w, h, seed: 21)
        for k in 0...4 { let p = CGFloat(k) * w / 4; inkLine(g, [CGPoint(x: p, y: 0), CGPoint(x: p, y: h)], width: 3, seed: UInt64(k)); inkLine(g, [CGPoint(x: 0, y: p), CGPoint(x: w, y: p)], width: 3, seed: UInt64(k + 5)) }
    }
    /// The box he hurdles: a square with a cross in it.
    static func lineCrate() -> UIImage {
        once("crate\(Place.lineCity.rawValue)") { image(256, 256) { g, w, h in
            paper(g, w, h, seed: 30); inkRect(g, CGRect(x: 6, y: 6, width: w - 12, height: h - 12), width: 9, seed: 1)
            inkLine(g, [CGPoint(x: 20, y: 20), CGPoint(x: w - 20, y: h - 20)], width: 6, seed: 2); inkLine(g, [CGPoint(x: w - 20, y: 20), CGPoint(x: 20, y: h - 20)], width: 6, seed: 3)
        } }
    }
    /// The block he goes round: a panel, outlined, hatched.
    static func lineWall() -> UIImage {
        once("wall\(Place.lineCity.rawValue).false") { image(256, 512) { g, w, h in
            paper(g, w, h, seed: 31); inkRect(g, CGRect(x: 6, y: 6, width: w - 12, height: h - 12), width: 10, seed: 1)
            var k: CGFloat = -h
            while k < w { inkLine(g, [CGPoint(x: k, y: h - 14), CGPoint(x: k + h * 0.6, y: h * 0.4)], width: 3, seed: UInt64(k + 600)); k += 26 }
        } }
    }
    /// Drawings to stand flat in the world: a lollipop tree, a lamp-post, a stick-figure sign, a drone, a scribble, a pencil.
    static func lineCut(_ kind: String) -> UIImage {
        once("linecut." + kind) { image(256, 256, opaque: false) { g, w, h in
            g.setFillColor(UIColor(hex: LN.paper).cgColor)
            switch kind {
            case "tree": g.fillEllipse(in: CGRect(x: 48, y: 16, width: 160, height: 150)); inkCircle(g, CGPoint(x: 128, y: 92), 76, width: 6, seed: 1); inkLine(g, [CGPoint(x: 128, y: 168), CGPoint(x: 128, y: 250)], width: 8, seed: 2)
                inkLine(g, [CGPoint(x: 100, y: 80), CGPoint(x: 120, y: 100)], width: 3, seed: 3); inkLine(g, [CGPoint(x: 150, y: 60), CGPoint(x: 160, y: 84)], width: 3, seed: 4)
            case "lamp": inkLine(g, [CGPoint(x: 128, y: 250), CGPoint(x: 128, y: 40), CGPoint(x: 170, y: 30)], width: 7, seed: 1); g.fill(CGRect(x: 158, y: 30, width: 34, height: 26)); inkRect(g, CGRect(x: 158, y: 30, width: 34, height: 26), width: 5, seed: 2)
            case "sign": g.fill(CGRect(x: 40, y: 20, width: 176, height: 150)); inkRect(g, CGRect(x: 40, y: 20, width: 176, height: 150), width: 6, seed: 1); inkLine(g, [CGPoint(x: 128, y: 170), CGPoint(x: 128, y: 250)], width: 7, seed: 2)
                inkCircle(g, CGPoint(x: 128, y: 55), 16, width: 5, seed: 3); inkLine(g, [CGPoint(x: 128, y: 71), CGPoint(x: 128, y: 115), CGPoint(x: 104, y: 150)], width: 5, seed: 4); inkLine(g, [CGPoint(x: 128, y: 115), CGPoint(x: 156, y: 148)], width: 5, seed: 5); inkLine(g, [CGPoint(x: 100, y: 88), CGPoint(x: 128, y: 82), CGPoint(x: 160, y: 72)], width: 5, seed: 6)      // a little man running
            case "drone": g.fill(CGRect(x: 78, y: 104, width: 100, height: 48)); inkRect(g, CGRect(x: 78, y: 104, width: 100, height: 48), width: 6, seed: 1)
                for s in [-1.0, 1.0] as [CGFloat] { inkLine(g, [CGPoint(x: 128 + s * 50, y: 110), CGPoint(x: 128 + s * 76, y: 86)], width: 5, seed: 2); inkLine(g, [CGPoint(x: 128 + s * 76 - 34, y: 80), CGPoint(x: 128 + s * 76 + 34, y: 80)], width: 5, seed: 3) }
                inkCircle(g, CGPoint(x: 128, y: 128), 8, width: 4, seed: 4)
            case "scribble": var d = PaintDice(5); var pts: [CGPoint] = []; for k in 0..<40 { let a = CGFloat(k) * 0.9, r = 40 + 50 * d.next(); pts.append(CGPoint(x: 128 + cos(a) * r, y: 128 + sin(a) * r)) }
                g.setFillColor(UIColor(hex: LN.ink).cgColor); g.fillEllipse(in: CGRect(x: 70, y: 70, width: 116, height: 116)); inkLine(g, pts, width: 6, seed: 6)
            case "tower": g.fill(CGRect(x: 92, y: 20, width: 72, height: 236)); inkRect(g, CGRect(x: 92, y: 20, width: 72, height: 236), width: 5, seed: 1); inkLine(g, [CGPoint(x: 128, y: 20), CGPoint(x: 128, y: 2)], width: 4, seed: 2)
                for r in 0..<10 { for c in 0..<3 { g.setStrokeColor(UIColor(hex: LN.ink).cgColor); g.setLineWidth(2.5); g.stroke(CGRect(x: 100 + CGFloat(c) * 20, y: 34 + CGFloat(r) * 21, width: 12, height: 13)) } }
            case "mountain": let pts = [CGPoint(x: 4, y: 250), CGPoint(x: 90, y: 60), CGPoint(x: 130, y: 110), CGPoint(x: 176, y: 30), CGPoint(x: 252, y: 250)]
                g.move(to: pts[0]); for q in pts.dropFirst() { g.addLine(to: q) }; g.closePath(); g.fillPath(); inkLine(g, pts, width: 5, seed: 1)
                inkLine(g, [CGPoint(x: 150, y: 70), CGPoint(x: 176, y: 30), CGPoint(x: 200, y: 75)], width: 3, seed: 2)      // the snow line
            default: break
            }
        } }
    }
}
