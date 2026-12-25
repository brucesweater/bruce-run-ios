// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// The Song Is the World: a night stage the size of a city, and the music is what holds it up. The towers are the bars of an
// equaliser, their LEDs leaping to a new level on every beat and sinking back (songify: the level is worked out on the faces of the
// towers themselves, so nothing moves but light); the road is a giant piano keyboard, and every step he takes lights the key under
// him and plays its note (Game.songLife); speaker stacks and microphones as tall as houses stand between the towers, a waveform runs
// round the horizon and spotlights sweep the sky. Notes fall onto the road on the beat, and a jump on the beat scores. The music is
// one loop at Sound.songBPM; the pictures are here, the shapes in Scenery (songWorld), World (its obstacles) and Game (songLife).

extension Art {
    enum SG {
        static let night: UInt32 = 0x0e0a1c, panel: UInt32 = 0x16121f, cyan: UInt32 = 0x3ae8ff, pink: UInt32 = 0xff4ac8, amber: UInt32 = 0xffb02a
        static let ivory: UInt32 = 0xf4f2ec, ebony: UInt32 = 0x111114
        static let leds: [UInt32] = [cyan, pink, amber]
        /// The keyboard on the road: seven white keys to each 9.4 m of course (one octave), so a key is this long.
        static let keyLength: Float = 9.4 / 7
    }
    private static func sgFill(_ g: CGContext, _ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }
    private static func sgGlow(_ g: CGContext, _ c: CGPoint, _ r: CGFloat, _ hex: UInt32, _ a: CGFloat) {
        let cols = [UIColor(hex: hex, alpha: a).cgColor, UIColor(hex: hex, alpha: 0).cgColor] as CFArray
        if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 1]) { g.drawRadialGradient(gr, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: []) }
    }

    /// The sky over the stage: deep night, a sound wave running all the way round the horizon in cyan and pink, the beams of
    /// spotlights standing up into it, and a few stars.
    static func songSky() -> UIImage {
        once("songsky") { image(2048, 1024) { g, w, h in
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            let cols = [UIColor(hex: 0x05030c).cgColor, UIColor(hex: 0x1a0c38).cgColor, UIColor(hex: 0x3a1450).cgColor, UIColor(hex: 0x0a0618).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.38, 0.5, 0.62]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h), options: [.drawsAfterEndLocation]) }
            var d = PaintDice(91)
            for _ in 0..<160 { let p = at(d.r(0, 360), d.r(20, 88)), r = d.r(0.6, 1.8); g.setFillColor(UIColor(white: 1, alpha: d.r(0.3, 0.9)).cgColor); g.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)) }
            for k in 0..<14 {                                               // spotlights, fanning up from below the horizon
                let foot = at(CGFloat(k) / 14 * 360 + d.r(-6, 6), -2), lean = d.r(-0.3, 0.3), len = d.r(260, 420), hex = SG.leds[k % 3]
                g.saveGState(); g.translateBy(x: foot.x, y: foot.y); g.rotate(by: lean)
                let beam = [UIColor(hex: hex, alpha: 0.28).cgColor, UIColor(hex: hex, alpha: 0).cgColor] as CFArray
                g.move(to: .zero); g.addLine(to: CGPoint(x: -len * 0.12, y: -len)); g.addLine(to: CGPoint(x: len * 0.12, y: -len)); g.closePath(); g.clip()
                if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: beam, locations: [0, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: -len), options: []) }
                g.restoreGState()
            }
            for (hex, amp, off, lw) in [(SG.pink, 26.0, 1.3, 4.0), (SG.cyan, 34.0, 0.0, 5.0)] as [(UInt32, CGFloat, CGFloat, CGFloat)] {      // the waveform round the horizon
                let y0 = at(0, 6).y
                g.setStrokeColor(UIColor(hex: hex, alpha: 0.9).cgColor); g.setLineWidth(lw); g.setShadow(offset: .zero, blur: 14, color: UIColor(hex: hex).cgColor)
                var x: CGFloat = 0; g.move(to: CGPoint(x: 0, y: y0))
                while x <= w { let env = 0.5 + 0.5 * sin(x / w * .pi * 12 + off); g.addLine(to: CGPoint(x: x, y: y0 + sin(x / 9 + off) * amp * env * (0.6 + 0.4 * sin(x / 37)))); x += 3 }
                g.strokePath(); g.setShadow(offset: .zero, blur: 0, color: nil)
            }
        } }
    }
    static func songLight() -> UIImage {
        once("songlight") { image(256, 128) { g, w, h in
            sgFill(g, 0x140c24, CGRect(x: 0, y: 0, width: w, height: h))
            for k in 0..<12 { sgFill(g, SG.leds[k % 3], CGRect(x: CGFloat(k) * w / 12, y: h * 0.4, width: w / 24, height: h * 0.2), 0.8) }
        } }
    }

    /// The side of an equaliser tower, 8 m square: a dark panel of LED segments in rows, cyan, pink or amber. By day (in the shade of
    /// the stage) they are dark glass; lit, they glow. Which of them are lit at any moment is up to songify.
    static func songFacade(_ v: Int, lit: Bool) -> UIImage {
        once("facade\(Place.song.rawValue).\(v).\(lit)") { image(256, 256) { g, w, h in
            sgFill(g, lit ? 0x000000 : SG.panel, CGRect(x: 0, y: 0, width: w, height: h))
            let hex = SG.leds[v % 3]
            for r in 0..<8 { for c in 0..<2 {
                let seg = UIBezierPath(roundedRect: CGRect(x: CGFloat(c) * 128 + 8, y: CGFloat(r) * 32 + 5, width: 112, height: 22), cornerRadius: 5)
                g.setFillColor(UIColor(hex: hex, alpha: lit ? 1 : 0.22).cgColor); g.addPath(seg.cgPath); g.fillPath()
                if lit { g.setFillColor(UIColor(white: 1, alpha: 0.35).cgColor); g.fill(CGRect(x: CGFloat(c) * 128 + 14, y: CGFloat(r) * 32 + 8, width: 100, height: 4)) }
            } }
        } }
    }
    /// The road: a piano keyboard laid along the course, one octave to the tile - seven white keys across the road, five black ones
    /// over to one side, the lanes in faint dashes, and stage lights down both edges.
    static func songDeck() -> UIImage {
        once("deck\(Place.song.rawValue)") { image(1024, 1024) { g, w, h in
            let kh = h / 7
            for k in 0..<7 {
                let key = CGRect(x: 0, y: CGFloat(k) * kh, width: w, height: kh)
                let cols = [UIColor(hex: 0xfbfaf6).cgColor, UIColor(hex: SG.ivory).cgColor, UIColor(hex: 0xd8d4c8).cgColor] as CFArray
                g.saveGState(); g.clip(to: key)
                if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.8, 1]) { g.drawLinearGradient(gr, start: CGPoint(x: 0, y: key.minY), end: CGPoint(x: 0, y: key.maxY), options: []) }
                g.restoreGState()
                sgFill(g, 0x1a1a1e, CGRect(x: 0, y: key.minY, width: w, height: 4))
            }
            for k in [1, 2, 4, 5, 6] {                                      // the black keys, sitting over the joins
                let r = CGRect(x: 0, y: CGFloat(k) * kh - kh * 0.32, width: w * 0.58, height: kh * 0.64)
                sgFill(g, SG.ebony, r); sgFill(g, 0x3a3a42, CGRect(x: r.minX, y: r.minY + 6, width: r.width - 10, height: 6)); sgFill(g, 0x000000, CGRect(x: r.maxX - 10, y: r.minY, width: 10, height: r.height), 0.6)
            }
            for u in [0.383, 0.617] as [CGFloat] { var y: CGFloat = 30; while y < h { sgFill(g, 0x8a7aa8, CGRect(x: u * w - 4, y: y, width: 8, height: 60), 0.55); y += 128 } }
            sgFill(g, SG.cyan, CGRect(x: 0.118 * w - 6, y: 0, width: 12, height: h)); sgFill(g, SG.pink, CGRect(x: 0.882 * w - 6, y: 0, width: 12, height: h))
        } }
    }
    /// The floor of the stage far below: black, a grid of light in it like a dance floor.
    static let songGround: UIImage = image(256, 256) { g, w, h in
        g.setFillColor(UIColor(hex: 0x0a0812).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for k in 0...4 { let p = CGFloat(k) * 64; g.setFillColor(UIColor(hex: [SG.cyan, SG.pink][k % 2], alpha: 0.5).cgColor); g.fill(CGRect(x: p - 1.5, y: 0, width: 3, height: h)); g.fill(CGRect(x: 0, y: p - 1.5, width: w, height: 3)) }
    }
    /// The skyline: rows of equaliser bars, far off, dark - and lit, their LEDs.
    static func songHorizon(lit: Bool) -> UIImage {
        once("horizon\(Place.song.rawValue).\(lit)") { image(2048, 256, opaque: false) { g, w, h in
            var d = PaintDice(33), x: CGFloat = 0, k = 0
            while x < w {
                let bw = d.r(10, 18), bh = d.r(30, 200) * (0.5 + 0.5 * abs(sin(x / 90)))
                if lit { var y = h - 6; while y > h - bh { sgFill(g, SG.leds[k % 3], CGRect(x: x + 1, y: y - 4, width: bw - 2, height: 4), 0.9); y -= 7 } }
                else { sgFill(g, 0x120e1e, CGRect(x: x, y: h - bh, width: bw, height: bh)) }
                x += bw + 3; k += 1
            }
        } }
    }
    /// The box he hurdles: a speaker cabinet - black, two drivers, a grille.
    static func songCrate() -> UIImage {
        once("crate\(Place.song.rawValue)") { image(256, 256) { g, w, h in
            sgFill(g, 0x18161e, CGRect(x: 0, y: 0, width: w, height: h))
            for (cy, r) in [(h * 0.3, 52.0), (h * 0.72, 38.0)] as [(CGFloat, CGFloat)] {
                g.setFillColor(UIColor(hex: 0x2a2832).cgColor); g.fillEllipse(in: CGRect(x: w / 2 - r - 8, y: cy - r - 8, width: (r + 8) * 2, height: (r + 8) * 2))
                g.setFillColor(UIColor(hex: 0x0a0a0e).cgColor); g.fillEllipse(in: CGRect(x: w / 2 - r, y: cy - r, width: r * 2, height: r * 2))
                g.setFillColor(UIColor(hex: 0x3a3842).cgColor); g.fillEllipse(in: CGRect(x: w / 2 - r * 0.3, y: cy - r * 0.3, width: r * 0.6, height: r * 0.6))
            }
            g.setStrokeColor(UIColor(hex: 0x4a4852).cgColor); g.setLineWidth(6); g.stroke(CGRect(x: 6, y: 6, width: w - 12, height: h - 12))
        } }
    }
    /// The block he goes round: an amplifier stack, grille cloth and a lit badge with his name on it.
    static func songWall(lit: Bool) -> UIImage {
        once("wall\(Place.song.rawValue).\(lit)") { image(256, 512) { g, w, h in
            sgFill(g, lit ? 0x000000 : 0x1a1820, CGRect(x: 0, y: 0, width: w, height: h))
            if !lit {
                for k in 0..<3 { let r = CGRect(x: 14, y: 20 + CGFloat(k) * 160, width: w - 28, height: 140); sgFill(g, 0x2a2632, r); for j in 0..<28 { sgFill(g, 0x1e1c24, CGRect(x: r.minX, y: r.minY + CGFloat(j) * 5, width: r.width, height: 2)) } }
            }
            let badge = CGRect(x: 40, y: 34, width: w - 80, height: 40), ps = NSMutableParagraphStyle(); ps.alignment = .center
            g.setFillColor(UIColor(hex: SG.pink).cgColor); g.addPath(UIBezierPath(roundedRect: badge, cornerRadius: 8).cgPath); g.fillPath()
            ("BRUCE" as NSString).draw(in: CGRect(x: badge.minX, y: badge.minY + 4, width: badge.width, height: 34), withAttributes: [.font: UIFont.italicSystemFont(ofSize: 28), .foregroundColor: UIColor.white, .paragraphStyle: ps])
            for k in 0..<6 { g.setFillColor(UIColor(hex: SG.leds[k % 3]).cgColor); g.fillEllipse(in: CGRect(x: 30 + CGFloat(k) * 36, y: h - 30, width: 12, height: 12)) }
        } }
    }
    /// The sides of the course's own blocks: stacked stage risers, black, with a strip of LEDs in each.
    static func songRiser() -> UIImage {
        once("songriser") { image(256, 256) { g, w, h in
            sgFill(g, 0x121018, CGRect(x: 0, y: 0, width: w, height: h))
            for k in 0..<4 { sgFill(g, 0x26222e, CGRect(x: 0, y: CGFloat(k) * 64, width: w, height: 3)); sgFill(g, SG.leds[k % 3], CGRect(x: 0, y: CGFloat(k) * 64 + 28, width: w, height: 5), 0.9) }
        } }
    }

    /// A quaver, white, for the notes drifting in the air (tinted by the particles).
    static let musicNote: UIImage = image(64, 64, opaque: false) { g, w, h in
        g.setFillColor(UIColor.white.cgColor)
        g.saveGState(); g.translateBy(x: w * 0.36, y: h * 0.76); g.rotate(by: -0.4); g.fillEllipse(in: CGRect(x: -13, y: -9, width: 26, height: 18)); g.restoreGState()
        g.fill(CGRect(x: w * 0.36 + 9, y: h * 0.14, width: 5, height: h * 0.62))
        g.move(to: CGPoint(x: w * 0.36 + 14, y: h * 0.14)); g.addCurve(to: CGPoint(x: w * 0.86, y: h * 0.5), control1: CGPoint(x: w * 0.7, y: h * 0.22), control2: CGPoint(x: w * 0.95, y: h * 0.34))
        g.addCurve(to: CGPoint(x: w * 0.36 + 14, y: h * 0.3), control1: CGPoint(x: w * 0.8, y: h * 0.36), control2: CGPoint(x: w * 0.62, y: h * 0.3)); g.fillPath()
    }
    /// The face of a bass drum: white skin, his name across it in a ring of stars.
    static func songDrumHead() -> UIImage {
        once("songdrum") { image(256, 256) { g, w, h in
            g.setFillColor(UIColor(hex: 0xf4f2ec).cgColor); g.fillEllipse(in: CGRect(x: 0, y: 0, width: w, height: h))
            g.setStrokeColor(UIColor(hex: SG.pink).cgColor); g.setLineWidth(10); g.strokeEllipse(in: CGRect(x: 30, y: 30, width: w - 60, height: h - 60))
            let ps = NSMutableParagraphStyle(); ps.alignment = .center
            ("BRUCE" as NSString).draw(in: CGRect(x: 0, y: h / 2 - 30, width: w, height: 60), withAttributes: [.font: UIFont.systemFont(ofSize: 46, weight: .black), .foregroundColor: UIColor(hex: 0x16121f), .paragraphStyle: ps])
        } }
    }

    /// A mirror ball's skin: hundreds of little square mirrors, each catching a different light.
    static let discoTiles: UIImage = image(512, 256) { g, w, h in
        var d = PaintDice(5)
        g.setFillColor(UIColor(hex: 0x2a2a32).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for r in 0..<16 { for c in 0..<32 {
            let lit = d.next(), hex: UInt32 = lit > 0.93 ? 0xffffff : lit > 0.85 ? SG.leds[Int(d.next() * 3) % 3] : 0x9a9aa8
            g.setFillColor(UIColor(hex: hex, alpha: lit > 0.85 ? 1 : CGFloat(0.4 + lit * 0.5)).cgColor); g.fill(CGRect(x: CGFloat(c) * 16 + 1, y: CGFloat(r) * 16 + 1, width: 14, height: 14))
        } }
    }

    // MARK: The beat



    /// Puts the equaliser in a material: everything on a face above this moment's level goes dark, a peak light rides just over it,
    /// and the level jumps to a new height for each column on every beat and sinks back until the next.
    static func songify(_ m: SCNMaterial) {
        m.shaderModifiers = [.fragment: songShader]; m.setValue(NSNumber(value: Float(0)), forKey: "beatT"); m.setValue(NSNumber(value: Float(0)), forKey: "groundY")
        if !songMats.contains(where: { $0.m === m }) { songMats.append(WeakMat(m: m)) }
    }
    /// A material that was The Song Is the World's goes back to being still.
    static func unsong(_ m: SCNMaterial) { if songMats.contains(where: { $0.m === m }) { m.shaderModifiers = nil; songMats.removeAll { $0.m === m } } }
    private struct WeakMat { weak var m: SCNMaterial? }
    private static var songMats: [WeakMat] = []                           // held weakly: a city's scenery, let go, takes its towers' materials with it
    static func setBeat(_ t: Float, ground: Float) {
        songMats.removeAll { $0.m == nil }
        let b = NSNumber(value: t), gy = NSNumber(value: ground)
        for w in songMats { w.m?.setValue(b, forKey: "beatT"); w.m?.setValue(gy, forKey: "groundY") }
    }
    private static let songShader = """
    #pragma arguments
    float beatT;
    float groundY;
    #pragma body
    float3 wp = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
    float cell = floor(wp.x / 5.0) * 17.13 + floor(wp.z / 5.0) * 5.71;
    float base = fract(sin(cell) * 43758.5453);
    float jump = fract(sin(cell + floor(beatT) * 3.17) * 23421.631);
    float f = fract(beatT);
    float level = groundY + (5.0 + 44.0 * mix(base, jump, 0.75)) * (1.0 - 0.6 * f * f);
    float on = 1.0 - smoothstep(level - 0.3, level + 0.3, wp.y);
    float peak = 1.0 - smoothstep(0.2, 0.9, abs(wp.y - (level + 1.6)));
    _output.color.rgb = _output.color.rgb * (0.12 + 0.88 * on) + float3(1.0, 0.95, 0.98) * peak * 0.55;
    """
}
