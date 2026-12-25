// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI
import UIKit

// The pages behind the menu: Settings, which is a page of its own, and the photo gallery, where anyone can look through his pictures.

/// His photos for the gallery: `g01` … `g140` in the app bundle at full size, each with its name (`titles`, PhotoTitles.swift). Small
/// copies are decoded straight from the file at the size they are shown (ImageIO, never the whole photo first), a few at a time, and kept.
enum Gallery {
    static let count: Int = {
        var n = 0
        while Gallery.path(n) != nil { n += 1 }
        return min(n, titles.count)                                         // only named photos: an old build may still hold a file renumbered since
    }()
    static func path(_ i: Int) -> String? { Bundle.main.path(forResource: String(format: "g%02d", i + 1), ofType: "jpg") }
    /// How many of the photos he has: the free ones and those he owns, each once (what he owns may include free ones: 189 of 144, once).
    /// The Last Run's gift is not one of them: it is not to be bought or found, and the Last Run asks for every photo before it.
    static func have(_ owned: Set<Int>) -> Int { (0..<regular).filter { $0 < Shop.freePhotos || owned.contains($0) }.count }
    /// The last photo is the Last Run's gift (his wish, 2026-10-20): his, given at the very end (LastRun.giveGift).
    static let gift = titles.count - 1                                     // (g140 since four photos went, 2026-10-27: Shop.renumberPhotos3)
    /// The photos there are to collect: all but the gift.
    static var regular: Int { min(count, gift) }
    private static let thumbs: NSCache<NSNumber, UIImage> = { let c = NSCache<NSNumber, UIImage>(); c.countLimit = 400; return c }()
    static func cached(_ i: Int) -> UIImage? { thumbs.object(forKey: NSNumber(value: i)) }
    static func thumb(_ i: Int) async -> UIImage? {
        if let t = cached(i) { return t }
        let img = await Task.detached(priority: .userInitiated) { Gallery.decode(i, longest: 420) }.value
        if let img { thumbs.setObject(img, forKey: NSNumber(value: i)) }
        return img
    }
    static func full(_ i: Int) async -> UIImage? {
        await Task.detached(priority: .userInitiated) { Gallery.decode(i, longest: 2200) }.value
    }
    /// Small copies of every photo made ahead, in order, so scrolling never waits for one.
    static func warm() {
        Task.detached(priority: .utility) {
            for i in 0..<count where cached(i) == nil {
                if let img = decode(i, longest: 420) { thumbs.setObject(img, forKey: NSNumber(value: i)) }
            }
        }
    }

    /// A small copy, made now (call it off the render thread).
    static func small(_ i: Int) -> UIImage? { cached(i) ?? decode(i, longest: 420) }
    /// Smaller copies still (200 px), for photos that only fly by (the Last Run): made ahead, a few at a time, and kept apart.
    private static let tinies: NSCache<NSNumber, UIImage> = { let c = NSCache<NSNumber, UIImage>(); c.countLimit = 200; return c }()
    static func tiny(_ i: Int) -> UIImage? { tinies.object(forKey: NSNumber(value: i)) }
    static func warmTiny(_ which: [Int]) {
        Task.detached(priority: .utility) { for i in which where tiny(i) == nil { if let img = decode(i, longest: 200) { tinies.setObject(img, forKey: NSNumber(value: i)) } } }
    }
    /// Photo i at a size for a card (PHOTO MATCH): decoded on the spot, so off the main thread.
    static func thumb(_ i: Int, longest: Int) -> UIImage? { decode(i, longest: longest) }
    private static func decode(_ i: Int, longest: Int) -> UIImage? {
        guard let p = path(i), let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: p) as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: longest,
                                  kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, o as CFDictionary).map { UIImage(cgImage: $0) }
    }
}

extension View {
    /// A page on a wide screen (an iPad, a Mac): a phone's width down the middle rather than stretched edge to edge, which made the
    /// pages look like a computer's (2026-10-23).
    func phoneWidth() -> some View { frame(maxWidth: 620) }
}

