// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// Achievements: things he has done, counted for good (Records), each with a reward in coins that is his once he taps CLAIM on the
// achievements page. Most are counted as they happen in a run; a few (outfits, photos) are read straight off what he owns.

/// What is counted, for ever.
enum Stat: String, CaseIterable {
    case bestRun, totalDistance, totalCoins, runs, wordsInRun, doors, tunnels, trainTops, vaults, wallRuns, nearMisses, pokes, bestMult, longestRun
    case cities, realms, powers                                             // these three count different things seen (a set)
    case kingHome, switches, homeCode                                       // into his own world as King Bruce; a paired city switched by hand; the way-home code (Game.redeem)
}

enum Records {
    private static let d = UserDefaults.standard
    /// The things of a kind he has seen (cities, realms, power-ups), by number.
    static func seen(_ s: Stat) -> [Int] { d.array(forKey: "rec." + s.rawValue) as? [Int] ?? [] }
    static func value(_ s: Stat) -> Int {
        switch s {
        case .cities, .realms, .powers: return (d.array(forKey: "rec." + s.rawValue) as? [Int] ?? []).count
        default: return d.integer(forKey: "rec." + s.rawValue)
        }
    }
    static var off = false                                  // a practice run (GAMEPLAY-10 B2): nothing is counted
    static func add(_ s: Stat, _ n: Int = 1) { guard n != 0, !off else { return }; d.set(d.integer(forKey: "rec." + s.rawValue) + n, forKey: "rec." + s.rawValue) }
    static func best(_ s: Stat, _ n: Int) { if off { return }; if n > d.integer(forKey: "rec." + s.rawValue) { d.set(n, forKey: "rec." + s.rawValue) } }
    static func saw(_ s: Stat, _ id: Int) {
        if off { return }
        var a = d.array(forKey: "rec." + s.rawValue) as? [Int] ?? []
        if !a.contains(id) { a.append(id); d.set(a, forKey: "rec." + s.rawValue) }
    }
    /// Every achievement counted as done (his code, with everything else it unlocks: Game.redeem) - his real records stay as they are.
    static var allDone: Bool { get { d.bool(forKey: "achievementsAll") } set { d.set(newValue, forKey: "achievementsAll") } }
    static var claimed: Set<String> {
        get { Set(d.stringArray(forKey: "achievementsClaimed") ?? []) }
        set { d.set(Array(newValue).sorted(), forKey: "achievementsClaimed") }
    }
}

struct Achievement: Identifiable {
    let id: String, title: String, detail: String, icon: String, goal: Int, reward: Int
    let progress: () -> Int
    var done: Bool { Records.allDone || progress() >= goal }
    var claimed: Bool { Records.claimed.contains(id) }

