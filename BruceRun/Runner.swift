// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import Foundation
import simd

// How he moves: always forward, three lanes, and a set of parkour moves that chain together for flow.
//
//   on the ground   swipe up: jump (a late jump at a crate becomes a kong vault)     swipe down: slide
//                   swipe up while sliding: backflip                                swipe sideways: change lane
//   in the air      swipe up: front flip (second jump)     swipe sideways: 360 twist (with a flip = corkscrew)
//                   swipe down: dive, landing in a roll
//   automatic       ledge climb, wall-run on boards, grind on rails
//
// One life. Running flat into anything ends the run; clipping a crate or brushing an obstacle sideways is a stumble,
// and a second stumble inside a few seconds ends it too. Only a hoverboard saves him.

enum Swipe { case up, down, left, right }

/// Pick-ups lying on the roofs, in the spirit of Subway Surfers.
enum Power: Int, CaseIterable {
    case magnet, jetpack, sneakers, double, board, mystery, mega, gold, slowmo, frenzy, sprint
    // His own: his looks pull the coins in (颜值吸金), he hangs off the police drone he has hijacked, he is too handsome to come down
    // (帅到起飞: higher, longer jumps), his fans double the score, a bodyguard takes a hit for him, and a red envelope holds a surprise.
    var name: String { ["CHARM MAGNET", "HIJACKED DRONE", "HANDSOME TAKEOFF", "FAN CLUB", "BODYGUARD", "RED ENVELOPE", "MEGA BRUCE", "GOLDEN TOUCH", "BULLET TIME", "COIN FRENZY", "JAILBREAK SPRINT"][rawValue] }
    var icon: String { ["😍", "🚁", "🛫", "📣", "🛡️", "🧧", "💪", "💰", "⏱️", "💸", "⚡️"][rawValue] }
    var color: UInt32 { [0xff6fae, 0x5a8bff, 0x7dff6a, 0xffd23f, 0x7df9ff, 0xff3b3b, 0xff5a3a, 0xffc21a, 0x9ad8ff, 0x6dff9a, 0xff7a1a][rawValue] }
    /// Seconds it lasts (the box is opened on the spot). The Bodyguard lasts 20 s or one hit, whichever comes first (at its top upgrade, until the hit). Bullet Time slows the world to 70% (welcome at top speed); Coin Frenzy makes every coin
    /// three; Jailbreak Sprint is its opposite: 45% faster for 5 s, and whatever is in his way is knocked flying.
    var time: Float { [10, 6.5, 10, 12, 20, 0, 8, 9, 8, 10, 5][rawValue] }
    static let timed: [Power] = [.magnet, .jetpack, .sneakers, .double, .board, .mega, .gold, .slowmo, .frenzy, .sprint]
}

/// The letters on the course spell a word, and finishing it sets off a show: first his name, then HANDSOME, then LEGENDARY,
/// each bigger than the last - and then round again from his name.
struct Glory {
    let word: String, name: String, icon: String, time: Float, speed: Float, gain: Int, color: UInt32
    static let all = [Glory(word: "BRUCE", name: "HANDSOME MODE", icon: "😎", time: 10, speed: 1.3, gain: 2, color: 0xffe27a),
                      Glory(word: "HANDSOME", name: "SUPER HANDSOME", icon: "🤩", time: 12, speed: 1.35, gain: 3, color: 0xff7ad0),
                      Glory(word: "LEGENDARY", name: "LEGENDARY MODE", icon: "👑", time: 15, speed: 1.4, gain: 5, color: 0x9ff3ff)]
}

enum RunnerEvent {
    case jump, flip, twist, vault, land(Float), heavyLand, roll, slide, lane, stumble, mantle, wallStart, wallJump, bounce, grind, step, rushOn, rushOff
    case power(Power), powerEnd(Power)
    case saved(V3)                   // the hoverboard took the hit (or the fall) for him
    case letter(String)              // a letter of the word he is spelling
    case handsomeOn, handsomeOff
    case smash(V3)                   // in Handsome Mode, or as Mega Bruce, whatever he runs into is knocked flying
    case carried(V3)                 // legends do not fall: he is set down on the next roof
    case warpIn, warpOut             // through the ring into the time tunnel, and out the far end
    case orb(Int)                    // streak position, for the rising pickup notes
    case trick(String, Int)          // name and points, shown as a pop-up
    case trainTop                    // landed on the top of a train or a container (counted for the achievements)
    case crash(String), fall(String)
}

final class Runner {
    static let gravity: Float = 30, jumpV: Float = 9.6, flipV: Float = 9.0, padV: Float = 17.5, rushTime: Float = 8, laneSnap: Float = 40      // (spec v2 G2a: was 34; in the new lane to 10 cm in 0.12 s, was 0.14 s)
    static let sideReach: Float = 0.7, slideQueue: Float = 0.3            // spec v2 G3: sideways distance counts 0.7 while changing lanes; G2b: a slide asked for during a haul-up waits this long

    weak var world: World?
    /// What pulls him down: less on the Moon (World.moonG).
    private var gravity: Float { Runner.gravity * (world?.lowGravity == true ? World.moonG : 1) }
    var pos = V3(0, 0, 0), vy: Float = 0, speed: Float = 0
    var lane = 0
    var grounded = true, jumps = 0
    var slideT: Float = 0, stumbleT: Float = 0
    var spin: Float = -1, spinDir: Float = 1          // somersault progress 0...1, forwards (+1) or a backflip (-1)
    var twist: Float = -1, twistDir: Float = 1        // 360 about the vertical
    var rollT: Float = -1, vaultT: Float = -1
    var grinding = false
    var mantle: (t: Float, y0: Float, y1: Float)?
    var wall: WallZone?
    var dead = false, falling = false
    var phase: Float = 0, lean: Float = 0
    var flow: Float = 0, rush = false, rushT: Float = 0
    var bonus = 0, orbs = 0
    var events: [RunnerEvent] = []

