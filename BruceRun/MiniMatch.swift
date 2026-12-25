// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// PHOTO MATCH (MiniGames.swift has the others; his wish, 2026-10-21: "then you design the other one"). The photos of his life, face down:
// flip two, and if they are the same photo they stay up. Only the photos the player has unlocked are dealt (the locked ones stay a
// surprise for the gallery). It is against the clock - 40 seconds to begin with (45 until 2026-12-07), each pair found gives 1 s back and a cleared board 4 s, a wrong pair costs 1 s -
// and the boards grow: 12 cards, then 16, then 20 for as long as he lasts. Each board is shown face up for a moment first. Pairs found
// one after another (no miss between) score double from the third on.

final class PhotoMatch: MiniModel {
    private(set) var phase = MiniPhase.ready, score = 0, round = 0
    private struct Card { let photo: Int; var up: Double = 0; var want: Double = 0; var matched = false; var matchedAt: Double = -9; var shakeAt: Double = -9 }
    private var cards: [Card] = [], cols = 3, rows = 4, board = 0, open: [Int] = [], checkAt: Double = .infinity, backAt: Double = .infinity, dealAt: Double = .infinity, previewUntil: Double = 0
    private var previewing = false, timeLeft: Double = 40, streak = 0, pairs = 0, t: Double = 0, clock = StepClock(), size = CGSize.zero, clearedAt: Double = -9
    private let owned: [Int] = (0..<Gallery.regular).filter { Shop.ownsPhoto($0) }
    private var pics: [Int: UIImage] = [:]
    private let juice = Juice()
    static let start: Double = 40      // (harder, the website's numbers, his word 2026-12-07: less time, a shorter look, less time back, a second lost for a wrong pair)
    var earned: Int { score }
    var status: String? { phase != .playing ? nil : streak >= 3 ? String(format: T("STREAK ×%d"), streak) : String(format: T("BOARD %d"), board + 1) }
    init() { deal(0) }
    func restart() { phase = .ready; score = 0; timeLeft = Self.start; streak = 0; pairs = 0; round += 1; checkAt = .infinity; backAt = .infinity; dealAt = .infinity; deal(0) }
    /// A new board: the next size, the photos picked from his and shuffled, and loaded off the main thread.
    private func deal(_ n: Int) {
        board = n; (cols, rows) = n == 0 ? (3, 4) : n == 1 ? (4, 4) : (4, 5)
        let need = cols * rows / 2
        var pool = owned.shuffled(); while pool.count < need { pool += owned.isEmpty ? [0] : owned.shuffled() }
        let pick = Array(pool.prefix(need))
        cards = (pick + pick).shuffled().map { Card(photo: $0) }; open = []
        if phase == .playing { preview() }
        let missing = pick.filter { pics[$0] == nil }
        if !missing.isEmpty {
            Task.detached(priority: .userInitiated) { [weak self] in
                for i in missing { if let img = Gallery.thumb(i, longest: 360) { await MainActor.run { self?.pics[i] = img } } }
            }
        }
    }
    /// The board face up for a moment, to be remembered.
    private func preview() {
        let k = board == 0 ? 1.2 : board == 1 ? 1.5 : 1.8
        previewUntil = t + k; previewing = true; for i in cards.indices { cards[i].want = 1 }
    }
    func press(_ p: CGPoint) {
        switch phase {
        case .ready: phase = .playing; Sound.shared.play(.go, volume: 0.5); preview()
        case .playing: flip(at: p)
        case .over: break
        }
    }
    func drag(_ p: CGPoint) {}
    /// A tap turns the card under it - at once, always (1.1: "too stiff"). Until then a third card could not be touched while two were
    /// up: 0.28 s till they were compared and, when they were not a pair, 0.55 s more till they went back - most of a second in which
    /// taps did nothing. Now a tap on another card settles the two that are up there and then (a pair is scored, two that are not go
    /// straight back down) and turns the new one. A tap between two cards counts for the nearer (the gaps are part of the cards).
    private func flip(at p: CGPoint) {
        guard t >= previewUntil, dealAt == .infinity, let i = cards.indices.first(where: { rect($0).insetBy(dx: -5, dy: -5).contains(p) }), !cards[i].matched, !open.contains(i) else { return }
        if open.count == 2 {                                                // two are up: settled now, not waited for
            if checkAt != .infinity { checkAt = .infinity; settle() }
            if backAt != .infinity { backAt = .infinity; for k in open { cards[k].want = 0 }; open = [] }
            guard dealAt == .infinity, !cards[i].matched else { return }    // (that was the last pair: the board is cleared)
        }
        guard cards[i].want == 0 else { return }
        cards[i].want = 1; open.append(i); Sound.shared.play(.tap, volume: 0.6); Haptics.tap(.light)
        if open.count == 2 { checkAt = t + 0.22 }
    }
    // MARK: Layout
    private var area: CGRect { CGRect(x: 16, y: 214, width: size.width - 32, height: max(100, size.height - 214 - 30)) }
    private var cardSize: CGSize {
        let gap: CGFloat = 10, a = area
        let w = min((a.width - gap * CGFloat(cols - 1)) / CGFloat(cols), (a.height - gap * CGFloat(rows - 1)) / CGFloat(rows) * 0.75)
        return CGSize(width: w, height: w / 0.75)
    }
    private func rect(_ i: Int) -> CGRect {
        let c = cardSize, gap: CGFloat = 10, a = area
        let gw = c.width * CGFloat(cols) + gap * CGFloat(cols - 1), gh = c.height * CGFloat(rows) + gap * CGFloat(rows - 1)
        let x0 = a.midX - gw / 2, y0 = a.midY - gh / 2
        return CGRect(x: x0 + CGFloat(i % cols) * (c.width + gap), y: y0 + CGFloat(i / cols) * (c.height + gap), width: c.width, height: c.height)
    }
    // MARK: Play
    func step(_ now: Date, _ sz: CGSize) {
        size = sz
        for _ in 0..<clock.steps(now) { tick(StepClock.dt) }
    }
    private func tick(_ dt: Double) {
        t += dt; juice.step(dt)
        for i in cards.indices where cards[i].up != cards[i].want {         // turning over
            let d = cards[i].want - cards[i].up; cards[i].up += max(-dt * 8, min(dt * 8, d))      // (an eighth of a second since 1.1: it was a fifth)
        }
        guard phase == .playing else { return }
        #if DEBUG
        if MiniBot.on, t >= previewUntil, open.isEmpty, dealAt == .infinity, Int(t * 10) % 6 == 0 {      // `-miniBot YES`: remembers well, not perfectly
            let left = cards.indices.filter { !cards[$0].matched }
            if let a = left.first { let b = Int.random(in: 0..<4) == 0 ? left.randomElement()! : left.first { $0 != a && cards[$0].photo == cards[a].photo } ?? a
                flip(at: CGPoint(x: rect(a).midX, y: rect(a).midY)); if b != a { flip(at: CGPoint(x: rect(b).midX, y: rect(b).midY)) } }
        }
        #endif
        if previewing, t >= previewUntil { previewing = false; for i in cards.indices where !cards[i].matched { cards[i].want = 0 } }      // the look is over: face down
        if t >= previewUntil, dealAt == .infinity { timeLeft -= dt }
        if timeLeft <= 0 { timeLeft = 0; phase = .over; Sound.shared.play(.powerEnd); Haptics.win(); for i in cards.indices { cards[i].want = 1 }; return }
        if t >= checkAt, open.count == 2 { checkAt = .infinity; settle() }
        if t >= backAt { backAt = .infinity; for i in open { cards[i].want = 0 }; open = [] }
        if t >= dealAt { dealAt = .infinity; deal(board + 1) }
    }
    /// The two cards that are up, compared: a pair stays up and scores, two that are not shake and go back down.
    private func settle() {
        do {
            let a = open[0], b = open[1]
            if cards[a].photo == cards[b].photo {                           // a pair
                cards[a].matched = true; cards[b].matched = true; cards[a].matchedAt = t; cards[b].matchedAt = t; open = []
                streak += 1; pairs += 1; let pts = streak >= 3 ? 2 : 1; score += pts; timeLeft += 1.0
                let ra = rect(a), rb = rect(b), mid = CGPoint(x: (ra.midX + rb.midX) / 2, y: (ra.midY + rb.midY) / 2)
                for r in [ra, rb] { juice.burst(CGPoint(x: r.midX, y: r.midY), gold, n: 14, speed: 240, size: 3.5, gravity: 0, life: 0.5, star: true) }
                juice.say(streak >= 3 ? "+\(pts)  ×\(streak)" : "+\(pts)", at: mid, gold, size: streak >= 3 ? 28 : 24)
                Sound.shared.play(.orb(min(7, streak))); Haptics.tap(.medium)
                if cards.allSatisfy({ $0.matched }) {                       // the board cleared: a bonus, time, and the next
                    score += 3; timeLeft += 4; clearedAt = t; dealAt = t + 1.0
                    juice.say(T("BOARD CLEAR!"), at: CGPoint(x: size.width / 2, y: area.midY), hex(0x7dff9a), size: 36); juice.flash(hex(0x7dff9a))
                    juice.burst(CGPoint(x: size.width / 2, y: area.midY), hex(0x7dff9a), n: 50, speed: 420, size: 4.5, star: true); Sound.shared.play(.best, volume: 0.7); Haptics.win()
                }
            } else {                                                        // not a pair: a shake, and back down
                streak = 0; cards[a].shakeAt = t; cards[b].shakeAt = t; backAt = t + 0.55
                timeLeft = max(0, timeLeft - 1); do { let rb = rect(b); juice.say("-1s", at: CGPoint(x: rb.midX, y: rb.minY - 6), hex(0xff8a8a), size: 18) }
                Sound.shared.play(.land, volume: 0.5); Haptics.tap(.light)
            }
        }
    }
    // MARK: Drawing
    func draw(_ ctx: inout GraphicsContext, _ sz: CGSize, _ look: MiniLook, _ now: Date) {
        size = sz
        ctx.translateBy(x: juice.offset.width, y: juice.offset.height)
        look.drawBackdrop(&ctx, sz, shift: CGPoint(x: sz.width * 0.15, y: 0), dim: 1.4)
        if phase == .playing { miniTimer(&ctx, sz, left: timeLeft, of: Self.start, y: 160, t: t) }
        if previewing, phase == .playing { ctx.draw(Text(T("REMEMBER THEM!")).font(.system(size: 15, weight: .black, design: .rounded)).foregroundColor(hex(0x7dff9a)), at: CGPoint(x: sz.width / 2, y: 202)) }
        for i in cards.indices { drawCard(&ctx, i, look) }
        juice.draw(&ctx, sz)
    }
    private func drawCard(_ ctx: inout GraphicsContext, _ i: Int, _ look: MiniLook) {
        let c = cards[i], r = rect(i)
        let shake = t - c.shakeAt < 0.35 ? CGFloat(sin((t - c.shakeAt) * 60)) * 6 * CGFloat(1 - (t - c.shakeAt) / 0.35) : 0
        let squeeze = CGFloat(abs(cos(c.up * .pi)))                          // turning over: thin at the middle of the turn
        let since = t - c.matchedAt, pop: CGFloat = c.matched && since < 0.3 ? 1 + 0.08 * CGFloat(sin(since / 0.3 * .pi)) : 1
        let w = r.width * max(0.02, squeeze) * pop, h = r.height * pop
        let box = CGRect(x: r.midX - w / 2 + shake, y: r.midY - h / 2, width: w, height: h), shape = Path(roundedRect: box, cornerRadius: 10)
        var g = ctx
        if c.matched && since > 0.6 { g.opacity = 0.55 }                     // found ones stay up, quieter
        g.fill(Path(roundedRect: box.offsetBy(dx: 0, dy: 4), cornerRadius: 10), with: .color(.black.opacity(0.35)))
        if c.up > 0.5 {                                                     // the photo
            g.fill(shape, with: .color(.white))
            let inner = box.insetBy(dx: 4 * squeeze, dy: 4)
            if let img = pics[c.photo] {
                var p = g; p.clip(to: Path(roundedRect: inner, cornerRadius: 7))
                let s = max((r.width * pop - 8) / img.size.width, inner.height / img.size.height)      // (filling the card, cropped; squeezed as it turns)
                let iw = img.size.width * s * squeeze, ih = img.size.height * s
                p.draw(Image(uiImage: img), in: CGRect(x: inner.midX - iw / 2, y: inner.midY - ih / 2, width: iw, height: ih))
            } else { g.fill(Path(roundedRect: inner, cornerRadius: 7), with: .color(Color(white: 0.85))) }
            if c.matched { g.stroke(shape, with: .color(gold), lineWidth: 3) }
        } else {                                                            // its back: Bruce Run's colours and a B
            g.fill(shape, with: .linearGradient(Gradient(colors: [hex(0x8a5cff), hex(0xff6fae)]), startPoint: CGPoint(x: box.minX, y: box.minY), endPoint: CGPoint(x: box.maxX, y: box.maxY)))
            g.stroke(Path(roundedRect: box.insetBy(dx: 5 * squeeze, dy: 5), cornerRadius: 7), with: .color(.white.opacity(0.35)), lineWidth: 1.5)
            if squeeze > 0.3 { g.draw(Text("B").font(.system(size: min(r.width, r.height) * 0.42 * squeeze, weight: .black, design: .rounded)).foregroundColor(.white.opacity(0.9)), at: CGPoint(x: box.midX, y: box.midY)) }
        }
        g.stroke(shape, with: .color(.white.opacity(0.25)), lineWidth: 1)
    }
}
