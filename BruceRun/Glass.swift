// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Glass World: a city made of real glass - clear, colourless, the faint green of the iron in it showing only where it is thick. Towers
// of mirror glass on steel frames that show the sky; a floor of thick glass slabs with the steel beams that hold them up seen through
// them and the sunlight rippling across; quartz, glassware as big as houses, a crystal palace. The crates are blocks of clear glass
// with a coin frozen in each, the walls across the lanes are etched glass screens with his name cut into the frosting and his face
// etched in a glass roundel on top, and in his way: a glass door he walks straight into, a giant clear marble, a falling chandelier,
// and a magnifying glass focusing the sun into a white-hot beam. Nothing in it is coloured but what really is: the sun, gold coins, warm
// lights at night. (The first Glass World, all rainbows and pastel tints, is kept in Removed/2026-10-19-glass-v1.) The pictures and the
// glass itself are here; the shapes are in Scenery (glassWorld), World (its obstacles) and Game (its landmarks).

extension Art {
    enum GL {
        static let clear: UInt32 = 0xeef5f4      // water-white glass, face on
        static let edge: UInt32 = 0x9fc8bd       // what thick glass shows at its edges: the green of the iron in it
        static let smoke: UInt32 = 0x7e898d      // smoked glass
        static let frost: UInt32 = 0xf6f8f8      // frosted: sandblasted or etched
        static let steel: UInt32 = 0xb4bcc0      // brushed steel: the frames, the mullions, the beams
        static let dark: UInt32 = 0x33403f       // dark mirror glass, and the inside of a building seen through it
        static let tints: [UInt32] = [clear, frost, edge, smoke]
    }

    // MARK: The glass itself

    /// Any colour turned into glass: its lightness kept (dark paint is smoked glass, light paint clear) and its hue dropped for the
    /// faint green real glass has. Whatever is asked for, Glass World stays colourless.
    static func glassTint(_ hex: UInt32) -> UIColor {
        let r = CGFloat(hex >> 16 & 0xff) / 255, g = CGFloat(hex >> 8 & 0xff) / 255, b = CGFloat(hex & 0xff) / 255
        let l = 0.3 * r + 0.59 * g + 0.11 * b, k = 0.45 + 0.55 * l
        return UIColor(hex: GL.smoke).mixed(UIColor(hex: GL.clear), k).mixed(UIColor(hex: GL.edge), 0.16)
    }
    /// Clear glass: see-through where he looks straight at it, turning bright and solid towards its edges, where real glass becomes a
    /// mirror and its green shows; the sun's highlights on it stay bright. `base` is how much of it shows face on, `edge` at a
    /// glancing angle.
    static func clearGlass(_ hex: UInt32, base: CGFloat = 0.22, edge: CGFloat = 0.9, glow: CGFloat = 0.03) -> SCNMaterial {
        let m = SCNMaterial(), tint = glassTint(hex)
        m.lightingModel = .physicallyBased
        m.diffuse.contents = tint; m.metalness.contents = 0.0; m.roughness.contents = 0.04
        m.emission.contents = tint; m.emission.intensity = glow
        m.isDoubleSided = true; m.writesToDepthBuffer = false
        let b = String(format: "%.3f", Double(base)), e = String(format: "%.3f", Double(edge))
        m.shaderModifiers = [.fragment: """
        #pragma transparent
        #pragma body
        float facing = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
        float rim = pow(1.0 - facing, 2.4);
        float a = mix(\(b), \(e), rim);
        float3 c = mix(_output.color.rgb, float3(0.60, 0.79, 0.73), rim * 0.4) + float3(rim * 0.22);
        float hl = smoothstep(0.95, 1.7, dot(_output.color.rgb, float3(0.333)));
        _output.color.rgb = c * a + float3(hl * 0.7);
        _output.color.a = min(1.0, a + hl * 0.6);
        """]
        return m
    }
    /// Mirror glass: a curtain wall, lit physically, whose panes show the sky they face. Its painting is the tint of the glass.
    static func glassFinish(_ m: SCNMaterial, metal: CGFloat = 0.62, rough: CGFloat = 0.06) {
        m.lightingModel = .physicallyBased; m.metalness.contents = metal; m.roughness.contents = rough; m.normal.contents = nil
    }
    /// Solid glass: a block of it, glossy and catching the light, but not see-through (an obstacle must be seen).
    static func solidGlass(_ m: SCNMaterial) { m.lightingModel = .physicallyBased; m.metalness.contents = 0.22; m.roughness.contents = 0.05 }

