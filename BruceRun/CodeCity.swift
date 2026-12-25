// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Code City: a city made of falling green code. Black glass towers with columns of glyphs running down their faces, a sky of the
// same green rain (the sky and the towers scroll, so the code really falls), a floor of green grid, firewalls and data blocks in his
// way, sentinels hunting along the roofs. This file paints the pictures; World, Scenery and Game build with them.

extension Art {
    enum CC {
        static let green: UInt32 = 0x3aff6a, mid: UInt32 = 0x14b83a, dark: UInt32 = 0x063a12, black: UInt32 = 0x010604, head: UInt32 = 0xd8ffe0
        /// Half-width katakana, digits and a few signs: the glyphs the code is written in.
        static let glyphs = Array("ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜﾝ0123456789Z:.=*+-<>¦")
    }
    private static func glyphFont(_ size: CGFloat) -> UIFont { UIFont(name: "HiraginoSans-W6", size: size) ?? UIFont.monospacedSystemFont(ofSize: size, weight: .bold) }

    /// Columns of falling code on black: each column a run of glyphs with a bright head and a tail that fades to nothing, the runs at
    /// their own places down the column. It repeats seamlessly both ways, so it can be scrolled downwards for ever.
    /// `clear`: on a transparent ground (to be laid over something), `cols` columns across, `cell` pixels to a glyph.
    static func codeRain(_ w: Int, _ h: Int, cols: Int, seed: UInt64, clear: Bool = false, dim: CGFloat = 1) -> UIImage {
        once("coderain\(w).\(h).\(cols).\(seed).\(clear).\(dim)") {
            image(w, h, opaque: !clear) { g, W, H in
                if !clear { g.setFillColor(UIColor(hex: CC.black).cgColor); g.fill(CGRect(x: 0, y: 0, width: W, height: H)) }
                var d = PaintDice(seed)
                let cw = W / CGFloat(cols), rows = Int(H / cw), font = glyphFont(cw * 0.86)
                for c in 0..<cols {
                    let runs = 1 + Int(d.next() * 2.4)
                    var lit = [CGFloat](repeating: 0, count: rows)
                    for _ in 0..<runs {                                      // each run: a head, and a tail behind it (above it, as it falls)
                        let headRow = Int(d.next() * CGFloat(rows)), len = Int(d.r(6, CGFloat(rows) * 0.7))
                        for k in 0..<len { let r = ((headRow - k) % rows + rows) % rows; lit[r] = max(lit[r], k == 0 ? 2 : 1 - CGFloat(k) / CGFloat(len)) }
                    }
                    for r in 0..<rows where lit[r] > 0.04 || d.next() < 0.06 {
                        let v = lit[r], ch = String(d.pick(CC.glyphs))
                        let col: UIColor = v >= 2 ? UIColor(hex: CC.head) : UIColor(hex: CC.green).mixed(UIColor(hex: CC.dark), 1 - max(0.15, v))
                        (ch as NSString).draw(at: CGPoint(x: CGFloat(c) * cw + cw * 0.08, y: CGFloat(r) * cw - cw * 0.08), withAttributes: [.font: font, .foregroundColor: col.withAlphaComponent(min(1, (v >= 2 ? 1 : max(0.25, v)) * dim))])
                    }
                }
            }
        }
    }
    /// The sky over Code City: the rain, dimmer high up, over a faint green glow along the horizon. Scrolled by Game.
    static func codeSky() -> UIImage { codeRain(1024, 1024, cols: 56, seed: 1999, dim: 0.75) }
    static func codeLight() -> UIImage {
        once("codelight") { image(256, 128) { g, w, h in
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0x020a04).cgColor, UIColor(hex: 0x0a3a14).cgColor, UIColor(hex: 0x010402).cgColor] as CFArray, locations: [0, 0.5, 1])!
            g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        } }
    }

    /// A tower's face: black glass in a fine green-edged grid. `lit` is the code running down it (scrolled by World and Scenery).
    static func codeFacade(_ v: Int, lit: Bool) -> UIImage {
        if lit { return codeRain(512, 512, cols: v == 1 ? 14 : 20, seed: UInt64(70 + v), dim: 0.9) }
        return once("facade\(Place.codeCity.rawValue).\(v).false") { image(512, 512) { g, w, h in
            g.setFillColor(UIColor(hex: [0x030806, 0x050a0c, 0x020604][v % 3]).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let n = [8, 6, 10][v % 3]
            g.setStrokeColor(UIColor(hex: CC.dark).cgColor); g.setLineWidth(3)
            for k in 0...n { let p = CGFloat(k) * w / CGFloat(n); g.move(to: CGPoint(x: p, y: 0)); g.addLine(to: CGPoint(x: p, y: h)); g.move(to: CGPoint(x: 0, y: p)); g.addLine(to: CGPoint(x: w, y: p)) }
            g.strokePath()
            g.setFillColor(UIColor(white: 1, alpha: 0.05).cgColor); for k in 0..<n { g.fill(CGRect(x: CGFloat(k) * w / CGFloat(n) + 3, y: 0, width: w / CGFloat(n) * 0.3, height: h)) }      // the glass catching a little light
        } }
    }

    /// The skyline: black towers, many of them very tall and thin, edged in green, with code in their windows.
    static func codeHorizon(lit: Bool) -> UIImage {
        once("horizon\(Place.codeCity.rawValue).\(lit)") { image(2048, 256, opaque: false) { g, w, h in
            var d = PaintDice(1999), x: CGFloat = 0
            let font = glyphFont(7)
            while x < w {
                let bw = d.r(14, 46), tall = d.next() < 0.3, bh = tall ? d.r(110, 230) : d.r(30, 100)
                let r = CGRect(x: x, y: h - bh, width: bw, height: bh)
                if !lit {
                    g.setFillColor(UIColor(hex: 0x020805).cgColor); g.fill(r)
                    g.setStrokeColor(UIColor(hex: CC.mid).withAlphaComponent(0.6).cgColor); g.setLineWidth(1.2); g.stroke(r)
                    if tall { g.setFillColor(UIColor(hex: CC.mid).cgColor); g.fill(CGRect(x: r.midX - 0.7, y: r.minY - 18, width: 1.4, height: 18)) }
                }
                for c in 0..<Int(bw / 8) where d.next() < 0.5 {             // code running down the windows
                    var y = r.minY + d.r(0, 20)
                    while y < h - 6 {
                        let ch = String(d.pick(CC.glyphs))
                        if lit { (ch as NSString).draw(at: CGPoint(x: x + 2 + CGFloat(c) * 8, y: y), withAttributes: [.font: font, .foregroundColor: UIColor(hex: CC.green).withAlphaComponent(d.r(0.3, 1))]) }
                        y += 8
                    }
                }
                x += bw + d.r(0, 5)
            }
        } }
    }

    /// The roof he runs on: black, a fine green grid, faint code in the squares, the lanes marked in bright green.
    static func codeDeck() -> UIImage {
        once("deck\(Place.codeCity.rawValue)") { image(1024, 1024) { g, w, h in
            g.setFillColor(UIColor(hex: 0x020805).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            codeRain(512, 512, cols: 24, seed: 404, clear: true, dim: 0.22).draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            g.setStrokeColor(UIColor(hex: CC.dark).cgColor); g.setLineWidth(3)
            for k in 0...16 { let p = CGFloat(k) * w / 16; g.move(to: CGPoint(x: p, y: 0)); g.addLine(to: CGPoint(x: p, y: h)); g.move(to: CGPoint(x: 0, y: p)); g.addLine(to: CGPoint(x: w, y: p)) }
            g.strokePath()
            g.setStrokeColor(UIColor(hex: CC.green).cgColor); g.setLineWidth(14); g.setLineDash(phase: 0, lengths: [200, 56])
            for u in [0.383, 0.617] as [CGFloat] { g.move(to: CGPoint(x: u * w, y: 0)); g.addLine(to: CGPoint(x: u * w, y: h)) }
            g.strokePath(); g.setLineDash(phase: 0, lengths: [])
            g.setStrokeColor(UIColor(hex: CC.head).cgColor); g.setLineWidth(10)
            for u in [0.118, 0.882] as [CGFloat] { g.move(to: CGPoint(x: u * w, y: 0)); g.addLine(to: CGPoint(x: u * w, y: h)) }
            g.strokePath()
        } }
    }
    /// The streets far below: a green grid on black, with code across it.
    static let codeGround: UIImage = image(512, 512) { g, w, h in
        g.setFillColor(UIColor(hex: 0x010402).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        codeRain(512, 512, cols: 18, seed: 77, clear: true, dim: 0.35).draw(in: CGRect(x: 0, y: 0, width: w, height: h))
        g.setStrokeColor(UIColor(hex: CC.mid).cgColor); g.setLineWidth(4)
        for k in 0...4 { let p = CGFloat(k) * w / 4; g.move(to: CGPoint(x: p, y: 0)); g.addLine(to: CGPoint(x: p, y: h)); g.move(to: CGPoint(x: 0, y: p)); g.addLine(to: CGPoint(x: w, y: p)) }
        g.strokePath()
    }

    /// The box he hurdles: a block of data, black, its faces running with code inside a bright frame.
    static func codeCrate() -> UIImage {
        once("crate\(Place.codeCity.rawValue)") { image(256, 256) { g, w, h in
            g.setFillColor(UIColor(hex: 0x020a04).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            codeRain(256, 256, cols: 9, seed: 9, clear: true).draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            g.setStrokeColor(UIColor(hex: CC.green).cgColor); g.setLineWidth(10); g.stroke(CGRect(x: 6, y: 6, width: w - 12, height: h - 12))
        } }
    }
    /// The block he goes round: a firewall panel, ACCESS DENIED. `lit` is what glows.
    static func codeWall(lit: Bool) -> UIImage {
        once("wall\(Place.codeCity.rawValue).\(lit)") { image(256, 512) { g, w, h in
            g.setFillColor(UIColor(hex: lit ? 0x000000 : 0x030a06).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            codeRain(256, 512, cols: 10, seed: 13, clear: true, dim: lit ? 0.6 : 0.3).draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            let red = UIColor(hex: 0xff3a3a)
            g.setStrokeColor((lit ? red : red.withAlphaComponent(0.8)).cgColor); g.setLineWidth(10); g.stroke(CGRect(x: 8, y: 8, width: w - 16, height: h - 16))
            let ps = NSMutableParagraphStyle(); ps.alignment = .center
            for (k, s) in ["ACCESS", "DENIED"].enumerated() {
                (s as NSString).draw(in: CGRect(x: 0, y: h * 0.62 + CGFloat(k) * 46, width: w, height: 50), withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: 38, weight: .heavy), .foregroundColor: red, .paragraphStyle: ps])
            }
            g.setFillColor(red.cgColor); g.fill(CGRect(x: w * 0.3, y: h * 0.56, width: w * 0.4, height: 8))
        } }
    }
    /// One glyph, white on clear: for the falling code of the weather and the Hacker's rain.
    static let glyph: UIImage = image(48, 64, opaque: false) { g, w, h in
        ("ｱ" as NSString).draw(in: CGRect(x: 4, y: 2, width: w, height: h), withAttributes: [.font: glyphFont(44), .foregroundColor: UIColor.white])
    }
    /// The Hacker's coat: long black leather, a seam down the back, a sheen.
    static let coat: UIImage = image(128, 256) { g, w, h in
        g.setFillColor(UIColor(hex: 0x0a0c0c).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for k in 0..<8 { g.setFillColor(UIColor(white: 1, alpha: k % 2 == 0 ? 0.05 : 0.02).cgColor); g.fill(CGRect(x: CGFloat(k) * w / 8, y: 0, width: w / 16, height: h)) }
        g.setFillColor(UIColor(white: 0, alpha: 0.6).cgColor); g.fill(CGRect(x: w / 2 - 1.5, y: h * 0.35, width: 3, height: h * 0.65))      // the vent
        g.setStrokeColor(UIColor(hex: 0x2a3a2e).cgColor); g.setLineWidth(3); g.stroke(CGRect(x: 1.5, y: 1.5, width: w - 3, height: h - 3))
    }
}
