// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit
import simd

// The course: an endless chain of rooftops built a little ahead of the runner and torn down behind him.
// Collision is deliberately simple - roofs are flat slabs, obstacles are boxes.

/// What a walkable surface is: a roof; the top of a crate; the top of a row of freight containers. The last two can be landed on
/// (and run along, and jumped off) but not walked up onto - run into one and it is an obstacle like any other.
enum RoofKind { case roof, top, container }
struct Roof { let z0: Float, z1: Float, y: Float, xMin: Float, xMax: Float
    var gen = 0                                             // which stretch of the course it was laid with (see World.enter)
    var kind = RoofKind.roof
    var isRail: Bool { kind == .roof && xMax - xMin < 3 }
    var landingOnly: Bool { kind != .roof }
    var ride: Obstacle? = nil                               // the top of a moving train: it goes where the train goes
    var shift: Float { ride.map { ($0.z0 + $0.z1) / 2 - $0.home } ?? 0 }
    func covers(_ z: Float, _ x: Float) -> Bool { let d = shift; return z >= z0 + d && z <= z1 + d && x >= xMin && x <= xMax } }

enum ObKind { case low, bar, wall, pad, drone }       // jump it, slide under it, go round it, bounce off it, duck or dodge it

/// How an obstacle moves, for the ones that do.
enum Motion {
    case sweep(amp: Float, rate: Float, phase: Float)       // back and forth across the lanes
    case timed(period: Float, on: Float, phase: Float)      // dangerous for `on` seconds out of every `period`
    case roll(speed: Float, from: Float)                    // sets off to meet him once he is within `from` metres
    case drop(from: Float)                                  // falls into its lane once he is within `from` metres
}

final class Obstacle {
    let kind: ObKind, halfW: Float, home: Float              // home: where along the roof it was put down
    var z0: Float, z1: Float, y0: Float, y1: Float
    var x: Float
    var done = false
    var live = true                                         // false while it cannot hurt: a vent between blasts, an icicle still in the air
    var closeCall = false                                   // a lane change took him out of its way at the last moment (GAMEPLAY-10 A3): passing it is a CLOSE CALL
    var node: SCNNode?
    var motion: Motion?
    var started: Float = -1                                 // when a roller or a faller was set off
    var closing: Float = 0                                  // how fast it comes to meet him
    var why: String?                                        // what the wipeout screen says, when "ran into a wall" will not do
    var faded = false                                       // already behind him and cleared out of the camera's way
    var turns = true                                        // a sweeper that swings round into its run (a gate on a rail does not)
    var climbTo: Float?                                     // a parked train or a container: the height of the top he can haul himself up onto from its end
    var climb = false                                       // a train or a container: arriving within reach of its top he goes up onto it, not into it
    var spins = true                                        // a low roller that turns over as it comes (chickens run instead)
    var gen = 0                                             // which stretch of the course it was laid with

    init(_ kind: ObKind, x: Float, halfW: Float, z0: Float, z1: Float, y0: Float, y1: Float) {
        self.kind = kind; self.x = x; self.halfW = halfW; self.z0 = z0; self.z1 = z1; self.y0 = y0; self.y1 = y1; home = (z0 + z1) / 2
    }
}
struct WallZone { let side: Int, z0: Float, z1: Float, y: Float; var gen = 0 }      // a board to wall-run along; side is the outer lane it hangs beside
final class Orb { let node: SCNNode; var p: V3; var taken = false, sky = false, weave = 0; init(_ n: SCNNode, _ p: V3) { node = n; self.p = p } }
/// One letter of the word he is spelling (`word` says which: his name, HANDSOME or LEGENDARY) and where in it the letter goes.
final class Letter { let word: Int, index: Int, node: SCNNode, p: V3; var taken = false; init(_ w: Int, _ i: Int, _ n: SCNNode, _ p: V3) { word = w; index = i; node = n; self.p = p } }
final class Pickup { let kind: Power, node: SCNNode, p: V3; var taken = false; init(_ k: Power, _ n: SCNNode, _ p: V3) { kind = k; node = n; self.p = p } }
struct Hint { let z0: Float, z1: Float, text: String; var gen = 0 }

final class World {
    static let lane: Float = 2.2, maxLane = 1, width: Float = 9.4
    /// How fast everything that swings or slides across the lanes goes (gates, wrecking balls, blades, robots...): a fifth slower than
    /// it was (2026-10-23), so where it will be when he gets there can be read in time.
    static let sweepPace: Float = 0.8
    static let lanes = Array(-maxLane...maxLane)                       // three lanes
    /// Lane +1 is on the right of the screen (the camera looks down +z, which puts +x on the left).
    static func x(_ lane: Int) -> Float { -Float(lane) * World.lane }
    static func wallX(_ side: Int) -> Float { x(side) - Float(side.signum()) * 0.55 }        // where he runs when he is on a wall board
    /// Like the Chrome dinosaur game: an easy pace to start, then a steady, even climb the farther he gets, up to a top speed.
    static let startSpeed: Float = 18, cruiseSpeed: Float = 29, topSpeed: Float = 43, gainPer100m: Float = 0.9, lateGainPer100m: Float = 0.5     // was 12: he starts at a proper run now
    /// What turns up as a power-up. They are dealt from a shuffled deck, so every kind comes round before any comes again: each deck
    /// holds the eight everyday ones once, the hijacked drone and the red envelope seven times in ten, Golden Touch four times in ten.
    static let everyDeck: [Power] = [.magnet, .board, .sneakers, .double, .mega, .slowmo, .frenzy, .sprint]
    /// The time tunnel. Once he is past `warpFrom` metres, every further 100 m is one roll of the dice: `warpChance` that the next
    /// roof ends in the ring. Inside there is nothing but track and coins for `warpTime` seconds; then no ring for `warpRest` metres.
    static var warpFrom: Float = 500, warpChance: Float = 0.007
    static let warpTime: Float = 11, warpRest: Float = 400, warpChunk: Float = World.width * 6
    /// Faster the longer he runs: 0.8 m/s more every 100 m up to cruising pace at 1500 m, then slower but still climbing, to 42 m/s near 4.6 km.
    static var far: Float = 0              // test switch: the course and the pace as they are this many metres further on
    /// Fast Mode (his wish): from a running start, faster and faster with no end in sight - only at 160 m/s (576 km/h) does it stop gaining.
    static var fast = false
    /// The Last Run (LastRun.swift): a run through every world, so no doors, no time tunnel or realms and no gravity gates - just the way.
    static var lastRun = false
    static let fastStart: Float = 32, fastGain: Float = 2.5, fastTop: Float = 160      // flat out by about 5 km
    static func speed(at distance: Float) -> Float {
        if fast { return min(fastTop, fastStart + max(0, distance + far) / 100 * fastGain) }
        let d = max(0, distance + far), early = startSpeed + d / 100 * gainPer100m
        if early <= cruiseSpeed { return early }
        let past = d - (cruiseSpeed - startSpeed) / gainPer100m * 100
        return min(topSpeed, cruiseSpeed + past / 100 * lateGainPer100m)
    }

    let root = SCNNode()
    private let city = SCNNode(), tunnel = SCNNode()       // the roofs, and the stretches of time tunnel: only one of the two is ever on show
    private(set) var roofs: [Roof] = [], obstacles: [Obstacle] = [], walls: [WallZone] = [], orbs: [Orb] = [], hints: [Hint] = [], pickups: [Pickup] = []
    private(set) var warps: [(z0: Float, z1: Float, y: Float, realm: Realm)] = []
    private var warpLeft: Float = 0, warpCheck: Float = 0, afterWarp = false
    var weaves: [Int: Int] = [:]                 // GAMEPLAY-10 A2: orbs of each weaving line still lying on the roofs (by the line's id)
    private var weaveSerial = 0
    /// City doors. Past `doorFirst` metres, and then every `doorGap`, a doorway stands in one of the three lanes; it leads to another city,
    /// picked at random. He may run through it or keep to the other lanes and stay where he is: the roofs beyond are laid for the city
    /// he is in, and only if he goes through are they taken up and laid again for the new one (`enter`).
    final class Door {
        let z: Float, theme: Int, lane: Int, x: Float, y: Float, top: Float     // top: the underside of the lintel
        fileprivate let view: SCNNode, hinges: [SCNNode], gen: Int, end: Float
        fileprivate var state: (Float, Float, Int, Int, Float, Power, Float, Int, Float, Float) = (0, 0, 0, 0, 0, .mystery, 0, 0, 0, 0)      // where the builder stood once the door's own roof was laid
        fileprivate var more: (Float, Float, [Power], Set<Int>) = (0, 120, [], [])      // and the rest of what decides the course beyond it (a SAME RUN is laid again from exactly here): the next train, the next gravity gate, the power-ups still in the deck, where doors have led
        fileprivate(set) var open = false
        fileprivate init(z: Float, theme: Int, lane: Int, y: Float, top: Float, view: SCNNode, hinges: [SCNNode], gen: Int, end: Float) {
            self.z = z; self.theme = theme; self.lane = lane; x = World.x(lane); self.y = y; self.top = top; self.view = view; self.hinges = hinges; self.gen = gen; self.end = end
        }
    }
    #if DEBUG
    static let doorTo = UserDefaults.standard.string(forKey: "doorTo").flatMap { Int($0) }
    #endif
    static var doorFirst: Float = 380, doorGap: ClosedRange<Float> = 850...950      // with the door's own stretch, about 1000 m from one door to the next
    private(set) var doors: [Door] = []
    private var nextDoor: Float = 0, home = Place.newYork                  // home: the city the run starts in
    private var doorSeen: Set<Int> = []                                     // where this run's doors have led (no place twice till every place has had its door)
    private var serial = 0                                                  // counts the stretches of course as they are laid
    /// The lie of the land. The ground is `drop` below `baseY` (where the course began, or the door he last came through), and the
    /// course keeps within `band` of that height: over low ground it cannot wander far up or down.
    private(set) var baseY: Float = 0
    private var drop: Float = 90, band: ClosedRange<Float> = -8...16, homeDrop: Float = 90, homeBand: ClosedRange<Float> = -8...16
    private let leafMat = Art.material(Art.doorLeaf)
    private(set) var now: Float = 0        // the time the course was last moved on to
    var midas = false                      // Golden Touch: whatever stands ahead of him turns into coins
    var poofs: [V3] = []                   // where that has just happened, for the sparkle
    fileprivate typealias Course = (Float, Float, [Power], Set<Int>)       // nextTrain, nextFlip, powerDeck, doorSeen (Door.more)
    private typealias Builder = (Float, Float, Int, Int, Float, Power, Float, Int, Float, Float)      // where the builder stood: cursorZ, cursorY, count, freeLane, nextPower, lastPower, nextLetter, letterCursor, warpCheck, nextDoor
    private struct Sec { let node: SCNNode, zEnd: Float; var gen = 0; var after: Builder? = nil; var more: Course = (0, 120, [], []) }      // after: the builder's state once this stretch was laid (more: and the rest of it, as a door keeps it)
    private var sections: [Sec] = []
    private var cursorZ: Float = 0, cursorY: Float = 0, count = 0, freeLane = 0
    private var roofStart: Float = -.greatestFiniteMagnitude              // where the roof being laid begins: a weave of coins never starts before it, out over the gap (review, 2026-12-06)
    private var nextTrain: Float = 0
    /// The Upside-Down City's gravity gates ahead of him (their z), and where the next one may go.
    var flipGates: [Float] = []
    /// Where his best run ended (metres), so that a flag can be planted there; cleared once it is.
    var bestMark: Float?
    private var nextFlip: Float = 120
    private var nextPower: Float = 0, lastPower = Power.mystery, powerDeck: [Power] = []
    private func dealPower() -> Power {
        if powerDeck.isEmpty {
            var d = World.everyDeck
            if Dice.unit() < 0.7 { d.append(.jetpack) }; if Dice.unit() < 0.7 { d.append(.mystery) }; if Dice.unit() < 0.4 { d.append(.gold) }
            d = Dice.shuffled(d); if d[0] == lastPower { d.swapAt(0, d.count - 1) }       // never the same one twice running across decks either
            powerDeck = d
        }
        lastPower = powerDeck.removeFirst(); return lastPower
    }
    var flightY: Float?                    // set while he is on the jetpack: the coins in the sky ride at his height

    // shared looks
    private let roofMat = Art.material(Art.roof(), repeats: true)
    var tutorial = true                    // his first runs teach the moves one roof at a time; after that the course is random from the first step
    private let facadeMats: [SCNMaterial] = Art.facades.map { Art.material($0, emission: Art.facadeGlow, glow: 0.3, repeats: true) }
    private let parapetMat = Art.material(UIColor(hex: 0x8d93a6)), metalMat = Art.material(UIColor(hex: 0x9aa3b5)), darkMat = Art.material(UIColor(hex: 0x2a2f42))
    private let crateMat = Art.material(Art.crate), wallMat = Art.material(UIColor(hex: 0x232842))
    private let railMat = Art.material(UIColor(hex: 0xffc61a)), redMat = Art.material(UIColor(hex: 0xff3b4a), lighting: .constant, emission: UIColor(hex: 0xff3b4a), glow: 2)
    private let hazardEdge: SCNMaterial, pipeMat: SCNMaterial, padMat: SCNMaterial, boardMat: SCNMaterial
    private let arrowMats: [Int: SCNMaterial]
    private let floorArrow: SCNMaterial
    private let signMats: [SCNMaterial]
    private let frameMats: [SCNMaterial] = [0x7df9ff, 0xff5fa8, 0xffc61a].map { Art.material(UIColor(hex: UInt32($0)), lighting: .constant, emission: UIColor(hex: UInt32($0)), glow: 1.1) }
    private let orbGeo: SCNGeometry
    private let powerMats: [Power: (badge: SCNMaterial, pillar: SCNMaterial)]
    private(set) var place = Place.newYork
    /// On the Moon he weighs a good deal less: gravity there is this much of the usual, so each jump goes higher and further.
    static let moonG: Float = 0.6
    var lowGravity: Bool { place == .moon }
    private var paint: [UInt32: SCNMaterial] = [:], lamp: [UInt32: SCNMaterial] = [:]
    private let steamMat: SCNMaterial = { let m = Art.material(UIColor.white, lighting: .constant); m.transparency = 0.5; m.writesToDepthBuffer = false; m.isDoubleSided = true; return m }()
    private let targetMat: SCNMaterial = { let m = Art.material(Art.target, lighting: .constant, emission: Art.target, glow: 1.2); m.isDoubleSided = true; m.writesToDepthBuffer = false; return m }()
    private let iceMat = Art.material(UIColor(hex: 0xbfe6ff), lighting: .constant, emission: UIColor(hex: 0x7fd0ff), glow: 0.5)
    static var moreSpecials = false        // test switch: each city's own obstacles turn up far more often
    static var freshOnly: Int? = UserDefaults.standard.object(forKey: "freshKind") as? Int ?? UserDefaults.standard.string(forKey: "freshKind").flatMap { Int($0) }      // test switch: only that one of them
    static var moreFresh = false           // test switch: the same for the obstacles every city shares
    private let twisterMat: SCNMaterial = { let m = Art.material(UIColor(hex: 0x8f897c), lighting: .constant); m.transparency = 0.72; m.isDoubleSided = true; return m }()
    private let cowMat = Art.material(Art.cowHide)
    private(set) var letters: [Letter] = []
    private var nextLetter: Float = 0, letterCursor = 0
    private(set) var word = 0, letterMask = 0              // the word he is spelling and the letters of it he holds: the course only offers the ones he still needs
    private var letterMats: [String: SCNMaterial] = [:]
    private let trackMat: SCNMaterial = {
        let m = Art.material(Art.grid, emission: Art.grid, glow: 1.5, repeats: true); m.isDoubleSided = true
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(1, 6, 1); m.emission.contentsTransform = SCNMatrix4MakeScale(1, 6, 1); return m
    }()
    private let swirlMat: SCNMaterial = { let m = Art.material(Art.swirl, lighting: .constant, emission: Art.swirl, glow: 1.5); m.isDoubleSided = true; return m }()
    private let clockMat: SCNMaterial = {
        let m = Art.material(Art.clock, lighting: .constant, emission: Art.clock, glow: 0.7); m.multiply.contents = UIColor(hex: 0x9fe8ff); m.isDoubleSided = true; m.transparency = 0.85; return m
    }()

    /// Starts him on a new word (or tells the course which letters of this one he now holds). Letters of the old word are cleared away.
    func setWord(_ w: Int, holding mask: Int) {
        if w != word { for k in letters where k.word != w { k.taken = true; k.node.removeFromParentNode() }; letterCursor = 0 }
        word = w; letterMask = mask
    }
    func warp(at z: Float) -> (z0: Float, z1: Float, y: Float, realm: Realm)? { warps.first { z >= $0.z0 && z < $0.z1 } }
    /// The roofs or the tunnel: whichever he is in.
    func showTunnel(_ on: Bool) { city.isHidden = on; tunnel.isHidden = !on }

    init() {
        root.addChildNode(city); root.addChildNode(tunnel); tunnel.isHidden = true
        func tiled(_ img: UIImage, _ sx: Float, _ sy: Float, glow: CGFloat = 0, lighting: SCNMaterial.LightingModel = .lambert) -> SCNMaterial {
            let m = Art.material(img, lighting: lighting, emission: glow > 0 ? img : nil, glow: glow, repeats: true)
            m.diffuse.contentsTransform = SCNMatrix4MakeScale(sx, sy, 1); m.emission.contentsTransform = SCNMatrix4MakeScale(sx, sy, 1)
            return m
        }
        hazardEdge = tiled(Art.hazard, 12, 1)
        pipeMat = tiled(Art.hazard, 1, 14)
        padMat = tiled(Art.padTex, 6, 3, glow: 1.5)
        boardMat = tiled(Art.boardTex, 1, 1, glow: 1.3)
        var am: [Int: SCNMaterial] = [:]
        for d in [-1, 1] { let img = Art.arrow(d); am[d] = Art.material(img, lighting: .constant, emission: img, glow: 1.2) }
        arrowMats = am
        let fa = Art.arrow(0, color: 0x7df9ff, back: nil)
        floorArrow = Art.material(fa, lighting: .constant, emission: fa, glow: 1.4); floorArrow.isDoubleSided = true
        signMats = [("RUN", 0xff5fa8), ("BRUCE 27", 0x7df9ff), ("跑酷", 0xffc61a), ("JUMP", 0x8dff8a), ("GO BRUCE", 0xff8a2a), ("BRUCE!", 0xff5fa8)].map { let img = Art.sign($0.0, color: UInt32($0.1)); return Art.material(img, lighting: .constant, emission: img, glow: 1.3) }
        // coins with his face struck on them: a round card that spins on the spot
        let coin = SCNPlane(width: 0.66, height: 0.66); coin.cornerRadius = 0.33; coin.cornerSegmentCount = 5
        let cm = Art.material(Art.coin, lighting: .constant, emission: Art.coin, glow: 0.25); cm.isDoubleSided = true
        coin.materials = [cm]
        orbGeo = coin
        var pm: [Power: (badge: SCNMaterial, pillar: SCNMaterial)] = [:]
        for k in Power.allCases {
            let badge = Art.badge(k.icon, color: k.color)
            let b = Art.material(badge, lighting: .constant, emission: badge, glow: 0.35); b.writesToDepthBuffer = false
            let p = Art.material(Art.pillar(k.color), lighting: .constant); p.blendMode = .add; p.writesToDepthBuffer = false; p.isDoubleSided = true
            pm[k] = (b, p)
        }
        powerMats = pm
        // Everything on the course is lit the way the city round it is: crates have the grain of real boards, the walls across the
        // lanes that of cast concrete; rails and ducts are bare metal that mirrors the sky.
        Art.solid(parapetMat, 0x8d93a6); Art.solid(metalMat, 0x9aa3b5, metal: true); Art.solid(darkMat, 0x2a2f42, rough: 0.6); Art.solid(railMat, 0xffc61a, metal: true)
        Art.grained(crateMat, like: "Planks012", reps: 1); Art.grained(wallMat, like: "Concrete031", reps: 1); Art.grained(cowMat, like: "Plaster007", reps: 2)
        for m in [hazardEdge, pipeMat] { m.lightingModel = .physicallyBased; m.metalness.contents = 0.5; m.roughness.contents = 0.45 }
    }

    /// The city's colours for the style picked and the time of day: a tint over every building, and how brightly the windows burn.
    func setLook(tint: UIColor, glow: CGFloat) {
        for m in facadeMats { m.multiply.contents = tint; m.emission.intensity = place == .codeCity ? 1.25 : max(0, glow - 0.3) * 1.5 }
        roofMat.multiply.contents = tint.mixed(.white, 0.45)
    }
    func setDeck(_ t: Theme) { Art.deck(roofMat, t) }
    /// Code City: the code on the sides of the buildings he runs over runs down them.
    func scrollCode(_ t: Float) { let m = SCNMatrix4MakeTranslation(0, -t * 0.12, 0); for f in facadeMats { f.emission.contentsTransform = m } }
    /// Dresses the course for a city: its walls and parapets, and its own look for the crates and the blocks.
    func setPlace(_ p: Place, trim: UInt32, drop d: Float, band b: ClosedRange<Float>) {
        place = p; home = p; drop = d; band = b; homeDrop = d; homeBand = b
        let own: String? = p == .desMoines ? "barn" : p == .beijing ? "citywall" : nil      // what the course itself stands on: barns in Iowa, the old city wall in Beijing, buildings elsewhere
        for (i, m) in facadeMats.enumerated() {
            if let own { if !Art.real(m, skin: own) { m.diffuse.contents = Art.skin(own); m.emission.contents = UIColor.black } }
            else if let hull = Art.worldCourse(p, i) { Art.facade(m, p, i); Art.unprint(m); m.diffuse.contents = hull; m.emission.contents = UIColor.black }      // a world's own course: Tube World's floating platforms, the stage, the rock, the drawing's section (solid: he must see what he runs on)
            else { Art.facade(m, p, i) }
        }
        parapetMat.diffuse.contents = UIColor(hex: trim)
        boardMat.multiply.contents = p == .starryNight ? UIColor(hex: 0xd8a83a) : UIColor.white; boardMat.emission.intensity = p == .starryNight ? 0.4 : 1.3      // gilt, not neon, in a painting
        crateMat.diffuse.contents = Art.crateSkin(p); labelMat.diffuse.contents = Art.crateSkin(p)
        crateMat.lightingModel = p.flat ? .constant : .lambert; wallMat.lightingModel = p.flat ? .constant : .lambert      // a drawing or a print is lit flat
        wallMat.diffuse.contents = Art.wallSkin(p); wallMat.emission.contents = Art.wallSkin(p, lit: true); wallMat.emission.intensity = p == .tokyo || p == .london ? 1.3 : p == .starryNight ? 1.1 : p == .codeCity ? 1.6 : 0
        if p == .glass { Art.solidGlass(crateMat); Art.solidGlass(wallMat); wallMat.emission.intensity = 0.5 }      // glass blocks, and etched glass screens, the frosting lit at night
        for (m, hex) in zip(frameMats, p == .glass ? [0xe2e8ea, 0xd4dcdf, 0xeef2f3] : p == .blueprint ? [0xe8f4ff, 0xe8f4ff, 0x8fd8ff] : p == .silhouette ? [0x000000, 0x000000, 0x000000] : p == .comic ? [0x111114, 0x111114, 0x111114] : p == .thermal ? [0x8a8a8a, 0xa0a0a0, 0xb4b4b4] : [0x7df9ff, 0xff5fa8, 0xffc61a]) {      // his photos framed in neon - in Glass World in plain steel, in Silhouette City in black
            m.diffuse.contents = UIColor(hex: UInt32(hex)); m.emission.contents = UIColor(hex: UInt32(hex)); m.emission.intensity = p == .glass ? 0.45 : p == .silhouette || p == .comic ? 0 : p == .thermal ? 0.4 : 1.1
        }
    }
    /// Plain paint in a colour, made once and shared.
    private func mat(_ hex: UInt32) -> SCNMaterial { if place == .glass && warpLeft <= 0 { return glassPaint(hex) }; if place == .silhouette && warpLeft <= 0 { return silMat }; if place == .thermal && warpLeft <= 0 { return heatPaint(hex) }; if let m = paint[hex] { return m }; let m = SCNMaterial(); Art.solid(m, hex, metal: Art.isGold(hex)); paint[hex] = m; return m }
    private var glassPaints: [UInt32: SCNMaterial] = [:], heatPaints: [UInt32: SCNMaterial] = [:]
    /// In Thermal City every plain part is cool - darker the darker its paint - and only what glows is hot.
    private func heatPaint(_ hex: UInt32) -> SCNMaterial {
        if let m = heatPaints[hex] { return m }
        let r = CGFloat((hex >> 16) & 255) / 255, g = CGFloat((hex >> 8) & 255) / 255, b = CGFloat(hex & 255) / 255
        let m = Art.material(Art.heat(0.05 + 0.26 * (0.3 * r + 0.59 * g + 0.11 * b))); heatPaints[hex] = m; return m
    }
    /// In Glass World every plain part is glass - clear for a light colour, smoked for a dark one, never coloured (Art.glassTint): half
    /// see-through face on and solid at the edges, so it is still seen.
    private func glassPaint(_ hex: UInt32) -> SCNMaterial {
        if let m = glassPaints[hex] { return m }
        let m = Art.clearGlass(hex, base: 0.55, edge: 0.97, glow: 0.06); glassPaints[hex] = m; return m
    }
    /// The same, but glowing: lanterns, neon, lit ice.
    private func lit(_ hex: UInt32, _ glow: CGFloat = 1.3) -> SCNMaterial {
        if place == .silhouette && warpLeft <= 0 { return silMat }        // Silhouette City: nothing glows but the coins
        if let m = lamp[hex] { return m }
        let m = Art.material(UIColor(hex: hex), lighting: .constant, emission: UIColor(hex: hex), glow: glow); lamp[hex] = m; return m
    }

    func reset() {
        sections.forEach { $0.node.removeFromParentNode() }; clearPhotoDrop(); clearItemDrop()
        sections = []; roofs = []; obstacles = []; walls = []; orbs = []; weaves = [:]; hints = []; pickups = []; letters = []
        nextLetter = 110; letterCursor = 0; letterMask = 0; word = 0
        warps = []; warpLeft = 0; warpCheck = World.lastRun ? .infinity : World.warpFrom; afterWarp = false; realm = .tunnel; realmChunk = 0; testHellDone = false; testHeavenDone = false; testBruceDone = false; midas = false; poofs = []; showTunnel(false)
        doors = []; doorSeen = []; nextDoor = World.lastRun ? .infinity : World.doorFirst; place = home; serial = 0; baseY = 0; drop = homeDrop; band = homeBand
        roofStart = -.greatestFiniteMagnitude
        cursorZ = -46; cursorY = 0; count = 0; freeLane = 0; nextPower = 150; powerDeck = []; nextTrain = 200; flipGates = []; nextFlip = 120; flightY = nil        // the start roof runs well back behind him: the opening is played out along it
        update(playerZ: 0, time: 0)
    }

    private var streaming = false
    func update(playerZ: Float, time: Float) {
        now = time
        trackMat.diffuse.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(1, 6, 1), SCNMatrix4MakeTranslation(0, Float(-playerZ / 9.4), 0))
        trackMat.emission.contentsTransform = trackMat.diffuse.contentsTransform
        if realm == .hell || warps.contains(where: { $0.realm == .hell }) { lavaMat.diffuse.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(8, 3, 1), SCNMatrix4MakeTranslation(time * 0.02, time * 0.035, 0)) }      // the lava creeps
        // The course ahead is laid a stretch a frame - except what he is about to reach, laid at once. (Laid all at once, the start of a
        // run built 190 m in one frame: up to a tenth of a second, 2026-10-23. After a door it was a stretch a frame already.)
        var budget = 1
        let ahead = max(190, World.speed(at: playerZ) * 3.4), near = playerZ + max(70, World.speed(at: playerZ) * 2)      // (Fast Mode: over three seconds of road in sight, however fast)
        #if DEBUG
        let g0 = CFAbsoluteTimeGetCurrent(), n0 = count
        #endif
        while cursorZ < playerZ + ahead, budget > 0 || (cursorZ < near && !streaming) { spawnOne(); budget -= 1 }
        #if DEBUG
        let gms = (CFAbsoluteTimeGetCurrent() - g0) * 1000; if gms > 4 { NSLog("BR gen %.1f ms for %d sections in %@ at %.0fm", gms, count - n0, "\(place)", playerZ) }
        #endif
        if cursorZ >= playerZ + ahead { streaming = false }
        let behind = playerZ - 45
        warps.removeAll { $0.z1 < behind }; doors.removeAll { $0.z < behind }
        // Anything tall that he has passed is cleared away at once: the camera follows a few metres behind and must never plough into it.
        for o in obstacles where !o.faded && o.z1 < playerZ - 0.7 && o.y1 - o.y0 > 1.9 { o.faded = true; o.node?.runAction(.fadeOut(duration: 0.1)) }
        if midas { for o in obstacles where !o.done && o.kind != .pad && o.z0 > playerZ + 2.5 && o.z0 < playerZ + 75 { gild(o) } }
        while let first = sections.first, first.zEnd < behind { first.node.removeFromParentNode(); sections.removeFirst() }
        roofs.removeAll { $0.z1 < behind }; obstacles.removeAll { $0.z1 < behind }; walls.removeAll { $0.z1 < behind }; hints.removeAll { $0.z1 < behind }
        orbs.removeAll { $0.taken || $0.p.z < behind }; pickups.removeAll { $0.taken || $0.p.z < behind }
        for o in orbs where o.p.z < playerZ + 90 {
            if o.sky, let fy = flightY, o.p.z < playerZ + 34 { o.p.y += (fy + 0.9 - o.p.y) * 0.2 }
            o.node.simdPosition = V3(o.p.x, o.p.y + 0.1 * sin(time * 3 + o.p.z), o.p.z)
            o.node.simdEulerAngles = V3(0, time * 3.4 + o.p.z * 0.7, 0)
        }
        letters.removeAll { $0.taken || $0.p.z < behind }
        for k in letters where k.p.z < playerZ + 120 {
            k.node.simdPosition = V3(k.p.x, k.p.y + 0.14 * sin(time * 3 + k.p.z), k.p.z)
            k.node.childNodes.first?.simdScale = V3(repeating: 1 + 0.1 * sin(time * 7))
        }
        for k in pickups where k.p.z < playerZ + 120 {
            k.node.simdPosition = V3(k.p.x, k.p.y + 0.16 * sin(time * 2.6 + k.p.z), k.p.z)
            k.node.childNodes.first?.simdScale = V3(repeating: 1 + 0.08 * sin(time * 6))
        }
        var resort = false
        for o in obstacles { guard let m = o.motion, let n = o.node else { continue }
            switch m {
            case .sweep(let amp, let rate, let phase):
                o.x = amp * sin(time * rate * World.sweepPace + phase)
                let flies = o.kind == .drone
                n.simdPosition = V3(o.x, (o.y0 + o.y1) / 2 + (flies ? 0.06 * sin(time * 5 + phase) : 0), (o.z0 + o.z1) / 2)
                if o.turns { n.simdEulerAngles = flies ? V3(0, 0, -0.25 * cos(time * rate * World.sweepPace + phase)) : V3(0, 0.3 * cos(time * rate * World.sweepPace + phase), 0) }     // banks, or turns, into its run
            case .timed(let period, let on, let phase):
                let ph = (time + phase).truncatingRemainder(dividingBy: period)
                o.live = ph < on
                n.isHidden = !(o.live || ph > period - 0.45)                                             // a short puff warns that it is about to blow
                n.simdScale = o.live ? V3(1, 1 + 0.05 * sin(time * 40), 1) : V3(0.45, 0.22, 0.45)
            case .roll(let speed, let from):
                if o.started < 0 { if o.home - playerZ < from { o.started = time } else { continue } }
                let zc = o.home - speed * (time - o.started), half = (o.z1 - o.z0) / 2
                o.z0 = zc - half; o.z1 = zc + half; n.simdPosition.z = zc; resort = true
                if o.kind == .low {                                                                      // what rolls, turns; a football bounces as well
                    if o.spins { n.simdEulerAngles = V3(-(time - o.started) * speed / 0.6, 0, 0) }
                    if o.y1 - o.y0 < 0.8 { n.simdPosition.y = o.y0 + 0.3 + 0.4 * abs(sin((time - o.started) * 7)) }
                }
                if zc < playerZ - 10 { n.isHidden = true }
            case .drop(let from):
                if o.started < 0 { if o.home - playerZ < from, place != .song || (World.songBeat - floor(World.songBeat) >= 0.2 && World.songBeat - floor(World.songBeat) < 0.3) { o.started = time } else { continue } }      // (in The Song Is the World it lets go 0.4 s before a beat, and lands on it)
                let u = min(1, (time - o.started) / 0.4)
                n.simdPosition.y = o.y0 + 9 * (1 - u * u); o.live = u > 0.8
            }
        }
        if resort { obstacles.sort { $0.z0 < $1.z0 } }                      // rollers overtake what was laid in front of them
    }

    /// What is underfoot for feet at `feet`: the highest surface here, except that a crate top only counts once his feet are within
    /// half a metre of it, and a train or container top within 0.85 m - so any jump near one puts him on top (and a crate is a step up
    /// onto it), but nothing is climbed straight from the roof: run into one without jumping and it is an obstacle like any other.
    func ground(atZ z: Float, x: Float, feet: Float) -> Roof? {
        var best: Roof?
        for r in roofs where r.covers(z, x) && (!r.landingOnly || r.y <= feet + (r.kind == .container ? 0.85 : 0.5)) { if best == nil || r.y > best!.y { best = r } }
        return best
    }
    func roof(atZ z: Float, x: Float) -> Roof? {
        var best: Roof?
        for r in roofs where r.covers(z, x) { if best == nil || r.y > best!.y { best = r } }
        return best
    }

    /// How high the jetpack flies at z: clear of every roof for a good way ahead.
    func skyY(_ z: Float) -> Float {
        var top = -Float.infinity
        for r in roofs where !r.isRail && r.kind == .roof && r.z1 > z - 6 && r.z0 < z + 30 { top = max(top, r.y) }
        return (top == -.infinity ? cursorY : top) + 6.5
    }

    /// Jetpack: a trail of coins in the sky, weaving across the lanes for as far as the fuel lasts.
    func spawnSky(from z0: Float, length: Float) {
        let sec = SCNNode(), end = min(z0 + length, cursorZ - 20), m = World.maxLane
        var z = z0, lane = anyLane()
        while z < end {
            for i in 0..<5 where z + Float(i) * 2.4 < end { let zz = z + Float(i) * 2.4; orb(sec, V3(World.x(lane), skyY(zz) + 0.9, zz)).sky = true }
            z += 5 * 2.4 + 7                                                // room to steer across: these coins have to be flown through
            lane = lane >= m ? m - 1 : lane <= -m ? 1 - m : lane + (Dice.bool() ? 1 : -1)
        }
        root.addChildNode(sec); sections.append(Sec(node: sec, zEnd: end))                 // straight onto the root: these must show whether he is over the roofs or in the tunnel
    }

    /// Golden Touch: the obstacle shrinks away to nothing and leaves coins where it stood.
    private func gild(_ o: Obstacle) {
        o.done = true; o.live = false; o.motion = nil
        o.node?.runAction(.sequence([.scale(to: 0.01, duration: 0.14), .removeFromParentNode()])); o.node = nil
        let sec = SCNNode(), zc = (o.z0 + o.z1) / 2
        let xs: [Float] = o.halfW > 3 ? World.lanes.map { World.x($0) } : [World.x(max(-World.maxLane, min(World.maxLane, Int((-o.x / World.lane).rounded()))))]
        let y = roof(atZ: zc, x: xs[0])?.y ?? o.y0
        for x in xs { for i in -1...1 { orb(sec, V3(x, y + (i == 0 ? 1.3 : 0.9), zc + Float(i) * 1.4)) } }
        city.addChildNode(sec); sections.append(Sec(node: sec, zEnd: zc + 8)); poofs.append(V3(o.x, y + 1, zc))
    }

    // MARK: Building pieces

    @discardableResult private func box(_ parent: SCNNode, w: Float, h: Float, l: Float, at p: V3, _ m: SCNMaterial, chamfer: Float = 0, shadow: Bool = true) -> SCNNode {
        let g = SCNBox(width: CGFloat(w), height: CGFloat(h), length: CGFloat(l), chamferRadius: CGFloat(chamfer)); g.materials = [m]
        let n = SCNNode(geometry: g); n.simdPosition = p; n.castsShadow = shadow; parent.addChildNode(n); return n
    }
    @discardableResult private func tube(_ parent: SCNNode, r: Float, h: Float, at p: V3, _ m: SCNMaterial, sideways: Bool = false) -> SCNNode {
        let key = "\(r) \(h) \(ObjectIdentifier(m).hashValue)"
        let g = oneDrawn[key] ?? { let c = SCNCylinder(radius: CGFloat(r), height: CGFloat(h)); c.radialSegmentCount = 12; c.materials = [m]; return asOneDraw(c, key) }()
        let n = SCNNode(geometry: g); n.simdPosition = p; if sideways { n.simdEulerAngles = V3(0, 0, .pi / 2) }; parent.addChildNode(n); return n
    }
    /// A tube's side and its two ends drawn in one go: an SCNCylinder is three draw calls (and three more for its shadow), and the
    /// course has a hundred of them in view - rails, posts, lamps (2026-10-23). The very same triangles; made once for each size and
    /// paint, and shared.
    private var oneDrawn: [String: SCNGeometry] = [:]
    #if DEBUG
    static let noMerge = UserDefaults.standard.bool(forKey: "noMerge")      // `-noMerge YES` (testing): every part on its own, to compare
    #else
    static let noMerge = false
    #endif
    private func asOneDraw(_ g: SCNGeometry, _ key: String) -> SCNGeometry {
        let d = World.noMerge ? g : SCNNode(geometry: g).mergedOnCPU()?.geometry.flatMap { $0.elements.count < g.elements.count ? $0 : nil } ?? g
        if oneDrawn.count > 1000 { oneDrawn = [:] }
        if d !== g { oneDrawn[key] = d }                                    // (not merged - at launch, before anything is drawn - it is tried again next time)
        return d
    }
    /// Flat marking lying on a roof.
    private func decal(_ parent: SCNNode, w: Float, l: Float, at p: V3, _ m: SCNMaterial) {
        let g = SCNPlane(width: CGFloat(w), height: CGFloat(l)); g.materials = [m]
        let n = SCNNode(geometry: g); n.simdPosition = p; n.simdEulerAngles = V3(.pi / 2, 0, 0); n.castsShadow = false; parent.addChildNode(n)
    }
    @discardableResult private func orb(_ parent: SCNNode, _ p: V3) -> Orb {
        let n = SCNNode(geometry: orbGeo); n.simdPosition = p; n.castsShadow = false
        parent.addChildNode(n)
        let o = Orb(n, p); orbs.append(o); return o
    }
    /// A power-up: a badge that always faces him, under a pillar of light so it can be seen from far off.
    private func power(_ sec: SCNNode, kind: Power, lane: Int, z: Float, y: Float) {
        guard let m = powerMats[kind] else { return }
        let p = V3(World.x(lane), y + 1.2, z), n = SCNNode()
        let icon = SCNPlane(width: 1.5, height: 1.5); icon.materials = [m.badge]
        let face = SCNNode(geometry: icon); face.constraints = [SCNBillboardConstraint()]; face.castsShadow = false; face.renderingOrder = 5; n.addChildNode(face)
        let beam = SCNPlane(width: 1.0, height: 9); beam.materials = [m.pillar]
        let bn = SCNNode(geometry: beam); bn.simdPosition = V3(0, 4.1, 0); bn.castsShadow = false; bn.renderingOrder = 4
        let c = SCNBillboardConstraint(); c.freeAxes = .Y; bn.constraints = [c]; n.addChildNode(bn)
        n.simdPosition = p; sec.addChildNode(n); pickups.append(Pickup(kind, n, p))
    }
    /// One of his photos, framed: the next one in the album each time, so they all get hung somewhere.
    private func photo(_ sec: SCNNode, size: Float, at p: V3, yaw: Float, bothSides: Bool = false) {
        guard let ph = Art.nextPhoto() else { return }
        let f = Art.framed(ph, size: size, frame: frameMats[Art.photoTurn % frameMats.count], bothSides: bothSides)
        f.simdPosition = p; f.simdEulerAngles = V3(0, yaw, 0); sec.addChildNode(f)
    }
    private func orbLine(_ sec: SCNNode, lane: Int, z: Float, n: Int, y: Float, step: Float = 1.7) {
        for i in 0..<n { orb(sec, V3(World.x(lane), y, z + Float(i) * step)) }
    }
    /// Orbs along the path of a jump, so collecting them teaches the timing.
    private func orbArc(_ sec: SCNNode, lane: Int, z: Float, v: Float, y: Float, rise: Float = 1.3, span: Float = 0.3) {
        for i in -3...3 { let u = Float(i) / 3; orb(sec, V3(World.x(lane), y + 0.75 + rise * (1 - u * u), z + u * v * span)) }
    }
    // Weaving orb lines (1.1, GAMEPLAY-10 A1; the same on the web game, World.1.js). Orbs 0-2 in lane a, 3-5 bend over to lane b
    // (smoothstep), 6-7 in lane b, all at y + 0.9; with `via` (an S, 12 orbs): a, bend to via, via, bend to b (orbs 8-10), b. Each
    // line has its own id: all of it taken is a THREAD (Runner).
    private func orbWeave(_ sec: SCNNode, from a: Int, to b: Int, z: Float, y: Float, n: Int = 8, step: Float = 1.7, via: Int? = nil) {
        weaveSerial += 1; let id = weaveSerial
        let xs = weaveXs(from: a, to: b, n: n, via: via)
        for (i, x) in xs.enumerated() { let o = orb(sec, V3(x, y + 0.9, z + Float(i) * step)); o.weave = id }
        weaves[id] = xs.count
        if Game.logTricks { NSLog("BR weave %d laid at %dm: lane %d to %d%@, %d orbs", id, Int(z), a, b, via.map { " via \($0)" } ?? "", xs.count) }
    }
    private func weaveXs(from a: Int, to b: Int, n: Int = 8, via: Int? = nil) -> [Float] {
        func ease(_ t: Float) -> Float { let u = max(0, min(1, t)); return u * u * (3 - 2 * u) }
        func mix(_ p: Float, _ q: Float, _ t: Float) -> Float { p + (q - p) * t }
        var xs: [Float] = []
        if let via {
            for i in 0..<12 {
                xs.append(i <= 2 ? World.x(a) : i <= 5 ? mix(World.x(a), World.x(via), ease(Float(i - 2) / 4)) : i <= 7 ? World.x(via) : i <= 10 ? mix(World.x(via), World.x(b), ease(Float(i - 7) / 4)) : World.x(b))
            }
        } else {
            for i in 0..<n { xs.append(i <= 2 ? World.x(a) : i <= 5 ? mix(World.x(a), World.x(b), ease(Float(i - 2) / 4)) : World.x(b)) }
        }
        return xs
    }
    /// Nothing already laid (the last row) stands where these orbs would be.
    private func weaveFree(_ xs: [Float], z: Float, y: Float, step: Float) -> Bool {
        for (i, x) in xs.enumerated() {
            let oz = z + Float(i) * step, oy = y + 0.9
            if obstacles.contains(where: { o in o.z0 < oz + 1.0 && o.z1 > oz - 1.0 && abs(o.x - x) < o.halfW + 0.45 && o.y0 < oy + 0.6 && o.y1 > oy - 0.6 }) { return false }
        }
        return true
    }
    /// The coins in the open lane of a row (the `if let open = ... { orbLine(...); freeLane = open }` places): a straight line, or a
    /// weave from a free lane next to it into the open lane, its last orb 4 m before the row.
    /// GAMEPLAY-10 spec v2 G1: the weave starts in the lane he is coming from (`freeLane`, the last row's way through) whenever that
    /// is next to the open lane, so the coins draw the dodge itself and two rows in a row make one zigzag; two lanes over it is the S
    /// through the middle. Odds: a move needed 0.7 below 600 m, 0.8 above; no move needed 0.25 / 0.45 (then a weave in from a side
    /// lane, and above 1500 m one weave in three is the S through all three lanes, as in spec v1). The dice are thrown in the same
    /// order as on the web game (World.1.js), so a SAME RUN lays the same coins on both.
    private func orbOpen(_ sec: SCNNode, lane open: Int, z: Float, n: Int, y: Float, step: Float = 1.7) {
        let zc = cursorZ, roll = Dice.unit(), from = freeLane, move = abs(from - open)
        if roll < (move > 0 ? (zc < 600 ? World.weaveMove : World.weaveMoveLate) : (zc < 600 ? 0.25 : 0.45)) {
            let row = obstacles.filter { $0.z0 > z - 1.5 && $0.z0 < z + 3.5 }.map(\.z0).min() ?? z, last = row - 4, ground = y - 0.9
            let s = move == 2 || (move == 0 && zc > 1500 && Dice.int(0...2) == 0 && abs(open) == World.maxLane)
            if s && abs(open) == World.maxLane {
                let via = 0, a = -open, xs = weaveXs(from: a, to: open, via: via), z0 = last - 11 * 1.7
                if z0 >= roofStart + 0.5, weaveFree(xs, z: z0, y: ground, step: 1.7) { orbWeave(sec, from: a, to: open, z: z0, y: ground, n: 12, step: 1.7, via: via); return }
            }
            let z0 = last - 7 * 1.7
            let sides = Dice.shuffled([open - 1, open + 1].filter { abs($0) <= World.maxLane })
            for a in move == 1 ? [from] + sides.filter({ $0 != from }) : sides {
                let xs = weaveXs(from: a, to: open)
                if z0 >= roofStart + 0.5, weaveFree(xs, z: z0, y: ground, step: 1.7) { orbWeave(sec, from: a, to: open, z: z0, y: ground, n: 8, step: 1.7); return }
            }
        }
        orbLine(sec, lane: open, z: z, n: n, y: y, step: step)
    }
    static let weaveMove: Float = 0.7, weaveMoveLate: Float = 0.8          // (spec v2 G1: the odds of a weave when the row needs a lane change)
    /// Spec v2 G1b: "duck" coins: a low line at slide height through the z of something to slide under (centred on z), so a slide
    /// takes them all; running upright he would hit what is overhead.
    private func orbDuck(_ sec: SCNNode, lane: Int, z: Float, y: Float, n: Int = 5, step: Float = 1.7) {
        orbLine(sec, lane: lane, z: z - Float(n - 1) * step / 2, n: n, y: y + 0.55, step: step)
    }
    /// Spec v2 G1c: a zigzag through consecutive rows (the slalom): one weave from the gap of the row before (`fromZ`, his lane
    /// `from`) to the gap of this row (`to`, at `rowZ`): first orb 1 m before the row before, last orb 4 m before this one, spacing
    /// to fit (1.2-2.4 m). Falls back to a straight line in the open lane when the gap is too short or something stands in the way.
    private func orbZigzag(_ sec: SCNNode, from: Int, to: Int, fromZ: Float, rowZ: Float, y: Float) {
        let last = rowZ - 4, step = (last - (fromZ - 1)) / 7, ground = y
        if from != to, abs(from - to) == 1, step >= 1.2 {
            let st = min(step, 2.4), z0 = last - 7 * st, xs = weaveXs(from: from, to: to)
            if weaveFree(xs, z: z0, y: ground, step: st) { orbWeave(sec, from: from, to: to, z: z0, y: ground, n: 8, step: st); return }
        }
        orbLine(sec, lane: to, z: rowZ - 2.5, n: 3, y: y + 0.9)
    }
    private func arrows(_ sec: SCNNode, lane: Int, z: Float, y: Float) {
        for k in 0..<3 { decal(sec, w: 1.5, l: 1.5, at: V3(World.x(lane), y + 0.02, z - 3 - Float(k) * 2.6), floorArrow) }
    }
    private func anyLane() -> Int { Dice.pick(World.lanes) }

    private func low(_ sec: SCNNode, lane: Int, z: Float, y: Float) {
        let o = Obstacle(.low, x: World.x(lane), halfW: 0.85, z0: z - 0.65, z1: z + 0.65, y0: y, y1: y + 1.0)
        roofs.append(Roof(z0: z - 0.65, z1: z + 0.65, y: y + 1.01, xMin: World.x(lane) - 0.85, xMax: World.x(lane) + 0.85, kind: .top))      // land on it, jump off it
        o.node = Dice.art { crates(sec, at: V3(World.x(lane), y, z), layers: 2) ?? box(sec, w: 1.7, h: 1.0, l: 1.3, at: V3(World.x(lane), y + 0.5, z), crateMat, chamfer: 0.05) }      // (looks: the global dice, GAMEPLAY-10 B1)
        obstacles.append(o)
    }
    /// Real wooden crates, two deep, filling the 1.7 × 0.5·layers × 1.3 m a jump is timed to, with the city's own label stencilled on the
    /// front (sake in Tokyo, tea in London, kimchi in Seoul). Iowa keeps its straw bale and Cairo its carved block.
    private func crates(_ sec: SCNNode, at p: V3, layers: Int) -> SCNNode? {
        guard place != .desMoines, place != .cairo, !place.painted, Models.has("crate") else { return nil }
        let holder = SCNNode(); holder.simdPosition = p; sec.addChildNode(holder)
        for layer in 0..<layers { for row in 0..<2 {
            guard let c = Models.node("crate", fit: V3(1.64, 0.5, 0.64), stretch: true, yaw: .pi / 2 + Dice.float(-0.03, 0.03)) else { continue }
            c.simdPosition = V3(Dice.float(-0.03, 0.03), Float(layer) * 0.5, (Float(row) - 0.5) * 0.65); holder.addChildNode(c)
        } }
        let label = SCNPlane(width: 0.5, height: 0.36); label.materials = [labelMat]
        let ln = SCNNode(geometry: label); ln.simdPosition = V3(0, 0.25, -0.66); ln.simdEulerAngles = V3(0, .pi, 0); ln.castsShadow = false; holder.addChildNode(ln)
        return holder
    }
    private lazy var labelMat: SCNMaterial = {
        let m = SCNMaterial(); m.lightingModel = .physicallyBased; m.roughness.contents = 0.9; m.metalness.contents = 0.0; m.multiply.contents = UIColor(white: 0.86, alpha: 1); return m
    }()
    @discardableResult private func model(_ sec: SCNNode, _ name: String, at p: V3, height: Float? = nil, fit: V3? = nil, yaw: Float = 0) -> SCNNode? {
        guard let n = Models.node(name, height: height, fit: fit, yaw: yaw) else { return nil }
        n.simdPosition = p; sec.addChildNode(n); return n
    }
    /// One to three real things against the parapet: air-conditioners, bins, gas bottles, crates, potted plants, a bench.
    private func clutter(_ sec: SCNNode, side s: Float, x: Float, y: Float, z: Float) {
        let pool = Models.clutter(place)
        if pool.isEmpty { prop(sec, Dice.int(0...3), side: s, x: x, y: y, z: z); return }       // a city with nothing real on its roofs (the Starry Night: all painted) has more of its own instead
        var dz: Float = 0
        for _ in 0..<Dice.int(1...3) {
            let name = Dice.pick(pool)
            let face = -s * .pi / 2 + Dice.float(-0.25, 0.25)                      // fronts turned in toward the lanes
            switch name {
            case "pcrate":                                                  // plastic crates in a stack
                for k in 0..<Dice.int(2...4) { model(sec, name, at: V3(x + Dice.float(-0.05, 0.05), y + Float(k) * 0.25, z + dz), yaw: face + Dice.float(-0.15, 0.15)) }
            case "aircon", "aircon_rust": model(sec, name, at: V3(x + s * 0.15, y, z + dz), yaw: face)
            case "pachira", "pachira_b": model(sec, name, at: V3(x, y, z + dz), height: Dice.float(1.6, 2.1), yaw: Dice.float(0, 6.28))
            case "potted": model(sec, name, at: V3(x, y, z + dz), height: Dice.float(0.8, 1.1), yaw: Dice.float(0, 6.28))
            default: model(sec, name, at: V3(x, y, z + dz), yaw: face)
            }
            dz += Dice.float(0.9, 1.6)
        }
    }
    /// The beam he slides under: a striped pipe in New York, a red torii beam in Tokyo, a white farm rail hung with corn in Des Moines,
    /// a beam hung with lanterns in Beijing, a string of café lights in Paris, an Underground sign in London.
    private func bar(_ sec: SCNNode, z: Float, y: Float) {
        let o = Obstacle(.bar, x: 0, halfW: 8, z0: z - 0.2, z1: z + 0.2, y0: y + 1.22, y1: y + 1.62)
        let kit: (beam: SCNMaterial, post: SCNMaterial) = {
            switch place {
            case .newYork: return (pipeMat, darkMat)
            case .tokyo: return (mat(0xd9322a), mat(0xd9322a))
            case .desMoines: return (mat(0xf4f4f0), mat(0xf4f4f0))
            case .beijing: return (mat(0xa63228), mat(0xa63228))
            case .paris: return (mat(0x2f4a3a), mat(0x2f4a3a))
            case .london: return (mat(0x1c3f94), mat(0x1a1a1c))
            case .cairo: return (mat(0x8a6a44), mat(0xd8b878))                  // a palm log between sandstone posts
            case .starryNight: return (mat(0xd9a441), mat(0x7a4a24))            // a giant paintbrush laid across two easels
            case .codeCity: return (lit(0x3aff6a, 2.2), mat(0x0a1a0e))         // a scanning laser across the roof
            case .lineCity: return (lit(0x161616, 0.1), lit(0x161616, 0.1))     // a line ruled across the page
            case .ukiyoe: return (mat(0xc8402a), mat(0xc8402a))                 // a torii, vermilion
            case .moon: return (mat(0xc8ccd4), mat(0x8a8e96))                   // a pipe across the deck
            case .inkWash: return (mat(0xb8a070), mat(0x6a4a32))                // a great brush laid across
            case .upsideDown: return Art.udNight ? (lit(0x3ae8ff, 2.0), mat(0x0a0e24)) : (mat(0xc8923a), mat(0x8a5a2a))      // gold, or neon, as the city under him is
            case .broken: return (loadingMat, mat(0x1a1a1e))                    // a loading bar, stuck at 99%
            case .glass: return (mat(Art.GL.edge), mat(Art.GL.clear))           // a rod of glass between clear posts
            case .tube: return (mat(0xe6eaee), mat(0xb8c0c8))                   // a white boom, a line of cyan light under it
            case .song: return (mat(0x16141c), mat(0x2a2632))                   // a stave across the road, its five lines lit
            case .timeTravel: return (mat(0x2a2420), mat(0xb08840))             // the hand of a giant clock, laid across on brass posts
            case .blueprint: return (lit(Art.BP.line, 1.2), lit(Art.BP.line, 1.0))     // a dimension line drawn across the road, on its witness lines
            case .silhouette: return (silMat, silMat)                           // a power line strung low across the road
            case .thermal: return (lit(0xc8c8c8, 1.0), mat(0x404040))           // a steam pipe across the roof, hot, on cold posts
            case .comic: return (mat(Art.CM.red), mat(Art.CM.yellow))           // a red girder on yellow posts
            case .lastRun: return (lit(0xffd23f, 1.6), mat(0x2a1840))          // a beam of gold on violet posts
            }
        }()
        let h = SCNNode(); h.simdPosition = V3(0, y + 1.42, z); sec.addChildNode(h)
        tube(h, r: 0.17, h: World.width + 0.2, at: V3(0, 0, 0), kit.beam, sideways: true)
        if place == .tokyo { box(h, w: World.width + 0.9, h: 0.16, l: 0.5, at: V3(0, 0.24, 0), mat(0x1a1a1a), shadow: false) }       // the torii's black cap
        if place == .codeCity { tube(h, r: 0.3, h: World.width + 0.2, at: V3(0, 0, 0), codeGlowMat, sideways: true) }      // its glow
        if place == .song { for k in -2...2 { tube(h, r: 0.025, h: World.width + 0.2, at: V3(0, Float(k) * 0.11, -0.2), lit(0xf4f2ff, 1.6), sideways: true) } }      // the stave's lines
        if place == .ukiyoe { box(h, w: World.width + 1.0, h: 0.18, l: 0.5, at: V3(0, 0.26, 0), mat(0x2a2420), shadow: false); box(h, w: World.width - 1.0, h: 0.12, l: 0.3, at: V3(0, -0.5, 0), mat(0xc8402a), shadow: false) }      // the black cap, the tie beam
        if place == .inkWash {                                              // the brush's head at one end, its cap at the other
            let ink = place == .inkWash
            let head = SCNCone(topRadius: ink ? 0.26 : 0.17, bottomRadius: ink ? 0.04 : 0.02, height: ink ? 1.0 : 0.7); head.radialSegmentCount = ink ? 10 : 6; head.materials = [mat(ink ? 0x1e1e20 : 0xe8c89a)]
            let hn = SCNNode(geometry: head); hn.simdPosition = V3(World.width / 2 + (ink ? 0.6 : 0.45), 0, 0); hn.simdEulerAngles = V3(0, 0, .pi / 2); hn.castsShadow = false; h.addChildNode(hn)
            if !ink { let lead = SCNCone(topRadius: 0.06, bottomRadius: 0, height: 0.22); lead.materials = [mat(0x2a2a2e)]; let ln = SCNNode(geometry: lead); ln.simdPosition = V3(World.width / 2 + 0.88, 0, 0); ln.simdEulerAngles = V3(0, 0, .pi / 2); h.addChildNode(ln) }
            tube(h, r: ink ? 0.2 : 0.18, h: 0.5, at: V3(-World.width / 2, 0, 0), mat(ink ? 0x2a2a2e : 0xb8bcc4), sideways: true)
            if !ink { tube(h, r: 0.18, h: 0.4, at: V3(-World.width / 2 - 0.45, 0, 0), mat(0xf2a0b0), sideways: true) }
        }
        if place == .starryNight {                                          // the brush's head: a steel ferrule, bristles loaded with paint
            tube(h, r: 0.21, h: 0.6, at: V3(World.width / 2 - 0.2, 0, 0), mat(0xb8bcc4), sideways: true)
            let head = SCNCone(topRadius: 0.24, bottomRadius: 0.05, height: 0.9); head.radialSegmentCount = 10; head.materials = [mat(0x3a2a1a)]
            let hn = SCNNode(geometry: head); hn.simdPosition = V3(World.width / 2 + 0.55, 0, 0); hn.simdEulerAngles = V3(0, 0, .pi / 2); hn.castsShadow = false; h.addChildNode(hn)
            let tip = SCNSphere(radius: 0.12); tip.segmentCount = 8; tip.materials = [mat(0xf4c84a)]; let tn = SCNNode(geometry: tip); tn.simdPosition = V3(World.width / 2 + 1.0, 0, 0); tn.simdScale = V3(1.4, 0.8, 0.8); h.addChildNode(tn)
        }
        if place == .london {                                               // the roundel
            let ring = SCNTorus(ringRadius: 0.42, pipeRadius: 0.09); ring.materials = [mat(0xc8102e)]
            let rn = SCNNode(geometry: ring); rn.simdEulerAngles = V3(.pi / 2, 0, 0); rn.castsShadow = false; h.addChildNode(rn)
            box(h, w: 1.25, h: 0.24, l: 0.08, at: V3(0, 0, 0), mat(0x1c3f94), shadow: false)
        }
        for i in 0..<7 {                                                    // what hangs from it
            let hx = (Float(i) - 3) * 1.25
            switch place {
            case .newYork, .london: break
            case .tokyo: box(h, w: 0.22, h: 0.34, l: 0.02, at: V3(hx + 0.3, -0.34, 0), mat(0xffffff), shadow: false)
            case .desMoines:
                let c = SCNCone(topRadius: 0.07, bottomRadius: 0.025, height: 0.32); c.radialSegmentCount = 8; c.materials = [mat(0xf2c21a)]
                let n = SCNNode(geometry: c); n.simdPosition = V3(hx + 0.2, -0.33, 0); n.castsShadow = false; h.addChildNode(n)
                box(h, w: 0.1, h: 0.1, l: 0.02, at: V3(hx + 0.2, -0.2, 0), mat(0x5a9a3a), shadow: false)
            case .beijing:
                let s = SCNSphere(radius: 0.15); s.segmentCount = 10; s.materials = [lit(0xff3a2a, 1.5)]
                let n = SCNNode(geometry: s); n.simdPosition = V3(hx, -0.32, 0); n.simdScale = V3(1, 1.2, 1); n.castsShadow = false; h.addChildNode(n)
            case .paris:
                let s = SCNSphere(radius: 0.09); s.segmentCount = 8; s.materials = [lit(0xffd27a, 1.8)]
                let n = SCNNode(geometry: s); n.simdPosition = V3(hx + 0.3, -0.27, 0); n.castsShadow = false; h.addChildNode(n)
            case .cairo:                                                    // brass lanterns with coloured glass
                box(h, w: 0.2, h: 0.3, l: 0.2, at: V3(hx, -0.36, 0), lit([0xff5a3a, 0x35c0ff, 0xffd23f, 0x4fd08a][i % 4], 1.5), chamfer: 0.05, shadow: false); box(h, w: 0.12, h: 0.08, l: 0.12, at: V3(hx, -0.18, 0), mat(0xc89a3a), shadow: false)
            case .glass:                                                    // cut-glass drops hanging off it, catching the light
                let c = SCNCone(topRadius: 0.1, bottomRadius: 0, height: 0.42); c.radialSegmentCount = 6; c.materials = [lit(0xf4f9fa, 0.35)]
                let n = SCNNode(geometry: c); n.simdPosition = V3(hx + 0.3, -0.42, 0); n.castsShadow = false; h.addChildNode(n)
            case .lineCity, .inkWash, .upsideDown: break
            case .tube: if i % 2 == 1 { box(h, w: 0.5, h: 0.06, l: 0.3, at: V3(hx + 0.3, -0.2, 0), lit(Art.TB.cyan, 1.8), shadow: false) }      // its lights
            case .song: if i % 2 == 0 { let p = SCNPlane(width: 0.5, height: 0.5); p.materials = [noteMat]; let n = SCNNode(geometry: p); n.simdPosition = V3(hx + 0.3, -0.08 + Float(i % 3) * 0.1, -0.02); n.simdEulerAngles = V3(0, .pi, 0); n.castsShadow = false; h.addChildNode(n) }      // notes on the stave
            case .timeTravel: if i % 2 == 1 { let gear = SCNCylinder(radius: 0.22, height: 0.06); gear.radialSegmentCount = 12; gear.materials = [mat(0xb08840)]; let n = SCNNode(geometry: gear); n.simdPosition = V3(hx + 0.3, -0.3, 0); n.simdEulerAngles = V3(.pi / 2, 0, 0); n.castsShadow = false; h.addChildNode(n); n.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat(i % 4 == 1 ? 6.283 : -6.283), z: 0, duration: 3))) }      // gears turning on it
            case .blueprint: if i == 3 { let p = SCNPlane(width: 2.0, height: 2.0); p.materials = [bpDimMat]; let n = SCNNode(geometry: p); n.simdPosition = V3(hx, 0.1, -0.2); n.simdEulerAngles = V3(0, .pi, 0); n.castsShadow = false; h.addChildNode(n) }      // its measurement
            case .silhouette: if i % 3 == 1 { box(h, w: 0.22, h: 0.18, l: 0.12, at: V3(hx + 0.3, 0.24, 0), silMat, shadow: false); box(h, w: 0.09, h: 0.09, l: 0.09, at: V3(hx + 0.42, 0.37, 0), silMat, shadow: false) }      // birds sitting on the wire
            case .broken: if i == 0 { box(h, w: World.width, h: 0.42, l: 0.06, at: V3(0, 0, -0.2), loadingMat, shadow: false) }      // the bar itself, facing him
            case .thermal: if i % 2 == 0 { let s = SCNSphere(radius: 0.07); s.segmentCount = 8; s.materials = [lit(0xa0a0a0, 0.8)]; let n = SCNNode(geometry: s); n.simdPosition = V3(hx + 0.3, -0.3, 0); n.simdScale = V3(1, 1.5, 1); n.castsShadow = false; h.addChildNode(n) }      // hot water dripping off it
            case .comic: if i % 2 == 1 { box(h, w: 0.09, h: 0.28, l: 0.06, at: V3(hx + 0.3, -0.36, 0), mat(Art.CM.ink), shadow: false); box(h, w: 0.09, h: 0.09, l: 0.06, at: V3(hx + 0.3, -0.6, 0), mat(Art.CM.ink), shadow: false) }      // exclamation marks hanging off it
            case .lastRun:                                                  // little stars of every colour hanging off it
                let s = SCNSphere(radius: 0.1); s.segmentCount = 8; s.materials = [lit([0xffd23f, 0xff6fae, 0x7df9ff, 0x8a5cff][i % 4], 2)]
                let n = SCNNode(geometry: s); n.simdPosition = V3(hx + 0.3, -0.3, 0); n.castsShadow = false; h.addChildNode(n)
            case .ukiyoe:                                                   // the zigzags of white paper that hang from a sacred rope
                if i % 2 == 0 { box(h, w: 0.14, h: 0.42, l: 0.02, at: V3(hx + 0.3, -0.42, 0), mat(0xf8f4ea), shadow: false) }
            case .moon:                                                     // warning lights
                if i % 2 == 0 { let s = SCNSphere(radius: 0.1); s.segmentCount = 8; s.materials = [lit(0xff3a2a, 2.0)]; let n = SCNNode(geometry: s); n.simdPosition = V3(hx + 0.3, -0.24, 0); n.castsShadow = false; h.addChildNode(n) }
            case .codeCity:                                                 // packets of data riding the beam
                if i % 2 == 0 { box(h, w: 0.22, h: 0.22, l: 0.22, at: V3(hx + 0.3, -0.3, 0), lit(0xd8ffe0, 1.6), chamfer: 0.02, shadow: false) }
            case .starryNight:                                              // stars hung from it, and paint running off it
                if i % 2 == 0 { let s = SCNSphere(radius: 0.13); s.segmentCount = 10; s.materials = [lit(0xf8d14c, 2.0)]; let n = SCNNode(geometry: s); n.simdPosition = V3(hx + 0.3, -0.36, 0); n.castsShadow = false; h.addChildNode(n)
                    let ring = SCNTorus(ringRadius: 0.24, pipeRadius: 0.025); ring.materials = [lit(0xf5e68d, 1.2)]; let rn = SCNNode(geometry: ring); rn.simdPosition = n.simdPosition; rn.simdEulerAngles = V3(.pi / 2, 0, 0); rn.castsShadow = false; h.addChildNode(rn) }
                else { let c = SCNCone(topRadius: 0.06, bottomRadius: 0.02, height: 0.36); c.radialSegmentCount = 8; c.materials = [mat([0x2f5fb0, 0xf4c84a, 0x2a7a6a][i % 3])]; let n = SCNNode(geometry: c); n.simdPosition = V3(hx + 0.3, -0.3, 0); n.castsShadow = false; h.addChildNode(n) }
            }
        }
        for s in [-1, 1] as [Float] { tube(sec, r: 0.12, h: 1.6, at: V3(s * (World.width / 2 - 0.1), y + 0.8, z), kit.post) }
        o.node = h; obstacles.append(o)
    }
    private func wall(_ sec: SCNNode, lane: Int, z: Float, y: Float, pointTo free: Int) {
        let b = box(sec, w: 1.9, h: 3.2, l: 1.4, at: V3(World.x(lane), y + 1.6, z), wallMat, chamfer: 0.06)
        let p = SCNPlane(width: 1.35, height: 1.35); p.materials = [arrowMats[free > lane ? 1 : -1]!]
        let n = SCNNode(geometry: p); n.simdPosition = V3(0, 0.15, -0.71); n.simdEulerAngles = V3(0, .pi, 0); n.castsShadow = false; b.addChildNode(n)
        switch place {                                                      // what tops it off
        case .desMoines: let r = SCNPyramid(width: 2.4, height: 0.8, length: 1.9); r.materials = [mat(0x4a4a50)]; let n = SCNNode(geometry: r); n.simdPosition = V3(0, 1.6, 0); b.addChildNode(n)
        case .beijing: let r = SCNPyramid(width: 2.7, height: 0.6, length: 2.1); r.materials = [mat(0xd9a441)]; let n = SCNNode(geometry: r); n.simdPosition = V3(0, 1.6, 0); b.addChildNode(n)
        case .paris: let d = SCNSphere(radius: 1.0); d.segmentCount = 14; d.materials = [mat(0x1f4634)]; let n = SCNNode(geometry: d); n.simdPosition = V3(0, 1.6, 0); n.simdScale = V3(1, 0.45, 0.75); b.addChildNode(n)
        case .london: box(b, w: 2.05, h: 0.22, l: 1.55, at: V3(0, 1.68, 0), mat(0xa80d26), chamfer: 0.1); box(b, w: 0.3, h: 0.16, l: 0.3, at: V3(0, 1.86, 0), mat(0xe0b04a))
        case .cairo: let d = SCNSphere(radius: 0.96); d.segmentCount = 14; d.materials = [mat(0xd9a441)]; let n = SCNNode(geometry: d); n.simdPosition = V3(0, 1.55, 0); n.simdScale = V3(1, 0.55, 0.74); b.addChildNode(n)
        case .starryNight: box(b, w: 2.1, h: 0.2, l: 1.6, at: V3(0, 1.7, 0), mat(0xd8a83a), chamfer: 0.06); box(b, w: 1.7, h: 0.12, l: 1.5, at: V3(0, 1.86, 0), mat(0xd8a83a), chamfer: 0.04)      // the gilt frame's crest
        case .codeCity: box(b, w: 2.0, h: 0.08, l: 1.5, at: V3(0, 1.64, 0), lit(0xff3a3a, 2), shadow: false)      // a red warning strip along the top
        case .ukiyoe, .inkWash: let r = SCNPyramid(width: 2.6, height: 0.55, length: 2.0); r.materials = [mat(place == .ukiyoe ? 0x4a4a52 : 0x3a3a3e)]; let n = SCNNode(geometry: r); n.simdPosition = V3(0, 1.6, 0); b.addChildNode(n)      // a little tiled roof
        case .moon: box(b, w: 2.0, h: 0.08, l: 1.5, at: V3(0, 1.64, 0), lit(0xff3a3a, 2), shadow: false)
        case .tube: box(b, w: 2.0, h: 0.1, l: 1.5, at: V3(0, 1.65, 0), lit(Art.TB.cyan, 1.8), shadow: false)      // a band of cyan light along the top
        case .blueprint: box(b, w: 2.0, h: 0.06, l: 1.5, at: V3(0, 1.63, 0), lit(Art.BP.line, 1.4), shadow: false)      // its outline's top
        case .timeTravel: let p = SCNPlane(width: 1.4, height: 1.4); p.materials = [timeClockMat]; let cn = SCNNode(geometry: p); cn.simdPosition = V3(0, 2.4, -0.3); cn.simdEulerAngles = V3(0, .pi, 0); cn.castsShadow = false; b.addChildNode(cn)      // a clock on top
        case .song: for k in 0..<5 { box(b, w: 0.3, h: 0.12, l: 1.4, at: V3(Float(k - 2) * 0.38, 1.66, 0), lit(Art.SG.leds[k % 3], 2.0), shadow: false) }      // a row of level lights on the amp
        case .glass:                                                    // on top, his face etched in a round of glass
            let disc = SCNPlane(width: 1.5, height: 1.5); disc.cornerRadius = 0.75; disc.materials = [glassFaceMat]
            let dn = SCNNode(geometry: disc); dn.simdPosition = V3(0, 2.32, -0.3); dn.simdEulerAngles = V3(0, .pi, 0); dn.castsShadow = false; b.addChildNode(dn)
        default: break
        }
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.95, z0: z - 0.7, z1: z + 0.7, y0: y, y1: y + 3.2); o.node = b
        obstacles.append(o)
    }
    /// Two crates, one on top of the other: too tall for a plain jump.
    private func stack(_ sec: SCNNode, lane: Int, z: Float, y: Float) {
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.85, z0: z - 0.65, z1: z + 0.65, y0: y, y1: y + 2.0)
        roofs.append(Roof(z0: z - 0.65, z1: z + 0.65, y: y + 2.01, xMin: World.x(lane) - 0.85, xMax: World.x(lane) + 0.85, kind: .top))      // a double jump puts him on top
        o.node = Dice.art { () -> SCNNode in                                // (looks: the global dice, GAMEPLAY-10 B1)
            if let c = crates(sec, at: V3(World.x(lane), y, z), layers: 4) { return c }
            let b = box(sec, w: 1.7, h: 1.0, l: 1.3, at: V3(World.x(lane), y + 0.5, z), crateMat, chamfer: 0.05)
            let top = SCNNode(geometry: b.geometry); top.simdPosition = V3(Dice.float(-0.08, 0.08), 1.0, 0); top.simdEulerAngles = V3(0, Dice.float(-0.25, 0.25), 0); b.addChildNode(top)
            return b
        }
        obstacles.append(o)
    }
    /// A row of walls that leaves only the lanes in `free` open.
    private func wallRow(_ sec: SCNNode, z: Float, y: Float, free: [Int]) {
        for l in World.lanes where !free.contains(l) {
            let nearest = free.min { abs($0 - l) < abs($1 - l) } ?? 0
            wall(sec, lane: l, z: z, y: y, pointTo: nearest)
        }
    }
    /// Security drone: hovers at head height and drifts across the lanes. Slide under it or be somewhere else.
    /// What drifts across at head height: a security drone in New York, a crop-sprayer in Des Moines, a paper lantern in Tokyo and
    /// Beijing, a little hot-air balloon in Paris, a runaway umbrella in London, a flying carpet in Cairo, a lotus lantern in Seoul,
    /// a sky lantern in Dezhou, a cable-car cabin in Hong Kong.
    private func drone(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode()
        switch place {
        case .tokyo, .beijing:
            let body = SCNSphere(radius: 0.5); body.segmentCount = 14; body.materials = [lit(0xff3a2a, 1.2)]
            let bn = SCNNode(geometry: body); bn.simdScale = V3(1.5, 0.74, 0.9); n.addChildNode(bn)
            for s in [-1, 1] as [Float] { tube(n, r: 0.3, h: 0.08, at: V3(0, s * 0.36, 0), mat(place == .tokyo ? 0x1a1a1a : 0xe0b04a)) }
            box(n, w: 0.06, h: 0.3, l: 0.06, at: V3(0, -0.52, 0), mat(0xe0b04a), shadow: false)
        case .paris:
            let bag = SCNSphere(radius: 0.5); bag.segmentCount = 14; bag.materials = [mat(0xd9484a)]
            let bn = SCNNode(geometry: bag); bn.simdPosition = V3(0, 0.1, 0); bn.simdScale = V3(1.25, 0.72, 1.0); n.addChildNode(bn)
            tube(n, r: 0.63, h: 0.1, at: V3(0, 0.1, 0), mat(0xf2e2c0)); box(n, w: 0.3, h: 0.16, l: 0.3, at: V3(0, -0.3, 0), mat(0x8a6a44), chamfer: 0.03)
        case .london:
            let top = SCNCone(topRadius: 0, bottomRadius: 0.95, height: 0.32); top.radialSegmentCount = 10; top.materials = [mat(0x15161a)]
            let tn = SCNNode(geometry: top); tn.simdPosition = V3(0, 0.2, 0); n.addChildNode(tn)
            tube(n, r: 0.025, h: 0.6, at: V3(0, -0.1, 0), mat(0x8a6a44)); box(n, w: 0.14, h: 0.05, l: 0.05, at: V3(0.06, -0.4, 0), mat(0x8a6a44), shadow: false)
        case .cairo:                                                        // a flying carpet, tassels and all
            box(n, w: 1.7, h: 0.08, l: 1.1, at: V3(0, 0, 0), mat(0xa8281e), chamfer: 0.03); box(n, w: 1.3, h: 0.09, l: 0.7, at: V3(0, 0, 0), mat(0xe0b04a), shadow: false); box(n, w: 0.8, h: 0.1, l: 0.36, at: V3(0, 0, 0), mat(0x1f4a9a), shadow: false)
            for s in [-1, 1] as [Float] { for k in 0..<5 { box(n, w: 0.06, h: 0.05, l: 0.16, at: V3((Float(k) - 2) * 0.36, 0, s * 0.62), mat(0xe0b04a), shadow: false) } }
        case .ukiyoe:                                                       // a paper lantern let loose, swinging
            let c = SCNCylinder(radius: 0.46, height: 0.86); c.radialSegmentCount = 14; c.materials = [lit(0xe84a2a, 1.1)]; let cn = SCNNode(geometry: c); cn.simdScale = V3(1, 1, 1); n.addChildNode(cn)
            for dy in [-0.46, 0.46] as [Float] { tube(n, r: 0.38, h: 0.08, at: V3(0, dy, 0), mat(0x1e1a18)) }
            for dy in [-0.2, 0.2] as [Float] { let r = SCNTorus(ringRadius: 0.47, pipeRadius: 0.02); r.materials = [mat(0x1e1a18)]; let rn = SCNNode(geometry: r); rn.simdPosition = V3(0, dy, 0); n.addChildNode(rn) }
        case .moon:                                                         // a satellite tumbling across, its panels spread
            box(n, w: 0.7, h: 0.6, l: 0.7, at: V3(0, 0, 0), mat(0xd8b84a), chamfer: 0.05)
            for s in [-1, 1] as [Float] { box(n, w: 1.1, h: 0.04, l: 0.6, at: V3(s * 0.95, 0, 0), mat(0x1d2e52)); tube(n, r: 0.03, h: 0.4, at: V3(s * 0.4, 0, 0), mat(0x8a8e96), sideways: true) }
            let d = SCNCone(topRadius: 0.32, bottomRadius: 0.04, height: 0.14); d.materials = [mat(0xe6e8ec)]; let dn = SCNNode(geometry: d); dn.simdPosition = V3(0, 0.42, 0); n.addChildNode(dn)
        case .inkWash: standee(n, Art.inkCut("crane"), key: "crane", size: 2.3)      // a crane in flight
        case .upsideDown:                                                   // a gravity well: a ball of light inside two rings that turn
            let core = SCNSphere(radius: 0.32); core.segmentCount = 14; core.materials = [lit(0xf8f4ff, 2.4)]; n.addChildNode(SCNNode(geometry: core))
            for (k, hex) in [0x3ae8ff, 0xff4ac8].enumerated() { let r = SCNTorus(ringRadius: 0.75, pipeRadius: 0.05); r.materials = [lit(UInt32(hex), 1.8)]; let rn = SCNNode(geometry: r); rn.simdEulerAngles = V3(Float(k) * 1.2 + 0.4, 0, 0.5); rn.castsShadow = false; n.addChildNode(rn); rn.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat(6.283 * (k == 0 ? 1 : -1)), z: 0, duration: 1.2))) }
        case .broken:                                                       // a loading wheel, turning and turning
            let p = SCNPlane(width: 1.9, height: 1.9), wm = cutMats["w.spin"] ?? { let m = Art.material(Art.brokenCut("spinner"), lighting: .constant); m.isDoubleSided = true; cutMats["w.spin"] = m; return m }()
            p.materials = [wm]; let pn = SCNNode(geometry: p); pn.constraints = [SCNBillboardConstraint()]; let spin = SCNNode(); spin.addChildNode(pn); n.addChildNode(spin)
            pn.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -6.283, duration: 1.0)))
        case .silhouette:                                                   // a flock of birds, black against the sunset
            for k in 0..<5 {
                let p = SCNPlane(width: 0.9, height: 0.45); p.materials = [birdMat]; let bn = SCNNode(geometry: p); bn.simdPosition = V3(Float(k - 2) * 0.45, Float(k % 2) * 0.25 - 0.1, Float(k % 3) * 0.2)
                bn.constraints = [SCNBillboardConstraint()]; bn.castsShadow = false; n.addChildNode(bn)
                bn.runAction(.repeatForever(.sequence([.scale(to: 0.75, duration: 0.12 + Double(k) * 0.01), .scale(to: 1.0, duration: 0.12)])))
            }
        case .thermal:                                                      // a heat-seeking drone: four rotors, the motors under them burning
            box(n, w: 0.6, h: 0.2, l: 0.6, at: V3(0, 0, 0), mat(0x8a8a8a), chamfer: 0.05); box(n, w: 0.36, h: 0.1, l: 0.3, at: V3(0, -0.14, 0), lit(0xb0b0b0, 0.9), shadow: false)
            for (dx, dz) in [(-1, -1), (1, -1), (-1, 1), (1, 1)] as [(Float, Float)] {
                box(n, w: 0.06, h: 0.05, l: 0.72, at: V3(dx * 0.27, 0, dz * 0.27), mat(0x606060), shadow: false).simdEulerAngles = V3(0, atan2(dx, dz), 0)
                tube(n, r: 0.07, h: 0.12, at: V3(dx * 0.52, 0.08, dz * 0.52), lit(0xf4f4f4, 1.6))
                let rotor = SCNCylinder(radius: 0.34, height: 0.01); rotor.radialSegmentCount = 16; rotor.materials = [lit(0x6a6a6a, 0.3)]
                let rn = SCNNode(geometry: rotor); rn.simdPosition = V3(dx * 0.52, 0.16, dz * 0.52); rn.castsShadow = false; n.addChildNode(rn)
            }
        case .comic:                                                        // a cartoon bomb, its fuse fizzing
            let ball = SCNSphere(radius: 0.5); ball.segmentCount = 18; ball.materials = [mat(0x18181c)]; n.addChildNode(SCNNode(geometry: ball))
            let shine = SCNSphere(radius: 0.12); shine.segmentCount = 8; shine.materials = [lit(0xffffff, 0.6)]; let sh = SCNNode(geometry: shine); sh.simdPosition = V3(-0.2, 0.22, -0.4); sh.simdScale = V3(1, 1.5, 0.5); n.addChildNode(sh)
            tube(n, r: 0.16, h: 0.16, at: V3(0, 0.52, 0), mat(0x3a3a40))
            tube(n, r: 0.035, h: 0.42, at: V3(0.1, 0.76, 0), mat(0xb8823a)).simdEulerAngles = V3(0, 0, -0.45)
            let sp = SCNPlane(width: 0.6, height: 0.6); sp.materials = [comicCutMat("spark", glow: true)]; let spn = SCNNode(geometry: sp); spn.simdPosition = V3(0.2, 0.98, 0); spn.constraints = [SCNBillboardConstraint()]; spn.castsShadow = false; n.addChildNode(spn)
            spn.runAction(.repeatForever(.sequence([.scale(to: 0.7, duration: 0.06), .scale(to: 1.15, duration: 0.06)])))
        case .blueprint:                                                    // a solid in wireframe, turning as it drifts
            let s = SCNSphere(radius: 0.8); s.segmentCount = 6; s.materials = [bpWireMat]; let sn = SCNNode(geometry: s); sn.castsShadow = false; n.addChildNode(sn)
            let b = SCNBox(width: 0.9, height: 0.9, length: 0.9, chamferRadius: 0); b.materials = [bpWireMat]; let bn = SCNNode(geometry: b); bn.castsShadow = false; n.addChildNode(bn)
            sn.runAction(.repeatForever(.rotateBy(x: 1, y: 2, z: 0.5, duration: 3))); bn.runAction(.repeatForever(.rotateBy(x: -2, y: 1, z: 0, duration: 2.5)))
        case .timeTravel:                                                   // the bob of a giant pendulum, swinging across on its rod
            let bob = SCNCylinder(radius: 0.7, height: 0.16); bob.radialSegmentCount = 24; bob.materials = [mat(0xc8a050)]
            let bn = SCNNode(geometry: bob); bn.simdEulerAngles = V3(.pi / 2, 0, 0); n.addChildNode(bn)
            let face = SCNTorus(ringRadius: 0.62, pipeRadius: 0.05); face.materials = [mat(0x8a6a2a)]; let fn = SCNNode(geometry: face); fn.simdEulerAngles = V3(.pi / 2, 0, 0); n.addChildNode(fn)
            box(n, w: 0.1, h: 8, l: 0.1, at: V3(0, 4.6, 0), mat(0x2a2420), shadow: false)
        case .song:                                                         // a record flung across the stage, spinning
            let disc = SCNCylinder(radius: 0.8, height: 0.05); disc.radialSegmentCount = 32; disc.materials = [mat(0x0e0e12)]
            let dn = SCNNode(geometry: disc); dn.simdEulerAngles = V3(.pi / 2 - 0.25, 0, 0); n.addChildNode(dn)
            let label = SCNCylinder(radius: 0.3, height: 0.06); label.radialSegmentCount = 20; label.materials = [lit(Art.SG.pink, 1.6)]; dn.addChildNode(SCNNode(geometry: label))
            for r in [0.45, 0.6, 0.72] as [CGFloat] { let g = SCNTorus(ringRadius: r, pipeRadius: 0.008); g.materials = [mat(0x3a3a44)]; let gn = SCNNode(geometry: g); gn.simdPosition = V3(0, 0.026, 0); dn.addChildNode(gn) }
            dn.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 0.5)))
        case .tube:                                                         // a colony drone: a white saucer, a ring of cyan light, its eye
            let disc = SCNCylinder(radius: 0.75, height: 0.22); disc.radialSegmentCount = 24; disc.materials = [mat(0xeef0f2)]; n.addChildNode(SCNNode(geometry: disc))
            let dome = SCNSphere(radius: 0.36); dome.segmentCount = 14; dome.materials = [mat(0xd8dee4)]; let dn = SCNNode(geometry: dome); dn.simdPosition = V3(0, 0.1, 0); dn.simdScale = V3(1, 0.6, 1); n.addChildNode(dn)
            let ring = SCNTorus(ringRadius: 0.76, pipeRadius: 0.05); ring.materials = [lit(Art.TB.cyan, 2.0)]; let rn = SCNNode(geometry: ring); rn.castsShadow = false; n.addChildNode(rn)
            let eye = SCNSphere(radius: 0.12); eye.segmentCount = 10; eye.materials = [lit(Art.TB.cyan, 2.4)]; let en = SCNNode(geometry: eye); en.simdPosition = V3(0, 0, -0.7); n.addChildNode(en)
        case .glass:                                                        // a butterfly of clear glass, frosted veins in its wings, beating
            for s in [-1, 1] as [Float] {
                let hinge = SCNNode(); n.addChildNode(hinge)
                for (wd, ht, dy) in [(0.95, 0.8, 0.14), (0.7, 0.55, -0.3)] as [(CGFloat, CGFloat, Float)] {
                    let oval = UIBezierPath(ovalIn: CGRect(x: 0, y: -ht / 2, width: wd, height: ht)); oval.flatness = 0.02
                    let wing = SCNShape(path: oval, extrusionDepth: 0.02); wing.materials = [butterflyMat]
                    let wn = SCNNode(geometry: wing); wn.simdPosition = V3(0, dy, 0); wn.simdScale = V3(s, 1, 1); hinge.addChildNode(wn)
                }
                hinge.runAction(.repeatForever(.sequence([.rotateBy(x: 0, y: CGFloat(s) * 0.9, z: 0, duration: 0.14), .rotateBy(x: 0, y: -CGFloat(s) * 0.9, z: 0, duration: 0.14)])))
            }
            let body = SCNCapsule(capRadius: 0.07, height: 0.7); body.materials = [lit(0xe8f8ff, 0.9)]; n.addChildNode(SCNNode(geometry: body))
        case .lineCity:                                                     // a drone drawn flat, turned always to face him
            let p = SCNPlane(width: 1.9, height: 1.9); p.materials = [lineCutMat("drone")]; let pn = SCNNode(geometry: p); pn.constraints = [SCNBillboardConstraint()]; n.addChildNode(pn)
        case .codeCity:                                                     // a sentinel: a black machine with a cluster of red eyes, its tentacles streaming behind
            let body = SCNSphere(radius: 0.36); body.segmentCount = 14; body.materials = [mat(0x0c1210)]; let bn = SCNNode(geometry: body); bn.simdScale = V3(1, 0.85, 1.15); n.addChildNode(bn)
            for (dx, dy) in [(-0.12, 0.06), (0.12, 0.06), (0, -0.06), (-0.2, -0.08), (0.2, -0.08)] as [(Float, Float)] { let e = SCNSphere(radius: 0.055); e.segmentCount = 8; e.materials = [lit(0xff2a2a, 2.6)]; let en = SCNNode(geometry: e); en.simdPosition = V3(dx, dy, -0.36); n.addChildNode(en) }
            for k in 0..<7 {
                let a = Float(k) / 7 * 2 * .pi, t = SCNNode(); t.simdPosition = V3(cos(a) * 0.2, sin(a) * 0.18, 0.25); t.simdEulerAngles = V3(.pi / 2 + sin(a) * 0.35, 0, -cos(a) * 0.35); n.addChildNode(t)
                tube(t, r: 0.03, h: 1.1, at: V3(0, 0.55, 0), mat(0x1a2420))
                t.runAction(.repeatForever(.sequence([.rotateBy(x: 0.25, y: 0, z: 0, duration: 0.3 + Double(k) * 0.02), .rotateBy(x: -0.25, y: 0, z: 0, duration: 0.3 + Double(k) * 0.02)])))
            }
        case .starryNight:                                                  // a wandering star: a burning yellow heart in rings of light
            let core = SCNSphere(radius: 0.3); core.segmentCount = 14; core.materials = [lit(0xf8d14c, 2.4)]; n.addChildNode(SCNNode(geometry: core))
            for (r, hex, g) in [(0.5, 0xf7ce46, 1.4), (0.72, 0xf5e68d, 1.0), (0.92, 0x95c6de, 0.8)] as [(CGFloat, UInt32, CGFloat)] {
                let ring = SCNTorus(ringRadius: r, pipeRadius: 0.035); ring.materials = [lit(hex, g)]; let rn = SCNNode(geometry: ring); rn.simdEulerAngles = V3(.pi / 2, 0, 0); rn.castsShadow = false; n.addChildNode(rn)
            }
        default:
            box(n, w: 1.7, h: 0.42, l: 0.9, at: V3(0, 0, 0), darkMat, chamfer: 0.12)
            box(n, w: 1.2, h: 0.1, l: 0.92, at: V3(0, -0.12, 0), lit(place == .desMoines ? 0xffd23f : 0xff3b4a, 2), shadow: false)
            for s in [-1, 1] as [Float] { tube(n, r: 0.5, h: 0.04, at: V3(s * 0.95, 0.26, 0), metalMat); tube(n, r: 0.05, h: 0.2, at: V3(s * 0.95, 0.16, 0), darkMat) }
        }
        sec.addChildNode(n)
        let o = Obstacle(.drone, x: 0, halfW: 1.0, z0: z - 0.5, z1: z + 0.5, y0: y + 1.2, y1: y + 1.95)
        o.node = n; o.motion = .sweep(amp: abs(World.x(World.maxLane)), rate: Dice.float(0.9, 1.5), phase: Dice.float(0, 6.28))
        if place == .starryNight { o.why = "Starstruck by a wandering star"; o.turns = false }
        if place == .codeCity { o.why = "Caught by a sentinel" }
        if place == .lineCity { o.why = "Run down by a doodle"; o.turns = false }
        switch place {
        case .ukiyoe: o.why = "Knocked down by a paper lantern"
        case .moon: o.why = "Clipped by a satellite"
        case .inkWash: o.why = "Knocked down by a crane"; o.turns = false
        case .upsideDown: o.why = "Pulled into a gravity well"
        case .broken: o.why = "Stuck on a loading wheel"; o.turns = false
        case .glass: o.why = "Fluttered into a glass butterfly"; o.turns = false
        case .tube: o.why = "Bumped by a colony drone"
        case .song: o.why = "Scratched by a flying record"; o.turns = false
        case .timeTravel: o.why = "Knocked flat by a pendulum"; o.turns = false
        case .blueprint: o.why = "Tangled in a wireframe"; o.turns = false
        case .silhouette: o.why = "Flew into a flock of birds"; o.turns = false
        case .thermal: o.why = "Spotted by a heat-seeking drone"
        case .comic: o.why = "Ka-BOOM! Caught by a cartoon bomb"; o.turns = false
        default: break
        }
        n.simdPosition = V3(0, y + 1.57, z)
        obstacles.append(o)
    }

    /// A letter of the word he is spelling, floating on a pillar of gold light.
    private func letter(_ sec: SCNNode, index: Int, glyph: String, lane: Int, z: Float, y: Float) {
        let p = V3(World.x(lane), y, z), n = SCNNode()
        let badge: SCNMaterial = letterMats[glyph] ?? {
            let img = Art.letterBadge(glyph), m = Art.material(img, lighting: .constant, emission: img, glow: 0.4); m.writesToDepthBuffer = false
            letterMats[glyph] = m; return m
        }()
        let icon = SCNPlane(width: 1.3, height: 1.3); icon.materials = [badge]
        let face = SCNNode(geometry: icon); face.constraints = [SCNBillboardConstraint()]; face.castsShadow = false; face.renderingOrder = 5; n.addChildNode(face)
        if let pillar = powerMats[.double]?.pillar {
            let beam = SCNPlane(width: 0.8, height: 7); beam.materials = [pillar]
            let bn = SCNNode(geometry: beam); bn.simdPosition = V3(0, 3.2, 0); bn.castsShadow = false; bn.renderingOrder = 4
            let c = SCNBillboardConstraint(); c.freeAxes = .Y; bn.constraints = [c]; n.addChildNode(bn)
        }
        n.simdPosition = p; sec.addChildNode(n); letters.append(Letter(word, index, n, p))
    }

    // MARK: Trouble found in every city

    /// A barrier two lanes wide, sliding from side to side on a rail: one outer lane is always open, and it keeps changing which.
    private func gate(_ sec: SCNNode, z: Float, y: Float) {
        box(sec, w: World.width - 0.4, h: 0.08, l: 0.5, at: V3(0, y + 0.04, z), darkMat, shadow: false)                      // its rail
        let n = SCNNode()
        // 3.6 m wide, not the full two lanes: as it crosses the middle both outer lanes are clear for a moment, so there is always one he
        // can take that stays open until he is through. At 4.1 m there was an instant on every swing when neither was.
        box(n, w: 3.6, h: 2.5, l: 0.45, at: V3(0, 0, 0), wallMat, chamfer: 0.05)
        for dy in [-1.05, 1.05] as [Float] { box(n, w: 3.64, h: 0.3, l: 0.5, at: V3(0, dy, 0), railMat, shadow: false) }
        for s in [-1, 1] as [Float] { box(n, w: 0.22, h: 0.22, l: 0.22, at: V3(s * 1.65, 1.38, 0), redMat, shadow: false); tube(n, r: 0.2, h: 0.5, at: V3(s * 1.4, -1.32, 0), darkMat, sideways: true) }
        sec.addChildNode(n)
        let o = Obstacle(.wall, x: 0, halfW: 1.8, z0: z - 0.3, z1: z + 0.3, y0: y, y1: y + 2.7)
        o.node = n; o.turns = false; o.motion = .sweep(amp: 1.15, rate: Dice.float(0.7, 1.0), phase: Dice.float(0, 6.28)); o.why = "Shut out by a sliding gate"      // (slow: it turns back only every 4-5 s, so which lane will be open can be read from as far off as it is seen)
        n.simdPosition = V3(0, y + 1.4, z); obstacles.append(o)
    }

    /// An air duct right across the roof, low and long: a slide has to last the whole way under it.
    private func duct(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(); n.simdPosition = V3(0, y, z); sec.addChildNode(n)
        box(n, w: World.width + 0.2, h: 0.8, l: 3.2, at: V3(0, 1.64, 0), metalMat, chamfer: 0.06)
        for dz in [-1.1, 0, 1.1] as [Float] { box(n, w: World.width + 0.26, h: 0.86, l: 0.12, at: V3(0, 1.64, dz), darkMat, shadow: false) }       // its ribs
        box(n, w: World.width - 1, h: 0.1, l: 0.06, at: V3(0, 1.34, -1.62), pipeMat, shadow: false)                             // a warning stripe along the lip he meets
        for s in [-1, 1] as [Float] { for dz in [-1.3, 1.3] as [Float] { tube(n, r: 0.1, h: 1.24, at: V3(s * (World.width / 2 - 0.1), 0.62, dz), darkMat) } }
        asOne(n)
        let o = Obstacle(.bar, x: 0, halfW: 8, z0: z - 1.6, z1: z + 1.6, y0: y + 1.22, y1: y + 2.04); o.node = n; o.why = "Ran into an air duct"
        obstacles.append(o)
    }

    /// A track hurdle: lower than a crate, and they come three rows in a row.
    private func hurdle(_ sec: SCNNode, lane: Int, z: Float, y: Float) {      // (his wish: a hurdle stands a hurdler's height, its bar up where he can slide under it as well as jump it)
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y, z); sec.addChildNode(n)
        box(n, w: 1.8, h: 0.16, l: 0.08, at: V3(0, 1.02, 0), mat(0xf4f4f0), shadow: false)
        for dx in [-0.6, 0, 0.6] as [Float] { box(n, w: 0.3, h: 0.17, l: 0.09, at: V3(dx, 1.02, 0), mat(0xd9322a), shadow: false) }
        for s in [-1, 1] as [Float] { box(n, w: 0.07, h: 1.08, l: 0.07, at: V3(s * 0.85, 0.54, 0), metalMat); box(n, w: 0.07, h: 0.05, l: 0.6, at: V3(s * 0.85, 0.03, 0.2), metalMat, shadow: false) }
        asOne(n)
        let o = Obstacle(.bar, x: x, halfW: 0.9, z0: z - 0.15, z1: z + 0.15, y0: y + 0.94, y1: y + 1.12); o.node = n; o.why = "Tripped on a hurdle"      // jump it or slide under it
        obstacles.append(o)
    }

    /// A live panel let into the roof: flat, and far too long to step over. Jump the whole length of it or go round.
    private func panel(_ sec: SCNNode, lane: Int, z: Float, y: Float) {
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y, z); sec.addChildNode(n)
        box(n, w: 1.9, h: 0.1, l: 3.4, at: V3(0, 0.05, 0), darkMat, shadow: false)
        let live = SCNNode(); n.addChildNode(live)
        for i in 0..<6 { box(live, w: 1.5, h: 0.03, l: 0.1, at: V3(0, 0.12, -1.4 + Float(i) * 0.56), lit(0x4fe8ff, 2.2), shadow: false).simdEulerAngles = V3(0, i % 2 == 0 ? 0.5 : -0.5, 0) }
        live.runAction(.repeatForever(Calm.on ? .sequence([.fadeOpacity(to: 0.6, duration: 0.8), .fadeOpacity(to: 1, duration: 0.8)])      // (Reduce Flashing: a slow glow, not a crackle)
                                              : .sequence([.fadeOpacity(to: 0.35, duration: 0.09), .fadeOpacity(to: 1, duration: 0.07), .wait(duration: 0.18)])))
        for sx in [-0.9, 0.9] as [Float] { for dz in [-1.65, 1.65] as [Float] { box(n, w: 0.14, h: 0.3, l: 0.14, at: V3(sx, 0.15, dz), lit(0xffd23f, 1.6), shadow: false) } }
        let o = Obstacle(.low, x: x, halfW: 0.95, z0: z - 1.7, z1: z + 1.7, y0: y, y1: y + 0.25); o.node = n; o.why = "Zapped by a live panel"
        obstacles.append(o)
    }

    /// A wrecking ball swinging from a crane, right across the roof at body height.
    private func ball(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(), s = SCNSphere(radius: 0.85); s.segmentCount = 18; s.materials = [mat(0x2c2f38)]
        n.addChildNode(SCNNode(geometry: s))
        tube(n, r: 0.87, h: 0.22, at: V3(0, 0, 0), railMat); tube(n, r: 0.05, h: 7, at: V3(0, 4.3, 0), darkMat); tube(n, r: 0.16, h: 0.3, at: V3(0, 0.95, 0), metalMat)
        sec.addChildNode(n)
        box(sec, w: World.width + 2, h: 0.3, l: 0.3, at: V3(0, y + 8.9, z), railMat, shadow: false)                             // the jib it hangs from
        let o = Obstacle(.wall, x: 0, halfW: 0.82, z0: z - 0.8, z1: z + 0.8, y0: y + 0.25, y1: y + 2.2)
        o.node = n; o.turns = false; o.motion = .sweep(amp: World.lane, rate: Dice.float(1.0, 1.5), phase: Dice.float(0, 6.28)); o.why = "Flattened by a wrecking ball"
        n.simdPosition = V3(0, y + 1.22, z); obstacles.append(o)
    }

    /// Freight containers, two to four end to end down a lane or two. Run into one and that is the end of it; jump up (or step up off
    /// the crate that sometimes stands in front) and the whole row is a road on top, coins all along it. Returns the length it takes.
    private func containers(_ sec: SCNNode, z: Float, y: Float, v: Float, room: Float) -> Float {
        let all = World.lanes, lanes = Array(Dice.shuffled(all).prefix(Dice.unit() < 0.55 ? 1 : 2))
        let carL: Float = 6, cars = max(2, min(Dice.int(2...4), Int((room - 13) / (carL + 0.25)))), len = Float(cars) * carL + Float(cars - 1) * 0.25
        var longest: Float = 0
        for (k, l) in lanes.enumerated() {
            let x = World.x(l), z0 = z + 6 + (k == 0 ? 0 : Dice.float(2, 7))      // room in front for a ramp
            for c in 0..<cars {
                let cols = ContainerLook.of(place).colours, hex = cols[Int(abs(z0) + Float(c) * 7 + Float(l + 2) * 3) % cols.count]      // the city's own
                let b = SCNBox(width: 2.0, height: CGFloat(World.boxH), length: CGFloat(carL), chamferRadius: 0.03)
                b.materials = containerMats(hex)
                let n = SCNNode(geometry: b); n.simdPosition = V3(x, y + World.boxH / 2, z0 + Float(c) * (carL + 0.25) + carL / 2); sec.addChildNode(n)
            }
            roofs.append(Roof(z0: z0, z1: z0 + len, y: y + World.boxH, xMin: x - 1.0, xMax: x + 1.0, kind: .container))
            let o = Obstacle(.wall, x: x, halfW: 1.0, z0: z0, z1: z0 + len, y0: y, y1: y + World.boxH); o.why = "Ran into a shipping container"; o.climb = true; o.climbTo = y + World.boxH
            obstacles.append(o)
            orbLine(sec, lane: l, z: z0 + 1.5, n: Int((len - 3) / 1.7), y: y + World.boxH + 0.9)
            let help = Dice.unit()
            if help < 0.4 { ramp(sec, x: x, zEnd: z0, y: y, top: World.boxH) }                         // a ramp up the end of it
            else if help < 0.7 { low(sec, lane: l, z: z0 - 0.66, y: y); orbArc(sec, lane: l, z: z0 - 3, v: v, y: y, rise: 1.2, span: 0.25) }      // or a crate against it: the step up
            longest = max(longest, z0 - z + len)
        }
        if let open = all.first(where: { !lanes.contains($0) }) { orbLine(sec, lane: open, z: z + 2, n: 6, y: y + 0.9, step: 2.5); freeLane = open }
        alongside(sec, lanes: all.filter { !lanes.contains($0) }, from: z + 9, to: z + longest - 5, y: y, v: v)
        #if DEBUG
        NSLog("BR containers at %dm: %d cars in %d lane(s)", Int(z), cars, lanes.count)
        #endif
        return longest + v * 0.15 + 2
    }
    /// How tall a container stands (one jump puts him on top) and a train (taller than he is: up the ramp at its tail, or a double jump).
    static let boxH: Float = 1.6, trainH: Float = 2.5
    static let moreContainers = UserDefaults.standard.bool(forKey: "containers")      // test switch: containers far more often
    private var containerCache: [String: [SCNMaterial]] = [:]
    /// A container's skin: corrugated steel in its colour on the sides and top, the double doors with their locking bars on the end.
    private func containerMats(_ hex: UInt32) -> [SCNMaterial] {
        let key = "\(place.rawValue)-\(hex)"
        if let m = containerCache[key] { return m }
        let art = World.containerArt(hex, place)
        let side = Art.material(art.side, repeats: true); side.diffuse.contentsTransform = SCNMatrix4MakeScale(3, 1, 1)
        let top = Art.material(art.top, repeats: true); top.diffuse.contentsTransform = SCNMatrix4MakeScale(1, 3, 1)
        let doors = Art.material(art.doors)
        let m = [doors, side, doors, side, top, top]; containerCache[key] = m
        if place.flat { for x in m { x.lightingModel = .constant } }
        if place == .glass { for x in m { Art.solidGlass(x) } }               // glass tanks
        if place == .silhouette { for x in m { Art.silhouettify(x) } }
        return m
    }

    // MARK: Painted ahead
    //
    // The pictures a place's course is dressed in that take a while to paint - its trains' and containers' liveries, the mirror, a few of
    // its own obstacles' - painted on another thread when the place is made ready (World.paintAhead), so the first train or container
    // met is not painted in the middle of a frame (2026-10-24: 30-90 ms each, the first time). Kept with the city's paintings, and let
    // go with them (Art.forget: courseKeys).
    static func trainArt(_ p: Place) -> (side: UIImage, engine: UIImage, front: UIImage, roof: UIImage) {
        let k = "course.train\(p.rawValue)."
        return (Art.once(k + "side") { Art.trainSide(p, engine: false) }, Art.once(k + "engine") { Art.trainSide(p, engine: true) },
                Art.once(k + "front") { Art.trainFront(p) }, Art.once(k + "roof") { Art.trainRoof(p) })
    }
    static func containerArt(_ hex: UInt32, _ p: Place) -> (side: UIImage, top: UIImage, doors: UIImage) {
        let k = "course.box\(p.rawValue).\(hex)."
        return (Art.once(k + "side") { Art.containerSide(hex, p) }, Art.once(k + "top") { Art.containerSide(hex, p, plain: true) }, Art.once(k + "doors") { Art.containerDoors(hex) })
    }
    static func courseKeys(_ p: Place) -> [String] {
        ["side", "engine", "front", "roof"].map { "course.train\(p.rawValue)." + $0 } + ContainerLook.of(p).colours.flatMap { h in ["side", "top", "doors"].map { "course.box\(p.rawValue).\(h)." + $0 } }
    }
    static func paintAhead(_ p: Place) {
        DispatchQueue.global(qos: .utility).async {
            _ = trainArt(p); for h in ContainerLook.of(p).colours { _ = containerArt(h, p) }
            _ = Art.mirror                                                  // (the mirror rolling down a lane: in every city)
            if p == .starryNight { _ = Art.swirlDisc; _ = Art.skin("vgcanvas"); _ = Art.skin("vgcanvaslit") }      // its swirl of night sky, its canvases
        }
    }

    // MARK: Trains (Trains.swift has how each city's look)

    static let glassKind = UserDefaults.standard.string(forKey: "glassKind").flatMap { Int($0) }      // test switch: Glass World's own obstacle, always this one (0 door, 1 marble, 2 chandelier, 3 prism)
    static let moreTrains = UserDefaults.standard.bool(forKey: "trains")      // test switch: trains far more often
    private var trainCache: [Int: (engine: [SCNMaterial], car: [SCNMaterial], tail: [SCNMaterial])] = [:]
    private func trainMats(_ p: Place) -> (engine: [SCNMaterial], car: [SCNMaterial], tail: [SCNMaterial]) {
        if let m = trainCache[p.rawValue] { return m }
        let t = TrainLook.of(p)
        let art = World.trainArt(p)
        let side = Art.material(art.side), engineSide = Art.material(art.engine), front = Art.material(art.front)
        let end = mat(0x2a2f3a), roof = Art.material(art.roof)
        let m = (engine: [front, engineSide, front, engineSide, roof, end], car: [end, side, end, side, roof, end], tail: [front, side, end, side, roof, end])     // a cab at the tail end too
        if p.flat { for x in m.engine + m.car + m.tail { x.lightingModel = .constant } }      // drawn or printed, so lit flat
        if p == .glass { for x in m.engine + m.car + m.tail { Art.solidGlass(x) } }      // a glass train
        if p == .silhouette { for x in m.engine + m.car + m.tail { Art.silhouettify(x) } }      // a black train, the sunset along its edges
        trainCache[p.rawValue] = m; return m
    }
    /// One train in the city's own livery: an engine (a bullet nose, a locomotive's hood, or a flat cab) and its carriages, 1.4 m tall,
    /// down one lane from `z0`. Parked, its top is a road for whoever gets up there - jumping, or up the ramp against its tail - and
    /// running into it is the end. Parked `away`, its tail is towards him and the engine far off. A moving one always comes nose first
    /// down the lane at him, and its roof goes with it: he can jump on and ride it back. Returns where it ends.
    @discardableResult
    private func oneTrain(_ sec: SCNNode, lane: Int, z0: Float, y: Float, v: Float, cars: Int, away: Bool, moving: Bool, ramp wantsRamp: Bool) -> Float {
        let t = TrainLook.of(place), x = World.x(lane), carL: Float = 7, H = World.trainH
        let len = Float(cars) * carL + Float(cars - 1) * 0.4, nose: Float = t.nose == .bullet ? 2.2 : t.nose == .loco ? 1.3 : 0
        let total = nose + len, zc = z0 + total / 2
        let holder = SCNNode(); holder.simdPosition = V3(x, y, zc); sec.addChildNode(holder)      // centred, so a moving one can be rolled
        if away && !moving { holder.simdEulerAngles = V3(0, .pi, 0) }                             // built nose towards him, then turned round
        let tip = -total / 2, front = tip + nose
        let mats = trainMats(place)
        for c in 0..<cars {
            let cz = front + Float(c) * (carL + 0.4) + carL / 2
            let b = SCNBox(width: 2.0, height: CGFloat(H), length: CGFloat(carL), chamferRadius: 0.08); b.materials = c == 0 ? mats.engine : c == cars - 1 ? mats.tail : mats.car
            let n = SCNNode(geometry: b); n.simdPosition = V3(0, H / 2, cz); holder.addChildNode(n)
            for s in [-1, 1] as [Float] { for dz in [-carL * 0.33, carL * 0.33] { tube(holder, r: 0.22, h: 0.12, at: V3(s * 0.9, 0.18, cz + dz), mat(0x1a1c22), sideways: true) } }      // wheels
            if c > 0 { box(holder, w: 0.9, h: 0.5, l: 0.42, at: V3(0, 0.6, cz - carL / 2 - 0.2), mat(0x1a1c22)) }      // the coupling
        }
        switch t.nose {
        case .bullet:                                                       // a long smooth nose, the windscreen high on it
            let s = SCNSphere(radius: 1); s.segmentCount = 20; s.materials = [mat(t.body)]
            let n = SCNNode(geometry: s); n.simdScale = V3(1.0, H / 2, nose); n.simdPosition = V3(0, H / 2, front); holder.addChildNode(n)
            let g = SCNSphere(radius: 1); g.segmentCount = 16; g.materials = [mat(t.glass)]
            let gn = SCNNode(geometry: g); gn.simdScale = V3(0.75, H * 0.2, nose * 0.55); gn.simdPosition = V3(0, H * 0.72, front - nose * 0.2); holder.addChildNode(gn)
            box(holder, w: 2.02, h: 0.1, l: 0.6, at: V3(0, H * 0.42, front - 0.25), mat(t.stripe), shadow: false)
        case .loco:                                                         // a locomotive's hood out in front, its headlight on
            box(holder, w: 1.7, h: H * 0.72, l: nose, at: V3(0, H * 0.36, front - nose / 2), mat(t.band), chamfer: 0.06)
            box(holder, w: 1.72, h: 0.12, l: nose, at: V3(0, H * 0.5, front - nose / 2), mat(t.stripe), shadow: false)
            let hl = SCNSphere(radius: 0.13); hl.materials = [lit(0xfff6c8, 2.4)]
            let hn = SCNNode(geometry: hl); hn.simdPosition = V3(0, H * 0.55, tip); holder.addChildNode(hn)
        case .flat: break
        }
        // in the world: the near end (his side) and the far end, and the stretch of top he can stand on
        let zNear = z0, zFar = z0 + total, nosey = !(away && !moving) && nose > 0
        let topFrom = nosey ? zNear + nose * 0.45 : zNear, topTo = nosey ? zFar : zFar - nose * 0.4
        if moving {
            for s in [-1, 1] as [Float] { let hl = SCNSphere(radius: 0.12); hl.materials = [lit(0xfff6c8, 3)]; let hn = SCNNode(geometry: hl); hn.simdPosition = V3(s * 0.6, H * 0.32, tip - 0.05); holder.addChildNode(hn) }
            let o = Obstacle(.wall, x: x, halfW: 1.0, z0: zNear, z1: zFar, y0: y, y1: y + H)
            o.node = holder; o.motion = .roll(speed: 9, from: v * 2.0 + 16); o.closing = 9; o.why = "Run over by a train"; o.climb = true
            obstacles.append(o)
            var top = Roof(z0: topFrom, z1: topTo, y: y + H, xMin: x - 1.0, xMax: x + 1.0, kind: .container); top.ride = o; roofs.append(top)
        } else {
            roofs.append(Roof(z0: topFrom, z1: topTo, y: y + H, xMin: x - 1.0, xMax: x + 1.0, kind: .container))
            let o = Obstacle(.wall, x: x, halfW: 1.0, z0: topFrom, z1: nosey ? zFar : topTo, y0: y, y1: y + H); o.why = "Ran into a train"; o.climb = true; o.climbTo = y + H; obstacles.append(o)
            if nosey { let n = Obstacle(.low, x: x, halfW: 1.0, z0: zNear, z1: topFrom, y0: y, y1: y + H * 0.6); n.why = "Ran into a train"; n.climbTo = y + H; obstacles.append(n) }
            else if wantsRamp { ramp(sec, x: x, zEnd: zNear, y: y, top: H) }
            orbLine(sec, lane: lane, z: topFrom + 1.5, n: Int((topTo - topFrom - 3) / 1.7), y: y + H + 0.9)
        }
        asOne(holder)
        return zFar
    }
    /// Something of many parts that never move apart (a train: its cars, wheels, couplings and nose; a hurdle; an air duct) drawn as
    /// one: a draw call for each of its materials, not one for every part and every face of it. The very same triangles and materials,
    /// and what cast a shadow still does and nothing else, so it looks just as it did (2026-10-23: the trains in view were some 400 of
    /// the course's 1300 draw calls a frame, their shadows counted). A part that moves, blinks, fades, is see-through or is drawn in an
    /// order of its own is left as it is; and nothing in Glass World, where each see-through part must be sorted on its own.
    private func asOne(_ holder: SCNNode) {
        guard place != .glass, !World.noMerge else { return }
        func plain(_ n: SCNNode) -> Bool {
            var ok = true
            n.enumerateHierarchy { k, stop in
                let odd = k.hasActions || k.particleSystems?.isEmpty == false || k.light != nil || k.constraints?.isEmpty == false || k.skinner != nil || k.morpher != nil
                    || k.isHidden || k.opacity < 1 || k.renderingOrder != 0 || k.categoryBitMask != 1 || k.name != nil || k.castsShadow != n.castsShadow
                let clear = k.geometry?.materials.contains { $0.transparency < 1 || $0.blendMode != .alpha || !$0.writesToDepthBuffer || ($0.transparent.contents.map { !($0 is UIColor) } ?? false) } ?? false
                if odd || clear { ok = false; stop.pointee = true }
            }
            return ok
        }
        for shadow in [true, false] {
            let parts = holder.childNodes.filter { $0.castsShadow == shadow && plain($0) }
            var draws = 0; parts.forEach { $0.enumerateHierarchy { k, _ in draws += k.geometry?.elements.count ?? 0 } }
            guard draws > 1 else { continue }
            let all = SCNNode(); parts.forEach { all.addChildNode($0) }
            guard let one = all.mergedOnCPU() else { parts.forEach { holder.addChildNode($0) }; continue }
            one.simdTransform = matrix_identity_float4x4; one.name = nil; one.castsShadow = shadow; holder.addChildNode(one)
        }
    }
    /// Trains, played the way Talking Tom's Gold Run plays its lorries and trains: ramps up their tails, rows of them two and three
    /// lanes wide whose tops are a road to run along and hop across, and now and then one coming the other way. Returns the length used.
    private func trains(_ sec: SCNNode, z: Float, y: Float, v: Float, room: Float, hard: Float) -> Float {
        let nose: Float = { switch TrainLook.of(place).nose { case .bullet: return 2.2; case .loco: return 1.3; case .flat: return 0 } }()
        func cars(_ want: Int, after lead: Float) -> Int { min(want, Int((room - lead - nose + 0.4) / 7.4)) }
        typealias Plan = (lane: Int, lead: Float, cars: Int, away: Bool, moving: Bool, ramp: Bool)
        let u = Dice.unit(), l = Dice.shuffled(World.lanes)
        var plan: [Plan] = []
        if u < 0.28 || hard < 0.1 {                                         // one on its own, most often with a ramp up its tail
            plan = [(l[0], 6, cars(Dice.int(2...4), after: 6), Dice.unit() < 0.7, false, Dice.unit() < 0.75)]
        } else if u < 0.6 {                                                 // two side by side, one further on; the third lane is the way round...
            let lead = 6 + Dice.float(4, 12)
            plan = [(l[0], 6, cars(Dice.int(2...4), after: 6), true, false, true), (l[1], lead, cars(Dice.int(2...3), after: lead), Dice.bool(), false, Dice.unit() < 0.4)]
            if hard > 0.3 && Dice.unit() < 0.6 { plan.append((l[2], 18, cars(Dice.int(2...3), after: 18), false, true, false)) }      // ...unless one is coming down it: up you go
        } else if u < 0.84 && hard > 0.2 {                                  // all three lanes: up on top and hop across as they run out
            let up = Dice.int(0...2)
            for k in 0..<3 { let lead = 6 + Float(k) * Dice.float(3, 7); plan.append((l[k], lead, cars(Dice.int(2...4), after: lead), k == up || Dice.bool(), false, k == up || Dice.unit() < 0.35)) }
        } else {                                                            // one coming at him, one parked to get up on
            plan = [(l[0], 16, cars(Dice.int(2...3), after: 16), false, true, false), (l[1], 6, cars(Dice.int(2...4), after: 6), true, false, true)]
        }
        var longest: Float = 0, best: (lane: Int, end: Float)?
        if Dice.unit() < 0.34 && hard > 0.12 && room > 60 {                 // a convoy, the way Talking Tom's yards run: two or three lanes of trains nose to tail, the gaps between them short enough to hop from roof to roof
            plan = []
            let lanes = Array(l.prefix(hard > 0.5 && Dice.bool() ? 3 : 2)), up = Dice.int(0...(lanes.count - 1))
            var used: [(lane: Int, end: Float)] = []
            for (k, lane) in lanes.enumerated() {
                var z0 = z + 6 + Float(k) * Dice.float(2, 9), n = 0
                while n < 3 {
                    let c = min(Dice.int(1...3), Int((z + room - z0 - nose) / 7.4))
                    guard c >= 1 else { break }
                    let end = oneTrain(sec, lane: lane, z0: z0, y: y, v: v, cars: c, away: true, moving: false, ramp: n == 0 && (k == up || Dice.unit() < 0.4))
                    used.append((lane, end)); n += 1; z0 = end + Dice.float(3.5, 6.5)
                    if z0 + 9 > z + room { break }
                }
            }
            guard !used.isEmpty else { return 0 }
            for u in used { longest = max(longest, u.end - z); if u.end > best?.end ?? -1e9 { best = u } }
            let taken = Set(used.map(\.lane))
            if let open = World.lanes.first(where: { !taken.contains($0) }) { orbLine(sec, lane: open, z: z + 2, n: 6, y: y + 0.9, step: 2.5); freeLane = open } else if let b = best { freeLane = b.lane }
            alongside(sec, lanes: World.lanes.filter { !taken.contains($0) }, from: z + 9, to: z + longest - 5, y: y, v: v)
            #if DEBUG
            NSLog("BR trains at %dm: convoy of %d in %d lanes", Int(z), used.count, taken.count)
            #endif
            return longest + v * 0.15 + 2
        }
        plan = plan.filter { $0.cars >= 1 }
        guard !plan.isEmpty else { return 0 }
        for p in plan {
            let end = oneTrain(sec, lane: p.lane, z0: z + p.lead, y: y, v: v, cars: p.cars, away: p.away, moving: p.moving, ramp: p.ramp)
            longest = max(longest, end - z)
            if !p.moving, end > best?.end ?? -1e9 { best = (p.lane, end) }
        }
        let used = Set(plan.map { $0.lane })
        if let open = World.lanes.first(where: { !used.contains($0) }) { orbLine(sec, lane: open, z: z + 2, n: 6, y: y + 0.9, step: 2.5); freeLane = open }
        else if let b = best { freeLane = b.lane }
        alongside(sec, lanes: World.lanes.filter { !used.contains($0) }, from: z + 9, to: z + longest - 5, y: y, v: v)
        if let b = best, b.end - z > 22, Dice.unit() < 0.3 { power(sec, kind: dealPower(), lane: b.lane, z: b.end - 4, y: y + 1.4) }     // a prize on top of the longest
        #if DEBUG
        NSLog("BR trains at %dm: %@", Int(z), plan.map { "\($0.lane):\($0.cars)\($0.moving ? "M" : $0.away ? "A" : "N")\($0.ramp && !$0.moving ? "R" : "")" }.joined(separator: " "))
        #endif
        return longest + v * 0.15 + 2
    }
    /// Down the lanes beside a row of trains or containers, things to jump - crates and hurdles - so that the way round on the
    /// ground is no easier than the way over the top.
    private func alongside(_ sec: SCNNode, lanes: [Int], from: Float, to: Float, y: Float, v: Float) {
        guard !lanes.isEmpty else { return }
        var z = from + Dice.float(0, 4)
        while z < to {
            for l in lanes { if Dice.bool() { low(sec, lane: l, z: z, y: y) } else { hurdle(sec, lane: l, z: z, y: y) } }
            z += v * Dice.float(0.68, 0.8) + 3
        }
    }
    #if DEBUG
    /// `-showcase YES` (testing): a parked train and a row of containers in this city's style, turned round on the start roof so the
    /// menu camera sees their fronts.
    func showcase() {
        let sec = SCNNode(), keep = (roofs.count, obstacles.count, orbs.count)
        if place == .glass && UserDefaults.standard.bool(forKey: "glassShow") {     // `-glassShow YES` too: Glass World's own obstacles, standing still
            glassDoor(sec, z: 3, y: 0); marble(sec, lane: 1, z: 6, y: 0, v: 16); lensBeam(sec, lane: -1, z: 7, y: 0, phase: 0)
            chandelier(sec, lane: 0, z: 11, y: 0, v: 16); sec.childNodes.last?.simdPosition.y = 0.1
            drone(sec, z: 9, y: 0); wall(sec, lane: 1, z: 14, y: 0, pointTo: 0); bar(sec, z: 17, y: 0)
        } else {
        oneTrain(sec, lane: 0, z0: 4, y: 0, v: 16, cars: 2, away: false, moving: false, ramp: false)
        }
        roofs.removeLast(roofs.count - keep.0); obstacles.removeLast(obstacles.count - keep.1); orbs.removeLast(orbs.count - keep.2)
        sec.simdEulerAngles = V3(0, .pi * 0.86, 0); sec.simdPosition = V3(-1.5, 0, 0); root.addChildNode(sec); showcaseNode = sec
        city.isHidden = true                                                // just the train, against the city
    }
    private var showcaseNode: SCNNode?
    #endif
    /// A ramp up onto something `top` metres high: a hazard-striped board sloping up over six metres, and under it seven steps the
    /// runner takes one after another without a jump.
    private func ramp(_ sec: SCNNode, x: Float, zEnd: Float, y: Float, top: Float) {
        let len: Float = 6, steps = 7
        for k in 0..<steps {
            roofs.append(Roof(z0: zEnd - len + Float(k) * len / Float(steps), z1: zEnd - len + Float(k + 1) * len / Float(steps), y: y + top * Float(k + 1) / Float(steps), xMin: x - 0.95, xMax: x + 0.95, kind: .top))
        }
        let slope = atan2(top, len), board = SCNBox(width: 1.9, height: 0.08, length: CGFloat(sqrt(top * top + len * len)), chamferRadius: 0)
        board.materials = [rampMat]
        let bn = SCNNode(geometry: board); bn.simdPosition = V3(x, y + top / 2, zEnd - len / 2); bn.simdEulerAngles = V3(-slope, 0, 0); sec.addChildNode(bn)
        for s in [-1, 1] as [Float] { box(sec, w: 0.1, h: top * 0.5, l: len * 0.5, at: V3(x + s * 0.9, y + top * 0.25, zEnd - len * 0.25), mat(0x2a2f3a)) }
        for k in 0..<2 { decal(sec, w: 1.1, l: 1.1, at: V3(x, y + 0.02, zEnd - len - 1.2 - Float(k) * 1.4), floorArrow) }      // arrows on the roof leading to it
    }
    private lazy var rampMat: SCNMaterial = { let m = Art.material(Art.hazard, repeats: true); m.diffuse.contentsTransform = SCNMatrix4MakeScale(1, 6, 1); return m }()

    /// A security laser fence across the whole roof, two red beams flicking on and off: time it, or jump them.
    private func laser(_ sec: SCNNode, z: Float, y: Float, phase: Float) {
        let half = World.width / 2
        for s in [-1, 1] as [Float] {
            box(sec, w: 0.22, h: 1.1, l: 0.22, at: V3(s * (half + 0.2), y + 0.55, z), metalMat)
            for h in [0.32, 0.62] as [Float] { box(sec, w: 0.12, h: 0.1, l: 0.26, at: V3(s * (half + 0.06), y + h, z), lit(0xff2a3a, 2.5), shadow: false) }
        }
        let beams = SCNNode(); beams.simdPosition = V3(0, y, z); sec.addChildNode(beams)
        for h in [0.32, 0.62] as [Float] {
            box(beams, w: World.width + 0.2, h: 0.09, l: 0.09, at: V3(0, h, 0), lit(0xff2a3a, 3.4), shadow: false)
            let halo = SCNPlane(width: CGFloat(World.width + 0.2), height: 0.34); halo.materials = [laserGlow]       // a soft red glow round each beam
            let hn = SCNNode(geometry: halo); hn.simdPosition = V3(0, h, 0); hn.castsShadow = false; beams.addChildNode(hn)
        }
        let o = Obstacle(.low, x: 0, halfW: half, z0: z - 0.2, z1: z + 0.2, y0: y, y1: y + 0.7)
        o.node = beams; o.motion = .timed(period: 1.8, on: 1.0, phase: phase); o.why = "Lasered by the security fence"
        obstacles.append(o)
    }

    /// A full-length mirror on castors, rolling down a lane at him - with his own face in it. He cannot help looking. Go round it.
    private func mirror(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y, z); sec.addChildNode(n)
        box(n, w: 1.5, h: 2.3, l: 0.12, at: V3(0, 1.5, 0), mat(0xffc61a), chamfer: 0.05)                                  // the gilt frame
        let glass = SCNPlane(width: 1.3, height: 2.1); glass.materials = [mirrorMat]
        let g = SCNNode(geometry: glass); g.simdPosition = V3(0, 1.5, -0.07); g.simdEulerAngles = V3(0, .pi, 0); g.castsShadow = false; n.addChildNode(g)
        for s in [-1, 1] as [Float] {
            box(n, w: 0.08, h: 0.34, l: 0.08, at: V3(s * 0.6, 0.18, 0), metalMat)
            tube(n, r: 0.09, h: 0.08, at: V3(s * 0.6, 0.09, 0), darkMat, sideways: true)
        }
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.8, z0: z - 0.3, z1: z + 0.3, y0: y, y1: y + 2.7)
        o.node = n; o.motion = .roll(speed: 7, from: v * 1.8 + 10); o.closing = 7; o.why = "Stopped to admire himself in a mirror"
        obstacles.append(o)
    }
    private lazy var laserGlow: SCNMaterial = {
        let band = Art.image(8, 64, opaque: false) { g, w, h in             // brightest along the beam, fading above and below it
            let c = UIColor(hex: 0xff2a3a)
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [c.withAlphaComponent(0).cgColor, c.withAlphaComponent(0.7).cgColor, c.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 0.5, 1])!
            g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        }
        let m = Art.material(band, lighting: .constant); m.blendMode = .add; m.writesToDepthBuffer = false; m.isDoubleSided = true; return m
    }()
    private lazy var mirrorMat: SCNMaterial = { let m = Art.material(Art.mirror, lighting: .constant); m.isDoubleSided = true; return m }()

    /// A banana peel, dropped right in his lane. Jump it or go round.
    private func peel(_ sec: SCNNode, lane: Int, z: Float, y: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane) + Dice.float(-0.25, 0.25), y, z); n.simdEulerAngles = V3(0, Dice.float(0, 6.28), 0); sec.addChildNode(n)
        let skin = mat(0xf2cf2a)
        for k in 0..<4 {                                                    // four strips of skin flopped out round it
            let arm = SCNNode(); arm.simdEulerAngles = V3(0, Float(k) * .pi / 2 + 0.3, 0); n.addChildNode(arm)
            let leaf = SCNCapsule(capRadius: 0.08, height: 0.5); leaf.materials = [skin]
            let ln = SCNNode(geometry: leaf); ln.simdPosition = V3(0, 0.07, 0.22); ln.simdEulerAngles = V3(.pi / 2 - 0.25, 0, 0); arm.addChildNode(ln)
        }
        tube(n, r: 0.1, h: 0.2, at: V3(0, 0.12, 0), mat(0xe8bf20)); tube(n, r: 0.035, h: 0.12, at: V3(0, 0.27, 0), mat(0x5a3a1a))
        let o = Obstacle(.low, x: World.x(lane), halfW: 0.6, z0: z - 0.4, z1: z + 0.4, y0: y, y1: y + 0.25); o.node = n; o.why = "Slipped on a banana peel"
        obstacles.append(o)
    }

    // MARK: A photo drop

    /// One of his gallery photos dropped on the course (past 1500 m, one a run at most): framed in gold, turning over a lane under a beam
    /// of light. Run through it to keep it.
    private(set) var photoDrop: (node: SCNNode, p: V3, index: Int)?
    /// A clear spot over a lane, on a roof, near `z` - for something dropped for him to run through.
    private func dropSpot(near z: Float) -> (x: Float, y: Float, z: Float)? {
        for dz in stride(from: Float(0), through: 40, by: 4) {
            for lane in Dice.shuffled(World.lanes) {
                let x = World.x(lane), zz = z + dz
                guard let r = roof(atZ: zz, x: x), r.z1 - zz > 3, zz - r.z0 > 3, r.xMax - r.xMin > 3,
                      !obstacles.contains(where: { abs($0.x - x) < $0.halfW + 0.9 && $0.z1 > zz - 5 && $0.z0 < zz + 5 }),
                      photoDrop.map({ abs($0.p.z - zz) > 8 }) ?? true, itemDrop.map({ abs($0.p.z - zz) > 8 }) ?? true else { continue }
                return (x, r.y, zz)
            }
        }
        return nil
    }
    /// A legendary outfit, dropped in its own realm: a glowing orb with its sign on it, a ring turning round it, a beam of light.
    private(set) var itemDrop: (node: SCNNode, p: V3, outfit: Int)?
    func dropItem(_ o: Outfit, near z: Float) -> Bool {
        guard itemDrop == nil, let s = dropSpot(near: z) else { return false }
        let n = SCNNode(); n.simdPosition = V3(s.x, s.y + 1.45, s.z)
        let glowM = Art.material(Art.glow(o.glow), lighting: .constant); glowM.blendMode = .add; glowM.writesToDepthBuffer = false; glowM.isDoubleSided = true
        let glowP = SCNPlane(width: 2.6, height: 2.6); glowP.materials = [glowM]
        let gn = SCNNode(geometry: glowP); gn.constraints = [SCNBillboardConstraint()]; gn.castsShadow = false; n.addChildNode(gn)
        let badge = SCNPlane(width: 1.3, height: 1.3), bm = Art.material(Art.badge(o.emoji, color: o.glow), lighting: .constant); bm.writesToDepthBuffer = false; badge.materials = [bm]
        let bn = SCNNode(geometry: badge); bn.constraints = [SCNBillboardConstraint()]; bn.castsShadow = false; bn.renderingOrder = 5; n.addChildNode(bn)
        let ring = SCNTorus(ringRadius: 0.95, pipeRadius: 0.05); ring.ringSegmentCount = 36; ring.materials = [lit(o.glow, 2.2)]
        let rn = SCNNode(geometry: ring); rn.simdEulerAngles = V3(1.2, 0, 0); rn.castsShadow = false; n.addChildNode(rn)
        rn.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 1.6)))
        if let pillar = powerMats[.double]?.pillar {
            let beam = SCNPlane(width: 1.3, height: 10); beam.materials = [pillar]
            let pn = SCNNode(geometry: beam); pn.simdPosition = V3(0, 4, 0); pn.castsShadow = false; pn.renderingOrder = 4
            let c = SCNBillboardConstraint(); c.freeAxes = .Y; pn.constraints = [c]; n.addChildNode(pn)
        }
        n.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.2, z: 0, duration: 0.6), .moveBy(x: 0, y: -0.2, z: 0, duration: 0.6)])))
        (warp(at: s.z) != nil ? tunnel : city).addChildNode(n)
        itemDrop = (n, V3(s.x, s.y + 1.45, s.z), o.rawValue)
        return true
    }
    func clearItemDrop() { itemDrop?.node.removeFromParentNode(); itemDrop = nil }
    func dropPhoto(_ index: Int, image: UIImage, near z: Float) -> Bool {
        guard photoDrop == nil, let s = dropSpot(near: z) else { return false }
        let m = Art.material(image, lighting: .constant)
        let f = Art.framed((m, Float(image.size.width / max(1, image.size.height))), size: 1.5, frame: frameMats[2], bothSides: true)
        f.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 2.6)))
        let n = SCNNode(); n.simdPosition = V3(s.x, s.y + 1.45, s.z); n.addChildNode(f)
        if let pillar = powerMats[.double]?.pillar {
            let beam = SCNPlane(width: 1.1, height: 9); beam.materials = [pillar]
            let bn = SCNNode(geometry: beam); bn.simdPosition = V3(0, 3.6, 0); bn.castsShadow = false; bn.renderingOrder = 4
            let c = SCNBillboardConstraint(); c.freeAxes = .Y; bn.constraints = [c]; n.addChildNode(bn)
        }
        (warp(at: s.z) != nil ? tunnel : city).addChildNode(n)             // in a realm it is part of that realm
        photoDrop = (n, n.simdPosition, index)
        return true
    }
    func clearPhotoDrop() { photoDrop?.node.removeFromParentNode(); photoDrop = nil }
    /// A Photo Box (or a Super Box) dropped on the course (Game.lookForDrop): a wrapped box with its ribbon and lid, turning over
    /// a column of light. It takes the photo drop's place (its index -1, a Super Box's -2).
    func dropBox(superBox: Bool, near z: Float) -> Bool {
        guard photoDrop == nil, let s = dropSpot(near: z) else { return false }
        let wrap = superBox ? 0xf2a51a : 0x6a2ac8, band = superBox ? 0xff4fd8 : 0xffd23f
        let body = SCNNode(geometry: SCNBox(width: 0.9, height: 0.7, length: 0.9, chamferRadius: 0.06)); body.geometry?.materials = [Art.material(UIColor(hex: UInt32(wrap)), lighting: .constant, emission: UIColor(hex: UInt32(wrap)), glow: 0.5)]
        let lid = SCNNode(geometry: SCNBox(width: 1.0, height: 0.2, length: 1.0, chamferRadius: 0.05)); lid.geometry?.materials = [Art.material(UIColor(hex: UInt32(wrap)).mixed(.white, 0.2), lighting: .constant, emission: UIColor(hex: UInt32(wrap)), glow: 0.6)]
        lid.simdPosition = V3(0, 0.45, 0); body.addChildNode(lid)
        let ribbon = Art.material(UIColor(hex: UInt32(band)), lighting: .constant, emission: UIColor(hex: UInt32(band)), glow: 1.2)
        for turn in [Float(0), .pi / 2] {                                   // the ribbon round it both ways, and a bow on top
            let r = SCNNode(geometry: SCNBox(width: 0.16, height: 0.94, length: 0.94, chamferRadius: 0.02)); r.geometry?.materials = [ribbon]; r.simdEulerAngles = V3(0, turn, 0); body.addChildNode(r)
            let bow = SCNNode(geometry: SCNTorus(ringRadius: 0.16, pipeRadius: 0.045)); bow.geometry?.materials = [ribbon]
            bow.simdPosition = V3(0, 0.62, 0); bow.simdEulerAngles = V3(.pi / 2, turn + .pi / 4, 0); body.addChildNode(bow)
        }
        body.enumerateHierarchy { k, _ in k.castsShadow = false }
        body.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 2.6)))
        body.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.18, z: 0, duration: 0.6), .moveBy(x: 0, y: -0.18, z: 0, duration: 0.6)])))
        let n = SCNNode(); n.simdPosition = V3(s.x, s.y + 1.2, s.z); n.addChildNode(body)
        if let pillar = powerMats[superBox ? .gold : .double]?.pillar {
            let beam = SCNPlane(width: 1.1, height: 9); beam.materials = [pillar]
            let bn = SCNNode(geometry: beam); bn.simdPosition = V3(0, 3.6, 0); bn.castsShadow = false; bn.renderingOrder = 4
            let c = SCNBillboardConstraint(); c.freeAxes = .Y; bn.constraints = [c]; n.addChildNode(bn)
        }
        (warp(at: s.z) != nil ? tunnel : city).addChildNode(n)             // in a realm it is part of that realm
        photoDrop = (n, n.simdPosition, superBox ? -2 : -1)
        return true
    }

    /// One of the six, with coins laid where the way through is.
    private func fresh(_ sec: SCNNode, z: inout Float, y: Float, v: Float, end: Float, hard: Float) {
        let all = World.lanes
        switch World.freshOnly ?? Dice.int(0...7) {
        case 0: gate(sec, z: z, y: y); for l in [-1, 1] { orbLine(sec, lane: l, z: z - 2.5, n: 3, y: y + 0.9) }
        case 5: laser(sec, z: z, y: y, phase: Dice.float(0, 1.8)); orbArc(sec, lane: anyLane(), z: z, v: v, y: y, rise: 1.2, span: 0.3)
        case 6:                                                             // a mirror rolling down one lane: take another
            let lane = anyLane(), open = all.filter { $0 != lane }
            mirror(sec, lane: lane, z: z + 6, y: y, v: v)
            let o = Dice.pick(open); orbLine(sec, lane: o, z: z - 2, n: 5, y: y + 0.9); freeLane = o
        case 7:                                                             // banana peels in a lane or two
            let lanes = Array(Dice.shuffled(all).prefix(Dice.int(1...2)))
            for l in lanes { peel(sec, lane: l, z: z + Dice.float(-1, 1), y: y) }
            if let open = all.first(where: { !lanes.contains($0) }) { orbOpen(sec, lane: open, z: z - 3, n: 4, y: y + 0.9); freeLane = open }
        case 1: duct(sec, z: z, y: y); orbLine(sec, lane: anyLane(), z: z - 4.4, n: 6, y: y + 0.55)
        case 2 where z + v * 1.5 + 6 < end:                                 // three rows of hurdles: jump, jump, jump
            let lane = anyLane()
            for i in 0..<3 {
                for l in all { hurdle(sec, lane: l, z: z, y: y) }
                orbArc(sec, lane: lane, z: z, v: v, y: y, rise: 1.1, span: 0.2)
                if i < 2 { z += v * 0.62 + 2 }
            }
        case 3:                                                             // live panels in one lane or two
            let lanes = Array(Dice.shuffled(all).prefix(hard > 0.3 && Dice.bool() ? 2 : 1))
            for l in lanes { panel(sec, lane: l, z: z, y: y); orbArc(sec, lane: l, z: z, v: v, y: y, rise: 1.2, span: 0.3) }
            if let open = all.first(where: { !lanes.contains($0) }) { freeLane = open }
        default: ball(sec, z: z, y: y); orbLine(sec, lane: anyLane(), z: z - 6.5, n: 3, y: y + 0.9)
        }
    }

    // MARK: The time tunnel

    /// The ring of light he runs through: on the roof it is the way in, at the far end of the tunnel the way back out.
    private func portal(_ sec: SCNNode, at p: V3, entry: Bool) {
        let n = SCNNode(); n.simdPosition = p + V3(0, 3.5, 0); sec.addChildNode(n)
        func hoop(_ r: CGFloat, _ pipe: CGFloat, _ hex: UInt32, spin: Double) {
            let t = SCNTorus(ringRadius: r, pipeRadius: pipe); t.ringSegmentCount = spin == 0 ? 48 : 6; t.pipeSegmentCount = 8; t.materials = [lit(hex, 2.4)]
            let hold = SCNNode(); hold.simdEulerAngles = V3(.pi / 2, 0, 0); hold.castsShadow = false; n.addChildNode(hold)
            let tn = SCNNode(geometry: t); tn.castsShadow = false; hold.addChildNode(tn)
            if spin != 0 { tn.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat(spin > 0 ? 6.283 : -6.283), z: 0, duration: abs(spin)))) }
        }
        hoop(4.8, 0.28, entry ? 0x7df9ff : 0xfff3b0, spin: 0); hoop(5.6, 0.1, 0xff5fd8, spin: 5); hoop(6.3, 0.07, 0x9a7bff, spin: -8)
        let disc = SCNPlane(width: 9.4, height: 9.4); disc.cornerRadius = 4.7; disc.materials = [swirlMat]      // the tunnel's own vortex (not the Starry Night's)
        let dn = SCNNode(geometry: disc); dn.castsShadow = false; n.addChildNode(dn)
        dn.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -6.283, duration: 2.2)))
    }

    private func beginTunnel(_ r: Realm = .tunnel) {
        realm = r
        NSLog("BR gate %@ laid at %dm", World.name(r), Int(cursorZ))
        let time = r == .tunnel ? World.warpTime : World.realmTime, pace: Float = r == .tunnel ? 1.15 : 1
        let chunks = max(r == .tunnel ? 3 : 4, (World.speed(at: cursorZ) * pace * time / World.warpChunk).rounded())       // long enough to last that long at the pace he will run it
        warpLeft = chunks * World.warpChunk
        warps.append((cursorZ, cursorZ + warpLeft, cursorY, r))
        let way = SCNNode()
        if r == .tunnel { portal(way, at: V3(0, cursorY, cursorZ), entry: true) } else { realmGate(way, at: V3(0, cursorY, cursorZ), realm: r) }
        city.addChildNode(way); sections.append(Sec(node: way, zEnd: cursorZ + 20))
        realmChunk = 0; realmNext = cursorZ + World.warpChunk + 5            // the first stretch inside is clear, to take it all in
        if r == .tunnel { spawnTunnel() } else { spawnRealm() }
    }

    // MARK: Heaven and Hell (see Realms.swift)

    /// Heaven and Hell come up only once he is past `realmFrom` metres (since 2026-10-22 the three words are not asked for any more:
    /// distance alone), when a roll of the dice can bring one of them up instead of the time tunnel. His own world still asks for the
    /// three words (BRUCE, HANDSOME, LEGENDARY - `realmsOpen`, set by Game). Inside for `realmTime` s.
    static var realmFrom: Float = 4000, heavenChance: Float = 0.005, hellChance: Float = 0.005     // 1% a roll for either
    var realmsOpen = false
    static let realmTime: Float = 14
    private var realm = Realm.tunnel, realmChunk = 0, realmNext: Float = 0
    /// Test mode (his request, for trying them out): every run meets Hell at 500 m and Heaven at 1500 m. Debug builds only - the ones
    /// Xcode puts on his phone - so a build for the App Store is unaffected. Set to false to go back to chance alone.
    #if DEBUG
    static var realmTest = false                                            // was on while he tried them out (2026-10-16); off now that they are earned
    #else
    static let realmTest = false
    #endif
    static let testHellAt: Float = 465, testHeavenAt: Float = 1465     // a gate goes where the next roof would start, so these land at about 500 and 1500 m
    private var testHellDone = false, testHeavenDone = false
    /// His own world (Bruce 专属空间): 0.3% a roll, once all three words are spelt - at any distance. Test mode (his request): at 500 m
    /// every run, words or not; Debug builds only.
    static var bruceChance: Float = 0.003
    #if DEBUG
    static var bruceTest = false                                            // was on (at 500 m) while he tried it out, 2026-10-16
    #else
    static let bruceTest = false
    #endif
    static let testBruceAt: Float = 465
    private var testBruceDone = false
    private lazy var cloudMat: SCNMaterial = {
        let m = Art.material(Art.cloudFloor, emission: Art.cloudFloor, glow: 0.12, repeats: true)
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(1, 6, 1); m.emission.contentsTransform = SCNMatrix4MakeScale(1, 6, 1); m.isDoubleSided = true; return m
    }()
    private lazy var cloudSeaMat: SCNMaterial = { let m = Art.material(Art.cloudSea, lighting: .constant, repeats: true); m.diffuse.contentsTransform = SCNMatrix4MakeScale(10, 3, 1); m.isDoubleSided = true; return m }()
    private lazy var puffMat = Art.material(UIColor(hex: 0xf4f6fb), emission: UIColor(hex: 0xb8c4d8), glow: 0.25)
    private lazy var basaltMat: SCNMaterial = {
        let m = Art.material(Art.basalt(lit: false), emission: Art.basalt(lit: true), glow: 1.5, repeats: true)
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(1, 6, 1); m.emission.contentsTransform = SCNMatrix4MakeScale(1, 6, 1); m.isDoubleSided = true; return m
    }()
    private lazy var lavaMat: SCNMaterial = { let m = Art.material(Art.lava, lighting: .constant, repeats: true); m.diffuse.contentsTransform = SCNMatrix4MakeScale(8, 3, 1); m.isDoubleSided = true; return m }()
    private lazy var fireMat: SCNMaterial = { let m = Art.material(Art.flame, lighting: .constant); m.blendMode = .add; m.writesToDepthBuffer = false; m.isDoubleSided = true; return m }()
    private lazy var heavenRay: SCNMaterial = { let m = Art.material(Art.ray(0xfff3c0), lighting: .constant); m.blendMode = .add; m.writesToDepthBuffer = false; m.isDoubleSided = true; return m }()
    private lazy var hellGlow: SCNMaterial = { let m = Art.material(Art.glow(0xff3a10), lighting: .constant); m.blendMode = .add; m.writesToDepthBuffer = false; m.isDoubleSided = true; return m }()
    private lazy var heavenGlow: SCNMaterial = { let m = Art.material(Art.glow(0xfff0b0), lighting: .constant); m.blendMode = .add; m.writesToDepthBuffer = false; m.isDoubleSided = true; return m }()

    private func puff(_ parent: SCNNode, at p: V3, r: Float) {
        let g = SCNSphere(radius: CGFloat(r)); g.segmentCount = 12; g.materials = [puffMat]
        let n = SCNNode(geometry: g); n.simdPosition = p; n.simdScale = V3(1, 0.72, 1); n.castsShadow = false; parent.addChildNode(n)
    }
    /// A tongue of fire standing on `p`, `size` tall, flickering.
    private func flame(_ parent: SCNNode, at p: V3, size: Float) {
        let g = SCNPlane(width: CGFloat(size * 0.55), height: CGFloat(size)); g.materials = [fireMat]
        let n = SCNNode(geometry: g); n.simdPosition = p + V3(0, size / 2, 0); n.castsShadow = false
        let c = SCNBillboardConstraint(); c.freeAxes = .Y; n.constraints = [c]
        n.runAction(.repeatForever(.sequence([.scale(to: 1.12, duration: Double(Dice.float(0.07, 0.11))), .scale(to: 0.9, duration: Double(Dice.float(0.08, 0.13)))])))
        parent.addChildNode(n)
    }
    private func spike(_ parent: SCNNode, at p: V3, h: Float, r: Float) {
        let g = SCNCone(topRadius: 0, bottomRadius: CGFloat(r), height: CGFloat(h)); g.radialSegmentCount = 7; g.materials = [mat(0x161010)]
        let n = SCNNode(geometry: g); n.simdPosition = p + V3(0, h / 2, 0); n.castsShadow = false; parent.addChildNode(n)
    }

    /// The way in (and at the far end the way out). Heaven: white marble pillars, a golden ring, a glow of gold and a shaft of light,
    /// clouds at its feet. Hell: black spikes of rock and a ring of fire with a red glow inside it.
    static func name(_ r: Realm) -> String { switch r { case .tunnel: return "tunnel"; case .heaven: return "heaven"; case .hell: return "hell"; case .bruce: return "bruce" } }
    private func realmGate(_ sec: SCNNode, at p: V3, realm: Realm) {
        let n = SCNNode(); n.simdPosition = p; sec.addChildNode(n)
        let half = World.width / 2
        if realm == .bruce { bruceGate(n); return }
        let heaven = realm == .heaven
        let ring = SCNTorus(ringRadius: 4.8, pipeRadius: heaven ? 0.26 : 0.32); ring.ringSegmentCount = 40; ring.pipeSegmentCount = 8
        ring.materials = [heaven ? mat(0xffc61a) : lit(0xff4a10, 2.6)]
        let rn = SCNNode(geometry: ring); rn.simdPosition = V3(0, 3.5, 0); rn.simdEulerAngles = V3(.pi / 2, 0, 0); rn.castsShadow = false; n.addChildNode(rn)
        let disc = SCNPlane(width: 9.6, height: 9.6); disc.materials = [heaven ? heavenGlow : hellGlow]; disc.firstMaterial?.transparency = heaven ? 0.55 : 1
        let dn = SCNNode(geometry: disc); dn.simdPosition = V3(0, 3.5, 0); dn.castsShadow = false; n.addChildNode(dn)
        if heaven {
            for s in [-1, 1] as [Float] {
                tube(n, r: 0.42, h: 7, at: V3(s * (half + 0.7), 3.5, 0), mat(0xf4f1ea))
                box(n, w: 1.2, h: 0.4, l: 1.2, at: V3(s * (half + 0.7), 7.1, 0), mat(0xffc61a)); box(n, w: 1.2, h: 0.4, l: 1.2, at: V3(s * (half + 0.7), 0.2, 0), mat(0xffc61a))
                for k in 0..<3 { puff(n, at: V3(s * (half + 0.2 + Float(k) * 0.7), 0.1, Float(k) * 0.6 - 0.6), r: 1.0) }
            }
            let beam = SCNPlane(width: 10, height: 44); beam.materials = [heavenRay]
            let bn = SCNNode(geometry: beam); bn.simdPosition = V3(0, 22, 0); bn.castsShadow = false
            let c = SCNBillboardConstraint(); c.freeAxes = .Y; bn.constraints = [c]; n.addChildNode(bn)
        } else {
            for s in [-1, 1] as [Float] {
                spike(n, at: V3(s * (half + 0.9), -1, 0), h: 9, r: 1.0); spike(n, at: V3(s * (half + 2.2), -1, 0.8), h: 6, r: 0.8)
            }
            for k in 0..<10 { let a = Float(k) / 10 * 2 * .pi; flame(n, at: V3(cos(a) * 4.8, 3.5 + sin(a) * 4.8 - 0.4, 0), size: 1.5) }
            rn.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 4)))
        }
    }

    /// A stretch of Heaven or Hell: its road, what is on either side of it, its own obstacles (none on the first or last stretch), coins.
    private func spawnRealm() {
        let sec = SCNNode(), z0 = cursorZ, len = World.warpChunk, y = cursorY, half = World.width / 2, heaven = realm == .heaven, bruce = realm == .bruce
        roofs.append(Roof(z0: z0, z1: z0 + len, y: y, xMin: -half, xMax: half))
        decal(sec, w: World.width, l: len, at: V3(0, y, z0 + len / 2), bruce ? carpetMat : heaven ? cloudMat : basaltMat)
        if bruce { bruceSides(sec, z0: z0, len: len, y: y) }
        else if heaven {
            decal(sec, w: 180, l: len, at: V3(0, y - 7, z0 + len / 2), cloudSeaMat)             // the sea of cloud far below
            for zc in stride(from: z0 + 2, to: z0 + len, by: 4.7) { for s in [-1, 1] as [Float] { puff(sec, at: V3(s * (half + 0.3), y - 0.3, zc), r: Dice.float(0.75, 1.05)) } }      // banks of cloud for kerbs
            for zc in stride(from: z0 + 4.7, to: z0 + len, by: 18.8) { for s in [-1, 1] as [Float] {   // marble columns, capped in gold
                tube(sec, r: 0.26, h: 3.4, at: V3(s * (half + 1.5), y + 1.4, zc), mat(0xf4f1ea))
                box(sec, w: 0.7, h: 0.22, l: 0.7, at: V3(s * (half + 1.5), y + 3.2, zc), mat(0xffc61a))
            } }
            let t = SCNTorus(ringRadius: 1.4, pipeRadius: 0.1); t.ringSegmentCount = 28; t.pipeSegmentCount = 6; t.materials = [lit(0xffd23f, 1.8)]
            let hn = SCNNode(geometry: t); hn.simdPosition = V3(Dice.float(-4, 4), y + 7.5, z0 + len / 2); hn.simdEulerAngles = V3(0.35, 0, 0); hn.castsShadow = false; sec.addChildNode(hn)
            hn.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 5)))
        } else {
            decal(sec, w: 140, l: len, at: V3(0, y - 3, z0 + len / 2), lavaMat)                    // the lake of lava under the causeway
            for s in [-1, 1] as [Float] { box(sec, w: 0.5, h: 3.2, l: len, at: V3(s * (half + 0.25), y - 1.55, z0 + len / 2), mat(0x1c1616), shadow: false) }
            for zc in stride(from: z0 + 3, to: z0 + len, by: 9.4) { for s in [-1, 1] as [Float] {    // spikes of black rock standing up out of the lava
                spike(sec, at: V3(s * Dice.float(half + 2.5, half + 9), y - 3, zc + Dice.float(-2, 2)), h: Dice.float(2.5, 6), r: Dice.float(0.5, 1.0))
            } }
            for zc in stride(from: z0 + 9.4, to: z0 + len, by: 18.8) { for s in [-1, 1] as [Float] {  // torches along the causeway
                box(sec, w: 0.18, h: 1.4, l: 0.18, at: V3(s * (half + 0.45), y + 0.7, zc), mat(0x2a1a14)); flame(sec, at: V3(s * (half + 0.45), y + 1.35, zc), size: 1.1)
            } }
        }
        warpLeft -= len
        let last = warpLeft < 1
        if !last {
            while realmNext < z0 + len - 4 {
                let v = World.speed(at: realmNext)
                if bruce { bruceThing(sec, z: realmNext, y: y, v: v) } else if heaven { heavenThing(sec, z: realmNext, y: y, v: v) } else { hellThing(sec, z: realmNext, y: y, v: v) }
                realmNext += v * 0.75 + 8
            }
        }
        if realmChunk == 0 || last { for i in 0..<Int(len / 2.35) { for l in (bruce ? World.lanes : [freeLane]) { orb(sec, V3(World.x(l), y + 0.9, z0 + 1.2 + Float(i) * 2.35)) } } }      // his world rains coins
        realmChunk += 1
        if last {                                                           // the far end: the gate back out to the roofs
            warpLeft = 0; afterWarp = true; warpCheck = z0 + len + World.warpRest; realmChunk = 0
            realmGate(sec, at: V3(0, y, z0 + len), realm: realm)
        }
        cursorZ = z0 + len
        tunnel.addChildNode(sec); sections.append(Sec(node: sec, zEnd: cursorZ))
    }

    /// One of Heaven's five, with coins where the way through is.
    private func heavenThing(_ sec: SCNNode, z: Float, y: Float, v: Float) {
        let all = World.lanes
        switch Dice.int(0...4) {
        case 0:                                                             // clouds to jump, in a lane or two
            let lanes = Array(Dice.shuffled(all).prefix(Dice.int(1...2)))
            for l in lanes { cloudBank(sec, lane: l, z: z, y: y); orbArc(sec, lane: l, z: z, v: v, y: y, rise: 1.3, span: 0.3) }
            if let open = all.first(where: { !lanes.contains($0) }) { freeLane = open }
        case 1:                                                             // golden harps in two lanes: take the third
            let open = anyLane()
            for l in all where l != open { harp(sec, lane: l, z: z, y: y) }
            orbOpen(sec, lane: open, z: z - 3, n: 4, y: y + 0.9); freeLane = open
        case 2: cupid(sec, z: z, y: y); orbLine(sec, lane: anyLane(), z: z - 3.4, n: 5, y: y + 0.55)
        case 3:
            let lane = anyLane(), o = Dice.pick(all.filter { $0 != lane })
            halo(sec, lane: lane, z: z + 6, y: y, v: v); orbLine(sec, lane: o, z: z - 2, n: 5, y: y + 0.9); freeLane = o
        default: pearlyBar(sec, z: z, y: y); orbLine(sec, lane: anyLane(), z: z - 3.4, n: 5, y: y + 0.55)
        }
    }
    /// One of Hell's five, with coins where the way through is.
    private func hellThing(_ sec: SCNNode, z: Float, y: Float, v: Float) {
        let all = World.lanes
        switch Dice.int(0...4) {
        case 0:                                                             // fire geysers in a lane or two, out of step
            let lanes = Array(Dice.shuffled(all).prefix(Dice.int(1...2))), ph = Dice.float(0, 2.2)
            for (i, l) in lanes.enumerated() { geyser(sec, lane: l, z: z, y: y, phase: ph + Float(i) * 1.1) }
            if let open = all.first(where: { !lanes.contains($0) }) { orbOpen(sec, lane: open, z: z - 3, n: 4, y: y + 0.9); freeLane = open }
        case 1:                                                             // pools of lava to jump
            let lanes = Array(Dice.shuffled(all).prefix(Dice.int(1...2)))
            for l in lanes { lavaPool(sec, lane: l, z: z, y: y); orbArc(sec, lane: l, z: z, v: v, y: y, rise: 1.2, span: 0.3) }
            if let open = all.first(where: { !lanes.contains($0) }) { freeLane = open }
        case 2:
            let lane = anyLane(), o = Dice.pick(all.filter { $0 != lane })
            skull(sec, lane: lane, z: z + 6, y: y, v: v); orbLine(sec, lane: o, z: z - 2, n: 5, y: y + 0.9); freeLane = o
        case 3: pitchfork(sec, z: z, y: y); orbLine(sec, lane: anyLane(), z: z - 3.4, n: 5, y: y + 0.55)
        default: pendulum(sec, z: z, y: y); orbLine(sec, lane: anyLane(), z: z - 6.5, n: 3, y: y + 0.9)
        }
    }

    /// Everything Heaven, Hell and his own world are dressed in, to hand to the renderer ahead of time.
    func realmMaterials() -> [SCNMaterial] {
        [cloudMat, cloudSeaMat, puffMat, basaltMat, lavaMat, fireMat, heavenRay, hellGlow, heavenGlow, laserGlow, carpetMat, faceDiscMat, goldFaceMat, bannerMat, flashMat] + neonMats
            + [0xffc61a, 0xf4f1ea, 0xa80f1c, 0x1c1616, 0x2a1a14, 0x161010, 0xffd2b8, 0xe8dcc0, 0x4a0c0a, 0x8a8f9c, 0x14161e, 0x2a2f42, 0xfdf8f0].map { mat($0) }
            + [lit(0xffd23f, 1.8), lit(0xff4a10, 2.6), lit(0xff5a10, 2), lit(0xff3a10, 1.6), lit(0xfff3b0, 1.4), lit(0xff6fae, 1.6), lit(0xffd23f, 2), lit(0xff3a10, 2.2), lit(0xff3a10, 1.5)]
    }

    // MARK: Bruce's own world

    private lazy var carpetMat: SCNMaterial = {
        let m = Art.material(Art.redCarpet, repeats: true); m.diffuse.contentsTransform = SCNMatrix4MakeScale(1, 6, 1); m.isDoubleSided = true; return m
    }()
    private lazy var faceDiscMat: SCNMaterial = { let m = Art.material(Art.faceDisc, lighting: .constant, emission: Art.faceDisc, glow: 0.35); m.isDoubleSided = true; return m }()
    private lazy var goldFaceMat: SCNMaterial = { let m = Art.material(Art.goldFace, lighting: .physicallyBased); m.metalness.contents = 0.85; m.roughness.contents = 0.3; m.isDoubleSided = true; return m }()
    private lazy var neonMats: [SCNMaterial] = [("BRUCE", 0xff4fb0), ("NO.1", 0x7df9ff), ("LEGEND", 0xffd23f)].map { t in
        let img = Art.neon(t.0, UInt32(t.1)); let m = Art.material(img, lighting: .constant, emission: img, glow: 1.4); m.isDoubleSided = true; m.writesToDepthBuffer = false; return m
    }
    private lazy var bannerMat: SCNMaterial = { let m = Art.material(Art.fanBanner, lighting: .constant); m.isDoubleSided = true; return m }()
    private lazy var flashMat: SCNMaterial = { let m = Art.material(Art.glow(0xffffff), lighting: .constant); m.blendMode = .add; m.writesToDepthBuffer = false; m.isDoubleSided = true; return m }()

    /// His gate: a great gold ring with his face in it, BRUCE in neon on top, a red carpet leading in and gold rope posts either side.
    private func bruceGate(_ n: SCNNode) {
        let half = World.width / 2
        let ring = SCNTorus(ringRadius: 4.8, pipeRadius: 0.32); ring.ringSegmentCount = 40; ring.pipeSegmentCount = 8; ring.materials = [mat(0xffc61a)]
        let rn = SCNNode(geometry: ring); rn.simdPosition = V3(0, 3.5, 0); rn.simdEulerAngles = V3(.pi / 2, 0, 0); rn.castsShadow = false; n.addChildNode(rn)
        let face = SCNPlane(width: 3.4, height: 3.4); face.materials = [faceDiscMat]
        let fn = SCNNode(geometry: face); fn.simdPosition = V3(0, 6.4, 0.1); fn.simdEulerAngles = V3(0, .pi, 0); fn.castsShadow = false; n.addChildNode(fn)
        let glowDisc = SCNPlane(width: 9.6, height: 9.6); glowDisc.materials = [flashMat]; glowDisc.firstMaterial?.transparency = 0.35
        let gn = SCNNode(geometry: glowDisc); gn.simdPosition = V3(0, 3.5, 0); gn.castsShadow = false; n.addChildNode(gn)
        let sign = SCNPlane(width: 5.6, height: 1.4); sign.materials = [neonMats[0]]
        let sn = SCNNode(geometry: sign); sn.simdPosition = V3(0, 9.3, 0); sn.simdEulerAngles = V3(0, .pi, 0); sn.castsShadow = false; n.addChildNode(sn)
        for s in [-1, 1] as [Float] {
            tube(n, r: 0.4, h: 8.2, at: V3(s * (half + 0.7), 4.1, 0), mat(0xffc61a))
            for k in 0..<4 { let z = -2 - Float(k) * 2.2; tube(n, r: 0.07, h: 1.0, at: V3(s * (half - 0.2), 0.5, z), mat(0xffc61a)); ballGold(n, at: V3(s * (half - 0.2), 1.05, z)) }
        }
        fn.runAction(.repeatForever(.sequence([.scale(to: 1.06, duration: 0.5), .scale(to: 1.0, duration: 0.5)])))
    }
    private func ballGold(_ parent: SCNNode, at p: V3) {
        let g = SCNSphere(radius: 0.11); g.segmentCount = 10; g.materials = [mat(0xffc61a)]
        let b = SCNNode(geometry: g); b.simdPosition = p; parent.addChildNode(b)
    }
    /// Either side of the carpet: gold posts and red velvet rope, his photos on easels, neon signs.
    private func bruceSides(_ sec: SCNNode, z0: Float, len: Float, y: Float) {
        let half = World.width / 2
        for s in [-1, 1] as [Float] {
            for zc in stride(from: z0 + 2, to: z0 + len, by: 4.7) { tube(sec, r: 0.06, h: 1.0, at: V3(s * (half + 0.3), y + 0.5, zc), mat(0xffc61a)); ballGold(sec, at: V3(s * (half + 0.3), y + 1.05, zc)) }
            box(sec, w: 0.08, h: 0.08, l: len, at: V3(s * (half + 0.3), y + 0.85, z0 + len / 2), mat(0xa80f1c), shadow: false)      // the velvet rope
            for zc in stride(from: z0 + 9.4, to: z0 + len, by: 18.8) {          // his photos, the hall of fame
                box(sec, w: 0.1, h: 2.2, l: 0.1, at: V3(s * (half + 2.2), y + 1.1, zc), mat(0x2a1a14))
                photo(sec, size: 2.4, at: V3(s * (half + 2.2), y + 2.6, zc), yaw: .pi + s * 0.5)
            }
        }
        let side: Float = Int(z0 / len) % 2 == 0 ? -1 : 1                       // a neon sign, one side then the other
        let sign = SCNPlane(width: 5, height: 1.25); sign.materials = [neonMats[Int(abs(z0 / len)) % neonMats.count]]
        let sn = SCNNode(geometry: sign); sn.simdPosition = V3(side * (half + 4.5), y + 5.5, z0 + len / 2); sn.simdEulerAngles = V3(0, .pi + side * 0.6, 0); sn.castsShadow = false; sec.addChildNode(sn)
    }
    /// One of his world's five, with coins where the way through is.
    private func bruceThing(_ sec: SCNNode, z: Float, y: Float, v: Float) {
        let all = World.lanes
        switch Dice.int(0...4) {
        case 0:                                                             // his golden statues in two lanes: take the third
            let open = anyLane()
            for l in all where l != open { statue(sec, lane: l, z: z, y: y) }
            orbOpen(sec, lane: open, z: z - 3, n: 4, y: y + 0.9); freeLane = open
        case 1:                                                             // paparazzi over a lane or two, flashing in turn
            let lanes = Array(Dice.shuffled(all).prefix(Dice.int(1...2))), ph = Dice.float(0, 1.8)
            for (i, l) in lanes.enumerated() { paparazzi(sec, lane: l, z: z, y: y, phase: ph + Float(i) * 0.9) }
            if let open = all.first(where: { !lanes.contains($0) }) { orbOpen(sec, lane: open, z: z - 3, n: 4, y: y + 0.9); freeLane = open }
        case 2:
            let lane = anyLane(), o = Dice.pick(all.filter { $0 != lane })
            giantCoin(sec, lane: lane, z: z + 6, y: y, v: v); orbLine(sec, lane: o, z: z - 2, n: 5, y: y + 0.9); freeLane = o
        case 3:                                                             // the VIP rope: jump it
            let lanes = Array(Dice.shuffled(all).prefix(Dice.int(2...3)))
            for l in lanes { vipRope(sec, lane: l, z: z, y: y); orbArc(sec, lane: l, z: z, v: v, y: y, rise: 1.2, span: 0.3) }
            if let open = all.first(where: { !lanes.contains($0) }) { freeLane = open }
        default: banner(sec, z: z, y: y); orbLine(sec, lane: anyLane(), z: z - 3.4, n: 5, y: y + 0.55)
        }
    }
    /// A golden statue of himself on a marble plinth: go round.
    private func statue(_ sec: SCNNode, lane: Int, z: Float, y: Float) {
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y, z); sec.addChildNode(n)
        box(n, w: 1.2, h: 0.8, l: 1.0, at: V3(0, 0.4, 0), mat(0xf4f1ea)); box(n, w: 1.3, h: 0.1, l: 1.1, at: V3(0, 0.85, 0), mat(0xffc61a))
        box(n, w: 1.0, h: 0.4, l: 0.5, at: V3(0, 1.1, 0), mat(0xffc61a), chamfer: 0.12)                                      // the shoulders
        let head = SCNSphere(radius: 0.36); head.segmentCount = 16; head.materials = [mat(0xffc61a)]
        let hn = SCNNode(geometry: head); hn.simdPosition = V3(0, 1.62, 0); n.addChildNode(hn)
        let face = SCNPlane(width: 0.66, height: 0.66); face.materials = [goldFaceMat]
        let fn = SCNNode(geometry: face); fn.simdPosition = V3(0, 1.62, -0.37); fn.simdEulerAngles = V3(0, .pi, 0); fn.castsShadow = false; n.addChildNode(fn)
        let o = Obstacle(.wall, x: x, halfW: 0.7, z0: z - 0.55, z1: z + 0.55, y0: y, y1: y + 2.0); o.node = n; o.why = "Bumped into his own golden statue"
        obstacles.append(o)
    }
    /// A paparazzo's camera on a boom over the lane, firing its flash on and off: run through between flashes, or take another lane.
    private func paparazzi(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane)
        box(sec, w: 0.08, h: 0.08, l: 1.6, at: V3(x, y + 3.4, z - 0.4), mat(0x2a2f42), shadow: false)
        box(sec, w: 0.5, h: 0.35, l: 0.4, at: V3(x, y + 3.15, z), mat(0x14161e)); tube(sec, r: 0.13, h: 0.3, at: V3(x, y + 3.15, z - 0.3), mat(0x2a2f42)).simdEulerAngles = V3(.pi / 2, 0, 0)
        let flash = SCNNode(); flash.simdPosition = V3(x, y, z); sec.addChildNode(flash)
        let cone = SCNCone(topRadius: 0.2, bottomRadius: 1.0, height: 3.0); cone.radialSegmentCount = 16; cone.materials = [flashMat]
        let cn = SCNNode(geometry: cone); cn.simdPosition = V3(0, 1.5, 0); cn.castsShadow = false; flash.addChildNode(cn)
        let pool = SCNPlane(width: 2.4, height: 2.4); pool.materials = [flashMat]
        let pn = SCNNode(geometry: pool); pn.simdPosition = V3(0, 0.03, 0); pn.simdEulerAngles = V3(-.pi / 2, 0, 0); pn.castsShadow = false; flash.addChildNode(pn)
        let o = Obstacle(.wall, x: x, halfW: 0.75, z0: z - 0.5, z1: z + 0.5, y0: y, y1: y + 3.0)
        o.node = flash; o.motion = .timed(period: 1.8, on: 0.8, phase: phase); o.why = "Blinded by the paparazzi"
        obstacles.append(o)
    }
    /// A giant gold coin with his face on it, bowling down a lane at him and turning as it comes: step aside.
    private func giantCoin(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y, z); sec.addChildNode(n)
        let spin = SCNNode(); spin.simdPosition = V3(0, 0.82, 0); n.addChildNode(spin)
        let c = SCNCylinder(radius: 0.8, height: 0.16); c.radialSegmentCount = 28
        let face = Art.material(Art.coin, lighting: .constant, emission: Art.coin, glow: 0.2)
        c.materials = [mat(0xffc61a), face, face]
        let cn = SCNNode(geometry: c); cn.simdEulerAngles = V3(.pi / 2, 0, 0); spin.addChildNode(cn)
        spin.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 1.2)))
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.8, z0: z - 0.3, z1: z + 0.3, y0: y, y1: y + 1.65)
        o.node = n; o.motion = .roll(speed: 9, from: v * 1.8 + 10); o.closing = 9; o.why = "Flattened by his own giant coin"
        obstacles.append(o)
    }
    /// Gold posts and a red velvet rope across a lane: only VIPs get through - jump it.
    private func vipRope(_ sec: SCNNode, lane: Int, z: Float, y: Float) {
        let x = World.x(lane)
        for s in [-1, 1] as [Float] { tube(sec, r: 0.06, h: 0.9, at: V3(x + s * 0.85, y + 0.45, z), mat(0xffc61a)); ballGold(sec, at: V3(x + s * 0.85, y + 0.95, z)) }
        tube(sec, r: 0.05, h: 1.7, at: V3(x, y + 0.7, z), mat(0xa80f1c), sideways: true)
        let o = Obstacle(.low, x: x, halfW: 0.9, z0: z - 0.15, z1: z + 0.15, y0: y, y1: y + 0.75); o.why = "Tripped over the VIP rope"
        obstacles.append(o)
    }
    /// His fans' banner, strung right across at head height: slide under it.
    private func banner(_ sec: SCNNode, z: Float, y: Float) {
        let half = World.width / 2
        for s in [-1, 1] as [Float] { tube(sec, r: 0.07, h: 2.2, at: V3(s * (half + 0.2), y + 1.1, z), mat(0xffc61a)) }
        let b = SCNPlane(width: CGFloat(World.width + 0.4), height: 0.62); b.materials = [bannerMat]
        let bn = SCNNode(geometry: b); bn.simdPosition = V3(0, y + 1.6, z); bn.simdEulerAngles = V3(0, .pi, 0); bn.castsShadow = false; sec.addChildNode(bn)
        let o = Obstacle(.bar, x: 0, halfW: 8, z0: z - 0.2, z1: z + 0.2, y0: y + 1.22, y1: y + 1.62); o.why = "Clotheslined by a fan banner"
        obstacles.append(o)
    }

    // Heaven's obstacles
    /// A bank of cloud in his lane: jump it.
    private func cloudBank(_ sec: SCNNode, lane: Int, z: Float, y: Float) {
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y, z); sec.addChildNode(n)
        for (dx, dy, r) in [(-0.45, 0.32, 0.5), (0.42, 0.32, 0.5), (0, 0.55, 0.6), (0, 0.28, 0.58)] as [(Float, Float, Float)] { puff(n, at: V3(dx, dy, 0), r: r) }
        let o = Obstacle(.low, x: x, halfW: 0.85, z0: z - 0.6, z1: z + 0.6, y0: y, y1: y + 0.9); o.node = n; o.why = "Lost in a cloud"
        obstacles.append(o)
    }
    /// A golden harp as tall as he is, its strings shining: go round.
    private func harp(_ sec: SCNNode, lane: Int, z: Float, y: Float) {
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y, z); sec.addChildNode(n)
        let gold = mat(0xffc61a)
        box(n, w: 1.3, h: 0.2, l: 0.3, at: V3(0, 0.1, 0), gold); box(n, w: 0.14, h: 2.3, l: 0.14, at: V3(-0.58, 1.2, 0), gold)
        let neck = SCNTorus(ringRadius: 0.62, pipeRadius: 0.07); neck.ringSegmentCount = 20; neck.pipeSegmentCount = 6; neck.materials = [gold]
        let nn = SCNNode(geometry: neck); nn.simdPosition = V3(0, 2.2, 0); nn.simdEulerAngles = V3(.pi / 2, 0, 0); nn.simdScale = V3(1, 1, 0.45); n.addChildNode(nn)
        for k in 0..<6 { let dx = -0.4 + Float(k) * 0.16; box(n, w: 0.02, h: 1.75 + Float(k) * 0.05, l: 0.02, at: V3(dx, 1.15, 0), lit(0xfff3b0, 1.4), shadow: false) }
        let o = Obstacle(.wall, x: x, halfW: 0.75, z0: z - 0.2, z1: z + 0.2, y0: y, y1: y + 2.4); o.node = n; o.why = "Tangled in a golden harp"
        obstacles.append(o)
    }
    /// Cupid, flying back and forth across the road at head height with his bow drawn: slide under or dodge.
    private func cupid(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(); sec.addChildNode(n)
        let body = SCNSphere(radius: 0.28); body.segmentCount = 14; body.materials = [mat(0xffd2b8)]; n.addChildNode(SCNNode(geometry: body))
        let head = SCNSphere(radius: 0.2); head.segmentCount = 14; head.materials = [mat(0xffd2b8)]
        let hd = SCNNode(geometry: head); hd.simdPosition = V3(0, 0.4, 0); n.addChildNode(hd)
        let ring = SCNTorus(ringRadius: 0.17, pipeRadius: 0.03); ring.materials = [lit(0xffd23f, 2)]
        let rg = SCNNode(geometry: ring); rg.simdPosition = V3(0, 0.68, 0); n.addChildNode(rg)
        for s in [-1, 1] as [Float] {                                       // wings, flapping
            let wing = SCNNode(); wing.simdPosition = V3(s * 0.2, 0.15, 0.1); n.addChildNode(wing)
            box(wing, w: 0.55, h: 0.05, l: 0.32, at: V3(s * 0.28, 0, 0), puffMat, shadow: false)
            wing.runAction(.repeatForever(.sequence([.rotateTo(x: 0, y: 0, z: CGFloat(s * 0.6), duration: 0.12), .rotateTo(x: 0, y: 0, z: CGFloat(-s * 0.2), duration: 0.12)])))
        }
        box(n, w: 0.05, h: 0.6, l: 0.05, at: V3(0.32, 0.05, -0.2), mat(0xffc61a), shadow: false)       // the bow
        box(n, w: 0.03, h: 0.03, l: 0.7, at: V3(0.3, 0.05, -0.35), lit(0xff6fae, 1.6), shadow: false)   // and the arrow, pointed at him
        let o = Obstacle(.drone, x: 0, halfW: 1.0, z0: z - 0.5, z1: z + 0.5, y0: y + 1.2, y1: y + 1.95)
        o.node = n; o.motion = .sweep(amp: abs(World.x(World.maxLane)), rate: Dice.float(0.9, 1.4), phase: Dice.float(0, 6.28)); o.why = "Shot by Cupid's arrow"
        obstacles.append(o)
    }
    /// A giant halo that has come loose, rolling down a lane at him: jump it or step aside.
    private func halo(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y + 0.55, z); sec.addChildNode(n)
        let t = SCNTorus(ringRadius: 0.5, pipeRadius: 0.09); t.ringSegmentCount = 24; t.pipeSegmentCount = 8; t.materials = [lit(0xffd23f, 1.9)]
        let tn = SCNNode(geometry: t); tn.simdEulerAngles = V3(0, 0, .pi / 2); tn.castsShadow = false; n.addChildNode(tn)
        let o = Obstacle(.low, x: World.x(lane), halfW: 0.6, z0: z - 0.5, z1: z + 0.5, y0: y, y1: y + 1.0)
        o.node = n; o.motion = .roll(speed: 9, from: v * 1.7 + 10); o.closing = 9; o.why = "Run over by a runaway halo"
        obstacles.append(o)
    }
    /// A bar of gold strung with pearls across the road at head height: slide under it.
    private func pearlyBar(_ sec: SCNNode, z: Float, y: Float) {
        let half = World.width / 2
        for s in [-1, 1] as [Float] { tube(sec, r: 0.16, h: 1.9, at: V3(s * (half + 0.2), y + 0.95, z), mat(0xf4f1ea)) }
        tube(sec, r: 0.1, h: World.width + 0.6, at: V3(0, y + 1.42, z), mat(0xffc61a), sideways: true)
        for k in 0..<11 { let s = SCNSphere(radius: 0.13); s.segmentCount = 10; s.materials = [mat(0xfdf8f0)]; let pn = SCNNode(geometry: s); pn.simdPosition = V3(-half + Float(k) * World.width / 10, y + 1.42, z); sec.addChildNode(pn) }
        let o = Obstacle(.bar, x: 0, halfW: 8, z0: z - 0.2, z1: z + 0.2, y0: y + 1.22, y1: y + 1.62); o.why = "Clotheslined by the pearly gates"
        obstacles.append(o)
    }

    // Hell's obstacles
    /// A vent in the causeway that spouts fire on and off: run through while it is quiet, or take another lane.
    private func geyser(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane)
        tube(sec, r: 0.62, h: 0.16, at: V3(x, y + 0.08, z), mat(0x1c1616)); tube(sec, r: 0.44, h: 0.18, at: V3(x, y + 0.1, z), lit(0xff5a10, 2))
        let jet = SCNNode(); jet.simdPosition = V3(x, y + 0.15, z); sec.addChildNode(jet)
        flame(jet, at: V3(0, 0, 0), size: 3.2); flame(jet, at: V3(0.15, 0, 0.1), size: 2.4)
        let o = Obstacle(.wall, x: x, halfW: 0.7, z0: z - 0.5, z1: z + 0.5, y0: y, y1: y + 3.0)
        o.node = jet; o.motion = .timed(period: 2.2, on: 1.1, phase: phase); o.why = "Roasted by a fire geyser"
        obstacles.append(o)
    }
    /// A pool of lava across his lane, too long to step over: jump the length of it, or go round.
    private func lavaPool(_ sec: SCNNode, lane: Int, z: Float, y: Float) {
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y, z); sec.addChildNode(n)
        box(n, w: 1.95, h: 0.08, l: 3.5, at: V3(0, 0.04, 0), mat(0x1c1616), shadow: false)
        box(n, w: 1.6, h: 0.05, l: 3.1, at: V3(0, 0.08, 0), lavaMat, shadow: false)
        flame(n, at: V3(-0.4, 0.05, -0.8), size: 0.7); flame(n, at: V3(0.45, 0.05, 0.7), size: 0.6)
        let o = Obstacle(.low, x: x, halfW: 0.95, z0: z - 1.75, z1: z + 1.75, y0: y, y1: y + 0.25); o.node = n; o.why = "Stepped in lava"
        obstacles.append(o)
    }
    /// A skull on fire, flying low down a lane at him: jump it or step aside.
    private func skull(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y + 0.5, z); sec.addChildNode(n)
        let s = SCNSphere(radius: 0.45); s.segmentCount = 16; s.materials = [mat(0xe8dcc0)]
        let sn = SCNNode(geometry: s); sn.simdScale = V3(1, 1.05, 1.1); n.addChildNode(sn)
        for dx in [-0.16, 0.16] as [Float] { let e = SCNSphere(radius: 0.12); e.materials = [lit(0xff3a10, 2.2)]; let en = SCNNode(geometry: e); en.simdPosition = V3(dx, 0.06, -0.4); n.addChildNode(en) }
        box(n, w: 0.36, h: 0.12, l: 0.1, at: V3(0, -0.25, -0.42), mat(0x241414), shadow: false)        // the teeth
        flame(n, at: V3(0, 0.1, 0.25), size: 1.5)
        let o = Obstacle(.low, x: World.x(lane), halfW: 0.55, z0: z - 0.5, z1: z + 0.5, y0: y, y1: y + 1.0)
        o.node = n; o.spins = false; o.motion = .roll(speed: 10, from: v * 1.7 + 10); o.closing = 10; o.why = "Run over by a flaming skull"
        obstacles.append(o)
    }
    /// The devil's pitchfork, laid across the road at head height: slide under it.
    private func pitchfork(_ sec: SCNNode, z: Float, y: Float) {
        let half = World.width / 2
        tube(sec, r: 0.08, h: World.width + 0.4, at: V3(0, y + 1.42, z), mat(0x4a0c0a), sideways: true)
        let head = SCNNode(); head.simdPosition = V3(half + 0.4, y + 1.42, z); sec.addChildNode(head)
        box(head, w: 0.08, h: 0.7, l: 0.08, at: V3(0, 0, 0), mat(0x4a0c0a))
        for dy in [-0.3, 0, 0.3] as [Float] { box(head, w: 0.7, h: 0.07, l: 0.07, at: V3(0.35, dy, 0), mat(0x4a0c0a)); box(head, w: 0.16, h: 0.12, l: 0.12, at: V3(0.72, dy, 0), lit(0xff3a10, 1.6)) }
        for s in [-1, 1] as [Float] { spike(sec, at: V3(s * (half + 0.4), y, z), h: 1.6, r: 0.25) }
        let o = Obstacle(.bar, x: 0, halfW: 8, z0: z - 0.2, z1: z + 0.2, y0: y + 1.22, y1: y + 1.62); o.why = "Forked by the devil's pitchfork"
        obstacles.append(o)
    }
    /// A pendulum blade swinging right across the road: time it.
    private func pendulum(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(); sec.addChildNode(n)
        box(n, w: 1.6, h: 0.9, l: 0.08, at: V3(0, 0, 0), mat(0x8a8f9c), chamfer: 0.04); box(n, w: 1.66, h: 0.08, l: 0.1, at: V3(0, -0.45, 0), lit(0xff3a10, 1.5), shadow: false)
        tube(n, r: 0.05, h: 7, at: V3(0, 4.3, 0), mat(0x2a1a14))
        box(sec, w: World.width + 2, h: 0.3, l: 0.3, at: V3(0, y + 8.9, z), mat(0x2a1a14), shadow: false)
        let o = Obstacle(.wall, x: 0, halfW: 0.82, z0: z - 0.6, z1: z + 0.6, y0: y + 0.25, y1: y + 2.2)
        o.node = n; o.turns = false; o.motion = .sweep(amp: World.lane, rate: Dice.float(1.0, 1.5), phase: Dice.float(0, 6.28)); o.why = "Chopped by a pendulum blade"
        n.simdPosition = V3(0, y + 1.22, z); obstacles.append(o)
    }

    /// A stretch of tunnel: a track of light, rings rushing past, his photos and a few clocks adrift in it - and coins everywhere.
    private func spawnTunnel() {
        let sec = SCNNode(), z0 = cursorZ, len = World.warpChunk, y = cursorY, half = World.width / 2
        roofs.append(Roof(z0: z0, z1: z0 + len, y: y, xMin: -half, xMax: half))
        decal(sec, w: World.width, l: len, at: V3(0, y, z0 + len / 2), trackMat)
        for s in [-1, 1] as [Float] { box(sec, w: 0.16, h: 0.16, l: len, at: V3(s * half, y + 0.04, z0 + len / 2), lit(0xff5fd8, 2), shadow: false) }
        let hues: [UInt32] = [0x7df9ff, 0xff5fd8, 0x9a7bff, 0xffd23f]
        var z = z0 + 4.7, k = Int(z0 / 9.4)
        while z < z0 + len {                                                // six-sided rings, turning, a new colour each time
            let t = SCNTorus(ringRadius: 7.4, pipeRadius: 0.13); t.ringSegmentCount = 6; t.pipeSegmentCount = 6; t.materials = [lit(hues[abs(k) % hues.count], 2.2)]
            let hold = SCNNode(); hold.simdPosition = V3(0, y + 2.4, z); hold.simdEulerAngles = V3(.pi / 2, 0, 0); sec.addChildNode(hold)
            let tn = SCNNode(geometry: t); tn.castsShadow = false; tn.simdEulerAngles = V3(0, Float(k) * 0.26, 0); hold.addChildNode(tn)
            tn.runAction(.repeatForever(.rotateBy(x: 0, y: k % 2 == 0 ? 6.283 : -6.283, z: 0, duration: 9)))
            z += 18.8; k += 1
        }
        // coins everywhere: every lane, the whole way, and arcs overhead for whoever jumps
        let rows = Int(len / 2.35)
        for i in 0..<rows { for l in World.lanes { orb(sec, V3(World.x(l), y + 0.9, z0 + 1.2 + Float(i) * 2.35)) } }
        for (i, zc) in [z0 + len * 0.25, z0 + len * 0.75].enumerated() { let l = (Int(z0 / len) + i) % 3 - 1; for j in -3...3 { let u = Float(j) / 3; orb(sec, V3(World.x(l), y + 1.7 + 1.5 * (1 - u * u), zc + u * 6)) } }
        // adrift in time: his photos, and clocks running fast
        for s in [-1, 1] as [Float] { photo(sec, size: 3.4, at: V3(s * Dice.float(6.6, 8.2), y + Dice.float(2.2, 5.4), z0 + (s < 0 ? 0.3 : 0.7) * len + Dice.float(-6, 6)), yaw: .pi + s * 0.75, bothSides: true) }
        for _ in 0..<3 {
            let r = Dice.float(1.0, 1.9), p = SCNPlane(width: CGFloat(r * 2), height: CGFloat(r * 2)); p.cornerRadius = CGFloat(r); p.materials = [clockMat]
            let hold = SCNNode(); hold.simdPosition = V3((Dice.bool() ? 1 : -1) * Dice.float(6.5, 10.5), y + Dice.float(-2.5, 8), z0 + Dice.float(0, len)); hold.constraints = [SCNBillboardConstraint()]
            let face = SCNNode(geometry: p); face.castsShadow = false; face.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -6.283, duration: Double(Dice.float(1.6, 4)))))
            hold.addChildNode(face); sec.addChildNode(hold)
        }
        warpLeft -= len
        if warpLeft < 1 {                                                   // the far end: the ring back out to the roofs
            warpLeft = 0; afterWarp = true; warpCheck = z0 + len + World.warpRest
            portal(sec, at: V3(0, y, z0 + len), entry: false)
        }
        cursorZ = z0 + len
        tunnel.addChildNode(sec); sections.append(Sec(node: sec, zEnd: cursorZ))
    }

    // MARK: Found nowhere else: the obstacles each city keeps to itself

    private func special(_ sec: SCNNode, z: inout Float, y: Float, v: Float, end: Float) {
        let place = self.place == .lastRun ? Dice.pick(LastRun.specialsFrom) : self.place      // the Last Run's world: any world's own obstacle, by turns
        let lanes = Dice.shuffled(World.lanes), two = Dice.unit() < 0.45, used = Array(lanes.prefix(two ? 2 : 1)), pick = Dice.unit()
        var coinLane: Int? = lanes.last!, coinY = y + 0.9
        #if DEBUG
        if World.moreSpecials { NSLog("BR special %d %.2f at %.0f", place.rawValue, pick, z) }
        #endif
        switch place {
        case .newYork:
            if pick < 0.55 { for (i, l) in used.enumerated() { vent(sec, lane: l, z: z, y: y, phase: Float(i) * 1.2 + Dice.float(0, 2.4)) } }
            else { let side = Dice.bool() ? 1 : -1; taxi(sec, side: side, z: z, y: y); coinLane = -side }          // the cab takes the middle and one side
        case .tokyo:
            coinLane = nil
            if pick < 0.6 { robot(sec, z: z, y: y); if two && z + v * 0.6 + 4 < end { z += v * 0.6 + 2; robot(sec, z: z, y: y) } } else { sumo(sec, z: z, y: y) }
        case .desMoines:
            if pick < 0.4 { for l in used { bale(sec, lane: l, z: z + 6, y: y, v: v) } }
            else if pick < 0.7 { twister(sec, z: z, y: y); coinLane = nil }
            else { for l in used { cow(sec, lane: l, z: z, y: y) } }
        case .beijing:
            if pick < 0.55 { dragon(sec, z: z + 2.5, y: y); z += 3; coinLane = nil; coinY = y + 0.55 }
            else { for (i, l) in used.enumerated() { crackers(sec, lane: l, z: z, y: y, phase: Float(i) * 0.95 + Dice.float(0, 1.9)) } }
        case .paris:
            if pick < 0.5 { for l in used { pot(sec, lane: l, z: z, y: y, v: v) } } else { for l in used { flock(sec, lane: l, z: z + 6, y: y, v: v) } }
        case .london:
            if pick < 0.5 { bus(sec, lane: used[0], z: z + 9, y: y, v: v); coinLane = lanes.first { $0 != used[0] } }
            else { for l in used { football(sec, lane: l, z: z + 6, y: y, v: v) } }
        case .cairo:
            if pick < 0.5 { camel(sec, z: z, y: y); coinLane = nil }
            else { for (i, l) in used.enumerated() { cobra(sec, lane: l, z: z, y: y, phase: Float(i) * 1.1 + Dice.float(0, 2.2)) } }
        case .starryNight:
            if pick < 0.5 { swirl(sec, z: z, y: y); coinLane = nil } else { for l in used { fallingStar(sec, lane: l, z: z, y: y, v: v) } }
        case .ukiyoe:
            if pick < 0.5 { bigWave(sec, z: z, y: y); coinLane = nil } else { boat(sec, lane: used[0], z: z + 9, y: y, v: v); coinLane = lanes.first { $0 != used[0] } }
        case .moon:
            if pick < 0.5 { for l in used { meteor(sec, lane: l, z: z, y: y, v: v) } } else { rover(sec, lane: used[0], z: z + 9, y: y, v: v); coinLane = lanes.first { $0 != used[0] } }
        case .upsideDown:
            if pick < 0.5 { for l in used { fallingCar(sec, lane: l, z: z, y: y, v: v) } } else { swingLamp(sec, z: z, y: y); coinLane = nil }
        case .broken:
            if pick < 0.5 { cursor(sec, z: z, y: y); coinLane = nil } else { for (i, l) in used.enumerated() { blueScreen(sec, lane: l, z: z, y: y, phase: Float(i) * 1.0 + Dice.float(0, 2.0)) } }
        case .inkWash:
            if pick < 0.5 { for (i, l) in used.enumerated() { stamp(sec, lane: l, z: z, y: y, phase: Float(i) * 1.1 + Dice.float(0, 2.2)) } } else { splash(sec, z: z, y: y); coinLane = nil }
        case .tube:
            if pick < 0.35 { for (i, l) in used.enumerated() { airlock(sec, lane: l, z: z, y: y, phase: Float(i) * 1.1 + Dice.float(0, 2.2)) } }
            else if pick < 0.65 { canister(sec, lane: used[0], z: z + 9, y: y, v: v); coinLane = lanes.first { $0 != used[0] } }
            else { let l = Dice.unit() < 0.6 ? 0 : used[0]; sunPillar(sec, lane: l, z: z, y: y); coinLane = lanes.first { $0 != l } }      // most often straight down the middle
        case .song:
            if pick < 0.55 { for l in used { fallingNote(sec, lane: l, z: z, y: y, v: v) } }
            else { for (i, l) in used.enumerated() { soundWave(sec, lane: l, z: z, y: y, phase: Float(i) * 1.0 + Dice.float(0, 2.0)) } }
        case .timeTravel:
            if pick < 0.5 { boulder(sec, lane: used[0], z: z + 9, y: y, v: v); coinLane = lanes.first { $0 != used[0] } }
            else { for (i, l) in used.enumerated() { timeRift(sec, lane: l, z: z, y: y, phase: Float(i) * 1.1 + Dice.float(0, 2.2)) } }
        case .blueprint:
            if pick < 0.5 { wireBall(sec, lane: used[0], z: z + 9, y: y, v: v); coinLane = lanes.first { $0 != used[0] } }
            else { for (i, l) in used.enumerated() { scanLine(sec, lane: l, z: z, y: y, phase: Float(i) * 1.1 + Dice.float(0, 2.2)) } }
        case .silhouette:
            if pick < 0.5 { wreckingBall(sec, z: z, y: y); coinLane = nil }
            else { for l in used { tumbleweed(sec, lane: l, z: z + 7, y: y, v: v) } }
        case .thermal:
            if pick < 0.5 { for (i, l) in used.enumerated() { flameVent(sec, lane: l, z: z, y: y, phase: Float(i) * 1.1 + Dice.float(0, 2.2)) } }
            else { hotDrum(sec, lane: used[0], z: z + 9, y: y, v: v); coinLane = lanes.first { $0 != used[0] } }
        case .comic:
            if pick < 0.5 { for (i, l) in used.enumerated() { powBurst(sec, lane: l, z: z, y: y, phase: Float(i) * 1.0 + Dice.float(0, 2.0), word: ["pow", "zap", "bam", "wham"][(i + Int(abs(z))) % 4]) } }
            else { boomBalloon(sec, lane: used[0], z: z + 9, y: y, v: v); coinLane = lanes.first { $0 != used[0] } }
        case .glass:
            let pick = World.glassKind.map { Float($0) * 0.25 + 0.1 } ?? pick
            if pick < 0.28 { glassDoor(sec, z: z, y: y); coinLane = nil }
            else if pick < 0.55 { marble(sec, lane: used[0], z: z + 9, y: y, v: v); coinLane = lanes.first { $0 != used[0] } }
            else if pick < 0.78 { for l in used { chandelier(sec, lane: l, z: z, y: y, v: v) } }
            else { for (i, l) in used.enumerated() { lensBeam(sec, lane: l, z: z, y: y, phase: Float(i) * 1.1 + Dice.float(0, 2.2)) } }
        case .lineCity:
            if pick < 0.5 { for (i, l) in used.enumerated() { inkBlot(sec, lane: l, z: z, y: y, phase: Float(i) * 1.1 + Dice.float(0, 2.2)) } }
            else { pencil(sec, z: z, y: y); coinLane = nil }
        case .codeCity:
            if pick < 0.5 { for (i, l) in used.enumerated() { codeFall(sec, lane: l, z: z, y: y, phase: Float(i) * 1.1 + Dice.float(0, 2.2)) } }
            else { glitch(sec, z: z, y: y); coinLane = nil }
        case .lastRun: break                                                // (never: it borrows another world's, above)
        }
        orbLine(sec, lane: coinLane ?? anyLane(), z: z - 3, n: 4, y: coinY)
        if let c = coinLane { freeLane = c }
    }

    /// New York: a roof vent that blasts steam on and off. Run through while it is quiet, or take another lane.
    private func vent(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane)
        tube(sec, r: 0.62, h: 0.16, at: V3(x, y + 0.08, z), darkMat); tube(sec, r: 0.46, h: 0.2, at: V3(x, y + 0.1, z), metalMat)
        let jet = SCNNode(); jet.simdPosition = V3(x, y + 0.2, z); sec.addChildNode(jet)
        let col = SCNCylinder(radius: 0.55, height: 3.0); col.radialSegmentCount = 12; col.materials = [steamMat]
        let cn = SCNNode(geometry: col); cn.simdPosition = V3(0, 1.5, 0); cn.castsShadow = false; jet.addChildNode(cn)
        let o = Obstacle(.wall, x: x, halfW: 0.7, z0: z - 0.5, z1: z + 0.5, y0: y, y1: y + 3.0)
        o.node = jet; o.motion = .timed(period: 2.4, on: 1.2, phase: phase); o.why = "Steamed by a vent"
        obstacles.append(o)
    }

    /// New York: a yellow cab left across two lanes. Hurdle it with a well-timed jump, or take the lane it leaves.
    private func taxi(_ sec: SCNNode, side: Int, z: Float, y: Float) {
        let x = (World.x(0) + World.x(side)) / 2, n = SCNNode(); n.simdPosition = V3(x, y, z); sec.addChildNode(n)
        box(n, w: 4.2, h: 0.62, l: 1.75, at: V3(0, 0.55, 0), mat(0xf7c81a), chamfer: 0.12)
        box(n, w: 4.22, h: 0.12, l: 1.77, at: V3(0, 0.62, 0), mat(0x1a1a1a), shadow: false)
        box(n, w: 2.3, h: 0.5, l: 1.6, at: V3(-0.15, 1.02, 0), mat(0x1c2230), chamfer: 0.14)
        box(n, w: 2.34, h: 0.1, l: 1.64, at: V3(-0.15, 1.3, 0), mat(0xf7c81a), chamfer: 0.04)
        box(n, w: 0.5, h: 0.16, l: 0.3, at: V3(-0.15, 1.42, 0), lit(0xfff3b0, 1.2), shadow: false)
        for sx in [-1.4, 1.4] as [Float] { for sz in [-0.8, 0.8] as [Float] { tube(n, r: 0.33, h: 0.22, at: V3(sx, 0.33, sz), darkMat).simdEulerAngles = V3(.pi / 2, 0, 0) } }
        let o = Obstacle(.low, x: x, halfW: 1.95, z0: z - 0.9, z1: z + 0.9, y0: y, y1: y + 1.3); o.node = n; o.why = "Ran into a taxi"
        obstacles.append(o)
    }

    /// Tokyo: a delivery robot trundling from side to side. Hop it, or be where it is not.
    private func robot(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode()
        box(n, w: 1.5, h: 0.8, l: 1.1, at: V3(0, 0, 0), mat(0xf2f4fa), chamfer: 0.2)
        box(n, w: 1.1, h: 0.26, l: 0.06, at: V3(0, 0.12, -0.56), lit(0x35e0ff, 1.6), shadow: false)                       // its visor, facing him
        box(n, w: 1.52, h: 0.1, l: 1.12, at: V3(0, -0.28, 0), lit(0xff3fa4, 1.3), shadow: false)
        for s in [-1, 1] as [Float] { for dz in [-0.34, 0.34] as [Float] { tube(n, r: 0.16, h: 0.12, at: V3(s * 0.74, -0.36, dz), darkMat, sideways: true) } }
        tube(n, r: 0.025, h: 0.5, at: V3(0.5, 0.62, 0.3), darkMat)
        sec.addChildNode(n)
        let o = Obstacle(.low, x: 0, halfW: 0.8, z0: z - 0.55, z1: z + 0.55, y0: y, y1: y + 1.0)
        o.node = n; o.motion = .sweep(amp: World.lane, rate: Dice.float(1.1, 1.7), phase: Dice.float(0, 6.28)); o.why = "Run down by a delivery robot"
        n.simdPosition = V3(0, y + 0.5, z); obstacles.append(o)
    }

    /// Tokyo: a sumo wrestler shifting from foot to foot in the middle of the roof. There is no going over him.
    private func sumo(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(), skin = mat(0xe8b88a)
        func ball(_ r: Float, _ m: SCNMaterial, at p: V3, _ s: V3 = V3(1, 1, 1)) { let g = SCNSphere(radius: CGFloat(r)); g.segmentCount = 14; g.materials = [m]; let b = SCNNode(geometry: g); b.simdPosition = p; b.simdScale = s; n.addChildNode(b) }
        ball(0.8, skin, at: V3(0, 0.05, 0), V3(1.1, 1, 0.95)); ball(0.36, skin, at: V3(0, 0.98, 0)); ball(0.14, mat(0x1a1a1a), at: V3(0, 1.34, 0.05))
        box(n, w: 1.5, h: 0.3, l: 1.4, at: V3(0, -0.35, 0), mat(0x2a2a6a), chamfer: 0.14)                                    // his belt
        for s in [-1, 1] as [Float] { ball(0.26, skin, at: V3(s * 0.95, 0.2, -0.15), V3(1, 1.6, 1)); box(n, w: 0.42, h: 0.6, l: 0.46, at: V3(s * 0.45, -0.78, 0), skin, chamfer: 0.12) }
        sec.addChildNode(n)
        let o = Obstacle(.wall, x: 0, halfW: 0.9, z0: z - 0.7, z1: z + 0.7, y0: y, y1: y + 2.2)
        o.node = n; o.motion = .sweep(amp: 1.15, rate: Dice.float(0.9, 1.3), phase: Dice.float(0, 6.28)); o.why = "Flattened by a sumo wrestler"
        n.simdPosition = V3(0, y + 1.1, z); obstacles.append(o)
    }

    /// Des Moines: a round hay bale that starts rolling at him. Jump it or get out of its lane.
    private func bale(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let c = SCNCylinder(radius: 0.62, height: 1.25); c.radialSegmentCount = 16; c.materials = [crateMat]
        let n = SCNNode(), cn = SCNNode(geometry: c); cn.simdEulerAngles = V3(0, 0, .pi / 2); n.addChildNode(cn)
        n.simdPosition = V3(World.x(lane), y + 0.62, z); sec.addChildNode(n)
        let o = Obstacle(.low, x: World.x(lane), halfW: 0.64, z0: z - 0.62, z1: z + 0.62, y0: y, y1: y + 1.2)
        o.node = n; o.motion = .roll(speed: 6.5, from: v * 1.7 + 8); o.closing = 6.5; o.why = "Run over by a hay bale"
        obstacles.append(o)
    }

    /// Des Moines: a twister wandering right across the roof. Watch which way it is going and pass on the other side.
    private func twister(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(), spin = SCNNode(); n.addChildNode(spin)
        for (i, part) in ([(0.3, 0.7, 1.3, -1.05), (0.7, 1.1, 1.2, 0.2), (1.1, 1.6, 1.0, 1.3)] as [(CGFloat, CGFloat, CGFloat, Float)]).enumerated() {
            let c = SCNCone(topRadius: part.1, bottomRadius: part.0, height: part.2); c.radialSegmentCount = 14; c.materials = [twisterMat]
            let cn = SCNNode(geometry: c); cn.simdPosition = V3(0.14 * Float(i), part.3, 0); cn.castsShadow = false; spin.addChildNode(cn)
        }
        spin.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 0.45)))
        sec.addChildNode(n)
        let o = Obstacle(.wall, x: 0, halfW: 0.85, z0: z - 0.8, z1: z + 0.8, y0: y, y1: y + 3.4)
        o.node = n; o.motion = .sweep(amp: World.lane, rate: Dice.float(0.8, 1.15), phase: Dice.float(0, 6.28)); o.why = "Swept up by a twister"
        n.simdPosition = V3(0, y + 1.7, z); obstacles.append(o)
    }

    /// Des Moines: a cow, standing where a cow should not be. Go round her.
    private func cow(_ sec: SCNNode, lane: Int, z: Float, y: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y, z); sec.addChildNode(n)
        box(n, w: 0.8, h: 0.8, l: 1.7, at: V3(0, 1.05, 0), cowMat, chamfer: 0.2)
        box(n, w: 0.44, h: 0.48, l: 0.56, at: V3(0, 1.3, -1.05), cowMat, chamfer: 0.12)                                      // her head, towards him
        box(n, w: 0.36, h: 0.2, l: 0.2, at: V3(0, 1.16, -1.36), mat(0xf0b0a8), chamfer: 0.06)
        box(n, w: 0.3, h: 0.16, l: 0.36, at: V3(0, 0.62, 0.3), mat(0xf0b0a8), chamfer: 0.06)
        for s in [-1, 1] as [Float] { box(n, w: 0.08, h: 0.2, l: 0.08, at: V3(s * 0.2, 1.62, -1.0), mat(0xe8e0c8)); for dz in [-0.6, 0.6] as [Float] { box(n, w: 0.18, h: 0.7, l: 0.18, at: V3(s * 0.26, 0.35, dz), cowMat) } }
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.8, z0: z - 1.2, z1: z + 0.9, y0: y, y1: y + 1.75); o.node = n; o.why = "Ran into a cow"
        obstacles.append(o)
    }

    /// Beijing: the dragon dance, weaving across the roof at head height. Slide under the whole length of it.
    private func dragon(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode()
        for i in 0..<8 {
            let s = SCNSphere(radius: CGFloat(i == 0 ? 0.44 : 0.35 - Float(i) * 0.016)); s.segmentCount = 12; s.materials = [mat(i % 2 == 0 ? 0xd9322a : 0xf2b632)]
            let b = SCNNode(geometry: s); b.simdPosition = V3(0.34 * sin(Float(i) * 0.9), 0.08 * cos(Float(i) * 1.3), -2.2 + Float(i) * 0.62); n.addChildNode(b)
        }
        for s in [-1, 1] as [Float] {                                       // horns and eyes on the head, which leads
            let horn = SCNCone(topRadius: 0, bottomRadius: 0.07, height: 0.4); horn.materials = [mat(0xf2b632)]
            let hn = SCNNode(geometry: horn); hn.simdPosition = V3(s * 0.2, 0.5, -2.2); hn.castsShadow = false; n.addChildNode(hn)
            let eye = SCNNode(geometry: SCNSphere(radius: 0.08)); eye.geometry!.materials = [lit(0xffffff, 1.5)]; eye.simdPosition = V3(s * 0.2, 0.12, -2.58); eye.castsShadow = false; n.addChildNode(eye)
        }
        sec.addChildNode(n)
        let o = Obstacle(.drone, x: 0, halfW: 0.95, z0: z - 2.6, z1: z + 2.4, y0: y + 1.2, y1: y + 1.95)
        o.node = n; o.motion = .sweep(amp: World.lane, rate: Dice.float(0.8, 1.2), phase: Dice.float(0, 6.28)); o.why = "Bowled over by the dragon"
        n.simdPosition = V3(0, y + 1.57, z); obstacles.append(o)
    }

    /// Beijing: a string of firecrackers laid along a lane, going off in bursts. Wait for a lull, jump the lot, or go round.
    private func crackers(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane)
        for i in 0..<9 { tube(sec, r: 0.07, h: 0.3, at: V3(x + (i % 2 == 0 ? 0.12 : -0.12), y + 0.08, z - 1.2 + Float(i) * 0.3), mat(0xd9322a), sideways: true) }
        let bang = SCNNode(); bang.simdPosition = V3(x, y + 0.1, z); sec.addChildNode(bang)
        for i in 0..<7 {
            let s = SCNSphere(radius: CGFloat(0.22 + 0.1 * Float(i % 3))); s.segmentCount = 8; s.materials = [lit(i % 2 == 0 ? 0xffe27a : 0xff7a3a, 2)]
            let b = SCNNode(geometry: s); b.simdPosition = V3(0.3 * sin(Float(i) * 2.1), 0.35 + 0.22 * Float(i % 3), -1.2 + Float(i) * 0.4); b.castsShadow = false; bang.addChildNode(b)
        }
        let o = Obstacle(.low, x: x, halfW: 0.6, z0: z - 1.4, z1: z + 1.4, y0: y, y1: y + 1.0)
        o.node = bang; o.motion = .timed(period: 1.9, on: 0.9, phase: phase); o.why = "Caught by the firecrackers"
        obstacles.append(o)
    }

    /// Paris: a flower pot knocked off a balcony, coming down on the ring painted on the roof.
    private func pot(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let x = World.x(lane)
        decal(sec, w: 1.8, l: 1.8, at: V3(x, y + 0.03, z), targetMat)
        let n = SCNNode(), c = SCNCone(topRadius: 0.62, bottomRadius: 0.42, height: 0.9); c.radialSegmentCount = 12; c.materials = [mat(0xb5673a)]
        let cn = SCNNode(geometry: c); cn.simdPosition = V3(0, 0.45, 0); n.addChildNode(cn)
        for (i, hex) in ([0x3a8a4a, 0xff6fa0, 0xff4a5a, 0xffd23f, 0xff8ab8] as [UInt32]).enumerated() {
            let s = SCNSphere(radius: i == 0 ? 0.52 : 0.2); s.segmentCount = 10; s.materials = [mat(hex)]
            let b = SCNNode(geometry: s); b.simdPosition = i == 0 ? V3(0, 1.0, 0) : V3(0.34 * cos(Float(i) * 1.6), 1.28, 0.34 * sin(Float(i) * 1.6)); n.addChildNode(b)
        }
        n.simdPosition = V3(x, y + 9, z); sec.addChildNode(n)
        let o = Obstacle(.wall, x: x, halfW: 0.66, z0: z - 0.6, z1: z + 0.6, y0: y, y1: y + 1.5); o.live = false
        o.node = n; o.motion = .drop(from: v * 0.95 + 2); o.why = "Brained by a flower pot"
        obstacles.append(o)
    }

    /// Paris: pigeons skimming the roof straight at him, head high. Slide under them or step aside.
    private func flock(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode()
        for (dx, dz) in [(0, 0), (-0.5, 0.7), (0.5, 0.7), (0, 1.3)] as [(Float, Float)] {
            let bird = SCNNode(); bird.simdPosition = V3(dx, 0, dz)
            box(bird, w: 0.16, h: 0.14, l: 0.46, at: V3(0, 0, 0), mat(0x8a93a0), chamfer: 0.06, shadow: false)
            box(bird, w: 0.05, h: 0.04, l: 0.1, at: V3(0, 0, -0.27), mat(0xffb020), shadow: false)
            for s in [-1, 1] as [Float] {
                let wing = SCNNode(); wing.castsShadow = false
                box(wing, w: 0.46, h: 0.03, l: 0.2, at: V3(s * 0.23, 0, 0), mat(0x6a7380), shadow: false)
                wing.runAction(.repeatForever(.sequence([.rotateTo(x: 0, y: 0, z: CGFloat(s) * 0.6, duration: 0.12), .rotateTo(x: 0, y: 0, z: CGFloat(-s) * 0.5, duration: 0.12)])))
                bird.addChildNode(wing)
            }
            n.addChildNode(bird)
        }
        n.simdPosition = V3(World.x(lane), y + 1.6, z); sec.addChildNode(n)
        let o = Obstacle(.drone, x: World.x(lane), halfW: 0.85, z0: z - 0.75, z1: z + 0.75, y0: y + 1.2, y1: y + 2.0)
        o.node = n; o.motion = .roll(speed: 6, from: v * 1.6 + 8); o.closing = 6; o.why = "Hit by a flock of pigeons"
        obstacles.append(o)
    }

    /// London: a double-decker coming straight down a lane at him. Get out of its way.
    private func bus(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y, z); sec.addChildNode(n)
        box(n, w: 1.9, h: 3.3, l: 5.6, at: V3(0, 1.95, 0), mat(0xc8102e), chamfer: 0.14)
        for dy in [1.25, 2.75] as [Float] { box(n, w: 1.94, h: 0.62, l: 5.2, at: V3(0, dy, 0), mat(0x1c2230), shadow: false); box(n, w: 1.66, h: 0.6, l: 5.64, at: V3(0, dy, 0), mat(0x1c2230), shadow: false) }
        box(n, w: 1.2, h: 0.3, l: 0.06, at: V3(0, 2.2, -2.83), lit(0xffd23f, 1.3), shadow: false)                             // the destination board
        for s in [-1, 1] as [Float] {
            box(n, w: 0.26, h: 0.2, l: 0.06, at: V3(s * 0.62, 0.62, -2.83), lit(0xfff6d8, 2), shadow: false)                   // headlights
            for dz in [-1.8, 1.8] as [Float] { tube(n, r: 0.36, h: 0.2, at: V3(s * 0.9, 0.36, dz), darkMat, sideways: true) }
        }
        let o = Obstacle(.wall, x: World.x(lane), halfW: 1.0, z0: z - 2.8, z1: z + 2.8, y0: y, y1: y + 3.6)
        o.node = n; o.motion = .roll(speed: 9, from: v * 2.0 + 14); o.closing = 9; o.why = "Run over by a bus"
        obstacles.append(o)
    }

    /// London: a football hoofed down the roof at him, bouncing as it comes. Hop it.
    private func football(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let s = SCNSphere(radius: 0.3); s.segmentCount = 12; s.materials = [cowMat]
        let n = SCNNode(geometry: s); n.simdPosition = V3(World.x(lane), y + 0.3, z); sec.addChildNode(n)
        let o = Obstacle(.low, x: World.x(lane), halfW: 0.4, z0: z - 0.3, z1: z + 0.3, y0: y, y1: y + 0.7)
        o.node = n; o.motion = .roll(speed: 13, from: v * 1.6 + 12); o.closing = 13; o.why = "Knocked flat by a football"
        obstacles.append(o)
    }

    /// Cairo: a camel ambling from one side of the roof to the other. There is no jumping a camel: pass behind it.
    private func camel(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(), hide = mat(0xc8a064), dark = mat(0x9a7440)
        func ball(_ r: Float, _ m: SCNMaterial, at p: V3, _ s: V3 = V3(1, 1, 1)) { let g = SCNSphere(radius: CGFloat(r)); g.segmentCount = 12; g.materials = [m]; let b = SCNNode(geometry: g); b.simdPosition = p; b.simdScale = s; n.addChildNode(b) }
        ball(0.55, hide, at: V3(0, 0.25, 0.1), V3(0.9, 0.85, 1.7)); ball(0.36, hide, at: V3(0, 0.8, 0.15))                                 // body and hump
        box(n, w: 1.04, h: 0.56, l: 0.8, at: V3(0, 0.34, 0.12), mat(0xb0322a), chamfer: 0.12, shadow: false); box(n, w: 1.06, h: 0.08, l: 0.82, at: V3(0, 0.1, 0.12), mat(0xe0b04a), shadow: false)      // the saddle cloth
        box(n, w: 0.24, h: 0.9, l: 0.24, at: V3(0, 0.75, -0.85), hide, chamfer: 0.1).simdEulerAngles = V3(-0.45, 0, 0)                     // the neck, reaching towards him
        box(n, w: 0.26, h: 0.26, l: 0.52, at: V3(0, 1.15, -1.2), hide, chamfer: 0.1); box(n, w: 0.2, h: 0.12, l: 0.16, at: V3(0, 1.08, -1.46), dark, chamfer: 0.04)
        for s in [-1, 1] as [Float] {
            box(n, w: 0.07, h: 0.12, l: 0.07, at: V3(s * 0.1, 1.33, -1.05), dark, shadow: false)
            for dz in [-0.5, 0.62] as [Float] { box(n, w: 0.15, h: 1.1, l: 0.15, at: V3(s * 0.26, -0.6, dz), hide); box(n, w: 0.2, h: 0.08, l: 0.22, at: V3(s * 0.26, -1.11, dz), dark) }
        }
        sec.addChildNode(n)
        let o = Obstacle(.wall, x: 0, halfW: 0.75, z0: z - 1.5, z1: z + 1.5, y0: y, y1: y + 2.3)
        o.node = n; o.motion = .sweep(amp: World.lane, rate: Dice.float(0.7, 1.0), phase: Dice.float(0, 6.28)); o.why = "Ran into a camel"
        n.simdPosition = V3(0, y + 1.15, z); obstacles.append(o)
    }

    /// Cairo: a snake charmer's basket. The cobra rears up and sinks back again: go by while it is down, or take another lane.
    private func cobra(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane), skin = mat(0x4a7a3a)
        tube(sec, r: 0.5, h: 0.26, at: V3(x, y + 0.13, z), mat(0xc89a4a)); tube(sec, r: 0.54, h: 0.07, at: V3(x, y + 0.13, z), mat(0x8a5a2a)); tube(sec, r: 0.54, h: 0.06, at: V3(x, y + 0.25, z), mat(0x8a5a2a))
        let snake = SCNNode(); snake.simdPosition = V3(x, y + 0.26, z); sec.addChildNode(snake)
        tube(snake, r: 0.13, h: 1.5, at: V3(0, 0.75, 0), skin)
        let hood = SCNSphere(radius: 0.4); hood.segmentCount = 12; hood.materials = [skin]
        let hn = SCNNode(geometry: hood); hn.simdPosition = V3(0, 1.55, 0); hn.simdScale = V3(1.0, 1.15, 0.3); snake.addChildNode(hn)
        box(snake, w: 0.3, h: 0.5, l: 0.04, at: V3(0, 1.5, -0.13), mat(0xe8d8a0), shadow: false)                                           // the pale belly, towards him
        box(snake, w: 0.22, h: 0.2, l: 0.3, at: V3(0, 2.0, -0.1), skin, chamfer: 0.08)
        for s in [-1, 1] as [Float] { box(snake, w: 0.05, h: 0.05, l: 0.03, at: V3(s * 0.07, 2.04, -0.26), lit(0xffe04a, 2), shadow: false) }
        box(snake, w: 0.03, h: 0.03, l: 0.2, at: V3(0, 1.95, -0.34), mat(0xd8322a), shadow: false)                                         // its tongue
        let o = Obstacle(.wall, x: x, halfW: 0.6, z0: z - 0.5, z1: z + 0.5, y0: y, y1: y + 2.4)
        o.node = snake; o.motion = .timed(period: 2.6, on: 1.3, phase: phase); o.why = "Bitten by a cobra"
        obstacles.append(o)
    }

    private var cutMats: [String: SCNMaterial] = [:]
    private func lineCutMat(_ kind: String) -> SCNMaterial {
        if let m = cutMats[kind] { return m }
        let m = Art.material(Art.lineCut(kind), lighting: .constant); m.isDoubleSided = true; cutMats[kind] = m; return m
    }
    // MARK: His best

    /// A flag on the edge of the roof where his best run ended: a tall pole, a banner with BEST and the distance on it, flying.
    private func bestFlag(_ sec: SCNNode, z: Float, y: Float) {
        #if DEBUG
        NSLog("BR best flag at %dm", Int(z))
        #endif
        let x = World.x(World.maxLane) + 1.25, n = SCNNode(); n.simdPosition = V3(x, y, z); sec.addChildNode(n)
        tube(n, r: 0.07, h: 5.2, at: V3(0, 2.6, 0), mat(0xf2f2f2)); let ball = SCNSphere(radius: 0.14); ball.materials = [lit(0xffd23f, 1.4)]; let bn = SCNNode(geometry: ball); bn.simdPosition = V3(0, 5.25, 0); n.addChildNode(bn)
        let flag = SCNNode(); flag.simdPosition = V3(0, 4.3, 0); n.addChildNode(flag)
        let img = Art.bestBanner(Int(z)), m = Art.material(img, lighting: .constant, emission: img, glow: 0.5); m.isDoubleSided = true
        let p = SCNPlane(width: 2.6, height: 1.5); p.widthSegmentCount = 8; p.materials = [m]
        p.firstMaterial?.shaderModifiers = [.geometry: "float k = (_geometry.position.x + 1.3) / 2.6; _geometry.position.z += sin(scn_frame.time * 7.0 - k * 5.0) * 0.18 * k;"]      // it flies
        let pn = SCNNode(geometry: p); pn.simdPosition = V3(-1.3, 0, 0); pn.simdEulerAngles = V3(0, .pi, 0); pn.castsShadow = false; flag.addChildNode(pn)      // its face to him as he comes
        decal(sec, w: World.width, l: 0.5, at: V3(0, y + 0.03, z), bestLineMat)                     // and a line across the roof
    }
    private lazy var bestLineMat: SCNMaterial = { let m = Art.material(UIColor(hex: 0xffd23f, alpha: 0.85), lighting: .constant); m.writesToDepthBuffer = false; return m }()

    // MARK: The Upside-Down City and Broken Game

    /// The Upside-Down City: a gravity gate, a ring of light right across the roof with arrows chasing round it. Through it, the world
    /// swings round him (Game.gravityFlip).
    private func gravityGate(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(); n.simdPosition = V3(0, y + 2.9, z); sec.addChildNode(n)
        for (r, hex, g) in [(4.6, 0x3ae8ff, 2.2), (4.25, 0xff4ac8, 2.0)] as [(CGFloat, UInt32, CGFloat)] { let t = SCNTorus(ringRadius: r, pipeRadius: 0.16); t.ringSegmentCount = 48; t.materials = [lit(hex, g)]; let tn = SCNNode(geometry: t); tn.simdEulerAngles = V3(.pi / 2, 0, 0); tn.castsShadow = false; n.addChildNode(tn) }
        let face = SCNPlane(width: 7.6, height: 7.6), fm = Art.material(Art.gravityGate, lighting: .constant, emission: Art.gravityGate, glow: 1.3); fm.isDoubleSided = true; fm.writesToDepthBuffer = false; fm.transparency = 0.85
        face.materials = [fm]; let fn = SCNNode(geometry: face); fn.castsShadow = false; n.addChildNode(fn)
        fn.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -6.283, duration: 2.4)))
        let glow = SCNPlane(width: 11, height: 11), gm = Art.material(Art.glow(0x8ae8ff), lighting: .constant); gm.blendMode = .add; gm.writesToDepthBuffer = false; gm.isDoubleSided = true
        glow.materials = [gm]; let gn = SCNNode(geometry: glow); gn.simdPosition = V3(0, 0, 0.1); gn.castsShadow = false; n.addChildNode(gn)
    }
    /// The Upside-Down City: a car let go of by the city overhead, coming down into its lane on the ring where it will land.
    private func fallingCar(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let x = World.x(lane)
        decal(sec, w: 1.8, l: 2.4, at: V3(x, y + 0.03, z), targetMat)
        let n = SCNNode(), body = Art.udNight ? lit(0xff4ac8, 0.6) : mat(0x3a6ad8)
        box(n, w: 1.5, h: 0.55, l: 2.6, at: V3(0, 0.55, 0), body, chamfer: 0.15); box(n, w: 1.3, h: 0.45, l: 1.4, at: V3(0, 1.05, 0.1), mat(0x1a1e2a), chamfer: 0.12)
        for sx in [-0.75, 0.75] as [Float] { for sz in [-0.85, 0.85] as [Float] { tube(n, r: 0.28, h: 0.2, at: V3(sx, 0.3, sz), darkMat, sideways: true) } }
        box(n, w: 1.2, h: 0.12, l: 0.06, at: V3(0, 0.6, -1.32), lit(0xfff6d8, 2), shadow: false)
        n.simdPosition = V3(x, y + 11, z); n.simdEulerAngles = V3(0.2, 0.4, .pi); sec.addChildNode(n)      // still upside down from the city it fell from
        n.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 2, duration: 1.4)))
        let o = Obstacle(.wall, x: x, halfW: 0.8, z0: z - 1.2, z1: z + 1.2, y0: y, y1: y + 1.4); o.live = false
        o.node = n; o.motion = .drop(from: v * 1.0 + 3); o.why = "Hit by a car falling from the sky"
        obstacles.append(o)
    }
    /// The Upside-Down City: a lamp-post of the city overhead, hanging head-down, swinging right across the roof. Go round it.
    private func swingLamp(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(), post = Art.udNight ? mat(0x1a1a3a) : mat(0x8a5a2a)
        tube(n, r: 0.12, h: 3.2, at: V3(0, 0.6, 0), post)
        let head = SCNSphere(radius: 0.45); head.segmentCount = 14; head.materials = [lit(Art.udNight ? 0x3ae8ff : 0xffd27a, 1.8)]; let hn = SCNNode(geometry: head); hn.simdPosition = V3(0, -1.1, 0); hn.castsShadow = false; n.addChildNode(hn)
        box(n, w: 1.0, h: 0.12, l: 1.0, at: V3(0, -0.7, 0), post)
        sec.addChildNode(n)
        let o = Obstacle(.wall, x: 0, halfW: 0.6, z0: z - 0.4, z1: z + 0.4, y0: y, y1: y + 2.6)
        o.node = n; o.turns = false; o.motion = .sweep(amp: World.lane, rate: Dice.float(1.0, 1.4), phase: Dice.float(0, 6.28)); o.why = "Swatted by an upside-down lamp-post"
        n.simdPosition = V3(0, y + 1.6, z); obstacles.append(o)
    }
    /// Broken Game: the mouse cursor, as big as a house, sliding across the roof. Go round it.
    private func cursor(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(); standee(n, Art.brokenCut("cursor"), key: "cursor", size: 3.0, at: V3(0.3, 0.2, 0)); sec.addChildNode(n)
        let o = Obstacle(.wall, x: 0, halfW: 0.9, z0: z - 0.4, z1: z + 0.4, y0: y, y1: y + 2.6)
        o.node = n; o.turns = false; o.motion = .sweep(amp: World.lane, rate: Dice.float(1.1, 1.6), phase: Dice.float(0, 6.28)); o.why = "Clicked by a giant cursor"
        n.simdPosition = V3(0, y + 1.3, z); obstacles.append(o)
    }
    /// Broken Game: a blue screen dropping into its lane, on and off.
    private func blueScreen(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y, z); sec.addChildNode(n)
        let m = cutMats["w.bsod"] ?? { let m = Art.material(Art.brokenCut("bsod"), lighting: .constant, emission: Art.brokenCut("bsod"), glow: 0.6); m.isDoubleSided = true; cutMats["w.bsod"] = m; return m }()
        box(n, w: 1.8, h: 2.3, l: 0.12, at: V3(0, 1.15, 0), m)
        let o = Obstacle(.wall, x: x, halfW: 0.9, z0: z - 0.3, z1: z + 0.3, y0: y, y1: y + 2.3)
        o.node = n; o.motion = .timed(period: 2.3, on: 1.1, phase: phase); o.why = "Blue-screened"
        obstacles.append(o)
    }
    private lazy var loadingMat: SCNMaterial = Art.material(Art.loadingBar, lighting: .constant, emission: Art.loadingBar, glow: 0.7)

    // MARK: The five worlds' own obstacles (Worlds.swift)

    /// A picture stood up facing him: flat worlds draw their creatures this way.
    private func standee(_ n: SCNNode, _ img: UIImage, key: String, size: Float, at p: V3 = V3(0, 0, 0)) {
        let m = cutMats["w." + key] ?? { let x = Art.material(img, lighting: .constant); x.isDoubleSided = true; cutMats["w." + key] = x; return x }()
        let pl = SCNPlane(width: CGFloat(size), height: CGFloat(size)); pl.materials = [m]; let pn = SCNNode(geometry: pl); pn.simdPosition = p; pn.castsShadow = false; pn.constraints = [SCNBillboardConstraint()]; n.addChildNode(pn)
    }
    /// The Great Wave: the wave itself, rolling across the roof from side to side, its claws of foam over the lanes. Go round it.
    private func bigWave(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(); standee(n, Art.ukCut("wave"), key: "wave", size: 2.8, at: V3(0, 0.15, 0)); sec.addChildNode(n)
        let o = Obstacle(.wall, x: 0, halfW: 1.0, z0: z - 0.4, z1: z + 0.4, y0: y, y1: y + 2.6)
        o.node = n; o.turns = false; o.motion = .sweep(amp: World.lane, rate: Dice.float(0.9, 1.3), phase: Dice.float(0, 6.28)); o.why = "Swallowed by the Great Wave"
        n.simdPosition = V3(0, y + 1.3, z); obstacles.append(o)
    }
    /// The Great Wave: a long fishing boat coming down a lane at him, its crew bent to the oars.
    private func boat(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y, z); sec.addChildNode(n)
        box(n, w: 1.0, h: 0.5, l: 4.2, at: V3(0, 0.35, 0), mat(0x6a4a32), chamfer: 0.12); box(n, w: 0.8, h: 0.1, l: 3.8, at: V3(0, 0.62, 0), mat(0xc8a878))
        let prow = SCNPyramid(width: 1.0, height: 1.1, length: 0.5); prow.materials = [mat(0x6a4a32)]; let pn = SCNNode(geometry: prow); pn.simdPosition = V3(0, 0.1, -2.1); pn.simdEulerAngles = V3(-.pi / 2, 0, 0); n.addChildNode(pn)
        for k in 0..<3 {
            let cz = -1.0 + Float(k) * 1.0
            box(n, w: 0.36, h: 0.5, l: 0.3, at: V3(0, 0.95, cz), mat(0x24305a), chamfer: 0.08)
            let head = SCNSphere(radius: 0.14); head.segmentCount = 10; head.materials = [mat(0xe8c8a0)]; let hn = SCNNode(geometry: head); hn.simdPosition = V3(0, 1.32, cz - 0.05); n.addChildNode(hn)
            for s in [-1, 1] as [Float] { tube(n, r: 0.03, h: 1.6, at: V3(s * 0.7, 0.7, cz + 0.2), mat(0x3a2a1e)).simdEulerAngles = V3(0.4, 0, s * 1.2) }      // the oars
        }
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.55, z0: z - 2.2, z1: z + 2.2, y0: y, y1: y + 1.5)
        o.node = n; o.motion = .roll(speed: 10, from: v * 1.8 + 12); o.closing = 10; o.why = "Rammed by a fishing boat"
        obstacles.append(o)
    }
    /// Moon Base: a meteorite coming down into its lane, burning, on the ring marked where it will land.
    private func meteor(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let x = World.x(lane)
        decal(sec, w: 1.8, l: 1.8, at: V3(x, y + 0.03, z), targetMat)
        let n = SCNNode()
        let rock = SCNSphere(radius: 0.5); rock.segmentCount = 9; rock.materials = [mat(0x5a4a42)]; let rn = SCNNode(geometry: rock); rn.simdPosition = V3(0, 0.6, 0); rn.simdScale = V3(1, 0.85, 1.1); n.addChildNode(rn)
        let glow = SCNSphere(radius: 0.62); glow.segmentCount = 12; glow.materials = [lit(0xff7a2a, 1.6)]; let gn = SCNNode(geometry: glow); gn.simdPosition = V3(0, 0.75, 0); gn.opacity = 0.45; n.addChildNode(gn)
        let tail = SCNCone(topRadius: 0.05, bottomRadius: 0.5, height: 3.6); tail.radialSegmentCount = 10; tail.materials = [lit(0xffb84a, 1.2)]; let tn = SCNNode(geometry: tail); tn.simdPosition = V3(0, 2.6, 0); tn.opacity = 0.55; tn.castsShadow = false; n.addChildNode(tn)
        n.simdPosition = V3(x, y + 9, z); sec.addChildNode(n)
        let o = Obstacle(.wall, x: x, halfW: 0.7, z0: z - 0.6, z1: z + 0.6, y0: y, y1: y + 1.4); o.live = false
        o.node = n; o.motion = .drop(from: v * 0.95 + 2); o.why = "Hit by a meteorite"
        obstacles.append(o)
    }
    /// Moon Base: the rover, six wheels, a dish on its mast, driving down a lane at him.
    private func rover(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y, z); sec.addChildNode(n)
        box(n, w: 1.3, h: 0.5, l: 2.2, at: V3(0, 0.75, 0), mat(0xe6e8ec), chamfer: 0.08); box(n, w: 1.1, h: 0.08, l: 1.6, at: V3(0, 1.04, 0.1), mat(0x1d2e52))
        for s in [-1, 1] as [Float] { for dz in [-0.8, 0, 0.8] as [Float] { tube(n, r: 0.3, h: 0.24, at: V3(s * 0.75, 0.3, dz), mat(0x3a3a40), sideways: true) } }
        tube(n, r: 0.04, h: 0.9, at: V3(0.4, 1.5, 0.6), mat(0x8a8e96))
        let dish = SCNCone(topRadius: 0.36, bottomRadius: 0.05, height: 0.16); dish.materials = [mat(0xe6e8ec)]; let dn = SCNNode(geometry: dish); dn.simdPosition = V3(0.4, 2.0, 0.6); dn.simdEulerAngles = V3(-0.6, 0, 0); n.addChildNode(dn)
        box(n, w: 0.5, h: 0.16, l: 0.1, at: V3(0, 0.95, -1.12), lit(0xfff6d8, 2), shadow: false)
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.7, z0: z - 1.15, z1: z + 1.15, y0: y, y1: y + 1.2)
        o.node = n; o.motion = .roll(speed: 9, from: v * 1.8 + 12); o.closing = 9; o.why = "Run over by a moon rover"
        obstacles.append(o)
    }
    /// Ink Mountains: a seal as big as he is, stamping down in its lane, on and off. Through while it is lifted, or round.
    private func stamp(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y, z); sec.addChildNode(n)
        box(n, w: 1.7, h: 1.2, l: 1.4, at: V3(0, 0.6, 0), mat(0xc0302a), chamfer: 0.08)
        box(n, w: 1.2, h: 0.5, l: 0.9, at: V3(0, 1.45, 0), mat(0x8a2a22), chamfer: 0.2)
        let knob = SCNSphere(radius: 0.36); knob.segmentCount = 12; knob.materials = [mat(0xd8c89a)]; let kn = SCNNode(geometry: knob); kn.simdPosition = V3(0, 1.95, 0); n.addChildNode(kn)      // the jade lion on top, as a pebble
        decal(sec, w: 1.7, l: 1.4, at: V3(x, y + 0.02, z), sealMat)
        let o = Obstacle(.wall, x: x, halfW: 0.85, z0: z - 0.7, z1: z + 0.7, y0: y, y1: y + 2.2)
        o.node = n; o.motion = .timed(period: 2.5, on: 1.2, phase: phase); o.why = "Stamped flat by a seal"
        obstacles.append(o)
    }
    private lazy var sealMat: SCNMaterial = {
        let img = Art.image(128, 128, opaque: false) { g, w, h in Art.seal(g, CGRect(x: 8, y: 8, width: w - 16, height: h - 16), "布鲁") }
        let m = Art.material(img, lighting: .constant); m.writesToDepthBuffer = false; m.transparency = 0.85; return m
    }()
    /// Ink Mountains: a splash of ink thrown across the roof, swinging from side to side. Go round it.
    private func splash(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(); standee(n, Art.inkCut("splash"), key: "splash", size: 2.6); sec.addChildNode(n)
        let o = Obstacle(.wall, x: 0, halfW: 0.95, z0: z - 0.4, z1: z + 0.4, y0: y, y1: y + 2.4)
        o.node = n; o.turns = false; o.motion = .sweep(amp: World.lane, rate: Dice.float(1.0, 1.4), phase: Dice.float(0, 6.28)); o.why = "Splashed with ink"
        n.simdPosition = V3(0, y + 1.2, z); obstacles.append(o)
    }
    /// Glass World: a pane of glass in a thin frame, PUSH on it and a smudge at face height where somebody has walked into it already,
    /// gliding from side to side across the roof. Go round it - if you can see it.
    private func glassDoor(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(), frame = lit(0xd8f6ff, 0.45)
        let pane = SCNBox(width: 1.6, height: 2.4, length: 0.05, chamferRadius: 0); pane.materials = [doorGlassMat]; n.addChildNode(SCNNode(geometry: pane))
        let sign = SCNPlane(width: 1.6, height: 2.4); sign.materials = [doorSignMat]; let sn = SCNNode(geometry: sign); sn.simdPosition = V3(0, 0, -0.04); sn.simdEulerAngles = V3(0, .pi, 0); sn.castsShadow = false; n.addChildNode(sn)
        for dy in [-1.2, 1.2] as [Float] { box(n, w: 1.7, h: 0.08, l: 0.09, at: V3(0, dy, 0), frame, shadow: false) }
        for dx in [-0.8, 0.8] as [Float] { box(n, w: 0.08, h: 2.4, l: 0.09, at: V3(dx, 0, 0), frame, shadow: false) }
        sec.addChildNode(n)
        let o = Obstacle(.wall, x: 0, halfW: 0.8, z0: z - 0.3, z1: z + 0.3, y0: y, y1: y + 2.4)
        o.node = n; o.turns = false; o.motion = .sweep(amp: World.lane, rate: Dice.float(0.9, 1.3), phase: Dice.float(0, 6.28)); o.why = "Walked into a glass door"
        n.simdPosition = V3(0, y + 1.2, z); obstacles.append(o)
    }
    private lazy var glassFaceMat: SCNMaterial = { let img = Art.glassFaceWindow(), m = Art.material(img, lighting: .constant, emission: img, glow: 0.3); m.isDoubleSided = true; return m }()
    private lazy var doorGlassMat: SCNMaterial = Art.clearGlass(0xd8f4ff, base: 0.3, edge: 0.95, glow: 0.12)
    private lazy var doorSignMat: SCNMaterial = { let m = Art.material(Art.glassDoorSign, lighting: .constant); m.writesToDepthBuffer = false; return m }()
    // MARK: Silhouette City's own

    /// Silhouette City: a wrecking ball on its chain from a crane out of sight, swinging across the road.
    private func wreckingBall(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode()
        let ball = SCNSphere(radius: 0.85); ball.segmentCount = 16; ball.materials = [silMat]; let bn = SCNNode(geometry: ball); n.addChildNode(bn)
        box(n, w: 0.08, h: 9, l: 0.08, at: V3(0, 5.3, 0), silMat, shadow: false)
        sec.addChildNode(n)
        let o = Obstacle(.wall, x: 0, halfW: 0.85, z0: z - 0.85, z1: z + 0.85, y0: y, y1: y + 2.1)
        o.node = n; o.turns = false; o.motion = .sweep(amp: World.lane, rate: Dice.float(1.0, 1.4), phase: Dice.float(0, 6.28)); o.why = "Hit by a wrecking ball"
        n.simdPosition = V3(0, y + 1.0, z); obstacles.append(o)
    }
    /// Silhouette City: a tumbleweed blowing down a lane at him.
    private func tumbleweed(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y, z); sec.addChildNode(n)
        let spin = SCNNode(); spin.simdPosition = V3(0, 0.7, 0); n.addChildNode(spin)
        for k in 0..<5 { let t = SCNTorus(ringRadius: 0.65, pipeRadius: 0.04); t.materials = [silMat]; let tn = SCNNode(geometry: t); tn.simdEulerAngles = V3(Float(k) * 0.7, Float(k) * 1.1, 0); spin.addChildNode(tn) }
        spin.runAction(.repeatForever(.rotateBy(x: -6.283, y: 0, z: 0.8, duration: 0.5)))
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.7, z0: z - 0.7, z1: z + 0.7, y0: y, y1: y + 1.4)
        o.node = n; o.motion = .roll(speed: 9, from: v * 1.8 + 10); o.closing = 9; o.why = "Bowled over by a tumbleweed"
        obstacles.append(o)
    }
    private lazy var silMat: SCNMaterial = { let m = SCNMaterial(); Art.silhouettify(m); return m }()
    private lazy var birdMat: SCNMaterial = { let m = Art.material(Art.silhouetteBird, lighting: .constant); m.isDoubleSided = true; return m }()

    // MARK: Thermal City's own

    /// Thermal City: a grate in the roof that blasts a column of flame on and off - white-hot at its heart. Through while it is quiet, or round.
    private func flameVent(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane)
        box(sec, w: 1.6, h: 0.1, l: 1.3, at: V3(x, y + 0.05, z), mat(0x5a5a5a), shadow: false)
        for k in 0..<5 { box(sec, w: 1.4, h: 0.11, l: 0.07, at: V3(x, y + 0.06, z - 0.5 + Float(k) * 0.25), lit(0xb4b4b4, 0.9), shadow: false) }      // its bars, hot from the fire under them
        let jet = SCNNode(); jet.simdPosition = V3(x, y + 0.1, z); sec.addChildNode(jet)
        flame(jet, at: V3(0, 0, 0), size: 3.4); flame(jet, at: V3(0.22, 0, 0.12), size: 2.6); flame(jet, at: V3(-0.22, 0, -0.1), size: 2.8)
        let core = SCNCylinder(radius: 0.22, height: 2.6); core.radialSegmentCount = 10; core.materials = [heatCoreMat]; let cn = SCNNode(geometry: core); cn.simdPosition = V3(0, 1.3, 0); cn.castsShadow = false; jet.addChildNode(cn)
        let o = Obstacle(.wall, x: x, halfW: 0.7, z0: z - 0.6, z1: z + 0.6, y0: y, y1: y + 3.2)
        o.node = jet; o.motion = .timed(period: 2.3, on: 1.1, phase: phase); o.why = "Scorched by a flame vent"
        obstacles.append(o)
    }
    /// Thermal City: a boiler drum, red-hot, white along its seams, rolling down a lane at him.
    private func hotDrum(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y, z); sec.addChildNode(n)
        let spin = SCNNode(); spin.simdPosition = V3(0, 0.82, 0); n.addChildNode(spin)
        let drum = SCNCylinder(radius: 0.8, height: 1.5); drum.radialSegmentCount = 20; drum.materials = [drumMat, drumEndMat, drumEndMat]
        let dn = SCNNode(geometry: drum); dn.simdEulerAngles = V3(0, 0, .pi / 2); spin.addChildNode(dn)
        spin.runAction(.repeatForever(.rotateBy(x: -6.283, y: 0, z: 0, duration: 0.55)))
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.8, z0: z - 0.8, z1: z + 0.8, y0: y, y1: y + 1.65)
        o.node = n; o.motion = .roll(speed: 9, from: v * 1.8 + 10); o.closing = 9; o.why = "Flattened by a red-hot boiler"
        obstacles.append(o)
    }
    private lazy var heatCoreMat: SCNMaterial = { let m = Art.heatMat(1.4); m.transparency = 0.8; m.blendMode = .add; m.writesToDepthBuffer = false; return m }()
    private lazy var drumMat: SCNMaterial = { let img = Art.thermalDrum(); return Art.material(img, lighting: .constant, emission: img, glow: 0.3) }()
    private lazy var drumEndMat: SCNMaterial = Art.heatMat(0.7)

    // MARK: Comic Pop City's own

    /// One of the comic's cut-outs (Art.comicCut), standing in the world: nothing drawn where it is clear, so the inking finds its edge.
    private func comicCutMat(_ kind: String, glow: Bool = false) -> SCNMaterial {
        if let m = cutMats["cm." + kind] { return m }
        let img = Art.comicCut(kind), m = Art.material(img, lighting: .constant, emission: glow ? img : nil, glow: glow ? 0.6 : 1); m.isDoubleSided = true
        m.shaderModifiers = [.surface: "if (_surface.diffuse.a < 0.3) { discard_fragment(); }"]
        cutMats["cm." + kind] = m; return m
    }
    /// Comic Pop City: a sound effect - POW!, ZAP!, BAM! - bursting up out of the roof and back down, on and off. Through while it is down, or round.
    private func powBurst(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float, word: String) {
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y, z); sec.addChildNode(n)
        let p = SCNPlane(width: 2.3, height: 2.3); p.materials = [comicCutMat(word)]
        let pn = SCNNode(geometry: p); pn.simdPosition = V3(0, 1.2, 0); pn.simdEulerAngles = V3(0, .pi, 0); pn.castsShadow = false; n.addChildNode(pn)
        let o = Obstacle(.wall, x: x, halfW: 0.85, z0: z - 0.3, z1: z + 0.3, y0: y, y1: y + 2.3)
        o.node = n; o.motion = .timed(period: 2.2, on: 1.1, phase: phase); o.why = "POW! Hit by a sound effect"
        obstacles.append(o)
    }
    /// Comic Pop City: a speech balloon shouting BOOM!, bobbing down a lane at him.
    private func boomBalloon(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y, z); sec.addChildNode(n)
        let p = SCNPlane(width: 2.4, height: 2.4); p.materials = [comicCutMat("boomBalloon")]
        let pn = SCNNode(geometry: p); pn.simdPosition = V3(0, 1.25, 0); pn.simdEulerAngles = V3(0, .pi, 0); pn.castsShadow = false; n.addChildNode(pn)
        pn.runAction(.repeatForever(.sequence([.group([.rotateBy(x: 0, y: 0, z: 0.16, duration: 0.25), .moveBy(x: 0, y: 0.14, z: 0, duration: 0.25)]), .group([.rotateBy(x: 0, y: 0, z: -0.16, duration: 0.25), .moveBy(x: 0, y: -0.14, z: 0, duration: 0.25)])])))
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.85, z0: z - 0.4, z1: z + 0.4, y0: y, y1: y + 2.3)
        o.node = n; o.motion = .roll(speed: 10, from: v * 1.8 + 12); o.closing = 10; o.why = "BOOM! Shouted down by a speech balloon"
        obstacles.append(o)
    }

    // MARK: Blueprint City's own

    /// Blueprint City: a sphere in wireframe as big as a car, rolling down a lane at him.
    private func wireBall(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y, z); sec.addChildNode(n)
        let spin = SCNNode(); spin.simdPosition = V3(0, 0.95, 0); n.addChildNode(spin)
        let s = SCNSphere(radius: 0.95); s.segmentCount = 10; s.materials = [bpWireMat]; spin.addChildNode(SCNNode(geometry: s))
        let core = SCNSphere(radius: 0.9); core.segmentCount = 16; core.materials = [bpGlowMat]; spin.addChildNode(SCNNode(geometry: core))
        spin.runAction(.repeatForever(.rotateBy(x: -6.283, y: 0, z: 0, duration: 0.6)))
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.85, z0: z - 0.95, z1: z + 0.95, y0: y, y1: y + 1.9)
        o.node = n; o.motion = .roll(speed: 10, from: v * 1.8 + 12); o.closing = 10; o.why = "Rolled flat by a wireframe"
        obstacles.append(o)
    }
    /// Blueprint City: the scanner, a sheet of light across a lane, on and off. Through while it is off, or round.
    private func scanLine(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y + 1.2, z); sec.addChildNode(n)
        let sheet = SCNPlane(width: 2.0, height: 2.4); sheet.materials = [bpScanMat]; let sn = SCNNode(geometry: sheet); sn.castsShadow = false; n.addChildNode(sn)
        for dy in [-1.2, 1.2] as [Float] { box(n, w: 2.0, h: 0.06, l: 0.06, at: V3(0, dy, 0), lit(Art.BP.line, 2.0), shadow: false) }
        let o = Obstacle(.wall, x: x, halfW: 0.85, z0: z - 0.3, z1: z + 0.3, y0: y, y1: y + 2.4)
        o.node = n; o.motion = .timed(period: 2.4, on: 1.1, phase: phase); o.why = "Scanned into the drawing"
        obstacles.append(o)
    }
    private lazy var bpWireMat: SCNMaterial = { let m = Art.material(UIColor(hex: Art.BP.line), lighting: .constant, emission: UIColor(hex: Art.BP.line), glow: 1.0); m.fillMode = .lines; m.isDoubleSided = true; return m }()
    private lazy var bpGlowMat: SCNMaterial = { let m = Art.material(UIColor(hex: Art.BP.cyan), lighting: .constant); m.transparency = 0.25; m.writesToDepthBuffer = false; return m }()
    private lazy var bpScanMat: SCNMaterial = { let m = Art.material(UIColor(hex: Art.BP.cyan), lighting: .constant); m.transparency = 0.45; m.isDoubleSided = true; m.writesToDepthBuffer = false; m.blendMode = .add; return m }()
    private lazy var bpDimMat: SCNMaterial = { let m = Art.material(Art.blueprintCut("dim"), lighting: .constant); m.isDoubleSided = true; m.writesToDepthBuffer = false; return m }()

    // MARK: Through Time's own

    /// Through Time: a boulder from the Stone Age, rolling down a lane at him.
    private func boulder(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y, z); sec.addChildNode(n)
        let spin = SCNNode(); spin.simdPosition = V3(0, 0.95, 0); n.addChildNode(spin)
        let rock = SCNSphere(radius: 0.95); rock.segmentCount = 9; rock.materials = [mat(0x8a8478)]
        let rn = SCNNode(geometry: rock); rn.simdScale = V3(1, 0.92, 1.05); spin.addChildNode(rn)
        for k in 0..<4 { let b = SCNSphere(radius: 0.35); b.segmentCount = 6; b.materials = [mat(0x7a7468)]; let bn = SCNNode(geometry: b); let a = Float(k) * 1.6; bn.simdPosition = V3(cos(a) * 0.7, sin(a) * 0.7, Float(k % 2) * 0.4 - 0.2); spin.addChildNode(bn) }
        spin.runAction(.repeatForever(.rotateBy(x: -6.283, y: 0, z: 0, duration: 0.65)))
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.85, z0: z - 0.95, z1: z + 0.95, y0: y, y1: y + 1.9)
        o.node = n; o.motion = .roll(speed: 10, from: v * 1.8 + 12); o.closing = 10; o.why = "Flattened by a boulder from the Stone Age"
        obstacles.append(o)
    }
    /// Through Time: a rift in time across a lane, a ring of light swirling, opening and closing. Through while it is shut, or round.
    private func timeRift(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y + 1.2, z); sec.addChildNode(n)
        let disc = SCNPlane(width: 2.0, height: 2.4); disc.materials = [riftMat]; let dn = SCNNode(geometry: disc); dn.castsShadow = false; n.addChildNode(dn)
        dn.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 6.283, duration: 1.4)))
        let ring = SCNTorus(ringRadius: 1.05, pipeRadius: 0.08); ring.materials = [lit(0xffd890, 1.8)]; let rn = SCNNode(geometry: ring); rn.simdEulerAngles = V3(.pi / 2, 0, 0); rn.simdScale = V3(1, 1.2, 1); rn.castsShadow = false; n.addChildNode(rn)
        let o = Obstacle(.wall, x: x, halfW: 0.85, z0: z - 0.4, z1: z + 0.4, y0: y, y1: y + 2.4)
        o.node = n; o.motion = .timed(period: 2.4, on: 1.1, phase: phase); o.why = "Lost in time"
        obstacles.append(o)
    }
    private lazy var riftMat: SCNMaterial = { let m = Art.material(Art.swirl, lighting: .constant, emission: Art.swirl, glow: 1.2); m.isDoubleSided = true; m.writesToDepthBuffer = false; m.multiply.contents = UIColor(hex: 0xffd890); return m }()
    private lazy var timeClockMat: SCNMaterial = { let m = Art.material(Art.timeClock, lighting: .constant); m.isDoubleSided = true; return m }()

    // MARK: The Song Is the World's own

    /// The beat of the song playing, in beats since its loop began (Game.songLife sets it): its notes fall on the beat.
    static var songBeat: Float = 0
    /// The Song Is the World: a note as big as he is, falling into its lane so that it lands on a beat, a ring on the road marking where.
    private func fallingNote(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let x = World.x(lane)
        decal(sec, w: 1.8, l: 1.8, at: V3(x, y + 0.03, z), targetMat)
        let n = SCNNode(), black = mat(0x0e0c14), rim = lit(Art.SG.leds[Dice.art { Dice.int(0...2) }], 1.8)
        let head = SCNSphere(radius: 0.55); head.segmentCount = 18; head.materials = [black]
        let hn = SCNNode(geometry: head); hn.simdPosition = V3(-0.25, 0.5, 0); hn.simdScale = V3(1.3, 0.9, 0.7); hn.simdEulerAngles = V3(0, 0, 0.35); n.addChildNode(hn)
        let ring = SCNTorus(ringRadius: 0.56, pipeRadius: 0.04); ring.materials = [rim]; let rn = SCNNode(geometry: ring); rn.simdEulerAngles = V3(.pi / 2, 0, 0); hn.addChildNode(rn)
        box(n, w: 0.14, h: 2.0, l: 0.14, at: V3(0.42, 1.45, 0), black)
        let flag = UIBezierPath(); flag.move(to: .zero); flag.addCurve(to: CGPoint(x: 0.7, y: -0.9), controlPoint1: CGPoint(x: 0.5, y: -0.1), controlPoint2: CGPoint(x: 0.9, y: -0.5)); flag.addCurve(to: CGPoint(x: 0, y: -0.35), controlPoint1: CGPoint(x: 0.5, y: -0.6), controlPoint2: CGPoint(x: 0.2, y: -0.4)); flag.close()
        let fs = SCNShape(path: flag, extrusionDepth: 0.12); fs.materials = [black]; let fn = SCNNode(geometry: fs); fn.simdPosition = V3(0.45, 2.45, 0); n.addChildNode(fn)
        n.simdPosition = V3(x, y + 9, z); sec.addChildNode(n)
        let o = Obstacle(.wall, x: x, halfW: 0.8, z0: z - 0.6, z1: z + 0.6, y0: y, y1: y + 2.4); o.live = false
        o.node = n; o.motion = .drop(from: v * 1.6 + 2); o.why = "Hit by a falling note"
        obstacles.append(o)
    }
    /// The Song Is the World: the bass, a wave of sound across a lane, on and off with the music. Through between, or round.
    private func soundWave(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y + 1.2, z); sec.addChildNode(n)
        for (k, r) in ([0.45, 0.8, 1.1] as [CGFloat]).enumerated() {
            let t = SCNTorus(ringRadius: r, pipeRadius: 0.07); t.materials = [lit(Art.SG.leds[k], 2.0)]
            let tn = SCNNode(geometry: t); tn.simdEulerAngles = V3(.pi / 2, 0, 0); tn.castsShadow = false; n.addChildNode(tn)
            tn.runAction(.repeatForever(.sequence([.scale(to: 1.15, duration: 0.25), .scale(to: 0.9, duration: 0.25)])))
        }
        let o = Obstacle(.wall, x: x, halfW: 0.85, z0: z - 0.4, z1: z + 0.4, y0: y, y1: y + 2.3)
        o.node = n; o.motion = .timed(period: 2.0, on: 1.0, phase: phase); o.why = "Blown away by the bass"
        obstacles.append(o)
    }
    private lazy var noteMat: SCNMaterial = { let m = Art.material(Art.musicNote, lighting: .constant, emission: Art.musicNote, glow: 0.8); m.isDoubleSided = true; m.writesToDepthBuffer = false; return m }()

    // MARK: Tube World's own

    /// Tube World: an airlock door across a lane, its two leaves sliding shut and open again. Through while it is open, or round.
    private func airlock(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane), white = mat(0xeef0f2), steel = mat(0xb8c0c8), cyan = lit(Art.TB.cyan, 1.8)
        for s in [-1, 1] as [Float] { box(sec, w: 0.24, h: 2.9, l: 0.6, at: V3(x + s * 1.02, y + 1.45, z), steel) }        // the frame stays where it is
        box(sec, w: 2.3, h: 0.3, l: 0.6, at: V3(x, y + 2.9, z), steel); box(sec, w: 2.0, h: 0.07, l: 0.62, at: V3(x, y + 2.72, z), cyan, shadow: false)
        let n = SCNNode(); n.simdPosition = V3(x, y + 1.35, z); sec.addChildNode(n)
        for s in [-1, 1] as [Float] {
            box(n, w: 0.9, h: 2.6, l: 0.16, at: V3(s * 0.46, 0, 0), white)
            box(n, w: 0.06, h: 2.6, l: 0.18, at: V3(s * 0.04, 0, 0), cyan, shadow: false)                            // the seam, lit
            let port = SCNCylinder(radius: 0.18, height: 0.18); port.materials = [mat(Art.TB.dark)]; let pn = SCNNode(geometry: port); pn.simdPosition = V3(s * 0.46, 0.55, 0); pn.simdEulerAngles = V3(.pi / 2, 0, 0); n.addChildNode(pn)
        }
        let o = Obstacle(.wall, x: x, halfW: 0.9, z0: z - 0.3, z1: z + 0.3, y0: y, y1: y + 2.7)
        o.node = n; o.motion = .timed(period: 2.4, on: 1.1, phase: phase); o.why = "Shut in an airlock"
        obstacles.append(o)
    }
    /// Tube World: the sun-line overhead - the light along the colony's axis, which from the roofs looks like a pillar standing in the
    /// middle of the road - reaching down into a lane: a column of white light from the axis to the roof, cyan rings round its foot.
    /// Seen from far off; go round it.
    private func sunPillar(_ sec: SCNNode, lane: Int, z: Float, y: Float) {
        let x = World.x(lane), top = baseY - drop + Art.TB.axis, h = max(4, top - y)
        let n = SCNNode(); n.simdPosition = V3(x, y, z); sec.addChildNode(n)
        let lean = SCNNode(); lean.simdEulerAngles = V3(0, 0, atan2(x, h)); n.addChildNode(lean)      // leaning in to meet the axis, which runs over the middle
        let core = SCNCylinder(radius: 0.32, height: CGFloat(h)); core.radialSegmentCount = 16; core.materials = [lit(0xfff6e2, 2.2)]
        let cn = SCNNode(geometry: core); cn.simdPosition = V3(0, h / 2, 0); cn.castsShadow = false; lean.addChildNode(cn)
        let glow = SCNCylinder(radius: 0.75, height: CGFloat(h)); glow.radialSegmentCount = 16; glow.materials = [pillarGlowMat]
        let gn = SCNNode(geometry: glow); gn.simdPosition = V3(0, h / 2, 0); gn.castsShadow = false; lean.addChildNode(gn)
        gn.runAction(.repeatForever(.sequence([.scale(to: 1.15, duration: 0.6), .scale(to: 0.9, duration: 0.6)])))
        for (k, ry) in ([0.12, 0.9, 1.8] as [Float]).enumerated() {
            let ring = SCNTorus(ringRadius: CGFloat(0.95 - Float(k) * 0.15), pipeRadius: 0.05); ring.materials = [lit(Art.TB.cyan, 2.2)]
            let rn = SCNNode(geometry: ring); rn.simdPosition = V3(0, ry, 0); rn.castsShadow = false; lean.addChildNode(rn)
            rn.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.5, z: 0, duration: 0.8), .moveBy(x: 0, y: -0.5, z: 0, duration: 0.8)])))
        }
        let o = Obstacle(.wall, x: x, halfW: 0.75, z0: z - 0.75, z1: z + 0.75, y0: y, y1: y + 4)
        o.node = n; o.turns = false; o.why = "Ran into the sun-line"
        obstacles.append(o)
    }
    private lazy var pillarGlowMat: SCNMaterial = { let m = Art.material(UIColor(hex: 0xfff2d8), lighting: .constant); m.transparency = 0.22; m.blendMode = .add; m.writesToDepthBuffer = false; return m }()
    /// Tube World: a fuel canister broken loose, rolling down a lane at him.
    private func canister(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y, z); sec.addChildNode(n)
        let spin = SCNNode(); spin.simdPosition = V3(0, 0.9, 0); n.addChildNode(spin)
        let body = SCNCylinder(radius: 0.88, height: 1.7); body.radialSegmentCount = 20; body.materials = [mat(0xeef0f2)]
        let bn = SCNNode(geometry: body); bn.simdEulerAngles = V3(0, 0, .pi / 2); spin.addChildNode(bn)
        for dx in [-0.55, 0, 0.55] as [Float] { let r = SCNTorus(ringRadius: 0.89, pipeRadius: 0.05); r.materials = [dx == 0 ? lit(Art.TB.cyan, 1.8) : mat(0xb8c0c8)]; let rn = SCNNode(geometry: r); rn.simdPosition = V3(dx, 0, 0); rn.simdEulerAngles = V3(0, 0, .pi / 2); spin.addChildNode(rn) }
        spin.runAction(.repeatForever(.rotateBy(x: -6.283, y: 0, z: 0, duration: 0.6)))
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.85, z0: z - 0.9, z1: z + 0.9, y0: y, y1: y + 1.8)
        o.node = n; o.motion = .roll(speed: 10, from: v * 1.8 + 12); o.closing = 10; o.why = "Flattened by a runaway canister"
        obstacles.append(o)
    }

    /// Glass World: a clear marble as big as a car, white ribbons twisting inside it, rolling down a lane at him.
    private func marble(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let n = SCNNode(); n.simdPosition = V3(World.x(lane), y, z); sec.addChildNode(n)
        let spin = SCNNode(); spin.simdPosition = V3(0, 0.95, 0); n.addChildNode(spin)
        let core = SCNSphere(radius: 0.62); core.segmentCount = 20; core.materials = [marbleCoreMat]; spin.addChildNode(SCNNode(geometry: core))
        let shell = SCNSphere(radius: 0.95); shell.segmentCount = 28; shell.materials = [marbleShellMat]; let sh = SCNNode(geometry: shell); sh.renderingOrder = 10; spin.addChildNode(sh)
        spin.runAction(.repeatForever(.rotateBy(x: -6.283, y: 0, z: 0, duration: 0.7)))
        let o = Obstacle(.wall, x: World.x(lane), halfW: 0.85, z0: z - 0.9, z1: z + 0.9, y0: y, y1: y + 1.9)
        o.node = n; o.motion = .roll(speed: 11, from: v * 1.8 + 12); o.closing = 11; o.why = "Bowled over by a giant marble"
        obstacles.append(o)
    }
    private lazy var marbleCoreMat: SCNMaterial = { let m = Art.material(Art.marbleCore, emission: Art.marbleCore, glow: 0.25); Art.solidGlass(m); return m }()
    private lazy var marbleShellMat: SCNMaterial = Art.clearGlass(0xe8faff, base: 0.15, edge: 0.92, glow: 0.05)
    /// Glass World: a crystal chandelier coming down into its lane, a ring on the roof marking where.
    private func chandelier(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let x = World.x(lane)
        decal(sec, w: 1.8, l: 1.8, at: V3(x, y + 0.03, z), targetMat)
        let n = SCNNode(), gold = chandelierChrome, drop = mat(0xf4fbff)
        for (r, hy) in [(0.78, 0.62), (0.46, 1.08)] as [(CGFloat, Float)] { let t = SCNTorus(ringRadius: r, pipeRadius: 0.05); t.materials = [gold]; let tn = SCNNode(geometry: t); tn.simdPosition = V3(0, hy, 0); n.addChildNode(tn) }
        tube(n, r: 0.06, h: 1.3, at: V3(0, 0.95, 0), gold); tube(n, r: 0.025, h: 4, at: V3(0, 3.6, 0), gold)
        for k in 0..<12 {
            let a = Float(k) / 12 * 2 * .pi, c = SCNCone(topRadius: 0.08, bottomRadius: 0, height: 0.36); c.radialSegmentCount = 6; c.materials = [drop]
            let cn = SCNNode(geometry: c); cn.simdPosition = V3(cos(a) * 0.78, 0.4, sin(a) * 0.78); n.addChildNode(cn)
            if k % 2 == 0 { let b = SCNSphere(radius: 0.09); b.segmentCount = 8; b.materials = [lit(0xfff2c8, 1.8)]; let bn = SCNNode(geometry: b); bn.simdPosition = V3(cos(a) * 0.78, 0.76, sin(a) * 0.78); n.addChildNode(bn) }
        }
        let tip = SCNCone(topRadius: 0.2, bottomRadius: 0, height: 0.5); tip.radialSegmentCount = 6; tip.materials = [drop]; let tn = SCNNode(geometry: tip); tn.simdPosition = V3(0, 0.3, 0); n.addChildNode(tn)
        n.simdPosition = V3(x, y + 9, z); sec.addChildNode(n)
        let o = Obstacle(.wall, x: x, halfW: 0.75, z0: z - 0.75, z1: z + 0.75, y0: y, y1: y + 1.5); o.live = false
        o.node = n; o.motion = .drop(from: v * 0.95 + 2); o.why = "Crowned by a falling chandelier"
        obstacles.append(o)
    }
    private lazy var chandelierChrome: SCNMaterial = { let m = SCNMaterial(); Art.solid(m, 0xd8dde0, metal: true); return m }()      // polished steel
    /// Glass World: a magnifying glass as big as a table hung over a lane, bringing the sun to a point on the roof: a cone of white-hot
    /// light, on and off. Through while it is dark, or round.
    private func lensBeam(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane), glass = SCNNode(); glass.simdPosition = V3(x, y + 3.75, z); sec.addChildNode(glass)
        let lens = SCNSphere(radius: 0.9); lens.segmentCount = 28; lens.materials = [lensMat]
        let ln = SCNNode(geometry: lens); ln.simdScale = V3(1, 0.16, 1); ln.castsShadow = false; ln.renderingOrder = 10; glass.addChildNode(ln)
        let rim = SCNTorus(ringRadius: 0.92, pipeRadius: 0.06); rim.materials = [chandelierChrome]; glass.addChildNode(SCNNode(geometry: rim))
        let handle = SCNNode(); handle.simdPosition = V3(0, 0, 0.98); handle.simdEulerAngles = V3(-1.2, 0, 0); glass.addChildNode(handle)      // the handle, reaching away from him and up
        tube(handle, r: 0.05, h: 0.3, at: V3(0, 0.15, 0), chandelierChrome); tube(handle, r: 0.09, h: 1.0, at: V3(0, 0.8, 0), mat(0x2a2e32))
        let n = SCNNode(); n.simdPosition = V3(x, y + 1.65, z); sec.addChildNode(n)
        let cone = SCNCone(topRadius: 0.78, bottomRadius: 0.08, height: 3.3); cone.radialSegmentCount = 24; cone.materials = [beamMat]
        let cn = SCNNode(geometry: cone); cn.castsShadow = false; cn.renderingOrder = 11; n.addChildNode(cn)
        let spot = SCNPlane(width: 1.1, height: 1.1); spot.materials = [hotSpotMat]                     // where it strikes the roof: white-hot
        let sn = SCNNode(geometry: spot); sn.simdPosition = V3(0, -1.6, 0); sn.simdEulerAngles = V3(-.pi / 2, 0, 0); sn.castsShadow = false; n.addChildNode(sn)
        let o = Obstacle(.wall, x: x, halfW: 0.85, z0: z - 0.6, z1: z + 0.6, y0: y, y1: y + 3.2)
        o.node = n; o.motion = .timed(period: 2.6, on: 1.2, phase: phase); o.why = "Fried under a giant magnifying glass"
        obstacles.append(o)
    }
    private lazy var lensMat: SCNMaterial = Art.clearGlass(Art.GL.clear, base: 0.18, edge: 0.98, glow: 0.12)
    /// The light itself: brightest through its middle, thinning to nothing at its sides, so it reads as a shaft of light and not a cone.
    private lazy var beamMat: SCNMaterial = {
        let m = SCNMaterial(); m.lightingModel = .constant; m.diffuse.contents = UIColor.white; m.isDoubleSided = true; m.writesToDepthBuffer = false
        m.shaderModifiers = [.fragment: """
        #pragma transparent
        #pragma body
        float facing = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
        float a = pow(facing, 1.6) * 0.8;
        _output.color = float4(float3(1.0, 0.97, 0.9) * a, a);
        """]
        return m
    }()
    private lazy var hotSpotMat: SCNMaterial = { let m = Art.material(Art.dot, lighting: .constant); m.multiply.contents = UIColor(hex: 0xfff2d6); m.blendMode = .add; m.writesToDepthBuffer = false; return m }()
    private lazy var butterflyMat: SCNMaterial = { let m = Art.material(Art.glassWing, lighting: .constant, emission: Art.glassWing, glow: 0.15); m.isDoubleSided = true; m.writesToDepthBuffer = false; return m }()
    /// Line City: a blot of ink spreading over a lane and drying up again. Through while it is dry, or round.
    private func inkBlot(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y + 1.0, z); sec.addChildNode(n)
        let p = SCNPlane(width: 2.0, height: 2.0); p.materials = [lineCutMat("scribble")]; let pn = SCNNode(geometry: p); pn.constraints = [SCNBillboardConstraint()]; n.addChildNode(pn)
        let o = Obstacle(.wall, x: x, halfW: 0.85, z0: z - 0.5, z1: z + 0.5, y0: y, y1: y + 2.0)
        o.node = n; o.motion = .timed(period: 2.4, on: 1.1, phase: phase); o.why = "Scribbled out"
        obstacles.append(o)
    }
    /// Line City: a pencil as tall as he is, drawing its way from side to side across the roof. Go round it.
    private func pencil(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(), white = lit(0xf6f4ee, 0.1), black = lit(0x161616, 0.1)
        let body = SCNCylinder(radius: 0.32, height: 1.7); body.radialSegmentCount = 6; body.materials = [white]; let bn = SCNNode(geometry: body); bn.simdPosition = V3(0, 0.55, 0); n.addChildNode(bn)
        for dy in [-0.3, 0.3] as [Float] { let r = SCNTorus(ringRadius: 0.32, pipeRadius: 0.025); r.materials = [black]; let rn = SCNNode(geometry: r); rn.simdPosition = V3(0, 0.55 + dy * 2.6, 0); n.addChildNode(rn) }
        let tip = SCNCone(topRadius: 0.32, bottomRadius: 0, height: 0.6); tip.radialSegmentCount = 6; tip.materials = [white]; let tn = SCNNode(geometry: tip); tn.simdPosition = V3(0, -0.6, 0); n.addChildNode(tn)
        let lead = SCNCone(topRadius: 0.08, bottomRadius: 0, height: 0.16); lead.materials = [black]; let ln = SCNNode(geometry: lead); ln.simdPosition = V3(0, -0.82, 0); n.addChildNode(ln)
        let cap = SCNCylinder(radius: 0.33, height: 0.3); cap.materials = [black]; let cn = SCNNode(geometry: cap); cn.simdPosition = V3(0, 1.5, 0); n.addChildNode(cn)      // the eraser end
        sec.addChildNode(n)
        let o = Obstacle(.wall, x: 0, halfW: 0.45, z0: z - 0.35, z1: z + 0.35, y0: y, y1: y + 2.4)
        o.node = n; o.turns = false; o.motion = .sweep(amp: World.lane, rate: Dice.float(1.0, 1.5), phase: Dice.float(0, 6.28)); o.why = "Erased by a giant pencil"
        n.simdPosition = V3(0, y + 0.9, z); obstacles.append(o)
    }
    /// Code City: a column of code pouring down a lane, on and off. Through while it is quiet, or round.
    private func codeFall(_ sec: SCNNode, lane: Int, z: Float, y: Float, phase: Float) {
        let x = World.x(lane), n = SCNNode(); n.simdPosition = V3(x, y + 1.6, z); sec.addChildNode(n)
        for yaw in [0, Float.pi / 2] { let p = SCNPlane(width: 1.8, height: 3.2); p.materials = [codeFallMat]; let pn = SCNNode(geometry: p); pn.simdEulerAngles = V3(0, yaw, 0); pn.castsShadow = false; n.addChildNode(pn) }
        box(sec, w: 1.9, h: 0.08, l: 1.2, at: V3(x, y + 3.25, z), mat(0x0a1a0e), shadow: false); decal(sec, w: 1.8, l: 1.2, at: V3(x, y + 0.02, z), codeGlowMat)      // the pipe it pours from, and where it lands
        let o = Obstacle(.wall, x: x, halfW: 0.85, z0: z - 0.6, z1: z + 0.6, y0: y, y1: y + 3.2)
        o.node = n; o.motion = .timed(period: 2.6, on: 1.2, phase: phase); o.why = "Overwritten by falling code"
        obstacles.append(o)
    }
    private lazy var codeFallMat: SCNMaterial = { let img = Art.codeRain(256, 512, cols: 7, seed: 31, clear: true); let m = Art.material(img, lighting: .constant, emission: img, glow: 1.6, repeats: true); m.isDoubleSided = true; m.writesToDepthBuffer = false; m.blendMode = .add; return m }()
    private lazy var codeGlowMat: SCNMaterial = { let m = Art.material(UIColor(hex: 0x3aff6a, alpha: 0.18), lighting: .constant); m.blendMode = .add; m.writesToDepthBuffer = false; m.isDoubleSided = true; return m }()
    /// Code City: a glitch - a block of broken code jittering from side to side across the lanes. Go round it.
    private func glitch(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(), core = SCNNode(); n.addChildNode(core)
        let b = SCNBox(width: 1.7, height: 2.0, length: 1.0, chamferRadius: 0); b.materials = [Art.material(Art.codeCrate(), lighting: .constant, emission: Art.codeCrate(), glow: 0.9)]
        core.addChildNode(SCNNode(geometry: b))
        for k in 0..<4 { box(core, w: Dice.float(0.4, 1.0), h: 0.16, l: 1.06, at: V3(Dice.float(-0.5, 0.5), Dice.float(-0.9, 0.9), 0), lit(k % 2 == 0 ? 0x3aff6a : 0xff3aff, 1.8), shadow: false) }      // tears in it
        core.runAction(.repeatForever(.sequence([.moveBy(x: 0.12, y: 0, z: 0, duration: 0.05), .moveBy(x: -0.2, y: 0.05, z: 0, duration: 0.05), .moveBy(x: 0.08, y: -0.05, z: 0, duration: 0.05), .wait(duration: 0.3)])))
        sec.addChildNode(n)
        let o = Obstacle(.wall, x: 0, halfW: 0.9, z0: z - 0.5, z1: z + 0.5, y0: y, y1: y + 2.0)
        o.node = n; o.turns = false; o.motion = .sweep(amp: World.lane, rate: Dice.float(1.0, 1.4), phase: Dice.float(0, 6.28)); o.why = "Deleted by a glitch"
        n.simdPosition = V3(0, y + 1.0, z); obstacles.append(o)
    }

    /// The Starry Night: a swirl of the night sky come down onto the roof - cream, cobalt and chrome yellow curling in on itself and
    /// turning as it rolls from side to side across the lanes. Go round it.
    private func swirl(_ sec: SCNNode, z: Float, y: Float) {
        let n = SCNNode(), spin = SCNNode(); n.addChildNode(spin)
        for (k, r) in ([1.15, 0.8] as [CGFloat]).enumerated() {
            let disc = SCNPlane(width: r * 2, height: r * 2); disc.materials = [vortexMat]
            let dn = SCNNode(geometry: disc); dn.simdPosition = V3(0, 0, Float(k) * -0.06); dn.simdEulerAngles = V3(0, 0, Float(k) * 1.3); dn.castsShadow = false; spin.addChildNode(dn)
        }
        let back = SCNPlane(width: 2.3, height: 2.3); back.materials = [vortexMat]; let bn = SCNNode(geometry: back); bn.simdEulerAngles = V3(0, .pi, 0); bn.simdPosition = V3(0, 0, 0.05); spin.addChildNode(bn)
        spin.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -.pi * 2, duration: 2.4)))
        sec.addChildNode(n)
        let o = Obstacle(.wall, x: 0, halfW: 1.0, z0: z - 0.4, z1: z + 0.4, y0: y, y1: y + 2.3)
        o.node = n; o.turns = false; o.motion = .sweep(amp: World.lane, rate: Dice.float(0.9, 1.3), phase: Dice.float(0, 6.28)); o.why = "Swept away by a swirl of night sky"
        n.simdPosition = V3(0, y + 1.15, z); obstacles.append(o)
    }
    private lazy var vortexMat: SCNMaterial = { let m = Art.material(Art.swirlDisc, lighting: .constant, emission: Art.swirlDisc, glow: 0.9); m.isDoubleSided = true; m.writesToDepthBuffer = false; return m }()
    /// The Starry Night: a star let go of the sky, coming down on the ring of light painted on the roof.
    private func fallingStar(_ sec: SCNNode, lane: Int, z: Float, y: Float, v: Float) {
        let x = World.x(lane)
        decal(sec, w: 1.8, l: 1.8, at: V3(x, y + 0.03, z), targetMat)
        let n = SCNNode()
        let core = SCNSphere(radius: 0.42); core.segmentCount = 14; core.materials = [lit(0xf8d14c, 2.6)]; let cn = SCNNode(geometry: core); cn.simdPosition = V3(0, 0.6, 0); n.addChildNode(cn)
        for (r, hex) in [(0.7, 0xf7ce46), (0.95, 0xf5e68d)] as [(CGFloat, UInt32)] { let ring = SCNTorus(ringRadius: r, pipeRadius: 0.05); ring.materials = [lit(hex, 1.3)]; let rn = SCNNode(geometry: ring); rn.simdPosition = V3(0, 0.6, 0); rn.simdEulerAngles = V3(.pi / 2, 0, 0); rn.castsShadow = false; n.addChildNode(rn) }
        let tail = SCNCone(topRadius: 0.02, bottomRadius: 0.36, height: 3.2); tail.radialSegmentCount = 10; tail.materials = [lit(0xf5e68d, 0.8)]; let tn = SCNNode(geometry: tail); tn.simdPosition = V3(0, 2.4, 0); tn.opacity = 0.55; tn.castsShadow = false; n.addChildNode(tn)
        n.simdPosition = V3(x, y + 9, z); sec.addChildNode(n)
        let o = Obstacle(.wall, x: x, halfW: 0.7, z0: z - 0.6, z1: z + 0.6, y0: y, y1: y + 1.4); o.live = false
        o.node = n; o.motion = .drop(from: v * 0.95 + 2); o.why = "Hit by a falling star"
        obstacles.append(o)
    }
    private lazy var codeScreenMat: SCNMaterial = { let img = Art.codeRain(128, 96, cols: 12, seed: 5); return Art.material(img, lighting: .constant, emission: img, glow: 1.4) }()
    private lazy var canvasMat: SCNMaterial = { let m = Art.material(Art.skin("vgcanvas"), emission: Art.skin("vgcanvaslit"), glow: 0.8); return m }()

    // MARK: Rooftop furniture

    /// What stands about on the roofs, outside the lanes. `s` is the side of the roof it is on.
    private func prop(_ sec: SCNNode, _ k: Int, side s: Float, x: Float, y: Float, z: Float) {
        func ball(_ r: Float, _ m: SCNMaterial, at p: V3, squash: Float = 1) { let g = SCNSphere(radius: CGFloat(r)); g.segmentCount = 12; g.materials = [m]; let n = SCNNode(geometry: g); n.simdPosition = p; n.simdScale = V3(1, squash, 1); sec.addChildNode(n) }
        func cone(_ r: Float, _ h: Float, _ m: SCNMaterial, at p: V3) { let g = SCNCone(topRadius: 0, bottomRadius: CGFloat(r), height: CGFloat(h)); g.radialSegmentCount = 10; g.materials = [m]; let n = SCNNode(geometry: g); n.simdPosition = p; sec.addChildNode(n) }
        func chimney(_ brick: UInt32) { box(sec, w: 0.7, h: 1.1, l: 1.3, at: V3(x, y + 0.55, z), mat(brick)); for dz in [-0.4, 0, 0.4] as [Float] { tube(sec, r: 0.13, h: 0.42, at: V3(x, y + 1.3, z + dz), mat(0xb5673a)) } }
        switch (place, k) {
        case (.newYork, 0) where Models.has("aircon"): clutter(sec, side: s, x: x, y: y, z: z)
        case (.newYork, 0): box(sec, w: 1.0, h: 0.8, l: 1.3, at: V3(x, y + 0.4, z), metalMat, chamfer: 0.04); tube(sec, r: 0.36, h: 0.06, at: V3(x, y + 0.83, z), darkMat)      // an air-conditioning unit
        case (.newYork, 1): tube(sec, r: 0.5, h: 1.5, at: V3(x, y + 1.35, z), mat(0x8a6a4a)); cone(0.56, 0.45, mat(0x3a2f2a), at: V3(x, y + 2.32, z))                          // a water tank on legs
            for dx in [-0.32, 0.32] as [Float] { tube(sec, r: 0.05, h: 0.6, at: V3(x + dx, y + 0.3, z), darkMat) }
        case (.newYork, 3): tube(sec, r: 0.16, h: 0.9, at: V3(x, y + 0.45, z), metalMat)
        case (.tokyo, 0):                                                   // a vending machine, lit, facing the lanes
            box(sec, w: 0.7, h: 1.8, l: 0.9, at: V3(x, y + 0.9, z), mat(0xf4f6fa), chamfer: 0.03); box(sec, w: 0.04, h: 1.0, l: 0.7, at: V3(x - s * 0.36, y + 1.15, z), lit(0xbfe6ff, 1.2), shadow: false)
            box(sec, w: 0.04, h: 0.3, l: 0.7, at: V3(x - s * 0.36, y + 0.4, z), lit(0xff4d5e, 1.1), shadow: false)
        case (.tokyo, 1), (.beijing, 0):                                    // a paper lantern on a pole
            tube(sec, r: 0.04, h: 2.3, at: V3(x, y + 1.15, z), darkMat); ball(0.32, lit(0xff3a2a, 1.4), at: V3(x, y + 2.5, z), squash: 1.25)
            for dy in [-0.36, 0.36] as [Float] { tube(sec, r: 0.16, h: 0.06, at: V3(x, y + 2.5 + dy, z), mat(place == .tokyo ? 0x1a1a1a : 0xe0b04a)) }
        case (.tokyo, 3): box(sec, w: 0.26, h: 2.8, l: 0.26, at: V3(x, y + 1.6, z), lit([0xff3fa4, 0x35e0ff, 0xffd23f][Int(abs(z)) % 3], 1.6), shadow: false)                // a stick of neon
        case (.desMoines, 0):                                               // a stand of corn
            for (dx, dz) in [(0, 0), (0.3, 0.35), (-0.25, 0.3), (0.1, -0.4)] as [(Float, Float)] { tube(sec, r: 0.035, h: 2.0, at: V3(x + dx, y + 1.0, z + dz), mat(0x5a9a3a)); cone(0.09, 0.34, mat(0xf2c21a), at: V3(x + dx + 0.08, y + 1.35, z + dz)); box(sec, w: 0.5, h: 0.03, l: 0.1, at: V3(x + dx, y + 1.7, z + dz), mat(0x5a9a3a), shadow: false).simdEulerAngles = V3(0, dx * 5, 0.5) }
        case (.desMoines, 1):                                               // a farm windmill, turning
            tube(sec, r: 0.05, h: 3.0, at: V3(x, y + 1.5, z), metalMat)
            let fan = SCNNode(); fan.simdPosition = V3(x - s * 0.12, y + 3.0, z); fan.simdEulerAngles = V3(0, .pi / 2, 0); sec.addChildNode(fan)
            let rotor = SCNNode(); fan.addChildNode(rotor)
            for i in 0..<8 { let blade = SCNNode(); blade.simdEulerAngles = V3(0, 0, Float(i) * 0.785); box(blade, w: 0.16, h: 0.7, l: 0.02, at: V3(0, 0.42, 0), metalMat, shadow: false); rotor.addChildNode(blade) }
            rotor.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 6.283, duration: 2.2)))
        case (.desMoines, 2): tube(sec, r: 0.7, h: 1.7, at: V3(x, y + 0.85, z), mat(0xc8ccd2)); cone(0.76, 0.5, mat(0xa8adb6), at: V3(x, y + 1.95, z))                          // a grain bin
        case (.desMoines, 3):                                               // a little green tractor
            box(sec, w: 0.6, h: 0.5, l: 1.2, at: V3(x, y + 0.65, z), mat(0x2f8a3a), chamfer: 0.06); box(sec, w: 0.56, h: 0.5, l: 0.5, at: V3(x, y + 1.1, z + 0.3), mat(0x2f8a3a), chamfer: 0.06)
            for dz in [-0.38, 0.36] as [Float] { tube(sec, r: dz > 0 ? 0.42 : 0.26, h: 0.74, at: V3(x, y + (dz > 0 ? 0.42 : 0.26), z + dz), mat(0xf2c21a), sideways: true) }
        case (.beijing, 1): ball(0.4, mat(0xf2f4fa), at: V3(x, y + 0.45, z), squash: 1.1); tube(sec, r: 0.16, h: 0.4, at: V3(x, y + 1.0, z), mat(0xf2f4fa)); tube(sec, r: 0.41, h: 0.12, at: V3(x, y + 0.45, z), mat(0x2f5fa8))    // a blue-and-white vase
        case (.beijing, 2): tube(sec, r: 0.2, h: 2.4, at: V3(x, y + 1.2, z), mat(0xa63228)); box(sec, w: 0.6, h: 0.16, l: 0.6, at: V3(x, y + 2.48, z), mat(0xe0b04a))            // a red pillar capped in gold
        case (.beijing, 3) where Models.has("pachira_b"):                   // a little tree in a glazed planter
            box(sec, w: 0.7, h: 0.35, l: 0.5, at: V3(x, y + 0.18, z), mat(0x4a6a8a)); model(sec, "pachira_b", at: V3(x, y + 0.3, z), height: 1.7, yaw: Dice.float(0, 6.28))
        case (.beijing, 3): box(sec, w: 0.7, h: 0.35, l: 0.5, at: V3(x, y + 0.18, z), mat(0x4a6a8a)); tube(sec, r: 0.05, h: 0.7, at: V3(x, y + 0.7, z), mat(0x5a4030)); ball(0.45, mat(0x2f6a48), at: V3(x, y + 1.15, z), squash: 0.6)   // a potted pine
        case (.paris, 0): chimney(0x9aa0a8)                                 // a zinc chimney stack with its clay pots
        case (.paris, 1):                                                   // a café table under a red parasol
            tube(sec, r: 0.4, h: 0.05, at: V3(x, y + 0.75, z), mat(0xf4f4f0)); tube(sec, r: 0.035, h: 2.1, at: V3(x, y + 1.05, z), mat(0x2a2a2a)); cone(1.0, 0.45, mat(0xc8322a), at: V3(x, y + 2.2, z))
            for dz in [-0.62, 0.62] as [Float] { box(sec, w: 0.36, h: 0.45, l: 0.36, at: V3(x, y + 0.23, z + dz), mat(0x2f6a48), chamfer: 0.04) }
        case (.paris, 2), (.london, 1):                                     // a street lamp: cast iron, with its glass lantern lit at night
            if let n = model(sec, "lamp", at: V3(x, y, z), height: 3.3, yaw: -s * .pi / 2) {
                let glow = SCNSphere(radius: 0.13); glow.segmentCount = 8; glow.materials = [lit(0xffe2a8, 1.6)]
                let gn = SCNNode(geometry: glow); gn.simdPosition = V3(0, 2.98, 0); gn.castsShadow = false; n.addChildNode(gn)
                break
            }
            tube(sec, r: 0.05, h: 2.6, at: V3(x, y + 1.3, z), mat(place == .paris ? 0x24503c : 0x1a1a1c)); box(sec, w: 0.3, h: 0.36, l: 0.3, at: V3(x, y + 2.75, z), lit(0xffe2a8, 1.6), shadow: false); cone(0.24, 0.2, mat(0x1a1a1c), at: V3(x, y + 3.02, z))
        case (.paris, 3): box(sec, w: 0.5, h: 0.4, l: 1.3, at: V3(x, y + 0.2, z), mat(0x556270)); for (i, dz) in ([-0.4, 0, 0.4] as [Float]).enumerated() { ball(0.24, mat([0xff6fa0, 0xff4a5a, 0xffd23f][i]), at: V3(x, y + 0.52, z + dz)) }      // a window box in flower
        case (.london, 0): tube(sec, r: 0.3, h: 1.25, at: V3(x, y + 0.72, z), mat(0xc8102e)); tube(sec, r: 0.34, h: 0.12, at: V3(x, y + 0.06, z), mat(0x1a1a1c)); ball(0.31, mat(0xc8102e), at: V3(x, y + 1.36, z), squash: 0.45)   // a pillar box
        case (.london, 2):                                                  // a guardsman at his post: red tunic, bearskin
            box(sec, w: 0.44, h: 0.72, l: 0.3, at: V3(x, y + 1.2, z), mat(0xc8102e), chamfer: 0.06); box(sec, w: 0.4, h: 0.84, l: 0.26, at: V3(x, y + 0.42, z), mat(0x1a1a22), chamfer: 0.04)
            box(sec, w: 0.46, h: 0.07, l: 0.32, at: V3(x, y + 0.98, z), mat(0xf4f4f0), shadow: false); ball(0.15, mat(0xe8b88a), at: V3(x, y + 1.68, z)); ball(0.2, mat(0x101012), at: V3(x, y + 1.9, z), squash: 1.5)
        case (.london, 3): chimney(0x8a5a48)                                // a brick chimney stack
        case (.cairo, 0) where Models.has("quiver"):                        // a palm-like tree in a clay pot
            tube(sec, r: 0.34, h: 0.45, at: V3(x, y + 0.22, z), mat(0xb5673a)); model(sec, "quiver", at: V3(x, y + 0.4, z), height: 2.5, yaw: Dice.float(0, 6.28))
        case (.cairo, 0):                                                   // a date palm in a pot
            tube(sec, r: 0.3, h: 0.4, at: V3(x, y + 0.2, z), mat(0xb5673a)); tube(sec, r: 0.08, h: 2.4, at: V3(x, y + 1.5, z), mat(0x8a6a44))
            for k in 0..<6 { let a = Float(k) * 1.047; box(sec, w: 1.0, h: 0.04, l: 0.22, at: V3(x + cos(a) * 0.45, y + 2.62, z + sin(a) * 0.45), mat(0x3a8a4a), shadow: false).simdEulerAngles = V3(0, -a, -0.45) }
        case (.cairo, 1):                                                   // a satellite dish
            tube(sec, r: 0.04, h: 0.9, at: V3(x, y + 0.45, z), darkMat); tube(sec, r: 0.55, h: 0.06, at: V3(x, y + 1.0, z), mat(0xdcdcd8)).simdEulerAngles = V3(0.9, 0, s * 0.5)
        case (.cairo, 2):                                                   // a pigeon loft on stilts, the kind every Cairo roof has
            for (dx, dz) in [(-0.3, -0.3), (0.3, -0.3), (-0.3, 0.3), (0.3, 0.3)] as [(Float, Float)] { box(sec, w: 0.07, h: 2.0, l: 0.07, at: V3(x + dx, y + 1.0, z + dz), mat(0x8a6a44)) }
            box(sec, w: 0.9, h: 0.9, l: 0.9, at: V3(x, y + 2.45, z), mat(0x4a9a8a), chamfer: 0.03); box(sec, w: 0.94, h: 0.1, l: 0.94, at: V3(x, y + 2.6, z), mat(0xe8d8a0), shadow: false)
        case (.cairo, 3):                                                   // a brass lantern with coloured glass, lit
            tube(sec, r: 0.04, h: 1.7, at: V3(x, y + 0.85, z), mat(0x8a6a2a)); box(sec, w: 0.3, h: 0.42, l: 0.3, at: V3(x, y + 1.95, z), lit(0xffb04a, 1.6), chamfer: 0.06, shadow: false); cone(0.22, 0.22, mat(0xc89a3a), at: V3(x, y + 2.27, z))
        case (.lineCity, _):                                                // drawings stood up on the roof: a tree, a lamp-post, a sign, a tree
            let p = SCNPlane(width: 2.4, height: 2.4); p.materials = [lineCutMat(["tree", "lamp", "sign", "tree"][k % 4])]
            let pn = SCNNode(geometry: p); pn.simdPosition = V3(x, y + 1.2, z); let c = SCNBillboardConstraint(); c.freeAxes = .Y; pn.constraints = [c]; sec.addChildNode(pn)
        case (.codeCity, 0):                                                // a server rack, its lights blinking
            box(sec, w: 0.7, h: 2.0, l: 0.9, at: V3(x, y + 1.0, z), mat(0x0a0e0c), chamfer: 0.02)
            for r in 0..<8 { for c in 0..<3 where (r * 3 + c + Int(abs(z))) % 3 != 0 { box(sec, w: 0.04, h: 0.04, l: 0.06, at: V3(x - s * 0.36, y + 0.25 + Float(r) * 0.22, z - 0.25 + Float(c) * 0.25), lit((r + c) % 4 == 0 ? 0xff3a3a : 0x3aff6a, 2.4), shadow: false) } }
        case (.codeCity, 1):                                                // an old monitor on a crate, green text on black
            box(sec, w: 0.6, h: 0.6, l: 0.6, at: V3(x, y + 0.3, z), mat(0x1a1e1c)); box(sec, w: 0.62, h: 0.5, l: 0.66, at: V3(x, y + 0.85, z), mat(0xc8c4b4), chamfer: 0.04)
            let scr = SCNPlane(width: 0.5, height: 0.38); scr.materials = [codeScreenMat]; let sn = SCNNode(geometry: scr); sn.simdPosition = V3(x - s * 0.32, y + 0.86, z); sn.simdEulerAngles = V3(0, -s * .pi / 2, 0); sec.addChildNode(sn)
        case (.codeCity, 2):                                                // the two pills on a pedestal: red, and blue
            tube(sec, r: 0.22, h: 0.9, at: V3(x, y + 0.45, z), mat(0x14181a))
            for (dz, hex) in [(-0.1, 0xff2a2a), (0.1, 0x2a6aff)] as [(Float, UInt32)] { let c = SCNCapsule(capRadius: 0.05, height: 0.2); c.materials = [lit(hex, 1.6)]; let cn = SCNNode(geometry: c); cn.simdPosition = V3(x, y + 0.96, z + dz); cn.simdEulerAngles = V3(0, 0, .pi / 2); sec.addChildNode(cn) }
        case (.codeCity, 3):                                                // a phone booth, its light on: the way out
            box(sec, w: 0.9, h: 2.3, l: 0.9, at: V3(x, y + 1.15, z), mat(0x1a3a22), chamfer: 0.03); box(sec, w: 0.92, h: 1.4, l: 0.7, at: V3(x, y + 1.25, z), lit(0x9affb0, 0.6), shadow: false)
            box(sec, w: 0.94, h: 0.14, l: 0.92, at: V3(x, y + 2.2, z), lit(0x3aff6a, 1.8), shadow: false)
        case (.starryNight, 0):                                             // an easel with the night on it, half painted
            for (dx, dz, tilt) in [(-0.35, 0.15, 0.12), (0.35, 0.15, -0.12), (0, -0.35, 0)] as [(Float, Float, Float)] { tube(sec, r: 0.035, h: 2.0, at: V3(x + dx, y + 1.0, z + dz), mat(0x7a4a24)).simdEulerAngles = V3(dz * 0.5, 0, tilt) }
            let c = SCNBox(width: 0.06, height: 0.9, length: 1.2, chamferRadius: 0); c.materials = [mat(0xe8e0c8), canvasMat, mat(0xe8e0c8), canvasMat, mat(0xe8e0c8), mat(0xe8e0c8)]
            let cn = SCNNode(geometry: c); cn.simdPosition = V3(x, y + 1.45, z); cn.simdEulerAngles = V3(0, 0, -s * 0.1); sec.addChildNode(cn)
        case (.starryNight, 1):                                             // sunflowers in a yellow jug
            tube(sec, r: 0.22, h: 0.5, at: V3(x, y + 0.25, z), mat(0xe0b040))
            for k in 0..<5 {
                let a = Float(k) * 1.26, fx = x + cos(a) * 0.25, fz = z + sin(a) * 0.25, fy = y + 0.95 + Float(k % 2) * 0.22
                tube(sec, r: 0.02, h: fy - y - 0.4, at: V3((x + fx) / 2, (y + 0.4 + fy) / 2, (z + fz) / 2), mat(0x4a7a2a))
                let head = SCNCylinder(radius: 0.17, height: 0.05); head.materials = [mat(0xf2b62a)]; let hn = SCNNode(geometry: head); hn.simdPosition = V3(fx, fy, fz); hn.simdEulerAngles = V3(0, 0, -s * 1.2); sec.addChildNode(hn)
                let eye = SCNCylinder(radius: 0.08, height: 0.07); eye.materials = [mat(0x6a3a1a)]; let en = SCNNode(geometry: eye); en.simdPosition = V3(fx, fy, fz); en.simdEulerAngles = V3(0, 0, -s * 1.2); sec.addChildNode(en)
            }
        case (.starryNight, 2):                                             // his yellow chair, with the pipe left on the seat
            for (dx, dz) in [(-0.22, -0.22), (0.22, -0.22), (-0.22, 0.22), (0.22, 0.22)] as [(Float, Float)] { tube(sec, r: 0.035, h: 0.5, at: V3(x + dx, y + 0.25, z + dz), mat(0xd9a441)) }
            box(sec, w: 0.52, h: 0.06, l: 0.52, at: V3(x, y + 0.52, z), mat(0xc8902a)); for dz in [-0.22, 0.22] as [Float] { tube(sec, r: 0.035, h: 0.6, at: V3(x + s * 0.22, y + 0.82, z + dz), mat(0xd9a441)) }
            for dy in [0.7, 0.92] as [Float] { box(sec, w: 0.04, h: 0.05, l: 0.48, at: V3(x + s * 0.22, y + dy, z), mat(0xd9a441)) }
            tube(sec, r: 0.03, h: 0.2, at: V3(x, y + 0.6, z), mat(0x4a2a1a)).simdEulerAngles = V3(0, 0, .pi / 2)
        case (.starryNight, 3):                                             // a lantern of the café terrace on its post
            tube(sec, r: 0.05, h: 2.4, at: V3(x, y + 1.2, z), mat(0x1d2c5a)); box(sec, w: 0.36, h: 0.46, l: 0.36, at: V3(x, y + 2.55, z), lit(0xffc85a, 1.9), chamfer: 0.04)
            let cap = SCNPyramid(width: 0.48, height: 0.22, length: 0.48); cap.materials = [mat(0x1d2c5a)]; let pn = SCNNode(geometry: cap); pn.simdPosition = V3(x, y + 2.78, z); sec.addChildNode(pn)
        case (.glass, 0):                                                   // quartz growing out of the roof: clear, smoky, milky
            for k in 0..<4 {
                let a = Float(k) * 1.7, hh = Dice.float(0.6, 1.4), r = Dice.float(0.12, 0.2), m = mat([Art.GL.clear, Art.GL.smoke, Art.GL.frost][k % 3])
                let c = SCNCylinder(radius: CGFloat(r), height: CGFloat(hh)); c.radialSegmentCount = 6; c.materials = [m]
                let cn = SCNNode(geometry: c); cn.simdPosition = V3(x + cos(a) * 0.25, y + hh / 2, z + sin(a) * 0.25); cn.simdEulerAngles = V3(sin(a) * 0.3, 0, cos(a) * 0.3); sec.addChildNode(cn)
                let tip = SCNCone(topRadius: 0, bottomRadius: CGFloat(r), height: CGFloat(r * 1.8)); tip.radialSegmentCount = 6; tip.materials = [m]
                let tn = SCNNode(geometry: tip); tn.simdPosition = V3(0, hh / 2 + r * 0.9, 0); cn.addChildNode(tn)
            }
        case (.glass, 1):                                                   // a lamp: a glass globe on a glass post, lit
            tube(sec, r: 0.05, h: 2.3, at: V3(x, y + 1.15, z), mat(0xe8f8ff)); ball(0.2, lit(0xfff4d8, 1.6), at: V3(x, y + 2.5, z)); ball(0.32, mat(0xffffff), at: V3(x, y + 2.5, z))
        case (.glass, 2):                                                   // a vase of glass flowers, frosted
            tube(sec, r: 0.22, h: 0.7, at: V3(x, y + 0.35, z), mat(Art.GL.edge))
            for k in 0..<3 { let dx = Float(k - 1) * 0.16; tube(sec, r: 0.02, h: 0.8, at: V3(x + dx, y + 1.0, z), mat(Art.GL.clear)); ball(0.13, lit(0xf2f6f6, 0.3), at: V3(x + dx, y + 1.45, z)) }
        case (.glass, 3):                                                   // glass blocks piled up: clear, green-edged, smoked
            for k in 0..<3 { box(sec, w: 0.6, h: 0.6, l: 0.6, at: V3(x + Float(k % 2) * 0.1, y + 0.3 + Float(k) * 0.6, z), mat([Art.GL.clear, Art.GL.edge, Art.GL.smoke][k]), chamfer: 0.04) }
        default:                                                            // an aerial with a warning light, anywhere
            tube(sec, r: 0.035, h: 3.4, at: V3(x, y + 1.7, z), darkMat); ball(0.09, redMat, at: V3(x, y + 3.45, z))
        }
    }

    private func building(_ sec: SCNNode, z0: Float, len: Float, y: Float, stripeStart: Bool, stripeEnd: Bool, bare: Bool = false) {
        let b = SCNNode(geometry: Art.block(w: World.width, h: max(5, y - (baseY - drop) + 2), l: len, top: roofMat, side: facadeMats[count % facadeMats.count], topTile: World.width))
        b.simdPosition = V3(0, y, z0); b.castsShadow = drop < 30; sec.addChildNode(b)       // over low ground the course throws its own shadow across the yard or the field beside it
        for s in [-1, 1] as [Float] { box(sec, w: 0.3, h: 0.42, l: len, at: V3(s * (World.width / 2 - 0.15), y + 0.21, z0 + len / 2), parapetMat, shadow: false) }
        if stripeStart { decal(sec, w: World.width - 0.6, l: 0.7, at: V3(0, y + 0.015, z0 + 0.4), hazardEdge) }
        if stripeEnd { decal(sec, w: World.width - 0.6, l: 0.7, at: V3(0, y + 0.015, z0 + len - 0.4), hazardEdge) }
        if bare { return }
        // rooftop clutter, kept outside the lanes
        var z = z0 + Dice.float(2, 6)
        while z < z0 + len - 2 {
            let s: Float = Dice.bool() ? 1 : -1, x = s * (World.width / 2 - 0.8)
            switch Dice.int(0...8) {
            case 0...3: prop(sec, Dice.int(0...3), side: s, x: x, y: y, z: z)
            case 7, 8: clutter(sec, side: s, x: x, y: y, z: z)
            case 4 where count > 0, 5 where count > 0:                      // one of his photos on a stand, turned to face him as he runs up (not on the start roof: the menu would see its back)
                photo(sec, size: 2.9, at: V3(s * (World.width / 2 - 0.3), y + 2.8, z), yaw: .pi + s * 0.95)
                tube(sec, r: 0.06, h: 1.4, at: V3(s * (World.width / 2 - 0.3), y + 0.7, z), darkMat)
            default:                                                        // neon sign angled back at the runner
                let p = SCNPlane(width: 3.6, height: 1.12); p.materials = [Dice.pick(signMats)]
                let n = SCNNode(geometry: p); n.simdPosition = V3(s * (World.width / 2 - 0.25), y + 2.5, z); n.simdEulerAngles = V3(0, .pi + s * 0.95, 0); n.castsShadow = false; sec.addChildNode(n)
                p.firstMaterial?.isDoubleSided = true
                tube(sec, r: 0.05, h: 2.0, at: V3(s * (World.width / 2 - 0.25), y + 1.0, z), darkMat)
            }
            z += Dice.float(5, 11)
        }
    }

    // MARK: City doors

    /// A doorway in one lane of an otherwise ordinary roof: the leaves stand shut until he is close, the picture in it is the city beyond,
    /// and arrows and coins on the roof lead to it. The other two lanes run past it.
    /// The cities a door may lead to: the ones he has unlocked, other than the one he is in.
    /// (Since 1.1, his wish: "completely random, and the worlds too". Until then a door led only to a city he owned - for a new
    /// player always the same two - and only to the first half of a pair. Now it may lead to any place there is, his or not, the art
    /// worlds among them (Thermal City, The Song Is the World…): anywhere but where he is, its other half (the switch goes there), and
    /// the Last Run's world. A visit through a door owns nothing: the next run starts in his own city again.)
    private func doorChoices() -> [Int] {
        let here = place.rawValue, twin = Theme.partner(here)
        return Theme.all.indices.filter { $0 != here && $0 != twin && $0 != Place.lastRun.rawValue }
    }
    private func spawnDoor() {
        let v = World.speed(at: cursorZ), sec = SCNNode(), z0 = cursorZ, y = cursorY, half = World.width / 2, H: Float = 4.3, W: Float = World.lane
        let zd = z0 + v * 1.6 + 8, len = zd - z0 + v * 1.7 + 8                // room to see it coming and pick a lane, and room beyond it to find his feet in the new city
        let lane = anyLane(), x = World.x(lane)
        let all = doorChoices(), fresh = all.filter { !doorSeen.contains($0) }
        var to = Dice.pick(fresh.isEmpty ? all : fresh)                     // anywhere but where he is - and no place this run has already been offered a door to, till every place has had one
        doorSeen.insert(to)
        #if DEBUG
        if let t = World.doorTo, t != (Theme.all.firstIndex { $0.place == place } ?? -1) { to = t }      // `-doorTo N` (testing): every door leads there
        #endif
        let t = Theme.all[to]
        roofs.append(Roof(z0: z0, z1: z0 + len, y: y, xMin: -half, xMax: half))
        Dice.art { building(sec, z0: z0, len: len, y: y, stripeStart: false, stripeEnd: true, bare: true) }
        for k in 0..<4 { decal(sec, w: 1.5, l: 1.5, at: V3(x, y + 0.02, zd - 5 - Float(k) * 3.2), floorArrow) }
        orbLine(sec, lane: lane, z: zd - 7, n: 5, y: y + 0.9, step: 2)       // coins lead in
        // The way up to the door is an ordinary stretch of course (his wish): a row or two of the usual obstacles, the last far enough
        // back to get across into the door's lane - and beside the door itself crates, so it stands in a row of obstacles of its own.
        var zo = z0 + 5
        while zo < zd - (v * 0.5 + 12) {
            switch Dice.int(0...4) {
            case 0: for l in Dice.shuffled(World.lanes).prefix(Dice.int(1...2)) { low(sec, lane: l, z: zo, y: y) }
            case 1: bar(sec, z: zo, y: y)
            case 2: for l in World.lanes { hurdle(sec, lane: l, z: zo, y: y) }
            case 3: drone(sec, z: zo, y: y)
            default: wallRow(sec, z: zo, y: y, free: [lane, Dice.pick(World.lanes.filter { $0 != lane })])
            }
            orbArc(sec, lane: lane, z: zo, v: v, y: y)
            zo += v * 0.75 + 8
        }
        for l in World.lanes where l != lane { low(sec, lane: l, z: zd - 1.6, y: y) }
        let stone = mat(0x2b3050), gold = lit(0xffd23f, 1.5)
        for s in [-1, 1] as [Float] {
            box(sec, w: 0.36, h: H + 0.95, l: 0.5, at: V3(x + s * (W / 2 + 0.06), y + (H + 0.95) / 2, zd), stone, shadow: false)
            box(sec, w: 0.07, h: H, l: 0.54, at: V3(x + s * (W / 2 - 0.115), y + H / 2, zd), gold, shadow: false)
        }
        box(sec, w: W + 0.84, h: 0.95, l: 0.5, at: V3(x, y + H + 0.475, zd), stone, shadow: false)
        box(sec, w: W - 0.2, h: 0.07, l: 0.54, at: V3(x, y + H - 0.02, zd), gold, shadow: false)
        // the board over the door and the picture in the doorway are painted off to one side and put up when they are ready
        let sm = Art.material(UIColor(hex: 0x0d1024), lighting: .constant), pm = Art.material(UIColor(hex: t.a.fog), lighting: .constant)
        let board = SCNPlane(width: 4.4, height: 0.73); board.materials = [sm]
        let bn = SCNNode(geometry: board); bn.simdPosition = V3(x, y + H + 1.38, zd - 0.05); bn.simdEulerAngles = V3(0, .pi, 0); bn.castsShadow = false; sec.addChildNode(bn)
        let pic = SCNPlane(width: CGFloat(W - 0.2), height: CGFloat(H)); pic.materials = [pm]
        let view = SCNNode(geometry: pic); view.simdPosition = V3(x, y + H / 2, zd); view.simdEulerAngles = V3(0, .pi, 0); view.castsShadow = false; sec.addChildNode(view)
        let badge = SCNPlane(width: 1.3, height: 1.3), bm = Art.material(Art.badge(t.icon, color: 0xffd23f), lighting: .constant); bm.isDoubleSided = true; badge.materials = [bm]      // the city's emblem, floating over it
        let gn = SCNNode(geometry: badge); gn.simdPosition = V3(x, y + H + 2.55, zd); gn.constraints = [SCNBillboardConstraint()]; gn.castsShadow = false; sec.addChildNode(gn)
        gn.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.25, z: 0, duration: 0.7), .moveBy(x: 0, y: -0.25, z: 0, duration: 0.7)])))
        DispatchQueue.global(qos: .userInitiated).async {
            let sign = Art.doorSign(t), scene = Art.doorView(t)
            DispatchQueue.main.async { sm.diffuse.contents = sign; pm.diffuse.contents = scene }
        }
        var hinges: [SCNNode] = []
        let leafW = (W - 0.2) / 2
        for s in [1, -1] as [Float] {                                       // two leaves, hung on the posts, that will swing away from him
            let hinge = SCNNode(); hinge.simdPosition = V3(x + s * leafW, y + H / 2, zd - 0.12); sec.addChildNode(hinge)
            let g = SCNBox(width: CGFloat(leafW), height: CGFloat(H), length: 0.12, chamferRadius: 0); g.materials = [leafMat]
            let leaf = SCNNode(geometry: g); leaf.simdPosition = V3(-s * leafW / 2, 0, 0); leaf.castsShadow = false; hinge.addChildNode(leaf)
            let ring = SCNTorus(ringRadius: 0.15, pipeRadius: 0.03); ring.materials = [gold]
            let rn = SCNNode(geometry: ring); rn.simdPosition = V3(-s * (leafW - 0.26), -0.5, -0.09); rn.simdEulerAngles = V3(.pi / 2, 0, 0); rn.castsShadow = false; hinge.addChildNode(rn)
            hinges.append(hinge)
        }
        let d = Door(z: zd, theme: to, lane: lane, y: y, top: H, view: view, hinges: hinges, gen: serial, end: z0 + len)
        cursorZ = z0 + len; count += 1; nextDoor = cursorZ + Dice.float(World.doorGap.lowerBound, World.doorGap.upperBound)
        d.state = (cursorZ, cursorY, count, freeLane, nextPower, lastPower, nextLetter, letterCursor, warpCheck, nextDoor)
        d.more = (nextTrain, nextFlip, powerDeck, doorSeen)
        doors.append(d)
        city.addChildNode(sec); sections.append(Sec(node: sec, zEnd: cursorZ))
    }

    /// A paired city turning into its other half where he stands (Game.switchHalf): no door - the course from the first stretch ending
    /// 30 m ahead of him on is taken up and laid again the other half's way (the builder goes back to where it stood there), and the
    /// ground of the new half is set under the roofs as they are. The stretch he is on, and the one after, stay as they were laid.
    func switchCity(to i: Int, at playerZ: Float) {
        let t = Theme.all[i]
        if warps.allSatisfy({ $0.z1 < playerZ }), let k = sections.firstIndex(where: { $0.zEnd >= playerZ + 30 && $0.after != nil }), let back = sections[k].after {
            takeUp(after: sections[k].gen, z: sections[k].zEnd)
            (cursorZ, cursorY, count, freeLane, nextPower, lastPower, nextLetter, letterCursor, warpCheck, nextDoor) = back
            if Dice.course != nil { serial = sections[k].gen; (nextTrain, nextFlip, powerDeck, doorSeen) = sections[k].more }      // (a SAME RUN: laid again under the same numbers, as past a door - see `enter`)
            testHellDone = cursorZ > World.testHellAt; testHeavenDone = cursorZ > World.testHeavenAt; testBruceDone = cursorZ > World.testBruceAt
        }
        place = t.place; drop = t.drop; band = t.band; baseY = cursorY
        spawnOne(); streaming = true                                        // the rest of the way follows a stretch a frame
    }
    /// Everything laid after stretch `gen` (which ends at `z`) taken up, as at a door he goes through.
    private func takeUp(after gen: Int, z: Float) {
        if let p = photoDrop, p.p.z > z { clearPhotoDrop() }
        if let p = itemDrop, p.p.z > z { clearItemDrop() }
        sections.removeAll { s in if s.gen > gen { s.node.removeFromParentNode() }; return s.gen > gen }
        roofs.removeAll { $0.gen > gen }; walls.removeAll { $0.gen > gen }; hints.removeAll { $0.gen > gen }; obstacles.removeAll { $0.gen > gen }
        func gone(_ n: SCNNode) -> Bool { var k = n; while let p = k.parent { if p === root { return false }; k = p }; return true }
        orbs.removeAll { gone($0.node) }; letters.removeAll { gone($0.node) }; pickups.removeAll { gone($0.node) }
        doors.removeAll { $0.z > z }
    }

    /// Swings a door's leaves open, away from him.
    func open(_ d: Door) {
        d.open = true
        for (i, h) in d.hinges.enumerated() { let a = SCNAction.rotateTo(x: 0, y: i == 0 ? 1.85 : -1.85, z: 0, duration: 0.45); a.timingMode = .easeOut; h.runAction(a) }
    }

    /// He ran past it: the door is left standing behind him and the city goes on.
    func skip(_ d: Door) { doors.removeAll { $0 === d } }

    /// He went through. The picture in the doorway is taken down at once (the camera, a few metres behind him, must not be left staring at
    /// it), and everything laid beyond the door's own roof - furnished for the city he has left - is taken up and laid again for the new one.
    func enter(_ d: Door) {
        d.view.isHidden = true; doors.removeAll()
        if let p = photoDrop, p.p.z > d.z { clearPhotoDrop() }
        if let p = itemDrop, p.p.z > d.z { clearItemDrop() }
        sections.removeAll { s in if s.gen > d.gen { s.node.removeFromParentNode() }; return s.gen > d.gen }
        roofs.removeAll { $0.gen > d.gen }; walls.removeAll { $0.gen > d.gen }; hints.removeAll { $0.gen > d.gen }; obstacles.removeAll { $0.gen > d.gen }
        warps.removeAll { $0.z0 >= d.end - 1 }
        func gone(_ n: SCNNode) -> Bool { var k = n; while let p = k.parent { if p === root { return false }; k = p }; return true }      // its roof has just been taken up
        orbs.removeAll { gone($0.node) }; letters.removeAll { gone($0.node) }; pickups.removeAll { gone($0.node) }
        (cursorZ, cursorY, count, freeLane, nextPower, lastPower, nextLetter, letterCursor, warpCheck, nextDoor) = d.state
        warpLeft = 0; afterWarp = false; realm = .tunnel; realmChunk = 0
        testHellDone = cursorZ > World.testHellAt; testHeavenDone = cursorZ > World.testHeavenAt; testBruceDone = cursorZ > World.testBruceAt      // a test gate laid beyond the door went with it: lay it again
        let t = Theme.all[d.theme]
        place = t.place; drop = t.drop; band = t.band; baseY = d.y         // the new city's ground lies its own distance below the roof the door stands on
        if Dice.course != nil { serial = d.gen; (nextTrain, nextFlip, powerDeck, doorSeen) = d.more }                            // (a SAME RUN: the stretches laid again take the numbers of the ones taken up, so the course past a door is the same however far ahead it had been laid - review, 2026-12-08)
        while cursorZ < d.z + 70 { spawnOne() }                            // enough to run into; the rest follows a stretch a frame
        streaming = true
    }

    /// Lays the next stretch of course and marks everything in it with the number of that stretch, so that it can be found again.
    private func spawnOne() {
        serial += 1
        let r = roofs.count, w = walls.count, h = hints.count, s = sections.count
        let o0 = obstacles.count, b0 = orbs.count
        Dice.onCourse(serial) { spawnSection() }                            // (a SAME RUN lays each stretch from the course's own stream, GAMEPLAY-10 B1)
        if Game.logTricks, Dice.course != nil, serial <= 40 {              // (testing: what a SAME RUN laid, to set two runs side by side)
            var h: UInt64 = 1469598103934665603
            for o in obstacles[o0...] { h = (h ^ UInt64(bitPattern: Int64((o.x * 10).rounded()) &+ Int64((o.z0 * 10).rounded()) &* 31 &+ Int64((o.y1 * 10).rounded()) &* 977)) &* 1099511628211 }
            for o in orbs[b0...] { h = (h ^ UInt64(bitPattern: Int64((o.p.x * 10).rounded()) &+ Int64((o.p.z * 10).rounded()) &* 31)) &* 1099511628211 }
            NSLog("BR course stretch %d: to %dm, %d obstacles, %d orbs, mark %llx", serial, Int(cursorZ), obstacles.count - o0, orbs.count - b0, h)
        }
        for i in r..<roofs.count { roofs[i].gen = serial }
        for i in w..<walls.count { walls[i].gen = serial }
        for i in h..<hints.count { hints[i].gen = serial }
        for i in s..<sections.count { sections[i].gen = serial }
        for o in obstacles where o.gen == 0 { o.gen = serial }
        if sections.count > s, warpLeft <= 0, !afterWarp {
            sections[sections.count - 1].after = (cursorZ, cursorY, count, freeLane, nextPower, lastPower, nextLetter, letterCursor, warpCheck, nextDoor)
            sections[sections.count - 1].more = (nextTrain, nextFlip, powerDeck, doorSeen)
        }
    }

    // MARK: Generation

    private func spawnSection() {
        if warpLeft > 0 { if realm == .tunnel { spawnTunnel() } else { spawnRealm() }; return }
        var ring: Realm?
        while cursorZ >= warpCheck {                                        // one roll for every 100 m: the time tunnel, or (further on) Heaven or Hell
            warpCheck += 100
            let u = Dice.unit(), late = cursorZ >= World.realmFrom
            var edge = World.warpChance
            if u < edge { ring = .tunnel; continue }
            if late { edge += World.heavenChance; if u < edge { ring = .heaven; continue }; edge += World.hellChance; if u < edge { ring = .hell; continue } }
            if realmsOpen { edge += World.bruceChance; if u < edge { ring = .bruce; continue } }     // his own world: the three words are all it asks
        }
        if World.realmTest {                                                // testing: Hell at 500 m and Heaven at 1500 m, every run
            if !testHellDone, cursorZ >= World.testHellAt { testHellDone = true; ring = .hell }
            else if !testHeavenDone, cursorZ >= World.testHeavenAt { testHeavenDone = true; ring = .heaven }
        }
        if World.bruceTest, !testBruceDone, cursorZ >= World.testBruceAt { testBruceDone = true; ring = .bruce }      // testing: his own world at 500 m, every run
        if let r = ring, count > 5 { beginTunnel(r); return }
        if cursorZ >= nextDoor && count > 5 && !afterWarp && doorChoices().count > 0 { spawnDoor(); return }
        let n = count, v = World.speed(at: cursorZ), sec = SCNNode(), edge = cursorZ
        enum Link { case flat, gap, up, down, wallrun, rail, pad, bigGap, upHigh }
        var link = Link.flat
        let m = tutorial ? n : n + 5                                        // once he knows the moves, everything is in play almost straight away
        let home = afterWarp; afterWarp = false                             // straight out of the tunnel: the roof carries on level, with room to find his feet
        if home { link = .flat } else if tutorial && n == 4 { link = .gap } else if m > 4 && n > 0 {
            let r = Dice.unit()
            if r < 0.07 { link = .flat } else if r < 0.30 { link = .gap } else if r < 0.41 { link = .up } else if r < 0.53 { link = .down }
            else if r < 0.65 && m > 5 { link = .wallrun } else if r < 0.76 && m > 6 { link = .rail } else if r < 0.85 && m > 7 { link = .pad }
            else if r < 0.94 && m > 8 { link = .bigGap } else if m > 8 { link = .upHigh } else { link = .gap }
        }
        let over = cursorY - baseY                                          // too high above the ground for this city, or too near it: the next step goes the other way
        if over > band.upperBound, link == .up || link == .upHigh || link == .pad { link = .down } else if over < band.lowerBound, link == .down { link = .up }
        // A launch pad only works if he is on the roof when he reaches it. A jump over something near the end of this roof would carry him
        // clean over the pad and into the wall of the higher roof beyond, so with anything that close to the edge it is a plain gap instead.
        if link == .pad, obstacles.contains(where: { $0.kind != .pad && $0.z1 > edge - (v * 0.7 + 3) }) { link = .gap }
        var gap: Float = 0, dy: Float = 0
        switch link {
        case .flat: break
        case .gap:
            gap = v * Dice.float(0.30, 0.42)
            orbArc(sec, lane: anyLane(), z: edge + gap / 2, v: v, y: cursorY)
            if n == 4 { hints.append(Hint(z0: edge - v * 1.9, z1: edge, text: "JUMP THE GAP")) }
        case .bigGap:                                                      // one jump will not make it: jump, then jump again in the air
            gap = v * Dice.float(0.74, 0.88)
            orbArc(sec, lane: anyLane(), z: edge + gap / 2, v: v, y: cursorY, rise: 2.4, span: 0.44)
            for l in World.lanes { for back in [2.2, 4.4] as [Float] { decal(sec, w: 1.3, l: 1.3, at: V3(World.x(l), cursorY + 0.02, edge - back), floorArrow) } }
            hints.append(Hint(z0: edge - v * 2.0, z1: edge, text: "DOUBLE JUMP!"))
        case .up:
            gap = v * Dice.float(0.2, 0.3); dy = Dice.float(0.7, 1.25)
        case .upHigh:                                                      // a tall step: flip up onto it, or scramble up the ledge
            gap = v * Dice.float(0.2, 0.27); dy = Dice.float(1.9, 2.4)
            orbArc(sec, lane: anyLane(), z: edge + gap * 0.6, v: v, y: cursorY + 1.0, rise: 1.7, span: 0.3)
        case .down:
            gap = v * Dice.float(0.2, 0.32); dy = -Dice.float(1.6, 3.6)
            orbLine(sec, lane: anyLane(), z: edge + gap + 2, n: 4, y: cursorY + dy + 0.9)
        case .wallrun:                                                     // too far to jump: run along the board instead
            gap = v * Dice.float(0.95, 1.12)
            let side = Dice.bool() ? World.maxLane : -World.maxLane, z0 = edge - 2.5, z1 = edge + gap + 1.6, bx = World.x(side) - Float(side.signum()) * 1.15
            box(sec, w: 0.35, h: 4.2, l: z1 - z0, at: V3(bx, cursorY + 2.3, (z0 + z1) / 2), boardMat)
            var pz = z0 + 2.4                                               // his photos along the board: a gallery to run past
            while pz < z1 - 1.6 { photo(sec, size: 2.6, at: V3(bx + Float(side.signum()) * 0.2, cursorY + 2.75, pz), yaw: Float(side.signum()) * .pi / 2); pz += 3.5 }
            for z in [z0 + 0.4, z1 - 0.4] { tube(sec, r: 0.09, h: 0.4, at: V3(bx, cursorY + 0.2, z), darkMat) }
            walls.append(WallZone(side: side, z0: z0, z1: z1, y: cursorY))
            arrows(sec, lane: side, z: edge, y: cursorY)
            for i in 0..<6 { let u = (Float(i) + 0.5) / 6; orb(sec, V3(World.wallX(side), cursorY + 1.9 + 0.5 * sin(u * .pi), edge + u * gap)) }
            hints.append(Hint(z0: edge - v * 2.2, z1: edge, text: side > 0 ? "WALL RUN  →" : "←  WALL RUN"))
        case .rail:                                                        // a single rail across: land on it and grind
            gap = v * Dice.float(1.0, 1.3)
            let lane = anyLane()
            tube(sec, r: 0.13, h: gap + 0.8, at: V3(World.x(lane), cursorY - 0.13, edge + gap / 2), railMat).simdEulerAngles = V3(.pi / 2, 0, 0)
            for z in [edge + 0.2, edge + gap - 0.2] { box(sec, w: 0.5, h: 0.5, l: 0.5, at: V3(World.x(lane), cursorY - 0.3, z), darkMat) }
            roofs.append(Roof(z0: edge - 0.4, z1: edge + gap + 0.4, y: cursorY, xMin: World.x(lane) - 0.8, xMax: World.x(lane) + 0.8))
            arrows(sec, lane: lane, z: edge, y: cursorY)
            orbLine(sec, lane: lane, z: edge + 1, n: Int(gap / 1.8), y: cursorY + 0.9, step: 1.8)
            hints.append(Hint(z0: edge - v * 2.0, z1: edge, text: "GRIND THE RAIL"))
        case .pad:                                                         // launch pad up to a much higher roof
            gap = v * 0.3; dy = Dice.float(3.0, 3.8)
            box(sec, w: World.width - 1.0, h: 0.14, l: 4.6, at: V3(0, cursorY + 0.07, edge - 3.2), padMat, shadow: false)
            obstacles.append(Obstacle(.pad, x: 0, halfW: 8, z0: edge - 5.5, z1: edge - 0.9, y0: cursorY, y1: cursorY + 0.2))
            for i in 0..<6 { let u = Float(i) / 5; orb(sec, V3(0, cursorY + 1.2 + (dy + 1.6) * sin(u * .pi * 0.62), edge - 2 + u * (gap + v * 0.5))) }
            hints.append(Hint(z0: edge - v * 2.0, z1: edge - 3, text: "HIT THE PAD"))
        }
        let z0 = edge + gap, y = cursorY + dy
        if gap != 0 || dy != 0 { roofStart = z0 }                           // (a level roof with no gap carries on from the one before: a weave may reach back onto it)
        let len: Float = n == 0 ? 80 : (tutorial && n <= 3) ? 38 : Dice.float(34, 50) + v * (1 + 1.4 * smooth(100, 1800, z0 + World.far))      // longer roofs the faster he goes, so there is room for what is on them
        roofs.append(Roof(z0: z0, z1: z0 + len, y: y, xMin: -World.width / 2, xMax: World.width / 2))
        Dice.art { building(sec, z0: z0, len: len, y: y, stripeStart: gap > 0, stripeEnd: n >= 3) }      // (the buildings are looks: the global dice, GAMEPLAY-10 B1)
        #if DEBUG
        let before = obstacles.count
        defer { NSLog("BR roof at %dm: %dm long, %d obstacles, v %.0f", Int(z0), Int(len), obstacles.count - before, v) }
        #endif
        if let b = bestMark, b > 60, b < z0 + len { Dice.art { bestFlag(sec, z: max(b, z0 + 2), y: y) }; bestMark = nil }      // his record, marked where it was set
        populate(sec, z0: z0, len: len, y: y, v: v, n: n, runway: home ? v * 1.8 : link == .pad ? v * 1.3 : (link == .down || link == .bigGap || link == .rail || link == .wallrun || n < 9) ? v * 0.85 : v * 0.6)       // more room to land early on
        cursorZ = z0 + len; cursorY = y; count += 1
        city.addChildNode(sec); sections.append(Sec(node: sec, zEnd: cursorZ))
        obstacles.sort { $0.z0 < $1.z0 }
    }

    private func populate(_ sec: SCNNode, z0: Float, len: Float, y: Float, v: Float, n: Int, runway: Float) {
        let lead = v * 1.9, all = World.lanes, m = World.maxLane
        switch n {
        case 0:                                                             // the start roof: a trail to follow, and two of his photos behind him for the menu
            orbLine(sec, lane: 0, z: 12, n: 8, y: y + 0.9)
            for x in [-0.3, 4.6] as [Float] {                               // placed either side of him as the menu camera sees it (it stands a little to one side)
                photo(sec, size: 2.9, at: V3(x, y + 2.1, -14.8), yaw: 0, bothSides: true)         // the opening runs in from behind them
                tube(sec, r: 0.07, h: 0.9, at: V3(x, y + 0.45, -14.8), darkMat)
            }
            return
        case 1 where tutorial:
            let z = z0 + 18
            for l in all { low(sec, lane: l, z: z, y: y) }
            orbArc(sec, lane: 0, z: z, v: v, y: y)
            hints.append(Hint(z0: z - lead, z1: z, text: "SWIPE UP TO JUMP")); return
        case 2 where tutorial:
            let z = z0 + 18
            bar(sec, z: z, y: y); orbLine(sec, lane: 0, z: z - 3.4, n: 5, y: y + 0.55)
            hints.append(Hint(z0: z - lead, z1: z, text: "SWIPE DOWN TO SLIDE")); return
        case 3 where tutorial:
            let za = z0 + 13, zb = z0 + 27
            wallRow(sec, z: za, y: y, free: [1]); wallRow(sec, z: zb, y: y, free: [0])
            orbLine(sec, lane: 1, z: za - 3, n: 4, y: y + 0.9); orbLine(sec, lane: 0, z: zb - 3, n: 4, y: y + 0.9)
            hints.append(Hint(z0: za - lead, z1: za, text: "SWIPE  →")); hints.append(Hint(z0: za + 2, z1: zb, text: "←  SWIPE"))
            freeLane = 0; return
        default: break
        }
        let hard = smooth(40, 1000, z0 + World.far)                    // the course gets hard quickly
        let flavour = Dice.int(0...4)                                   // every roof leans towards one kind of trouble, so no two stretches feel the same
        var z = z0 + max(8, runway)                                     // room to land before the first obstacle
        if place == .upsideDown, !World.lastRun, z0 >= nextFlip, z + v * 1.3 + 20 < z0 + len {     // a gravity gate, and a clear stretch after it while the world turns round
            gravityGate(sec, z: z, y: y); flipGates.append(z); nextFlip = z + Dice.float(300, 420); z += v * 1.25 + 8
        }
        let end = z0 + len - max(6, v * 0.35)
        var lastGap = min(runway, 14)
        while z < end {
            // A letter or a power-up does not take a row's place: it floats in the clear lane between the last row and this one.
            let between = z - lastGap * 0.5
            if z >= nextLetter {                                            // the next letter he needs of the word he is spelling
                let text = Array(Glory.all[word].word), count = text.count
                var i = letterCursor % count
                for _ in 0..<count where letterMask & (1 << i) != 0 { i = (i + 1) % count }
                letterCursor = i + 1
                letter(sec, index: i, glyph: String(text[i]), lane: freeLane, z: between, y: y + (Dice.unit() < 0.35 ? 2.3 : 1.2))       // some of them need a jump
                nextLetter = z + Dice.float(130, 190) * (count > 5 && Dice.course == nil ? 0.8 : 1)      // the longer words come a little quicker (not in a SAME RUN: the course would go by the word he is spelling)
            } else if z >= nextPower {                                      // a power-up
                let kind = dealPower()
                nextPower = z + Dice.float(210, 320)
                power(sec, kind: kind, lane: freeLane, z: between, y: y)
            }
            var r = Dice.unit()
            switch flavour {
            case 1: r *= 0.55                                               // mostly crates and pipes
            case 2: r = 0.22 + r * 0.46                                     // pipes, walls and mixed rows
            case 3: r = 0.36 + r * 0.6                                      // walls, mixed rows, drones and combinations
            default: break
            }
            // Whether this row leaves him in the air (a jump or a slide was the only way through): if so the next row keeps a jump's
            // length away; if a lane was left clear it may come much sooner - a lane change is quick, and that is what keeps Talking
            // Tom's Gold Run so busy.
            var air = true
            let s = Dice.unit()
            if s < 0.09 && hard > 0.08 && z + v * 1.2 + 8 < end {           // slalom: three rows of walls, the way through swapping sides each time
                var free = freeLane, prevZ = z
                for i in 0..<3 {
                    let before = free
                    free = free >= m ? m - 1 : free <= -m ? 1 - m : free + (Dice.bool() ? 1 : -1)
                    wallRow(sec, z: z, y: y, free: [free])
                    if i == 0 { orbOpen(sec, lane: free, z: z - 2.5, n: 3, y: y + 0.9) }      // (spec v2 G1c: the coins zigzag from gap to gap)
                    else { orbZigzag(sec, from: before, to: free, fromZ: prevZ, rowZ: z, y: y) }
                    freeLane = free; prevZ = z
                    if i < 2 { z += v * 0.5 + 2.5 }
                }
                freeLane = free; air = false
            } else if (z >= nextTrain || s < (World.moreTrains ? 0.8 : 0.27) && s >= 0.13) && z0 > 40 && z + 24 < end {      // trains, in the city's livery: one every 200 m or so at least
                let used = trains(sec, z: z, y: y, v: v, room: end - z - 4, hard: hard)
                if used > 0 { z += used; nextTrain = z + Dice.float(70, 130) }
            } else if s < (World.moreContainers ? 0.7 : 0.15) && z0 > 40 && z + 28 < end {      // freight containers: a road on top for whoever jumps up
                z += containers(sec, z: z, y: y, v: v, room: end - z - 4)
            } else if s < 0.27 {                                            // crates stacked two high: too tall to hop, so go round - or double jump
                let lanes = Array(Dice.shuffled(all).prefix(Dice.int(1...2)))
                for l in lanes { stack(sec, lane: l, z: z, y: y) }
                if let open = all.filter({ !lanes.contains($0) }).min(by: { abs($0 - freeLane) < abs($1 - freeLane) }) { orbOpen(sec, lane: open, z: z - 2.5, n: 4, y: y + 0.9); freeLane = open; air = false }      // a lane round them: the next row may come sooner
            } else if s < (World.moreSpecials ? 0.8 : 0.38) && z0 > 100 {   // this city's own obstacle
                special(sec, z: &z, y: y, v: v, end: end)
            } else if s < (World.moreFresh ? 0.95 : 0.5) && z0 > 60 {       // a sliding gate, an air duct, hurdles, a live panel, a wrecking ball
                fresh(sec, z: &z, y: y, v: v, end: end, hard: hard)
            } else if r < 0.22 {                                            // crates: a few lanes, or the whole width
                let whole = Dice.unit() < 0.45 + 0.35 * hard
                let lanes = Dice.shuffled(all).prefix(whole ? all.count : Dice.int(1...max(1, all.count - 1)))
                for l in lanes { low(sec, lane: l, z: z, y: y) }
                orbArc(sec, lane: lanes.first!, z: z, v: v, y: y)
                if Dice.unit() < 0.25 { orbArc(sec, lane: lanes.first!, z: z, v: v, y: y + 1.3, rise: 1.5, span: 0.42) }      // a second arc higher up, for whoever flips over
                if !whole, let open = all.first(where: { !lanes.contains($0) }) { freeLane = open; air = false }
            } else if r < 0.36 {
                bar(sec, z: z, y: y)
                if Dice.unit() < 0.35 { orbArc(sec, lane: anyLane(), z: z, v: v, y: y + 0.9, rise: 1.9, span: 0.42) }         // coins over the top: a double jump instead of a slide
                else { orbDuck(sec, lane: anyLane(), z: z, y: y) }                                             // (spec v2 G1b: the duck)
            } else if r < 0.50 {                                            // walls: one lane left open (two, early on), never more than two lanes from the last opening
                let reach = lastGap >= v * 0.8 ? 2 : 1                      // (two lanes over only with time to get there: right after the last row it was a two-swipe dash in under half a second)
                var free = max(-m, min(m, freeLane + Dice.int(-reach...reach)))
                if free == freeLane { free = freeLane >= m ? m - 1 : freeLane <= -m ? 1 - m : freeLane + (Dice.bool() ? 1 : -1) }
                var open = [free]
                if Dice.unit() < 0.2 * (1 - hard) { open.append(free >= m ? free - 1 : free <= -m ? free + 1 : free + (Dice.bool() ? 1 : -1)) }
                wallRow(sec, z: z, y: y, free: open)
                orbOpen(sec, lane: free, z: z - 2.5, n: 4, y: y + 0.9); freeLane = free; air = false
            } else if r < 0.68 {                                            // a mixed row: something different in each lane, one left clear (late on, even that one has a hurdle in it)
                air = mixedRow(sec, z: z, y: y, hard: hard)
            } else if r < 0.78 && hard > 0.12 {                             // a drone sweeping the roof
                drone(sec, z: z, y: y); orbDuck(sec, lane: anyLane(), z: z, y: y)
            } else if r < 0.88 && hard > 0.15 && z + v * 0.8 + 3 < end {    // jump the crates, then straight into a slide
                for l in all { low(sec, lane: l, z: z, y: y) }
                let lane = anyLane(); orbArc(sec, lane: lane, z: z, v: v, y: y)      // (spec v2 G1a+b: hop the crates, then duck the pipe, in one lane)
                z += v * 0.8 + 2
                bar(sec, z: z, y: y); orbDuck(sec, lane: lane, z: z, y: y)
            } else if z0 < 260 && Dice.unit() < 0.5 {                       // a breather, but only in the first stretch of a run
                let a = anyLane(), b = max(-m, min(m, a + (Dice.bool() ? 1 : -1)))
                let xs = weaveXs(from: a, to: b)      // (spec v2 G1c: a practice weave from one lane to the next, nothing in the way; the next row's coins carry on from b)
                if weaveFree(xs, z: z - 2, y: y, step: 1.3) { orbWeave(sec, from: a, to: b, z: z - 2, y: y, n: 8, step: 1.3); freeLane = b }
                else { orbLine(sec, lane: a, z: z - 2, n: 3, y: y + 0.9); orbLine(sec, lane: b, z: z + 4, n: 3, y: y + 0.9) }
                air = false
            } else {
                air = mixedRow(sec, z: z, y: y, hard: hard)
            }
            // As close as they can come and still be fair: after a row he had to jump or slide, never nearer than one jump (0.64 s in
            // the air) and a moment to see the next; after one with a clear lane, a lane change and a glance - half a second at least
            // (2026-10-23, his wish: it was 0.3 s, under 0.4 s at speed, and some rows could not be got round in time).
            let base = v * Dice.float(0.74 - 0.17 * hard, 1.02 - 0.24 * hard) + 1.5
            let airK: Float = lowGravity ? 1 / World.moonG : 1               // a jump on the Moon lasts longer and lands further on
            lastGap = air ? max(v * 0.66 * airK + 2, base * 0.75 * airK) : max(v * 0.48 + 2.5, base * 0.55)
            z += lastGap
        }
    }

    /// A row the way Talking Tom's Gold Run lays them: something different in each lane - a block to go round, a crate or a hurdle to
    /// jump - and one lane left clear, never more than a lane from the last clear one.
    /// Returns whether there was no lane clear of everything (late on the clear lane may hold a hurdle: jump it, or go over a crate).
    @discardableResult private func mixedRow(_ sec: SCNNode, z: Float, y: Float, hard: Float) -> Bool {
        let m = World.maxLane
        let free = max(-m, min(m, freeLane + Dice.int(-1...1)))
        for l in World.lanes where l != free {
            let u = Dice.unit()
            if u < 0.45 { wall(sec, lane: l, z: z, y: y, pointTo: free) }
            else if u < 0.8 { low(sec, lane: l, z: z, y: y) }
            else { hurdle(sec, lane: l, z: z, y: y) }
        }
        if hard > 0.45 && Dice.unit() < 0.3 * hard {                       // (spec v2 G1a/b: a hurdle in the clear lane: coins over it or under it, not into it)
            hurdle(sec, lane: free, z: z, y: y)
            if Dice.bool() { orbArc(sec, lane: free, z: z, v: World.speed(at: cursorZ), y: y, rise: 1.1, span: 0.2) } else { orbDuck(sec, lane: free, z: z, y: y) }
            freeLane = free; return true
        }
        orbOpen(sec, lane: free, z: z - 3, n: 3, y: y + 0.9); freeLane = free
        return false
    }
}

extension Art {
    /// The end of a container: two doors, their locking bars, the hinges.
    static func containerDoors(_ hex: UInt32) -> UIImage {
        image(128, 96) { g, w, h in
            g.setFillColor(UIColor(hex: hex).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
            g.setFillColor(UIColor(white: 0, alpha: 0.4).cgColor); g.fill(CGRect(x: w / 2 - 2, y: 0, width: 4, height: h))
            g.setStrokeColor(UIColor(white: 0, alpha: 0.35).cgColor); g.setLineWidth(5); g.stroke(CGRect(x: 4, y: 4, width: w - 8, height: h - 8))
            g.setFillColor(UIColor(white: 0.82, alpha: 1).cgColor)
            for x in [0.2, 0.38, 0.62, 0.8] as [CGFloat] { g.fill(CGRect(x: x * w - 2, y: 8, width: 4, height: h - 16)) }      // the locking bars
            for x in [0.2, 0.38, 0.62, 0.8] as [CGFloat] { g.fill(CGRect(x: x * w - 6, y: h * 0.45, width: 12, height: 8)) }
        }
    }
}
