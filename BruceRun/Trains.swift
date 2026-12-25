// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import UIKit

// Trains and freight containers on the roofs, each city its own: how they look (the paintings are here; World builds them).

/// How a city's trains look: the body colour, a band (where the windows are) and a stripe, the glass, the roof, the nose
/// (flat like a subway car, long like a bullet train, or a locomotive's hood), the name painted on, and the rows of windows.
struct TrainLook {
    enum Nose { case flat, bullet, loco }
    let body: UInt32, band: UInt32, stripe: UInt32, glass: UInt32, roof: UInt32
    let nose: Nose, label: String, windowRows: Int, ridges: Bool, litWindows: Bool

    static func of(_ p: Place) -> TrainLook {
        switch p {
        case .newYork: return TrainLook(body: 0xc9ced6, band: 0x2a5fa8, stripe: 0xff8a2a, glass: 0x1a2a44, roof: 0x8a8f9c, nose: .flat, label: "BRUCE LINE 27", windowRows: 1, ridges: true, litWindows: false)
        case .tokyo: return TrainLook(body: 0xf6f6f2, band: 0x1d4fa8, stripe: 0x2a7ad8, glass: 0x14203a, roof: 0xdfe2e6, nose: .bullet, label: "ブルース新幹線", windowRows: 1, ridges: false, litWindows: false)
        case .desMoines: return TrainLook(body: 0x8a4a2a, band: 0xffc61a, stripe: 0x14161e, glass: 0x14161e, roof: 0x6a3a1a, nose: .loco, label: "IOWA GRAIN", windowRows: 0, ridges: true, litWindows: false)
        case .beijing: return TrainLook(body: 0x1f5a3a, band: 0xf2e6c4, stripe: 0xffd23f, glass: 0x1a2a2a, roof: 0x3a3a3a, nose: .flat, label: "北京 BEIJING", windowRows: 1, ridges: false, litWindows: false)
        case .paris: return TrainLook(body: 0x14204a, band: 0xc9a24a, stripe: 0xffd88a, glass: 0xffd88a, roof: 0x0c1430, nose: .flat, label: "PARIS EXPRESS", windowRows: 1, ridges: false, litWindows: true)
        case .london: return TrainLook(body: 0xc8102e, band: 0xf2f2f2, stripe: 0x1d3f8a, glass: 0x14203a, roof: 0x6a6f7a, nose: .flat, label: "BRUCE LINE", windowRows: 1, ridges: false, litWindows: false)
        case .cairo: return TrainLook(body: 0xd8b878, band: 0x8a5a2a, stripe: 0x2a6aa8, glass: 0x2a1e14, roof: 0xa88a58, nose: .loco, label: "CAIRO EXPRESS", windowRows: 1, ridges: true, litWindows: false)
        case .lineCity: return TrainLook(body: 0xffffff, band: 0xf6f4ee, stripe: 0x161616, glass: 0xf6f4ee, roof: 0xf6f4ee, nose: .flat, label: "LINE 1", windowRows: 1, ridges: false, litWindows: false)      // drawn: white, ruled in ink
        case .codeCity: return TrainLook(body: 0x050a08, band: 0x0a2a12, stripe: 0x3aff6a, glass: 0x3aff6a, roof: 0x0a1a0e, nose: .bullet, label: "MAINFRAME EXPRESS", windowRows: 1, ridges: false, litWindows: true)      // black, the code glowing in every window
        case .starryNight: return TrainLook(body: 0x1d2c5a, band: 0x14204a, stripe: 0xf4c84a, glass: 0xf4c84a, roof: 0x2a3a6a, nose: .loco, label: "VINCENT EXPRESS", windowRows: 1, ridges: false, litWindows: true)      // the night train in his own blues, every window lit
        case .ukiyoe: return TrainLook(body: 0x1d3a6b, band: 0xe8dcc0, stripe: 0xc8402a, glass: 0x2a2420, roof: 0x4a4a52, nose: .bullet, label: "神奈川 KANAGAWA", windowRows: 1, ridges: false, litWindows: false)      // printed in indigo and paper
        case .moon: return TrainLook(body: 0xe6e8ec, band: 0x2a3a5a, stripe: 0x3ad8ff, glass: 0x8ae8ff, roof: 0xb8bcc4, nose: .bullet, label: "LUNAR LINE", windowRows: 1, ridges: false, litWindows: true)      // a white maglev, its windows lit
        case .inkWash: return TrainLook(body: 0xf2ede2, band: 0x3a3a3e, stripe: 0xc0302a, glass: 0x8a8680, roof: 0x3a3a3e, nose: .loco, label: "墨 INK EXPRESS", windowRows: 1, ridges: false, litWindows: false)      // paper and ink, a seal-red line
        case .glass: return TrainLook(body: 0xe2ecec, band: 0xa8b2b7, stripe: 0x56636a, glass: 0xfff1d8, roof: 0xd6e0e1, nose: .bullet, label: "CRYSTAL EXPRESS", windowRows: 1, ridges: false, litWindows: true)      // a train of clear glass on steel, lit warm from inside
        case .upsideDown: return TrainLook(body: 0x0a0e24, band: 0xd8b888, stripe: 0x3ae8ff, glass: 0xffd27a, roof: 0x1a1a3a, nose: .bullet, label: "⇅ FLIPSIDE LINE", windowRows: 1, ridges: false, litWindows: true)      // gold windows in a night-blue body: both cities at once
        case .tube: return TrainLook(body: 0xeef0f2, band: 0xb8c0c8, stripe: 0x3ad8ff, glass: 0x9ae8ff, roof: 0xd8dee4, nose: .bullet, label: "COLONY LINE", windowRows: 1, ridges: false, litWindows: true)      // a white maglev, lit cyan
        case .song: return TrainLook(body: 0x16141c, band: 0x2a2632, stripe: 0xff4ac8, glass: 0x3ae8ff, roof: 0x0e0c14, nose: .bullet, label: "ENCORE EXPRESS", windowRows: 1, ridges: false, litWindows: true)      // the tour train, black, lit in stage colours
        case .timeTravel: return TrainLook(body: 0x4a2a1e, band: 0xc8a050, stripe: 0xe8d8a8, glass: 0x2a2420, roof: 0x2a1e18, nose: .loco, label: "TIME EXPRESS", windowRows: 1, ridges: true, litWindows: false)      // an engine of the Age of Steam, polished brass
        case .blueprint: return TrainLook(body: 0x1c4c9c, band: 0xe8f4ff, stripe: 0x8fd8ff, glass: 0x0f2f6e, roof: 0x15408f, nose: .bullet, label: "PROTOTYPE 1", windowRows: 1, ridges: false, litWindows: true)      // the train in the drawing, ruled in white
        case .silhouette: return TrainLook(body: 0x000000, band: 0x000000, stripe: 0x000000, glass: 0x000000, roof: 0x000000, nose: .loco, label: "", windowRows: 1, ridges: true, litWindows: false)      // a black shape going by (Art.silhouettify gives it its edge of sunset)
        case .thermal: return TrainLook(body: 0x2e2e2e, band: 0x3a3a3a, stripe: 0x9a9a9a, glass: 0x161616, roof: 0x222222, nose: .loco, label: "", windowRows: 1, ridges: true, litWindows: true)      // cool steel, cold glass, the brakes and the engine hot (World: a heat-seeking look)
        case .comic: return TrainLook(body: 0xe8202a, band: 0xffd21a, stripe: 0x1a5fd8, glass: 0x9ad4ff, roof: 0xf4f0e6, nose: .bullet, label: "", windowRows: 1, ridges: false, litWindows: false)      // a red streamliner, as drawn
        case .lastRun: return TrainLook(body: 0x2a1840, band: 0xffd23f, stripe: 0xff6fae, glass: 0x9ad4ff, roof: 0x1a0f2a, nose: .bullet, label: "", windowRows: 1, ridges: false, litWindows: true)      // violet and gold, to the end of the line
        case .broken: return TrainLook(body: 0xff00dc, band: 0x0a0a0e, stripe: 0x3aff6a, glass: 0x0a0a0e, roof: 0x0a0a0e, nose: .flat, label: "TRAIN_PLACEHOLDER", windowRows: 1, ridges: false, litWindows: false)      // a train that never got its textures
        }
    }
}

