// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// TOWER STACK (MiniGames.swift has the others). A floor swings to and fro above the tower; tap and it drops; what hangs over the floor
// below is cut off and falls away. PERFECT - right on it - keeps it whole, and three in a row grows it back a little. The higher it goes
// the further the sky goes too - day, sunset, night, space - with a cheer every ten floors.
//
// Made over for its feel (2026-10-21, his word: "手感太僵硬", too stiff): the floor eases round at each end of its swing instead of
// bouncing back; it hangs a little above the tower with a guide on the floor below showing where it will land, and a tap drops it -
// it falls, lands with a squash, the tower bounces under it and sways a little if it landed off-centre; the camera follows on a spring;
// and Bruce hops up onto each new floor.
//
// And again for 1.1 (his word: "手感太僵硬粗糙", stiff and rough). What was still wrong, and what was done:
//  - it moved in steps: the game is stepped 120 times a second and the floor was drawn where the last step left it, so on the screen
//    it went forward by one, two or three steps a frame. It is now drawn as far past the last step as real time is (StepClock.lead).
//  - it slid like a ruler. The floor now hangs from a crane's cable: it leans back as it sets off, swings forward as it slows and
//    turns, and comes in from off the screen at speed and settles, instead of appearing at the edge.
//  - its windows flickered as it moved (which were lit went by where the block was). Each floor now keeps its own.
//  - it was hard in the wrong way: PERFECT was 5 points wide at speed. It is wider now (7% of the floor, 9 points at least), and a
//    near miss is forgiven by half - GOOD - and keeps the combo.
//  - nothing was felt at the moment of landing: the tap of the Taptic Engine came late (Haptics, Audio.swift). It is immediate now;
//    a PERFECT also holds the game still for a twentieth of a second and the picture gives a little, and a dropped floor stretches
//    as it falls.

