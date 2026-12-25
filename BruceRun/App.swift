// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI
import SceneKit

@main
struct BruceRunApp: App {
    @StateObject private var holder = GameHolder()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(game: holder.game, state: holder.game.state)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .preferredColorScheme(.dark)
                .onChange(of: scenePhase) { _, p in if p != .active { holder.game.setPaused(true) } else { holder.game.leaveLentCity() } }
                .onOpenURL { holder.game.open($0) }                          // brucerun://week, from the App Store's in-app event card (Weekly.swift)
        }
    }
}

final class GameHolder: ObservableObject {
    let game: Game
    init() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "migrationTest") { GameHolder.seedOldSave() }      // `-migrationTest YES`: a save from before the cities and outfits were renumbered
        #endif
        game = Game()
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "migrationTest") {
            let d = UserDefaults.standard
            NSLog("BR migration: cities %@ theme %d seen %@ coins %d outfits %@ outfit %d (expected cities [3, 6, 7, 12, 13] theme 0 seen [7] coins 4700 outfits [4, 12] outfit 0 - Beijing owned so the Ink Mountains too, Glass World so Cairo)",
                  "\(Shop.cities.sorted())", Theme.index, "\(d.array(forKey: "rec.cities") as? [Int] ?? [])", Shop.coins, "\(Shop.outfits.sorted())", Shop.outfit)
        }
        #endif
    }
    #if DEBUG
    /// Before Seoul and Dezhou went (city numbering 1) and before the Ninja, Phoenix and Pirate went: Dezhou picked, the Phoenix on.
    private static func seedOldSave() {
        let d = UserDefaults.standard
        d.set(1, forKey: "cityNumbering"); d.set([3, 7, 8, 9, 15], forKey: "ownedCities"); d.set(8, forKey: "theme"); d.set([7, 9], forKey: "rec.cities"); d.set(100, forKey: "coins")
        d.removeObject(forKey: "outfitNumbering"); d.set([4, 5, 13, 14, 15], forKey: "ownedOutfits"); d.set(13, forKey: "outfit"); d.removeObject(forKey: "coinsUnlimited"); d.removeObject(forKey: "cityPairs")
    }
    #endif
}

// MARK: - The 3D view and its touch handling

/// Swipes steer; a tap is a jump. Every finger is followed on its own, so both thumbs can play at once, and a swipe fires the moment
/// the finger has travelled a short way - no need to lift it. A second move can be chained without lifting, but only by a clear
/// change of direction: a thumb swiping up sweeps an arc, and the tail of that arc must never read as a swipe to the side.
/// Arrow keys / WASD / space work too (handy in the Simulator).
final class TouchView: SCNView {
    weak var game: Game?
    private struct Track { var anchor: CGPoint; var last: CGPoint; var fired: CGVector?; var moved = false, spinning = false, onHero = false, dancing = false, tricked = false, paged = false; var start: CGPoint = .zero; var petting = false, stroked: CGFloat = 0, serial = 0 }
    private var serials = 0                                                 // every touch that comes down has its own number: a hold's timer answers only for the touch that started it (quick taps reuse the touch object)
    private var lastTap: (time: TimeInterval, at: CGPoint) = (0, .zero)
    private var tracks: [ObjectIdentifier: Track] = [:]
    /// Points of travel for the first swipe of a touch, for one chained on at right angles, and for one chained straight back the other way.
    private static let first: CGFloat = 12, turn: CGFloat = 30, back: CGFloat = 48

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self), id = ObjectIdentifier(t)
            serials += 1; let mine = serials
            tracks[id] = Track(anchor: p, last: p, onHero: game.map { $0.isMenu && !$0.isSettings && !$0.isCloseUp && onHero(p, $0) } ?? false, start: p, serial: mine)
            if let g = game, g.isTalk, let on = part(at: p, g), on == .hair || on == .face { tracks[id]?.petting = true }      // the play with him: a finger down on his head may be stroking it
            if tracks[id]?.onHero == true {                                 // a finger held still on him: he dances until it lets go
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
                    guard let self, var k = self.tracks[id], k.serial == mine, !k.moved, let g = self.game else { return }
                    k.dancing = true; self.tracks[id] = k; g.dance(true)
                }
            }
        }
    }
    /// Is a point on him - his face, or his body down to his feet?
    private func onHero(_ p: CGPoint, _ g: Game) -> Bool {
        let f = projectPoint(g.facePoint), feet = projectPoint(g.feetPoint)
        if hypot(CGFloat(f.x) - p.x, CGFloat(f.y) - p.y) < 64 { return true }
        return p.y > CGFloat(f.y) - 60 && p.y < CGFloat(feet.y) + 20 && abs(p.x - CGFloat(f.x + (feet.x - f.x) * Float((p.y - CGFloat(f.y)) / max(1, CGFloat(feet.y - f.y))))) < 80
    }
    /// The play with him (Talk.swift): the part of him a point is on, measured down him from the top of his head to his feet.
    private func part(at p: CGPoint, _ g: Game) -> Talk.Part? {
        let top = projectPoint(g.topPoint), feet = projectPoint(g.feetPoint), h = CGFloat(feet.y - top.y)
        guard h > 60 else { return nil }
        return Talk.part(v: (p.y - CGFloat(top.y)) / h, dx: abs(p.x - CGFloat(top.x + (feet.x - top.x) * Float(min(1, max(0, (p.y - CGFloat(top.y)) / h))))) / h)
    }
    // the phone shaken on the menu (it is first responder already, for the keyboard)
    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) { if motion == .motionShake { game?.shook() } }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let g = game else { return }
        for t in touches {
            let id = ObjectIdentifier(t)
            guard var k = tracks[id] else { continue }
            if g.isCloseUp {                                                // close-up: dragging turns him round
                let p = t.location(in: self)
                g.turnCloseUp(by: Float(p.x - k.last.x)); k.last = p
                if abs(p.x - k.anchor.x) > 8 { k.moved = true }
                tracks[id] = k; continue
            }
            if k.dancing { continue }
            if k.petting, g.isTalk {                                        // the play with him: a finger moving on his head strokes his hair (it neither turns him nor flips him)
                let p = t.location(in: self)
                k.stroked += hypot(p.x - k.last.x, p.y - k.last.y); k.last = p
                if k.stroked > 14 { k.moved = true }
                if k.stroked > 90 { k.stroked = 14; g.pet() }
                tracks[id] = k; continue
            }
            if g.isMenu && !g.isSettings, k.onHero, !k.tricked {             // the menu: a swipe down on him - a backflip
                let p = t.location(in: self)
                if p.y - k.start.y > 40, p.y - k.start.y > abs(p.x - k.start.x) * 1.5 { k.tricked = true;      // (measured from where the finger came down: the swipe below moves its anchor)
                    k.moved = true; tracks[id] = k; g.menuTrick(); continue }
            }
            if g.isMenu && !g.isSettings, !k.onHero, !k.spinning {          // the menu: a sideways swipe off him turns the page - to the talk with him, and back (1.1; on him it turns him round, as before)
                let p = t.location(in: self), dx = p.x - k.start.x, dy = p.y - k.start.y
                if !k.paged, abs(dx) > 64, abs(dx) > abs(dy) * 1.5 { k.paged = true; k.moved = true; tracks[id] = k; g.setTalk(!g.isTalk); continue }
                if k.paged || (abs(dx) > 14 && abs(dx) > abs(dy) * 1.2) { k.moved = true; k.last = p; tracks[id] = k; continue }      // (sideways off him: never a swipe of the run's)
            }
            if g.isMenu && !g.isSettings, k.onHero || k.spinning {          // the menu: dragging him sideways turns him right round
                let p = t.location(in: self)
                if k.spinning || (abs(p.x - k.anchor.x) > 10 && abs(p.x - k.anchor.x) > abs(p.y - k.anchor.y) * 1.2) {
                    g.spinHero(by: Float(p.x - k.last.x)); k.last = p; k.spinning = true; k.moved = true; tracks[id] = k; continue
                }
            }
            let running = g.isRunning
            for c in event?.coalescedTouches(for: t) ?? [t] {               // every sample the screen took, not just one a frame
                let p = c.location(in: self), step = CGVector(dx: p.x - k.last.x, dy: p.y - k.last.y)
                k.last = p
                var need = running ? TouchView.first : 26
                if let d = k.fired {
                    // Still the same swipe while the finger keeps travelling roughly the way it fired: the anchor goes with it, sideways drift and all.
                    let along = step.dx * d.dx + step.dy * d.dy, across = abs(step.dx * d.dy) + abs(step.dy * d.dx)
                    if along >= 0 && (along >= across * 0.7 || across < 1.5) { k.anchor = p; continue }
                    let dx = p.x - k.anchor.x, dy = p.y - k.anchor.y
                    let reversed = (dx * d.dx + dy * d.dy) < 0 && abs(dx * d.dx + dy * d.dy) > abs(dx * d.dy) + abs(dy * d.dx)
                    need = reversed ? TouchView.back : TouchView.turn
                    if !reversed && max(abs(dx), abs(dy)) < 2.2 * min(abs(dx), abs(dy)) { continue }       // a diagonal wobble is not a new swipe
                }
                let dx = p.x - k.anchor.x, dy = p.y - k.anchor.y
                if max(abs(dx), abs(dy)) > need {
                    let sideways = abs(dx) > abs(dy)
                    g.swipe(sideways ? (dx > 0 ? .right : .left) : (dy > 0 ? .down : .up))
                    k.fired = sideways ? CGVector(dx: dx > 0 ? 1 : -1, dy: 0) : CGVector(dx: 0, dy: dy > 0 ? 1 : -1)
                    k.anchor = p; k.moved = true
                }
            }
            tracks[id] = k
        }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let k = tracks.removeValue(forKey: ObjectIdentifier(t)), let g = game else { continue }
            if k.dancing { g.dance(false); continue }
            if k.spinning { g.releaseSpin(); continue }
            guard !k.moved else { continue }
            let p = t.location(in: self)
            if g.isCloseUp { g.setCloseUp(false) }
            else if g.isTalk { if let on = part(at: p, g) { g.touch(on) } }      // the play with him: a tap on a part of him
            else if g.isMenu, !g.isSettings {                               // a tap on him: he reacts; a double tap on his face opens the close-up
                let f = projectPoint(g.facePoint), feet = projectPoint(g.feetPoint), now = t.timestamp
                let onFace = hypot(CGFloat(f.x) - p.x, CGFloat(f.y) - p.y) < 64
                let onBody = p.y > CGFloat(f.y) - 60 && p.y < CGFloat(feet.y) + 20 && abs(p.x - CGFloat(f.x + (feet.x - f.x) * Float((p.y - CGFloat(f.y)) / max(1, CGFloat(feet.y - f.y))))) < 80
                #if DEBUG
                NSLog("BR tap at %.0f,%.0f: face %.0f,%.0f feet %.0f,%.0f -> face %d body %d", p.x, p.y, f.x, f.y, feet.x, feet.y, onFace ? 1 : 0, onBody ? 1 : 0)
                #endif
                if onFace, now - lastTap.time < 0.35, hypot(p.x - lastTap.at.x, p.y - lastTap.at.y) < 50 { g.setCloseUp(true); lastTap = (0, .zero) }
                else if onFace || onBody { g.poke(face: onFace); lastTap = (now, p) }
            } else { g.tap() }
        }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { for t in touches { if tracks[ObjectIdentifier(t)]?.dancing == true { game?.dance(false) }; tracks[ObjectIdentifier(t)] = nil } }

    override var canBecomeFirstResponder: Bool { true }
    override func didMoveToWindow() { super.didMoveToWindow(); becomeFirstResponder(); game?.fitToHeat() }      // UIKit sets the drawing scale on joining a window: set ours again
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var used = false
        for p in presses {
            guard let key = p.key else { continue }
            switch key.keyCode {
            case .keyboardUpArrow, .keyboardW, .keyboardSpacebar: game?.swipe(.up); used = true
            case .keyboardDownArrow, .keyboardS: game?.swipe(.down); used = true
            case .keyboardLeftArrow, .keyboardA: game?.swipe(.left); used = true
            case .keyboardRightArrow, .keyboardD: game?.swipe(.right); used = true
            case .keyboardReturnOrEnter: game?.start(); used = true
            default: break
            }
        }
        if !used { super.pressesBegan(presses, with: event) }
    }
}