    private(set) var powerLeft = [Float](repeating: 0, count: Power.allCases.count)     // seconds of each power-up still to run
    private(set) var gliding = false                  // jetpack out of fuel, sinking back to the roofs
    private(set) var graceT: Float = 0                // just been saved or just landed from a flight: nothing can touch him
    private(set) var shieldT: Float = 0               // the screen is (or was just) covered - a city switching, Broken Game rebooting: nothing touches him, and a gap or a ledge he could not see puts him on the next roof
    /// Keeps him safe while he cannot see where he is going (Game: a switch's transition, a reboot).
    func shield(_ t: Float) { graceT = max(graceT, t); shieldT = max(shieldT, t) }
    /// 颜值, his looks: three to start with. Each stumble messes him up and costs one; with one left the next stumble ends the run.
    /// One comes back after every 12 s without a stumble, and Handsome Mode puts them all back.
    static let maxLooks = 3, looksBack: Float = 12
    private(set) var looks = Runner.maxLooks, looksT: Float = 0
    var dangerT: Float { looks <= 1 ? 1 : 0 }
    private(set) var word = 0                         // which word he is spelling: 0 BRUCE, 1 HANDSOME, 2 LEGENDARY
    private(set) var wordsDone = 0                    // how many words he has spelt this run (all three open the way to Heaven and Hell)
    private(set) var letterMask = 0                   // which of its letters he is holding
    private(set) var handsomeT: Float = 0             // seconds of the show left
    private(set) var tier = 0                         // which show is running: the word that set it off
    var handsome: Bool { handsomeT > 0 }
    var glory: Glory { Glory.all[tier] }
    var legend: Bool { handsome && tier == 2 }
    private(set) var warping = false                  // inside the time tunnel, or Heaven, or Hell
    private(set) var realm: Realm?                    // which of them
    private var velX: Float = 0

    private var coyote: Float = 0, jumpBuffer: Float = 0, rollBuffer: Float = 0, wallCooldown: Float = 0
    private var slideBuffer: Float = 0, lastCollect: V3?, laneFrom = 0      // (spec v2: a slide waiting for a haul-up to end; where the coins were last checked from; the lane a quick double swipe started from)
    private var wallEntryY: Float = 0, peakY: Float = 0, lastGroundY: Float = 0, lastRoofEnd: Float = 0
    private var lastLaneChange: Float = -9, prevLane = 0, lastOrb: Float = -9, orbStreak = 0, clock: Float = 0, slidStamp: Float = -9
    private var kong = false, airTricks = 0, carry: Float = 0
    private var finalScore: Int?            // frozen at the moment of the crash: sliding to a stop earns nothing
    // Skill (1.1, GAMEPLAY-10 A3-A5; the same rules and numbers as the web game): every trick's points as scored, CLOSE CALL, THREAD
    // and the chain bonuses - all part of the score already; this is their own tally, shown on the results.
    static let chainGap: Float = 2.5, closeCallTime: Float = 0.22
    private(set) var skill = 0, closeCalls = 0, threads = 0
    private(set) var chain = 0, bestChain = 0            // tricks within 2.5 s of each other; cashed in 2.5 s after the last
    private var chainT: Float = -9, mysteries = 0

    var distance: Float { max(0, pos.z) }
    var multiplier: Int { 1 + min(4, Int(flow)) }
    var score: Int { finalScore ?? (Int(distance) + bonus) }
    var bodyHeight: Float { (slideT > 0 || rollT >= 0) ? 0.85 : (spin >= 0 ? 1.2 : 1.7) }
    func has(_ p: Power) -> Bool { powerLeft[p.rawValue] > 0 }
    var flying: Bool { has(.jetpack) || gliding }
    private var boost: Float { has(.sneakers) ? 1.34 : 1 }                 // super sneakers: every jump goes higher and further
    var gain: Int { (has(.double) ? 2 : 1) * (handsome ? glory.gain : 1) }

    /// Handsome Mode, for spelling his name: ten seconds faster, everything scores double, every coin counts twice, and nothing on
    /// the roof can stop him - it is knocked flying instead. Spelling HANDSOME makes it Super Handsome (x3, and coins fly to him);
    /// spelling LEGENDARY makes it Legendary (x5, and he cannot even fall: he is carried over the gaps).
    func startHandsome(_ t: Int = 0) {
        tier = max(0, min(Glory.all.count - 1, t)); handsomeT = glory.time; looks = Runner.maxLooks; looksT = 0; stumbleT = 0; events.append(.handsomeOn)
    }

    /// Nothing can touch him for a moment (the Upside-Down City's world turning round him).
    func shield(for t: Float) { graceT = max(graceT, t) }
    #if DEBUG
    /// `-word N` (testing): start on a later word, to see its letters on the HUD.
    func skip(toWord w: Int) { word = max(0, min(Glory.all.count - 1, w)); letterMask = 0 }
    /// `-realm heaven|hell` (testing): count all three words as spelt, so the way to Heaven and Hell is open from the start.
    func spellAll() { wordsDone = Glory.all.count }
    #endif

