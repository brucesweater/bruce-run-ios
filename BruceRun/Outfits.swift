// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI
import UIKit

/// Dress-up: what he wears over his clothes - something on his head, often something on his back, and a trail streaming out behind him
/// as he runs. The Angel set drops in Heaven, the Demon set in Hell, King Bruce in his own world (one drop each visit), and the normal
/// sets of the painted cities and worlds drop there (Outfit.city: one drop a run, 500 m in); a set he already has pays coins instead.
/// The rest are bought with coins - the legendary sets of a city or world only once that city or world is his (Outfit.needs).
/// Built in Game (buildOutfits).
enum Outfit: Int, CaseIterable {
    case none, angel, demon, king, frost, cyber, unicorn, galaxy, starry, hacker, dragon, thunder, sketch, ronin, astronaut, swordsman, pixelBruce, scholar, crystal
    case ringRider, dj, timeTraveller, hologram, shadow, flipside, glitch, stick, agent, comicHero
    case ceo                                                                // CEO BRUCE: the hidden one (secret) - a suit and tie, only ever given by its own code
    var name: String { ["ORIGINAL", "ANGEL", "DEMON", "KING BRUCE", "FROST", "CYBER", "UNICORN", "GALAXY", "STARRY PAINTER", "HACKER", "DRAGON", "THUNDER", "SKETCH", "RONIN", "ASTRONAUT", "WANDERING SWORDSMAN", "8-BIT BRUCE", "TOP STUDENT", "CRYSTAL PRINCE", "RING RIDER", "DJ BRUCE", "TIME TRAVELLER", "HOLOGRAM BRUCE", "SILHOUETTE", "FLIPSIDE", "GLITCH", "STICK FIGURE", "AGENT", "COMIC HERO", "CEO BRUCE"][rawValue] }
    var symbol: String { ["person.fill", "sparkles", "flame.fill", "crown.fill", "snowflake", "cpu", "rainbow", "moon.stars.fill", "paintpalette.fill", "terminal.fill", "flame.circle.fill", "cloud.bolt.fill", "pencil.and.scribble", "water.waves", "globe.americas.fill", "mountain.2.fill", "gamecontroller.fill", "graduationcap.fill", "diamond.fill", "atom", "headphones", "clock.fill", "cube.transparent", "sun.horizon.fill", "arrow.up.arrow.down", "exclamationmark.triangle.fill", "figure.stand", "binoculars.fill", "bolt.fill", "briefcase.fill"][rawValue] }
    var emoji: String { ["🙂", "😇", "😈", "👑", "❄️", "🤖", "🦄", "🪐", "🎨", "💻", "🐉", "⚡️", "✏️", "🌊", "🧑‍🚀", "🗡️", "👾", "🎓", "💎", "🌀", "🎧", "⏳", "📐", "🌇", "🙃", "⚠️", "🧍", "🥽", "🦸", "💼"][rawValue] }
    /// The card's colours, top to bottom, and the colour its glow and trail take.
    var colors: [UInt32] {
        [[0x3a4a6a, 0x1a2234], [0xfff1c8, 0xf2b51a, 0x7fb8f2], [0xff5a1a, 0x7a0a0a, 0x140404], [0xffd23f, 0xd81b60, 0x4a0a5a], [0xdff6ff, 0x5ac8fa, 0x1a4a7a],
         [0x00f0ff, 0x7a2aff, 0x0a0420], [0xff7ad0, 0xffd23f, 0x7df9ff], [0x8a4aff, 0x1a0a4a, 0x02010a], [0xf4c84a, 0x3f7ac7, 0x0b1035], [0x6aff8a, 0x0a5a1a, 0x000800],
         [0xffd23f, 0xd81b1b, 0x3a0404], [0xdff6ff, 0x4a7aff, 0x0a0a2a], [0xffffff, 0xd8d8d4, 0x2a2a2a], [0xf2ead6, 0x1d3a6b, 0x24305a], [0xffffff, 0x3a4a6a, 0x05060c],
         [0xf2ede2, 0x6a6a6e, 0x1e1e20], [0xffd84a, 0x3a6aff, 0x14141e], [0xf2c84a, 0x2a3a6a, 0x14141e], [0xf4fbff, 0xb9cfd2, 0x34424a],      // the Crystal Prince: clear glass, as Glass World is
         [0xeef0f2, 0x3ad8ff, 0x10202c], [0xff4ac8, 0x3ae8ff, 0x0e0a1c], [0xf4ecd8, 0xc8a050, 0x3a2a1a], [0xe8f4ff, 0x8fd8ff, 0x0f2f6e], [0xffc070, 0xf26a3a, 0x24123e],
         [0xffd27a, 0x3ae8ff, 0x0a0e24], [0xff00dc, 0x3aff6a, 0x0a0a0e], [0xffffff, 0xf6f4ee, 0x161616],
         [0xb8ff8a, 0x2a5a2a, 0x050a05], [0xffd21a, 0xe8202a, 0x1a5fd8],
         [0xe8d9a8, 0x24304e, 0x0a0d18]][rawValue]                          // CEO Bruce: gold on navy
    }
    var glow: UInt32 { [0xffffff, 0xffe9a8, 0xff6a1a, 0xffd23f, 0x9fe8ff, 0x00f0ff, 0xff7ad0, 0xb48aff, 0xf4c84a, 0x3aff6a, 0xff8a1a, 0x8fd8ff, 0xffffff, 0x8fb4c8, 0xbfe8ff, 0xffffff, 0x4ae8f8, 0xffd23f, 0xeef8fa, 0x3ad8ff, 0xff4ac8, 0xffd890, 0x8fd8ff, 0xffa060, 0xffd27a, 0xff00dc, 0xffffff, 0x9aff6a, 0xffd21a, 0xf2d27a][rawValue] }
    /// Coins (his prices): the normal sets 1500-2000 less 15% (2026-10-22), the sets of a city or world 1000 each (they used to drop
    /// there: no city drops an outfit any more), the legendary ones 5000 (the Stick Figure 7000), Galaxy 20000. 0: found, not bought.
    /// Then (his wish, 2026-10-27) every normal set 1 coin less (999 for most) and every legendary one 500 less (4500, the Stick Figure 6500).
    var price: Int { [0, 0, 0, 0, 1274, 1444, 1529, 20000, 4500, 0, 1699, 1529, 4500, 999, 999, 999, 1614, 1359, 999, 999, 999, 999, 4500, 4500, 999, 999, 6500, 999, 999, 0][rawValue] }      // (the Hacker: a gift, Outfit.gift)
    /// The city or world that has to be his before its set can be bought (a legendary one, or a normal one of its own).
    var needs: Place? { rarity != .mythical && gift == nil ? city : nil }
    /// The hidden set (1.1, his wish): legendary, never sold, never found, in no pick and no box, counted by no achievement and no
    /// total, and not on the shelf until it is his - only its own code gives it (Shop.gifts), not even the code for everything.
    var secret: Bool { self == .ceo }
    /// The sets that are counted: every one there is to collect, without the original and the hidden one.
    static let collectable: [Outfit] = allCases.filter { $0 != .none && !$0.secret }
    /// A set only the welcome week gives, on that day (Welcome.swift): never sold, never found.
    var gift: Int? { self == .hacker ? Welcome.hackerDay : nil }
    /// A normal set the welcome week's free pick can take now (whatever world it belongs to).
    var freePick: Bool { rarity == .normal && self != .none && Shop.freeOutfitPicks > 0 }
    /// A legendary set the welcome week's legendary pick (day 1) can take now - any of them, its world his or not (not the Hacker, a gift).
    var legendaryPick: Bool { rarity == .legendary && gift == nil && !secret && Shop.freeLegendaryPicks > 0 }
    /// Taken free by one of the picks.
    var onPick: Bool { freePick || legendaryPick }
    /// Where a set belongs: three in their own realms, the rest in their own cities and worlds (where the normal ones drop).
    var realm: Realm? { self == .angel ? .heaven : self == .demon ? .hell : self == .king ? .bruce : nil }
    var city: Place? { self == .starry ? .starryNight : self == .hacker ? .codeCity : self == .sketch ? .lineCity : self == .ronin ? .ukiyoe : self == .astronaut ? .moon : self == .swordsman ? .inkWash : self == .crystal ? .glass : self == .ringRider ? .tube : self == .dj ? .song : self == .timeTraveller ? .timeTravel : self == .hologram ? .blueprint : self == .shadow ? .silhouette : self == .flipside ? .upsideDown : self == .glitch ? .broken : self == .agent ? .thermal : self == .comicHero ? .comic : nil }
    /// How rare a set is (his choice, 2026-10-19): the four MYTHICAL ones - Angel, Demon, King Bruce, Galaxy - the six LEGENDARY ones,
    /// and the rest NORMAL. Only the mythical and legendary sets start a run with a power-up (perk). The legendary ones are bought, not found.
    enum Rarity: Int { case normal, legendary, mythical }
    var rarity: Rarity {
        [.angel, .demon, .king, .galaxy].contains(self) ? .mythical : [.starry, .hacker, .sketch, .stick, .hologram, .shadow, .ceo].contains(self) ? .legendary : .normal
    }
    var legendary: Bool { rarity != .normal }                              // legendary or better
    /// The wardrobe's order: the original first, then the mythical sets, the legendary ones, and the rest as they came.
    static let shelf: [Outfit] = [.none] + allCases.filter { $0.rarity == .mythical } + allCases.filter { $0.rarity == .legendary } + allCases.filter { $0 != .none && $0.rarity == .normal }
    /// What the mythical and legendary sets start every run with: the Angel his Bodyguard, the Demon a Jailbreak Sprint, the King Mega
    /// Bruce, Galaxy a Handsome Takeoff; the Starry Painter a Charm Magnet, the Hacker Bullet Time, the Sketch a Fan Club, the Stick Figure
    /// a Coin Frenzy, Hologram Bruce a Handsome Takeoff, the Silhouette a Jailbreak Sprint. Normal sets start with nothing.
    var perk: Power? { rarity == .normal ? nil : [.angel: Power.board, .demon: .sprint, .king: .mega, .galaxy: .sneakers, .starry: .magnet, .hacker: .slowmo, .sketch: .double, .stick: .frenzy, .hologram: .sneakers, .shadow: .sprint, .ceo: .frenzy][self] }
    static let mythicColors: [Color] = [0xff4fd8, 0xffd23f, 0x3aff9a, 0x3ad8ff, 0x8a5cff].map(hex)
    static func found(in r: Realm) -> Outfit? { r == .heaven ? .angel : r == .hell ? .demon : r == .bruce ? .king : nil }
    /// (Cities and worlds drop no outfit any more, 2026-10-22: their sets are bought once the place is his. Only the realms drop theirs.)
}