    static let all: [Achievement] = {
        func stat(_ s: Stat) -> () -> Int { { Records.value(s) } }
        func has(_ yes: Bool) -> Int { yes ? 1 : 0 }
        func owns(_ o: Outfit) -> Int { has(Shop.ownsOutfit(o.rawValue) && o != .none) }
        func owns(_ p: Place) -> Int { has(Shop.ownsCity(p.rawValue)) }
        func been(_ realm: Int) -> Int { has(Records.seen(.realms).contains(realm)) }      // 1 Heaven, 2 Hell, 3 his own world (Game.setRealm)
        // the reward grows with how hard it is (his list, 2026-10-19, with the economy: a city 3000, a legendary set 5000, Galaxy 20000)
        return [
            // small ones, for the first few runs
            Achievement(id: "first", title: "FIRST RUN", detail: "Play your first run", icon: "flag.checkered", goal: 1, reward: 20, progress: stat(.runs)),
            Achievement(id: "coins100", title: "SNACK MONEY", detail: "Collect 100 coins in all", icon: "takeoutbag.and.cup.and.straw.fill", goal: 100, reward: 30, progress: stat(.totalCoins)),
            Achievement(id: "total2", title: "WARMING UP", detail: "Run 2 km in all", icon: "figure.walk", goal: 2000, reward: 60, progress: stat(.totalDistance)),
            Achievement(id: "name", title: "NAME TAG", detail: "Set your name for the world leaderboard", icon: "person.text.rectangle.fill", goal: 1, reward: 50, progress: { has(Profile.name != nil) }),
            Achievement(id: "avatar", title: "SAY CHEESE", detail: "Pick a profile photo", icon: "camera.fill", goal: 1, reward: 50, progress: { has(Profile.photo != nil) }),
            Achievement(id: "outfit1", title: "NEW LOOK", detail: "Get your first outfit", icon: "hanger", goal: 1, reward: 80, progress: { Shop.outfits.count }),
            Achievement(id: "upgrade1", title: "POWERED UP", detail: "Upgrade a power-up", icon: "arrow.up.circle.fill", goal: 1, reward: 80, progress: { has(Power.allCases.contains { Upgrades.level($0) > 0 }) }),
            Achievement(id: "fast1", title: "ZOOM ZOOM", detail: "Finish a Fast Mode run", icon: "bolt.fill", goal: 1, reward: 80, progress: { has(!Leaderboard.runs(.fast).isEmpty) }),
            Achievement(id: "switch1", title: "SWITCH IT UP", detail: "Switch a city to its other half", icon: "arrow.left.arrow.right.circle.fill", goal: 1, reward: 60, progress: stat(.switches)),
            // the ones from before
            Achievement(id: "run300", title: "FIRST STEPS", detail: "Run 300 m in one run", icon: "figure.run", goal: 300, reward: 50, progress: stat(.bestRun)),
            Achievement(id: "run1k", title: "ONE KILOMETRE", detail: "Run 1,000 m in one run", icon: "figure.run.circle.fill", goal: 1000, reward: 150, progress: stat(.bestRun)),
            Achievement(id: "run3k", title: "ON FIRE", detail: "Run 3,000 m in one run", icon: "flame.fill", goal: 3000, reward: 400, progress: stat(.bestRun)),
            Achievement(id: "run6k", title: "UNSTOPPABLE", detail: "Run 6,666 m in one run", icon: "bolt.horizontal.fill", goal: 6666, reward: 2500, progress: stat(.bestRun)),
            Achievement(id: "total50", title: "MARATHON MAN", detail: "Run 50 km in all", icon: "map.fill", goal: 50000, reward: 800, progress: stat(.totalDistance)),
            Achievement(id: "time3", title: "THREE MINUTES OF FAME", detail: "Stay alive 3 minutes in one run", icon: "stopwatch.fill", goal: 180, reward: 400, progress: stat(.longestRun)),
            Achievement(id: "coins1k", title: "POCKET MONEY", detail: "Collect 1,000 coins in all", icon: "dollarsign.circle.fill", goal: 1000, reward: 200, progress: stat(.totalCoins)),
            Achievement(id: "coins10k", title: "TOO RICH", detail: "Collect 10,000 coins in all", icon: "banknote.fill", goal: 10000, reward: 1000, progress: stat(.totalCoins)),
            Achievement(id: "runs10", title: "NEVER GIVE UP", detail: "Play 10 runs", icon: "arrow.counterclockwise", goal: 10, reward: 100, progress: stat(.runs)),
            Achievement(id: "runs100", title: "ADDICTED", detail: "Play 100 runs", icon: "infinity", goal: 100, reward: 1000, progress: stat(.runs)),
            Achievement(id: "word1", title: "B-R-U-C-E", detail: "Spell BRUCE in a run", icon: "textformat.abc", goal: 1, reward: 100, progress: stat(.wordsInRun)),
            Achievement(id: "word3", title: "LEGENDARY SPELLER", detail: "Spell all three words in one run", icon: "character.book.closed.fill", goal: 3, reward: 500, progress: stat(.wordsInRun)),
            Achievement(id: "x5", title: "RUSH HOUR", detail: "Reach a ×5 multiplier", icon: "multiply.circle.fill", goal: 5, reward: 100, progress: stat(.bestMult)),
            Achievement(id: "doors5", title: "CITY HOPPER", detail: "Go through 5 city doors", icon: "door.left.hand.open", goal: 5, reward: 200, progress: stat(.doors)),
            Achievement(id: "cities", title: "WORLD TOUR", detail: "Run in every city", icon: "globe.asia.australia.fill", goal: Theme.picks.count, reward: 5000, progress: { Set(Records.seen(.cities).map { Theme.city($0) }.filter { Theme.picks.contains($0) }).count }),      // (the cities only: not the Last Run's world)
            Achievement(id: "realms", title: "OTHER WORLDS", detail: "Visit Heaven, Hell and Bruce's own world", icon: "sparkles", goal: 3, reward: 800, progress: stat(.realms)),
            Achievement(id: "tunnel", title: "TIME ZONE", detail: "Go through the time tunnel", icon: "clock.arrow.2.circlepath", goal: 1, reward: 300, progress: stat(.tunnels)),
            Achievement(id: "powers", title: "POWER COLLECTOR", detail: "Use every kind of power-up", icon: "bolt.circle.fill", goal: Power.allCases.count, reward: 500, progress: stat(.powers)),
            Achievement(id: "trains", title: "TRAIN SURFER", detail: "Land on top of a train or a container 20 times", icon: "tram.fill", goal: 20, reward: 250, progress: stat(.trainTops)),
            Achievement(id: "vaults", title: "PARKOUR KING", detail: "Make 50 kong vaults", icon: "figure.gymnastics", goal: 50, reward: 300, progress: stat(.vaults)),
            Achievement(id: "walls", title: "WALL RUNNER", detail: "Run along 20 walls", icon: "figure.climbing", goal: 20, reward: 250, progress: stat(.wallRuns)),
            Achievement(id: "near", title: "DAREDEVIL", detail: "Make 30 near misses", icon: "exclamationmark.triangle.fill", goal: 30, reward: 250, progress: stat(.nearMisses)),
            Achievement(id: "outfits", title: "FASHION ICON", detail: "Own 5 outfits", icon: "tshirt.fill", goal: 5, reward: 300, progress: { Shop.outfits.count }),
            Achievement(id: "legend", title: "LEGENDARY LOOK", detail: "Own a legendary outfit", icon: "crown.fill", goal: 1, reward: 500, progress: { Shop.outfits.filter { Outfit(rawValue: $0).map { $0.legendary && !$0.secret } == true }.count }),
            Achievement(id: "photos", title: "BIG FAN", detail: "Own 20 of his photos", icon: "photo.stack.fill", goal: 20, reward: 300, progress: { Gallery.have(Shop.photos) }),
            Achievement(id: "pokes", title: "STOP POKING ME", detail: "Poke Bruce 20 times on the menu", icon: "hand.point.up.left.fill", goal: 20, reward: 100, progress: stat(.pokes)),
            // his list (2026-10-19)
            Achievement(id: "photos100", title: "SUPER FAN", detail: "Own 100 of his photos", icon: "heart.fill", goal: 100, reward: 3000, progress: { Gallery.have(Shop.photos) }),
            Achievement(id: "photosAll", title: "THE BRUCE", detail: "Own every one of his photos", icon: "star.circle.fill", goal: Gallery.regular, reward: 8000, progress: { Gallery.have(Shop.photos) }),
            Achievement(id: "total100", title: "CROSS COUNTRY", detail: "Run 100 km in all", icon: "map.circle.fill", goal: 100_000, reward: 4000, progress: stat(.totalDistance)),
            Achievement(id: "run10k", title: "GODHUMAN", detail: "Run 10,000 m in one run", icon: "sun.max.fill", goal: 10_000, reward: 6000, progress: stat(.bestRun)),
            Achievement(id: "coins12280", title: "WEALTH", detail: "Collect 12,280 coins in all", icon: "bag.fill", goal: 12_280, reward: 1500, progress: stat(.totalCoins)),
            Achievement(id: "heaven", title: "THE HEAVEN", detail: "Visit Heaven", icon: "cloud.sun.fill", goal: 1, reward: 500, progress: { been(1) }),
            Achievement(id: "hell", title: "THE HELL", detail: "Visit Hell", icon: "flame.circle.fill", goal: 1, reward: 500, progress: { been(2) }),
            Achievement(id: "bruceWorld", title: "BRUCE", detail: "Visit Bruce's own world, where King Bruce is found", icon: "sparkle", goal: 1, reward: 1000, progress: { been(3) }),
            Achievement(id: "chosen", title: "THE CHOSEN ONE", detail: "Visit Heaven, Hell and the time tunnel", icon: "wand.and.stars", goal: 3, reward: 1500, progress: { been(1) + been(2) + has(Records.value(.tunnels) > 0) }),
            Achievement(id: "trueSelf", title: "TRUE SELF", detail: "Wear King Bruce into Bruce's own world", icon: "person.fill.checkmark", goal: 1, reward: 3000, progress: stat(.kingHome)),
            Achievement(id: "art", title: "ART", detail: "Own the Starry Painter and Sketch outfits, Starry Night, Line City and Comic Pop City", icon: "paintpalette.fill", goal: 5, reward: 4000,
                        progress: { owns(Outfit.starry) + owns(Outfit.sketch) + owns(Place.starryNight) + owns(Place.lineCity) + owns(Place.comic) }),
            Achievement(id: "galaxy", title: "GALAXY", detail: "Own the Galaxy outfit and Moon Base", icon: "moon.stars.fill", goal: 2, reward: 5000, progress: { owns(Outfit.galaxy) + owns(Place.moon) }),
            Achievement(id: "icons", title: "STYLE", detail: "Own every app icon", icon: "square.grid.3x3.fill", goal: Game.iconNames.count - 1, reward: 1500, progress: { (1..<Game.iconNames.count).filter(Shop.ownsIcon).count }),
            Achievement(id: "outfitsAll", title: "LOOKING GOOD", detail: "Own every outfit", icon: "star.square.on.square.fill", goal: Outfit.collectable.count, reward: 15000,
                        progress: { Outfit.collectable.filter { Shop.ownsOutfit($0.rawValue) }.count }),
            Achievement(id: "home", title: "WAY TO HOME", detail: "A secret code, typed in the Shop (REDEEM CODE)", icon: "house.fill", goal: 1, reward: 888, progress: stat(.homeCode)),
        ]
    }()
    static var claimable: Int { all.filter { $0.done && !$0.claimed }.count }
    /// His code: every achievement done and cashed in at once (the coins are unlimited anyway).
    static func unlockAll() { Records.allDone = true; Records.claimed = Set(all.map(\.id)) }
}