    var move: Move {
        if dead { return falling ? .fall : .crash }
        if flying { return .fly }
        if mantle != nil { return .mantle }
        if let w = wall { return w.side > 0 ? .wallR : .wallL }
        if rollT >= 0 { return .roll }
        if spin >= 0 { return .flip }
        if !grounded { return vaultT >= 0 ? .vault : .air }
        if slideT > 0 { return .slide }
        if grinding { return .grind }
        return stumbleT > 0.45 ? .stumble : .run
    }

    func reset() {
        pos = V3(0, 0, 0); vy = 0; speed = 0; lane = 0; prevLane = 0; grounded = true; jumps = 0; slideT = 0; stumbleT = 0; spin = -1; spinDir = 1; twist = -1; rollT = -1; vaultT = -1
        grinding = false; mantle = nil; wall = nil; dead = false; falling = false; finalScore = nil; phase = 0; lean = 0; flow = 0; rush = false; rushT = 0; bonus = 0; orbs = 0; events = []
        coyote = 0; jumpBuffer = 0; rollBuffer = 0; slideBuffer = 0; lastCollect = nil; laneFrom = 0; wallCooldown = 0; peakY = 0; lastGroundY = 0; lastRoofEnd = 1e9; lastLaneChange = -9; lastOrb = -9; orbStreak = 0; clock = 0
        kong = false; airTricks = 0; carry = 0
        powerLeft = [Float](repeating: 0, count: Power.allCases.count); gliding = false; graceT = 0; looks = Runner.maxLooks; looksT = 0; letterMask = 0; handsomeT = 0
        word = 0; wordsDone = 0; tier = 0; warping = false; realm = nil; velX = 0
        skill = 0; closeCalls = 0; threads = 0; chain = 0; chainT = -9; bestChain = 0; mysteries = 0
    }

    /// A bonus the game gives him from outside: ON BEAT in The Song Is the World.
    func award(_ name: String, _ points: Int, flow add: Float = 0.4) { trick(name, points, flow: add) }
    private func trick(_ name: String, _ points: Int, flow add: Float) {
        let scored = points * multiplier * gain
        bonus += scored; flow = min(4.99, flow + add); events.append(.trick(name, scored))
        if points > 0, name != "JACKPOT" {                                  // (a red envelope's jackpot is luck, not skill)
            skill += scored
            chain = chain > 0 && clock - chainT <= Runner.chainGap ? chain + 1 : 1; chainT = clock; bestChain = max(bestChain, chain)
        }
    }
    /// 2.5 s with no new trick cashes the chain in: 10 · n · (n - 1) / 2 points from n = 2.
    private func cashChain() {
        let n = chain; chain = 0
        guard n >= 2 else { return }
        let pts = 10 * n * (n - 1) / 2
        bonus += pts; skill += pts; events.append(.trick("CHAIN x\(n)", pts))
    }
    /// A hit, a stumble or a crash: the chain ends with nothing, and nothing he was alongside is a close call any more.
    private func breakChain() { chain = 0; for o in world?.obstacles ?? [] { o.closeCall = false } }
    private func die(_ why: String, fall: Bool) {
        breakChain()
        finalScore = Int(distance) + bonus; dead = true; falling = fall
        if !fall { speed = -min(4, speed * 0.3) }                           // he bounces back off whatever he hit instead of sliding on through it
        events.append(fall ? .fall(why) : .crash(why))
    }
    private func loseFlow() { if rush { rush = false; flow = 1.5; events.append(.rushOff) } else { flow = max(0, flow - 2) } }

    // MARK: Power-ups

    func grant(_ power: Power) {
        var p = power
        Records.saw(.powers, power.rawValue)
        if p == .mystery {                                                  // a jackpot of coins, or one of the others at random
            mysteries += 1; let roll = Dice.onCourse(-mysteries) { (Dice.unit(), Dice.pick(Power.timed)) }      // (a SAME RUN: from the course's own stream)
            if roll.0 < 0.35 { orbs += Upgrades.jackpot(); events.append(.power(.mystery)); trick("JACKPOT", 300, flow: 0.5); return }
            p = roll.1
        }
        // the Bodyguard runs on a clock again (20 s, or until it takes a hit); a second one only starts the clock afresh, it does not stack
        powerLeft[p.rawValue] = Upgrades.endless(p) ? .infinity : p.duration; Records.saw(.powers, p.rawValue)      // (upgrades: Upgrades.swift; the top Bodyguard has no clock)
        if p == .jetpack {
            mantle = nil; wall = nil; grounded = false; grinding = false; gliding = false; slideT = 0; rollT = -1; spin = -1; twist = -1; vaultT = -1
            vy = 0; jumps = 1; kong = false; airTricks = 0; stumbleT = 0
            world?.spawnSky(from: pos.z + 16, length: max(50, World.speed(at: distance) * 1.3 * (p.duration - 1.2)))
        }
        events.append(.power(p))
    }

    /// The hoverboard takes one hit for him, then it is gone.
    private func spendBoard(at p: V3) { breakChain(); powerLeft[Power.board.rawValue] = 0; graceT = 1.3; stumbleT = 0; events.append(.powerEnd(.board)); events.append(.saved(p)) }

    // MARK: Input