extension Shop {
    static var outfits: Set<Int> {
        get { renumberOutfits(); return Set(UserDefaults.standard.array(forKey: "ownedOutfits") as? [Int] ?? []) }
        set { UserDefaults.standard.set(newValue.sorted(), forKey: "ownedOutfits") }
    }
    /// What he has on (0: nothing extra).
    static var outfit: Int { get { renumberOutfits(); return UserDefaults.standard.integer(forKey: "outfit") } set { UserDefaults.standard.set(newValue, forKey: "outfit") } }
    static func ownsOutfit(_ i: Int) -> Bool { i == 0 || outfits.contains(i) }
    /// The Ninja, the Phoenix and the Pirate were taken out (his wish, 2026-10-19) and every outfit after each moved up: what he owns
    /// and what he has on move with them, and one he had bought is paid back. Runs once, before either is first read.
    private static var outfitsChecked = false
    static func renumberOutfits() {
        guard !outfitsChecked else { return }
        outfitsChecked = true
        let d = UserDefaults.standard
        guard d.integer(forKey: "outfitNumbering") < 1 else { return }
        d.set(1, forKey: "outfitNumbering")
        func move(_ i: Int) -> Int? { i == 4 || i == 13 || i == 14 ? nil : i < 4 ? i : i < 13 ? i - 1 : i - 3 }
        let owned = d.array(forKey: "ownedOutfits") as? [Int] ?? []
        if !owned.isEmpty {
            d.set(Set(owned.compactMap(move)).sorted(), forKey: "ownedOutfits")
            coins += owned.reduce(0) { $0 + ($1 == 4 ? 500 : $1 == 13 ? 1600 : $1 == 14 ? 1300 : 0) }
        }
        if d.object(forKey: "outfit") != nil { d.set(move(d.integer(forKey: "outfit")) ?? 0, forKey: "outfit") }
    }
}