struct PageHeader: View {
    let title: String
    let back: () -> Void
    var body: some View {
        ZStack {
            Text(title).font(display(26)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.45).padding(.horizontal, 110)      // (0.6 still cut the Spanish "AGRADECIMIENTOS")
            HStack {
                Button(action: back) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left").font(.system(size: 14, weight: .heavy))
                        Text(T("BACK")).font(.system(size: 15, weight: .heavy, design: .rounded))
                    }
                    .foregroundStyle(.white).padding(.horizontal, 14).frame(height: 40).background(.ultraThinMaterial, in: Capsule())
                }
                Spacer()
            }
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 6)
    }
}

/// The shop's shelves, each a tab (1.1, his wish 2026-11-23: "a store page with every purchase thing in it, better organised").
enum ShopTab: String, CaseIterable {
    case cities, outfits, upgrades, boxes, icons
    var title: String { switch self { case .cities: "CITIES"; case .outfits: "OUTFITS"; case .upgrades: "UPGRADES"; case .boxes: "BOXES"; case .icons: "ICONS" } }
    var icon: String { switch self { case .cities: "globe.asia.australia.fill"; case .outfits: "tshirt.fill"; case .upgrades: "bolt.fill"; case .boxes: "shippingbox.fill"; case .icons: "app.badge.fill" } }
    /// The shelf a part of the page is on (Game.openSettings(at:), and the old page's names for its parts).
    static func of(_ part: String) -> ShopTab? { switch part { case "cities", "lastRunCard": .cities; case "wardrobe", "outfits": .outfits; case "upgrades": .upgrades; case "boxes": .boxes; case "icons": .icons; default: nil } }
    static var last: ShopTab = .cities                                      // the shelf he was at last, for the next time the shop opens
}

/// THE SHOP (it was "Settings", behind a gear, until 1.1 - and nobody guessed that was where coins are spent): a page of its own over
/// the city still running behind frosted glass. The wallet and his code up top, then one tab for each thing coins buy - the cities as
/// postcards, the wardrobe, the power-up upgrades, the photo boxes (they were on the Photos page) and the app icons. What is bought
/// is also picked here, on the same cards. His profile and the moves, which are not for sale, are in OPTIONS (Corners.swift).
struct SettingsView: View {
    let game: Game
    @ObservedObject var state: GameState
    private static let icons: [UIImage] = (1...Game.iconNames.count).compactMap { Bundle.main.path(forResource: "icon\($0)", ofType: "jpg").flatMap { UIImage(contentsOfFile: $0) } }
    @State private var pending: Purchase?
    @State private var redeeming = false
    @State private var code = ""
    @State private var redeemed: Game.Redeemed?
    private var redeemedTitle: String {
        switch redeemed {
        case .home: "🏠 " + T("WAY TO HOME") + " - " + T("achievement unlocked!")
        case .everything: T("Everything unlocked, every upgrade at the top + unlimited coins!")
        case .gifts: "🎁 " + T("CODE REDEEMED!")
        case .used: T("This code has already been used on this phone")
        case .wrong, nil: T("That code doesn't work")
        }
    }
    @State private var shown = false
    @State private var findIt: Outfit?
    @State private var giftCity = false
    @State private var tab = ShopTab.last
    @State private var opening: PhotoBox.Result?                            // a box being opened (PhotoBox.swift)
    /// The shelves there are: the upgrades come after the second run (or with free ones to spend).
    private var tabs: [ShopTab] { ShopTab.allCases.filter { $0 != .upgrades || Unlocks.open(.upgrades, runs: state.runsDone) || state.freeUpgrades > 0 } }
    /// What is waiting on a shelf: free picks to spend, boxes to open.
    private func waiting(_ t: ShopTab) -> Int {
        switch t {
        case .cities: state.freeCityPicks; case .outfits: state.freeOutfitPicks + state.freeLegendaryPicks; case .upgrades: state.freeUpgrades
        case .boxes: state.photoBoxes + state.superBoxes; case .icons: state.iconPicksLeft
        }
    }
    private func go(_ t: ShopTab) { guard tabs.contains(t) else { return }; tab = t; ShopTab.last = t; if t == .upgrades { Unlocks.seen(.upgrades) } }
    /// The shelf on show: the one picked, while it is there (the upgrades' goes when the last free one is spent before they have opened).
    private var showing: ShopTab { tabs.contains(tab) ? tab : .cities }

