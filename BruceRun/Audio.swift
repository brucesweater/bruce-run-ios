// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import AVFoundation

/// Runs `work`, catching an Objective-C exception instead of crashing (BRCatch, in ObjC.m): false if it threw. Looked up by name at
/// run time, so no bridging header is needed; if the class were somehow missing, the work is simply done unguarded.
func objcTry(_ work: @escaping () -> Void) -> Bool {
    guard let cls = NSClassFromString("BRCatch") else { work(); return true }
    let block: @convention(block) () -> Void = work
    return (cls as AnyObject).perform(NSSelectorFromString("run:"), with: unsafeBitCast(block, to: AnyObject.self)) == nil
}
import UIKit

// Every sound in the game is synthesised here when the app starts: no audio files to ship or license.

enum SFX: Hashable { case jump, flip, land, slide, lane, stumble, crash, mantle, wall, bounce, rush, step, tap, best, whoosh, impact, go, fall, roll, power, powerEnd, shield, jet, riser, heart, sad, firework, freeze, handsome, warp, legend
    case orb(Int), key(Int) }

final class Sound {
    static let shared = Sound()
    private let engine = AVAudioEngine()
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private let music = AVAudioPlayerNode()
    private let tempo = AVAudioUnitVarispeed()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
    private var buffers: [SFX: AVAudioPCMBuffer] = [:]
    private var musicBuffer: AVAudioPCMBuffer?
    private var tunes: [Int: AVAudioPCMBuffer] = [:], tuneWanted = -1      // every city has its own music: composed when first needed, a few kept
    private let lock = NSLock()
    private var ready = false
    private var held = false, stale = false      // held: paused by the game. stale: something outside stopped the engine, so the players need starting afresh
    private let sr: Float = 44100

    var enabled = UserDefaults.standard.object(forKey: "sound") == nil || UserDefaults.standard.bool(forKey: "sound") {      // on unless turned off (bool(forKey:) also reads a `-sound NO` launch argument)
        didSet { UserDefaults.standard.set(enabled, forKey: "sound"); engine.mainMixerNode.outputVolume = enabled ? 1 : 0 }
    }