/// What a city's freight containers look like: their colours, the name on them, and a motif of its own.
struct ContainerLook {
    enum Motif { case none, braces, fu, crown, hieroglyphs, swirl, code, lines, wave, cargo, ink, aquarium }
    let colours: [UInt32], label: String, motif: Motif
    static func of(_ p: Place) -> ContainerLook {
        switch p {
        case .newYork: return ContainerLook(colours: [0xb7352a, 0x2a5fa8, 0x3a8a4a, 0xd9822b, 0x6a6f7a, 0x8a3a8a], label: "BRUCE LINES", motif: .none)
        case .tokyo: return ContainerLook(colours: [0x3a8a5a, 0x2a6ab8, 0xd8c23a], label: "ブルース急便", motif: .none)
        case .desMoines: return ContainerLook(colours: [0xa8322a, 0x8a2a22], label: "IOWA CORN", motif: .braces)
        case .beijing: return ContainerLook(colours: [0xc8141c, 0x9a1414], label: "BRUCE 北京", motif: .fu)
        case .paris: return ContainerLook(colours: [0x9fd8c8, 0xf2b8c8, 0xc8b8f2], label: "BRUCE & CIE", motif: .none)
        case .london: return ContainerLook(colours: [0xc8102e], label: "BRUCE POST", motif: .crown)
        case .cairo: return ContainerLook(colours: [0xd8b878, 0xc8a050], label: "BRUCE CARGO", motif: .hieroglyphs)
        case .lineCity: return ContainerLook(colours: [0xf6f4ee, 0xeeece6], label: "", motif: .lines)
        case .codeCity: return ContainerLook(colours: [0x061008, 0x0a140c, 0x08120a], label: "DATA 0x1F", motif: .code)
        case .starryNight: return ContainerLook(colours: [0x2f5fb0, 0xd8a83a, 0x2a7a6a, 0x3a4a9a], label: "ATELIER BRUCE", motif: .swirl)
        case .ukiyoe: return ContainerLook(colours: [0x1d3a6b, 0x6a4a32, 0xc8402a], label: "浪 BRUCE", motif: .wave)
        case .moon: return ContainerLook(colours: [0xe8eaee, 0xd8d8dc], label: "MOON CARGO", motif: .cargo)
        case .inkWash: return ContainerLook(colours: [0xf2ede2, 0xe6e0d4], label: "", motif: .ink)
        case .glass: return ContainerLook(colours: [0xdfe9e8, 0xcbdad8, 0xe9efef], label: "", motif: .aquarium)      // glass tanks of water, a shoal of silver fish in each
        case .upsideDown: return ContainerLook(colours: [0xd8b888, 0x0a0e24, 0xc8923a], label: "⇅ THIS WAY UP?", motif: .none)
        case .tube: return ContainerLook(colours: [0xeef0f2, 0xd8dee4], label: "COLONY 7", motif: .none)
        case .song: return ContainerLook(colours: [0x16141c, 0x221e2a], label: "ON TOUR", motif: .none)      // flight cases
        case .timeTravel: return ContainerLook(colours: [0x7a5a3a, 0x6a4a2a], label: "1885", motif: .none)      // wooden goods wagons
        case .blueprint: return ContainerLook(colours: [0x1c4c9c, 0x15408f], label: "MODEL A", motif: .none)
        case .silhouette: return ContainerLook(colours: [0x000000], label: "", motif: .none)
        case .thermal: return ContainerLook(colours: [0x2a2a2a, 0x343434, 0x3e3e3e], label: "", motif: .none)
        case .comic: return ContainerLook(colours: [0xe8202a, 0xffd21a, 0x1a5fd8], label: "", motif: .none)
        case .lastRun: return ContainerLook(colours: [0x2a1840, 0xffd23f, 0x8a5cff, 0xff6fae], label: "", motif: .none)
        case .broken: return ContainerLook(colours: [0xff00dc, 0x0a0a0e], label: "NULL", motif: .none)
        }
    }
}