    func input(_ s: Swipe) {
        guard !dead else { return }
        if flying { if s == .left || s == .right { shift(s) }; return }     // up there only steering matters
        switch s {
        case .up:
            if let w = wall {                                               // kick off the wall back towards the middle
                wall = nil; wallCooldown = 0.6; vy = 8.8 * boost; grounded = false; jumps = 1; prevLane = lane; lane -= w.side.signum(); peakY = pos.y
                events.append(.wallJump); trick("WALL KICK", 30, flow: 0.5); airTricks += 1
            } else if mantle != nil { jumpBuffer = 0.25; slideBuffer = 0 }
            else if grounded || coyote > 0 {
                if slideT > 0 {                                             // popping out of a slide throws a backflip
                    takeOff(Runner.jumpV * 1.1 * boost); spin = 0; spinDir = -1; airTricks = 1
                    events.append(.flip); trick("BACKFLIP", 30, flow: 0.5)
                } else {
                    // a late jump, right on top of a crate, turns into a vault over it
                    let reach = speed * 0.2 + 1.2
                    if let w = world, w.obstacles.contains(where: { !$0.done && $0.kind == .low && $0.y1 - $0.y0 > 0.6 && $0.z0 > pos.z && $0.z0 - pos.z < reach && abs(pos.x - $0.x) < $0.halfW + 0.28 }) {
                        takeOff(Runner.jumpV * boost); kong = true; vaultT = 0; events.append(.vault)
                    } else { takeOff(Runner.jumpV * boost); events.append(.jump) }
                }
            }
            else if jumps < 2 { vy = Runner.flipV * boost; jumps = 2; spin = 0; spinDir = 1; airTricks += 1; events.append(.flip); trick(twist >= 0 ? "CORKSCREW" : "FLIP", twist >= 0 ? 60 : 15, flow: twist >= 0 ? 0.8 : 0.45) }
            else { jumpBuffer = 0.18 }                                      // a touch early: it goes off the moment he lands
        case .down:
            if mantle != nil { slideBuffer = Runner.slideQueue; jumpBuffer = 0; break }      // (spec v2 G2b: hauling up: the slide goes off the moment he is up)
            if wall != nil { break }
            if grounded {
                if rollT >= 0 { rollT = -1 }                                // a roll flows straight into a slide
                if slideT < 0.3 { slideT = 0.78; slidStamp = clock; events.append(.slide) }
            } else { vy = min(vy, -18); rollBuffer = 0.6 }                  // dive: lands in a roll
        case .left, .right:
            if let w = wall {                                               // swiping away from the board kicks off it, same as swiping up
                if (s == .right ? 1 : -1) == -w.side.signum() { input(.up) }
                return
            }
            shift(s)
            if !grounded, mantle == nil, twist < 0 {                        // sideways in the air: a full twist
                twist = 0; twistDir = s == .right ? -1 : 1; airTricks += 1; events.append(.twist)
                trick(spin >= 0 ? "CORKSCREW" : "TWIST 360", spin >= 0 ? 60 : 25, flow: spin >= 0 ? 0.8 : 0.45)
            }
        }
    }

    private func shift(_ s: Swipe) {
        let to = max(-World.maxLane, min(World.maxLane, lane + (s == .right ? 1 : -1)))
        if to != lane, clock - lastLaneChange > 0.3 { laneFrom = lane }     // (spec v2 G2d: the lane a quick double swipe started from)
        if to != lane { prevLane = lane; lane = to; lastLaneChange = clock; events.append(.lane); watchCloseCall() }
    }
    /// The lane he has just left held something that would have hit him in under 0.22 s: if he now gets past it clean, that is a
    /// CLOSE CALL. Not while flying or untouchable (Handsome, Mega, Sprint, the board, a save's grace): there was no danger.
    private func watchCloseCall() {
        guard let w = world, !flying, !handsome, !has(.mega), !has(.sprint), !has(.board), graceT <= 0, shieldT <= 0, speed > 0 else { return }
        let px = World.x(prevLane), h = bodyHeight
        for o in w.obstacles {
            if o.done || o.closeCall || o.kind == .pad || !o.live { continue }
            let gap = o.z0 - pos.z
            if gap / (speed + 13) > Runner.closeCallTime { break }           // (13 m/s: the fastest thing that comes to meet him)
            let t = gap / (speed + o.closing)                               // something rolling at him closes faster than he runs (review, 2026-12-06)
            if t > Runner.closeCallTime { continue }
            if !(t > 0) { continue }
            if abs(px - o.x) >= o.halfW + 0.28 { continue }                 // not in the lane he left
            if !(pos.y < o.y1 - 0.08 && pos.y + h > o.y0 + 0.05) { continue }      // over it or under it anyway
            if o.climb && pos.y > o.y1 - 0.85 { continue }
            o.closeCall = true
        }
    }

    private func takeOff(_ v: Float) { vy = v; grounded = false; grinding = false; coyote = 0; jumps = 1; slideT = 0; rollT = -1; peakY = pos.y; airTricks = 0 }

    /// Carries him across to x on a critically damped spring: a lane change starts gently, gets there fast and stops without a jolt.
    /// Returns how far he moved, for the lean.
    private func steer(to x: Float, _ dt: Float) -> Float {
        let w = Runner.laneSnap, e = exp(-w * dt), d = pos.x - x, t = (velX + w * d) * dt
        velX = (velX - w * t) * e
        let nx = x + (d + t) * e, dx = nx - pos.x
        pos.x = nx; return dx
    }
    private func leanInto(_ dx: Float, _ dt: Float) { lean += (clamp(-dx / max(dt, 0.001) * 0.008, -0.1, 0.1) - lean) * (1 - exp(-8 * dt)) }     // a lane change barely tips him

