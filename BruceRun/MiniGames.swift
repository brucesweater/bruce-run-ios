// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// Five small games beside Bruce Run (his wish, 2026-10-19: "played completely differently, simple but fun"; two more 2026-10-21). Each is
// played as him in the outfit he has on, in the city he has picked (its postcard behind, its colours on everything), and each pays its
// coins into the wallet:
//   SKY HOP - tap to fly up through the gaps between his city's towers; coins in the gaps, CLEAN for the very middle (a streak of them
//     counts double), now and then a shield bubble that saves him once;
//   PAPARAZZI - snap him in the windows before he hides, never his bodyguard (MiniSnap.swift; it took COIN CATCH's place 2026-10-22);
//   TOWER STACK - a floor swings to and fro; tap to drop it on the one below; what hangs over is cut off. PERFECT keeps it whole
//     (MiniStack.swift);
//   POCKET COURT - his own App Store game, played as it is there: tilt the phone to roll the ball into the goals for 50 seconds, goals
//     in quick succession chain a combo, and the special goals do what they do in his app (MiniCourt.swift);
//   PHOTO MATCH - flip the cards and find the pairs among the photos of his life he has unlocked, against the clock (MiniMatch.swift).
// Each has three medals (bronze, silver, gold): the first time one is won it pays a bonus. Bruce Run is still the game: these open
// from MINI GAMES on the menu (MiniGamesPage).
//
// How they are drawn, for smoothness (2026-10-21, "make them a lot a lot smoother"): one Canvas a frame, drawn on the GPU
// (drawingGroup); the game moves on a fixed clock of 1/120 s steps (StepClock), so a slow frame is caught up rather than slowing the
// game; the score and the words over it are a separate, slower view, not rebuilt every frame; and the city behind is hardly drawn
// while one is on screen (Game.miniPlaying).

enum MiniGame: Int, CaseIterable, Identifiable {
    case skyHop = 0, paparazzi = 5, towerStack = 2, pocketCourt = 3, photoMatch = 4      // (1 was COIN CATCH, taken out 2026-10-22: its best and medals stay under its number, unused)
    var id: Int { rawValue }
    var name: String { switch self { case .skyHop: "SKY HOP"; case .paparazzi: "PAPARAZZI"; case .towerStack: "TOWER STACK"; case .pocketCourt: "POCKET COURT"; case .photoMatch: "PHOTO MATCH" } }
    var icon: String { switch self { case .skyHop: "bird.fill"; case .paparazzi: "camera.fill"; case .towerStack: "building.2.fill"; case .pocketCourt: "basketball.fill"; case .photoMatch: "rectangle.on.rectangle.angled" } }
    var blurb: String {
        switch self {
        case .skyHop: "Tap to fly between the towers of your city."
        case .paparazzi: "Bruce is in town! Snap his photo in the windows before he hides - but not his bodyguard."
        case .towerStack: "Tap to drop each floor. Stack your city sky-high."
        case .pocketCourt: "Tilt your phone to roll the ball into the goals. 50 seconds - chain them for combos."
        case .photoMatch: "Flip the cards to find the pairs among the photos of Bruce's life."
        }
    }
    var how: String { switch self { case .skyHop: "TAP TO FLY"; case .paparazzi: "TAP TO SNAP"; case .towerStack: "TAP TO DROP"; case .pocketCourt: "TILT TO ROLL"; case .photoMatch: "TAP TO FLIP" } }
    var tip: String {
        switch self {
        case .skyHop: "Fly through the middle of a gap for a CLEAN bonus."
        case .paparazzi: "Snaps in a row build a combo. A golden Bruce is worth 5. Snap the bodyguard and you lose a heart."
        case .towerStack: "Line it up exactly for a PERFECT - three in a row grows the floor back."
        case .pocketCourt: "Hold your phone however you like: that is level. Goals within 2 seconds of each other chain a combo."
        case .photoMatch: "Every pair adds time. Clear the board for a bonus - the boards get bigger."
        }
    }
    var colors: [UInt32] { switch self { case .skyHop: [0x7df9ff, 0x3a6aff]; case .paparazzi: [0xffd23f, 0xff4a6a]; case .towerStack: [0xff6fae, 0x8a5cff]; case .pocketCourt: [0xffa04a, 0xd8461a]; case .photoMatch: [0x7dff9a, 0x1aa8a0] } }
    var best: Int { get { UserDefaults.standard.integer(forKey: "mini.best.\(rawValue)") } nonmutating set { UserDefaults.standard.set(newValue, forKey: "mini.best.\(rawValue)") } }
    /// The scores for bronze, silver and gold.
    var medals: [Int] { switch self { case .skyHop: [10, 25, 50]; case .paparazzi: [15, 35, 60]; case .towerStack: [15, 30, 50]; case .pocketCourt: [20, 45, 80]; case .photoMatch: [12, 25, 45] } }
    /// How many of its medals he has won (0-3).
    var medalsWon: Int { get { UserDefaults.standard.integer(forKey: "mini.medals.\(rawValue)") } nonmutating set { UserDefaults.standard.set(newValue, forKey: "mini.medals.\(rawValue)") } }
    /// Today's challenge that asks for a score in it.
    var daily: Daily.Kind { switch self { case .skyHop: .hopScore; case .paparazzi: .snapScore; case .towerStack: .stackScore; case .pocketCourt: .courtScore; case .photoMatch: .matchScore } }
    /// Whether it is new on the page (a badge until it has been played).
    var isNew: Bool { self == .paparazzi || self == .pocketCourt || self == .photoMatch }
    static let medalPay = [150, 300, 600]
    static let medalColors: [UInt32] = [0xd98a4a, 0xd8dde6, 0xffd23f]
    static let medalNames = ["BRONZE", "SILVER", "GOLD"]
    func model() -> MiniModel {
        switch self { case .skyHop: SkyHop(); case .paparazzi: Paparazzi(); case .towerStack: TowerStack(); case .pocketCourt: PocketCourt(); case .photoMatch: PhotoMatch() }
    }
}

enum MiniPhase { case ready, playing, over }
#if DEBUG
enum MiniBot { static let on = UserDefaults.standard.bool(forKey: "miniBot"); static let game = UserDefaults.standard.string(forKey: "miniGame").flatMap { Int($0) }.flatMap(MiniGame.init) }      // `-miniGame N`: open game N
#endif

