// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// The Great Wave: a world cut in wood and printed, after Hokusai's print of the wave off Kanagawa (public domain). Flat colours -
// Prussian blue, indigo, the cream of the foam, the beige of old paper - every shape edged in a dark line, the sky shading from blue
// at the top to paper at the horizon the way the printers wiped the block. An Edo town of shops and storehouses by the sea, Fuji
// small and white far ahead, and the sea itself rising into great curling waves with claws of foam.

extension Art {
    enum UK {
        static let prussian: UInt32 = 0x1d3a6b, indigo: UInt32 = 0x24305a, sea: UInt32 = 0x2f5a8a, pale: UInt32 = 0x8fb4c8
        static let foam: UInt32 = 0xf2ead6, paper: UInt32 = 0xe8dcc0, wood: UInt32 = 0x6a4a32, tile: UInt32 = 0x4a4a52, red: UInt32 = 0xc8402a, line: UInt32 = 0x2a2420
    }
    private static func ukFill(_ g: CGContext, _ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }
    private static func ukEdge(_ g: CGContext, _ r: CGRect, _ w: CGFloat = 4) { g.setStrokeColor(UIColor(hex: UK.line).cgColor); g.setLineWidth(w); g.stroke(r) }
    /// The grain of the woodblock, printed faintly through the colour.
    private static func ukGrain(_ g: CGContext, _ w: CGFloat, _ h: CGFloat, seed: UInt64, alpha: CGFloat = 0.05) {
        var d = PaintDice(seed)
        for _ in 0..<Int(h / 3) { let y = d.next() * h; g.setFillColor(UIColor(white: d.next() < 0.5 ? 0 : 1, alpha: alpha).cgColor); g.fill(CGRect(x: 0, y: y, width: w, height: d.r(0.6, 2))) }
    }
    /// A path through the points, filled and edged: the way every shape in a print is cut.
    private static func ukShape(_ g: CGContext, _ pts: [CGPoint], fill: UInt32, edge: CGFloat = 3, alpha: CGFloat = 1) {
        guard let f = pts.first else { return }
        g.move(to: f); for p in pts.dropFirst() { g.addLine(to: p) }; g.closePath()
        g.setFillColor(UIColor(hex: fill, alpha: alpha).cgColor); g.setStrokeColor(UIColor(hex: UK.line, alpha: alpha).cgColor); g.setLineWidth(edge); g.setLineJoin(.round)
        g.drawPath(using: edge > 0 ? .fillStroke : .fill)
    }

    /// The seigaiha: the wave pattern of rows of overlapping arcs, here as the sea seen from above.
    static func seigaiha(_ size: Int, back: UInt32, ring: UInt32, line: UInt32) -> UIImage {
        image(size, size) { g, w, h in
            ukFill(g, back, CGRect(x: 0, y: 0, width: w, height: h))
            let r = w / 4
            for row in 0..<10 { for col in -1..<6 {
                let cx = CGFloat(col) * r * 2 + (row % 2 == 0 ? 0 : r), cy = CGFloat(row) * r / 2
                for k in 0..<4 {
                    let rr = r * (1 - CGFloat(k) * 0.22)
                    g.setFillColor(UIColor(hex: k % 2 == 0 ? ring : back).cgColor)
                    g.addArc(center: CGPoint(x: cx, y: cy), radius: rr, startAngle: 0, endAngle: .pi, clockwise: false); g.closePath(); g.fillPath()
                    g.setStrokeColor(UIColor(hex: line).cgColor); g.setLineWidth(2)
                    g.addArc(center: CGPoint(x: cx, y: cy), radius: rr, startAngle: 0, endAngle: .pi, clockwise: false); g.strokePath()
                }
            } }
        }
    }
    static let ukSea: UIImage = seigaiha(512, back: UK.prussian, ring: UK.sea, line: UK.pale)

