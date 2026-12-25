// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI
import AVFoundation

// PLAY WITH BRUCE (1.1). It began as "Talk to Bruce", a list of questions to ask him; his wish of 2026-11-23 turned it into a toy:
// "when you touch Bruce he speaks or does something - and delete the Ask Bruce texts". A sideways swipe on the menu (off him: on him
// it still turns him round) or its button brings the camera in on him alone, full length, and then he is played with by touch:
//   a tap on his hair, face, chest, belly, a hand, a leg or a foot - each has its own things he says and does, in turn;
//   three knocks on the head in a row and down he goes, and gets up again;
//   a finger stroked over his hair - he likes that;
//   a finger held on him - he dances; dragged sideways - he turns; swiped down - a backflip; the phone shaken - an earthquake;
//   and five buttons down the side: dance, flip, spin, run, and the next outfit he owns.
// What he says comes up in the bubble over his head. Every line has a key, and a sound file of that name in the app ("v_<key>.m4a",
// .mp3, .wav or .caf) is played as his voice when the line is said: with none there he makes the game's own sounds instead - so his
// recorded lines only have to be dropped in (BruceRun/Voice/). Nothing is listened to and nothing leaves the phone.
enum Talk {
    /// Where he can be touched.
    enum Part { case hair, face, chest, belly, hand, leg, foot }
    /// Something he says, and what he does with it: the move, the face he pulls, the sound when there is no voice for it yet, how long
    /// he keeps it up, and how high he hops.
    struct Line {
        let key: String, text: String, move: Move
        var face: String? = nil, sfx: SFX = .tap, hold: Float = 1.7, hop: Float = 0, heavy = false
    }
    static let lines: [Part: [Line]] = [
        .hair: [Line(key: "hair1", text: "Not the hair!", move: .tantrum, face: "shock", sfx: .stumble, heavy: true),
                Line(key: "hair2", text: "Do you know how long this hair takes?", move: .why, hold: 2.1),
                Line(key: "hair3", text: "Ow! My head!", move: .dizzy, face: "shock", sfx: .crash, heavy: true)],
        .face: [Line(key: "face1", text: "Not the face! It's insured.", move: .tantrum, face: "shock", sfx: .crash, heavy: true),
                Line(key: "face2", text: "Careful, that's a national treasure.", move: .why, hold: 2.1),
                Line(key: "face3", text: "You poked me in the handsome.", move: .dizzy, face: "shock", sfx: .stumble, heavy: true)],
        .chest: [Line(key: "chest1", text: "Hey! Personal space!", move: .shrug),
                 Line(key: "chest2", text: "That's my heart. It beats for me.", move: .cheer, face: "smile", sfx: .heart, hold: 2.1),
                 Line(key: "chest3", text: "Oof!", move: .stumble, face: "shock", sfx: .stumble, hold: 1.0, heavy: true)],
        .belly: [Line(key: "belly1", text: "Hahaha! Stop! That tickles!", move: .shrug, face: "smile", sfx: .bounce, hop: 0.12),
                 Line(key: "belly2", text: "Hehe... no more, please!", move: .cheer, face: "smile", sfx: .bounce, hop: 0.12),
                 Line(key: "belly3", text: "Oof! Right in the lunch.", move: .stumble, face: "shock", sfx: .stumble, hold: 1.2, heavy: true)],
        .hand: [Line(key: "hand1", text: "High five!", move: .wave, face: "smile", sfx: .best),
                Line(key: "hand2", text: "Feel that? Pure muscle.", move: .cheer, face: "smile"),
                Line(key: "hand3", text: "Handshakes are 10 coins.", move: .wave)],
        .leg: [Line(key: "leg1", text: "Hey! Those are my running legs!", move: .why),
               Line(key: "leg2", text: "These legs ran ten thousand metres.", move: .cheer, face: "smile", hold: 2.1)],
        .foot: [Line(key: "foot1", text: "Ow ow ow! My foot!", move: .air, face: "shock", sfx: .jump, hold: 0.9, hop: 0.45, heavy: true),
                Line(key: "foot2", text: "Do NOT touch the shoes.", move: .tantrum, sfx: .stumble),
                Line(key: "foot3", text: "That tickles! Hehe!", move: .air, face: "smile", sfx: .bounce, hold: 0.9, hop: 0.3)],
    ]
    /// Stroked on the hair.
    static let pet: [Line] = [Line(key: "pet1", text: "Mmm... OK, that's nice.", move: .idle, face: "smile", sfx: .heart, hold: 2.0),
                              Line(key: "pet2", text: "Keep going. I deserve this.", move: .cheer, face: "smile", sfx: .heart, hold: 2.0),
                              Line(key: "pet3", text: "Purr... I mean, ahem.", move: .shrug, face: "smile", sfx: .heart, hold: 2.0)]
    /// Three knocks on the head: down - and up again.
    static let down = Line(key: "down", text: "I'm down! I'm down!", move: .dizzy, face: "shock", sfx: .crash, hold: 2.6, heavy: true)
    static let up = Line(key: "up", text: "OK. I'm back. Still handsome.", move: .shrug, face: "smile", sfx: .power, hold: 2.0)
    /// Poked without a rest.
    static let enough = Line(key: "enough", text: "OK, OK! Enough!", move: .tantrum, face: "shock", sfx: .stumble, hold: 2.0, heavy: true)
    /// Coming in, in turn.
    static let hello: [Line] = [Line(key: "hello1", text: "Hi! Poke me. Gently.", move: .wave, face: "smile"),
                                Line(key: "hello2", text: "It's playtime!", move: .cheer, face: "smile"),
                                Line(key: "hello3", text: "Go on. Try my hair. I dare you.", move: .wave, hold: 2.1)]
    /// Left alone, in turn.
    static let idle: [Line] = [Line(key: "idle1", text: "Touch me. I dare you.", move: .wave),
                               Line(key: "idle2", text: "*yawn*", move: .shrug, hold: 2.0),
                               Line(key: "idle3", text: "I'm waiting...", move: .shrug, hold: 2.0)]
    // the side buttons (the dance, the flip, the spin and a new outfit say the lines the menu already has)
    static let run = Line(key: "run", text: "Catch me if you can!", move: .run, face: "smile", sfx: .go, hold: 2.6)
    static let dance = Line(key: "dance", text: "Let's dance!", move: .cheer, face: "smile", sfx: .power)
    static let spin = Line(key: "spin", text: "360 degrees of pure handsome.", move: .cheer, face: "smile", sfx: .whoosh, hold: 2.1)
    static let oneOutfit = Line(key: "oneoutfit", text: "This is all I own. Buy me something nice.", move: .shrug, hold: 2.3)
    static let look = Line(key: "look", text: "How do I look?", move: .cheer, face: "smile", sfx: .power)
    static let flip: [Line] = [Line(key: "flip1", text: "Watch this!", move: .flip, sfx: .flip), Line(key: "flip2", text: "Like this?", move: .flip, sfx: .flip), Line(key: "flip3", text: "Ta-da!", move: .flip, sfx: .flip)]
    static let quake = Line(key: "quake", text: "Whoa! Earthquake!", move: .dizzy, face: "shock", sfx: .stumble, heavy: true)
    /// Every line there is, for the list of what to record.
    static var all: [Line] { [Part.hair, .face, .chest, .belly, .hand, .leg, .foot].flatMap { lines[$0] ?? [] } + pet + [down, up, enough] + hello + idle + [run, dance, spin, oneOutfit, look] + flip + [quake] }

