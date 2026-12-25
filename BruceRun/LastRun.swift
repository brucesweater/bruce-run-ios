// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI
import AVFoundation

// The Last Run (his wish, 2026-10-19; a world of its own since 2026-10-20): the world at the end of the list (Place.lastRun, its look in
// LastWorld.swift - every world before it at once). It opens only once every app icon, every photo, every city, every outfit and every
// achievement is his. A run in it is the Last Run: 40 s of running through every world's streets, his outfits changing, his photos
// flying by - then his inner demon (心魔) comes down out of the sky, the roofs fall away, and he fights it on a ring of gold with his
// skills (the buttons on the screen: STRIKE, HANDSOME BEAM, DODGE, BODYGUARD). It throws fire, slams, burns a laser - each warned of a
// moment before. When it is nearly beaten FINAL MOVE lights up: every Bruce, one in each outfit, comes out of the light, they leap
// together and strike it down. Then the light, his own thank-you video, a last line - "Hope you all have a great day." - and the world
// is marked COMPLETED. Game drives it (tickLastRun, fightFrame, tickFinal); what is drawn over it is here.

enum LastRun {
    /// Seconds of running before the demon comes.
    static var runFor: Float { UserDefaults.standard.bool(forKey: "lastRunQuick") ? 8 : 60 }      // (a minute: his wish, 2026-10-22; 40 s before) `-lastRunQuick YES` (testing): sooner
    /// Seconds in each outfit: all of them, one after another, from the end of the title to the demon.
    static var lookEvery: Float { max(0.25, (runFor - Float(LastRunTitle.length) - 1.5) / Float(looks.count)) }
    /// Every outfit, King Bruce kept for the end.
    static let looks: [Outfit] = Outfit.shelf.filter { $0 != .king && $0 != .none && !$0.secret } + [.king]
    /// What the run hands him now and then: the big, bright ones.
    static let powers: [Power] = [.mega, .gold, .sneakers, .magnet, .frenzy, .double, .sprint]      // (not Bullet Time: it slowed the clock, and 40 s ran long)
    /// His skills in the fight: a name, an icon, a colour and how long each takes to come back (seconds).
    struct Skill { let name: String, icon: String, color: UInt32, cooldown: Double }
    static let skills: [Skill] = [Skill(name: "STRIKE", icon: "bolt.fill", color: 0xffd23f, cooldown: 0.45),
                                  Skill(name: "HANDSOME BEAM", icon: "sparkles", color: 0xff6fae, cooldown: 5),
                                  Skill(name: "DODGE", icon: "figure.roll", color: 0x7df9ff, cooldown: 1.1),
                                  Skill(name: "BODYGUARD", icon: "shield.lefthalf.filled", color: 0x7a9aff, cooldown: 7)]
    static let strikeDamage: Float = 0.013, beamDamage: Float = 0.07, counterDamage: Float = 0.06      // (a fight of half a minute or so)
    /// How low its life goes before FINAL MOVE lights up.
    static let finalAt: Float = 0.15

    // MARK: Opening it

    struct Need: Identifiable { let id: String, icon: String, have: Int, total: Int; var done: Bool { have >= total } }
    /// What it asks for: everything.
    static var needs: [Need] {
        let icons = Game.iconNames.count - 1, outfits = Outfit.collectable.count
        return [Need(id: "App icons", icon: "app.badge.fill", have: (1...icons).filter(Shop.ownsIcon).count, total: icons),
                Need(id: "Photos", icon: "photo.stack.fill", have: Gallery.have(Shop.photos), total: Gallery.regular),
                Need(id: "Cities", icon: "globe.asia.australia.fill", have: Theme.owned(Shop.cities), total: Theme.picks.count),
                Need(id: "Outfits", icon: "tshirt.fill", have: Outfit.collectable.filter { Shop.ownsOutfit($0.rawValue) }.count, total: outfits),
                Need(id: "Achievements", icon: "rosette", have: Achievement.all.filter(\.done).count, total: Achievement.all.count)]
    }
    static var unlocked: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "lastRunOpen") { return true }      // `-lastRunOpen YES` (testing)
        #endif
        if completed || UserDefaults.standard.bool(forKey: "lastRun.open") { return true }      // once open, open for good: photos, icons or outfits added in an update do not shut it again
        guard needs.allSatisfy(\.done) else { return false }
        UserDefaults.standard.set(true, forKey: "lastRun.open"); return true
    }
    /// He has been to the end of the world.
    static var completed: Bool { get { UserDefaults.standard.bool(forKey: "lastRun.done") } set { UserDefaults.standard.set(newValue, forKey: "lastRun.done") } }

    /// What the screen shows: the outfit he has just put on, how far the fight has got, both lives, the last word called out, the attack
    /// coming, and when each skill was last used.
    struct Show: Equatable {
        var look: Int, started: Date, lookAt = Date.distantPast
        var stage = 0                                                       // 0 running, 1 the demon coming, 2 the fight, 3 FINAL MOVE waiting, 4 the final move
        var hp: Double = 1, heroHP: Double = 1, hitAt = Date.distantPast, hurtAt = Date.distantPast
        var callout = "", calloutRed = false, calloutAt = Date.distantPast
        var warnAt = Date.distantPast, warnKind = 0, warnFor: Double = 1      // an attack on its way: which, and how long until it lands
        var guide = false                                                   // the how-to-fight card is up (as the demon comes down)
        var skillAt = [Date](repeating: .distantPast, count: LastRun.skills.count)
    }
    static let videoName = "lastrun_thanks"
    /// The worlds whose own obstacles turn up on its roofs, by turns (World.special).
    static let specialsFrom: [Place] = [.newYork, .tokyo, .desMoines, .beijing, .paris, .london, .cairo, .starryNight, .lineCity, .ukiyoe, .inkWash, .blueprint, .comic]      // (not Glass World's or Code City's: their own shaders, a stall the first time each is drawn)
    /// Its world's skyline: every city's landmark, round the horizon (Game.buildLandmarks), straight ahead left to the portal.
    static let landmarks: [(name: String, az: Float, dist: Float, height: Float)] = [("lm_empire", -0.95, 31, 18.6), ("lm_tokyo", -0.62, 29, 16.2), ("lm_heaven", -0.36, 30, 9.2),
        ("lm_eiffel", 0.36, 29, 19.8), ("lm_bigben", 0.64, 30, 18), ("lm_eye", 0.95, 32, 10.6), ("lm_mosque", -1.25, 33, 11.2), ("lm_arc", 1.25, 31, 5.4), ("lm_cairotw", 1.55, 33, 17.8)]
    static var video: URL? { Bundle.main.url(forResource: videoName, withExtension: "mp4") }
    /// The final gift, given at the very end (his wish, 2026-10-20): a photo of him, kept for whoever gets there (not one of the gallery's:
    /// it is not counted in the photos the Last Run asks for).
    static let gift: UIImage? = Bundle.main.path(forResource: "lastrun_gift", ofType: "jpg").flatMap { UIImage(contentsOfFile: $0) }
    /// The gift is his: into his photos too (the gallery's last, Gallery.gift), and so onto the course.
    static func giveGift() { guard Gallery.count > Gallery.gift, !Shop.photos.contains(Gallery.gift) else { return }; var p = Shop.photos; p.insert(Gallery.gift); Shop.photos = p }
    /// The worlds before it (for the counts it shows).
    static var worlds: Int { Theme.all.count - 1 }
}