    /// The sky: blue wiped down to paper at the horizon, flat clouds in bands, a red sun, and Fuji small and white straight ahead.
    /// The paper the picture is laid on, for the places painted or printed on it: washi for the Great Wave (long fibres, a little
    /// warm), rice paper for the ink mountains (fine and cool). Multiplied over the whole screen (App.swift); nil elsewhere.
    static func paperGrain(_ place: Int) -> UIImage? {
        guard place == Place.ukiyoe.rawValue || place == Place.inkWash.rawValue else { return nil }
        let ink = place == Place.inkWash.rawValue
        return once("paper.\(ink)") { image(512, 512) { g, w, h in
            g.setFillColor(UIColor(white: 1, alpha: 1).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            var d = PaintDice(ink ? 51 : 52)
            for _ in 0..<(ink ? 2600 : 1400) {                                // fibres
                let p = CGPoint(x: d.next() * w, y: d.next() * h), a = d.r(0, .pi), l = d.r(ink ? 3 : 6, ink ? 14 : 30)
                g.setStrokeColor(UIColor(white: d.r(0.78, 0.92), alpha: d.r(0.25, 0.6)).cgColor); g.setLineWidth(d.r(0.5, 1.3))
                g.move(to: p); g.addLine(to: CGPoint(x: p.x + cos(a) * l, y: p.y + sin(a) * l)); g.strokePath()
            }
            for _ in 0..<40 { let c = CGPoint(x: d.next() * w, y: d.next() * h), r = d.r(20, 80); g.setFillColor(UIColor(white: d.r(0.9, 0.97), alpha: 0.25).cgColor); g.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }      // the paper's cloudiness
            if !ink { g.setFillColor(UIColor(red: 1, green: 0.96, blue: 0.88, alpha: 0.35).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) }      // washi's warmth
        } }
    }
    /// Hokusai's own Great Wave (c. 1831, public domain; the scan from Wikimedia by way of Ten Masterpieces): the print, and the big wave
    /// cut out of it (its sky taken away, Tools: wavecut) to stand out on the water.
    static let hokusaiPrint: UIImage? = Bundle.main.path(forResource: "hokusai_print", ofType: "jpg").flatMap { UIImage(contentsOfFile: $0) }
    static let hokusaiWave: UIImage? = Bundle.main.path(forResource: "hokusai_wave", ofType: "png").flatMap { UIImage(contentsOfFile: $0) }

    /// The sky, printed: prussian blue at the top shading down into the paper (the bokashi the printers wiped onto the block), long
    /// flat clouds edged in line, a red sun - and straight ahead, the print itself, the great wave rearing over the boats with Fuji small
    /// in the trough, its edges fading into the sky round it. Behind him, Fuji again, red in the morning.
    /// Hokusai's print for the sky ahead, its edges melting away, at its own full size (1152 pixels for 70 degrees - three times as sharp
    /// as the sky texture, where it was squeezed to 546 pixels for 96 and came out soft).
    static func ukPrintBand() -> UIImage? {
        guard let print = hokusaiPrint?.cgImage else { return nil }
        return once("ukprintband") { image(print.width, print.height, opaque: false) { g, w, h in
            let r = CGRect(x: 0, y: 0, width: w, height: h)
            let mask = image(64, 64) { m, mw, mh in
                m.setFillColor(UIColor.black.cgColor); m.fill(CGRect(x: 0, y: 0, width: mw, height: mh))
                for k in 0..<12 { let inset = CGFloat(k) * 1.0; m.setFillColor(UIColor(white: CGFloat(k + 1) / 12, alpha: 1).cgColor); m.fill(CGRect(x: inset, y: inset, width: mw - inset * 2, height: mh - inset * 2)) }
            }
            g.translateBy(x: 0, y: h); g.scaleBy(x: 1, y: -1)                // a CGImage drawn straight into this context comes out upside down (the sky's copy always had)
            if let mk = mask.cgImage, let grey = mk.copy(colorSpace: CGColorSpaceCreateDeviceGray()) { g.saveGState(); g.clip(to: r, mask: grey); g.draw(print, in: r); g.restoreGState() }
            else { g.draw(print, in: r) }
        } }
    }
    static func ukSky() -> UIImage {
        once("ukisky") { image(2048, 1024) { g, w, h in
            func at(_ lon: CGFloat, _ el: CGFloat) -> CGPoint { CGPoint(x: lon / 360 * w, y: (90 - el) / 180 * h) }
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: UK.prussian).cgColor, UIColor(hex: 0x4a6a92).cgColor, UIColor(hex: 0xeadcbc).cgColor, UIColor(hex: 0xf4e6c4).cgColor] as CFArray, locations: [0, 0.3, 0.62, 1])!
            g.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: h / 2), options: [])
            ukFill(g, UK.sea, CGRect(x: 0, y: h / 2, width: w, height: h / 2))
            ukGrain(g, w, h, seed: 4, alpha: 0.05)
            var d = PaintDice(9)
            for _ in 0..<20 {                                                // clouds: long flat bands, edged, the way the block cuts them (none over the print)
                var lon = d.r(0, 360); if abs(lon - 180) < 52 { lon = (lon + 110).truncatingRemainder(dividingBy: 360) }
                let c = at(lon, d.r(14, 40)), len = d.r(60, 160), th = d.r(10, 18), r = CGRect(x: c.x - len / 2, y: c.y - th / 2, width: len, height: th)
                g.addPath(UIBezierPath(roundedRect: r, cornerRadius: th / 2).cgPath); g.setFillColor(UIColor(hex: 0xf4ecd8, alpha: 0.95).cgColor); g.fillPath()
                g.addPath(UIBezierPath(roundedRect: r, cornerRadius: th / 2).cgPath); g.setStrokeColor(UIColor(hex: 0x9a8a6a).cgColor); g.setLineWidth(2); g.strokePath()
            }
            let sun = at(250, 30); g.setFillColor(UIColor(hex: UK.red).cgColor); g.fillEllipse(in: CGRect(x: sun.x - 22, y: sun.y - 22, width: 44, height: 44))
            // (the print itself stands ahead in the sky on its own, sharper than the sky can hold it: ukPrintBand, set up by Game's landmarks)
            let lon: CGFloat = 0                                             // behind: Fuji, red in the morning sun
            for cxLon in [lon, 360] as [CGFloat] {
                let base = at(cxLon, 0).y, top = at(cxLon, 12).y, cx = at(cxLon, 0).x, half: CGFloat = 110
                var body: [CGPoint] = [CGPoint(x: cx - half, y: base)]
                for k in 0...12 { let t = CGFloat(k) / 12; body.append(CGPoint(x: cx - half + t * (half - 12), y: base - (base - top) * pow(t, 1.4))) }
                body += [CGPoint(x: cx + 12, y: top)]
                for k in 0...12 { let t = CGFloat(k) / 12; body.append(CGPoint(x: cx + 12 + t * (half - 12), y: top + (base - top) * (1 - pow(1 - t, 1.4)))) }
                ukShape(g, body, fill: 0xb8442a, edge: 3)
                var cap: [CGPoint] = [CGPoint(x: cx - 26, y: top + (base - top) * 0.3)]
                for k in 0...6 { let t = CGFloat(k) / 6; cap.append(CGPoint(x: cx - 26 + t * 64, y: top + (base - top) * (0.22 + (k % 2 == 0 ? 0.12 : 0)))) }
                cap += [CGPoint(x: cx + 38, y: top + (base - top) * 0.3), CGPoint(x: cx + 12, y: top), CGPoint(x: cx - 6, y: top)]
                ukShape(g, cap, fill: 0x2a3a5a, edge: 2)
            }
            for _ in 0..<12 { let c = at(220 + d.r(0, 60), d.r(16, 34)); g.setStrokeColor(UIColor(hex: UK.line).cgColor); g.setLineWidth(2); g.move(to: CGPoint(x: c.x - 6, y: c.y - 3)); g.addLine(to: c); g.addLine(to: CGPoint(x: c.x + 6, y: c.y - 3)); g.strokePath() }      // birds
        } }
    }
    /// Fuji as the print-makers cut it, to stand far off: prussian slopes curving up to a flat summit, the snow on its shoulders in
    /// white tongues, the key line round it all.
    static func ukFuji() -> UIImage {
        once("ukfuji") { image(1024, 512, opaque: false) { g, w, h in
            var body: [CGPoint] = [CGPoint(x: 0, y: h)]
            for k in 0...16 { let t = CGFloat(k) / 16; body.append(CGPoint(x: t * w * 0.44, y: h - (h * 0.86) * pow(t, 1.6))) }
            body += [CGPoint(x: w * 0.56, y: h * 0.14)]
            for k in 0...16 { let t = CGFloat(k) / 16; body.append(CGPoint(x: w * 0.56 + t * w * 0.44, y: h * 0.14 + (h * 0.86) * (1 - pow(1 - t, 1.6)))) }
            g.saveGState(); g.addLines(between: body); g.closePath(); g.clip()
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: UK.indigo).cgColor, UIColor(hex: 0x4a6a9a).cgColor, UIColor(hex: 0x8fb4c8).cgColor] as CFArray, locations: [0, 0.6, 1])!
            g.drawLinearGradient(grad, start: CGPoint(x: 0, y: h * 0.14), end: CGPoint(x: 0, y: h), options: [])
            g.restoreGState()
            ukShape(g, body + [CGPoint(x: w, y: h)], fill: 0x000000, edge: 5, alpha: 0)
            // the snow: from the summit down the shoulders, its lower edge running on down the ravines in long tongues, short and long
            let cap = UIBezierPath(), sumL = CGPoint(x: w * 0.44, y: h * 0.14), sumR = CGPoint(x: w * 0.56, y: h * 0.14)
            func slope(_ x: CGFloat) -> CGFloat { x < w * 0.5 ? h - (h * 0.86) * pow(x / (w * 0.44), 1.6) : h * 0.14 + (h * 0.86) * (1 - pow(1 - (x - w * 0.56) / (w * 0.44), 1.6)) }
            let left = w * 0.3, right = w * 0.7
            cap.move(to: sumL); cap.addLine(to: CGPoint(x: left, y: slope(left)))
            let tongues = 9
            for k in 0..<tongues {
                let x0 = left + (right - left) * CGFloat(k) / CGFloat(tongues), x1 = left + (right - left) * CGFloat(k + 1) / CGFloat(tongues), xm = (x0 + x1) / 2
                let rim = max(slope(x0), slope(x1)), depth: CGFloat = (k % 2 == 0 ? 0.16 : 0.08) * h * (1 - abs(xm - w * 0.5) / (w * 0.25)) + 0.03 * h
                cap.addQuadCurve(to: CGPoint(x: xm, y: rim + depth), controlPoint: CGPoint(x: x0, y: rim + depth * 0.7))
                cap.addQuadCurve(to: CGPoint(x: x1, y: rim * 0.98 + slope(x1) * 0.02), controlPoint: CGPoint(x: x1, y: rim + depth * 0.7))
            }
            cap.addLine(to: sumR); cap.close()
            g.addPath(cap.cgPath); g.setFillColor(UIColor(hex: 0xf8f4ea).cgColor); g.fillPath()
            g.addPath(cap.cgPath); g.setStrokeColor(UIColor(hex: UK.line).cgColor); g.setLineWidth(4); g.setLineJoin(.round); g.strokePath()
        } }
    }
    static func ukLight() -> UIImage { once("ukilight") { image(128, 64) { g, w, h in g.setFillColor(UIColor(hex: 0xe8dcc8).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) } } }

    /// The shops and storehouses the course runs over: a shop behind its lattice with an indigo curtain at the door, a white storehouse
    /// on a base of tiles set in a diamond of plaster, and a house of two floors with paper windows and a red lantern.
    static func ukFacade(_ v: Int) -> UIImage {
        once("facade\(Place.ukiyoe.rawValue).\(v).false") { image(512, 512) { g, w, h in
            switch v % 3 {
            case 0:
                ukFill(g, UK.paper, CGRect(x: 0, y: 0, width: w, height: h * 0.4))
                for k in 0..<3 { let r = CGRect(x: 40 + CGFloat(k) * 160, y: 40, width: 110, height: 90); ukFill(g, 0x3a2a1e, r); for s in 0..<11 { ukFill(g, 0x8a6a4a, CGRect(x: r.minX + 4 + CGFloat(s) * 10, y: r.minY, width: 4, height: r.height)) }; ukEdge(g, r) }
                ukFill(g, UK.tile, CGRect(x: 0, y: h * 0.4, width: w, height: 34)); for k in 0..<16 { g.setFillColor(UIColor(hex: 0x6a6a72).cgColor); g.fillEllipse(in: CGRect(x: CGFloat(k) * 32, y: h * 0.4 + 18, width: 32, height: 22)) }
                ukFill(g, UK.wood, CGRect(x: 0, y: h * 0.4 + 34, width: w, height: h * 0.6 - 34))
                for s in 0..<64 { ukFill(g, 0x8a6a4a, CGRect(x: CGFloat(s) * 8, y: h * 0.4 + 34, width: 4, height: h)) }
                let door = CGRect(x: w * 0.3, y: h * 0.48, width: w * 0.4, height: h * 0.34)
                ukFill(g, UK.indigo, door); for k in 1..<4 { ukFill(g, UK.paper, CGRect(x: door.minX + CGFloat(k) * door.width / 4 - 2, y: door.minY + 30, width: 4, height: door.height - 30)) }
                g.setFillColor(UIColor(hex: UK.paper).cgColor); g.fillEllipse(in: CGRect(x: door.midX - 26, y: door.minY + 8, width: 52, height: 52))
                let ps = NSMutableParagraphStyle(); ps.alignment = .center
                ("浪" as NSString).draw(in: CGRect(x: door.midX - 30, y: door.minY + 10, width: 60, height: 50), withAttributes: [.font: UIFont.systemFont(ofSize: 38, weight: .heavy), .foregroundColor: UIColor(hex: UK.indigo), .paragraphStyle: ps])
                ukEdge(g, door)
            case 1:
                ukFill(g, 0xf2ead6, CGRect(x: 0, y: 0, width: w, height: h * 0.62))
                for k in 0..<2 { let r = CGRect(x: 110 + CGFloat(k) * 220, y: 70, width: 70, height: 70); ukFill(g, 0x1e1a18, r); ukFill(g, 0xf2ead6, CGRect(x: r.minX - 18, y: r.minY, width: 16, height: r.height)); ukEdge(g, r) }
                ukFill(g, 0x3a3a42, CGRect(x: 0, y: h * 0.62, width: w, height: h * 0.38))
                g.setStrokeColor(UIColor(hex: 0xf2ead6).cgColor); g.setLineWidth(5)
                var k: CGFloat = -h; while k < w { g.move(to: CGPoint(x: k, y: h)); g.addLine(to: CGPoint(x: k + h * 0.38, y: h * 0.62)); g.move(to: CGPoint(x: k + h * 0.38, y: h)); g.addLine(to: CGPoint(x: k, y: h * 0.62)); k += 46 }
                g.strokePath()
            default:
                ukFill(g, UK.wood, CGRect(x: 0, y: 0, width: w, height: h))
                for row in 0..<2 { for k in 0..<4 {
                    let r = CGRect(x: 24 + CGFloat(k) * 122, y: 40 + CGFloat(row) * 250, width: 100, height: 170)
                    ukFill(g, 0xf4eedc, r)
                    for c in 1..<3 { ukFill(g, UK.wood, CGRect(x: r.minX + CGFloat(c) * r.width / 3 - 1.5, y: r.minY, width: 3, height: r.height)) }
                    for c in 1..<5 { ukFill(g, UK.wood, CGRect(x: r.minX, y: r.minY + CGFloat(c) * r.height / 5 - 1.5, width: r.width, height: 3)) }
                    ukEdge(g, r, 3)
                } }
                ukFill(g, 0x3a2a1e, CGRect(x: 0, y: 222, width: w, height: 14)); for k in 0..<26 { ukFill(g, 0x3a2a1e, CGRect(x: CGFloat(k) * 20, y: 236, width: 5, height: 40)) }      // the balcony rail
                g.setFillColor(UIColor(hex: UK.red).cgColor); g.fillEllipse(in: CGRect(x: w * 0.8, y: 290, width: 50, height: 70)); ukEdge(g, CGRect(x: w * 0.8 + 6, y: 286, width: 38, height: 6), 3)
            }
            ukGrain(g, w, h, seed: UInt64(v + 7))
            ukEdge(g, CGRect(x: 3, y: 3, width: w - 6, height: h - 6), 6)
        } }
    }
    /// The skyline round the horizon: blue hills, pines like umbrellas, a pagoda, and the sea between them heaving into waves.
    static func ukHorizon() -> UIImage {
        once("horizon\(Place.ukiyoe.rawValue).false") { image(2048, 256, opaque: false) { g, w, h in
            var d = PaintDice(41), hill: [CGPoint] = [CGPoint(x: 0, y: h)], x: CGFloat = 0
            while x <= w { hill.append(CGPoint(x: x, y: h - 90 - 50 * sin(x / 190) - 24 * sin(x / 61 + 1))); x += 24 }
            hill.append(CGPoint(x: w, y: h)); ukShape(g, hill, fill: 0x6a8aa8, edge: 2.5)
            x = 30
            while x < w {
                if d.next() < 0.18 {                                         // a pagoda
                    for k in 0..<5 { let bw = 60 - CGFloat(k) * 9, y = h - 40 - CGFloat(k) * 26; ukShape(g, [CGPoint(x: x - bw / 2, y: y), CGPoint(x: x + bw / 2, y: y), CGPoint(x: x + bw * 0.3, y: y - 12), CGPoint(x: x - bw * 0.3, y: y - 12)], fill: 0x3a3a42, edge: 2); ukFill(g, 0x8a3a2a, CGRect(x: x - bw * 0.25, y: y, width: bw * 0.5, height: 14)) }
                    ukFill(g, UK.line, CGRect(x: x - 1.5, y: h - 190, width: 3, height: 30))
                } else {                                                     // pines
                    let tx = x + d.r(-10, 10), th = d.r(40, 90)
                    ukFill(g, 0x3a2a1e, CGRect(x: tx - 2, y: h - th, width: 4, height: th))
                    for k in 0..<3 { let cw = d.r(30, 54), cy = h - th - CGFloat(k) * 12 + 6; g.addPath(UIBezierPath(ovalIn: CGRect(x: tx - cw / 2 + d.r(-8, 8), y: cy - 8, width: cw, height: 14)).cgPath); g.setFillColor(UIColor(hex: 0x2f4a3a).cgColor); g.setStrokeColor(UIColor(hex: UK.line).cgColor); g.setLineWidth(2); g.drawPath(using: .fillStroke) }
                }
                x += d.r(50, 120)
            }
            x = 0
            while x < w {                                                    // the sea in front, rising in waves with foam at their crests
                let ww = d.r(80, 160), wh = d.r(20, 46)
                ukShape(g, [CGPoint(x: x, y: h), CGPoint(x: x + ww * 0.2, y: h - wh * 0.6), CGPoint(x: x + ww * 0.55, y: h - wh), CGPoint(x: x + ww * 0.8, y: h - wh * 0.7), CGPoint(x: x + ww, y: h)], fill: UK.prussian, edge: 2)
                for k in 0..<4 { g.setFillColor(UIColor(hex: UK.foam).cgColor); g.fillEllipse(in: CGRect(x: x + ww * (0.45 + CGFloat(k) * 0.08), y: h - wh - 4 + CGFloat(k) * 3, width: 9, height: 9)) }
                x += ww * 0.8
            }
        } }
    }
    /// The boardwalk he runs on: planks the colour of old paper, edged in red, the lanes painted in indigo.
    static func ukDeck() -> UIImage {
        once("deck\(Place.ukiyoe.rawValue)") { image(1024, 1024) { g, w, h in
            ukFill(g, 0xc8a878, CGRect(x: 0, y: 0, width: w, height: h))
            for k in 0..<16 { ukFill(g, k % 2 == 0 ? 0xbf9e6c : 0xcfb184, CGRect(x: CGFloat(k) * 64, y: 0, width: 64, height: h)); ukFill(g, 0x6a4a32, CGRect(x: CGFloat(k) * 64, y: 0, width: 3, height: h)) }
            ukGrain(g, w, h, seed: 3, alpha: 0.08)
            for u in [0.383, 0.617] as [CGFloat] { var y: CGFloat = 0; while y < h { ukFill(g, UK.indigo, CGRect(x: u * w - 7, y: y + 20, width: 14, height: 150)); y += 256 } }
            for u in [0.118, 0.882] as [CGFloat] { ukFill(g, UK.red, CGRect(x: u * w - 10, y: 0, width: 20, height: h)) }
        } }
    }
    /// The box he hurdles: a wooden crate, branded with the wave.
    static func ukCrate() -> UIImage {
        once("crate\(Place.ukiyoe.rawValue)") { image(256, 256) { g, w, h in
            ukFill(g, 0xa8784a, CGRect(x: 0, y: 0, width: w, height: h)); for k in 0..<4 { ukFill(g, 0x6a4a32, CGRect(x: 0, y: CGFloat(k) * 64, width: w, height: 3)) }
            ukGrain(g, w, h, seed: 11, alpha: 0.1)
            g.setStrokeColor(UIColor(hex: UK.line).cgColor); g.setLineWidth(5); g.strokeEllipse(in: CGRect(x: 70, y: 70, width: 116, height: 116))
            let ps = NSMutableParagraphStyle(); ps.alignment = .center
            ("浪" as NSString).draw(in: CGRect(x: 0, y: 80, width: w, height: 100), withAttributes: [.font: UIFont.systemFont(ofSize: 76, weight: .heavy), .foregroundColor: UIColor(hex: UK.line), .paragraphStyle: ps])
            ukEdge(g, CGRect(x: 4, y: 4, width: w - 8, height: h - 8), 8)
        } }
    }
    /// The block he goes round: a panel of a gold folding screen with the wave painted on it.
    static func ukWall() -> UIImage {
        once("wall\(Place.ukiyoe.rawValue).false") { image(256, 512) { g, w, h in
            ukFill(g, 0xd8b860, CGRect(x: 0, y: 0, width: w, height: h))
            var d = PaintDice(5); for _ in 0..<60 { ukFill(g, 0xe8cc78, CGRect(x: d.next() * w, y: d.next() * h, width: 28, height: 28), 0.4) }      // the squares of gold leaf
            if let wave = ukCut("wave").cgImage { g.saveGState(); g.translateBy(x: 0, y: h); g.scaleBy(x: 1, y: -1); g.draw(wave, in: CGRect(x: -20, y: 40, width: w + 40, height: w + 40)); g.restoreGState() }
            ukEdge(g, CGRect(x: 6, y: 6, width: w - 12, height: h - 12), 12)
        } }
    }
    /// Shapes cut out to stand in the world: the great wave itself, its claws of foam reaching over.
    static func ukCut(_ kind: String) -> UIImage {
        once("ukcut." + kind) { image(512, 512, opaque: false) { g, w, h in
            switch kind {
            case "wave":                                                     // the curl: a wall of blue rising and rolling over to the left
                var body: [CGPoint] = [CGPoint(x: w * 0.98, y: h), CGPoint(x: w * 0.96, y: h * 0.6), CGPoint(x: w * 0.86, y: h * 0.32), CGPoint(x: w * 0.68, y: h * 0.14), CGPoint(x: w * 0.46, y: h * 0.1),
                                       CGPoint(x: w * 0.26, y: h * 0.18), CGPoint(x: w * 0.14, y: h * 0.34), CGPoint(x: w * 0.16, y: h * 0.46), CGPoint(x: w * 0.3, y: h * 0.4), CGPoint(x: w * 0.42, y: h * 0.44),
                                       CGPoint(x: w * 0.5, y: h * 0.6), CGPoint(x: w * 0.42, y: h * 0.8), CGPoint(x: w * 0.3, y: h)]
                ukShape(g, body, fill: UK.prussian, edge: 5)
                body = [CGPoint(x: w * 0.9, y: h), CGPoint(x: w * 0.86, y: h * 0.6), CGPoint(x: w * 0.74, y: h * 0.34), CGPoint(x: w * 0.6, y: h * 0.26), CGPoint(x: w * 0.56, y: h * 0.5), CGPoint(x: w * 0.62, y: h * 0.8), CGPoint(x: w * 0.56, y: h)]
                ukShape(g, body, fill: UK.sea, edge: 3)
                g.setStrokeColor(UIColor(hex: UK.pale).cgColor); g.setLineWidth(4)
                for k in 0..<6 { let t = CGFloat(k) / 6; g.move(to: CGPoint(x: w * (0.93 - t * 0.05), y: h * (0.95 - t * 0.5))); g.addQuadCurve(to: CGPoint(x: w * (0.6 - t * 0.2), y: h * (0.2 + t * 0.05)), control: CGPoint(x: w * 0.8, y: h * 0.2)); g.strokePath() }
                for k in 0..<14 {                                            // the claws of foam along the lip
                    let t = CGFloat(k) / 13, cx = w * (0.18 + t * 0.6), cy = h * (0.3 - sin(t * .pi) * 0.18), r = w * 0.045
                    g.setFillColor(UIColor(hex: UK.foam).cgColor); g.setStrokeColor(UIColor(hex: UK.line).cgColor); g.setLineWidth(2.5)
                    for f in 0..<3 { let a = CGFloat(f) * 0.7 - 0.7; g.addEllipse(in: CGRect(x: cx + cos(a + 3.6) * r * 1.2 - r * 0.5, y: cy + sin(a + 3.6) * r * 1.2 - r * 0.5, width: r, height: r)) }
                    g.drawPath(using: .fillStroke)
                    g.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)); g.strokeEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                }
                var d = PaintDice(3); for _ in 0..<40 { let p = CGPoint(x: w * d.r(0.1, 0.7), y: h * d.r(0.05, 0.35)); g.setFillColor(UIColor(hex: UK.foam).cgColor); g.fillEllipse(in: CGRect(x: p.x, y: p.y, width: 7, height: 7)) }      // spray
            default: break
            }
        } }
    }
}
