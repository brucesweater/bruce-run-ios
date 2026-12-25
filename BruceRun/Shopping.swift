// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// The screens of the coin economy (Shop.swift): the wallet shown on the menu and in Settings, the first-launch guide that ends with
// picking three starting cities, and the question asked before anything is bought.

/// The wallet: a gold coin and how many he has (∞ once his code is in).
struct CoinChip: View {
    @ObservedObject var state: GameState
    var big = false
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "circle.circle.fill").foregroundStyle(gold)
            Text(state.unlimited ? "∞" : state.coins.formatted()).contentTransition(.numericText())
        }
        .font(.system(size: big ? 18 : 15, weight: .heavy, design: .rounded)).foregroundStyle(.white)
        .padding(.horizontal, 12).frame(height: big ? 44 : 36).background(.ultraThinMaterial, in: Capsule())
        .animation(.easeOut, value: state.coins)
    }
}

/// Something that can be bought, and the question asked before it is.
enum Purchase: Identifiable {
    case city(Int), photo(Int), icon(Int), outfit(Int), upgrade(Int)
    var id: String { switch self { case .city(let i): "c\(i)"; case .photo(let i): "p\(i)"; case .icon(let i): "i\(i)"; case .outfit(let i): "o\(i)"; case .upgrade(let i): "u\(i)" } }
    var price: Int {
        switch self {
        case .city(let i): Shop.freeCityPicks > 0 ? 0 : Shop.price(city: i); case .photo: Shop.photoPrice; case .icon: Shop.freeIconPicksLeft > 0 ? 0 : Shop.iconPrice
        case .outfit(let i): Outfit(rawValue: i).map { $0.onPick ? 0 : $0.price } ?? 0
        case .upgrade(let i): Upgrades.freeLeft > 0 ? 0 : Power(rawValue: i).flatMap { Upgrades.price($0) } ?? 0
        }
    }
    /// The welcome week's free picks left for this kind of thing (0: it is paid for in coins).
    var picksLeft: Int {
        switch self {
        case .city: Shop.freeCityPicks; case .photo: 0; case .icon: Shop.freeIconPicksLeft
        case .outfit(let i): Outfit(rawValue: i).map { $0.legendaryPick ? Shop.freeLegendaryPicks : $0.freePick ? Shop.freeOutfitPicks : 0 } ?? 0; case .upgrade: Upgrades.freeLeft
        }
    }
    var title: String {
        switch self {
        case .city(let i): Shop.freeCityPicks > 0 ? String(format: T("Use a free pick on %@?"), Theme.cityName(i)) : T("Unlock") + " " + Theme.cityName(i) + "?"
        case .photo(let i): Gallery.title(i).isEmpty ? T("Unlock this photo?") : T("Unlock") + " “" + Gallery.title(i) + "”?"
        case .icon: Shop.freeIconPicksLeft > 0 ? T("Use a free pick on this icon?") : T("Unlock this app icon?")
        case .outfit(let i): Outfit(rawValue: i)?.onPick == true ? String(format: T("Use a free pick on %@?"), T(Outfit(rawValue: i)?.name ?? "")) : T("Unlock") + " " + T(Outfit(rawValue: i)?.name ?? "") + "?"
        case .upgrade(let i): T("Upgrade") + " " + T(Power(rawValue: i)?.name ?? "") + "?"
        }
    }
    var message: String {
        if case .upgrade(let i) = self, let p = Power(rawValue: i) {             // what the next level does, then the price
            let l = Upgrades.level(p), what = Upgrades.effect(p, at: l) + " → " + Upgrades.effect(p, at: l + 1) + "\n"
            if Upgrades.freeLeft > 0 { return what + String(format: T("Free: %d free upgrades left."), Upgrades.freeLeft) }
            if Shop.unlimited { return what + "\(price) " + T("coins") + "  ·  ∞" }
            return what + (Shop.canAfford(price) ? "\(price) " + T("coins") + "  ·  " + T("you have") + " \(Shop.coins)" : T("Not enough coins") + "  ·  " + "\(Shop.coins) / \(price)")
        }
        if price == 0 { return picksLeft == 1 ? T("You have 1 free pick left.") : String(format: T("You have %d free picks left."), picksLeft) }
        if Shop.unlimited { return "\(price) " + T("coins") + "  ·  ∞" }
        return Shop.canAfford(price) ? "\(price) " + T("coins") + "  ·  " + T("you have") + " \(Shop.coins)"
                                     : T("Not enough coins") + "  ·  " + "\(Shop.coins) / \(price)"
    }
    var affordable: Bool { price == 0 || Shop.canAfford(price) }
    /// THIS WEEK's city (Weekly.swift) asked about while it is not his: it can be played free, not only bought.
    var weeklyCity: Int? { if case .city(let i) = self, Weekly.isCity(i), !Shop.ownsCity(i) { return i }; return nil }
    func buy(_ game: Game) {
        switch self {
        case .city(let i): game.buyCity(i)
        case .photo(let i): game.buyPhoto(i)
        case .icon(let i): game.getIcon(i)
        case .outfit(let i): game.buyOutfit(i)
        case .upgrade(let i): game.buyUpgrade(i)
        }
    }
}

