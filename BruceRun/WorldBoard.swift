// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI
import CloudKit

// The worldwide leaderboard (his wish, 2026-10-19): every player's best, compared with everyone's, each shown with their name and
// profile photo. It lives in the app's CloudKit public database (container iCloud.<bundle identifier>): one `Player` record per
// iCloud account - name, the number of the gallery photo they picked (every copy of the game has the same photos, so no picture is
// ever uploaded), their best distance and their best Fast Mode distance. Anyone can read the board; only a player can write their
// own record (CloudKit's public database rules). A name can be reported (a `Report` record, read in the CloudKit Console) and is
// then hidden on that phone. Nothing here can stop the game: with no network, no iCloud account or the container not yet set up,
// the board says so and his own runs are still shown.

enum WorldBoard {
    static let containerID = "iCloud." + (Bundle.main.bundleIdentifier ?? "com.example.brucerun")
    struct Entry: Identifiable, Equatable { let id: String, name: String, photo: Int, metres: Int, me: Bool }
    enum Problem: Error, Equatable { case offline, noAccount, notReady }

    private static var container: CKContainer { CKContainer(identifier: containerID) }
    private static var db: CKDatabase { container.publicCloudDatabase }
    private static func key(_ b: Leaderboard.Board) -> String { b == .fast ? "fastBest" : b == .week ? "weekBest" : "best" }

    /// This player's record: named after their iCloud account (asked once, then remembered).
    static func myID() async throws -> CKRecord.ID {
        if let id = UserDefaults.standard.string(forKey: "world.me") { return CKRecord.ID(recordName: id) }
        guard try await container.accountStatus() == .available else { throw CKError(.notAuthenticated) }
        let id = "player-" + (try await container.userRecordID()).recordName
        UserDefaults.standard.set(id, forKey: "world.me"); return CKRecord.ID(recordName: id)
    }

    /// The best of each board on this phone, as the worldwide board should have them.
    static func myBests() -> (best: Int, fast: Int) { (Leaderboard.runs(.normal).first?.metres ?? 0, Leaderboard.runs(.fast).first?.metres ?? 0) }

