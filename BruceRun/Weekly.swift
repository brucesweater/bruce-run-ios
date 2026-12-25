// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// THIS WEEK (his wish, 2026-10-25: "a small event every week - Paris Week, coins doubled in Paris - so players have a reason to come
// back"). Every week one city or world is the week's own, every one of them in turn, sixteen weeks round. That week, there:
//   - every coin he picks up counts twice (the second one is paid at the end of the run);
//   - it is open to everyone, his or not: City Style shows it free, a door can lead there, the menu's chip takes him there;
//   - it has a leaderboard of its own: the farthest anyone has run in it in one run this week (WorldBoard: `week` + `weekBest`).
// A week begins on Monday at 00:00 UTC, the same moment for every player, so the whole world is in the same city.

enum Weekly {
    /// The cities and worlds in the order their weeks come (Paris first, the week of 26 October 2026): a city, a world, a city…
    static let order: [Int] = [4, 11, 1, 7, 5, 14, 3, 16, 0, 9, 6, 19, 2, 22, 15, 8].filter { Theme.picks.contains($0) }
    private static let epoch = Date(timeIntervalSince1970: 1_792_972_800)  // Monday 26 October 2026, 00:00 UTC
    private static let length: TimeInterval = 7 * 86_400
    /// Which week it is (the first is 0; the days before it count back from it).
    static var week: Int {
        #if DEBUG
        if let w = UserDefaults.standard.string(forKey: "week").flatMap({ Int($0) }) { return w }      // `-week N` (testing): as if it were week N
        #endif
        return Int(floor(Date().timeIntervalSince(epoch) / length))
    }
    static var key: String { key(of: week) }
    static func key(of week: Int) -> String { "w\(week)" }
    /// This week's city (its first half, for a paired one).
    static var city: Int { city(of: week) }
    static func city(of week: Int) -> Int { let n = order.count; return order[((week % n) + n) % n] }
    /// Whether a place is this week's (either half of a paired city).
    static func isCity(_ i: Int) -> Bool { i >= 0 && Theme.city(i) == city }
    static var name: String { Theme.cityName(city) }
    static var icon: String { Theme.all[city].icon }
    static var endsAt: Date { epoch.addingTimeInterval(Double(week + 1) * length) }
    /// How long it has left: "3d 4h", "5h 20m", "12m".
    static var endsIn: String {
        let s = max(0, Int(endsAt.timeIntervalSinceNow)), d = s / 86_400, h = s % 86_400 / 3600, m = s % 3600 / 60
        return d > 0 ? "\(d)d \(h)h" : h > 0 ? "\(h)h \(m)m" : "\(max(1, m))m"
    }

    /// His farthest run in this week's city this week, on this phone.
    static var best: Int { Leaderboard.runs(.week).first?.metres ?? 0 }
}

/// THIS WEEK, as a card: on the TODAY page.
struct WeeklyCard: View {
    let game: Game
    @ObservedObject var state: GameState
    var body: some View {
        let here = Weekly.isCity(state.theme)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(Weekly.icon).font(.system(size: 34)).frame(width: 56, height: 56).background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 3) {
                    Label(T("THIS WEEK"), systemImage: "calendar").font(.system(size: 11, weight: .black, design: .rounded)).tracking(1.5).foregroundStyle(gold)
                    Text(String(format: T("%@ WEEK"), Weekly.name)).font(display(20)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.6)
                    Label(String(format: T("Ends in %@"), Weekly.endsIn), systemImage: "clock.fill").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 5) {
                perk("circle.circle.fill", T("Every coin you pick up there counts twice"))
                perk("lock.open.fill", T("Free to play this week, even if it isn't yours yet"))
                perk("list.number", T("A leaderboard of its own: the farthest run there this week"))
            }
            Button { game.playWeekly() } label: {
                Text(here ? T("YOU'RE THERE - TAP TO RUN") : T("GO THERE")).font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(ink)
                    .frame(maxWidth: .infinity).frame(height: 44).background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
            }
            .buttonStyle(Press())
        }
        .padding(14)
        .background(LinearGradient(colors: [Color(red: 0.12, green: 0.45, blue: 0.75).opacity(0.85), Color(red: 0.2, green: 0.7, blue: 0.6).opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.3), lineWidth: 1.5))
    }
    private func perk(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(gold).frame(width: 16)
            Text(text).font(.system(size: 12.5, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.9)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// THIS WEEK, as a chip on the menu: where it is, and a tap takes him there.
struct WeeklyChip: View {
    let game: Game
    @ObservedObject var state: GameState
    var compact = false                                     // in the menu's one status line: the city and ×2 only
    var body: some View {
        Button { game.playWeekly() } label: {
            HStack(spacing: 6) {
                Text(Weekly.icon).font(.system(size: 14))
                Text(compact ? T(Theme.all[Weekly.city].name) : String(format: T("%@ WEEK"), T(Theme.all[Weekly.city].name))).font(.system(size: compact ? 13 : 12, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(compact ? 1 : 0.6)
                Text(compact ? "×2" : T("COINS ×2")).font(.system(size: 10, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 6).frame(height: 18).background(gold, in: Capsule())
            }
            .fixedSize(horizontal: compact, vertical: false)
            .foregroundStyle(.white).padding(.leading, 11).padding(.trailing, 9).frame(height: 34)
            .menuGlass(Capsule(), ring: Weekly.isCity(state.theme) ? gold : nil)      // (a gold ring: he is playing there)
        }
        .buttonStyle(Press())
    }
}

extension Game {
    /// THIS WEEK's chip or card: to its city, so the next run is there (and from the TODAY page, back to the menu).
    func playWeekly() {
        if state.daily { setDaily(false) }
        if Theme.city(state.theme) != Weekly.city { pickTheme(Weekly.city) } else { Sound.shared.play(.tap) }
    }

    /// brucerun://week: the link on the App Store's in-app event cards (Starry Night Week, 2026-11-16): to THIS WEEK's city, as
    /// the chip does. Only on the menu: a link that comes during the opening (the app launched by it) or a run waits for the menu.
    private static var weekLink = false
    func open(_ url: URL) {
        guard url.scheme?.lowercased() == "brucerun", url.host?.lowercased() == "week" else { return }
        Game.weekLink = true; takeWeekLink()
    }
    func takeWeekLink() {
        guard Game.weekLink, state.phase == .menu else { return }
        Game.weekLink = false; playWeekly()
    }
}

/// On THIS WEEK's postcard in City Style: what its week gives (and, if it is not his, that it is free till the week ends).
struct WeeklyBadge: View {
    let owned: Bool
    private var words: String {
        var w = [T("THIS WEEK"), T("COINS ×2")]
        if !owned { w.append(T("FREE")) }
        return w.joined(separator: " · ")
    }
    var body: some View {
        Label(words, systemImage: "calendar").font(.system(size: 9.5, weight: .black, design: .rounded)).foregroundStyle(ink).lineLimit(1)
            .padding(.horizontal, 8).frame(height: 20).background(gold, in: Capsule()).overlay(Capsule().stroke(.white, lineWidth: 1.5)).shadow(color: gold.opacity(0.6), radius: 6)
    }
}