/// The games' clock: real time in, steps of 1/120 s out. A slow frame is caught up with more steps (at most a quarter of a second's),
/// so the game never slows down with the frame rate, and every step is the same length, so it plays the same at 60 or 120 Hz.
struct StepClock {
    static let dt = 1.0 / 120
    private var last: Date?, acc = 0.0
    mutating func steps(_ now: Date) -> Int {
        let real = last.map { min(0.25, max(0, now.timeIntervalSince($0))) } ?? 0; last = now
        acc += real; let n = Int(acc / Self.dt); acc -= Double(n) * Self.dt
        return n
    }
    /// How far real time is past the last step, in seconds (under one step): a game draws what moves steadily that much further on,
    /// so it glides at the screen's own rate, not in steps.
    var lead: Double { acc }
}

/// Sparks, words that float up, a shake and a flash: what makes a catch or a crash feel like one.
final class Juice {
    struct Bit { var p: CGPoint; var v: CGVector; var life: Double; let span: Double; let color: Color; let size: CGFloat; let gravity: CGFloat; let star: Bool }
    struct Word { let text: String; let p: CGPoint; let t0: Double; let color: Color; let size: CGFloat }
    private(set) var bits: [Bit] = [], words: [Word] = []
    private var shake: Double = 0, flashT: Double = -9, flashColor: Color = .white, t: Double = 0, jolt = CGSize.zero
    func burst(_ p: CGPoint, _ c: Color, n: Int, speed: CGFloat, size: CGFloat = 4, gravity: CGFloat = 700, life: Double = 0.7, star: Bool = false) {
        for _ in 0..<n {
            let a = Double.random(in: 0..<(2 * .pi)), s = speed * CGFloat.random(in: 0.35...1)
            bits.append(Bit(p: p, v: CGVector(dx: cos(a) * s, dy: sin(a) * s - speed * 0.3), life: 0, span: life * Double.random(in: 0.7...1.2), color: c, size: size * CGFloat.random(in: 0.6...1.3), gravity: gravity, star: star))
        }
        if bits.count > 400 { bits.removeFirst(bits.count - 400) }
    }
    func say(_ text: String, at p: CGPoint, _ c: Color, size: CGFloat = 22) { words.append(Word(text: text, p: p, t0: t, color: c, size: size)); if words.count > 10 { words.removeFirst() } }
    func kick(_ amount: Double) { shake = max(shake, amount) }
    func flash(_ c: Color) { flashColor = c; flashT = t }
    func step(_ dt: Double) {
        t += dt; shake = max(0, shake - dt * 2.4)
        if shake > 0 { jolt = CGSize(width: CGFloat.random(in: -1...1) * 12 * shake, height: CGFloat.random(in: -1...1) * 12 * shake) } else { jolt = .zero }
        for i in bits.indices { bits[i].life += dt; bits[i].v.dy += bits[i].gravity * CGFloat(dt); bits[i].p.x += bits[i].v.dx * CGFloat(dt); bits[i].p.y += bits[i].v.dy * CGFloat(dt) }
        bits.removeAll { $0.life > $0.span }
        words.removeAll { t - $0.t0 > 0.9 }
    }
    /// How far the screen is shaken (the same all through a frame).
    var offset: CGSize { jolt }
    func draw(_ ctx: inout GraphicsContext, _ size: CGSize) {
        for b in bits {
            let a = 1 - b.life / b.span, r = b.size * CGFloat(0.4 + 0.6 * a)
            if b.star {
                var p = Path(); for k in 0..<8 { let ang = Double(k) / 8 * 2 * .pi, rr = k % 2 == 0 ? r * 1.6 : r * 0.5; let q = CGPoint(x: b.p.x + cos(ang) * rr, y: b.p.y + sin(ang) * rr); if k == 0 { p.move(to: q) } else { p.addLine(to: q) } }
                p.closeSubpath(); ctx.fill(p, with: .color(b.color.opacity(a)))       // (a four-pointed spark, drawn: no text to set each frame)
            } else { ctx.fill(Path(ellipseIn: CGRect(x: b.p.x - r, y: b.p.y - r, width: r * 2, height: r * 2)), with: .color(b.color.opacity(a))) }
        }
        for w in words {
            let k = (t - w.t0) / 0.9, pop = min(1, k / 0.15)
            let s = w.size * CGFloat(0.7 + 0.3 * pop + (k < 0.15 ? 0.25 * sin(k / 0.15 * .pi) : 0))
            var c = ctx; c.opacity = 1 - max(0, (k - 0.6) / 0.4)
            let p = CGPoint(x: w.p.x, y: w.p.y - CGFloat(k) * 55)
            c.draw(Text(w.text).font(.system(size: s, weight: .black, design: .rounded)).foregroundColor(.black.opacity(0.55)), at: CGPoint(x: p.x + 2, y: p.y + 3))
            c.draw(Text(w.text).font(.system(size: s, weight: .black, design: .rounded)).foregroundColor(w.color), at: p)
        }
        let f = t - flashT
        if f < 0.35 { ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(flashColor.opacity((Calm.on ? 0.08 : 0.45) * (1 - f / 0.35)))) }      // (Reduce Flashing: barely)
    }
}