    /// Sends his name, photo and bests, if any of them is new since the last time it was sent (or if `force`). Quietly does nothing
    /// without a name, an account or a connection: it is tried again after the next run, and when the board is opened.
    static func submit(force: Bool = false) async {
        guard let name = Profile.name, shared else { return }               // (not at all once he has taken himself off it)
        let (best, fast) = myBests(), photo = Profile.photo ?? -1, week = Weekly.best, wk = Weekly.key
        let sig = "\(name)|\(photo)|\(best)|\(fast)|\(wk)|\(week)"
        guard best > 0 || fast > 0 else { return }
        guard force || UserDefaults.standard.string(forKey: "world.sent") != sig else { sendProblem = nil; return }
        do {
            let id = try await myID()
            let rec: CKRecord
            do { rec = try await db.record(for: id) }
            catch let e as CKError where e.code == .unknownItem { rec = CKRecord(recordType: "Player", recordID: id) }      // not on the board yet. (Any other failure: nothing is sent - a fresh record saved over his own would put a lower best over a higher one)
            rec["name"] = name as CKRecordValue; rec["photo"] = photo as CKRecordValue
            rec["best"] = max(best, rec["best"] as? Int ?? 0) as CKRecordValue; rec["fastBest"] = max(fast, rec["fastBest"] as? Int ?? 0) as CKRecordValue
            if week > 0 { let same = rec["week"] as? String == wk; rec["week"] = wk as CKRecordValue; rec["weekBest"] = (same ? max(week, rec["weekBest"] as? Int ?? 0) : week) as CKRecordValue }      // THIS WEEK's board
            rec["updated"] = Date() as CKRecordValue
            _ = try await db.modifyRecords(saving: [rec], deleting: [], savePolicy: .changedKeys)
            UserDefaults.standard.set(sig, forKey: "world.sent"); sendProblem = nil
        } catch {
            NSLog("BR world board: not sent (%@)", "\(error)")
            sendProblem = (error as? CKError)?.code == .notAuthenticated ? .noAccount : .offline
        }
    }
    /// Why his best did not reach the board the last time it was sent (nil: it did, or there was nothing to send). The page shows
    /// it: reading the board needs no iCloud account, so without this a player who is not signed in was never told why he is not on it.
    private(set) static var sendProblem: Problem?
    /// His record is on the board: sent from this phone at least once, and not taken off since.
    static var onBoard: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "boardMock") { return true }
        #endif
        return shared && UserDefaults.standard.string(forKey: "world.sent") != nil
    }

    /// Where a board goes on from: its next page (the real board's, or the made-up test board's row number).
    enum Next: Equatable {
        case cursor(CKQueryOperation.Cursor), mock(Int)
        static func == (a: Next, b: Next) -> Bool { switch (a, b) { case (.cursor(let x), .cursor(let y)): x === y; case (.mock(let x), .mock(let y)): x == y; default: false } }
    }
    struct Page { var rows: [Entry]; var next: Next? }
    /// Players fetched at a time.
    static var pageSize: Int {
        #if DEBUG
        if let n = UserDefaults.standard.string(forKey: "boardPage").flatMap(Int.init), n > 0 { return n }      // `-boardPage N` (testing): small pages, to walk a short board
        #endif
        return 100
    }
    private static func players(_ b: Leaderboard.Board, above m: Int = 0) -> NSPredicate {
        let k = key(b), n = NSNumber(value: m)
        return b == .week ? NSPredicate(format: "week == %@ AND %K > %@", Weekly.key, k, n) : NSPredicate(format: "%K > %@", k, n)      // (THIS WEEK's: this week's runs only)
    }
    private static func problem(_ error: Error) -> Problem {
        NSLog("BR world board: %@", "\(error)")
        guard let e = error as? CKError else { return .offline }
        switch e.code {
        case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited, .zoneBusy, .operationCancelled: return .offline
        case .notAuthenticated: return .noAccount
        default: return .notReady                                           // the container or its record type not set up yet (CloudKit Console)
        }
    }

    /// A page of a board, best first, with this player marked: the top of it, or the page after `from` - or what is wrong.
    /// (Until 1.1 only the top 100 were ever fetched. His wish, 2026-11-27: "show as many as it has" - so the board now goes on, a
    /// page at a time as it is scrolled, for as long as there are players.)
    static func page(_ b: Leaderboard.Board, after from: Next? = nil) async -> Result<Page, Problem> {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "boardMock") { return .success(await mockPage(b, from)) }      // `-boardMock YES`: made-up test rows, to look at the page without iCloud
        #endif
        let k = key(b), me = UserDefaults.standard.string(forKey: "world.me"), hidden = Set(UserDefaults.standard.stringArray(forKey: "world.hidden") ?? [])
        do {
            let found: [(CKRecord.ID, Result<CKRecord, Error>)], cursor: CKQueryOperation.Cursor?
            if case .cursor(let c)? = from {
                (found, cursor) = try await db.records(continuingMatchFrom: c, desiredKeys: ["name", "photo", k], resultsLimit: pageSize)
            } else {
                let q = CKQuery(recordType: "Player", predicate: players(b)); q.sortDescriptors = [NSSortDescriptor(key: k, ascending: false)]
                (found, cursor) = try await db.records(matching: q, desiredKeys: ["name", "photo", k], resultsLimit: pageSize)
            }
            let rows: [Entry] = found.compactMap { id, r in
                guard let rec = try? r.get(), !hidden.contains(id.recordName), let name = rec["name"] as? String, let m = rec[k] as? Int else { return nil }
                return Entry(id: id.recordName, name: name, photo: rec["photo"] as? Int ?? -1, metres: m, me: id.recordName == me)
            }
            return .success(Page(rows: rows, next: cursor.map { .cursor($0) }))
        } catch { return .failure(problem(error)) }
    }

    /// His place on a board when his row is further down than what has been fetched: the players ahead of `metres`, plus one.
    /// CloudKit cannot count, so the records ahead of him are walked a page at a time with no fields asked for. Nil if it does not get through.
    static func rank(_ b: Leaderboard.Board, metres: Int) async -> Int? {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "boardMock") { let off = Set(UserDefaults.standard.stringArray(forKey: "world.hidden") ?? []); return mock(b).filter { !$0.me && $0.metres > metres && !off.contains($0.id) }.count + 1 }
        #endif
        let hidden = Set(UserDefaults.standard.stringArray(forKey: "world.hidden") ?? [])
        do {
            var (found, cursor) = try await db.records(matching: CKQuery(recordType: "Player", predicate: players(b, above: metres)), desiredKeys: [], resultsLimit: CKQueryOperation.maximumResults)
            var ahead = found.filter { !hidden.contains($0.0.recordName) }.count, pages = 1
            while let c = cursor, pages < 500 {                             // (a stop for a walk that would never end; far past any board this game will have)
                (found, cursor) = try await db.records(continuingMatchFrom: c, desiredKeys: [], resultsLimit: CKQueryOperation.maximumResults)
                ahead += found.filter { !hidden.contains($0.0.recordName) }.count; pages += 1
            }
            return cursor == nil ? ahead + 1 : nil
        } catch { NSLog("BR world board: place not counted (%@)", "\(error)"); return nil }
    }

    /// Whether his name and bests go on the board (OPTIONS: he can take himself off it, and the record is deleted - Apple asks that
    /// anything kept about a player online can be deleted from the app).
    static var shared: Bool { get { !UserDefaults.standard.bool(forKey: "world.optOut") } set { UserDefaults.standard.set(!newValue, forKey: "world.optOut") } }
    /// Takes him off the board: his record deleted from iCloud. True once it is gone (or there was none).
    static func deleteMe() async -> Bool {
        shared = false; UserDefaults.standard.removeObject(forKey: "world.sent")
        guard let id = UserDefaults.standard.string(forKey: "world.me") else { return true }      // (never sent: nothing to delete)
        UserDefaults.standard.set(true, forKey: "world.deletePending")      // (tried again at the next launch if this does not get through)
        do { _ = try await db.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: id)]) }
        catch let e as CKError where e.code == .unknownItem {}
        catch { NSLog("BR world board: not deleted (%@)", "\(error)"); return false }
        UserDefaults.standard.set(false, forKey: "world.deletePending"); return true
    }
    /// Back on the board.
    static func rejoin() { shared = true; UserDefaults.standard.set(false, forKey: "world.deletePending"); Task { await submit(force: true) } }
    /// At launch: a deletion that did not get through, tried again; otherwise a best not sent yet, sent.
    static func catchUp() async { if !shared { if UserDefaults.standard.bool(forKey: "world.deletePending") { _ = await deleteMe() } } else { await submit() } }

    /// Reports a name (a record the developer reads in the CloudKit Console) and hides that player on this phone.
    static func report(_ id: String) {
        var hidden = UserDefaults.standard.stringArray(forKey: "world.hidden") ?? []; hidden.append(id); UserDefaults.standard.set(hidden, forKey: "world.hidden")
        Task {
            let r = CKRecord(recordType: "Report"); r["player"] = id as CKRecordValue; r["reason"] = "name" as CKRecordValue; r["at"] = Date() as CKRecordValue
            _ = try? await db.modifyRecords(saving: [r], deleting: [])
        }
    }

    #if DEBUG
    /// `-boardMock YES`: a made-up board (14 players and him; `-boardMockCount N` for N players, to try the pages).
    private static func mock(_ b: Leaderboard.Board) -> [Entry] {
        let n = UserDefaults.standard.string(forKey: "boardMockCount").flatMap(Int.init) ?? 14
        var rows = (1...max(1, n)).map { k in Entry(id: "mock\(k)", name: "Test Runner \(k)", photo: (k * 7) % 40, metres: n == 14 ? (b == .fast ? 9000 : 5200) - k * (b == .fast ? 520 : 310) : (n - k + 1) * 37 + 400, me: false) }
        let mine = myBests(), m = b == .fast ? mine.fast : b == .week ? Weekly.best : mine.best
        if m > 0 || n == 14 { rows.append(Entry(id: "me", name: Profile.name ?? "?", photo: Profile.photo ?? -1, metres: m, me: true)) }
        return rows.sorted { $0.metres > $1.metres }
    }
    private static func mockPage(_ b: Leaderboard.Board, _ from: Next?) async -> Page {
        let hidden = Set(UserDefaults.standard.stringArray(forKey: "world.hidden") ?? [])      // (`-world.hidden "(mock3, mock4)"`: hidden players, as on the real board)
        let all = mock(b); var start = 0
        if case .mock(let k)? = from { start = k; let wait = UserDefaults.standard.string(forKey: "boardMockDelay").flatMap(Double.init) ?? 0.5; try? await Task.sleep(nanoseconds: UInt64(wait * 1e9)) }      // (a further page takes a moment, as the real one does; `-boardMockDelay S` for longer)
        let end = min(all.count, start + pageSize)
        return Page(rows: all[min(start, end)..<end].filter { !hidden.contains($0.id) }, next: end < all.count ? .mock(end) : nil)
    }
    #endif
}

