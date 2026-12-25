// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Blueprint City: a city still on the drawing board. Everything is drawn in white line on blueprint blue - towers in outline with
// their floors and windows ruled in, dimension lines and arrows, compass arcs, section marks, a title block in the corner of the sky -
// and ahead of him it is only a drawing, lines with nothing between them. A bright line of light runs a little ahead of him, and
// where it has passed the drawing is printed: filled in solid, glowing, scan-lined like a hologram (blueprintify, Game.blueprintLife).
// The pictures are here; the shapes are in Scenery (blueprintWorld), World (its obstacles) and Game.

extension Art {
    enum BP {
        static let blue: UInt32 = 0x15408f, deep: UInt32 = 0x0f2f6e, line: UInt32 = 0xe8f4ff, cyan: UInt32 = 0x8fd8ff, faint: UInt32 = 0x3a66b0
    }
    private static func bpFill(_ g: CGContext, _ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }
    private static func bpText(_ s: String, _ r: CGRect, _ size: CGFloat, align: NSTextAlignment = .center, _ a: CGFloat = 1) {
        let ps = NSMutableParagraphStyle(); ps.alignment = align
        (s as NSString).draw(in: r, withAttributes: [.font: UIFont(name: "Menlo-Bold", size: size) ?? UIFont.monospacedSystemFont(ofSize: size, weight: .bold), .foregroundColor: UIColor(hex: BP.line, alpha: a), .paragraphStyle: ps])
    }
    /// A grid of fine lines, every `cell` pixels, a stronger one every `major`.
    private static func bpGrid(_ g: CGContext, _ w: CGFloat, _ h: CGFloat, cell: CGFloat, major: Int, _ a: CGFloat = 0.25) {
        var k = 0, x: CGFloat = 0
        while x <= w { bpFill(g, BP.line, CGRect(x: x - 0.5, y: 0, width: k % major == 0 ? 2 : 1, height: h), k % major == 0 ? a * 1.6 : a); x += cell; k += 1 }
        k = 0; var y: CGFloat = 0
        while y <= h { bpFill(g, BP.line, CGRect(x: 0, y: y - 0.5, width: w, height: k % major == 0 ? 2 : 1), k % major == 0 ? a * 1.6 : a); y += cell; k += 1 }
    }
    /// A dimension line from a to b with arrowheads, its measurement written over its middle.
    private static func bpDimension(_ g: CGContext, _ a: CGPoint, _ b: CGPoint, _ text: String, size: CGFloat = 16) {
        g.setStrokeColor(UIColor(hex: BP.line).cgColor); g.setLineWidth(2); g.move(to: a); g.addLine(to: b); g.strokePath()
        let ang = atan2(b.y - a.y, b.x - a.x)
        for (p, s) in [(a, CGFloat(1)), (b, CGFloat(-1))] {
            g.setFillColor(UIColor(hex: BP.line).cgColor); g.move(to: p)
            g.addLine(to: CGPoint(x: p.x + s * cos(ang - 0.35) * 14, y: p.y + s * sin(ang - 0.35) * 14)); g.addLine(to: CGPoint(x: p.x + s * cos(ang + 0.35) * 14, y: p.y + s * sin(ang + 0.35) * 14)); g.fillPath()
        }
        let m = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        bpText(text, CGRect(x: m.x - 80, y: m.y - size * 1.6, width: 160, height: size * 1.4), size)
    }