extension View {
    /// Asks before buying: the price and the wallet, then Buy or Cancel (just OK when the wallet is short).
    func purchaseAlert(_ pending: Binding<Purchase?>, game: Game) -> some View {
        alert(pending.wrappedValue?.title ?? "", isPresented: Binding(get: { pending.wrappedValue != nil }, set: { if !$0 { pending.wrappedValue = nil } }), presenting: pending.wrappedValue) { p in
            if let i = p.weeklyCity { Button(T("Play free this week")) { game.pickTheme(i) } }      // THIS WEEK's city, not his: play it now, or buy it to keep it
            if p.affordable {
                Button(p.price == 0 ? T("Take it") : T("Buy")) { p.buy(game) }
                Button(T("Cancel"), role: .cancel) {}
            } else {
                Button(T("OK"), role: .cancel) {}
            }
        } message: { p in Text(p.weeklyCity == nil ? p.message : T("Free to play until the week ends - buy it to keep it.") + "\n" + p.message) }
    }
}

/// The lock drawn over anything not yet his, with what it costs.
struct LockBadge: View {
    let price: Int
    var free = false
    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: "lock.fill").font(.system(size: 15, weight: .black))
            HStack(spacing: 3) {
                if free { Text(T("FREE")) } else { Image(systemName: "circle.circle.fill").foregroundStyle(gold); Text("\(price)") }
            }
            .font(.system(size: 11, weight: .heavy, design: .rounded))
        }
        .foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 5).background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 9))
    }
}

/// What the welcome week gives on a day, drawn where a price would be (Code City).
struct GiftBadge: View {
    var day = 0
    var text: String? = nil                                                 // (or what gives it: THE LAST RUN)
    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: "gift.fill").font(.system(size: 15, weight: .black)).foregroundStyle(gold)
            Text(text ?? String(format: T("DAY %d"), day)).font(.system(size: 11, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
        }
        .foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 5).background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 9))
    }
}

/// The first-launch guide: how to play (a little phone acts out each swipe), what coins buy (a spinning coin, and what it
/// unlocks fanned out on cards), and then three cities to start with, picked from postcards of them. Swipe or tap through.
struct OnboardingView: View {
    let game: Game
    @ObservedObject var state: GameState
    @State private var step = UserDefaults.standard.integer(forKey: "guideStep")      // `-guideStep 2` (debug): open at that page
    @State private var picked: [Int] = []
    @State private var shown = false