extension Profile {
    /// The name he plays under, shown on the worldwide board and on his score card (asked for when he first plays: NamePrompt).
    static var name: String? {
        get { UserDefaults.standard.string(forKey: "playerName").flatMap { $0.isEmpty ? nil : $0 } }
        set { UserDefaults.standard.set(newValue, forKey: "playerName"); Task { await WorldBoard.submit(force: true) } }
    }
    /// A name tidied for the board - or nil if it will not do: empty, or rude (everyone in the world sees it).
    static func clean(_ raw: String) -> String? {
        let t = raw.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        let allowed = CharacterSet.letters.union(.decimalDigits).union(.whitespaces).union(CharacterSet(charactersIn: "_-.'"))
        var kept = String.UnicodeScalarView(); kept.append(contentsOf: t.unicodeScalars.filter { allowed.contains($0) })
        let name = String(String(kept).prefix(16)).trimmingCharacters(in: .whitespaces)
        guard name.count >= 2 else { return nil }
        let low = name.lowercased().replacingOccurrences(of: " ", with: "")
        guard !rude.contains(where: { low.contains($0) }) else { return nil }
        return name
    }
    private static let rude = ["fuck", "shit", "bitch", "cunt", "dick", "pussy", "nigg", "fag", "slut", "whore", "rape", "nazi", "hitler", "porn", "sex",
                               "傻逼", "傻b", "操你", "草你", "妈的", "他妈", "婊子", "贱人", "去死", "鸡巴", "屌"]
}