// MARK: - Over the run and the fight

/// Its own screen: the title; while he runs, the demon's coming and his photos flying by; in the fight, both lives, the attack on its
/// way, his skills - and FINAL MOVE.
struct LastRunHUD: View {
    let game: Game
    @ObservedObject var state: GameState
    var body: some View {
        if let s = state.lastRun {
            ZStack {
                if s.stage == 0 { PhotoRiver(started: s.started, chapterAt: .distantPast, chapter: 0) }
                if s.stage == 2 { Warning(at: s.warnAt, kind: s.warnKind, length: s.warnFor).id(s.warnAt) }
                VStack(spacing: 8) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("THE LAST RUN").font(display(18)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom)).shadow(color: .black.opacity(0.6), radius: 3)
                            if s.stage == 0 { ComingBar(started: s.started) }
                            if s.stage >= 1 { DemonBar(hp: s.hp, hitAt: s.hitAt).transition(.move(edge: .top).combined(with: .opacity)) }
                            if s.stage >= 2 { HeroBar(hp: s.heroHP, hurtAt: s.hurtAt).transition(.opacity) }
                        }
                        Spacer()
                        Button { game.setPaused(true) } label: { Image(systemName: "pause.fill").font(.system(size: 16, weight: .black)).foregroundStyle(.white).frame(width: 42, height: 42).background(Color.black.opacity(0.45), in: Circle()) }
                    }
                    .padding(.horizontal, 18).padding(.top, 8)
                    Spacer()
                    if s.stage == 0 { LookChip(look: s.look, at: s.lookAt, length: Double(LastRun.lookEvery) + 0.4).id(s.lookAt).padding(.bottom, 40) }
                    if s.stage == 2 || s.stage == 3 { FightPad(game: game, show: s).padding(.bottom, 26).transition(.move(edge: .bottom).combined(with: .opacity)) }
                }
                Callout(text: s.callout, red: s.calloutRed, at: s.calloutAt).id(s.calloutAt)
                if s.guide { FightGuide { game.fightGuideDone() }.transition(.scale(scale: 0.9).combined(with: .opacity)).zIndex(3) }
                Hurt(at: s.hurtAt).id(s.hurtAt)
                LastRunTitle(start: s.started)
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: s.stage)
        }
    }
}

/// While he runs: the demon is coming, and how soon.
struct ComingBar: View {
    let started: Date
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { tl in
            let k = min(1, tl.date.timeIntervalSince(started) / Double(LastRun.runFor))
            VStack(alignment: .leading, spacing: 3) {
                Label(T("THE INNER DEMON IS COMING"), systemImage: "flame.fill").font(.system(size: 10, weight: .black, design: .rounded)).tracking(1).foregroundStyle(hex(0xff6a7a)).lineLimit(1).fixedSize()
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.5))
                    Capsule().fill(LinearGradient(colors: [gold, hex(0xff3a4a)], startPoint: .leading, endPoint: .trailing)).frame(width: 220 * k)
                }
                .frame(width: 220, height: 7)
            }
        }
    }
}

/// His life in the fight.
struct HeroBar: View {
    let hp: Double, hurtAt: Date
    var body: some View {
        Brief(start: hurtAt, length: 0.25) { h in
            let jolt = h < 0.25 ? sin(h * 80) * 4 * (1 - h / 0.25) : 0
            VStack(alignment: .leading, spacing: 3) {
                Label("BRUCE", systemImage: "heart.fill").font(.system(size: 10, weight: .black, design: .rounded)).tracking(2).foregroundStyle(hex(0x7dff9a))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.55))
                    Capsule().fill(LinearGradient(colors: [hex(0x7dff9a), hex(0x2ab86a)], startPoint: .top, endPoint: .bottom)).frame(width: max(0, 170 * hp)).animation(.easeOut(duration: 0.25), value: hp)
                }
                .frame(width: 170, height: 8).overlay(Capsule().stroke(hex(0x7dff9a).opacity(0.6), lineWidth: 1))
            }
            .offset(x: jolt)
        }
    }
}

/// An attack on its way: what it is, the way to escape it, and a ring closing in on the moment it lands.
struct Warning: View {
    let at: Date, kind: Int, length: Double
    var body: some View {
        Brief(start: at, length: length) { t in
            if t >= 0, t < length {
                let k = t / length
                ZStack {
                    RadialGradient(colors: [.clear, hex(0xff1a3a).opacity(Calm.on ? 0.4 : 0.35 + 0.25 * sin(t * 20))], center: .center, startRadius: 160, endRadius: 520).ignoresSafeArea()      // (Reduce Flashing: a steady glow)
                    VStack(spacing: 6) {
                        ZStack {
                            Circle().stroke(hex(0xff3a4a).opacity(0.35), lineWidth: 4).frame(width: 74, height: 74)
                            Circle().trim(from: 0, to: 1 - k).stroke(hex(0xff3a4a), style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 74, height: 74)
                            Image(systemName: ["flame.fill", "burst.fill", "exclamationmark.triangle.fill"][max(0, min(2, kind))]).font(.system(size: 28, weight: .black)).foregroundStyle(.white)
                        }
                        Text(T(["FIREBALL - DODGE!", "SLAM - DODGE!", "LASER - DODGE OR BLOCK!"][max(0, min(2, kind))])).font(display(22)).foregroundStyle(.white)
                            .shadow(color: hex(0xff1a3a), radius: 8).shadow(color: .black.opacity(0.6), radius: 0, x: 2, y: 3)
                    }
                    .offset(y: 40)
                }
                .allowsHitTesting(false)
            }
        }
    }
}

/// His skills, and FINAL MOVE once the demon is nearly beaten.
struct FightPad: View {
    let game: Game, show: LastRun.Show
    var body: some View {
        VStack(spacing: 14) {
            if show.stage == 3 { FinalButton { game.finalMove() } }
            HStack(spacing: 12) {
                ForEach(LastRun.skills.indices, id: \.self) { k in SkillButton(skill: LastRun.skills[k], usedAt: show.skillAt[k], big: k == 0) { game.fightSkill(k) } }
            }
            .opacity(show.stage == 3 ? 0.5 : 1)
        }
    }
}

