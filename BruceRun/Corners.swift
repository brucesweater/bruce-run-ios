// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI

// The menu's two top corners (his wish, 2026-10-21). Top left, OPTIONS: sound, language and Battery Saver, moved out of Settings and
// off the menu's bottom row - and, at its foot, his support page and the privacy policy (2026-10-27). Top right: THE MAKER and SPECIAL THANKS (About.swift),
// moved out of Settings.

/// REDUCE FLASHING (OPTIONS; his wish, 2026-10-22, for players who are sensitive to flashing light): no strobing anywhere. The white
/// flash over the screen is a faint glow, the mini games' colour flashes nearly none; the opening's sirens are a steady glow instead of
/// red and blue eight times a second; the Broken Game's tears come twice a second, fainter, with no checkerboard; the Last Run's warning
/// glows instead of pulsing; Bruce shows he cannot be hurt by going see-through instead of blinking; the Thunder outfit's lightning and
/// a wipeout's lightning no longer flicker or light up the roof; the boot screen fades in and out.
enum Calm {
    static var on: Bool = UserDefaults.standard.bool(forKey: "reduceFlashing") { didSet { UserDefaults.standard.set(on, forKey: "reduceFlashing") } }
}

/// The two buttons, one in each top corner of the menu.
struct MenuCorners: View {
    let game: Game
    @ObservedObject var state: GameState
    @State private var about = ["aboutMenu", "aboutPage", "thanksPage"].contains { UserDefaults.standard.bool(forKey: $0) }      // (the last two then open their page from it)
    var body: some View {
        HStack {
            corner("slider.horizontal.3") { game.setOptions(true) }      // (shown from RootView: a new language rebuilds the menu, and would close it from here)
            Spacer()
            corner("person.crop.circle.fill") { about = true }
        }
        .padding(.horizontal, 18).padding(.top, 4)
        .sheet(isPresented: $about) { AboutMenu().presentationDetents([.height(236)]).presentationDragIndicator(.visible).presentationBackground(.ultraThinMaterial).statusBarHidden() }
    }
    private func corner(_ icon: String, _ act: @escaping () -> Void) -> some View {
        Button { Sound.shared.play(.tap); act() } label: {
            Image(systemName: icon).font(.system(size: 17, weight: .bold)).foregroundStyle(.white).frame(width: 44, height: 44).menuGlass(Circle())
        }
        .buttonStyle(Press())
    }
}

/// From the top right: the way to THE MAKER and to SPECIAL THANKS.
private struct AboutMenu: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(icon: "sparkles", title: T("ABOUT")).padding(.horizontal, 22)
            AboutLinks()
        }
        .padding(.top, 26)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// OPTIONS: his profile, sound, language, Battery Saver, the world leaderboard, the moves, and help and privacy.
