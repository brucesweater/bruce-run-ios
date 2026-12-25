// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// PHOTO BOXES (his wish, 2026-10-22): photos are no longer bought one by one, they come out of boxes.
//   A PHOTO BOX holds one of his photos, every photo with the same chance - one already yours pays 50 coins instead.
//   A SUPER BOX always holds a photo not yet yours (200 coins once you have them all).
// Where boxes come from:
//   - bought in the gallery, 300 coins, up to 3 in a row, one coming back every 5 minutes (opened at once; his wish, 2026-10-27 - it
//     was one every 15 minutes); a Super Box there too, 1,000 coins (2,000 until 2026-10-27), any time (his wish, 2026-10-23) - not
//     once every photo is his;
//   - a Photo Box for finishing all of today's challenges;
//   - a Super Box on the 7th day of every week of signing in;
//   - on the course: a Photo Box can drop past 1,500 m, and Bruce's own world always drops a Super Box;
//   - the welcome week: Photo Boxes on days 1, 2, 4, 5 and 6, a Super Box on day 7.
// Boxes given are kept (PhotoBox.boxes / superBoxes) and opened in the gallery (PhotoBoxCard), each with a little show (BoxOpening).

enum PhotoBox {
    static let price = 300, superPrice = 1000, duplicateCoins = 50, completeCoins = 200
    /// Whether a Super Box still has something to give (once every photo is his it would only pay coins back: not sold then).
    static var anyMissing: Bool { (0..<Gallery.regular).contains { !Shop.ownsPhoto($0) } }
    /// The shop's Photo Boxes: up to `stockMax` at a time, one coming back `cooldown` after the one before.
    static let stockMax = 3, cooldown: TimeInterval = 5 * 60
    private static let d = UserDefaults.standard
    /// Boxes kept to open.
    static var boxes: Int { get { d.integer(forKey: "box.photo") } set { d.set(max(0, newValue), forKey: "box.photo") } }
    static var superBoxes: Int { get { d.integer(forKey: "box.super") } set { d.set(max(0, newValue), forKey: "box.super") } }
    /// When the shop's boxes are all back: each one bought puts it `cooldown` later (from now, if they were all there).
    static var fullAt: Double { get { d.double(forKey: "box.fullAt") } set { d.set(newValue, forKey: "box.fullAt") } }
    /// How many the shop has (0…stockMax): one comes back every `cooldown`.
    static func stock(at t: Date = Date()) -> Int {
        let wait = fullAt - t.timeIntervalSince1970
        return wait <= 0 ? stockMax : max(0, stockMax - Int((wait / cooldown).rounded(.up)))
    }
    /// Seconds till the next one is back (0 when they all are).
    static func nextIn(at t: Date = Date()) -> TimeInterval {
        let wait = fullAt - t.timeIntervalSince1970
        return wait <= 0 ? 0 : wait - Double(stockMax - stock(at: t) - 1) * cooldown
    }
    static func give(_ n: Int = 1, superBox: Bool = false) { if superBox { superBoxes += n } else { boxes += n } }

    struct Result: Identifiable, Equatable { let id = UUID(); let photo: Int?; let coins: Int; let isNew: Bool; let superBox: Bool }
    /// What is in one, given at once: a photo (or, for one already his, coins).
    static func open(superBox: Bool) -> Result {
        let all = Array(0..<Gallery.regular)                                // (never the Last Run's gift)
        if superBox {
            guard let p = all.filter({ !Shop.ownsPhoto($0) }).randomElement() else { Shop.earn(completeCoins); return Result(photo: nil, coins: completeCoins, isNew: false, superBox: true) }
            var s = Shop.photos; s.insert(p); Shop.photos = s
            return Result(photo: p, coins: 0, isNew: true, superBox: true)
        }
        let p = all.randomElement() ?? 0
        if Shop.ownsPhoto(p) { Shop.earn(duplicateCoins); return Result(photo: p, coins: duplicateCoins, isNew: false, superBox: false) }
        var s = Shop.photos; s.insert(p); Shop.photos = s
        return Result(photo: p, coins: 0, isNew: true, superBox: false)
    }
}