    // MARK: Frame

    func update(dt: Float, world: World) {
        clock += dt
        if chain > 0, clock - chainT > Runner.chainGap { cashChain() }
        if dead {
            if falling { vy -= gravity * dt; pos.y += vy * dt; pos.z += speed * 0.35 * dt }
            else {
                speed *= exp(-5 * dt); pos.z += speed * dt
                let floor = world.roof(atZ: pos.z, x: pos.x)?.y ?? -999
                if pos.y > floor { vy -= gravity * dt; pos.y = max(floor, pos.y + vy * dt) }
                spin = -1; twist = -1; slideT = 0
            }
            return
        }
        for p in Power.timed where powerLeft[p.rawValue] > 0 {
            powerLeft[p.rawValue] -= dt
            if powerLeft[p.rawValue] <= 0 {
                powerLeft[p.rawValue] = 0; events.append(.powerEnd(p))
                if p == .jetpack { gliding = true }
                if p == .mega { graceT = max(graceT, 1.2) }                 // back to his own size, with a moment to get clear
            }
        }
        world.midas = has(.gold)
        graceT = max(0, graceT - dt); shieldT = max(0, shieldT - dt)
        if looks < Runner.maxLooks { looksT += dt; if looksT >= Runner.looksBack { looks += 1; looksT = 0; events.append(.trick("LOOKS +1", 0)) } }
        if handsomeT > 0 { handsomeT -= dt; if handsomeT <= 0 { handsomeT = 0; graceT = max(graceT, 1.2); events.append(.handsomeOff) } }
        if gain > 1 { carry += speed * dt * Float(gain - 1); if carry >= 1 { let n = Int(carry); bonus += n; carry -= Float(n) } }       // every metre counts double (or more)
        let here = world.warp(at: pos.z), inside = here != nil
        realm = here?.realm
        if inside != warping {                                              // through the ring
            warping = inside; events.append(inside ? .warpIn : .warpOut); graceT = max(graceT, inside ? 0.6 : 1.6)
            if inside, has(.jetpack) { powerLeft[Power.jetpack.rawValue] = 0; gliding = true; events.append(.powerEnd(.jetpack)) }      // down onto the track, where the coins are
        }

        let target = World.speed(at: distance) * (rush ? 1.1 : 1) * (stumbleT > 0 ? 0.7 : 1) * (flying ? 1.3 : 1) * (handsome ? glory.speed : 1) * (warping && realm == .tunnel ? 1.15 : 1) * (has(.slowmo) ? 0.7 : 1) * (has(.sprint) ? 1.45 : 1) * (warping && realm != .tunnel ? 0.72 : 1)      // (Heaven, Hell and his own world: slower, so that what they drop can be caught)
        speed += clamp(target - speed, -22 * dt, (flying || has(.sprint) ? 16 : 8) * dt)
        stumbleT = max(0, stumbleT - dt); slideT = max(0, slideT - dt); wallCooldown -= dt; jumpBuffer -= dt; rollBuffer -= dt; slideBuffer -= dt
        if rollT >= 0 { rollT += dt / 0.5; if rollT >= 1 { rollT = -1 } }
        if spin >= 0 { spin += dt / 0.56; if spin >= 1 { spin = -1 } }
        if twist >= 0 { twist += dt / 0.46; if twist >= 1 { twist = -1 } }
        if vaultT >= 0 { vaultT += dt / 0.45; if vaultT >= 1 { vaultT = -1 } }
        if rush {                                                           // RUSH is a timed burst: x5 and faster
            rushT -= dt; flow = 4.99
            if rushT <= 0 { rush = false; flow = 2; events.append(.rushOff) }
        } else {
            flow = max(0, flow - dt * 0.1)
            if flow >= 4 { rush = true; rushT = Runner.rushTime; events.append(.rushOn) }
        }

        if flying { fly(dt, world); return }
        world.flightY = nil

        if var m = mantle {                                                 // hauling up onto a ledge, quick so the run keeps its rhythm
            m.t += dt / 0.27
            pos.y = lerp(m.y0, m.y1, smooth(0, 0.8, m.t)); pos.z += speed * 0.55 * dt
            if m.t >= 1 { mantle = nil; grounded = true; jumps = 0; vy = 0; pos.y = m.y1; lastGroundY = m.y1; lastRoofEnd = 1e9; if jumpBuffer > 0 { jumpBuffer = 0; takeOff(Runner.jumpV * boost); events.append(.jump) } else if slideBuffer > 0 { slideBuffer = 0; slideT = 0.78; slidStamp = clock; events.append(.slide) } } else { mantle = m }
            _ = steer(to: World.x(lane), dt)
            collect(world, dt)
            return
        }

        pos.z += speed * dt
        leanInto(steer(to: wall.map { World.wallX($0.side) } ?? World.x(lane), dt), dt)             // lean into the lane change

        if let w = wall {
            if pos.z >= w.z1 { wall = nil; wallCooldown = 0.5; vy = 2.5; grounded = false; jumps = 1; peakY = pos.y }
            else {
                let u = (pos.z - w.z0) / (w.z1 - w.z0)
                pos.y = lerp(wallEntryY, w.y + 1.15 + 0.55 * sin(u * .pi), smooth(0, 0.22, u)); vy = 0
                phase += dt * speed * 1.5
            }
        } else {
            if !grounded { vy -= gravity * dt; pos.y += vy * dt; coyote -= dt; peakY = max(peakY, pos.y) }
            let under = world.ground(atZ: pos.z, x: pos.x, feet: pos.y)
            // a wall-run board alongside and nothing underfoot: take the wall
            if wallCooldown <= 0, under == nil || !grounded, let w = world.walls.first(where: { pos.z >= $0.z0 && pos.z < $0.z1 - 2 && $0.side == lane && pos.y > $0.y - 0.6 && pos.y < $0.y + 3.4 }),
               world.roof(atZ: pos.z + 0.6, x: World.x(lane)) == nil {
                wall = w; wallEntryY = pos.y; grounded = false; grinding = false; spin = -1; twist = -1; slideT = 0
                events.append(.wallStart); trick("WALL RUN", 50, flow: 0.9)
            } else if let r = under {
                let rise = r.y - pos.y
                if rise > 0.02 {                                            // we are below this roof's surface: it is a ledge in front of us
                    if rise <= 0.5 && grounded && r.kind != .roof { pos.y = r.y; lastGroundY = r.y }      // up a ramp, a step at a time
                    else if rise <= 0.5 { pos.y = r.y; land(r) }
                    else if rise <= 1.8 {
                        #if DEBUG
                        if r.ride != nil { NSLog("BR rode a moving train at %.0fm", pos.z) }
                        #endif
                        mantle = (0, pos.y, r.y); vy = 0; spin = -1; twist = -1; speed *= 0.85; flow = max(0, flow - 0.3); events.append(.mantle) }
                    else if has(.board) || legend || has(.sprint) || shieldT > 0 { rescue(onto: r) }
                    else { pos.z = r.z0 - 0.35; speed = 0; vy = min(vy, 0); die("Missed the ledge", fall: true) }
                } else if !grounded {
                    if vy <= 0 && pos.y <= r.y + 0.001 { land(r) }
                } else if pos.y > r.y + 0.05 { grounded = false; coyote = 0.1; peakY = pos.y; airTricks = 0 }       // ran off onto a lower roof
                else { pos.y = r.y; lastGroundY = r.y; if !r.isRail && r.kind == .roof { lastRoofEnd = r.z1 } }
            } else if grounded { grounded = false; coyote = 0.1; peakY = pos.y; airTricks = 0 }
            if !grounded && pos.y < lastGroundY - 7 {
                if has(.board) || legend || has(.sprint) || shieldT > 0, let next = world.roofs.filter({ !$0.isRail && $0.kind == .roof && $0.z1 > pos.z + 4 }).min(by: { $0.z0 < $1.z0 }) { rescue(onto: next) } else { die("Fell off the roof", fall: true) }
            }

            let onRail = grounded && (under?.isRail ?? false)
            if onRail && !grinding { events.append(.grind); trick("RAIL GRIND", 40, flow: 0.7) }
            grinding = onRail
        }
        if dead { return }

        // obstacles
        let h = bodyHeight
        for o in world.obstacles where !o.done {
            if o.z0 > pos.z + 0.42 { break }
            let inColumn = abs(pos.x - o.x) < o.halfW + 0.28
            if o.z1 < pos.z - 0.1 {                                         // behind us now (generous at the back edge, so cutting in right after a wall is safe): a clean pass?
                o.done = true
                let close = o.closeCall; o.closeCall = false
                if close && !inColumn { closeCalls += 1; trick("CLOSE CALL", 20, flow: 0.3) }
                switch o.kind {
                case .low: if inColumn, kong || pos.y > o.y0 + 0.4 { trick(kong ? "KONG VAULT" : "CLEAN JUMP", kong ? 45 : 20, flow: 0.7); kong = false }
                case .bar: if clock - slidStamp < 1.0 { trick("SLIDE", 20, flow: 0.7) } else { trick("OVER THE TOP", 60, flow: 1.0) }
                case .wall:
                    if inColumn {
                        if pos.y > o.y0 + 1.2 { trick("OVER THE WALL", 80, flow: 1.0) }
                        else if o.motion != nil && graceT <= 0 { trick("DAREDEVIL", 50, flow: 0.8) }            // straight through a vent between blasts, or under an icicle before it falls
                    }
                    else if !close && clock - lastLaneChange < 0.5 && abs(pos.x - o.x) < o.halfW + 1.5 { trick("NEAR MISS", 35, flow: 0.7) }      // (a CLOSE CALL for this wall replaces it: one reward per dodge)
                case .drone:
                    if inColumn { trick(clock - slidStamp < 1.0 ? "DRONE DUCK" : "DRONE HOP", 45, flow: 0.8) }
                    else if !close && abs(pos.x - o.x) < o.halfW + 1.7 { trick("CLOSE CALL", 30, flow: 0.6) }      // (a last-moment dodge out of its lane already counted above)
                case .pad: break
                }
                continue
            }
            guard o.live, inColumn, pos.y < o.y1 - 0.08, pos.y + h > o.y0 + 0.05 else { continue }
            if o.kind == .pad {
                o.done = true; takeOff(Runner.padV); spin = 0; spinDir = 1; airTricks = 1; events.append(.bounce); trick("LAUNCH", 25, flow: 0.4)
                continue
            }
            if o.climb && pos.y > o.y1 - 0.85 { continue }                  // high enough to land on its top: the ground check puts him up there as he reaches it
            if let top = o.climbTo, !grounded, mantle == nil, wall == nil, pos.y > top - 1.9, pos.z < o.z0 + 0.8, inColumn {      // reached the end of a train (or a container) in the air, a little short of its top: he grabs the edge and hauls himself up, the way he takes a ledge
                mantle = (0, pos.y, top); vy = 0; spin = -1; twist = -1; speed *= 0.9; events.append(.mantle); trick("CLIMB", 20, flow: 0.4)
                return
            }
            if graceT > 0 { continue }                                      // still flickering from the last save: nothing touches him
            if o.kind == .low, kong, pos.y > o.y0 + 0.2 { pos.y = max(pos.y, o.y1 - 0.07); vy = max(vy, 2.5); continue }    // vaulting: his hands on the crate carry him over
            if handsome || has(.mega) || has(.sprint) {                     // too handsome - or too big, or going too fast - to be stopped
                o.done = true; o.node?.removeFromParentNode(); bonus += 30 * multiplier * gain
                events.append(.smash(V3(o.x, (o.y0 + o.y1) / 2, (o.z0 + o.z1) / 2)))
                continue
            }
            if has(.board) {                                                // the board smashes through it and is spent
                o.done = true; o.node?.removeFromParentNode(); loseFlow()
                spendBoard(at: V3(o.x, (o.y0 + o.y1) / 2, (o.z0 + o.z1) / 2))
                continue
            }
            // a stumble instead of a wipeout: he only clipped the top of a crate, or he swerved sideways into something he was already alongside
            let clipped = o.kind == .low && pos.y > o.y0 + 0.5
            let sideOn = o.climb && pos.z > o.z0 + 0.6 && prevLane != lane && abs(World.x(prevLane) - o.x) >= o.halfW + 0.28      // into the side of a train or a container, not its end
            // (spec v2 G2d: a quick two-lane dash clipping the middle lane's crate bounces him back to the lane the dash started from)
            let back: Int? = abs(World.x(prevLane) - o.x) >= o.halfW + 0.28 ? prevLane : laneFrom != lane && abs(laneFrom - lane) == 2 && abs(World.x(laneFrom) - o.x) >= o.halfW + 0.28 ? laneFrom : nil
            let brushed = (o.kind == .low || o.kind == .wall) && (clock - lastLaneChange < 0.3 || sideOn) && prevLane != lane && back != nil
            if (clipped || brushed) && looks > 1 {
                breakChain()
                looks -= 1; looksT = 0; stumbleT = 0.9; graceT = 0.45; kong = false; vaultT = -1; loseFlow()
                if brushed, let back { lane = back; lastLaneChange = clock }      // bounced back into the lane he came from
                else { o.done = true; vy = max(vy, 4.5); grounded = false; jumps = 2; peakY = pos.y; airTricks = 0 }
                events.append(.stumble)
                continue
            }
            #if DEBUG
            NSLog("BR hit %@ lane=%d x=%.2f z=%.2f y=%.2f | ob x=%.2f z0=%.2f z1=%.2f | grounded=%d speed=%.1f sinceLane=%.2f danger=%.1f", String(describing: o.kind), lane, pos.x, pos.z, pos.y, o.x, o.z0, o.z1, grounded ? 1 : 0, speed, clock - lastLaneChange, dangerT)
            #endif
            let why: String
            switch o.kind {
            case .low: why = "Ran straight into a crate"
            case .bar: why = "Clotheslined by a pipe"
            case .wall: why = "Ran into a wall"
            default: why = "Flattened by a drone"
            }
            die(clipped || brushed ? "Messed up his hair one time too many" : o.why ?? why, fall: false)
            return
        }
        collect(world, dt)

        if grounded && slideT <= 0 && rollT < 0 && !grinding {
            let before = sin(phase)
            phase += dt * speed * lerp(1.75, 1.3, smooth(2.5, 9.2, speed))
            if before * sin(phase) < 0 { events.append(.step) }
        }
    }

