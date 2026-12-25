// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import UIKit

// THE LAST RUN's own world (his wish, 2026-10-20: "a new world at the end of the list, with all the past worlds' elements"). Everything
// in it is made of the worlds before it: its sky is the end of the world - violet going to gold, a great golden portal on the horizon - with
// a window into every other world floating in it (each one's postcard, cut into a shard of glass); the roofs, the ground, the crates and
// the walls are patchworks of the worlds' own, joined with gold; its towers wear one world's face after another; and the streets either
// side are built district by district by every world's own builder (Scenery.lastWorld). Played as the Last Run (LastRun.swift).

extension Art {
    /// The worlds whose faces its own blocks wear, in turn.
    static let lastFaces: [Place] = [.comic, .blueprint, .inkWash, .glass, .ukiyoe, .moon, .song, .lineCity]

    static func lastRunSky() -> UIImage {
        once("lrsky") { image(2048, 1024) { g, w, h in
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            let cols = [0x05020f, 0x1a0838, 0x4a1478, 0x9a2a8a, 0xff8a3a, 0xfff0b0].map { UIColor(hex: $0).cgColor } as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.25, 0.55, 0.8, 0.95, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h / 2), options: []) }
            let below = [0xfff0b0, 0x8a2a7a, 0x12062a].map { UIColor(hex: $0).cgColor } as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: below, locations: [0, 0.2, 1]) { g.drawLinearGradient(gr, start: CGPoint(x: 0, y: h / 2), end: CGPoint(x: 0, y: h), options: []) }
            var d = PaintDice(2026)
            for _ in 0..<900 {                                              // stars, thick overhead and thinning to the horizon
                let p = at(d.r(0, 360), 90 - pow(d.r(0, 1), 1.6) * 80), r = d.r(0.6, 2.2)
                g.setFillColor(UIColor(white: 1, alpha: d.r(0.3, 1)).cgColor); g.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            }
            for k in 0..<5 {                                                // nebulae
                let c = at(d.r(0, 360), d.r(25, 70)), rr = d.r(120, 260)
                let neb = [UIColor(hex: [0xff5ad0, 0x5a8aff, 0xffb84a, 0x8a5cff, 0x3affd0][k], alpha: 0.28).cgColor, UIColor(hex: 0x000000, alpha: 0).cgColor] as CFArray
                if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: neb, locations: [0, 1]) { g.drawRadialGradient(gr, startCenter: c, startRadius: 0, endCenter: c, endRadius: rr, options: []) }
            }
            // the portal on the horizon straight ahead: a ring of gold with light pouring out of it
            let o = at(180, 6)
            let glow = [UIColor(hex: 0xfff4c8, alpha: 0.95).cgColor, UIColor(hex: 0xffb84a, alpha: 0.5).cgColor, UIColor(hex: 0xff6ab0, alpha: 0).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glow, locations: [0, 0.35, 1]) { g.drawRadialGradient(gr, startCenter: o, startRadius: 0, endCenter: o, endRadius: 300, options: []) }
            g.setStrokeColor(UIColor(hex: 0xffd23f).cgColor); g.setLineWidth(9); g.strokeEllipse(in: CGRect(x: o.x - 120, y: o.y - 120, width: 240, height: 240))
            g.setStrokeColor(UIColor(hex: 0xfff4c8).cgColor); g.setLineWidth(3); g.strokeEllipse(in: CGRect(x: o.x - 104, y: o.y - 104, width: 208, height: 208))
            for k in 0..<36 { let a = CGFloat(k) / 36 * 2 * .pi; g.move(to: CGPoint(x: o.x + cos(a) * 128, y: o.y + sin(a) * 128)); g.addLine(to: CGPoint(x: o.x + cos(a) * (150 + CGFloat(k % 3) * 40), y: o.y + sin(a) * (150 + CGFloat(k % 3) * 40))) }
            g.setStrokeColor(UIColor(hex: 0xffd23f, alpha: 0.6).cgColor); g.setLineWidth(2); g.strokePath()
            // a window into every other world, floating in the sky: its postcard cut into a shard of glass, rimmed in gold
            let worlds = Theme.all.indices.filter { $0 != Place.lastRun.rawValue }
            for (k, i) in worlds.enumerated() {
                guard let card = CityCards.image(i) else { continue }
                let lon = (CGFloat(k) / CGFloat(worlds.count) * 360 + 8 + d.r(-6, 6)).truncatingRemainder(dividingBy: 360)
                if abs(lon - 180) < 22 { continue }                         // (the portal's own patch of sky)
                let c = at(lon, d.r(18, 58)), s = d.r(70, 110)
                var pts: [CGPoint] = []
                for j in 0..<5 { let a = CGFloat(j) / 5 * 2 * .pi + d.r(-0.3, 0.3); let rr = s * d.r(0.75, 1.15); pts.append(CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr * 0.8)) }
                let shard = UIBezierPath(); shard.move(to: pts[0]); for p in pts.dropFirst() { shard.addLine(to: p) }; shard.close()
                g.saveGState(); shard.addClip()
                card.draw(in: CGRect(x: c.x - s * 1.3, y: c.y - s, width: s * 2.6, height: s * 2))
                g.restoreGState()
                g.setStrokeColor(UIColor(hex: 0xffd23f, alpha: 0.9).cgColor); g.setLineWidth(3); g.addPath(shard.cgPath); g.strokePath()
                g.setStrokeColor(UIColor(white: 1, alpha: 0.35).cgColor); g.setLineWidth(1); g.addPath(shard.cgPath); g.strokePath()
            }
        } }
    }
    static func lastRunLight() -> UIImage {
        once("lrlight") { image(128, 64) { g, w, h in
            let cols = [UIColor(hex: 0xd8c0ff).cgColor, UIColor(hex: 0xffe2a8).cgColor, UIColor(hex: 0x4a2a6a).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.5, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h), options: []) }
        } }
    }
    /// Pictures side by side in a grid, each a cell, the joins in gold: a patchwork of the worlds.
    private static func patchwork(_ key: String, _ w: Int, _ h: Int, cols: Int, rows: Int, _ pics: [UIImage?], grout: CGFloat = 6) -> UIImage {
        once(key) { image(w, h) { g, W, H in
            g.setFillColor(UIColor(hex: 0x2a1840).cgColor); g.fill(CGRect(x: 0, y: 0, width: W, height: H))
            let cw = W / CGFloat(cols), ch = H / CGFloat(rows)
            for j in 0..<rows { for i in 0..<cols {
                let k = (j * cols + i) % max(1, pics.count)
                if let p = pics[k] { p.draw(in: CGRect(x: CGFloat(i) * cw, y: CGFloat(j) * ch, width: cw, height: ch)) }
            } }
            g.setStrokeColor(UIColor(hex: 0xffd23f).cgColor); g.setLineWidth(grout)
            for i in 0...cols { g.move(to: CGPoint(x: CGFloat(i) * cw, y: 0)); g.addLine(to: CGPoint(x: CGFloat(i) * cw, y: H)) }
            for j in 0...rows { g.move(to: CGPoint(x: 0, y: CGFloat(j) * ch)); g.addLine(to: CGPoint(x: W, y: CGFloat(j) * ch)) }
            g.strokePath()
        } }
    }
    /// The roof underfoot: four worlds' roofs, one in each quarter.
    static func lastRunDeck() -> UIImage { patchwork("deck\(Place.lastRun.rawValue)", 512, 512, cols: 2, rows: 2, [comicDeck(), inkDeck(), blueprintDeck(), glassDeck()], grout: 8) }
    static var lastRunGround: UIImage { patchwork("lrground", 512, 512, cols: 2, rows: 2, [comicGround, inkGround, blueprintGround, moonGround], grout: 4) }
    static func lastRunCrate() -> UIImage { patchwork("crate\(Place.lastRun.rawValue)", 256, 256, cols: 2, rows: 2, [comicCrate(), ukCrate(), blueprintCrate(), glassCrate()], grout: 6) }
    static func lastRunWall(lit: Bool) -> UIImage {
        if lit { return blank }
        return patchwork("wall\(Place.lastRun.rawValue).false", 256, 256, cols: 2, rows: 1, [comicWall(lit: false), inkWall()], grout: 5)
    }
    /// The skyline far off: four worlds' skylines, a stretch of each.
    static func lastRunHorizon(lit: Bool) -> UIImage {
        if lit { return clearPixel }
        return once("horizon\(Place.lastRun.rawValue)") { image(2048, 256, opaque: false) { g, w, h in
            let parts: [UIImage] = [comicHorizon(lit: false), blueprintHorizon(), inkHorizon(), ukHorizon(), silhouetteHorizon(), glassHorizon(lit: false)]
            let seg = w / CGFloat(parts.count)
            for (k, p) in parts.enumerated() {
                g.saveGState(); g.clip(to: CGRect(x: CGFloat(k) * seg, y: 0, width: seg, height: h))
                p.draw(in: CGRect(x: -CGFloat(k) * seg * 0.5, y: 0, width: w, height: h))      // a different stretch of each
                g.restoreGState()
            }
        } }
    }
    /// Its own blocks: one world's face after another.
    static func lastRunFacade(_ v: Int, lit: Bool) -> UIImage? { worldFacade(lastFaces[abs(v) % lastFaces.count], v, lit: lit) }
}