struct GameView: UIViewRepresentable {
    let game: Game
    func makeUIView(context: Context) -> TouchView {
        let v = TouchView(frame: .zero, options: nil)
        v.scene = game.scene; v.delegate = game; v.game = game
        v.isPlaying = true; v.rendersContinuously = true; v.preferredFramesPerSecond = 60      // 120 on ProMotion screens doubled the work and warmed his phone
        v.antialiasingMode = .none; v.backgroundColor = .black            // (never changed after this: fitToHeat)
        v.isMultipleTouchEnabled = true
        game.view = v
        DispatchQueue.main.async { game.fitToHeat(); game.prepareShop() }     // after this view update: changing the published state inside one is not allowed
        Art.warmPhotos { [weak v] mats in v?.prepare(mats, completionHandler: nil) }        // his photos made and loaded up front, off the main thread, so the first sight of each one does not cost a frame
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { Voice.warm() }      // his recorded lines too (once the menu has settled): read on a background thread, so opening the play with him never waits for them
        return v
    }
    func updateUIView(_ v: TouchView, context: Context) {}
}

// MARK: - Screens

let accent = Color(red: 1, green: 0.54, blue: 0.16)
let gold = Color(red: 1, green: 0.82, blue: 0.25)
let ink = Color(red: 0.12, green: 0.07, blue: 0.02)
func display(_ size: CGFloat) -> Font { .system(size: size, weight: .black, design: .rounded).italic() }
func hex(_ v: UInt32) -> Color { Color(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255) }

struct RootView: View {
    let game: Game
    @ObservedObject var state: GameState

    var body: some View {
        ZStack {
            GameView(game: game).ignoresSafeArea()
            if let paper = Art.paperGrain(state.place) {                      // the Great Wave and the ink mountains: the whole picture on paper
                Image(uiImage: paper).resizable(resizingMode: .tile).blendMode(.multiply).opacity(0.35).ignoresSafeArea().allowsHitTesting(false)
            }
            if state.place == Place.thermal.rawValue && !state.closeUp && !UserDefaults.standard.bool(forKey: "noUI") { ThermalHUD(playing: state.phase == .playing || state.phase == .starting).transition(.opacity) }      // Thermal City: the heat camera's viewfinder
            if state.place == Place.comic.rawValue && !UserDefaults.standard.bool(forKey: "noUI") { ComicPanel(phase: state.phase, reason: state.reason).transition(.opacity) }      // Comic Pop City: the screen a panel of the comic
            if !UserDefaults.standard.bool(forKey: "noUI") { Group {                  // `-noUI YES` (testing): the picture alone, for the city postcards
                if state.phase == .intro && !state.logo { Letterbox(caption: state.caption).transition(.opacity) }
                if state.phase == .intro && state.card { NameCard().transition(.opacity) }
                if state.phase == .intro && state.quote { QuoteCard(hold: state.quoteHold).transition(.opacity) }
                if state.logo && !state.closeUp && !state.talk && !state.settings && !state.gallery && !state.achievements && !state.leaderboard && !state.miniGames && !state.daily && (state.phase == .intro || state.phase == .menu) { LogoView(quiet: state.bubble != nil && state.phase == .menu).transition(.opacity) }
                if state.phase == .menu && !state.closeUp {                  // darken the bottom of the screen behind the menu buttons
                    VStack(spacing: 0) { Spacer(); LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom).frame(height: 470) }
                        .ignoresSafeArea().allowsHitTesting(false).transition(.opacity)
                }
                if state.phase == .menu && !state.closeUp && !state.talk && !state.settings && !state.gallery && !state.achievements && !state.daily && !state.leaderboard && !state.miniGames { MenuView(game: game, state: state).transition(.move(edge: .bottom).combined(with: .opacity)) }
                if state.phase == .menu && state.settings { SettingsView(game: game, state: state).transition(.opacity) }
                if state.phase == .menu && state.gallery { GalleryPage(game: game, state: state).transition(.opacity) }
                if state.phase == .menu && state.achievements { AchievementsView(game: game, state: state).transition(.opacity) }
                if state.phase == .menu && state.daily { DailyView(game: game, state: state).transition(.opacity) }
                if state.phase == .menu && state.leaderboard { LeaderboardView(game: game, state: state).transition(.opacity) }
                if state.phase == .menu && state.miniGames { MiniGamesPage(game: game, state: state).transition(.opacity) }      // the three small games
                if state.phase == .menu && state.practicePick { PracticePicker(game: game, state: state).transition(.opacity).zIndex(4) }      // PRACTICE: which city, how fast
                if state.phase == .menu && state.onboarding { OnboardingView(game: game, state: state).transition(.opacity).zIndex(5) }
                if state.phase == .menu && state.namePrompt && !state.onboarding { NamePrompt(game: game).transition(.opacity).zIndex(6) }      // his name, for the world leaderboard
                if state.phase == .menu && state.welcome && !state.namePrompt && !state.onboarding { WelcomePopup(game: game, state: state).transition(.opacity).zIndex(6) }      // the welcome week's gift
                if state.phase == .menu && state.closeUp { CloseUpView(name: "BRUCE").transition(.opacity) }
                if state.phase == .menu && state.talk && !state.settings && !state.gallery && !state.achievements && !state.daily && !state.leaderboard && !state.miniGames { TalkView(game: game, state: state).transition(.move(edge: .trailing).combined(with: .opacity)) }      // the talk with him (Talk.swift)
                if state.phase == .menu, !state.settings, !state.gallery, !state.achievements, !state.daily, !state.leaderboard, !state.miniGames, let b = state.bubble { SpeechBubble(text: b, at: state.bubbleAt).transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity)).id(b) }
                if state.phase == .starting || state.phase == .playing || state.phase == .dying {
                    if state.lastRun != nil { LastRunHUD(game: game, state: state).transition(.opacity) }      // the Last Run's own screen
                    else { HUDView(game: game, state: state).transition(.opacity) }
                }
                if state.phase == .over { GameOverView(game: game, state: state).transition(.opacity) }
                if state.glitch > 0.05 && (state.phase == .playing || state.phase == .dying) { GlitchOverlay(level: state.glitch).allowsHitTesting(false) }      // Broken Game: the screen itself tearing
                RebootOverlay(count: state.reboot).allowsHitTesting(false)
                if state.paused { PauseView(game: game) }
                if state.countdown != 0 { CountdownView(n: state.countdown).allowsHitTesting(false) }      // 3-2-1 after a pause
            }
            .id(state.lang) }                                               // a new language redraws every screen
            FlashView(trigger: state.flash)
            DoorLight(on: state.doorCover)
            if let fx = state.switchFX { SwitchFX(show: fx).id(fx.start) }      // a paired city turning into its other half: over everything
            if state.lastRunEnd { LastRunFinale(game: game, state: state).transition(.opacity).zIndex(30) }      // the end of the world, his video, the last line: over everything
            if let t = state.toast {                                        // "+200 coins for sharing!"
                VStack {
                    Label(t, systemImage: "circle.circle.fill").font(.system(size: 16, weight: .black, design: .rounded)).foregroundStyle(ink)
                        .padding(.horizontal, 18).frame(height: 44).background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
                        .shadow(color: .black.opacity(0.4), radius: 10).padding(.top, 104)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity)).allowsHitTesting(false)
            }
        }
        .fullScreenCover(isPresented: $state.options) { OptionsPage(game: game, state: state) { game.setOptions(false) }.statusBarHidden() }      // OPTIONS (Corners.swift), out here so that a new language does not close it
        .animation(.easeOut(duration: 0.35), value: state.phase)
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: state.toast)
        .animation(.easeOut(duration: 0.2), value: state.paused)
        .animation(.easeOut(duration: 0.3), value: state.closeUp)
        .animation(.easeOut(duration: 0.3), value: state.talk)
        .animation(.easeOut(duration: 0.3), value: state.settings)
        .animation(.easeOut(duration: 0.3), value: state.gallery)
        .animation(.easeOut(duration: 0.3), value: state.achievements)
        .defersSystemGestures(on: .all)                                     // a swipe that starts at the edge of the screen belongs to the game first
        .onChange(of: state.phase) { _, p in if p == .menu { game.takeWeekLink() } }      // a brucerun://week link that came during the opening or a run
    }
}