    var body: some View {
        ZStack {
            AuroraBackground(dim: 0.55)
            VStack(spacing: 0) {
                PageHeader(title: T("SHOP")) { game.setSettings(false) }
                wallet.padding(.bottom, 10)
                tabBar.padding(.bottom, 4)
                ScrollViewReader { reader in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        switch showing {
                        case .cities:
                            cities.enter(shown, 0).id("cities")
                            LastRunCard(game: game, state: state).enter(shown, 1).id("lastRunCard")      // the world at the end of everything
                        case .outfits: wardrobe.enter(shown, 0).id("wardrobe")
                        case .upgrades: UpgradesCard(state: state, pending: $pending).enter(shown, 0).id("upgrades")
                        case .boxes:
                            PhotoBoxCard(game: game, state: state) { opening = $0 }.padding(.horizontal, 4).enter(shown, 0).id("boxes")      // the boxes he has, the shop's boxes, and every way to get photos
                            photos.enter(shown, 1)
                        case .icons: icons.enter(shown, 0).id("icons")
                        }
                    }
                    .padding(.vertical, 10).padding(.bottom, 30)
                }
                .onAppear {
                    let d = UserDefaults.standard
                    if let t = d.string(forKey: "shopTab").flatMap(ShopTab.init) { go(t) }      // `-shopTab outfits` (testing): straight to a shelf
                    for k in ["wardrobe", "upgrades", "lastRunCard"] where d.bool(forKey: k) { jump(k, reader) }      // `-wardrobe YES`, `-upgrades YES`, `-lastRunCard YES` (testing)
                    if let k = state.settingsJump { jump(k, reader); state.settingsJump = nil }      // CHOOSE NOW (the welcome week), and the ways here from other pages
                    #if DEBUG
                    if d.bool(forKey: "boxOpen") { go(.boxes); DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { opening = PhotoBox.open(superBox: d.bool(forKey: "boxSuper")); game.refreshShop() } }      // `-boxOpen YES` (`-boxSuper YES`): a box opened, to watch
                    #endif
                }
                .onChange(of: state.settingsJump) { _, k in if let k { jump(k, reader); state.settingsJump = nil } }      // (asked for while the shop is already open: the Last Run's card, from its postcard)
                }
            }.phoneWidth()
        }
        .overlay {
            if let r = opening {
                let left = r.superBox ? state.superBoxes : state.photoBoxes
                BoxOpening(result: r, more: left, again: { if let n = game.openPhotoBox(superBox: r.superBox) { opening = n } }, done: { opening = nil })
                    .background(Color.black.opacity(0.7).ignoresSafeArea()).transition(.opacity)      // (the shop behind it is brighter than the gallery was: darkened, so nothing reads through)
            }
        }
        .animation(.easeOut(duration: 0.25), value: opening)
        .onAppear { shown = true }
        .purchaseAlert($pending, game: game)
        .alert(T("REDEEM CODE"), isPresented: $redeeming) {
            TextField(T("Enter code"), text: $code).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button(T("Redeem")) { redeemed = game.redeem(code) }
            Button(T("Cancel"), role: .cancel) {}
        }
        .alert(redeemedTitle, isPresented: Binding(get: { redeemed != nil }, set: { if !$0 { redeemed = nil } })) {
            Button(T("OK"), role: .cancel) {}
        } message: { if case .gifts(let got) = redeemed { Text(got.map { "• " + $0 }.joined(separator: "\n")) } }
        .alert(T("CODE CITY"), isPresented: $giftCity) {                    // never sold: the welcome week's day 6
            Button(T("OK"), role: .cancel) {}
        } message: { Text(String(format: T("A gift of the welcome week, on day %d (see TODAY)."), Welcome.codeCityDay)) }
    }

    /// To a shelf, and to the part of it asked for.
    private func jump(_ part: String, _ reader: ScrollViewProxy) {
        guard let t = ShopTab.of(part) else { return }
        go(t)
        if part == "lastRunCard" { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { withAnimation { reader.scrollTo(part, anchor: .top) } } }
    }

    // the wallet: the coin, how many, and his code
    private var wallet: some View {
        HStack(spacing: 12) {
            SpinningCoin().frame(width: 70, height: 70).scaleEffect(0.6).frame(width: 44, height: 44)      // (the coin is drawn for 70 points: made smaller, not squeezed)
            VStack(alignment: .leading, spacing: -2) {
                Text(T("COINS")).font(.system(size: 11, weight: .black, design: .rounded)).tracking(3).foregroundStyle(.white.opacity(0.6))
                Text(state.unlimited ? "∞" : state.coins.formatted()).font(display(state.unlimited ? 36 : 30)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom))
                    .contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.5)
            }
            Spacer(minLength: 0)
            Button { code = ""; redeeming = true } label: {
                Label(T("REDEEM CODE"), systemImage: "ticket.fill").font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 12).frame(height: 38).background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
                    .shadow(color: accent.opacity(0.5), radius: 6)
            }
            .buttonStyle(Press())
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(LinearGradient(colors: [gold.opacity(0.22), accent.opacity(0.12), Color.white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(LinearGradient(colors: [gold.opacity(0.7), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
        .padding(.horizontal, 16)
    }
    // the shelves: one tab each, with a number on any that has something waiting (a free pick, a box to open)
    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(tabs, id: \.self) { t in
                let on = showing == t, n = waiting(t)
                Button { Sound.shared.play(.tap); withAnimation(.easeOut(duration: 0.18)) { go(t) } } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 17, weight: .bold))
                        Text(T(t.title)).font(.system(size: 10, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .foregroundStyle(on ? ink : .white.opacity(0.85)).frame(maxWidth: .infinity).frame(height: 52).padding(.horizontal, 2)
                    .background(on ? AnyShapeStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.08)), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(on ? 0.6 : 0.14), lineWidth: on ? 1.5 : 1))
                    .overlay(alignment: .topTrailing) {
                        if n > 0 { Text("\(n)").font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(ink).frame(minWidth: 18, minHeight: 18).background(gold, in: Circle()).overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1)).offset(x: 3, y: -5) }
                        else if t == .upgrades, Unlocks.isNew(.upgrades, runs: state.runsDone) { NewBadge().offset(x: 3, y: -6) }
                    }
                }
                .buttonStyle(Press())
            }
        }
        .padding(.horizontal, 16)
    }

    // the cities, as postcards to swipe through
    private var cities: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(icon: "globe.asia.australia.fill", title: T("CITY STYLE"), trailing: state.freeCityPicks > 0 ? freePicksText(state.freeCityPicks) : "\(Theme.owned(state.ownedCities)) / \(Theme.picks.count)").padding(.horizontal, 22)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(Theme.picks, id: \.self) { i in
                            let week = Weekly.isCity(i), mine = state.ownedCities.contains(i), owned = mine || week      // (THIS WEEK's city: everyone's for its week)
                            Group {
                                if let j = Theme.partner(i) {                       // a paired city: tap the half to start in (THIS WEEK's, not his: play it free, or buy it to keep)
                                    PairPostcard(a: i, b: j, chosen: state.theme == i || state.theme == j ? state.theme : nil, locked: !owned, free: state.freeCityPicks > 0) { k in if mine { game.pickTheme(k) } else { pending = .city(week ? k : i) } }
                                        .frame(width: 262)
                                } else {
                                    Button { if mine || (week && Shop.giftOnly(i)) { game.pickTheme(i) } else if Shop.giftOnly(i) { giftCity = true } else { pending = .city(i) } } label: {      // (Code City: the welcome week's, never sold)
                                        CityPostcard(index: i, selected: state.theme == i, locked: !owned, playing: state.theme == i, free: state.freeCityPicks > 0).frame(width: 196)
                                    }
                                    .buttonStyle(Press())
                                }
                            }
                            .overlay(alignment: .top) { if week { WeeklyBadge(owned: state.ownedCities.contains(i)).offset(y: -6) } }
                            .id(i)
                        }
                        let last = Place.lastRun.rawValue, open = state.lastRunUnlocked      // the Last Run's world, at the end of the list: picked once everything is his
                        Button { if open { game.pickTheme(last) } else { game.openSettings(at: "lastRunCard") } } label: {
                            CityPostcard(index: last, selected: state.theme == last, locked: !open, playing: state.theme == last).frame(width: 196)
                                .overlay(alignment: .bottom) { if !open { Text(T("how to unlock")).font(.system(size: 10, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 8).frame(height: 20).background(gold, in: Capsule()).padding(.bottom, 36) } }
                        }
                        .buttonStyle(Press()).id(last)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 8)
                }
                .onAppear { proxy.scrollTo(state.theme == Place.lastRun.rawValue ? state.theme : Theme.city(state.theme), anchor: .center) }
            }
        }
    }

    // the app icons
    private var icons: some View {
        GlassCard {
            SectionTitle(icon: "app.badge.fill", title: T("APP ICON"), trailing: state.iconPicksLeft > 0 ? freePicksText(state.iconPicksLeft) : nil)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                ForEach(SettingsView.icons.indices, id: \.self) { i in
                    let on = state.icon == i, owned = i == 0 || state.ownedIcons.contains(i)
                    Button { if owned { game.pickIcon(i) } else { pending = .icon(i) } } label: {
                        Image(uiImage: SettingsView.icons[i]).resizable().aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 15))
                            .saturation(owned ? 1 : 0.35)
                            .overlay(RoundedRectangle(cornerRadius: 15).stroke(on ? gold : .white.opacity(0.2), lineWidth: on ? 3.5 : 1))
                            .overlay { if !owned { LockBadge(price: Shop.iconPrice, free: state.iconPicksLeft > 0).scaleEffect(0.82) } }
                            .overlay(alignment: .bottomTrailing) { if on { Image(systemName: "checkmark.circle.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(ink, gold).offset(x: 5, y: 5) } }
                            .shadow(color: on ? gold.opacity(0.7) : .black.opacity(0.3), radius: on ? 10 : 4)
                            .scaleEffect(on ? 1.04 : 1)
                    }
                    .buttonStyle(Press())
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.65), value: state.icon)
        }
        .padding(.horizontal, 16)
    }

    // the wardrobe: what he can wear over his clothes
    private var wardrobe: some View {
        GlassCard {
            SectionTitle(icon: "tshirt.fill", title: T("DRESS UP"), trailing: state.freeOutfitPicks + state.freeLegendaryPicks > 0 ? freePicksText(state.freeOutfitPicks + state.freeLegendaryPicks) : "\(Outfit.collectable.filter { state.ownedOutfits.contains($0.rawValue) }.count) / \(Outfit.collectable.count)")
            if state.freeLegendaryPicks > 0 { Text(T("Your legendary pick takes any legendary outfit, whatever world it belongs to.")).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(gold) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(Outfit.shelf.filter { !$0.secret || state.ownedOutfits.contains($0.rawValue) }, id: \.rawValue) { o in      // (the hidden set is on the shelf only once it is his)
                    let owned = o == .none || state.ownedOutfits.contains(o.rawValue), on = state.outfit == o.rawValue
                    Button {
                        if owned { game.wear(on && o != .none ? 0 : o.rawValue) }
                        else if o.onPick { pending = .outfit(o.rawValue) }                     // a welcome-week pick takes it, its world his or not
                        else if let w = o.needs, !Shop.ownsCity(w.rawValue) { findIt = o }      // its world first
                        else if o.price > 0 { pending = .outfit(o.rawValue) }
                        else { findIt = o }
                    } label: {
                        let pick = !owned && ((state.freeOutfitPicks > 0 && o.rarity == .normal) || (state.freeLegendaryPicks > 0 && o.rarity == .legendary && o.gift == nil))
                        OutfitTile(outfit: o, owned: owned, wearing: on, free: pick, locked: !pick && (o.needs.map { !state.ownedCities.contains($0.rawValue) && !Shop.everything } ?? false))
                    }
                    .buttonStyle(Press())
                }
            }
        }
        .padding(.horizontal, 16)
        .alert(findIt.map { T($0.name) } ?? "", isPresented: Binding(get: { findIt != nil }, set: { if !$0 { findIt = nil } })) {
            Button(T("OK"), role: .cancel) {}
        } message: {
            if let g = findIt?.gift { Text(String(format: T("A gift of the welcome week, on day %d (see TODAY)."), g)) }      // the Hacker
            else if let o = findIt, let w = o.needs { Text(String(format: T("Unlock %@ first, then it is yours for %d coins."), Theme.cityName(w.rawValue), o.price)) }      // a legendary set: its world first
            else if let r = findIt?.realm { Text(RealmHint.text(r)) }       // how to get there, step by step
        }
    }

    // the gallery, as a fan of his photos
    private var photos: some View {
        Button { game.setGallery(true) } label: {
            HStack(spacing: 16) {
                ZStack {
                    ForEach(0..<3) { k in
                        Thumb(index: [12, 5, 0][k]).frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white, lineWidth: 2))
                            .rotationEffect(.degrees(Double(k - 1) * 11)).offset(x: CGFloat(k - 1) * 18)
                            .shadow(color: .black.opacity(0.4), radius: 4)
                    }
                }
                .frame(width: 112, height: 80)
                VStack(alignment: .leading, spacing: 4) {
                    Text(T("PHOTO GALLERY")).font(display(20)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    Text("\(Gallery.have(state.ownedPhotos)) / \(Gallery.regular)").font(.system(size: 14, weight: .black, design: .rounded)).foregroundStyle(gold)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right.circle.fill").font(.system(size: 28)).foregroundStyle(.white.opacity(0.8))
            }
            .padding(14)
            .background(LinearGradient(colors: [Color(red: 0.3, green: 0.6, blue: 1).opacity(0.22), Color.white.opacity(0.05)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.16), lineWidth: 1))
        }
        .buttonStyle(Press()).padding(.horizontal, 16)
    }

}