/// What a game is drawn with: him (his photo for a face, his outfit) and his city.
struct MiniLook {
    let face: UIImage?, outfit: Outfit, backdrop: UIImage?, building: Color, window: Color, accent: Color, sky: Color
    init(face: UIImage?, outfit: Outfit, city: Int) {
        let t = Theme.all[max(0, min(Theme.all.count - 1, city))]
        self.face = face; self.outfit = outfit; backdrop = CityCards.image(city)
        building = hex(t.a.building).blend(.black, 0.35); window = hex(0xffe9a8); accent = outfit == .none ? gold : hex(outfit.glow)
        sky = hex(t.a.sky.first?.1 ?? 0x2a3a6a)
    }
    /// Him, small and round: his face on top, his outfit for a body, its glow trailing behind. `run` swings the legs; `squash` flattens
    /// him as he lands (and stretches him as he leaps, below zero).
    func drawBruce(_ ctx: inout GraphicsContext, at p: CGPoint, size s: CGFloat, run: Double, tilt: Double = 0, trail: CGVector = CGVector(dx: -1, dy: 0), squash: CGFloat = 0) {
        var c = ctx
        if outfit != .none {                                                // its glow, trailing
            for k in 1...4 { let r = s * (0.32 - CGFloat(k) * 0.04), q = CGPoint(x: p.x + trail.dx * CGFloat(k) * s * 0.22, y: p.y + trail.dy * CGFloat(k) * s * 0.22)
                c.fill(Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2)), with: .color(accent.opacity(0.35 - Double(k) * 0.07))) }
        }
        c.translateBy(x: p.x, y: p.y + s * 0.52); c.scaleBy(x: 1 + squash * 0.6, y: 1 - squash); c.translateBy(x: 0, y: -s * 0.52)      // (squashed about his feet)
        c.rotate(by: .radians(tilt))
        let legSwing = sin(run) * s * 0.08
        for side: CGFloat in [-1, 1] {                                      // legs
            c.fill(Path(roundedRect: CGRect(x: side * s * 0.13 - s * 0.07, y: s * 0.3 + side * legSwing, width: s * 0.14, height: s * 0.22), cornerRadius: s * 0.05), with: .color(Color(white: 0.12)))
        }
        let body = CGRect(x: -s * 0.3, y: -s * 0.08, width: s * 0.6, height: s * 0.44)
        let cols = outfit == .none ? [hex(0xf6f6f6), hex(0xcfd4dc)] : outfit.colors.map { hex($0) }
        for side: CGFloat in [-1, 1] { c.fill(Path(roundedRect: CGRect(x: side * s * 0.33 - s * 0.06, y: -s * 0.04, width: s * 0.12, height: s * 0.32), cornerRadius: s * 0.05), with: .color(cols.first ?? .white)) }      // arms
        c.fill(Path(roundedRect: body, cornerRadius: s * 0.14), with: .linearGradient(Gradient(colors: cols), startPoint: CGPoint(x: 0, y: body.minY), endPoint: CGPoint(x: 0, y: body.maxY)))
        if outfit != .none { c.draw(Text(Image(systemName: outfit.symbol)).font(.system(size: s * 0.2, weight: .black)).foregroundColor(.white), at: CGPoint(x: 0, y: s * 0.13)) }
        else { c.draw(Text("B").font(.system(size: s * 0.2, weight: .black, design: .rounded)).foregroundColor(hex(0xc0302a)), at: CGPoint(x: 0, y: s * 0.13)) }
        let head = CGRect(x: -s * 0.3, y: -s * 0.7, width: s * 0.6, height: s * 0.6)
        c.fill(Path(ellipseIn: head.insetBy(dx: -s * 0.03, dy: -s * 0.03)), with: .color(.white))
        if let face {
            var h = c; h.clip(to: Path(ellipseIn: head))
            let side = min(face.size.width, face.size.height), k = head.width / side
            h.draw(Image(uiImage: face), in: CGRect(x: head.midX - face.size.width * k / 2, y: head.minY, width: face.size.width * k, height: face.size.height * k))
        } else { c.fill(Path(ellipseIn: head), with: .color(hex(0xf2c8a0))) }
        if outfit != .none { c.stroke(Path(ellipseIn: head.insetBy(dx: -s * 0.03, dy: -s * 0.03)), with: .color(accent), lineWidth: max(1.5, s * 0.03)) }
    }
    /// His city's postcard, filling the screen, moved along by `shift`, darkened so the game reads over it.
    func drawBackdrop(_ ctx: inout GraphicsContext, _ size: CGSize, shift: CGPoint, dim: Double = 1) {
        if let img = backdrop {
            let k = max(size.width / img.size.width, size.height / img.size.height) * 1.3, w = img.size.width * k, h = img.size.height * k
            let x = -(shift.x.truncatingRemainder(dividingBy: max(1, w - size.width))), y = (size.height - h) / 2 + shift.y
            ctx.draw(Image(uiImage: img), in: CGRect(x: x, y: y, width: w, height: h))
        } else { ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(hex(0x1a1430))) }
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [.black.opacity(0.3 * dim), .black.opacity(0.6 * dim)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
    }
    /// A row of dark towers far off, sliding by slowly: depth behind the game.
    func drawSkyline(_ ctx: inout GraphicsContext, _ size: CGSize, scroll: CGFloat, base: CGFloat, tint: Color) {
        let unit: CGFloat = 46
        let first = Int(floor(scroll / unit)), off = scroll - CGFloat(first) * unit
        var towers = Path(), lights = Path()
        for k in 0...Int(size.width / unit) + 1 {
            let n = first + k, hash = abs((n &* 2654435761) % 1000)
            let h = 60 + CGFloat(hash % 170), w = unit - CGFloat(hash % 3) * 6
            let r = CGRect(x: CGFloat(k) * unit - off, y: base - h, width: w, height: h + 300)
            towers.addRect(r)
            for j in 0..<Int(h / 18) where (hash >> j) & 1 == 1 { lights.addRect(CGRect(x: r.minX + 8, y: r.minY + 8 + CGFloat(j) * 18, width: 5, height: 6)) }
        }
        ctx.fill(towers, with: .color(tint)); ctx.fill(lights, with: .color(window.opacity(0.35)))      // (two fills a frame, not one a window)
    }
    /// A slab of building: its colour (or `tint`), a band of light, rows of windows.
    /// (`seed` and `plan`: a block that moves or is squashed keeps its windows - which are lit, and how many columns - by its own
    /// number and its true width; without them they go by where it is and how wide it is drawn, and flicker as it moves.)
    func drawBlock(_ ctx: inout GraphicsContext, _ r: CGRect, lit: Double = 0.85, tint: Color? = nil, seed: Int? = nil, plan: CGFloat? = nil) {
        let base = tint ?? building
        ctx.fill(Path(roundedRect: r, cornerRadius: 4), with: .linearGradient(Gradient(colors: [base.blend(.white, 0.12), base, base.blend(.black, 0.25)]), startPoint: CGPoint(x: r.minX, y: r.minY), endPoint: CGPoint(x: r.maxX, y: r.minY)))
        ctx.fill(Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: 3)), with: .color(.white.opacity(0.3)))
        let cols = max(1, Int((plan ?? r.width) / 18)), rows = max(1, Int(r.height / 22)), key = seed.map { $0 &* 3 } ?? Int(r.minX / 9)
        var on = Path(), off = Path()
        for i in 0..<cols { for j in 0..<rows {
            let w = CGRect(x: r.minX + 6 + CGFloat(i) * (r.width - 12) / CGFloat(cols), y: r.minY + 7 + CGFloat(j) * (r.height - 10) / CGFloat(rows), width: 7, height: 9)
            guard w.maxX < r.maxX - 3 && w.maxY < r.maxY - 2 else { continue }
            if (i * 7 + j * 13 + key) % 5 != 0 { on.addRect(w) } else { off.addRect(w) }
        } }
        ctx.fill(on, with: .color(window.opacity(lit))); ctx.fill(off, with: .color(.black.opacity(0.35)))
        ctx.stroke(Path(roundedRect: r, cornerRadius: 4), with: .color(.black.opacity(0.4)), lineWidth: 1.5)
    }
}

