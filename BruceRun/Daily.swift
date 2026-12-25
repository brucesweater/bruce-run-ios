// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// Every day: a reward just for coming back (bigger each day in a row, up to a week), five challenges of the day - "spell BRUCE
// in Paris", "land on eight trains", "run 2,500 m in one run", now and then one in the mini games - each paying coins, a bonus for doing
// all five, and coins once a day for sharing a score card with someone. The five are picked from the date the first time the day's page is wanted, and kept for the day
// (buying a city later does not shuffle them); a city they name is always one he has. Fast Mode runs count only for the Fast Mode
// challenge (and for the ones that are not about distance). Progress is kept in UserDefaults under "daily.*" and starts again each day.
// Game tells it what happens (note) and pays out (claim).

enum Daily {
    enum Kind: Int, CaseIterable {
        case spellIn, runFar, coins, doors, trainTops, nearMisses, vaults, powerUps, cityRun, wallRuns
        case flips, slides, runs, dayDistance, score, fastFar, switches, words          // more of them (his wish, 2026-10-19)
        case miniPlays, hopScore, catchScore, stackScore, courtScore, matchScore, coinsDay      // and more again, the mini games among them (2026-10-21)
        case cityDay, snapScore                                                                 // metres in one of his cities over the day; PAPARAZZI (2026-10-22)
        /// The mini game a challenge is played in, if it is one of theirs.
        var mini: MiniGame? { [.hopScore: .skyHop, .stackScore: .towerStack, .courtScore: .pocketCourt, .matchScore: .photoMatch, .snapScore: .paparazzi][self] }      // (Coin Catch is gone: its challenge is never set)
    }
    struct Task {
        let kind: Kind, goal: Int, reward: Int, place: Place?
        /// Within one run (the best run of the day counts), or added up over the whole day.
        var inOneRun: Bool { [.runFar, .coins, .doors, .powerUps, .cityRun, .score, .fastFar, .words].contains(kind) || kind.mini != nil }
        var title: String {
            let city = place.map { Theme.cityName($0.rawValue) } ?? ""
            switch kind {
            case .spellIn: return String(format: T("Spell BRUCE in %@"), city)
            case .runFar: return String(format: T("Run %d m in one run"), goal)
            case .coins: return String(format: T("Collect %d coins in one run"), goal)
            case .doors: return goal == 1 ? T("Go through a city door") : String(format: T("Go through %d city doors in one run"), goal)
            case .trainTops: return String(format: T("Land on top of %d trains today"), goal)
            case .nearMisses: return String(format: T("Make %d near misses today"), goal)
            case .vaults: return String(format: T("Make %d kong vaults today"), goal)
            case .powerUps: return String(format: T("Grab %d power-ups in one run"), goal)
            case .cityRun: return String(format: T("Run %d m in %@ in one run"), goal, city)
            case .wallRuns: return String(format: T("Run along %d walls today"), goal)
            case .flips: return String(format: T("Do %d flips today"), goal)
            case .slides: return String(format: T("Slide %d times today"), goal)
            case .runs: return String(format: T("Play %d runs today"), goal)
            case .dayDistance: return String(format: T("Run %d m in all today"), goal)
            case .score: return String(format: T("Score %d in one run"), goal)
            case .fastFar: return String(format: T("Run %d m in one Fast Mode run"), goal)
            case .switches: return String(format: T("Switch a city to its other half %d times today"), goal)
            case .words: return goal >= 3 ? T("Spell all three words in one run") : String(format: T("Spell %d words in one run"), goal)
            case .miniPlays: return String(format: T("Play %d mini games today"), goal)
            case .hopScore, .catchScore, .stackScore, .courtScore, .matchScore, .snapScore: return String(format: T("Score %d in %@"), goal, T(kind.mini?.name ?? "MINI GAMES"))
            case .cityDay: return String(format: T("Run %d m in %@ today"), goal, city)
            case .coinsDay: return String(format: T("Collect %d coins in all today"), goal)
            }
        }
        var icon: String {
            switch kind {
            case .spellIn: return "textformat.abc"; case .runFar: return "figure.run"; case .coins: return "dollarsign.circle.fill"; case .doors: return "door.left.hand.open"
            case .trainTops: return "tram.fill"; case .nearMisses: return "exclamationmark.triangle.fill"; case .vaults: return "figure.gymnastics"; case .powerUps: return "bolt.circle.fill"
            case .cityRun: return "map.fill"; case .wallRuns: return "figure.climbing"; case .flips: return "arrow.uturn.up.circle.fill"; case .slides: return "figure.roll"
            case .runs: return "repeat.circle.fill"; case .dayDistance: return "map.circle.fill"; case .score: return "star.fill"; case .fastFar: return "bolt.fill"
            case .switches: return "arrow.left.arrow.right.circle.fill"; case .words: return "character.book.closed.fill"
            case .miniPlays: return "gamecontroller.fill"; case .coinsDay: return "circle.circle.fill"
            case .hopScore, .catchScore, .stackScore, .courtScore, .matchScore, .snapScore: return kind.mini?.icon ?? "gamecontroller.fill"
            case .cityDay: return "mappin.and.ellipse"
            }
        }
    }
    static let count = 5                                                    // challenges a day (four until 2026-10-21)
    static let allDoneBonus = 500
    private static let d = UserDefaults.standard