/// The achievements page: every one with its progress, and CLAIM on those done.
struct AchievementsView: View {
    let game: Game
    @ObservedObject var state: GameState
    @State private var shown = false
    @State private var tick = 0                                              // redraws after a claim

    var body: some View {
        ZStack {
            AuroraBackground(dim: 0.55)
            VStack(spacing: 0) {
                PageHeader(title: T("ACHIEVEMENTS")) { game.setAchievements(false) }
                let list = Achievement.all, done = list.filter(\.claimed).count
                HStack {
                    Label("\(done) / \(list.count)", systemImage: "trophy.fill").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(gold)
                    Spacer()
                    CoinChip(state: state)
                }
                .padding(.horizontal, 20).padding(.bottom, 8)
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 10) {
                        ForEach(Array(sorted(list).enumerated()), id: \.element.id) { i, a in row(a).enter(shown, min(i, 8)) }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 40).id(tick)
                }
            }.phoneWidth()
        }
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { shown = true } }
    }
    /// Ready to claim first, then those under way, then those cashed in.
    private func sorted(_ l: [Achievement]) -> [Achievement] {
        l.sorted { a, b in
            func rank(_ x: Achievement) -> Int { x.done && !x.claimed ? 0 : x.claimed ? 2 : 1 }
            return rank(a) != rank(b) ? rank(a) < rank(b) : false
        }
    }
    private func row(_ a: Achievement) -> some View {
        let p = Records.allDone ? a.goal : min(a.progress(), a.goal), ready = a.done && !a.claimed
        return HStack(spacing: 12) {
            Image(systemName: a.icon).font(.system(size: 22, weight: .bold)).foregroundStyle(a.claimed ? .white.opacity(0.5) : ink)
                .frame(width: 50, height: 50).background(a.claimed ? AnyShapeStyle(Color.white.opacity(0.12)) : AnyShapeStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom)), in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 4) {
                Text(T(a.title)).font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                Text(T(a.detail)).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.7)).lineLimit(2)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.14))
                        Capsule().fill(LinearGradient(colors: [gold, accent], startPoint: .leading, endPoint: .trailing)).frame(width: g.size.width * CGFloat(p) / CGFloat(max(1, a.goal)))
                    }
                }
                .frame(height: 6)
                Text("\(p.formatted()) / \(a.goal.formatted())").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 4)
            if a.claimed {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 26)).foregroundStyle(gold)
            } else {
                Button { if game.claim(a) { tick += 1 } } label: {
                    VStack(spacing: 2) {
                        Text(ready ? T("CLAIM") : "+" + a.reward.formatted()).font(.system(size: ready ? 13 : 14, weight: .black, design: .rounded))
                        if ready { Text("+" + a.reward.formatted()).font(.system(size: 11, weight: .heavy, design: .rounded)) }
                    }
                    .foregroundStyle(ready ? ink : .white.opacity(0.6)).frame(width: 64, height: 46)
                    .background(ready ? AnyShapeStyle(gold) : AnyShapeStyle(Color.white.opacity(0.1)), in: RoundedRectangle(cornerRadius: 12))
                }
                .disabled(!ready)
            }
        }
        .padding(12)
        .background(ready ? Color.white.opacity(0.16) : Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(ready ? gold : .white.opacity(0.1), lineWidth: ready ? 2 : 1))
    }
}
