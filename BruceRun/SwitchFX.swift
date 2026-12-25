// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// The transitions between the two halves of a paired city (Theme.pairs; his wish, 2026-10-19: "make the transition very cool, it does
// not have to be a door"). Each pair has its own: something sweeps over the whole screen, the city becomes its other half while the
// screen is covered (Game.swapSwitch, at `coverAt`), and the cover goes again:
//   Tokyo & the Great Wave - Hokusai's wave crashes across, then the water drains away;
//   Beijing & the Ink Mountains - a drop of ink spreads over everything, dries to paper, and the paper fades;
//   New York & Silhouette City - the sun goes down: a sunset rises over the screen, black skyline and all, and sinks away;
//   London & Through Time - Big Ben's dial swings up out of the screen, its hands racing through the centuries;
//   Cairo & Glass World - a pane of frosted glass slides over, then shatters and falls;
//   Paris & The Song Is the World - an equaliser: bars leap up to the beat until they fill the screen, then drop;
//   Des Moines & Thermal City - a heat scan sweeps down, the picture turned to heat behind its line, and sweeps on.
// And The Last Run, between worlds: a golden portal opens in the middle and swallows the screen, then bursts open on the next world.

struct SwitchFX: View {
    enum Kind: String {
        case wave, ink, sunset, clock, glass, equalizer, scan
        case portal                                                         // The Last Run, from one world to the next (LastRun.swift)
        static func of(_ p: Place) -> Kind {
            switch Theme.city(p) { case .tokyo: .wave; case .beijing: .ink; case .newYork: .sunset; case .london: .clock; case .cairo: .glass; case .paris: .equalizer; default: .scan }
        }
    }
    struct Show: Equatable { let kind: Kind, toward: Place, start: Date }
    /// When the screen is wholly covered (the swap happens then), and how long the whole thing lasts.
    /// (Each is drawn on its own clock of one second - `full`, `lift`, `span` - played `pace` times as long: 0.8 s since 2026-10-22, 1 s before.)
    static let pace = 0.8
    static let coverAt: Double = 0.3 * pace, length: Double = span * pace, fullAt = full * pace, liftAt = lift * pace
    private static let full = 0.28, lift = 0.6, span = 1.0      // (quicker since 2026-10-20 - "still feels too slow" - now the other half is kept ready, nothing waits to be built)