    /// The sky: blueprint blue ruled in a grid, construction circles and a compass rose, and the title block of the whole drawing.
    static func blueprintSky() -> UIImage {
        once("bpsky") { image(2048, 1024) { g, w, h in
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            let cols = [UIColor(hex: 0x0a2458).cgColor, UIColor(hex: BP.deep).cgColor, UIColor(hex: 0x1a4a9a).cgColor] as CFArray
            if let gr = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cols, locations: [0, 0.4, 0.5]) { g.drawLinearGradient(gr, start: .zero, end: CGPoint(x: 0, y: h), options: [.drawsAfterEndLocation]) }
            bpGrid(g, w, h, cell: 32, major: 5, 0.12)
            g.setStrokeColor(UIColor(hex: BP.line, alpha: 0.35).cgColor); g.setLineWidth(2)
            for (lon, el, r) in [(200.0, 40.0, 180.0), (140.0, 30.0, 110.0), (250.0, 55.0, 90.0)] as [(CGFloat, CGFloat, CGFloat)] {
                let c = at(lon, el); g.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                g.move(to: CGPoint(x: c.x - r - 20, y: c.y)); g.addLine(to: CGPoint(x: c.x + r + 20, y: c.y)); g.move(to: CGPoint(x: c.x, y: c.y - r - 20)); g.addLine(to: CGPoint(x: c.x, y: c.y + r + 20)); g.strokePath()
            }
            let rose = at(160, 62)                                          // a compass rose
            g.setFillColor(UIColor(hex: BP.line, alpha: 0.4).cgColor)
            for k in 0..<4 { let a = CGFloat(k) * .pi / 2; g.move(to: rose); g.addLine(to: CGPoint(x: rose.x + cos(a + 0.2) * 22, y: rose.y + sin(a + 0.2) * 22)); g.addLine(to: CGPoint(x: rose.x + cos(a) * 80, y: rose.y + sin(a) * 80)); g.closePath(); g.fillPath() }
            let tb = CGRect(x: at(170, 18).x, y: at(0, 18).y, width: 300, height: 90)      // the title block, ahead and low
            g.setStrokeColor(UIColor(hex: BP.line, alpha: 0.6).cgColor); g.setLineWidth(3); g.stroke(tb); g.setLineWidth(1.5); g.move(to: CGPoint(x: tb.minX, y: tb.midY)); g.addLine(to: CGPoint(x: tb.maxX, y: tb.midY)); g.strokePath()
            skyWrite(g, tb) { bpText("BRUCE CITY · MASTER PLAN", CGRect(x: tb.minX, y: tb.minY + 10, width: tb.width, height: 30), 18, 0.75); bpText("SHEET 1 OF 1   REV. 3   SCALE 1:1", CGRect(x: tb.minX, y: tb.midY + 10, width: tb.width, height: 30), 13, 0.6) }
        } }
    }
    static func blueprintLight() -> UIImage {
        once("bplight") { image(128, 64) { g, w, h in g.setFillColor(UIColor(hex: 0x6a8ac8).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) } }
    }
    /// The side of a building in the drawing, 8 m square: its outline, floors and windows ruled in white on a clear ground - the lines
    /// are all there is until it is printed. v: 0 offices in a grid, 1 a tower in bands with a cross-braced core, 2 housing with balconies.
    static func blueprintFacade(_ v: Int) -> UIImage {
        once("facade\(Place.blueprint.rawValue).\(v)") { image(256, 256, opaque: false) { g, w, h in
            let line = UIColor(hex: BP.line).cgColor
            g.setStrokeColor(line); g.setLineWidth(3); g.stroke(CGRect(x: 1.5, y: 1.5, width: w - 3, height: h - 3))
            g.setLineWidth(1.5)
            switch v % 3 {
            case 0: for r in 0..<4 { for c in 0..<4 { g.stroke(CGRect(x: CGFloat(c) * 64 + 12, y: CGFloat(r) * 64 + 14, width: 40, height: 36)) } }
            case 1:
                for r in 0..<4 { g.move(to: CGPoint(x: 0, y: CGFloat(r) * 64 + 52)); g.addLine(to: CGPoint(x: w, y: CGFloat(r) * 64 + 52)) }
                g.move(to: CGPoint(x: 96, y: 0)); g.addLine(to: CGPoint(x: 160, y: h)); g.move(to: CGPoint(x: 160, y: 0)); g.addLine(to: CGPoint(x: 96, y: h)); g.strokePath()
                g.stroke(CGRect(x: 96, y: 0, width: 64, height: h))
            default:
                for r in 0..<4 { let y = CGFloat(r) * 64; g.stroke(CGRect(x: 20, y: y + 12, width: 90, height: 34)); g.stroke(CGRect(x: 146, y: y + 12, width: 90, height: 34)); g.move(to: CGPoint(x: 10, y: y + 52)); g.addLine(to: CGPoint(x: 246, y: y + 52)); g.strokePath() }
            }
            g.strokePath()
        } }
    }
    /// The course's own sides: a section through it, cross-hatched, drawn solid (he must see what he runs on).
    static func blueprintSection() -> UIImage {
        once("bpsection") { image(256, 256) { g, w, h in
            bpFill(g, BP.blue, CGRect(x: 0, y: 0, width: w, height: h)); bpGrid(g, w, h, cell: 16, major: 4, 0.15)
            g.setStrokeColor(UIColor(hex: BP.line, alpha: 0.5).cgColor); g.setLineWidth(1.5)
            var x: CGFloat = -h; while x < w { g.move(to: CGPoint(x: x, y: h)); g.addLine(to: CGPoint(x: x + h, y: 0)); x += 22 }; g.strokePath()
            bpFill(g, BP.line, CGRect(x: 0, y: 0, width: w, height: 4)); bpFill(g, BP.line, CGRect(x: 0, y: 60, width: w, height: 2), 0.7)
        } }
    }
    /// The road: blueprint paper ruled in a fine grid, the lanes as dashed construction lines, a dimension across it.
    static func blueprintDeck() -> UIImage {
        once("deck\(Place.blueprint.rawValue)") { image(1024, 1024) { g, w, h in
            bpFill(g, BP.blue, CGRect(x: 0, y: 0, width: w, height: h)); bpGrid(g, w, h, cell: 32, major: 4, 0.16)
            for u in [0.383, 0.617] as [CGFloat] { var y: CGFloat = 0; while y < h { bpFill(g, BP.line, CGRect(x: u * w - 3, y: y, width: 6, height: 50), 0.85); bpFill(g, BP.line, CGRect(x: u * w - 3, y: y + 64, width: 6, height: 10), 0.85); y += 96 } }
            for u in [0.118, 0.882] as [CGFloat] { bpFill(g, BP.line, CGRect(x: u * w - 5, y: 0, width: 10, height: h)) }
            g.saveGState(); g.translateBy(x: w, y: 1000); g.rotate(by: .pi)      // turned round, so that it reads the right way up to him
            bpDimension(g, CGPoint(x: 0.13 * w, y: 500), CGPoint(x: 0.87 * w, y: 500), "9.40", size: 26); g.restoreGState()
        } }
    }
    static let blueprintGround: UIImage = image(256, 256) { g, w, h in bpFill(g, BP.deep, CGRect(x: 0, y: 0, width: w, height: h)); bpGrid(g, w, h, cell: 32, major: 4, 0.2) }
    /// The skyline: towers drawn in outline, far off, with their heights dimensioned.
    static func blueprintHorizon() -> UIImage {
        once("horizon\(Place.blueprint.rawValue)") { image(2048, 256, opaque: false) { g, w, h in
            var d = PaintDice(57), x: CGFloat = 10
            g.setStrokeColor(UIColor(hex: BP.line, alpha: 0.7).cgColor); g.setLineWidth(2)
            while x < w { let bw = d.r(18, 50), bh = d.r(40, 200); g.stroke(CGRect(x: x, y: h - bh, width: bw, height: bh)); if d.next() < 0.5 { g.move(to: CGPoint(x: x + bw / 2, y: h - bh)); g.addLine(to: CGPoint(x: x + bw / 2, y: h - bh - 24)); g.strokePath() }; x += bw + d.r(4, 24) }
        } }
    }
    /// The box he hurdles: a cube in isometric outline, CRATE 1:1.
    static func blueprintCrate() -> UIImage {
        once("crate\(Place.blueprint.rawValue)") { image(256, 256) { g, w, h in
            bpFill(g, BP.blue, CGRect(x: 0, y: 0, width: w, height: h)); bpGrid(g, w, h, cell: 32, major: 4, 0.12)
            g.setStrokeColor(UIColor(hex: BP.line).cgColor); g.setLineWidth(4); g.stroke(CGRect(x: 6, y: 6, width: w - 12, height: h - 12))
            g.setLineWidth(2.5); let c = CGPoint(x: w / 2, y: h / 2 + 10), s: CGFloat = 54
            let top = [CGPoint(x: c.x, y: c.y - s), CGPoint(x: c.x + s, y: c.y - s / 2), CGPoint(x: c.x, y: c.y), CGPoint(x: c.x - s, y: c.y - s / 2)]
            g.addLines(between: top + [top[0]]); g.move(to: top[3]); g.addLine(to: CGPoint(x: top[3].x, y: top[3].y + s)); g.addLine(to: CGPoint(x: c.x, y: c.y + s)); g.addLine(to: CGPoint(x: top[1].x, y: top[1].y + s)); g.addLine(to: top[1]); g.move(to: c); g.addLine(to: CGPoint(x: c.x, y: c.y + s)); g.strokePath()
            bpText("CRATE 1:1", CGRect(x: 0, y: 20, width: w, height: 30), 20)
        } }
    }
    /// The block he goes round: an elevation of a door, with its title block - his name as the architect.
    static func blueprintWall() -> UIImage {
        once("wall\(Place.blueprint.rawValue)") { image(256, 512) { g, w, h in
            bpFill(g, BP.blue, CGRect(x: 0, y: 0, width: w, height: h)); bpGrid(g, w, h, cell: 32, major: 4, 0.12)
            g.setStrokeColor(UIColor(hex: BP.line).cgColor); g.setLineWidth(4); g.stroke(CGRect(x: 6, y: 6, width: w - 12, height: h - 12))
            g.setLineWidth(2.5); g.stroke(CGRect(x: 40, y: 150, width: w - 80, height: 250)); g.strokeEllipse(in: CGRect(x: w - 80, y: 270, width: 14, height: 14))
            bpDimension(g, CGPoint(x: 40, y: 130), CGPoint(x: w - 40, y: 130), "1.90")
            let tb = CGRect(x: 14, y: h - 92, width: w - 28, height: 78); g.setLineWidth(2); g.stroke(tb)
            bpText("D-01  DOOR", CGRect(x: tb.minX, y: tb.minY + 6, width: tb.width, height: 26), 18); bpText("ARCH. BRUCE", CGRect(x: tb.minX, y: tb.minY + 40, width: tb.width, height: 28), 20)
        } }
    }
    /// The notes stood up about the drawing: a dimension, a section mark, a label, a north arrow.
    static func blueprintCut(_ kind: String) -> UIImage {
        once("bpcut." + kind) { image(512, 512, opaque: false) { g, w, h in
            g.setStrokeColor(UIColor(hex: BP.line).cgColor); g.setLineWidth(4)
            switch kind {
            case "dim": bpDimension(g, CGPoint(x: 20, y: h * 0.6), CGPoint(x: w - 20, y: h * 0.6), "24.00 m", size: 40); g.move(to: CGPoint(x: 20, y: h * 0.3)); g.addLine(to: CGPoint(x: 20, y: h * 0.9)); g.move(to: CGPoint(x: w - 20, y: h * 0.3)); g.addLine(to: CGPoint(x: w - 20, y: h * 0.9)); g.strokePath()
            case "section": g.strokeEllipse(in: CGRect(x: w / 2 - 120, y: h / 2 - 120, width: 240, height: 240)); g.move(to: CGPoint(x: w / 2 - 120, y: h / 2)); g.addLine(to: CGPoint(x: w / 2 + 120, y: h / 2)); g.strokePath(); bpText("A", CGRect(x: 0, y: h / 2 - 100, width: w, height: 80), 70); bpText("B-07", CGRect(x: 0, y: h / 2 + 20, width: w, height: 80), 56)
            case "north": g.setFillColor(UIColor(hex: BP.line).cgColor); g.move(to: CGPoint(x: w / 2, y: 60)); g.addLine(to: CGPoint(x: w / 2 + 70, y: h - 80)); g.addLine(to: CGPoint(x: w / 2, y: h - 150)); g.closePath(); g.fillPath(); g.strokeEllipse(in: CGRect(x: w / 2 - 150, y: h / 2 - 150, width: 300, height: 300)); bpText("N", CGRect(x: 0, y: 0, width: w, height: 70), 56)
            default: g.stroke(CGRect(x: 10, y: h / 2 - 70, width: w - 20, height: 140)); bpText("BRUCE TOWER", CGRect(x: 10, y: h / 2 - 60, width: w - 20, height: 60), 46); bpText("REV. 3 — NOT FOR CONSTRUCTION", CGRect(x: 10, y: h / 2 + 10, width: w - 20, height: 50), 24, 0.8)
            }
        } }
    }

    /// A roof in plan: its outline and the cross that marks it.
    static let blueprintRoof: UIImage = image(256, 256, opaque: false) { g, w, h in
        g.setStrokeColor(UIColor(hex: BP.line).cgColor); g.setLineWidth(3); g.stroke(CGRect(x: 1.5, y: 1.5, width: w - 3, height: h - 3))
        g.setLineWidth(1.5); g.move(to: .zero); g.addLine(to: CGPoint(x: w, y: h)); g.move(to: CGPoint(x: w, y: 0)); g.addLine(to: CGPoint(x: 0, y: h)); g.strokePath()
    }

    // MARK: Printing

    /// Makes a material part of the drawing: lines only, ahead of the print line; printed solid, glowing and scan-lined, behind it.
    static func blueprintify(_ m: SCNMaterial) {
        m.lightingModel = .constant; m.isDoubleSided = true; m.writesToDepthBuffer = false; m.blendMode = .alpha
        m.shaderModifiers = [.fragment: printShader]; m.setValue(NSNumber(value: Float(0)), forKey: "printZ")
        printMats.removeAll { $0.m == nil }; if !printMats.contains(where: { $0.m === m }) { printMats.append(WeakPrint(m: m)) }
    }
    private struct WeakPrint { weak var m: SCNMaterial? }
    private static var printMats: [WeakPrint] = []
    /// A material that was part of the drawing goes back to being solid.
    static func unprint(_ m: SCNMaterial) {
        guard printMats.contains(where: { $0.m === m }) else { return }
        m.shaderModifiers = nil; m.writesToDepthBuffer = true; m.isDoubleSided = false; m.blendMode = .alpha; printMats.removeAll { $0.m === m || $0.m == nil }
    }
    static func setPrint(_ z: Float) { let n = NSNumber(value: z); for p in printMats { p.m?.setValue(n, forKey: "printZ") } }
    private static let printShader = """
    #pragma transparent
    #pragma arguments
    float printZ;
    #pragma body
    float3 wp = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
    float printed = 1.0 - smoothstep(printZ - 1.5, printZ + 1.5, wp.z);
    float lines = _output.color.a;
    float scan = 0.82 + 0.18 * step(0.5, fract(wp.y * 1.6));
    float3 fill = float3(0.48, 0.80, 1.0) * scan;
    float a = max(lines, printed * 0.8);
    float3 c = mix(fill, float3(1.0), lines);
    float edge = 1.0 - smoothstep(0.0, 1.2, abs(wp.z - printZ));
    c += float3(0.7, 0.95, 1.0) * edge; a = max(a, edge * 0.7);
    _output.color = float4(c * a, a);
    """
}
