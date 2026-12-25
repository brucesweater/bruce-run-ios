// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// The Starry Night: a city that is painted rather than built. Everything in it - the sky, the village, the hills, the roofs he runs
// on, the things in his way - is laid on in short loaded strokes of oil paint, the way Van Gogh painted Saint-Rémy in June 1889:
// a sky that flows like water round its stars, a blue village with a few windows lit, a cypress like a dark flame. The colours are
// the ones read off the canvas for the Wet Paint gallery. This file paints the pictures; World, Scenery and Game build with them.

extension Art {
    /// Van Gogh's tubes of colour, read off the canvas.
    enum VG {
        static let night: [UInt32] = [0x0b1035, 0x122264, 0x1e429c, 0x3f7ac7, 0x8abbdc, 0xe8edd8]      // the sky, dark to light
        static let warm: [UInt32] = [0xb0d7c1, 0xe2eab8, 0xf5e68d, 0xf7ce46, 0xf4ae32, 0xf08f27]       // the haloes of the yellow stars
        static let cool: [UInt32] = [0x95c6de, 0xc1dee3, 0xe0ecde, 0xf2f4e0, 0xfbf9e9, 0xfffdf1]       // and of the white ones
        static let cypress: [UInt32] = [0x050908, 0x0a120e, 0x0f1c14, 0x152819, 0x1c341a, 0x24160c, 0x3b2a12, 0x45441a]
        static let walls: [UInt32] = [0x3b5f9e, 0x2e4d86, 0x5578b2, 0x7797c6, 0x24406f, 0x6a86a8, 0x8aa6c9]
        static let roofs: [UInt32] = [0x16264f, 0x1d3266, 0x26407a, 0x1e4a57, 0x2d2a4f, 0x1b2f60, 0x23386e, 0x6e442a]
        static let hills: [UInt32] = [0x1a2350, 0x243a7a, 0x2f5a8a, 0x2a6a7a, 0x3a3a7a, 0x4a5aa0]
        static let chrome: UInt32 = 0xf4c84a, ink: UInt32 = 0x0d1838, cream: UInt32 = 0xefe6cf
    }

    /// A painter's dice: seeded, so a picture comes out the same every time it is painted.
    struct PaintDice {
        private var s: UInt64
        init(_ seed: UInt64) { s = seed &* 0x9E3779B97F4A7C15 | 1 }
        mutating func next() -> CGFloat { s = s &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((s >> 33) % 1_000_000) / 1_000_000 }
        mutating func r(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * next() }
        mutating func pick<T>(_ a: [T]) -> T { a[min(a.count - 1, Int(next() * CGFloat(a.count)))] }
    }