// MARK: Pictures for the trails

extension Art {
    /// A feather, white, for the Angel's trail.
    static let feather: UIImage = image(64, 128, opaque: false) { g, w, h in
        g.setFillColor(UIColor.white.cgColor)
        g.move(to: CGPoint(x: w / 2, y: 4)); g.addQuadCurve(to: CGPoint(x: w / 2, y: h - 10), control: CGPoint(x: w * 1.05, y: h * 0.45))
        g.addQuadCurve(to: CGPoint(x: w / 2, y: 4), control: CGPoint(x: -w * 0.05, y: h * 0.45)); g.fillPath()
        g.setStrokeColor(UIColor(white: 0.82, alpha: 1).cgColor); g.setLineWidth(3)
        g.move(to: CGPoint(x: w / 2, y: 10)); g.addLine(to: CGPoint(x: w / 2, y: h)); g.strokePath()
    }
    /// A four-pointed star, for sparkles.
    static let star: UIImage = image(64, 64, opaque: false) { g, w, h in
        let c = CGPoint(x: w / 2, y: h / 2)
        g.setFillColor(UIColor.white.cgColor)
        g.move(to: CGPoint(x: c.x, y: 0))
        for (x, y) in [(c.x + 6, c.y - 6), (w, c.y), (c.x + 6, c.y + 6), (c.x, h), (c.x - 6, c.y + 6), (0, c.y), (c.x - 6, c.y - 6)] as [(CGFloat, CGFloat)] { g.addLine(to: CGPoint(x: x, y: y)) }
        g.closePath(); g.fillPath()
    }
    /// A snowflake.
    static let snowflake: UIImage = image(64, 64, opaque: false) { g, w, h in
        g.setStrokeColor(UIColor.white.cgColor); g.setLineWidth(4); g.setLineCap(.round)
        let c = CGPoint(x: w / 2, y: h / 2)
        for k in 0..<6 {
            let a = CGFloat(k) * .pi / 3, tip = CGPoint(x: c.x + cos(a) * 28, y: c.y + sin(a) * 28)
            g.move(to: c); g.addLine(to: tip)
            for (d, l) in [(14.0, 9.0), (21.0, 6.0)] as [(CGFloat, CGFloat)] {
                let p = CGPoint(x: c.x + cos(a) * d, y: c.y + sin(a) * d)
                for s in [-1.0, 1.0] as [CGFloat] { g.move(to: p); g.addLine(to: CGPoint(x: p.x + cos(a + s * 0.8) * l, y: p.y + sin(a + s * 0.8) * l)) }
            }
        }
        g.strokePath()
    }
    /// A square pixel with a bright edge, for the Cyber trail.
    static let pixel: UIImage = image(32, 32, opaque: false) { g, w, h in
        g.setFillColor(UIColor(white: 1, alpha: 0.55).cgColor); g.fill(CGRect(x: 4, y: 4, width: w - 8, height: h - 8))
        g.setStrokeColor(UIColor.white.cgColor); g.setLineWidth(3); g.stroke(CGRect(x: 4, y: 4, width: w - 8, height: h - 8))
    }
    /// The King's cape: red velvet with a band of gold at the edges and his B embroidered on it.
    static let cape: UIImage = image(256, 384) { g, w, h in
        g.setFillColor(UIColor(hex: 0x9a0a1a).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for k in 0..<12 { g.setFillColor(UIColor(white: 0, alpha: 0.06 + 0.04 * CGFloat(k % 2)).cgColor); g.fill(CGRect(x: CGFloat(k) * w / 12, y: 0, width: w / 24, height: h)) }      // the folds
        g.setFillColor(UIColor(hex: 0xffc61a).cgColor)
        g.fill(CGRect(x: 0, y: 0, width: 14, height: h)); g.fill(CGRect(x: w - 14, y: 0, width: 14, height: h)); g.fill(CGRect(x: 0, y: h - 18, width: w, height: 18))
        let p = NSMutableParagraphStyle(); p.alignment = .center
        ("B" as NSString).draw(in: CGRect(x: 0, y: h * 0.3, width: w, height: h * 0.4), withAttributes: [.font: UIFont.systemFont(ofSize: 130, weight: .black), .foregroundColor: UIColor(hex: 0xffc61a), .paragraphStyle: p])
    }
    /// The King's medallion.
    static let medallion: UIImage = image(128, 128, opaque: false) { g, w, h in
        let r = CGRect(x: 0, y: 0, width: w, height: h)
        g.setFillColor(UIColor(hex: 0xffc61a).cgColor); g.fillEllipse(in: r)
        g.setStrokeColor(UIColor(hex: 0xfff3b0).cgColor); g.setLineWidth(8); g.strokeEllipse(in: r.insetBy(dx: 8, dy: 8))
        let p = NSMutableParagraphStyle(); p.alignment = .center
        ("B" as NSString).draw(in: CGRect(x: 0, y: 14, width: w, height: h - 14), withAttributes: [.font: UIFont.systemFont(ofSize: 84, weight: .black), .foregroundColor: UIColor(hex: 0x9a6a00), .paragraphStyle: p])
    }
    /// A spiral galaxy seen from above: a blazing core and two arms of stars sweeping out, blue to pink.
    static let spiralGalaxy: UIImage = image(256, 256, opaque: false) { g, w, h in
        let c = CGPoint(x: w / 2, y: h / 2), cs = CGColorSpaceCreateDeviceRGB()
        if let core = CGGradient(colorsSpace: cs, colors: [UIColor.white.cgColor, UIColor(hex: 0xc9a8ff, alpha: 0.8).cgColor, UIColor(hex: 0x5a2aff, alpha: 0).cgColor] as CFArray, locations: [0, 0.25, 1]) {
            g.drawRadialGradient(core, startCenter: c, startRadius: 0, endCenter: c, endRadius: w * 0.3, options: [])
        }
        var seed: UInt64 = 99
        func r() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((seed >> 33) % 10000) / 10000 }
        for arm in 0..<2 {
            for k in 0..<420 {
                let t = CGFloat(k) / 420, a = CGFloat(arm) * .pi + t * 3.6 * .pi, rad = 10 + t * w * 0.44
                let jx = (r() - 0.5) * (6 + t * 26), jy = (r() - 0.5) * (6 + t * 26)
                let col = UIColor(red: 0.45 + 0.55 * t, green: 0.55 - 0.25 * t, blue: 1.0, alpha: 0.75 - 0.45 * t)
                let s = 1.5 + r() * 3.5 * (1 - t)
                g.setFillColor(col.cgColor); g.fillEllipse(in: CGRect(x: c.x + cos(a) * rad + jx - s / 2, y: c.y + sin(a) * rad + jy - s / 2, width: s, height: s))
            }
        }
        for _ in 0..<80 { let s = 1 + r() * 2; g.setFillColor(UIColor(white: 1, alpha: 0.4 + r() * 0.6).cgColor); g.fillEllipse(in: CGRect(x: r() * w, y: r() * h, width: s, height: s)) }
    }
    /// The Galaxy cloak: night sky with nebulae drifting in it, stars, a constellation, and a glowing violet hem.
    static let starCape: UIImage = image(256, 384) { g, w, h in
        let cs = CGColorSpaceCreateDeviceRGB()
        if let bg = CGGradient(colorsSpace: cs, colors: [UIColor(hex: 0x06061a).cgColor, UIColor(hex: 0x1a0a3a).cgColor, UIColor(hex: 0x2a0a4a).cgColor] as CFArray, locations: [0, 0.6, 1]) {
            g.drawLinearGradient(bg, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        }
        var seed: UInt64 = 7
        func r() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((seed >> 33) % 10000) / 10000 }
        for (hex, x, y, rad) in [(0xb04aff, 0.3, 0.3, 120.0), (0xff4fb0, 0.7, 0.55, 110.0), (0x3a7aff, 0.4, 0.8, 130.0)] as [(UInt32, CGFloat, CGFloat, CGFloat)] {
            let p = CGPoint(x: x * w, y: y * h)
            if let neb = CGGradient(colorsSpace: cs, colors: [UIColor(hex: hex, alpha: 0.55).cgColor, UIColor(hex: hex, alpha: 0).cgColor] as CFArray, locations: [0, 1]) {
                g.drawRadialGradient(neb, startCenter: p, startRadius: 0, endCenter: p, endRadius: rad, options: [])
            }
        }
        for _ in 0..<260 { let s = 0.8 + r() * r() * 4; g.setFillColor(UIColor(white: 1, alpha: 0.35 + r() * 0.65).cgColor); g.fillEllipse(in: CGRect(x: r() * w, y: r() * h, width: s, height: s)) }
        let pts = [CGPoint(x: 0.25, y: 0.2), CGPoint(x: 0.42, y: 0.28), CGPoint(x: 0.55, y: 0.22), CGPoint(x: 0.68, y: 0.35), CGPoint(x: 0.6, y: 0.48)].map { CGPoint(x: $0.x * w, y: $0.y * h) }
        g.setStrokeColor(UIColor(white: 1, alpha: 0.45).cgColor); g.setLineWidth(1.5); g.addLines(between: pts); g.strokePath()
        for p in pts { g.setFillColor(UIColor.white.cgColor); g.fillEllipse(in: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)) }
        g.setStrokeColor(UIColor(hex: 0xc77dff).cgColor); g.setLineWidth(10); g.stroke(CGRect(x: 0, y: 0, width: w, height: h).insetBy(dx: 5, dy: 5))
    }
    /// Mother-of-pearl in rainbow bands, for the Unicorn's horn.
    static let pearl: UIImage = image(32, 256) { g, w, h in
        let cs = CGColorSpaceCreateDeviceRGB()
        let cols = [0xff9ad5, 0xffe59a, 0xa8f7ff, 0xc9a8ff, 0xff9ad5].map { UIColor(hex: UInt32($0)).cgColor }
        if let grad = CGGradient(colorsSpace: cs, colors: cols as CFArray, locations: [0, 0.25, 0.5, 0.75, 1]) { g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: []) }
    }
}