    /// Jetpack: up above everything, steering between the lanes for the coins. When the fuel runs out he sinks back onto the next roof
    /// with room to land on, and nothing can hurt him for a moment after touchdown.
    private func fly(_ dt: Float, _ world: World) {
        pos.z += speed * dt
        leanInto(steer(to: World.x(lane), dt), dt)
        for o in world.obstacles where !o.done { if o.z1 < pos.z { o.done = true } else if o.z0 > pos.z { break } }      // flown over: no points for those
        if !gliding {
            pos.y += (world.skyY(pos.z + 6) - pos.y) * (1 - exp(-3.2 * dt)); vy = 0
        } else if let r = world.ground(atZ: pos.z, x: pos.x, feet: pos.y), !r.isRail {
            let up = pos.y - r.y
            if up < 1.5 || up / 12 * speed < r.z1 - pos.z - 4 {             // enough of this roof left to come down on
                pos.y = max(r.y, pos.y - 12 * dt)
                if pos.y <= r.y + 0.001 { gliding = false; graceT = max(graceT, 1.6); lastRoofEnd = r.z1; peakY = r.y; vy = -3; land(r) }
            }
        }
        world.flightY = flying ? pos.y : nil
        collect(world, dt)
    }

    /// The hoverboard's last trick: instead of falling he is carried over to the next roof, and the board is gone.
    private func rescue(onto r: Roof) {
        let from = pos
        pos = V3(World.x(lane), r.y, max(pos.z, r.z0 + 2)); vy = 0; grounded = true; grinding = false; jumps = 0; velX = 0
        spin = -1; twist = -1; vaultT = -1; rollT = -1; slideT = 0; mantle = nil; wall = nil; kong = false; airTricks = 0
        speed = max(9, speed * 0.8); lastGroundY = r.y; lastRoofEnd = r.z1; peakY = r.y
        if legend || has(.sprint) { graceT = max(graceT, 1.0); events.append(.carried(from)) } else { loseFlow(); spendBoard(at: from) }      // a legend (or a sprint) keeps his board for later
    }