/// A coin: gold, rimmed, with a shine.
func miniCoin(_ ctx: inout GraphicsContext, _ p: CGPoint, _ r: CGFloat, spin: Double, big: Bool = false) {
    let w = r * CGFloat(abs(cos(spin)) * 0.75 + 0.25)
    ctx.fill(Path(ellipseIn: CGRect(x: p.x - w, y: p.y - r, width: w * 2, height: r * 2)), with: .linearGradient(Gradient(colors: big ? [hex(0xfff3a0), hex(0xff8a1a)] : [hex(0xffe27a), hex(0xd89a12)]), startPoint: CGPoint(x: p.x, y: p.y - r), endPoint: CGPoint(x: p.x, y: p.y + r)))
    ctx.stroke(Path(ellipseIn: CGRect(x: p.x - w * 0.7, y: p.y - r * 0.7, width: w * 1.4, height: r * 1.4)), with: .color(hex(0xa86a00).opacity(0.7)), lineWidth: 1.5)
    if big { ctx.draw(Text("5").font(.system(size: r * 0.9, weight: .black, design: .rounded)).foregroundColor(hex(0x7a4a00)), at: p) }
}
/// A glowing ring round something worth having.
func miniHalo(_ ctx: inout GraphicsContext, _ p: CGPoint, _ r: CGFloat, _ c: Color, _ t: Double) {
    ctx.fill(Path(ellipseIn: CGRect(x: p.x - r * 1.5, y: p.y - r * 1.5, width: r * 3, height: r * 3)), with: .radialGradient(Gradient(colors: [c.opacity(0.45), .clear]), center: p, startRadius: 0, endRadius: r * 1.5))
    ctx.stroke(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(c.opacity(0.6 + 0.3 * sin(t * 8))), lineWidth: 2.5)
}
/// A clock along the top of the screen: the seconds left, and a bar of them (red at the end).
func miniTimer(_ ctx: inout GraphicsContext, _ size: CGSize, left: Double, of full: Double, y: CGFloat, t: Double) {
    let k = CGFloat(max(0, min(1, left / full))), low = left < 10, w = size.width - 120
    let bar = CGRect(x: 60, y: y, width: w, height: 8)
    ctx.fill(Path(roundedRect: bar, cornerRadius: 4), with: .color(.black.opacity(0.45)))
    ctx.fill(Path(roundedRect: CGRect(x: bar.minX, y: bar.minY, width: w * k, height: 8), cornerRadius: 4), with: .color(low ? hex(0xff4a4a) : hex(0x7dff9a)))
    let s = Int(left.rounded(.up)), pulse = low ? 1 + 0.12 * CGFloat(max(0, sin(t * 2 * .pi))) : 1
    ctx.draw(Text(String(format: "%d:%02d", s / 60, s % 60)).font(.system(size: 20 * pulse, weight: .black, design: .rounded)).monospacedDigit().foregroundColor(low ? hex(0xff6a6a) : .white), at: CGPoint(x: size.width / 2, y: y + 22))
}

/// A game, as each of them is played.
protocol MiniModel: AnyObject {
    var phase: MiniPhase { get }
    var score: Int { get }
    var earned: Int { get }
    var round: Int { get }
    /// A word under the score while it plays: the combo, the shield, the height.
    var status: String? { get }
    func step(_ now: Date, _ size: CGSize)
    func draw(_ ctx: inout GraphicsContext, _ size: CGSize, _ look: MiniLook, _ now: Date)
    func press(_ p: CGPoint)
    func drag(_ p: CGPoint)
    func release()
    func restart()
}
extension MiniModel { func release() {} }

// MARK: - SKY HOP