/// Thermal City is seen through a heat camera, so the screen is its viewfinder: marks at the corners, a cross at the centre, the scale
/// of heat down the right side; and, while he runs, REC blinking and the hottest reading in the picture - him, 37.0°C.
struct ThermalHUD: View {
    let playing: Bool
    @State private var blink = false
    private static let scale = [0xffffff, 0xfff7b3, 0xffc71a, 0xfc730a, 0xd9294d, 0x7a088c, 0x1f0552, 0x000008].map(hex)
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height, top = max(geo.safeAreaInsets.top, 44) + 2, bottom = h - max(geo.safeAreaInsets.bottom, 20) - 4, m: CGFloat = 12, l: CGFloat = 22
            ZStack {
                Path { p in
                    for (x, y, dx, dy) in [(m, top, 1.0, 1.0), (w - m, top, -1.0, 1.0), (m, bottom, 1.0, -1.0), (w - m, bottom, -1.0, -1.0)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
                        p.move(to: CGPoint(x: x, y: y + dy * l)); p.addLine(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x + dx * l, y: y))
                    }
                    let c = CGPoint(x: w / 2, y: h * 0.4)
                    for (dx, dy) in [(1.0, 0.0), (-1.0, 0.0), (0.0, 1.0), (0.0, -1.0)] as [(CGFloat, CGFloat)] { p.move(to: CGPoint(x: c.x + dx * 6, y: c.y + dy * 6)); p.addLine(to: CGPoint(x: c.x + dx * 16, y: c.y + dy * 16)) }
                }
                .stroke(Color.white.opacity(0.65), lineWidth: 1.5)
                VStack(spacing: 3) {
                    Text("38°")
                    LinearGradient(colors: ThermalHUD.scale, startPoint: .top, endPoint: .bottom).frame(width: 6, height: h * 0.24).overlay(Rectangle().stroke(Color.white.opacity(0.6), lineWidth: 0.8))
                    Text("-4°")
                }
                .font(.system(size: 9, weight: .semibold, design: .monospaced)).foregroundStyle(.white.opacity(0.75))
                .position(x: w - 20, y: h * 0.5)
                if playing {
                    HStack(spacing: 5) {
                        Circle().fill(Color.red).frame(width: 7, height: 7).opacity(blink ? 1 : 0.15)
                        Text("REC   IR 7–14 µm   MAX 37.0°C")
                    }
                    .font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.white.opacity(0.72))
                    .position(x: w / 2, y: bottom - 12)
                }
            }
        }
        .ignoresSafeArea().allowsHitTesting(false)
        .onAppear { withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) { blink = true } }
    }
}

/// Comic Pop City: the screen is a panel of the comic - a white gutter round it, inked; a caption box as a run begins (MEANWHILE,
/// ON THE ROOFTOPS...); and when he crashes, the sound of it, lettered big across the panel.
struct ComicPanel: View {
    let phase: Phase, reason: String
    @State private var caption = false
    /// The sound effect for what hit him (Art.comicCut has them lettered).
    private var crash: String {
        let r = reason.uppercased()
        if r.contains("BOOM") || r.contains("BOMB") { return "boom" }
        if r.contains("POW") { return "pow" }
        if r.contains("TRAIN") || r.contains("CONTAINER") { return "kapow" }
        return ["wham", "bam", "pow", "kapow"][r.count % 4]
    }
    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 54, style: .continuous).strokeBorder(Color(red: 1, green: 0.97, blue: 0.91), lineWidth: 9)
            RoundedRectangle(cornerRadius: 46, style: .continuous).inset(by: 9).strokeBorder(Color(red: 0.07, green: 0.07, blue: 0.08), lineWidth: 4)
            if caption {
                Text(T("MEANWHILE, ON THE ROOFTOPS..."))
                    .font(Font(Art.comicFont(17))).foregroundStyle(Color(red: 0.07, green: 0.07, blue: 0.08))
                    .padding(.horizontal, 12).padding(.vertical, 7).background(hex(Art.CM.yellow)).overlay(Rectangle().stroke(Color(red: 0.07, green: 0.07, blue: 0.08), lineWidth: 3))
                    .rotationEffect(.degrees(-2)).padding(.leading, 22).padding(.top, 150)
                    .transition(.scale(scale: 0.4, anchor: .topLeading).combined(with: .opacity))
            }
            if phase == .dying {
                GeometryReader { geo in
                    Image(uiImage: Art.comicCut(crash)).resizable().frame(width: 320, height: 320).rotationEffect(.degrees(-8))
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.36)
                }
                .transition(.scale(scale: 0.2).combined(with: .opacity))
            }
        }
        .ignoresSafeArea().allowsHitTesting(false)
        .animation(.spring(response: 0.28, dampingFraction: 0.55), value: phase)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: caption)
        .onChange(of: phase) { _, p in
            guard p == .playing else { return }
            caption = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { caption = false }
        }
    }
}

/// The switch in a paired city (Theme.pairs): where it leads, a ring that fills as it rests after use (25 s), a spinner while the other
/// half is being made ready, a closed door while a city door is on the course (it cannot be used then), and - in the last seconds
/// before the city changes by itself - how many are left.
struct SwitchButton: View {
    let left: Int, to: String, auto: Int
    let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            VStack(spacing: 3) {
                ZStack {
                    Circle().fill(Color.black.opacity(0.55)).frame(width: 52, height: 52)
                    if left == -3 {                                         // a city door ahead: no switching till it is passed
                        Circle().stroke(Color.white.opacity(0.25), lineWidth: 4).frame(width: 46, height: 46)
                        Image(systemName: "door.left.hand.closed").font(.system(size: 17, weight: .black)).foregroundStyle(.white.opacity(0.55))
                    } else if left == -1 {                                  // the other half on its way (turning by the clock: an animation left on from the last switch stood still)
                        TimelineView(.animation) { tl in
                            Circle().trim(from: 0, to: 0.7).stroke(gold, style: StrokeStyle(lineWidth: 4, lineCap: .round)).frame(width: 46, height: 46)
                                .rotationEffect(.degrees(tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.7) / 0.7 * 360))
                        }
                    } else {
                        Circle().trim(from: 0, to: left == 0 ? 1 : 1 - CGFloat(left) / CGFloat(Game.switchRest)).stroke(gold, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 46, height: 46)
                    }
                    if left == 0 { Image(systemName: "arrow.left.arrow.right").font(.system(size: 18, weight: .black)).foregroundStyle(gold) }
                    else if left > 0 { Text("\(left)").font(display(19)).foregroundStyle(.white).monospacedDigit() }
                }
                Text(to).font(.system(size: 9, weight: .black, design: .rounded)).foregroundStyle(left == 0 ? ink : .white).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: 84)
                    .padding(.horizontal, 6).padding(.vertical, 2).background(left == 0 ? AnyShapeStyle(gold) : AnyShapeStyle(Color.black.opacity(0.5)), in: Capsule())
            }
            .shadow(color: left == 0 ? gold.opacity(0.6) : .clear, radius: 8)
            .overlay(alignment: .topLeading) {
                if auto >= 1 && auto <= 5 && left >= 0 {                    // the city is about to change by itself
                    Text("⏱\(auto)").font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 5).frame(height: 18).background(Color.white, in: Capsule()).offset(x: -10, y: -6)
                }
            }
        }
        .disabled(left != 0)
        .animation(.easeOut(duration: 0.3), value: left)
    }
}

/// What he says when he is poked on the menu: a comic-book balloon just above his head.
struct SpeechBubble: View {
    let text: String, at: CGPoint
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                Text(text).font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(ink).multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10).background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(ink, lineWidth: 2.5))
                Triangle().fill(.white).frame(width: 18, height: 12).overlay(Triangle().stroke(ink, lineWidth: 2.5)).offset(y: -2.5)
            }
            .compositingGroup().shadow(color: .black.opacity(0.28), radius: 10, y: 5)
            .frame(maxWidth: 240).fixedSize(horizontal: false, vertical: true)
            .position(x: min(max(at.x, 130), geo.size.width - 130), y: max(at.y - 60, 120))
        }
        .allowsHitTesting(false)
    }
}
struct Triangle: Shape { func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY)); p.closeSubpath(); return p } }

/// Shown over the menu close-up of his face.
struct CloseUpView: View {
    let name: String
    var body: some View {
        VStack {
            Text(name).font(display(26)).foregroundStyle(.white).padding(.horizontal, 20).padding(.vertical, 8).background(Color.black.opacity(0.45), in: Capsule()).padding(.top, 10)
            Spacer()
            Text(T("DRAG TO TURN  ·  TAP TO GO BACK")).font(.system(size: 12, weight: .heavy, design: .rounded)).tracking(2).foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 18).padding(.vertical, 10).background(Color.black.opacity(0.45), in: Capsule()).padding(.bottom, 30)
        }
        .allowsHitTesting(false)
    }
}

/// Cinema bars and the three lines of the opening.
struct Letterbox: View {
    let caption: String?
    var body: some View {
        GeometryReader { g in
            VStack {
                Color.black.frame(height: g.size.height * 0.11)
                Spacer()
                if let caption {
                    let last = caption == T("CATCH HIM IF YOU CAN.")                  // the line that matters lands bigger, in gold
                    Text(caption).font(display(last ? 44 : 30)).tracking(last ? 2 : 4).multilineTextAlignment(.center).foregroundStyle(last ? gold : .white)
                        .shadow(color: last ? accent.opacity(0.9) : .black.opacity(0.8), radius: last ? 14 : 0, x: last ? 0 : 2, y: last ? 0 : 3).padding(.horizontal, 26).padding(.bottom, 22)
                        .transition(.scale(scale: 1.9).combined(with: .opacity)).id(caption)
                }
                ZStack { Color.black; Text(T("TAP TO SKIP")).font(.system(size: 12, weight: .bold, design: .rounded)).tracking(3).foregroundStyle(.white.opacity(0.55)) }
                    .frame(height: g.size.height * 0.11)
            }
        }
        .ignoresSafeArea().allowsHitTesting(false)
        .animation(.spring(response: 0.26, dampingFraction: 0.6), value: caption)
    }
}

/// The freeze-frame in the opening: the picture stops with him in mid-air and his name is slapped across it.
struct NameCard: View {
    @State private var on = false
    @State private var chips = 0
    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack(alignment: .leading) {
                Rectangle().fill(LinearGradient(colors: [accent, gold], startPoint: .leading, endPoint: .trailing)).frame(height: 132).offset(x: on ? 0 : -560)
                Rectangle().fill(Color.black.opacity(0.88)).frame(height: 42).offset(x: on ? 0 : 560, y: 72)
                HStack(spacing: 18) {                                       // diagonal hazard stripes running through the band
                    ForEach(0..<16, id: \.self) { _ in Rectangle().fill(Color.white.opacity(0.13)).frame(width: 14, height: 190).rotationEffect(.degrees(28)) }
                }
                .frame(height: 132).clipped().offset(x: on ? 0 : -560)
                VStack(alignment: .leading, spacing: -4) {
                    Text("BRUCE").font(display(88)).foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 0, x: 4, y: 5)
                    Text(T("TOO HANDSOME TO CATCH") + "  ·  Nº 27").font(display(19)).foregroundStyle(gold).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 34)
                    HStack(spacing: 8) {
                        ForEach(Array([("LOOKS", "999"), ("HUMILITY", "0"), ("SPEED", "99")].enumerated()), id: \.offset) { i, s in
                            HStack(spacing: 5) { Text(T(s.0)).foregroundStyle(.white.opacity(0.75)); Text(s.1).foregroundStyle(gold) }
                                .font(.system(size: 13, weight: .black, design: .rounded)).padding(.horizontal, 10).frame(height: 26)
                                .background(Color.black.opacity(0.75), in: Capsule()).overlay(Capsule().stroke(gold.opacity(0.7), lineWidth: 1.5))
                                .scaleEffect(chips > i ? 1 : 2.2).opacity(chips > i ? 1 : 0)
                        }
                    }
                    .padding(.top, 14)
                }
                .padding(.leading, 26).padding(.trailing, 20).offset(x: on ? 0 : -460, y: 6)
            }
            .rotationEffect(.degrees(-7))
            Spacer().frame(height: 190)
        }
        .ignoresSafeArea().allowsHitTesting(false)
        .onAppear {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.7)) { on = true }
            for i in 0..<3 { withAnimation(.spring(response: 0.22, dampingFraction: 0.5).delay(0.35 + Double(i) * 0.18)) { chips = i + 1 } }      // stamped on, one by one
        }
    }
}