    private func land(_ r: Roof) {
        let y = r.y, impact = -vy, drop = peakY - y
        if r.kind == .container && !grounded { events.append(.trainTop) }
        #if DEBUG
        if r.ride != nil { NSLog("BR rode a moving train at %.0fm", pos.z) }
        #endif
        if !r.isRail && r.kind == .roof {                                   // a full roof, not a rail or a crate: did we just cross open air to reach it?
            if r.z0 > lastRoofEnd + 1 { trick("GAP CLEARED", 10, flow: 0.4) }
            lastRoofEnd = r.z1
        }
        pos.y = y; vy = 0; grounded = true; jumps = 0; spin = -1; twist = -1; vaultT = -1; kong = false; lastGroundY = y
        if airTricks >= 2 { trick("AIR COMBO ×\(airTricks)", 30 * airTricks, flow: 0.6) }
        airTricks = 0
        if drop > 3.0 {
            if rollBuffer > 0 { rollT = 0; events.append(.roll); trick("ROLL", 40, flow: 0.6) } else { stumbleT = 0.22; events.append(.heavyLand) }
        } else if rollBuffer > 0 { rollT = 0; events.append(.roll) } else { events.append(.land(impact)) }
        if jumpBuffer > 0 { jumpBuffer = 0; takeOff(Runner.jumpV * boost); events.append(.jump) }
    }