/// Buttons that give a little under the finger.
struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.94 : 1).animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

extension View {
    /// Rises into place, each section a moment after the one above.
    func enter(_ shown: Bool, _ k: Int) -> some View {
        opacity(shown ? 1 : 0).offset(y: shown ? 0 : 30).animation(.spring(response: 0.55, dampingFraction: 0.82).delay(0.06 * Double(k)), value: shown)
    }
}

/// The photo gallery: his pictures in a grid. The first 30 are open (Shop.freePhotos); the rest come out of photo boxes, which are in
/// the shop since 1.1 (its BOXES tab: this page is for looking). Any open one shows full screen, and swiping goes through the open ones.
struct GalleryPage: View {
    let game: Game
    @ObservedObject var state: GameState
    @State private var giftLocked = false
    @State private var open: Int?
    @State private var boxLocked: Int?                                      // a locked photo tapped: where photos come from

    private var unlocked: [Int] { (0..<Gallery.count).filter { $0 < Shop.freePhotos || state.ownedPhotos.contains($0) } }

    var body: some View {
        ZStack {
            Color(red: 0.04, green: 0.04, blue: 0.08).ignoresSafeArea()
            VStack(spacing: 10) {
                PageHeader(title: T("PHOTOS")) { game.setGallery(false) }
                HStack {
                    Text("\(Gallery.have(state.ownedPhotos)) / \(Gallery.regular)").font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.7))      // the photos to collect, as Settings and the Last Run count them (the Last Run's gift is not one)
                    Spacer()
                    CoinChip(state: state)
                }
                .padding(.horizontal, 16)
                ScrollViewReader { reader in
                    ScrollView(showsIndicators: false) {
                        toShop.padding(.bottom, 6).id("boxes")              // the way to the boxes: the shop
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                            ForEach(0..<Gallery.count, id: \.self) { i in
                                let owned = i < Shop.freePhotos || state.ownedPhotos.contains(i)
                                Button { if owned { open = i } else if i == Gallery.gift { giftLocked = true } else { boxLocked = i } } label: { Thumb(index: i, locked: !owned, showTitle: true) }      // (photos come out of boxes now; the gift from the Last Run)
                                    .buttonStyle(.plain).id(i)
                            }
                        }
                        .padding(.horizontal, 12).padding(.bottom, 30)
                    }
                    .onAppear { if UserDefaults.standard.bool(forKey: "galleryLocked") { reader.scrollTo(Shop.freePhotos - 3, anchor: .top) } }      // `-galleryLocked YES` (testing): where the locked ones begin
                }
            }.phoneWidth()
        }
        .overlay {
            if let i = open { PhotoViewer(pages: unlocked, start: i) { open = nil }.transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.25), value: open)
        .alert(T("LOCKED PHOTO"), isPresented: Binding(get: { boxLocked != nil }, set: { if !$0 { boxLocked = nil } })) {
            Button(T("SHOP")) { boxes() }
            Button(T("OK"), role: .cancel) {}
        } message: { Text(T("Photos come out of Photo Boxes. Open or buy one in the Shop, under BOXES.")) }
        .alert(T("A FINAL GIFT"), isPresented: $giftLocked) { Button(T("OK"), role: .cancel) {} } message: { Text(T("Finish THE LAST RUN to get this photo.")) }
        .onAppear {
            Gallery.warm()
            #if DEBUG
            let u = UserDefaults.standard                                   // (testing) by the photo's number, 1 = g01:
            if let n = u.string(forKey: "photoView").flatMap({ Int($0) }) { open = n - 1 }              // `-photoView N`: that photo full screen
            #endif
        }
    }
}

