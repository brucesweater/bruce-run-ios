// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// A little at a time (his wish, 2026-10-22: "there's a lot to take in at first"). A new player meets the game first - TAP TO RUN,
// his outfits, the photos, Settings, the two corners - and the rest opens as he plays, counted in runs finished:
//   after the 1st run: TODAY (the day's challenges) - and the welcome week's gift comes up on the menu;
//   after the 2nd: the achievements, the power-up upgrades in Settings;
//   after the 3rd: FAST MODE and the MINI GAMES.
// The leaderboards are there from the first launch (since 1.1, his wish: "let the player join the leaderboard when he first downloads
// it, and an arrow to show where it is"): his name is asked straight after the guide, and an arrow points at the button until it is tapped.
// Each is announced as it opens and wears a NEW badge until it is first tapped. Anyone who has played 3 runs or more (every player from
// before this) has it all, and so does the code that unlocks everything.

enum Unlocks {
    enum Feature: String, CaseIterable {
        case today, achievements, leaderboard, upgrades, fastMode, miniGames
        /// Runs to finish before it opens.
        var runs: Int { switch self { case .leaderboard: 0; case .today: 1; case .achievements, .upgrades: 2; case .fastMode, .miniGames: 3 } }
        var name: String { switch self { case .today: "TODAY'S CHALLENGES"; case .achievements: "ACHIEVEMENTS"; case .leaderboard: "LEADERBOARDS"; case .upgrades: "POWER-UP UPGRADES"; case .fastMode: "FAST MODE"; case .miniGames: "MINI GAMES" } }
    }
    private static let d = UserDefaults.standard
    static var runs: Int {
        #if DEBUG
        if let n = d.string(forKey: "unlockRuns").flatMap(Int.init) { return n }      // `-unlockRuns N` (testing): as if N runs were done, nothing settled
        #endif
        return Records.value(.runs)
    }
    private static var all: Bool {
        #if DEBUG
        if d.string(forKey: "unlockRuns") != nil { return false }
        #endif
        return Shop.unlimited || Shop.everything || d.bool(forKey: "unlock.all")
    }
    static func open(_ f: Feature, runs n: Int = runs) -> Bool { n >= f.runs || all }
    /// Opened, and not yet tapped: the NEW badge.
    static func isNew(_ f: Feature, runs n: Int = runs) -> Bool { open(f, runs: n) && !all && !d.bool(forKey: "unlock.seen." + f.rawValue) }
    static func seen(_ f: Feature) { d.set(true, forKey: "unlock.seen." + f.rawValue) }
    /// What a run just ended opened (the number of runs before it, and after).
    static func opened(from a: Int, to b: Int) -> [Feature] { Feature.allCases.filter { a < $0.runs && b >= $0.runs && !Shop.unlimited } }
    /// Once, at launch: a player who had played before this came in finds nothing new - no badges on what he already knew.
    static func settle() {
        guard !d.bool(forKey: "unlock.settled") else { return }
        d.set(true, forKey: "unlock.settled")
        if runs >= 3 { d.set(true, forKey: "unlock.all") }
    }
}

/// The arrow over the leaderboard button, for a new player: where the leaderboard is, until he has been there (or has three runs behind him).
struct BoardArrow: View {
    @State private var up = false
    static func shows(runs: Int) -> Bool { Unlocks.isNew(.leaderboard, runs: runs) && runs < 3 }
    var body: some View {
        VStack(spacing: 1) {
            Text(T("LEADERBOARD")).font(.system(size: 11, weight: .black, design: .rounded)).tracking(1).foregroundStyle(ink).lineLimit(1).fixedSize()
                .padding(.horizontal, 9).frame(height: 22).background(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom), in: Capsule())
            Image(systemName: "arrowtriangle.down.fill").font(.system(size: 14, weight: .black)).foregroundStyle(gold)
        }
        .shadow(color: gold.opacity(0.7), radius: 6).offset(y: up ? -7 : 0).allowsHitTesting(false)
        .onAppear { withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { up = true } }
    }
}

/// The arrow over the button beside him that opens the play with him (1.1, his wish of 2026-12-05: "after the player updates the game,
/// a guide like an arrow that shows how to play with Bruce"). For everyone - whoever updates, and whoever starts new - until they have
/// been in once; a new player sees it after the leaderboard's arrow has gone, one arrow at a time.
struct TalkArrow: View {
    var leading = false                                     // the button stands on his left now (2026-12-06): the label runs to the right of it
    @State private var up = false
    static func shows(runs: Int) -> Bool { !UserDefaults.standard.bool(forKey: "talk.seen") && !BoardArrow.shows(runs: runs) }
    var body: some View {
        VStack(alignment: leading ? .leading : .trailing, spacing: 1) {
            Text(T("PLAY WITH BRUCE")).font(.system(size: 11, weight: .black, design: .rounded)).tracking(1).foregroundStyle(ink).lineLimit(1).fixedSize()
                .padding(.horizontal, 9).frame(height: 22).background(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom), in: Capsule())
            Image(systemName: "arrowtriangle.down.fill").font(.system(size: 14, weight: .black)).foregroundStyle(gold).padding(leading ? .leading : .trailing, 14)      // (over the middle of the button under it)
        }
        .shadow(color: gold.opacity(0.7), radius: 6).offset(y: up ? -7 : 0).allowsHitTesting(false)
        .onAppear { withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { up = true } }
    }
}

/// The NEW badge on something just opened.
struct NewBadge: View {
    var body: some View {
        Text(T("NEW")).font(.system(size: 9, weight: .black, design: .rounded)).foregroundStyle(ink).lineLimit(1).fixedSize().padding(.horizontal, 5).frame(height: 15)      // (its own width: on a small round button "NUEVO" was cut to "NUE…")
            .background(gold, in: Capsule()).overlay(Capsule().stroke(.white.opacity(0.8), lineWidth: 1)).shadow(color: gold.opacity(0.8), radius: 4)
    }
}
