// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// The leaderboards (his wish, 2026-10-19): his runs ranked by how far they went - not by score - one board shared by every city and
// world, and one of its own for Fast Mode. The Moon's metres count like any other (his wish, 2026-10-27; until then they were left
// out for its low gravity). The best twenty of each are kept on the phone; the best of each also
// goes to the world leaderboard (WorldBoard.swift), where every player's best is set against everyone else's, with names and photos.

struct RunRecord: Codable, Identifiable, Equatable {
    let metres: Int, score: Int, date: Date, place: Int, outfit: Int
    var id: Double { date.timeIntervalSince1970 }
}

enum Leaderboard {
    enum Board: String, CaseIterable { case normal, fast, week }            // week: THIS WEEK's city (Weekly.swift), a board of its own each week
    static let size = 20
    private static func storeKey(_ b: Board, week: Int? = nil) -> String { b == .week ? "board.week." + Weekly.key(of: week ?? Weekly.week) : "board." + b.rawValue }
    static func runs(_ b: Board, week: Int? = nil) -> [RunRecord] {
        guard let data = UserDefaults.standard.data(forKey: storeKey(b, week: week)), let r = try? JSONDecoder().decode([RunRecord].self, from: data) else { return [] }
        return r
    }
    /// Puts a run on a board, and says where it came (1 for the top), or nil if it did not make the twenty. (`week`: the week the run
    /// began in, for THIS WEEK's board - a run that ends after the change is not the new week's.)
    @discardableResult static func add(_ r: RunRecord, to b: Board, week: Int? = nil) -> Int? {
        guard r.metres > 0 else { return nil }
        let store = storeKey(b, week: week)
        var all = runs(b, week: week); all.append(r); all.sort { $0.metres > $1.metres }; all = Array(all.prefix(size))
        if b == .week, let last = UserDefaults.standard.string(forKey: "board.week.last"), last != store { UserDefaults.standard.removeObject(forKey: last) }      // (last week's let go)
        if b == .week { UserDefaults.standard.set(store, forKey: "board.week.last") }
        if let data = try? JSONEncoder().encode(all) { UserDefaults.standard.set(data, forKey: store) }
        return all.firstIndex(of: r).map { $0 + 1 }
    }
}

