// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit
import simd
import ImageIO

// Shared maths and everything that is drawn in code: textures, materials, building blocks.

typealias V3 = SIMD3<Float>

@inline(__always) func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
@inline(__always) func clamp(_ x: Float, _ a: Float, _ b: Float) -> Float { min(b, max(a, x)) }
func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t) }
func rnd(_ a: Float, _ b: Float) -> Float { Float.random(in: min(a, b)...max(a, b)) }

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
    func mixed(_ other: UIColor, _ t: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0, r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1); other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: a1 + (a2 - a1) * t)
    }
}

/// Randomness for the course. Seeded modes (Sprint, Daily) lay out the same rooftops every time; with no seed it is truly random.
enum Dice {
    private static var state: UInt64?
    static func seed(_ s: UInt64?) { state = s.map { $0 &* 0x9E3779B97F4A7C15 | 1 } }
    private static func next() -> UInt64 {
        if inCourse, Thread.current !== courseThread {                      // another thread (a city being painted) while a stretch is laid: never the course's stream
            guard var s = artState else { return UInt64.random(in: 0...UInt64.max) }
            s &+= 0x9E3779B97F4A7C15; artState = s
            return mixed(s)
        }
        guard var s = state else { return UInt64.random(in: 0...UInt64.max) }
        s &+= 0x9E3779B97F4A7C15; state = s
        return mixed(s)
    }
    private static func mixed(_ s: UInt64) -> UInt64 { var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
    // The course's own stream (1.1, GAMEPLAY-10 B1; the same on the web game, Art.js). `course` is the SAME RUN seed (nil: an
    // ordinary run, the course as random as ever). While a stretch of course is laid (World.spawnOne) the draws come from the same
    // SplitMix64 seeded with the course seed and the stretch's number, so pictures, weather or effects drawing from the global
    // stream never shift the course, and a stretch that drew more or less (a model not loaded yet) never shifts the next. Looks
    // laid inside a stretch go back to the global stream (`art`).
    static var course: UInt64?
    private static var inCourse = false, artState: UInt64?, courseThread: Thread?
    static func onCourse<T>(_ key: Int, _ fn: () -> T) -> T {
        guard let c = course else { return fn() }
        let saved = state, was = inCourse
        if !was { artState = saved; courseThread = Thread.current }
        state = ((c ^ (UInt64(bitPattern: Int64(key)) &* 0xD1B54A32D192ED03)) &* 0x9E3779B97F4A7C15) | 1; inCourse = true
        defer { state = was ? saved : artState; inCourse = was }
        return fn()
    }
    /// Inside a stretch of course: draws for looks only (props, crate tilt, a flag), from the global stream.
    static func art<T>(_ fn: () -> T) -> T {
        guard inCourse, Thread.current === courseThread else { return fn() }
        let c = state; state = artState; inCourse = false
        defer { artState = state; state = c; inCourse = true }
        return fn()
    }
    /// SAME RUN: today's seed, UInt64(days since 2026-01-01 in UTC) * 1_000_003 + 77.
    static var daySeed: UInt64 { UInt64(dayNumber) &* 1_000_003 &+ 77 }
    static var dayNumber: Int { max(0, Int(((Date().timeIntervalSince1970 - 1_767_225_600) / 86400).rounded(.down))) }
    static func unit() -> Float { Float(next() >> 40) / Float(1 << 24) }
    static func float(_ a: Float, _ b: Float) -> Float { a + (b - a) * unit() }
    static func int(_ r: ClosedRange<Int>) -> Int { r.lowerBound + Int(next() % UInt64(r.count)) }
    static func bool() -> Bool { next() & 1 == 1 }
    static func pick<T>(_ a: [T]) -> T { a[Int(next() % UInt64(a.count))] }
    static func shuffled<T>(_ a: [T]) -> [T] { var a = a; for i in stride(from: a.count - 1, to: 0, by: -1) { a.swapAt(i, int(0...i)) }; return a }
}

enum Art {
    static let orange = UIColor(hex: 0xff8a2a)