    func start() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])       // playback, not ambient: the game is heard even with the phone's silent switch on
        try? AVAudioSession.sharedInstance().setActive(true)
        for _ in 0..<12 { let p = AVAudioPlayerNode(); engine.attach(p); engine.connect(p, to: engine.mainMixerNode, format: format); voices.append(p) }
        engine.attach(music); engine.attach(tempo)
        engine.connect(music, to: tempo, format: format); engine.connect(tempo, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = enabled ? 1 : 0
        #if DEAFTEST
        engine.mainMixerNode.outputVolume = 0              // test builds only (-D DEAFTEST): everything runs as with the sound on, and nothing is heard
        #endif
        // A phone call, an alarm, Siri, headphones going in or coming out, or simply leaving the app and coming back: each of these stops
        // the engine, and it stays stopped unless the game starts it again. Without this the game is silent until it is relaunched.
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt, AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            self?.wake(force: true)
        }
        nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in self?.wake(force: true) }
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.wake(force: false) }
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let made = buildEffects()
            lock.lock(); buffers = made; lock.unlock()
            DispatchQueue.main.async { [self] in ready = true; wake(force: true) }           // the effects first, so the menu can be heard at once
        }
        music.volume = 0
        setTune(Theme.index)
    }

    func play(_ s: SFX, volume: Float = 1) {
        guard ready, enabled else { return }
        lock.lock(); let b = buffers[s]; let p = voices[nextVoice]; nextVoice = (nextVoice + 1) % voices.count; lock.unlock()
        guard let b else { return }
        p.volume = volume
        p.scheduleBuffer(b, at: nil, options: .interrupts)
    }

    /// Music level and speed follow the game: quiet in menus, faster as he runs faster.
    func setMusic(volume: Float, rate: Float) {                         // (set only when it changes: setting the speed every frame kept the audio unit busy for nothing)
        if music.volume != volume { music.volume = volume }
        if tempo.rate != 1 { tempo.rate = 1 }
    }
    /// How far into its loop the music playing now is, in seconds (nil when nothing is playing): The Song Is the World keeps its beat.
    func musicTime() -> Double? {
        guard ready, music.isPlaying, let buf = musicBuffer, let now = music.lastRenderTime, now.isSampleTimeValid, let pt = music.playerTime(forNodeTime: now), pt.sampleTime >= 0 else { return nil }
        return Double(pt.sampleTime).truncatingRemainder(dividingBy: Double(buf.frameLength)) / pt.sampleRate
    }
    static let songBPM: Float = 120                                        // The Song Is the World's tempo: its towers and its falling notes keep to it      // the rate is no longer followed: speeding a tune up raises its pitch, and a melody sounds wrong that way
    func pause(_ on: Bool) {
        if on { held = true; engine.pause(); return }
        held = false
        if stale { wake(force: true) } else if ready { try? engine.start() }
    }

    /// Brings the sound back after something outside the game stopped it. While the game itself is paused it only makes a note, and
    /// the players are started afresh when the game carries on.
    private func wake(force: Bool) {
        guard ready else { return }
        if held { stale = true; return }
        try? AVAudioSession.sharedInstance().setActive(true)
        let down = !engine.isRunning
        if down { guard (try? engine.start()) != nil else { stale = true; return } }
        #if DEBUG
        NSLog("BR audio wake: forced %d, engine was down %d, stale %d", force ? 1 : 0, down ? 1 : 0, stale ? 1 : 0)
        #endif
        guard force || down || stale else { return }
        stale = false
        // A player may only be started while the engine is running: otherwise it raises an exception that Swift cannot catch, and the game
        // would crash. The engine can be stopped from outside at any moment (that is what brought us here), so it is checked again before
        // every single call, and if it has gone the whole thing is tried again in a second.
        for p in voices { guard playable(p) else { return again() }; p.stop(); guard objcTry({ p.play() }) else { return again() } }
        guard playable(music) else { return again() }
        music.stop()
        if let loop = musicBuffer { music.scheduleBuffer(loop, at: nil, options: .loops); guard playable(music) else { return again() }; if !objcTry({ [music] in music.play() }) { again() } }
    }
    /// Whether a player can be started this instant: the engine running, and the player still wired into it (a change of audio
    /// hardware can leave a node cut off, and starting one in that state is the other way to raise the exception).
    private func playable(_ n: AVAudioNode) -> Bool { engine.isRunning && n.engine === engine && !engine.outputConnectionPoints(for: n, outputBus: 0).isEmpty }
    private func again() { stale = true; DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.wake(force: false) } }

    // MARK: Synthesis

    private enum Wave { case sine, square, saw, tri }
    private func osc(_ w: Wave, _ ph: Float) -> Float {
        let x = ph - floor(ph)
        switch w { case .sine: return sin(2 * .pi * x); case .square: return x < 0.5 ? 1 : -1; case .saw: return 2 * x - 1; case .tri: return 4 * abs(x - 0.5) - 1 }
    }
    /// Pitched tone sweeping f0 -> f1 with a fast attack and exponential decay.
    private func tone(_ out: inout [Float], at: Float = 0, dur: Float, f0: Float, f1: Float, wave: Wave = .sine, vol: Float, decay: Float = 5, attack: Float = 0.004) {
        let start = Int(at * sr), n = Int(dur * sr); var ph: Float = 0
        if out.count < start + n { out += [Float](repeating: 0, count: start + n - out.count) }
        for i in 0..<n {
            let t = Float(i) / sr, u = t / dur
            ph += (f0 * pow(f1 / f0, u)) / sr
            let env = min(1, t / attack) * exp(-decay * u) * min(1, (dur - t) / 0.01)
            out[start + i] += osc(wave, ph) * env * vol
        }
    }
    /// Filtered noise: the low-pass cutoff sweeps c0 -> c1. shape 0 = punchy decay, 1 = swell in and out.
    private func noise(_ out: inout [Float], at: Float = 0, dur: Float, c0: Float, c1: Float, vol: Float, shape: Float = 0, decay: Float = 5) {
        let start = Int(at * sr), n = Int(dur * sr); var y: Float = 0
        if out.count < start + n { out += [Float](repeating: 0, count: start + n - out.count) }
        for i in 0..<n {
            let u = Float(i) / Float(n), fc = c0 * pow(c1 / c0, u), a = 1 - exp(-2 * .pi * fc / sr)
            y += a * (Float.random(in: -1...1) - y)
            let env = shape > 0.5 ? sin(.pi * u) : min(1, u * 200) * exp(-decay * u)
            out[start + i] += y * env * vol
        }
    }
    private func buffer(_ mono: [Float], pan: Float = 0) -> AVAudioPCMBuffer {
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(1, mono.count)))!
        b.frameLength = AVAudioFrameCount(mono.count)
        let l = b.floatChannelData![0], r = b.floatChannelData![1]
        for i in 0..<mono.count { let v = tanh(mono[i]); l[i] = v * (1 - max(0, pan)); r[i] = v * (1 + min(0, pan)) }
        return b
    }

    private func buildEffects() -> [SFX: AVAudioPCMBuffer] {
        var d: [SFX: AVAudioPCMBuffer] = [:]
        func make(_ s: SFX, _ build: (inout [Float]) -> Void) { var a: [Float] = []; build(&a); d[s] = buffer(a) }
        make(.jump) { a in tone(&a, dur: 0.17, f0: 250, f1: 640, vol: 0.4, decay: 4); noise(&a, dur: 0.13, c0: 900, c1: 2600, vol: 0.18, shape: 1) }
        make(.flip) { a in noise(&a, dur: 0.38, c0: 500, c1: 4200, vol: 0.4, shape: 1); tone(&a, dur: 0.3, f0: 480, f1: 1150, vol: 0.22, decay: 3) }
        make(.land) { a in tone(&a, dur: 0.16, f0: 130, f1: 52, vol: 0.75, decay: 6); noise(&a, dur: 0.07, c0: 1400, c1: 500, vol: 0.3) }
        make(.roll) { a in noise(&a, dur: 0.34, c0: 700, c1: 1800, vol: 0.38, shape: 1); tone(&a, dur: 0.12, f0: 110, f1: 60, vol: 0.5, decay: 6); tone(&a, at: 0.2, dur: 0.1, f0: 100, f1: 60, vol: 0.35, decay: 6) }
        make(.slide) { a in noise(&a, dur: 0.55, c0: 2600, c1: 700, vol: 0.42, shape: 1) }
        make(.lane) { a in noise(&a, dur: 0.1, c0: 1800, c1: 3600, vol: 0.2, shape: 1) }
        make(.stumble) { a in tone(&a, dur: 0.2, f0: 190, f1: 85, wave: .square, vol: 0.28, decay: 5); noise(&a, dur: 0.12, c0: 2200, c1: 600, vol: 0.4) }
        make(.crash) { a in noise(&a, dur: 0.7, c0: 5200, c1: 180, vol: 0.9, decay: 4); tone(&a, dur: 0.6, f0: 160, f1: 38, vol: 0.9, decay: 4); tone(&a, at: 0.05, dur: 0.3, f0: 420, f1: 90, wave: .saw, vol: 0.25, decay: 6) }
        make(.mantle) { a in tone(&a, dur: 0.07, f0: 210, f1: 120, vol: 0.5, decay: 6); tone(&a, at: 0.1, dur: 0.07, f0: 190, f1: 110, vol: 0.45, decay: 6); noise(&a, at: 0.16, dur: 0.2, c0: 800, c1: 2000, vol: 0.2, shape: 1) }
        make(.wall) { a in for i in 0..<5 { noise(&a, at: Float(i) * 0.1, dur: 0.05, c0: 1600, c1: 700, vol: 0.34); tone(&a, at: Float(i) * 0.1, dur: 0.05, f0: 170, f1: 110, vol: 0.25, decay: 6) } }
        make(.bounce) { a in tone(&a, dur: 0.34, f0: 170, f1: 760, wave: .tri, vol: 0.5, decay: 2.5); tone(&a, dur: 0.34, f0: 340, f1: 1520, vol: 0.18, decay: 3) }
        make(.rush) { a in tone(&a, dur: 0.5, f0: 220, f1: 880, wave: .saw, vol: 0.2, decay: 0.5); noise(&a, dur: 0.5, c0: 600, c1: 6000, vol: 0.25, shape: 1)
            for (i, f) in [880, 1108.7, 1318.5, 1760].enumerated() { tone(&a, at: 0.45 + Float(i) * 0.012, dur: 0.6, f0: Float(f), f1: Float(f), wave: .tri, vol: 0.18, decay: 4) } }
        make(.step) { a in noise(&a, dur: 0.05, c0: 900, c1: 380, vol: 0.2) }
        make(.tap) { a in tone(&a, dur: 0.05, f0: 660, f1: 660, vol: 0.3, decay: 4); tone(&a, at: 0.045, dur: 0.07, f0: 990, f1: 990, vol: 0.3, decay: 4) }
        make(.best) { a in for (i, f) in [523.25, 659.25, 783.99, 1046.5, 1318.5].enumerated() { tone(&a, at: Float(i) * 0.09, dur: 0.35, f0: Float(f), f1: Float(f), wave: .tri, vol: 0.32, decay: 4) } }
        make(.whoosh) { a in noise(&a, dur: 1.1, c0: 250, c1: 5200, vol: 0.5, shape: 1) }
        make(.impact) { a in tone(&a, dur: 1.1, f0: 78, f1: 40, vol: 1.0, decay: 4); noise(&a, dur: 0.5, c0: 6000, c1: 300, vol: 0.55, decay: 5)
            for f in [220, 261.63, 329.63, 440] { tone(&a, dur: 1.3, f0: Float(f), f1: Float(f), wave: .saw, vol: 0.09, decay: 3) } }
        make(.go) { a in tone(&a, dur: 0.16, f0: 880, f1: 880, wave: .tri, vol: 0.35, decay: 3); tone(&a, at: 0.02, dur: 0.2, f0: 1318.5, f1: 1318.5, vol: 0.25, decay: 3) }
        make(.fall) { a in tone(&a, dur: 0.95, f0: 820, f1: 170, vol: 0.3, decay: 1.2); noise(&a, dur: 0.9, c0: 400, c1: 2400, vol: 0.2, shape: 1) }
        make(.power) { a in for (i, f) in [659.25, 880, 1108.73, 1318.51, 1760].enumerated() { tone(&a, at: Float(i) * 0.045, dur: 0.3, f0: Float(f), f1: Float(f), wave: .tri, vol: 0.3, decay: 4) }
            noise(&a, dur: 0.35, c0: 3000, c1: 9000, vol: 0.12, shape: 1) }
        make(.powerEnd) { a in tone(&a, dur: 0.14, f0: 880, f1: 700, wave: .tri, vol: 0.28, decay: 3); tone(&a, at: 0.12, dur: 0.22, f0: 587.33, f1: 420, wave: .tri, vol: 0.28, decay: 3) }
        make(.shield) { a in noise(&a, dur: 0.4, c0: 7000, c1: 1200, vol: 0.6, decay: 5); tone(&a, dur: 0.35, f0: 520, f1: 130, wave: .saw, vol: 0.3, decay: 4)
            for (i, f) in [1568, 2093, 2637].enumerated() { tone(&a, at: 0.03 * Float(i), dur: 0.25, f0: Float(f), f1: Float(f) * 0.9, vol: 0.14, decay: 6) } }
        make(.jet) { a in noise(&a, dur: 1.1, c0: 300, c1: 3800, vol: 0.5, shape: 1); tone(&a, dur: 1.0, f0: 70, f1: 190, wave: .saw, vol: 0.3, decay: 1); tone(&a, at: 0.1, dur: 0.5, f0: 440, f1: 1320, vol: 0.14, decay: 2) }
        make(.riser) { a in noise(&a, dur: 1.25, c0: 300, c1: 7000, vol: 0.4, shape: 1); tone(&a, dur: 1.25, f0: 110, f1: 880, wave: .saw, vol: 0.15, decay: 0.3); tone(&a, dur: 1.25, f0: 55, f1: 220, vol: 0.3, decay: 0.3) }
        make(.freeze) { a in tone(&a, dur: 0.16, f0: 1500, f1: 180, wave: .saw, vol: 0.32, decay: 2); noise(&a, dur: 0.06, c0: 7000, c1: 3000, vol: 0.4); tone(&a, at: 0.16, dur: 0.5, f0: 60, f1: 40, vol: 0.9, decay: 5) }
        make(.warp) { a in                                              // a whoosh up through the pitch, and a boom as he comes out the far side
            noise(&a, dur: 0.9, c0: 200, c1: 6500, vol: 0.45, shape: 1); tone(&a, dur: 0.9, f0: 90, f1: 1400, wave: .saw, vol: 0.2, decay: 1.5)
            tone(&a, at: 0.85, dur: 0.5, f0: 1400, f1: 180, vol: 0.5, decay: 3)
        }
        make(.legend) { a in                                            // the fanfare for the top show: a rising run of bells over a low chord
            for (i, f) in ([392, 523.25, 659.25, 783.99, 1046.5, 1318.5, 1568, 2093] as [Float]).enumerated() { tone(&a, at: Float(i) * 0.06, dur: 0.5, f0: f, f1: f, wave: .tri, vol: 0.2, decay: 2.5) }
            for f in [261.63, 392, 523.25] as [Float] { tone(&a, at: 0.5, dur: 1.4, f0: f, f1: f, wave: .saw, vol: 0.08, decay: 1.6) }
        }
        make(.handsome) { a in                                           // a fanfare: up the major chord, then all of it at once
            for (i, f) in ([523.25, 659.25, 783.99, 1046.5, 1318.5, 1568] as [Float]).enumerated() { tone(&a, at: Float(i) * 0.07, dur: 0.3, f0: f, f1: f, wave: .saw, vol: 0.16, decay: 3); tone(&a, at: Float(i) * 0.07, dur: 0.3, f0: f, f1: f, wave: .tri, vol: 0.22, decay: 3) }
            for f in [523.25, 659.25, 783.99, 1046.5] as [Float] { tone(&a, at: 0.46, dur: 0.9, f0: f, f1: f, wave: .tri, vol: 0.2, decay: 2.5) }
            noise(&a, at: 0.42, dur: 0.6, c0: 4000, c1: 9000, vol: 0.14, shape: 1) }
        make(.heart) { a in tone(&a, dur: 0.18, f0: 74, f1: 46, vol: 1.0, decay: 6); tone(&a, at: 0.24, dur: 0.2, f0: 66, f1: 42, vol: 0.8, decay: 6) }
        make(.sad) { a in                                                // the sad trombone: three falling notes and a long droop
            for (i, f) in ([311.13, 293.66, 277.18] as [Float]).enumerated() { tone(&a, at: Float(i) * 0.34, dur: 0.3, f0: f, f1: f * 0.97, wave: .saw, vol: 0.2, decay: 1.5, attack: 0.03); tone(&a, at: Float(i) * 0.34, dur: 0.3, f0: f / 2, f1: f / 2 * 0.97, vol: 0.25, decay: 1.5, attack: 0.03) }
            tone(&a, at: 1.02, dur: 1.1, f0: 261.63, f1: 196, wave: .saw, vol: 0.22, decay: 1.2, attack: 0.04); tone(&a, at: 1.02, dur: 1.1, f0: 130.8, f1: 98, vol: 0.28, decay: 1.2, attack: 0.04) }
        make(.firework) { a in noise(&a, dur: 0.4, c0: 3200, c1: 260, vol: 0.34, decay: 6); tone(&a, dur: 0.3, f0: 120, f1: 50, vol: 0.4, decay: 6)
            for i in 0..<6 { noise(&a, at: 0.18 + Float(i) * 0.07, dur: 0.04, c0: 6000, c1: 3000, vol: 0.1) } }
        for (i, f) in ([523.25, 587.33, 659.25, 698.46, 783.99, 880, 987.77] as [Float]).enumerated() {      // the piano keys of The Song Is the World: C to B, a soft hammer and a ring
            make(.key(i)) { a in tone(&a, dur: 0.6, f0: f, f1: f, wave: .tri, vol: 0.22, decay: 4.5); tone(&a, dur: 0.4, f0: f * 2, f1: f * 2, vol: 0.07, decay: 7); tone(&a, dur: 0.05, f0: f * 4, f1: f * 4, vol: 0.04, decay: 30) }
        }
        let scale: [Float] = [880, 987.77, 1108.73, 1318.51, 1479.98, 1760, 1975.53, 2217.46]            // orb pickups climb a scale while you keep a streak
        for (i, f) in scale.enumerated() { make(.orb(i)) { a in tone(&a, dur: 0.24, f0: f, f1: f, vol: 0.3, decay: 5); tone(&a, dur: 0.2, f0: f * 2, f1: f * 2, vol: 0.12, decay: 6); tone(&a, dur: 0.1, f0: f * 3, f1: f * 3, vol: 0.05, decay: 8) } }
        return d
    }

    /// Eight-bar loop: kick, clap, hats, a pumping bass and an arpeggio over Am - F - C - G.
}

