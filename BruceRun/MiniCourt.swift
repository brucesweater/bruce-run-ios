// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI
import CoreMotion
import simd

// POCKET COURT (MiniGames.swift has the others): his own App Store game (https://apps.apple.com/us/app/pocket-court/id6796332115),
// played the way it plays there (his wish, 2026-10-21: "玩法照抄 pocket court"). The phone is the court: tilt it and the ball rolls.
// Its Classic rules, as his app has them, but 50 seconds here (60 in his app, and here until 2026-12-07); one goal on the court at a time; each goal scores its points, and one reached within
// 2 seconds of the last chains a combo worth +1 for each link; and the special goals of its "Bruce Gao" court - small (+3), big, speed
// (5 s rolling faster), bonus (+3), multi (three at once), time (+3 s) and Gold Rush (8 s of everything doubled, and five gold tokens
// scattered, +2 each). The way he holds the phone when he starts is level. Where the phone has no motion sensor (the Simulator), or
// whenever a finger is dragged, the drag tilts the court instead.

final class PocketCourt: MiniModel {
    private(set) var phase = MiniPhase.ready, score = 0, round = 0
    enum Kind { case normal, small, big, speed, bonus, multi, time, rush, token }
    private struct Goal { var p: CGPoint; let kind: Kind; let born: Double; let r: CGFloat }
    private var goals: [Goal] = []
    private var ball = CGPoint.zero, v = CGVector.zero, spin: Double = 0, heading: Double = 0, r: CGFloat = 30
    private var court = CGRect.zero, size = CGSize.zero, t: Double = 0, clock = StepClock()
    private var timeLeft: Double = 50, combo = 0, comboLeft: Double = 0, speedLeft: Double = 0, rushLeft: Double = 0, hits = 0, spawned = 0, bumpAt: Double = -9
    private var trail: [CGPoint] = []
    private let motion = CMMotionManager(), juice = Juice()
    private var level: SIMD3<Double>?, from: CGPoint?, at: CGPoint?
    static let length: Double = 50, comboWindow: Double = 2, full: CGFloat = 1470, boosted: CGFloat = 2550      // (his app: 9.8 and 17 m/s² full tilt, at SpriteKit's 150 points a metre)
    var earned: Int { score / 2 }
    var status: String? { phase != .playing ? nil : rushLeft > 0 ? T("GOLD RUSH ×2") : speedLeft > 0 ? T("SPEED!") : combo >= 2 ? String(format: T("COMBO ×%d"), combo) : nil }
    deinit { motion.stopDeviceMotionUpdates() }
    func restart() {
        phase = .ready; score = 0; goals = []; timeLeft = Self.length; combo = 0; comboLeft = 0; speedLeft = 0; rushLeft = 0; hits = 0; spawned = 0; round += 1
        v = .zero; trail = []; ball = CGPoint(x: court.midX, y: court.midY)
    }
    func press(_ p: CGPoint) {
        if phase == .ready { start() }
        if from == nil { from = p; at = p }                                 // (every finger down is a press now: only the first begins a drag)
    }
    func drag(_ p: CGPoint) { at = p }
    func release() { from = nil; at = nil }
    private func start() {
        phase = .playing; Sound.shared.play(.go, volume: 0.5); Haptics.tap(.medium)
        level = nil                                                         // (the next reading is level: however he holds it)
        if motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive { motion.deviceMotionUpdateInterval = 1.0 / 60; motion.startDeviceMotionUpdates() }
        if court != .zero { spawn() }                                       // (else on the first step, once the court has a size)
    }
    /// The court: the screen below the score, inside a frame.
    private func layout(_ sz: CGSize) {
        court = CGRect(x: 16, y: 212, width: sz.width - 32, height: max(200, sz.height - 212 - 30))
        r = max(22, min(34, court.width * 0.075))
        if ball == .zero { ball = CGPoint(x: court.midX, y: court.midY) }
    }
    /// Which way the court is tilted: the drag if there is one, else the phone (against how it was held at the start), at most 1.
    private func tilt() -> CGVector {
        if let f = from, let a = at, hypot(a.x - f.x, a.y - f.y) > 10 {
            var d = CGVector(dx: (a.x - f.x) / 110, dy: (a.y - f.y) / 110); let l = hypot(d.dx, d.dy); if l > 1 { d.dx /= l; d.dy /= l }; return d
        }
        guard let g = motion.deviceMotion?.gravity else { return .zero }
        let raw = SIMD3<Double>(g.x, g.y, g.z)
        guard simd_length(raw) > 0.5 else { return .zero }
        if level == nil { level = simd_normalize(raw) }
        guard let lv = level, simd_dot(lv, SIMD3(0, 0, -1)) > -0.95 else { return .zero }      // (face down: no sensible level)
        let k = simd_quatd(from: lv, to: SIMD3(0, 0, -1)).act(simd_normalize(raw))      // turned so that the way he held it reads as flat
        var d = CGVector(dx: k.x, dy: -k.y); let l = hypot(d.dx, d.dy); if l > 1 { d.dx /= l; d.dy /= l }
        return d
    }
    func step(_ now: Date, _ sz: CGSize) {
        if size != sz { size = sz; layout(sz) }
        for _ in 0..<clock.steps(now) { tick(StepClock.dt) }
    }
    private func tick(_ dt: Double) {
        t += dt; juice.step(dt)
        guard phase == .playing else { if phase == .ready { ball.y = court.midY + CGFloat(sin(t * 2)) * 4 }; return }
        var g = tilt()
        #if DEBUG
        if MiniBot.on, let aim = goals.min(by: { hypot($0.p.x - ball.x, $0.p.y - ball.y) < hypot($1.p.x - ball.x, $1.p.y - ball.y) }) {      // `-miniBot YES`: rolls for the nearest goal, braking as it comes
            let d = CGVector(dx: aim.p.x - ball.x, dy: aim.p.y - ball.y), l = max(1, hypot(d.dx, d.dy))
            g = CGVector(dx: d.dx / l * 0.55 - v.dx * 0.0011, dy: d.dy / l * 0.55 - v.dy * 0.0011)
        }
        #endif
        let pull = speedLeft > 0 ? Self.boosted : Self.full, fdt = CGFloat(dt)
        v.dx += g.dx * pull * fdt; v.dy += g.dy * pull * fdt
        let damp = max(0, 1 - 0.4 * fdt); v.dx *= damp; v.dy *= damp     // (a basketball: his app's damping and bounce)
        ball.x += v.dx * fdt; ball.y += v.dy * fdt
        func wall(_ speed: CGFloat) { if speed > 160, t - bumpAt > 0.12 { bumpAt = t; Sound.shared.play(.land, volume: Float(min(0.6, speed / 1200))); Haptics.tap(speed > 600 ? .medium : .light) } }
        if ball.x < court.minX + r { ball.x = court.minX + r; if v.dx < 0 { wall(-v.dx); v.dx = -v.dx * 0.55; v.dy *= 0.9 } }
        if ball.x > court.maxX - r { ball.x = court.maxX - r; if v.dx > 0 { wall(v.dx); v.dx = -v.dx * 0.55; v.dy *= 0.9 } }
        if ball.y < court.minY + r { ball.y = court.minY + r; if v.dy < 0 { wall(-v.dy); v.dy = -v.dy * 0.55; v.dx *= 0.9 } }
        if ball.y > court.maxY - r { ball.y = court.maxY - r; if v.dy > 0 { wall(v.dy); v.dy = -v.dy * 0.55; v.dx *= 0.9 } }
        let sp = hypot(v.dx, v.dy); spin += Double(sp / r) * dt; if sp > 20 { heading = atan2(Double(v.dy), Double(v.dx)) }
        trail.append(ball); if trail.count > 10 { trail.removeFirst() }
        if comboLeft > 0 { comboLeft = max(0, comboLeft - dt); if comboLeft == 0 { combo = 0 } }
        speedLeft = max(0, speedLeft - dt)
        if rushLeft > 0 { rushLeft = max(0, rushLeft - dt); if rushLeft == 0 { goals.removeAll { $0.kind == .token } } }      // the tokens go with the rush
        timeLeft -= dt
        if timeLeft <= 0 {
            timeLeft = 0; phase = .over; motion.stopDeviceMotionUpdates(); Sound.shared.play(.powerEnd); Haptics.win()
            juice.say(T("TIME!"), at: CGPoint(x: size.width / 2, y: court.midY), .white, size: 44); return
        }
        if let k = goals.firstIndex(where: { hypot($0.p.x - ball.x, $0.p.y - ball.y) < $0.r * 0.7 + r * 0.35 && t - $0.born > 0.12 }) { collect(k) }
        if !goals.contains(where: { $0.kind != .token }) { spawn() }
    }
    private func collect(_ k: Int) {
        let goal = goals.remove(at: k)
        combo = comboLeft > 0 ? combo + 1 : 1; comboLeft = Self.comboWindow
        let points: Int = { switch goal.kind { case .small, .bonus: 3; case .token, .rush: 2; default: 1 } }()
        let award = (points + combo - 1) * (rushLeft > 0 ? 2 : 1)          // (the rush's own goal is not doubled: only what comes after it)
        score += award; hits += 1
        let c = Self.color(goal.kind)
        juice.burst(goal.p, c, n: 22, speed: 300, size: 4, gravity: 0, life: 0.55, star: goal.kind != .normal); juice.burst(goal.p, .white, n: 10, speed: 200, size: 3, gravity: 0, life: 0.4)
        juice.say("+\(award)", at: CGPoint(x: goal.p.x, y: goal.p.y - 24), c, size: award >= 5 ? 30 : 24)
        if combo >= 2 { juice.say(String(format: T("COMBO ×%d"), combo), at: CGPoint(x: size.width / 2, y: court.minY + 50), hex(0xff8a1a), size: 22 + CGFloat(min(combo, 8))) }
        Sound.shared.play(.orb(min(7, combo + 1))); Haptics.tap(goal.kind == .normal ? .light : .medium)
        switch goal.kind {
        case .speed: speedLeft = 5; juice.say(T("SPEED!"), at: CGPoint(x: size.width / 2, y: court.midY), hex(0xff8a26), size: 34); Sound.shared.play(.power)
        case .time: timeLeft += 3; juice.say("+3s", at: CGPoint(x: size.width / 2, y: court.minY + 20), hex(0x66f2a6), size: 32); Sound.shared.play(.power)
        case .rush:
            rushLeft = 8; juice.flash(gold); juice.say(T("GOLD RUSH!"), at: CGPoint(x: size.width / 2, y: court.midY), gold, size: 38); Sound.shared.play(.best, volume: 0.7)
            for _ in 0..<5 { if let p = place(radius: base * 0.58) { goals.append(Goal(p: p, kind: .token, born: t, r: base * 0.58)) } }
        default: break
        }
    }
    private var base: CGFloat { min(court.width, court.height) * 0.104 }      // (harder, the website's numbers, his word 2026-12-07: 50 seconds, not 60, and smaller goals - 12% before)
    /// The next goal (three for a multi): plain ones to begin with, then a special more often than not, as on his app's Bruce Gao court.
    private func spawn() {
        spawned += 1
        let kind: Kind
        if spawned <= 3 || Double.random(in: 0...1) > 0.62 { kind = .normal }
        else {
            let pool: [(Kind, Double)] = [(.small, 0.20), (.big, 0.20), (.speed, 0.25), (.bonus, 0.18), (.multi, 0.18), (.time, 0.10), (.rush, rushLeft > 0 ? 0 : 0.14)]
            var u = Double.random(in: 0..<pool.reduce(0) { $0 + $1.1 }); var pick = Kind.normal
            for (k, w) in pool { if u < w { pick = k; break }; u -= w }
            kind = pick
        }
        let scale: CGFloat = { switch kind { case .small: 0.62; case .big: 1.3; case .multi: 0.85; case .rush: 1.15; default: 1 } }()
        for _ in 0..<(kind == .multi ? 3 : 1) { if let p = place(radius: base * scale) { goals.append(Goal(p: p, kind: kind, born: t, r: base * scale)) } }
        if goals.isEmpty, court != .zero { goals.append(Goal(p: CGPoint(x: court.midX, y: court.minY + base * 1.5), kind: .normal, born: t, r: base)) }
    }
    /// Somewhere on the court the ball can reach, away from the ball and from the other goals.
    private func place(radius gr: CGFloat) -> CGPoint? {
        let inset = max(r + 8, gr * 0.6)
        guard court.width > inset * 2 + 1, court.height > inset * 2 + 1 else { return nil }
        var best: CGPoint?, bestGap: CGFloat = -1
        for _ in 0..<40 {
            let p = CGPoint(x: CGFloat.random(in: court.minX + inset...court.maxX - inset), y: CGFloat.random(in: court.minY + inset...court.maxY - inset))
            let gap = min(hypot(p.x - ball.x, p.y - ball.y) / 2.6, goals.map { hypot($0.p.x - p.x, $0.p.y - p.y) / 2 }.min() ?? .infinity)
            if gap >= gr { return p }
            if gap > bestGap { bestGap = gap; best = p }
        }
        return best
    }
    static func color(_ k: Kind) -> Color {
        switch k {
        case .small: hex(0xff6b6b); case .big: hex(0x8ce6ff); case .speed: hex(0xff8c26); case .bonus: hex(0xffb84d); case .multi: hex(0xbfa6ff)
        case .time: hex(0x66f2a6); case .rush: hex(0xffd647); case .token: hex(0xffe073); case .normal: hex(0xff7a2e)
        }
    }
    private static func badge(_ k: Kind) -> String? {
        switch k { case .small, .bonus: "+3"; case .speed: "»»"; case .time: "+3s"; case .rush: "★"; case .token: "+2"; case .big: "BIG"; default: nil }
    }

