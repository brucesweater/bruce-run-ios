// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// Power-up upgrades (his wish, 2026-10-19 - "not too much"): every power-up can be made a little better with coins, four times over.
// A timed one lasts 8% longer a level, so a third longer at the most; the Red Envelope's jackpot grows by 5 coins a level (20 to 40).
// The Bodyguard at the top level has no time limit at all: it stays with him until it takes a hit (his wish, 2026-10-19).
// Bought in Settings (UpgradesCard), asked first like everything else (Purchase.upgrade).

enum Upgrades {
    static let maxLevel = 4, step: Float = 0.08, jackpotStep = 5
    static let prices = [680, 1530, 2720, 4250]                             // for levels 1, 2, 3, 4 (doubled 2026-10-19, then 15% off 2026-10-22)
    private static let key = "powerLevels"
    private static let lock = NSLock()
    private static var levels: [Int]?                                       // (kept in hand: the power-up chips asked for them every frame, each a read of the settings)
    static func level(_ p: Power) -> Int {
        lock.lock(); defer { lock.unlock() }
        if levels == nil { levels = UserDefaults.standard.array(forKey: key) as? [Int] ?? [] }
        let a = levels!
        return p.rawValue < a.count ? min(maxLevel, max(0, a[p.rawValue])) : 0
    }
    static func set(_ p: Power, _ l: Int) {
        lock.lock(); defer { lock.unlock() }
        var a = UserDefaults.standard.array(forKey: key) as? [Int] ?? []
        while a.count < Power.allCases.count { a.append(0) }
        a[p.rawValue] = min(maxLevel, max(0, l)); UserDefaults.standard.set(a, forKey: key); levels = a
    }
    /// What the next level costs (nil once it is at the top).
    static func price(_ p: Power) -> Int? { let l = level(p); return l < maxLevel ? prices[l] : nil }
    /// The Bodyguard at the top level: no clock, only the one hit.
    static func endless(_ p: Power, at l: Int? = nil) -> Bool { p == .board && (l ?? level(p)) >= maxLevel }
    /// How long it lasts at level `l` (its own level if none is given).
    static func duration(_ p: Power, at l: Int? = nil) -> Float { p.time * (1 + step * Float(l ?? level(p))) }
    /// The Red Envelope's jackpot at level `l`.
    static func jackpot(at l: Int? = nil) -> Int { 20 + jackpotStep * (l ?? level(.mystery)) }
    /// What a power-up does at a level, in a few words: "10.8 s", or "+25 coins" for the Red Envelope.
    static func effect(_ p: Power, at l: Int) -> String {
        p == .mystery ? "+\(jackpot(at: l)) " + T("coins") : endless(p, at: l) ? "∞ " + T("NO TIME LIMIT") : String(format: "%.1f s", duration(p, at: l))
    }
}

extension Power {
    /// How long it lasts for him, upgrades and all.
    var duration: Float { Upgrades.duration(self) }
}

/// Settings: each power-up, its level in pips, what it does now, and the price of the next level.
struct UpgradesCard: View {
    @ObservedObject var state: GameState
    @Binding var pending: Purchase?
    var body: some View {
        GlassCard {
            SectionTitle(icon: "bolt.fill", title: T("POWER-UP UPGRADES"), trailing: state.freeUpgrades > 0 ? String(format: T("%d FREE LEFT"), state.freeUpgrades) : "\(state.powerLevels.reduce(0, +)) / \(Power.allCases.count * Upgrades.maxLevel)")
            VStack(spacing: 8) {
                ForEach(Power.allCases, id: \.rawValue) { p in
                    let l = p.rawValue < state.powerLevels.count ? state.powerLevels[p.rawValue] : 0
                    HStack(spacing: 10) {
                        Text(p.icon).font(.system(size: 20)).frame(width: 36, height: 36).background(hex(p.color).opacity(0.28), in: Circle())
                        VStack(alignment: .leading, spacing: 4) {
                            Text(T(p.name)).font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                            HStack(spacing: 4) {
                                ForEach(0..<Upgrades.maxLevel, id: \.self) { k in Capsule().fill(k < l ? hex(p.color) : Color.white.opacity(0.18)).frame(width: 14, height: 5) }
                                Text(Upgrades.effect(p, at: l)).font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.75)).padding(.leading, 4)
                            }
                        }
                        Spacer(minLength: 4)
                        if l < Upgrades.maxLevel {
                            Button { pending = .upgrade(p.rawValue) } label: {
                                HStack(spacing: 3) { Image(systemName: "arrow.up.circle.fill"); Text(state.freeUpgrades > 0 ? T("FREE") : Upgrades.prices[l].formatted()) }      // (the welcome week's free ones)
                                    .font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(ink)
                                    .padding(.horizontal, 10).frame(height: 30).background(gold, in: Capsule())
                            }
                            .buttonStyle(Press())
                        } else {
                            Text(T("MAX")).font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(gold).padding(.horizontal, 10)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
    }
}