    /// The part of him a touch is on: `v` how far down him it is (0 the top of his head, 1 his soles), `dx` how far to the side of
    /// his middle, both as a share of his height on the screen. Nil off him.
    static func part(v: CGFloat, dx: CGFloat) -> Part? {                    // (measured on him standing: his hands hang beside the top of his legs, to 0.61 of the way down)
        switch v {
        case ..<(-0.04): return nil
        case ..<0.05: return dx < 0.09 ? .hair : nil
        case ..<0.155: return dx < 0.08 ? .face : nil
        case ..<0.34: return dx < 0.09 ? .chest : dx < 0.2 ? .hand : nil
        case ..<0.5: return dx < 0.09 ? .belly : dx < 0.21 ? .hand : nil
        case ..<0.64: return dx < 0.105 ? .leg : dx < 0.22 ? .hand : nil
        case ..<0.93: return dx < 0.12 ? .leg : nil
        case ..<1.06: return dx < 0.14 ? .foot : nil
        default: return nil
        }
    }
}

/// His voice: a line's recording, if the app has one (see the top of this file). Played on the main thread.
enum Voice {
    private static var players: [String: AVAudioPlayer] = [:], missing: Set<String> = []
    private static var speaking: AVAudioPlayer?
    private static func file(_ key: String) -> URL? { ["m4a", "mp3", "wav", "caf", "aac"].lazy.compactMap { Bundle.main.url(forResource: "v_" + key, withExtension: $0) }.first }
    /// How long each line's recording runs, in seconds (none for a line without one). Read once, and then safe from any thread.
    static let lengths: [String: Float] = {
        var out: [String: Float] = [:]
        for k in Talk.all.map(\.key) { if let url = file(k), let f = try? AVAudioFile(forReading: url) { out[k] = Float(Double(f.length) / f.processingFormat.sampleRate) } }
        return out
    }()
    /// His recordings read and their players made ahead of time, on a background thread (1.1 round 9: opening the play with him
    /// read all 41 files on the main thread, and the first time each line was said its player was made there too - a stall each
    /// time). Called a few seconds after launch and again when the play opens; from the main thread only.
    private static var warmed = false
    static func warm() {
        guard !warmed else { return }; warmed = true
        DispatchQueue.global(qos: .utility).async {
            _ = lengths
            var made: [String: AVAudioPlayer] = [:]
            for k in Talk.all.map(\.key) { if let url = file(k), let p = try? AVAudioPlayer(contentsOf: url) { made[k] = p } }
            DispatchQueue.main.async { for (k, p) in made where players[k] == nil { players[k] = p } }
        }
    }
    /// How long a line will be heard for: its recording's length - 0 with no recording, or with the sound off.
    static func length(_ key: String) -> Float {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "voiceHold") { return lengths[key] ?? 0 }      // `-voiceHold YES` (testing): as with the sound on, in a silent test
        #endif
        return Sound.shared.enabled ? lengths[key] ?? 0 : 0
    }
    /// Plays the recording for a line: false if there is none (or the sound is off).
    static func play(_ key: String) -> Bool {
        guard Sound.shared.enabled, !missing.contains(key) else { return false }
        if players[key] == nil {
            guard let url = file(key), let p = try? AVAudioPlayer(contentsOf: url) else { missing.insert(key); return false }
            p.prepareToPlay(); players[key] = p
        }
        guard let p = players[key] else { return false }
        speaking?.stop(); p.currentTime = 0; speaking = p                   // one line at a time: a new one cuts the last short
        #if DEAFTEST
        p.volume = 0
        #endif
        return p.play()
    }
    static func hush() { speaking?.stop(); speaking = nil }
    #if DEBUG
    /// `-voiceTest YES` (testing): which lines have a recording in the app that loads - nothing is played.
    static func check() {
        let found = Talk.all.map(\.key).filter { k in ["m4a", "mp3", "wav", "caf", "aac"].contains { Bundle.main.url(forResource: "v_" + k, withExtension: $0).flatMap { try? AVAudioPlayer(contentsOf: $0) } != nil } }
        NSLog("BR voice: %d of %d lines have a recording: %@", found.count, Talk.all.count, found.joined(separator: " "))
    }
    #endif
}