final class TowerStack: MiniModel {
    private(set) var phase = MiniPhase.ready, score = 0, round = 0
    private struct Floor { var x: CGFloat; var w: CGFloat; var landed: Double }
    private struct Bit { var r: CGRect; var vx: CGFloat; var vy: CGFloat; var spin: Double; var angle: Double; let k: Int }
    private var floors: [Floor] = []
    private var mx: CGFloat = 0, mv: CGFloat = 0, mw: CGFloat = 0, dir: CGFloat = 1                 // the floor swinging above
    private var tilt: CGFloat = 0, tiltV: CGFloat = 0, entering = false                             // how it hangs on its cable; coming in from off the screen
    private var lead: Double = 0, hold: Double = 0, punch: CGFloat = 0, punchV: CGFloat = 0         // real time past the last step; a PERFECT's held breath, and the picture giving under it
    private var falling: (x: CGFloat, w: CGFloat, drop: CGFloat, vy: CGFloat)?                     // the one dropped, on its way down
    private var t: Double = 0, clock = StepClock(), size: CGSize = .zero
    private var cam: CGFloat = 0, camV: CGFloat = 0, sway: Double = 0, swayV: Double = 0, bounce: CGFloat = 0, bounceV: CGFloat = 0
    private var perfects = 0, combo = 0, ripple: Double = -9, side: CGFloat = -1
    private var bx: CGFloat = 0, hopAt: Double = -9, landAt: Double = -9
    private var debris: [Bit] = []
    private let juice = Juice()
    static let h: CGFloat = 34, hover: CGFloat = 26
    var earned: Int { score / 2 + perfects + (score / 10) * 5 }
    var status: String? { phase != .playing ? nil : combo >= 2 ? String(format: T("PERFECT ×%d"), combo) : score > 0 ? String(format: T("%d FLOORS"), score) : nil }
    private var speed: CGFloat { min(520, 215 + CGFloat(score) * 9) }      // (harder, the website's numbers, his word 2026-12-07: a quicker swing, a narrower PERFECT, less forgiven)
    private func perfect(_ w: CGFloat) -> CGFloat { max(7, w * 0.055) }     // how near the middle is PERFECT
    private var widest: CGFloat { size.width * 0.6 }
    private var ground: CGFloat { size.height - 120 }
    func restart() { phase = .ready; score = 0; perfects = 0; combo = 0; debris = []; falling = nil; cam = 0; camV = 0; sway = 0; swayV = 0; bounce = 0; bounceV = 0; hold = 0; punch = 0; punchV = 0; round += 1; setUp(size) }
    private func setUp(_ sz: CGSize) {
        floors = [Floor(x: sz.width / 2, w: sz.width * 0.6, landed: -9)]; bx = sz.width / 2; side = -1; swing()
    }
    /// The next floor, as wide as the top one, coming in from one side (each from the other).
    private func swing() {
        mw = floors.last?.w ?? widest; side = -side
        mx = side < 0 ? -mw / 2 - 6 : size.width + mw / 2 + 6; dir = -side; mv = dir * speed * 3; entering = true      // from off the screen, fast: it settles to its pace as it comes over the tower
        tilt = -dir * 0.05; tiltV = 0
    }
    func press(_ p: CGPoint) {
        switch phase {
        case .ready: phase = .playing; Sound.shared.play(.go, volume: 0.5)
        case .playing: drop()
        case .over: break
        }
    }
    func drag(_ p: CGPoint) {}
    /// A tap: the swinging floor lets go.
    private func drop() {
        guard falling == nil, !entering else { return }                     // (not while it is still coming in from off the screen: a double tap, or a second thumb, dropped it beside the tower and ended the game)
        falling = (mx + mv * CGFloat(lead), mw, 0, 300); Haptics.tap(.light)      // (from where it is seen, not where the last step left it)
    }
    /// The dropped floor reaches the tower.
    private func land(_ x: CGFloat, _ w: CGFloat) {
        guard let top = floors.last else { return }
        var x = x, dx = x - top.x
        let landY = y(floors.count) + Self.h / 2, tol = perfect(top.w), good = abs(dx) > tol && abs(dx) <= tol * 1.8
        if good { x = top.x + dx * 0.5; dx = x - top.x }                    // a near miss: half of it is forgiven
        if !good && abs(dx) <= tol {                                                 // PERFECT: right on it, and it stays whole (three in a row grows it back a little)
            combo += 1; perfects += 1; ripple = t
            let grow: CGFloat = combo >= 3 ? 8 : 0
            floors.append(Floor(x: top.x, w: min(widest, top.w + grow), landed: t)); Sound.shared.play(.orb(min(7, combo))); Haptics.tap(.medium)
            juice.say(combo > 1 ? String(format: T("PERFECT ×%d"), combo) : T("PERFECT!"), at: CGPoint(x: size.width / 2, y: landY - 70), gold, size: 26)
            juice.burst(CGPoint(x: top.x - top.w / 2, y: landY), gold, n: 10, speed: 200, size: 3, star: true); juice.burst(CGPoint(x: top.x + top.w / 2, y: landY), gold, n: 10, speed: 200, size: 3, star: true)
            bounceV += 70; hold = 0.05; punchV += 0.5
        } else {
            let left = max(x - w / 2, top.x - top.w / 2), right = min(x + w / 2, top.x + top.w / 2)
            if right - left <= 2 {                                          // missed it altogether: the end
                phase = .over
                debris.append(Bit(r: CGRect(x: x - w / 2, y: y(floors.count), width: w, height: Self.h), vx: dx > 0 ? 70 : -70, vy: 0, spin: dx > 0 ? 2.5 : -2.5, angle: 0, k: floors.count))
                Sound.shared.play(.crash); Haptics.tap(.heavy); juice.kick(0.9); juice.flash(hex(0xff4a6a)); return
            }
            if good { juice.say(T("GOOD"), at: CGPoint(x: size.width / 2, y: landY - 64), .white, size: 20) } else { combo = 0 }
            let cut = dx > 0 ? CGRect(x: right, y: y(floors.count), width: x + w / 2 - right, height: Self.h) : CGRect(x: x - w / 2, y: y(floors.count), width: left - (x - w / 2), height: Self.h)
            debris.append(Bit(r: cut, vx: dx > 0 ? 60 : -60, vy: -40, spin: dx > 0 ? 3 : -3, angle: 0, k: floors.count))
            juice.burst(CGPoint(x: dx > 0 ? right : left, y: landY), .white.opacity(0.8), n: 10, speed: 160, size: 3); juice.kick(0.12)
            floors.append(Floor(x: (left + right) / 2, w: right - left, landed: t)); Sound.shared.play(.land, volume: 0.6); Haptics.tap(good ? .medium : .light)
            swayV += Double(dx / max(40, top.w)) * 0.06; bounceV += 110       // an off-centre landing rocks the tower a little
        }
        for s: CGFloat in [-1, 1] { juice.burst(CGPoint(x: floors.last!.x + s * floors.last!.w / 2, y: landY + Self.h / 2), .white.opacity(0.5), n: 5, speed: 90, size: 3.5, gravity: -40, life: 0.45) }      // dust off each end
        score += 1; hopAt = t
        juice.say("+1", at: CGPoint(x: floors.last!.x, y: landY - 20), .white, size: 16)
        if score % 10 == 0 {                                                // every ten floors: a cheer, and coins
            juice.say(String(format: T("%d FLOORS!"), score), at: CGPoint(x: size.width / 2, y: size.height * 0.3), hex(0xff6fae), size: 34)
            juice.burst(CGPoint(x: size.width / 2, y: size.height * 0.3), hex(0xff6fae), n: 40, speed: 380, size: 4, star: true); Sound.shared.play(.best, volume: 0.7)
        }
        swing()
    }
    /// Floor k's colour: round the rainbow, slowly, as it rises.
    static func tint(_ k: Int) -> Color { Color(hue: (0.58 + Double(k) * 0.027).truncatingRemainder(dividingBy: 1), saturation: 0.45, brightness: 0.78) }
    private func y(_ k: Int) -> CGFloat { ground - CGFloat(k + 1) * Self.h + cam }
    func step(_ now: Date, _ sz: CGSize) {
        if size == .zero || floors.isEmpty { size = sz; setUp(sz) }
        size = sz
        for _ in 0..<clock.steps(now) { tick(StepClock.dt) }
        lead = clock.lead
    }
    private func tick(_ dt: Double) {
        t += dt; juice.step(dt)
        let fdt = CGFloat(dt)
        if phase == .playing {
            #if DEBUG
            if MiniBot.on, falling == nil, let top = floors.last, abs(mx - top.x) < 5 + CGFloat(score % 4) * 6 { drop() }      // `-miniBot YES`: a fair hand, not a perfect one
            #endif
            if hold > 0 { hold -= dt }                                      // (a PERFECT: everything waits a moment)
            else if falling == nil {                                        // swinging: steady across the middle, easing round at each end
                let was = mv
                if entering { if mx > mw / 2 - 30 && mx < size.width - mw / 2 + 30 { entering = false } }
                else if mx > size.width - mw / 2 + 30 { dir = -1 } else if mx < mw / 2 - 30 { dir = 1 }
                if !entering { mv += (dir * speed - mv) * CGFloat(min(1, dt * 8)) }
                mx += mv * fdt
                // the cable: the floor hangs back when it speeds up and swings on when it slows, and comes to rest on a spring
                let lean = max(-0.075, min(0.075, -(mv - was) / fdt / 14000))
                tiltV += ((lean - tilt) * 110 - tiltV * 9) * fdt; tilt += tiltV * fdt
            }
        }
        if var f = falling {                                                // the drop: a quick fall onto the tower
            f.vy += 3600 * fdt; f.drop += f.vy * fdt
            if f.drop >= Self.hover { falling = nil; land(f.x, f.w) } else { falling = f }
        }
        let want = max(0, CGFloat(floors.count - 6) * Self.h)                // the camera, on a spring
        camV += ((want - cam) * 70 - camV * 15) * fdt; cam += camV * fdt
        swayV += (-sway * 55 - swayV * 6) * dt; sway += swayV * dt
        bounceV += (-bounce * 420 - bounceV * 20) * fdt; bounce += bounceV * fdt
        punchV += (-punch * 500 - punchV * 26) * fdt; punch += punchV * fdt
        if let top = floors.last { bx += (top.x - bx) * CGFloat(min(1, dt * 12)) }
        for i in debris.indices { debris[i].vy += 1700 * fdt; debris[i].r.origin.x += debris[i].vx * fdt; debris[i].r.origin.y += debris[i].vy * fdt; debris[i].angle += debris[i].spin * dt }
        debris.removeAll { $0.r.origin.y > size.height + 200 }
    }
    func draw(_ ctx: inout GraphicsContext, _ sz: CGSize, _ look: MiniLook, _ now: Date) {
        ctx.translateBy(x: juice.offset.width, y: juice.offset.height)
        if abs(punch) > 0.0005 {                                            // a PERFECT: the whole picture gives a little, about the top of the tower
            let c = CGPoint(x: sz.width / 2, y: min(sz.height * 0.6, y(floors.count - 1)))
            ctx.translateBy(x: c.x, y: c.y); ctx.scaleBy(x: 1 + punch * 0.5, y: 1 + punch * 0.5); ctx.translateBy(x: -c.x, y: -c.y)
        }
        look.drawBackdrop(&ctx, sz, shift: CGPoint(x: 0, y: min(240, cam * 0.15)))
        // the sky goes on as the tower does: sunset past 10 floors, night past 22, space past 35 (with stars)
        let height = Double(floors.count)
        let sunset = min(1, max(0, (height - 8) / 8)), night = min(1, max(0, (height - 20) / 8)), space = min(1, max(0, (height - 33) / 8))
        if sunset > 0 { ctx.fill(Path(CGRect(origin: .zero, size: sz)), with: .linearGradient(Gradient(colors: [hex(0xff7a3a).opacity(0.45 * sunset * (1 - night)), hex(0xff3a7a).opacity(0.25 * sunset * (1 - night))]), startPoint: .zero, endPoint: CGPoint(x: 0, y: sz.height))) }
        if night > 0 {
            ctx.fill(Path(CGRect(origin: .zero, size: sz)), with: .color(hex(0x0a1030).opacity(0.75 * night * (1 - space * 0.2))))
            var stars = Path(), big = Path()
            for k in 0..<70 {
                let hx = abs((k &* 7919) % 1000), hy = abs((k &* 104729) % 1000)
                let p = CGPoint(x: CGFloat(hx) / 1000 * sz.width, y: (CGFloat(hy) / 1000 * sz.height * 1.4 + cam * 0.05).truncatingRemainder(dividingBy: sz.height))
                if k % 9 == 0 { big.addEllipse(in: CGRect(x: p.x - 2.2, y: p.y - 2.2, width: 4.4, height: 4.4)) } else { stars.addEllipse(in: CGRect(x: p.x - 1.3, y: p.y - 1.3, width: 2.6, height: 2.6)) }
            }
            ctx.fill(stars, with: .color(.white.opacity(night * (0.55 + 0.25 * sin(t * 2))))); ctx.fill(big, with: .color(.white.opacity(night * (0.75 + 0.25 * sin(t * 1.3)))))
        }
        if space > 0 {
            ctx.fill(Path(CGRect(origin: .zero, size: sz)), with: .color(Color.black.opacity(0.6 * space)))
            let r = 70.0, c = CGPoint(x: sz.width * 0.8, y: sz.height * 0.18)      // the Earth, far below
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .radialGradient(Gradient(colors: [hex(0x7ab8ff).opacity(space), hex(0x1a4a9a).opacity(space)]), center: CGPoint(x: c.x - 20, y: c.y - 20), startRadius: 0, endRadius: r))
        }
        ctx.fill(Path(CGRect(x: 0, y: ground + cam, width: sz.width, height: 400)), with: .color(.black.opacity(0.55)))
        // the tower, rocking a little about its foot and bouncing under each landing
        var tower = ctx
        let foot = CGPoint(x: sz.width / 2, y: ground + cam), idle = sin(t * 1.3) * min(0.006, height * 0.00018)
        tower.translateBy(x: foot.x, y: foot.y); tower.rotate(by: .radians(sway + idle)); tower.translateBy(x: -foot.x, y: -foot.y)
        let n = floors.count
        for (k, f) in floors.enumerated() {
            let give = bounce * CGFloat(k) / CGFloat(max(1, n - 1)), fy = y(k) + give
            guard fy > -Self.h * 2, fy < sz.height + Self.h else { continue }
            let age = t - f.landed, sq = age < 0.28 ? CGFloat(0.16 * (1 - age / 0.28)) : 0      // just landed: squashed, and springing back
            let w = f.w * (1 + sq * 0.5), hh = (Self.h - 2) * (1 - sq)
            let r = CGRect(x: f.x - w / 2, y: fy + (Self.h - 2) - hh, width: w, height: hh)
            look.drawBlock(&tower, r, lit: age < 0.3 ? 1 : 0.8, tint: Self.tint(k), seed: k, plan: f.w)
            tower.fill(Path(roundedRect: CGRect(x: r.minX + 2, y: r.minY, width: r.width - 4, height: 5), cornerRadius: 2.5), with: .color(.white.opacity(0.22)))      // its top, catching the light
        }
        let topY = y(n - 1) + bounce
        if t - ripple < 0.5, let top = floors.last {                        // a PERFECT ripples out from the floor
            let e = (t - ripple) / 0.5, grow = CGFloat(e) * 40
            tower.stroke(Path(roundedRect: CGRect(x: top.x - top.w / 2 - grow, y: topY - grow * 0.4, width: top.w + grow * 2, height: Self.h + grow * 0.8), cornerRadius: 6), with: .color(gold.opacity(1 - e)), lineWidth: 3)
        }
        if !floors.isEmpty {                                                // him on top, hopping up onto each new floor
            let h = t - hopAt, lift: CGFloat = h < 0.32 ? CGFloat(sin(h / 0.32 * .pi)) * 30 : 0
            let land: CGFloat = h > 0.32 && h < 0.5 ? 0.14 * CGFloat(sin((h - 0.32) / 0.18 * .pi)) : 0
            look.drawBruce(&tower, at: CGPoint(x: bx, y: topY - 34 - lift), size: 46, run: phase == .over ? 0 : t * 6, trail: CGVector(dx: 0, dy: 1), squash: h < 0.32 ? -0.1 * CGFloat(sin(h / 0.32 * .pi)) : land)
        }
        if phase != .over, let top = floors.last {
            let hoverY = topY - Self.h - Self.hover
            if let f = falling {                                            // on its way down: stretched a little by the fall
                let k = min(1, f.drop / Self.hover), w = f.w * (1 - 0.05 * k), hh = (Self.h - 2) * (1 + 0.14 * k)
                look.drawBlock(&ctx, CGRect(x: f.x - w / 2, y: hoverY + f.drop - (hh - (Self.h - 2)), width: w, height: hh), lit: 1, tint: Self.tint(n), seed: n, plan: f.w)
            } else if phase == .playing || phase == .ready {
                let x = phase == .playing && hold <= 0 ? mx + mv * CGFloat(lead) : mx      // as far past the last step as real time is: it glides
                let left = max(x - mw / 2, top.x - top.w / 2), right = min(x + mw / 2, top.x + top.w / 2)      // where it would land: lit on the floor below
                let on = abs(x - top.x) <= perfect(top.w)
                if right > left { ctx.fill(Path(roundedRect: CGRect(x: left, y: topY - 3, width: right - left, height: 6), cornerRadius: 3), with: .color(on ? gold.opacity(0.95) : .white.opacity(0.45))) }
                // the crane's cable, and the floor hanging from it by two slings - leaning as it is hurried along and swinging as it slows
                let hook = CGPoint(x: x, y: hoverY - 22), up = CGPoint(x: x - sin(tilt) * 900, y: hoverY - 22 - cos(tilt) * 900)
                var cable = Path(); cable.move(to: up); cable.addLine(to: hook)
                ctx.stroke(cable, with: .color(.white.opacity(0.5)), lineWidth: 2)
                var c = ctx
                c.translateBy(x: hook.x, y: hook.y); c.rotate(by: .radians(-tilt)); c.translateBy(x: -hook.x, y: -hook.y)
                var slings = Path()
                for sgn: CGFloat in [-1, 1] { slings.move(to: hook); slings.addLine(to: CGPoint(x: x + sgn * mw * 0.36, y: hoverY)) }
                c.stroke(slings, with: .color(.white.opacity(0.5)), lineWidth: 1.5)
                c.fill(Path(ellipseIn: CGRect(x: hook.x - 3.5, y: hook.y - 3.5, width: 7, height: 7)), with: .color(gold))
                let r = CGRect(x: x - mw / 2, y: hoverY, width: mw, height: Self.h - 2)
                look.drawBlock(&c, r, tint: Self.tint(n), seed: n, plan: mw)
                c.stroke(Path(roundedRect: r, cornerRadius: 4), with: .color(on ? gold.opacity(0.9) : .white.opacity(0.35 + 0.25 * sin(t * 8))), lineWidth: on ? 2.5 : 1.5)
            }
        }
        for d in debris {                                                   // what was cut off, tumbling down
            var c = ctx; c.opacity = 0.9
            c.translateBy(x: d.r.midX, y: d.r.midY); c.rotate(by: .radians(d.angle))
            look.drawBlock(&c, CGRect(x: -d.r.width / 2, y: -d.r.height / 2, width: d.r.width, height: d.r.height), tint: Self.tint(d.k), seed: d.k)
        }
        juice.draw(&ctx, sz)
    }
}
