// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// The welcome week (新手签到, his wish, 2026-10-19): a gift on each of a player's first seven days, one claim a day (a day missed
// is not lost - the next gift waits). Code City and its Hacker set are never sold: they are gifts of day 6 and day 3. The picks it
// gives (an outfit, a city, an app icon, three upgrades) are spent where those are bought, each showing FREE until it is used.
// Everyone who has not had the week gets it, players from before it too. Kept in UserDefaults under "welcome.*".

enum Welcome {
    enum Gift: Hashable {
        case coins(Int), photo, outfitPick, hacker, iconPick, upgrades(Int), codeCity, cityPick
        case box, superBox, legendaryPick                                   // (2026-10-22: photos come in boxes; a legendary outfit of his choice on day 1)
        var icon: String {
            switch self {
            case .coins: "circle.circle.fill"; case .photo: "photo.fill"; case .outfitPick: "hanger"; case .hacker: "terminal.fill"
            case .iconPick: "app.badge.fill"; case .upgrades: "arrow.up.circle.fill"; case .codeCity: "chevron.left.forwardslash.chevron.right"; case .cityPick: "globe.asia.australia.fill"
            case .box: "shippingbox.fill"; case .superBox: "star.square.fill"; case .legendaryPick: "crown.fill"
            }
        }
        var label: String {
            switch self {
            case .coins(let n): "+" + n.formatted(); case .photo: T("PHOTO"); case .outfitPick: T("OUTFIT PICK"); case .hacker: T("HACKER")
            case .iconPick: T("ICON PICK"); case .upgrades(let n): String(format: T("%d UPGRADES"), n); case .codeCity: T("CODE CITY"); case .cityPick: T("CITY PICK")
            case .box: T("PHOTO BOX"); case .superBox: T("SUPER BOX"); case .legendaryPick: T("LEGENDARY PICK")
            }
        }
    }
    /// The seven days.
    static let days: [[Gift]] = [                                           // (2026-10-22: every photo a box, boxes on days 4 and 6 too, a Super Box on day 7)
        [.coins(3000), .box, .legendaryPick],
        [.outfitPick, .box, .upgrades(3)],
        [.hacker, .coins(1000)],
        [.iconPick, .coins(1000), .box],
        [.upgrades(3), .box, .coins(1000), .outfitPick],
        [.codeCity, .box],
        [.cityPick, .superBox, .iconPick, .outfitPick, .coins(666)],
    ]
    static let hackerDay = 3, codeCityDay = 6

    /// What a claim gave, for the screen: a line each, and the photo if one came.
    struct Received: Identifiable { let id = UUID(); let icon: String; let text: String; var photo: Int? = nil }

    private static let d = UserDefaults.standard
    /// How many days have been claimed (0-7).
    static var claimed: Int { min(days.count, max(0, d.integer(forKey: "welcome.claimed"))) }
    static var active: Bool { claimed < days.count }
    static var canClaim: Bool { active && d.string(forKey: "welcome.lastDay") != Daily.today }
    /// The day the next claim is (1-7).
    static var nextDay: Int { min(days.count, claimed + 1) }

