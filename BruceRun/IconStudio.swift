// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit
import CoreImage

#if DEBUG
/// The app icons are made here, in the game itself (`-iconStudio N`, with `-theme`, `-outfit`, `-noUI`, `-plainHero`): the world is shot
/// with him hidden, then he is shot alone against green in a pose, keyed out, and the two are put together with a glow round him and
/// whatever the icon wants on top - speed lines, notes, rays, lightning, a comic outline. The finished 1024 px picture is written to
/// Documents/icon-N.png. Not in the shipped app.
enum IconStudio {
    enum Overlay { case speed, notes, sparkles, comic, rays, bolts, flames, coin, holo, paper, none }
    struct Spec {
        let name: String
        let pose: IconPose                  // him: his pose, and the camera on him
        let world: IconPose?                // the world behind him (nil: painted, not shot)
        let glow: UInt32, overlay: Overlay
        let show: Float                     // how much of him, from the top of his head down (1 = all of him)
        let x: CGFloat                      // where he stands across the icon, 0.5 the middle
        var ink = false                     // drawn as a black shape (Silhouette)
        var magenta = false                 // shot against magenta, not green (for an outfit with green in it)
    }
    /// Him in a pose, seen from low down and a little to one side, looking up: heroic.
    static func pose(_ m: Move, _ phase: Float, spin: Float = -1, lift: Float = 0, yaw: Float) -> IconPose {
        IconPose(move: m, phase: phase, spin: spin, lift: lift, yaw: yaw, cam: V3(1.1, 0.35 + lift, 4.6), look: V3(0, 1.05 + lift, 0), fov: 40)
    }
    static func view(_ cam: V3, _ look: V3, fov: Float = 70) -> IconPose { IconPose(move: .idle, phase: 0, spin: -1, lift: 0, yaw: 0, cam: cam, look: look, fov: fov) }
    static let sunset = view(V3(0, 0.3, -2), V3(0, 10, 60), fov: 55)
    /// One for each icon, in the order of Game.iconNames (the Wanted poster stays as it was).
    static let specs: [Spec] = [
        Spec(name: "AppIcon", pose: pose(.run, 0, yaw: -10), world: nil, glow: 0xffd23f, overlay: .coin, show: 0.5, x: 0.5),      // the coin (master: Tools/icon-masters/IconCoin.png)
        Spec(name: "IconNeon", pose: pose(.cheer, 0.3, yaw: -15), world: view(V3(0, 2, -6), V3(0, 18, 60), fov: 70), glow: 0xff4ac8, overlay: .notes, show: 0.85, x: 0.5),
        Spec(name: "IconSunset", pose: pose(.fly, 0.5, lift: 0.6, yaw: -25), world: sunset, glow: 0xffc070, overlay: .speed, show: 0.8, x: 0.5),
        Spec(name: "IconComic", pose: pose(.vault, 0.5, lift: 0.4, yaw: -35), world: nil, glow: 0xffffff, overlay: .comic, show: 1, x: 0.5),
        Spec(name: "IconSky", pose: pose(.fly, 0.5, lift: 0.6, yaw: -20), world: view(V3(0, 3, -3), V3(0, 50, 60), fov: 80), glow: 0x3ad8ff, overlay: .sparkles, show: 0.82, x: 0.5),
        Spec(name: "IconJersey", pose: pose(.fly, 0.5, lift: 0.6, yaw: -30), world: view(V3(0, 0.6, -2), V3(0, 8, 60), fov: 42), glow: 0xffa060, overlay: .none, show: 0.85, x: 0.5, ink: true),
        Spec(name: "IconMoon", pose: pose(.fly, 0.5, lift: 0.6, yaw: -20), world: view(V3(0, 1, -3), V3(-20, 28, 60), fov: 70), glow: 0xbfe8ff, overlay: .sparkles, show: 0.82, x: 0.5),
        Spec(name: "IconFire", pose: pose(.cheer, 0.8, yaw: -15), world: nil, glow: 0xff6a1a, overlay: .flames, show: 0.85, x: 0.5),
        Spec(name: "IconGalaxy", pose: pose(.fly, 0.5, lift: 0.6, yaw: -20), world: view(V3(0, 3, -3), V3(0, 25, 50), fov: 75), glow: 0xb48aff, overlay: .sparkles, show: 0.82, x: 0.5),
        Spec(name: "IconLegend", pose: pose(.cheer, 0.3, yaw: -12), world: nil, glow: 0xffd23f, overlay: .rays, show: 0.8, x: 0.5),
        Spec(name: "IconCyber", pose: pose(.cheer, 0.3, yaw: -20), world: view(V3(0, 4, -6), V3(0, 20, 60), fov: 70), glow: 0x3aff6a, overlay: .speed, show: 0.85, x: 0.5, magenta: true),
        Spec(name: "IconHolo", pose: pose(.cheer, 0.3, yaw: -18), world: view(V3(0, 3, -5), V3(0, 14, 60), fov: 70), glow: 0x8fd8ff, overlay: .holo, show: 0.9, x: 0.5),
        Spec(name: "IconGraffiti", pose: pose(.run, 0, lift: 0.3, yaw: -30), world: nil, glow: 0xffffff, overlay: .paper, show: 0.95, x: 0.5),
        Spec(name: "IconThunder", pose: pose(.fly, 0.5, lift: 0.6, yaw: -22), world: nil, glow: 0x8fd8ff, overlay: .bolts, show: 0.82, x: 0.5),
        Spec(name: "IconDuality", pose: pose(.fly, 0.5, lift: 0.6, yaw: -20), world: view(V3(0, 2, -4), V3(0, 30, 40), fov: 80), glow: 0xffd27a, overlay: .sparkles, show: 0.82, x: 0.5),
    ]
    static let index: Int? = UserDefaults.standard.object(forKey: "iconStudio") != nil ? UserDefaults.standard.integer(forKey: "iconStudio") : nil      // (read once: it was read from the settings every frame)