extension Game {
    /// A Photo Box from the gallery's shop: paid for and opened at once - up to three in a row, then one every five minutes.
    func buyPhotoBox() -> PhotoBox.Result? {
        guard PhotoBox.stock() > 0, Shop.pay(PhotoBox.price) else { return nil }
        PhotoBox.fullAt = max(PhotoBox.fullAt, Date().timeIntervalSince1970) + PhotoBox.cooldown
        let r = PhotoBox.open(superBox: false); refreshShop(); return r
    }
    /// A Super Box from the gallery's shop: 1,000 coins, opened at once; no wait between them.
    func buySuperBox() -> PhotoBox.Result? {
        guard PhotoBox.anyMissing, Shop.pay(PhotoBox.superPrice) else { return nil }
        let r = PhotoBox.open(superBox: true); refreshShop(); return r
    }
    /// One of the boxes he has been given, opened.
    func openPhotoBox(superBox: Bool) -> PhotoBox.Result? {
        guard (superBox ? PhotoBox.superBoxes : PhotoBox.boxes) > 0 else { return nil }
        if superBox { PhotoBox.superBoxes -= 1 } else { PhotoBox.boxes -= 1 }
        let r = PhotoBox.open(superBox: superBox); refreshShop(); return r
    }
}

/// A box: wrapped, ribboned, a bow on its lid (purple and gold; a Super Box gold with a rainbow ribbon). `lid` 0 shut … 1 blown off.
struct BoxArt: View {
    let superBox: Bool
    var lid: Double = 0
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let body: [Color] = superBox ? [hex(0xffe88a), hex(0xf2a51a), hex(0xb0640a)] : [hex(0xa07aff), hex(0x6a2ac8), hex(0x3a0f80)]
            let ribbon: AnyShapeStyle = superBox ? AnyShapeStyle(LinearGradient(colors: Outfit.mythicColors, startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(LinearGradient(colors: [hex(0xfff4b0), gold], startPoint: .top, endPoint: .bottom))
            ZStack {
                RoundedRectangle(cornerRadius: w * 0.08).fill(LinearGradient(colors: body, startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.8, height: h * 0.55).position(x: w / 2, y: h * 0.7)
                Rectangle().fill(ribbon).frame(width: w * 0.14, height: h * 0.55).position(x: w / 2, y: h * 0.7)
                Text(superBox ? "★" : "?").font(.system(size: w * 0.24, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.9))
                    .shadow(color: .black.opacity(0.35), radius: 2, y: 2).position(x: w * 0.3, y: h * 0.72)
                Group {
                    RoundedRectangle(cornerRadius: w * 0.07).fill(LinearGradient(colors: body.map { $0.blend(.white, 0.15) }, startPoint: .top, endPoint: .bottom)).frame(width: w * 0.9, height: h * 0.18)
                    Rectangle().fill(ribbon).frame(width: w * 0.14, height: h * 0.18)
                    HStack(spacing: w * 0.02) {                             // the bow
                        Ellipse().stroke(ribbon, lineWidth: w * 0.045).frame(width: w * 0.24, height: h * 0.16).rotationEffect(.degrees(-20))
                        Ellipse().stroke(ribbon, lineWidth: w * 0.045).frame(width: w * 0.24, height: h * 0.16).rotationEffect(.degrees(20))
                    }
                    .offset(y: -h * 0.13)
                }
                .position(x: w / 2, y: h * 0.4)
                .offset(x: CGFloat(lid) * w * 0.35, y: -CGFloat(lid) * h * 1.1).rotationEffect(.degrees(lid * 40)).opacity(1 - lid * 0.9)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Opening a box: it drops in, shakes harder and harder, the lid blows off in a burst of light - and the photo rises out of it.
struct BoxOpening: View {
    let result: PhotoBox.Result
    let more: Int                                                           // boxes of this kind still to open
    let again: () -> Void, done: () -> Void
    @State private var start = Date()
    @State private var img: UIImage?
    static let pop = 1.35, length = 2.6
    var body: some View {
        ZStack {
            if ready { Brief(start: start, length: Self.length) { t in scene(t) }.allowsHitTesting(false) }
            VStack(spacing: 12) {
                Spacer()
                Group {
                    if more > 0 {
                        Button(action: again) { Text(String(format: T("OPEN ANOTHER (%d)"), more)).font(display(20)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(ink).frame(width: 270, height: 50).background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule()) }
                    }
                    Button(action: done) { Text(T("OK")).font(display(20)).foregroundStyle(.white).frame(width: 270, height: 50).background(Color.white.opacity(0.16), in: Capsule()) }
                }
                .buttonStyle(Press())
            }
            .padding(.bottom, 60)
            .opacity(appeared ? 1 : 0)
        }
        .background(Color.black.opacity(0.88).ignoresSafeArea())
        .task(id: result.id) {                                              // (a new box opened from here: the show again, once its photo is ready to come out)
            ready = false; appeared = false; img = nil
            if let p = result.photo { img = Gallery.cached(p); if img == nil { img = await Gallery.thumb(p) } }
            start = Date(); ready = true; sounds()
        }
    }
    @State private var appeared = false
    @State private var ready = false
    private func sounds() {
        Sound.shared.play(.whoosh, volume: 0.6)
        for k in 0..<4 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45 + Double(k) * 0.2) { Sound.shared.play(.tap, volume: 0.4 + Float(k) * 0.15); Haptics.tap(k == 3 ? .medium : .light) } }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.pop) {
            Sound.shared.play(.firework); Sound.shared.play(result.isNew ? .legend : .best, volume: 0.8); Haptics.win()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { withAnimation(.easeOut(duration: 0.3)) { appeared = true } }
    }
    @ViewBuilder private func scene(_ t: Double) -> some View {
        let p = Self.pop, drop = min(1, t / 0.4), land = 1 - pow(1 - drop, 3)
        let shake = t > 0.45 && t < p ? sin(t * 70) * (t - 0.45) / (p - 0.45) * 9 : 0
        let lid = max(0, min(1, (t - p) / 0.35)), rise = max(0, min(1, (t - p - 0.15) / 0.55)), up = 1 - pow(1 - rise, 3)
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, c = CGPoint(x: w / 2, y: h * 0.52)
            ZStack {
                if t > p {                                                  // the burst: rays turning, sparks flying
                    Canvas { ctx, size in
                        let k = t - p, a = min(1, k / 0.2) * (result.isNew ? 1 : 0.6)
                        for i in 0..<14 {
                            let ang = Double(i) / 14 * 2 * .pi + k * 0.6, r = Double(max(size.width, size.height))
                            var path = Path(); path.move(to: c)
                            path.addLine(to: CGPoint(x: c.x + cos(ang - 0.08) * r, y: c.y + sin(ang - 0.08) * r)); path.addLine(to: CGPoint(x: c.x + cos(ang + 0.08) * r, y: c.y + sin(ang + 0.08) * r)); path.closeSubpath()
                            ctx.fill(path, with: .radialGradient(Gradient(colors: [(result.superBox ? gold : hex(0xffe9a8)).opacity(0.45 * a), .clear]), center: c, startRadius: 0, endRadius: r * 0.7))
                        }
                        let cols: [Color] = result.superBox ? Outfit.mythicColors : [gold, hex(0xff6fae), hex(0x7df9ff), .white]
                        for i in 0..<60 {
                            let ang = Double(i) * 2.399, sp = 160 + Double((i * 37) % 100) * 3.2, d = sp * k, fall = 260 * k * k
                            let q = CGPoint(x: c.x + cos(ang) * d, y: c.y + sin(ang) * d * 0.8 + fall), r = 3.5 * max(0, 1 - k / 1.4)
                            ctx.fill(Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2)), with: .color(cols[i % cols.count]))
                        }
                    }
                    .ignoresSafeArea()
                }
                let swell: Double = 1 + 0.06 * max(0, min(1, (t - 0.45) / (p - 0.45))), shrink: Double = lid > 0 ? 1 - 0.25 * lid : 1
                let boxScale: Double = (0.4 + 0.6 * land) * swell * shrink, boxY: CGFloat = c.y - CGFloat(1 - land) * h * 0.5
                BoxArt(superBox: result.superBox, lid: lid).frame(width: 180)
                    .scaleEffect(boxScale)
                    .rotationEffect(.degrees(shake))
                    .position(x: c.x, y: boxY)
                    .opacity(1 - 0.6 * up)
                if t > p {                                                  // what was in it
                    VStack(spacing: 10) {
                        if result.photo != nil {
                            VStack(spacing: 8) {
                                Group { if let img { Image(uiImage: img).resizable().scaledToFill() } else { Color.gray.opacity(0.4) } }
                                    .frame(width: 190, height: 240).clipped()
                                Text(result.photo.map { Gallery.title($0) } ?? "").font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(ink)
                                    .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center).frame(width: 190)
                            }
                            .padding(10).padding(.bottom, 4).background(Color(white: 0.97), in: RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(result.isNew ? gold : .clear, lineWidth: 3))
                            .shadow(color: (result.isNew ? gold : .black).opacity(0.6), radius: 18)
                            .rotationEffect(.degrees(-4 + 4 * up))
                        } else {
                            Image(systemName: "circle.circle.fill").font(.system(size: 90, weight: .bold)).foregroundStyle(gold).shadow(color: gold.opacity(0.7), radius: 20)
                        }
                        Text(headline).font(display(30)).foregroundStyle(result.isNew ? gold : .white).shadow(color: .black.opacity(0.6), radius: 4)
                        if result.coins > 0 {
                            Label("+\(result.coins) " + T("coins"), systemImage: "circle.circle.fill").font(.system(size: 17, weight: .black, design: .rounded)).foregroundStyle(ink)
                                .padding(.horizontal, 14).frame(height: 36).background(gold, in: Capsule())
                        }
                    }
                    .scaleEffect(0.3 + 0.7 * up).opacity(up)
                    .position(x: c.x, y: c.y - 30 * up)
                }
            }
        }
    }
    private var headline: String {
        result.photo == nil ? T("EVERY PHOTO IS YOURS!") : result.isNew ? T("NEW PHOTO!") : T("ALREADY YOURS")
    }
}