    var body: some View {
        ZStack {
            AuroraBackground()
            VStack(spacing: 0) {
                HStack(spacing: 7) {
                    ForEach(0..<Self.pages, id: \.self) { i in Capsule().fill(i <= step ? AnyShapeStyle(LinearGradient(colors: [gold, accent], startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(Color.white.opacity(0.2)))
                        .frame(width: i == step ? 34 : 10, height: 7) }
                }
                .padding(.top, 14)
                ZStack {
                    if step == 0 { wanted.transition(slide) }
                    if step == 1 { howToPlay.transition(slide) }
                    if step == 2 { coinsPage.transition(slide) }
                    if step == 3 { worldsPage.transition(slide) }
                    if step == 4 { cityPicker.transition(slide) }
                }
                .frame(maxHeight: .infinity)
                bottomButton.padding(.horizontal, 28).padding(.bottom, 22)
            }
            
        }
        
        .animation(.spring(response: 0.5, dampingFraction: 0.86), value: step)
        .gesture(DragGesture(minimumDistance: 30).onEnded { v in
            if v.translation.width < -60, step < Self.pages - 1 { go(step + 1) } else if v.translation.width > 60, step > 0 { go(step - 1) }
        })
        .onAppear { withAnimation(.easeOut(duration: 0.6).delay(0.1)) { shown = true } }
    }
    static let pages = 5                                                    // (the fourth, CITIES & WORLDS, since 2026-10-21)
    private var slide: AnyTransition { .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)) }
    private func go(_ s: Int) { step = s; shown = false; Sound.shared.play(.tap); withAnimation(.easeOut(duration: 0.6).delay(0.15)) { shown = true } }