/// A skill: its icon in a disc of its colour, the ring of time going round as it comes back, its name under it.
struct SkillButton: View {
    let skill: LastRun.Skill, usedAt: Date
    var big = false
    let act: () -> Void
    var body: some View {
        Brief(start: usedAt, length: skill.cooldown) { t in
            let k = min(1, t / skill.cooldown), ready = k >= 1, size: CGFloat = big ? 78 : 66
            Button(action: act) {
                VStack(spacing: 4) {
                    ZStack {
                        Circle().fill(LinearGradient(colors: [hex(skill.color), hex(skill.color).opacity(0.55)], startPoint: .top, endPoint: .bottom)).opacity(ready ? 1 : 0.35)
                        Circle().trim(from: 0, to: k).stroke(Color.white, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90)).padding(2)
                        Image(systemName: skill.icon).font(.system(size: size * 0.38, weight: .black)).foregroundStyle(ready ? ink : .white.opacity(0.7))
                    }
                    .frame(width: size, height: size).shadow(color: ready ? hex(skill.color).opacity(0.8) : .clear, radius: 10)
                    Text(T(skill.name)).font(.system(size: 9, weight: .black, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6).frame(width: 80)
                }
            }
            .buttonStyle(.plain)
        }
    }
}

/// FINAL MOVE: big, gold, pulsing, a rainbow running round it.
struct FinalButton: View {
    let act: () -> Void
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince1970, pulse = 1 + 0.05 * sin(t * 6)
            Button(action: act) {
                HStack(spacing: 10) {
                    Image(systemName: "star.circle.fill").font(.system(size: 26, weight: .black))
                    Text(T("FINAL MOVE")).font(display(28))
                    Image(systemName: "star.circle.fill").font(.system(size: 26, weight: .black))
                }
                .foregroundStyle(ink).padding(.horizontal, 26).frame(height: 66)
                .background(LinearGradient(colors: [hex(0xfff4b0), gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
                .overlay(LegendBorder(colors: Outfit.mythicColors, width: 4).clipShape(Capsule()))
                .shadow(color: gold.opacity(0.9), radius: 18)
            }
            .buttonStyle(.plain)
            .scaleEffect(pulse)
        }
    }
}

/// THE LAST RUN, slammed onto the screen as the run begins, with what it holds, and then flung past.
struct LastRunTitle: View {
    let start: Date
    static let length = 4.4
    var body: some View {
        Brief(start: start, length: Self.length) { t in
            if t < Self.length {
                let slam = min(1, t / 0.45), out = max(0, (t - 3.5) / 0.9), k = 1 - pow(1 - slam, 3)
                GeometryReader { geo in ZStack {
                    Canvas { ctx, size in                                   // light rays turning behind it
                        let o = CGPoint(x: size.width / 2, y: size.height * 0.36), R = hypot(size.width, size.height)
                        for i in 0..<28 {
                            let a = Double(i) / 28 * 2 * .pi + t * 0.5, d = 0.035
                            var p = Path(); p.move(to: o)
                            p.addLine(to: CGPoint(x: o.x + cos(a - d) * R, y: o.y + sin(a - d) * R)); p.addLine(to: CGPoint(x: o.x + cos(a + d) * R, y: o.y + sin(a + d) * R)); p.closeSubpath()
                            ctx.fill(p, with: .color(gold.opacity(0.13 * slam * (1 - out))))
                        }
                        for r in [0.0, 0.18, 0.36] where t > r {               // shockwaves as it lands
                            let e = min(1, (t - r) / 1.1), rr = e * R * 0.7
                            ctx.stroke(Path(ellipseIn: CGRect(x: o.x - rr, y: o.y - rr, width: rr * 2, height: rr * 2)), with: .color(.white.opacity(0.7 * (1 - e))), lineWidth: 6 * (1 - e) + 1)
                        }
                    }
                    VStack(spacing: 10) {
                        Text("THE LAST RUN").font(display(54)).foregroundStyle(LinearGradient(colors: [.white, gold, accent], startPoint: .top, endPoint: .bottom))
                            .shadow(color: gold.opacity(0.9), radius: 18).shadow(color: .black.opacity(0.6), radius: 0, x: 3, y: 4).lineLimit(1).minimumScaleFactor(0.5)
                        Text(String(format: T("%d WORLDS · %d PHOTOS · %d OUTFITS · %d ACHIEVEMENTS"), LastRun.worlds, Gallery.count, Outfit.collectable.count, Achievement.all.count))
                            .font(.system(size: 12, weight: .black, design: .rounded)).tracking(1).foregroundStyle(.white).opacity(min(1, max(0, (t - 0.7) / 0.5)))
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text(T("One last run through everything")).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(gold).opacity(min(1, max(0, (t - 1.3) / 0.5)))
                    }
                    .padding(.horizontal, 20)
                    .scaleEffect((2.6 - 1.6 * k) * (1 + out * 2.2)).opacity((t < 0.06 ? 0 : 1) * (1 - out))
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.36)
                } }
                .ignoresSafeArea()
            }
        }
        .allowsHitTesting(false)
    }
}

/// The inner demon's life, a red bar under the way round, shaken and lit white each time he lands a blow.
struct DemonBar: View {
    let hp: Double, hitAt: Date
    var body: some View {
        Brief(start: hitAt, length: 0.2) { h in
            let flash = max(0, 1 - h / 0.18), jolt = h < 0.2 ? sin(h * 90) * 3 * (1 - h / 0.2) : 0
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: "flame.fill").font(.system(size: 10, weight: .black)).foregroundStyle(hex(0xff3a4a))
                    Text(T("THE INNER DEMON")).font(.system(size: 10, weight: .black, design: .rounded)).tracking(2).foregroundStyle(hex(0xff6a7a))
                }
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.55))
                    GeometryReader { g in
                        Capsule().fill(LinearGradient(colors: [hex(0xff1a3a), hex(0x8a0010)], startPoint: .top, endPoint: .bottom)).frame(width: max(0, g.size.width * hp))
                            .overlay(Capsule().fill(Color.white.opacity(flash)).frame(width: max(0, g.size.width * hp)), alignment: .leading)
                            .animation(.easeOut(duration: 0.25), value: hp)
                    }
                }
                .frame(width: 230, height: 9).overlay(Capsule().stroke(hex(0xff3a4a).opacity(0.7), lineWidth: 1))
            }
            .offset(x: jolt)
        }
    }
}

/// A word across the middle of the screen for a moment: gold for him, red for the demon.
struct Callout: View {
    let text: String, red: Bool, at: Date
    var body: some View {
        Brief(start: at, length: 1.4) { t in
            if !text.isEmpty, t < 1.4 {
                let pop = min(1, t / 0.18), fade = max(0, (t - 1.0) / 0.4)
                let size: Double = 1.6 - 0.6 * (1 - pow(1 - pop, 3))
                Text(T(text)).font(display(34)).foregroundStyle(red ? AnyShapeStyle(LinearGradient(colors: [.white, hex(0xff3a4a)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom)))
                    .shadow(color: red ? hex(0xff1a3a) : gold, radius: 12).shadow(color: .black.opacity(0.6), radius: 0, x: 3, y: 4)
                    .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 24)
                    .scaleEffect(size).opacity(min(1, t / 0.08) * (1 - fade))
                    .offset(y: 40)
            }
        }
        .allowsHitTesting(false)
    }
}