/// The gallery's top: the boxes he has to open, the shop's boxes (three, one back every five minutes), and every way there is to get photos.
struct PhotoBoxCard: View {
    let game: Game
    @ObservedObject var state: GameState
    let opened: (PhotoBox.Result) -> Void
    @State private var ways = !UserDefaults.standard.bool(forKey: "box.waysFolded")
    @State private var short: Bool?                                         // not enough coins: for a Super Box (true) or a Photo Box (false)
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                tile(superBox: false, count: state.photoBoxes)
                tile(superBox: true, count: state.superBoxes)
            }
            shop
            superShop
            waysCard
        }
        .padding(.horizontal, 12)
        .alert(T("Not enough coins"), isPresented: Binding(get: { short != nil }, set: { if !$0 { short = nil } })) { Button(T("OK"), role: .cancel) {} } message: {
            Text(short == true ? String(format: T("A Super Box costs %d coins."), PhotoBox.superPrice) : String(format: T("A Photo Box costs %d coins."), PhotoBox.price))
        }
    }
    /// The shop's Super Box: 1,000 coins, a photo not yet his every time.
    private var superShop: some View {
        let open = PhotoBox.anyMissing
        return Button {
            guard open else { return }
            if !Shop.canAfford(PhotoBox.superPrice) { short = true; return }
            if let r = game.buySuperBox() { opened(r) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: open ? "star.circle.fill" : "checkmark.seal.fill").font(.system(size: 15, weight: .black))
                if open {
                    Text(T("BUY A SUPER BOX")).font(.system(size: 14, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                    if !Shop.unlimited { HStack(spacing: 3) { Image(systemName: "circle.circle.fill"); Text("\(PhotoBox.superPrice)") }.font(.system(size: 14, weight: .black, design: .rounded)) }
                } else {
                    Text(T("EVERY PHOTO IS YOURS!")).font(.system(size: 14, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .foregroundStyle(open ? ink : .white.opacity(0.7)).frame(maxWidth: .infinity).frame(height: 44)
            .background(open ? AnyShapeStyle(LinearGradient(colors: [hex(0xffe88a), hex(0xf2a51a)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.08)), in: Capsule())
            .overlay(Capsule().stroke(open ? AnyShapeStyle(LinearGradient(colors: Outfit.mythicColors, startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(Color.clear), lineWidth: 2.5))
        }
        .buttonStyle(Press()).disabled(!open)
    }
    private func tile(superBox: Bool, count: Int) -> some View {
        Button { if let r = game.openPhotoBox(superBox: superBox) { opened(r) } } label: {
            HStack(spacing: 8) {
                BoxArt(superBox: superBox).frame(width: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(T(superBox ? "SUPER BOX" : "PHOTO BOX")).font(.system(size: 13, weight: .black, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                    Text(count > 0 ? String(format: T("%d TO OPEN"), count) : T("NONE YET")).font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(count > 0 ? gold : .white.opacity(0.5))
                }
                Spacer(minLength: 0)
            }
            .padding(10).frame(maxWidth: .infinity).background(Color.white.opacity(count > 0 ? 0.14 : 0.06), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(count > 0 ? (superBox ? AnyShapeStyle(LinearGradient(colors: Outfit.mythicColors, startPoint: .leading, endPoint: .trailing)) : AnyShapeStyle(gold)) : AnyShapeStyle(Color.white.opacity(0.1)), lineWidth: count > 0 ? 2 : 1))
        }
        .buttonStyle(Press()).disabled(count == 0)
    }
    /// The shop's boxes: 300 coins each, up to three in a row, then one back every five minutes.
    private var shop: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let have = PhotoBox.stock(at: tl.date), next = PhotoBox.nextIn(at: tl.date), ready = have > 0
            VStack(spacing: 6) {
                Button {
                    guard ready else { return }
                    if !Shop.canAfford(PhotoBox.price) { short = false; return }
                    if let r = game.buyPhotoBox() { opened(r) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: ready ? "cart.fill" : "clock.fill").font(.system(size: 15, weight: .black))
                        if ready {
                            Text(T("BUY A PHOTO BOX")).font(.system(size: 14, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                            if !Shop.unlimited { HStack(spacing: 3) { Image(systemName: "circle.circle.fill"); Text("\(PhotoBox.price)") }.font(.system(size: 14, weight: .black, design: .rounded)) }
                        } else {
                            Text(String(format: T("NEXT BOX IN %@"), clock(next))).font(.system(size: 14, weight: .black, design: .rounded)).monospacedDigit()
                        }
                    }
                    .foregroundStyle(ready ? ink : .white.opacity(0.7)).frame(maxWidth: .infinity).frame(height: 44)
                    .background(ready ? AnyShapeStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.08)), in: Capsule())
                }
                .buttonStyle(Press()).disabled(!ready)
                HStack(spacing: 5) {                                        // how many are left, and when the next one is back
                    ForEach(0..<PhotoBox.stockMax, id: \.self) { k in Image(systemName: k < have ? "shippingbox.fill" : "shippingbox").font(.system(size: 11, weight: .bold)).foregroundStyle(k < have ? gold : .white.opacity(0.35)) }
                    Text("\(have) / \(PhotoBox.stockMax)" + (have < PhotoBox.stockMax ? "  ·  " + String(format: T("+1 IN %@"), clock(next)) : ""))
                        .font(.system(size: 11, weight: .heavy, design: .rounded)).monospacedDigit().foregroundStyle(.white.opacity(0.7))
                }
            }
        }
    }
    private func clock(_ s: TimeInterval) -> String { let n = Int(s.rounded(.up)); return String(format: "%d:%02d", n / 60, n % 60) }
    /// Every way to get photos, folded away once read (he can open it again).
    private var waysCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.easeOut(duration: 0.25)) { ways.toggle() }; UserDefaults.standard.set(!ways, forKey: "box.waysFolded") } label: {
                HStack {
                    Label(T("HOW TO GET PHOTOS"), systemImage: "questionmark.circle.fill").font(.system(size: 13, weight: .black, design: .rounded)).tracking(1).foregroundStyle(gold)
                    Spacer()
                    Image(systemName: ways ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .black)).foregroundStyle(.white.opacity(0.6))
                }
            }
            if ways {
                ForEach(PhotoWays.all, id: \.text) { w in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: w.icon).font(.system(size: 14, weight: .bold)).foregroundStyle(gold).frame(width: 20)
                        Text(w.text).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(12).background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
    }
}

/// Every way a photo can be had, for the gallery.
enum PhotoWays {
    static var all: [(icon: String, text: String)] {[
        ("photo.on.rectangle", String(format: T("The first %d photos are yours from the start."), Shop.freePhotos)),
        ("cart.fill", String(format: T("PHOTO BOX: %d coins here, up to %d in a row - one comes back every %d minutes. Any photo, all with the same chance - one you already have pays %d coins."), PhotoBox.price, PhotoBox.stockMax, Int(PhotoBox.cooldown / 60), PhotoBox.duplicateCoins)),
        ("star.fill", String(format: T("SUPER BOX: always a photo you don't have yet (%d coins if you have them all)."), PhotoBox.completeCoins)),
        ("star.circle.fill", String(format: T("SUPER BOX in the shop here: %d coins, any time."), PhotoBox.superPrice)),
        ("calendar.badge.checkmark", T("Finish all of today's challenges: a Photo Box.")),
        ("gift.fill", T("Sign in 7 days in a row: a Super Box on day 7, every week.")),
        ("figure.run", T("Run past 1,500 m: a Photo Box can drop on the roofs.")),
        ("crown.fill", T("Bruce's own world always drops a Super Box.")),
        ("sparkles", T("Welcome week: Photo Boxes on days 1, 2, 4, 5 and 6, a Super Box on day 7.")),
        ("flag.checkered", T("Finish THE LAST RUN for the final photo.")),
    ]}
}

/// After a run: the box he found on the roofs, to open now or later in the gallery.
struct BoxDropCard: View {
    let superBox: Bool
    let open: () -> Void
    @State private var shown = false
    var body: some View {
        VStack(spacing: 7) {
            Text((superBox ? "🌟 " : "📦 ") + T(superBox ? "SUPER BOX FOUND!" : "PHOTO BOX FOUND!")).font(display(20)).foregroundStyle(gold).shadow(color: .black.opacity(0.6), radius: 3)
            Button(action: open) {
                VStack(spacing: 4) {
                    BoxArt(superBox: superBox).frame(width: 96)
                    Text(T("OPEN IT")).font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 12).frame(height: 24).background(gold, in: Capsule())
                }
            }
            .buttonStyle(Press())
        }
        .rotationEffect(.degrees(shown ? -4 : -40)).scaleEffect(shown ? 1 : 0.2).opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.6).delay(0.45)) { shown = true } }
    }
}

/// On a locked photo: it comes out of a box.
struct BoxBadge: View {
    var body: some View {
        VStack(spacing: 3) {
            BoxArt(superBox: false).frame(width: 30)
            Text(T("IN A BOX")).font(.system(size: 9, weight: .black, design: .rounded)).foregroundStyle(.white)
        }
        .padding(.horizontal, 8).padding(.vertical, 5).background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
    }
}
