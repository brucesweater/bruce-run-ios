// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// PAPARAZZI (MiniGames.swift has the others; it took COIN CATCH's place, his wish 2026-10-22: "build a new fun mini game"). The most
// handsome person in the world is in town and everyone wants his picture. He pops up in the windows of a building across the street:
// tap him to snap his photo before he ducks back in. Snaps one after another build a combo (×2 from 5, ×3 from 12); a GOLDEN Bruce,
// now and then, is worth 5; but his BODYGUARD pops up too - snap him and you lose a heart (three, and you are out). 45 seconds, and
// he gets quicker as it goes.

final class Paparazzi: MiniModel {
    private(set) var phase = MiniPhase.ready, score = 0, round = 0
    private enum Who { case bruce, golden, guard_ }
    private struct Pop { let window: Int; let who: Who; let born: Double; let stay: Double; var snapped: Double? = nil; var flashed = false }
    private var pops: [Pop] = [], hearts = 3, combo = 0, snaps = 0, t: Double = 0, next: Double = 0, timeLeft: Double = 45, size = CGSize.zero, clock = StepClock()
    private var shakeAt: Double = -9, flashAt: Double = -9, flashWin = -1
    private let juice = Juice()
    static let cols = 3, rows = 4, length: Double = 45
    var earned: Int { score }
    private var mult: Int { combo >= 12 ? 3 : combo >= 5 ? 2 : 1 }
    var status: String? { phase != .playing ? nil : mult > 1 ? String(format: T("COMBO ×%d"), mult) : combo >= 2 ? String(format: T("%d IN A ROW"), combo) : nil }
    func restart() { phase = .ready; score = 0; pops = []; hearts = 3; combo = 0; snaps = 0; round += 1; timeLeft = Self.length; next = 0 }
    func press(_ p: CGPoint) {
        switch phase {
        case .ready: phase = .playing; next = t + 0.5; Sound.shared.play(.go, volume: 0.5)
        case .playing: snap(at: p)
        case .over: break
        }
    }
    func drag(_ p: CGPoint) {}
    // MARK: Layout: the building across the street, its windows in a grid
    private var facade: CGRect { CGRect(x: 18, y: 206, width: size.width - 36, height: max(200, size.height - 206 - 40)) }
    private func window(_ k: Int) -> CGRect {
        let f = facade, gx: CGFloat = 14, gy: CGFloat = 16, pad: CGFloat = 16
        let w = (f.width - pad * 2 - gx * CGFloat(Self.cols - 1)) / CGFloat(Self.cols), h = min(w * 1.25, (f.height - pad * 2 - gy * CGFloat(Self.rows - 1)) / CGFloat(Self.rows))
        let gh = h * CGFloat(Self.rows) + gy * CGFloat(Self.rows - 1), y0 = f.midY - gh / 2
        return CGRect(x: f.minX + pad + CGFloat(k % Self.cols) * (w + gx), y: y0 + CGFloat(k / Self.cols) * (h + gy), width: w, height: h)
    }
    /// How far up a pop has come into its window (0 hidden … 1 all the way): up quickly, a wait, down again.
    private func rise(_ p: Pop) -> Double {
        let a = t - p.born, out = p.snapped.map { t - $0 } ?? -1
        if out >= 0 { return max(0, 1 - out / 0.22) }                       // snapped: he ducks back in
        if a < 0.14 { let u = a / 0.14; return 1 - pow(1 - u, 3) }
        if a < p.stay { return 1 }
        return max(0, 1 - (a - p.stay) / 0.16)
    }
    // MARK: Play
    private func snap(at q: CGPoint) {
        guard let k = pops.firstIndex(where: { $0.snapped == nil && window($0.window).insetBy(dx: -7, dy: -8).contains(q) && rise($0) > 0.2 }) else { return }      // (the gaps between windows count for the nearer one, and he can be snapped as soon as he shows: 1.1)
        pops[k].snapped = t
        let w = window(pops[k].window), c = CGPoint(x: w.midX, y: w.midY)
        flashAt = t; flashWin = pops[k].window
        switch pops[k].who {
        case .guard_:                                                       // the bodyguard: no photos!
            hearts -= 1; combo = 0; shakeAt = t
            juice.say(T("NO PHOTOS!"), at: CGPoint(x: c.x, y: w.minY - 6), hex(0xff5a5a), size: 22); juice.kick(0.7); juice.flash(hex(0xff1a3a))
            Sound.shared.play(.crash, volume: 0.7); Haptics.tap(.heavy)
            if hearts <= 0 { phase = .over; Sound.shared.play(.sad, volume: 0.6) }
        case .bruce, .golden:
            combo += 1; snaps += 1
            let base = pops[k].who == .golden ? 5 : 1, pts = base * mult; score += pts
            juice.burst(c, .white, n: 14, speed: 260, size: 3.5, gravity: 0, life: 0.35)
            if pops[k].who == .golden { juice.burst(c, gold, n: 24, speed: 300, size: 4, star: true) }
            juice.say("+\(pts)", at: CGPoint(x: c.x, y: w.minY + 4), pops[k].who == .golden ? gold : .white, size: pts >= 5 ? 28 : 22)
            if [5, 12].contains(combo) { juice.say(String(format: T("COMBO ×%d"), mult), at: CGPoint(x: size.width / 2, y: facade.minY - 10), hex(0xff8a1a), size: 30); Sound.shared.play(.power, volume: 0.6) }
            Sound.shared.play(.tap, volume: 0.9); Sound.shared.play(.orb(min(7, combo)), volume: 0.5); Haptics.tap(pops[k].who == .golden ? .medium : .light)
        }
    }
    func step(_ now: Date, _ sz: CGSize) {
        size = sz
        for _ in 0..<clock.steps(now) { tick(StepClock.dt) }
    }
    private func tick(_ dt: Double) {
        t += dt; juice.step(dt)
        guard phase == .playing else { return }
        let level = min(1, (Self.length - timeLeft) / Self.length)          // 0 at the start … 1 at the end
        #if DEBUG
        if MiniBot.on, let p = pops.first(where: { $0.snapped == nil && $0.who != .guard_ && rise($0) > 0.9 && t - $0.born > 0.25 }) {      // `-miniBot YES`: a quick hand (it never snaps the bodyguard on purpose)
            let w = window(p.window); snap(at: CGPoint(x: w.midX, y: w.midY))
        }
        #endif
        timeLeft -= dt
        if timeLeft <= 0 { timeLeft = 0; phase = .over; Sound.shared.play(.powerEnd); Haptics.win(); return }
        for i in pops.indices where pops[i].snapped == nil && pops[i].who != .guard_ && t - pops[i].born > pops[i].stay + 0.16 && !pops[i].flashed {      // he got away: the combo goes
            pops[i].flashed = true
            if combo >= 5 { juice.say(T("MISSED!"), at: CGPoint(x: window(pops[i].window).midX, y: window(pops[i].window).minY), hex(0xff8a8a), size: 18) }
            combo = 0
        }
        pops.removeAll { p in (p.snapped.map { t - $0 > 0.3 } ?? false) || t - p.born > p.stay + 0.2 }
        let most = level < 0.2 ? 1 : level < 0.5 ? 2 : level < 0.85 ? 3 : 4      // (harder, the website's numbers, his word 2026-12-07: more at once and sooner, shorter looks, more bodyguards)
        if t >= next, pops.count < most {
            let busy = Set(pops.map(\.window)), free = (0..<(Self.cols * Self.rows)).filter { !busy.contains($0) }
            if let k = free.randomElement() {
                let u = Double.random(in: 0...1), who: Who = u < 0.08 ? .golden : u < 0.08 + 0.16 + 0.16 * level ? .guard_ : .bruce
                pops.append(Pop(window: k, who: who, born: t, stay: (1.05 - 0.55 * level) * (who == .golden ? 0.75 : 1)))
                if who == .golden { Sound.shared.play(.orb(7), volume: 0.4) }
            }
            next = t + (0.78 - 0.48 * level) * Double.random(in: 0.7...1.2)
        }
    }
    // MARK: Drawing
    func draw(_ ctx: inout GraphicsContext, _ sz: CGSize, _ look: MiniLook, _ now: Date) {
        size = sz
        ctx.translateBy(x: juice.offset.width, y: juice.offset.height)
        look.drawBackdrop(&ctx, sz, shift: CGPoint(x: sz.width * 0.2, y: 0), dim: 1.2)
        let f = facade
        ctx.fill(Path(roundedRect: f.offsetBy(dx: 0, dy: 8), cornerRadius: 10), with: .color(.black.opacity(0.4)))
        ctx.fill(Path(roundedRect: f, cornerRadius: 10), with: .linearGradient(Gradient(colors: [look.building.blend(.white, 0.18), look.building, look.building.blend(.black, 0.3)]), startPoint: CGPoint(x: f.minX, y: f.minY), endPoint: CGPoint(x: f.maxX, y: f.maxY)))
        var bricks = Path()                                                 // the courses of brick
        var y = f.minY + 10; while y < f.maxY { bricks.move(to: CGPoint(x: f.minX + 4, y: y)); bricks.addLine(to: CGPoint(x: f.maxX - 4, y: y)); y += 14 }
        ctx.stroke(bricks, with: .color(.black.opacity(0.12)), lineWidth: 1)
        for k in 0..<(Self.cols * Self.rows) { drawWindow(&ctx, k, look) }
        if phase == .playing { miniTimer(&ctx, sz, left: timeLeft, of: Self.length, y: 160, t: t) }
        var hx = sz.width - 30                                              // the hearts
        for k in 0..<3 { drawHeart(&ctx, CGPoint(x: hx, y: 200 - 12), 9, on: k < hearts); hx -= 24 }
        juice.draw(&ctx, sz)
    }
    private func drawWindow(_ ctx: inout GraphicsContext, _ k: Int, _ look: MiniLook) {
        let w = window(k)
        ctx.fill(Path(roundedRect: w.insetBy(dx: -5, dy: -5), cornerRadius: 6), with: .color(hex(0xe8e2d4)))      // its frame
        ctx.fill(Path(roundedRect: w, cornerRadius: 3), with: .linearGradient(Gradient(colors: [hex(0x1a2440), hex(0x0c1020)]), startPoint: CGPoint(x: w.midX, y: w.minY), endPoint: CGPoint(x: w.midX, y: w.maxY)))
        ctx.fill(Path(roundedRect: CGRect(x: w.minX + 4, y: w.minY + 4, width: w.width - 8, height: w.height * 0.3), cornerRadius: 2), with: .color(look.window.opacity(0.18)))      // a lamp inside
        if let p = pops.first(where: { $0.window == k }) {                  // who is at it, rising up over the sill
            let r = rise(p), s = min(w.width * 1.0, w.height * 0.85)
            var inside = ctx; inside.clip(to: Path(roundedRect: w, cornerRadius: 3))
            let at = CGPoint(x: w.midX, y: w.maxY - s * 0.05 + (1 - CGFloat(r)) * w.height * 1.05)      // fully up: head and shoulders in the window, the rest below the sill
            switch p.who {
            case .bruce: look.drawBruce(&inside, at: at, size: s, run: 0, trail: CGVector(dx: 0, dy: 1))
            case .golden:
                inside.fill(Path(ellipseIn: CGRect(x: w.midX - s * 0.7, y: at.y - s * 1.1, width: s * 1.4, height: s * 1.4)), with: .radialGradient(Gradient(colors: [gold.opacity(0.9), .clear]), center: CGPoint(x: w.midX, y: at.y - s * 0.4), startRadius: 0, endRadius: s * 0.7))
                look.drawBruce(&inside, at: at, size: s, run: 0, trail: CGVector(dx: 0, dy: 1))
                inside.fill(Path(roundedRect: w, cornerRadius: 3), with: .color(gold.opacity(0.2)))
            case .guard_: drawGuard(&inside, at: at, size: s, shake: t - shakeAt < 0.35 && flashWin == k ? sin((t - shakeAt) * 60) * 4 : 0)
            }
        }
        let curtain = [hex(0xc0302a), hex(0x2a6a4a), hex(0x8a5cff), hex(0xd8a03a), hex(0x2a5aa8)][(k * 7 + 3) % 5]      // its curtains, drawn back to the sides
        for side: CGFloat in [-1, 1] {
            var c = Path(), x0 = side < 0 ? w.minX : w.maxX, x1 = x0 - side * w.width * 0.1
            c.move(to: CGPoint(x: x0, y: w.minY)); c.addLine(to: CGPoint(x: x0 - side * w.width * 0.2, y: w.minY))
            c.addQuadCurve(to: CGPoint(x: x1, y: w.maxY), control: CGPoint(x: x0 - side * w.width * 0.06, y: w.midY)); c.addLine(to: CGPoint(x: x0, y: w.maxY)); c.closeSubpath()
            ctx.fill(c, with: .linearGradient(Gradient(colors: [curtain.blend(.white, 0.15), curtain.blend(.black, 0.35)]), startPoint: CGPoint(x: x0, y: w.minY), endPoint: CGPoint(x: x1, y: w.maxY)))
        }
        ctx.fill(Path(CGRect(x: w.minX - 7, y: w.maxY + 2, width: w.width + 14, height: 7)), with: .color(hex(0xd4ccb8)))      // the sill
        if flashWin == k, t - flashAt < 0.18 {                              // the camera's flash
            let a = 1 - (t - flashAt) / 0.18
            ctx.fill(Path(roundedRect: w.insetBy(dx: -10, dy: -10), cornerRadius: 8), with: .color(.white.opacity((Calm.on ? 0.2 : 0.85) * a)))
        }
    }
    /// His bodyguard: dark suit, dark glasses, a hand up to the lens.
    private func drawGuard(_ ctx: inout GraphicsContext, at p: CGPoint, size s: CGFloat, shake: Double) {
        var c = ctx; c.translateBy(x: p.x + CGFloat(shake), y: p.y)
        c.fill(Path(roundedRect: CGRect(x: -s * 0.36, y: -s * 0.06, width: s * 0.72, height: s * 0.6), cornerRadius: s * 0.14), with: .color(hex(0x15161c)))      // the suit
        var tie = Path(); tie.move(to: CGPoint(x: 0, y: -s * 0.04)); tie.addLine(to: CGPoint(x: s * 0.05, y: s * 0.2)); tie.addLine(to: CGPoint(x: 0, y: s * 0.28)); tie.addLine(to: CGPoint(x: -s * 0.05, y: s * 0.2)); tie.closeSubpath()
        c.fill(Path(CGRect(x: -s * 0.1, y: -s * 0.06, width: s * 0.2, height: s * 0.12)), with: .color(.white)); c.fill(tie, with: .color(hex(0xc0302a)))
        let head = CGRect(x: -s * 0.27, y: -s * 0.62, width: s * 0.54, height: s * 0.58)
        c.fill(Path(ellipseIn: head), with: .color(hex(0xc89a78)))
        c.fill(Path(roundedRect: CGRect(x: -s * 0.25, y: -s * 0.66, width: s * 0.5, height: s * 0.14), cornerRadius: s * 0.06), with: .color(hex(0x2a1a12)))      // cropped hair
        c.fill(Path(roundedRect: CGRect(x: -s * 0.24, y: -s * 0.44, width: s * 0.2, height: s * 0.1), cornerRadius: s * 0.03), with: .color(.black))      // dark glasses
        c.fill(Path(roundedRect: CGRect(x: s * 0.04, y: -s * 0.44, width: s * 0.2, height: s * 0.1), cornerRadius: s * 0.03), with: .color(.black))
        c.fill(Path(CGRect(x: -s * 0.04, y: -s * 0.41, width: s * 0.08, height: s * 0.025)), with: .color(.black))
        c.fill(Path(roundedRect: CGRect(x: -s * 0.1, y: -s * 0.2, width: s * 0.2, height: s * 0.04), cornerRadius: s * 0.02), with: .color(hex(0x6a3a2a)))      // a straight mouth
        c.fill(Path(roundedRect: CGRect(x: s * 0.22, y: -s * 0.5, width: s * 0.26, height: s * 0.32), cornerRadius: s * 0.08), with: .color(hex(0xc89a78)))      // the hand up: no photos
        c.fill(Path(roundedRect: CGRect(x: s * 0.26, y: -s * 0.2, width: s * 0.18, height: s * 0.3), cornerRadius: s * 0.05), with: .color(hex(0x15161c)))
    }
    private func drawHeart(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat, on: Bool) {
        var h = Path()
        h.move(to: CGPoint(x: c.x, y: c.y + r * 0.9))
        h.addCurve(to: CGPoint(x: c.x - r, y: c.y - r * 0.2), control1: CGPoint(x: c.x - r * 0.4, y: c.y + r * 0.5), control2: CGPoint(x: c.x - r, y: c.y + r * 0.2))
        h.addArc(center: CGPoint(x: c.x - r * 0.5, y: c.y - r * 0.3), radius: r * 0.5, startAngle: .degrees(170), endAngle: .degrees(0), clockwise: false)
        h.addArc(center: CGPoint(x: c.x + r * 0.5, y: c.y - r * 0.3), radius: r * 0.5, startAngle: .degrees(180), endAngle: .degrees(10), clockwise: false)
        h.addCurve(to: CGPoint(x: c.x, y: c.y + r * 0.9), control1: CGPoint(x: c.x + r, y: c.y + r * 0.2), control2: CGPoint(x: c.x + r * 0.4, y: c.y + r * 0.5))
        ctx.fill(h, with: .color(on ? hex(0xff4a7a) : .white.opacity(0.2)))
    }
}