    static func image(_ w: Int, _ h: Int, opaque: Bool = true, _ draw: (CGContext, CGFloat, CGFloat) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = opaque
        let img = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { c in draw(c.cgContext, CGFloat(w), CGFloat(h)) }
        // A picture drawn only in greys (white, black) comes back one channel deep, and Metal asserts on that format when SceneKit
        // uploads it (it crashed the game twice): such pictures are copied out into plain RGBA.
        guard let cg = img.cgImage, cg.colorSpace?.model != .rgb || cg.bitsPerPixel < 32,
              let ctx = CGContext(data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        #if DEBUG
        NSLog("BR image %dx%d was %d bits, %d-channel: made RGBA", w, h, cg.bitsPerPixel, cg.colorSpace?.numberOfComponents ?? 0)
        #endif
        return ctx.makeImage().map { UIImage(cgImage: $0) } ?? img
    }

    static func material(_ contents: Any?, lighting: SCNMaterial.LightingModel = .lambert, emission: Any? = nil, glow: CGFloat = 1, repeats: Bool = false) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = lighting
        m.diffuse.contents = contents
        if let emission { m.emission.contents = emission; m.emission.intensity = glow }
        if repeats {                                                    // tiled surfaces run away into the distance: filtered so that they stay sharp there instead of shimmering
            for p in [m.diffuse, m.emission] { p.wrapS = .repeat; p.wrapT = .repeat; p.mipFilter = .linear; p.maxAnisotropy = 8 }
        }
        return m
    }

    /// Box whose top face is at y = 0 and which runs from z = 0 to z = l. Side textures repeat every `tile` metres,
    /// so every building can share one material however big it is.
    static func block(w: Float, h: Float, l: Float, top: SCNMaterial, side: SCNMaterial, tile: Float = 8, topTile: Float = 9.4) -> SCNGeometry {
        var pos: [SCNVector3] = [], nor: [SCNVector3] = [], uv: [CGPoint] = [], topIdx: [UInt32] = [], sideIdx: [UInt32] = []
        func quad(_ p: [V3], _ n: V3, _ t: [(Float, Float)], top isTop: Bool) {
            let i = UInt32(pos.count)
            for k in 0..<4 { pos.append(SCNVector3(p[k].x, p[k].y, p[k].z)); nor.append(SCNVector3(n.x, n.y, n.z)); uv.append(CGPoint(x: CGFloat(t[k].0), y: CGFloat(t[k].1))) }
            if isTop { topIdx += [i, i + 1, i + 2, i, i + 2, i + 3] } else { sideIdx += [i, i + 1, i + 2, i, i + 2, i + 3] }
        }
        let x0 = -w / 2, x1 = w / 2
        quad([V3(x0, 0, l), V3(x1, 0, l), V3(x1, 0, 0), V3(x0, 0, 0)], V3(0, 1, 0), [(0, l / topTile), (1, l / topTile), (1, 0), (0, 0)], top: true)
        quad([V3(x1, 0, l), V3(x1, -h, l), V3(x1, -h, 0), V3(x1, 0, 0)], V3(1, 0, 0), [(l / tile, 0), (l / tile, h / tile), (0, h / tile), (0, 0)], top: false)
        quad([V3(x0, 0, 0), V3(x0, -h, 0), V3(x0, -h, l), V3(x0, 0, l)], V3(-1, 0, 0), [(0, 0), (0, h / tile), (l / tile, h / tile), (l / tile, 0)], top: false)
        quad([V3(x1, 0, 0), V3(x1, -h, 0), V3(x0, -h, 0), V3(x0, 0, 0)], V3(0, 0, -1), [(w / tile, 0), (w / tile, h / tile), (0, h / tile), (0, 0)], top: false)
        quad([V3(x0, 0, l), V3(x0, -h, l), V3(x1, -h, l), V3(x1, 0, l)], V3(0, 0, 1), [(0, 0), (0, h / tile), (w / tile, h / tile), (w / tile, 0)], top: false)
        let g = SCNGeometry(sources: [SCNGeometrySource(vertices: pos), SCNGeometrySource(normals: nor), SCNGeometrySource(textureCoordinates: uv)],
                            elements: [SCNGeometryElement(indices: topIdx, primitiveType: .triangles), SCNGeometryElement(indices: sideIdx, primitiveType: .triangles)])
        g.materials = [top, side]
        return g
    }

    // MARK: Textures