    /// Gives the next day's gifts. Something he already has is made up for: Code City by a city pick, the Hacker set and a photo
    /// (once he has them all) by coins.
    static func claim() -> [Received] {
        guard canClaim else { return [] }
        let day = nextDay
        var out: [Received] = []
        for g in days[day - 1] {
            switch g {
            case .coins(let n): Shop.earn(n); out.append(Received(icon: g.icon, text: "+" + n.formatted() + " " + T("coins")))
            case .photo:
                let locked = (Shop.freePhotos..<Gallery.regular).filter { !Shop.ownsPhoto($0) }      // (never the Last Run's gift)
                if let i = locked.randomElement() {
                    var p = Shop.photos; p.insert(i); Shop.photos = p
                    out.append(Received(icon: g.icon, text: Gallery.title(i).isEmpty ? T("A new photo") : "“" + Gallery.title(i) + "”", photo: i))
                } else { Shop.earn(Shop.photoPrice); out.append(Received(icon: "circle.circle.fill", text: "+\(Shop.photoPrice) " + T("coins") + " (" + T("every photo is yours") + ")")) }
            case .outfitPick: Shop.freeOutfitPicks += 1; out.append(Received(icon: g.icon, text: T("A normal outfit of your choice - free in Dress Up")))
            case .hacker:
                if Shop.ownsOutfit(Outfit.hacker.rawValue) { Shop.earn(2000); out.append(Received(icon: "circle.circle.fill", text: "+2,000 " + T("coins") + " (" + T("HACKER") + ")")) }
                else { var s = Shop.outfits; s.insert(Outfit.hacker.rawValue); Shop.outfits = s; out.append(Received(icon: g.icon, text: T("The HACKER outfit"))) }
            case .iconPick: Shop.bonusIconPicks += 1; out.append(Received(icon: g.icon, text: T("An app icon of your choice - free in the Shop")))
            case .upgrades(let n): Upgrades.freeLeft += n; out.append(Received(icon: g.icon, text: String(format: T("%d free power-up upgrades"), n)))
            case .codeCity:
                let c = Place.codeCity.rawValue
                if Shop.ownsCity(c) { Shop.freeCityPicks += 1; out.append(Received(icon: "globe.asia.australia.fill", text: T("A city of your choice - free in City Style"))) }
                else { var s = Shop.cities; s.insert(c); Shop.cities = s; out.append(Received(icon: g.icon, text: T("CODE CITY") + " " + T("is yours"))) }
            case .cityPick: Shop.freeCityPicks += 1; out.append(Received(icon: g.icon, text: T("A city of your choice - free in City Style")))
            case .box: PhotoBox.give(); out.append(Received(icon: g.icon, text: T("A Photo Box - open it in the Shop")))
            case .superBox: PhotoBox.give(superBox: true); out.append(Received(icon: g.icon, text: T("A Super Box - a photo you don't have yet")))
            case .legendaryPick: Shop.freeLegendaryPicks += 1; out.append(Received(icon: g.icon, text: T("A LEGENDARY outfit of your choice, any world - free in Dress Up")))
            }
        }
        d.set(day, forKey: "welcome.claimed"); d.set(Daily.today, forKey: "welcome.lastDay")
        NSLog("BR welcome day %d claimed", day)
        return out
    }
    /// Where the picks it gave are spent, for CHOOSE NOW: Settings' Dress Up, City Style or App Icon, or the upgrades.
    static func pickSection(_ got: [Gift]) -> String? {
        got.contains(.outfitPick) || got.contains(.legendaryPick) ? "wardrobe" : got.contains(.cityPick) ? "cities" : got.contains(.iconPick) ? "icons" : got.contains { if case .upgrades = $0 { true } else { false } } ? "upgrades" : nil
    }
}

/// "1 FREE PICK LEFT", "3 FREE PICKS LEFT".
func freePicksText(_ n: Int) -> String { n == 1 ? T("1 FREE PICK LEFT") : String(format: T("%d FREE PICKS LEFT"), n) }

extension Shop {
    /// Free picks from the welcome week: app icons beyond the first three, a normal outfit, a city (never Code City: that is a gift).
    static var bonusIconPicks: Int { get { UserDefaults.standard.integer(forKey: "bonusIconPicks") } set { UserDefaults.standard.set(max(0, newValue), forKey: "bonusIconPicks") } }
    static var freeOutfitPicks: Int { get { UserDefaults.standard.integer(forKey: "freeOutfitPicks") } set { UserDefaults.standard.set(max(0, newValue), forKey: "freeOutfitPicks") } }
    static var freeLegendaryPicks: Int { get { UserDefaults.standard.integer(forKey: "freeLegendaryPicks") } set { UserDefaults.standard.set(max(0, newValue), forKey: "freeLegendaryPicks") } }
    static var freeCityPicks: Int { get { UserDefaults.standard.integer(forKey: "freeCityPicks") } set { UserDefaults.standard.set(max(0, newValue), forKey: "freeCityPicks") } }
    /// A city only the welcome week gives.
    static func giftOnly(_ city: Int) -> Bool { city == Place.codeCity.rawValue }
}