// MARK: The wardrobe card

/// One outfit in the wardrobe: its colours, its sign, its name, and whether he wears it, has it, can buy it, or must go and find it.
/// The mythical sets have a rainbow of light running round them, the legendary ones a band in their own colours.
struct OutfitTile: View {
    let outfit: Outfit
    let owned: Bool
    let wearing: Bool
    var free = false                                                        // the welcome week's pick can take it (passed in, so it redraws)
    var locked = false                                                      // its world is not his yet
    var body: some View {
        let cols = outfit.colors.map { hex($0) }
        ZStack {
            RoundedRectangle(cornerRadius: 18).fill(LinearGradient(colors: cols, startPoint: .top, endPoint: .bottom))
            RadialGradient(colors: [hex(outfit.glow).opacity(0.55), .clear], center: .center, startRadius: 4, endRadius: 60)
            VStack(spacing: 4) {
                Image(systemName: outfit.symbol).font(.system(size: 34, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [.white, hex(outfit.glow)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: hex(outfit.glow), radius: 10)
                    .symbolEffect(.pulse, isActive: wearing)
                Text(T(outfit.name)).font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    .shadow(color: .black.opacity(0.8), radius: 3)
                if let p = outfit.perk {                                        // the power-up it brings to a run (on a button there, since 1.1)
                    Text("+ " + p.icon + " " + T(p.name)).font(.system(size: 7, weight: .black, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
                        .padding(.horizontal, 6).frame(height: 14).background(Color.black.opacity(0.45), in: Capsule())
                }
                badge
            }
            .padding(.horizontal, 6).padding(.vertical, 8)
            if !owned { RoundedRectangle(cornerRadius: 18).fill(Color.black.opacity(0.32)) }
        }
        .aspectRatio(0.82, contentMode: .fit)
        .overlay {
            switch outfit.rarity {
            case .mythical: LegendBorder(colors: Outfit.mythicColors, width: 4)            // the rarest: a rainbow of light running round it
            case .legendary: LegendBorder(colors: cols + [hex(outfit.glow)])
            case .normal: RoundedRectangle(cornerRadius: 18).stroke(wearing ? gold : .white.opacity(0.2), lineWidth: wearing ? 3 : 1)
            }
        }
        .overlay(alignment: .topTrailing) {
            if outfit != .none {
                let r = outfit.rarity
                Text(T(r == .mythical ? "MYTHICAL" : r == .legendary ? "LEGENDARY" : "NORMAL")).font(.system(size: 7, weight: .black, design: .rounded)).tracking(1)
                    .foregroundStyle(r == .normal ? Color.white.opacity(0.85) : r == .mythical ? .white : ink)
                    .padding(.horizontal, 5).frame(height: 14)
                    .background(r == .mythical ? AnyShapeStyle(LinearGradient(colors: [hex(0xff4fd8), hex(0x8a5cff), hex(0x3ad8ff)], startPoint: .leading, endPoint: .trailing)) : r == .legendary ? AnyShapeStyle(gold) : AnyShapeStyle(Color.black.opacity(0.45)), in: Capsule())
                    .padding(6)
            }
        }
        .shadow(color: wearing ? hex(outfit.glow).opacity(0.8) : .black.opacity(0.3), radius: wearing ? 12 : 4)
        .scaleEffect(wearing ? 1.04 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: wearing)
    }
    @ViewBuilder private var badge: some View {
        if wearing { pill(T("WEARING"), fill: gold, text: ink) }
        else if owned { pill(T("WEAR"), fill: .white.opacity(0.22), text: .white) }
        else if let g = outfit.gift { HStack(spacing: 3) { Image(systemName: "gift.fill").foregroundStyle(gold); Text(String(format: T("DAY %d"), g)) }      // the welcome week's
            .font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(.white).padding(.horizontal, 8).frame(height: 20).background(Color.black.opacity(0.5), in: Capsule()) }
        else if free { pill(T("FREE"), fill: gold, text: ink) }
        else if outfit.price > 0 { HStack(spacing: 3) { Image(systemName: locked ? "lock.fill" : "circle.circle.fill").foregroundStyle(gold); Text("\(outfit.price)") }
            .font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(.white).padding(.horizontal, 8).frame(height: 20).background(Color.black.opacity(0.5), in: Capsule()) }
        else { HStack(spacing: 3) { Image(systemName: "lock.fill"); Text(outfit.city.map { T(Theme.all[$0.rawValue].name) } ?? T(outfit.realm == .heaven ? "HEAVEN" : outfit.realm == .hell ? "HELL" : "BRUCE'S WORLD")).lineLimit(1).minimumScaleFactor(0.6) }
            .font(.system(size: 9, weight: .black, design: .rounded)).foregroundStyle(.white).padding(.horizontal, 7).frame(height: 20).background(Color.black.opacity(0.5), in: Capsule()) }
    }
    private func pill(_ s: String, fill: Color, text: Color) -> some View {
        Text(s).font(.system(size: 10, weight: .black, design: .rounded)).foregroundStyle(text).padding(.horizontal, 9).frame(height: 20).background(fill, in: Capsule())
    }
}

/// A band of light running round a legendary card.
struct LegendBorder: View {
    let colors: [Color]
    var width: CGFloat = 3
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
            let a = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3) / 3 * 360
            RoundedRectangle(cornerRadius: 18).strokeBorder(AngularGradient(colors: colors + [colors[0]], center: .center, angle: .degrees(a)), lineWidth: width)
        }
        .allowsHitTesting(false)
    }
}

// MARK: Pictures for the newer sets

extension Art {
    /// The Earth for Galaxy: blue oceans, green and tan continents, white ice at the poles, and cloud over it.
    static let earth: UIImage = image(512, 256) { g, w, h in
        for y in 0..<Int(h) { for x in stride(from: 0, to: Int(w), by: 2) {
            let fx = CGFloat(x), fy = CGFloat(y), lat = abs(fy / h - 0.5) * 2
            let n = vnoise(fx / 70, fy / 50, 3) * 0.7 + vnoise(fx / 22, fy / 18, 4) * 0.3
            var c: UIColor
            if lat > 0.86 { c = UIColor(hex: 0xf2f6fa) }
            else if n > 0.58 { c = lat < 0.35 && vnoise(fx / 40, fy / 40, 9) > 0.55 ? UIColor(hex: 0xc8a860) : UIColor(hex: 0x3a8a3e).mixed(UIColor(hex: 0x6aa84a), vnoise(fx / 12, fy / 12, 5)) }
            else { c = UIColor(hex: 0x123a8a).mixed(UIColor(hex: 0x2a78c8), max(0, n - 0.3) * 2) }
            let cloud = vnoise(fx / 30 + 7, fy / 14, 11)
            if cloud > 0.62 { c = c.mixed(.white, min(0.85, (cloud - 0.62) * 4)) }
            g.setFillColor(c.cgColor); g.fill(CGRect(x: fx, y: fy, width: 2, height: 1))
        } }
    }
    /// The Moon: grey, its dark seas, craters.
    static let moonSurface: UIImage = image(256, 128) { g, w, h in
        g.setFillColor(UIColor(hex: 0xb8b8b4).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for y in 0..<Int(h) { for x in 0..<Int(w) where vnoise(CGFloat(x) / 30, CGFloat(y) / 22, 21) > 0.6 { g.setFillColor(UIColor(white: 0.45, alpha: 0.5).cgColor); g.fill(CGRect(x: x, y: y, width: 1, height: 1)) } }
        var d = PaintDice(1969)
        for _ in 0..<60 { let r = d.r(2, 9), p = CGPoint(x: d.next() * w, y: d.next() * h)
            g.setFillColor(UIColor(white: 0.38, alpha: 0.55).cgColor); g.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
            g.setStrokeColor(UIColor(white: 0.92, alpha: 0.6).cgColor); g.setLineWidth(1); g.strokeEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }
    }
    /// Straw for the Starry Painter's hat: yellow strokes, woven.
    static let straw: UIImage = image(128, 128) { g, w, h in
        g.setFillColor(UIColor(hex: 0xd8a83a).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        flow(g, w, h, count: 260, seed: 1888, len: 10...18, wid: 3...5, ridge: 0.3, dir: { x, y in (Int(y / 16) % 2 == 0 ? 0.2 : -0.2) }) { _, _, d in UIColor(hex: d.pick([0xf2c84a, 0xe0b040, 0xc8902a, 0xf8dc7a])) }
    }
    /// One dab of paint, for the Starry Painter's trail.
    static let paintDab: UIImage = image(64, 64, opaque: false) { g, w, h in
        stroke(g, CGPoint(x: 10, y: 40), CGPoint(x: 54, y: 24), CGPoint(x: 32, y: 22), 16, .white, ridge: 0.25)
    }
    /// A star as he painted them: a yellow heart in rings of light.
    static let paintedStar: UIImage = image(128, 128, opaque: false) { g, w, h in
        var d = PaintDice(7)
        for ring in (1...4).reversed() { for _ in 0..<(10 * ring) {
            let a = d.r(0, 2 * .pi), r = CGFloat(ring) * 13 + d.r(-3, 3)
            dab(g, CGPoint(x: 64 + cos(a) * r, y: 64 + sin(a) * r), a + .pi / 2, d.r(10, 16), 5, ring % 2 == 0 ? ramp(VG.warm, d.r(0.5, 0.9)) : ramp(VG.cool, d.r(0.2, 0.6)), ridge: 0.2)
        } }
        g.setFillColor(UIColor(hex: 0xf8d14c).cgColor); g.fillEllipse(in: CGRect(x: 52, y: 52, width: 24, height: 24))
    }
    /// The Dragon's scales: red, overlapping, edged in gold.
    static let dragonScales: UIImage = image(128, 128) { g, w, h in
        g.setFillColor(UIColor(hex: 0x9a0e10).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for r in 0..<8 { for c in 0..<9 {
            let x = CGFloat(c) * 16 - (r % 2 == 0 ? 0 : 8), y = CGFloat(r) * 16
            g.setFillColor(UIColor(hex: 0xd81e1e).cgColor); g.fillEllipse(in: CGRect(x: x, y: y, width: 18, height: 18))
            g.setStrokeColor(UIColor(hex: 0xffc61a).cgColor); g.setLineWidth(1.6); g.strokeEllipse(in: CGRect(x: x + 1, y: y + 1, width: 16, height: 16))
        } }
    }
}

// MARK: Pictures for the Sketch and the Unicorn

extension Art {
    /// A squiggle of ink, for the Sketch's trail.
    static let scribble: UIImage = image(64, 64, opaque: false) { g, w, h in
        inkLine(g, (0..<10).map { k in CGPoint(x: 8 + CGFloat(k) * 5, y: 32 + (k % 2 == 0 ? -14 : 14)) }, width: 3.5, seed: 3)
    }
    /// A ring of scribbled loops, for the Sketch's halo.
    static let scribbleRing: UIImage = image(256, 256, opaque: false) { g, w, h in
        var pts: [CGPoint] = []
        for k in 0..<90 { let a = CGFloat(k) / 90 * 2 * .pi * 3, r = 96 + 12 * sin(CGFloat(k) * 1.7); pts.append(CGPoint(x: 128 + cos(a) * r, y: 128 + sin(a) * r)) }
        inkLine(g, pts, width: 5, seed: 8)
    }
    /// A sheet of sketch paper for the Sketch's cape: his B drawn big, hatching, stars and arrows doodled round it.
    static let sketchPaper: UIImage = image(256, 384) { g, w, h in
        g.setFillColor(UIColor(hex: LN.paper).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        g.setStrokeColor(UIColor(hex: 0xb8c8e0).cgColor); g.setLineWidth(1.5)
        for k in 0..<24 { let y = CGFloat(k) * 16 + 10; g.move(to: CGPoint(x: 0, y: y)); g.addLine(to: CGPoint(x: w, y: y)) }      // ruled
        g.strokePath()
        inkRect(g, CGRect(x: 6, y: 6, width: w - 12, height: h - 12), width: 5, seed: 1)
        let ps = NSMutableParagraphStyle(); ps.alignment = .center
        ("B" as NSString).draw(in: CGRect(x: 0, y: 70, width: w, height: 200), withAttributes: [.font: UIFont.systemFont(ofSize: 170, weight: .black), .foregroundColor: UIColor.clear, .strokeColor: UIColor(hex: LN.ink), .strokeWidth: 3, .paragraphStyle: ps])
        var k: CGFloat = 0; while k < w { inkLine(g, [CGPoint(x: k, y: h - 20), CGPoint(x: k + 40, y: h - 70)], width: 2, seed: UInt64(k)); k += 14 }
        for (x, y) in [(40, 50), (210, 60), (50, 300), (200, 290)] as [(CGFloat, CGFloat)] { inkLine(g, [CGPoint(x: x - 12, y: y), CGPoint(x: x + 12, y: y)], width: 3, seed: 2); inkLine(g, [CGPoint(x: x, y: y - 12), CGPoint(x: x, y: y + 12)], width: 3, seed: 3) }
    }
    /// The Unicorn's mane: stripes of the rainbow, a little ragged at the ends.
    static let rainbowMane: UIImage = image(128, 256) { g, w, h in
        let hues: [UInt32] = [0xff4a6a, 0xff9a3a, 0xffe04a, 0x5ae06a, 0x4ab8ff, 0x8a6aff, 0xd86aff]
        for (i, c) in hues.enumerated() { g.setFillColor(UIColor(hex: c).cgColor); g.fill(CGRect(x: CGFloat(i) * w / 7, y: 0, width: w / 7 + 1, height: h)) }
        g.setFillColor(UIColor(white: 1, alpha: 0.25).cgColor); for k in 0..<14 { g.fill(CGRect(x: CGFloat(k) * w / 14, y: 0, width: 2, height: h)) }
    }
    /// A heart, white, for the Unicorn's trail.
    static let heart: UIImage = image(64, 64, opaque: false) { g, w, h in
        g.setFillColor(UIColor.white.cgColor)
        g.move(to: CGPoint(x: 32, y: 56)); g.addCurve(to: CGPoint(x: 6, y: 22), control1: CGPoint(x: 14, y: 44), control2: CGPoint(x: 4, y: 34))
        g.addArc(center: CGPoint(x: 19, y: 20), radius: 13, startAngle: .pi, endAngle: 0, clockwise: false)
        g.addArc(center: CGPoint(x: 45, y: 20), radius: 13, startAngle: .pi, endAngle: 0, clockwise: false)
        g.addCurve(to: CGPoint(x: 32, y: 56), control1: CGPoint(x: 60, y: 34), control2: CGPoint(x: 50, y: 44)); g.fillPath()
    }
}

extension Art {
    /// A rainbow's arc, its seven bands soft at the edges, clear inside and out.
    static let rainbowArc: UIImage = image(512, 256, opaque: false) { g, w, h in
        let hues: [UInt32] = [0xff4a6a, 0xff9a3a, 0xffe04a, 0x5ae06a, 0x4ab8ff, 0x6a6aff, 0xc86aff]
        let c = CGPoint(x: w / 2, y: h), outer = w / 2 - 4, band = outer * 0.29 / 7
        g.setLineCap(.butt)
        for (i, hex) in hues.enumerated() {
            g.setStrokeColor(UIColor(hex: hex, alpha: 0.9).cgColor); g.setLineWidth(band + 1)
            g.addArc(center: c, radius: outer - band * (CGFloat(i) + 0.5), startAngle: .pi, endAngle: 2 * .pi, clockwise: false); g.strokePath()
        }
        g.setStrokeColor(UIColor(white: 1, alpha: 0.35).cgColor); g.setLineWidth(3)
        g.addArc(center: c, radius: outer - band * 2.5, startAngle: .pi, endAngle: 2 * .pi, clockwise: false); g.strokePath()
    }
}

extension Art {
    /// The Swordsman's robe: white silk with mountains washed along its hem, bamboo leaves and his seal.
    static let inkRobe: UIImage = image(256, 384) { g, w, h in
        g.setFillColor(UIColor(hex: 0xf4f1ea).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        var d = PaintDice(29), x: CGFloat = -20
        while x < w + 20 { let pw = d.r(40, 90), ph = d.r(60, 150), px = x + pw / 2; inkPeak(g, [CGPoint(x: x, y: h), CGPoint(x: px - pw * 0.2, y: h - ph * 0.8), CGPoint(x: px, y: h - ph), CGPoint(x: px + pw * 0.25, y: h - ph * 0.75), CGPoint(x: x + pw, y: h)], base: h, tone: 0.75, seed: UInt64(abs(x) + 3)); x += pw * 0.6 }
        for _ in 0..<5 { let lx = d.r(30, w - 30), ly = d.r(30, 140), dir: CGFloat = d.next() < 0.5 ? -1 : 1; g.setFillColor(UIColor(white: 0.1, alpha: 0.75).cgColor); g.move(to: CGPoint(x: lx, y: ly)); g.addQuadCurve(to: CGPoint(x: lx + dir * 40, y: ly + 14), control: CGPoint(x: lx + dir * 18, y: ly - 4)); g.addQuadCurve(to: CGPoint(x: lx, y: ly), control: CGPoint(x: lx + dir * 18, y: ly + 12)); g.fillPath() }
        seal(g, CGRect(x: w - 52, y: 24, width: 30, height: 30), "侠")
    }
    /// An A+ in red, for the Top Student.
    static let aPlus: UIImage = image(128, 128, opaque: false) { g, w, h in
        g.setFillColor(UIColor(hex: 0xfbfaf4).cgColor); g.fillEllipse(in: CGRect(x: 6, y: 6, width: w - 12, height: h - 12))
        g.setStrokeColor(UIColor(hex: 0xd8282a).cgColor); g.setLineWidth(6); g.strokeEllipse(in: CGRect(x: 6, y: 6, width: w - 12, height: h - 12))
        let ps = NSMutableParagraphStyle(); ps.alignment = .center
        ("A+" as NSString).draw(in: CGRect(x: 0, y: 26, width: w, height: 80), withAttributes: [.font: UIFont.systemFont(ofSize: 60, weight: .black), .foregroundColor: UIColor(hex: 0xd8282a), .paragraphStyle: ps])
    }
}

extension Art {
    /// A test paper with full marks, for the Top Student's trail.
    static let perfectScore: UIImage = image(96, 128) { g, w, h in
        g.setFillColor(UIColor(hex: 0xfbfaf4).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for k in 0..<9 { g.setFillColor(UIColor(hex: 0x9ab8e0).cgColor); g.fill(CGRect(x: 8, y: 50 + CGFloat(k) * 8, width: w - 16, height: 1.5)) }
        g.setStrokeColor(UIColor(hex: 0xd8282a).cgColor); g.setLineWidth(4); g.strokeEllipse(in: CGRect(x: 14, y: 6, width: 68, height: 40))
        let ps = NSMutableParagraphStyle(); ps.alignment = .center
        ("100" as NSString).draw(in: CGRect(x: 0, y: 10, width: w, height: 34), withAttributes: [.font: UIFont.systemFont(ofSize: 26, weight: .black), .foregroundColor: UIColor(hex: 0xd8282a), .paragraphStyle: ps])
    }
}

/// On the menu: the outfits he has, in a strip, worn with one tap (and the wardrobe in Settings at the end, for the rest).
/// How a realm's outfit is had, step by step (the wardrobe's and the menu strip's hint).
enum RealmHint {
    static func text(_ r: Realm) -> String {
        switch r {
        case .heaven: return T("Found only in Heaven. Run past 4,000 m in one run: from there on the gate to Heaven can appear. Every visit drops it, and Heaven runs slower so you can catch it.")
        case .hell: return T("Found only in Hell. Run past 4,000 m in one run: from there on the gate to Hell can appear. Every visit drops it, and Hell runs slower so you can catch it.")
        default: return T("Found only in Bruce's own world. Spell BRUCE, HANDSOME and LEGENDARY in one run: then the way in can appear at any distance. Every visit drops it.")
        }
    }
}

struct OutfitStrip: View {
    let game: Game
    @ObservedObject var state: GameState
    let close: () -> Void
    @State private var hint: Outfit?                                        // a realm's outfit not yet his: how to get it
    var body: some View {
        let mine = Outfit.shelf.filter { $0 == .none || state.ownedOutfits.contains($0.rawValue) }
        let realms = Outfit.shelf.filter { $0.realm != nil && !state.ownedOutfits.contains($0.rawValue) }
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(mine, id: \.rawValue) { o in
                        let on = state.outfit == o.rawValue
                        Button { game.wear(o.rawValue) } label: { chip(o, on: on) }.buttonStyle(Press()).id(o.rawValue)
                    }
                    ForEach(realms, id: \.rawValue) { o in                    // Angel, Demon, King Bruce while not his: locked, and how to get them
                        Button { hint = o; Sound.shared.play(.tap) } label: {
                            chip(o, on: false).opacity(0.5).overlay(alignment: .top) { Image(systemName: "lock.fill").font(.system(size: 16, weight: .black)).foregroundStyle(.white).shadow(radius: 3).padding(.top, 20) }
                        }
                        .buttonStyle(Press())
                    }
                    Button { close(); game.openSettings(at: "wardrobe") } label: {      // the rest: Settings, Dress Up
                        VStack(spacing: 4) {
                            Image(systemName: "plus").font(.system(size: 22, weight: .black)).foregroundStyle(gold).frame(width: 58, height: 58)
                                .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(gold.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                            Text(T("MORE")).font(.system(size: 9, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    .buttonStyle(Press())
                }
                .padding(.horizontal, 20).padding(.vertical, 6)
            }
            .onAppear { reader.scrollTo(state.outfit, anchor: .center) }
        }
        .fixedSize(horizontal: false, vertical: true)                       // its own height, names and all
        .alert(hint.map { T($0.name) } ?? "", isPresented: Binding(get: { hint != nil }, set: { if !$0 { hint = nil } })) { Button(T("OK"), role: .cancel) {} } message: { if let r = hint?.realm { Text(RealmHint.text(r)) } }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).menuGlass(RoundedRectangle(cornerRadius: 24, style: .continuous), tint: .black.opacity(0.34)).padding(.horizontal, 16)      // (the menu's glass, Style.swift)
    }
    private func chip(_ o: Outfit, on: Bool) -> some View {
        VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: o.colors.map { hex($0) }, startPoint: .top, endPoint: .bottom))
                Image(systemName: o.symbol).font(.system(size: 24, weight: .bold)).foregroundStyle(LinearGradient(colors: [.white, hex(o.glow)], startPoint: .top, endPoint: .bottom)).shadow(color: hex(o.glow), radius: 6)
            }
            .frame(width: 58, height: 58)
            .overlay {
                switch o.rarity {
                case .mythical: LegendBorder(colors: Outfit.mythicColors, width: on ? 3.5 : 2.5)
                case .legendary: LegendBorder(colors: o.colors.map { hex($0) } + [hex(o.glow)], width: on ? 3.5 : 2)
                case .normal: RoundedRectangle(cornerRadius: 14).stroke(on ? gold : .white.opacity(0.25), lineWidth: on ? 3 : 1)
                }
            }
            .overlay(alignment: .bottomTrailing) { if on { Image(systemName: "checkmark.circle.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(ink, gold).offset(x: 5, y: 5) } }
            .scaleEffect(on ? 1.06 : 1)
            Text(T(o.name)).font(.system(size: 9, weight: .black, design: .rounded)).foregroundStyle(on ? gold : .white).lineLimit(1).minimumScaleFactor(0.6).frame(width: 64)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: on)
    }
}