/// The title. In the opening it lands with him: BRUCE drops in letter by letter, RUN slams down out of a red and cyan split that snaps
/// together, a gold shockwave rolls out behind it, and a band of light sweeps across - again every few seconds while the menu is up.
struct LogoView: View {
    var quiet = false                                       // he is saying something: the line under the name steps back, so his speech bubble never sits on it
    @State private var letters = 0
    @State private var landed = false
    @State private var wave = false
    @State private var sweep: CGFloat = -1
    @State private var spread: CGFloat = 20
    private var run: some View { Text("RUN").font(display(104)) }
    var body: some View {
        ZStack {
            Circle().stroke(gold.opacity(wave ? 0 : 0.85), lineWidth: wave ? 0.1 : 16).frame(width: 60, height: 60).scaleEffect(wave ? 12.7 : 1).offset(y: 70).blur(radius: wave ? 6 : 0)     // scaled, not framed, so it never widens the screen
            VStack(spacing: -16) {
                HStack(spacing: 1) {
                    ForEach(Array("BRUCE".enumerated()), id: \.offset) { i, ch in
                        Text(String(ch)).font(display(54)).foregroundStyle(.white)
                            .offset(y: i < letters ? 0 : -80).opacity(i < letters ? 1 : 0).rotationEffect(.degrees(i < letters ? 0 : -25))
                    }
                }
                ZStack {
                    run.foregroundStyle(Color(red: 1, green: 0.15, blue: 0.35).opacity(0.75)).offset(x: landed ? 0 : -18, y: landed ? 0 : 4)
                    run.foregroundStyle(Color(red: 0.2, green: 0.95, blue: 1).opacity(0.75)).offset(x: landed ? 0 : 18, y: landed ? 0 : -4)
                    run.foregroundStyle(LinearGradient(colors: [gold, Color(red: 1, green: 0.36, blue: 0.2)], startPoint: .top, endPoint: .bottom))
                        .overlay {
                            GeometryReader { g in
                                LinearGradient(colors: [.clear, .white.opacity(0.85), .clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: g.size.width * 0.35).rotationEffect(.degrees(18)).offset(x: sweep * g.size.width * 1.4)
                            }
                            .mask(run)
                        }
                }
                .scaleEffect(landed ? 1 : 3.2).opacity(landed ? 1 : 0)
                Text(T("ROOFTOP PARKOUR")).font(.system(size: 14, weight: .heavy, design: .rounded)).tracking(spread).foregroundStyle(.white.opacity(0.9)).padding(.top, 22)
                    .opacity(landed && !quiet ? 1 : 0).animation(.easeInOut(duration: 0.25), value: quiet)
            }
            .shadow(color: .black.opacity(0.55), radius: 0, x: 4, y: 5)
            .shadow(color: accent.opacity(landed ? 0.55 : 0), radius: 24)
            .rotationEffect(.degrees(-6))
        }
        .scaleEffect(UIScreen.main.bounds.height < 700 ? 0.74 : 1, anchor: .top)      // a small phone: the name a size down, clear of his head and of what he says
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 18)
        .allowsHitTesting(false)
        .onAppear {
            for i in 0..<5 { withAnimation(.spring(response: 0.3, dampingFraction: 0.55).delay(Double(i) * 0.06)) { letters = i + 1 } }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.58).delay(0.28)) { landed = true }
            withAnimation(.easeOut(duration: 0.9).delay(0.36)) { wave = true }
            withAnimation(.easeOut(duration: 0.9).delay(0.4)) { spread = 7 }
            withAnimation(.easeInOut(duration: 1.1).delay(0.6)) { sweep = 1 }
            Timer.scheduledTimer(withTimeInterval: 4.5, repeats: true) { _ in      // the light keeps passing over it now and then
                sweep = -1
                withAnimation(.easeInOut(duration: 1.1)) { sweep = 1 }
            }
        }
    }
}

/// The menu over him (tidied in 1.1, his wish 2026-11-23: "organize the home screen, more clean"). From the bottom up: a bar of the
/// pages with their names (SHOP, PHOTOS, TODAY, RANKS, AWARDS - each there once it has opened: Unlocks.swift), the run button, the
/// two other ways to play, THIS WEEK's city, and a line with his best run and his coins (the coins are the way to the shop too).
/// Beside him, the two things that are about him: the play with him and what he wears. The corners are OPTIONS and THE MAKER.
/// Until then it was three rows of round buttons without names, a gear that was really the shop, and a line of hints.
struct MenuView: View {
    let game: Game
    @ObservedObject var state: GameState
    @State private var pulse = false
    @State private var dressing = false                                     // the strip of his outfits is open

    var body: some View {
        let runs = state.runsDone                                           // (what is open yet: Unlocks.swift)
        VStack(spacing: 12) {
            Spacer()
            HStack(alignment: .bottom) { if !dressing { playWithHim(runs) }; Spacer(); beside(runs) }                                     // (a row of the stack, above everything else in it: on a small phone, laid over the middle of the screen, they sat on the open strip of outfits)
            if dressing { OutfitStrip(game: game, state: state) { dressing = false }.transition(.move(edge: .bottom).combined(with: .opacity)) }      // (the Last Run is found in the shop, at the end of the cities: not on the menu, his wish 2026-10-20)
            status(runs)
            if Unlocks.open(.fastMode, runs: runs) || Unlocks.open(.miniGames, runs: runs) { HStack(spacing: 10) {      // the other ways to play: Fast Mode, and the mini games (after the third run)
                mode("FAST MODE", "bolt.fill", hex(0xfff06a), hex(0xff8a1a), glyph: ink, new: Unlocks.isNew(.fastMode, runs: runs)) { Unlocks.seen(.fastMode); game.startFast() }      // Fast Mode: a run that only gets faster
                mode("MINI GAMES", "gamecontroller.fill", hex(0xff6fae), hex(0x8a5cff), glyph: .white, new: Unlocks.isNew(.miniGames, runs: runs)) { Unlocks.seen(.miniGames); game.setMiniGames(true) }      // the mini games (MiniGames.swift)
            }
            .padding(.horizontal, 16)
            .transition(.scale.combined(with: .opacity)) }
            HStack(spacing: 10) {
            Button { game.start() } label: {                                // the one filled, golden thing on the screen: the way into a run
                Text(T("TAP TO RUN")).font(display(30)).tracking(0.5).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 16)
                    .frame(maxWidth: .infinity).frame(height: 64)
                    .background(LinearGradient(colors: [hex(0xffe98a), gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
                    .overlay(Capsule().inset(by: 3).fill(LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.58))).allowsHitTesting(false))      // a gloss on its upper half
                    .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.3)], startPoint: .top, endPoint: .bottom), lineWidth: 2))
                    .shadow(color: accent.opacity(pulse ? 0.75 : 0.45), radius: pulse ? 22 : 10, y: 4)
                    .scaleEffect(pulse ? 1.025 : 1)
            }
            .buttonStyle(Press())
            VStack(spacing: 4) {                                            // SAME RUN (today's course, the same for everyone) and PRACTICE, beside the run button as on the website: taken off 2026-12-06, back at his word 2026-12-07
                Button { game.startSame() } label: {
                    VStack(spacing: 0) {
                        Text(T("SAME RUN")).font(.system(size: 13, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                        Text(Game.todaySameRun.attempts > 0 ? T("PRACTICE") : T("TODAY")).font(.system(size: 9, weight: .heavy, design: .rounded)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(.white).padding(.horizontal, 6).frame(width: 92, height: 36).menuGlass(Capsule(), ring: gold.opacity(0.7), tint: .black.opacity(0.34))
                }
                .buttonStyle(Press())
                Button { game.setPracticePick(true) } label: {
                    Text(T("PRACTICE")).font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.9)).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 6).frame(width: 92, height: 24).menuGlass(Capsule(), tint: .black.opacity(0.34))
                }
                .buttonStyle(Press())
            }
            }
            .padding(.horizontal, 16)
            dock(runs).padding(.top, BoardArrow.shows(runs: runs) ? 48 : 0)      // (room for the arrow over RANKS, clear of the run button)
        }
        .padding(.bottom, 12)
        .overlay(alignment: .top) { MenuCorners(game: game, state: state) }      // OPTIONS top left, THE MAKER and SPECIAL THANKS top right (Corners.swift)
        .onAppear { withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true } }
    }

    /// The line of what he has: his best run, his coins (a tap: the shop), and THIS WEEK's city (a tap: the next run is there). One row
    /// where it fits; where it does not (a small phone, a long city name, a long language) the week takes a row of its own.
    private func status(_ runs: Int) -> some View {
        let week = Unlocks.open(.today, runs: runs)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { bestChip; coinsChip; if week { WeeklyChip(game: game, state: state, compact: true) } }
            VStack(spacing: 8) { HStack(spacing: 8) { bestChip; coinsChip }; if week { WeeklyChip(game: game, state: state) } }
        }
        .padding(.horizontal, 16)
    }
    private var bestChip: some View {
        HStack(spacing: 6) {
            Image(systemName: "trophy.fill").foregroundStyle(gold)
            Text(state.bestText).foregroundStyle(.white)
        }
        .font(.system(size: 13, weight: .heavy, design: .rounded)).lineLimit(1).fixedSize()
        .padding(.horizontal, 12).frame(height: 34).menuGlass(Capsule())
    }
    private var coinsChip: some View {
        Button { game.setSettings(true) } label: {
            HStack(spacing: 6) {
                Image(systemName: "circle.circle.fill").foregroundStyle(gold)
                Text(state.unlimited ? "∞" : state.coins.formatted()).contentTransition(.numericText()).foregroundStyle(.white)
                Image(systemName: "plus").font(.system(size: 9, weight: .black)).foregroundStyle(ink).frame(width: 16, height: 16).background(gold, in: Circle())
            }
            .font(.system(size: 13, weight: .heavy, design: .rounded)).lineLimit(1).fixedSize()
            .padding(.leading, 12).padding(.trailing, 9).frame(height: 34).menuGlass(Capsule())
            .animation(.easeOut, value: state.coins)
        }
        .buttonStyle(Press())
    }
    /// One of the two other ways to play: glass tinted with its own colour, so the run button stays the one bright thing.
    private func mode(_ name: String, _ icon: String, _ c0: Color, _ c1: Color, glyph: Color, new: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 12, weight: .black)).foregroundStyle(glyph).frame(width: 26, height: 26)
                    .background(LinearGradient(colors: [c0, c1], startPoint: .top, endPoint: .bottom), in: Circle())
                Text(T(name)).font(.system(size: 14, weight: .black, design: .rounded)).tracking(0.5).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 10).frame(maxWidth: .infinity).frame(height: 46)
            .menuGlass(Capsule(), ring: c0.opacity(0.6), tint: .black.opacity(0.34))
            .overlay(alignment: .topTrailing) { if new { NewBadge().offset(x: 4, y: -6) } }
        }
        .buttonStyle(Press())
    }

    /// One of the round buttons beside him: all three are the same size (44 pt), his word of 2026-12-06.
    private func roundButton(_ symbol: String, size: CGFloat = 17, tint: Color = .white, ring: Color? = nil, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: symbol).font(.system(size: size, weight: .bold)).foregroundStyle(tint).frame(width: 44, height: 44).menuGlass(Circle(), ring: ring)
        }
        .buttonStyle(Press())
    }

    /// On his left: the play with him (Talk.swift; a sideways swipe opens it too). Moved over from the right at his word, 2026-12-06.
    private func playWithHim(_ runs: Int) -> some View {
        roundButton("hand.tap.fill") { game.setTalk(true) }
            .overlay(alignment: .bottomLeading) { if TalkArrow.shows(runs: runs) { TalkArrow(leading: true).fixedSize().offset(y: -48) } }      // until he has been in once: where it is
            .padding(.leading, 14)
    }

    /// On his right: the city he plays (CHANGE WORLD: to the shop's CITIES shelf) above what he wears, changed right here.
    private func beside(_ runs: Int) -> some View {
        VStack(spacing: 10) {
            if !dressing {                                                  // (with the strip of outfits open there is only its own button, to shut it)
                roundButton("globe.asia.australia.fill") { game.openSettings(at: "cities") }.accessibilityLabel(T("CHANGE WORLD"))
            }
            let o = Outfit(rawValue: state.outfit) ?? .none
            roundButton(dressing ? "xmark" : o == .none ? "hanger" : o.symbol, size: 16, tint: o == .none || dressing ? .white : hex(o.glow), ring: dressing ? gold : nil) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { dressing.toggle() }; Sound.shared.play(.tap)
            }
        }
        .padding(.trailing, 14)
    }

    /// The bar of pages along the bottom, each with its name - and a number on any that has something waiting.
    private func dock(_ runs: Int) -> some View {
        HStack(spacing: 0) {
            page("bag.fill", "SHOP", waiting: state.photoBoxes + state.superBoxes + state.freeCityPicks + state.freeOutfitPicks + state.freeLegendaryPicks + state.freeUpgrades) { game.setSettings(true) }      // everything coins buy; boxes to open and free picks to spend are counted on it
            page("photo.on.rectangle.angled", "PHOTOS") { game.setGallery(true) }
            if Unlocks.open(.today, runs: runs) {                           // today's reward and challenges
                page("calendar", "TODAY", waiting: state.dailyClaimable, new: Unlocks.isNew(.today, runs: runs)) { Unlocks.seen(.today); game.setDaily(true) }
            }
            if Unlocks.open(.leaderboard, runs: runs) {                     // the leaderboards
                page("list.number", "RANKS", new: Unlocks.isNew(.leaderboard, runs: runs) && !BoardArrow.shows(runs: runs)) {      // (the arrow says it is new: no badge under it)
                    Unlocks.seen(.leaderboard); game.setLeaderboard(true) }
                    .overlay(alignment: .top) { if BoardArrow.shows(runs: runs) { BoardArrow().fixedSize().offset(y: -44) } }      // a new player is shown where it is
            }
            if Unlocks.open(.achievements, runs: runs) {                    // the achievements, with how many are waiting to be claimed
                page("rosette", "AWARDS", waiting: state.claimable, new: Unlocks.isNew(.achievements, runs: runs)) { Unlocks.seen(.achievements); game.setAchievements(true) }
            }
        }
        .padding(.horizontal, 6).frame(height: 62)
        .menuGlass(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 16)
    }
    private func page(_ icon: String, _ name: String, waiting: Int = 0, new: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold)).frame(height: 24)
                    .overlay(alignment: .topTrailing) {
                        if waiting > 0 { Text("\(waiting)").font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 4).frame(minWidth: 18, minHeight: 18).background(gold, in: Capsule()).overlay(Capsule().stroke(.black.opacity(0.35), lineWidth: 1)).fixedSize().offset(x: 13, y: -7) }
                    }
                Text(T(name)).font(.system(size: 10, weight: .heavy, design: .rounded)).tracking(0.8).lineLimit(1).minimumScaleFactor(0.6).opacity(0.88)
            }
            .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 62).contentShape(Rectangle())
            .overlay(alignment: .top) { if new && waiting == 0 { NewBadge().offset(y: -7) } }
        }
        .buttonStyle(Press())
    }
}