    // MARK: Drawing

    private var floorImage: (size: CGSize, img: UIImage)?
    /// The court's floor, painted once: maple boards, the lines of a court, and BRUCE in the centre circle.
    private func floor(_ s: CGSize) -> UIImage {
        if let f = floorImage, f.size == s { return f.img }
        let img = UIGraphicsImageRenderer(size: s).image { c in
            let g = c.cgContext, w = s.width, h = s.height
            g.setFillColor(UIColor(hex: 0xc98d52).cgColor); g.fill(CGRect(origin: .zero, size: s))
            var x: CGFloat = 0, k = 0
            while x < w {                                                   // the boards
                let bw: CGFloat = 26 + CGFloat((k * 7) % 3) * 4
                g.setFillColor(UIColor(hex: [0xd29a5e, 0xc4874c, 0xcd9356, 0xbf8248][k % 4]).cgColor); g.fill(CGRect(x: x, y: 0, width: bw, height: h))
                g.setFillColor(UIColor(white: 0, alpha: 0.12).cgColor); g.fill(CGRect(x: x + bw - 1, y: 0, width: 1, height: h))
                var y = CGFloat((k * 53) % 90); while y < h { g.fill(CGRect(x: x, y: y, width: bw, height: 1)); y += 120 + CGFloat((k * 31) % 60) }
                x += bw; k += 1
            }
            let line = UIColor(white: 1, alpha: 0.85).cgColor
            g.setStrokeColor(line); g.setLineWidth(3)
            g.stroke(CGRect(x: 6, y: 6, width: w - 12, height: h - 12))
            g.move(to: CGPoint(x: 6, y: h / 2)); g.addLine(to: CGPoint(x: w - 6, y: h / 2)); g.strokePath()
            let cr = w * 0.17; g.strokeEllipse(in: CGRect(x: w / 2 - cr, y: h / 2 - cr, width: cr * 2, height: cr * 2))
            for top in [true, false] {                                      // each end: the key, its circle, the three-point arc
                let kw = w * 0.36, kh = h * 0.2, y0: CGFloat = top ? 6 : h - 6 - kh
                g.setFillColor(UIColor(hex: 0xb4442a, alpha: 0.55).cgColor); g.fill(CGRect(x: w / 2 - kw / 2, y: y0, width: kw, height: kh)); g.stroke(CGRect(x: w / 2 - kw / 2, y: y0, width: kw, height: kh))
                let fc = CGPoint(x: w / 2, y: top ? 6 + kh : h - 6 - kh); g.strokeEllipse(in: CGRect(x: fc.x - kw / 2, y: fc.y - kw / 2, width: kw, height: kw))
                let arc = UIBezierPath(arcCenter: CGPoint(x: w / 2, y: top ? 6 : h - 6), radius: w * 0.42, startAngle: top ? 0 : .pi, endAngle: top ? .pi : 2 * .pi, clockwise: true)
                g.addPath(arc.cgPath); g.strokePath()
            }
            let word = NSAttributedString(string: "BRUCE", attributes: [.font: UIFont.systemFont(ofSize: cr * 0.42, weight: .black), .foregroundColor: UIColor(white: 1, alpha: 0.5)])
            let ws = word.size(); word.draw(at: CGPoint(x: w / 2 - ws.width / 2, y: h / 2 - ws.height / 2))
            g.setFillColor(UIColor(white: 0, alpha: 0.1).cgColor); g.fill(CGRect(origin: .zero, size: s))
        }
        floorImage = (s, img); return img
    }
    func draw(_ ctx: inout GraphicsContext, _ sz: CGSize, _ look: MiniLook, _ now: Date) {
        if size != sz { size = sz; layout(sz) }
        ctx.translateBy(x: juice.offset.width, y: juice.offset.height)
        look.drawBackdrop(&ctx, sz, shift: CGPoint(x: sz.width * 0.1, y: 0), dim: 1.3)
        let frame = court.insetBy(dx: -8, dy: -8)
        ctx.fill(Path(roundedRect: frame.offsetBy(dx: 0, dy: 8), cornerRadius: 22), with: .color(.black.opacity(0.45)))
        ctx.fill(Path(roundedRect: frame, cornerRadius: 22), with: .linearGradient(Gradient(colors: [hex(0xffe08a), gold, hex(0xb07a1a)]), startPoint: CGPoint(x: frame.minX, y: frame.minY), endPoint: CGPoint(x: frame.maxX, y: frame.maxY)))
        var inner = ctx; inner.clip(to: Path(roundedRect: court, cornerRadius: 14))
        inner.draw(Image(uiImage: floor(court.size)), in: court)
        if rushLeft > 0 { inner.fill(Path(court), with: .color(gold.opacity(0.16 + 0.06 * sin(t * 8)))) }
        if speedLeft > 0 { inner.fill(Path(court), with: .color(hex(0xff8c26).opacity(0.1))) }
        for g in goals {                                                    // the goals: a glow, a rim, a dark mouth, its badge; each pops up
            let age = t - g.born, pop = age < 0.25 ? CGFloat(1 + 0.25 * sin(age / 0.25 * .pi)) * CGFloat(min(1, age / 0.12)) : 1
            let rr = g.r * pop, c = Self.color(g.kind), p = g.p
            inner.fill(Path(ellipseIn: CGRect(x: p.x - rr * 1.5, y: p.y - rr * 1.5, width: rr * 3, height: rr * 3)), with: .radialGradient(Gradient(colors: [c.opacity(0.5), .clear]), center: p, startRadius: rr * 0.6, endRadius: rr * 1.5))
            inner.fill(Path(ellipseIn: CGRect(x: p.x - rr, y: p.y - rr, width: rr * 2, height: rr * 2)), with: .radialGradient(Gradient(colors: [Color.black.opacity(0.75), Color.black.opacity(0.35)]), center: p, startRadius: 0, endRadius: rr))
            inner.stroke(Path(ellipseIn: CGRect(x: p.x - rr, y: p.y - rr, width: rr * 2, height: rr * 2)), with: .color(c), lineWidth: max(4, rr * 0.16))
            inner.stroke(Path(ellipseIn: CGRect(x: p.x - rr * 0.78, y: p.y - rr * 0.78, width: rr * 1.56, height: rr * 1.56)), with: .color(.white.opacity(0.25 + 0.2 * sin(t * 5 + Double(p.x)))), lineWidth: 1.5)
            if let b = Self.badge(g.kind) { inner.draw(Text(b).font(.system(size: rr * 0.55, weight: .black, design: .rounded)).foregroundColor(.white), at: p) }
        }
        if hypot(v.dx, v.dy) > 500 || speedLeft > 0 {                       // a streak behind a fast ball
            for (k, q) in trail.enumerated() { let a = Double(k) / Double(max(1, trail.count)); let rr = r * CGFloat(0.4 + 0.5 * a)
                inner.fill(Path(ellipseIn: CGRect(x: q.x - rr, y: q.y - rr, width: rr * 2, height: rr * 2)), with: .color((speedLeft > 0 ? hex(0xff8c26) : Color.white).opacity(0.18 * a))) }
        }
        inner.fill(Path(ellipseIn: CGRect(x: ball.x - r * 0.95 + 5, y: ball.y - r * 0.8 + 9, width: r * 1.9, height: r * 1.6)), with: .color(.black.opacity(0.35)))      // its shadow
        drawBall(&inner, ball, r)
        if phase == .playing { miniTimer(&ctx, sz, left: timeLeft, of: Self.length, y: 160, t: t) }
        if comboLeft > 0 {                                                  // the combo's 2 seconds, draining
            let w = sz.width * 0.4 * CGFloat(comboLeft / Self.comboWindow)
            ctx.fill(Path(roundedRect: CGRect(x: sz.width / 2 - w / 2, y: 197, width: w, height: 5), cornerRadius: 2.5), with: .color(hex(0xff8a1a)))
        }
        if let f = from, let a = at, hypot(a.x - f.x, a.y - f.y) > 10 {     // the drag's stick
            ctx.stroke(Path(ellipseIn: CGRect(x: f.x - 46, y: f.y - 46, width: 92, height: 92)), with: .color(.white.opacity(0.4)), lineWidth: 2)
            let d = CGVector(dx: a.x - f.x, dy: a.y - f.y), l = max(1, hypot(d.dx, d.dy)), k = min(l, 46) / l
            ctx.fill(Path(ellipseIn: CGRect(x: f.x + d.dx * k - 18, y: f.y + d.dy * k - 18, width: 36, height: 36)), with: .color(.white.opacity(0.55)))
        }
        juice.draw(&ctx, sz)
    }
    /// A basketball seen from above, its seams turning as it rolls.
    private func drawBall(_ ctx: inout GraphicsContext, _ p: CGPoint, _ r: CGFloat) {
        let disc = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
        ctx.fill(disc, with: .radialGradient(Gradient(colors: [hex(0xffa25a), hex(0xe8661e), hex(0x9a3a0a)]), center: CGPoint(x: p.x - r * 0.35, y: p.y - r * 0.4), startRadius: 0, endRadius: r * 1.5))
        var c = ctx; c.clip(to: disc); c.translateBy(x: p.x, y: p.y); c.rotate(by: .radians(heading))
        let roll = CGFloat(spin.truncatingRemainder(dividingBy: 2 * .pi) / (2 * .pi)) * r * 4      // the seams slide across as it turns
        var seams = Path()
        for k in -2...2 { let x = CGFloat(k) * r * 2 + roll.truncatingRemainder(dividingBy: r * 2)
            seams.move(to: CGPoint(x: x, y: -r)); seams.addQuadCurve(to: CGPoint(x: x, y: r), control: CGPoint(x: x + r * 0.6, y: 0)) }
        seams.move(to: CGPoint(x: -r, y: 0)); seams.addLine(to: CGPoint(x: r, y: 0))
        c.stroke(seams, with: .color(hex(0x2a1206).opacity(0.85)), lineWidth: max(1.5, r * 0.07))
        ctx.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.55, y: p.y - r * 0.62, width: r * 0.5, height: r * 0.32)), with: .color(.white.opacity(0.3)))      // the shine, which does not turn
        ctx.stroke(disc, with: .color(hex(0x5a2008).opacity(0.6)), lineWidth: 1.5)
    }
}