/// The edges of the screen gone red for a moment: the demon's fire caught him.
struct Hurt: View {
    let at: Date
    var body: some View {
        Brief(start: at, length: 0.5) { t in
            if t < 0.5 {
                RadialGradient(colors: [.clear, hex(0xff1a3a).opacity(0.75 * (1 - t / 0.5))], center: .center, startRadius: 120, endRadius: 520).ignoresSafeArea()
            }
        }
        .allowsHitTesting(false)
    }
}

/// The outfit he has just put on, bounced up under him, then gone.
struct LookChip: View {
    let look: Int, at: Date
    var length: Double = 2.8
    var body: some View {
        Brief(start: at, length: length) { t in
            let o = Outfit(rawValue: look) ?? .none
            if t < length, o != .none {
                let pop: Double = min(1, t / 0.25), fade: Double = max(0, (t - (length - 0.35)) / 0.35)
                let size: Double = 0.6 + 0.4 * (1 - pow(1 - pop, 3)) + (pop < 1 ? 0.12 * sin(pop * .pi) : 0), alpha: Double = min(1, t / 0.15) * (1 - fade)
                let cols: [Color] = o.colors.map { hex($0) }, glow: Color = hex(o.glow)
                HStack(spacing: 10) {
                    Image(systemName: o.symbol).font(.system(size: 20, weight: .bold)).foregroundStyle(.white).frame(width: 38, height: 38)
                        .background(LinearGradient(colors: cols, startPoint: .top, endPoint: .bottom), in: Circle()).shadow(color: glow, radius: 8)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(T("NOW WEARING")).font(.system(size: 10, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white.opacity(0.7))
                        Text(T(o.name)).font(display(20)).foregroundStyle(glow).lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
                .padding(.leading, 8).padding(.trailing, 18).padding(.vertical, 6)
                .background(Color.black.opacity(0.55), in: Capsule()).overlay(Capsule().stroke(glow.opacity(0.8), lineWidth: 1.5))
                .scaleEffect(size).opacity(alpha)
            }
        }
        .allowsHitTesting(false)
    }
}

/// His photos, every one of them, flying out of the distance past the edges of the screen as he runs - and a burst of them each time
/// a new world begins.
struct PhotoRiver: View {
    let started: Date, chapterAt: Date, chapter: Int
    static let every = 0.8, life = 3.2, burst = 8
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { tl in      // (30 a second is plenty for paper flying by)
            Canvas { ctx, size in
                let now = tl.date, t = now.timeIntervalSince(started), w = size.width, h = size.height, o = CGPoint(x: w / 2, y: h * 0.42)
                guard Gallery.count > 0, t > LastRunTitle.length - 1 else { return }
                func card(_ i: Int, at p: CGPoint, scale: CGFloat, turn: Double, alpha: Double) {
                    guard let img = Gallery.tiny(i % Gallery.regular) else { return }
                    let side: CGFloat = 70 * scale, ratio = img.size.height / max(1, img.size.width)
                    let pw = side, ph = side * min(1.4, max(0.7, ratio))
                    var c = ctx; c.opacity = alpha
                    c.translateBy(x: p.x, y: p.y); c.rotate(by: .degrees(turn))
                    let frame = CGRect(x: -pw / 2 - 5 * scale, y: -ph / 2 - 5 * scale, width: pw + 10 * scale, height: ph + 22 * scale)
                    c.fill(Path(roundedRect: frame.offsetBy(dx: 3 * scale, dy: 5 * scale), cornerRadius: 3), with: .color(.black.opacity(0.35)))
                    c.fill(Path(roundedRect: frame, cornerRadius: 3), with: .color(Color(white: 0.97)))
                    c.draw(Image(uiImage: img), in: CGRect(x: -pw / 2, y: -ph / 2, width: pw, height: ph))
                }
                func hash(_ k: Int) -> Double { let x = sin(Double(k) * 12.9898) * 43758.5453; return x - floor(x) }
                // the stream: one every `every` seconds, left and right in turn, from the vanishing point out past the edge
                let k1 = Int(t / Self.every), k0 = max(0, k1 - Int(Self.life / Self.every) - 1)
                for k in k0...k1 {
                    let a = (t - Double(k) * Self.every) / Self.life
                    guard a >= 0, a <= 1 else { continue }
                    let e = a * a, left = k % 2 == 0, ty = h * (0.18 + 0.7 * hash(k))
                    let target = CGPoint(x: left ? -w * 0.25 : w * 1.25, y: ty)
                    let p = CGPoint(x: o.x + (target.x - o.x) * e, y: o.y + (target.y - o.y) * e)
                    card(k * 7, at: p, scale: 0.12 + 1.9 * e, turn: (left ? -1 : 1) * (6 + 16 * hash(k + 99)) * a, alpha: min(1, a / 0.12) * min(1, (1 - a) / 0.1))
                }
                // a new world: a ring of them bursting out from the middle
                let b = now.timeIntervalSince(chapterAt)
                if b >= 0 && b < 1.6 && chapter > 0 {
                    let e = 1 - pow(1 - b / 1.6, 2)
                    for j in 0..<Self.burst {
                        let ang = Double(j) / Double(Self.burst) * 2 * .pi + Double(chapter)
                        let r = e * hypot(w, h) * 0.62
                        card(chapter * 13 + j * 5, at: CGPoint(x: o.x + cos(ang) * r, y: o.y + sin(ang) * r * 0.9), scale: 0.4 + 1.2 * e, turn: ang * 30, alpha: min(1, b / 0.1) * (1 - e * e))
                    }
                }
            }
        }
        .ignoresSafeArea().allowsHitTesting(false)
        .onAppear { Gallery.warmTiny(Array(0..<Gallery.regular)) }          // every photo made small ahead, so none waits (Game starts it with the run)
    }
}

// MARK: - The end of the world

/// The finale, over everything: the screen bursts into light at the end of the world, his thank-you video, the last line, and the
/// world marked COMPLETED. BACK TO MENU ends it (Game.finishLastRun).
struct LastRunFinale: View {
    let game: Game
    @ObservedObject var state: GameState
    enum Stage { case end, video, words, gift, done }
    @State private var stage: Stage = .end
    @State private var at = Date()
    @State private var player: AVPlayer?
    @Environment(\.scenePhase) private var scene
    static let endLength = 3.4
    static let words = "Hope you all have a great day."

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch stage {
            case .end: TheEnd(start: at)
            case .video:
                if let player { PlayerLayer(player: player).ignoresSafeArea().transition(.opacity) }
                VStack { Spacer(); HStack { Spacer()
                    Button { next() } label: { Text(T("SKIP")).font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.75)).padding(.horizontal, 12).frame(height: 30).background(Color.black.opacity(0.4), in: Capsule()) }
                }}
                .padding(20)
            case .words: LastWords(start: at)
            case .gift: GiftReveal(start: at) { next() }.transition(.opacity)      // the final gift: his photo
            case .done: Completed(start: at) { game.finishLastRun() }
            }
            if stage == .video { WhiteIn(start: at) }                       // the light the end of the world left, fading off the video
        }
        .contentShape(Rectangle()).onTapGesture {}
        .onAppear {
            at = Date(); Sound.shared.play(.best); Sound.shared.play(.warp); Gallery.warmTiny(Array(0..<Gallery.regular))      // (his photos, ready to be pulled round the ring)
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.endLength) { if stage == .end { next() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification)) { n in
            if stage == .video, (n.object as? AVPlayerItem) === player?.currentItem { next() }
        }
        .onChange(of: scene) { _, s in if stage == .video { if s == .active { player?.play() } else { player?.pause() } } }
    }
    /// On to the next part.
    private func next() {
        withAnimation(.easeInOut(duration: 0.5)) {
            switch stage {
            case .end:
                if let url = LastRun.video {
                    let p = AVPlayer(url: url); p.isMuted = !Sound.shared.enabled; player = p
                    Sound.shared.pause(true)                                // the game's music stops: this is his
                    stage = .video; at = Date(); p.play()
                } else { stage = .words; at = Date(); scheduleDone() }
            case .video: player?.pause(); stage = .words; at = Date(); scheduleDone()
            case .words: stage = .gift; at = Date(); Sound.shared.pause(false); Sound.shared.play(.heart)
            case .gift: stage = .done; at = Date(); Sound.shared.play(.best)
            case .done: break
            }
        }
    }
    private func scheduleDone() {
        let typed = Double(Self.words.count) * LastWords.perLetter + 3.2
        DispatchQueue.main.asyncAfter(deadline: .now() + typed) { if stage == .words { next() } }
    }
}