/// The HUD's fast-changing words, each watching only the Ticker: a tick redraws the word, nothing else.
///
/// And lays out nothing else (1.1, "less stutter, less heat"): each sits in a frame of a fixed size, worked out from how many digits
/// it shows, so the frame only changes when a digit is added. Until then every tick of the score - thirty a second - told the whole
/// HUD its size might have changed, and the HUD was laid out again from the top: the row of letter slots tried in its three sizes
/// each time (ViewThatFits). A profile of a run showed 15% of a core spent on the main thread doing only that.
private enum TickerBox {
    private static func font(_ size: CGFloat) -> UIFont {                   // the HUD's own face (display()): rounded, black, italic, digits all one width
        var d = UIFont.systemFont(ofSize: size, weight: .black).fontDescriptor
        d = d.withDesign(.rounded) ?? d
        d = d.withSymbolicTraits([.traitItalic, .traitBold]) ?? d
        d = d.addingAttributes([.featureSettings: [[UIFontDescriptor.FeatureKey.type: kNumberSpacingType, UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector]]])
        return UIFont(descriptor: d, size: size)
    }
    private static var cache: [String: CGSize] = [:]
    /// The room `digits` digits and `tail` take at `size` (a point to spare each side), measured once for each.
    static func size(digits: Int, tail: String = "", _ size: CGFloat) -> CGSize {
        let key = "\(digits)|\(tail)|\(size)"
        if let s = cache[key] { return s }
        let f = font(size), text = String(repeating: "0", count: max(1, digits)) + tail
        let w = (text as NSString).size(withAttributes: [.font: f]).width
        let s = CGSize(width: ceil(w) + 4, height: ceil(f.lineHeight))
        cache[key] = s; return s
    }
}
/// GAMEPLAY-10 B2 (1.1): PRACTICE: a city he owns and a start speed. No coins, no score saved, no achievements; RESTART starts again at once.
struct PracticePicker: View {
    let game: Game
    @ObservedObject var state: GameState
    @State private var city = -1
    @State private var speed = 0

    private func chip(_ text: String, _ on: Bool) -> some View {
        Text(text).font(.system(size: 13, weight: .black, design: .rounded)).foregroundStyle(on ? ink : .white).lineLimit(1)
            .padding(.horizontal, 12).frame(height: 34).background(on ? AnyShapeStyle(gold) : AnyShapeStyle(Color.black.opacity(0.45)), in: Capsule())
    }

    var body: some View {
        let mine = Theme.city(state.theme)                                 // (a pair is listed once, by its first half)
        let owned = Theme.picks.filter { Shop.canPlay($0) || state.ownedCities.contains($0) || $0 == mine }      // (his, THIS WEEK's, and the one he plays in)
        let pick = owned.contains(city) ? city : (owned.contains(mine) ? mine : owned.first ?? 0)
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { game.setPracticePick(false) }
            VStack(spacing: 12) {
                Text(T("PRACTICE")).font(display(30)).foregroundStyle(gold)
                Text(T("No coins, nothing saved. Speeds in km/h.")).font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(owned, id: \.self) { i in
                            Button { city = i; Sound.shared.play(.tap) } label: { chip(Theme.all[i].icon + " " + T(Theme.all[i].name), i == pick) }
                        }
                    }
                    .padding(.horizontal, 4)
                }
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        Button { speed = i; Sound.shared.play(.tap) } label: { chip(T(["START", "CRUISE", "TOP"][i]) + " · \(Int([World.startSpeed, World.cruiseSpeed, World.topSpeed][i] * 3.6))", i == speed).fixedSize() }
                    }
                }
                HStack(spacing: 10) {
                    Button { game.setPracticePick(false) } label: { Text(T("CLOSE")).font(display(18)).foregroundStyle(.white).frame(width: 110, height: 46).background(.ultraThinMaterial, in: Capsule()) }
                    Button { game.startPractice(theme: pick, speed: speed) } label: { Text(T("GO")).font(display(22)).foregroundStyle(ink).frame(width: 150, height: 46).background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule()) }
                }
            }
            .padding(20).frame(maxWidth: 520).background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 26)).overlay(RoundedRectangle(cornerRadius: 26).stroke(gold.opacity(0.5), lineWidth: 1.5))
            .padding(.horizontal, 16)
        }
    }
}

private struct TickerScore: View {
    @ObservedObject var ticker: Ticker
    var body: some View {
        let num = TickerBox.size(digits: ticker.headline.count, 44)                                // (the big number is how far he has run, in metres: the skill score is gone, as on the website, his word 2026-12-07)
        let tail = TickerBox.size(digits: 1, tail: " m", 22).width - TickerBox.size(digits: 1, 22).width      // (the "m" small beside it: the top row has no room to spare on a small phone)
        let box = CGSize(width: num.width + tail, height: num.height)
        Color.clear.frame(width: box.width, height: box.height).overlay(alignment: .leading) {      // (the word is an overlay on a box of a set size: what is laid over a view is no part of its layout)
            (Text(ticker.headline).font(display(44)) + Text(" m").font(display(22))).foregroundStyle(.white).monospacedDigit().shadow(color: .black.opacity(0.5), radius: 0, x: 2, y: 3).fixedSize()
        }
        .transaction { $0.animation = nil }                                 // the score must never cross-fade when something else on the HUD animates
    }
}
private struct TickerMetres: View {
    @ObservedObject var ticker: Ticker
    let fast: Bool
    var body: some View {
        let k = TickerBox.size(digits: String(ticker.kmh).count, tail: " km/h", 17)      // (the metres are the big number above now: only Fast Mode's speed is left here)
        let w: CGFloat = fast ? k.width + 40 : 0                               // (the icon, the gap and the capsule's padding beside the words)
        let h: CGFloat = fast ? k.height + 4 : 0
        Color.clear.frame(width: w, height: h).overlay(alignment: .topLeading) { VStack(alignment: .leading, spacing: 4) {
            if fast {                                                       // Fast Mode: the speedometer
                HStack(spacing: 4) { Image(systemName: "bolt.fill").font(.system(size: 12, weight: .black)); Text("\(ticker.kmh) km/h").font(display(17)).monospacedDigit() }
                    .foregroundStyle(ink).padding(.horizontal, 10).padding(.vertical, 2).background(LinearGradient(colors: [hex(0xfff06a), hex(0xff8a1a)], startPoint: .top, endPoint: .bottom), in: Capsule())
            }
        }
        .fixedSize() }
        .transaction { $0.animation = nil }
    }
}
private struct TickerCoins: View {
    @ObservedObject var ticker: Ticker
    var body: some View {
        let box = TickerBox.size(digits: String(ticker.orbs).count, 26)
        Color.clear.frame(width: box.width, height: box.height).overlay(alignment: .leading) { Text("\(ticker.orbs)").font(display(26)).foregroundStyle(.white).monospacedDigit().fixedSize() }
    }
}