final class SkyHop: MiniModel {
    private(set) var phase = MiniPhase.ready, score = 0, round = 0
    private var coins = 0, y: CGFloat = 0, vy: CGFloat = 0, scroll: CGFloat = 0, t: Double = 0, size: CGSize = .zero, clock = StepClock(), lean: Double = 0
    private var streak = 0, shield = false, hurtAt: Double = -9, flapAt: Double = -9
    private struct Tower { var x: CGFloat; let gapY: CGFloat; let gap: CGFloat; var passed = false; var coin = true; var bubble = false }
    private var towers: [Tower] = []
    private let juice = Juice()
    var earned: Int { coins + score / 2 }
    var status: String? { phase != .playing ? nil : shield ? T("SHIELD") : streak >= 2 ? String(format: T("CLEAN ×%d"), streak) : nil }
    private var speed: CGFloat { min(380, 205 + CGFloat(score) * 6) }      // (harder, the website's numbers, his word 2026-12-07: was min(330, 185 + 5 a point))
    private var bx: CGFloat { size.width * 0.28 }
    func restart() { phase = .ready; score = 0; coins = 0; vy = 0; towers = []; scroll = 0; y = size.height * 0.45; round += 1; streak = 0; shield = false }
    func press(_ p: CGPoint) {
        switch phase {
        case .ready: phase = .playing; flap()
        case .playing: flap()
        case .over: break
        }
    }
    private func flap() {
        vy = -540; flapAt = t; Sound.shared.play(.jump, volume: 0.4); Haptics.tap(.light)
        juice.burst(CGPoint(x: bx - 14, y: y + 18), .white.opacity(0.8), n: 6, speed: 120, size: 4, gravity: 200, life: 0.4)      // a puff under him
    }
    func drag(_ p: CGPoint) {}
    func step(_ now: Date, _ sz: CGSize) {
        if size == .zero { y = sz.height * 0.45 }
        size = sz
        for _ in 0..<clock.steps(now) { tick(StepClock.dt, sz) }
    }
    private func tick(_ dt: Double, _ sz: CGSize) {
        t += dt; juice.step(dt)
        let want = phase == .ready ? 0 : Double(max(-0.5, min(0.9, vy / 900))); lean += (want - lean) * min(1, dt * 14)      // he leans into the climb and the fall, smoothly
        switch phase {
        case .ready: y = sz.height * 0.45 + sin(t * 3) * 10; scroll += 40 * CGFloat(dt)
        case .playing:
            #if DEBUG
            if MiniBot.on, vy > -100, let next = towers.first(where: { $0.x + 45 > bx }), y > next.gapY + 14 { press(.zero) }      // `-miniBot YES` (testing): it plays itself
            #endif
            vy = min(980, vy + 1850 * CGFloat(dt)); y += vy * CGFloat(dt); scroll += speed * CGFloat(dt)
            if towers.isEmpty || (towers.last!.x < sz.width + 40) {
                let gap = max(150, 228 - CGFloat(score) * 3.5)                 // (harder: tighter gaps - was max(165, 240 - 3 a point))
                var gy = CGFloat.random(in: sz.height * 0.28...sz.height * 0.72)
                if let last = towers.last { gy = max(last.gapY - 300, min(last.gapY + 300, gy)) }      // (never a climb or a drop that cannot be flown at this speed)
                let bubble = score >= 4 && !shield && Int.random(in: 0..<9) == 0
                towers.append(Tower(x: towers.last.map { $0.x + 255 } ?? sz.width + 60, gapY: gy, gap: gap, coin: !bubble, bubble: bubble))
            }
            for i in towers.indices {
                towers[i].x -= speed * CGFloat(dt)
                if !towers[i].passed && towers[i].x + 40 < bx {                // through: CLEAN if right in the middle, and a streak of them counts double
                    towers[i].passed = true; score += 1
                    if abs(y - towers[i].gapY) < 26 {
                        streak += 1; let bonus = streak >= 3 ? 2 : 1; score += bonus
                        juice.say(streak >= 3 ? String(format: T("CLEAN ×%d"), streak) : T("CLEAN!"), at: CGPoint(x: bx, y: y - 50), hex(0x7df9ff))
                        juice.burst(CGPoint(x: bx, y: y), hex(0x7df9ff), n: 14, speed: 220, size: 3, gravity: 0, life: 0.5, star: true)
                    } else { streak = 0 }
                    Sound.shared.play(.orb(min(score, 20) % 8))
                }
                let near = abs(towers[i].x - bx) < 30 && abs(towers[i].gapY - y) < 34
                if towers[i].coin && near { towers[i].coin = false; coins += 1; Sound.shared.play(.orb(5)); Haptics.tap(.light)
                    juice.burst(CGPoint(x: towers[i].x, y: towers[i].gapY), gold, n: 12, speed: 200, size: 3.5, life: 0.5); juice.say("+1", at: CGPoint(x: towers[i].x, y: towers[i].gapY - 20), gold, size: 18) }
                if towers[i].bubble && near { towers[i].bubble = false; shield = true; Sound.shared.play(.shield); Haptics.tap(.medium)
                    juice.say(T("SHIELD!"), at: CGPoint(x: bx, y: y - 50), hex(0x7df9ff)); juice.burst(CGPoint(x: bx, y: y), hex(0x7df9ff), n: 24, speed: 260, size: 4, gravity: 0) }
            }
            towers.removeAll { $0.x < -100 }
            let floor = y > sz.height - 40, roof = y < 18
            let hitTower = towers.firstIndex { abs($0.x - bx) < 39 + 18 && abs(y - $0.gapY) > $0.gap / 2 - 18 }
            if floor || roof || hitTower != nil {
                if shield && !floor {                                       // the shield takes it: through the wall, and on
                    shield = false; hurtAt = t; if let k = hitTower { towers[k].passed = true; towers[k].x = bx - 60 }
                    vy = min(vy, -200); y = max(30, y)
                    juice.burst(CGPoint(x: bx, y: y), hex(0x7df9ff), n: 40, speed: 380, size: 5); juice.kick(0.6); juice.flash(hex(0x7df9ff)); Sound.shared.play(.shield)
                } else {
                    phase = .over; vy = -300; Sound.shared.play(.crash); Haptics.tap(.heavy)
                    juice.burst(CGPoint(x: bx, y: y), .white, n: 40, speed: 420, size: 5); juice.burst(CGPoint(x: bx, y: y), hex(0xff6a3a), n: 30, speed: 300, size: 4); juice.kick(1); juice.flash(.white)
                }
            }
        case .over: vy += 1850 * CGFloat(dt); y = min(sz.height + 80, y + vy * CGFloat(dt))
        }
    }
    func draw(_ ctx: inout GraphicsContext, _ sz: CGSize, _ look: MiniLook, _ now: Date) {
        ctx.translateBy(x: juice.offset.width, y: juice.offset.height)
        look.drawBackdrop(&ctx, sz, shift: CGPoint(x: scroll * 0.12, y: 0))
        look.drawSkyline(&ctx, sz, scroll: scroll * 0.35, base: sz.height - 20, tint: look.building.blend(.black, 0.55).opacity(0.85))      // far towers, slower
        for tw in towers {
            let top = CGRect(x: tw.x - 39, y: -10, width: 78, height: tw.gapY - tw.gap / 2 + 10), bottom = CGRect(x: tw.x - 39, y: tw.gapY + tw.gap / 2, width: 78, height: sz.height - tw.gapY - tw.gap / 2 + 10)
            look.drawBlock(&ctx, top); look.drawBlock(&ctx, bottom)
            for edge in [top.maxY - 6, bottom.minY] { ctx.fill(Path(roundedRect: CGRect(x: tw.x - 44, y: edge, width: 88, height: 6), cornerRadius: 3), with: .color(look.accent.opacity(0.85))) }      // the gap's lit edges
            ctx.fill(Path(CGRect(x: tw.x - 1.5, y: bottom.minY - 22, width: 3, height: 22)), with: .color(.white.opacity(0.6)))                                   // an antenna, its light blinking
            ctx.fill(Path(ellipseIn: CGRect(x: tw.x - 4, y: bottom.minY - 26, width: 8, height: 8)), with: .color(hex(0xff3a3a).opacity(sin(t * 5) > 0 ? 1 : 0.3)))
            if tw.coin { miniCoin(&ctx, CGPoint(x: tw.x, y: tw.gapY), 14, spin: t * 4 + Double(tw.x / 50)) }
            if tw.bubble { miniHalo(&ctx, CGPoint(x: tw.x, y: tw.gapY), 18, hex(0x7df9ff), t); ctx.draw(Text(Image(systemName: "shield.fill")).font(.system(size: 18, weight: .black)).foregroundColor(hex(0x7df9ff)), at: CGPoint(x: tw.x, y: tw.gapY)) }
        }
        ctx.fill(Path(CGRect(x: 0, y: sz.height - 26, width: sz.width, height: 26)), with: .color(.black.opacity(0.5)))
        if shield { miniHalo(&ctx, CGPoint(x: bx, y: y - 8), 40, hex(0x7df9ff), t) }
        if !(phase == .playing && t - hurtAt < 1 && sin(t * 40) > 0 && !Calm.on) {      // (blinking while shielded - not with Reduce Flashing)
            let f = t - flapAt, stretch: CGFloat = f < 0.18 ? -0.12 * CGFloat(sin(f / 0.18 * .pi)) : 0      // stretched for a moment by each flap
            look.drawBruce(&ctx, at: CGPoint(x: bx, y: y), size: 54, run: t * 14, tilt: lean, squash: stretch)
        }
        juice.draw(&ctx, sz)
    }
}