extension Upgrades {
    /// Upgrades already paid for (the welcome week's day 5): the next ones bought cost nothing.
    static var freeLeft: Int { get { UserDefaults.standard.integer(forKey: "freeUpgrades") } set { UserDefaults.standard.set(max(0, newValue), forKey: "freeUpgrades") } }
}

/// The seven days in a row of tiles: what each gives, ticked once claimed, today's ringed in gold.
struct WelcomeDays: View {
    let claimed: Int, canClaim: Bool
    var compact = false
    var body: some View {
        let h: CGFloat = compact ? 74 : 86, gap: CGFloat = 6
        GeometryReader { g in                                               // four, then three with the last day twice as wide - every width set here
            let w = max(0, (g.size.width - gap * 3) / 4)                   // (it was a Grid: once days were claimed it grew wider than the screen
            VStack(spacing: gap) {                                          // and pushed the whole TODAY page off it - his photo, 2026-10-27)
                HStack(spacing: gap) { ForEach(0..<4, id: \.self) { k in tile(k).frame(width: w) } }
                HStack(spacing: gap) { tile(4).frame(width: w); tile(5).frame(width: w); tile(6).frame(width: w * 2 + gap) }
            }
        }
        .frame(height: h * 2 + gap)
    }
    private func tile(_ k: Int) -> some View {
        let got = k < claimed, now = canClaim && k == claimed, last = k == Welcome.days.count - 1, gifts = Welcome.days[k]
        let columns = last ? [0, 1].map { c in gifts.indices.filter { $0 % 2 == c }.map { gifts[$0] } } : [gifts]      // the wide last day: two columns, row by row
        return VStack(spacing: 3) {
            Text(String(format: T("DAY %d"), k + 1)).font(.system(size: 10, weight: .black, design: .rounded)).foregroundStyle(got ? ink.opacity(0.7) : .white.opacity(0.75))
            if got { Image(systemName: "checkmark.seal.fill").font(.system(size: compact ? 20 : 24, weight: .bold)).foregroundStyle(ink).frame(maxHeight: .infinity) }
            else {
                HStack(alignment: .top, spacing: 4) {
                    ForEach(columns.indices, id: \.self) { c in
                        VStack(spacing: 2) {
                            ForEach(Array(columns[c].enumerated()), id: \.offset) { _, g in
                                HStack(spacing: 3) {
                                    Image(systemName: g.icon).font(.system(size: 9, weight: .black)).foregroundStyle(gold)
                                    Text(g.label).font(.system(size: 8, weight: .heavy, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .padding(.vertical, 6).padding(.horizontal, 4).frame(maxWidth: .infinity).frame(height: compact ? 74 : 86)
        .background(got ? AnyShapeStyle(gold) : AnyShapeStyle(Color.white.opacity(now ? 0.2 : 0.08)), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(now ? gold : last && !got ? Color.white.opacity(0.35) : .clear, lineWidth: now ? 2.5 : 1))
    }
}

/// The welcome week's window: shown on the menu each day there is a gift waiting, and from the TODAY page.
struct WelcomePopup: View {
    let game: Game
    @ObservedObject var state: GameState
    @State private var received: [Welcome.Received] = []
    @State private var gotDay = 0
    @State private var photos: [Int: UIImage] = [:]
    var body: some View {
        ZStack {
            Color.black.opacity(0.72).ignoresSafeArea().onTapGesture {}
            VStack(spacing: 14) {
                Text(T("WELCOME WEEK")).font(display(30)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom))
                Text(T("A gift on each of your first 7 days")).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.75))
                WelcomeDays(claimed: Welcome.claimed, canClaim: Welcome.canClaim)
                if !received.isEmpty { gifts }
                buttons
            }
            .padding(20).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28)).padding(.horizontal, 16)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: received.count)
        }
    }
    private var gifts: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(format: T("DAY %d"), gotDay) + " · " + T("YOU GOT")).font(.system(size: 12, weight: .black, design: .rounded)).tracking(1).foregroundStyle(gold)
            ForEach(received) { r in
                HStack(spacing: 10) {
                    if let i = r.photo {
                        Group { if let img = photos[i] { Image(uiImage: img).resizable().scaledToFill() } else { Color.white.opacity(0.1) } }
                            .frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 8)).task { photos[i] = await Gallery.thumb(i) }
                    } else {
                        Image(systemName: r.icon).font(.system(size: 18, weight: .bold)).foregroundStyle(ink).frame(width: 44, height: 44).background(gold, in: RoundedRectangle(cornerRadius: 10))
                    }
                    Text(r.text).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(12).frame(maxWidth: .infinity).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        .transition(.scale(scale: 0.9).combined(with: .opacity))
    }
    @ViewBuilder private var buttons: some View {
        if Welcome.canClaim {
            Button {
                let day = Welcome.nextDay, got = game.claimWelcome()
                if !got.isEmpty { gotDay = day; received = got }
            } label: {
                Text(String(format: T("CLAIM DAY %d"), Welcome.nextDay)).font(display(22)).foregroundStyle(ink).frame(maxWidth: .infinity).frame(height: 54)
                    .background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
            }
        } else if gotDay > 0, let where_ = Welcome.pickSection(Welcome.days[gotDay - 1]) {      // a pick to spend: straight to where it is spent
            Button { game.openSettings(at: where_) } label: {
                Text(T("CHOOSE NOW")).font(display(22)).foregroundStyle(ink).frame(maxWidth: .infinity).frame(height: 54)
                    .background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
            }
        } else if gotDay > 0, Welcome.days[gotDay - 1].contains(where: { $0 == .box || $0 == .superBox }) {      // a box: straight to the gallery to open it
            Button { game.openSettings(at: "boxes") } label: {
                Text(T("OPEN YOUR BOX")).font(display(22)).foregroundStyle(ink).frame(maxWidth: .infinity).frame(height: 54)
                    .background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
            }
        } else if Welcome.active {
            Text(String(format: T("Come back tomorrow for day %d"), Welcome.nextDay)).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.7))
        }
        Button { game.closeWelcome() } label: { Text(T(received.isEmpty && Welcome.canClaim ? "LATER" : "CLOSE")).font(.system(size: 14, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.7)) }
    }
}

/// The welcome week on the TODAY page, while it lasts.
struct WelcomeCard: View {
    let game: Game
    @ObservedObject var state: GameState
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label(T("WELCOME WEEK"), systemImage: "gift.fill").font(.system(size: 13, weight: .black, design: .rounded)).tracking(1).foregroundStyle(gold)
                Spacer()
                Text("\(Welcome.claimed) / \(Welcome.days.count)").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.7))
            }
            WelcomeDays(claimed: Welcome.claimed, canClaim: Welcome.canClaim, compact: true)
            Button { game.showWelcome() } label: {
                Text(Welcome.canClaim ? String(format: T("CLAIM DAY %d"), Welcome.nextDay) : String(format: T("Come back tomorrow for day %d"), Welcome.nextDay))
                    .font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(Welcome.canClaim ? ink : .white.opacity(0.7))
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(Welcome.canClaim ? AnyShapeStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.08)), in: Capsule())
            }
            .disabled(!Welcome.canClaim)
        }
        .padding(14).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(gold.opacity(Welcome.canClaim ? 0.8 : 0.2), lineWidth: 1.5))
        .id(state.coins)                                                    // (redrawn after a claim)
    }
}
