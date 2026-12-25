// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// Two pages, from the button at the top right of the menu (his wish, 2026-10-19; moved out of Settings 2026-10-21). THE MAKER: him in
// his own words and his quote, his Instagram, and his other apps - Bruce Speech, Pocket Court and Knotbloom - each with its icon, a line about it
// and the way to it on the App Store, so his apps send players to each other. SPECIAL THANKS: Carlos, for the inspiration; the
// player; and the credits for everything the game borrows.

enum Maker {
    struct App: Identifiable { let id: String, name: String, icon: String, blurb: String, url: URL }
    static let apps: [App] = [
        App(id: "brucespeech", name: "Bruce Speech", icon: "promo_brucespeech", blurb: "A speech and debate coach in your pocket: every event, its timers and prompts, and your practice kept - in three languages.",
            url: URL(string: "https://apps.apple.com/us/app/bruce-speech/id6809584775")!),
        App(id: "pocketcourt", name: "Pocket Court", icon: "promo_pocketcourt", blurb: "Tilt your phone to roll the ball into the hoop. Six courts, one more try every time.",
            url: URL(string: "https://apps.apple.com/us/app/pocket-court/id6796332115")!),
        App(id: "knotbloom", name: "Knotbloom", icon: "promo_knotbloom", blurb: "Drag the dots until no threads cross, and the knot blooms into a picture. A calm puzzle in eight art styles.",
            url: URL(string: "https://apps.apple.com/us/app/knotbloom/id6832156715")!),      // (live since 2026-11-15; added 2026-11-21, his wish)
    ]
    /// His Instagram.
    static let instagram = (handle: "brucesweater", url: URL(string: "https://www.instagram.com/brucesweater/")!)
    /// His support page and the game's privacy policy, on his Notion site (2026-10-27; OPTIONS links to both, and so does the App Store).
    static let support = URL(string: "https://onyx-payment-888.notion.site/Bruce-Run-Support-407b68ad1a0f819c99b2ea65e365cd4b")!
    static let privacy = URL(string: "https://onyx-payment-888.notion.site/Bruce-Run-Privacy-Policy-407b68ad1a0f81338aefdccf8c0f4f49")!
    /// In his words (2026-10-21), and his quote.
    static let hello = "Good morning, this is Bruce. You all know I am the most handsome, smart, kind, nice, beautiful, strong person in the world. Anyway, enjoy the game! Check out the photos of my life, and run with Bruce together!"
    static let quote = "If handsome were a crime, Bruce would be in jail forever."      // (as the opening has it)
    static func image(_ name: String) -> UIImage? { Bundle.main.path(forResource: name, ofType: "png").flatMap { UIImage(contentsOfFile: $0) } }
    static let portrait: UIImage? = Bundle.main.path(forResource: "bruce_quote", ofType: "jpg").flatMap { UIImage(contentsOfFile: $0) }
}

/// THE MAKER: who made the game, and his other apps.
struct AboutPage: View {
    let close: () -> Void
    @Environment(\.openURL) private var openURL
    var body: some View {
        ZStack {
            AuroraBackground(dim: 0.55)
            VStack(spacing: 0) {
                PageHeader(title: T("THE MAKER")) { close() }
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        VStack(spacing: 8) {
                            ProfileBadge(image: Maker.portrait, size: 132)
                            Text("BRUCE GAO").font(display(40)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom)).shadow(color: gold.opacity(0.5), radius: 10)
                            Text(T("Maker of Bruce Run")).font(.system(size: 13, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white.opacity(0.75))
                        }
                        .padding(.top, 6)
                        Text(T(Maker.hello))
                            .font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.9)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                            .padding(16).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18)).padding(.horizontal, 16)
                        quote
                        instagram
                        HStack { SectionTitle(icon: "square.stack.3d.up.fill", title: T("MY OTHER APPS")); Spacer() }.padding(.horizontal, 22).padding(.top, 6)
                        ForEach(Maker.apps) { app in appCard(app) }
                        Text(T("Thank you for playing!")).font(display(22)).foregroundStyle(gold).padding(.vertical, 20)
                    }
                    .padding(.bottom, 30)
                }
            }.phoneWidth()
        }
    }
    /// His quote, signed.
    private var quote: some View {
        VStack(spacing: 10) {
            Image(systemName: "quote.opening").font(.system(size: 22, weight: .black)).foregroundStyle(gold)
            Text(T(Maker.quote)).font(display(24)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).shadow(color: gold.opacity(0.4), radius: 8)
            Text("- Bruce Gao").font(.system(size: 14, weight: .black, design: .rounded)).tracking(1).foregroundStyle(.white.opacity(0.8)).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(18).background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
        .overlay(LegendBorder(colors: Outfit.mythicColors, width: 2))
        .padding(.horizontal, 16)
    }
    /// Follow him on Instagram.
    private var instagram: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "camera.fill").font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(LinearGradient(colors: [hex(0xffc04a), hex(0xff4a6a), hex(0xb03ad8)], startPoint: .bottomLeading, endPoint: .topTrailing), in: RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.4), radius: 6)
            VStack(alignment: .leading, spacing: 6) {
                Text("@" + Maker.instagram.handle).font(display(22)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                Text(T("Follow me for my life, my photos and what comes next.")).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
                Button { openURL(Maker.instagram.url) } label: {
                    Label(T("FOLLOW ON INSTAGRAM"), systemImage: "person.badge.plus").font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(.white)
                        .padding(.horizontal, 12).frame(height: 32).background(LinearGradient(colors: [hex(0xff4a6a), hex(0xb03ad8)], startPoint: .leading, endPoint: .trailing), in: Capsule())
                }
                .buttonStyle(Press()).padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(14).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(hex(0xff4a6a).opacity(0.45), lineWidth: 1))
        .padding(.horizontal, 16)
    }
    private func appCard(_ app: Maker.App) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Group { if let img = Maker.image(app.icon) { Image(uiImage: img).resizable() } else { Color.white.opacity(0.1) } }
                .frame(width: 72, height: 72).clipShape(RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.2), lineWidth: 1))
                .shadow(color: .black.opacity(0.4), radius: 6)
            VStack(alignment: .leading, spacing: 6) {
                Text(app.name).font(display(22)).foregroundStyle(.white)
                Text(T(app.blurb)).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
                Button { openURL(app.url) } label: {
                    Label(T("GET IT ON THE APP STORE"), systemImage: "arrow.up.forward.app.fill").font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(ink)
                        .padding(.horizontal, 12).frame(height: 32).background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
                }
                .buttonStyle(Press()).padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(14).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(gold.opacity(0.35), lineWidth: 1))
        .padding(.horizontal, 16)
    }
}