    // page 0: the WANTED poster - his portrait, his crime, his own words
    private var wanted: some View {
        let ink = Color(red: 0.27, green: 0.14, blue: 0.05), red = Color(red: 0.62, green: 0.1, blue: 0.07)
        let quote = "If handsome were a crime, Bruce would be in jail forever."
        return VStack(spacing: 14) {
            Spacer(minLength: 4)
            VStack(spacing: 6) {
                Text(T("WANTED")).font(.system(size: 50, weight: .black, design: .serif)).tracking(5).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
                ZStack(alignment: .bottomTrailing) {
                    Group {
                        if let p = QuoteCard.photo { Image(uiImage: p).resizable().scaledToFill() } else { Color.gray }
                    }
                    .frame(width: 200, height: 220).clipped().saturation(0).contrast(1.1)
                    .overlay(Rectangle().stroke(ink, lineWidth: 4))
                    Text(T("GUILTY")).font(.system(size: 22, weight: .black)).tracking(3).foregroundStyle(red)
                        .padding(.horizontal, 8).padding(.vertical, 2).overlay(RoundedRectangle(cornerRadius: 4).stroke(red, lineWidth: 3))
                        .rotationEffect(.degrees(-16)).offset(x: 22, y: 6)
                        .scaleEffect(shown ? 1 : 2.4).opacity(shown ? 0.9 : 0).animation(.spring(response: 0.25, dampingFraction: 0.55).delay(0.55), value: shown)
                }
                Text(T("FOR BEING TOO HANDSOME")).font(.system(size: 17, weight: .black, design: .serif)).foregroundStyle(ink).multilineTextAlignment(.center).padding(.top, 6)
                Text("“" + quote + "”").font(.system(size: 14, weight: .semibold, design: .serif).italic()).foregroundStyle(ink.opacity(0.85)).multilineTextAlignment(.center)
                if T(quote) != quote { Text(T(quote)).font(.system(size: 12, weight: .semibold, design: .serif)).foregroundStyle(ink.opacity(0.7)).multilineTextAlignment(.center) }
                Text("— Bruce Gao").font(.system(size: 13, weight: .bold, design: .serif)).foregroundStyle(ink.opacity(0.75))
                Text(T("REWARD: ∞ COINS")).font(.system(size: 22, weight: .black, design: .serif)).foregroundStyle(red).padding(.top, 4)
            }
            .padding(.vertical, 16).padding(.horizontal, 20).frame(maxWidth: 320)
            .background(LinearGradient(colors: [Color(red: 0.95, green: 0.88, blue: 0.72), Color(red: 0.86, green: 0.75, blue: 0.55)], startPoint: .top, endPoint: .bottom))
            .overlay(RadialGradient(colors: [.clear, Color(red: 0.45, green: 0.28, blue: 0.1).opacity(0.4)], center: .center, startRadius: 110, endRadius: 260).allowsHitTesting(false))
            .overlay(alignment: .top) { HStack { pin; Spacer(); pin }.padding(.horizontal, 10).padding(.top, 8) }
            .shadow(color: .black.opacity(0.6), radius: 18, y: 10)
            .rotationEffect(.degrees(shown ? -2.5 : -14)).scaleEffect(shown ? 1 : 1.35).opacity(shown ? 1 : 0)
            .animation(.spring(response: 0.45, dampingFraction: 0.62), value: shown)
            Text(String(format: T("Help him escape across %d worlds."), Theme.picks.count)).font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(.white).multilineTextAlignment(.center).padding(.horizontal, 30)
                .opacity(shown ? 1 : 0).offset(y: shown ? 0 : 16).animation(.easeOut(duration: 0.4).delay(0.5), value: shown)
            Spacer(minLength: 4)
        }
    }
    private var pin: some View {
        Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.45, blue: 0.4), Color(red: 0.6, green: 0.05, blue: 0.05)], center: UnitPoint(x: 0.35, y: 0.35), startRadius: 1, endRadius: 8))
            .frame(width: 14, height: 14).shadow(color: .black.opacity(0.5), radius: 2, y: 2)
    }

    // page 1: how to play
    private var howToPlay: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 4)
            Text(T("WELCOME TO")).font(.system(size: 14, weight: .heavy, design: .rounded)).tracking(5).foregroundStyle(.white.opacity(0.7))
            Text("BRUCE RUN").font(display(56)).foregroundStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom))
                .shadow(color: accent.opacity(0.6), radius: 18).modifier(Shimmer())
                .scaleEffect(shown ? 1 : 1.6).opacity(shown ? 1 : 0)
            Text(String(format: T("Run the rooftops of %d worlds. One life - how far can you go?"), Theme.picks.count)).font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center).padding(.horizontal, 34)
            SwipeDemo().frame(width: 230, height: 270).padding(.vertical, 4)
            HStack(spacing: 10) {
                chip("circle.circle.fill", T("Grab coins - they stay in your wallet"))
                chip("door.left.hand.open", T("Run through a door to jump to another city"))
            }
            .padding(.horizontal, 20).opacity(shown ? 1 : 0).offset(y: shown ? 0 : 20)
            Spacer(minLength: 4)
        }
    }
    // page 2: what coins buy
    private var coinsPage: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 4)
            SpinningCoin().frame(width: 120, height: 120)
            Text(T("COINS BUY EVERYTHING")).font(display(32)).foregroundStyle(.white).multilineTextAlignment(.center).padding(.horizontal, 20)
                .shadow(color: gold.opacity(0.5), radius: 12)
            VStack(spacing: 12) {
                offer(0, T("Cities"), String(format: T("Pick %d free, the rest %d coins each (worlds %d)"), Shop.freeCities, Shop.cityPrice, Shop.worldPrice)) {
                    ZStack { ForEach(0..<3) { k in CityPostcard(index: [4, 1, 5][k]).frame(width: 74).rotationEffect(.degrees(Double(k - 1) * 12)).offset(x: CGFloat(k - 1) * 16) } }
                }
                offer(1, T("Photos"), String(format: T("%d open, the rest come out of Photo Boxes (%d coins)"), Shop.freePhotos, PhotoBox.price)) {
                    ZStack { ForEach(0..<3) { k in Thumb(index: k * 7).frame(width: 46).rotationEffect(.degrees(Double(k - 1) * 12)).offset(x: CGFloat(k - 1) * 20) } }
                }
                offer(2, T("App icons"), String(format: T("Pick %d free, the rest %d coins each"), Shop.freeIconPicks, Shop.iconPrice)) {
                    ZStack { ForEach(0..<3) { k in iconImage(9 + k).frame(width: 50, height: 50).clipShape(RoundedRectangle(cornerRadius: 11)).rotationEffect(.degrees(Double(k - 1) * 12)).offset(x: CGFloat(k - 1) * 20) } }
                }
            }
            .padding(.horizontal, 20)
            Spacer(minLength: 4)
        }
    }
    // page 3: the two kinds of place - a double city and how to switch it, a world with its own twist - and the doors between them
    private var worldsPage: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 4)
            Text(T("CITIES & WORLDS")).font(display(32)).foregroundStyle(.white).multilineTextAlignment(.center).padding(.horizontal, 20).shadow(color: accent.opacity(0.5), radius: 12)
            Text(T("Every place plays a little differently.")).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
            VStack(spacing: 10) {
                offer(0, T("DOUBLE CITIES"), String(format: T("A real city with an art world as its other half, like %@. Unlocking one unlocks both, and it counts as one pick."), Theme.cityName(Place.tokyo.rawValue))) {
                    PairPostcard(a: Place.tokyo.rawValue, b: Place.ukiyoe.rawValue).frame(width: 104).allowsHitTesting(false)
                }
                offer(1, T("SWITCH WHILE YOU RUN"), T("In a double city, tap the switch button on the right of the screen to turn the city into its other half. It rests 25 s after each use - and after 40 s the city switches by itself.")) {
                    SwitchButton(left: 0, to: Theme.all[Place.ukiyoe.rawValue].icon + " " + T(Theme.all[Place.ukiyoe.rawValue].name), auto: -1) {}.allowsHitTesting(false).modifier(Pulse(on: true))
                }
                offer(2, T("WORLDS OF THEIR OWN"), T("Low gravity on the Moon, gravity gates in the Upside-Down City, a game that keeps crashing in the Broken Game - every world has its own twist.")) {
                    ZStack { ForEach(0..<3) { k in CityPostcard(index: [Place.moon, .upsideDown, .broken][k].rawValue).frame(width: 64).rotationEffect(.degrees(Double(k - 1) * 12)).offset(x: CGFloat(k - 1) * 18) } }
                }
                offer(3, T("DOORS"), T("Run through a door on the roofs to jump to another city or world, mid-run. Where it leads is random - even to places you haven't unlocked.")) {
                    Image(systemName: "door.left.hand.open").font(.system(size: 40, weight: .bold)).foregroundStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom))
                }
            }
            .padding(.horizontal, 20)
            Spacer(minLength: 4)
        }
    }
    /// The places to pick from: double cities and single ones taken in turn, so the two kinds sit side by side.
    private var pickable: [Int] {
        let all = Theme.picks.filter { !Shop.giftOnly($0) }                  // (Code City is the welcome week's gift, not a starting city)
        let doubles = all.filter { Theme.partner($0) != nil }, singles = all.filter { Theme.partner($0) == nil }
        var out: [Int] = []
        for k in 0..<max(doubles.count, singles.count) { if k < doubles.count { out.append(doubles[k]) }; if k < singles.count { out.append(singles[k]) } }
        return out
    }
    // page 4: three cities to start with
    private var cityPicker: some View {
        VStack(spacing: 10) {
            Text(T("PICK 3 CITIES TO START")).font(display(28)).foregroundStyle(.white).multilineTextAlignment(.center).padding(.top, 12).padding(.horizontal, 20)
            Text(String(format: T("A double city counts as one. The others unlock for %d coins each (worlds %d)."), Shop.cityPrice, Shop.worldPrice)).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center).padding(.horizontal, 24)
            HStack(spacing: 14) {                                           // the three slots, filling as he picks
                ForEach(0..<3) { k in
                    ZStack {
                        Circle().strokeBorder(style: StrokeStyle(lineWidth: 2, dash: k < picked.count ? [] : [5, 4])).foregroundStyle(k < picked.count ? gold : .white.opacity(0.4))
                        if k < picked.count { Text(Theme.all[picked[k]].icon).font(.system(size: 26)).transition(.scale(scale: 2).combined(with: .opacity)) }
                        else { Text("\(k + 1)").font(.system(size: 16, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.4)) }
                    }
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(k < picked.count ? gold.opacity(0.18) : .clear))
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: picked)
            .padding(.vertical, 4)
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(pickable, id: \.self) { i in
                        let on = picked.contains(i)
                        let toggle = {
                            if on { picked.removeAll { $0 == i } } else if picked.count < 3 { picked.append(i) }
                            Sound.shared.play(.tap); Haptics.tap(.light)
                        }
                        if let j = Theme.partner(i) { PairPostcard(a: i, b: j, chosen: on ? i : nil) { _ in toggle() }.opacity(!on && picked.count == 3 ? 0.45 : 1) }      // a pair counts as one city
                        else { Button { toggle() } label: { CityPostcard(index: i, selected: on).opacity(!on && picked.count == 3 ? 0.45 : 1) }.buttonStyle(.plain) }
                    }
                }
                .padding(.horizontal, 18).padding(.vertical, 6)
            }
        }
    }
    private var bottomButton: some View {
        let last = Self.pages - 1, ready = step < last || picked.count == 3
        return Button {
            if step < last { go(step + 1) } else if picked.count == 3 { game.finishOnboarding(cities: picked) }
        } label: {
            HStack(spacing: 10) {
                Text(step < last ? T("NEXT") : picked.count == 3 ? T("LET'S RUN") : "\(picked.count) / 3")
                if ready { Image(systemName: step < last ? "arrow.right" : "figure.run").font(.system(size: 20, weight: .black)) }
            }
            .font(display(26)).foregroundStyle(ink).frame(maxWidth: .infinity).frame(height: 60)
            .background(LinearGradient(colors: ready ? [gold, accent] : [Color.gray.opacity(0.55), Color.gray.opacity(0.35)], startPoint: .top, endPoint: .bottom), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(ready ? 0.6 : 0.15), lineWidth: 2))
            .shadow(color: ready ? accent.opacity(0.7) : .clear, radius: 16)
            .modifier(Pulse(on: step == last && ready))
        }
        .disabled(!ready)
    }
    private func chip(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 16, weight: .bold)).foregroundStyle(gold)
            Text(text).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.12), lineWidth: 1))
    }
    private func offer<Art: View>(_ k: Int, _ title: String, _ detail: String, @ViewBuilder art: () -> Art) -> some View {
        HStack(spacing: 16) {
            art().frame(width: 110, height: 70)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(display(20)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                Text(detail).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.72)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(LinearGradient(colors: [gold.opacity(0.5), .white.opacity(0.06)], startPoint: .leading, endPoint: .trailing), lineWidth: 1))
        .opacity(shown ? 1 : 0).offset(x: shown ? 0 : 60)
        .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.08 * Double(k)), value: shown)
    }
    private func iconImage(_ n: Int) -> Image {
        Bundle.main.path(forResource: "icon\(n)", ofType: "jpg").flatMap { UIImage(contentsOfFile: $0) }.map { Image(uiImage: $0).resizable() } ?? Image(systemName: "app.fill").resizable()
    }
}