// MARK: - The screens

/// The games, from MINI GAMES on the menu: each with its best and its medals; played as him, in his outfit and his city.
struct MiniGamesPage: View {
    let game: Game
    @ObservedObject var state: GameState
    @State private var playing: MiniGame? = {
        #if DEBUG
        return MiniBot.game
        #else
        return nil
        #endif
    }()
    @State private var face: UIImage?
    @State private var tick = 0                                             // (redrawn when a game closes: its best and medals)
    var body: some View {
        ZStack {
            AuroraBackground(dim: 0.55)
            VStack(spacing: 0) {
                PageHeader(title: T("MINI GAMES")) { game.setMiniGames(false) }
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        playingAs
                        ForEach(MiniGame.allCases) { g in card(g) }
                        Text(T("Unlock more photos and PHOTO MATCH gets even better.")).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(gold).multilineTextAlignment(.center).padding(.horizontal, 30)
                        Text(T("Win medals for bonus coins. Bruce Run is still the main game!")).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.center).padding(.horizontal, 30).padding(.top, 4)
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30).id(tick)
                }
            }.phoneWidth()
            if let g = playing {
                MiniGameView(kind: g, look: MiniLook(face: face, outfit: Outfit(rawValue: state.outfit) ?? .none, city: state.theme), game: game, state: state) { playing = nil; tick += 1 }
                    .transition(.opacity).zIndex(2)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: playing)
        .task { face = await Profile.image() }
    }
    /// Who and where he plays: his outfit and his city, with the way to change either.
    private var playingAs: some View {
        let o = Outfit(rawValue: state.outfit) ?? .none, look = MiniLook(face: face, outfit: o, city: state.theme)
        return HStack(spacing: 12) {
            Canvas { ctx, size in look.drawBruce(&ctx, at: CGPoint(x: size.width / 2, y: size.height * 0.62), size: 46, run: 0) }.frame(width: 60, height: 70)
            VStack(alignment: .leading, spacing: 3) {
                Text(T("PLAYING AS")).font(.system(size: 10, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white.opacity(0.6))
                Text(T(o == .none ? "ORIGINAL" : o.name)).font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(look.accent).lineLimit(1).minimumScaleFactor(0.6)
                Text(Theme.all[state.theme].icon + " " + T(Theme.all[state.theme].name)).font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 4)
            VStack(spacing: 6) {
                small(T("OUTFIT")) { game.setMiniGames(false); game.openSettings(at: "wardrobe") }
                small(T("CITY")) { game.setMiniGames(false); game.openSettings(at: "cities") }
            }
        }
        .padding(12).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
    }
    private func small(_ s: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(s).font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(ink).frame(width: 72, height: 26).background(gold, in: Capsule()) }.buttonStyle(Press())
    }
    private func card(_ g: MiniGame) -> some View {
        Button { playing = g; Sound.shared.play(.tap) } label: {
            HStack(spacing: 14) {
                Image(systemName: g.icon).font(.system(size: 30, weight: .bold)).foregroundStyle(.white).frame(width: 64, height: 64)
                    .background(LinearGradient(colors: g.colors.map { hex($0) }, startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 16)).shadow(color: hex(g.colors[0]).opacity(0.6), radius: 8)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(T(g.name)).font(display(22)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)      // (0.7 cut the Spanish "PAREJAS DE FOTOS" beside its NUEVO badge)
                        if g.isNew, g.best == 0 { Text(T("NEW")).font(.system(size: 10, weight: .black, design: .rounded)).foregroundStyle(ink).lineLimit(1).fixedSize().padding(.horizontal, 6).frame(height: 18).background(gold, in: Capsule()) }
                    }
                    Text(T(g.blurb)).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                    HStack(spacing: 8) {
                        Label(String(format: T("BEST %d"), g.best), systemImage: "trophy.fill").font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(gold)
                        MedalRow(game: g, won: g.medalsWon, size: 14)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "play.circle.fill").font(.system(size: 34)).foregroundStyle(gold)
            }
            .padding(14).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(hex(g.colors[0]).opacity(0.5), lineWidth: 1.5))
        }
        .buttonStyle(Press())
    }
}

