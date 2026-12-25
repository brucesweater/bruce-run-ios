// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Silhouette City: nothing but black shapes against a burning sunset - towers, cranes, palms, a Ferris wheel, pylons with birds on the
// wires, and him. There is no detail anywhere: the haze is the colour of the sky at the horizon, so the further off a thing stands the
// more of the sunset shows through it, and the city falls back in layers like a poster. Only the coins glow, and a thin edge of
// sunlight round anything near enough to trip over (silhouettify). Later the sun goes down and the glow turns pink, then violet.
// The pictures are here; the shapes are in Scenery (silhouetteWorld), World (its obstacles) and Game (styleHero).

extension Art {
    enum SL { static let rim: UInt32 = 0xffa060, ink: UInt32 = 0x000000 }
    private static func slFill(_ g: CGContext, _ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }

    /// The sky: violet overhead burning down through rose and orange to gold at the horizon, a huge sun sinking straight ahead, thin
    /// streaks of cloud across it, birds; below the horizon, the dark.
    static func silhouetteSky() -> UIImage {
        once("silsky") { image(2048, 1024) { g, w, h in
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            let cols = [UIColor(hex: 0x24123e).cgColor, UIColor(hex: 0x5a1e5e).cgColor, UIColor(hex: 0xb83a5e).cgColor, UIColor(hex: 0xf26a3a).cgColor, UIColor(hex: 0xffc070).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.35, 0.62, 0.84, 1]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h / 2), options: []) }
            slFill(g, 0x1a0a16, CGRect(x: 0, y: h / 2, width: w, height: h / 2))
            let sun = at(180, 7)
            for (r, a) in [(300.0, 0.25), (150.0, 0.45), (90.0, 0.7)] as [(CGFloat, CGFloat)] {
                let glow = [UIColor(hex: 0xffd890, alpha: a).cgColor, UIColor(hex: 0xffd890, alpha: 0).cgColor] as CFArray
                if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glow, locations: [0, 1]) { g.drawRadialGradient(gr, startCenter: sun, startRadius: 0, endCenter: sun, endRadius: r, options: []) }
            }
            g.setFillColor(UIColor(hex: 0xfff0c0).cgColor); g.fillEllipse(in: CGRect(x: sun.x - 64, y: sun.y - 64, width: 128, height: 128))
            var d = PaintDice(66)
            for _ in 0..<26 { let c = at(d.r(0, 360), d.r(6, 30)), l = d.r(120, 420); slFill(g, d.pick([0x7a2a4a, 0x9a3a4a, 0x5a2048]), CGRect(x: c.x - l / 2, y: c.y, width: l, height: d.r(3, 9)), d.r(0.4, 0.8)) }      // streaks of cloud
            g.setStrokeColor(UIColor.black.cgColor); g.setLineWidth(3); g.setLineCap(.round)
            for _ in 0..<18 { let c = at(d.r(150, 220), d.r(10, 34)), s = d.r(5, 10); g.move(to: CGPoint(x: c.x - s, y: c.y - s * 0.4)); g.addQuadCurve(to: c, control: CGPoint(x: c.x - s * 0.5, y: c.y - s * 0.6)); g.addQuadCurve(to: CGPoint(x: c.x + s, y: c.y - s * 0.4), control: CGPoint(x: c.x + s * 0.5, y: c.y - s * 0.6)); g.strokePath() }      // birds
        } }
    }
    static func silhouetteLight() -> UIImage {
        once("sillight") { image(128, 64) { g, w, h in
            let cols = [UIColor(hex: 0x5a1e5e).cgColor, UIColor(hex: 0xf26a3a).cgColor, UIColor(hex: 0x1a0a16).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.5, 0.52]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h), options: []) }
        } }
    }
    static let silhouetteBlack: UIImage = image(8, 8) { g, w, h in g.setFillColor(UIColor.black.cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
    /// The far edge of the world: the last city, dim purple against the glow (it is the furthest layer, the most sunset in it).
    static func silhouetteHorizon() -> UIImage {
        once("horizon\(Place.silhouette.rawValue)") { image(2048, 256, opaque: false) { g, w, h in
            var d = PaintDice(48), x: CGFloat = 0
            g.setFillColor(UIColor(hex: 0x7a3048).cgColor)
            while x < w {
                let bw = d.r(14, 46), bh = d.r(20, 130) * (0.6 + 0.4 * abs(sin(x / 300)))
                g.fill(CGRect(x: x, y: h - bh, width: bw, height: bh)); if d.next() < 0.3 { g.fill(CGRect(x: x + bw / 2 - 1, y: h - bh - 30, width: 2, height: 30)) }
                x += bw + d.r(0, 10)
            }
        } }
    }
    /// The road: black, the lanes marked so faintly they are only there when the light catches them, an edge of sunset down each side.
    static func silhouetteDeck() -> UIImage {
        once("deck\(Place.silhouette.rawValue)") { image(512, 512) { g, w, h in
            slFill(g, 0x050304, CGRect(x: 0, y: 0, width: w, height: h))
            for u in [0.383, 0.617] as [CGFloat] { var y: CGFloat = 10; while y < h { slFill(g, 0x3a1e1a, CGRect(x: u * w - 3, y: y, width: 6, height: 80)); y += 128 } }
            for u in [0.118, 0.882] as [CGFloat] { slFill(g, 0xb85030, CGRect(x: u * w - 3, y: 0, width: 6, height: h), 0.9) }
        } }
    }
    /// The box he hurdles, and the block he goes round: black, a line of sunlight along their edges.
    static func silhouetteCrate() -> UIImage {
        once("crate\(Place.silhouette.rawValue)") { image(128, 128) { g, w, h in
            slFill(g, 0x000000, CGRect(x: 0, y: 0, width: w, height: h))
            g.setStrokeColor(UIColor(hex: SL.rim).cgColor); g.setLineWidth(6); g.stroke(CGRect(x: 3, y: 3, width: w - 6, height: h - 6))
        } }
    }
    static func silhouetteWall() -> UIImage {
        once("wall\(Place.silhouette.rawValue)") { image(128, 256) { g, w, h in
            slFill(g, 0x000000, CGRect(x: 0, y: 0, width: w, height: h))
            g.setStrokeColor(UIColor(hex: SL.rim).cgColor); g.setLineWidth(5); g.stroke(CGRect(x: 2.5, y: 2.5, width: w - 5, height: h - 5))
        } }
    }
    /// A bird, for the flock: black, wings up.
    static let silhouetteBird: UIImage = image(64, 32, opaque: false) { g, w, h in
        g.setFillColor(UIColor.black.cgColor)
        g.move(to: CGPoint(x: 0, y: 4)); g.addQuadCurve(to: CGPoint(x: w / 2, y: h * 0.7), control: CGPoint(x: w * 0.3, y: h * 0.2)); g.addQuadCurve(to: CGPoint(x: w, y: 4), control: CGPoint(x: w * 0.7, y: h * 0.2))
        g.addQuadCurve(to: CGPoint(x: w / 2, y: h), control: CGPoint(x: w * 0.7, y: h * 0.5)); g.addQuadCurve(to: CGPoint(x: 0, y: 4), control: CGPoint(x: w * 0.3, y: h * 0.5)); g.fillPath()
    }

    /// Black, with a thin edge of sunset where it turns away from him: how anything near the course is drawn here.
    static func silhouettify(_ m: SCNMaterial) {
        m.lightingModel = .constant; m.diffuse.contents = UIColor.black; m.emission.contents = UIColor.black; m.normal.contents = nil
        m.shaderModifiers = [.fragment: silhouetteRim]
    }
    static let silhouetteRim = """
    #pragma body
    float facing = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
    float rim = pow(1.0 - facing, 3.0);
    _output.color.rgb = float3(1.0, 0.56, 0.3) * rim * 1.3;
    """
}
