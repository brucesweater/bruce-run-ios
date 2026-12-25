// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// The moves the first runs never teach - and the ones that score the most. Each is shown once, as a card in the middle of the run, the
// first time it can be done (Game.offerMoveTip); one he has already done himself is never taught. All of them are listed, with how
// to do them and what they score, under MOVES in Settings.

enum Stunt: String, CaseIterable {
    case twist, corkscrew, dive, backflip, kong, wallRun, wallKick
    var name: String { ["TWIST 360", "CORKSCREW", "DIVE ROLL", "BACKFLIP", "KONG VAULT", "WALL RUN", "WALL KICK"][index] }
    var how: String {
        ["Swipe sideways in the air", "In one jump, swipe sideways and up: a twist and a flip at once", "Swipe down in the air: you dive and land rolling",
         "Swipe up while you slide", "Jump at the very last moment, right at a crate", "Be in the lane beside a wall board as the roof runs out",
         "Swipe up (or away from the wall) while you wall-run"][index]
    }
    var points: Int { [25, 60, 40, 30, 45, 50, 30][index] }
    var icon: String { ["arrow.triangle.2.circlepath", "tornado", "arrow.down.to.line", "arrow.uturn.up", "figure.gymnastics", "figure.climbing", "arrow.up.right"][index] }
    /// The trick name the run shows when it is done.
    var trick: String { ["TWIST 360", "CORKSCREW", "ROLL", "BACKFLIP", "KONG VAULT", "WALL RUN", "WALL KICK"][index] }
    private var index: Int { Stunt.allCases.firstIndex(of: self)! }

    private static let d = UserDefaults.standard
    static var learned: Set<String> { get { Set(d.stringArray(forKey: "movesLearned") ?? []) } set { d.set(Array(newValue).sorted(), forKey: "movesLearned") } }
    static var tipped: Set<String> { get { Set(d.stringArray(forKey: "movesTipped") ?? []) } set { d.set(Array(newValue).sorted(), forKey: "movesTipped") } }
    /// He did a trick: if it is one of these, he knows it now.
    static func didTrick(_ name: String) {
        guard let m = allCases.first(where: { $0.trick == name }), !learned.contains(m.rawValue) else { return }
        var l = learned; l.insert(m.rawValue); learned = l
    }
    var needsTip: Bool { !Stunt.learned.contains(rawValue) && !Stunt.tipped.contains(rawValue) }
    func markTipped() { var t = Stunt.tipped; t.insert(rawValue); Stunt.tipped = t }
    /// `-resetMoves YES` (testing): every move untaught and unlearned again.
    static func debugReset() {
        #if DEBUG
        if d.bool(forKey: "resetMoves") { d.removeObject(forKey: "movesLearned"); d.removeObject(forKey: "movesTipped") }
        #endif
    }
}

/// The card that teaches a move in the middle of a run.
struct StuntTipView: View {
    let move: Stunt
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: move.icon).font(.system(size: 20, weight: .black)).foregroundStyle(ink).frame(width: 36, height: 36).background(gold, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(T("NEW MOVE")).font(.system(size: 10, weight: .black, design: .rounded)).tracking(2).foregroundStyle(gold)
                    Text(T(move.name)).font(display(22)).foregroundStyle(.white)
                }
                Text("+\(move.points)").font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(gold).padding(.leading, 4)
            }
            Text(T(move.how)).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.92)).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(gold, lineWidth: 2))
        .padding(.horizontal, 24).id(move.rawValue)
    }
}

/// Settings: every move, how it is done, what it scores, and a tick on the ones he has done.
struct MovesCard: View {
    var body: some View {
        GlassCard {
            SectionTitle(icon: "figure.run.circle.fill", title: T("MOVES"), trailing: "\(Stunt.learned.count) / \(Stunt.allCases.count)")
            VStack(spacing: 8) {
                ForEach(Stunt.allCases, id: \.rawValue) { m in
                    let done = Stunt.learned.contains(m.rawValue)
                    HStack(spacing: 10) {
                        Image(systemName: m.icon).font(.system(size: 16, weight: .black)).foregroundStyle(done ? ink : .white).frame(width: 34, height: 34)
                            .background(done ? AnyShapeStyle(gold) : AnyShapeStyle(Color.white.opacity(0.12)), in: RoundedRectangle(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) { Text(T(m.name)).font(.system(size: 14, weight: .black, design: .rounded)).foregroundStyle(.white); Text("+\(m.points)").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(gold) }
                            Text(T(m.how)).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        if done { Image(systemName: "checkmark.seal.fill").foregroundStyle(gold) }
                    }
                }
            }
        }
    }
}