struct HUDView: View {
    let game: Game
    @ObservedObject var state: GameState

    var body: some View {
        ZStack {
            if state.rush || state.handsome {
                RoundedRectangle(cornerRadius: 44).strokeBorder(LinearGradient(colors: [accent, gold], startPoint: .top, endPoint: .bottom), lineWidth: state.handsome ? 12 : 7)
                    .blur(radius: 5).ignoresSafeArea().allowsHitTesting(false).transition(.opacity)
            }
            if state.danger {                                               // he has just stumbled: the next one ends the run
                RoundedRectangle(cornerRadius: 44).strokeBorder(Color(red: 1, green: 0.2, blue: 0.2), lineWidth: 9)
                    .blur(radius: 7).ignoresSafeArea().allowsHitTesting(false).transition(.opacity)
            }
            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        TickerScore(ticker: state.ticker)                   // the score, the metres (and in Fast Mode the speed): watched on their own (Ticker)
                        TickerMetres(ticker: state.ticker, fast: state.fastRun)
                        HStack(spacing: 3) {                                // 颜值: a heart lost for each stumble, one back every 12 s
                            Text(T("LOOKS")).font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.85))
                            ForEach(0..<Runner.maxLooks, id: \.self) { i in
                                Image(systemName: i < state.looks ? "heart.fill" : "heart").font(.system(size: 12, weight: .black))
                                    .foregroundStyle(i < state.looks ? Color(red: 1, green: 0.42, blue: 0.68) : .white.opacity(0.45))
                                    .scaleEffect(i < state.looks ? 1 : 0.85)
                            }
                        }
                        .padding(.horizontal, 9).padding(.vertical, 3).background(Color.black.opacity(0.45), in: Capsule())
                        .animation(.spring(response: 0.3, dampingFraction: 0.5), value: state.looks)
                        HStack(spacing: 8) {
                            Image(systemName: "bolt.fill").font(.system(size: 15, weight: .black)).foregroundStyle(state.rush ? Color.black : .white)      // the rush meter (a bolt where the ×2 of the score stood)
                                .padding(.horizontal, 10).frame(height: 26)
                                .background(state.rush ? AnyShapeStyle(gold) : AnyShapeStyle(Color.black.opacity(0.45)), in: Capsule())
                            Capsule().fill(.white.opacity(0.22)).frame(width: 92, height: 9)
                                .overlay(alignment: .leading) { Capsule().fill(LinearGradient(colors: [gold, accent], startPoint: .leading, endPoint: .trailing)).frame(width: max(9, 92 * state.flow), height: 9) }
                        }
                        if state.chain >= 2 {                               // GAMEPLAY-10 A4 (1.1): tricks one after another; it cashes in 2.5 s after the last
                            Text("\(T("CHAIN")) x\(state.chain)").font(display(17)).foregroundStyle(ink)
                                .padding(.horizontal, 10).padding(.vertical, 2).background(LinearGradient(colors: [gold, accent], startPoint: .leading, endPoint: .trailing), in: Capsule())
                                .transition(.scale(scale: 0.5, anchor: .leading).combined(with: .opacity))
                        }
                        ForEach(state.powers) { p in                        // power-ups that are running, each with the time it has left
                            HStack(spacing: 6) {
                                Text(p.icon).font(.system(size: 19))
                                Capsule().fill(.white.opacity(0.22)).frame(width: 70, height: 8)
                                    .overlay(alignment: .leading) { Capsule().fill(p.left < 0.25 ? Color(red: 1, green: 0.35, blue: 0.3) : gold).frame(width: max(8, 70 * p.left), height: 8) }
                            }
                            .padding(.horizontal, 9).padding(.vertical, 4).background(Color.black.opacity(0.5), in: Capsule())
                            .transition(.scale(scale: 0.5, anchor: .leading).combined(with: .opacity))
                        }
                    }
                    .fixedSize()                                            // the score and its bars keep their width: it is the word in the middle that gives way
                    .allowsHitTesting(false)                                // nothing on the HUD but the pause button may swallow a swipe
                    Spacer(minLength: 4)
                    // The word he is spelling: BRUCE, then HANDSOME, then LEGENDARY. Nine letters do not fit between the score and the coins at
                    // full size on every phone, so the row is offered in three sizes and the largest that fits is used.
                    ViewThatFits(in: .horizontal) {
                        WordSlots(word: state.word, held: state.letters, slot: state.word.count > 5 ? 16 : 21, type: state.word.count > 5 ? 12 : 14, gap: state.word.count > 5 ? 2 : 3)
                        WordSlots(word: state.word, held: state.letters, slot: 13, type: 10.5, gap: 1.5)
                        WordSlots(word: state.word, held: state.letters, slot: 10.5, type: 8.5, gap: 1)
                    }
                    .padding(.top, 8).allowsHitTesting(false)
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 8) {
                        HStack(spacing: 6) {
                            Circle().fill(gold).frame(width: 18, height: 18).overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 2))
                            TickerCoins(ticker: state.ticker)
                            if state.place >= 0, Theme.city(state.place) == state.weekCity { Text("×2").font(.system(size: 12, weight: .black, design: .rounded)).foregroundStyle(ink).fixedSize().padding(.horizontal, 6).frame(height: 18).background(gold, in: Capsule()) }      // THIS WEEK's city: its coins count twice
                        }
                        .allowsHitTesting(false)
                        if state.switchLeft != -2 { SwitchButton(left: state.switchLeft, to: state.switchTo, auto: state.switchAuto) { game.pressSwitch() } }      // a paired city: to its other half
                        if state.practiceRun { Button { game.restartPractice() } label: { Text(T("RESTART")).font(.system(size: 11, weight: .black, design: .rounded)).foregroundStyle(.white).padding(.horizontal, 10).frame(height: 32).background(Color.black.opacity(0.45), in: Capsule()) } }      // GAMEPLAY-10 B2
                        Button { game.setPaused(true) } label: { Image(systemName: "pause.fill").font(.system(size: 16, weight: .black)).foregroundStyle(.white).frame(width: 42, height: 42).background(Color.black.opacity(0.45), in: Circle()) }
                        if let p = Power(rawValue: state.perk) {            // a legendary outfit's power-up: his to set off, once in the run
                            PerkButton(power: p, glow: (Outfit(rawValue: state.outfit) ?? .none).glow) { game.pressPerk() }.padding(.top, 6).transition(.scale(scale: 0.4).combined(with: .opacity))
                        }
                    }
                    .fixedSize()
                }
                .padding(.horizontal, 20).padding(.top, 6)
                if state.doorIn >= 0 {                                      // a city door is coming up: where it leads, and how far off it is
                    Text("🚪 \(state.doorTo)  ·  \(state.doorIn) m").font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(ink).lineLimit(1)
                        .padding(.horizontal, 12).padding(.vertical, 5).background(gold, in: Capsule()).padding(.top, 6)
                        .transaction { $0.animation = nil }.allowsHitTesting(false).transition(.opacity)
                }
                if state.handsome {
                    VStack(spacing: 5) {
                        Text(state.gloryIcon + " " + T(state.gloryName)).font(display(25)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 16).padding(.vertical, 6)
                            .background(LinearGradient(colors: [hex(state.gloryHex), gold], startPoint: .top, endPoint: .bottom), in: Capsule()).shadow(color: hex(state.gloryHex), radius: 14)
                        Capsule().fill(.white.opacity(0.28)).frame(width: 150, height: 7).overlay(alignment: .leading) { Capsule().fill(gold).frame(width: max(7, 150 * state.handsomeLeft), height: 7) }
                    }
                    .padding(.top, 8).transition(.scale.combined(with: .opacity)).allowsHitTesting(false)
                }
                if state.rush { Text(T("RUSH!")).font(display(34)).foregroundStyle(gold).shadow(color: accent, radius: 12).padding(.top, 4).transition(.scale.combined(with: .opacity)).allowsHitTesting(false) }
                if let hint = state.hint {
                    Text(hint).font(display(26)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
                        .padding(.horizontal, 22).padding(.vertical, 12)
                        .background(Color.black.opacity(0.55), in: Capsule()).overlay(Capsule().stroke(accent, lineWidth: 2.5))
                        .padding(.horizontal, 16).padding(.top, 34).transition(.scale(scale: 0.6).combined(with: .opacity)).id(hint).allowsHitTesting(false)
                }
                if let m = state.moveTip { StuntTipView(move: m).padding(.top, state.hint == nil ? 30 : 10).transition(.scale(scale: 0.7).combined(with: .opacity)).allowsHitTesting(false) }      // a move he has not found yet, the first time it can be done
                Spacer()
                VStack(spacing: 4) {
                    ForEach(state.popups) { p in
                        HStack(spacing: 8) {
                            Text(p.text).font(display(24)).foregroundStyle(p.points > 0 ? Color.white : p.points < 0 ? gold : Color(red: 1, green: 0.4, blue: 0.4))
                        }
                        .shadow(color: .black.opacity(0.7), radius: 0, x: 2, y: 2)
                        .transition(.asymmetric(insertion: .scale(scale: 0.4).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
                    }
                }
                .frame(height: 110, alignment: .bottom).padding(.bottom, 150).allowsHitTesting(false)
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.7), value: state.popups)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: state.hint)
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: state.moveTip)
        .animation(.easeOut(duration: 0.25), value: state.rush)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: state.handsome)
        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: state.letters)
        .animation(.easeOut(duration: 0.25), value: state.powers)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: state.chain)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: state.perk)
        .animation(.easeOut(duration: 0.2), value: state.danger)
    }
}