    /// Rooftop: concrete with faint lane lines. Mapped once across the roof's width, repeating along its length.
    static func roof(ground: UInt32 = 0x6a6f80, line: UInt32 = 0xffffff) -> UIImage { once("roof\(ground).\(line)") { image(512, 512) { g, w, h in
        g.setFillColor(UIColor(hex: ground).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for _ in 0..<2600 {
            let v = CGFloat.random(in: -0.07...0.07)
            g.setFillColor(UIColor(white: v > 0 ? 1 : 0, alpha: abs(v)).cgColor)
            g.fill(CGRect(x: .random(in: 0..<w), y: .random(in: 0..<h), width: .random(in: 1...5), height: .random(in: 1...5)))
        }
        g.setStrokeColor(UIColor(white: 0, alpha: 0.16).cgColor); g.setLineWidth(2)
        g.stroke(CGRect(x: 1, y: 1, width: w - 2, height: h - 2)); g.move(to: CGPoint(x: 0, y: h / 2)); g.addLine(to: CGPoint(x: w, y: h / 2)); g.strokePath()
        g.setStrokeColor(UIColor(hex: line, alpha: 0.55).cgColor); g.setLineWidth(5); g.setLineDash(phase: 0, lengths: [70, 58])
        for u in [0.383, 0.617] as [CGFloat] { g.move(to: CGPoint(x: u * w, y: 0)); g.addLine(to: CGPoint(x: u * w, y: h)) }     // between the three lanes
        g.strokePath()
        g.setLineDash(phase: 0, lengths: []); g.setStrokeColor(UIColor(hex: 0xff8a2a, alpha: 0.8).cgColor); g.setLineWidth(7)
        for u in [0.118, 0.882] as [CGFloat] { g.move(to: CGPoint(x: u * w, y: 0)); g.addLine(to: CGPoint(x: u * w, y: h)) }
        g.strokePath()
    } } }

    private static func facadeImage(_ wall: UInt32, lit: Bool) -> UIImage {
        var seed: UInt64 = 0x9E3779B97F4A7C15
        func next() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((seed >> 33) % 1000) / 1000 }
        return image(256, 256) { g, w, h in
            g.setFillColor((lit ? UIColor.black : UIColor(hex: wall)).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            for r in 0..<4 { for c in 0..<4 {
                let on = next() < 0.42, warm = next()
                let rect = CGRect(x: CGFloat(c) * 64 + 12, y: CGFloat(r) * 64 + 14, width: 40, height: 36)
                if lit { if on { g.setFillColor(UIColor(hex: warm < 0.7 ? 0xffd27a : 0x9fe8ff).cgColor); g.fill(rect) } }
                else { g.setFillColor(UIColor(hex: on ? 0xe9c98a : 0x1f2a44).cgColor); g.fill(rect)
                    g.setFillColor(UIColor(white: 0, alpha: 0.25).cgColor); g.fill(CGRect(x: rect.minX, y: rect.maxY, width: rect.width, height: 4)) }
            } }
        }
    }
    static let facades: [UIImage] = [0x53607e, 0x7a5a66, 0x47566a].map { facadeImage($0, lit: false) }
    static let facadeGlow: UIImage = facadeImage(0, lit: true)

    /// Yellow-and-black warning stripes: roof edges before a gap, crates, pipes.
    static let hazard: UIImage = image(128, 128) { g, w, h in
        g.setFillColor(UIColor(hex: 0xffc61a).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        g.setFillColor(UIColor(hex: 0x1c1c22).cgColor)
        for i in -2..<4 { let x = CGFloat(i) * 64
            g.move(to: CGPoint(x: x, y: h)); g.addLine(to: CGPoint(x: x + 32, y: h)); g.addLine(to: CGPoint(x: x + 32 + w, y: 0)); g.addLine(to: CGPoint(x: x + w, y: 0)); g.closePath(); g.fillPath() }
    }
    static let checker: UIImage = image(256, 64) { g, w, h in
        g.setFillColor(UIColor.white.cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        g.setFillColor(UIColor(hex: 0x15161c).cgColor)
        for r in 0..<2 { for c in 0..<8 where (r + c) % 2 == 0 { g.fill(CGRect(x: CGFloat(c) * 32, y: CGFloat(r) * 32, width: 32, height: 32)) } }
    }
    static let crate: UIImage = image(128, 128) { g, w, h in
        g.setFillColor(UIColor(hex: 0xe8672c).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        g.setStrokeColor(UIColor(hex: 0x7a2d10).cgColor); g.setLineWidth(10); g.stroke(CGRect(x: 5, y: 5, width: w - 10, height: h - 10))
        g.setLineWidth(8); g.move(to: CGPoint(x: 8, y: 8)); g.addLine(to: CGPoint(x: w - 8, y: h - 8)); g.move(to: CGPoint(x: w - 8, y: 8)); g.addLine(to: CGPoint(x: 8, y: h - 8)); g.strokePath()
    }

    /// Chevrons: on jump pads (pointing along the run) and on wall-run boards.
    static func chevrons(_ color: UInt32, back: UInt32) -> UIImage {
        image(128, 128) { g, w, h in
            g.setFillColor(UIColor(hex: back).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            g.setStrokeColor(UIColor(hex: color).cgColor); g.setLineWidth(16); g.setLineJoin(.miter)
            for y in [22, 86] as [CGFloat] { g.move(to: CGPoint(x: 16, y: y + 30)); g.addLine(to: CGPoint(x: w / 2, y: y)); g.addLine(to: CGPoint(x: w - 16, y: y + 30)) }
            g.strokePath()
        }
    }
    static let padTex = chevrons(0x7df9ff, back: 0x0b3a52)
    static let boardTex = chevrons(0xff5fa8, back: 0x2a1040)

    /// Big arrow painted on walls and on the roof, pointing at the lane to take. dir: -1 left, +1 right, 0 straight on.
    static func arrow(_ dir: Int, color: UInt32 = 0x7df9ff, back: UInt32? = 0x1b2036) -> UIImage {
        image(128, 128, opaque: back != nil) { g, w, h in
            if let back { g.setFillColor(UIColor(hex: back).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
            g.translateBy(x: w / 2, y: h / 2); g.rotate(by: dir == 0 ? -.pi / 2 : (dir > 0 ? 0 : .pi))
            g.setFillColor(UIColor(hex: color).cgColor)
            g.move(to: CGPoint(x: 46, y: 0)); g.addLine(to: CGPoint(x: 2, y: -40)); g.addLine(to: CGPoint(x: 2, y: -16)); g.addLine(to: CGPoint(x: -44, y: -16))
            g.addLine(to: CGPoint(x: -44, y: 16)); g.addLine(to: CGPoint(x: 2, y: 16)); g.addLine(to: CGPoint(x: 2, y: 40)); g.closePath(); g.fillPath()
        }
    }

    static func sign(_ text: String, color: UInt32) -> UIImage {
        image(512, 160) { g, w, h in
            g.setFillColor(UIColor(hex: 0x10121f).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let p = NSMutableParagraphStyle(); p.alignment = .center
            let font = UIFont.systemFont(ofSize: 104, weight: .black)
            (text as NSString).draw(in: CGRect(x: 0, y: 16, width: w, height: h), withAttributes: [.font: font, .foregroundColor: UIColor(hex: color), .paragraphStyle: p])
        }
    }

    /// Soft round sprite: glows, dust, sparkles.
    static let dot: UIImage = image(64, 64, opaque: false) { g, w, h in
        let cs = CGColorSpaceCreateDeviceRGB()
        let grad = CGGradient(colorsSpace: cs, colors: [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0.35).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 0.35, 1])!
        g.drawRadialGradient(grad, startCenter: CGPoint(x: w / 2, y: h / 2), startRadius: 0, endCenter: CGPoint(x: w / 2, y: h / 2), endRadius: w / 2, options: [])
    }
    static let sun: UIImage = image(256, 256, opaque: false) { g, w, h in
        let cs = CGColorSpaceCreateDeviceRGB()
        let grad = CGGradient(colorsSpace: cs, colors: [UIColor(hex: 0xfff6d8).cgColor, UIColor(hex: 0xffd27a).cgColor, UIColor(hex: 0xff8a4a, alpha: 0.35).cgColor, UIColor(hex: 0xff6a5a, alpha: 0).cgColor] as CFArray, locations: [0, 0.2, 0.45, 1])!
        g.drawRadialGradient(grad, startCenter: CGPoint(x: w / 2, y: h / 2), startRadius: 0, endCenter: CGPoint(x: w / 2, y: h / 2), endRadius: w / 2, options: [])
    }

    /// A ring of distant towers for the horizon, drawn in grey so it can be tinted for the time of day.
    /// `lit` draws only the window lights (same layout) for the glow layer.
    static func skyline(lit: Bool) -> UIImage {
        var seed: UInt64 = 77
        func r() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((seed >> 33) % 10000) / 10000 }
        return image(2048, 256, opaque: false) { g, w, h in
            var x: CGFloat = 0
            while x < w {
                let bw = 18 + r() * 46, tall = r() < 0.18, bh = (tall ? 120 : 40) + r() * (tall ? 110 : 70), near = r() < 0.5
                if !lit {
                    g.setFillColor(UIColor(white: near ? 0.2 : 0.36, alpha: 1).cgColor)
                    g.fill(CGRect(x: x, y: h - bh, width: bw, height: bh))
                    if tall { g.fill(CGRect(x: x + bw / 2 - 1, y: h - bh - 18, width: 2, height: 18)) }
                }
                for c in 0..<Int(bw / 7) { for row in 0..<Int(bh / 9) {
                    let on = r() < 0.34, warm = r() < 0.75                        // always two draws per window so both images line up
                    if lit && on { g.setFillColor(UIColor(hex: warm ? 0xffd27a : 0x9fe8ff).cgColor); g.fill(CGRect(x: x + 3 + CGFloat(c) * 7, y: h - bh + 4 + CGFloat(row) * 9, width: 3.5, height: 5)) }
                } }
                x += bw + r() * 4
            }
            // landmarks that stand clear of the rest: two needle towers, a big wheel and a stepped spire
            func slab(_ x: CGFloat, _ up: CGFloat, _ bw: CGFloat, _ bh: CGFloat) { g.fill(CGRect(x: x, y: h - up - bh, width: bw, height: bh)) }
            let grey = UIColor(white: 0.27, alpha: 1).cgColor
            for (i, x0) in ([260, 1290] as [CGFloat]).enumerated() {
                let pod = 150 + CGFloat(i) * 22
                if !lit { g.setFillColor(grey); slab(x0 - 2, 0, 4, 238); slab(x0 - 6, 0, 12, 96); slab(x0 - 10, pod, 20, 10) }
                else { g.setFillColor(UIColor(hex: 0xff4d5e).cgColor); slab(x0 - 2, 236, 4, 4); g.setFillColor(UIColor(hex: 0x9fe8ff).cgColor); slab(x0 - 9, pod + 3, 18, 3) }
            }
            let wx: CGFloat = 800, wy = h - 80, wr: CGFloat = 64
            if !lit {
                g.setStrokeColor(grey); g.setLineWidth(3); g.strokeEllipse(in: CGRect(x: wx - wr, y: wy - wr, width: 2 * wr, height: 2 * wr)); g.setLineWidth(1.2)
                for k in 0..<8 { let a = CGFloat(k) * .pi / 8; g.move(to: CGPoint(x: wx - cos(a) * wr, y: wy - sin(a) * wr)); g.addLine(to: CGPoint(x: wx + cos(a) * wr, y: wy + sin(a) * wr)) }
                g.strokePath(); g.setLineWidth(4); g.move(to: CGPoint(x: wx, y: wy)); g.addLine(to: CGPoint(x: wx - 30, y: h)); g.move(to: CGPoint(x: wx, y: wy)); g.addLine(to: CGPoint(x: wx + 30, y: h)); g.strokePath()
            } else {
                for k in 0..<20 { let a = CGFloat(k) * .pi / 10; g.setFillColor(UIColor(hex: k % 2 == 0 ? 0xff7ad0 : 0x7df9ff).cgColor); g.fillEllipse(in: CGRect(x: wx + cos(a) * wr - 2.5, y: wy + sin(a) * wr - 2.5, width: 5, height: 5)) }
            }
            for (k, step) in ([(64, 96), (44, 64), (26, 50), (5, 42)] as [(CGFloat, CGFloat)]).enumerated() {
                let up = [0, 96, 160, 210][k] as CGFloat
                if !lit { g.setFillColor(grey); slab(1720 - step.0 / 2, up, step.0, step.1) }
                else if k < 3 { g.setFillColor(UIColor(hex: 0xffd27a).cgColor); for c in 0..<Int(step.0 / 8) { for row in 0..<Int(step.1 / 12) where (c + row * 3 + k) % 3 != 0 { slab(1720 - step.0 / 2 + 3 + CGFloat(c) * 8, up + 5 + CGFloat(row) * 12, 3.5, 6) } } }
            }
        }
    }
    static let cloud: UIImage = image(256, 128, opaque: false) { g, w, h in
        let cs = CGColorSpaceCreateDeviceRGB()
        let puff = CGGradient(colorsSpace: cs, colors: [UIColor(white: 1, alpha: 0.8).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0.15, 1])!
        for (cx, cy, rad) in [(70, 78, 46), (118, 62, 58), (168, 76, 48), (206, 86, 34), (44, 90, 30)] as [(CGFloat, CGFloat, CGFloat)] {
            g.drawRadialGradient(puff, startCenter: CGPoint(x: cx, y: cy), startRadius: 0, endCenter: CGPoint(x: cx, y: cy), endRadius: rad, options: [])
        }
    }
    static let moon: UIImage = image(128, 128, opaque: false) { g, w, h in
        let cs = CGColorSpaceCreateDeviceRGB(), c = CGPoint(x: w / 2, y: h / 2)
        let glow = CGGradient(colorsSpace: cs, colors: [UIColor(hex: 0xdfe6ff, alpha: 0.5).cgColor, UIColor(hex: 0xdfe6ff, alpha: 0).cgColor] as CFArray, locations: [0.45, 1])!
        g.drawRadialGradient(glow, startCenter: c, startRadius: 0, endCenter: c, endRadius: w / 2, options: [])
        g.setFillColor(UIColor(hex: 0xf4f1e4).cgColor); g.fillEllipse(in: CGRect(x: 30, y: 30, width: 68, height: 68))
        g.setFillColor(UIColor(white: 0.55, alpha: 0.22).cgColor)
        for (x, y, d) in [(46, 44, 14), (70, 62, 18), (52, 72, 9), (78, 42, 8)] as [(CGFloat, CGFloat, CGFloat)] { g.fillEllipse(in: CGRect(x: x, y: y, width: d, height: d)) }
    }
    /// Searchlight beam: bright at the foot, fading out as it climbs.
    static let beam: UIImage = image(16, 128, opaque: false) { g, w, h in
        let cs = CGColorSpaceCreateDeviceRGB()
        let grad = CGGradient(colorsSpace: cs, colors: [UIColor(white: 1, alpha: 0).cgColor, UIColor(hex: 0xcfe2ff, alpha: 0.55).cgColor] as CFArray, locations: [0, 1])!
        g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [])
    }
    /// City billboard starring him: face in a neon ring over a slogan.
    static func poster(face: UIImage?, title: String, color: UInt32) -> UIImage {
        image(512, 512) { g, w, h in
            g.setFillColor(UIColor(hex: 0x11131f).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let circle = CGRect(x: 96, y: 30, width: 320, height: 320)
            if let face { g.saveGState(); g.addEllipse(in: circle); g.clip(); face.draw(in: circle.insetBy(dx: -40, dy: -40).offsetBy(dx: 0, dy: -20)); g.restoreGState() }
            g.setStrokeColor(UIColor(hex: color).cgColor); g.setLineWidth(12); g.strokeEllipse(in: circle)
            g.setLineWidth(10); g.stroke(CGRect(x: 5, y: 5, width: w - 10, height: h - 10))
            let p = NSMutableParagraphStyle(); p.alignment = .center
            let size: CGFloat = title.count > 10 ? 50 : 74
            (title as NSString).draw(in: CGRect(x: 0, y: 372 + (74 - size) / 2, width: w, height: 110), withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: .black), .foregroundColor: UIColor(hex: color), .paragraphStyle: p])
        }
    }
}

// MARK: - His photos, coins and power-up badges

extension Art {
    /// The photo album in the app bundle (Photos/p01.jpg and up), each with its width ÷ height. Shown full-bright, like lit screens.
    /// His photos for the course: each one's file, and how wide it is for its height (read from the file's header - nothing decoded).
    private static let photoFiles: [(path: String, aspect: Float)] = (1...200).compactMap { i in
        guard let path = Bundle.main.path(forResource: String(format: "p%02d", i), ofType: "jpg"),
              let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.floatValue, let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.floatValue, w > 0, h > 0 else { return nil }
        let turned = ((props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1) >= 5      // (stored on its side: as it is seen, the other way round)
        return (path, turned ? h / w : w / h)
    }
    private static var photoMats: [Int: SCNMaterial] = [:]
    private static let photoLock = NSLock()
    static var photoCount: Int { photoFiles.count }
    /// One of them as a material, made the first time it is wanted and kept (2026-10-23: all of them were made at once, the first time
    /// any one was hung on the course - a third of a second on that one frame).
    static func photo(_ i: Int) -> (mat: SCNMaterial, aspect: Float)? {
        guard photoFiles.indices.contains(i) else { return nil }
        photoLock.lock(); let have = photoMats[i]; photoLock.unlock()
        if let have { return (have, photoFiles[i].aspect) }
        guard let img = UIImage(contentsOfFile: photoFiles[i].path) else { return nil }      // (made outside the lock: the course never waits for the photos being made ahead)
        let m = material(img, lighting: .constant); m.multiply.contents = UIColor(white: 0.9, alpha: 1); m.diffuse.mipFilter = .linear
        photoLock.lock(); defer { photoLock.unlock() }
        if let other = photoMats[i] { return (other, photoFiles[i].aspect) }      // (made meanwhile on the other thread: that one, so there is one)
        photoMats[i] = m; return (m, photoFiles[i].aspect)
    }
    /// The ones he has, made ready off the drawing thread at launch (and handed back, to be sent to the GPU ahead of time too).
    static func warmPhotos(_ done: @escaping ([SCNMaterial]) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            refreshOpenPhotos(); openLock.lock(); let o = open; openLock.unlock()
            done(o.compactMap { photo($0)?.mat })
        }
    }
    private(set) static var photoTurn = 0
    /// The next photo in the album, so every one of them gets hung somewhere.
    static func nextPhoto() -> (mat: SCNMaterial, aspect: Float)? {
        photoTurn += 1
        return openPhoto(photoTurn)
    }
    /// Only the photos he has unlocked are put up out on the course (his wish): the free ones (Shop.freePhotos), and any he has bought,
    /// picked up or been given.
    /// Photos/pNN.jpg is the small copy of gallery photo gNN, so the numbers match.
    private static var open: [Int] = []
    private static let openLock = NSLock()
    static func refreshOpenPhotos() {
        let owned = Shop.photos, o = (0..<photoCount).filter { $0 < Shop.freePhotos || owned.contains($0) }
        openLock.lock(); open = o; openLock.unlock()
    }
    /// The `k`th of the unlocked photos (wrapping round).
    static func openPhoto(_ k: Int) -> (mat: SCNMaterial, aspect: Float)? {
        openLock.lock(); var o = open; openLock.unlock()
        if o.isEmpty { refreshOpenPhotos(); openLock.lock(); o = open; openLock.unlock() }
        guard !o.isEmpty else { return nil }
        return photo(o[((k % o.count) + o.count) % o.count])
    }
    static func photoSize(_ aspect: Float, _ size: Float) -> (w: Float, h: Float) { aspect >= 1 ? (size, size / aspect) : (size * aspect, size) }

    /// A framed print of one of his photos, `size` metres along its longer side. It faces +z; `bothSides` puts a print on the back too.
    static func framed(_ photo: (mat: SCNMaterial, aspect: Float), size: Float, frame: SCNMaterial, bothSides: Bool = false) -> SCNNode {
        let (w, h) = photoSize(photo.aspect, size), n = SCNNode()
        let back = SCNBox(width: CGFloat(w + size * 0.07), height: CGFloat(h + size * 0.07), length: CGFloat(size * 0.03), chamferRadius: 0); back.materials = [frame]
        let bn = SCNNode(geometry: back); bn.castsShadow = false; n.addChildNode(bn)
        for side in (bothSides ? [1, -1] : [1]) as [Float] {
            let p = SCNPlane(width: CGFloat(w), height: CGFloat(h)); p.materials = [photo.mat]
            let pn = SCNNode(geometry: p); pn.simdPosition = V3(0, 0, side * size * 0.018); pn.castsShadow = false
            if side < 0 { pn.simdEulerAngles = V3(0, .pi, 0) }
            n.addChildNode(pn)
        }
        return n
    }

    /// Gold coin with his face struck on it.
    static let coin: UIImage = image(128, 128) { g, w, h in
        let r = CGRect(x: 0, y: 0, width: w, height: h)
        g.setFillColor(UIColor(hex: 0xffc21a).cgColor); g.fill(r)
        if let face = Character.faceImage {
            g.saveGState(); g.addEllipse(in: r.insetBy(dx: 13, dy: 13)); g.clip()
            face.draw(in: r.insetBy(dx: -16, dy: -16).offsetBy(dx: 0, dy: -6), blendMode: .luminosity, alpha: 1)
            g.restoreGState()
        }
        g.setStrokeColor(UIColor(hex: 0xfff3b0).cgColor); g.setLineWidth(8); g.strokeEllipse(in: r.insetBy(dx: 7, dy: 7))
        g.setStrokeColor(UIColor(hex: 0xb87a00).cgColor); g.setLineWidth(3); g.strokeEllipse(in: r.insetBy(dx: 13, dy: 13))
    }

    /// The rolling mirror's glass: silver, a streak of shine, and him in it, admiring himself, with hearts.
    static let mirror: UIImage = image(256, 420) { g, w, h in
        let cs = CGColorSpaceCreateDeviceRGB()
        if let grad = CGGradient(colorsSpace: cs, colors: [UIColor(hex: 0xe8f2ff).cgColor, UIColor(hex: 0x9fb4cc).cgColor, UIColor(hex: 0xdfe9f5).cgColor] as CFArray, locations: [0, 0.55, 1]) {
            g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: w, y: h), options: [])
        }
        if let face = Character.faceImage {
            let r = CGRect(x: w * 0.12, y: h * 0.12, width: w * 0.76, height: w * 0.9)
            g.saveGState(); g.addEllipse(in: r); g.clip()
            face.draw(in: r.insetBy(dx: -r.width * 0.12, dy: -r.height * 0.12), blendMode: .normal, alpha: 0.85)
            g.restoreGState()
        }
        let p = NSMutableParagraphStyle(); p.alignment = .center
        for (t, x, y, s) in [("❤️", 0.18, 0.66, 44.0), ("😍", 0.62, 0.7, 52.0), ("✨", 0.78, 0.1, 36.0), ("❤️", 0.42, 0.82, 30.0)] as [(String, CGFloat, CGFloat, CGFloat)] {
            (t as NSString).draw(in: CGRect(x: w * x - s, y: h * y, width: s * 2, height: s * 1.4), withAttributes: [.font: UIFont.systemFont(ofSize: s), .paragraphStyle: p])
        }
        g.setFillColor(UIColor(white: 1, alpha: 0.35).cgColor)            // the shine
        g.move(to: CGPoint(x: w * 0.55, y: 0)); g.addLine(to: CGPoint(x: w * 0.8, y: 0)); g.addLine(to: CGPoint(x: w * 0.25, y: h)); g.addLine(to: CGPoint(x: 0, y: h)); g.fillPath()
    }

    /// Power-up badge: an emoji on a glowing disc.
    static func badge(_ emoji: String, color: UInt32) -> UIImage {
        image(160, 160, opaque: false) { g, w, h in
            g.setFillColor(UIColor(hex: 0x0d1024, alpha: 0.78).cgColor); g.fillEllipse(in: CGRect(x: 6, y: 6, width: w - 12, height: h - 12))
            g.setStrokeColor(UIColor(hex: color).cgColor); g.setLineWidth(9); g.strokeEllipse(in: CGRect(x: 8, y: 8, width: w - 16, height: h - 16))
            g.setStrokeColor(UIColor(white: 1, alpha: 0.9).cgColor); g.setLineWidth(2.5); g.strokeEllipse(in: CGRect(x: 16, y: 16, width: w - 32, height: h - 32))
            let p = NSMutableParagraphStyle(); p.alignment = .center
            (emoji as NSString).draw(in: CGRect(x: 0, y: 30, width: w, height: 110), withAttributes: [.font: UIFont.systemFont(ofSize: 82), .paragraphStyle: p])
        }
    }

    /// Pillar of light over a power-up: bright at the foot, fading out upwards.
    static func pillar(_ color: UInt32) -> UIImage {
        image(16, 128, opaque: false) { g, w, h in
            let c = UIColor(hex: color)
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [c.withAlphaComponent(0).cgColor, c.withAlphaComponent(0.5).cgColor] as CFArray, locations: [0, 1])!
            g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        }
    }
}

extension Art {
    /// The banner on his best-run flag: BEST in gold on red, and the distance.
    static func bestBanner(_ metres: Int) -> UIImage {
        image(256, 148) { g, w, h in
            g.setFillColor(UIColor(hex: 0xd8282a).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            g.setStrokeColor(UIColor(hex: 0xffd23f).cgColor); g.setLineWidth(6); g.stroke(CGRect(x: 5, y: 5, width: w - 10, height: h - 10))
            let ps = NSMutableParagraphStyle(); ps.alignment = .center
            ("BEST" as NSString).draw(in: CGRect(x: 0, y: 14, width: w, height: 70), withAttributes: [.font: UIFont.systemFont(ofSize: 58, weight: .black), .foregroundColor: UIColor(hex: 0xffd23f), .paragraphStyle: ps])
            ("\(metres) m" as NSString).draw(in: CGRect(x: 0, y: 84, width: w, height: 50), withAttributes: [.font: UIFont.systemFont(ofSize: 36, weight: .heavy), .foregroundColor: UIColor.white, .paragraphStyle: ps])
        }
    }
}
