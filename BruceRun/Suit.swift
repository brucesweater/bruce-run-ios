// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// CEO BRUCE (1.1, his wish): "one more outfit - all suit, with a tie, very professional; hidden: only a redeem code gives it; legendary".
// Every other outfit is something worn over his T-shirt and shorts. This one is tailored on him, in layers, as a suit is:
//   the shirt     his T-shirt itself, repainted (Game.suitUp): white where the jacket is open, a placket, buttons
//   the tie       a ribbon of silk that follows his chest between the shirt and the jacket, a knot at the collar, a gold bar
//   the collar    the shirt's, standing round his neck, its two points cut out of a band
//   the jacket    a shell of cloth cut to his measure (`jacket`), from the collar to below his seat, open in a V to the top button -
//                 the shirt and tie are seen through the opening, with real depth - and pinstriped
//   over it       a second shell a few millimetres out (`trim`), all cut away but what lies on a jacket: the collar and the notched
//                 lapels, the pocket flaps, the breast pocket and its square, the buttons
//   the sleeves   one piece from a padded shoulder to the elbow, one to the wrist, a white cuff with a gold link, three buttons
//   the trousers  one leg from hip to knee and one to the shoe, in the jacket's cloth; dark socks, black leather shoes
// The first cut (the same day) only repainted his T-shirt and shorts: "it looks way too bad - make it like a real suit".
enum Suit {
    static let navy: UInt32 = 0x151b2e, shirt: UInt32 = 0xf4f4ef, tie: UInt32 = 0x7d1322, gold: UInt32 = 0xe8c15a

    // MARK: Cut