    private static func glFill(_ g: CGContext, _ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }
    private static func glGradient(_ g: CGContext, _ stops: [(CGFloat, UInt32)], from a: CGPoint, to b: CGPoint) {
        let cols = stops.map { UIColor(hex: $0.1).cgColor } as CFArray, locs = stops.map { $0.0 }
        if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: locs) { g.drawLinearGradient(gr, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
    }
    /// A soft glow: white (or a colour) fading out to nothing round a point.
    private static func glGlow(_ g: CGContext, _ c: CGPoint, _ r: CGFloat, _ hex: UInt32 = 0xffffff, _ a: CGFloat = 1) {
        let cols = [UIColor(hex: hex, alpha: a).cgColor, UIColor(hex: hex, alpha: 0).cgColor] as CFArray
        if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 1]) { g.drawRadialGradient(gr, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: []) }
    }
    /// Light sliding across a pane in long diagonal streaks: what makes a flat colour read as glass.
    private static func glStreaks(_ g: CGContext, _ d: inout PaintDice, w: CGFloat, h: CGFloat, n: Int = 3, strength: CGFloat = 0.2) {
        for k in 0..<n {
            let x0 = d.r(-w * 0.4, w), wid = d.r(w * 0.05, w * 0.18), lean = h * 0.5
            g.setFillColor(UIColor(white: 1, alpha: k == 0 ? strength : strength * 0.55).cgColor)
            g.move(to: CGPoint(x: x0, y: h)); g.addLine(to: CGPoint(x: x0 + wid, y: h)); g.addLine(to: CGPoint(x: x0 + wid + lean, y: 0)); g.addLine(to: CGPoint(x: x0 + lean, y: 0)); g.fillPath()
        }
    }

    // MARK: The sky

    /// The sky over Glass World, all round him: a clear day, deep blue overhead paling to a white haze at the horizon, the sun ahead
    /// and to the left with its glare, a few fair-weather clouds low down and high streaks of cirrus. Below the horizon, a calm sea, the
    /// sun's path glittering across it.
    static func glassSky() -> UIImage {
        once("glasssky") { image(2048, 1024) { g, w, h in
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            glGradient(g, [(0, 0x2f63a6), (0.5, 0x4a80c0), (0.74, 0x7caad6), (0.9, 0xafcbe2), (1, 0xdce8f0)], from: .zero, to: CGPoint(x: 0, y: h / 2))      // stops by height above the horizon: 1 - elevation/90
            g.saveGState(); g.clip(to: CGRect(x: 0, y: h / 2, width: w, height: h / 2))      // (clipped: a gradient runs on past its ends, and would paint over the sky)
            glGradient(g, [(0, 0xdfe8ec), (0.06, 0xb4c7d0), (0.35, 0x6f8b99), (1, 0x2c4250)], from: CGPoint(x: 0, y: h / 2), to: CGPoint(x: 0, y: h)); g.restoreGState()
            var d = PaintDice(18)
            for _ in 0..<14 {                                               // cirrus: thin streaks high up, combed by the wind
                let c = at(d.r(0, 360), d.r(28, 62)), len = d.r(120, 320), tilt = d.r(-0.12, 0.12)
                for k in 0..<5 {
                    let y = c.y + CGFloat(k) * 4 - 8, x = c.x + d.r(-20, 20)
                    g.setFillColor(UIColor(white: 1, alpha: d.r(0.06, 0.14)).cgColor)
                    g.saveGState(); g.translateBy(x: x, y: y); g.rotate(by: tilt); g.fillEllipse(in: CGRect(x: -len / 2, y: -2, width: len * d.r(0.6, 1), height: d.r(3, 6))); g.restoreGState()
                }
            }
            for _ in 0..<16 {                                               // fair-weather cumulus near the horizon: heaped white tops, flat grey-shadowed bottoms
                let c = at(d.r(0, 360), d.r(3, 14)), s = d.r(0.5, 1.3), base = c.y + 12 * s
                let puffs: [(CGPoint, CGFloat)] = (0..<8).map { k in (CGPoint(x: c.x + (CGFloat(k) - 3.5) * 15 * s + d.r(-5, 5), y: c.y - (k > 1 && k < 6 ? d.r(6, 18) * s : 0)), d.r(14, 24) * s) }
                g.saveGState(); g.clip(to: CGRect(x: c.x - 200 * s, y: 0, width: 400 * s, height: base))
                for (p, r) in puffs { g.setFillColor(UIColor(hex: 0xc6d0d9).cgColor); g.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)) }       // the shadowed undersides...
                for (p, r) in puffs { g.setFillColor(UIColor(hex: 0xfbfcfd).cgColor); g.fillEllipse(in: CGRect(x: p.x - r * 0.96, y: p.y - r - 5 * s, width: r * 1.92, height: r * 1.9)) }      // ...and the sunlit tops over them
                g.restoreGState()
            }
            let sun = at(150, 34)                                           // the sun and its glare
            glGlow(g, sun, 260, 0xfffaf0, 0.38); glGlow(g, sun, 70, 0xffffff, 0.95)
            g.setFillColor(UIColor.white.cgColor); g.fillEllipse(in: CGRect(x: sun.x - 14, y: sun.y - 14, width: 28, height: 28))
            for _ in 0..<220 {                                              // the sun's path on the sea, glittering
                let p = at(150 + d.r(-9, 9) * d.r(0.3, 1), -d.r(0.6, 34)), l = d.r(6, 40)
                g.setFillColor(UIColor(white: 1, alpha: d.r(0.12, 0.55)).cgColor); g.fill(CGRect(x: p.x - l / 2, y: p.y, width: l, height: 2))
            }
            for _ in 0..<70 {                                               // and long low swells elsewhere
                let p = at(d.r(0, 360), -d.r(1, 40)), l = d.r(40, 160)
                g.setFillColor(UIColor(white: 1, alpha: d.r(0.04, 0.1)).cgColor); g.fill(CGRect(x: p.x - l / 2, y: p.y, width: l, height: 2))
            }
        } }
    }
    /// The light Glass World is lit by, and what all its mirror glass shows: the same sky, small, with the sun bright in it, and towers
    /// standing round the horizon, dark glass and sunlit glass, so a curtain wall has a city to mirror.
    static func glassLight() -> UIImage {
        once("glasslight") { image(512, 256) { g, w, h in
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            glGradient(g, [(0, 0x2f63a6), (0.6, 0x5a8cc6), (0.9, 0xb0cbe2), (1, 0xdce8f0)], from: .zero, to: CGPoint(x: 0, y: h / 2))
            g.saveGState(); g.clip(to: CGRect(x: 0, y: h / 2, width: w, height: h / 2))
            glGradient(g, [(0, 0xc8d6dc), (0.15, 0x6f8792), (1, 0x1e2c34)], from: CGPoint(x: 0, y: h / 2), to: CGPoint(x: 0, y: h)); g.restoreGState()
            var d = PaintDice(5), x: CGFloat = 0
            while x < w {
                let bw = d.r(6, 18), top = at(0, d.r(4, 22)).y, bright = d.next() < 0.3
                glFill(g, bright ? 0xdde6ea : d.pick([0x56656c, 0x6d7d84, 0x3f4c52, 0x8b9aa0]), CGRect(x: x, y: top, width: bw, height: h / 2 - top), bright ? 0.85 : 0.8)
                x += bw + d.r(2, 14)
            }
            let sun = at(150, 34); glGlow(g, sun, 40, 0xffffff, 1); g.setFillColor(UIColor.white.cgColor); g.fillEllipse(in: CGRect(x: sun.x - 6, y: sun.y - 6, width: 12, height: 12))
        } }
    }

    // MARK: Buildings

    /// The side of a glass tower, 8 m square. 0: a curtain wall, each storey a tall pane of blue-grey mirror glass over a dark spandrel,
    /// on a grid of steel mullions, blinds half down behind some panes. 1: ribbon windows of green-grey glass between bands of frosted
    /// glass. 2: clear glass on a steel diagrid, the floors and columns inside seen through it. `lit` paints what glows at night:
    /// offices with their lights on.
    static func glassFacade(_ v: Int, lit: Bool) -> UIImage {
        once("facade\(Place.glass.rawValue).\(v).\(lit)") { image(512, 512) { g, w, h in
            var d = PaintDice(UInt64(v * 13 + 5))
            let all = CGRect(x: 0, y: 0, width: w, height: h), warm: [UInt32] = [0xfff1d6, 0xfff6e8, 0xffe9c8]
            glFill(g, lit ? 0x000000 : [0xc3cacd, 0xe3e9e9, 0x8597a0][v % 3], all)
            switch v % 3 {
            case 0:
                for r in 0..<4 { for c in 0..<4 {
                    let pane = CGRect(x: CGFloat(c) * 128 + 3, y: CGFloat(r) * 128 + 3, width: 122, height: 98), spandrel = CGRect(x: pane.minX, y: pane.maxY + 3, width: 122, height: 21)
                    let on = d.next() < 0.4, shade = d.r(-0.07, 0.07), blind = d.next() < 0.3 ? d.r(0.15, 0.7) : 0
                    if lit {
                        if on { glFill(g, d.pick(warm), pane.insetBy(dx: 4, dy: 4), 0.88); glFill(g, 0xffffff, CGRect(x: pane.minX + 8, y: pane.minY + 6, width: pane.width - 16, height: 5), 0.9) }      // the ceiling lights
                        continue
                    }
                    glGradient(g, [(0, 0x9db1bb), (0.55, 0x7a909b), (1, 0x627884)], from: CGPoint(x: 0, y: pane.minY), to: CGPoint(x: 0, y: pane.maxY))
                    glFill(g, shade > 0 ? 0xffffff : 0x1e2a30, pane, abs(shade))                // no two panes quite flat: each mirrors a little differently
                    glFill(g, 0xc8d0d4, CGRect(x: pane.minX, y: pane.minY, width: pane.width, height: 5), 0.3)      // the ceiling inside, just seen
                    if blind > 0 { glFill(g, 0xd6dcde, CGRect(x: pane.minX, y: pane.minY, width: pane.width, height: pane.height * blind), 0.32) }
                    glGradient(g, [(0, 0x46525a), (1, 0x343e44)], from: CGPoint(x: 0, y: spandrel.minY), to: CGPoint(x: 0, y: spandrel.maxY))
                } }
                if !lit { for k in 0...4 { glFill(g, 0xe2e7ea, CGRect(x: CGFloat(k) * 128 - 3, y: 0, width: 2, height: h), 0.8) } }      // the mullions catch the light down one side
            case 1:
                for r in 0..<4 {
                    let band = CGRect(x: 0, y: CGFloat(r) * 128 + 34, width: w, height: 86)
                    if lit { var x: CGFloat = 8; while x < w { let bw = d.r(40, 120); if d.next() < 0.45 { glFill(g, d.pick(warm), CGRect(x: x, y: band.minY + 8, width: bw, height: band.height - 16), 0.85) }; x += bw + d.r(10, 40) }; continue }
                    glGradient(g, [(0, 0x6e8884), (0.5, 0x52696a), (1, 0x3e5354)], from: CGPoint(x: 0, y: band.minY), to: CGPoint(x: 0, y: band.maxY))
                    glFill(g, 0xffffff, CGRect(x: 0, y: band.minY - 34, width: w, height: 34), 0.25)      // frosted spandrel glass
                    glFill(g, 0xffffff, CGRect(x: 0, y: band.minY - 3, width: w, height: 3), 0.7); glFill(g, 0x8fb8ac, CGRect(x: 0, y: band.minY - 6, width: w, height: 3), 0.6)      // its edge: green, where it is thick
                    for c in 0..<9 { glFill(g, 0xc9d0d2, CGRect(x: CGFloat(c) * 64 - 2, y: band.minY, width: 4, height: band.height)) }
                }
            default:
                if !lit {
                    glGradient(g, [(0, 0xa9bbc1), (0.5, 0x8fa2aa), (1, 0x7d9099)], from: .zero, to: CGPoint(x: 0, y: h))
                    for k in 0..<4 {                                            // through the glass: each floor's slab, and the columns
                        let y = CGFloat(k) * 128
                        glFill(g, 0x4a575d, CGRect(x: 0, y: y + 112, width: w, height: 12), 0.75); glFill(g, 0xd8dee0, CGRect(x: 0, y: y + 124, width: w, height: 4), 0.35)
                        for c in 0..<4 { glFill(g, 0x56646a, CGRect(x: CGFloat(c) * 128 + 54, y: y, width: 14, height: 112), 0.28) }
                    }
                }
                let path = CGMutablePath()
                for k in -4...8 { let x = CGFloat(k) * 128; path.move(to: CGPoint(x: x, y: h)); path.addLine(to: CGPoint(x: x + 256, y: 0)); path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x + 256, y: h)) }
                if lit {
                    for r in 0..<4 { for c in 0..<8 where d.next() < 0.35 { glFill(g, d.pick(warm), CGRect(x: CGFloat(c) * 64 + 4, y: CGFloat(r) * 128 + 10, width: 56, height: 98), 0.8) } }
                    g.addPath(path); g.setStrokeColor(UIColor.black.cgColor); g.setLineWidth(12); g.strokePath()
                } else {
                    g.addPath(path); g.setStrokeColor(UIColor(hex: 0x6f7a80).cgColor); g.setLineWidth(10); g.strokePath()
                    g.addPath(path); g.setStrokeColor(UIColor(hex: 0xd6dcdf).cgColor); g.setLineWidth(6); g.strokePath()
                }
            }
            if !lit { glStreaks(g, &d, w: w, h: h, strength: 0.18) }
        } }
    }
    /// The far edge of the world all round: a city of glass towers pale in the haze, angled crowns and glass domes, and mountains
    /// behind it.
    static func glassHorizon(lit: Bool) -> UIImage {
        once("horizon\(Place.glass.rawValue).\(lit)") { image(2048, 256, opaque: false) { g, w, h in
            var d = PaintDice(29)
            if !lit {
                var x: CGFloat = 0
                while x < w {                                               // the mountains, blue-grey in the distance, lit on one side
                    let bw = d.r(140, 320), top = h - d.r(90, 170), peak = x + bw * d.r(0.35, 0.65)
                    g.setFillColor(UIColor(hex: 0xaebfc9).cgColor); g.move(to: CGPoint(x: x, y: h)); g.addLine(to: CGPoint(x: peak, y: top)); g.addLine(to: CGPoint(x: x + bw, y: h)); g.fillPath()
                    g.setFillColor(UIColor(hex: 0xc6d3db).cgColor); g.move(to: CGPoint(x: peak, y: top)); g.addLine(to: CGPoint(x: x + bw, y: h)); g.addLine(to: CGPoint(x: peak + bw * 0.08, y: h)); g.fillPath()
                    x += bw * d.r(0.55, 0.85)
                }
            }
            var x: CGFloat = 0
            while x < w {
                let bw = d.r(12, 40), bh = d.r(30, 120), kind = Int(d.next() * 5)
                let body = CGRect(x: x, y: h - bh, width: bw, height: bh)
                if lit { for _ in 0..<Int(bh / 14) where d.next() < 0.5 { glFill(g, d.pick([0xfff1d6, 0xfff8ee, 0xffe6c0]), CGRect(x: d.r(body.minX + 2, body.maxX - 5), y: d.r(body.minY + 4, body.maxY - 6), width: 3, height: 3)) }; x += bw + d.r(2, 16); continue }
                let tint: UInt32 = d.pick([0x8b9ba3, 0x9aaab2, 0x7d8e97, 0xa8b6bc, 0x6f8089])
                glFill(g, tint, body); glFill(g, 0xffffff, CGRect(x: body.minX, y: body.minY, width: 2.5, height: bh), 0.45)
                for k in stride(from: body.minY + 6, to: body.maxY, by: 7) { glFill(g, 0x000000, CGRect(x: body.minX, y: k, width: bw, height: 1), 0.06) }      // floor lines
                g.setFillColor(UIColor(hex: tint).cgColor)
                switch kind {
                case 0, 1: g.move(to: CGPoint(x: body.minX, y: body.minY)); g.addLine(to: CGPoint(x: body.maxX, y: body.minY - bw * 0.5)); g.addLine(to: CGPoint(x: body.maxX, y: body.minY)); g.fillPath()      // an angled crown
                case 2: g.fillEllipse(in: CGRect(x: body.minX - 2, y: body.minY - bw * 0.5, width: bw + 4, height: bw))                     // a glass dome
                case 3: glFill(g, 0x9aa3a8, CGRect(x: body.midX - 1, y: body.minY - 36, width: 2, height: 36))                               // a mast
                default: break
                }
                x += bw + d.r(2, 16)
            }
        } }
    }
    /// The floor he runs on: slabs of thick glass. Through them, the steel beams that hold them up; across them, sunlight bent into
    /// ripples; their edges green, as thick glass is. The lanes are etched into it, frosted dashes, and a line of light runs down
    /// both edges.
    static func glassDeck() -> UIImage {
        once("deck\(Place.glass.rawValue)") { image(1024, 1024) { g, w, h in
            glGradient(g, [(0, 0xadc4c3), (0.5, 0x9db7b6), (1, 0xa8c0bf)], from: .zero, to: CGPoint(x: w, y: h))      // thick glass over a drop: darker, and green
            var d = PaintDice(41)
            for k in 0...4 {                                                // under the glass: the steel, a little off the seams (it is deeper down)
                let p = CGFloat(k) * 256 + 14
                glFill(g, 0x4f5c60, CGRect(x: 0, y: p - 9, width: w, height: 18), 0.45); glFill(g, 0x4f5c60, CGRect(x: p - 9, y: 0, width: 18, height: h), 0.45)
                glFill(g, 0xe6ecee, CGRect(x: 0, y: p - 9, width: w, height: 2), 0.25); glFill(g, 0xe6ecee, CGRect(x: p - 9, y: 0, width: 2, height: h), 0.25)
                glFill(g, 0x4f5c60, CGRect(x: 0, y: p + 128 - 4, width: w, height: 8), 0.22)      // a lighter joist across the middle of each slab
            }
            for _ in 0..<44 {                                               // caustics: sunlight bent by the glass into a net of bright lines
                let y0 = d.r(0, h), x0 = d.r(-100, w)
                g.setStrokeColor(UIColor(white: 1, alpha: d.r(0.18, 0.4)).cgColor); g.setLineWidth(d.r(1.5, 3.5))
                g.move(to: CGPoint(x: x0, y: y0)); g.addCurve(to: CGPoint(x: x0 + d.r(160, 320), y: y0 + d.r(-60, 60)), control1: CGPoint(x: x0 + 60, y: y0 + d.r(-70, 70)), control2: CGPoint(x: x0 + 140, y: y0 + d.r(-70, 70))); g.strokePath()
            }
            for k in 0...4 {                                                // the slabs' edges: a bright arris, the green of the thickness, a shadow
                let p = CGFloat(k) * 256
                glFill(g, 0xffffff, CGRect(x: 0, y: p, width: w, height: 3), 0.9); glFill(g, GL.edge, CGRect(x: 0, y: p - 6, width: w, height: 6), 0.75); glFill(g, 0x4f6a64, CGRect(x: 0, y: p - 8, width: w, height: 2), 0.5)
                glFill(g, 0xffffff, CGRect(x: p, y: 0, width: 3, height: h), 0.9); glFill(g, GL.edge, CGRect(x: p - 6, y: 0, width: 6, height: h), 0.75); glFill(g, 0x4f6a64, CGRect(x: p - 8, y: 0, width: 2, height: h), 0.5)
            }
            for u in [0.383, 0.617] as [CGFloat] {                          // between the lanes: etched dashes, frosted white
                var y: CGFloat = 24
                while y < h { glFill(g, 0x8a9a9c, CGRect(x: u * w - 6, y: y + 3, width: 14, height: 190), 0.25); glFill(g, 0xffffff, CGRect(x: u * w - 7, y: y, width: 14, height: 190), 0.8); y += 256 }
            }
            for u in [0.118, 0.882] as [CGFloat] { glFill(g, 0xf2f8f8, CGRect(x: u * w - 18, y: 0, width: 36, height: h), 0.45); glFill(g, 0xffffff, CGRect(x: u * w - 6, y: 0, width: 12, height: h)) }
            glStreaks(g, &d, w: w, h: h, n: 2, strength: 0.12)
        } }
    }
    /// The ground far below: great slabs of dark glass that mirror the sky.
    static let glassGround: UIImage = image(512, 512) { g, w, h in
        glGradient(g, [(0, 0x58676d), (1, 0x46545a)], from: .zero, to: CGPoint(x: w, y: h))
        var d = PaintDice(3)
        for _ in 0..<30 { glFill(g, d.next() < 0.5 ? 0xffffff : 0x1a2428, CGRect(x: d.r(0, w), y: d.r(0, h), width: d.r(40, 160), height: d.r(40, 160)), 0.05) }
        for k in 0...4 { let p = CGFloat(k) * 128; glFill(g, 0xc9d4d8, CGRect(x: 0, y: p - 2, width: w, height: 4), 0.5); glFill(g, 0xc9d4d8, CGRect(x: p - 2, y: 0, width: 4, height: h), 0.5) }
    }
    /// The box he hurdles: a block of clear glass, green at its thick edges, a few bubbles caught in it and a coin frozen in the middle.
    static func glassCrate() -> UIImage {
        once("crate\(Place.glass.rawValue)") { image(256, 256) { g, w, h in
            glGradient(g, [(0, 0xf0f6f5), (0.5, 0xd2e2e0), (1, 0xbfd4d0)], from: .zero, to: CGPoint(x: w, y: h))
            let rim: CGFloat = 20                                               // the thickness, seen edge on: green
            glFill(g, GL.edge, CGRect(x: 0, y: 0, width: w, height: rim), 0.8); glFill(g, GL.edge, CGRect(x: 0, y: h - rim, width: w, height: rim), 0.9)
            glFill(g, GL.edge, CGRect(x: 0, y: rim, width: rim, height: h - rim * 2), 0.8); glFill(g, GL.edge, CGRect(x: w - rim, y: rim, width: rim, height: h - rim * 2), 0.9)
            glFill(g, 0xffffff, CGRect(x: 0, y: 0, width: w, height: 4), 0.95); glFill(g, 0xffffff, CGRect(x: 0, y: 0, width: 4, height: h), 0.8)      // the arrises catch the light
            glFill(g, 0x4f6a64, CGRect(x: 0, y: h - 4, width: w, height: 4), 0.5); glFill(g, 0x4f6a64, CGRect(x: w - 4, y: 0, width: 4, height: h), 0.5)
            g.setStrokeColor(UIColor(white: 1, alpha: 0.6).cgColor); g.setLineWidth(2); g.stroke(CGRect(x: rim, y: rim, width: w - rim * 2, height: h - rim * 2))
            let c = CGRect(x: w / 2 - 44, y: h / 2 - 44, width: 88, height: 88)            // the coin inside, a little paler through the glass
            g.setFillColor(UIColor(hex: 0xe8bc2a, alpha: 0.85).cgColor); g.fillEllipse(in: c); g.setStrokeColor(UIColor(hex: 0xffe88a, alpha: 0.9).cgColor); g.setLineWidth(6); g.strokeEllipse(in: c.insetBy(dx: 8, dy: 8))
            let ps = NSMutableParagraphStyle(); ps.alignment = .center
            ("B" as NSString).draw(in: CGRect(x: c.minX, y: c.minY + 11, width: c.width, height: 70), withAttributes: [.font: UIFont.systemFont(ofSize: 54, weight: .black), .foregroundColor: UIColor(hex: 0xb8860b, alpha: 0.85), .paragraphStyle: ps])
            var d = PaintDice(9)
            for _ in 0..<16 { let r = d.r(1.5, 5), p = CGPoint(x: d.r(28, w - 28), y: d.r(28, h - 28)); g.setStrokeColor(UIColor(white: 1, alpha: 0.65).cgColor); g.setLineWidth(1.2); g.strokeEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)) }
            g.setFillColor(UIColor(white: 1, alpha: 0.3).cgColor); g.move(to: CGPoint(x: 30, y: h)); g.addLine(to: CGPoint(x: 72, y: h)); g.addLine(to: CGPoint(x: w, y: 70)); g.addLine(to: CGPoint(x: w, y: 28)); g.fillPath()
        } }
    }
    /// His face etched into a round of glass, for the crest on top of each wall: the photo sandblasted into the glass, frosted white
    /// where it is light, clear where it is dark, in a ring of brushed steel.
    static func glassFaceWindow() -> UIImage {
        once("wall\(Place.glass.rawValue).face") { image(512, 512, opaque: false) { g, w, h in
            let c = CGPoint(x: w / 2, y: h / 2), R: CGFloat = 214
            g.setFillColor(UIColor(hex: 0xc4d6d4, alpha: 0.62).cgColor); g.fillEllipse(in: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2))
            g.setStrokeColor(UIColor(hex: GL.edge, alpha: 0.9).cgColor); g.setLineWidth(10); g.strokeEllipse(in: CGRect(x: c.x - R + 5, y: c.y - R + 5, width: R * 2 - 10, height: R * 2 - 10))      // the edge of the disc: green
            if let face = etchedPortrait(Int(R * 2)) { face.draw(in: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2)) }
            g.saveGState(); g.addEllipse(in: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2)); g.clip()
            g.setFillColor(UIColor(white: 1, alpha: 0.22).cgColor); g.move(to: CGPoint(x: c.x - R, y: c.y + R * 0.2)); g.addLine(to: CGPoint(x: c.x - R * 0.2, y: c.y - R)); g.addLine(to: CGPoint(x: c.x + R * 0.05, y: c.y - R)); g.addLine(to: CGPoint(x: c.x - R, y: c.y + R * 0.45)); g.fillPath()
            g.restoreGState()
            g.setStrokeColor(UIColor(hex: 0x8a959a).cgColor); g.setLineWidth(22); g.strokeEllipse(in: CGRect(x: 16, y: 16, width: w - 32, height: h - 32))      // the steel ring
            g.setStrokeColor(UIColor(hex: 0xe6ebee).cgColor); g.setLineWidth(5); g.strokeEllipse(in: CGRect(x: 12, y: 12, width: w - 24, height: h - 24))
        } }
    }
    /// The block he goes round: a screen of thick glass in a steel frame, green at its edges, a frosted band across it with his name
    /// left clear in the frosting (the band real glass walls carry so nobody walks into them), and a row of frosted dots under it.
    static func glassWall(lit: Bool) -> UIImage {
        once("wall\(Place.glass.rawValue).\(lit)") { image(256, 512) { g, w, h in
            let frame: CGFloat = 14, pane = CGRect(x: frame, y: frame, width: w - frame * 2, height: h - frame * 2)
            if lit { glFill(g, 0x000000, CGRect(x: 0, y: 0, width: w, height: h)) }
            else {
                glFill(g, 0xa8b2b7, CGRect(x: 0, y: 0, width: w, height: h)); glFill(g, 0xe6ebee, CGRect(x: 0, y: 0, width: w, height: 3)); glFill(g, 0xe6ebee, CGRect(x: 0, y: 0, width: 3, height: h))
                glGradient(g, [(0, 0xdbe7e6), (0.6, 0xc6d8d6), (1, 0xb6cbc8)], from: CGPoint(x: pane.minX, y: pane.minY), to: CGPoint(x: pane.maxX, y: pane.maxY))
                g.saveGState(); g.clip(to: pane); var d = PaintDice(23); glStreaks(g, &d, w: w, h: h, n: 2, strength: 0.3); g.restoreGState()
                g.setStrokeColor(UIColor(hex: GL.edge, alpha: 0.85).cgColor); g.setLineWidth(8); g.stroke(pane.insetBy(dx: 4, dy: 4))
            }
            let band = CGRect(x: pane.minX, y: h * 0.42, width: pane.width, height: 72), ps = NSMutableParagraphStyle(); ps.alignment = .center
            glFill(g, 0xffffff, band, lit ? 0.75 : 0.72)                     // the frosting, his name cut out of it
            ("BRUCE" as NSString).draw(in: CGRect(x: band.minX, y: band.minY + 12, width: band.width, height: 56), withAttributes: [.font: UIFont.systemFont(ofSize: 42, weight: .heavy), .foregroundColor: lit ? UIColor.black : UIColor(hex: 0xc2d4d2), .paragraphStyle: ps])      // clear glass where the letters are
            for k in 0..<9 { let r: CGFloat = 7, x = band.minX + 18 + CGFloat(k) * (band.width - 36) / 8; g.setFillColor(UIColor(white: 1, alpha: lit ? 0.6 : 0.75).cgColor); g.fillEllipse(in: CGRect(x: x - r, y: band.maxY + 26, width: r * 2, height: r * 2)) }
        } }
    }
    /// His photo sandblasted into glass: in grey, the lights frosted white and the darks left clear, with the fine grain of the blasting.
    private static func etchedPortrait(_ n: Int) -> UIImage? {
        guard let photo = Character.faceImage?.cgImage else { return nil }
        var src = [UInt8](repeating: 0, count: n * n * 4)
        guard let ctx = CGContext(data: &src, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let crop = CGFloat(n) * 1.25                                         // a little in on the face: the hair at the top, the chin at the bottom
        ctx.draw(photo, in: CGRect(x: -(crop - CGFloat(n)) / 2, y: -(crop - CGFloat(n)) * 0.6, width: crop, height: crop))
        var out = [UInt8](repeating: 0, count: n * n * 4), d = PaintDice(77)
        let c = Float(n) / 2
        for y in 0..<n { for x in 0..<n {
            let p = (y * n + x) * 4, l = (0.3 * Float(src[p]) + 0.59 * Float(src[p + 1]) + 0.11 * Float(src[p + 2])) / 255
            let dx = Float(x) - c, dy = Float(y) - c, fade = 1 - smooth(0.82, 1.0, sqrt(dx * dx + dy * dy) / c)      // softening to nothing at the rim
            let grain = Float(d.next()) * 0.22 - 0.11, a = max(0, min(1, (smooth(0.18, 0.85, l) + grain) * 0.92)) * fade
            let v = UInt8(255 * a)                                           // premultiplied white
            out[p] = v; out[p + 1] = v; out[p + 2] = v; out[p + 3] = v
        } }
        guard let oc = CGContext(data: &out, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let img = oc.makeImage() else { return nil }
        return UIImage(cgImage: img)
    }

    // MARK: Things in his way, and on him

    /// A clear marble's insides: water-white glass with white ribbons twisting through it and air bubbles caught in it.
    static let marbleCore: UIImage = image(512, 256) { g, w, h in
        glGradient(g, [(0, 0xcfdcdd), (0.5, 0xeef4f4), (1, 0xc6d6d6)], from: .zero, to: CGPoint(x: 0, y: h))
        for k in 0..<3 {
            let off = CGFloat(k) * w / 3
            for (lw, col) in [(30, UIColor(hex: 0x9aaaac, alpha: 0.35)), (22, UIColor(white: 1, alpha: 0.95))] as [(CGFloat, UIColor)] {
                g.setStrokeColor(col.cgColor); g.setLineWidth(lw)
                g.move(to: CGPoint(x: off - w * 0.1, y: 0)); g.addCurve(to: CGPoint(x: off + w * 0.12, y: h), control1: CGPoint(x: off + w * 0.18, y: h * 0.3), control2: CGPoint(x: off - w * 0.12, y: h * 0.7)); g.strokePath()
            }
        }
        var d = PaintDice(12)
        for _ in 0..<26 { let r = d.r(2, 7), p = CGPoint(x: d.r(0, w), y: d.r(20, h - 20)); g.setStrokeColor(UIColor(white: 1, alpha: 0.8).cgColor); g.setLineWidth(1.5); g.strokeEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)) }
    }
    /// The sun brought to a point by a lens: a column of white-hot light, warm where it strikes, fading at both ends.
    static let sunShaft: UIImage = image(64, 256, opaque: false) { g, w, h in
        glGradient(g, [(0, 0xffffff), (0.7, 0xfffaf0), (1, 0xffe2b0)], from: .zero, to: CGPoint(x: 0, y: h))
        g.setBlendMode(.destinationIn)
        let across = [UIColor(white: 1, alpha: 0).cgColor, UIColor(white: 1, alpha: 0.75).cgColor, UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0.75).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
        if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: across, locations: [0, 0.25, 0.5, 0.75, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: w, y: 0), options: []) }
        let along = [UIColor(white: 1, alpha: 0).cgColor, UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
        if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: along, locations: [0, 0.15, 0.85, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h), options: []) }
    }
    /// A wing of clear glass: nearly invisible but for its frosted veins and the dark line of its edge.
    static let glassWing: UIImage = image(256, 256, opaque: false) { g, w, h in
        g.setFillColor(UIColor(hex: 0xe6efef, alpha: 0.38).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        g.setStrokeColor(UIColor(white: 1, alpha: 0.95).cgColor); g.setLineWidth(4)
        for k in 0..<7 { let a = CGFloat(k) / 7 * .pi * 0.5 + 0.1; g.move(to: CGPoint(x: 0, y: h / 2)); g.addLine(to: CGPoint(x: cos(a) * w * 1.3, y: h / 2 - sin(a) * h * 0.9)) ; g.move(to: CGPoint(x: 0, y: h / 2)); g.addLine(to: CGPoint(x: cos(a) * w * 1.3, y: h / 2 + sin(a) * h * 0.9)) }
        g.strokePath()
        g.setStrokeColor(UIColor(hex: 0x6f7d82, alpha: 0.9).cgColor); g.setLineWidth(8); g.stroke(CGRect(x: 0, y: 0, width: w, height: h))
    }
    /// A splinter of glass, for the Crystal Prince's trail: a sliver, pale, with a bright edge.
    static let shard: UIImage = image(64, 64, opaque: false) { g, w, h in
        g.setFillColor(UIColor(white: 1, alpha: 0.55).cgColor); g.move(to: CGPoint(x: w * 0.5, y: 2)); g.addLine(to: CGPoint(x: w * 0.82, y: h * 0.7)); g.addLine(to: CGPoint(x: w * 0.36, y: h - 2)); g.closePath(); g.fillPath()
        g.setStrokeColor(UIColor.white.cgColor); g.setLineWidth(3); g.move(to: CGPoint(x: w * 0.5, y: 2)); g.addLine(to: CGPoint(x: w * 0.82, y: h * 0.7)); g.strokePath()
    }
    /// The PUSH plate on a glass door, and the smudge where somebody's face met it.
    static let glassDoorSign: UIImage = image(256, 512, opaque: false) { g, w, h in
        let ps = NSMutableParagraphStyle(); ps.alignment = .center
        g.setFillColor(UIColor(hex: 0xd8dce4).cgColor); g.fill(CGRect(x: w * 0.3, y: h * 0.52, width: w * 0.4, height: 38))
        ("PUSH" as NSString).draw(in: CGRect(x: w * 0.3, y: h * 0.52 + 6, width: w * 0.4, height: 30), withAttributes: [.font: UIFont.systemFont(ofSize: 24, weight: .heavy), .foregroundColor: UIColor(hex: 0x2a2f3a), .paragraphStyle: ps])
        g.setFillColor(UIColor(white: 1, alpha: 0.5).cgColor); g.fillEllipse(in: CGRect(x: w * 0.36, y: h * 0.22, width: w * 0.28, height: h * 0.15))      // the smudge
        g.fillEllipse(in: CGRect(x: w * 0.33, y: h * 0.3, width: w * 0.1, height: h * 0.05)); g.fillEllipse(in: CGRect(x: w * 0.57, y: h * 0.3, width: w * 0.1, height: h * 0.05))
        for k in 0..<3 { g.setFillColor(UIColor(white: 1, alpha: 0.35).cgColor); g.fill(CGRect(x: w * 0.08 + CGFloat(k) * 18, y: h * 0.08 + CGFloat(k) * 30, width: 6, height: h * 0.5)) }      // where it catches the light
    }
}
