// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Comic Pop City: a city printed in a comic book. The whole picture is printed (Post.swift): every edge inked in a thick black line,
// colour laid down in dots of red, yellow and blue on newsprint, shadows hatched. So everything here is painted the way a comic
// colourist would - flat, bright, primary: red brick, yellow walls, blue glass with a white glint across it, wooden water tanks on
// the roofs, a sunburst behind the sky. And the words: POW!, BOOM!, ZAP! burst out of the roofs, speech balloons come at him, the
// captions say MEANWHILE... The pictures are here; the shapes are in Scenery (comicWorld), World (its obstacles) and Game.

extension Art {
    enum CM {
        static let red: UInt32 = 0xe8202a, yellow: UInt32 = 0xffd21a, blue: UInt32 = 0x1a5fd8, sky: UInt32 = 0x8fd0ff, glass: UInt32 = 0x9ad4ff
        static let ink: UInt32 = 0x111114, paper: UInt32 = 0xfff8e8, white: UInt32 = 0xffffff
    }
    private static func cmFill(_ g: CGContext, _ hex: UInt32, _ r: CGRect) { g.setFillColor(UIColor(hex: hex).cgColor); g.fill(r) }
    private static func cmInk(_ g: CGContext, _ r: CGRect, _ lw: CGFloat) { g.setStrokeColor(UIColor(hex: CM.ink).cgColor); g.setLineWidth(lw); g.stroke(r.insetBy(dx: lw / 2, dy: lw / 2)) }
    /// The comic letterer's type: heavy, condensed, leaning forward.
    static func comicFont(_ size: CGFloat) -> UIFont { UIFont(name: "AvenirNextCondensed-HeavyItalic", size: size) ?? .systemFont(ofSize: size, weight: .black) }
    /// A word lettered the way the sound effects are: filled, inked round, with a hard shadow under it, centred on `c`.
    static func letter(_ g: CGContext, _ text: String, size: CGFloat, at c: CGPoint, fill: UInt32, tilt: CGFloat = -0.1, maxWidth: CGFloat = .infinity) {
        var size = size, font = comicFont(size)
        while (text as NSString).size(withAttributes: [.font: font]).width > maxWidth && size > 10 { size *= 0.92; font = comicFont(size) }
        let s = (text as NSString).size(withAttributes: [.font: font])
        g.saveGState(); g.translateBy(x: c.x, y: c.y); g.rotate(by: tilt)
        UIGraphicsPushContext(g)
        let at = CGPoint(x: -s.width / 2, y: -s.height / 2)
        (text as NSString).draw(at: CGPoint(x: at.x + size * 0.06, y: at.y + size * 0.07), withAttributes: [.font: font, .foregroundColor: UIColor(hex: CM.ink), .strokeColor: UIColor(hex: CM.ink), .strokeWidth: -12])
        (text as NSString).draw(at: at, withAttributes: [.font: font, .foregroundColor: UIColor(hex: fill), .strokeColor: UIColor(hex: CM.ink), .strokeWidth: -7])
        UIGraphicsPopContext(); g.restoreGState()
    }
    /// A starburst: `n` jagged points round `c`, between radii r0 and r1 (each point a little different).
    static func burstPath(_ c: CGPoint, _ r0: CGFloat, _ r1: CGFloat, n: Int, seed: UInt64, squash: CGFloat = 1) -> UIBezierPath {
        var d = PaintDice(seed); let p = UIBezierPath()
        for k in 0..<(n * 2) {
            let a = CGFloat(k) / CGFloat(n * 2) * 2 * .pi + d.r(-0.06, 0.06), r = k % 2 == 0 ? r1 * d.r(0.82, 1.0) : r0 * d.r(0.9, 1.05)
            let q = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r * squash)
            if k == 0 { p.move(to: q) } else { p.addLine(to: q) }
        }
        p.close(); return p
    }

    /// The sky: comic-book blue, deeper overhead, a sunburst of pale yellow rays fanning out behind the sun straight ahead, fat white
    /// clouds outlined in ink, gulls.
    static func comicSky() -> UIImage {
        once("cmsky") { image(2048, 1024) { g, w, h in
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            g.saveGState(); g.clip(to: CGRect(x: 0, y: 0, width: w, height: h / 2))
            let cols = [UIColor(hex: 0x2a7ee0).cgColor, UIColor(hex: 0x5aaaf2).cgColor, UIColor(hex: 0xb4e0ff).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.55, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h / 2), options: []) }
            let sun = at(180, 20)
            g.setFillColor(UIColor(hex: 0xfff4bc).cgColor)
            for k in 0..<16 {                                                // the rays
                let a0 = CGFloat(k) / 16 * 2 * .pi, a1 = a0 + .pi / 16
                g.move(to: sun); g.addLine(to: CGPoint(x: sun.x + cos(a0) * 120, y: sun.y + sin(a0) * 120)); g.addLine(to: CGPoint(x: sun.x + cos(a1) * 120, y: sun.y + sin(a1) * 120)); g.closePath()
            }
            g.fillPath()
            g.setFillColor(UIColor(hex: CM.yellow).cgColor); g.fillEllipse(in: CGRect(x: sun.x - 15, y: sun.y - 15, width: 30, height: 30))
            g.setStrokeColor(UIColor(hex: CM.ink).cgColor); g.setLineWidth(2.5); g.strokeEllipse(in: CGRect(x: sun.x - 15, y: sun.y - 15, width: 30, height: 30))
            var d = PaintDice(29)
            for _ in 0..<24 {                                                // the clouds: puffs inked round the outside only
                let c = at(d.r(0, 360), d.r(10, 40)), s = d.r(3.5, 7)
                let puffs: [CGRect] = (0..<6).map { k in let r = s * d.r(0.7, 1.1); return CGRect(x: c.x + (CGFloat(k) - 2.5) * s * 0.75 - r, y: c.y - r * (k % 2 == 0 ? 1.1 : 0.7) - r * 0.2, width: r * 2, height: r * 2) } + [CGRect(x: c.x - s * 2.4, y: c.y - s * 0.5, width: s * 4.8, height: s * 1.1)]
                g.setStrokeColor(UIColor(hex: CM.ink).cgColor); g.setLineWidth(2.5); for r in puffs { g.strokeEllipse(in: r) }
                g.setFillColor(UIColor.white.cgColor); for r in puffs { g.fillEllipse(in: r) }
            }
            g.setStrokeColor(UIColor(hex: CM.ink).cgColor); g.setLineWidth(1.5); g.setLineCap(.round)
            for _ in 0..<12 { let c = at(d.r(140, 230), d.r(12, 30)), s = d.r(3, 5); g.move(to: CGPoint(x: c.x - s, y: c.y - s * 0.5)); g.addQuadCurve(to: c, control: CGPoint(x: c.x - s * 0.5, y: c.y - s * 0.8)); g.addQuadCurve(to: CGPoint(x: c.x + s, y: c.y - s * 0.5), control: CGPoint(x: c.x + s * 0.5, y: c.y - s * 0.8)); g.strokePath() }
            g.restoreGState()
            cmFill(g, 0x6a7ab8, CGRect(x: 0, y: h / 2, width: w, height: h / 2))
        } }
    }
    static func comicLight() -> UIImage {
        once("cmlight") { image(128, 64) { g, w, h in
            let cols = [UIColor(hex: 0xd8ecff).cgColor, UIColor(hex: 0xfff4d8).cgColor, UIColor(hex: 0x8a8aa8).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.5, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h), options: []) }
        } }
    }

    /// A comic window: inked frame, sky-blue glass, a white glint slanting across it, a white sill.
    private static func comicWindow(_ g: CGContext, _ r: CGRect, glass: UInt32 = CM.glass, glint: Bool = true) {
        cmFill(g, glass, r)
        if glint {
            g.saveGState(); g.clip(to: r); g.setFillColor(UIColor.white.cgColor)
            for (o, wd) in [(0.25, 0.16), (0.52, 0.07)] as [(CGFloat, CGFloat)] {
                let x = r.minX + r.width * o
                g.move(to: CGPoint(x: x, y: r.maxY)); g.addLine(to: CGPoint(x: x + r.width * wd, y: r.maxY)); g.addLine(to: CGPoint(x: x + r.width * wd + r.height * 0.6, y: r.minY)); g.addLine(to: CGPoint(x: x + r.height * 0.6, y: r.minY)); g.closePath(); g.fillPath()
            }
            g.restoreGState()
        }
        cmInk(g, r.insetBy(dx: -2, dy: -2), 5)
    }
    /// A wall. 0: red brick, its windows four by four. 1: a yellow block, blue windows in pairs. 2: a glass tower, its panes
    /// inked in a grid, glints slanting right across it. Lit flat colour: the printing does the rest.
    static func comicFacade(_ v: Int) -> UIImage {
        once("facade\(Place.comic.rawValue).\(v)") { image(256, 256) { g, w, h in
            var d = PaintDice(UInt64(500 + v))
            switch v % 3 {
            case 0:
                cmFill(g, CM.red, CGRect(x: 0, y: 0, width: w, height: h))
                for _ in 0..<26 { cmFill(g, 0xa81820, CGRect(x: d.r(0, w), y: d.r(0, h), width: 14, height: 4)) }      // a brick here and there, as the artists draw them
                for r in 0..<4 { for c in 0..<4 {
                    let x = CGFloat(c) * 64, y = CGFloat(r) * 64
                    comicWindow(g, CGRect(x: x + 14, y: y + 10, width: 36, height: 38))
                    cmFill(g, CM.white, CGRect(x: x + 10, y: y + 50, width: 44, height: 6)); cmInk(g, CGRect(x: x + 10, y: y + 50, width: 44, height: 6), 2)
                } }
            case 1:
                cmFill(g, CM.yellow, CGRect(x: 0, y: 0, width: w, height: h))
                for r in 0..<4 {
                    let y = CGFloat(r) * 64
                    for c in 0..<2 { comicWindow(g, CGRect(x: CGFloat(c) * 128 + 18, y: y + 12, width: 92, height: 36), glass: CM.blue) }
                    cmFill(g, CM.ink, CGRect(x: 0, y: y + 58, width: w, height: 4))
                }
            default:
                cmFill(g, CM.glass, CGRect(x: 0, y: 0, width: w, height: h))
                g.saveGState(); g.setFillColor(UIColor.white.cgColor)
                for o in [-0.2, 0.35, 0.5] as [CGFloat] { let x = o * w, wd: CGFloat = o == 0.5 ? 14 : 44; g.move(to: CGPoint(x: x, y: h)); g.addLine(to: CGPoint(x: x + wd, y: h)); g.addLine(to: CGPoint(x: x + wd + h * 0.7, y: 0)); g.addLine(to: CGPoint(x: x + h * 0.7, y: 0)); g.closePath(); g.fillPath() }
                g.restoreGState()
                g.setFillColor(UIColor(hex: CM.ink).cgColor)
                for k in 0...4 { g.fill(CGRect(x: CGFloat(k) * 64 - 2.5, y: 0, width: 5, height: h)); g.fill(CGRect(x: 0, y: CGFloat(k) * 64 - 2.5, width: w, height: 5)) }
            }
        } }
    }
    /// The course's own sides: cream plaster, a black line at each floor, a few windows - plainer than the towers, so he reads against them.
    static func comicSlab() -> UIImage {
        once("cmslab") { image(256, 256) { g, w, h in
            cmFill(g, 0xf4ead2, CGRect(x: 0, y: 0, width: w, height: h))
            for r in 0..<4 { cmFill(g, CM.ink, CGRect(x: 0, y: CGFloat(r) * 64 + 60, width: w, height: 4)) }
            for r in 0..<4 { comicWindow(g, CGRect(x: 150, y: CGFloat(r) * 64 + 14, width: 30, height: 34)) }
            cmFill(g, CM.red, CGRect(x: 0, y: 0, width: w, height: 10)); cmFill(g, CM.ink, CGRect(x: 0, y: 10, width: w, height: 3))
        } }
    }
    /// The city behind it all: blue towers flat against the sky, inked along their tops, yellow windows, water tanks.
    static func comicHorizon(lit: Bool) -> UIImage {
        if lit { return clearPixel }
        return once("horizon\(Place.comic.rawValue)") { image(2048, 256, opaque: false) { g, w, h in
            var d = PaintDice(57), x: CGFloat = 0
            while x < w {
                let bw = d.r(18, 54), bh = d.r(30, 150) * (0.6 + 0.4 * abs(sin(x / 280))), r = CGRect(x: x, y: h - bh, width: bw, height: bh)
                cmFill(g, d.pick([0x5a7ad0, 0x4a6ac8, 0x6a8ad8]), r)
                for _ in 0..<Int(bw * bh / 420) where d.next() < 0.5 { cmFill(g, CM.yellow, CGRect(x: x + d.r(3, bw - 7), y: h - bh + d.r(5, bh - 6), width: 4, height: 5)) }
                g.setStrokeColor(UIColor(hex: CM.ink).cgColor); g.setLineWidth(4); g.move(to: CGPoint(x: x, y: h)); g.addLine(to: CGPoint(x: x, y: h - bh)); g.addLine(to: CGPoint(x: x + bw, y: h - bh)); g.addLine(to: CGPoint(x: x + bw, y: h)); g.strokePath()
                if d.next() < 0.25 { let tx = x + bw * 0.5; cmFill(g, 0x8a4a2a, CGRect(x: tx - 7, y: h - bh - 20, width: 14, height: 14)); cmInk(g, CGRect(x: tx - 7, y: h - bh - 20, width: 14, height: 14), 2.5)
                    g.move(to: CGPoint(x: tx - 9, y: h - bh - 20)); g.addLine(to: CGPoint(x: tx, y: h - bh - 28)); g.addLine(to: CGPoint(x: tx + 9, y: h - bh - 20)); g.closePath(); g.setFillColor(UIColor(hex: CM.ink).cgColor); g.fillPath() }
                x += bw + d.r(0, 8)
            }
        } }
    }
    /// The roof he runs on: pale tar paper in sheets, the lanes ruled in black, a yellow-and-black kerb down each side.
    static func comicDeck() -> UIImage {
        once("deck\(Place.comic.rawValue)") { image(512, 512) { g, w, h in
            cmFill(g, 0xece2cc, CGRect(x: 0, y: 0, width: w, height: h))
            for k in 0..<4 { cmFill(g, 0xd4c8ae, CGRect(x: 0, y: CGFloat(k) * 128, width: w, height: 3)) }
            for u in [0.383, 0.617] as [CGFloat] { var y: CGFloat = 10; while y < h { cmFill(g, CM.ink, CGRect(x: u * w - 4, y: y, width: 8, height: 70)); y += 128 } }
            for u in [0.118, 0.882] as [CGFloat] {
                g.saveGState(); g.clip(to: CGRect(x: u * w - 12, y: 0, width: 24, height: h)); cmFill(g, CM.yellow, CGRect(x: u * w - 12, y: 0, width: 24, height: h))
                g.setFillColor(UIColor(hex: CM.ink).cgColor); var y: CGFloat = -24; while y < h { g.move(to: CGPoint(x: u * w - 12, y: y)); g.addLine(to: CGPoint(x: u * w + 12, y: y + 24)); g.addLine(to: CGPoint(x: u * w + 12, y: y + 40)); g.addLine(to: CGPoint(x: u * w - 12, y: y + 16)); g.closePath(); g.fillPath(); y += 48 }
                g.restoreGState(); cmInk(g, CGRect(x: u * w - 13, y: -6, width: 26, height: h + 12), 3)
            }
        } }
    }
    /// The streets far below: roofs in pop colours between grey-blue streets, every one inked round.
    static let comicGround: UIImage = image(256, 256) { g, w, h in
        cmFill(g, 0x8a96b0, CGRect(x: 0, y: 0, width: w, height: h))
        var d = PaintDice(23)
        for bx in [0, 128] as [CGFloat] { for by in [0, 128] as [CGFloat] {
            for (dx, dy) in [(0, 0), (52, 0), (0, 52), (52, 52)] as [(CGFloat, CGFloat)] { let r = CGRect(x: bx + 14 + dx, y: by + 14 + dy, width: 46, height: 46); cmFill(g, d.pick([CM.red, CM.yellow, CM.blue, CM.white, 0xf4ead2]), r); cmInk(g, r, 4) }
        } }
    }
    /// The box he hurdles: a crate in yellow planks, inked between them, a red star on it.
    static func comicCrate() -> UIImage {
        once("crate\(Place.comic.rawValue)") { image(128, 128) { g, w, h in
            cmFill(g, CM.yellow, CGRect(x: 0, y: 0, width: w, height: h))
            for k in 1..<4 { cmFill(g, CM.ink, CGRect(x: 0, y: CGFloat(k) * 32 - 2, width: w, height: 4)) }
            let star = burstPath(CGPoint(x: w / 2, y: h / 2), 15, 36, n: 5, seed: 1)
            g.setFillColor(UIColor(hex: CM.red).cgColor); g.addPath(star.cgPath); g.fillPath(); g.setStrokeColor(UIColor(hex: CM.ink).cgColor); g.setLineWidth(4); g.addPath(star.cgPath); g.strokePath()
            cmInk(g, CGRect(x: 0, y: 0, width: w, height: h), 8)
        } }
    }
    /// The wall he goes round: a panel of the comic itself, a balloon in it shouting STOP!
    static func comicWall(lit: Bool) -> UIImage {
        if lit { return blank }
        return once("wall\(Place.comic.rawValue)") { image(128, 256) { g, w, h in
            cmFill(g, CM.red, CGRect(x: 0, y: 0, width: w, height: h))
            let b = UIBezierPath(ovalIn: CGRect(x: 10, y: 70, width: w - 20, height: 80)); b.move(to: CGPoint(x: 40, y: 140)); b.addLine(to: CGPoint(x: 30, y: 178)); b.addLine(to: CGPoint(x: 62, y: 146))
            g.setFillColor(UIColor.white.cgColor); g.addPath(b.cgPath); g.fillPath(); g.setStrokeColor(UIColor(hex: CM.ink).cgColor); g.setLineWidth(5); g.addPath(b.cgPath); g.strokePath()
            g.setFillColor(UIColor.white.cgColor); g.fill(CGRect(x: 26, y: 132, width: 30, height: 14))
            letter(g, "STOP!", size: 34, at: CGPoint(x: w / 2, y: 110), fill: CM.red, tilt: -0.08, maxWidth: w - 36)
            cmFill(g, CM.yellow, CGRect(x: 0, y: h - 40, width: w, height: 40))
            g.setFillColor(UIColor(hex: CM.ink).cgColor); var x: CGFloat = -40; while x < w { g.move(to: CGPoint(x: x, y: h)); g.addLine(to: CGPoint(x: x + 16, y: h)); g.addLine(to: CGPoint(x: x + 56, y: h - 40)); g.addLine(to: CGPoint(x: x + 40, y: h - 40)); g.closePath(); g.fillPath(); x += 32 }
            cmInk(g, CGRect(x: 0, y: 0, width: w, height: h), 8)
        } }
    }
    /// The comic's own cut-outs, on clear: the sound effects (pow, boom, zap, wham, bam, kapow), a caption (meanwhile), a speech
    /// balloon (boomBalloon), a thought balloon (thought), the B-signal, and the bomb's spark.
    static func comicCut(_ kind: String) -> UIImage {
        once("cmcut." + kind) { image(512, 512, opaque: false) { g, w, h in
            let c = CGPoint(x: w / 2, y: h / 2)
            func burst(_ word: String, _ outer: UInt32, _ inner: UInt32, _ text: UInt32, seed: UInt64) {
                let o = burstPath(c, 150, 240, n: 13, seed: seed, squash: 0.86), i = burstPath(c, 110, 175, n: 11, seed: seed + 7, squash: 0.86)
                g.setFillColor(UIColor(hex: outer).cgColor); g.addPath(o.cgPath); g.fillPath(); g.setStrokeColor(UIColor(hex: CM.ink).cgColor); g.setLineWidth(12); g.setLineJoin(.round); g.addPath(o.cgPath); g.strokePath()
                g.setFillColor(UIColor(hex: inner).cgColor); g.addPath(i.cgPath); g.fillPath(); g.setLineWidth(7); g.addPath(i.cgPath); g.strokePath()
                letter(g, word, size: 150, at: CGPoint(x: c.x, y: c.y + 6), fill: text, tilt: -0.14, maxWidth: 340)
            }
            switch kind {
            case "pow": burst("POW!", CM.yellow, CM.red, CM.yellow, seed: 3)
            case "boom": burst("BOOM!", CM.red, CM.yellow, CM.red, seed: 5)
            case "zap": burst("ZAP!", CM.blue, CM.yellow, CM.white, seed: 8)
            case "wham": burst("WHAM!", CM.yellow, CM.blue, CM.yellow, seed: 11)
            case "bam": burst("BAM!", CM.red, CM.white, CM.blue, seed: 13)
            case "kapow": burst("KAPOW!", CM.blue, CM.red, CM.yellow, seed: 17)
            case "meanwhile":                                                // the caption box: yellow, inked, its words in black
                let r = CGRect(x: 16, y: 170, width: w - 32, height: 150)
                g.setFillColor(UIColor(hex: CM.yellow).cgColor); g.fill(r); cmInk(g, r, 12)
                UIGraphicsPushContext(g)
                var f = comicFont(78); while ("MEANWHILE..." as NSString).size(withAttributes: [.font: f]).width > r.width - 40 { f = comicFont(f.pointSize * 0.94) }
                let s = ("MEANWHILE..." as NSString).size(withAttributes: [.font: f])
                ("MEANWHILE..." as NSString).draw(at: CGPoint(x: c.x - s.width / 2, y: r.midY - s.height / 2), withAttributes: [.font: f, .foregroundColor: UIColor(hex: CM.ink)])
                UIGraphicsPopContext()
            case "boomBalloon", "thought":                                   // a speech balloon shouting, or one thought in bubbles
                let body = UIBezierPath(ovalIn: CGRect(x: 30, y: 60, width: w - 60, height: 300))
                if kind == "boomBalloon" { body.move(to: CGPoint(x: 150, y: 330)); body.addLine(to: CGPoint(x: 110, y: 470)); body.addLine(to: CGPoint(x: 230, y: 350)) }
                g.setStrokeColor(UIColor(hex: CM.ink).cgColor); g.setLineWidth(22); g.setLineJoin(.round); g.addPath(body.cgPath); g.strokePath()
                g.setFillColor(UIColor.white.cgColor); g.addPath(body.cgPath); g.fillPath()
                if kind == "thought" { for (x, y, r) in [(170.0, 400.0, 34.0), (130.0, 455.0, 20.0)] as [(CGFloat, CGFloat, CGFloat)] { let e = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2); g.setLineWidth(10); g.strokeEllipse(in: e); g.fillEllipse(in: e) } }
                letter(g, kind == "thought" ? "?!" : "BOOM!", size: 140, at: CGPoint(x: c.x, y: 210), fill: kind == "thought" ? CM.blue : CM.red, tilt: -0.08, maxWidth: 380)
            case "signal":                                                   // a searchlight's circle on the clouds, his initial in it
                g.setFillColor(UIColor(hex: 0xfff2a0).cgColor); g.fillEllipse(in: CGRect(x: 20, y: 20, width: w - 40, height: h - 40))
                g.setStrokeColor(UIColor(hex: CM.ink).cgColor); g.setLineWidth(16); g.strokeEllipse(in: CGRect(x: 28, y: 28, width: w - 56, height: h - 56))
                letter(g, "B", size: 330, at: CGPoint(x: c.x + 6, y: c.y + 10), fill: CM.ink, tilt: -0.05)
            case "spark":                                                    // the fizz at the end of a fuse
                g.setFillColor(UIColor(hex: CM.yellow).cgColor); let s = burstPath(c, 90, 240, n: 9, seed: 21); g.addPath(s.cgPath); g.fillPath()
                g.setFillColor(UIColor.white.cgColor); g.fillEllipse(in: CGRect(x: c.x - 70, y: c.y - 70, width: 140, height: 140))
            default: break
            }
        } }
    }
    /// A rocket's skin: white with red bands, a row of rivets.
    static let comicRocket: UIImage = image(128, 256) { g, w, h in
        cmFill(g, CM.white, CGRect(x: 0, y: 0, width: w, height: h))
        for y in [40, 150] as [CGFloat] { cmFill(g, CM.red, CGRect(x: 0, y: y, width: w, height: 34)); cmFill(g, CM.ink, CGRect(x: 0, y: y - 3, width: w, height: 3)); cmFill(g, CM.ink, CGRect(x: 0, y: y + 34, width: w, height: 3)) }
    }
}