    /// The jacket's measure at each height (metres, in his chest's own space: 0 is his hips, 0.6 his collar): half its width, how far
    /// it stands out in front of him and behind. A little more than he measures himself, taken in at the waist, squared at the shoulder.
    private static let rings: [(y: Float, hx: Float, zf: Float, zb: Float)] = [
        (-0.200, 0.210, 0.137, 0.137), (-0.100, 0.207, 0.140, 0.137), (0.000, 0.197, 0.143, 0.134), (0.100, 0.185, 0.134, 0.127),
        (0.200, 0.177, 0.128, 0.119), (0.300, 0.190, 0.139, 0.125), (0.400, 0.223, 0.150, 0.146), (0.500, 0.259, 0.122, 0.148),
        (0.560, 0.248, 0.100, 0.137), (0.600, 0.180, 0.070, 0.116), (0.635, 0.092, 0.050, 0.100)]
    static let top: Float = 0.635, hem: Float = -0.2
    /// A smooth curve through measures taken at uneven heights.
    private static func through(_ ys: [Float], _ vs: [Float], _ y: Float) -> Float {
        guard let k = (0..<ys.count - 1).first(where: { y <= ys[$0 + 1] }) else { return vs[vs.count - 1] }
        if y <= ys[0] { return vs[0] }
        func slope(_ i: Int) -> Float { i == 0 ? (vs[1] - vs[0]) / (ys[1] - ys[0]) : i == ys.count - 1 ? (vs[i] - vs[i - 1]) / (ys[i] - ys[i - 1]) : (vs[i + 1] - vs[i - 1]) / (ys[i + 1] - ys[i - 1]) }
        let h = ys[k + 1] - ys[k], t = (y - ys[k]) / h, t2 = t * t, t3 = t2 * t
        return (2 * t3 - 3 * t2 + 1) * vs[k] + (t3 - 2 * t2 + t) * h * slope(k) + (-2 * t3 + 3 * t2) * vs[k + 1] + (t3 - t2) * h * slope(k + 1)
    }
    /// A point of the jacket: u round him (0 his right side, 0.25 the middle of his chest, 0.5 his left side, 0.75 his back), v from the
    /// collar (0) down to the hem (1) - as his T-shirt's picture is laid out, so the two are painted alike.
    private static func cloth(_ u: Float, _ v: Float) -> V3 {
        let y = top - v * (top - hem), ys = rings.map(\.y)
        let hx = through(ys, rings.map(\.hx), y), zf = through(ys, rings.map(\.zf), y), zb = through(ys, rings.map(\.zb), y)
        let a = 2 * Float.pi * u, c = cos(a), s = sin(a), e: Float = 0.8      // (squarer than an ellipse: a chest, not a barrel)
        return V3(-hx * (c < 0 ? -1 : 1) * pow(abs(c), e), y, (s >= 0 ? zf : zb) * (s < 0 ? -1 : 1) * pow(abs(s), e))
    }
    private static func out(_ u: Float, _ v: Float, _ d: Float) -> V3 {      // the same point, d further out from him
        let e: Float = 0.004, n = simd_cross(cloth(u, min(1, v + e)) - cloth(u, max(0, v - e)), cloth(u + e, v) - cloth(u - e, v))
        return cloth(u, v) + simd_normalize(n) * d
    }
    static func jacket() -> SCNGeometry { surface(cols: 56, rows: 40, wrap: true) { cloth($0, $1) } }
    static func trim() -> SCNGeometry { surface(cols: 56, rows: 40, wrap: true) { out($0, $1, 0.0065) } }
    /// The shirt collar: a band round the front of his neck, standing out a little as it comes down, its two points cut out of it (`collarPicture`).
    static func collar() -> SCNGeometry {
        surface(cols: 24, rows: 6, wrap: false) { u, v in
            let phi = (u - 0.5) * 2.9, r: Float = 0.0665 + 0.026 * v
            return V3(r * sin(phi), 0.648 - 0.092 * v, -0.02 + r * cos(phi))
        }
    }
    /// The tie's blade: down from the knot over his chest - out over it, in again to the waist - behind the jacket's top button.
    static func blade() -> SCNGeometry {
        let ys: [Float] = [0.14, 0.22, 0.32, 0.42, 0.50, 0.575], zs: [Float] = [0.121, 0.125, 0.137, 0.143, 0.114, 0.085], ws: [Float] = [0.036, 0.036, 0.033, 0.028, 0.023, 0.018]
        return surface(cols: 6, rows: 22, wrap: false) { u, v in
            let y = 0.575 - v * (0.575 - 0.14), x = (u - 0.5) * 2
            return V3(x * through(ys, ws, y), y, through(ys, zs, y) - 0.004 * x * x)
        }
    }
    static func knot() -> SCNGeometry {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: -0.025, y: 0)); p.addLine(to: CGPoint(x: 0.025, y: 0)); p.addLine(to: CGPoint(x: 0.017, y: -0.044)); p.addLine(to: CGPoint(x: -0.017, y: -0.044)); p.close()
        p.flatness = 0.0005
        let g = SCNShape(path: p, extrusionDepth: 0.016); g.chamferRadius = 0.004
        return g
    }
    /// A sheet of cloth: f gives the place of each point of a cols x rows grid (u across, v down); smooth all over.
    static func surface(cols: Int, rows: Int, wrap: Bool, _ f: (Float, Float) -> V3) -> SCNGeometry {
        let w = cols + 1
        var pos: [V3] = [], uv: [Float] = []
        for j in 0...rows { for i in 0...cols { let u = Float(i) / Float(cols), v = Float(j) / Float(rows); pos.append(f(u, v)); uv += [u, v] } }
        var nor: [V3] = []
        for j in 0...rows { for i in 0...cols {
            let l = wrap ? (i == 0 ? cols - 1 : i - 1) : max(0, i - 1), r = wrap ? (i == cols ? 1 : i + 1) : min(cols, i + 1)
            let n = simd_cross(pos[min(rows, j + 1) * w + i] - pos[max(0, j - 1) * w + i], pos[j * w + r] - pos[j * w + l]), len = simd_length(n)
            nor.append(len > 1e-9 ? n / len : V3(0, 0, 1))
        } }
        var idx: [Int32] = []
        for j in 0..<rows { for i in 0..<cols { let a = Int32(j * w + i), b = a + 1, c = a + Int32(w), d = c + 1; idx += [a, c, b, b, c, d] } }
        func floats(_ v: [V3]) -> Data { var out: [Float] = []; out.reserveCapacity(v.count * 3); for p in v { out += [p.x, p.y, p.z] }; return out.withUnsafeBufferPointer { Data(buffer: $0) } }
        func source(_ d: Data, _ s: SCNGeometrySource.Semantic, _ comps: Int) -> SCNGeometrySource {
            SCNGeometrySource(data: d, semantic: s, vectorCount: pos.count, usesFloatComponents: true, componentsPerVector: comps, bytesPerComponent: 4, dataOffset: 0, dataStride: comps * 4)
        }
        let element = SCNGeometryElement(data: idx.withUnsafeBufferPointer { Data(buffer: $0) }, primitiveType: .triangles, primitiveCount: idx.count / 3, bytesPerIndex: 4)
        return SCNGeometry(sources: [source(floats(pos), .vertex, 3), source(floats(nor), .normal, 3), source(uv.withUnsafeBufferPointer { Data(buffer: $0) }, .texcoord, 2)], elements: [element])
    }

    // MARK: Cloth, painted

    private static func col(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor { UIColor(hex: hex, alpha: a).cgColor }
    private static func ink(_ a: CGFloat) -> CGColor { UIColor(red: 0.01, green: 0.015, blue: 0.04, alpha: a).cgColor }
    private static func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    private static func line(_ g: CGContext, _ pts: [CGPoint], _ c: CGColor, _ width: CGFloat) { g.setStrokeColor(c); g.setLineWidth(width); g.setLineJoin(.round); g.setLineCap(.round); g.addLines(between: pts); g.strokePath() }
    private static func fill(_ g: CGContext, _ pts: [CGPoint], _ c: CGColor) { g.setFillColor(c); g.addLines(between: pts); g.closePath(); g.fillPath() }
    /// The cloth: navy wool, a chalk stripe every so often, a little grain so that it is cloth and not paint.
    private static func wool(_ g: CGContext, _ r: CGRect, every: CGFloat) {
        g.setFillColor(col(navy)); g.fill(r)
        var rng = SystemRandomNumberGenerator()
        for _ in 0..<Int(r.width * r.height / 90) {
            g.setFillColor(UIColor(white: Bool.random(using: &rng) ? 1 : 0, alpha: .random(in: 0.01...0.035, using: &rng)).cgColor)
            g.fill(CGRect(x: r.minX + .random(in: 0..<r.width, using: &rng), y: r.minY + .random(in: 0..<r.height, using: &rng), width: 2, height: .random(in: 3...9, using: &rng)))
        }
        g.setFillColor(UIColor(red: 0.75, green: 0.8, blue: 0.95, alpha: 0.11).cgColor)
        var x = r.minX + every / 2; while x < r.maxX { g.fill(CGRect(x: x, y: r.minY, width: 1.6, height: r.height)); x += every }
    }
    private static let W: CGFloat = 1024, H: CGFloat = 1024, cx: CGFloat = 256      // (the middle of his chest is a quarter of the way round)
    private static let button: CGFloat = 565                                 // where the V closes: the top button
    /// How far round him the jacket is at a height of its picture (metres): a centimetre on his chest is fewer points of the picture
    /// than a centimetre at his collar, and the cut is made in centimetres.
    private static func girth(_ y: CGFloat) -> CGFloat {
        let at: [(CGFloat, CGFloat)] = [(0, 0.55), (43, 0.9), (92, 1.2), (165, 1.3), (287, 1.22), (410, 1.06), (533, 0.99), (656, 1.04), (778, 1.1), (1024, 1.14)]
        guard let k = (0..<at.count - 1).first(where: { y <= at[$0 + 1].0 }) else { return at[at.count - 1].1 }
        return at[k].1 + (at[k + 1].1 - at[k].1) * (y - at[k].0) / (at[k + 1].0 - at[k].0)
    }
    /// A point of the picture: so many metres to his left of the middle of his chest (negative: to his right), at a height.
    private static func M(_ metres: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: cx + metres / girth(y) * W, y: y) }
    /// Half the width of the V at a height, in metres: the width of his shirt collar at the top, closing in a straight line to the button.
    private static func half(_ y: CGFloat) -> CGFloat { y < 92 ? 0.05 + 0.006 * y / 92 : 0.056 * max(0, 1 - (y - 92) / (button - 92)) }
    /// One side of the V's edge (s: +1 his left), from the collar down to the button.
    private static func vEdge(_ s: CGFloat) -> [CGPoint] { stride(from: CGFloat(0), through: button, by: 20).map { M(s * half($0), $0) } + [P(cx, button)] }

    /// The jacket's cloth: the V cut clean out of it (the shirt and the tie show through), the fronts cut away at the hem, seams, darts, a vent.
    static let jacketPicture: UIImage = Art.image(Int(W), Int(H), opaque: false) { g, w, h in
        wool(g, CGRect(x: 0, y: 0, width: w, height: h), every: 16)
        for s: CGFloat in [-1, 1] {
            line(g, [P(cx + s * 96, 330), P(cx + s * 88, 700)], ink(0.16), 2)       // the front darts
            line(g, [P(s < 0 ? 2 : 512, 300), P(s < 0 ? 2 : 512, h)], ink(0.14), 2)      // the side seams
        }
        line(g, [P(768, 40), P(768, 800)], ink(0.2), 2); line(g, [P(768, 800), P(768, h)], ink(0.6), 3.5)      // the back seam, and the vent
        line(g, [P(cx, button), P(cx, 940), P(cx - 22, h)], ink(0.6), 3.5)      // the front edge, left over right
        for y in [button + 20, 690] as [CGFloat] { line(g, [P(cx - 26, y), P(cx - 8, y)], ink(0.45), 2.5) }      // the buttonholes
        g.setFillColor(ink(0.2)); g.fill(CGRect(x: 0, y: h - 10, width: w, height: 10))      // the hem
        g.setBlendMode(.clear)                                              // cut: the V, and the fronts falling away below the last button
        fill(g, vEdge(-1) + vEdge(1).reversed(), col(0))
        fill(g, [P(cx - 4, h), P(cx + 30, h), P(cx + 2, 950)], col(0))
        g.setBlendMode(.normal)
    }
    /// What lies on a jacket, on the shell just outside it - everything else clear: the collar round his neck, the two lapels with
    /// their notches, the flaps of the pockets, the breast pocket and its white square, the buttons.
    static let trimPicture: UIImage = Art.image(Int(W), Int(H), opaque: false) { g, w, h in
        g.clear(CGRect(x: 0, y: 0, width: w, height: h))
        let face = UIColor(hex: navy).mixed(.white, 0.06).cgColor
        func piece(_ pts: [CGPoint], stripes: Bool = true) {                // a piece of the cloth, edged and lit along its top
            g.saveGState(); g.addLines(between: pts); g.closePath(); g.clip()
            let box = pts.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }.insetBy(dx: -2, dy: -2)
            wool(g, box, every: stripes ? 16 : 4000); g.setFillColor(UIColor(white: 1, alpha: 0.05).cgColor); g.fill(box)
            g.restoreGState()
            line(g, pts + [pts[0]], ink(0.75), 3)
        }
        _ = face
        // the collar: right round the back of his neck, and down each side of the V to the notch; the lapel from the notch out to
        // its point and down in a soft line to the top button (all measured from the V's edge, in metres)
        for s: CGFloat in [-1, 1] {
            func E(_ extra: CGFloat, _ y: CGFloat) -> CGPoint { M(s * (half(y) + extra), y) }      // so far outside the V's edge, at a height
            let fold = vEdge(s)                                             // the roll: the V's edge itself
            let gorge = E(0, 138), notch = E(0.034, 148), tip = E(0.05, 118), back = E(0.075, 60)
            let upper = fold.filter { $0.y < 138 }
            if s > 0 { piece(upper + [gorge, notch, tip, back, P(w, 60), P(w, 0)], stripes: false) }      // (his left, and on round the back to the edge of the picture)
            else { piece([P(0, 0), P(0, 60), back, tip, notch, gorge] + upper.reversed(), stripes: false) }
            let lower = fold.filter { $0.y > 138 }
            piece([gorge, notch, E(0.082, 168), E(0.074, 300), E(0.05, 430), E(0.014, button + 20)] + lower.reversed())
            line(g, [E(0.006, 150), E(0.004, button - 10)], UIColor(white: 1, alpha: 0.08).cgColor, 5)      // the roll of the lapel catching the light
            piece([P(cx + s * 66, 742), P(cx + s * 150, 736), P(cx + s * 152, 770), P(cx + s * 68, 778)])      // the pocket flap
        }
        // his left breast: the welt of the pocket, and the square in it
        fill(g, [P(cx + 114, 296), P(cx + 120, 272), P(cx + 131, 289), P(cx + 141, 268), P(cx + 152, 287), P(cx + 160, 296)], col(0xffffff))
        line(g, [P(cx + 126, 294), P(cx + 131, 289)], UIColor(white: 0, alpha: 0.12).cgColor, 1.5)
        piece([P(cx + 108, 294), P(cx + 166, 291), P(cx + 167, 305), P(cx + 109, 308)])
        let pinAt = M(half(205) + 0.045, 205)                               // a gold pin in the lapel
        g.setFillColor(col(gold)); g.fillEllipse(in: CGRect(x: pinAt.x - 6, y: pinAt.y - 6, width: 12, height: 12))
        g.setFillColor(UIColor(white: 1, alpha: 0.55).cgColor); g.fillEllipse(in: CGRect(x: pinAt.x - 4, y: pinAt.y - 4, width: 4.5, height: 4.5))
        for y in [button + 20, 690] as [CGFloat] {                          // two buttons, horn, four holes
            g.setFillColor(col(0x05070d)); g.fillEllipse(in: CGRect(x: cx + 4, y: y - 11, width: 22, height: 22))
            g.setStrokeColor(UIColor(white: 1, alpha: 0.22).cgColor); g.setLineWidth(2); g.strokeEllipse(in: CGRect(x: cx + 6, y: y - 9, width: 18, height: 18))
            g.setFillColor(UIColor(white: 1, alpha: 0.3).cgColor)
            for (dx, dy) in [(-3, -3), (3, -3), (-3, 3), (3, 3)] as [(CGFloat, CGFloat)] { g.fillEllipse(in: CGRect(x: cx + 15 + dx - 1.2, y: y + dy - 1.2, width: 2.4, height: 2.4)) }
        }
    }
    /// His T-shirt as the shirt (its own layout: 1024 x 512, the hem at y = 434): white down the front where the jacket is open -
    /// a placket, buttons, the shade of the lapels - and the jacket's navy everywhere else, so nothing of it shows through a seam.
    static let shirtPicture: UIImage = Art.image(1024, 512) { g, w, h in
        g.setFillColor(col(navy)); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        fill(g, [P(cx - 160, 0), P(cx + 160, 0), P(cx + 70, 360), P(cx - 70, 360)], col(shirt))
        g.saveGState(); g.addLines(between: [P(cx - 160, 0), P(cx + 160, 0), P(cx + 70, 360), P(cx - 70, 360)]); g.closePath(); g.clip()      // the shade of the jacket on it, deepening outwards
        let shade = [UIColor(red: 0.16, green: 0.19, blue: 0.3, alpha: 0.22).cgColor, UIColor(white: 1, alpha: 0).cgColor, UIColor(white: 1, alpha: 0).cgColor, UIColor(red: 0.16, green: 0.19, blue: 0.3, alpha: 0.22).cgColor] as CFArray
        if let gr = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: shade, locations: [0, 0.38, 0.62, 1]) { g.drawLinearGradient(gr, start: P(cx - 130, 0), end: P(cx + 130, 0), options: []) }
        g.restoreGState()
        line(g, [P(cx - 9, 20), P(cx - 9, 350)], UIColor(white: 0, alpha: 0.08).cgColor, 2); line(g, [P(cx + 9, 20), P(cx + 9, 350)], UIColor(white: 0, alpha: 0.08).cgColor, 2)
        for k in 0..<7 { g.setFillColor(UIColor(white: 0.8, alpha: 1).cgColor); g.fillEllipse(in: CGRect(x: cx - 4, y: 52 + CGFloat(k) * 44, width: 8, height: 8)) }
    }
    /// The shirt collar's two points, cut out of its band (the band is 2.9 radians of his neck: the middle is the front).
    static let collarPicture: UIImage = Art.image(256, 128, opaque: false) { g, w, h in
        g.clear(CGRect(x: 0, y: 0, width: w, height: h))
        for s: CGFloat in [-1, 1] {
            let leaf = [P(w / 2 + s * 5, 0), P(w / 2 + s * 128, 0), P(w / 2 + s * 128, 56), P(w / 2 + s * 46, 124)]
            fill(g, leaf, col(0xffffff))
            line(g, [leaf[0], leaf[3], leaf[2]], UIColor(red: 0.3, green: 0.33, blue: 0.4, alpha: 0.35).cgColor, 2.5)
            fill(g, [P(w / 2 + s * 5, 0), P(w / 2 + s * 46, 124), P(w / 2 + s * 30, 20)], UIColor(white: 0, alpha: 0.04).cgColor)
        }
    }
    /// The trousers' and the sleeves' cloth: one chalk stripe of the jacket's, to be repeated round a leg or an arm.
    static let stripe: UIImage = Art.image(64, 64) { g, w, h in wool(g, CGRect(x: 0, y: 0, width: w, height: h), every: 64) }
    /// The tie's silk: burgundy, ribbed on the slant, a fine gold line now and then.
    static let silk: UIImage = Art.image(64, 256) { g, w, h in
        g.setFillColor(col(tie)); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        var k: CGFloat = -h; var n = 0
        while k < h + w { line(g, [P(-4, k + w + 4), P(w + 4, k - 4)], n % 5 == 0 ? col(gold, 0.55) : UIColor(white: 0, alpha: 0.2).cgColor, n % 5 == 0 ? 2 : 3); k += 13; n += 1 }
        for s: CGFloat in [0, 1] { g.setFillColor(UIColor(white: 0, alpha: 0.18).cgColor); g.fill(CGRect(x: s * (w - 5), y: 0, width: 5, height: h)) }      // its edges, turned under
    }
    /// A business card, for his trail: white, a gold B, a line of small print.
    static let card: UIImage = Art.image(96, 60, opaque: false) { g, w, h in
        g.setFillColor(UIColor.white.cgColor); g.addPath(UIBezierPath(roundedRect: CGRect(x: 3, y: 3, width: w - 6, height: h - 6), cornerRadius: 6).cgPath); g.fillPath()
        let p = NSMutableParagraphStyle(); p.alignment = .center
        ("B" as NSString).draw(in: CGRect(x: 8, y: 9, width: 30, height: 40), withAttributes: [.font: UIFont.systemFont(ofSize: 32, weight: .black), .foregroundColor: UIColor(hex: gold), .paragraphStyle: p])
        g.setFillColor(UIColor(white: 0.25, alpha: 1).cgColor)
        g.fill(CGRect(x: 44, y: 20, width: 40, height: 5)); g.fill(CGRect(x: 44, y: 32, width: 28, height: 4))
    }
}