    let show: Show
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(show.start) / Self.pace      // (its own clock)
            Canvas { ctx, size in draw(&ctx, size, t) }
        }
        .ignoresSafeArea().allowsHitTesting(false)
    }

    private func ease(_ x: Double) -> Double { let c = min(1, max(0, x)); return c * c * (3 - 2 * c) }
    /// How far the cover has come in (0...1), and how far it has gone again.
    private func cover(_ t: Double) -> Double { ease(t / Self.full) }
    private func uncover(_ t: Double) -> Double { ease((t - Self.lift) / (Self.span - Self.lift)) }
    private func col(_ v: UInt32, _ a: Double = 1) -> Color { hex(v).opacity(a) }

    private func draw(_ ctx: inout GraphicsContext, _ s: CGSize, _ t: Double) {
        let w = s.width, h = s.height, c = cover(t), u = uncover(t)
        switch show.kind {
        case .wave:
            // the water comes in from the left behind its crest; then it drains down off the screen
            let front = -0.35 * w + c * 1.5 * w, top = h * u
            var water = Path(CGRect(x: -10, y: top, width: max(0, front + 10), height: h - top))
            if u > 0 { water = Path(CGRect(x: -10, y: top, width: w + 20, height: h - top)) }
            ctx.fill(water, with: .color(col(0x1d3a6b)))
            ctx.drawLayer { l in                                        // the printers' wave pattern on the water: rows of arcs
                l.clip(to: water)
                var y: CGFloat = top - CGFloat(Int(top) % 36)
                while y < h + 36 { var x: CGFloat = CGFloat(Int(y / 36) % 2) * 22; while x < w + 44 { l.stroke(Path(ellipseIn: CGRect(x: x - 22, y: y, width: 44, height: 44)), with: .color(col(0xf4ecd8, 0.35)), lineWidth: 2.5); x += 44 }; y += 18 }
            }
            if u > 0 {                                                  // its edge as it drains: foam
                var foam = Path(); foam.move(to: CGPoint(x: 0, y: top))
                var x: CGFloat = 0; while x <= w { foam.addLine(to: CGPoint(x: x, y: top + 10 * sin(x / 26 + t * 9))); x += 8 }
                ctx.stroke(foam, with: .color(.white), lineWidth: 9)
            }
            if u == 0, let img = Art.hokusaiWave {                      // the crest itself, leading
                let wh = h * 1.05, ww = wh * img.size.width / img.size.height
                ctx.draw(Image(uiImage: img), in: CGRect(x: front - ww * 0.62, y: h - wh, width: ww, height: wh))
            }
        case .ink:
            // a drop of ink spreading from the middle, its edge bleeding; it dries to paper, and the paper goes
            let o = CGPoint(x: w / 2, y: h * 0.45), reach = hypot(w, h) * 0.78, r = c * reach
            func blot(_ r: CGFloat) -> Path {
                var p = Path(); let n = 72
                for k in 0...n { let a = Double(k) / Double(n) * 2 * .pi, rr = r * (1 + 0.07 * sin(7 * a + 1.3) + 0.05 * sin(13 * a) + 0.03 * sin(29 * a + t * 3))
                    let q = CGPoint(x: o.x + cos(a) * rr, y: o.y + sin(a) * rr); if k == 0 { p.move(to: q) } else { p.addLine(to: q) } }
                p.closeSubpath(); return p
            }
            let paper = min(1, u * 3.5), gone = max(0, (u - 0.3) / 0.7)
            ctx.opacity = 1 - gone
            ctx.fill(blot(r * 1.18), with: .color(col(0x6a6a6e, 0.35 * (1 - paper))))      // the wash ahead of it
            ctx.fill(blot(r), with: .color(col(0x141416).mix(col(0xf2ede2), paper)))
            if t > 0.22 && t < 0.58 {                                   // his seal pressed on it (while the screen is covered)
                let sz: CGFloat = 76, rect = CGRect(x: w / 2 - sz / 2, y: h * 0.45 - sz / 2, width: sz, height: sz)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 6), with: .color(col(0xc0302a)))
                ctx.draw(Text("布鲁").font(.system(size: 26, weight: .black)).foregroundColor(col(0xf2ede2)), at: CGPoint(x: rect.midX, y: rect.midY))
            }
        case .sunset:
            // a sunset rises over the screen, the sun at its edge and a black skyline along its foot; then it sinks away below
            let lift = h * (1.25 - 1.3 * c) + h * 1.3 * u, top = lift
            let band = CGRect(x: 0, y: top, width: w, height: h * 1.4)
            ctx.fill(Path(band), with: .linearGradient(Gradient(colors: [col(0xffd890), col(0xf26a3a), col(0xb83a5e), col(0x3a1650), col(0x0a0612)]), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: top + h)))
            let sr = w * 0.34, sc = CGPoint(x: w / 2, y: top + h * 0.12)
            ctx.fill(Path(ellipseIn: CGRect(x: sc.x - sr * 1.6, y: sc.y - sr * 1.6, width: sr * 3.2, height: sr * 3.2)), with: .radialGradient(Gradient(colors: [col(0xfff0c0, 0.7), col(0xffb060, 0)]), center: sc, startRadius: sr * 0.8, endRadius: sr * 1.6))
            ctx.fill(Path(ellipseIn: CGRect(x: sc.x - sr, y: sc.y - sr, width: sr * 2, height: sr * 2)), with: .color(col(0xfff0c0)))
            var x: CGFloat = 0, k = 0.0, sky = Path()                   // the skyline, black
            while x < w { let bw = 18 + 26 * abs(sin(k * 1.7)), bh = h * (0.12 + 0.2 * abs(sin(k * 2.3 + 1))); sky.addRect(CGRect(x: x, y: top + h * 0.62 - bh, width: bw, height: bh + h)); x += bw + 3; k += 1 }
            ctx.fill(sky, with: .color(.black))
        case .clock:
            // Big Ben's dial: up out of the screen with its hands racing; then on past him and gone
            let o = CGPoint(x: w / 2, y: h * 0.46), half = hypot(w, h) / 2, r = half * (0.15 + 1.05 * c + 0.9 * u)
            ctx.opacity = 1 - u
            ctx.fill(Path(ellipseIn: CGRect(x: o.x - r * 1.08, y: o.y - r * 1.08, width: r * 2.16, height: r * 2.16)), with: .color(col(0xb8902a)))      // the gilt frame
            ctx.fill(Path(ellipseIn: CGRect(x: o.x - r, y: o.y - r, width: r * 2, height: r * 2)), with: .color(col(0xf4ecd0)))
            ctx.stroke(Path(ellipseIn: CGRect(x: o.x - r * 0.97, y: o.y - r * 0.97, width: r * 1.94, height: r * 1.94)), with: .color(col(0x1e1a18)), lineWidth: max(2, r * 0.02))
            ctx.stroke(Path(ellipseIn: CGRect(x: o.x - r * 0.72, y: o.y - r * 0.72, width: r * 1.44, height: r * 1.44)), with: .color(col(0x1e1a18)), lineWidth: max(1, r * 0.01))
            for m in 0..<60 { let a = Double(m) / 60 * 2 * .pi - .pi / 2, r0 = r * (m % 5 == 0 ? 0.86 : 0.9), r1 = r * 0.95
                var p = Path(); p.move(to: CGPoint(x: o.x + cos(a) * r0, y: o.y + sin(a) * r0)); p.addLine(to: CGPoint(x: o.x + cos(a) * r1, y: o.y + sin(a) * r1))
                ctx.stroke(p, with: .color(col(0x1e1a18)), lineWidth: max(1, r * (m % 5 == 0 ? 0.018 : 0.007))) }
            let numerals = ["XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
            for (k, n) in numerals.enumerated() { let a = Double(k) / 12 * 2 * .pi - .pi / 2
                ctx.draw(Text(n).font(.system(size: max(8, r * 0.1), weight: .bold, design: .serif)).foregroundColor(col(0x1e1a18)), at: CGPoint(x: o.x + cos(a) * r * 0.79, y: o.y + sin(a) * r * 0.79)) }
            for (len, wid, speed) in [(0.5, 0.035, 1.6), (0.78, 0.02, 14.0)] as [(CGFloat, CGFloat, Double)] {      // the hands: the hour, and the minute racing round
                let a = t * speed * 2 * .pi - .pi / 2
                var p = Path(); p.move(to: o); p.addLine(to: CGPoint(x: o.x + cos(a) * r * len, y: o.y + sin(a) * r * len))
                ctx.stroke(p, with: .color(col(0x1e1a18)), style: StrokeStyle(lineWidth: r * wid, lineCap: .round))
            }
            ctx.fill(Path(ellipseIn: CGRect(x: o.x - r * 0.04, y: o.y - r * 0.04, width: r * 0.08, height: r * 0.08)), with: .color(col(0xb8902a)))
        case .glass:
            // frosted glass slides over; then it shatters, and the pieces fall
            if u == 0 {
                let a = c
                ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)), with: .linearGradient(Gradient(colors: [col(0xf4fbff, 0.97 * a), col(0xcfe4ee, 0.97 * a), col(0xeef6fa, 0.97 * a)]), startPoint: .zero, endPoint: CGPoint(x: w, y: h)))
                for k in 0..<3 { let x = -w + (w * 2.6) * c + CGFloat(k) * 70
                    var g = Path(); g.move(to: CGPoint(x: x, y: 0)); g.addLine(to: CGPoint(x: x + 40 + CGFloat(k) * 14, y: 0)); g.addLine(to: CGPoint(x: x + 40 + CGFloat(k) * 14 - h * 0.6, y: h)); g.addLine(to: CGPoint(x: x - h * 0.6, y: h)); g.closeSubpath()
                    ctx.fill(g, with: .color(.white.opacity(0.55 * a))) }
            } else {
                for s in Self.shards(w, h) {
                    let d = CGFloat(u), fall = CGPoint(x: s.v.x * d * 260, y: s.v.y * d * 260 + d * d * h * 1.3)
                    var l = ctx; l.opacity = 1 - u * 0.6
                    l.translateBy(x: s.c.x + fall.x, y: s.c.y + fall.y); l.rotate(by: .radians(s.spin * Double(d) * 4)); l.translateBy(x: -s.c.x, y: -s.c.y)
                    l.fill(s.path, with: .linearGradient(Gradient(colors: [col(0xf4fbff, 0.95), col(0xcfe4ee, 0.95)]), startPoint: s.c, endPoint: CGPoint(x: s.c.x + 40, y: s.c.y + 60)))
                    l.stroke(s.path, with: .color(.white), lineWidth: 1.5)
                }
            }
        case .equalizer:
            // the equaliser: bars leaping up on the beat to fill the screen, then dropping one by one
            let n = 12, bw = w / CGFloat(n), cols: [UInt32] = [0xff4ac8, 0x8a5cff, 0x3ae8ff, 0xffd23f]
            for k in 0..<n {
                let lag = Double((k * 7) % n) / Double(n) * 0.16
                let up = ease((t - lag) / 0.3), down = ease((t - Self.lift - lag) / 0.4), bounce = up < 1 ? 1.12 * up - 0.12 * up * up : 1
                let hh = h * CGFloat(min(1, bounce) * (1 - down)), x = CGFloat(k) * bw
                let r = CGRect(x: x - 0.5, y: h - hh, width: bw + 1, height: hh)
                ctx.fill(Path(r), with: .linearGradient(Gradient(colors: [col(cols[k % 4]), col(0x140a2e)]), startPoint: CGPoint(x: 0, y: h - hh), endPoint: CGPoint(x: 0, y: h)))
                if hh > 2 { ctx.fill(Path(CGRect(x: x + 3, y: h - hh, width: bw - 6, height: 6)), with: .color(.white)) }       // its cap, lit
            }
        case .scan:
            // a heat scan: down the screen, the picture turned to heat behind its line; then it sweeps on and lets go
            let line = h * c, top = h * u
            let region = u > 0 ? CGRect(x: 0, y: top, width: w, height: h - top) : CGRect(x: 0, y: 0, width: w, height: line)
            ctx.fill(Path(region), with: .linearGradient(Gradient(colors: [col(0x10022a), col(0x7a088c), col(0xd9294d), col(0xfc730a), col(0xffc71a), col(0xfff7b3)]), startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: h)))
            ctx.drawLayer { l in l.clip(to: Path(region)); var y: CGFloat = 0; while y < h { l.fill(Path(CGRect(x: 0, y: y, width: w, height: 1.5)), with: .color(.black.opacity(0.18))); y += 5 } }
            let edge = u > 0 ? top : line
            ctx.fill(Path(CGRect(x: 0, y: edge - 14, width: w, height: 28)), with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(0.9), .white.opacity(0)]), startPoint: CGPoint(x: 0, y: edge - 14), endPoint: CGPoint(x: 0, y: edge + 14)))
            ctx.draw(Text("SCANNING  ·  IR 7–14 µm").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundColor(.white), at: CGPoint(x: w / 2, y: edge - 22))
        case .portal:
            // a golden portal opening in the middle, rays turning, until it fills the screen; then a hole of the next world bursting out
            // through the light, sparks flung off its edge
            let o = CGPoint(x: w / 2, y: h * 0.45), R = hypot(w, h) * 0.62
            func disc(_ r: CGFloat) -> CGRect { CGRect(x: o.x - r, y: o.y - r, width: r * 2, height: r * 2) }
            if u == 0 {
                let r = max(1, c * R)
                for k in 0..<24 {
                    let a = Double(k) / 24 * 2 * .pi + t * 2.4, d = 0.045
                    var p = Path(); p.move(to: o)
                    p.addLine(to: CGPoint(x: o.x + cos(a - d) * R * 1.7, y: o.y + sin(a - d) * R * 1.7)); p.addLine(to: CGPoint(x: o.x + cos(a + d) * R * 1.7, y: o.y + sin(a + d) * R * 1.7)); p.closeSubpath()
                    ctx.fill(p, with: .color(col(0xffe27a, 0.22 * c)))
                }
                ctx.fill(Path(ellipseIn: disc(r)), with: .radialGradient(Gradient(colors: [.white, col(0xfff2c0), col(0xffd23f), col(0xff8a1a), col(0x8a5cff)]), center: o, startRadius: 0, endRadius: r))
                ctx.stroke(Path(ellipseIn: disc(r)), with: .color(.white), lineWidth: 5)
                ctx.stroke(Path(ellipseIn: disc(r * 0.82)), with: .color(.white.opacity(0.5)), style: StrokeStyle(lineWidth: 2, dash: [10, 8], dashPhase: CGFloat(t * 60)))
            } else {
                let hole = u * R * 1.15
                var p = Path(CGRect(x: -10, y: -10, width: w + 20, height: h + 20)); p.addEllipse(in: disc(hole))
                ctx.fill(p, with: .color(col(0xfff4d0, 1 - u * 0.5)), style: FillStyle(eoFill: true))
                ctx.stroke(Path(ellipseIn: disc(hole)), with: .color(col(0xffd23f, 1 - u)), lineWidth: 12 * (1 - u) + 2)
                for k in 0..<48 {
                    let a = Double(k) / 48 * 2 * .pi + Double(k % 5), rr = hole + CGFloat(k % 7) * 14 * u + 10
                    ctx.fill(Path(ellipseIn: CGRect(x: o.x + cos(a) * rr - 3, y: o.y + sin(a) * rr - 3, width: 6, height: 6)), with: .color(col(k % 3 == 0 ? 0xffffff : 0xffd23f, 1 - u)))
                }
            }
        }
    }

    /// The pane's pieces: a grid of points shaken loose, cut into triangles, each with its own way of falling.
    private struct Shard { let path: Path, c: CGPoint, v: CGPoint, spin: Double }
    private static var cut: (CGSize, [Shard])?
    private static func shards(_ w: CGFloat, _ h: CGFloat) -> [Shard] {
        if let c = cut, c.0 == CGSize(width: w, height: h) { return c.1 }
        var seed: UInt64 = 7
        func r() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((seed >> 33) % 10000) / 10000 }
        let nx = 5, ny = 9
        var pts: [[CGPoint]] = []
        for j in 0...ny { var row: [CGPoint] = []; for i in 0...nx {
            let edgeX = i == 0 || i == nx, edgeY = j == 0 || j == ny
            row.append(CGPoint(x: w * CGFloat(i) / CGFloat(nx) + (edgeX ? 0 : (r() - 0.5) * w / CGFloat(nx) * 0.7), y: h * CGFloat(j) / CGFloat(ny) + (edgeY ? 0 : (r() - 0.5) * h / CGFloat(ny) * 0.7)))
        }; pts.append(row) }
        var out: [Shard] = []
        for j in 0..<ny { for i in 0..<nx {
            let a = pts[j][i], b = pts[j][i + 1], c = pts[j + 1][i + 1], d = pts[j + 1][i]
            for tri in (r() < 0.5 ? [[a, b, c], [a, c, d]] : [[a, b, d], [b, c, d]]) {
                var p = Path(); p.move(to: tri[0]); p.addLine(to: tri[1]); p.addLine(to: tri[2]); p.closeSubpath()
                let cen = CGPoint(x: (tri[0].x + tri[1].x + tri[2].x) / 3, y: (tri[0].y + tri[1].y + tri[2].y) / 3)
                out.append(Shard(path: p, c: cen, v: CGPoint(x: (cen.x - w / 2) / w * 2 + (r() - 0.5), y: (cen.y - h / 2) / h - 0.3 * r()), spin: Double(r() - 0.5)))
            }
        } }
        cut = (CGSize(width: w, height: h), out); return out
    }
}

private extension Color {
    /// Part way from this colour to another.
    func mix(_ o: Color, _ k: Double) -> Color {
        let a = UIColor(self), b = UIColor(o); var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0, r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1); b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let k = CGFloat(min(1, max(0, k)))
        return Color(red: r1 + (r2 - r1) * k, green: g1 + (g2 - g1) * k, blue: b1 + (b2 - b1) * k).opacity(a1 + (a2 - a1) * k)
    }
}