/// The play with him on screen: the way back, the five buttons down the side, and a word on what to try. He himself is the game's
/// scene behind this, and every touch on him goes to it (TouchView).
struct TalkView: View {
    let game: Game
    @ObservedObject var state: GameState
    @State private var shown = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(T("PLAY WITH BRUCE")).font(display(20)).foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 0, x: 1.5, y: 2).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 96)
                HStack {
                    Button { game.setTalk(false) } label: {
                        Label(T("BACK"), systemImage: "chevron.left").font(.system(size: 13, weight: .black, design: .rounded)).foregroundStyle(.white)
                            .padding(.horizontal, 12).frame(height: 34).background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(Press())
                    Spacer()
                }
            }
            .padding(.horizontal, 16).padding(.top, 8)
            Spacer(minLength: 0)
            HStack(alignment: .bottom) {
                Spacer(minLength: 0)
                VStack(spacing: 10) {                                       // what else he does: a button each
                    act("music.note", "DANCE", .dance)
                    act("figure.gymnastics", "FLIP", .flip)
                    act("arrow.triangle.2.circlepath", "SPIN", .spin)
                    act("figure.run", "RUN", .run)
                    act("tshirt.fill", "OUTFIT", .outfit)
                }
                .padding(.trailing, 12)
                .offset(x: shown ? 0 : 80)
            }
            .padding(.bottom, 18)
            Text(T("Tap his head, belly, hands and feet  ·  stroke his hair  ·  hold him to dance"))
                .font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                .padding(.horizontal, 16).padding(.vertical, 9).background(.ultraThinMaterial, in: Capsule())
                .padding(.horizontal, 20).padding(.bottom, 14)
                .allowsHitTesting(false)
        }
        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.8).delay(0.15)) { shown = true } }
    }
    private func act(_ icon: String, _ name: String, _ a: Game.TalkAct) -> some View {
        Button { game.talkAct(a) } label: {
            VStack(spacing: 1) {
                Image(systemName: icon).font(.system(size: 18, weight: .black))
                Text(T(name)).font(.system(size: 8, weight: .black, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(.white).frame(width: 54, height: 54)
            .background(.ultraThinMaterial, in: Circle()).overlay(Circle().stroke(gold.opacity(0.55), lineWidth: 1.5)).shadow(color: .black.opacity(0.3), radius: 6)
        }
        .buttonStyle(Press())
    }
}
