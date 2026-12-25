// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Broken Game: the game itself falling apart around him. It starts as a level nobody finished - grey and orange developer grids, "1m"
// stencilled every metre, labels left lying about - and the further he runs the worse it gets: textures go missing (the magenta and
// black checkerboard every game shows when a picture can't be found), whole towers are only their wireframe, polygons tear out into
// spikes, error dialogs stand across the lanes, the sky has holes in it, and the screen itself starts to tear. Every so often the game
// reboots and it all starts clean again (Game.brokenLife). Nothing here is borrowed from any real game or system: the dialogs, the
// blue screen and the cursor are drawn plain.

extension Art {
    enum BG {
        static let magenta: UInt32 = 0xff00dc, void: UInt32 = 0x0a0a0e, orange: UInt32 = 0xe8873a, grey: UInt32 = 0x9a9ca2, dark: UInt32 = 0x55585e
        static let blue: UInt32 = 0x2f5fd8, wire: UInt32 = 0x3aff6a, panel: UInt32 = 0xd8d8d4, title: UInt32 = 0x1f3fa8
    }
    private static func bgFill(_ g: CGContext, _ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }
    private static func mono(_ s: String, _ r: CGRect, _ size: CGFloat, _ hex: UInt32, align: NSTextAlignment = .left, weight: UIFont.Weight = .bold) {
        let ps = NSMutableParagraphStyle(); ps.alignment = align
        (s as NSString).draw(in: r, withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: size, weight: weight), .foregroundColor: UIColor(hex: hex), .paragraphStyle: ps])
    }
    /// Text for a sky: the sky is seen from inside its sphere, so it is written mirrored, to read the right way round.
    static func skyWrite(_ g: CGContext, _ r: CGRect, _ draw: () -> Void) { g.saveGState(); g.translateBy(x: r.midX, y: 0); g.scaleBy(x: -1, y: 1); g.translateBy(x: -r.midX, y: 0); draw(); g.restoreGState() }
    /// The developer's grid: flat colour, a line every metre, a heavier one every four, and the size written in each square.
    static func protoGrid(_ size: Int, base: UInt32, line: UInt32, label: String = "1m", cells: Int = 4) -> UIImage {
        image(size, size) { g, w, h in
            bgFill(g, base, CGRect(x: 0, y: 0, width: w, height: h))
            let c = w / CGFloat(cells)
            for k in 0...cells * 4 { let p = CGFloat(k) * c / 4; bgFill(g, line, CGRect(x: p - 0.75, y: 0, width: 1.5, height: h), 0.35); bgFill(g, line, CGRect(x: 0, y: p - 0.75, width: w, height: 1.5), 0.35) }
            for k in 0...cells { let p = CGFloat(k) * c; bgFill(g, line, CGRect(x: p - 2, y: 0, width: 4, height: h), 0.8); bgFill(g, line, CGRect(x: 0, y: p - 2, width: w, height: 4), 0.8) }
            for r in 0..<cells { for k in 0..<cells { mono(label, CGRect(x: CGFloat(k) * c + 6, y: CGFloat(r) * c + 4, width: c, height: 20), max(10, c * 0.12), line) } }
        }
    }
    /// The checkerboard of a missing texture.
    static func missing(_ size: Int, squares: Int = 8) -> UIImage {
        image(size, size) { g, w, h in
            let s = w / CGFloat(squares)
            for r in 0..<squares { for c in 0..<squares { bgFill(g, (r + c) % 2 == 0 ? BG.magenta : BG.void, CGRect(x: CGFloat(c) * s, y: CGFloat(r) * s, width: s, height: s)) } }
        }
    }
    static let bgMissing: UIImage = missing(256)

    /// The sky, half of it not there: a plain gradient torn into by black squares of nothing (gridded, the way an editor shows empty
    /// space), smeared in streaks, its sun a square with a question mark in it, and a note that the skybox was never found.
    static func brokenSky() -> UIImage {
        once("brokensky") { image(2048, 1024) { g, w, h in
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0x3a6ad8).cgColor, UIColor(hex: 0x8ab8f0).cgColor, UIColor(hex: 0xd8e4f0).cgColor] as CFArray, locations: [0, 0.38, 0.5])!
            g.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: h / 2), options: [])
            bgFill(g, 0x5a5c62, CGRect(x: 0, y: h / 2, width: w, height: h / 2))
            var d = PaintDice(404)
            for _ in 0..<26 {                                                // holes: the void, with its grid
                let r = CGRect(x: d.next() * w, y: d.r(0, h * 0.46), width: d.r(40, 220), height: d.r(30, 160))
                bgFill(g, BG.void, r); g.setStrokeColor(UIColor(hex: 0x2a2c34).cgColor); g.setLineWidth(1)
                var x = r.minX; while x < r.maxX { g.move(to: CGPoint(x: x, y: r.minY)); g.addLine(to: CGPoint(x: x, y: r.maxY)); x += 16 }
                var y = r.minY; while y < r.maxY { g.move(to: CGPoint(x: r.minX, y: y)); g.addLine(to: CGPoint(x: r.maxX, y: y)); y += 16 }
                g.strokePath()
            }
            for _ in 0..<40 { let y = d.r(0, h * 0.5); bgFill(g, d.pick([0x8ab8f0, 0xd8e4f0, 0x3a6ad8, BG.magenta]), CGRect(x: d.next() * w, y: y, width: d.r(120, 600), height: d.r(2, 9)), d.r(0.4, 0.9)) }      // streaks
            for _ in 0..<6 { if let m = missing(64, squares: 4).cgImage { let p = CGPoint(x: d.next() * w, y: d.r(0, h * 0.44)); g.draw(m, in: CGRect(x: p.x, y: p.y, width: 64, height: 64)) } }
            let sun = at(170, 28); if let m = missing(64, squares: 4).cgImage { g.draw(m, in: CGRect(x: sun.x - 30, y: sun.y - 30, width: 60, height: 60)) }      // the sun: a texture that never loaded
            let r1 = CGRect(x: sun.x - 40, y: sun.y + 34, width: 80, height: 20); skyWrite(g, r1) { mono("sun.png", r1, 13, 0xffffff, align: .center) }
            let r2 = CGRect(x: at(150, 40).x, y: at(150, 40).y, width: 360, height: 24), r3 = CGRect(x: at(196, 18).x, y: at(196, 18).y, width: 240, height: 22)
            skyWrite(g, r2) { mono("SKYBOX_NOT_FOUND (0x0000BRUCE)", r2, 15, 0xffffff) }; skyWrite(g, r3) { mono("// TODO: clouds", r3, 14, 0x2a2a3a) }
        } }
    }
    static func brokenLight() -> UIImage { once("brokenlight") { image(128, 64) { g, w, h in g.setFillColor(UIColor(hex: 0xc8ccd4).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) } } }

    /// The towers: the orange developer grid, the grey one with its placeholder name, or a texture that never loaded.
    static func brokenFacade(_ v: Int) -> UIImage {
        once("facade\(Place.broken.rawValue).\(v).false") {
            switch v % 3 {
            case 0: return protoGrid(512, base: BG.orange, line: 0x5a2a0a)
            case 1: return image(512, 512) { g, w, h in
                protoGrid(512, base: BG.grey, line: 0x3a3c42).draw(in: CGRect(x: 0, y: 0, width: w, height: h))
                bgFill(g, 0xffffff, CGRect(x: 40, y: 200, width: 432, height: 110), 0.85)
                mono("building_placeholder_v2", CGRect(x: 52, y: 214, width: 420, height: 30), 26, 0x1a1a1e); mono("// replace before launch!!", CGRect(x: 52, y: 258, width: 420, height: 30), 22, 0xc8282a)
            }
            default: return missing(512, squares: 8)
            }
        }
    }
    /// The skyline: unfinished blocks in grey, some only their outline in green wire.
    static func brokenHorizon() -> UIImage {
        once("horizon\(Place.broken.rawValue).false") { image(2048, 256, opaque: false) { g, w, h in
            var d = PaintDice(9), x: CGFloat = 0
            while x < w {
                let bw = d.r(24, 70), bh = d.r(40, 200), r = CGRect(x: x, y: h - bh, width: bw, height: bh)
                if d.next() < 0.4 { g.setStrokeColor(UIColor(hex: BG.wire).cgColor); g.setLineWidth(1.5); g.stroke(r); g.move(to: r.origin); g.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); g.move(to: CGPoint(x: r.maxX, y: r.minY)); g.addLine(to: CGPoint(x: r.minX, y: r.maxY)); g.strokePath() }
                else if d.next() < 0.2 { if let m = missing(64, squares: 4).cgImage { g.draw(m, in: r) } }
                else { bgFill(g, d.pick([0x8a8c92, 0x7a7c82, 0xb8682a]), r) }
                x += bw + d.r(2, 30)
            }
        } }
    }
    /// The way he runs: grey developer grid, the lanes in yellow tape, arrows pointing the way, coordinates written on it.
    static func brokenDeck() -> UIImage {
        once("deck\(Place.broken.rawValue)") { image(1024, 1024) { g, w, h in
            protoGrid(1024, base: 0x6a6c72, line: 0x2a2c30, label: "", cells: 4).draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            for u in [0.383, 0.617] as [CGFloat] { var y: CGFloat = 0; while y < h { bgFill(g, 0xf2d21a, CGRect(x: u * w - 8, y: y + 20, width: 16, height: 150)); y += 256 } }
            for u in [0.118, 0.882] as [CGFloat] { var y: CGFloat = 0; while y < h { bgFill(g, y.truncatingRemainder(dividingBy: 128) < 64 ? 0xf2d21a : 0x1a1a1e, CGRect(x: u * w - 16, y: y, width: 32, height: 64)); y += 64 } }
        } }
    }
    /// Below: the editor's endless blue grid.
    static let brokenGround: UIImage = protoGrid(512, base: 0x2a3a5a, line: 0x5a7ab8, label: "", cells: 2)
    /// The box he hurdles: a model that never loaded.
    static func brokenCrate() -> UIImage {
        once("crate\(Place.broken.rawValue)") { image(256, 256) { g, w, h in
            missing(256, squares: 4).draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            bgFill(g, 0x000000, CGRect(x: 0, y: 104, width: w, height: 48), 0.8); mono("MISSING_MODEL", CGRect(x: 0, y: 112, width: w, height: 34), 24, 0xffffff, align: .center, weight: .black)
        } }
    }
    /// The block he goes round: an error dialog, as big as a door.
    static func brokenWall() -> UIImage {
        once("wall\(Place.broken.rawValue).false") { errorDialog(256, 512, title: "Error", lines: ["Bruce.exe has", "stopped", "responding."], seed: 1) }
    }
    static func errorDialog(_ w: Int, _ h: Int, title: String, lines: [String], seed: UInt64) -> UIImage {
        image(w, h) { g, W, H in
            bgFill(g, BG.panel, CGRect(x: 0, y: 0, width: W, height: H))
            bgFill(g, 0xffffff, CGRect(x: 0, y: 0, width: W, height: 4)); bgFill(g, 0x6a6a6a, CGRect(x: 0, y: H - 4, width: W, height: 4))
            bgFill(g, BG.title, CGRect(x: 6, y: 6, width: W - 12, height: H * 0.09))
            mono(title, CGRect(x: 14, y: 10, width: W - 60, height: H * 0.08), H * 0.045, 0xffffff)
            bgFill(g, BG.panel, CGRect(x: W - 6 - H * 0.075, y: 10, width: H * 0.07, height: H * 0.065)); mono("×", CGRect(x: W - 6 - H * 0.075, y: 6, width: H * 0.07, height: H * 0.07), H * 0.05, 0x1a1a1a, align: .center, weight: .black)
            let ic = CGRect(x: W * 0.36, y: H * 0.17, width: W * 0.28, height: W * 0.28)
            g.setFillColor(UIColor(hex: 0xd8282a).cgColor); g.fillEllipse(in: ic); g.setStrokeColor(UIColor.white.cgColor); g.setLineWidth(W * 0.03)
            g.move(to: CGPoint(x: ic.minX + ic.width * 0.3, y: ic.minY + ic.height * 0.3)); g.addLine(to: CGPoint(x: ic.maxX - ic.width * 0.3, y: ic.maxY - ic.height * 0.3))
            g.move(to: CGPoint(x: ic.maxX - ic.width * 0.3, y: ic.minY + ic.height * 0.3)); g.addLine(to: CGPoint(x: ic.minX + ic.width * 0.3, y: ic.maxY - ic.height * 0.3)); g.strokePath()
            for (k, l) in lines.enumerated() { mono(l, CGRect(x: 8, y: H * 0.4 + CGFloat(k) * H * 0.07, width: W - 16, height: H * 0.07), min(H * 0.045, W * 0.075), 0x1a1a1a, align: .center) }
            let b = CGRect(x: W * 0.28, y: H * 0.8, width: W * 0.44, height: H * 0.09)
            bgFill(g, 0xe8e8e4, b); g.setStrokeColor(UIColor(hex: 0x1a1a1a).cgColor); g.setLineWidth(3); g.stroke(b)
            mono("OK", CGRect(x: b.minX, y: b.minY + b.height * 0.18, width: b.width, height: b.height), b.height * 0.5, 0x1a1a1a, align: .center, weight: .heavy)
            _ = seed
        }
    }
    /// Things that stand in the broken world: a cursor as big as a house, a loading wheel, a blue screen, the dialogs, debug labels.
    static func brokenCut(_ kind: String) -> UIImage {
        once("brokencut." + kind) {
            switch kind {
            case "cursor": return image(256, 256, opaque: false) { g, w, h in
                let p = UIBezierPath(); p.move(to: CGPoint(x: 70, y: 20)); p.addLine(to: CGPoint(x: 70, y: 210)); p.addLine(to: CGPoint(x: 114, y: 168)); p.addLine(to: CGPoint(x: 146, y: 236))
                p.addLine(to: CGPoint(x: 176, y: 222)); p.addLine(to: CGPoint(x: 144, y: 156)); p.addLine(to: CGPoint(x: 204, y: 156)); p.close()
                g.addPath(p.cgPath); g.setFillColor(UIColor.white.cgColor); g.setStrokeColor(UIColor.black.cgColor); g.setLineWidth(10); g.setLineJoin(.miter); g.drawPath(using: .fillStroke)
            }
            case "spinner": return image(256, 256, opaque: false) { g, w, h in
                for k in 0..<12 { let a = CGFloat(k) / 12 * 2 * .pi; g.setStrokeColor(UIColor(white: 1, alpha: 0.2 + 0.8 * CGFloat(k) / 11).cgColor); g.setLineWidth(18); g.setLineCap(.round)
                    g.move(to: CGPoint(x: 128 + cos(a) * 52, y: 128 + sin(a) * 52)); g.addLine(to: CGPoint(x: 128 + cos(a) * 104, y: 128 + sin(a) * 104)); g.strokePath() }
            }
            case "bsod": return image(256, 320) { g, w, h in
                bgFill(g, BG.blue, CGRect(x: 0, y: 0, width: w, height: h))
                mono(":(", CGRect(x: 22, y: 26, width: 200, height: 90), 72, 0xffffff, weight: .regular)
                for (k, l) in ["Your run ran into a", "problem and needs to", "restart.", "", "0% complete", "", "STOP: BRUCE_TOO_FAST"].enumerated() { mono(l, CGRect(x: 24, y: 130 + CGFloat(k) * 22, width: 220, height: 22), 14, 0xffffff, weight: .medium) }
            }
            case "404": return image(512, 256, opaque: false) { g, w, h in mono("404", CGRect(x: 0, y: 10, width: w, height: 240), 210, BG.magenta, align: .center, weight: .black) }
            case "dialog2": return errorDialog(320, 256, title: "Warning", lines: ["World not found.", "Continue anyway?"], seed: 2)
            case "dialog3": return errorDialog(320, 256, title: "Fatal Error", lines: ["NullReference:", "city == nil"], seed: 3)
            default:                                                         // a debug label: "label:<text>"
                let text = kind.hasPrefix("label:") ? String(kind.dropFirst(6)) : kind
                return image(512, 96, opaque: false) { g, w, h in bgFill(g, 0x000000, CGRect(x: 0, y: 0, width: w, height: h), 0.7); mono(text, CGRect(x: 12, y: 24, width: w - 24, height: 56), 34, 0x3aff6a) }
            }
        }
    }
    /// The loading bar he slides under: stuck at 99%.
    static let loadingBar: UIImage = image(512, 64) { g, w, h in
        bgFill(g, 0x1a1a1e, CGRect(x: 0, y: 0, width: w, height: h)); bgFill(g, 0x3aff6a, CGRect(x: 4, y: 4, width: (w - 8) * 0.99, height: h - 8))
        for k in 0..<24 { bgFill(g, 0x1a1a1e, CGRect(x: 8 + CGFloat(k) * 21, y: 4, width: 4, height: h - 8)) }
        mono("LOADING... 99%", CGRect(x: 0, y: 14, width: w, height: 40), 30, 0x0a0a0e, align: .center, weight: .black)
    }

    // MARK: Falling apart

    /// Every material that tears itself up as the level breaks down; Game sets how badly (0...1) each frame.
    static var glitchy: [SCNMaterial] = []
    static func glitchify(_ m: SCNMaterial) {
        guard !glitchy.contains(where: { $0 === m }) else { return }
        m.shaderModifiers = [.geometry: glitchGeometry, .surface: glitchSurface]
        m.setValue(NSNumber(value: Float(0)), forKey: "glitch"); glitchy.append(m)      // (a float from the start: an int 0 here, then floats, made SceneKit warn that the effect would animate wrongly)
    }
    /// Takes the tearing off a material again (it is going back to being an ordinary city's).
    static func unglitch(_ m: SCNMaterial) {
        guard let i = glitchy.firstIndex(where: { $0 === m }) else { return }
        glitchy.remove(at: i); m.shaderModifiers = nil
    }
    static func setGlitch(_ v: Float) { let n = NSNumber(value: v); for m in glitchy { m.setValue(n, forKey: "glitch") } }
    /// Polygons tearing out into spikes, and slices of a tower slipping sideways, a few at a time, changing several times a second.
    private static let glitchGeometry = """
    #pragma arguments
    float glitch;
    #pragma body
    float3 p = _geometry.position.xyz;
    float t = floor(scn_frame.time * 6.0);
    float h = fract(sin(dot(floor(p * 0.7) + t, float3(12.9898, 78.233, 37.719))) * 43758.5453);
    if (h < glitch * 0.07) { _geometry.position.xyz += _geometry.normal * (1.5 + 14.0 * fract(h * 97.0)) * glitch; }
    float s = fract(sin(floor(p.y * 0.25) * 91.7 + t * 13.1) * 43758.5453);
    if (s < glitch * 0.12) { _geometry.position.x += (s * 40.0 - 2.0) * glitch; }
    """
    /// Patches of the picture going missing: the magenta-and-black checkerboard showing through in blocks that come and go.
    private static let glitchSurface = """
    #pragma arguments
    float glitch;
    #pragma body
    float t = floor(scn_frame.time * 4.0);
    float2 uv = _surface.diffuseTexcoord;
    float blk = fract(sin(dot(floor(uv * 2.0) + t * 0.37, float2(12.9898, 78.233))) * 43758.5453);
    if (blk < glitch * 0.45) {
        float c = fmod(floor(uv.x * 8.0) + floor(uv.y * 8.0), 2.0);
        _surface.diffuse = c > 0.5 ? float4(1.0, 0.0, 0.86, 1.0) : float4(0.04, 0.04, 0.06, 1.0);
    }
    """
}
