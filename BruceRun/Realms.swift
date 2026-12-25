// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

/// Heaven and Hell: two special stretches, like the time tunnel - through a gate on the roof and into another world for a while, with
/// its own sky, its own road and its own obstacles, and then out again onto the roofs. Heaven is a road of cloud over a sea of cloud,
/// marble and gold, harps and halos and Cupid; Hell is a causeway of black basalt over a lake of lava, fire and skulls and the devil's fork.
/// The pictures they are painted with are here; the roads and obstacles are built in World, the skies in Game.
enum Realm { case tunnel, heaven, hell, bruce }      // bruce: his own world (Bruce 专属空间), the rarest of all

extension Art {
    private static func realmGradient(_ g: CGContext, _ colors: [UInt32], _ stops: [CGFloat], from a: CGPoint, to b: CGPoint) {
        let cs = CGColorSpaceCreateDeviceRGB()
        if let grad = CGGradient(colorsSpace: cs, colors: colors.map { UIColor(hex: $0).cgColor } as CFArray, locations: stops) { g.drawLinearGradient(grad, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
    }
    private static func realmDice(_ seed: UInt64) -> () -> CGFloat {
        var s = seed &* 0x9E3779B97F4A7C15 | 1
        return { s = s &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((s >> 33) % 10000) / 10000 }
    }

    // MARK: Heaven

    /// The road: soft white cloud, a little shading in its billows, and faint gold between the lanes.
    static let cloudFloor: UIImage = image(256, 256) { g, w, h in
        g.setFillColor(UIColor(hex: 0xeef1f6).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let r = realmDice(31)
        for _ in 0..<70 {
            let s = 20 + r() * 60, x = r() * w, y = r() * h
            for dx in [-w, 0, w] { for dy in [-h, 0, h] {
                g.setFillColor(UIColor(hex: r() < 0.5 ? 0xcfd8e6 : 0xffffff, alpha: 0.6).cgColor); g.fillEllipse(in: CGRect(x: x + dx - s / 2, y: y + dy - s / 2, width: s, height: s * 0.7))
            } }
        }
        g.setFillColor(UIColor(hex: 0xf2b51a, alpha: 0.9).cgColor)
        for u in [0.383, 0.617] as [CGFloat] { for k in 0..<4 { g.fill(CGRect(x: u * w - 2, y: CGFloat(k) * h / 4 + 6, width: 4, height: h / 4 - 22)) } }
    }
    /// The sea of cloud far below the road.
    static let cloudSea: UIImage = image(256, 256) { g, w, h in
        g.setFillColor(UIColor(hex: 0xf3f1ec).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let r = realmDice(77)
        for _ in 0..<90 {
            let s = 24 + r() * 70, x = r() * w, y = r() * h
            for dx in [-w, 0, w] { for dy in [-h, 0, h] {
                g.setFillColor(UIColor(hex: r() < 0.4 ? 0xd9dfe9 : 0xffffff, alpha: 0.6).cgColor); g.fillEllipse(in: CGRect(x: x + dx - s / 2, y: y + dy - s / 2, width: s, height: s * 0.6))
            } }
        }
    }
    /// The sky of Heaven, round the camera: blue overhead, warm gold low down, white below.
    static let heavenSky: UIImage = image(64, 512) { g, w, h in
        realmGradient(g, [0x2f6fc4, 0x76aee6, 0xe8cf92, 0xe9dcc0, 0xb9c8dc], [0, 0.3, 0.47, 0.52, 1], from: .zero, to: CGPoint(x: 0, y: h))
    }
    /// Billows of cloud along the horizon, white and gold, with clear sky above them.
    static let cloudRing: UIImage = image(1024, 128, opaque: false) { g, w, h in
        let r = realmDice(5)
        for layer in 0..<3 {
            for _ in 0..<60 {
                let s = 40 + r() * 90, x = r() * w, y = h * (0.55 + 0.12 * CGFloat(layer)) + r() * 20
                g.setFillColor(UIColor(hex: layer == 0 ? 0xfff0c8 : 0xffffff, alpha: 0.9).cgColor); g.fillEllipse(in: CGRect(x: x - s / 2, y: y - s * 0.3, width: s, height: s * 0.6))
                if x < s { g.fillEllipse(in: CGRect(x: x + w - s / 2, y: y - s * 0.3, width: s, height: s * 0.6)) }
            }
        }
        g.setFillColor(UIColor.white.cgColor); g.fill(CGRect(x: 0, y: h * 0.82, width: w, height: h * 0.18))
    }
    /// A ray of light, bright at the root and fading out.
    static func ray(_ hex: UInt32) -> UIImage {
        image(32, 256, opaque: false) { g, w, h in
            let c = UIColor(hex: hex)
            let cs = CGColorSpaceCreateDeviceRGB()
            if let grad = CGGradient(colorsSpace: cs, colors: [c.withAlphaComponent(0.55).cgColor, c.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1]) {
                g.drawLinearGradient(grad, start: CGPoint(x: 0, y: h), end: .zero, options: [])
            }
            g.setBlendMode(.destinationIn)
            if let side = CGGradient(colorsSpace: cs, colors: [UIColor(white: 1, alpha: 0).cgColor, UIColor.white.cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 0.5, 1]) {
                g.drawLinearGradient(side, start: .zero, end: CGPoint(x: w, y: 0), options: [])
            }
        }
    }
    /// A soft round glow (the sun of Heaven, the blood moon of Hell).
    static func glow(_ hex: UInt32) -> UIImage {
        image(128, 128, opaque: false) { g, w, h in
            let c = UIColor(hex: hex), cs = CGColorSpaceCreateDeviceRGB()
            if let grad = CGGradient(colorsSpace: cs, colors: [UIColor.white.cgColor, c.cgColor, c.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 0.22, 1]) {
                g.drawRadialGradient(grad, startCenter: CGPoint(x: w / 2, y: h / 2), startRadius: 0, endCenter: CGPoint(x: w / 2, y: h / 2), endRadius: w / 2, options: [])
            }
        }
    }

    // MARK: Hell

    /// The causeway: black basalt in slabs, and the lava glowing up through the cracks between them (the glow is its own picture).
    static func basalt(lit: Bool) -> UIImage {
        image(256, 256) { g, w, h in
            let r = realmDice(13)
            if lit { g.setFillColor(UIColor.black.cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) }      // the glow is black but for the cracks
            if !lit {
                g.setFillColor(UIColor(hex: 0x1a1414).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                for _ in 0..<500 { g.setFillColor(UIColor(white: r() * 0.18, alpha: 0.5).cgColor); g.fill(CGRect(x: r() * w, y: r() * h, width: 2 + r() * 6, height: 2 + r() * 6)) }
            }
            g.setStrokeColor(UIColor(hex: lit ? 0xff6a1a : 0x2a0a04).cgColor); g.setLineWidth(lit ? 3 : 5); g.setLineCap(.round)
            for _ in 0..<14 {                                               // cracks wandering across the slabs
                var p = CGPoint(x: r() * w, y: r() * h); g.move(to: p)
                for _ in 0..<5 { p = CGPoint(x: p.x + (r() - 0.5) * 70, y: p.y + (r() - 0.5) * 70); g.addLine(to: p) }
                g.strokePath()
            }
            if lit {
                g.setStrokeColor(UIColor(hex: 0xff3a10, alpha: 0.8).cgColor); g.setLineWidth(6)
                for u in [0.383, 0.617] as [CGFloat] { g.move(to: CGPoint(x: u * w, y: 0)); g.addLine(to: CGPoint(x: u * w, y: h)) }      // between the lanes, glowing seams
                g.strokePath()
            }
        }
    }
    /// Molten rock: orange and yellow, swirled, with dark crust floating on it.
    static let lava: UIImage = image(256, 256) { g, w, h in
        realmGradient(g, [0xff5a0a, 0xffb21a, 0xff3a06], [0, 0.5, 1], from: .zero, to: CGPoint(x: w, y: h))
        let r = realmDice(99)
        for _ in 0..<40 {
            let s = 10 + r() * 50, x = r() * w, y = r() * h
            g.setFillColor(UIColor(hex: r() < 0.5 ? 0xffe066 : 0x6a1204, alpha: 0.45).cgColor); g.fillEllipse(in: CGRect(x: x - s / 2, y: y - s / 4, width: s, height: s / 2))
        }
    }
    /// A tongue of flame, for torches, the fire geysers and the gate of Hell.
    static let flame: UIImage = image(64, 128, opaque: false) { g, w, h in
        let cs = CGColorSpaceCreateDeviceRGB()
        g.addEllipse(in: CGRect(x: w * 0.12, y: h * 0.25, width: w * 0.76, height: h * 0.75)); g.move(to: CGPoint(x: w * 0.5, y: 0))
        g.addLine(to: CGPoint(x: w * 0.88, y: h * 0.6)); g.addLine(to: CGPoint(x: w * 0.12, y: h * 0.6)); g.closePath(); g.clip()
        if let grad = CGGradient(colorsSpace: cs, colors: [UIColor(hex: 0xff3a0a, alpha: 0).cgColor, UIColor(hex: 0xff6a10).cgColor, UIColor(hex: 0xffd23f).cgColor, UIColor(hex: 0xfff6c0).cgColor] as CFArray, locations: [0, 0.35, 0.75, 1]) {
            g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        }
    }
    /// The sky of Hell: black overhead, deep red lower down, burning orange at the horizon.
    static let hellSky: UIImage = image(64, 512) { g, w, h in
        realmGradient(g, [0x050102, 0x2a0506, 0x7a1206, 0xff5a1a, 0x3a0805], [0, 0.3, 0.44, 0.5, 1], from: .zero, to: CGPoint(x: 0, y: h))
    }
    /// Volcanoes round the horizon, black against the glow, lava running down them.
    static let volcanoRing: UIImage = image(1024, 128, opaque: false) { g, w, h in
        let r = realmDice(21)
        var x: CGFloat = 0
        while x < w {
            let bw = 90 + r() * 160, bh = h * (0.35 + r() * 0.5), top = h - bh
            g.setFillColor(UIColor(hex: 0x0c0606).cgColor)
            g.move(to: CGPoint(x: x, y: h)); g.addLine(to: CGPoint(x: x + bw * 0.42, y: top)); g.addLine(to: CGPoint(x: x + bw * 0.58, y: top)); g.addLine(to: CGPoint(x: x + bw, y: h)); g.closePath(); g.fillPath()
            g.setStrokeColor(UIColor(hex: 0xff5a10, alpha: 0.9).cgColor); g.setLineWidth(2.5)
            for k in 0..<3 { let sx = x + bw * (0.45 + 0.05 * CGFloat(k)); g.move(to: CGPoint(x: sx, y: top + 2)); g.addLine(to: CGPoint(x: sx + (r() - 0.5) * 40, y: h)); g.strokePath() }
            x += bw * (0.6 + r() * 0.4)
        }
    }

    // MARK: Bruce's own world

    private static let portrait: UIImage? = Bundle.main.path(forResource: "bruce_quote", ofType: "jpg").flatMap { UIImage(contentsOfFile: $0) }
    /// His portrait in a round gold frame: the heart of his gate, and the moon over his world.
    static let faceDisc: UIImage = image(512, 512, opaque: false) { g, w, h in
        let r = CGRect(x: 0, y: 0, width: w, height: h)
        g.setFillColor(UIColor(hex: 0xffc61a).cgColor); g.fillEllipse(in: r)
        if let p = portrait {
            g.saveGState(); g.addEllipse(in: r.insetBy(dx: 26, dy: 26)); g.clip()
            let k: CGFloat = 0.95 * w / 512 * (512 / p.size.width) * 1.05
            p.draw(in: CGRect(x: w / 2 - 0.43 * p.size.width * k, y: h / 2 - 0.44 * p.size.height * k, width: p.size.width * k, height: p.size.height * k))
            g.restoreGState()
        }
        g.setStrokeColor(UIColor(hex: 0xfff3b0).cgColor); g.setLineWidth(10); g.strokeEllipse(in: r.insetBy(dx: 13, dy: 13))
    }
    /// His face struck in gold, for the busts on his statues.
    static let goldFace: UIImage = image(256, 256, opaque: false) { g, w, h in
        let r = CGRect(x: 0, y: 0, width: w, height: h)
        g.addEllipse(in: r.insetBy(dx: 8, dy: 8)); g.clip()
        g.setFillColor(UIColor(hex: 0xe8a812).cgColor); g.fill(r)
        if let face = Character.faceImage { face.draw(in: r.insetBy(dx: -30, dy: -30).offsetBy(dx: 0, dy: -10), blendMode: .luminosity, alpha: 1) }
        g.setFillColor(UIColor(hex: 0xffc61a, alpha: 0.35).cgColor); g.fill(r)
    }
    /// The red carpet: deep red velvet, gold borders, gold between the lanes, and his B woven in faintly.
    static let redCarpet: UIImage = image(256, 256) { g, w, h in
        g.setFillColor(UIColor(hex: 0xa80f1c).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let r = realmDice(41)
        for _ in 0..<900 { g.setFillColor(UIColor(white: r() < 0.5 ? 0 : 1, alpha: 0.05).cgColor); g.fill(CGRect(x: r() * w, y: r() * h, width: 2, height: 2 + r() * 4)) }
        let p = NSMutableParagraphStyle(); p.alignment = .center
        ("B" as NSString).draw(in: CGRect(x: 0, y: h * 0.22, width: w, height: h * 0.6), withAttributes: [.font: UIFont.systemFont(ofSize: 120, weight: .black), .foregroundColor: UIColor(hex: 0xd4303a), .paragraphStyle: p])
        g.setFillColor(UIColor(hex: 0xffc61a).cgColor)
        g.fill(CGRect(x: 0, y: 0, width: 10, height: h)); g.fill(CGRect(x: w - 10, y: 0, width: 10, height: h))
        for u in [0.383, 0.617] as [CGFloat] { g.fill(CGRect(x: u * w - 2, y: 0, width: 4, height: h)) }
    }
    /// His sky: deep violet overhead, hot pink at the horizon - a night out.
    static let bruceSky: UIImage = image(64, 512) { g, w, h in
        realmGradient(g, [0x0c0218, 0x2a0a4a, 0x8a1a8a, 0xff4fb0, 0x1a0626], [0, 0.3, 0.44, 0.5, 1], from: .zero, to: CGPoint(x: 0, y: h))
    }
    /// A stadium all round the horizon, packed, every seat a camera flash.
    static let stadium: UIImage = image(1024, 128, opaque: false) { g, w, h in
        g.setFillColor(UIColor(hex: 0x14061e).cgColor); g.fill(CGRect(x: 0, y: h * 0.35, width: w, height: h * 0.65))
        let r = realmDice(8)
        for _ in 0..<1400 { let a = 0.3 + r() * 0.7; g.setFillColor(UIColor(hex: r() < 0.7 ? 0xffffff : 0xffd23f, alpha: a).cgColor); g.fill(CGRect(x: r() * w, y: h * 0.38 + r() * h * 0.6, width: 1.5, height: 1.5)) }
        let p = NSMutableParagraphStyle(); p.alignment = .center
        for k in 0..<3 { ("BRUCE" as NSString).draw(in: CGRect(x: CGFloat(k) * w / 3, y: h * 0.02, width: w / 3, height: h * 0.4), withAttributes: [.font: UIFont.systemFont(ofSize: 40, weight: .black), .foregroundColor: UIColor(hex: 0xffc61a), .paragraphStyle: p]) }
    }
    /// A neon sign.
    static func neon(_ text: String, _ hex: UInt32) -> UIImage {
        image(512, 128, opaque: false) { g, w, h in
            let p = NSMutableParagraphStyle(); p.alignment = .center
            let sh = NSShadow(); sh.shadowColor = UIColor(hex: hex); sh.shadowBlurRadius = 18; sh.shadowOffset = .zero
            (text as NSString).draw(in: CGRect(x: 0, y: 20, width: w, height: h - 20), withAttributes: [.font: UIFont.systemFont(ofSize: 76, weight: .heavy), .foregroundColor: UIColor(hex: 0xfff4fa), .paragraphStyle: p, .shadow: sh])
        }
    }
    /// The fans' banner.
    static let fanBanner: UIImage = image(512, 96) { g, w, h in
        g.setFillColor(UIColor(hex: 0xd81b60).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        g.setFillColor(UIColor(hex: 0xffc61a).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: 6)); g.fill(CGRect(x: 0, y: h - 6, width: w, height: 6))
        let p = NSMutableParagraphStyle(); p.alignment = .center
        ("BRUCE ❤️ NO.1" as NSString).draw(in: CGRect(x: 0, y: 14, width: w, height: h - 14), withAttributes: [.font: UIFont.systemFont(ofSize: 56, weight: .black), .foregroundColor: UIColor.white, .paragraphStyle: p])
    }
}