/// SPECIAL THANKS: Carlos, the player, and the credits.
struct ThanksPage: View {
    let close: () -> Void
    var body: some View {
        ZStack {
            AuroraBackground(dim: 0.55)
            VStack(spacing: 0) {
                PageHeader(title: T("SPECIAL THANKS")) { close() }
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        thanks(icon: "heart.fill", iconColor: hex(0xff6fae), name: T("THANK YOU"), line: T("For playing every run.")) { RoundedRectangle(cornerRadius: 24).stroke(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), lineWidth: 2.5) }      // the player first (his wish, 2026-10-22)
                        thanks(icon: "sparkles", iconColor: gold, name: "CARLOS GARCIA", line: T("For the inspiration")) { LegendBorder(colors: Outfit.mythicColors, width: 3) }      // then Carlos, as big, in a rainbow
                        VStack(alignment: .leading, spacing: 9) {
                            SectionTitle(icon: "heart.text.square.fill", title: T("CREDITS"))
                            ForEach(Models.credits.indices, id: \.self) { i in
                                let c = Models.credits[i]
                                Text("“\(c.title)” by \(c.author) · \(c.license)\(c.changed ? " · modified" : "")\n\(c.url)")
                                    .font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.75))
                            }
                            Text("Skies, props and plants: Poly Haven (CC0) · Surfaces: ambientCG (CC0)").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.6))
                            Text("The Great Wave off Kanagawa: Katsushika Hokusai, c. 1831 (public domain) · Autumn Evening in the Mountains: Wang Wei (8th century)")
                                .font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.6))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(16).background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18)).padding(.horizontal, 16)
                    }
                    .padding(.vertical, 10).padding(.bottom, 30)
                }
            }.phoneWidth()
        }
    }
}

extension ThanksPage {
    /// A big card of thanks: an icon, a name in large letters, what for, and its outline.
    func thanks<Edge: View>(icon: String, iconColor: Color, name: String, line: String, @ViewBuilder edge: () -> Edge) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 30, weight: .bold)).foregroundStyle(iconColor)
            Text(name).font(display(42)).foregroundStyle(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom)).shadow(color: gold.opacity(0.6), radius: 12)
                .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 14)
            Text(line).font(.system(size: 15, weight: .black, design: .rounded)).tracking(1).foregroundStyle(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity).padding(.vertical, 24)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 24))
        .overlay(edge())
        .padding(.horizontal, 16)
    }
}

/// The way to the two pages (the menu's top right: Corners.swift).
struct AboutLinks: View {
    @State private var about = UserDefaults.standard.bool(forKey: "aboutPage")      // (`-aboutPage YES`, `-thanksPage YES`: open straight away, for testing)
    @State private var thanks = UserDefaults.standard.bool(forKey: "thanksPage")
    var body: some View {
        VStack(spacing: 10) {
            row("person.crop.square.fill", T("THE MAKER"), T("Bruce, and his other apps")) { about = true }
            row("heart.text.square.fill", T("SPECIAL THANKS"), T("You, Carlos Garcia and the credits")) { thanks = true }
        }
        .padding(.horizontal, 16)
        .fullScreenCover(isPresented: $about) { AboutPage { about = false }.statusBarHidden() }      // (a cover does not take the game's hidden status bar with it)
        .fullScreenCover(isPresented: $thanks) { ThanksPage { thanks = false }.statusBarHidden() }
    }
    private func row(_ icon: String, _ title: String, _ sub: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 20, weight: .bold)).foregroundStyle(ink).frame(width: 42, height: 42).background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14, weight: .black, design: .rounded)).tracking(1).foregroundStyle(.white)
                    Text(sub).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.65))
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .black)).foregroundStyle(.white.opacity(0.5))
            }
            .padding(12).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(Press())
    }
}
