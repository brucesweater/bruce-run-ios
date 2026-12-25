// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Ink Mountains: a Chinese landscape painted in ink on rice paper. Not Line City's hard pen: here the ink is washed on wet - soft
// greys that bleed, mountains that stand up out of mist and fade away to nothing at their feet, a few dry strokes for the ridges -
// and the only colour is the red of a seal pressed on the paper. White-walled houses with dark tiled roofs (the villages of Huizhou),
// bamboo, pines, peaks like fingers in the mist. Everything is lit flat, and the haze is the paper.

extension Art {
    enum INK { static let paper: UInt32 = 0xf2ede2, ink: UInt32 = 0x1e1e20, wash: UInt32 = 0x6a6a6e, seal: UInt32 = 0xc0302a, tile: UInt32 = 0x3a3a3e }
    private static func inkFill(_ g: CGContext, _ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }
    /// Rice paper: warm white, with its fibres.
    private static func ricePaper(_ g: CGContext, _ w: CGFloat, _ h: CGFloat, seed: UInt64) {
        inkFill(g, INK.paper, CGRect(x: 0, y: 0, width: w, height: h))
        var d = PaintDice(seed)
        for _ in 0..<Int(w * h / 1400) { let p = CGPoint(x: d.next() * w, y: d.next() * h); g.setStrokeColor(UIColor(hex: 0xb8b0a0, alpha: 0.12).cgColor); g.setLineWidth(0.8); g.move(to: p); g.addLine(to: CGPoint(x: p.x + d.r(-9, 9), y: p.y + d.r(-9, 9))); g.strokePath() }
    }
    /// A soft blot of wash: many faint layers, so its edges bleed out into the paper.
    static func washBlot(_ g: CGContext, _ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat, _ hex: UInt32 = INK.wash, alpha: CGFloat = 0.08) {
        for k in 0..<7 { let s = 1 - CGFloat(k) * 0.12; g.setFillColor(UIColor(hex: hex, alpha: alpha).cgColor); g.fillEllipse(in: CGRect(x: c.x - rx * s, y: c.y - ry * s, width: rx * 2 * s, height: ry * 2 * s)) }
    }
    /// A mountain in wash: dark along its ridge, fading to nothing at its foot where the mist lies, a few dry strokes for its rock.
    static func inkPeak(_ g: CGContext, _ pts: [CGPoint], base: CGFloat, tone: CGFloat, seed: UInt64) {
        guard let f = pts.first else { return }
        let path = CGMutablePath(); path.move(to: f); for p in pts.dropFirst() { path.addLine(to: p) }; path.closeSubpath()
        let top = pts.map(\.y).min() ?? base
        g.saveGState(); g.addPath(path); g.clip()
        let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 0.12, alpha: tone).cgColor, UIColor(white: 0.3, alpha: tone * 0.55).cgColor, UIColor(white: 0.5, alpha: 0).cgColor] as CFArray, locations: [0, 0.45, 1])!
        g.drawLinearGradient(grad, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: base), options: [])
        var d = PaintDice(seed)
        for _ in 0..<Int(abs(base - top) / 3) {                             // texture strokes (cun): short, dry, down the slopes
            let x = d.r(pts.map(\.x).min() ?? 0, pts.map(\.x).max() ?? 0), y = d.r(top, top + (base - top) * 0.7)
            g.setStrokeColor(UIColor(white: 0.1, alpha: tone * 0.35).cgColor); g.setLineWidth(d.r(0.8, 2.2)); g.move(to: CGPoint(x: x, y: y)); g.addLine(to: CGPoint(x: x + d.r(-6, 6), y: y + d.r(6, 18))); g.strokePath()
        }
        g.restoreGState()
        g.setStrokeColor(UIColor(white: 0.08, alpha: tone * 0.8).cgColor); g.setLineWidth(2.2); g.setLineJoin(.round)
        g.move(to: f); for p in pts.dropFirst() where p.y < base - 2 { g.addLine(to: p) }; g.strokePath()      // the ridge, drawn
    }
    /// A red seal: a square of vermilion with characters cut out of it in white.
    static func seal(_ g: CGContext, _ r: CGRect, _ text: String) {
        g.setFillColor(UIColor(hex: INK.seal).cgColor); g.fill(r)
        let ps = NSMutableParagraphStyle(); ps.alignment = .center; ps.lineSpacing = -r.height * 0.1
        let chars = Array(text)
        let lines = chars.count == 2 ? chars.map { String($0) } : chars.count > 2 ? [String(chars.prefix(2)), String(chars.dropFirst(2))] : [text]      // two characters stacked, as seals cut them (side by side they did not fit, and the second was lost)
        for (k, l) in lines.enumerated() { (l as NSString).draw(in: CGRect(x: r.minX, y: r.minY + CGFloat(k) * r.height / CGFloat(lines.count) + 2, width: r.width, height: r.height / CGFloat(lines.count)), withAttributes: [.font: UIFont.systemFont(ofSize: r.height / CGFloat(lines.count) * 0.72, weight: .bold), .foregroundColor: UIColor(hex: INK.paper), .paragraphStyle: ps]) }
    }

    /// The sky: paper, a faint far range all round, a pale sun, geese. (The ranges ahead and behind and the verse are painted on their own,
    /// sharper - inkBand, inkPoem - for the sky is spread so wide over the screen that anything drawn on it comes out soft.)
    static func inkSky() -> UIImage {
        once("inksky") { image(2048, 1024) { g, w, h in
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            ricePaper(g, w, h, seed: 2)
            let horizon = h / 2
            g.setFillColor(UIColor(hex: 0xe8a898, alpha: 0.35).cgColor); let sun = at(194, 30); g.fillEllipse(in: CGRect(x: sun.x - 22, y: sun.y - 22, width: 44, height: 44))
            var d = PaintDice(19)
            var x: CGFloat = -40                                             // only the farthest range is painted on the sky itself, faint, all the way round:
            while x < w + 40 {                                               // the ranges ahead and behind are stood up in front of it, painted sharper (inkBand)
                let pw = d.r(40, 110), ph = d.r(26, 60), base = horizon + 4, peakX = x + pw * d.r(0.35, 0.65)
                var pts = [CGPoint(x: x, y: base)]
                for k in 1...8 { let t = CGFloat(k) / 9; pts.append(CGPoint(x: x + (peakX - x) * t, y: base - ph * pow(sin(t * .pi / 2), 0.7) + d.r(-3, 3))) }
                pts.append(CGPoint(x: peakX, y: base - ph))
                for k in 1...8 { let t = CGFloat(k) / 9; pts.append(CGPoint(x: peakX + (x + pw - peakX) * t, y: base - ph * pow(cos(t * .pi / 2), 0.7) + d.r(-3, 3))) }
                pts.append(CGPoint(x: x + pw, y: base))
                inkPeak(g, pts, base: base, tone: 0.26, seed: UInt64(abs(x) + 1))
                x += pw * d.r(0.45, 0.8)
            }
            for _ in 0..<10 { let c = at(150 + d.r(0, 60), d.r(18, 36)); g.setStrokeColor(UIColor(hex: INK.ink, alpha: 0.7).cgColor); g.setLineWidth(2); g.move(to: CGPoint(x: c.x - 6, y: c.y - 3)); g.addQuadCurve(to: c, control: CGPoint(x: c.x - 3, y: c.y - 5)); g.addQuadCurve(to: CGPoint(x: c.x + 6, y: c.y - 3), control: CGPoint(x: c.x + 3, y: c.y - 5)); g.strokePath() }      // geese
            let water = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0xe6e0d4).cgColor, UIColor(hex: 0xd8d2c6).cgColor] as CFArray, locations: [0, 1])!
            g.drawLinearGradient(water, start: CGPoint(x: 0, y: horizon + 14), end: CGPoint(x: 0, y: h), options: [])
        } }
    }
    /// The mountains ahead (and the same again behind), for a band of the sky 160 degrees wide and 46 high (6 below the horizon to 40
    /// above), at 20 pixels a degree - three and a half times as sharp as the sky. Three ranges, the far one palest and the near one
    /// darkest and tallest, tallest of all straight ahead; mist lying between them; both ends fading out into the sky.
    static func inkBand() -> UIImage {
        once("inkband") { image(3200, 920, opaque: false) { g, W, H in
            let k: CGFloat = 20 / (2048 / 360.0), w = W / k, h = H / k, horizon = 40 * 2048 / 360.0      // drawn in the sky's own units, scaled up
            g.saveGState(); g.scaleBy(x: k, y: k)
            var d = PaintDice(23)
            for layer in 0..<3 {
                var x: CGFloat = -40
                while x < w + 40 {
                    let ahead = max(0, 1 - abs(x - w / 2) / (70 * 2048 / 360))
                    let pw = d.r(40, 110), ph = (d.r(30, 70) + 90 * ahead) * (1 - CGFloat(layer) * 0.22) * (layer == 2 ? 1.25 : 1)
                    let base = horizon + 6 + CGFloat(layer) * 4, peakX = x + pw * d.r(0.35, 0.65)
                    var pts = [CGPoint(x: x, y: base)]
                    for s in 1...8 { let t = CGFloat(s) / 9; pts.append(CGPoint(x: x + (peakX - x) * t, y: base - ph * pow(sin(t * .pi / 2), 0.7) + d.r(-3, 3))) }
                    pts.append(CGPoint(x: peakX, y: base - ph))
                    for s in 1...8 { let t = CGFloat(s) / 9; pts.append(CGPoint(x: peakX + (x + pw - peakX) * t, y: base - ph * pow(cos(t * .pi / 2), 0.7) + d.r(-3, 3))) }
                    pts.append(CGPoint(x: x + pw, y: base))
                    inkPeak(g, pts, base: base, tone: [0.45, 0.68, 0.92][layer], seed: UInt64(abs(x) + 1000 * CGFloat(layer) + 7))
                    x += pw * d.r(0.45, 0.8)
                }
                inkFill(g, INK.paper, CGRect(x: 0, y: horizon - 12 - CGFloat(layer) * 6, width: w, height: 20), 0.4)      // mist between the ranges
            }
            inkFill(g, INK.paper, CGRect(x: 0, y: horizon + 8, width: w, height: h - horizon - 8), 0.85)      // the mist they stand in
            g.restoreGState()
            g.setBlendMode(.destinationIn)                                   // the ends fade out into the sky
            let ends = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: 1).cgColor, UIColor(white: 0, alpha: 1).cgColor, UIColor(white: 0, alpha: 0).cgColor] as CFArray, locations: [0, 0.12, 0.88, 1])!
            g.drawLinearGradient(ends, start: .zero, end: CGPoint(x: W, y: 0), options: [])
        } }
    }
    /// Wang Wei's "Autumn Evening in the Mountains" (8th century), four columns read from the right, his seal under it and Bruce's beside
    /// it - on its own, so the characters are crisp (stood up in the sky by Game's landmarks).
    static func inkPoem() -> UIImage {
        once("inkpoem") { image(480, 640, opaque: false) { g, w, h in
            let ps = NSMutableParagraphStyle(); ps.alignment = .center
            let poem = ["空山新雨後", "天氣晚來秋", "明月松間照", "清泉石上流"], cell: CGFloat = 104
            UIGraphicsPushContext(g)
            for (col, line) in poem.enumerated() { for (k, ch) in line.enumerated() {
                let r = CGRect(x: w - 12 - CGFloat(col + 1) * cell, y: 14 + CGFloat(k) * cell * 0.98, width: cell, height: cell)
                (String(ch) as NSString).draw(in: r, withAttributes: [.font: UIFont(name: "HiraMinProN-W6", size: 78) ?? UIFont.systemFont(ofSize: 78, weight: .bold), .foregroundColor: UIColor(hex: INK.ink, alpha: 0.88), .paragraphStyle: ps])
            } }
            UIGraphicsPopContext()
            seal(g, CGRect(x: 14, y: h - 90, width: 70, height: 70), "王維")
            seal(g, CGRect(x: w - 70, y: 14 + cell * 0.98 * 5 + 6, width: 56, height: 56), "布鲁")
        } }
    }
    static func inkLight() -> UIImage { once("inklight") { image(128, 64) { g, w, h in g.setFillColor(UIColor(hex: 0xebe6da).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) } } }

    /// A house of Huizhou: white plaster stained by the rain, dark tiles along the top, a few small windows; one with a stone doorway,
    /// one with a round window of lattice, one with the shadow of bamboo painted across it.
    static func inkFacade(_ v: Int) -> UIImage {
        once("facade\(Place.inkWash.rawValue).\(v).false") { image(512, 512) { g, w, h in
            ricePaper(g, w, h, seed: UInt64(v + 4))
            var d = PaintDice(UInt64(31 + v))
            for _ in 0..<5 { washBlot(g, CGPoint(x: d.next() * w, y: d.r(0.3, 1) * h), d.r(40, 120), d.r(60, 160), alpha: 0.025) }      // where the rain has run
            inkFill(g, INK.tile, CGRect(x: 0, y: 0, width: w, height: 44)); for k in 0..<22 { inkFill(g, 0x56565a, CGRect(x: CGFloat(k) * 24, y: 0, width: 10, height: 44)) }
            inkFill(g, 0xd8d4ca, CGRect(x: 0, y: 44, width: w, height: 10))
            func window(_ r: CGRect) { inkFill(g, 0x2a2a2c, r); g.setStrokeColor(UIColor(hex: 0x8a8680).cgColor); g.setLineWidth(2); for k in 1..<4 { g.move(to: CGPoint(x: r.minX + CGFloat(k) * r.width / 4, y: r.minY)); g.addLine(to: CGPoint(x: r.minX + CGFloat(k) * r.width / 4, y: r.maxY)); g.move(to: CGPoint(x: r.minX, y: r.minY + CGFloat(k) * r.height / 4)); g.addLine(to: CGPoint(x: r.maxX, y: r.minY + CGFloat(k) * r.height / 4)) }; g.strokePath() }
            switch v % 3 {
            case 0:
                window(CGRect(x: 90, y: 120, width: 60, height: 70)); window(CGRect(x: 362, y: 120, width: 60, height: 70))
                inkFill(g, 0x9a968e, CGRect(x: 176, y: 250, width: 160, height: 262)); inkFill(g, 0x2a2a2c, CGRect(x: 196, y: 280, width: 120, height: 232))
                inkFill(g, INK.tile, CGRect(x: 160, y: 228, width: 192, height: 24))
            case 1:
                g.setFillColor(UIColor(hex: 0x2a2a2c).cgColor); g.fillEllipse(in: CGRect(x: 176, y: 150, width: 160, height: 160))
                g.setStrokeColor(UIColor(hex: 0x9a968e).cgColor); g.setLineWidth(5); g.strokeEllipse(in: CGRect(x: 176, y: 150, width: 160, height: 160))
                g.setLineWidth(3); for k in 1..<6 { let o = CGFloat(k) * 160 / 6; g.move(to: CGPoint(x: 176 + o, y: 150)); g.addLine(to: CGPoint(x: 176 + o, y: 310)); g.move(to: CGPoint(x: 176, y: 150 + o)); g.addLine(to: CGPoint(x: 336, y: 150 + o)) }; g.strokePath()
            default:
                for k in 0..<4 {                                             // bamboo, its shadow painted in wash
                    let x = 60 + CGFloat(k) * 110 + d.r(-20, 20)
                    g.setStrokeColor(UIColor(white: 0.2, alpha: 0.45).cgColor); g.setLineWidth(10)
                    var y = h; while y > 80 { g.move(to: CGPoint(x: x, y: y)); g.addLine(to: CGPoint(x: x + 2, y: y - 56)); g.strokePath(); y -= 62 }
                    for _ in 0..<8 { let ly = d.r(90, h - 40), dir: CGFloat = d.next() < 0.5 ? -1 : 1; g.setFillColor(UIColor(white: 0.15, alpha: 0.5).cgColor); g.move(to: CGPoint(x: x, y: ly)); g.addQuadCurve(to: CGPoint(x: x + dir * 46, y: ly + 16), control: CGPoint(x: x + dir * 20, y: ly - 6)); g.addQuadCurve(to: CGPoint(x: x, y: ly), control: CGPoint(x: x + dir * 22, y: ly + 14)); g.fillPath() }
                }
                window(CGRect(x: 226, y: 130, width: 60, height: 70))
            }
            g.setStrokeColor(UIColor(white: 0.12, alpha: 0.7).cgColor); g.setLineWidth(5); g.stroke(CGRect(x: 3, y: 3, width: w - 6, height: h - 6))
        } }
    }
    /// The skyline: ranges of peaks in wash, fading at their feet.
    static func inkHorizon() -> UIImage {
        once("horizon\(Place.inkWash.rawValue).false") { image(2048, 256, opaque: false) { g, w, h in
            var d = PaintDice(83), x: CGFloat = -30
            while x < w + 30 {
                let pw = d.r(50, 140), ph = d.r(60, 190), peakX = x + pw * d.r(0.3, 0.7)
                var pts = [CGPoint(x: x, y: h)]
                for k in 1...6 { let t = CGFloat(k) / 7; pts.append(CGPoint(x: x + (peakX - x) * t, y: h - ph * pow(sin(t * .pi / 2), 0.6))) }
                pts.append(CGPoint(x: peakX, y: h - ph))
                for k in 1...6 { let t = CGFloat(k) / 7; pts.append(CGPoint(x: peakX + (x + pw - peakX) * t, y: h - ph * pow(cos(t * .pi / 2), 0.6))) }
                pts.append(CGPoint(x: x + pw, y: h))
                inkPeak(g, pts, base: h, tone: d.r(0.35, 0.7), seed: UInt64(abs(x) + 99))
                x += pw * d.r(0.4, 0.75)
            }
        } }
    }
    /// The way he runs: paper with a grey wash over it, the lanes laid down in dry, broken strokes of the brush.
    static func inkDeck() -> UIImage {
        once("deck\(Place.inkWash.rawValue)") { image(1024, 1024) { g, w, h in
            ricePaper(g, w, h, seed: 7)
            var d = PaintDice(23)
            for _ in 0..<14 { washBlot(g, CGPoint(x: d.next() * w, y: d.next() * h), d.r(80, 200), d.r(80, 200), alpha: 0.02) }
            func dry(_ x: CGFloat, _ y0: CGFloat, _ y1: CGFloat, _ width: CGFloat) {
                for k in 0..<Int(width / 2.2) { let ox = CGFloat(k) * 2.2 - width / 2; var y = y0; while y < y1 { let len = d.r(20, 90); g.setStrokeColor(UIColor(hex: INK.ink, alpha: d.r(0.5, 0.9)).cgColor); g.setLineWidth(1.6); g.move(to: CGPoint(x: x + ox, y: y)); g.addLine(to: CGPoint(x: x + ox + d.r(-1, 1), y: min(y1, y + len))); g.strokePath(); y += len + d.r(2, 14) } }
            }
            for u in [0.383, 0.617] as [CGFloat] { var y: CGFloat = 0; while y < h { dry(u * w, y + 20, y + 190, 12); y += 256 } }
            for u in [0.118, 0.882] as [CGFloat] { dry(u * w, 0, h, 22) }
        } }
    }
    /// Below: a lake in the mist, its ripples a few strokes of grey.
    static let inkGround: UIImage = image(512, 512) { g, w, h in
        g.setFillColor(UIColor(hex: 0xe2ddd0).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        var d = PaintDice(5)
        for _ in 0..<26 { let y = d.next() * h, x = d.next() * w, l = d.r(30, 120); g.setStrokeColor(UIColor(white: 0.3, alpha: d.r(0.12, 0.3)).cgColor); g.setLineWidth(d.r(1, 2.5)); g.move(to: CGPoint(x: x, y: y)); g.addQuadCurve(to: CGPoint(x: x + l, y: y), control: CGPoint(x: x + l / 2, y: y - 6)); g.strokePath() }
    }
    /// The box he hurdles: a wooden chest drawn in ink, a seal on its lid.
    static func inkCrate() -> UIImage {
        once("crate\(Place.inkWash.rawValue)") { image(256, 256) { g, w, h in
            ricePaper(g, w, h, seed: 41); washBlot(g, CGPoint(x: w / 2, y: h / 2), 140, 140, 0x8a6a4a, alpha: 0.05)
            g.setStrokeColor(UIColor(hex: INK.ink).cgColor); g.setLineWidth(9); g.stroke(CGRect(x: 8, y: 8, width: w - 16, height: h - 16))
            g.setLineWidth(4); for k in 1..<4 { g.move(to: CGPoint(x: 12, y: CGFloat(k) * h / 4)); g.addLine(to: CGPoint(x: w - 12, y: CGFloat(k) * h / 4 + 3)); g.strokePath() }
            seal(g, CGRect(x: w - 74, y: 20, width: 52, height: 52), "墨宝")
        } }
    }
    /// The block he goes round: a hanging scroll of bamboo in its grey silk mount.
    static func inkWall() -> UIImage {
        once("wall\(Place.inkWash.rawValue).false") { image(256, 512) { g, w, h in
            inkFill(g, 0x8a96a2, CGRect(x: 0, y: 0, width: w, height: h)); inkFill(g, 0x6a7682, CGRect(x: 0, y: 0, width: w, height: 30)); inkFill(g, 0x6a7682, CGRect(x: 0, y: h - 30, width: w, height: 30))
            let inner = CGRect(x: 22, y: 50, width: w - 44, height: h - 100)
            g.saveGState(); g.clip(to: inner); ricePaper(g, w, h, seed: 77)
            var d = PaintDice(17)
            for k in 0..<3 {
                let x = inner.minX + 40 + CGFloat(k) * 60
                g.setStrokeColor(UIColor(white: 0.1, alpha: 0.85 - CGFloat(k) * 0.2).cgColor); g.setLineWidth(9 - CGFloat(k) * 2)
                var y = inner.maxY; while y > inner.minY { g.move(to: CGPoint(x: x, y: y)); g.addLine(to: CGPoint(x: x + 1, y: y - 50)); g.strokePath(); y -= 56 }
                for _ in 0..<10 { let ly = d.r(inner.minY, inner.maxY - 40), dir: CGFloat = d.next() < 0.5 ? -1 : 1; g.setFillColor(UIColor(white: 0.08, alpha: 0.8).cgColor); g.move(to: CGPoint(x: x, y: ly)); g.addQuadCurve(to: CGPoint(x: x + dir * 52, y: ly + 22), control: CGPoint(x: x + dir * 24, y: ly - 4)); g.addQuadCurve(to: CGPoint(x: x, y: ly), control: CGPoint(x: x + dir * 24, y: ly + 18)); g.fillPath() }
            }
            seal(g, CGRect(x: inner.maxX - 40, y: inner.maxY - 50, width: 30, height: 30), "竹")
            g.restoreGState()
        } }
    }
    /// Things painted to stand in the world: a crane in flight, a splash of ink, a clump of bamboo.
    static func inkCut(_ kind: String) -> UIImage {
        once("inkcut." + kind) { image(512, 512, opaque: false) { g, W, H in      // painted at twice the size it is drawn in, so it stays crisp up close
            g.scaleBy(x: 2, y: 2); let w = W / 2, h = H / 2
            var d = PaintDice(UInt64(kind.count * 13))
            switch kind {
            case "pine":                                                     // a pine as the painters do it: a gnarled trunk, flat shelves of needles
                g.setLineCap(.round); g.setLineJoin(.round)
                for k in 0..<3 {                                             // the trunk: strokes laid side by side, leaning and turning
                    g.setStrokeColor(UIColor(white: 0.1, alpha: 0.85 - CGFloat(k) * 0.2).cgColor); g.setLineWidth(12 - CGFloat(k) * 3)
                    g.move(to: CGPoint(x: 120 + CGFloat(k) * 4, y: h)); g.addCurve(to: CGPoint(x: 110, y: 60), control1: CGPoint(x: 150, y: 180), control2: CGPoint(x: 80, y: 120)); g.strokePath()
                }
                for _ in 0..<26 { let y = d.r(70, h - 10), x = 116 + (y - 140) * -0.1 + d.r(-6, 6); g.setStrokeColor(UIColor(white: 0.05, alpha: 0.5).cgColor); g.setLineWidth(1.5); g.move(to: CGPoint(x: x, y: y)); g.addLine(to: CGPoint(x: x + d.r(-5, 5), y: y + d.r(3, 9))); g.strokePath() }      // bark
                let shelves: [(CGFloat, CGFloat, CGFloat)] = [(60, 70, 1.0), (160, 96, 0.9), (70, 130, 0.85), (190, 150, 0.7), (110, 40, 0.8)]
                for (k, (cx, cy, s)) in shelves.enumerated() {
                    g.setStrokeColor(UIColor(white: 0.1, alpha: 0.8).cgColor); g.setLineWidth(5); g.move(to: CGPoint(x: 112, y: cy + 20)); g.addQuadCurve(to: CGPoint(x: cx, y: cy + 6), control: CGPoint(x: (cx + 112) / 2, y: cy - 6)); g.strokePath()      // the branch
                    washBlot(g, CGPoint(x: cx, y: cy), 46 * s, 16 * s, INK.wash, alpha: 0.06)
                    for _ in 0..<(k == 4 ? 20 : 34) {                         // needles: fans of short dark strokes
                        let ox = cx + d.r(-40, 40) * s, oy = cy + d.r(-10, 8) * s
                        for j in 0..<5 { let a = -CGFloat.pi / 2 + (CGFloat(j) - 2) * 0.32; g.setStrokeColor(UIColor(white: 0.06, alpha: 0.75).cgColor); g.setLineWidth(1.6); g.move(to: CGPoint(x: ox, y: oy)); g.addLine(to: CGPoint(x: ox + cos(a) * 9 * s, y: oy + sin(a) * 9 * s)); g.strokePath() }
                    }
                }
            case "falls":                                                    // a waterfall between two cliffs, mist at its foot
                for (k, side) in ([-1, 1] as [CGFloat]).enumerated() {
                    let x0: CGFloat = side < 0 ? 0 : 150, x1: CGFloat = side < 0 ? 106 : 256, top: CGFloat = side < 0 ? 20 : 50
                    var pts = [CGPoint(x: x0, y: h)]
                    for j in 0...8 { let t = CGFloat(j) / 8; pts.append(CGPoint(x: x0 + (x1 - x0) * t + d.r(-4, 4), y: top + (side < 0 ? t * t * 30 : (1 - t) * (1 - t) * 30) + d.r(-6, 6))) }
                    pts.append(CGPoint(x: x1, y: h))
                    inkPeak(g, pts, base: h, tone: 0.8 - CGFloat(k) * 0.15, seed: UInt64(41 + k))
                }
                for k in 0..<12 { let x = 110 + CGFloat(k) * 3.4; g.setStrokeColor(UIColor(white: 0.55, alpha: d.r(0.15, 0.35)).cgColor); g.setLineWidth(1); g.move(to: CGPoint(x: x, y: 40)); g.addLine(to: CGPoint(x: x + d.r(-2, 2), y: h - 40)); g.strokePath() }      // the falling water: a few grey lines on the paper
                for k in 0..<4 { washBlot(g, CGPoint(x: 128 + CGFloat(k - 2) * 30, y: h - 20), 60, 24, 0xffffff, alpha: 0.18) }      // the spray
            
            case "crane":
                g.setFillColor(UIColor(hex: 0xfaf8f2).cgColor); g.setStrokeColor(UIColor(hex: INK.ink).cgColor); g.setLineWidth(3)
                g.addEllipse(in: CGRect(x: 92, y: 116, width: 82, height: 34)); g.drawPath(using: .fillStroke)
                for s in [-1.0, 1.0] as [CGFloat] {                          // the wings, black at their tips
                    g.move(to: CGPoint(x: 128, y: 126)); g.addQuadCurve(to: CGPoint(x: 128 + s * 120, y: 70), control: CGPoint(x: 128 + s * 50, y: 60)); g.addQuadCurve(to: CGPoint(x: 128 + s * 10, y: 140), control: CGPoint(x: 128 + s * 70, y: 120)); g.closePath()
                    g.setFillColor(UIColor(hex: 0xfaf8f2).cgColor); g.drawPath(using: .fillStroke)
                    g.move(to: CGPoint(x: 128 + s * 78, y: 70)); g.addLine(to: CGPoint(x: 128 + s * 120, y: 70)); g.addLine(to: CGPoint(x: 128 + s * 92, y: 104)); g.closePath(); g.setFillColor(UIColor(hex: INK.ink).cgColor); g.fillPath()
                }
                g.setLineWidth(5); g.move(to: CGPoint(x: 170, y: 130)); g.addQuadCurve(to: CGPoint(x: 240, y: 112), control: CGPoint(x: 210, y: 136)); g.strokePath()       // the neck
                g.setFillColor(UIColor(hex: INK.seal).cgColor); g.fillEllipse(in: CGRect(x: 236, y: 104, width: 12, height: 10))                                     // the red crown
                g.setLineWidth(3); g.move(to: CGPoint(x: 96, y: 136)); g.addLine(to: CGPoint(x: 20, y: 150)); g.move(to: CGPoint(x: 96, y: 140)); g.addLine(to: CGPoint(x: 24, y: 160)); g.strokePath()      // the legs trailing
            case "splash":
                for _ in 0..<8 { washBlot(g, CGPoint(x: 128 + d.r(-40, 40), y: 128 + d.r(-40, 40)), d.r(30, 70), d.r(30, 70), INK.ink, alpha: 0.12) }
                g.setFillColor(UIColor(hex: INK.ink).cgColor); g.fillEllipse(in: CGRect(x: 80, y: 80, width: 96, height: 96))
                for k in 0..<16 { let a = CGFloat(k) / 16 * 2 * .pi + d.r(-0.1, 0.1), r = d.r(60, 118), s = d.r(5, 16); g.fillEllipse(in: CGRect(x: 128 + cos(a) * r - s / 2, y: 128 + sin(a) * r - s / 2, width: s, height: s)) }
            case "bamboo":
                for k in 0..<4 {
                    let x = 70 + CGFloat(k) * 38 + d.r(-8, 8)
                    g.setStrokeColor(UIColor(white: 0.12, alpha: 0.9).cgColor); g.setLineWidth(7)
                    var y = h; while y > 20 { g.move(to: CGPoint(x: x, y: y)); g.addLine(to: CGPoint(x: x + 1, y: y - 36)); g.strokePath(); y -= 40 }
                    for _ in 0..<7 { let ly = d.r(14, 160), dir: CGFloat = d.next() < 0.5 ? -1 : 1; g.setFillColor(UIColor(white: 0.08, alpha: 0.85).cgColor); g.move(to: CGPoint(x: x, y: ly)); g.addQuadCurve(to: CGPoint(x: x + dir * 40, y: ly + 14), control: CGPoint(x: x + dir * 18, y: ly - 4)); g.addQuadCurve(to: CGPoint(x: x, y: ly), control: CGPoint(x: x + dir * 18, y: ly + 12)); g.fillPath() }
                }
            case "peaks", "peaks2":                                          // a cluster of peaks in wash, the tallest in the middle, their feet lost in mist
                let alt = kind == "peaks2"
                let sets: [(CGFloat, CGFloat, CGFloat, CGFloat)] = alt ? [(0.3, 0.34, 0.62, 0.55), (0.62, 0.4, 0.92, 0.85), (0.82, 0.26, 0.5, 0.45)] : [(0.22, 0.3, 0.55, 0.45), (0.5, 0.36, 0.95, 0.9), (0.76, 0.3, 0.7, 0.65), (0.4, 0.22, 0.4, 0.35)]
                for (k, set) in sets.enumerated() {
                    let (cx, pw, ph, tone) = set
                    let x0 = (cx - pw / 2) * w, x1 = (cx + pw / 2) * w, top = h * (1 - ph), px = cx * w + d.r(-8, 8)
                    var pts = [CGPoint(x: x0, y: h)]
                    for j in 1...7 { let t = CGFloat(j) / 8; pts.append(CGPoint(x: x0 + (px - x0) * t + d.r(-4, 4), y: h - (h - top) * pow(sin(t * .pi / 2), 0.45))) }
                    pts.append(CGPoint(x: px, y: top))
                    for j in 1...7 { let t = CGFloat(j) / 8; pts.append(CGPoint(x: px + (x1 - px) * t + d.r(-4, 4), y: h - (h - top) * pow(cos(t * .pi / 2), 0.45))) }
                    pts.append(CGPoint(x: x1, y: h))
                    inkPeak(g, pts, base: h, tone: tone, seed: UInt64(k * 31 + (alt ? 7 : 1)))
                    for _ in 0..<3 { let tx = d.r(px - pw * w * 0.2, px + pw * w * 0.2), ty = top + d.r(6, 30); g.setFillColor(UIColor(white: 0.12, alpha: 0.7).cgColor); g.fillEllipse(in: CGRect(x: tx - 5, y: ty - 4, width: 10, height: 8)) }      // a pine or two clinging on
                }
            default: break
            }
        } }
    }
    /// A mountain's skin for the peaks that stand in the world: dark at the top, mist at the foot.
    static let inkPeakSkin: UIImage = image(256, 512) { g, w, h in
        g.setFillColor(UIColor(hex: INK.paper).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 0.16, alpha: 0.95).cgColor, UIColor(white: 0.38, alpha: 0.6).cgColor, UIColor(hex: INK.paper).cgColor] as CFArray, locations: [0, 0.4, 0.95])!
        g.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: h), options: [])
        var d = PaintDice(71)
        for _ in 0..<90 { let x = d.next() * w, y = d.r(0, h * 0.65), dir: CGFloat = d.next() < 0.5 ? -1 : 1; g.setStrokeColor(UIColor(white: 0.08, alpha: d.r(0.12, 0.3)).cgColor); g.setLineWidth(d.r(1.5, 4)); g.setLineCap(.round); g.move(to: CGPoint(x: x, y: y)); g.addQuadCurve(to: CGPoint(x: x + dir * d.r(10, 26), y: y + d.r(4, 12)), control: CGPoint(x: x + dir * 8, y: y - 2)); g.strokePath() }      // axe-cut strokes for the rock
    }
}