/// The video, filling the screen, with no controls.
private struct PlayerLayer: UIViewRepresentable {
    let player: AVPlayer
    final class View: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    func makeUIView(context: Context) -> View { let v = View(); v.playerLayer.player = player; v.playerLayer.videoGravity = .resizeAspectFill; v.backgroundColor = .black; return v }
    func updateUIView(_ v: View, context: Context) { v.playerLayer.player = player }
}

/// White going off the start of the video.
private struct WhiteIn: View {
    let start: Date
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(start)
            Color.white.opacity(max(0, 1 - t / 0.9)).ignoresSafeArea()
        }
        .allowsHitTesting(false)
    }
}

/// Through the finish: a flash, then space opening into a golden ring, his photos pulled round and into it, THE FINISH LINE - and the
/// ring swallowing the screen in light, into his video.
private struct TheEnd: View {
    let start: Date
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(start)
            Canvas { ctx, size in
                let w = size.width, h = size.height, o = CGPoint(x: w / 2, y: h * 0.44), R = hypot(w, h)
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(Gradient(colors: [hex(0x05030f), hex(0x1a0a3a), hex(0x05030f)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
                func hash(_ k: Int) -> Double { let x = sin(Double(k) * 78.233) * 43758.5453; return x - floor(x) }
                for k in 0..<160 {                                          // stars streaming out of the middle
                    let a = hash(k) * 2 * .pi, sp = 0.25 + hash(k + 500), d = ((t * sp * 0.5 + hash(k + 900)).truncatingRemainder(dividingBy: 1))
                    let r0 = d * d * R * 0.75, r1 = r0 + 6 + d * 40
                    var p = Path(); p.move(to: CGPoint(x: o.x + cos(a) * r0, y: o.y + sin(a) * r0)); p.addLine(to: CGPoint(x: o.x + cos(a) * r1, y: o.y + sin(a) * r1))
                    ctx.stroke(p, with: .color(.white.opacity(0.25 + 0.75 * d)), lineWidth: 1 + 2 * d)
                }
                for i in 0..<36 {                                           // light rays turning
                    let a = Double(i) / 36 * 2 * .pi - t * 0.35, dd = 0.03
                    var p = Path(); p.move(to: o); p.addLine(to: CGPoint(x: o.x + cos(a - dd) * R, y: o.y + sin(a - dd) * R)); p.addLine(to: CGPoint(x: o.x + cos(a + dd) * R, y: o.y + sin(a + dd) * R)); p.closeSubpath()
                    ctx.fill(p, with: .color(gold.opacity(0.08)))
                }
                let grow = min(1, max(0, (t - 2.6) / 0.8)), ring = 92 + 30 * sin(t * 2) * 0.2 + grow * grow * R
                ctx.fill(Path(ellipseIn: CGRect(x: o.x - ring * 1.6, y: o.y - ring * 1.6, width: ring * 3.2, height: ring * 3.2)),
                         with: .radialGradient(Gradient(colors: [gold.opacity(0.45), .clear]), center: o, startRadius: ring * 0.6, endRadius: ring * 1.6))
                ctx.fill(Path(ellipseIn: CGRect(x: o.x - ring, y: o.y - ring, width: ring * 2, height: ring * 2)),
                         with: .radialGradient(Gradient(colors: [.white, hex(0xfff2c0), gold, accent]), center: o, startRadius: 0, endRadius: ring))
                for k in 0..<3 { let rr = ring + 10 + CGFloat(k) * 14 + CGFloat((t * 30).truncatingRemainder(dividingBy: 14))
                    ctx.stroke(Path(ellipseIn: CGRect(x: o.x - rr, y: o.y - rr, width: rr * 2, height: rr * 2)), with: .color(.white.opacity(0.5 - Double(k) * 0.15)), lineWidth: 2) }
                if grow < 1, Gallery.count > 0 {                            // his photos, round and round and in
                    for j in 0..<30 {
                        let life = 3.0, a0 = (t * 0.9 + Double(j) / 30 * life).truncatingRemainder(dividingBy: life) / life
                        let r = (1 - a0) * min(w, h) * 0.62 + ring * 0.6, ang = Double(j) * 2.4 + a0 * 6
                        guard let img = Gallery.tiny((j * 11) % Gallery.regular) else { continue }
                        let s = 46 * (1 - a0 * 0.8)
                        var c = ctx; c.opacity = min(1, (1 - a0) * 3) * (1 - grow)
                        c.translateBy(x: o.x + cos(ang) * r, y: o.y + sin(ang) * r * 0.75); c.rotate(by: .radians(ang))
                        c.fill(Path(CGRect(x: -s / 2 - 3, y: -s / 2 - 3, width: s + 6, height: s + 12)), with: .color(.white))
                        c.draw(Image(uiImage: img), in: CGRect(x: -s / 2, y: -s / 2, width: s, height: s))
                    }
                }
                let flash = max(0, 1 - t / 0.5) + grow * grow                // white at the start (the world going) and at the end (into the video)
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(min(1, flash))))
            }
            .overlay {
                let show = min(1, max(0, (t - 0.6) / 0.5)) * (1 - min(1, max(0, (t - 2.4) / 0.4)))
                VStack(spacing: 8) {
                    Text(T("THE END OF THE WORLD")).font(display(26)).foregroundStyle(.white).tracking(1 + 5 * (1 - show)).shadow(color: gold, radius: 14).lineLimit(1).minimumScaleFactor(0.4)
                        .frame(maxWidth: 340)
                    Text(T("Every Bruce, together.")).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(gold)
                }
                .padding(.horizontal, 24).opacity(show).offset(y: 170)
            }
        }
        .ignoresSafeArea().allowsHitTesting(false)
    }
}