extension GalleryPage {
    /// To the shop's boxes (and out of the gallery).
    func boxes() { game.setGallery(false); game.openSettings(at: "boxes") }
    /// Where photos come from: the shop's boxes, with how many he has waiting to be opened.
    var toShop: some View {
        let n = state.photoBoxes + state.superBoxes
        return Button { boxes() } label: {
            HStack(spacing: 12) {
                BoxArt(superBox: false).frame(width: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("GET MORE PHOTOS")).font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                    Text(n > 0 ? String(format: T("%d to open in the Shop"), n) : T("Photo Boxes are in the Shop")).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(n > 0 ? gold : .white.opacity(0.65)).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                Label(T("SHOP"), systemImage: "bag.fill").font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 12).frame(height: 32)
                    .background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
            }
            .padding(12).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(n > 0 ? gold.opacity(0.7) : .white.opacity(0.14), lineWidth: n > 0 ? 1.5 : 1))
        }
        .buttonStyle(Press()).padding(.horizontal, 12)
    }
}

struct Thumb: View {
    let index: Int
    var locked = false
    var showTitle = false                                                   // a locked photo can't be seen, so its name says what it is
    @State private var img: UIImage?
    var body: some View {
        Color(white: 0.12)
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay { if let img { Image(uiImage: img).resizable().scaledToFill().blur(radius: locked ? 9 : 0) } }
            .overlay { if locked { ZStack { Color.black.opacity(0.25); if index == Gallery.gift { GiftBadge(text: "THE LAST RUN") } else { BoxBadge() } } } }      // the gift: what gives it
            .overlay(alignment: .bottom) {
                if showTitle && locked {
                    Text(Gallery.title(index))
                        .font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(.white)
                        .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.75)
                        .padding(.horizontal, 6).padding(.top, 18).padding(.bottom, 8).frame(maxWidth: .infinity)
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: .black.opacity(0.7), radius: 2)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .onAppear { if img == nil { img = Gallery.cached(index) } }
            .task(id: index) { if img == nil { img = await Gallery.thumb(index) } }
    }
}