/// The power-up of the outfit he has on (a legendary or a mythical one), on a button of its own in the run: pressed, it starts - once
/// a run, when he chooses. It sits under the pause button, out of the way of a thumb that is swiping.
struct PerkButton: View {
    let power: Power, glow: UInt32
    let tap: () -> Void
    @State private var pulse = false
    var body: some View {
        Button(action: tap) {
            VStack(spacing: 3) {
                // (The glow is one blurred disc drawn once; only its opacity and the button's size move. A shadow whose blur itself
                // pulsed was blurred afresh on every frame of the run, over the game's picture - 1.1 round 9.)
                Text(power.icon).font(.system(size: 26)).frame(width: 56, height: 56)
                    .background(Color.black.opacity(0.55), in: Circle())
                    .overlay(Circle().stroke(LinearGradient(colors: [.white, hex(glow)], startPoint: .top, endPoint: .bottom), lineWidth: 3))
                    .background(Circle().fill(hex(glow)).blur(radius: 8).padding(-6).padding(24).drawingGroup().padding(-24).opacity(pulse ? 0.95 : 0.4))
                    .scaleEffect(pulse ? 1.05 : 0.97)
                Text(T("TAP TO USE")).font(.system(size: 9, weight: .black, design: .rounded)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, 6).frame(height: 15).background(gold, in: Capsule()).frame(maxWidth: 84)
            }
        }
        .buttonStyle(Press())
        .accessibilityLabel(T(power.name))
        .onAppear { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { pulse = true } }
    }
}

/// One box for each letter of the word he is spelling, gold for the ones he holds.
struct WordSlots: View {
    let word: String, held: Int, slot: CGFloat, type: CGFloat, gap: CGFloat
    var body: some View {
        HStack(spacing: gap) {
            ForEach(Array(word.enumerated()), id: \.offset) { i, ch in
                let have = held & (1 << i) != 0
                Text(String(ch)).font(.system(size: type, weight: .black, design: .rounded)).foregroundStyle(have ? ink : Color.white.opacity(0.45))
                    .frame(width: slot, height: 24).background(have ? AnyShapeStyle(gold) : AnyShapeStyle(Color.black.opacity(0.4)), in: RoundedRectangle(cornerRadius: slot > 12 ? 6 : 4))
            }
        }
    }
}

/// A lost run is meant to sting: the city has gone grey, he is on his knees in tears, and the screen says how close it was.
struct GameOverView: View {
    let game: Game
    @ObservedObject var state: GameState
    @State private var shown = false
    @State private var opening: PhotoBox.Result?                          // the box found on this run, being opened
    @State private var card: UIImage?                                     // the score card to share (ShareCard.swift)

    var body: some View {
        ZStack {
            LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.82)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false)
            VStack(spacing: 8) {
                Text(T(state.title)).font(display(50)).foregroundStyle(state.newBest ? gold : .white).rotationEffect(.degrees(-4)).shadow(color: .black.opacity(0.6), radius: 0, x: 3, y: 4)
                    .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 20).padding(.top, 54)
                Text(state.reason.uppercased()).font(.system(size: 13, weight: .heavy, design: .rounded)).tracking(3).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center).padding(.horizontal, 20)
                HStack(spacing: 8) {                                        // Fast Mode, and where the run came on its leaderboard
                    if state.fastRun { Label(T("FAST MODE"), systemImage: "bolt.fill").font(.system(size: 13, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 10).frame(height: 26).background(LinearGradient(colors: [hex(0xfff06a), hex(0xff8a1a)], startPoint: .top, endPoint: .bottom), in: Capsule()) }
                    if !state.modeLine.isEmpty { Text(state.modeLine).font(.system(size: 13, weight: .black, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 10).frame(height: 26).background(Color.black.opacity(0.5), in: Capsule()).overlay(Capsule().stroke(gold.opacity(0.7), lineWidth: 1.5)) }      // GAMEPLAY-10 B1/B2
                    if let r = state.boardRank { Text("🏆 " + String(format: T("#%d of your own runs"), r))      /* (it is his own list on this phone: "on the leaderboard" read as the world's) */.font(.system(size: 13, weight: .black, design: .rounded)).foregroundStyle(ink).padding(.horizontal, 10).frame(height: 26).background(gold, in: Capsule()) }
                }
                Spacer(minLength: 0)
                if let b = state.droppedBox { BoxDropCard(superBox: b) { if let r = game.openPhotoBox(superBox: b) { state.droppedBox = nil; opening = r } } }      // the box found on the roofs
                Spacer(minLength: 0)
                Text(state.mood + "  " + T(state.moodLine)).font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 16).padding(.vertical, 8).background(Color.black.opacity(0.5), in: Capsule())
                Text(state.resultText).font(display(84)).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 20).foregroundStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom))
                if state.shortBy > 0 {
                    Text(String(format: T("%d m short of your best"), state.shortBy)).font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(Color(red: 1, green: 0.55, blue: 0.5))
                }
                HStack(spacing: 20) {
                    Label(state.bestText, systemImage: "trophy.fill").foregroundStyle(gold)      // (the big number above is how far he ran: the row keeps his best and the coins)
                    Label("\(state.orbs)", systemImage: "circle.circle.fill").foregroundStyle(.white)
                }
                .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 16)
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                Button { game.start() } label: {
                    Text(T("RUN AGAIN")).font(display(28)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity).frame(height: 64)
                        .background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
                }
                .padding(.horizontal, 40).padding(.top, 14)
                HStack(spacing: 12) {
                    Button { game.menu() } label: { Text(T("MENU")).font(display(18)).foregroundStyle(.white).frame(width: 150, height: 46).background(.ultraThinMaterial, in: Capsule()) }
                    if let card {                                               // one tap: the card, with his photo on it, to wherever he likes (no coins for it: Apple's 3.2.2)
                        Button { Sharer.share(card) } label: {
                            Label(T("SHARE"), systemImage: "square.and.arrow.up").font(display(18)).foregroundStyle(ink).frame(width: 150, height: 46)
                                .background(LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom), in: Capsule())
                        }
                    }
                }
            }
            .padding(.bottom, 40)
            .offset(y: shown ? 0 : 40).opacity(shown ? 1 : 0)
        }
        .overlay { if let r = opening { BoxOpening(result: r, more: 0, again: {}, done: { opening = nil }).transition(.opacity) } }
        .animation(.easeOut(duration: 0.25), value: opening)
        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) { shown = true } }
        .task {
            let photo = await Profile.image(), place = state.place >= 0 ? state.place : state.theme
            card = ShareCard.render(ShareCard(photo: photo, score: state.resultText, metres: state.metres, coins: state.orbs, place: place, best: state.bestText, newBest: state.newBest, outfit: Outfit(rawValue: state.outfit) ?? .none))
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "dumpCard"), let png = card?.pngData(), let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first { try? png.write(to: dir.appendingPathComponent("sharecard.png")) }      // `-dumpCard YES`
            #endif
        }
    }
}

/// The cold open, before anything else: his black-and-white portrait, his words typed out one by one and signed - then the law
/// catches up. Bars slam down, GUILTY is stamped across him, the sirens go, the bars are bent apart and he is out: the chase is on.
struct QuoteCard: View {
    let hold: Double                                                        // (testing) a moment to hold, or -1 to play
    @State private var start = Date()
    static let photo: UIImage? = Bundle.main.path(forResource: "bruce_quote", ofType: "jpg").flatMap { UIImage(contentsOfFile: $0) }
    static let words = "If handsome were a crime, Bruce would be in jail forever.".split(separator: " ").map(String.init)
    private let bars = 6
    var body: some View {
        TimelineView(.animation) { tl in
            let t = (hold >= 0 ? hold : tl.date.timeIntervalSince(start)) * Double(Game.coldPace)      // (its own clock: the opening's cold open, a touch faster)
            GeometryReader { g in
                let w = g.size.width, h = g.size.height
                let slam = t - 2.95, out = max(0, min(1, (t - 4.0) / 0.35))
                let shake = slam > 0 && slam < 0.4 ? sin(slam * 90) * 9 * (1 - slam / 0.4) : 0
                ZStack {
                    Color.black
                    if let p = QuoteCard.photo {                            // the portrait, pushing in slowly
                        Image(uiImage: p).resizable().scaledToFill().frame(width: w, height: h * 0.74).clipped()
                            .scaleEffect(1.02 + 0.06 * min(t, 4.7) / 4.7).frame(width: w, height: h * 0.74).clipped()
                            .frame(maxHeight: .infinity, alignment: .top)
                    }
                    LinearGradient(colors: [.clear, .black.opacity(0.85), .black], startPoint: UnitPoint(x: 0.5, y: 0.45), endPoint: UnitPoint(x: 0.5, y: 0.8))
                    RadialGradient(colors: [.clear, .black.opacity(0.6)], center: .center, startRadius: w * 0.4, endRadius: h * 0.75)
                    Canvas { c, size in                                     // film grain
                        var seed = UInt64(t * 24) &* 2654435761 | 1
                        for _ in 0..<260 {
                            seed = seed &* 6364136223846793005 &+ 1442695040888963407
                            let x = CGFloat(seed >> 40 & 0xffff) / 65535 * size.width, y = CGFloat(seed >> 20 & 0xfffff) / 1048575 * size.height
                            c.fill(Path(CGRect(x: x, y: y, width: 1.6, height: 1.6)), with: .color(.white.opacity(0.18)))
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {              // the words, one by one
                        Spacer()
                        WrapWords(words: QuoteCard.words, t: t)
                        if T("If handsome were a crime, Bruce would be in jail forever.") != "If handsome were a crime, Bruce would be in jail forever." {
                            Text(T("If handsome were a crime, Bruce would be in jail forever.")).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white.opacity(0.75))
                                .opacity(max(0, min(1, (t - 2.3) / 0.4)))
                        }
                        Text("— Bruce Gao").font(.system(size: 19, weight: .regular)).foregroundStyle(.white.opacity(0.8))
                            .opacity(max(0, min(1, (t - 2.5) / 0.3))).offset(x: (1 - max(0, min(1, (t - 2.5) / 0.3))) * -30)
                    }
                    .padding(.horizontal, 28).padding(.bottom, h * 0.12).frame(maxWidth: .infinity, alignment: .leading)
                    if slam > 0 {                                           // the bars: down they come, then bent apart
                        ForEach(0..<bars, id: \.self) { i in
                            let u = min(1, slam / 0.18), drop = (1 - u * u) * -h, k = Double(i) - Double(bars - 1) / 2
                            Capsule().fill(LinearGradient(colors: [Color(white: 0.25), Color(white: 0.75), Color(white: 0.3)], startPoint: .leading, endPoint: .trailing))
                                .frame(width: 16, height: h * 0.78)
                                .shadow(color: .black.opacity(0.7), radius: 6, x: 4)
                                .rotationEffect(.degrees(k * 9 * out), anchor: .bottom)
                                .offset(x: CGFloat(k) * w / Double(bars) + CGFloat(k) * 70 * out, y: drop - h * 0.1)
                                .opacity(1 - out * 0.85)
                        }
                        Capsule().fill(Color(white: 0.55)).frame(width: w * 1.1, height: 14).offset(y: (1 - min(1, slam / 0.18)) * -h - h * 0.43 - out * 200)
                    }
                    if t > 3.45 {                                           // GUILTY
                        let u = min(1, (t - 3.45) / 0.12)
                        VStack(spacing: 2) {
                            Text(T("GUILTY")).font(.system(size: 54, weight: .black)).tracking(6)
                            Text(T("CRIME: TOO HANDSOME")).font(.system(size: 15, weight: .black)).tracking(2)
                        }
                        .foregroundStyle(Color(red: 0.9, green: 0.08, blue: 0.12))
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(red: 0.9, green: 0.08, blue: 0.12), lineWidth: 5))
                        .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
                        .rotationEffect(.degrees(-14)).scaleEffect(2.8 - 1.6 * u).opacity(u * (1 - out))
                        .offset(y: -h * 0.12).zIndex(2)
                    }
                    if t > 4.0 {                                            // the sirens, and he is out
                        (Calm.on ? Color(red: 0.6, green: 0.2, blue: 0.6) : Int(t * 8) % 2 == 0 ? Color(red: 1, green: 0.1, blue: 0.15) : Color(red: 0.15, green: 0.35, blue: 1)).opacity(Calm.on ? 0.2 : 0.33).blendMode(.screen)      // (Reduce Flashing: a steady glow)
                        Text(T("JAILBREAK!")).font(display(56)).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom))
                            .shadow(color: .black, radius: 0, x: 4, y: 5).padding(.horizontal, 30).rotationEffect(.degrees(-6))
                            .scaleEffect(1.8 - 0.8 * min(1, (t - 4.0) / 0.15)).offset(y: -h * 0.05).zIndex(3)
                    }
                    VStack { Spacer(); Text(T("TAP TO SKIP")).font(.system(size: 12, weight: .bold, design: .rounded)).tracking(3).foregroundStyle(.white.opacity(0.5)).padding(.bottom, 26) }
                }
                .offset(x: shake, y: shake * 0.4)
            }
        }
        .ignoresSafeArea().allowsHitTesting(false)
    }
}