/// A little phone acting out the controls: lanes rushing towards the camera, and him changing lane, jumping and sliding as a finger
/// swipes the matching way.
struct SwipeDemo: View {
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate, cycle = t.truncatingRemainder(dividingBy: 6.4), act = Int(cycle / 1.6), u = (cycle - Double(act) * 1.6) / 1.6
            let ease = u < 0.45 ? 0.5 - 0.5 * cos(.pi * min(1, u / 0.45)) : 1.0
            let lanes: [Double] = [0, -1, 0, 0]                              // where he stands at the start of each move
            let target: [Double] = [-1, 0, 0, 0]
            let lane = lanes[act] + (target[act] - lanes[act]) * ease
            let jump = act == 2 ? sin(.pi * min(1, u / 0.7)) * 46 : 0
            let squash = act == 3 && u < 0.75 ? 0.55 : 1.0
            ZStack {
                RoundedRectangle(cornerRadius: 30).fill(LinearGradient(colors: [Color(red: 0.12, green: 0.1, blue: 0.3), Color(red: 0.04, green: 0.03, blue: 0.1)], startPoint: .top, endPoint: .bottom))
                Canvas { c, size in                                          // the road, in perspective, its dashes rushing past
                    let w = size.width, h = size.height, top = h * 0.18
                    for k in 0...3 {
                        let xb = w * (0.08 + 0.28 * Double(k)), xt = w * (0.38 + 0.08 * Double(k))
                        var p = Path(); p.move(to: CGPoint(x: xt, y: top)); p.addLine(to: CGPoint(x: xb, y: h)); c.stroke(p, with: .color(.white.opacity(k == 0 || k == 3 ? 0.5 : 0.18)), lineWidth: 2)
                    }
                    for k in 0..<6 {
                        let f = (Double(k) / 6 + t * 0.9).truncatingRemainder(dividingBy: 1), y = top + (h - top) * f * f
                        c.fill(Path(CGRect(x: w * 0.5 - 2, y: y, width: 4, height: 6 + 14 * f)), with: .color(gold.opacity(0.6)))
                    }
                }
                Image(systemName: act == 3 && u < 0.75 ? "figure.roll" : "figure.run").font(.system(size: 54, weight: .bold)).foregroundStyle(.white)
                    .shadow(color: accent.opacity(0.8), radius: 10)
                    .scaleEffect(x: 1, y: squash, anchor: .bottom)
                    .offset(x: lane * 62, y: 64 - jump)
                VStack {                                                     // the finger, and the word for the move
                    let dir: CGSize = [CGSize(width: -1, height: 0), CGSize(width: 1, height: 0), CGSize(width: 0, height: -1), CGSize(width: 0, height: 1)][act]
                    Image(systemName: "hand.point.up.left.fill").font(.system(size: 30)).foregroundStyle(gold)
                        .offset(x: dir.width * 50 * (u * 1.4 - 0.4), y: dir.height * 40 * (u * 1.4 - 0.4) + 20)
                        .opacity(u < 0.75 ? 1 : 0)
                    Spacer()
                    Text([T("SWIPE LEFT"), T("SWIPE RIGHT"), T("SWIPE UP: JUMP"), T("SWIPE DOWN: SLIDE")][act])
                        .font(.system(size: 13, weight: .black, design: .rounded)).tracking(1).foregroundStyle(ink)
                        .padding(.horizontal, 12).frame(height: 28).background(gold, in: Capsule()).padding(.bottom, 12)
                }
                .padding(.top, 16)
            }
            .overlay(RoundedRectangle(cornerRadius: 30).stroke(.white.opacity(0.25), lineWidth: 2))
            .shadow(color: .black.opacity(0.5), radius: 20)
        }
    }
}