/// One photo at a time, full screen, with the whole picture shown (not cropped). Swipe sideways for the next or the one before.
struct PhotoViewer: View {
    let pages: [Int]
    let close: () -> Void
    @State private var page: Int
    @State private var profile = Profile.photo                             // the one he has picked as his profile photo

    init(pages: [Int], start: Int, close: @escaping () -> Void) {
        self.pages = pages; self.close = close
        _page = State(initialValue: start)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.opacity(0.96).ignoresSafeArea()
            TabView(selection: $page) {
                ForEach(pages, id: \.self) { i in ViewedPhoto(index: i).tag(i) }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
            Button(action: close) {
                Image(systemName: "xmark").font(.system(size: 15, weight: .black)).foregroundStyle(.white)
                    .frame(width: 40, height: 40).background(.ultraThinMaterial, in: Circle())
            }
            .padding(.top, 14).padding(.trailing, 16)
            Button { Profile.photo = page; profile = page; Haptics.tap(.light) } label: {      // make this one his profile photo (the share card shows it)
                let on = profile == page
                Label(T(on ? "PROFILE PHOTO" : "SET AS PROFILE PHOTO"), systemImage: on ? "checkmark.circle.fill" : "person.crop.circle")
                    .font(.system(size: 13, weight: .black, design: .rounded)).foregroundStyle(on ? ink : .white)
                    .padding(.horizontal, 14).frame(height: 40).background(on ? AnyShapeStyle(gold) : AnyShapeStyle(.ultraThinMaterial), in: Capsule())
            }
            .padding(.top, 14).padding(.leading, 16).frame(maxWidth: .infinity, alignment: .leading)
            .animation(.easeOut(duration: 0.2), value: profile)
            VStack(spacing: 8) {
                Spacer()
                Text(Gallery.title(page)).font(display(28)).foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                    .padding(.horizontal, 24).shadow(color: .black, radius: 5)
                Text("\((pages.firstIndex(of: page) ?? 0) + 1) / \(pages.count)").font(.system(size: 13, weight: .heavy, design: .rounded)).tracking(2)
                    .foregroundStyle(.white.opacity(0.7)).padding(.bottom, 26)
            }
            .allowsHitTesting(false)
        }
    }
}

