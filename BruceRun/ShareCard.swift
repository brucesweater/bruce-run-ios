// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// His profile photo and the score card he shares (his wish, 2026-10-19). The photo is one of his gallery photos, picked in the photo
// viewer (Set as profile photo); until he picks one, his portrait from the opening stands in. After a run the results screen makes the
// card - 1080 by 1350, the shape a feed likes - and SHARE sends it anywhere (the system share sheet).

enum Profile {
    /// The gallery photo he picked, if he has.
    static var photo: Int? {
        get { let d = UserDefaults.standard, i = d.object(forKey: "profilePhoto") == nil ? -1 : d.integer(forKey: "profilePhoto"); return i >= 0 && i < Gallery.count ? i : nil }
        set { UserDefaults.standard.set(newValue ?? -1, forKey: "profilePhoto") }
    }
    /// The picture cut square: a portrait keeps its upper part, where his face is.
    static func image() async -> UIImage? {
        var src: UIImage?
        if let i = photo { src = await Gallery.full(i) }
        if src == nil { src = portrait }
        return src.map(square)
    }
    /// Any player's photo, small, for a row of the world leaderboard (-1: they never picked one, so his portrait, as theirs shows it).
    static func face(_ i: Int) async -> UIImage? {
        var src: UIImage?
        if i >= 0 && i < Gallery.count { src = await Gallery.thumb(i) }
        if src == nil { src = portrait }
        return src.map(square)
    }
    private static let portrait: UIImage? = Bundle.main.path(forResource: "bruce_quote", ofType: "jpg").flatMap { UIImage(contentsOfFile: $0) }
    private static func square(_ s: UIImage) -> UIImage {
        guard let cg = s.cgImage else { return s }
        let w = CGFloat(cg.width), h = CGFloat(cg.height), side = min(w, h)
        guard let c = cg.cropping(to: CGRect(x: (w - side) / 2, y: h > w ? (h - side) * 0.28 : 0, width: side, height: side)) else { return s }
        return UIImage(cgImage: c)
    }
}

/// His photo in a gold ring.
struct ProfileBadge: View {
    let image: UIImage?
    var size: CGFloat = 64
    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else { Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(.white.opacity(0.4)) }
        }
        .frame(width: size, height: size).clipShape(Circle())
        .overlay(Circle().stroke(LinearGradient(colors: [.white, gold, accent], startPoint: .top, endPoint: .bottom), lineWidth: max(2, size * 0.035)))
        .shadow(color: gold.opacity(0.5), radius: size * 0.08)
    }
}

/// The card: the city he ran in behind, his photo, the score, how far, the coins, the outfit, his best - and a dare.
struct ShareCard: View {
    let photo: UIImage?, score: String, metres: Int, coins: Int, place: Int, best: String, newBest: Bool, outfit: Outfit
    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [hex(0x24143e), hex(0x0c0818)], startPoint: .top, endPoint: .bottom)
            if let city = CityCards.image(place) {
                Image(uiImage: city).resizable().scaledToFill().frame(width: 360, height: 220).clipped()
                    .overlay(LinearGradient(colors: [.black.opacity(0.15), hex(0x1c1032)], startPoint: .top, endPoint: .bottom))
            }
            VStack(spacing: 0) {
                Text("BRUCE RUN").font(display(30)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.7), radius: 0, x: 2, y: 3).padding(.top, 16)
                Spacer().frame(height: Profile.name == nil ? 64 : 30)          // (with his name under the photo, the photo sits higher)
                ProfileBadge(image: photo, size: 128)
                if let name = Profile.name { Text(name).font(display(24)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 24).padding(.top, 6) }
                Text(T(Theme.all[max(0, min(Theme.all.count - 1, place))].name)).font(.system(size: 12, weight: .black, design: .rounded)).tracking(2)
                    .foregroundStyle(.white.opacity(0.8)).padding(.top, 10)
                if newBest {
                    Text(T("NEW BEST!")).font(display(16)).foregroundStyle(ink).padding(.horizontal, 14).frame(height: 26).background(gold, in: Capsule()).padding(.top, 8)
                }
                Text(score).font(display(60)).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 20)
                    .foregroundStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom)).padding(.top, newBest ? 2 : 8)
                Text(T("DISTANCE")).font(.system(size: 11, weight: .black, design: .rounded)).tracking(4).foregroundStyle(.white.opacity(0.6))      // (`score` is the run's metres now, "399 m")
                HStack(spacing: 16) {
                    if coins >= 0 { Label("\(coins)", systemImage: "circle.circle.fill") }      // (-1: a card of his best, which keeps no coins)
                    if outfit != .none { Label(T(outfit.name), systemImage: outfit.symbol).lineLimit(1).minimumScaleFactor(0.6) }
                }
                .font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(.white).padding(.top, 12).padding(.horizontal, 16)
                Text(best).font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(gold.opacity(0.9)).padding(.top, 6)
                Spacer()
                Text(T("Can you beat me?")).font(display(22)).foregroundStyle(.white)
                Text(Date().formatted(date: .abbreviated, time: .omitted)).font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.5)).padding(.top, 2).padding(.bottom, 16)
            }
        }
        .frame(width: 360, height: 450)
    }
    /// A card of his farthest run, for sharing from the TODAY page.
    @MainActor static func best(_ state: GameState) async -> UIImage? {
        let photo = await Profile.image(), r = Leaderboard.runs(.normal).first
        return render(ShareCard(photo: photo, score: (r?.metres ?? 0).formatted() + " m", metres: r?.metres ?? 0, coins: -1, place: r?.place ?? state.theme,
                                best: state.bestText, newBest: false, outfit: Outfit(rawValue: r?.outfit ?? state.outfit) ?? .none))
    }
    /// The card as a picture, three times over (1080 x 1350).
    @MainActor static func render(_ card: ShareCard) -> UIImage? {
        let r = ImageRenderer(content: card); r.scale = 3; return r.uiImage
    }
}

/// The system share sheet, with the card.
enum Sharer {
    @MainActor static func share(_ image: UIImage) {
        guard let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { return }
        var top = root
        while let p = top.presentedViewController { top = p }
        let vc = UIActivityViewController(activityItems: [image], applicationActivities: nil)      // the card alone: it says "Can you beat me?" itself
        vc.popoverPresentationController?.sourceView = top.view
        vc.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 80, width: 1, height: 1)
        top.present(vc, animated: true)
    }
}