enum Haptics {
    /// A tap of the Taptic Engine - felt at once (1.1: "the feel is stiff"). Until then every tap made a new generator and asked for
    /// its tap a turn of the run loop later: the engine had to wake first, so the tap came late - after the eye had the landing - or
    /// faint. Now one generator of each strength is kept and kept awake (`prepare` after each tap), and a call from the main thread
    /// (every touch is) is played there and then.
    @MainActor private static var taps: [Int: UIImpactFeedbackGenerator] = [:]
    @MainActor private static func play(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let g = taps[style.rawValue] ?? { let g = UIImpactFeedbackGenerator(style: style); taps[style.rawValue] = g; return g }()
        g.impactOccurred(); g.prepare()
    }
    static func tap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        if Thread.isMainThread { MainActor.assumeIsolated { play(style) } } else { DispatchQueue.main.async { play(style) } }
    }
    /// Wakes the engine before the first tap of a game, so that one is not late either.
    static func ready() { DispatchQueue.main.async { for s in [UIImpactFeedbackGenerator.FeedbackStyle.light, .medium, .heavy] { let g = taps[s.rawValue] ?? UIImpactFeedbackGenerator(style: s); taps[s.rawValue] = g; g.prepare() } } }
    static func fail() { DispatchQueue.main.async { UINotificationFeedbackGenerator().notificationOccurred(.error) } }
    static func win() { DispatchQueue.main.async { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
}

// MARK: - A tune for every city

extension Sound {
    /// Changes the music to city `i`'s. It is composed on a background queue the first time it is wanted, then swapped in.
    /// Composes a city's music ahead of time (while he runs up to the door that leads there), so arriving costs nothing.
    func prepareTune(_ i: Int) {
        DispatchQueue.global(qos: .utility).async { [self] in
            lock.lock(); let have = tunes[i] != nil; lock.unlock()
            guard !have else { return }
            let loop = compose(i)
            lock.lock(); if tunes.count >= 3 { for k in tunes.keys where k != tuneWanted && k != i { tunes[k] = nil; if tunes.count < 3 { break } } }; tunes[i] = loop; lock.unlock()
        }
    }
    func setTune(_ i: Int) {
        guard i != tuneWanted else { return }
        tuneWanted = i
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            lock.lock(); var loop = tunes[i]; lock.unlock()
            if loop == nil {
                let t0 = CFAbsoluteTimeGetCurrent()
                loop = compose(i)
                NSLog("BR compose %d took %.0f ms", i, (CFAbsoluteTimeGetCurrent() - t0) * 1000)
                lock.lock(); if tunes.count >= 3 { for k in tunes.keys where k != tuneWanted { tunes[k] = nil; if tunes.count < 3 { break } } }; tunes[i] = loop; lock.unlock()
            }
            DispatchQueue.main.async { [self] in
                guard tuneWanted == i, let loop else { return }
                musicBuffer = loop
                guard ready, !held else { return }                          // otherwise it starts with everything else, in wake()
                guard playable(music) else { return again() }
                music.stop(); music.scheduleBuffer(loop, at: nil, options: .loops)
                guard playable(music) else { return again() }
                if !objcTry({ [music] in music.play() }) { again() }                  // the engine can still stop in between: try again in a second rather than crash
            }
        }
    }

    #if DEBUG
    /// `-tunes YES`: writes every city's loop out as a sound file, so that the music can be listened to without playing through ten cities.
    func exportTunes() {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            for (i, t) in Theme.all.enumerated() {
                let loop = compose(i), url = dir.appendingPathComponent("tune\(i)-\(t.name.lowercased().replacingOccurrences(of: " ", with: "-")).wav")
                guard let f = try? AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false]) else { continue }
                for _ in 0..<2 { try? f.write(from: loop) }                 // twice through, to hear how it joins up
            }
            NSLog("BR tunes written to %@", dir.path)
        }
    }
    #endif

    /// Composes one city's loop. He asked for music that is gentle and soothing, and plainly different in every city, so each is slow,
    /// built on soft voices (electric piano, music box, vibraphone, nylon strings, flutes, a warm pad, a round bass) with room reverb,
    /// and takes its colour from the place:
    /// 0 New York - late-night jazz: vibraphone over electric piano, brushes.  1 Tokyo - a music box and a koto.
    /// 2 Des Moines - a finger-picked guitar and a whistled tune.  3 Beijing - guzheng and a bamboo flute, wind chimes.
    /// 4 Paris - a slow waltz for celesta and piano.  5 London - piano and strings under the Westminster chimes, played softly.
    /// 6 Cairo - oud, frame drum and a ney, in a minor key with the Arab leading note.  7 Seoul - a ballad: electric piano and bells.
    /// 8 Dezhou - a northern Chinese pastoral: dizi over yangqin.  9 Hong Kong - an eighties ballad on the electric piano.
    private func compose(_ city: Int) -> AVAudioPCMBuffer {
        let major = [0, 2, 4, 5, 7, 9, 11], penta = [0, 2, 4, 7, 9, 12, 14]
        //              bpm  beats bars steps key  scale                        swing
        let set: [(Float, Int, Int, Int, Int, [Int], Float)] = [
            (80, 4, 8, 8, 60, major, 0.3), (84, 4, 8, 8, 60, major, 0), (96, 4, 8, 8, 67, major, 0), (66, 4, 8, 8, 62, penta, 0), (132, 3, 16, 6, 60, major, 0),
            (76, 4, 8, 8, 64, major, 0), (84, 4, 8, 8, 62, [0, 2, 3, 5, 7, 8, 11], 0),
            (69, 3, 16, 6, 62, [0, 2, 3, 5, 7, 8, 10], 0), (112, 4, 8, 8, 57, [0, 2, 3, 5, 7, 8, 10], 0), (84, 4, 8, 8, 60, [0, 2, 4, 7, 9, 12, 14], 0),
            (76, 4, 8, 8, 64, [0, 1, 5, 7, 8, 12, 13], 0), (68, 4, 8, 8, 57, penta, 0), (66, 4, 8, 8, 62, penta, 0), (72, 4, 8, 8, 64, major, 0),
            (88, 4, 8, 8, 62, major, 0), (138, 4, 8, 8, 57, [0, 2, 3, 5, 7, 8, 10], 0),
            (80, 4, 8, 8, 64, major, 0), (Sound.songBPM, 4, 8, 8, 60, major, 0), (88, 4, 8, 8, 62, major, 0), (96, 4, 8, 8, 57, [0, 2, 3, 5, 7, 8, 10], 0), (70, 4, 8, 8, 62, [0, 2, 4, 5, 7, 9, 10], 0),
            (92, 4, 8, 8, 62, [0, 2, 3, 5, 7, 8, 10], 0), (138, 4, 8, 8, 60, major, 0.25),
            (116, 4, 16, 8, 62, [0, 2, 3, 5, 7, 8, 10], 0)]      // in the order of Place (the last: The Last Run, 2026-10-22 - it had none)
        let (bpm, beats, bars, steps, key, scale, swing) = set[max(0, min(set.count - 1, city))]
        let beat = 60 / bpm, bar = Float(beats) * beat, step = bar / Float(steps), total = Int(Float(bars) * bar * sr)
        var L = [Float](repeating: 0, count: total), R = [Float](repeating: 0, count: total)          // what is heard directly
        var sL = [Float](repeating: 0, count: total), sR = [Float](repeating: 0, count: total)        // what is sent to the reverb
        func add(_ src: [Float], at t: Float, pan: Float = 0, gain: Float = 1, room: Float = 0.5) {
            let s0 = Int(max(0, t) * sr), l = gain * (1 - max(0, pan)), r = gain * (1 + min(0, pan))
            for i in 0..<src.count { let k = (s0 + i) % total; L[k] += src[i] * l; R[k] += src[i] * r; sL[k] += src[i] * l * room; sR[k] += src[i] * r * room }
        }
        func hz(_ m: Int) -> Float { 440 * pow(2, Float(m - 69) / 12) }
        func when(_ b: Int, _ st: Float) -> Float { Float(b) * bar + st * step + (Int(st) % 2 == 1 ? swing * step : 0) }
        // --- voices: all of them soft ---
        /// Electric piano: a sine bent by another just as it is struck, then ringing clean.
        func ep(_ f: Float, _ dur: Float, vol: Float) -> [Float] {
            let n = Int(dur * sr); var out = [Float](repeating: 0, count: n)
            for i in 0..<n { let t = Float(i) / sr, w = 2 * Float.pi * f * t; out[i] = (sin(w + 1.1 * exp(-t * 7) * sin(w)) + 0.12 * exp(-t * 16) * sin(w * 7)) * vol * exp(-t * 1.9) * min(1, t / 0.004) * min(1, (dur - t) / 0.05) }
            return out
        }
        /// Music box, celesta, chimes: a pure note with a little glint on top that dies at once.
        func chime(_ f: Float, _ dur: Float, vol: Float, ring: Float = 3.2) -> [Float] {
            let n = Int(dur * sr); var out = [Float](repeating: 0, count: n)
            for i in 0..<n { let t = Float(i) / sr, w = 2 * Float.pi * f * t; out[i] = (sin(w) + 0.3 * exp(-t * 9) * sin(w * 3.01) + 0.14 * exp(-t * 15) * sin(w * 5.4)) * vol * exp(-t * ring) * min(1, t / 0.003) * min(1, (dur - t) / 0.03) }
            return out
        }
        /// Vibraphone: the same, but it rings on and slowly throbs.
        func vibes(_ f: Float, _ dur: Float, vol: Float) -> [Float] {
            let n = Int(dur * sr); var out = [Float](repeating: 0, count: n)
            for i in 0..<n { let t = Float(i) / sr, w = 2 * Float.pi * f * t; out[i] = (sin(w) + 0.22 * exp(-t * 8) * sin(w * 4)) * vol * exp(-t * 1.6) * (0.82 + 0.18 * sin(2 * .pi * 4.6 * t)) * min(1, t / 0.004) * min(1, (dur - t) / 0.05) }
            return out
        }
        /// A plucked string (guitar, koto, guzheng, oud, yangqin), kept mellow.
        func pluck(_ f: Float, _ dur: Float, bright: Float = 0.45, vol: Float = 0.3) -> [Float] {
            let n = max(2, Int(sr / f)), len = Int(dur * sr); var ring = (0..<n).map { _ in Float.random(in: -1...1) }, out = [Float](repeating: 0, count: len), k = 0, y: Float = 0, z: Float = 0
            for _ in 0..<2 { y = ring[n - 1]; for i in 0..<n { y += bright * (ring[i] - y); ring[i] = y } }
            let keep: Float = 0.5 * (0.992 + 0.0075 * min(1, f / 220))
            for i in 0..<len { let a = ring[k], b = ring[(k + 1) % n]; z += 0.55 * (a - z); out[i] = z * vol * min(1, Float(i) / 60) * min(1, Float(len - i) / 900); ring[k] = keep * (a + b); k = (k + 1) % n }
            return out
        }
        /// A flute (whistle, xiao, dizi, ney): breath, then a clear note with a slow vibrato. `edge` adds the reedy overtones of a dizi or a ney.
        func flute(_ f: Float, _ dur: Float, vol: Float, edge: Float = 0.12, breath: Float = 0.05) -> [Float] {
            let n = Int(dur * sr); var out = [Float](repeating: 0, count: n), ph: Float = 0, hiss: Float = 0, low: Float = 0
            for i in 0..<n {
                let t = Float(i) / sr, ff = f * pow(2, (0.13 * min(1, max(0, t - 0.18) / 0.3) * sin(2 * .pi * 5 * t) - 0.25 * exp(-t * 22)) / 12)
                ph += ff / sr; let w = 2 * Float.pi * ph
                hiss += 0.35 * (Float.random(in: -1...1) - hiss); low += 0.04 * (hiss - low)
                let env = min(1, t / 0.07) * min(1, (dur - t) / 0.09)
                out[i] = (sin(w) + edge * sin(2 * w) + edge * 0.5 * sin(3 * w) + (hiss - low) * breath * (1 + 2 * exp(-t * 12))) * vol * env
            }
            return out
        }
        /// A warm pad: each note three soft waves a hair apart, swelling in and out.
        func pad(_ notes: [Int], _ dur: Float, vol: Float) -> [Float] {
            let n = Int(dur * sr); var out = [Float](repeating: 0, count: n)
            for m in notes { let f = hz(m)
                for i in 0..<n { let t = Float(i) / sr; out[i] += (sin(2 * .pi * f * t) + 0.5 * sin(2 * .pi * f * 1.004 * t + 1) + 0.35 * sin(2 * .pi * f * 0.997 * t + 2) + 0.12 * sin(4 * .pi * f * t)) * vol * min(1, t / 0.6) * min(1, (dur - t) / 0.7) } }
            return out
        }
        /// A round bass note.
        func sub(_ f: Float, _ dur: Float, vol: Float) -> [Float] {
            let n = Int(dur * sr); var out = [Float](repeating: 0, count: n)
            for i in 0..<n { let t = Float(i) / sr, w = 2 * Float.pi * f * t; out[i] = (sin(w) + 0.18 * sin(2 * w) * exp(-t * 4)) * vol * min(1, t / 0.012) * exp(-t * 0.9) * min(1, (dur - t) / 0.06) }
            return out
        }
        /// Brass, for a comic's fanfare: a bright buzz of harmonics that opens up as it is blown, sagging a little as the breath runs out.
        func brass(_ f: Float, _ dur: Float, vol: Float) -> [Float] {
            let n = Int(dur * sr); var out = [Float](repeating: 0, count: n)
            for i in 0..<n {
                let t = Float(i) / sr, w = 2 * Float.pi * f * t, open = min(1, t / 0.05)
                var v: Float = 0; for k in 1...6 { v += sin(w * Float(k)) / Float(k) * (k == 1 ? 1 : open * pow(0.8, Float(k))) }
                out[i] = v * vol * min(1, t / 0.02) * min(1, (dur - t) / 0.06) * (1 - 0.15 * t / max(0.001, dur))
            }
            return out
        }
        var kit: [Swift.Character: [Float]] = [:]
        func drum(_ c: Swift.Character) -> [Float] {
            if let d = kit[c] { return d }
            var a: [Float] = []
            switch c {
            case "k": tone(&a, dur: 0.2, f0: 88, f1: 46, vol: 0.55, decay: 5)                                               // a soft kick
            case "r": tone(&a, dur: 0.03, f0: 1700, f1: 1200, wave: .tri, vol: 0.12, decay: 6); noise(&a, dur: 0.03, c0: 4000, c1: 2500, vol: 0.06, decay: 6)      // a rim tap
            case "x": noise(&a, dur: 0.13, c0: 3200, c1: 2200, vol: 0.06, decay: 3.5)                                       // a brush
            case "d": tone(&a, dur: 0.26, f0: 84, f1: 60, vol: 0.5, decay: 4.5)                                             // frame drum, centre
            case "e": noise(&a, dur: 0.05, c0: 4200, c1: 2600, vol: 0.09, decay: 5); tone(&a, dur: 0.04, f0: 520, f1: 420, vol: 0.07, decay: 6)                    // frame drum, edge
            case "w": tone(&a, dur: 0.05, f0: 980, f1: 900, wave: .sine, vol: 0.12, decay: 7)                                // woodblock
            case "c": for i in 0..<3 { noise(&a, at: Float(i) * 0.011, dur: 0.06, c0: 2200, c1: 1300, vol: 0.13, decay: 9) }      // hands clapping
            case "t": noise(&a, dur: 0.09, c0: 7500, c1: 5500, vol: 0.06, decay: 4); for i in 1..<a.count { a[i - 1] = a[i] - a[i - 1] }                          // tambourine
            default: noise(&a, dur: 0.05, c0: 8000, c1: 6000, vol: 0.05, decay: 3.5); for i in 1..<a.count { a[i - 1] = a[i] - a[i - 1] }                         // shaker
            }
            kit[c] = a; return a
        }
        // --- sequencing ---
        /// One bar of percussion: a row per instrument, a character per step; a capital is a little louder, "." a rest.
        func drums(_ b: Int, _ rows: [String]) {
            for row in rows { for (i, ch) in row.enumerated() where ch != "." && ch != " " {
                let c = Swift.Character(ch.lowercased())
                add(drum(c), at: when(b, Float(i)), pan: c == "s" || c == "t" ? 0.25 : c == "w" || c == "e" ? -0.2 : 0, gain: ch.isUppercase ? 1 : 0.6, room: c == "k" || c == "d" ? 0.1 : 0.35)
            } }
        }
        /// A degree of the scale as a note number: "5" the fifth, "5'" an octave up, "5," an octave down.
        func pitch(_ tok: Substring, oct: Int) -> Int? {
            guard let d = tok.first?.wholeNumberValue, d >= 1, d <= 7 else { return nil }
            return key + 12 * oct + scale[d - 1] + 12 * (tok.filter { $0 == "'" }.count - tok.filter { $0 == "," }.count)
        }
        /// A line of melody for bar b: one token a step; "." rests, "-" holds the note before it.
        func line(_ b: Int, _ text: String, oct: Int = 0, pan: Float = 0, room: Float = 0.6, _ make: (Float, Float) -> [Float]) {
            let toks = text.split(separator: " "); var i = 0
            while i < toks.count {
                if let m = pitch(toks[i], oct: oct) {
                    var len = 1; while i + len < toks.count, toks[i + len] == "-" { len += 1 }
                    add(make(hz(m), Float(len) * step), at: when(b, Float(i)), pan: pan, room: room); i += len
                } else { i += 1 }
            }
        }

        switch city {
        case Place.newYork.rawValue:                                                             // New York: vibraphone, electric piano, brushes
            let ch = [[50, 57, 60, 64], [53, 55, 59, 64], [52, 55, 59, 62], [52, 55, 57, 60]], bass = [[38, 45], [43, 38], [36, 43], [45, 40]]
            let tune = ["6 - 5 3 2 - . .", "2 - 3 5 3 - - .", "5 - 3 2 3 - - -", ". . 1 2 3 - 1 -", "6 - 1' 6 5 - 3 -", "2 - 5 3 2 - - .", "3 - 5 6 5 - 3 -", "1 - - - . . . ."]
            for b in 0..<bars { let c = b % 4
                drums(b, ["x.X.x.X.", "k.......", "..s...s."])
                for (q, m) in bass[c].enumerated() { add(sub(hz(m), beat * 1.9, vol: 0.36), at: when(b, Float(q) * 4), room: 0.1) }
                for st in [0, 3] as [Float] { for m in ch[c] { add(ep(hz(m + 12), beat * 2.2, vol: 0.055), at: when(b, st), pan: 0.25) } }
                line(b, tune[b], oct: 1, pan: -0.2) { vibes($0, max($1, 0.9), vol: 0.17) }
            }
        case Place.tokyo.rawValue:                                                             // Tokyo: a music box and a koto
            let ch = [[53, 57, 60, 64], [52, 55, 59, 62], [50, 53, 57, 60], [48, 52, 55, 59]], roots = [41, 40, 38, 36]
            let tune = ["6 - 5 - 3 - 5 -", "5 - 3 - 2 - . .", "3 - 2 - 1 - 2 -", "3 - - - . . 5 6", "1' - 6 - 5 - 6 -", "5 - 3 - 5 - . .", "2 - 3 - 5 - 3 -", "1 - - - - - . ."]
            for b in 0..<bars { let c = b % 4
                drums(b, ["k...k...", "s.s.s.s."])
                add(sub(hz(roots[c]), bar * 0.95, vol: 0.32), at: when(b, 0), room: 0.1)
                for (k, i) in [0, 2, 1, 3, 2, 1, 3, 2].enumerated() { add(pluck(hz(ch[c][i] + 12), 1.1, bright: 0.6, vol: 0.13), at: when(b, Float(k)), pan: 0.3) }
                line(b, tune[b], oct: 2, pan: -0.2, room: 0.8) { f, d in chime(f, max(d, 1.0), vol: 0.13) }
                add(pad(ch[c], bar, vol: 0.012), at: when(b, 0))
            }
        case Place.desMoines.rawValue:                                                             // Des Moines: finger-picked guitar, a whistled tune
            let ch = [[55, 59, 62], [52, 55, 59], [48, 52, 55], [50, 54, 57]]
            let tune = ["3 - 5 - 6 - 5 -", "3 - 2 - 1 - . .", "1 - 2 - 3 - 5 -", "2 - - - . . 2 3", "5 - 6 - 1' - 6 -", "5 - 3 - 5 - . .", "6 - 5 - 3 - 2 -", "1 - - - - - . ."]
            for b in 0..<bars { let c = b % 4, root = ch[c][0] - 12
                drums(b, ["k.......", "s.S.s.S."])
                for q in 0..<4 { add(pluck(hz(q % 2 == 0 ? root : root + 7), beat * 1.6, bright: 0.4, vol: 0.34), at: when(b, Float(q) * 2), pan: 0.1, room: 0.25) }      // the thumb: root and fifth, turn about
                for (k, i) in [2, 1, 2, 1].enumerated() { add(pluck(hz(ch[c][i] + 12), 0.9, bright: 0.55, vol: 0.16), at: when(b, Float(k) * 2 + 1), pan: 0.3) }           // the fingers, between
                line(b, tune[b], oct: 1, pan: -0.2) { flute($0, $1, vol: 0.12, edge: 0.04, breath: 0.03) }
            }
        case Place.beijing.rawValue:                                                             // Beijing: guzheng, a bamboo flute, wind chimes
            let zheng = ["1, 4, 1 2 3 4 3 2", "5,, 3, 5, 1 2 3 2 1", "1, 4, 1 2 3 4 3 2", "4,, 2, 4, 5, 1 2 1 5,"]
            let tune = ["3 - - - 4 - 5 -", "6 - - - 5 - 4 -", "3 - 4 - 3 - 2 -", "1 - - - - - . .", "5 - - - 6 - 7 -", "6 - 5 - 4 - 3 -", "2 - 3 - 4 - 3 2", "1 - - - - - . ."]
            for b in 0..<bars {
                if b % 4 == 0 { add(drum("d"), at: when(b, 0), gain: 0.8, room: 0.4) }
                line(b, zheng[b % 4], pan: 0.25, room: 0.7) { f, d in pluck(f, 2.2, bright: 0.6, vol: 0.2) }
                line(b, tune[b], oct: 1, pan: -0.15, room: 0.8) { flute($0, $1, vol: 0.13, edge: 0.08, breath: 0.07) }
                add(pad([38, 45], bar, vol: 0.02), at: when(b, 0))
                for k in 0..<3 { add(chime(hz(key + 24 + scale[(b * 3 + k * 2) % 5]), 1.6, vol: 0.022), at: when(b, Float((b * 5 + k * 3) % 8) + 0.5), pan: Float(k) - 1, room: 0.9) }      // chimes moving in the wind
            }
        case Place.paris.rawValue:                                                             // Paris: a slow waltz
            let ch = [[48, 52, 55], [48, 52, 55], [45, 48, 52], [45, 48, 52], [41, 45, 48], [41, 45, 48], [43, 47, 50], [43, 47, 50], [48, 52, 55], [40, 43, 47], [45, 48, 52], [41, 45, 48], [38, 41, 45], [43, 47, 50], [48, 52, 55], [48, 52, 55]]
            let tune = ["3 - 5 - 1' -", "7 - 5 - . .", "1' - 6 - 3 -", "3 - - - . .", "4 - 6 - 1' -", "6 - 4 - . .", "5 - 7 - 2' -", "7 - 5 - . .", "3' - 1' - 5 -", "7 - 5 - 3 -", "1' - 6 - 3 -", "6 - 4 - . .", "4 - 6 - 2' -", "7 - 5 - 2 -", "3 - 5 - 1' -", "1' - - - . ."]
            for b in 0..<bars {
                add(sub(hz(ch[b][0] - 12), beat * 2.4, vol: 0.3), at: when(b, 0), room: 0.15); add(ep(hz(ch[b][0]), beat * 2.5, vol: 0.06), at: when(b, 0), pan: 0.2)
                for st in [2, 4] as [Float] { for m in [ch[b][1] + 12, ch[b][2] + 12] { add(ep(hz(m), beat * 1.1, vol: 0.04), at: when(b, st), pan: 0.25) } }
                line(b, tune[b], oct: 1, pan: -0.2, room: 0.8) { f, d in chime(f, max(d, 1.1), vol: 0.14, ring: 2.6) }
                if b % 2 == 0 { add(pad([ch[b][1] + 12, ch[b][2] + 12], bar * 2, vol: 0.014), at: when(b, 0), pan: 0.1) }      // a breath of accordion under it
            }
        case Place.london.rawValue:                                                             // London: piano and strings under the Westminster chimes
            let ch = [[52, 56, 59], [49, 52, 56], [45, 49, 52], [47, 51, 54]]
            let quarters = [[68, 66], [64, 59], [64, 68], [66, 59], [64, 66], [68, 64], [68, 64], [66, 59]]
            for b in 0..<bars { let c = b % 4
                drums(b, ["k.......", "ssssssss"])
                add(sub(hz(ch[c][0] - 12), bar * 0.95, vol: 0.3), at: when(b, 0), room: 0.1)
                for (k, i) in [0, 1, 2, 3, 2, 1, 2, 1].enumerated() { let m = i == 3 ? ch[c][0] + 12 : ch[c][i]; add(ep(hz(m + 12), 1.0, vol: 0.05), at: when(b, Float(k)), pan: 0.25) }
                add(pad(ch[c].map { $0 + 12 }, bar, vol: 0.016), at: when(b, 0), pan: 0.1)
                for (q, m) in quarters[b].enumerated() { add(chime(hz(m + 12), beat * 2.6, vol: 0.13, ring: 1.5), at: when(b, Float(q) * 4), pan: -0.2, room: 0.9) }
            }
        case Place.cairo.rawValue:                                                             // Cairo: oud, frame drum, ney
            let ch = [[50, 53, 57], [55, 58, 62], [58, 62, 65], [57, 61, 64]]
            let tune = ["5 - 4 3 4 - 5 -", "4 - 6 5 4 - . .", "6 - 5 4 3 - 4 -", "5 - 7 - 5 - 3 2", "1' - 7 1' 2' - 1' -", "6 - 5 4 5 - . .", "4 - 3 4 6 - 5 4", "5 - 3 - 2 - 7, -"]
            for b in 0..<bars { let c = b % 4
                drums(b, ["D...D...", ".e.e..e.", "s.s.s.s."])
                add(pluck(hz(ch[c][0] - 12), bar * 0.9, bright: 0.35, vol: 0.4), at: when(b, 0), pan: 0.1, room: 0.3); add(pluck(hz(ch[c][2] - 12), beat * 1.6, bright: 0.35, vol: 0.22), at: when(b, 4), pan: 0.1, room: 0.3)
                for (k, i) in [0, 1, 2, 1].enumerated() { add(pluck(hz(ch[c][i] + 12), 0.8, bright: 0.7, vol: 0.08), at: when(b, Float(k) * 2 + 1), pan: 0.35) }
                line(b, tune[b], oct: 1, pan: -0.2, room: 0.8) { flute($0, $1, vol: 0.12, edge: 0.16, breath: 0.1) }
            }
        case Place.starryNight.rawValue:                                                            // the Starry Night: a slow waltz in D minor - a harp turning under a celesta, the stars chiming
            let ch = [[50, 53, 57], [50, 53, 57], [46, 50, 53], [46, 50, 53], [43, 46, 50], [43, 46, 50], [45, 49, 52], [45, 49, 52],
                      [50, 53, 57], [41, 45, 48], [43, 46, 50], [48, 52, 55], [46, 50, 53], [45, 49, 52], [50, 53, 57], [50, 53, 57]]
            let tune = ["5 - - 4 3 -", "2 - 1 - 5, -", "6 - - 5 4 -", "3 - - - . .", "4 - 5 - 6 -", "1' - 7 - 6 -", "5 - - - 3 -", "2 - - - . .",
                        "5 - - 4 3 -", "3 - 5 - 1' -", "2' - 1' - 6 -", "7 - - 6 5 -", "4 - 6 - 1' -", "5 - 3 - 2 -", "1 - - - - -", ". . . . . ."]
            for b in 0..<bars {
                let c = ch[b]
                add(sub(hz(c[0] - 12), beat * 2.6, vol: 0.3), at: when(b, 0), room: 0.2)
                for (k, m) in [c[0], c[1], c[2], c[0] + 12, c[2], c[1]].enumerated() { add(pluck(hz(m + 12), 1.6, bright: 0.5, vol: 0.12), at: when(b, Float(k)), pan: 0.3, room: 0.8) }      // the harp
                add(pad(c.map { $0 + 12 }, bar, vol: 0.013), at: when(b, 0))
                line(b, tune[b], oct: 1, pan: -0.2, room: 0.9) { f, d in chime(f, max(d, 1.2), vol: 0.14, ring: 2.2) }
                if b % 2 == 1 { add(drum("x"), at: when(b, 0), gain: 0.5, room: 0.6) }
                for k in 0..<2 { add(chime(hz(key + 36 + scale[(b * 5 + k * 3) % 7]), 1.4, vol: 0.016), at: when(b, Float((b * 7 + k * 4) % 6) + 0.5), pan: Float(k) * 1.2 - 0.6, room: 0.95) }      // stars, twinkling
            }
        case Place.lineCity.rawValue:                                                            // Line City: a piano and a lot of white paper - few notes, and room round each of them
            let ch = [[48, 55, 64], [45, 52, 60], [41, 48, 57], [43, 50, 59]]
            let tune = ["3 - - - 5 - . .", "4 - . . 2 - . .", "1 - - - 2 - 3 -", "2 - - - . . . .", "3 - - - 5 - 6 -", "5 - . . 3 - . .", "2 - - - 1 - 2 -", "1 - - - - - . ."]
            for b in 0..<bars { let c = b % 4
                add(ep(hz(ch[c][0]), bar * 0.9, vol: 0.06), at: when(b, 0), pan: -0.15, room: 0.8)
                for (k, m) in [ch[c][1], ch[c][2]].enumerated() { add(ep(hz(m), beat * 1.8, vol: 0.04), at: when(b, Float(2 + k * 4)), pan: 0.2, room: 0.85) }
                line(b, tune[b], oct: 1, pan: 0, room: 0.9) { f, d in ep(f, max(d, 1.2), vol: 0.09) }
            }
        case Place.codeCity.rawValue:                                                            // Code City: a dark pulse in A minor - a pounding kick, a bass that never lets up, a cold arpeggio, a lead like a signal
            let roots = [45, 45, 41, 43], ch = [[57, 60, 64], [57, 60, 64], [53, 57, 60], [55, 59, 62]]
            let tune = ["5 - . . 3 - . 4", "5 - . . 7 - 5 -", "3 - . . 1 - . 2", "3 - 2 - 1 - . .", "5 - . . 3 - . 4", "5 - . . 1' - 7 -", "6 - . . 5 - 3 -", "5 - - - . . . ."]
            for b in 0..<bars { let c = b % 4
                drums(b, ["k...k...", "..x...x.", "s.s.s.s."])
                for k in 0..<8 { add(sub(hz(roots[c] - 12 + (k % 2 == 1 ? 12 : 0)), step * 0.9, vol: 0.26), at: when(b, Float(k)), room: 0.05) }      // the octave bass
                for k in 0..<8 { add(pluck(hz(ch[c][[0, 1, 2, 1][k % 4]] + 12), 0.35, bright: 0.85, vol: 0.07), at: when(b, Float(k)), pan: k % 2 == 0 ? 0.35 : -0.35, room: 0.5) }
                line(b, tune[b], oct: 1, pan: 0, room: 0.85) { f, d in var a = vibes(f, max(d, 0.6), vol: 0.09); let e = chime(f * 2, max(d, 0.6), vol: 0.03, ring: 4); for i in 0..<min(a.count, e.count) { a[i] += e[i] }; return a }
                add(pad(ch[c], bar, vol: 0.01), at: when(b, 0))
            }
        case Place.ukiyoe.rawValue:                                                            // the Great Wave: a koto over a slow taiko, the shakuhachi singing above
            let roots = [52, 52, 48, 47]
            let tune = ["5 - - 4 3 - 1 -", "2 - 3 - 1 - - -", "5 - 6 - 5 - 4 3", "4 - - - . . . .", "3' - 2' - 1' - 6 -", "5 - 6 - 4 - 3 -", "2 - 3 - 4 - 2 -", "1 - - - - - . ."]
            for b in 0..<bars { let c = b % 4
                drums(b, ["d...d.w.", "......w."])
                add(pluck(hz(roots[c]), beat * 2.5, bright: 0.5, vol: 0.3), at: when(b, 0), pan: 0.1, room: 0.4)
                for k in 0..<8 where k % 2 == 1 || k == 4 { add(pluck(hz(key + 12 + scale[(b * 3 + k) % 5]), 0.7, bright: 0.75, vol: 0.09), at: when(b, Float(k)), pan: 0.3, room: 0.7) }      // the koto's figures
                line(b, tune[b], oct: 0, pan: -0.2, room: 0.85) { flute($0, $1, vol: 0.13, edge: 0.08, breath: 0.12) }
            }
        case Place.moon.rawValue:                                                            // Moon Base: slow pads hanging in the dark, a pulse like a radio beacon, chimes like starlight
            let ch = [[45, 52, 57, 64], [41, 48, 57, 60], [43, 50, 55, 62], [40, 47, 55, 59]]
            let tune = ["5 - - - 3 - - -", "2 - - - . . . .", "6 - - - 5 - 3 -", "5 - - - . . . .", "3' - - - 2' - - -", "1' - - - 6 - - -", "5 - - - 6 - 5 -", "3 - - - - - . ."]
            for b in 0..<bars { let c = b % 4
                add(pad(ch[c], bar, vol: 0.022), at: when(b, 0), room: 0.9)
                add(sub(hz(ch[c][0] - 12), bar * 0.95, vol: 0.22), at: when(b, 0), room: 0.2)
                for k in [0, 4] as [Float] { add(chime(hz(ch[c][3] + 12), 0.4, vol: 0.05, ring: 6), at: when(b, k), pan: 0.4, room: 0.9) }      // the beacon
                line(b, tune[b], oct: 1, pan: -0.15, room: 0.95) { f, d in chime(f, max(d, 1.6), vol: 0.12, ring: 1.4) }
            }
        case Place.inkWash.rawValue:                                                            // Ink Mountains: a guzheng rippling, a xiao (a deep flute) far off, a little woodblock
            let roots = [50, 45, 47, 43]
            let tune = ["5 - - 6 5 - 3 -", "2 - 3 - 2 - - -", "1' - 6 - 5 - 6 -", "5 - - - . . . .", "3 - 5 - 6 - 1' -", "2' - 1' - 6 - 5 -", "3 - 2 - 3 - 5 -", "2 - - - - - . ."]
            for b in 0..<bars { let c = b % 4
                if b % 2 == 0 { drums(b, ["w.......", "....w..."]) }
                add(pluck(hz(roots[c]), beat * 3, bright: 0.4, vol: 0.3), at: when(b, 0), pan: -0.1, room: 0.5)
                for k in 0..<6 { add(pluck(hz(roots[c] + 12 + [0, 2, 4, 7, 9, 12][k]), 0.9, bright: 0.65, vol: 0.06), at: when(b, 3 + Float(k) * 0.5), pan: 0.35, room: 0.75) }      // a sweep across the strings
                line(b, tune[b], oct: 0, pan: 0.15, room: 0.9) { flute($0, $1, vol: 0.12, edge: 0.05, breath: 0.1) }
            }
        case Place.glass.rawValue:                                          // Glass World: a glass harmonica - wet fingers round the rims of tuned glasses - over crystal chimes and a soft pad, in E
            let ch = [[52, 56, 59, 63], [49, 52, 56, 59], [45, 49, 52, 56], [47, 51, 54, 57]]
            let tune = ["5 - - - 3 - 2 -", "3 - - - . . . .", "6 - - - 5 - 3 -", "2 - - - - - . .", "5 - - - 1' - 7 -", "6 - - - 5 - . .", "3 - 5 - 6 - 2 -", "1 - - - - - . ."]
            func harmonica(_ f: Float, _ dur: Float, vol: Float) -> [Float] {      // a pure tone swelling in slowly, two partials a hair apart beating, the glass's own ring above
                let n = Int(dur * sr); var out = [Float](repeating: 0, count: n)
                for i in 0..<n { let t = Float(i) / sr, w = 2 * Float.pi * f * t; out[i] = (sin(w) + 0.5 * sin(w * 1.0021) + 0.06 * sin(w * 2.76)) * vol * min(1, t / 0.18) * min(1, (dur - t) / 0.4) }
                return out
            }
            for b in 0..<bars { let c = b % 4
                add(sub(hz(ch[c][0] - 12), bar * 0.9, vol: 0.22), at: when(b, 0), room: 0.3)
                add(pad(ch[c].map { $0 + 12 }, bar, vol: 0.011), at: when(b, 0))
                for k in 0..<8 { add(chime(hz(ch[c][[0, 2, 1, 3][k % 4]] + 24), 0.9, vol: 0.03, ring: 3.6), at: when(b, Float(k)), pan: k % 2 == 0 ? 0.4 : -0.4, room: 0.9) }      // crystal, rippling
                line(b, tune[b], oct: 1, pan: -0.1, room: 0.9) { f, d in harmonica(f, max(d, 1.0), vol: 0.1) }
                if b % 2 == 1 { add(chime(hz(key + 36), 0.3, vol: 0.02, ring: 12), at: when(b, 6), pan: 0.5, room: 0.8) }       // a glass clinked, far off
            }
        case Place.upsideDown.rawValue:                                     // the Upside-Down City: chords that swell in backwards, a piano turning over and over, bells
            let ch = [[50, 57, 62, 66], [47, 54, 59, 62], [43, 50, 55, 59], [45, 52, 57, 61]]
            let tune = ["5 - - 6 5 - 3 -", "2 - - - 3 - 5 -", "6 - 5 - 3 - 2 -", "3 - - - . . . .", "1' - - 7 6 - 5 -", "6 - - - 5 - 3 -", "2 - 3 - 5 - 6 -", "5 - - - - - . ."]
            func swell(_ notes: [Int], _ dur: Float, vol: Float) -> [Float] { var a = pad(notes, dur, vol: vol); let n = a.count; for i in 0..<n { let t = Float(i) / Float(n); a[i] *= t * t * (1 - max(0, t - 0.92) / 0.08) }; return a }      // a pad played backwards: it grows, then stops
            for b in 0..<bars { let c = b % 4
                drums(b, ["k.......", "....x...", "x.x.x.x."])
                add(swell(ch[c], bar, vol: 0.03), at: when(b, 0), room: 0.8)
                add(sub(hz(ch[c][0] - 12), beat * 3.6, vol: 0.28), at: when(b, 0), room: 0.1)
                for k in 0..<8 { add(ep(hz(ch[c][[0, 1, 2, 3, 2, 1, 2, 3][k]] + 12), 0.6, vol: 0.035), at: when(b, Float(k)), pan: k % 2 == 0 ? 0.3 : -0.3, room: 0.6) }
                line(b, tune[b], oct: 1, pan: 0, room: 0.85) { f, d in var a = chime(f, max(d, 1.0), vol: 0.1, ring: 2.4); let e = vibes(f / 2, max(d, 1.0), vol: 0.05); for i in 0..<min(a.count, e.count) { a[i] += e[i] }; return a }
            }
        case Place.broken.rawValue:                                         // Broken Game: a chip tune that keeps catching - stutters, a dropped beat, a tape stop at the end of the loop
            func square(_ f: Float, _ dur: Float, vol: Float, duty: Float = 0.5) -> [Float] {
                let n = Int(dur * sr); var out = [Float](repeating: 0, count: n)
                for i in 0..<n { let t = Float(i) / sr, ph = (f * t).truncatingRemainder(dividingBy: 1); out[i] = (ph < duty ? 1 : -1) * vol * min(1, t / 0.003) * min(1, (dur - t) / 0.01) }
                return out
            }
            func crushed(_ x: [Float], _ steps: Float) -> [Float] { x.map { ($0 * steps).rounded() / steps } }
            let roots = [45, 45, 41, 43], ch = [[57, 60, 64], [57, 60, 64], [53, 57, 60], [55, 59, 62]]
            let tune = ["5 - 3 - 1' - 7 -", "5 - 5 5 5 5 3 -", "4 - 6 - 1' - 6 -", "5 - - - . . . .", "1' - 7 - 5 - 3 -", "5 5 5 5 . . 3 -", "4 - 3 - 2 - 3 -", "1 - - - . . . ."]
            for b in 0..<bars { let c = b % 4
                drums(b, b % 4 == 3 ? ["k.k.k.kk", "s......."] : ["k...k...", "..s...s.", "h.h.hhh."])
                for k in 0..<8 where !(b == 5 && k >= 4) { add(crushed(square(hz(roots[c] - 12 + (k % 2 == 1 ? 12 : 0)), step * 0.8, vol: 0.12, duty: 0.5), 6), at: when(b, Float(k)), room: 0.05) }      // a dropped half bar in the fifth
                for k in 0..<8 { add(square(hz(ch[c][k % 3] + 12), step * 0.45, vol: 0.022, duty: 0.25), at: when(b, Float(k)), pan: 0.3, room: 0.2) }
                line(b, tune[b], oct: 1, pan: -0.1, room: 0.3) { f, d in crushed(square(f, max(d, 0.12), vol: 0.045), 10) }
                if b == bars - 1 { for k in 0..<12 { add(square(hz(roots[c] + 24) * pow(0.92, Float(k)), step * 0.33, vol: 0.04), at: when(b, 4 + Float(k) * 0.33), room: 0.2) } }      // the tape stopping
            }
        case Place.tube.rawValue:                                           // Tube World: an arpeggio turning over and over like the colony, on a warm pad, chimes far off down the tube
            let ch = [[52, 59, 64, 68], [49, 56, 61, 64], [45, 52, 57, 61], [47, 54, 59, 63]]
            let tune = ["5 - - - 3 - 2 -", "3 - - - . . . .", "6 - 5 - 3 - 5 -", "2 - - - . . . .", "5 - 6 - 1' - 6 -", "5 - - - 3 - - -", "4 - 3 - 2 - 3 -", "1 - - - - - . ."]
            for b in 0..<bars { let c = b % 4
                add(pad(ch[c], bar, vol: 0.02), at: when(b, 0), room: 0.85)
                add(sub(hz(ch[c][0] - 12), bar * 0.9, vol: 0.24), at: when(b, 0), room: 0.15)
                for k in 0..<8 { add(ep(hz(ch[c][[0, 1, 2, 3, 2, 1, 2, 3][k]] + 12), step * 1.6, vol: 0.05), at: when(b, Float(k)), pan: k % 2 == 0 ? -0.3 : 0.3, room: 0.6) }
                line(b, tune[b], oct: 1, pan: 0.1, room: 0.9) { f, d in chime(f, max(d, 1.2), vol: 0.1, ring: 1.6) }
            }
        case Place.song.rawValue:                                           // The Song Is the World: a bright little pop song with a beat to run to - a kick on every beat, hands on two and four, piano chords, a bass that bounces
            let ch = [[48, 55, 60, 64], [43, 50, 55, 59], [45, 52, 57, 60], [41, 48, 53, 57]]
            let tune = ["3 - 5 - 6 5 3 -", "2 - 3 - 5 - - -", "6 - 5 - 3 - 2 1", "2 - - - . . . .", "3 - 5 - 1' - 6 -", "5 - 3 - 5 6 5 -", "6 - 5 - 3 - 2 -", "1 - - - . . . ."]
            for b in 0..<bars { let c = b % 4
                drums(b, ["K.K.K.K.", "..c...c.", "h.h.h.hh"])
                for q in 0..<4 { add(sub(hz(ch[c][0] - 12 + (q % 2 == 1 ? 12 : 0)), step * 1.6, vol: 0.32), at: when(b, Float(q) * 2 + 1), room: 0.1) }      // the bass, off the beat
                for st in [0, 3, 6] as [Float] { for m in ch[c] { add(ep(hz(m + 12), step * 1.8, vol: 0.04), at: when(b, st), pan: 0.2, room: 0.35) } }
                line(b, tune[b], oct: 1, pan: -0.1, room: 0.4) { f, d in pluck(f, max(d, 0.3), bright: 0.6, vol: 0.18) }
            }
        case Place.timeTravel.rawValue:                                     // Through Time: the same tune through the ages - a bone flute over a hand drum, then a lute, then a piano, then a synthesiser
            let ch = [[50, 57, 62, 66], [47, 54, 59, 62], [43, 50, 55, 59], [45, 52, 57, 61]]
            let tune = ["5 - 6 - 5 - 3 -", "2 - 3 - 5 - - -", "6 - 5 - 3 - 2 -", "3 - - - . . . .", "5 - 6 - 1' - 6 -", "5 - 3 - 2 - 3 -", "2 - 3 - 2 - 1 -", "1 - - - . . . ."]
            for b in 0..<bars { let c = b % 4, age = b / 2
                add(sub(hz(ch[c][0] - 12), bar * 0.9, vol: 0.22), at: when(b, 0), room: 0.2)
                switch age {
                case 0: drums(b, ["d...d.e.", "....d..."]); line(b, tune[b], oct: 1, pan: 0.1, room: 0.8) { flute($0, $1, vol: 0.13, edge: 0.2, breath: 0.12) }
                case 1: for k in 0..<4 { add(pluck(hz(ch[c][k % 4]), beat * 1.4, bright: 0.5, vol: 0.12), at: when(b, Float(k) * 2), pan: -0.2, room: 0.5) }; line(b, tune[b], oct: 1, pan: 0.15, room: 0.6) { pluck($0, max($1, 0.5), bright: 0.65, vol: 0.2) }
                case 2: for st in [0, 4] as [Float] { for m in ch[c] { add(ep(hz(m), beat * 1.8, vol: 0.045), at: when(b, st), pan: 0.2, room: 0.5) } }; line(b, tune[b], oct: 1, pan: -0.1, room: 0.55) { ep($0, max($1, 0.4), vol: 0.14) }
                default: drums(b, ["k...k...", "....c..."]); for k in 0..<8 { add(ep(hz(ch[c][k % 4] + 12), step * 0.9, vol: 0.05), at: when(b, Float(k)), pan: k % 2 == 0 ? -0.3 : 0.3, room: 0.4) }; line(b, tune[b], oct: 1, pan: 0.1, room: 0.7) { f, d in chime(f, max(d, 0.6), vol: 0.12, ring: 2.2) }
                }
            }
        case Place.blueprint.rawValue:                                      // Blueprint City: clean and exact - a plucked pattern ticking like a drafting machine, a cool pad, a woodblock keeping time
            let ch = [[45, 52, 57, 60], [41, 48, 53, 57], [43, 50, 55, 59], [40, 47, 52, 55]]
            let tune = ["1' - 7 - 5 - 3 -", "5 - - - . . . .", "4 - 5 - 7 - 5 -", "3 - - - . . . .", "1' - 7 - 5 - 7 -", "1' - 2' - 1' - 7 -", "5 - 4 - 3 - 4 -", "5 - - - - - . ."]
            for b in 0..<bars { let c = b % 4
                drums(b, ["w.w.w.w.", "k.......", "....r..."])
                add(pad(ch[c], bar, vol: 0.018), at: when(b, 0), room: 0.8)
                add(sub(hz(ch[c][0] - 12), bar * 0.9, vol: 0.22), at: when(b, 0), room: 0.1)
                for k in 0..<8 { add(pluck(hz(ch[c][[0, 2, 1, 3, 0, 2, 3, 1][k]] + 12), step * 0.9, bright: 0.7, vol: 0.07), at: when(b, Float(k)), pan: k % 2 == 0 ? 0.35 : -0.35, room: 0.3) }
                line(b, tune[b], oct: 0, pan: 0, room: 0.7) { f, d in ep(f, max(d, 0.5), vol: 0.12) }
            }
        case Place.silhouette.rawValue:                                     // Silhouette City: the end of a long hot day - a guitar picked slowly, a warm pad, a lonely flute, the sun going down
            let ch = [[50, 57, 62, 66], [48, 55, 60, 64], [43, 50, 55, 59], [45, 52, 57, 60]]
            let tune = ["5 - - - 6 - 5 -", "3 - - - . . . .", "2 - 3 - 5 - 3 -", "2 - - - . . . .", "5 - - - 1' - 7 -", "6 - - - 5 - - -", "4 - 3 - 2 - 3 -", "1 - - - - - . ."]
            for b in 0..<bars { let c = b % 4
                add(pad(ch[c], bar, vol: 0.02), at: when(b, 0), room: 0.9)
                for q in 0..<4 { add(pluck(hz(ch[c][[0, 2, 1, 3][q]]), beat * 1.8, bright: 0.35, vol: 0.2), at: when(b, Float(q) * 2), pan: -0.15, room: 0.4) }
                line(b, tune[b], oct: 1, pan: 0.15, room: 0.95) { flute($0, $1, vol: 0.12, edge: 0.08, breath: 0.08) }
            }
        case Place.thermal.rawValue:                                        // Thermal City: a night operation - a heartbeat in the kick, a sonar ping, a dark pad, the bass pulsing in eighths, a few cold notes
            let ch = [[50, 57, 60, 65], [46, 53, 58, 62], [48, 55, 60, 63], [45, 52, 57, 61]]
            let tune = ["5 - - - 4 - 3 -", "2 - - - . . . .", "3 - 4 - 5 - 7, -", "1 - - - . . . .", "5 - - - 6 - 5 -", "3 - - - . . . .", "2 - 3 - 4 - 3 -", "2 - - - - - . ."]
            for b in 0..<bars { let c = b % 4
                drums(b, ["K.k.....", "....r...", "......s."])
                add(pad(ch[c], bar, vol: 0.016), at: when(b, 0), room: 0.85)
                for q in 0..<8 { add(sub(hz(ch[c][0] - 12), step * 0.7, vol: 0.17), at: when(b, Float(q)), room: 0.05) }
                if b % 2 == 0 { add(chime(hz(ch[c][3] + 24), beat * 3, vol: 0.05, ring: 1.4), at: when(b, 0), pan: 0.4, room: 0.95) }
                line(b, tune[b], oct: 0, pan: -0.15, room: 0.7) { f, d in ep(f, max(d, 0.4), vol: 0.11) }
            }
        case Place.comic.rawValue:                                          // Comic Pop City: a cartoon superhero's theme - brass stabs, a walking bass, hands on the backbeat, a tune to whistle
            let ch = [[48, 52, 55, 60], [53, 57, 60, 65], [55, 59, 62, 67], [48, 52, 55, 60]], walk = [[36, 40, 43, 45], [41, 45, 48, 50], [43, 47, 50, 47], [36, 43, 40, 38]]
            let tune = ["5 - 5 6 5 - 3 -", "1' - - - 6 - 5 -", "6 - 6 7 6 - 5 -", "2' - - - . . 5 6", "1' - 1' 2' 1' - 6 -", "5 - 3 - 5 6 5 -", "4 - 6 - 5 - 7, -", "1 - - - . . . ."]
            for b in 0..<bars { let c = b % 4
                drums(b, ["k...k...", "..c...c.", "h.h.h.h."])
                for (q, m) in walk[c].enumerated() { add(sub(hz(m), beat * 0.9, vol: 0.3), at: when(b, Float(q) * 2), room: 0.1) }
                for st in [0, 3] as [Float] where b % 2 == 0 || st == 0 { for m in ch[c] { add(brass(hz(m + 12), step * 1.2, vol: 0.028), at: when(b, st), pan: 0.2, room: 0.3) } }
                line(b, tune[b], oct: 1, pan: -0.1, room: 0.35) { f, d in brass(f, max(d, 0.25), vol: 0.085) }
            }
        case Place.lastRun.rawValue:                                        // The Last Run: an anthem for the end of everything - D minor, Dm - B♭ - F - C, strings, a pulsing
            // bass, a piano running up and down the chord, a brass tune to run to; the second eight bars climb higher, the drums drive harder
            // and bells ring over the tune
            let ch = [[50, 53, 57], [46, 50, 53], [53, 57, 60], [48, 52, 55]], roots = [38, 34, 41, 36]
            let tune = ["5 - - 4 5 - 6 -", "4 - 3 - 1 - - -", "3 - - 4 5 - 1' -", "7 - - 6 5 - - -",
                        "5 - - 4 5 - 6 -", "4 - 3 - 4 - 6 -", "5 - - 6 7 - 1' -", "2' - - - 1' - 7 -",
                        "1' - - 2' 3' - 2' 1'", "6 - - - 4 - 6 -", "1' - - 7 1' - 3' -", "2' - - - 7 - 5 -",
                        "1' - - 2' 3' - 4' 3'", "1' - - 6 4 - - -", "5 - 6 - 7 - 1' -", "2' - - - - - . ."]
            for b in 0..<bars { let c = b % 4, high = b >= 8
                drums(b, high ? ["k.k.k.k.", "..C...C.", "t.t.t.t.", b == 15 ? "....d.dd" : "........"] : ["k...k...", "..c...c.", "h.h.h.h.", b == 7 ? "......dd" : "........"])
                for k in 0..<8 { add(sub(hz(roots[c] + (high && k % 2 == 1 ? 12 : 0)), step * 0.85, vol: 0.24), at: when(b, Float(k)), room: 0.1) }      // the pulse: the root in eighths (octaves, higher up)
                add(pad(ch[c].map { $0 + 12 }, bar, vol: high ? 0.03 : 0.022), at: when(b, 0), room: 0.8)                                     // the strings
                for (k, i) in [0, 1, 2, 1, 0, 1, 2, 1].enumerated() { add(ep(hz(ch[c][i] + 12), step * 0.95, vol: 0.04), at: when(b, Float(k)), pan: k % 2 == 0 ? -0.3 : 0.3, room: 0.5) }
                line(b, tune[b], oct: 0, pan: -0.05, room: 0.5) { f, d in brass(f, max(d, 0.22), vol: high ? 0.09 : 0.075) }
                if high { line(b, tune[b], oct: 1, pan: 0.2, room: 0.8) { f, d in chime(f, max(d, 0.5), vol: 0.05, ring: 2.5) } }
            }
        default: break
        }
        // A room round it all: four echoes that feed back on themselves and two that smear them, run twice round the loop so that its
        // tail carries over the join. Then the top is taken off, and every city is brought to the same loudness.
        func room(_ x: [Float], shift: Int) -> [Float] {
            var out = [Float](repeating: 0, count: total)
            let combs = [1116, 1188, 1277, 1356].map { $0 + shift }, passes = [556 + shift, 441 + shift]
            var lines = combs.map { [Float](repeating: 0, count: $0) }, at = [Int](repeating: 0, count: 4), damp = [Float](repeating: 0, count: 4)
            var ap = passes.map { [Float](repeating: 0, count: $0) }, apAt = [0, 0]
            for round in 0..<2 { for i in 0..<total {
                var v: Float = 0
                for c in 0..<4 { let y = lines[c][at[c]]; damp[c] = y * 0.72 + damp[c] * 0.28; lines[c][at[c]] = x[i] + damp[c] * 0.86; at[c] = (at[c] + 1) % combs[c]; v += y }
                for a in 0..<2 { let y = ap[a][apAt[a]]; ap[a][apAt[a]] = v + y * 0.5; apAt[a] = (apAt[a] + 1) % passes[a]; v = y - v * 0.5 }
                if round == 1 { out[i] = v * 0.16 }
            } }
            return out
        }
        let wetL = room(sL, shift: 0), wetR = room(sR, shift: 23)
        var yl: Float = 0, yr: Float = 0, power: Float = 0
        for i in 0..<total { yl += 0.62 * (L[i] + wetL[i] - yl); yr += 0.62 * (R[i] + wetR[i] - yr); L[i] = yl; R[i] = yr; power += yl * yl + yr * yr }
        let gain = min(3, max(0.4, 0.105 / max(0.005, (power / Float(2 * total)).squareRoot())))
        let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(total))!
        out.frameLength = AVAudioFrameCount(total)
        let l = out.floatChannelData![0], r = out.floatChannelData![1]
        for i in 0..<total { l[i] = tanh(L[i] * gain); r[i] = tanh(R[i] * gain) }
        #if DEBUG
        var peak: Float = 0, sum: Float = 0, bright: Float = 0
        for i in 1..<total { peak = max(peak, abs(L[i] * gain)); sum += l[i] * l[i]; bright += (l[i] - l[i - 1]) * (l[i] - l[i - 1]) }
        NSLog("BR tune %d: %.1f s, level %.3f, peak %.2f, edge %.3f", city, Float(total) / sr, (sum / Float(total)).squareRoot(), peak, (bright / max(1e-9, sum)).squareRoot())
        #endif
        return out
    }
}