/// A game's three medals: won ones in their metal, the rest dim, each with the score it asks.
struct MedalRow: View {
    let game: MiniGame, won: Int
    var size: CGFloat = 16
    var showScores = false
    var body: some View {
        HStack(spacing: size * 0.35) {
            ForEach(0..<3, id: \.self) { k in
                VStack(spacing: 1) {
                    Image(systemName: "medal.fill").font(.system(size: size, weight: .bold)).foregroundStyle(k < won ? hex(MiniGame.medalColors[k]) : .white.opacity(0.22))
                    if showScores { Text("\(game.medals[k])").font(.system(size: size * 0.55, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(k < won ? 0.9 : 0.45)) }
                }
            }
        }
    }
}

/// One of the games, full screen: drawn and stepped a frame at a time on the GPU; a finger down is a press, moving it a drag. The
/// score, the coins and the cards over it are read from the game fifteen times a second, not rebuilt every frame.
struct MiniGameView: View {
    let kind: MiniGame, look: MiniLook
    let game: Game
    @ObservedObject var state: GameState
    let close: () -> Void
    @State private var model: MiniModel
    init(kind: MiniGame, look: MiniLook, game: Game, state: GameState, close: @escaping () -> Void) {
        self.kind = kind; self.look = look; self.game = game; self.state = state; self.close = close; _model = State(initialValue: kind.model())
    }
    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 60)) { tl in      // (sixty a second at the most: on a 120 Hz phone twice that doubled the work for nothing the eye wanted - the games glide between steps as it is)
                Canvas(opaque: true) { ctx, size in
                    #if DEBUG
                    MiniPerf.frame(tl.date, kind)
                    #endif
                    model.step(tl.date, size); model.draw(&ctx, size, look, tl.date)
                }
                    .drawingGroup(opaque: true)                             // drawn on the GPU
            }
            .ignoresSafeArea()
            TouchPad(down: { model.press($0) }, move: { model.drag($0) }, up: { model.release() }).ignoresSafeArea()      // the fingers, over the whole picture and measured in it
            TimelineView(.periodic(from: .now, by: 1.0 / 15)) { _ in overlay }
        }
        .background(Color.black)
        .onAppear { game.miniPlaying(true); Haptics.ready() }
        .onDisappear { game.miniPlaying(false) }
    }
    @ViewBuilder private var overlay: some View {
        ZStack {
            VStack {
                HStack(alignment: .top) {
                    Button { close() } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .black)).foregroundStyle(.white).frame(width: 40, height: 40).background(Color.black.opacity(0.45), in: Circle()) }
                    Spacer()
                    VStack(spacing: 2) {
                        Text("\(model.score)").font(display(40)).foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 0, x: 2, y: 3).monospacedDigit()
                        Text(T(kind.name)).font(.system(size: 10, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white.opacity(0.7))
                        if let s = model.status {
                            Text(s).font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 10).frame(height: 22)
                                .background(LinearGradient(colors: kind.colors.map { hex($0) }, startPoint: .leading, endPoint: .trailing), in: Capsule()).padding(.top, 4)
                        }
                    }
                    Spacer()
                    Label(String(model.earned), systemImage: "circle.circle.fill").font(.system(size: 14, weight: .black, design: .rounded)).foregroundStyle(gold)
                        .padding(.horizontal, 10).frame(height: 32).background(Color.black.opacity(0.45), in: Capsule())
                }
                .padding(.horizontal, 16).padding(.top, 6)
                Spacer()
            }
            if model.phase == .ready { ReadyCard(kind: kind).offset(y: kind == .pocketCourt || kind == .photoMatch || kind == .paparazzi ? 150 : 70).allowsHitTesting(false) }
            #if DEBUG
            Color.clear.onAppear { if MiniBot.on { model.press(CGPoint(x: 200, y: 400)) } }      // (the bot starts it)
            #endif
            if model.phase == .over { OverCard(kind: kind, score: model.score, earned: model.earned, state: state, again: { model.restart() }, close: close).id(model.round) }
        }
    }
}

/// The fingers on a mini game, straight from UIKit (1.1; "the mini games feel stiff, and the top of a photo can't be touched").
/// Until then one SwiftUI drag gesture did it, with two faults. It followed one finger only: a second thumb's tap was lost while
/// the first was still on the glass, so quick two-handed tapping dropped taps. And it sat outside `ignoresSafeArea`, so it measured
/// from under the notch while the picture is drawn from the very top of the screen: every touch landed some 59 points above the
/// finger - the upper part of a card or a window did nothing (or turned the one above). Here every finger that comes down is a
/// press at once, where it is in the picture; the first one down is the one whose movement is a drag (Pocket Court).
struct TouchPad: UIViewRepresentable {
    let down: (CGPoint) -> Void, move: (CGPoint) -> Void, up: () -> Void
    func makeUIView(context: Context) -> Pad { let v = Pad(); v.isMultipleTouchEnabled = true; v.isExclusiveTouch = false; v.backgroundColor = .clear; update(v); return v }
    func updateUIView(_ v: Pad, context: Context) { update(v) }
    private func update(_ v: Pad) { v.down = down; v.move = move; v.up = up }
    final class Pad: UIView {
        var down: ((CGPoint) -> Void)?, move: ((CGPoint) -> Void)?, up: (() -> Void)?
        private weak var first: UITouch?
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            for t in touches { if first == nil { first = t }; down?(t.location(in: self)) }
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { if let f = first, touches.contains(f) { move?(f.location(in: self)) } }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }
        private func lift(_ touches: Set<UITouch>) { if let f = first, touches.contains(f) { first = nil; up?() } }
    }
}

#if DEBUG
/// Logged every 5 s while a game is on screen, so a self-played game shows whether frames are being dropped ("BR mini perf").
enum MiniPerf {
    private static var last: Date?, sum = 0.0, n = 0, worst = 0.0, slow = 0, since = Date()
    static func frame(_ now: Date, _ kind: MiniGame) {
        defer { last = now }
        guard let l = last else { since = now; return }
        let d = now.timeIntervalSince(l); guard d < 0.5 else { since = now; return }
        sum += d; n += 1; worst = max(worst, d); if d > 0.025 { slow += 1 }
        if now.timeIntervalSince(since) >= 5 {
            NSLog("BR mini perf %@: avg %.1f ms, worst %.1f ms, %d of %d frames over 25 ms", kind.name, sum / Double(n) * 1000, worst * 1000, slow, n)
            sum = 0; n = 0; worst = 0; slow = 0; since = now
        }
    }
}
#endif