/// The last line, typed out a letter at a time, warm on black.
private struct LastWords: View {
    let start: Date
    static let perLetter = 0.07
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(start) - 0.6, n = max(0, min(LastRunFinale.words.count, Int(t / Self.perLetter)))
            ZStack {
                Canvas { ctx, size in                                       // a few sparks rising
                    func hash(_ k: Int) -> Double { let x = sin(Double(k) * 39.346) * 43758.5453; return x - floor(x) }
                    for k in 0..<40 {
                        let y = size.height * (1 - ((t * 0.06 * (0.5 + hash(k)) + hash(k + 40)).truncatingRemainder(dividingBy: 1)))
                        let x = size.width * hash(k + 80) + 8 * sin(t + Double(k))
                        ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 3, height: 3)), with: .color(gold.opacity(0.5 * hash(k + 120))))
                    }
                }
                Text(String(LastRunFinale.words.prefix(n))).font(display(30)).foregroundStyle(.white).multilineTextAlignment(.center)
                    .shadow(color: gold.opacity(0.8), radius: 12).padding(.horizontal, 30)
            }
        }
        .ignoresSafeArea().allowsHitTesting(false)
    }
}

/// The world marked done: COMPLETED stamped across it, all he gathered, and the way back.
private struct Completed: View {
    let start: Date
    let back: () -> Void
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(start), stamp = min(1, max(0, (t - 0.5) / 0.3)), k = 1 - pow(1 - stamp, 3)
            VStack(spacing: 18) {
                Spacer()
                Text("THE LAST RUN").font(display(46)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom)).shadow(color: gold.opacity(0.6), radius: 14)
                    .opacity(min(1, t / 0.4)).lineLimit(1).minimumScaleFactor(0.5)
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 30, weight: .bold))
                    Text(T("COMPLETED")).font(display(36))
                }
                .foregroundStyle(ink).padding(.horizontal, 22).frame(height: 64).background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white, lineWidth: 3))
                .rotationEffect(.degrees(-6)).scaleEffect(2.4 - 1.4 * k).opacity(stamp).shadow(color: gold.opacity(0.7), radius: 20)
                VStack(spacing: 10) {
                    stat("globe.asia.australia.fill", LastRun.worlds, T("worlds"), t, 1.0)
                    stat("photo.stack.fill", Gallery.count, T("photos"), t, 1.2)
                    stat("tshirt.fill", Outfit.collectable.count, T("outfits"), t, 1.4)
                    stat("rosette", Achievement.all.count, T("achievements"), t, 1.6)
                }
                .padding(.top, 10)
                Text(T("Thank you for playing.")).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.8)).opacity(min(1, max(0, (t - 2.0) / 0.5)))
                Spacer()
                Button(action: back) {
                    Text(T("BACK TO MENU")).font(display(22)).foregroundStyle(ink).frame(maxWidth: .infinity).frame(height: 56)
                        .background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
                }
                .padding(.horizontal, 40).padding(.bottom, 40).opacity(min(1, max(0, (t - 2.2) / 0.4)))
            }
        }
    }
    private func stat(_ icon: String, _ n: Int, _ what: String, _ t: Double, _ from: Double) -> some View {
        let shown = Int(Double(n) * min(1, max(0, (t - from) / 0.6)))
        return HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 16, weight: .bold)).foregroundStyle(gold).frame(width: 24)
            Text("\(shown)").font(display(24)).foregroundStyle(.white).monospacedDigit().frame(width: 60, alignment: .trailing)
            Text(what).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.8)).frame(width: 130, alignment: .leading)
        }
        .opacity(min(1, max(0, (t - from) / 0.3)))
    }
}

// MARK: - Finding it

/// In Settings, under City Style: the Last Run - what it still asks for while it is shut, or the way in once it is open.
struct LastRunCard: View {
    let game: Game
    @ObservedObject var state: GameState
    @State private var seeGift = UserDefaults.standard.bool(forKey: "giftView")      // (`-giftView YES`: open straight away, for testing)
    var body: some View {
        let open = state.lastRunUnlocked, needs = LastRun.needs
        ZStack {
            mosaic.opacity(open ? 0.55 : 0.25)
            LinearGradient(colors: [.black.opacity(0.2), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("THE LAST RUN").font(display(28)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom)).shadow(color: gold.opacity(0.6), radius: 8)
                    Spacer()
                    if LastRun.completed { Label(T("COMPLETED"), systemImage: "checkmark.seal.fill").font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 8).frame(height: 24).background(gold, in: Capsule()) }
                    else if !open { Image(systemName: "lock.fill").font(.system(size: 18, weight: .black)).foregroundStyle(.white.opacity(0.8)) }
                }
                Text(T(open ? "Every world, every photo, every outfit - one last run." : "Opens when everything is yours: every app icon, photo, city, outfit and achievement."))
                    .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                if open {
                    Button { game.setSettings(false); game.startLastRun() } label: {
                        Label(T(LastRun.completed ? "RUN IT AGAIN" : "START THE LAST RUN"), systemImage: "play.fill").font(display(18)).foregroundStyle(ink).frame(maxWidth: .infinity).frame(height: 46)
                            .background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
                    }
                    .buttonStyle(Press())
                    if LastRun.completed {                                  // done: the gift he was given, to look at again
                        Button { seeGift = true } label: {
                            HStack(spacing: 10) {
                                Group { if let g = LastRun.gift { Image(uiImage: g).resizable().scaledToFill() } else { Color.gray } }.frame(width: 38, height: 38).clipShape(RoundedRectangle(cornerRadius: 6))
                                Label(T("THE FINAL GIFT"), systemImage: "gift.fill").font(.system(size: 14, weight: .black, design: .rounded)).foregroundStyle(gold)
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .black)).foregroundStyle(.white.opacity(0.6))
                            }
                            .padding(8).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(Press())
                    }
                } else {
                    VStack(spacing: 7) { ForEach(needs) { n in need(n) } }
                }
            }
            .padding(16)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(LegendBorder(colors: Outfit.mythicColors, width: open ? 3 : 1.5).opacity(open ? 1 : 0.5))
        .padding(.horizontal, 16)
        .fullScreenCover(isPresented: $seeGift) { GiftViewer { seeGift = false }.statusBarHidden() }
    }
    private func need(_ n: LastRun.Need) -> some View {
        HStack(spacing: 8) {
            Image(systemName: n.done ? "checkmark.circle.fill" : n.icon).font(.system(size: 13, weight: .bold)).foregroundStyle(n.done ? gold : .white.opacity(0.75)).frame(width: 20)
            Text(T(n.id)).font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(.white).frame(width: 100, alignment: .leading)
            GeometryReader { g in ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.15))
                Capsule().fill(n.done ? AnyShapeStyle(gold) : AnyShapeStyle(LinearGradient(colors: [gold, accent], startPoint: .leading, endPoint: .trailing))).frame(width: g.size.width * CGFloat(min(n.have, n.total)) / CGFloat(max(1, n.total)))
            } }
            .frame(height: 6)
            Text("\(min(n.have, n.total))/\(n.total)").font(.system(size: 11, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(.white.opacity(0.7)).frame(width: 52, alignment: .trailing)
        }
    }
    /// Every city's postcard, small, side by side: all of them, under one title.
    private var mosaic: some View {
        GeometryReader { g in
            let cols = 4, side = g.size.width / CGFloat(cols)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(side), spacing: 0), count: cols), spacing: 0) {
                ForEach(Theme.picks, id: \.self) { i in
                    Group { if let img = CityCards.image(i) { Image(uiImage: img).resizable().scaledToFill() } else { Color.white.opacity(0.1) } }
                        .frame(width: side, height: side * 0.75).clipped()
                }
            }
        }
    }
}