    /// A colour `v` (0...1) of the way along a ramp of colours.
    static func ramp(_ r: [UInt32], _ v: CGFloat) -> UIColor {
        let t = min(1, max(0, v)) * CGFloat(r.count - 1), i = min(r.count - 2, Int(t))
        return UIColor(hex: r[i]).mixed(UIColor(hex: r[i + 1]), t - CGFloat(i))
    }
    private static func hash(_ x: Int, _ y: Int, _ seed: Int) -> CGFloat {
        var h = UInt32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ seed &* 1442695041)
        h = (h ^ (h >> 13)) &* 1274126177; return CGFloat((h ^ (h >> 16)) % 100000) / 100000
    }
    /// Smooth noise, 0...1.
    static func vnoise(_ x: CGFloat, _ y: CGFloat, _ seed: Int = 0) -> CGFloat {
        let ix = Int(floor(x)), iy = Int(floor(y)), fx = x - floor(x), fy = y - floor(y), u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy)
        let a = hash(ix, iy, seed), b = hash(ix + 1, iy, seed), c = hash(ix, iy + 1, seed), d = hash(ix + 1, iy + 1, seed)
        return (a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v
    }

    /// One loaded brush dragged across the canvas: a short stroke from `a` to `b`, bowed out towards `ctl`, `wid` wide. Where the paint
    /// stands up along one edge it catches the light, and the other edge falls into shadow: impasto under a raking gallery lamp.
    static func stroke(_ g: CGContext, _ a: CGPoint, _ b: CGPoint, _ ctl: CGPoint, _ wid: CGFloat, _ c: UIColor, ridge: CGFloat = 0.3) {
        g.setLineCap(.round); g.setLineWidth(wid); g.setStrokeColor(c.cgColor)
        g.move(to: a); g.addQuadCurve(to: b, control: ctl); g.strokePath()
        guard ridge > 0 else { return }
        let dx = b.x - a.x, dy = b.y - a.y, l = max(0.001, hypot(dx, dy)), nx = -dy / l * wid * 0.24, ny = dx / l * wid * 0.24
        func shifted(_ p: CGPoint, _ k: CGFloat) -> CGPoint { CGPoint(x: p.x + nx * k, y: p.y + ny * k) }
        g.setLineWidth(wid * 0.26)
        g.setStrokeColor(c.mixed(.white, ridge).cgColor)
        g.move(to: shifted(CGPoint(x: a.x + dx * 0.12, y: a.y + dy * 0.12), 1)); g.addQuadCurve(to: shifted(CGPoint(x: b.x - dx * 0.2, y: b.y - dy * 0.2), 1), control: shifted(ctl, 1)); g.strokePath()
        g.setStrokeColor(c.mixed(.black, ridge * 0.7).cgColor)
        g.move(to: shifted(CGPoint(x: a.x + dx * 0.2, y: a.y + dy * 0.2), -1.1)); g.addQuadCurve(to: shifted(b, -1.1), control: shifted(ctl, -1.1)); g.strokePath()
    }
    /// A stroke laid at `p`, `len` long, heading `ang` and bending by `bend` (a fraction of its length).
    static func dab(_ g: CGContext, _ p: CGPoint, _ ang: CGFloat, _ len: CGFloat, _ wid: CGFloat, _ c: UIColor, bend: CGFloat = 0, ridge: CGFloat = 0.3) {
        let dx = cos(ang) * len / 2, dy = sin(ang) * len / 2
        stroke(g, CGPoint(x: p.x - dx, y: p.y - dy), CGPoint(x: p.x + dx, y: p.y + dy), CGPoint(x: p.x - sin(ang) * bend * len, y: p.y + cos(ang) * bend * len), wid, c, ridge: ridge)
    }
    /// Covers a picture with strokes that follow a current (`dir` gives the heading at a point) in colours `col` picks for each.
    static func flow(_ g: CGContext, _ w: CGFloat, _ h: CGFloat, count: Int, seed: UInt64, len: ClosedRange<CGFloat>, wid: ClosedRange<CGFloat>, ridge: CGFloat = 0.28,
                     wrap: Bool = true, dir: (CGFloat, CGFloat) -> CGFloat, col: (CGFloat, CGFloat, inout PaintDice) -> UIColor) {
        var d = PaintDice(seed)
        for _ in 0..<count {
            let x = d.next() * w, y = d.next() * h, l = d.r(len.lowerBound, len.upperBound), a0 = dir(x, y)
            let a1 = dir(x + cos(a0) * l * 0.5, y + sin(a0) * l * 0.5), bend = max(-0.35, min(0.35, sin(a1 - a0) * 0.5))
            let c = col(x, y, &d), wd = d.r(wid.lowerBound, wid.upperBound), ox: CGFloat = wrap ? (x < l ? w : x > w - l ? -w : 0) : 0
            dab(g, CGPoint(x: x, y: y), a0, l, wd, c, bend: bend, ridge: ridge)
            if ox != 0 { dab(g, CGPoint(x: x + ox, y: y), a0, l, wd, c, bend: bend, ridge: ridge) }      // across the seam where the picture wraps round
        }
    }

    /// A picture kept on disk once painted: the big ones take a while, and they never change.
    static func kept(_ name: String, _ make: () -> UIImage) -> UIImage {
        let url = keptURL(name)
        if let img = UIImage(contentsOfFile: url.path) { return img }
        let t0 = CACurrentMediaTime(), img = make()
        #if DEBUG
        NSLog("BR painted %@ in %.1f s", name, CACurrentMediaTime() - t0)
        #endif
        if let data = img.jpegData(compressionQuality: 0.92) { try? data.write(to: url) }
        return img
    }
    static func keptURL(_ name: String) -> URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("paint-\(name).jpg") }

    // MARK: The sky

    /// What turns in the sky: the great double swirl, the moon, and the stars, each where it stands (degrees round from the north and
    /// up from the horizon) with its size and which way it turns. Kind 0 a swirl, 1 a yellow star, 2 a white one, 3 the moon.
    private struct Cell { let lon: CGFloat, el: CGFloat, R: CGFloat, spin: CGFloat, kind: Int }
    private static let skyCells: [Cell] = {
        // Laid out as on the canvas, round the way he runs (170 degrees on this picture; it is seen from inside, so higher longitudes are
        // to his left): the two great swirls locked together in the middle, the moon up on the right, the morning star low on the left
        // by the cypress, and the eleven stars round them. Behind him, for the menu, a second swirl and moon.
        // A phone held upright sees only some thirty degrees of sky across, so the painting is composed into that window: the great
        // swirl in the middle with its smaller partner locked into it, the moon up on the right, the morning star low on the left by
        // the cypress, the stars round about. Behind him (for the menu) the same again, and swirls and stars all the way round.
        var c: [Cell] = []
        for (ahead, flip) in [(CGFloat(170), CGFloat(1)), (350, -1)] {
            func at(_ dl: CGFloat, _ el: CGFloat, _ R: CGFloat, _ spin: CGFloat, _ kind: Int) { c.append(Cell(lon: ahead + dl * flip, el: el, R: R, spin: spin, kind: kind)) }
            // (what he sees ahead is about 35 degrees across and 28 up: the whole canvas has to fit in that)
            at(2, 17, 6.5, 1, 0); at(-9, 9.5, 4.2, -1, 0)                       // the two swirls, turning against each other
            at(-14, 23, 4.5, -1, 3)                                             // the moon
            at(6, 7.5, 2.6, 1, 2)                                               // the morning star, low, just right of the cypress
            for (dl, el, R) in [(15, 22, 2.4), (-6, 26.5, 2.2), (6, 27, 2.0), (-20, 12, 2.4), (-3, 4.5, 1.9), (-12, 3.5, 1.8), (19, 30, 2.2), (-22, 31, 2.2), (24, 14, 2.4), (-26, 22, 2.2)] as [(CGFloat, CGFloat, CGFloat)] { at(dl, el, R, el.truncatingRemainder(dividingBy: 2) < 1 ? 1 : -1, 1) }
        }
        for (lon, el, R, spin) in [(80, 26, 11, -1), (260, 24, 11, 1), (40, 30, 9, 1), (300, 30, 9, -1), (120, 18, 8, 1), (220, 20, 8, -1)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] { c.append(Cell(lon: lon, el: el, R: R, spin: spin, kind: 0)) }
        var d = PaintDice(18890618)
        var tries = 0
        while c.count < 70 && tries < 4000 {
            tries += 1
            let lon = d.r(0, 360), el = d.r(6, 55), R = d.r(2.2, 3.8)
            if c.contains(where: { s in let dl = min(abs(s.lon - lon), 360 - abs(s.lon - lon)) * cos(el * .pi / 180); return hypot(dl, s.el - el) < s.R + R + 5 }) { continue }
            c.append(Cell(lon: lon, el: el, R: R, spin: d.next() < 0.5 ? 1 : -1, kind: d.next() < 0.2 ? 2 : 1))
        }
        return c
    }()

    /// The upper half of the sky, horizon to zenith, all the way round (4096 x 1024, a degree to every 11.4 pixels): laid on as an
    /// underpainting and then some 36,000 strokes that ride a current - the wind blowing along the horizon, curling into the swirls and
    /// running in rings round every star - each lane of the current keeping its own colour, and haloes of yellow and white round the stars.
    /// How high the painted sky goes: from the horizon to this many degrees up (above it the top row is stretched over the crown).
    static let skyTop: CGFloat = 60
    static func starrySky() -> UIImage {
        // It takes several seconds to paint, so the app carries it ready-made (Real/starry_sky.jpg, painted by this code and copied out of
        // the simulator's caches); only if that is missing is it painted here, once, and kept. Change the painting and copy it out again.
        return once("starrysky") {
            if let path = realFile("starry_sky"), let img = UIImage(contentsOfFile: path) { return img }
            return kept("starrysky-v6") { paintSky(6144, 1024, strokes: 54000) }
        }
    }
    /// The same sky, small and wrapped round the whole sphere, to light the city with.
    static func starryLight() -> UIImage {
        once("starrylight") { image(512, 256) { g, w, h in
            g.setFillColor(UIColor(hex: 0x0d1440).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h / 2))
            starrySky().draw(in: CGRect(x: 0, y: h / 2 * (1 - skyTop / 90), width: w, height: h / 2 * skyTop / 90))
            g.setFillColor(UIColor(hex: 0x0e1630).cgColor); g.fill(CGRect(x: 0, y: h / 2, width: w, height: h / 2))
        } }
    }
    private static func paintSky(_ W: Int, _ H: Int, strokes: Int) -> UIImage {
        let cells = skyCells, ppd = CGFloat(W) / 360, rad = CGFloat.pi / 180      // as many pixels to a degree up as round
        let moon = cells.first { $0.kind == 3 }!
        func sky(_ x: CGFloat, _ y: CGFloat) -> (lon: CGFloat, el: CGFloat) { (x / ppd, skyTop - y / ppd) }
        func local(_ c: Cell, _ lon: CGFloat, _ el: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
            var dl = lon - c.lon; if dl > 180 { dl -= 360 } else if dl < -180 { dl += 360 }
            let dx = dl * cos(el * rad), dy = el - c.el; return (dx, dy, hypot(dx, dy))
        }
        /// Which way the paint runs here, as (east, north).
        func current(_ lon: CGFloat, _ el: CGFloat) -> (CGFloat, CGFloat) {
            var e: CGFloat = 1, n = 0.3 * sin(lon * 0.05 + el * 0.09) + 0.2 * sin(lon * 0.021 - el * 0.17 + 1.3) + 0.12 * sin(lon * 0.13 + 2)
            for c in cells {
                let (dx, dy, r) = local(c, lon, el), reach = c.kind == 0 ? c.R * 1.25 : c.R * 1.8
                guard r < reach * 1.8 else { continue }
                let w = exp(-pow(r / reach, 2) * 1.3), k = 1 / max(r, 0.01), inward: CGFloat = c.kind == 0 ? 0.24 : 0.04
                let te = -dy * k * c.spin - dx * k * inward, tn = dx * k * c.spin - dy * k * inward
                e = e * (1 - w) + te * w * 1.7; n = n * (1 - w) + tn * w * 1.7
            }
            let l = max(0.0001, hypot(e, n)); return (e / l, n / l)
        }
        func heading(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
            let (lon, el) = sky(x, y), (e, n) = current(lon, el)
            return atan2(-n, e / max(0.3, cos(el * rad)))
        }
        func colour(_ x: CGFloat, _ y: CGFloat, _ d: inout PaintDice) -> UIColor {
            let (lon, el) = sky(x, y), jit = d.r(-0.05, 0.05)
            let (_, _, dm) = local(moon, lon, el)
            let light = 0.26 + 0.5 * exp(-pow((el - 6.5) / 4.4, 2)) - 0.24 * smoothCG(18, 80, el) + 0.14 * exp(-pow(dm / 26, 2))
            let lane = floor(vnoise(lon * 0.07, el * 0.3, 3) * 7) / 7                      // each lane of the current keeps one colour
            var c = ramp(VG.night, lane * 0.7 + light * 0.62 - 0.12 + jit)
            for s in cells {
                let (_, _, r) = local(s, lon, el)
                if s.kind == 0 {                                            // a swirl: pale lanes of cream and sky blue winding in among the dark ones
                    guard r < s.R else { continue }
                    if Int(r / (s.R * 0.17) + lane * 2) % 3 == 0 { c = c.mixed(ramp(VG.cool, d.r(0.05, 0.4)), 0.5 * (1 - r / s.R)) }
                    continue
                }
                let g = 1 - r / (s.R * 1.8)
                guard g > 0 else { continue }
                // the halo: rings of the star's own colour turn about with rings of pale blue, lightening towards the heart
                let ring = Int(r / (s.R * 0.22)), tone = s.kind == 2 ? ramp(VG.cool, g + jit) : ramp(VG.warm, g * (s.kind == 3 ? 0.86 : 0.9) + (s.kind == 3 ? 0.12 : 0) + jit * 1.3)
                let wgt = min(1, max(0, (g * 1.7 - lane * 0.3) / 0.35))
                c = c.mixed(ring % 2 == 0 ? tone : ramp(VG.night, 0.62 + g * 0.3 + jit), ring % 2 == 0 ? wgt : wgt * 0.75)
            }
            if d.next() < 0.07 && light < 0.5 { c = c.mixed(UIColor(hex: 0x33898a), 0.42) }     // the odd stroke of green in the blue
            return c
        }
        return image(W, H) { g, w, h in
            // the underpainting: the sky's broad tones, thinly
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0x0d1440).cgColor, UIColor(hex: 0x1a3478).cgColor, UIColor(hex: 0x3a6aa8).cgColor, UIColor(hex: 0x9cc0cc).cgColor] as CFArray, locations: [0, 0.55, 0.88, 1])!
            g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [])
            flow(g, w, h, count: strokes / 6, seed: 7, len: 50...90, wid: 16...24, ridge: 0, dir: heading, col: colour)
            flow(g, w, h, count: strokes, seed: 1889, len: 18...38, wid: 6...10, ridge: 0.18, dir: heading, col: colour)
            // the hearts of the stars and the moon: solid, in arcs of thick paint round the centre
            var d = PaintDice(616)
            for c in cells where c.kind != 0 {
                let cx = c.lon * ppd, cy = (skyTop - c.el) * ppd, k = 1 / max(0.35, cos(c.el * rad)), core = c.R * (c.kind == 3 ? 0.42 : 0.3) * ppd
                for ox in [0, cx < core * 3 ? w : cx > w - core * 3 ? -w : 0] as [CGFloat] {
                    let centre = CGPoint(x: cx + ox, y: cy)
                    let inner = c.kind == 2 ? UIColor(hex: 0xfdfbec) : UIColor(hex: 0xf4a32b), outer = c.kind == 2 ? UIColor(hex: 0xe3eee0) : UIColor(hex: 0xf8d14c)
                    g.setFillColor(outer.cgColor); g.fillEllipse(in: CGRect(x: centre.x - core * k, y: centre.y - core, width: 2 * core * k, height: 2 * core))
                    for _ in 0..<Int(core * 1.6) {                          // arcs of paint laid round and round
                        let rr = d.r(0.1, 0.95) * core, a = d.r(0, 2 * .pi), p = CGPoint(x: centre.x + cos(a) * rr * k, y: centre.y + sin(a) * rr)
                        dab(g, p, a + .pi / 2, d.r(core * 0.3, core * 0.7), d.r(3, 6), inner.mixed(outer, rr / core + d.r(-0.2, 0.2)), bend: 0.15 * c.spin, ridge: 0.35)
                    }
                    if c.kind == 3 {                                        // the moon's crescent, orange inside its yellow
                        g.saveGState(); g.addEllipse(in: CGRect(x: centre.x - core * k * 0.74, y: centre.y - core * 0.74, width: 2 * core * k * 0.74, height: 2 * core * 0.74)); g.clip()
                        g.setFillColor(UIColor(hex: 0xe3701a).cgColor); g.fill(CGRect(x: centre.x - core * k, y: centre.y - core, width: 2 * core * k, height: 2 * core))
                        g.setFillColor(UIColor(hex: 0xf8d14c).cgColor); g.fillEllipse(in: CGRect(x: centre.x - core * k * 0.42, y: centre.y - core * 0.66, width: 2 * core * k * 0.62, height: 2 * core * 0.62))
                        for _ in 0..<40 { let a = d.r(0, 2 * .pi), rr = d.r(0.2, 0.7) * core; dab(g, CGPoint(x: centre.x + cos(a) * rr * k, y: centre.y + sin(a) * rr), a + .pi / 2, core * 0.35, 4, UIColor(hex: 0xf09a2a).mixed(UIColor(hex: 0xe3701a), d.next()), ridge: 0.3) }
                        g.restoreGState()
                    }
                    if ox == 0 && !(cx < core * 3 || cx > w - core * 3) { break }
                }
            }
        }
    }
    static func smoothCG(_ a: CGFloat, _ b: CGFloat, _ x: CGFloat) -> CGFloat { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }

    // MARK: The village and its land

    /// Painted surfaces for the Starry Night's buildings, trees, hills and fields.
    static func vgSkin(_ k: String) -> UIImage {
        func painted(_ w: Int, _ h: Int, base: UInt32, colours: [UInt32], count: Int, seed: UInt64, len: ClosedRange<CGFloat>, wid: ClosedRange<CGFloat>, ridge: CGFloat = 0.3, dir: @escaping (CGFloat, CGFloat) -> CGFloat) -> UIImage {
            image(w, h) { g, W, H in
                g.setFillColor(UIColor(hex: base).cgColor); g.fill(CGRect(x: 0, y: 0, width: W, height: H))
                flow(g, W, H, count: count, seed: seed, len: len, wid: wid, ridge: ridge, dir: dir) { _, _, d in UIColor(hex: d.pick(colours)).mixed(d.next() < 0.5 ? .white : .black, d.r(0, 0.12)) }
            }
        }
        switch k {
        case "vgfield":                                                     // the fields below at night: wheat and grass in long blue-green waves, gold where the light falls
            return painted(512, 512, base: 0x1f2c34, colours: [0x24384a, 0x2f4a3a, 0x3a5a3a, 0x4a6a3a, 0x8a7a3a, 0xb89a4a, 0x2a3a6a, 0x1c2a44], count: 2800, seed: 31, len: 22...40, wid: 7...11) { x, y in 0.5 + 0.6 * sin(x / 70 + y / 110) + 0.3 * sin(y / 37) }
        case "vgroof":                                                      // roof tiles: row on row of dark blue, a rusty one here and there
            return image(512, 512) { g, w, h in
                g.setFillColor(UIColor(hex: 0x141f42).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                var d = PaintDice(41)
                for row in 0..<16 { for _ in 0..<26 {
                    let y = CGFloat(row) * 32 + d.r(8, 24), x = d.next() * w
                    dab(g, CGPoint(x: x, y: y), d.r(-0.15, 0.15), d.r(24, 40), d.r(9, 13), UIColor(hex: d.next() < 0.08 ? 0x6e442a : d.pick(VG.roofs)).mixed(.white, d.r(0, 0.14)))
                }; g.setStrokeColor(UIColor(hex: 0x0a1028).cgColor); g.setLineWidth(3); g.move(to: CGPoint(x: 0, y: CGFloat(row) * 32 + 31)); g.addLine(to: CGPoint(x: w, y: CGFloat(row) * 32 + 30)); g.strokePath() }
            }
        case "vgcypress":                                                   // a cypress: dark green strokes climbing like flames, olive where the moon catches them
            return painted(256, 512, base: 0x0a120e, colours: [0x050908, 0x0a120e, 0x0f1c14, 0x152819, 0x1c341a, 0x152819, 0x3b2a12, 0x45441a], count: 1500, seed: 53, len: 30...60, wid: 7...11) { x, y in -.pi / 2 + 0.45 * sin(y / 40 + x / 30) }
        case "vghill":                                                      // the Alpilles: blue and violet, the strokes curling along the slopes
            return painted(512, 512, base: 0x1e2a5a, colours: VG.hills, count: 2600, seed: 67, len: 26...46, wid: 8...12) { x, y in 0.3 * sin(x / 60) + 0.5 * sin(y / 45 + x / 90) }
        case "vgolive":                                                     // olive leaves, silver-green in the dark
            return painted(256, 256, base: 0x2a4a44, colours: [0x3a6a5a, 0x5a8a7a, 0x8aa89a, 0x2a4a4a, 0x6a8a5a, 0x1e3a3a], count: 900, seed: 71, len: 12...22, wid: 5...8) { x, y in 1.2 * sin(x / 20 + y / 25) }
        case "vgstone":                                                     // the church's pale stone, outlined in dark blue
            return image(512, 512) { g, w, h in
                g.setFillColor(UIColor(hex: 0x6a86a8).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                flow(g, w, h, count: 2000, seed: 83, len: 20...34, wid: 7...10, dir: { x, y in .pi / 2 + 0.3 * sin(x / 30) }) { _, _, d in UIColor(hex: d.pick([0x8aa6c9, 0x6a86a8, 0xb8c8d8, 0x5578b2, 0x9ab0c8])) }
                g.setStrokeColor(UIColor(hex: VG.ink).cgColor); g.setLineWidth(5); g.stroke(CGRect(x: 3, y: 3, width: w - 6, height: h - 6))
            }
        case "vgbark":
            return painted(256, 256, base: 0x2a2030, colours: [0x3a2a3a, 0x5a3a2a, 0x2a2030, 0x4a3a4a], count: 500, seed: 97, len: 20...40, wid: 6...9) { _, _ in -.pi / 2 }
        case "vgwheat":                                                     // haystacks and sheaves: ochre and gold
            return painted(256, 256, base: 0xb88a30, colours: [0xd8a840, 0xe8c060, 0xb88a30, 0xf2d27a, 0x8a6a2a, 0xc8983a], count: 900, seed: 101, len: 18...30, wid: 5...8) { x, y in 0.9 + 0.5 * sin(x / 24) }
        case "vgcanvas":                                                    // a canvas on an easel: the night itself, in small
            return miniStarry(256, 192, lit: false)
        case "vgcanvaslit":
            return miniStarry(256, 192, lit: true)
        default:
            return image(64, 64) { g, w, h in g.setFillColor(UIColor(hex: 0x3b5f9e).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
        }
    }

    /// A little Starry Night: swirling blue sky, a yellow moon and stars, a cypress, blue houses. `lit` paints only what glows.
    static func miniStarry(_ W: Int, _ H: Int, lit: Bool) -> UIImage {
        image(W, H) { g, w, h in
            g.setFillColor(UIColor(hex: lit ? 0x000000 : 0x15245e).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let stars: [(CGFloat, CGFloat, CGFloat)] = [(0.2, 0.2, 0.07), (0.45, 0.12, 0.05), (0.62, 0.3, 0.06), (0.86, 0.18, 0.1), (0.32, 0.42, 0.045)]
            if !lit {
                flow(g, w, h * 0.72, count: 520, seed: 11, len: 10...18, wid: 3...5, ridge: 0.25, wrap: false, dir: { x, y in
                    let dx = x - w * 0.5, dy = y - h * 0.3, r = hypot(dx, dy)
                    return r < w * 0.22 ? atan2(dy, dx) + .pi / 2 : 0.4 * sin(x / 18 + y / 30)
                }) { x, y, d in ramp(VG.night, 0.2 + 0.5 * y / (h * 0.72) + d.r(-0.12, 0.12)) }
                for (u, v, r) in stars { for k in 0..<3 { g.setStrokeColor(ramp(VG.warm, 0.5 + CGFloat(k) * 0.15).withAlphaComponent(0.8).cgColor); g.setLineWidth(3); g.strokeEllipse(in: CGRect(x: u * w - r * w * (1.4 + CGFloat(k) * 0.5), y: v * h - r * w * (1.4 + CGFloat(k) * 0.5), width: r * w * (2.8 + CGFloat(k)), height: r * w * (2.8 + CGFloat(k)))) } }
                var d = PaintDice(5)                                        // the hills and the village
                for _ in 0..<160 { let x = d.next() * w, y = h * d.r(0.68, 0.8); dab(g, CGPoint(x: x, y: y), d.r(-0.3, 0.3), 16, 5, UIColor(hex: d.pick(VG.hills))) }
                for _ in 0..<200 { let x = d.next() * w, y = h * d.r(0.8, 1.0); dab(g, CGPoint(x: x, y: y), d.r(-0.2, 0.2), 12, 4, UIColor(hex: d.pick(VG.walls))) }
                for _ in 0..<90 { let y = d.r(0.15, 1.0) * h, x = w * 0.12 + sin(y / 14) * 4 + d.r(-1, 1) * w * 0.05 * y / h; dab(g, CGPoint(x: x, y: y), -.pi / 2 + d.r(-0.4, 0.4), 18, 5, UIColor(hex: d.pick(VG.cypress)), ridge: 0.15) }
            }
            for (u, v, r) in stars { g.setFillColor(UIColor(hex: lit ? 0xffd860 : 0xf8d14c).cgColor); g.fillEllipse(in: CGRect(x: u * w - r * w, y: v * h - r * w, width: 2 * r * w, height: 2 * r * w)) }
            var d = PaintDice(9)
            for _ in 0..<14 { g.setFillColor(UIColor(hex: VG.chrome).cgColor); g.fill(CGRect(x: d.r(0.25, 0.95) * w, y: d.r(0.84, 0.95) * h, width: 4, height: 3)) }      // lit windows
            if !lit { g.setStrokeColor(UIColor(hex: 0x6a4a2a).cgColor); g.setLineWidth(5); g.stroke(CGRect(x: 2, y: 2, width: w - 4, height: h - 4)) }
        }
    }

    /// The wall of a village house: blue (or slate, or the cream of a lit café) laid on in short upright strokes, three storeys of
    /// windows outlined in dark blue, green shutters, and - after dark - some windows burning chrome yellow. `lit` paints only the
    /// lamplight; both versions roll the same dice for which windows are lit.
    static func starryFacade(_ v: Int, lit: Bool) -> UIImage {
        once("facade\(Place.starryNight.rawValue).\(v).\(lit)") {
            var on = PaintDice(UInt64(1889 + v * 31)), d = PaintDice(UInt64(77 + v))
            let wall: UInt32 = [0x3b5f9e, 0x5a76a0, 0x2f5a6a][v % 3]
            return image(512, 512) { g, w, h in
                if lit { g.setFillColor(UIColor.black.cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
                else {
                    g.setFillColor(UIColor(hex: wall).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    flow(g, w, h, count: 1500, seed: UInt64(300 + v), len: 22...40, wid: 8...12, dir: { x, y in .pi / 2 + 0.35 * sin(x / 40 + y / 60) }) { _, _, d in
                        UIColor(hex: wall).mixed(d.next() < 0.5 ? UIColor(hex: v == 2 ? 0x6aa0a0 : 0x8aa6c9) : UIColor(hex: v == 2 ? 0x14303a : 0x1e3060), d.r(0, 0.3))
                    }
                }
                for r in 0..<3 { for c in 0..<3 {
                    let lamp = on.next() < 0.45, shutters = on.next() < 0.45
                    let rect = CGRect(x: CGFloat(c) * 170 + 52, y: CGFloat(r) * 170 + 36, width: 66, height: 96)
                    if lit {
                        guard lamp else { continue }
                        g.setFillColor(UIColor(hex: 0xf2b23a).cgColor); g.fill(rect.insetBy(dx: 4, dy: 4))
                        for _ in 0..<12 { dab(g, CGPoint(x: d.r(rect.minX + 8, rect.maxX - 8), y: d.r(rect.minY + 8, rect.maxY - 8)), d.r(-0.5, 0.5), 22, 12, ramp(VG.warm, d.r(0.45, 0.85)), ridge: 0) }
                        continue
                    }
                    if shutters { for sx in [rect.minX - 26, rect.maxX + 4] { for k in 0..<5 { dab(g, CGPoint(x: sx + 11, y: rect.minY + 10 + CGFloat(k) * 19), .pi / 2, 20, 18, UIColor(hex: 0x2a6a5a).mixed(.white, d.r(0, 0.15))) } } }
                    g.setFillColor((lamp ? UIColor(hex: 0xf2b23a) : UIColor(hex: 0x14204e)).cgColor); g.fill(rect.insetBy(dx: 4, dy: 4))
                    for _ in 0..<12 {
                        let c2: UIColor = lamp ? ramp(VG.warm, d.r(0.45, 0.85)) : UIColor(hex: d.pick([0x101c48, 0x16265a, 0x1d3266]))
                        dab(g, CGPoint(x: d.r(rect.minX + 8, rect.maxX - 8), y: d.r(rect.minY + 8, rect.maxY - 8)), d.r(-0.5, 0.5), 22, 12, c2)
                    }
                    g.setStrokeColor(UIColor(hex: VG.ink).cgColor); g.setLineWidth(8); g.setLineJoin(.round)
                    g.move(to: CGPoint(x: rect.minX + d.r(-3, 3), y: rect.minY)); g.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + d.r(-3, 3))); g.addLine(to: CGPoint(x: rect.maxX + d.r(-3, 3), y: rect.maxY))
                    g.addLine(to: CGPoint(x: rect.minX, y: rect.maxY + d.r(-3, 3))); g.closePath(); g.strokePath()
                    g.setLineWidth(4); g.move(to: CGPoint(x: rect.midX, y: rect.minY)); g.addLine(to: CGPoint(x: rect.midX + d.r(-2, 2), y: rect.maxY)); g.strokePath()
                    dab(g, CGPoint(x: rect.midX, y: rect.maxY + 8), 0, rect.width + 18, 9, UIColor(hex: VG.cream).mixed(.black, 0.15))      // the sill
                }}
            }
        }
    }

    /// The far skyline, wrapped round: the Alpilles rolling blue and violet behind everything, the village under them with the thin
    /// steeple of its church, and cypresses like dark flames. `lit` paints only the windows.
    static func starryHorizon(lit: Bool) -> UIImage {
        once("horizon\(Place.starryNight.rawValue).\(lit)") {
            image(2048, 256, opaque: false) { g, w, h in
                func ridge(_ x: CGFloat) -> CGFloat { 104 + 34 * sin(x / 170 + 0.5) + 20 * sin(x / 61 + 2) + 8 * sin(x / 23) }
                func near(_ x: CGFloat) -> CGFloat { 54 + 14 * sin(x / 97 + 1) + 7 * sin(x / 33) }
                var d = PaintDice(1889)
                if !lit {
                    for (top, cols, n, s) in [(ridge, VG.hills, 3200, UInt64(5)), (near, [0x141c40, 0x1c2a5a, 0x22385a, 0x1a3a4a], 2000, UInt64(6))] as [((CGFloat) -> CGFloat, [UInt32], Int, UInt64)] {
                        g.saveGState()
                        g.move(to: CGPoint(x: 0, y: h)); var x: CGFloat = 0; while x <= w { g.addLine(to: CGPoint(x: x, y: h - top(x))); x += 4 }; g.addLine(to: CGPoint(x: w, y: h)); g.closePath()
                        g.setFillColor(UIColor(hex: cols[0]).cgColor); g.fillPath()
                        g.move(to: CGPoint(x: 0, y: h)); x = 0; while x <= w { g.addLine(to: CGPoint(x: x, y: h - top(x))); x += 4 }; g.addLine(to: CGPoint(x: w, y: h)); g.closePath(); g.clip()
                        flow(g, w, h, count: n, seed: s, len: 22...40, wid: 6...10, dir: { x, y in let sl = (top(x + 3) - top(x - 3)) / 6; return -atan(sl) + 0.4 * sin(y / 20 + x / 50) }) { _, _, d in UIColor(hex: d.pick(cols)) }
                        g.restoreGState()
                        g.setStrokeColor(UIColor(hex: VG.ink).cgColor); g.setLineWidth(3); g.move(to: CGPoint(x: 0, y: h - top(0))); x = 0; while x <= w { g.addLine(to: CGPoint(x: x, y: h - top(x))); x += 4 }; g.strokePath()
                    }
                }
                // the village: little blue houses with dark roofs along the bottom, and the church
                var x: CGFloat = 0
                while x < w {
                    let bw = d.r(14, 34), bh = d.r(14, 30), wall = UIColor(hex: d.pick(VG.walls)), roof = UIColor(hex: d.pick(VG.roofs))
                    if !lit {
                        g.setFillColor(wall.cgColor); g.fill(CGRect(x: x, y: h - bh, width: bw, height: bh))
                        g.setFillColor(roof.cgColor); g.move(to: CGPoint(x: x - 2, y: h - bh)); g.addLine(to: CGPoint(x: x + bw / 2, y: h - bh - 8)); g.addLine(to: CGPoint(x: x + bw + 2, y: h - bh)); g.closePath(); g.fillPath()
                        g.setStrokeColor(UIColor(hex: VG.ink).cgColor); g.setLineWidth(1.6); g.stroke(CGRect(x: x, y: h - bh, width: bw, height: bh))
                    }
                    for _ in 0..<Int(bw / 9) where d.next() < 0.45 { g.setFillColor(UIColor(hex: VG.chrome).cgColor); g.fill(CGRect(x: x + d.r(2, bw - 5), y: h - bh + d.r(4, bh - 6), width: 3.5, height: 4)) }
                    x += bw + d.r(0, 6)
                }
                for o in [0, 1024] as [CGFloat] {
                    let cx = o + 690
                    if !lit {                                               // the church: its nave, and the steeple thin as a needle
                        g.setFillColor(UIColor(hex: 0x5578b2).cgColor); g.fill(CGRect(x: cx - 40, y: h - 40, width: 64, height: 40)); g.fill(CGRect(x: cx + 8, y: h - 92, width: 16, height: 92))
                        g.setFillColor(UIColor(hex: 0x1e4a57).cgColor); g.move(to: CGPoint(x: cx + 6, y: h - 92)); g.addLine(to: CGPoint(x: cx + 16, y: h - 176)); g.addLine(to: CGPoint(x: cx + 26, y: h - 92)); g.closePath(); g.fillPath()
                        g.setStrokeColor(UIColor(hex: VG.ink).cgColor); g.setLineWidth(2.5); g.stroke(CGRect(x: cx - 40, y: h - 40, width: 64, height: 40)); g.stroke(CGRect(x: cx + 8, y: h - 92, width: 16, height: 92))
                        // cypresses: a dark flame of upright strokes, wavering to a point
                        for (tx, th) in [(o + 140, 210), (o + 470, 120), (o + 910, 170), (o + 980, 140)] as [(CGFloat, CGFloat)] {
                            for _ in 0..<Int(th * 1.6) {
                                let t = d.next(), y = h - t * th, half = 13 * pow(sin(CGFloat.pi * sqrt(max(0.02, t))), 0.9) * (1 - t * 0.3)
                                dab(g, CGPoint(x: tx + sin(t * 9 + tx) * 6 * t + d.r(-half, half), y: y), -.pi / 2 + d.r(-0.35, 0.35) + sin(t * 7) * 0.3, d.r(12, 22), d.r(4, 6), UIColor(hex: d.pick(VG.cypress)), ridge: 0.2)
                            }
                        }
                    } else { g.setFillColor(UIColor(hex: VG.chrome).cgColor); for k in 0..<3 { g.fill(CGRect(x: cx - 30 + CGFloat(k) * 16, y: h - 28, width: 5, height: 7)) } }
                }
            }
        }
    }

    /// The roof he runs on: cobbles painted the way the café terrace's are, blue and violet with the lamplight in some of them, and the
    /// three lanes marked out in chrome yellow.
    static func starryDeck(_ t: Theme) -> UIImage {
        once("deck\(Place.starryNight.rawValue)") { image(1024, 1024) { g, w, h in
            g.setFillColor(UIColor(hex: 0x24306a).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            // the road: strokes laid along it, blues and violets, with lamplight caught here and there
            flow(g, w, h, count: 5200, seed: 1888, len: 30...52, wid: 9...13, ridge: 0.22, dir: { x, y in .pi / 2 + 0.22 * sin(x / 37 + y / 90) + 0.12 * sin(y / 23) }) { x, y, d in
                let warm = d.next() < 0.018                                  // lamplight caught in the odd one, softly
                return warm ? UIColor(hex: d.pick([0x8a7a9a, 0x9a8aa0, 0xa08a7a])) : UIColor(hex: d.pick([0x2e3c7a, 0x36468a, 0x404c94, 0x4a4a8a, 0x2a3a6e, 0x3a5a9a, 0x2c4a7a])).mixed(.white, d.r(0, 0.08))
            }
            var d = PaintDice(1853)
            for u in [0.383, 0.617] as [CGFloat] {                          // between the lanes: dashes of chrome yellow, each three strokes laid along it
                for y0 in [0, 512] as [CGFloat] { for k in 0..<4 { dab(g, CGPoint(x: u * w + d.r(-3, 3), y: y0 + 40 + CGFloat(k) * 52), .pi / 2 + d.r(-0.04, 0.04), 84, d.r(13, 16), ramp(VG.warm, d.r(0.55, 0.78)), ridge: 0.3) } }
            }
            for u in [0.118, 0.882] as [CGFloat] { for k in 0..<22 { dab(g, CGPoint(x: u * w + d.r(-3, 3), y: CGFloat(k) * 48 + 24), .pi / 2 + d.r(-0.05, 0.05), 66, 18, ramp(VG.warm, d.r(0.8, 1.0)), ridge: 0.3) } }
        } }
    }

    /// The box he hurdles: a wooden crate, painted over with a pot of sunflowers.
    static func starryCrate() -> UIImage {
        once("crate\(Place.starryNight.rawValue)") { image(256, 256) { g, w, h in
            g.setFillColor(UIColor(hex: 0xb88a4a).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            var d = PaintDice(1888)
            for k in 0..<5 { for _ in 0..<26 { dab(g, CGPoint(x: d.next() * w, y: CGFloat(k) * 51 + d.r(8, 44)), d.r(-0.08, 0.08), d.r(24, 44), d.r(8, 11), UIColor(hex: d.pick([0xc89a5a, 0xa87a3a, 0xd8b06a, 0x8a6a3a]))) } }
            g.setFillColor(UIColor(hex: 0x6a8ac8).cgColor); g.fill(CGRect(x: 40, y: 40, width: 176, height: 176))           // the painting on its side: blue wall
            flow(g, 176, 176, count: 160, seed: 3, len: 12...20, wid: 5...7, wrap: false, dir: { x, y in 0.4 * sin(x / 20) }) { _, _, d in UIColor(hex: d.pick([0x6a8ac8, 0x8aa6d8, 0x5a7ab8])) }
            g.setFillColor(UIColor(hex: 0xe0a83a).cgColor); g.fill(CGRect(x: 104, y: 150, width: 48, height: 52))         // the pot
            for (cx, cy, r) in [(98, 96, 22), (150, 84, 24), (126, 126, 18), (86, 140, 16), (166, 130, 17)] as [(CGFloat, CGFloat, CGFloat)] {     // the flowers
                for k in 0..<14 { let a = CGFloat(k) * .pi / 7; dab(g, CGPoint(x: cx + cos(a) * r * 0.75, y: cy + sin(a) * r * 0.75), a, r * 0.6, 7, ramp(VG.warm, d.r(0.6, 0.95))) }
                g.setFillColor(UIColor(hex: 0x6a3a1a).cgColor); g.fillEllipse(in: CGRect(x: cx - r * 0.42, y: cy - r * 0.42, width: r * 0.84, height: r * 0.84))
            }
            g.setStrokeColor(UIColor(hex: VG.ink).cgColor); g.setLineWidth(8); g.stroke(CGRect(x: 4, y: 4, width: w - 8, height: h - 8)); g.setLineWidth(5); g.stroke(CGRect(x: 40, y: 40, width: 176, height: 176))
        } }
    }
    /// The block he has to go round: one of the paintings itself, in a gilt frame - the night, the cypress and the village. `lit`
    /// paints only the stars, the moon and the windows, which glow.
    static func starryWall(lit: Bool) -> UIImage {
        once("wall\(Place.starryNight.rawValue).\(lit)") { image(256, 512) { g, w, h in
            g.setFillColor(UIColor(hex: lit ? 0x000000 : 0xb8902a).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            if !lit {                                                       // the gilt frame, carved and rubbed
                var d = PaintDice(77)
                for _ in 0..<300 { let edge = d.next(); let p = edge < 0.25 ? CGPoint(x: d.next() * w, y: d.r(0, 26)) : edge < 0.5 ? CGPoint(x: d.next() * w, y: h - d.r(0, 26)) : edge < 0.75 ? CGPoint(x: d.r(0, 26), y: d.next() * h) : CGPoint(x: w - d.r(0, 26), y: d.next() * h)
                    dab(g, p, edge < 0.5 ? 0 : .pi / 2, 18, 7, UIColor(hex: d.pick([0xe8c860, 0xb8902a, 0xf2dc8a, 0x8a6a1a]))) }
                g.setStrokeColor(UIColor(hex: 0x5a4210).cgColor); g.setLineWidth(4); g.stroke(CGRect(x: 26, y: 26, width: w - 52, height: h - 52))
            }
            let inner = miniStarry(204, 460, lit: lit)
            inner.draw(in: CGRect(x: 26, y: 26, width: w - 52, height: h - 52))
        } }
    }
    /// The swirl that sweeps across the roof: night sky curling in on itself, cream and cobalt and chrome yellow, on a clear ground.
    static let swirlDisc: UIImage = image(256, 256, opaque: false) { g, w, h in
        var d = PaintDice(1890)
        for _ in 0..<900 {
            let t = d.next(), r = 8 + t * 116, a = d.r(0, 2 * .pi) , spiral = a + r / 26
            let p = CGPoint(x: w / 2 + cos(spiral) * r, y: h / 2 + sin(spiral) * r)
            let c = t < 0.25 ? ramp(VG.warm, d.r(0.5, 0.9)) : d.next() < 0.3 ? ramp(VG.cool, d.r(0.2, 0.7)) : ramp(VG.night, d.r(0.25, 0.75))
            dab(g, p, spiral + .pi / 2 - 0.25, d.r(14, 26), d.r(5, 8), c, bend: 0.2, ridge: 0.3)
        }
        g.setFillColor(UIColor(hex: 0xf8d14c).cgColor); g.fillEllipse(in: CGRect(x: w / 2 - 14, y: h / 2 - 14, width: 28, height: 28))
    }
}