    // MARK: Keying

    /// Him shot against green: the green taken out (soft at his edges, the green spill on them taken off), cropped to him.
    static func key(_ shot: UIImage, magenta: Bool = false) -> UIImage? {
        guard let cg = shot.cgImage else { return nil }
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var x0 = w, y0 = h, x1 = 0, y1 = 0
        for y in 0..<h { for x in 0..<w {
            let i = (y * w + x) * 4, r = Float(px[i]) / 255, g = Float(px[i + 1]) / 255, b = Float(px[i + 2]) / 255
            let screen = magenta ? min(r, b) - g : g - max(r, b), a = y < h / 14 ? 0 : 1 - min(1, max(0, (screen - 0.12) / 0.33))      // (the top strip, where the camera notch is, is never him)
            var (r2, g2, b2) = (r, g, b)
            if magenta { r2 = min(r, g * 1.05 + 0.3); b2 = min(b, g * 1.05 + 0.3) } else { g2 = min(g, max(r, b) * 1.05 + 0.02) }      // the spill: no more of the screen's colour than the rest allow
            px[i] = UInt8(r2 * a * 255); px[i + 1] = UInt8(g2 * a * 255); px[i + 2] = UInt8(b2 * a * 255); px[i + 3] = UInt8(a * 255)
            if a > 0.05 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) }
        } }
        guard x1 > x0, y1 > y0, let out = ctx.makeImage(), let cut = out.cropping(to: CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)) else { return nil }
        return UIImage(cgImage: cut)
    }

    // MARK: Putting it together

    static func compose(_ s: Spec, world: UIImage?, hero: UIImage) -> UIImage {
        let N: CGFloat = 1024
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: N, height: N), format: fmt).image { r in
            let g = r.cgContext
            // 1. behind him
            if let world, let cg = world.cgImage {                            // the world, cropped square round the middle of the shot
                let side = min(cg.width, cg.height), crop = CGRect(x: (cg.width - side) / 2, y: (cg.height - side) / 2, width: side, height: side)
                if let sq = cg.cropping(to: crop) { UIImage(cgImage: sq).draw(in: CGRect(x: 0, y: 0, width: N, height: N)) }
            } else { painted(s.overlay, g, N) }
            vignette(g, N, 0.55)
            if s.overlay == .speed { speedLines(g, N, s.glow) }
            if s.overlay == .rays { rays(g, N, 0xffd23f) }
            // 2. him, scaled so that `show` of him fills the height, a glow of his colour behind him
            let full = hero.size, scale = (N * 0.94) / (full.height * CGFloat(s.show)), size = CGSize(width: full.width * scale, height: full.height * scale)
            let rect = CGRect(x: N * s.x - size.width / 2, y: N * 0.05, width: size.width, height: size.height)
            if s.overlay != .coin {                                          // (the coin is his face on its own)
                if let glow = glowImage(hero, s.glow) { glow.draw(in: rect.insetBy(dx: -size.width * 0.12, dy: -size.height * 0.12), blendMode: .normal, alpha: 0.9) }
                if s.overlay == .comic { outline(hero, rect, g) }
                if s.ink, let black = inked(hero) { black.draw(in: rect) } else { hero.draw(in: rect) }
            }
            // 3. in front of him
            switch s.overlay {
            case .notes: notes(g, N)
            case .sparkles, .holo: sparkles(g, N, s.glow)
            case .bolts: bolts(g, N)
            case .comic: comicWord(g, N)
            case .coin: coin(g, N, hero)
            default: break
            }
        }
    }
    /// His shape, blurred, in a colour: the light round him.
    private static func glowImage(_ hero: UIImage, _ hex: UInt32) -> UIImage? {
        guard let ci = CIImage(image: hero) else { return nil }
        let pad = ci.extent.insetBy(dx: -ci.extent.width * 0.14, dy: -ci.extent.height * 0.14)
        let tinted = CIImage(color: CIColor(color: UIColor(hex: hex))).cropped(to: ci.extent).applyingFilter("CIBlendWithAlphaMask", parameters: [kCIInputBackgroundImageKey: CIImage.empty(), kCIInputMaskImageKey: ci])
        let blur = tinted.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: ci.extent.height * 0.025]).cropped(to: pad)
        guard let cg = CIContext().createCGImage(blur.composited(over: CIImage(color: .clear).cropped(to: pad)), from: pad) else { return nil }
        return UIImage(cgImage: cg)
    }
    /// His shape in black: a silhouette (the glow behind it is the edge of light).
    private static func inked(_ hero: UIImage) -> UIImage? {
        guard let ci = CIImage(image: hero) else { return nil }
        let black = CIImage(color: CIColor(red: 0.02, green: 0.01, blue: 0.02)).cropped(to: ci.extent).applyingFilter("CIBlendWithAlphaMask", parameters: [kCIInputBackgroundImageKey: CIImage.empty(), kCIInputMaskImageKey: ci])
        guard let cg = CIContext().createCGImage(black, from: ci.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
    private static func outline(_ hero: UIImage, _ rect: CGRect, _ g: CGContext) {      // a thick black ink line round him, comic-book style: his shape in black, stamped in a ring
        guard let black = inked(hero) else { return }
        let r = rect.height * 0.014
        for k in 0..<16 { let a = CGFloat(k) / 16 * 2 * .pi; black.draw(in: rect.offsetBy(dx: cos(a) * r, dy: sin(a) * r)) }
    }

    // MARK: Painted backgrounds and what goes on top

    private static func painted(_ o: Overlay, _ g: CGContext, _ N: CGFloat) {
        func radial(_ inner: UInt32, _ outer: UInt32) {
            let cols = [UIColor(hex: inner).cgColor, UIColor(hex: outer).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 1]) { g.drawRadialGradient(gr, startCenter: CGPoint(x: N / 2, y: N * 0.45), startRadius: 0, endCenter: CGPoint(x: N / 2, y: N * 0.45), endRadius: N * 0.8, options: [.drawsAfterEndLocation]) }
        }
        switch o {
        case .coin: radial(0xc8202a, 0x3a0408); burst(g, N, 0xff4a4a, 0.25, 24)
        case .comic:
            radial(0xffe23a, 0xff8a1a); burst(g, N, 0xffffff, 0.35, 20)
            var y: CGFloat = 0; while y < N { var x: CGFloat = (Int(y / 26) % 2 == 0) ? 0 : 13; while x < N { let r = 4 + 5 * (y / N); g.setFillColor(UIColor(hex: 0xe8401a, alpha: 0.5).cgColor); g.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)); x += 26 }; y += 26 }
        case .flames:
            radial(0xffa02a, 0x5a0a04)
            var d = Art.PaintDice(7)
            for _ in 0..<40 { let x = d.r(0, N), h = d.r(N * 0.3, N * 0.7), w = d.r(60, 160); g.setFillColor(UIColor(hex: d.pick([0xff4a1a, 0xffa02a, 0xffd23f]), alpha: 0.55).cgColor)
                g.move(to: CGPoint(x: x - w / 2, y: N)); g.addQuadCurve(to: CGPoint(x: x + d.r(-40, 40), y: N - h), control: CGPoint(x: x - w * 0.6, y: N - h * 0.5)); g.addQuadCurve(to: CGPoint(x: x + w / 2, y: N), control: CGPoint(x: x + w * 0.6, y: N - h * 0.4)); g.fillPath() }
        case .rays: radial(0xffe9a8, 0x7a4a08)
        case .paper:                                                        // a page of his sketchbook: ruled faintly, scribbled on
            g.setFillColor(UIColor(hex: 0xf6f4ee).cgColor); g.fill(CGRect(x: 0, y: 0, width: N, height: N))
            for k in 0..<24 { g.setFillColor(UIColor(hex: 0x9ab0d0, alpha: 0.35).cgColor); g.fill(CGRect(x: 0, y: CGFloat(k) * 44 + 20, width: N, height: 2)) }
            var d = Art.PaintDice(5); g.setStrokeColor(UIColor(hex: 0x2a2a2e, alpha: 0.75).cgColor); g.setLineCap(.round)
            for _ in 0..<9 { var p = CGPoint(x: d.r(0, N), y: d.r(0, N)); g.setLineWidth(d.r(3, 7)); g.move(to: p); for _ in 0..<6 { p = CGPoint(x: p.x + d.r(-140, 140), y: p.y + d.r(-140, 140)); g.addQuadCurve(to: p, control: CGPoint(x: p.x + d.r(-80, 80), y: p.y + d.r(-80, 80))) }; g.strokePath() }
            for _ in 0..<5 { let c = CGPoint(x: d.r(60, N - 60), y: d.r(60, N - 60)), r = d.r(26, 50); g.setLineWidth(6); for k in 0..<5 { let a = CGFloat(k) * 4 * .pi / 5 - .pi / 2; let q = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r); if k == 0 { g.move(to: q) } else { g.addLine(to: q) } }; g.closePath(); g.strokePath() }
        case .bolts:
            let cols = [UIColor(hex: 0x1a2a5a).cgColor, UIColor(hex: 0x05081a).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: N), options: []) }
            var d = Art.PaintDice(4); for _ in 0..<14 { let c = CGPoint(x: d.r(0, N), y: d.r(0, N * 0.4)), r = d.r(80, 200); g.setFillColor(UIColor(hex: 0x3a4a7a, alpha: 0.6).cgColor); g.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r * 0.5, width: r * 2, height: r)) }
        default: radial(0x3a3a5a, 0x0a0a14)
        }
    }
    private static func burst(_ g: CGContext, _ N: CGFloat, _ hex: UInt32, _ a: CGFloat, _ n: Int) {
        let c = CGPoint(x: N / 2, y: N * 0.45); g.setFillColor(UIColor(hex: hex, alpha: a).cgColor)
        for k in 0..<n { let a0 = CGFloat(k) / CGFloat(n) * 2 * .pi, a1 = a0 + .pi / CGFloat(n); g.move(to: c); g.addLine(to: CGPoint(x: c.x + cos(a0) * N, y: c.y + sin(a0) * N)); g.addLine(to: CGPoint(x: c.x + cos(a1) * N, y: c.y + sin(a1) * N)); g.closePath(); g.fillPath() }
    }
    private static func rays(_ g: CGContext, _ N: CGFloat, _ hex: UInt32) { burst(g, N, hex, 0.3, 18) }
    private static func vignette(_ g: CGContext, _ N: CGFloat, _ a: CGFloat) {
        let cols = [UIColor(white: 0, alpha: 0).cgColor, UIColor(white: 0, alpha: a).cgColor] as CFArray
        if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0.55, 1]) { g.drawRadialGradient(gr, startCenter: CGPoint(x: N / 2, y: N / 2), startRadius: 0, endCenter: CGPoint(x: N / 2, y: N / 2), endRadius: N * 0.75, options: [.drawsAfterEndLocation]) }
    }
    private static func speedLines(_ g: CGContext, _ N: CGFloat, _ hex: UInt32) {
        var d = Art.PaintDice(31)
        for _ in 0..<22 { let y = d.r(N * 0.1, N * 0.95), l = d.r(N * 0.15, N * 0.4), x = d.r(-N * 0.1, N * 0.9); g.setFillColor(UIColor(hex: d.next() < 0.5 ? 0xffffff : hex, alpha: d.r(0.25, 0.6)).cgColor); g.fill(CGRect(x: x, y: y, width: l, height: d.r(3, 8))) }
    }
    private static func sparkles(_ g: CGContext, _ N: CGFloat, _ hex: UInt32) {
        var d = Art.PaintDice(13)
        for _ in 0..<16 { let c = CGPoint(x: d.r(0, N), y: d.r(0, N)), r = d.r(8, 26); g.setFillColor(UIColor(hex: d.next() < 0.5 ? 0xffffff : hex, alpha: d.r(0.6, 1)).cgColor)
            g.move(to: CGPoint(x: c.x, y: c.y - r)); g.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: c); g.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: c); g.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: c); g.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: c); g.fillPath() }
    }
    private static func notes(_ g: CGContext, _ N: CGFloat) {
        var d = Art.PaintDice(8)
        for k in 0..<7 { let s = d.r(70, 130), c = CGPoint(x: d.r(0, N - s), y: d.r(0, N * 0.7)); g.saveGState(); g.setAlpha(0.9)
            let tint = UIColor(hex: Art.SG.leds[k % 3]); if let img = Art.musicNote.withTintColor(tint).cgImage { g.draw(img, in: CGRect(x: c.x, y: c.y, width: s, height: s)) }; g.restoreGState() }
    }
    private static func bolts(_ g: CGContext, _ N: CGFloat) {
        var d = Art.PaintDice(21)
        for k in 0..<3 {
            var p = CGPoint(x: d.r(N * 0.05, N * 0.95), y: 0); g.setStrokeColor(UIColor(hex: 0xd8f0ff).cgColor); g.setLineWidth(CGFloat(10 - k * 2)); g.setShadow(offset: .zero, blur: 30, color: UIColor(hex: 0x8fd8ff).cgColor)
            g.move(to: p); while p.y < N * 0.8 { p = CGPoint(x: p.x + d.r(-70, 70), y: p.y + d.r(50, 110)); g.addLine(to: p) }; g.strokePath(); g.setShadow(offset: .zero, blur: 0, color: nil)
        }
    }
    private static func comicWord(_ g: CGContext, _ N: CGFloat) {
        let ps = NSMutableParagraphStyle(); ps.alignment = .center
        let font = UIFont.systemFont(ofSize: 230, weight: .black).withTraits(.traitItalic)
        g.saveGState(); g.translateBy(x: N / 2, y: N * 0.83); g.rotate(by: -0.12)
        let r = CGRect(x: -N / 2, y: -140, width: N, height: 280)
        ("RUN!" as NSString).draw(in: r.offsetBy(dx: 10, dy: 12), withAttributes: [.font: font, .foregroundColor: UIColor.black, .paragraphStyle: ps])
        ("RUN!" as NSString).draw(in: r, withAttributes: [.font: font, .foregroundColor: UIColor(hex: 0xe8201a), .strokeColor: UIColor.black, .strokeWidth: -4, .paragraphStyle: ps])
        g.restoreGState()
    }
    private static func coin(_ g: CGContext, _ N: CGFloat, _ hero: UIImage) {
        let c = CGPoint(x: N / 2, y: N * 0.5), R = N * 0.4
        g.setShadow(offset: CGSize(width: 0, height: 18), blur: 40, color: UIColor(white: 0, alpha: 0.6).cgColor)
        g.setFillColor(UIColor(hex: 0xb8860b).cgColor); g.fillEllipse(in: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2)); g.setShadow(offset: .zero, blur: 0, color: nil)
        let cols = [UIColor(hex: 0xfff2a0).cgColor, UIColor(hex: 0xf2c21a).cgColor, UIColor(hex: 0xb8860b).cgColor] as CFArray
        g.saveGState(); g.addEllipse(in: CGRect(x: c.x - R * 0.9, y: c.y - R * 0.9, width: R * 1.8, height: R * 1.8)); g.clip()
        if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.5, 1]) { g.drawLinearGradient(gr, start: CGPoint(x: c.x - R, y: c.y - R), end: CGPoint(x: c.x + R, y: c.y + R), options: []) }
        if let cg = hero.cgImage, let head = cg.cropping(to: CGRect(x: 0, y: 0, width: cg.width, height: Int(Double(cg.height) * 0.3))), let face = goldFace(UIImage(cgImage: head)) {      // his head and shoulders, struck in gold
            let k = (R * 1.55) / face.size.height, sz = CGSize(width: face.size.width * k, height: face.size.height * k)
            face.draw(in: CGRect(x: c.x - sz.width / 2, y: c.y - R * 0.72, width: sz.width, height: sz.height))
        }
        g.restoreGState()
        g.setStrokeColor(UIColor(hex: 0xfff2a0).cgColor); g.setLineWidth(12); g.strokeEllipse(in: CGRect(x: c.x - R * 0.9, y: c.y - R * 0.9, width: R * 1.8, height: R * 1.8))
        sparkles(g, N, 0xfff2a0)
    }
    private static func goldFace(_ f: UIImage) -> UIImage? {
        guard let ci = CIImage(image: f) else { return nil }
        let mono = ci.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0, kCIInputContrastKey: 1.3]).applyingFilter("CIColorMonochrome", parameters: [kCIInputColorKey: CIColor(red: 1, green: 0.8, blue: 0.3), kCIInputIntensityKey: 1])
        guard let cg = CIContext().createCGImage(mono, from: mono.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

private extension UIFont {
    func withTraits(_ t: UIFontDescriptor.SymbolicTraits) -> UIFont { fontDescriptor.withSymbolicTraits(t).map { UIFont(descriptor: $0, size: pointSize) } ?? self }
}
#endif