extension Art {
    private static func centred(_ s: String, in r: CGRect, size: CGFloat, colour: UIColor, weight: UIFont.Weight = .black) {
        let p = NSMutableParagraphStyle(); p.alignment = .center
        (s as NSString).draw(in: r, withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: weight), .foregroundColor: colour, .paragraphStyle: p])
    }

    /// The side of a freight container in a city's own style: corrugated steel, a little rust, its name, its motif.
    /// `plain`: the roof - ridges and dirt only, for no name or motif reads right lying on its top (it came out mirrored).
    static func containerSide(_ hex: UInt32, _ p: Place, plain: Bool = false) -> UIImage {
        let look = ContainerLook.of(p)
        return image(256, 128) { g, w, h in
            g.setFillColor(UIColor(hex: hex).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            for k in 0..<16 {                                               // the ridges
                let x = CGFloat(k) * w / 16
                g.setFillColor(UIColor(white: 1, alpha: 0.16).cgColor); g.fill(CGRect(x: x, y: 0, width: 4, height: h))
                g.setFillColor(UIColor(white: 0, alpha: 0.22).cgColor); g.fill(CGRect(x: x + 9, y: 0, width: 5, height: h))
            }
            var s: UInt64 = UInt64(hex) | 1
            for _ in 0..<10 { s = s &* 6364136223846793005 &+ 1442695040888963407; let x = CGFloat((s >> 33) % 256); g.setFillColor(UIColor(hex: 0x6a3a1a, alpha: 0.18).cgColor); g.fill(CGRect(x: x, y: 0, width: 3, height: CGFloat(20 + (s >> 40) % 60))) }
            g.setFillColor(UIColor(white: 0, alpha: 0.35).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: 5)); g.fill(CGRect(x: 0, y: h - 5, width: w, height: 5))
            if plain { return }
            switch look.motif {
            case .braces:                                                   // a barn-red boxcar's white X braces
                g.setStrokeColor(UIColor.white.cgColor); g.setLineWidth(6)
                for x0 in [CGFloat(10), w / 2 + 6] { let r = CGRect(x: x0, y: 10, width: w / 2 - 16, height: h - 20); g.stroke(r); g.move(to: r.origin); g.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); g.move(to: CGPoint(x: r.minX, y: r.maxY)); g.addLine(to: CGPoint(x: r.maxX, y: r.minY)); g.strokePath() }
            case .fu:                                                       // 福 in gold, in a gold-ringed diamond
                g.saveGState(); g.translateBy(x: w * 0.2, y: h / 2); g.rotate(by: .pi / 4)
                g.setFillColor(UIColor(hex: 0xffd23f).cgColor); g.fill(CGRect(x: -34, y: -34, width: 68, height: 68)); g.restoreGState()
                g.saveGState(); g.translateBy(x: w * 0.2, y: h / 2); g.rotate(by: .pi)
                centred("福", in: CGRect(x: -40, y: -34, width: 80, height: 70), size: 52, colour: UIColor(hex: 0xc8141c)); g.restoreGState()
            case .crown:                                                    // a gold crown
                g.setFillColor(UIColor(hex: 0xffd23f).cgColor)
                let cx = w * 0.18, cy = h * 0.5
                g.move(to: CGPoint(x: cx - 28, y: cy + 18)); g.addLine(to: CGPoint(x: cx - 30, y: cy - 16)); g.addLine(to: CGPoint(x: cx - 14, y: cy + 2)); g.addLine(to: CGPoint(x: cx, y: cy - 22))
                g.addLine(to: CGPoint(x: cx + 14, y: cy + 2)); g.addLine(to: CGPoint(x: cx + 30, y: cy - 16)); g.addLine(to: CGPoint(x: cx + 28, y: cy + 18)); g.closePath(); g.fillPath()
            case .hieroglyphs:                                              // a blue band of signs
                g.setFillColor(UIColor(hex: 0x2a5aa8).cgColor); g.fill(CGRect(x: 0, y: h * 0.1, width: w, height: 20))
                g.setStrokeColor(UIColor(hex: 0xffd23f).cgColor); g.setLineWidth(3)
                for k in 0..<12 { let x = CGFloat(k) * w / 12 + 8, y = h * 0.1 + 10
                    switch k % 4 { case 0: g.strokeEllipse(in: CGRect(x: x, y: y - 6, width: 12, height: 12)); case 1: g.move(to: CGPoint(x: x, y: y + 7)); g.addLine(to: CGPoint(x: x + 6, y: y - 7)); g.addLine(to: CGPoint(x: x + 12, y: y + 7)); g.strokePath()
                    case 2: g.move(to: CGPoint(x: x + 6, y: y - 8)); g.addLine(to: CGPoint(x: x + 6, y: y + 8)); g.move(to: CGPoint(x: x, y: y)); g.addLine(to: CGPoint(x: x + 12, y: y)); g.strokePath()
                    default: g.stroke(CGRect(x: x, y: y - 6, width: 12, height: 12)) } }
            case .lines:                                                    // Line City's: outlined and hatched, nothing more
                Art.inkRect(g, CGRect(x: 3, y: 3, width: w - 6, height: h - 6), width: 5, seed: UInt64(hex))
                var k: CGFloat = 0; while k < w { Art.inkLine(g, [CGPoint(x: k, y: h - 8), CGPoint(x: k + 30, y: h * 0.55)], width: 2, seed: UInt64(k)); k += 18 }
            case .code:                                                     // Code City's: the code running down its side
                Art.codeRain(256, 128, cols: 16, seed: UInt64(hex), clear: true).draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            case .swirl:                                                    // the Starry Night's swirls, painted on in cream and chrome yellow
                var d = Art.PaintDice(UInt64(hex))
                for (cx, cy, r) in [(w * 0.22, h * 0.48, h * 0.34), (w * 0.8, h * 0.5, h * 0.26)] as [(CGFloat, CGFloat, CGFloat)] {
                    for _ in 0..<70 { let t = d.next(), rr = 4 + t * r, a = d.r(0, 2 * .pi) + rr / (r * 0.3)
                        Art.dab(g, CGPoint(x: cx + cos(a) * rr * 1.6, y: cy + sin(a) * rr), a + .pi / 2 - 0.2, d.r(10, 18), d.r(4, 6), t < 0.3 ? Art.ramp(Art.VG.warm, d.r(0.5, 0.9)) : UIColor(hex: Art.VG.cream).mixed(UIColor(hex: hex), d.r(0, 0.4)), bend: 0.2) }
                }
            case .wave:                                                     // the waves pattern, in a band along it
                if let pat = Art.seigaiha(128, back: Art.UK.prussian, ring: Art.UK.sea, line: Art.UK.pale).cgImage { g.saveGState(); g.clip(to: CGRect(x: 0, y: h * 0.62, width: w, height: h * 0.3)); for k in 0..<3 { g.draw(pat, in: CGRect(x: CGFloat(k) * 128, y: h * 0.55, width: 128, height: 128)) }; g.restoreGState() }
            case .cargo:                                                    // stencilled hazard corners and a planet
                g.setFillColor(UIColor(hex: 0xf2701a).cgColor); g.fill(CGRect(x: 0, y: h * 0.12, width: w, height: 10)); g.fill(CGRect(x: 0, y: h * 0.8, width: w, height: 10))
                Art.earthDisc(g, CGPoint(x: w * 0.13, y: h * 0.48), 20)
            case .ink:                                                      // bamboo washed along it, and a seal
                g.setFillColor(UIColor(hex: Art.INK.paper).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                if let b = Art.inkCut("bamboo").cgImage { g.saveGState(); g.translateBy(x: 0, y: h); g.scaleBy(x: 1, y: -1); for k in 0..<3 { g.draw(b, in: CGRect(x: CGFloat(k) * 90 - 10, y: 0, width: 110, height: 110)) }; g.restoreGState() }
                Art.seal(g, CGRect(x: w - 40, y: 12, width: 26, height: 26), "墨")
            case .aquarium:                                                 // Glass World's: a tank of clear water - pale gravel, a shoal of silver fish, bubbles
                g.setFillColor(UIColor(hex: 0xb9cfd2).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                g.setFillColor(UIColor(hex: 0xe4eeef).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h * 0.12))      // the surface, and the air over it
                g.setFillColor(UIColor(hex: 0xffffff, alpha: 0.8).cgColor); g.fill(CGRect(x: 0, y: h * 0.12, width: w, height: 2))
                g.setFillColor(UIColor(hex: 0xd6d8d2).cgColor); g.fill(CGRect(x: 0, y: h - 14, width: w, height: 14))
                var fd = Art.PaintDice(31)
                for _ in 0..<15 {                                           // the shoal, all heading the same way
                    let c = CGPoint(x: fd.r(0.12, 0.88) * w, y: fd.r(0.3, 0.75) * h), s = fd.r(0.45, 0.75)
                    g.setFillColor(UIColor(hex: 0x8e9ca2).cgColor); g.fillEllipse(in: CGRect(x: c.x - 16 * s, y: c.y - 6 * s, width: 32 * s, height: 12 * s))
                    g.move(to: CGPoint(x: c.x + 13 * s, y: c.y)); g.addLine(to: CGPoint(x: c.x + 24 * s, y: c.y - 7 * s)); g.addLine(to: CGPoint(x: c.x + 24 * s, y: c.y + 7 * s)); g.fillPath()
                    g.setFillColor(UIColor(white: 1, alpha: 0.85).cgColor); g.fillEllipse(in: CGRect(x: c.x - 12 * s, y: c.y - 4 * s, width: 22 * s, height: 3 * s))      // the silver along its side
                }
                g.setStrokeColor(UIColor(white: 1, alpha: 0.7).cgColor); g.setLineWidth(1.5)
                for k in 0..<10 { let r = CGFloat(2 + k % 3 * 2); g.strokeEllipse(in: CGRect(x: w * 0.3 + CGFloat(k % 2) * 6, y: h * 0.7 - CGFloat(k) * 8, width: r, height: r)) }
                g.setFillColor(UIColor(white: 1, alpha: 0.25).cgColor); g.move(to: CGPoint(x: 20, y: h)); g.addLine(to: CGPoint(x: 60, y: h)); g.addLine(to: CGPoint(x: 150, y: 0)); g.addLine(to: CGPoint(x: 110, y: 0)); g.fillPath()
            case .none: break
            }
            centred(look.label, in: CGRect(x: look.motif == .none || look.motif == .hieroglyphs ? 0 : w * 0.25, y: h * 0.32, width: look.motif == .none || look.motif == .hieroglyphs ? w : w * 0.75, height: h * 0.42), size: 28, colour: UIColor(white: 1, alpha: 0.9))
        }
    }

    /// The side of a train car (or of its engine) in a city's own livery: the body, a band with the windows in it, a stripe under it,
    /// doors, the name - or for a freight car no windows, just ribs and the stencilled name.
    /// A carriage roof as he sees it from behind and above, running along it: the body colour down both edges with the stripe inside
    /// it, the ribbed roof panel between, and a vent grille at each end.
    static func trainRoof(_ p: Place) -> UIImage {
        let t = TrainLook.of(p)
        return image(128, 448) { g, w, h in
            g.setFillColor(UIColor(hex: t.body).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            g.setFillColor(UIColor(hex: t.stripe).cgColor); for x in [w * 0.1, w * 0.86] { g.fill(CGRect(x: x, y: 0, width: w * 0.04, height: h)) }
            let panel = CGRect(x: w * 0.17, y: 6, width: w * 0.66, height: h - 12)
            g.setFillColor(UIColor(hex: t.roof).cgColor); g.fill(panel)
            for k in 0..<28 { g.setFillColor(UIColor(white: k % 2 == 0 ? 0 : 1, alpha: 0.12).cgColor); g.fill(CGRect(x: panel.minX, y: panel.minY + CGFloat(k) * panel.height / 28, width: panel.width, height: 3)) }
            g.setStrokeColor(UIColor(white: 0, alpha: 0.35).cgColor); g.setLineWidth(3); g.stroke(panel)
            for y in [h * 0.06, h * 0.86] {                                 // the vents
                g.setFillColor(UIColor(white: 0.12, alpha: 1).cgColor); g.fill(CGRect(x: w * 0.3, y: y, width: w * 0.4, height: h * 0.08))
                g.setFillColor(UIColor(white: 0.45, alpha: 1).cgColor); for k in 0..<5 { g.fill(CGRect(x: w * 0.32, y: y + 3 + CGFloat(k) * h * 0.015, width: w * 0.36, height: 2)) }
            }
        }
    }
    static func trainSide(_ p: Place, engine: Bool) -> UIImage {
        if p == .lineCity { return once("linetrain\(engine)") { image(512, 184) { g, w, h in      // Line City's: a carriage drawn in ink
            g.setFillColor(UIColor(hex: LN.paper).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            inkRect(g, CGRect(x: 4, y: 4, width: w - 8, height: h - 8), width: 6, seed: 1)
            for k in 0..<(engine ? 3 : 7) { inkRect(g, CGRect(x: 24 + CGFloat(k) * (engine ? 160 : 70), y: 34, width: engine ? 120 : 50, height: 54), width: 4, seed: UInt64(k)) }
            inkLine(g, [CGPoint(x: 10, y: 120), CGPoint(x: w - 10, y: 120)], width: 4, seed: 9)
        } } }
        let t = TrainLook.of(p)
        return image(512, 184) { g, w, h in      // 7 m by 2.5 m
            g.setFillColor(UIColor(hex: engine && t.nose == .loco ? t.band : t.body).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            if t.ridges { for k in 0..<32 { let x = CGFloat(k) * w / 32; g.setFillColor(UIColor(white: k % 2 == 0 ? 1 : 0, alpha: 0.08).cgColor); g.fill(CGRect(x: x, y: 0, width: w / 64, height: h)) } }
            if t.windowRows == 0 && !engine {                               // a freight car: ribs, and the name stencilled
                g.setFillColor(UIColor(white: 0, alpha: 0.25).cgColor); for k in 0..<9 { g.fill(CGRect(x: CGFloat(k) * w / 8 - 3, y: 0, width: 6, height: h)) }
                centred(t.label, in: CGRect(x: 0, y: h * 0.28, width: w, height: h * 0.5), size: 34, colour: UIColor(white: 1, alpha: 0.85))
            } else {
                for row in 0..<max(1, t.windowRows) {                       // the band, with the windows in it
                    let by = h * (t.windowRows == 2 ? (row == 0 ? 0.12 : 0.52) : 0.18), bh = h * (t.windowRows == 2 ? 0.3 : 0.36)
                    g.setFillColor(UIColor(hex: t.band).cgColor); g.fill(CGRect(x: 0, y: by, width: w, height: bh))
                    let n = engine ? 3 : 8
                    for k in 0..<n {
                        let ww = w / CGFloat(n) * 0.62, x = CGFloat(k) * w / CGFloat(n) + w / CGFloat(n) * 0.19
                        let r = CGRect(x: x, y: by + bh * 0.16, width: ww, height: bh * 0.68)
                        g.setFillColor(UIColor(hex: t.glass).cgColor); g.addPath(UIBezierPath(roundedRect: r, cornerRadius: t.litWindows ? 10 : 4).cgPath); g.fillPath()
                        g.setFillColor(UIColor(white: 1, alpha: t.litWindows ? 0.35 : 0.18).cgColor); g.fill(CGRect(x: r.minX + 4, y: r.minY + 3, width: r.width * 0.3, height: 3))
                    }
                }
                g.setFillColor(UIColor(hex: t.stripe).cgColor); g.fill(CGRect(x: 0, y: h * (t.windowRows == 2 ? 0.86 : 0.6), width: w, height: h * 0.07))
                if !engine { g.setStrokeColor(UIColor(white: 0, alpha: 0.35).cgColor); g.setLineWidth(3); for x in [w * 0.12, w * 0.88] { g.stroke(CGRect(x: x - 22, y: h * 0.12, width: 44, height: h * 0.82)) } }      // the doors
                centred(t.label, in: CGRect(x: 0, y: h * 0.68, width: w, height: h * 0.3), size: 20, colour: UIColor(hex: t.windowRows == 2 ? 0xffffff : t.stripe == t.body ? t.band : (t.body > 0x888888 ? 0x14161e : 0xffffff)))
            }
            g.setFillColor(UIColor(white: 0, alpha: 0.3).cgColor); g.fill(CGRect(x: 0, y: h - 6, width: w, height: 6))
        }
    }

    /// The end of a train that faces him: a windscreen, and headlights.
    static func trainFront(_ p: Place) -> UIImage {
        let t = TrainLook.of(p)
        return image(128, 112) { g, w, h in
            g.setFillColor(UIColor(hex: t.nose == .loco ? t.band : t.body).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            g.setFillColor(UIColor(hex: t.glass).cgColor); g.addPath(UIBezierPath(roundedRect: CGRect(x: 14, y: 12, width: w - 28, height: h * 0.36), cornerRadius: 8).cgPath); g.fillPath()
            g.setFillColor(UIColor(hex: t.stripe).cgColor); g.fill(CGRect(x: 0, y: h * 0.6, width: w, height: h * 0.08))
            g.setFillColor(UIColor(hex: 0xfff6c8).cgColor); for x in [CGFloat(22), w - 34] { g.fillEllipse(in: CGRect(x: x, y: h * 0.72, width: 14, height: 14)) }
        }
    }
}