/// Before a game: its name, how to play, a tip, the best and the medals.
private struct ReadyCard: View {
    let kind: MiniGame
    @State private var pulse = false
    var body: some View {
        VStack(spacing: 12) {
            Text(T(kind.name)).font(display(44)).foregroundStyle(LinearGradient(colors: [.white] + kind.colors.map { hex($0) }, startPoint: .top, endPoint: .bottom)).shadow(color: .black.opacity(0.5), radius: 0, x: 3, y: 4)
                .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 20)
            Text(T(kind.how)).font(.system(size: 16, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white).opacity(pulse ? 1 : 0.55)
            Text(T(kind.tip)).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center).padding(.horizontal, 40)
            HStack(spacing: 14) {
                Label(String(format: T("BEST %d"), kind.best), systemImage: "trophy.fill").font(.system(size: 13, weight: .black, design: .rounded)).foregroundStyle(gold)
                MedalRow(game: kind, won: kind.medalsWon, size: 18, showScores: true)
            }
            .padding(.horizontal, 14).padding(.vertical, 8).background(Color.black.opacity(0.4), in: Capsule())
        }
        .shadow(color: .black.opacity(0.5), radius: 8)
        .onAppear { withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { pulse = true } }
    }
}

/// The end of a game: the score, the best, any medal won (and its bonus), the coins - paid into the wallet as it shows - today's
/// challenges it finished, and again, or back.
private struct OverCard: View {
    let kind: MiniGame, score: Int, earned: Int
    @ObservedObject var state: GameState
    let again: () -> Void, close: () -> Void
    @State private var newBest = false
    @State private var newMedals: [Int] = []
    @State private var dailyDone = false
    @State private var shown = false
    @State private var at = Date()
    var body: some View {
        ZStack {
            if newBest || !newMedals.isEmpty { Confetti(start: at).allowsHitTesting(false) }
            VStack(spacing: 12) {
                Text(T(newBest ? "NEW BEST!" : "GAME OVER")).font(display(36)).foregroundStyle(newBest ? gold : .white)
                Text("\(score)").font(display(64)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom))
                Label(String(format: T("BEST %d"), kind.best), systemImage: "trophy.fill").font(.system(size: 14, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.8))
                MedalRow(game: kind, won: kind.medalsWon, size: 26, showScores: true)
                ForEach(newMedals, id: \.self) { k in
                    HStack(spacing: 8) {
                        Image(systemName: "medal.fill").foregroundStyle(hex(MiniGame.medalColors[k]))
                        Text(String(format: T("%@ MEDAL! +%d"), T(MiniGame.medalNames[k]), MiniGame.medalPay[k]))
                    }
                    .font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(.white).padding(.horizontal, 14).frame(height: 34)
                    .background(hex(MiniGame.medalColors[k]).opacity(0.3), in: Capsule()).overlay(Capsule().stroke(hex(MiniGame.medalColors[k]), lineWidth: 1.5))
                }
                if dailyDone {
                    Label(T("DAILY CHALLENGE DONE!"), systemImage: "calendar.badge.checkmark").font(.system(size: 14, weight: .black, design: .rounded)).foregroundStyle(.white)
                        .padding(.horizontal, 14).frame(height: 32).background(hex(0x3aa86a).opacity(0.45), in: Capsule()).overlay(Capsule().stroke(hex(0x7dff9a), lineWidth: 1.5))
                }
                Label("+\(earned + newMedals.reduce(0) { $0 + MiniGame.medalPay[$1] }) " + T("coins"), systemImage: "circle.circle.fill").font(.system(size: 18, weight: .black, design: .rounded)).foregroundStyle(ink)
                    .padding(.horizontal, 16).frame(height: 40).background(gold, in: Capsule())
                HStack(spacing: 12) {
                    Button(action: close) { Text(T("BACK")).font(display(18)).foregroundStyle(.white).frame(width: 120, height: 48).background(Color.white.opacity(0.15), in: Capsule()) }
                    Button(action: again) { Text(T("PLAY AGAIN")).font(display(18)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(ink).padding(.horizontal, 10).frame(width: 150, height: 48).background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule()) }
                }
                .padding(.top, 6)
            }
            .padding(24).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28)).padding(.horizontal, 26)
            .scaleEffect(shown ? 1 : 0.85).opacity(shown ? 1 : 0)
        }
        .onAppear {
            at = Date()
            newBest = score > kind.best && score > 0
            if newBest { kind.best = score; Sound.shared.play(.best); Haptics.win() }
            let had = kind.medalsWon, now = kind.medals.filter { score >= $0 }.count
            if now > had { newMedals = Array(had..<now); kind.medalsWon = now; Sound.shared.play(.legend) }      // each medal pays once, the first time
            Shop.earn(earned + newMedals.reduce(0) { $0 + MiniGame.medalPay[$1] }); state.coins = Shop.coins      // the coins, into the wallet
            let done = Daily.note(.miniPlays) + Daily.note(kind.daily, score)    // and today's challenges
            dailyDone = !done.isEmpty; state.dailyClaimable = Daily.claimable
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75).delay(0.35)) { shown = true }
        }
    }
}

/// Paper falling: a new best, a medal.
private struct Confetti: View {
    let start: Date
    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSince(start)
                let cols: [Color] = [gold, hex(0xff6fae), hex(0x7df9ff), hex(0x8a5cff), .white, hex(0x7dff6a)]
                for k in 0..<90 {
                    let hx = Double(abs((k &* 7919) % 1000)) / 1000, sp = 0.6 + Double(abs((k &* 104729) % 1000)) / 1000
                    let y = (t * 260 * sp - Double(k % 30) * 40), x = hx * size.width + sin(t * 3 + Double(k)) * 18
                    guard y > -20, y < size.height + 20 else { continue }
                    var c = ctx; c.translateBy(x: x, y: y); c.rotate(by: .radians(t * 4 * sp + Double(k)))
                    c.fill(Path(CGRect(x: -4, y: -2.5, width: 8, height: 5)), with: .color(cols[k % cols.count]))
                }
            }
            .drawingGroup()
        }
        .ignoresSafeArea()
    }
}

extension Color {
    /// This colour mixed towards another (0 none, 1 all of it).
    func blend(_ o: Color, _ k: Double) -> Color {
        let a = UIColor(self), b = UIColor(o); var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0, r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1); b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let k = CGFloat(min(1, max(0, k)))
        return Color(red: r1 + (r2 - r1) * k, green: g1 + (g2 - g1) * k, blue: b1 + (b2 - b1) * k).opacity(a1 + (a2 - a1) * k)
    }
}