/// The coin, turning in the light.
struct SpinningCoin: View {
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle().fill(RadialGradient(colors: [gold.opacity(0.55), .clear], center: .center, startRadius: 10, endRadius: 80)).scaleEffect(1.5)
                Circle().fill(LinearGradient(colors: [Color(red: 1, green: 0.92, blue: 0.55), gold, Color(red: 0.8, green: 0.5, blue: 0.1)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(Circle().stroke(Color(red: 0.75, green: 0.48, blue: 0.08), lineWidth: 6).padding(6))
                    .overlay(Text("B").font(display(56)).foregroundStyle(Color(red: 0.6, green: 0.36, blue: 0.04)))
                    .rotation3DEffect(.degrees(t * 140), axis: (x: 0, y: 1, z: 0))
            }
        }
    }
}

/// A band of light passing over whatever it is put on, every few seconds.
struct Shimmer: ViewModifier {
    func body(content: Content) -> some View {
        content.overlay {
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.2) / 1.2
                GeometryReader { g in
                    LinearGradient(colors: [.clear, .white.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: g.size.width * 0.3).rotationEffect(.degrees(18)).offset(x: (t * 1.6 - 0.5) * g.size.width)
                }
            }
            .mask(content)
            .allowsHitTesting(false)
        }
    }
}

/// A gentle beat, for the button to press next.
struct Pulse: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !on)) { tl in
            content.scaleEffect(on ? 1 + 0.035 * sin(tl.date.timeIntervalSinceReferenceDate * 4.5) : 1)
        }
    }
}