    // MARK: The day

    static var today: String { let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"; return f.string(from: Date()) }
    private static func dayNumber(_ s: String) -> Int { Int(s.replacingOccurrences(of: "-", with: "")) ?? 0 }
    /// A new day (or the day's challenges made again): the old progress is put away.
    static func refresh() {
        let t = today
        guard d.string(forKey: "daily.day") != t || d.integer(forKey: "daily.version") != 4 else { return }
        d.set(t, forKey: "daily.day"); d.set(4, forKey: "daily.version"); d.removeObject(forKey: "daily.tasks"); reset()
    }
    private static func reset() {
        d.set([Int](repeating: 0, count: count), forKey: "daily.progress"); d.set([Bool](repeating: false, count: count), forKey: "daily.claimed"); d.set(false, forKey: "daily.bonus")
    }
    /// Today's five, the same all day: kept once made. Made again (progress and all) only if a city one names is somehow not his.
    static var tasks: [Task] {
        refresh()
        if let saved = d.array(forKey: "daily.tasks") as? [[Int]] {
            let t = saved.compactMap { a -> Task? in
                guard a.count == 4, let k = Kind(rawValue: a[0]) else { return nil }
                return Task(kind: k, goal: a[1], reward: a[2], place: a[3] >= 0 ? Place(rawValue: a[3]) : nil)
            }
            if t.count == count, t.allSatisfy({ $0.place.map { Shop.ownsCity($0.rawValue) } ?? true }) { return t }
            reset()
        }
        let t = make()
        d.set(t.map { [$0.kind.rawValue, $0.goal, $0.reward, $0.place?.rawValue ?? -1] }, forKey: "daily.tasks")
        return t
    }
    /// The day's five, from the date: a challenge in a city he owns (if he owns any), most days one in the mini games, and the rest in the run.
    private static func make() -> [Task] {
        var seed = UInt64(dayNumber(today)) &* 0x9E3779B97F4A7C15 | 1
        func r() -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % 1_000_000) }
        let owned = Theme.picks.filter { Shop.ownsCity($0) }.map { Theme.all[$0].place }      // only his own cities (a paired city by its first half)
        let pairs = owned.contains { Theme.partner($0.rawValue) != nil }
        var kinds = Kind.allCases.filter { ![.spellIn, .cityRun, .cityDay, .miniPlays, .catchScore, .score].contains($0) && ($0 != .switches || pairs) && $0.mini == nil }, out: [Task] = []
        if !owned.isEmpty {                                                 // one or two in cities of his (not always the one he plays in): spell BRUCE there, a run there, or metres there over the day
            var left = owned
            for _ in 0..<(owned.count >= 2 && r() % 2 == 0 ? 2 : 1) {
                let city = left.remove(at: r() % left.count), lvl = r() % 3
                switch r() % 3 {
                case 0: out.append(Task(kind: .spellIn, goal: 1, reward: 300, place: city))
                case 1: out.append(Task(kind: .cityRun, goal: [800, 1200, 2000][lvl], reward: [200, 300, 450][lvl], place: city))
                default: out.append(Task(kind: .cityDay, goal: [2000, 3000, 4500][lvl], reward: [200, 300, 450][lvl], place: city))
                }
            }
        }
        if r() % 10 < 6 {                                                   // most days, one of them in the mini games
            let minis: [Kind] = [.miniPlays, .hopScore, .snapScore, .stackScore, .courtScore, .matchScore], k = minis[r() % minis.count], lvl = r() % 3
            let goals: [Int] = { switch k { case .miniPlays: [2, 3, 5]; case .hopScore: [10, 20, 35]; case .snapScore: [15, 30, 50]; case .stackScore: [12, 20, 30]; case .courtScore: [20, 40, 70]; default: [10, 20, 32] } }()
            out.append(Task(kind: k, goal: goals[lvl], reward: k == .miniPlays ? [100, 150, 250][lvl] : [150, 250, 350][lvl], place: nil))
        }
        while out.count < count {
            let k = kinds.remove(at: r() % kinds.count), lvl = r() % 3
            let (goals, rewards): ([Int], [Int]) = {                        // harder than they were (his wish, 2026-10-19), and paying more
                switch k {
                case .runFar: return ([1500, 2500, 4000], [150, 250, 400])
                case .coins: return ([250, 400, 600], [150, 250, 400])
                case .doors: return ([2, 2, 3], [150, 150, 300])
                case .trainTops: return ([5, 8, 12], [150, 250, 350])
                case .nearMisses: return ([10, 15, 25], [150, 250, 350])
                case .vaults: return ([6, 10, 15], [150, 250, 350])
                case .powerUps: return ([4, 6, 8], [150, 250, 350])
                case .wallRuns: return ([3, 5, 8], [150, 250, 350])
                case .flips: return ([10, 20, 35], [150, 250, 350])
                case .slides: return ([10, 20, 35], [150, 250, 350])
                case .runs: return ([3, 5, 8], [100, 200, 300])
                case .dayDistance: return ([4000, 7000, 12000], [150, 250, 400])
                case .score: return ([10000, 20000, 35000], [150, 250, 400])
                case .fastFar: return ([2000, 4000, 7000], [150, 250, 400])
                case .switches: return ([2, 3, 5], [100, 200, 300])
                case .words: return ([2, 2, 3], [200, 200, 400])
                case .coinsDay: return ([800, 1400, 2200], [150, 250, 400])
                default: return ([1, 1, 1], [100, 100, 100])
                }
            }()
            out.append(Task(kind: k, goal: goals[lvl], reward: rewards[lvl], place: nil))
        }
        return out
    }
    private static func list<T>(_ key: String, _ blank: T) -> [T] { refresh(); let a = d.array(forKey: key) as? [T] ?? []; return a.count == count ? a : [T](repeating: blank, count: count) }
    static var progress: [Int] { list("daily.progress", 0) }
    static var claimed: [Bool] { list("daily.claimed", false) }
    static var bonusClaimed: Bool { refresh(); return d.bool(forKey: "daily.bonus") }
    static func done(_ i: Int) -> Bool { let t = tasks; return t.indices.contains(i) && progress[i] >= t[i].goal }
    static var allDone: Bool { (0..<count).allSatisfy(done) }
    /// How many things on the daily page are waiting to be collected.
    static var claimable: Int { (0..<count).filter { done($0) && !claimed[$0] }.count + (allDone && !bonusClaimed ? 1 : 0) + (canClaimLogin ? 1 : 0) + (Welcome.canClaim ? 1 : 0) }      // (and the welcome week's gift)

    /// Something happened. `value` is a count to add (things added up over the day) or this run's figure (things done in one run);
    /// `place` is where he is. Returns the challenges this finished.
    @discardableResult static func note(_ kind: Kind, _ value: Int = 1, place: Place? = nil) -> [Task] {
        let t = tasks; var p = progress, finished: [Task] = []
        for (i, task) in t.enumerated() where task.kind == kind && p[i] < task.goal {
            if let want = task.place, want != place { continue }
            p[i] = task.inOneRun || task.kind == .spellIn ? max(p[i], value) : p[i] + value
            if p[i] >= task.goal { p[i] = task.goal; finished.append(task) }
        }
        d.set(p, forKey: "daily.progress")
        return finished
    }
    /// Pays a finished challenge (0-3), or the bonus for all of them (`count`). Returns the coins.
    static func claim(_ i: Int) -> Int {
        if i == count { guard allDone, !bonusClaimed else { return 0 }; d.set(true, forKey: "daily.bonus"); return allDoneBonus }
        guard done(i), !claimed[i] else { return 0 }
        var c = claimed; c[i] = true; d.set(c, forKey: "daily.claimed"); return tasks[i].reward
    }

    // MARK: Coming back

    /// The reward for coming back, by days in a row: a week, then it starts again.
    static let loginRewards = [50, 80, 120, 160, 200, 260, 500]
    static var canClaimLogin: Bool { d.string(forKey: "daily.loginDay") != today }
    /// Which day of the week-long run of days this one would be.
    static var streakToday: Int {
        let last = d.string(forKey: "daily.loginDay") ?? "", s = d.integer(forKey: "daily.streak")
        if last == today { return max(1, s) }
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"
        if let a = f.date(from: last), let b = f.date(from: today), Calendar(identifier: .gregorian).dateComponents([.day], from: a, to: b).day == 1 { return s % loginRewards.count + 1 }
        return 1
    }
    static var loginReward: Int { loginRewards[(streakToday - 1) % loginRewards.count] }
    /// (The 7th day of each week of coming back gives a Super Box as well: Game.claimLogin.)
    static func claimLogin() -> Int {
        guard canClaimLogin else { return 0 }
        let day = streakToday, coins = loginRewards[(day - 1) % loginRewards.count]
        d.set(day, forKey: "daily.streak"); d.set(today, forKey: "daily.loginDay")
        return coins
    }
    /// Time until the challenges change, for the page: "5h 12m".
    static var untilTomorrow: String {
        let cal = Calendar.current, now = Date()
        guard let next = cal.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime) else { return "" }
        let m = Int(next.timeIntervalSince(now) / 60); return "\(m / 60)h \(m % 60)m"
    }
}