// MARK: - The final gift

/// After the last line: a present. A box that shakes until it is tapped; then the lid flies, the light pours out, and his photo comes
/// out of it as a polaroid with a word from him.
struct GiftReveal: View {
    let start: Date
    let done: () -> Void
    @State private var openedAt: Date?
    var body: some View {
        TimelineView(.animation) { tl in
            let now = tl.date, t = now.timeIntervalSince(start), o = openedAt.map { now.timeIntervalSince($0) }
            ZStack {
                Canvas { ctx, size in                                       // rays turning, stronger once it is open; sparkles drifting
                    let c = CGPoint(x: size.width / 2, y: size.height * 0.46), R = hypot(size.width, size.height)
                    let strength = o.map { min(1, $0 / 0.4) } ?? 0.25
                    for i in 0..<24 {
                        let a = Double(i) / 24 * 2 * .pi + t * 0.3, d = 0.05
                        var p = Path(); p.move(to: c); p.addLine(to: CGPoint(x: c.x + cos(a - d) * R, y: c.y + sin(a - d) * R)); p.addLine(to: CGPoint(x: c.x + cos(a + d) * R, y: c.y + sin(a + d) * R)); p.closeSubpath()
                        ctx.fill(p, with: .color(gold.opacity(0.12 * strength)))
                    }
                    for k in 0..<60 {
                        let hx = Double(abs((k &* 7919) % 1000)) / 1000, hy = Double(abs((k &* 104729) % 1000)) / 1000
                        let y = (hy * size.height - t * 30 * (0.5 + hx)).truncatingRemainder(dividingBy: size.height), yy = y < 0 ? y + size.height : y
                        let r = 1.5 + 2 * hx
                        ctx.fill(Path(ellipseIn: CGRect(x: hx * size.width - r, y: yy - r, width: r * 2, height: r * 2)), with: .color(gold.opacity(0.3 + 0.5 * (0.5 + 0.5 * sin(t * 3 + Double(k))))))
                    }
                    if let o, o < 2.5 {                                     // paper flung out of the box
                        let cols: [Color] = [gold, hex(0xff6fae), hex(0x7df9ff), hex(0x8a5cff), .white]
                        for k in 0..<70 {
                            let a = Double(k) / 70 * 2 * .pi + Double(k % 7), sp = 260 + Double(k % 9) * 40
                            let x = c.x + cos(a) * sp * o, y = c.y + sin(a) * sp * o * 0.8 + 300 * o * o
                            var cc = ctx; cc.opacity = max(0, 1 - o / 2.5); cc.translateBy(x: x, y: y); cc.rotate(by: .radians(o * 6 + Double(k)))
                            cc.fill(Path(CGRect(x: -4, y: -2.5, width: 8, height: 5)), with: .color(cols[k % cols.count]))
                        }
                    }
                }
                .ignoresSafeArea()
                if let o { opened(o) } else { closed(t) }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if openedAt == nil { open() } }
        .onAppear {
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "autopilot") { DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { open() }; DispatchQueue.main.asyncAfter(deadline: .now() + 5) { done() } }      // (self-play: it opens itself)
            #endif
        }
    }
    private func open() {
        guard openedAt == nil else { return }
        LastRun.giveGift()                                                  // his now: in the gallery too
        openedAt = Date(); Sound.shared.play(.legend); Sound.shared.play(.firework); Haptics.win()
    }
    /// The box, shaking now and then, and what it says.
    private func closed(_ t: Double) -> some View {
        let shakeK = max(0, sin(t * 2.2)) > 0.92 ? sin(t * 60) * 6 : 0
        return VStack(spacing: 18) {
            Text(T("ONE LAST THING...")).font(.system(size: 15, weight: .black, design: .rounded)).tracking(3).foregroundStyle(.white.opacity(0.75)).opacity(min(1, t / 0.6))
            Text(T("A FINAL GIFT FOR YOU")).font(display(30)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom)).shadow(color: gold.opacity(0.6), radius: 12)
                .opacity(min(1, max(0, (t - 0.4) / 0.6))).multilineTextAlignment(.center)
            GiftBox(lid: 0).frame(width: 170, height: 170).rotationEffect(.degrees(shakeK)).scaleEffect(0.6 + 0.4 * min(1, t / 0.5)).shadow(color: gold.opacity(0.7), radius: 24)
            Text(T("TAP TO OPEN")).font(.system(size: 15, weight: .black, design: .rounded)).tracking(2).foregroundStyle(gold).opacity(t > 1.2 ? 0.5 + 0.5 * sin(t * 4) : 0)
        }
        .padding(.horizontal, 24)
    }
    /// Open: the lid gone, his photo out of the box as a polaroid, his word under it, and the way on.
    private func opened(_ o: Double) -> some View {
        let pop = min(1, o / 0.7), k = 1 - pow(1 - pop, 3)
        return VStack(spacing: 18) {
            Text(T("A FINAL GIFT")).font(display(30)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom)).shadow(color: gold.opacity(0.6), radius: 12).opacity(k)
            ZStack {
                GiftBox(lid: min(1, o / 0.5)).frame(width: 150, height: 150).opacity(max(0, 1 - o / 0.6)).offset(y: 90)
                Polaroid(image: LastRun.gift, caption: T("From me, to you."))
                    .frame(width: 270).scaleEffect(0.2 + 0.8 * k).rotationEffect(.degrees(-8 * (1 - k) - 4)).offset(y: 60 * (1 - k)).opacity(min(1, o / 0.2))
                    .shadow(color: .black.opacity(0.5), radius: 16, y: 8)
            }
            Text(T("Thank you for running with me all the way to the end. - Bruce")).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.9))
                .multilineTextAlignment(.center).padding(.horizontal, 30).opacity(min(1, max(0, (o - 0.9) / 0.6)))
            Button(action: done) {
                Text(T("CONTINUE")).font(display(20)).foregroundStyle(ink).frame(width: 200, height: 52).background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
            }
            .opacity(min(1, max(0, (o - 1.6) / 0.4))).disabled(o < 1.6)
        }
    }
}