struct OptionsPage: View {
    let game: Game
    @ObservedObject var state: GameState
    let close: () -> Void
    @State private var shown = false
    var body: some View {
        ZStack {
            AuroraBackground(dim: 0.55)
            VStack(spacing: 0) {
                PageHeader(title: T("OPTIONS")) { close() }
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        ProfileCard(game: game, state: state, leave: close).enter(shown, 0)      // his photo and name (here since 1.1: they were on the page that is now the shop)
                        calm.enter(shown, 0)
                        sound.padding(.horizontal, 16).enter(shown, 0)
                        language.padding(.horizontal, 16).enter(shown, 1)
                        graphics.padding(.horizontal, 16).enter(shown, 2)
                        board.enter(shown, 3)
                        MovesCard().padding(.horizontal, 16).enter(shown, 4)            // the moves he has learnt (from that page too)
                        help.enter(shown, 4)
                    }
                    .padding(.vertical, 10).padding(.bottom, 30)
                }
            }.phoneWidth()
        }
        .onAppear { shown = true }
    }

    private var sound: some View {
        Button { game.toggleSound() } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(state.soundOn ? AnyShapeStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.1)))
                        .shadow(color: state.soundOn ? accent.opacity(0.6) : .clear, radius: 10)
                    Image(systemName: state.soundOn ? "speaker.wave.3.fill" : "speaker.slash.fill").font(.system(size: 22, weight: .bold))
                        .foregroundStyle(state.soundOn ? ink : .white.opacity(0.6)).symbolEffect(.bounce, value: state.soundOn)
                }
                .frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("SOUND")).font(.system(size: 13, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white)
                    Text(state.soundOn ? T("ON") : T("OFF")).font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(state.soundOn ? gold : .white.opacity(0.5))
                }
                Spacer(minLength: 0)
                toggle(state.soundOn)
            }
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.14), lineWidth: 1))
        }
        .buttonStyle(Press())
    }

    private var language: some View {
        GlassCard {
            SectionTitle(icon: "character.bubble.fill", title: T("LANGUAGE"))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(Lang.allCases, id: \.rawValue) { l in
                    let on = state.lang == l.rawValue
                    Button { game.pickLanguage(l.rawValue) } label: {
                        VStack(spacing: 2) {
                            Text(l.flag).font(.system(size: 22))
                            Text(l.name).font(.system(size: 11, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                        }
                        .foregroundStyle(on ? ink : .white).frame(maxWidth: .infinity).frame(height: 56)
                        .background(on ? AnyShapeStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.08)), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(Press())
                }
            }
        }
    }

    // Reduce Flashing (Calm)
    @State private var calmOn = Calm.on
    private var calm: some View {
        Button { calmOn.toggle(); Calm.on = calmOn; Sound.shared.play(.tap) } label: {
            HStack(spacing: 12) {
                Image(systemName: "eye.trianglebadge.exclamationmark.fill").font(.system(size: 22, weight: .bold)).foregroundStyle(calmOn ? Color(red: 0.4, green: 1, blue: 0.5) : gold).frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("REDUCE FLASHING")).font(.system(size: 13, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white)
                    Text(T("No flashes or flickering light: for players sensitive to flashing (photosensitive epilepsy).")).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                toggle(calmOn)
            }
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.14), lineWidth: 1))
        }
        .buttonStyle(Press()).padding(.horizontal, 16)
    }

    // GRAPHICS: Auto, High, Balanced, Battery saver - as on the website (Battery Saver was a switch of its own here until 2026-12-07)
    private var graphics: some View {
        GlassCard {
            SectionTitle(icon: "sparkles.tv.fill", title: T("GRAPHICS"))
            HStack(spacing: 8) {
                ForEach(Graphics.allCases, id: \.rawValue) { g in
                    let on = state.graphics == g
                    Button { game.setGraphics(g) } label: {
                        Text(T(g.name)).font(.system(size: 12, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(on ? ink : .white).padding(.horizontal, 4).frame(maxWidth: .infinity).frame(height: 44)
                            .background(on ? AnyShapeStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Color.white.opacity(0.08)), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(Press())
                }
            }
            Text(T(state.graphics.about)).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
        }
    }

    // The world leaderboard: on it or not (taking himself off deletes his record)
    @State private var onBoard = WorldBoard.shared
    @State private var confirmOff = false
    @State private var offFailed = false
    private var board: some View {
        Button { if onBoard { confirmOff = true } else { WorldBoard.rejoin(); onBoard = true; Sound.shared.play(.tap) } } label: {
            HStack(spacing: 12) {
                Image(systemName: "globe.americas.fill").font(.system(size: 22, weight: .bold)).foregroundStyle(gold).frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("WORLD LEADERBOARD")).font(.system(size: 13, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white)
                    Text(T("Show my name and best runs to everyone (saved in iCloud). Turn off to delete them.")).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                toggle(onBoard)
            }
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.14), lineWidth: 1))
        }
        .buttonStyle(Press()).padding(.horizontal, 16)
        .alert(T("Delete your leaderboard entry?"), isPresented: $confirmOff) {
            Button(T("Delete"), role: .destructive) { onBoard = false; Task { let ok = await WorldBoard.deleteMe(); if !ok { offFailed = true } } }
            Button(T("Cancel"), role: .cancel) {}
        } message: { Text(T("Your name and best runs are taken off the world leaderboard and deleted from iCloud. You can join again any time.")) }
        .alert(T("Not deleted yet"), isPresented: $offFailed) { Button(T("OK"), role: .cancel) {} } message: { Text(T("There was no connection. You are off the leaderboard on this phone; try again when you are online.")) }
    }

    // HELP & PRIVACY: his support page (how to reach him) and the privacy policy, both on the web (Maker.support, Maker.privacy) -
    // Apple asks that the privacy policy be easy to find inside the app, and that players can get in touch.
    @Environment(\.openURL) private var openURL
    private var help: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(icon: "questionmark.circle.fill", title: T("HELP & PRIVACY")).padding(.horizontal, 6)
            link("lifepreserver.fill", T("SUPPORT"), T("Questions, problems or ideas: write to me."), Maker.support)
            link("hand.raised.fill", T("PRIVACY POLICY"), T("What the game keeps, and how to delete it."), Maker.privacy)
        }
        .padding(.horizontal, 16)
    }
    private func link(_ icon: String, _ title: String, _ line: String, _ url: URL) -> some View {
        Button { Sound.shared.play(.tap); openURL(url) } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 20, weight: .bold)).foregroundStyle(gold).frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white)
                    Text(line).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right.square").font(.system(size: 16, weight: .bold)).foregroundStyle(.white.opacity(0.6))
            }
            .padding(14)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.14), lineWidth: 1))
        }
        .buttonStyle(Press())
    }

    private func toggle(_ on: Bool) -> some View {
        Capsule().fill(on ? Color(red: 0.3, green: 0.85, blue: 0.45) : Color.white.opacity(0.2)).frame(width: 50, height: 30)
            .overlay(alignment: on ? .trailing : .leading) { Circle().fill(.white).frame(width: 24, height: 24).padding(3).shadow(radius: 2) }
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: on)
    }
}