/// The page: his photo and name, the world's board or his own runs, each for normal runs and Fast Mode.
struct LeaderboardView: View {
    let game: Game
    @ObservedObject var state: GameState
    @State private var board: Leaderboard.Board = .normal
    @State private var world = true                                         // everyone's bests, or his own runs on this phone
    @State private var photo: UIImage?
    /// What has been fetched of a world board: the rows so far, where it goes on from, and his own place when his row is further down.
    struct Loaded {
        var rows: [WorldBoard.Entry]; var next: WorldBoard.Next?; var rank: Int?
        /// The place of each row: its position, shared by rows with the same metres (1, 2, 2, 4) - the way his own place is counted on the server.
        var places: [Int] {
            var out: [Int] = []; out.reserveCapacity(rows.count)
            for (k, e) in rows.enumerated() { out.append(k > 0 && e.metres == rows[k - 1].metres ? out[k - 1] : k + 1) }
            return out
        }
    }
    private static var counted: [String: (rank: Int, at: Date)] = [:]       // places counted on the server, kept a few minutes: the count walks every player ahead of him
    @State private var counting: Set<Leaderboard.Board> = []
    @State private var found: [Leaderboard.Board: Result<Loaded, WorldBoard.Problem>] = [:]
    @State private var fetching: Set<Leaderboard.Board> = []                // a further page on its way
    @State private var stuck: Set<Leaderboard.Board> = []                   // a further page that did not come
    var body: some View {
        let mine = Leaderboard.runs(board), result = found[board], loaded = try? result?.get()
        let me = (loaded?.rows.firstIndex { $0.me }).flatMap { loaded?.places[$0] } ?? loaded?.rank      // his place: where his row is, or counted on the server
        ZStack {
            AuroraBackground(dim: 0.55)
            VStack(spacing: 0) {
                PageHeader(title: T("LEADERBOARD")) { game.setLeaderboard(false) }
                HStack(spacing: 14) {
                    ProfileBadge(image: photo, size: 64)
                    VStack(alignment: .leading, spacing: 2) {
                        Button { game.askName() } label: {                  // his name: tap to change it
                            HStack(spacing: 5) {
                                Text(Profile.name ?? T("SET YOUR NAME")).lineLimit(1).minimumScaleFactor(0.6)
                                Image(systemName: "pencil").font(.system(size: 11, weight: .black)).opacity(0.6)
                            }
                            .font(.system(size: 14, weight: .black, design: .rounded)).foregroundStyle(Profile.name == nil ? gold : .white)
                        }
                        Text((mine.first?.metres ?? 0).formatted() + " m").font(display(34)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom))
                        Text(world && me != nil ? String(format: T("#%d in the world"), me!) : board == .week ? Weekly.icon + " " + Weekly.name + " · " + String(format: T("Ends in %@"), Weekly.endsIn) : T(board == .fast ? "Fast Mode: faster and faster" : "Every city and world"))
                            .font(.system(size: 11, weight: world && me != nil ? .black : .semibold, design: .rounded)).foregroundStyle(world && me != nil ? gold : .white.opacity(0.6))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20).padding(.top, 6)
                tabs([(true, "WORLD", "globe.americas.fill"), (false, "MY RUNS", "iphone")], world, big: true) { world = $0 }.padding(.top, 12)
                tabs([(Leaderboard.Board.normal, "NORMAL", "figure.run"), (.fast, "FAST MODE", "bolt.fill"), (.week, "THIS WEEK", "calendar")], board, big: false) { board = $0 }.padding(.vertical, 8)
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 8) {                                // (lazy: the world's board can be thousands of rows long)
                        if world { worldList(result, mine: mine) } else { localList(mine) }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                }
                .refreshable { await load(force: true) }
            }.phoneWidth()
        }
        .task { photo = await Profile.image() }
        .task(id: state.namePrompt) { if !state.namePrompt { await load(force: !found.isEmpty) } }      // (again once he has a name)
        .onChange(of: board) { _, b in Task { await place(b) } }            // (his place is counted for the board being looked at only)
    }

    /// Sends his best, then fetches the top of each board, and his place on any where he is further down.
    private func load(force: Bool) async {
        await WorldBoard.submit()
        for b in Leaderboard.Board.allCases where force || found[b] == nil {
            stuck.remove(b); found[b] = await WorldBoard.page(b).map { Loaded(rows: $0.rows, next: $0.next) }
        }
        await place(board)
        #if DEBUG
        if let m = UserDefaults.standard.string(forKey: "boardRankTest").flatMap(Int.init) { NSLog("BR rank test: %d m comes %d", m, await WorldBoard.rank(.normal, metres: m) ?? -1) }      // `-boardRankTest N` (testing): the server's count, in the log
        #endif
    }
    /// His place on a board when his row is not among those fetched yet.
    /// (Only for a player whose best has reached the board: one who is not signed in to iCloud is not on it, and is told so instead.)
    private func place(_ b: Leaderboard.Board) async {
        guard WorldBoard.onBoard, Profile.name != nil, !counting.contains(b), case .success(let l)? = found[b], l.next != nil, l.rank == nil, !l.rows.contains(where: { $0.me }),
              let m = Leaderboard.runs(b).first?.metres, m > 0 else { return }
        let key = "\(b.rawValue)|\(m)|\(b == .week ? Weekly.key : "")|\((UserDefaults.standard.stringArray(forKey: "world.hidden") ?? []).count)"
        var r = Self.counted[key].flatMap { Date().timeIntervalSince($0.at) < 300 ? $0.rank : nil }
        if r == nil {
            counting.insert(b); defer { counting.remove(b) }
            r = await WorldBoard.rank(b, metres: m)
            if let r { Self.counted[key] = (r, Date()) }
        }
        if case .success(var now)? = found[b] { now.rank = r; found[b] = .success(now) }
    }
    /// The next page of a board: asked for when the list is scrolled to its end.
    private func more(_ b: Leaderboard.Board) async {
        guard !fetching.contains(b), case .success(let l)? = found[b], var next = l.next else { return }
        fetching.insert(b); stuck.remove(b); defer { fetching.remove(b) }
        for _ in 0..<8 {                                                    // (a page that adds no one - all hidden, or shown already - is followed by the next at once: the list only asks again when it has grown)
            let got = await WorldBoard.page(b, after: next)
            guard case .success(var now)? = found[b], now.next == next else { return }      // (the board was fetched afresh meanwhile)
            guard case .success(let p) = got else { stuck.insert(b); return }
            let have = Set(now.rows.map(\.id)), fresh = p.rows.filter { !have.contains($0.id) }      // (a player who moved between two pages is not shown twice)
            now.rows += fresh; now.next = p.next
            found[b] = .success(now)
            guard fresh.isEmpty, let on = p.next else { return }
            next = on
        }
        stuck.insert(b)                                                     // (eight pages with no one new: he is asked before it goes on)
    }
    /// TRY AGAIN under the list: the page once more - and if that fails too, the board from its top (a place to go on from that
    /// the server no longer takes would fail for ever). What is shown stays if even that does not come.
    private func again(_ b: Leaderboard.Board) async {
        await more(b)
        guard stuck.contains(b), case .success(let p) = await WorldBoard.page(b) else { return }
        stuck.remove(b); found[b] = .success(Loaded(rows: p.rows, next: p.next))
        await place(b)
    }

    @ViewBuilder private func worldList(_ result: Result<Loaded, WorldBoard.Problem>?, mine: [RunRecord]) -> some View {
        if Profile.name == nil {                                            // no name: he is not on it yet
            notice("person.crop.circle.badge.plus", T("Set your name to join the world leaderboard."), button: T("SET NAME")) { game.askName() }
        } else if WorldBoard.shared, WorldBoard.sendProblem == .noAccount, (try? result?.get()) != nil {      // the board can be read, but his best could not be sent: no iCloud account
            notice("icloud.slash", T("Sign in to iCloud (in the phone's Settings) to join the world leaderboard."), button: T("TRY AGAIN")) { Task { await load(force: true) } }
        }
        switch result {
        case nil:
            HStack(spacing: 10) { ProgressView().tint(.white); Text(T("Loading the world…")) }
                .font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.75)).padding(.top, 40)
        case .failure(let p):
            notice(p == .noAccount ? "icloud.slash" : p == .offline ? "wifi.slash" : "hammer.fill",
                   T(p == .noAccount ? "Sign in to iCloud (in the phone's Settings) to join the world leaderboard." : p == .offline ? "Can't reach the world leaderboard right now." : "The world leaderboard isn't open yet."),
                   button: T("TRY AGAIN")) { found = [:]; Task { await load(force: true) } }
            if !mine.isEmpty {
                Text(T("YOUR RUNS ON THIS PHONE")).font(.system(size: 12, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white.opacity(0.6)).padding(.top, 10)
                localList(mine)
            }
        case .success(let l):
            let rows = l.rows
            if rows.isEmpty && l.next == nil {
                Text(T("No one on this board yet. Be the first!")).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.7)).padding(.top, 40)
            }
            let places = l.places
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, e in worldRow(places[k], e) }
            if l.next != nil {                                              // more of the board to come: fetched when this comes into view
                if stuck.contains(board) {
                    notice("wifi.slash", T("Can't reach the world leaderboard right now."), button: T("TRY AGAIN")) { Task { await again(board) } }
                } else {
                    ProgressView().tint(.white).frame(maxWidth: .infinity).frame(height: 36)
                        .task(id: board.rawValue + "\(rows.count)") { Task { await more(board) } }      // (a task of its own: scrolling away must not cancel the fetch)
                }
            }
            if WorldBoard.onBoard, Profile.name != nil, l.next != nil, !rows.contains(where: { $0.me }), let m = mine.first?.metres, m > 0 {      // further down than what is fetched so far
                Image(systemName: "ellipsis").foregroundStyle(.white.opacity(0.5)).padding(.vertical, 2)
                worldRow(l.rank, WorldBoard.Entry(id: "me", name: Profile.name ?? "", photo: Profile.photo ?? -1, metres: m, me: true))
            }
        }
    }

    @ViewBuilder private func localList(_ runs: [RunRecord]) -> some View {
        if runs.isEmpty {
            Text(T(board == .fast ? "No Fast Mode runs yet. Try it from the menu!" : "No runs yet. Go and run!")).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.7)).padding(.top, 40)
        }
        ForEach(Array(runs.enumerated()), id: \.element.id) { k, r in row(k + 1, r) }
    }

    private func tabs<V: Equatable>(_ items: [(V, String, String)], _ now: V, big: Bool, pick: @escaping (V) -> Void) -> some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { k in
                let (v, name, icon) = items[k]
                Button { withAnimation(.easeOut(duration: 0.2)) { pick(v) } } label: {
                    Label(T(name), systemImage: icon).font(.system(size: big ? 14 : 12, weight: .black, design: .rounded)).foregroundStyle(now == v ? ink : .white).lineLimit(1).minimumScaleFactor(0.65)
                        .frame(maxWidth: .infinity).frame(height: big ? 40 : 30)
                        .background(now == v ? AnyShapeStyle(big ? AnyShapeStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.85))) : AnyShapeStyle(Color.clear), in: Capsule())
                }
            }
        }
        .padding(4).background(Color.white.opacity(0.1), in: Capsule()).padding(.horizontal, big ? 20 : 44)
    }

    private func notice(_ icon: String, _ text: String, button: String, _ act: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 22, weight: .bold)).foregroundStyle(gold).frame(width: 30)
            Text(text).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: act) {
                Text(button).font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 10).frame(height: 30).background(gold, in: Capsule())
            }
        }
        .padding(14).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(gold.opacity(0.35), lineWidth: 1))
    }

    private static func medal(_ rank: Int?) -> Color? { rank == 1 ? gold : rank == 2 ? Color(white: 0.82) : rank == 3 ? Color(red: 0.85, green: 0.55, blue: 0.3) : nil }
    private func rankBadge(_ rank: Int?) -> some View {
        let medal = Self.medal(rank)
        return Text(rank.map { "\($0)" } ?? "–").font(display((rank ?? 99) <= 3 ? 22 : (rank ?? 0) >= 1000 ? 12 : (rank ?? 0) >= 100 ? 14 : 18)).lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(medal.map { _ in ink } ?? .white).frame(width: 40, height: 40)
            .background(medal.map { AnyShapeStyle($0) } ?? AnyShapeStyle(Color.white.opacity(0.12)), in: Circle())
    }

    /// A player on the world board: where they came, their photo and name, how far they ran.
    private func worldRow(_ rank: Int?, _ e: WorldBoard.Entry) -> some View {
        let medal = Self.medal(rank)
        return HStack(spacing: 10) {
            rankBadge(rank)
            WorldFace(photo: e.photo, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(e.name).font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    if e.me { Text(T("YOU")).font(.system(size: 10, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 6).frame(height: 18).background(gold, in: Capsule()) }
                }
            }
            Spacer(minLength: 4)
            Text(e.metres.formatted() + " m").font(display(20)).foregroundStyle(e.me ? gold : .white).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(e.me ? AnyShapeStyle(gold.opacity(0.16)) : AnyShapeStyle(Color.white.opacity((rank ?? 99) <= 3 ? 0.12 : 0.06)), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(e.me ? gold : medal?.opacity(0.7) ?? .white.opacity(0.08), lineWidth: e.me || (rank ?? 99) <= 3 ? 1.5 : 1))
        .contextMenu {                                                      // a rude name can be reported (and is hidden here at once)
            if !e.me {
                Button(role: .destructive) {
                    WorldBoard.report(e.id)
                    for b in Leaderboard.Board.allCases { if case .success(var l)? = found[b] { l.rows.removeAll { $0.id == e.id }; l.rank = nil; found[b] = .success(l) } }
                    Task { await place(board) }                             // (one fewer ahead of him, perhaps: counted again)
                } label: { Label(T("Report this name"), systemImage: "flag.fill") }
            }
        }
    }

    /// One of his own runs: how far, where, in what, the score and the day.
    private func row(_ rank: Int, _ r: RunRecord) -> some View {
        let medal = Self.medal(rank)
        let place = max(0, min(Theme.all.count - 1, r.place)), o = Outfit(rawValue: r.outfit) ?? .none
        return HStack(spacing: 12) {
            rankBadge(rank)
            VStack(alignment: .leading, spacing: 3) {
                Text(r.metres.formatted() + " m").font(display(22)).foregroundStyle(.white)
                HStack(spacing: 6) {
                    Text(Theme.all[place].icon + " " + Theme.cityName(place)).lineLimit(1).minimumScaleFactor(0.6)
                    if o != .none { Text("· " + T(o.name)).lineLimit(1).minimumScaleFactor(0.6) }
                }
                .font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.7))
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 3) {
                // (the run's score stood here until 1.1: a second number beside the metres had players asking why "their score" was not ranked)
                Text(r.date.formatted(date: .abbreviated, time: .omitted)).font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.5))
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Color.white.opacity(rank <= 3 ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(medal?.opacity(0.7) ?? .white.opacity(0.08), lineWidth: rank <= 3 ? 1.5 : 1))
    }
}

/// A player's photo on the world board (the gallery photo they picked), in a thin ring.
struct WorldFace: View {
    let photo: Int, size: CGFloat
    @State private var image: UIImage?
    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFill() } else { Color.white.opacity(0.12) }
        }
        .frame(width: size, height: size).clipShape(Circle()).overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 1.5))
        .task(id: photo) { image = await Profile.face(photo) }
    }
}