/// A present: a box in violet, a gold ribbon both ways and a bow; `lid` 0 shut, 1 flown off.
struct GiftBox: View {
    let lid: Double
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(LinearGradient(colors: [hex(0x8a5cff), hex(0x4a1a9a)], startPoint: .top, endPoint: .bottom)).frame(width: w * 0.8, height: h * 0.55).position(x: w / 2, y: h * 0.7)
                Rectangle().fill(LinearGradient(colors: [hex(0xfff4b0), gold], startPoint: .top, endPoint: .bottom)).frame(width: w * 0.14, height: h * 0.55).position(x: w / 2, y: h * 0.7)
                Group {
                    RoundedRectangle(cornerRadius: 8).fill(LinearGradient(colors: [hex(0xa07aff), hex(0x6a2ac8)], startPoint: .top, endPoint: .bottom)).frame(width: w * 0.9, height: h * 0.18)
                    Rectangle().fill(gold).frame(width: w * 0.14, height: h * 0.18)
                    HStack(spacing: w * 0.02) {                             // the bow
                        Ellipse().stroke(gold, lineWidth: w * 0.045).frame(width: w * 0.24, height: h * 0.16).rotationEffect(.degrees(-20))
                        Ellipse().stroke(gold, lineWidth: w * 0.045).frame(width: w * 0.24, height: h * 0.16).rotationEffect(.degrees(20))
                    }
                    .offset(y: -h * 0.13)
                }
                .position(x: w / 2, y: h * 0.4)
                .offset(x: CGFloat(lid) * w * 0.3, y: -CGFloat(lid) * h * 0.9).rotationEffect(.degrees(lid * 35)).opacity(1 - lid)
            }
        }
    }
}

/// A photo in a white polaroid frame, a line written under it.
struct Polaroid: View {
    let image: UIImage?, caption: String
    var body: some View {
        VStack(spacing: 10) {
            Group { if let image { Image(uiImage: image).resizable().scaledToFill() } else { Color.gray } }
                .aspectRatio(1, contentMode: .fit).clipped()
            Text(caption).font(.system(size: 18, weight: .heavy, design: .serif)).italic().foregroundStyle(Color(white: 0.2)).padding(.bottom, 6)
        }
        .padding(12).padding(.bottom, 6).background(Color(white: 0.98), in: RoundedRectangle(cornerRadius: 4))
    }
}

/// The gift again, any time after (Settings, the Last Run's card).
struct GiftViewer: View {
    let close: () -> Void
    var body: some View {
        ZStack {
            AuroraBackground(dim: 0.6)
            VStack(spacing: 20) {
                Text(T("A FINAL GIFT")).font(display(30)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom))
                Polaroid(image: LastRun.gift, caption: T("From me, to you.")).frame(width: 290).rotationEffect(.degrees(-3)).shadow(color: .black.opacity(0.5), radius: 16, y: 8)
                Text(T("Thank you for running with me all the way to the end. - Bruce")).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.9)).multilineTextAlignment(.center).padding(.horizontal, 30)
                Button(action: close) { Text(T("CLOSE")).font(display(18)).foregroundStyle(ink).frame(width: 160, height: 48).background(gold, in: Capsule()) }
            }
        }
    }
}


/// An animation that runs for `length` seconds from `start` and then stops asking for frames. (A TimelineView left running redraws
/// sixty times a second even when it shows nothing: a dozen of them over the Last Run was part of what made it stutter on a phone.)
/// `content` is given the seconds since `start` - `length` once it is over.
struct Brief<Content: View>: View {
    let start: Date, length: Double
    let content: (Double) -> Content
    @State private var done = false
    init(start: Date, length: Double, @ViewBuilder content: @escaping (Double) -> Content) { self.start = start; self.length = length; self.content = content }
    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: done)) { tl in
            let t = tl.date.timeIntervalSince(start)
            content(done ? length : t)
                .onChange(of: t >= length) { _, over in if over { done = true } }
        }
        .onAppear { done = Date().timeIntervalSince(start) >= length }
        .onChange(of: start) { _, s in done = Date().timeIntervalSince(s) >= length }
    }
}


/// How to fight it, shown as the demon comes down (his wish, 2026-10-20: "a short simple guide"): the four skills, the warnings, FINAL
/// MOVE - and FIGHT! to begin.
struct FightGuide: View {
    let ready: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 12) {
                Text(T("HOW TO FIGHT")).font(display(30)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom))
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(LastRun.skills.indices, id: \.self) { k in
                        let sk = LastRun.skills[k]
                        HStack(spacing: 12) {
                            Image(systemName: sk.icon).font(.system(size: 18, weight: .black)).foregroundStyle(ink).frame(width: 40, height: 40).background(hex(sk.color), in: Circle())
                            VStack(alignment: .leading, spacing: 1) {
                                Text(T(sk.name)).font(.system(size: 13, weight: .black, design: .rounded)).foregroundStyle(hex(sk.color))
                                Text(T(["Tap again and again to hit it.", "A big hit - then it needs a moment.", "Tap when a red warning shows. Just before it lands = PERFECT, and a free counter!", "A shield that blocks one attack."][k]))
                                    .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    HStack(spacing: 12) {
                        Image(systemName: "star.circle.fill").font(.system(size: 22, weight: .black)).foregroundStyle(ink).frame(width: 40, height: 40).background(gold, in: Circle())
                        Text(T("When it is nearly beaten, press FINAL MOVE - every Bruce fights with you!")).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(14).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                Text(T("You can't lose - just keep fighting!")).font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.7))
                Button(action: ready) {
                    Label(T("FIGHT!"), systemImage: "hand.tap.fill").font(display(24)).foregroundStyle(ink).frame(maxWidth: .infinity).frame(height: 56)
                        .background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
                }
                .buttonStyle(Press())
            }
            .padding(20).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26)).padding(.horizontal, 20)
        }
    }
}