/// Asked once, when he first comes to the menu (and from Settings whenever he likes): the name for the worldwide board, with his photo.
/// It says plainly what goes public and links the privacy policy (Apple turned Pocket Court down under 5.1.2 for a leaderboard that did
/// not ask first, 2026-10-27); LATER keeps everything on the phone.
struct NamePrompt: View {
    let game: Game
    @Environment(\.openURL) private var openURL
    @State private var text = Profile.name ?? ""
    @State private var photo: UIImage?
    @FocusState private var typing: Bool
    var body: some View {
        let ok = Profile.clean(text)
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea()
            VStack(spacing: 16) {
                Text(T("WHAT'S YOUR NAME?")).font(display(30)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                Text(T("Your name, profile photo and best runs will be shown to everyone on the world leaderboard (kept in iCloud). Turn it off any time in OPTIONS.")).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                ProfileBadge(image: photo, size: 92)
                TextField("", text: $text, prompt: Text(T("Your name")).foregroundStyle(Color.gray.opacity(0.7))).focused($typing).font(.system(size: 22, weight: .heavy, design: .rounded)).multilineTextAlignment(.center)
                    .foregroundStyle(ink).padding(.vertical, 12).background(Color.white, in: RoundedRectangle(cornerRadius: 14)).submitLabel(.done)
                    .textInputAutocapitalization(.words).autocorrectionDisabled()
                if !text.isEmpty && ok == nil { Text(T("2 to 16 letters or numbers, and nothing rude.")).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(Color(red: 1, green: 0.5, blue: 0.45)) }
                let change = Profile.name != nil && ok != nil && ok != Profile.name, short = change && !Shop.canAfford(Game.renamePrice)      // a new name for one he has: 50 coins
                if short { Text(T("Not enough coins") + "  ·  \(Shop.coins) / \(Game.renamePrice)").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(Color(red: 1, green: 0.5, blue: 0.45)) }
                Button { if let ok { _ = game.setName(ok) } } label: {
                    HStack(spacing: 8) {
                        Text(T(change ? "CHANGE NAME" : "LET'S GO"))
                        if change && !Shop.unlimited { HStack(spacing: 3) { Image(systemName: "circle.circle.fill"); Text("\(Game.renamePrice)") }.font(.system(size: 16, weight: .black, design: .rounded)) }
                    }
                    .font(display(22)).foregroundStyle(ink).frame(maxWidth: .infinity).frame(height: 54)
                    .background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule()).opacity(ok == nil || short ? 0.45 : 1)
                }
                .disabled(ok == nil || short)
                if Profile.name != nil && !Shop.unlimited { Text(String(format: T("Changing your name costs %d coins."), Game.renamePrice)).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.6)) }
                Button { game.closeNamePrompt() } label: { Text(T("LATER")).font(.system(size: 14, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.7)) }
                Button { openURL(Maker.privacy) } label: { Text(T("PRIVACY POLICY")).font(.system(size: 11, weight: .bold, design: .rounded)).underline().foregroundStyle(.white.opacity(0.55)) }
            }
            .padding(24).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28)).padding(.horizontal, 26)
        }
        .task { photo = await Profile.image() }
        .onAppear { typing = text.isEmpty }
    }
}