    private func collect(_ world: World, _ dt: Float) {
        // coins come to him only with the magnet (or when he is Super Handsome or better): otherwise he has to touch them
        let pull: Float = has(.magnet) || (handsome && tier >= 1) ? 9 : 0, c = V3(pos.x, pos.y + 0.9, pos.z)
        // spec v2 G3: the touch is swept from where he was at the last check (no orb slips between two frames at top speed on a slow
        // phone), and while he is changing lanes sideways distance counts 0.7 (a weave can be taken whole at top speed)
        var from = lastCollect ?? c; lastCollect = c
        if c.z - from.z > 6 || c.z < from.z { from = c }
        let kx: Float = abs(velX) > 1 ? Runner.sideReach : 1, sx = (c.x - from.x) * kx, sy = c.y - from.y, sz = c.z - from.z, ss = sx * sx + sy * sy + sz * sz
        for o in world.orbs where !o.taken && abs(o.p.z - c.z) < max(4, pull) {
            var d = simd_distance(o.p, c)
            if pull == 0 {                                                  // closest approach along the swept path
                let ax = (from.x - o.p.x) * kx, ay = from.y - o.p.y, az = from.z - o.p.z, u = ss > 0 ? max(0, min(1, -(ax * sx + ay * sy + az * sz) / ss)) : 0
                let ex = ax + sx * u, ey = ay + sy * u, ez = az + sz * u
                d = (ex * ex + ey * ey + ez * ez).squareRoot()
            }
            if d < pull, d > 0.01 {                                         // drawn in, always faster than he runs so none trail behind
                let step = min(d, max(d * (1 - exp(-16 * dt)), (speed + 12) * dt))
                o.p += (c - o.p) / d * step; d -= step
            }
            if d < 0.95 {
                o.taken = true; o.node.removeFromParentNode()
                orbStreak = clock - lastOrb < 0.7 ? min(7, orbStreak + 1) : 0; lastOrb = clock
                orbs += (handsome ? glory.gain : 1) * (has(.frenzy) ? 3 : 1); bonus += 5 * multiplier * gain; flow = min(4.99, flow + 0.03)
                events.append(.orb(orbStreak))
                if o.weave > 0 {                                            // the last orb of a weave, none of it missed: THREAD
                    let left = (world.weaves[o.weave] ?? 1) - 1
                    if left <= 0 { world.weaves[o.weave] = nil; threads += 1; trick("THREAD", 30, flow: 0.4) } else { world.weaves[o.weave] = left }
                }
            }
        }
        for k in world.letters where !k.taken && abs(k.p.z - pos.z) < 1.4 && abs(k.p.x - pos.x) < 1.3 && abs(k.p.y - c.y) < 0.95 {
            k.taken = true; k.node.removeFromParentNode()
            guard k.word == word else { continue }                          // left over from the word before
            let text = Array(Glory.all[word].word)
            letterMask |= 1 << k.index; bonus += 50 * multiplier * gain; events.append(.letter(String(text[k.index])))
            if letterMask == (1 << text.count) - 1 {                        // the word is spelt: on with the show, and on to the next word
                let done = word; wordsDone += 1
                word = (word + 1) % Glory.all.count; letterMask = 0; startHandsome(done)
            }
            world.setWord(word, holding: letterMask)
        }
        guard !flying else { return }
        for k in world.pickups where !k.taken && abs(k.p.z - pos.z) < 1.4 && abs(k.p.x - pos.x) < 1.3 && abs(k.p.y - c.y) < 2.4 {
            k.taken = true; k.node.removeFromParentNode(); grant(k.kind)
        }
    }
}