/// The menu's TODAY button: how many of today's challenges are done, and a badge when there is something to collect.
struct TodayButton: View {
    let game: Game
    @ObservedObject var state: GameState
    var body: some View {
        let t = Daily.tasks, done = (0..<t.count).filter(Daily.done).count
        Button { game.setDaily(true) } label: {
            HStack(spacing: 8) {
                Image(systemName: "calendar.badge.checkmark").font(.system(size: 16, weight: .black))
                Text(T("TODAY")).font(.system(size: 14, weight: .black, design: .rounded)).tracking(1)
                Text("\(done)/\(t.count)").font(.system(size: 13, weight: .heavy, design: .rounded)).opacity(0.85)
                if Daily.canClaimLogin || Welcome.canClaim { Image(systemName: "gift.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(gold) }
            }
            .foregroundStyle(.white).padding(.horizontal, 16).frame(height: 36)
            .background(.ultraThinMaterial, in: Capsule()).overlay(Capsule().stroke(gold.opacity(state.dailyClaimable > 0 ? 0.9 : 0.25), lineWidth: 1.5))
            .overlay(alignment: .topTrailing) { if state.dailyClaimable > 0 { Text("\(state.dailyClaimable)").font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(ink).frame(minWidth: 18, minHeight: 18).background(gold, in: Circle()).offset(x: 6, y: -6) } }
        }
        .buttonStyle(Press())
    }
}

/// The daily page, laid out like a game's rather than a list of settings (his wish, 2026-10-23: "it looks like it is meant for a
/// computer"): a banner with how many of today's five are done and when new ones come, the week's reward for coming back as a row of
/// prizes, the five as cards each in its own colour with a thick bar, the bonus for all five, and sharing.
struct DailyView: View {
    let game: Game
    @ObservedObject var state: GameState
    @State private var tick = 0
    @State private var glow = false
    private static let hues: [Color] = [Color(red: 1, green: 0.45, blue: 0.3), Color(red: 0.2, green: 0.7, blue: 1), Color(red: 0.98, green: 0.38, blue: 0.72), Color(red: 0.3, green: 0.82, blue: 0.45), Color(red: 0.6, green: 0.45, blue: 1)]
    private var doneCount: Int { (0..<Daily.count).filter(Daily.done).count }
    var body: some View {
        ZStack {
            AuroraBackground(dim: 0.55)
            VStack(spacing: 0) {
                PageHeader(title: T("TODAY")) { game.setDaily(false) }
                HStack { Spacer(); CoinChip(state: state) }.padding(.horizontal, 20).padding(.bottom, 8)
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        banner
                        WeeklyCard(game: game, state: state)                // THIS WEEK's city (Weekly.swift)
                        if Welcome.active { WelcomeCard(game: game, state: state) }      // the first seven days' gifts
                        login
                        ForEach(0..<Daily.count, id: \.self) { i in row(i) }
                        bonus
                        ShareRow(state: state)                              // his farthest run, to a friend (no coins for it)
                    }
                    .padding(.horizontal, 16).padding(.bottom, 40).id(tick)
                }
            }.phoneWidth()
        }
        .onAppear { breathe() }
        .onChange(of: tick) { glow = false; DispatchQueue.main.async { breathe() } }      // (the cards are made afresh after a claim: their breathing too, or what was left to collect stood still, a size too big)
    }
    /// What can be collected breathes, gently (not with Reduce Flashing).
    private func breathe() {
        guard !Calm.on else { return }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { glow = true }
    }
    private var banner: some View {
        let done = doneCount
        return HStack(spacing: 16) {
            ZStack {
                Circle().stroke(.white.opacity(0.2), lineWidth: 9)
                Circle().trim(from: 0, to: CGFloat(done) / CGFloat(max(1, Daily.count))).stroke(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), style: StrokeStyle(lineWidth: 9, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack(spacing: -3) {
                    Text("\(done)").font(display(30)).foregroundStyle(.white)
                    Text("/ \(Daily.count)").font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.75))
                }
            }
            .frame(width: 82, height: 82)
            VStack(alignment: .leading, spacing: 6) {
                Text(T("TODAY'S CHALLENGES")).font(display(19)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.55)
                Text(String(format: T("%d OF %d DONE"), done, Daily.count)).font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(gold)
                Label(String(format: T("NEW CHALLENGES IN %@"), Daily.untilTomorrow), systemImage: "clock.fill").font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(LinearGradient(colors: [Color(red: 0.4, green: 0.2, blue: 0.78).opacity(0.9), Color(red: 0.95, green: 0.33, blue: 0.45).opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.28), lineWidth: 1.5))
        .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
    }
    private var login: some View {
        let can = Daily.canClaimLogin, day = Daily.streakToday, n = Daily.loginRewards.count
        return VStack(spacing: 12) {
            HStack {
                Label(T("COME BACK EVERY DAY"), systemImage: "calendar").font(.system(size: 12, weight: .black, design: .rounded)).tracking(1).foregroundStyle(.white.opacity(0.85))
                Spacer()
            }
            HStack(spacing: 6) {
                ForEach(0..<n, id: \.self) { k in
                    let past = k < day - 1 || (!can && k == day - 1), now = can && k == day - 1, last = k == n - 1
                    VStack(spacing: 3) {
                        Text(String(format: T("DAY %d"), k + 1)).font(.system(size: 8.5, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                        ZStack {
                            Image(systemName: last ? "gift.fill" : "circle.circle.fill").font(.system(size: last ? 21 : 18, weight: .bold))
                                .foregroundStyle(past ? ink.opacity(0.3) : last ? Color(red: 0.78, green: 0.6, blue: 1) : gold)      // (day 7: a Super Box too)
                            if past { Image(systemName: "checkmark.circle.fill").font(.system(size: 15, weight: .black)).foregroundStyle(ink) }
                        }
                        .frame(height: 24)
                        Text("\(Daily.loginRewards[k])").font(.system(size: 10, weight: .heavy, design: .rounded)).monospacedDigit()
                    }
                    .foregroundStyle(past ? ink : .white).frame(maxWidth: .infinity).frame(height: 64)
                    .background(past ? AnyShapeStyle(gold) : AnyShapeStyle(Color.white.opacity(now ? 0.24 : 0.08)), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(now ? gold : .white.opacity(0.08), lineWidth: now ? 2.5 : 1))
                    .scaleEffect(now && glow ? 1.06 : 1)
                }
            }
            Button { if game.claimLogin() { tick += 1 } } label: {
                Text(can ? String(format: T("DAY %d REWARD  +%d"), day, Daily.loginReward) + (day == Daily.loginRewards.count ? "  + " + T("SUPER BOX") : "") : String(format: T("Come back tomorrow for day %d"), day % Daily.loginRewards.count + 1))
                    .font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(can ? ink : .white.opacity(0.7)).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity).frame(height: 46).background(can ? AnyShapeStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.08)), in: Capsule())
                    .shadow(color: can ? gold.opacity(0.5) : .clear, radius: 8)
            }
            .buttonStyle(Press()).disabled(!can)
        }
        .padding(14).background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.12), lineWidth: 1))
    }
    private func row(_ i: Int) -> some View {
        let t = Daily.tasks[i], p = min(Daily.progress[i], t.goal), done = Daily.done(i), got = Daily.claimed[i], hue = Self.hues[i % Self.hues.count]
        let f = t.goal > 0 ? CGFloat(p) / CGFloat(t.goal) : 0
        return HStack(spacing: 12) {
            Image(systemName: t.icon).font(.system(size: 22, weight: .bold)).foregroundStyle(.white).frame(width: 52, height: 52)
                .background(LinearGradient(colors: [hue, hue.opacity(0.6)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 15))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(.white.opacity(0.35), lineWidth: 1.5))
                .saturation(got ? 0 : 1).opacity(got ? 0.55 : 1)
            VStack(alignment: .leading, spacing: 7) {
                Text(t.title).font(.system(size: 14.5, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(got ? 0.6 : 1)).lineLimit(2).minimumScaleFactor(0.75).fixedSize(horizontal: false, vertical: true)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.black.opacity(0.35))
                        Capsule().fill(LinearGradient(colors: [hue, done ? gold : hue.opacity(0.7)], startPoint: .leading, endPoint: .trailing)).frame(width: f > 0 ? max(16, g.size.width * f) : 0)
                        Text("\(p) / \(t.goal)").font(.system(size: 10, weight: .black, design: .rounded)).foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 1).padding(.leading, 8).monospacedDigit()
                    }
                }
                .frame(height: 16)
            }
            Spacer(minLength: 2)
            claimButton(ready: done && !got, got: got, reward: t.reward) { game.claimDaily(i) }
        }
        .padding(12)
        .background(done && !got ? AnyShapeStyle(hue.opacity(0.22)) : AnyShapeStyle(Color.black.opacity(0.24)), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(done && !got ? gold : .white.opacity(0.12), lineWidth: done && !got ? 2.5 : 1))
    }
    private var bonus: some View {
        let ready = Daily.allDone && !Daily.bonusClaimed, got = Daily.bonusClaimed, done = doneCount
        return HStack(spacing: 12) {
            Image(systemName: "trophy.fill").font(.system(size: 24, weight: .bold)).foregroundStyle(ink).frame(width: 52, height: 52)
                .background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 15))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(.white.opacity(0.5), lineWidth: 1.5))
            VStack(alignment: .leading, spacing: 6) {
                Text(T("All five done")).font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(.white)
                HStack(spacing: 5) { ForEach(0..<Daily.count, id: \.self) { k in Circle().fill(k < done ? gold : Color.white.opacity(0.22)).frame(width: 11, height: 11) } }
                Label(T("+1 PHOTO BOX"), systemImage: "shippingbox.fill").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(gold)
            }
            Spacer()
            claimButton(ready: ready, got: got, reward: Daily.allDoneBonus) { game.claimDaily(Daily.count) }
        }
        .padding(12)
        .background(LinearGradient(colors: [Color(red: 0.45, green: 0.25, blue: 0.7).opacity(0.55), Color.black.opacity(0.25)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(ready ? gold : gold.opacity(0.3), lineWidth: ready ? 2.5 : 1.2))
    }
    private func claimButton(ready: Bool, got: Bool, reward: Int, _ act: @escaping () -> Bool) -> some View {
        Group {
            if got {
                VStack(spacing: 1) {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 24))
                    Text(T("DONE")).font(.system(size: 9, weight: .black, design: .rounded))
                }
                .foregroundStyle(gold).frame(width: 66)
            } else {
                Button { if act() { tick += 1 } } label: {
                    VStack(spacing: 1) {
                        if ready { Text(T("CLAIM")).font(.system(size: 13, weight: .black, design: .rounded)) }
                        HStack(spacing: 3) {
                            Image(systemName: "circle.circle.fill").font(.system(size: 10, weight: .bold))
                            Text("\(reward)").font(.system(size: ready ? 12 : 14, weight: .black, design: .rounded)).monospacedDigit()
                        }
                    }
                    .foregroundStyle(ready ? ink : gold).frame(width: 66, height: 46)
                    .background(ready ? AnyShapeStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.black.opacity(0.3)), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(ready ? .white.opacity(0.7) : gold.opacity(0.35), lineWidth: 1.5))
                    .shadow(color: ready ? gold.opacity(0.6) : .clear, radius: 8)
                    .scaleEffect(ready && glow ? 1.07 : 1)
                }
                .buttonStyle(Press()).disabled(!ready)
            }
        }
    }
}

/// SHARE here sends a card of his farthest run. (It paid 200 coins once a day until 2026-10-28: Apple's guideline 3.2.2 does not let
/// an app reward sharing, so now it is only for the fun of it.)
struct ShareRow: View {
    @ObservedObject var state: GameState
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "square.and.arrow.up.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(ink).frame(width: 46, height: 46)
                .background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 12))
            Text(T("Share your best with a friend")).font(.system(size: 14, weight: .black, design: .rounded)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.75)
            Spacer(minLength: 4)
            Button { Task { @MainActor in if let card = await ShareCard.best(state) { Sharer.share(card) } } } label: {
                Text(T("SHARE")).font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(ink).frame(width: 64, height: 44).background(gold, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(12).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.14), lineWidth: 1))
    }
}