/// The quote set word by word, each one popping in as it is "typed", wrapping like a paragraph.
struct WrapWords: View {
    let words: [String], t: Double
    var body: some View {
        let counts = [3, 2, 3, 3], starts = [0, 3, 5, 8]                       // "If handsome were / a crime, / Bruce would be / in jail forever."
        let lines = (0..<counts.count).map { Array(words[starts[$0]..<min(words.count, starts[$0] + counts[$0])]) }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<lines.count, id: \.self) { l in
                HStack(spacing: 8) {
                    ForEach(0..<lines[l].count, id: \.self) { k in
                        let n = starts[l] + k, u = max(0, min(1, (t - 0.35 - Double(n) * 0.18) / 0.16))
                        Text(lines[l][k]).font(.system(size: 36, weight: .heavy).italic())
                            .foregroundStyle(LinearGradient(colors: [.white, Color(white: 0.78)], startPoint: .top, endPoint: .bottom))
                            .opacity(u).scaleEffect(1.4 - 0.4 * u, anchor: .bottomLeading).blur(radius: (1 - u) * 4)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.5)
            }
        }
    }
}

struct PauseView: View {
    let game: Game
    var body: some View {
        ZStack {
            Color.black.opacity(0.62).ignoresSafeArea()
            VStack(spacing: 18) {
                Text(T("PAUSED")).font(display(48)).foregroundStyle(.white)
                Button { game.setPaused(false) } label: {
                    Text(T("RESUME")).font(display(26)).foregroundStyle(ink).frame(width: 240, height: 62)
                        .background(LinearGradient(colors: [gold, accent], startPoint: .top, endPoint: .bottom), in: Capsule())
                }
                Button { game.quitToMenu() } label: { Text(T("QUIT TO MENU")).font(display(17)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 10).frame(width: 220, height: 46).background(.ultraThinMaterial, in: Capsule()) }
            }
        }
    }
}

/// White pop on big moments: the title landing, RUSH kicking in.
/// A city door's light over the whole screen while the place behind it is made ready (Game.doorSettle): on at once, off in a soft
/// fade. With Reduce Flashing it is a dim of the picture, not a white light.
struct DoorLight: View {
    let on: Bool
    @State private var opacity = 0.0
    var body: some View {
        (Calm.on ? Color.black : Color.white).opacity(opacity * (Calm.on ? 0.8 : 1)).ignoresSafeArea().allowsHitTesting(false)
            .onChange(of: on) { _, now in if now { opacity = 1 } else { withAnimation(.easeOut(duration: 0.35)) { opacity = 0 } } }
    }
}
struct FlashView: View {
    let trigger: Int
    @State private var opacity = 0.0
    var body: some View {
        Color.white.opacity(opacity).ignoresSafeArea().allowsHitTesting(false)
            .onChange(of: trigger) { _, _ in opacity = Calm.on ? 0.12 : 0.7; withAnimation(.easeOut(duration: Calm.on ? 0.7 : 0.5)) { opacity = 0 } }      // (Reduce Flashing: a faint glow, not a flash)
    }
}

/// Broken Game: the picture itself going wrong over the top of everything - bars of colour tearing across, patches of the
/// missing-texture checkerboard, and a frame counter that has given up. Redrawn a dozen times a second, never the same twice.
struct GlitchOverlay: View {
    let level: Double
    var body: some View {
        let calm = Calm.on                                                  // (Reduce Flashing: twice a second, fainter, no checkerboard, no white or black)
        TimelineView(.periodic(from: .now, by: calm ? 0.5 : 0.08)) { ctx in
            Canvas { g, size in
                var r = SystemRandomNumberGenerator()
                let tick = UInt64(ctx.date.timeIntervalSinceReferenceDate * (calm ? 2 : 12.5))
                var seed = tick &* 6364136223846793005 &+ 1442695040888963407
                func rnd() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double((seed >> 33) % 100_000) / 100_000 }
                _ = r.next()
                let colours: [Color] = calm ? [Color(red: 1, green: 0, blue: 0.86), Color(red: 0.2, green: 1, blue: 0.9), Color(red: 0.23, green: 1, blue: 0.42)] : [Color(red: 1, green: 0, blue: 0.86), Color(red: 0.2, green: 1, blue: 0.9), .white, .black, Color(red: 0.23, green: 1, blue: 0.42)]
                for _ in 0..<Int(level * (calm ? 4 : 12)) {                  // tears
                    let y = rnd() * size.height, h = 2 + rnd() * 16, x = rnd() < 0.5 ? 0 : rnd() * size.width * 0.6
                    g.fill(Path(CGRect(x: x, y: y, width: size.width - x, height: h)), with: .color(colours[Int(rnd() * Double(colours.count)) % colours.count].opacity((0.18 + 0.35 * rnd()) * (calm ? 0.45 : 1))))
                }
                if !calm, rnd() < level * 0.35 {                             // a patch that never loaded
                    let w = 60 + rnd() * 140, hh = 40 + rnd() * 120, x0 = rnd() * (size.width - w), y0 = rnd() * (size.height - hh), s = 14.0
                    var yy = 0.0; while yy < hh { var xx = 0.0; while xx < w { let on = (Int(xx / s) + Int(yy / s)) % 2 == 0; g.fill(Path(CGRect(x: x0 + xx, y: y0 + yy, width: s, height: s)), with: .color(on ? Color(red: 1, green: 0, blue: 0.86) : .black)); xx += s }; yy += s }
                }
                if level > 0.35 {                                            // the frame counter
                    g.draw(Text("FPS: \(Int(2 + rnd() * 7))   x: NaN").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundColor(Color(red: 0.23, green: 1, blue: 0.42)), at: CGPoint(x: 92, y: 64))
                }
                if rnd() < level * 0.12 {
                    g.draw(Text("ERROR 0x\(String(Int(rnd() * 65535), radix: 16, uppercase: true))").font(.system(size: 22, weight: .black, design: .monospaced)).foregroundColor(.red), at: CGPoint(x: size.width * (0.2 + rnd() * 0.6), y: size.height * (0.25 + rnd() * 0.5)))
                }
            }
        }
        .ignoresSafeArea()
    }
}

/// Broken Game: the game rebooting - black, the boot lines typing themselves out, then the world back, clean.
struct RebootOverlay: View {
    let count: Int
    @State private var from: Date?
    private let lines = ["BRUCE OS v27.0", "memory check ........ OK", "textures ............ reloading", "gravity ............. OK", "loading world ....... 99%", "loading world ....... 100%", "> run"]
    // The clock runs only while a reboot is on the screen (1.1). It used to run always - every frame of every run, every city and
    // the menu - drawing nothing, and each tick had the whole screen laid out again from the top (the HUD and its three sizes of
    // letter slots with it): a fifth of a core, all the time, for an overlay that shows for 1.6 s in one world.
    var body: some View {
        ZStack {
            if let from {
                TimelineView(.animation) { ctx in
                    let t = ctx.date.timeIntervalSince(from)
                    if t < 1.6 {
                        ZStack(alignment: .topLeading) {
                            Color.black
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(Array(lines.prefix(Int(t / 0.17) + 1).enumerated()), id: \.offset) { _, l in Text(l).font(.system(size: 15, weight: .bold, design: .monospaced)).foregroundStyle(Color(red: 0.23, green: 1, blue: 0.42)) }
                            }
                            .padding(.top, 120).padding(.leading, 28)
                        }
                        .opacity(t > 1.3 ? (1.6 - t) / 0.3 : Calm.on ? min(1, t / 0.25) : 1)      // (Reduce Flashing: it fades in, not cuts)
                        .ignoresSafeArea()
                    }
                }
            }
        }
        .onChange(of: count) { _, _ in
            let start = Date(); from = start
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { if from == start { from = nil } }      // over: the clock stops with it
        }
    }
}

/// The 3-2-1 before a paused run goes on: each number lands big and fades, then GO!
struct CountdownView: View {
    let n: Int
    @State private var pop = false
    var body: some View {
        Text(n > 0 ? "\(n)" : T("GO!")).font(display(n > 0 ? 120 : 84)).foregroundStyle(n > 0 ? .white : gold)
            .shadow(color: .black.opacity(0.6), radius: 0, x: 3, y: 5).shadow(color: accent.opacity(0.8), radius: 18)
            .scaleEffect(pop ? 1 : 1.8).opacity(pop ? 1 : 0)
            .id(n)
            .onAppear { pop = false; withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { pop = true } }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black.opacity(n > 0 ? 0.25 : 0))
    }
}