struct ViewedPhoto: View {
    let index: Int
    @State private var img: UIImage?
    var body: some View {
        Group {
            if let img { Image(uiImage: img).resizable().scaledToFit().padding(.horizontal, 10) }
            else { ProgressView().tint(.white) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { img = await Gallery.full(index) }
        .onDisappear { img = nil }                                          // with this many photos, only the ones on screen are kept in memory
    }
}

/// His profile - the photo on the score card he shares, and his name on the world leaderboard. In OPTIONS since 1.1 (it was on the
/// page that is now the shop). `leave` puts away the page it is on first: the gallery and the name's window are on the menu behind it.
struct ProfileCard: View {
    let game: Game
    @ObservedObject var state: GameState
    let leave: () -> Void
    @State private var avatar: UIImage?
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                ProfileBadge(image: avatar, size: 58)
                VStack(alignment: .leading, spacing: 3) {
                    Text(T("PROFILE PHOTO")).font(.system(size: 12, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white)
                    Text(T("On the score card you share. Open a photo in the gallery to pick it.")).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button { leave(); game.setGallery(true) } label: {
                    Text(T("CHOOSE")).font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 12).frame(height: 32).background(gold, in: Capsule())
                }
                .buttonStyle(Press())
            }
            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
            HStack(spacing: 14) {                                           // his name, on the world leaderboard (WorldBoard.swift)
                Image(systemName: "globe.americas.fill").font(.system(size: 30, weight: .bold)).foregroundStyle(gold).frame(width: 58)
                VStack(alignment: .leading, spacing: 3) {
                    Text(T("NAME")).font(.system(size: 12, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white)
                    Text(Profile.name ?? T("Not set yet")).font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundStyle(Profile.name == nil ? .white.opacity(0.5) : gold).lineLimit(1)
                    Text(T("Shown with your photo on the world leaderboard.")).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button { leave(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { game.askName() } } label: {      // (once the page has gone: asked while it was still going, the name's field lost the keyboard to the game's view)
                    HStack(spacing: 4) {
                        Text(T(Profile.name == nil ? "SET" : "EDIT"))
                        if Profile.name != nil && !state.unlimited { Image(systemName: "circle.circle.fill").font(.system(size: 10, weight: .black)); Text("\(Game.renamePrice)") }      // (a change of name costs coins)
                    }
                    .font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 12).frame(height: 32).background(gold, in: Capsule())
                }
                .buttonStyle(Press())
            }
        }
        .padding(14).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.12), lineWidth: 1))
        .padding(.horizontal, 16)
        .task { avatar = await Profile.image() }
    }
}
