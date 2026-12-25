// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import SwiftUI
import simd

// Runs the show: the scene, the camera, the opening, and what happens on every frame.

enum Phase { case intro, menu, starting, playing, dying, over }

/// A pop-up on the HUD. points > 0 shows "+points"; 0 is a warning (red); below zero is good news with no number.
/// OPTIONS → GRAPHICS (as on the website, his word 2026-12-07): how sharp the picture is drawn and how fast (Game.fitToHeat).
/// Battery Saver was a switch of its own before: a phone that had it on starts on `saver`.
enum Graphics: String, CaseIterable {
    case auto, high, balanced, saver
    var name: String { switch self { case .auto: "Auto"; case .high: "High"; case .balanced: "Balanced"; case .saver: "Battery saver" } }
    var about: String {
        switch self {
        case .auto: "Follows your phone: the sharpest picture it keeps smooth and cool."
        case .high: "The sharpest picture. Your phone warms up sooner."
        case .balanced: "A lighter picture that stays smooth."
        case .saver: "30 fps and the lightest picture: cooler and longer on battery."
        }
    }
    static var now: Graphics {
        get { UserDefaults.standard.string(forKey: "graphics").flatMap(Graphics.init(rawValue:)) ?? (UserDefaults.standard.bool(forKey: "batterySaver") ? .saver : .auto) }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "graphics"); UserDefaults.standard.set(newValue == .saver, forKey: "batterySaver") }
    }
}
struct Popup: Identifiable, Equatable { let id: Int; let text: String; let points: Int }
/// A power-up that is running, for the HUD: its icon and how much of it is left (0...1).
struct PowerChip: Identifiable, Equatable { let id: Int; let icon: String; let left: Double }

/// What the SwiftUI screens show. Only ever changed on the main thread.
/// What the HUD shows that changes many times a second - the score, the metres, the coins, the speed - kept apart from GameState, so
/// that a tick of the score redraws only the few words that show it instead of every view that watches the game (each change to
/// GameState had SwiftUI measure the whole screen again, thirty times a second all through a run).
final class Ticker: ObservableObject {
    @Published var headline = "0"
    @Published var metres = 0
    @Published var orbs = 0
    @Published var kmh = 0
}

final class GameState: ObservableObject {
    let ticker = Ticker()                                                   // (not @Published: its changes reach only the views that watch it)
    @Published var phase: Phase = .intro
    @Published var score = 0
    @Published var orbs = 0
    @Published var mult = 1
    @Published var flow: Double = 0
    @Published var rush = false
    @Published var best = UserDefaults.standard.integer(forKey: "best")
    @Published var newBest = false
    @Published var reason = ""
    @Published var hint: String?
    @Published var moveTip: Stunt?                                           // a move being taught (Moves.swift)
    @Published var popups: [Popup] = []
    @Published var logo = false
    @Published var flash = 0
    // GAMEPLAY-10 (1.1): the chain shown under the multiplier (0 below x2); the run's skill on the results; the kind of run
    @Published var chain = 0
    @Published var skill = 0
    @Published var skillLine = ""
    @Published var modeLine = ""
    @Published var newBestSkill = false
    @Published var sameRun = false                         // this run is today's SAME RUN
    @Published var practiceRun = false                     // this run counts for nothing
    @Published var practicePick = false                    // the practice picker is open
    @Published var caption: String?        // trailer-style lines during the opening
    @Published var soundOn = Sound.shared.enabled
    @Published var paused = false
    @Published var countdown = 0                                            // 3, 2, 1 after a pause, then -1 for GO; 0 when there is none
    @Published var closeUp = false
    @Published var bubble: String?                                          // what he says when he is poked on the menu
    @Published var doorCover = false                                        // a city door: the screen is covered with its light until the city behind it is drawing smoothly
    @Published var talk = false                                             // the play with him is open (Talk.swift): only him, to be touched
    @Published var glitch: Double = 0                                       // Broken Game: how badly it is breaking up (0...1)
    @Published var reboot = 0                                               // and each time it reboots
    @Published var bubbleAt: CGPoint = .zero
    @Published var achievements = false                                     // the achievements page is open
    @Published var daily = false                                            // the daily page is open
    @Published var dailyClaimable = 0                                       // rewards and challenges of the day waiting to be collected
    @Published var claimable = 0                                            // achievements done and not yet cashed in
    @Published var powers: [PowerChip] = []
    @Published var danger = false          // one look left: the next stumble ends the run
    @Published var looks = Runner.maxLooks  // 颜值: hearts left
    @Published var settings = false
    @Published var lang = Loc.lang.rawValue
    @Published var theme = Theme.index
    @Published var weekCity = -1                                            // THIS WEEK's city as this run began: its coins count twice to the end of the run
    @Published var place = -1                                               // the place he is in now (doors change it mid-run; -1 in a realm)
    @Published var icon = UserDefaults.standard.integer(forKey: "icon")
    @Published var shortBy = 0             // how far the run fell short of his best
    @Published var card = false            // the freeze-frame name card in the opening
    @Published var letters = 0             // which of B, R, U, C, E he holds (one bit each)
    @Published var handsome = false
    @Published var handsomeLeft = 0.0
    @Published var word = "BRUCE"          // the word he is spelling
    @Published var gloryName = "HANDSOME MODE"
    @Published var gloryIcon = "😎"
    @Published var gloryHex: UInt32 = 0xffe27a
    @Published var gallery = false
    // the wallet and what it has bought (Shop.swift)
    @Published var coins = Shop.coins
    @Published var unlimited = Shop.unlimited
    @Published var ownedCities = Shop.cities
    @Published var ownedPhotos = Shop.photos
    @Published var powerLevels = Power.allCases.map { Upgrades.level($0) }      // each power-up's upgrade level
    @Published var ownedIcons = Shop.icons
    @Published var iconPicksLeft = Shop.freeIconPicksLeft
    @Published var onboarding = !Shop.onboarded       // the first-launch guide is showing
    @Published var metres = 0              // how far he has run, shown all through the run
    @Published var doorIn = -1             // metres to the next city door (-1: none in sight) and where it leads
    @Published var doorTo = ""
    @Published var switchLeft = -2                                         // the switch to a paired city's other half: -2 none, 0 ready, else seconds of rest left
    @Published var switchTo = ""
    @Published var leaderboard = false                                      // the leaderboard page is open
    @Published var namePrompt = false                                       // asking his name, for the world leaderboard (WorldBoard.swift)
    @Published var welcome = false                                          // the welcome week's window is open (Welcome.swift)
    @Published var freeOutfitPicks = Shop.freeOutfitPicks                   // picks the welcome week gave: a normal outfit, a city, upgrades
    @Published var freeLegendaryPicks = Shop.freeLegendaryPicks             // and a legendary outfit (day 1)
    @Published var freeCityPicks = Shop.freeCityPicks
    @Published var freeUpgrades = Upgrades.freeLeft
    @Published var settingsJump: String?                                    // the part of Settings to open at (CHOOSE NOW)
    @Published var toast: String?                                           // a word across the top for a moment ("+200 coins for sharing!")
    @Published var miniGames = false                                        // the mini games page is open (MiniGames.swift)
    @Published var runsDone = Unlocks.runs                                  // runs finished: what is open yet (Unlocks.swift)
    @Published var options = UserDefaults.standard.bool(forKey: "optionsPage")      // OPTIONS is open (Corners.swift; `-optionsPage YES` opens it)
    @Published var lastRun: LastRun.Show?                                   // The Last Run under way: its world and outfit (LastRun.swift)
    @Published var lastRunEnd = false                                       // and its end: the end of the world, his video, the last line
    @Published var lastRunUnlocked = false                                  // everything is his: the Last Run is open
    @Published var fastRun = false                                         // this run is Fast Mode
    @Published var boardRank: Int?                                         // where the run just ended came on its leaderboard
    @Published var switchAuto = -1                                         // seconds until the city changes by itself
    @Published var perk = -1                                               // the power-up of the outfit he has on, waiting on its button in the run (a Power's number): -1 none, or used
    @Published var switchFX: SwitchFX.Show?                                 // the transition on screen, if one is
    @Published var mood = "😭"             // how he is taking the end of the run: one of five ways when he wipes out
    @Published var moodLine = "Bruce is heartbroken"
    @Published var title = "WIPEOUT"       // results screen
    @Published var resultText = "0"
    @Published var bestText = ""
    @Published var batterySaver = Graphics.now == .saver
    @Published var graphics = Graphics.now                 // OPTIONS → GRAPHICS
    @Published var outfit = Shop.outfit    // the outfit he wears (Outfits.swift) and the ones he has
    @Published var ownedOutfits = Shop.outfits
    @Published var quote = false           // the cold open: his portrait and his quote
    @Published var quoteHold = -1.0        // (testing) hold the cold open at this moment
    @Published var droppedBox: Bool?      // the box he picked up on this run, if one dropped: false a Photo Box, true a Super Box (PhotoBox.swift)
    @Published var photoBoxes = PhotoBox.boxes                              // boxes to open
    @Published var superBoxes = PhotoBox.superBoxes
}

final class Game: NSObject, SCNSceneRendererDelegate {
    let state = GameState()
    let scene = SCNScene()

    private let world = World(), runner = Runner()
    private let cameraNode = SCNNode(), camera = SCNCamera()
    private let sun = SCNLight(), ambient = SCNLight(), sunNode = SCNNode()
    private let skyDusk = SCNNode(), skyNight = SCNNode(), sunSprite = SCNNode(), backdrop = SCNNode()
    private var landmarkHaze: [SCNMaterial] = []                           // the plain parts of the far landmarks: they take on the colour of the air between
    private var nextMarks: Marks?
    private var lastLooks = Runner.maxLooks
    private var scenery: Scenery!, nextScenery: (theme: Int, made: Scenery)?      // the city either side of the course, and the one behind the next door, ready built
    private let cloudMat = SCNMaterial(), clouds = SCNNode(), moon = SCNNode(), beams = SCNNode(), blimp = SCNNode()
    private var skylineMat = SCNMaterial(), skylineRing: SCNGeometry?, skylines: [Place: SCNMaterial] = [:]      // (a city's own skyline material, made ahead: putting a new picture on the one material stalled the switch 12 ms. A pair's two halves keep theirs)
    private let beamAz: [Float] = [-0.95, -0.35, 0.42, 1.05]
    private var introStep = 0, introLift: Float = 0, introDof = false
    private var hero: Character!
    private let heroHolder = SCNNode()
    private let speedLines = SCNParticleSystem(), trail = SCNParticleSystem()
    private let trailNode = SCNNode()

    private var phase = Phase.intro, phaseT: Float = 0, clock: Float = 0, lastTime: TimeInterval = 0
    private var camPos = V3(8, 16, -70), camLook = V3(0, 1, 0), camY: Float = 0, fov: Float = 62, shake: Float = 0
    private var pending: [Swipe] = [], pendingStart = false, pendingMenu = false, pendingSkip = false, pendingSwitch = false, pendingPerk = false
    private var perkReady: Power?                                           // his outfit's power-up, not yet used in this run
    private var switchAt: Float = 0, lastSwitch = -3, lastAuto = -1   // when the switch button is ready again (run time), and what the HUD last showed
    private var switchTo: Int?, switchSwapAt: Double = .infinity, switchSince: Float = 0
    private var frozenFrom: Double = 0, frozenUntil: Double = 0, frozenAnim = AnimInput()
    /// Through a door (1.1, "less stutter"): the first frames of a place the phone has not drawn yet come late - its shaders, its
    /// pictures going up - however well it was made ready, and they came just after the door, with the run already moving again:
    /// a stutter at every door, and with doors leading anywhere now nearly every door is such a place. So the door's light now
    /// covers the screen and the run stands still behind it until the new place has been drawn smoothly a few frames running (a
    /// fifth of a second at the least, as before; two and a half at the most). `doorSettle`: those frames counted, -1 when no door.
    private var doorSettle = -1, doorSince: Double = 0, frameReal: Double = 1.0 / 60
    /// The menu left alone, the results, a pause: nothing there needs sixty frames a second, and thirty is half the work and half
    /// the heat while the phone waits (fitToHeat; under `lock`). Any touch, and anything he does, is back at sixty at once.
    private var restful = false
    private var fastNext = false, fastRun = false, lastKmh = -1      // Fast Mode asked for, and this run is one      // (real time) while the screen is covered the run holds still      // a switch under way: to where, and when the swap is (run time); when he came into this half
    private var runTime: Float = 0, lastHead = "", lastTick = 0, lastChips: [PowerChip] = [], lastDanger = false
    private let jetpack = SCNNode(), board = SCNNode(), aura = SCNNode(), jetFire = SCNParticleSystem()
    private let shades = SCNNode(), glam = SCNParticleSystem(), landmarks = SCNNode()
    private var path: [(z: Float, x: Float)] = []
    private var landmarkGlow: [SCNMaterial] = [], weatherRate: CGFloat = 0, lastLetters = -1, lastHandsome = -2
    private var trailHex: UInt32?, flyK: Float = 0
    weak var view: SCNView?                 // so the picture can be eased off as the phone warms
    private var heatWatch: NSObjectProtocol?
    /// The picture eases off as the phone warms (iOS's thermal state): first the soft shading in corners goes, then shadows get cheaper,
    /// then it draws fewer pixels, and only when the phone is really hot does it drop to 30 frames a second. Cool again, it all comes back.
    /// Even cool, it draws at twice the screen's points, not three times: a third more pixels than the eye can tell, and a lot more heat.
    /// How warm the phone is (or Battery Saver says to act as if): 0 nominal … 3 critical.
    private var heat = 0, miniOn = false, shownHeat = (heat: -1, pace: -1)
    #if DEBUG
    private var heatFlipper: Timer?
    #endif
    func setGraphics(_ g: Graphics) {
        Graphics.now = g; state.graphics = g; state.batterySaver = g == .saver
        lock.lock(); pace = 0; lock.unlock(); UserDefaults.standard.set(0, forKey: "pace")      // (a step taken down while High drew more than the phone could must not stay with the next choice: it finds its level again within seconds)
        fitToHeat(); Sound.shared.play(.tap)
    }
    func fitToHeat() {
        if heatWatch == nil {
            heatWatch = NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.fitToHeat() }
        }
        var hot = ProcessInfo.processInfo.thermalState.rawValue           // 0 nominal, 1 fair, 2 serious, 3 critical
        #if DEBUG
        if UserDefaults.standard.object(forKey: "thermal") != nil { hot = UserDefaults.standard.integer(forKey: "thermal") }      // `-thermal 2`: as if the phone were that warm
        let flip = UserDefaults.standard.double(forKey: "heatFlip")         // `-heatFlip S` (testing): as if it went from cool to warm and back every S seconds
        if flip > 0 {
            hot = Int(CFAbsoluteTimeGetCurrent() / flip) % 2
            if heatFlipper == nil { heatFlipper = Timer.scheduledTimer(withTimeInterval: flip, repeats: true) { [weak self] _ in self?.fitToHeat() } }
        }
        #endif
        let graphics = Graphics.now
        if graphics == .saver { hot = max(hot, 2) }                         // Battery saver: the cool settings, whatever the phone says
        heat = hot
        // Lighter from the start (the phone was getting hot): no screen-space ambient occlusion at all, softer cheaper shadows; then
        // as it warms - fair: no antialiasing, a slightly smaller picture; serious: 30 fps, smaller again, no bloom; critical: smaller still.
        // And lighter again when the phone cannot keep the frame rate up, whatever its temperature (`pace`, keepPace): each step a
        // smaller picture, the first also no antialiasing and the cheaper shadows.
        lock.lock(); let slow = pace; lock.unlock()
        // (Each of these is set only when it really changes, 1.1 round 9: this runs every time the menu goes to rest and wakes,
        // at the start and end of every run and on every page opened - and setting a shadow map's size or the antialiasing again,
        // even to what it already was, can have SceneKit make its buffers anew.)
        if camera.screenSpaceAmbientOcclusionIntensity != 0 { camera.screenSpaceAmbientOcclusionIntensity = 0 }
        // The shadows' softness and the antialiasing are now the same at every temperature (the lighter of the two each had),
        // 1.1 round 9. Both are built into every compiled shader, so changing either threw all of them away - the ones made ready
        // ahead of time too - and they were made again one by one as things next came into sight: a freeze at the change (250 ms
        // measured on his phone) and stutters for a while after. And a phone goes from cool to "fair" within a minute of play, and
        // back, again and again. What still follows the heat: how many pixels are drawn, and the frame rate when it is really hot.
        if sun.shadowSampleCount != 2 { sun.shadowSampleCount = 2 }
        let shadowSize = CGSize(width: 1024, height: 1024)                  // (1536 at its best until 2026-10-22, 1280 until 1.1: it ran warm)
        if sun.shadowMapSize != shadowSize { sun.shadowMapSize = shadowSize }
        guard let v = view else { return }
        var scale = [1.75, 1.6, 1.45, 1.3][min(3, hot)] * [1, 0.9, 0.8, 0.72][min(3, slow)]      // (2.0 at its best until 2026-10-22, 1.85 until 1.1)
        // GRAPHICS (OPTIONS): what the iPhone can change without making its shaders anew is how many pixels are drawn and the frame
        // rate. High: more pixels while the phone is cool or only fair (it still eases off when the phone is really hot or cannot
        // keep up). Balanced: never more than the lighter picture, at 60. Battery saver: 30 fps and the lightest (above). Auto: as it was.
        if graphics == .high { scale = [2.0, 1.85, 1.45, 1.3][min(3, hot)] * [1, 0.95, 0.8, 0.72][min(3, slow)] }
        if graphics == .balanced { scale = min(scale, 1.45) }
        #if DEBUG
        if UserDefaults.standard.object(forKey: "scale") != nil { scale = UserDefaults.standard.double(forKey: "scale") }      // `-scale 3` (testing): drawn at that many pixels a point, for pictures
        #endif
        let drawn = min(v.window?.screen.scale ?? 3, max(1.1, scale))
        let rescaled = abs(v.contentScaleFactor - drawn) > 0.001
        if rescaled { v.contentScaleFactor = drawn }
        if v.antialiasingMode != .none { v.antialiasingMode = .none }
        // A page over the city (it is only seen blurred behind it): 30 frames are plenty. A mini game covers it wholly: hardly drawn at all.
        let covered = phase == .menu && (isSettings || state.options)
        lock.lock(); let resting = restful; lock.unlock()
        let rate = miniOn ? 2 : hot >= 2 || covered || resting ? 30 : 60
        let changed = rescaled || v.preferredFramesPerSecond != rate || heat != shownHeat.heat || slow != shownHeat.pace
        if v.preferredFramesPerSecond != rate { v.preferredFramesPerSecond = rate }
        lock.lock(); paceFps = rate; lock.unlock()
        shownHeat = (heat, slow)
        if changed { NSLog("BR heat %d, pace %d, graphics %@: drawing at %.2fx, %d fps", hot, slow, graphics.rawValue, v.contentScaleFactor, rate) }
    }
    /// Keeping up (1.1, "less stutter"): a phone that cannot draw the run at its frame rate - an older one, or one already busy or
    /// warm before iOS says so - gets a lighter picture instead of a stuttering one. While he runs, the frames are counted three
    /// seconds at a time; when more than a quarter of them came late in two counts running, the picture is taken down a step (three
    /// at most: fitToHeat). One-off hitches are not counted (a city being made ready, a door, a switch), nor is anything while a
    /// city is changing. A step taken is kept for the rest of the launch and remembered; the next launch starts one step back up,
    /// so a phone that was only hot that day finds its way back to the full picture.
    private var pace: Int = {
        let d = UserDefaults.standard, p = max(0, min(3, d.integer(forKey: "pace")) - 1)
        d.set(p, forKey: "pace"); return p                                  // (written back: each launch that keeps up is one more step back up)
    }()
    private var paceT: Float = 0, paceN = 0, paceLate = 0, paceBad = 0, paceFps = 60      // paceFps: the frame rate asked for (set by fitToHeat on the main thread, read by the renderer)
    private func keepPace(_ raw: Float) {
        guard phase == .playing, !paused, switchTo == nil, themeQueue.isEmpty, inRealm == nil else { paceT = 0; paceN = 0; paceLate = 0; return }
        lock.lock(); let fps = paceFps; lock.unlock()
        let due: Float = 1 / Float(max(30, fps))
        paceT += raw; paceN += 1; if raw > due * 1.35 { paceLate += 1 }
        guard paceT >= 3 else { return }
        let late = Float(paceLate) / Float(max(1, paceN))
        paceT = 0; paceN = 0; paceLate = 0
        paceBad = late > 0.25 ? paceBad + 1 : 0
        guard paceBad >= 2, pace < 3 else { return }
        paceBad = 0
        lock.lock(); pace += 1; let now = pace; lock.unlock()
        UserDefaults.standard.set(now, forKey: "pace")
        NSLog("BR pace: %.0f%% of frames late, down to step %d", late * 100, now)
        DispatchQueue.main.async { [weak self] in self?.fitToHeat() }
    }
    private var fpsT: Float = 0, fpsN = 0, fpsSettled = false
    private let lock = NSLock()
    private var resumeTicket = 0
    private var paused = false, popupID = 0, shown = (score: -1, orbs: -1, mult: 0, flow: -1, rush: false, hint: String?.none)
    private var night: Float = 0, lookAtCamera: Float = 0, deathPos = V3(0, 0, 0)
    private var closeUp = false, closeYaw: Float = 0, heroYaw: Float = 0, dofOn = false
    private var talking = false, talkTurn = 0                               // the play with him (Talk.swift): the camera on him alone
    private var pokeHold: Float = 1.7, headHits: [Float] = [], flatUntil: Float = 0, talkTurns: [Talk.Part: Int] = [:], petTurn = 0, petAt: Float = -9      // how long he keeps a move up; knocks on the head; flat out until; whose turn each part's lines are at
    private var faceAsk: (name: String?, hold: Float)?, faceUntil: Float = 0, jogUntil: Float = 0, danceRun = 0      // a face to pull (asked on the main thread, put on where the scene is drawn); running on the spot until; which dance the side button started
    private var runBestMult = 1, runCounts: [Stat: Int] = [:], achievementsOpen = false, leaderboardOpen = false, miniOpen = false
    private var bestAtStart: Float = 0, passedBest = false
    static let pauseTest = UserDefaults.standard.bool(forKey: "pauseTest")
    private var pauseTested = false
    private var untaught: Set<Stunt> = { Stunt.debugReset(); return Set(Stunt.allCases.filter { $0.needsTip }) }(), tipShown: Stunt?, tipAt: Float = -99, tipUntil: Float = 0, tipSlowT: Float = 0      // the hidden moves (Moves.swift)
    private var runWeek = 0                                                 // the week this run began in: it is counted for that week, even if it ends in the next
    private var weekCoinsFrom = 0, weekCoins = 0, weekMetres = 0           // THIS WEEK (Weekly.swift): what this run has picked up and run in the week's city
    private var dailyOpen = false, runDoors = 0, runPowers = 0, cityFrom: Float = 0, dailyWords = 0      // the daily page, and what this run has done towards today's challenges
    private var menuYaw: Float = 0, spinVel: Float = 0, spinIdle: Float = 0, pokeMove: Move?, pokeAt: Float = -9, bubbleUntil: Float = 0, pokeTurn = 0
    private var pokeTimes: [Float] = [], menuAct: (move: Move, t0: Float, dur: Float, lift: Float, spin: Bool)?, dancing = false, idleT: Float = 0, idleTurn = 0, greeted = false, afterRunLine: (String, Move)?
    private let sparks = SCNParticleSystem(), sparkNode = SCNNode()
    private let coinSpark = SCNParticleSystem(), coinNode = SCNNode()
    private var coinSparkT: Float = 0
    private let weather = SCNParticleSystem(), weatherNode = SCNNode(), streets = SCNNode(), trafficMat = SCNMaterial(), planes = SCNNode()
    private let tears = SCNParticleSystem(), sadCloud = SCNNode(), sadRain = SCNParticleSystem()
    private var postKind: Post.Kind?, postSet = false
    private var pendingTheme: Int?, nightness: Float = 0, fireworkIn: Float = 2, sat: Float = 1, weatherLift: Float = 9, trafficShift: Float = 0
    private var baseAmbient: Float = 640, baseSun: Float = 880, lightDim: Float = 1
    private var introZ: Float = 0, introX: Float = 0, introSlow: Float = 1, introFrozen = false, lastStep = 0
    private let introSet = SCNNode(), introDrone = SCNNode()
    private var tints: [UInt64: SCNMaterial] = [:]
    private var inRealm: Realm?, savedFog: (CGFloat, CGFloat, UIColor)?, tubeY: Float = 0, megaS: Float = 1, galleryOpen = false
    private let tubeNode = SCNNode(), tubeMat = Art.material(Art.tunnelWall, lighting: .constant, emission: Art.tunnelWall, glow: 1.2, repeats: true)
    private var lastSafe = V3(0, 0, 0), cryPos = V3(0, 0, 0), overBest = false, overYaw: Float = 0, settingsOpen = false
    // SAME RUN and PRACTICE (1.1, GAMEPLAY-10 B1/B2; the same rules as the web game, Game.3.js): asked for, and this run
    private var sameNext = false, sameRun = false, sameScored = false, practiceNext: (theme: Int, speed: Int)?, practice: (theme: Int, speed: Int)?
    private var practiceRun = false, modeHome: Int?, lastChain = 0, sameDay = -1
    private var homeTheme = Theme.index                                     // the city picked in Settings: every run starts there, whatever doors the last one went through
    private var warmFor: World.Door?, warmed: [SCNMaterial] = [], lastMetres = -1, lastDoorIn = -2
    private var fell = false, lossAct = 0, lastAct = -1, marksFor = -2, boltIn: Float = 1, boltT: Float = 0
    private let marks: [SCNNode] = (0..<4).map { _ in SCNNode() }, sadRainNode = SCNNode()
    /// The five ways he takes a wipeout. One is picked each time, never the same twice running: the move he makes, the face he pulls,
    /// what the results screen says of him, which way he turns, and where the camera stands (how far back, how high, looking how high).
    private static let acts: [(move: Move, face: String, mood: String, line: String, yaw: Float, dist: Float, height: Float, look: Float)] = [
        (.cry, "cry", "😭", "Bruce is heartbroken", .pi, 2.9, 1.5, 0.4),               // on his knees in tears under his own rain cloud
        (.why, "shock", "😱", "Bruce can't believe it", .pi, 3.4, 1.5, 1.0),           // fists shaken at a thundercloud
        (.tantrum, "cry", "😤", "Bruce is furious", -0.4 * .pi, 3.5, 2.3, -0.7),       // flat on his back across the roof, kicking and pounding (the camera aims low: the results cover the bottom of the screen)
        (.dizzy, "shock", "😵‍💫", "Bruce is seeing stars", .pi, 2.9, 1.25, 0.55),       // sat down hard, stars round his head
        (.shrug, "smile", "😅", "Bruce laughs it off", .pi, 3.7, 1.6, 1.15)]           // on his feet, scratching his head
    #if DEBUG
    private var debugDone = false
    #endif
    // How the run is drawing, one line every 15 s (in the shipped game too since 1.1 round 9: how his phone is really doing can be read off it - measureFrameRate)
    private var perfT: Float = 0, perfN = 0, perfWorst = 0.0, perfSlow = 0, perfUpdate = 0.0, perfDraw = 0.0
    private var runs = UserDefaults.standard.integer(forKey: "runs")

    override init() {
        super.init()
        #if DEBUG
        _ = Game.special
        #endif
        buildScene()
        guard let c = Character(id: "real") else { fatalError("Models/real.json is missing from the app bundle") }
        hero = c; heroHolder.addChildNode(c.root)
        buildGear()
        runner.world = world
        state.bestText = bestText()
        Models.warm(Theme.current.place); World.paintAhead(Theme.current.place)      // the city's props read in, and its course painted, ahead, off the drawing thread
        world.reset()
        Sound.shared.start()
        Post.warmUp()
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "tunes") { Sound.shared.exportTunes() }
        #endif
    }

    // MARK: Setup

    private func buildScene() {
        let rootNode = scene.rootNode
        rootNode.addChildNode(world.root)
        rootNode.addChildNode(heroHolder)
        scene.background.contents = UIColor.black
        scene.fogStartDistance = 70; scene.fogEndDistance = 240; scene.fogDensityExponent = 1.4

        camera.fieldOfView = 62; camera.zNear = 0.12; camera.zFar = 1500
        camera.wantsHDR = true; camera.wantsExposureAdaptation = false
        camera.bloomIntensity = 0.5; camera.bloomThreshold = 1.0; camera.bloomBlurRadius = 12
        camera.vignettingIntensity = 0.5; camera.vignettingPower = 1.1
        camera.screenSpaceAmbientOcclusionIntensity = 0.55; camera.screenSpaceAmbientOcclusionRadius = 2.2      // corners and the feet of walls darken as they do in life
        camera.screenSpaceAmbientOcclusionBias = 0.04; camera.screenSpaceAmbientOcclusionDepthThreshold = 0.4; camera.screenSpaceAmbientOcclusionNormalThreshold = 0.3
        camera.contrast = 0.12
        cameraNode.camera = camera
        rootNode.addChildNode(cameraNode)

        ambient.type = .ambient
        let a = SCNNode(); a.light = ambient; rootNode.addChildNode(a)
        sun.type = .directional; sun.castsShadow = true
        sun.shadowMapSize = CGSize(width: 1024, height: 1024); sun.shadowSampleCount = 2; sun.shadowRadius = 3.5      // (as fitToHeat keeps them: set here so nothing changes once shaders exist)
        sun.shadowColor = UIColor(white: 0, alpha: 0.42); sun.maximumShadowDistance = 60; sun.shadowCascadeCount = 1
        sun.automaticallyAdjustsShadowProjection = true
        sunNode.light = sun; sunNode.simdLook(at: V3(0.38, -0.84, 0.4)); rootNode.addChildNode(sunNode)

        // sky: two spheres wrapped round the camera, drawn first and never written to depth, so fog cannot touch them
        for (node, order) in [(skyDusk, -100), (skyNight, -99)] {            // painted by applyTheme
            let s = SCNSphere(radius: 40); s.segmentCount = 40
            let m = Art.material(UIColor.black, lighting: .constant); m.cullMode = .front; m.writesToDepthBuffer = false; m.readsFromDepthBuffer = false
            s.materials = [m]; node.geometry = s; node.renderingOrder = order; node.castsShadow = false
            backdrop.addChildNode(node)
        }
        skyNight.opacity = 0
        let sp = SCNPlane(width: 12, height: 12)
        let sm = Art.material(Art.sun, lighting: .constant, emission: Art.sun, glow: 0.9); sm.blendMode = .add; sm.writesToDepthBuffer = false; sm.readsFromDepthBuffer = false
        sp.materials = [sm]; sunSprite.geometry = sp; sunSprite.simdPosition = V3(0, 1.2, 36); sunSprite.simdEulerAngles = V3(0, .pi, 0); sunSprite.renderingOrder = -98; sunSprite.castsShadow = false
        backdrop.addChildNode(sunSprite)
        buildFarScenery()
        rootNode.addChildNode(backdrop)

        backdrop.addChildNode(landmarks)

        // streaks rushing past the camera at speed
        speedLines.particleImage = Art.dot; speedLines.birthRate = 0; speedLines.particleLifeSpan = 0.45; speedLines.particleSize = 0.05
        speedLines.particleVelocity = 55; speedLines.emittingDirection = SCNVector3(0, 0, 1); speedLines.spreadingAngle = 0; speedLines.stretchFactor = 0.03
        speedLines.emitterShape = SCNBox(width: 13, height: 16, length: 1, chamferRadius: 0); speedLines.birthLocation = .volume
        speedLines.blendMode = .additive; speedLines.particleColor = UIColor(white: 1, alpha: 0.5); speedLines.isLocal = true; speedLines.isLightingEnabled = false
        let sl = SCNNode(); sl.simdPosition = V3(0, 0, -30); sl.addParticleSystem(speedLines); cameraNode.addChildNode(sl)

        // glowing trail while in RUSH
        trail.particleImage = Art.dot; trail.birthRate = 0; trail.particleLifeSpan = 0.4; trail.particleSize = 0.2; trail.particleSizeVariation = 0.1
        trail.particleVelocity = 0.6; trail.spreadingAngle = 180; trail.blendMode = .additive; trail.particleColor = UIColor(hex: 0xff8a2a, alpha: 0.28); trail.isLightingEnabled = false
        trail.propertyControllers = [.opacity: fade()]
        trailNode.addParticleSystem(trail); rootNode.addChildNode(trailNode)

        // sparks off the rail while grinding
        sparks.particleImage = Art.dot; sparks.birthRate = 0; sparks.particleLifeSpan = 0.35; sparks.particleLifeSpanVariation = 0.15; sparks.particleSize = 0.07
        sparks.particleVelocity = 5; sparks.particleVelocityVariation = 3; sparks.emittingDirection = SCNVector3(0, 0.7, -1); sparks.spreadingAngle = 35
        sparks.acceleration = SCNVector3(0, -14, 0); sparks.blendMode = .additive; sparks.particleColor = UIColor(hex: 0xffd76a); sparks.isLightingEnabled = false
        sparks.propertyControllers = [.opacity: fade()]
        sparkNode.addParticleSystem(sparks); rootNode.addChildNode(sparkNode)

        // a little sparkle each time he picks up a coin: one emitter that is switched on briefly, rather than a new one per coin
        coinSpark.particleImage = Art.dot; coinSpark.birthRate = 0; coinSpark.particleLifeSpan = 0.3; coinSpark.particleSize = 0.07; coinSpark.particleSizeVariation = 0.03
        coinSpark.particleVelocity = 3; coinSpark.particleVelocityVariation = 1.5; coinSpark.spreadingAngle = 180; coinSpark.blendMode = .additive
        coinSpark.particleColor = UIColor(hex: 0xffd23f, alpha: 0.6); coinSpark.isLightingEnabled = false; coinSpark.isLocal = true; coinSpark.propertyControllers = [.opacity: fade()]
        coinNode.simdPosition = V3(0, 1.0, 0.5); coinNode.addParticleSystem(coinSpark); heroHolder.addChildNode(coinNode)
        buildCityLife()
        buildIntroSet()
        buildTunnelScene(); buildRealmSkies()
        applyTheme()
    }
    /// Paint in a colour (glowing if asked), made once and shared.
    private func tint(_ hex: UInt32, _ glow: CGFloat = 0) -> SCNMaterial {
        let key = UInt64(hex) << 8 | UInt64(glow * 10)
        if let m = tints[key] { return m }
        let m = glow > 0 ? Art.material(UIColor(hex: hex), lighting: .constant, emission: UIColor(hex: hex), glow: glow) : Art.material(UIColor(hex: hex))
        tints[key] = m; return m
    }

    /// What stands on a tower's roof says which city this is: water tanks in New York, neon signs in Tokyo, palms and pools in Miami,
    /// snow and spires of lit ice in Harbin, tiled palace roofs in Beijing, domes and minarets in Cairo.
    /// The city's great landmarks, modelled in the round and stood far off beyond the towers - twice over, so one set is ahead of him
    /// on a run and the other is behind him on the menu. They ride with the sky and are painted before the real city, back to front.
    static func skipSwap(_ k: String) -> Bool { (UserDefaults.standard.string(forKey: "skipSwap") ?? "").split(separator: ",").contains(Substring(k)) }      // (testing) which part of a city switch to leave out, to time the rest
    private typealias Marks = (place: Place, root: SCNNode, glow: [SCNMaterial], haze: [SCNMaterial])
    private func raiseLandmarks(_ ready: Marks? = nil) {
        landmarks.childNodes.forEach { $0.removeFromParentNode() }
        let made = ready?.place == Theme.current.place ? ready! : buildLandmarks(Theme.current.place)
        landmarks.addChildNode(made.root); landmarkGlow = made.glow; landmarkHaze = made.haze; currentMarks = made
    }
    /// The landmarks up now, and - in a paired city - the other half's streets and landmarks, built, ready and hidden for the switch back
    /// (his complaint, 2026-10-20: the switch was slow and stuttered. It rebuilt the other half every time, and threw the old one away
    /// mid-run: a 100 ms stall as SceneKit let it go).
    private var currentMarks: Marks?, kept: (scenery: Scenery, marks: Marks?)?
    /// Builds a city's landmarks into a node of their own - on any thread, so the city behind a door can have them ready before he gets there.
    private func buildLandmarks(_ p: Place) -> Marks {
        let landmarks = SCNNode(); var landmarkGlow: [SCNMaterial] = [], landmarkHaze: [SCNMaterial] = []
        var order = -92
        func far(_ m: SCNMaterial) -> SCNMaterial { m.writesToDepthBuffer = false; m.readsFromDepthBuffer = false; return m }
        func paint(_ hex: UInt32, glow: CGFloat = 0) -> SCNMaterial {
            let m = SCNMaterial()
            if glow > 0 { m.diffuse.contents = UIColor(hex: hex); m.emission.contents = UIColor(hex: hex); m.emission.intensity = glow; return far(m) }
            Art.solid(m, hex, metal: Art.isGold(hex)); landmarkHaze.append(m)      // stone, plaster or gold under the same sky as the city, and seen through the same haze
            return far(m)
        }
        /// A tiled wall whose windows (or ironwork) light up at night with the rest of the city.
        func skin(_ img: UIImage, _ lit: UIImage, _ sx: Float, _ sy: Float) -> SCNMaterial {
            let m = Art.material(img, emission: lit, glow: 0.3, repeats: true)
            m.diffuse.contentsTransform = SCNMatrix4MakeScale(sx, sy, 1); m.emission.contentsTransform = SCNMatrix4MakeScale(sx, sy, 1); landmarkGlow.append(m); return far(m)
        }
        @discardableResult func put(_ g: SCNGeometry, _ m: SCNMaterial, on parent: SCNNode, at p: V3, turn: V3 = V3(0, 0, 0), scale: V3 = V3(1, 1, 1)) -> SCNNode {
            g.materials = [m]; let n = SCNNode(geometry: g); n.simdPosition = p; n.simdEulerAngles = turn; n.simdScale = scale; n.castsShadow = false
            n.renderingOrder = min(-6, order); order += 1; parent.addChildNode(n); return n
        }
        /// A four-sided taper: `top` and `bottom` are the lengths of a side.
        func square(_ top: CGFloat, _ bottom: CGFloat, _ h: CGFloat) -> SCNCone { let c = SCNCone(topRadius: top * 0.7071, bottomRadius: bottom * 0.7071, height: h); c.radialSegmentCount = 4; return c }
        let q = V3(0, .pi / 4, 0)
        func stand(_ az: Float, _ dist: Float, sink: Float = 1.5, _ build: (SCNNode) -> Void) {
            for back in [Float(0), .pi] {
                let n = SCNNode(); n.simdPosition = V3(sin(az + back) * dist, -sink, cos(az + back) * dist); n.simdEulerAngles = V3(0, az + back + .pi, 0)
                build(n); landmarks.addChildNode(n)
            }
        }
        /// A picture for the sky that must be sharper than the sky itself can hold it (the whole sky is one picture 2048 across, so on a
        /// phone held upright it is spread seven times over): a strip of a cylinder round his eye, `span` wide (radians, centred straight
        /// ahead, or behind), from elevation `el0` to `el1`, drawn behind every other landmark. Its left edge is on his left.
        func skyBand(_ img: UIImage, span: Float, el0: Float, el1: Float, behind: Bool = false) {
            let r: Float = 40, cols = max(8, Int(span / 0.087)), rows = 10
            var pos: [SCNVector3] = [], nor: [SCNVector3] = [], uv: [CGPoint] = [], idx: [UInt32] = []
            for j in 0...rows {
                let v = Float(j) / Float(rows), e = el1 + (el0 - el1) * v, y = r * tan(e)
                for i in 0...cols {
                    let u = Float(i) / Float(cols), a = -span / 2 + span * u          // a > 0: to his right, which (looking along +z) is -x
                    pos.append(SCNVector3(-sin(a) * r, y, cos(a) * r)); nor.append(SCNVector3(sin(a), 0, -cos(a))); uv.append(CGPoint(x: CGFloat(u), y: CGFloat(v)))
                }
            }
            for j in 0..<rows { for i in 0..<cols { let a = UInt32(j * (cols + 1) + i), b = a + UInt32(cols + 1); idx += [a, b, a + 1, a + 1, b, b + 1] } }
            let g = SCNGeometry(sources: [SCNGeometrySource(vertices: pos), SCNGeometrySource(normals: nor), SCNGeometrySource(textureCoordinates: uv)], elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
            let m = far(Art.material(img, lighting: .constant)); m.isDoubleSided = true; m.diffuse.mipFilter = .linear
            let n = SCNNode(); n.simdEulerAngles = V3(0, behind ? .pi : 0, 0); landmarks.addChildNode(n)
            put(g, m, on: n, at: V3(0, 0, 0))
        }
        /// The real landmark (a Sketchfab model, imported by Tools/models/landmarks.py) in place of the hand-built one, when the app has it:
        /// scaled to `height` (and no wider than `width`), lit by the city's sky, seen through its haze. Its triangles come already sorted
        /// back to front for this view, so like the rest of the skyline it needs no depth buffer.
        func real(_ name: String, _ height: Float, _ n: SCNNode, width: Float = 999, at p: V3 = V3(0, 0, 0)) -> Bool {
            guard let m = Models.node(name) else { return false }
            let (lo, hi) = m.boundingBox
            m.simdScale = V3(repeating: min(height / max(0.001, Float(hi.y - lo.y)), width / max(0.001, Float(max(hi.x - lo.x, hi.z - lo.z)))))
            m.simdPosition = p
            m.enumerateHierarchy { c, _ in
                c.castsShadow = false; c.renderingOrder = min(-6, order)
                for mat in c.geometry?.materials ?? [] where !landmarkHaze.contains(mat) { _ = far(mat); landmarkHaze.append(mat) }
            }
            order += 1; n.addChildNode(m); return true
        }
        func glass(_ sx: Float, _ sy: Float) -> SCNMaterial { skin(Art.facade(.desMoines, 2, lit: false), Art.facade(.desMoines, 2, lit: true), sx, sy) }
        switch p {
        case .lastRun:                                                      // every city's landmark at once, in a ring round the end of the world (the portal ahead left clear)
            for l in LastRun.landmarks { stand(l.az, l.dist) { n in _ = real(l.name, l.height, n, width: l.height * 1.2) } }
            stand(-1.5, 36, sink: 2) { n in for (x, z, s) in [(-6.5, 0, 8.0), (2, 1.5, 7.0), (8.5, 3, 3.8)] as [(Float, Float, Float)] { _ = real("lm_pyramid", s, n, width: s * 1.75, at: V3(x, 0, z)) } }
        case .tube: break                                                   // the tube's own wall is all there is to see
        case .song:
            stand(0.0, 33) { n in                                           // a mirror ball as big as a house, turning over the stage on its truss
                let truss = paint(0x3a3a44), ball = far(Art.material(Art.discoTiles, lighting: .constant, emission: Art.discoTiles, glow: 0.9))
                for s in [-1, 1] as [Float] { put(SCNBox(width: 0.6, height: 26, length: 0.6, chamferRadius: 0), truss, on: n, at: V3(s * 9, 13, 0)) }
                put(SCNBox(width: 18.6, height: 0.6, length: 0.6, chamferRadius: 0), truss, on: n, at: V3(0, 26, 0)); put(SCNCylinder(radius: 0.05, height: 4), truss, on: n, at: V3(0, 24, 0))
                put(SCNSphere(radius: 4), ball, on: n, at: V3(0, 18, 0)).runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 8)))
                for (k, hex) in Art.SG.leds.enumerated() { put(SCNSphere(radius: 0.5), paint(hex, glow: 2.2), on: n, at: V3(Float(k - 1) * 6, 25.4, 0)) }
            }
            stand(-0.32, 29) { n in                                         // spotlights sweeping the sky
                let beam = far(Art.material(Art.beam, lighting: .constant)); beam.blendMode = .add; beam.isDoubleSided = true; beam.transparency = 0.6
                for k in 0..<3 {
                    let pivot = SCNNode(); pivot.simdPosition = V3(Float(k - 1) * 7, 0, 0); n.addChildNode(pivot)
                    put(SCNPlane(width: 2.2, height: 30), beam, on: pivot, at: V3(0, 15, 0))
                    pivot.runAction(.repeatForever(.sequence([.rotateTo(x: 0, y: 0, z: 0.5, duration: 1.6 + Double(k) * 0.3), .rotateTo(x: 0, y: 0, z: -0.5, duration: 1.6 + Double(k) * 0.3)])))
                }
            }
        case .timeTravel:
            stand(0.3, 33) { n in                                           // a clock tower, its hands racing round: centuries going by
                let stone = paint(0x9a958a), slate = paint(0x4a4e5a), face = far(Art.material(Art.timeClock, lighting: .constant)), hand = paint(0x2a2014)
                face.isDoubleSided = true
                put(SCNBox(width: 3.6, height: 15, length: 3.6, chamferRadius: 0), stone, on: n, at: V3(0, 7.5, 0)); put(SCNPyramid(width: 4.2, height: 5, length: 4.2), slate, on: n, at: V3(0, 15, 0))
                put(SCNPlane(width: 3.2, height: 3.2), face, on: n, at: V3(0, 12, -1.84), turn: V3(0, .pi, 0))
                for (len, secs) in [(1.0, 2.0), (1.4, 0.25)] as [(Float, Double)] {
                    let pivot = SCNNode(); pivot.simdPosition = V3(0, 12, -1.9); pivot.renderingOrder = -5; n.addChildNode(pivot)
                    put(SCNBox(width: 0.18, height: CGFloat(len), length: 0.05, chamferRadius: 0), hand, on: pivot, at: V3(0, len / 2, 0))
                    pivot.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -6.283, duration: secs)))
                }
            }
            stand(-0.36, 30, sink: 1) { n in                                // and a pyramid, older than all of it
                put(SCNPyramid(width: 18, height: 12, length: 18), paint(0xd8c8a0), on: n, at: V3(0, 0, 0))
            }
        case .blueprint:
            stand(0.12, 32) { n in                                          // a geodesic dome in wireframe, turning slowly
                let wire = far(Art.material(UIColor(hex: Art.BP.line), lighting: .constant)); wire.fillMode = .lines; wire.isDoubleSided = true
                let s = SCNSphere(radius: 9); s.segmentCount = 14; put(s, wire, on: n, at: V3(0, 4, 0)).runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 40)))
            }
            stand(-0.42, 31) { n in                                         // a set square as tall as a tower, standing on its edge
                let tri = UIBezierPath(); tri.move(to: .zero); tri.addLine(to: CGPoint(x: 14, y: 0)); tri.addLine(to: CGPoint(x: 0, y: 22)); tri.close()
                tri.move(to: CGPoint(x: 3, y: 3)); tri.addLine(to: CGPoint(x: 3, y: 13)); tri.addLine(to: CGPoint(x: 9.4, y: 3)); tri.close()
                let m = far(Art.material(UIColor(hex: Art.BP.cyan), lighting: .constant)); m.transparency = 0.35; m.isDoubleSided = true
                put(SCNShape(path: tri, extrusionDepth: 0.4), m, on: n, at: V3(-3.5, 0, 0), scale: V3(0.5, 0.5, 0.5))
            }
        case .thermal:
            func heat(_ h: CGFloat) -> SCNMaterial { far(Art.heatMat(h)) }
            stand(0.34, 33) { n in                                          // the power station's cooling towers, their plumes going straight up
                let puff = far(Art.material(Art.heat(0.2), lighting: .constant)); puff.transparency = 0.14; puff.blendMode = .add
                for x in [-3, 3] as [Float] {
                    put(SCNCone(topRadius: 2.1, bottomRadius: 3.1, height: 5), heat(0.2), on: n, at: V3(x, 2.5, 0)); put(SCNCone(topRadius: 2.4, bottomRadius: 2.1, height: 2.6), heat(0.24), on: n, at: V3(x, 6.3, 0))
                    put(SCNTorus(ringRadius: 2.4, pipeRadius: 0.14), heat(0.5), on: n, at: V3(x, 7.6, 0))
                    for k in 0..<3 { let f = Float(k), b = put(SCNSphere(radius: CGFloat(1.8 + f * 0.5)), puff, on: n, at: V3(x + f * 0.8, 9.0 + f * 2.4, 0))
                        b.runAction(.repeatForever(.sequence([.scale(to: 1.12, duration: 2.4 + Double(k) * 0.3), .scale(to: 0.94, duration: 2.4 + Double(k) * 0.3)]))) }
                }
            }
            stand(-0.38, 30) { n in                                         // a hot-air balloon, hottest at its crown, the burner roaring under it
                let b = SCNNode(); n.addChildNode(b)
                let env = SCNSphere(radius: 3.6); env.segmentCount = 20; put(env, far(Art.material(Art.thermalBalloon(), lighting: .constant)), on: b, at: V3(0, 15, 0), scale: V3(1, 1.2, 1))
                put(SCNCone(topRadius: 1.6, bottomRadius: 0.7, height: 1.6), heat(0.38), on: b, at: V3(0, 10.4, 0))
                put(SCNBox(width: 1.3, height: 1.0, length: 1.3, chamferRadius: 0.1), heat(0.1), on: b, at: V3(0, 7.6, 0))
                put(SCNCone(topRadius: 0.05, bottomRadius: 0.35, height: 1.1), heat(1.6), on: b, at: V3(0, 8.8, 0)).runAction(.repeatForever(.sequence([.scale(to: 1.3, duration: 0.12), .scale(to: 0.8, duration: 0.15)])))
                b.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 1.6, z: 0, duration: 5), .moveBy(x: 0, y: -1.6, z: 0, duration: 5)])))
            }
        case .comic:
            stand(0.28, 32) { n in                                          // a rocket on its launch tower, ready to go
                let red = paint(Art.CM.red), ink = paint(Art.CM.ink)
                put(SCNCylinder(radius: 1.4, height: 10), far(Art.material(Art.comicRocket)), on: n, at: V3(0, 7, 0)); put(SCNCone(topRadius: 0, bottomRadius: 1.4, height: 3.6), red, on: n, at: V3(0, 13.8, 0))
                for k in 0..<3 { let a = Float(k) / 3 * 6.283; put(SCNBox(width: 0.25, height: 3.6, length: 2.2, chamferRadius: 0), red, on: n, at: V3(sin(a) * 1.9, 2.8, cos(a) * 1.9), turn: V3(0, a, 0)) }
                put(SCNCylinder(radius: 0.55, height: 0.2), paint(Art.CM.glass), on: n, at: V3(0, 9.4, 1.36), turn: V3(.pi / 2, 0, 0)); put(SCNTorus(ringRadius: 0.6, pipeRadius: 0.12), ink, on: n, at: V3(0, 9.4, 1.42), turn: V3(.pi / 2, 0, 0))
                let yellow = paint(Art.CM.yellow)
                for x in [3.0, 4.6] as [Float] { put(SCNBox(width: 0.3, height: 14, length: 0.3, chamferRadius: 0), yellow, on: n, at: V3(x, 7, 0)) }
                for k in 0..<7 { put(SCNBox(width: 1.9, height: 0.22, length: 0.22, chamferRadius: 0), yellow, on: n, at: V3(3.8, 1.5 + Float(k) * 2, 0), turn: V3(0, 0, k % 2 == 0 ? 0.6 : -0.6)) }
                put(SCNBox(width: 3, height: 0.3, length: 0.3, chamferRadius: 0), yellow, on: n, at: V3(2.4, 11, 0))
            }
            stand(-0.4, 31) { n in                                          // the searchlight that calls him: his initial thrown up on the clouds
                let beam = far(Art.material(UIColor(hex: 0xfff2a0), lighting: .constant)); beam.transparency = 0.18; beam.blendMode = .add
                let c = SCNCone(topRadius: 1.7, bottomRadius: 0.35, height: 15); c.radialSegmentCount = 16
                put(c, beam, on: n, at: V3(-2.0, 7.5, 0), turn: V3(0, 0, 0.27))
                put(SCNCylinder(radius: 0.8, height: 1.2), paint(0x3a3a44), on: n, at: V3(0, 0.6, 0), turn: V3(0, 0, 0.26))
                let m = far(Art.material(Art.comicCut("signal"), lighting: .constant)); m.isDoubleSided = true
                put(SCNPlane(width: 3.2, height: 3.2), m, on: n, at: V3(-3.8, 14, 0))
            }
        case .silhouette:
            stand(0.3, 32) { n in                                           // a Ferris wheel against the sunset, turning slowly
                let ink = paint(0x2a1020)
                let rim = SCNTorus(ringRadius: 9, pipeRadius: 0.25); let wheel = put(rim, ink, on: n, at: V3(0, 11, 0), turn: V3(.pi / 2, 0, 0))
                for k in 0..<10 { let a = Float(k) / 10 * 6.28; let spoke = SCNBox(width: 0.15, height: 0.15, length: 18, chamferRadius: 0); spoke.materials = [ink]; let sn = SCNNode(geometry: spoke); sn.simdEulerAngles = V3(0, a / 2, 0); sn.renderingOrder = wheel.renderingOrder; wheel.addChildNode(sn) }
                wheel.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 60)))
                for s in [-1, 1] as [Float] { put(SCNBox(width: 0.5, height: 12, length: 0.5, chamferRadius: 0), ink, on: n, at: V3(s * 3, 5.5, 0), turn: V3(0, 0, s * 0.25)) }
            }
            stand(-0.34, 30, sink: 1) { n in                                // a hill with a lone tree on it
                put(SCNSphere(radius: 10), paint(0x1a0814), on: n, at: V3(0, -5, 0)); put(SCNCylinder(radius: 0.25, height: 4), paint(0x1a0814), on: n, at: V3(1, 6.5, 0)); put(SCNSphere(radius: 2.2), paint(0x1a0814), on: n, at: V3(1, 9.2, 0))
            }
        case .newYork:
            stand(0.2, 29) { n in                                          // the great stepped tower and its mast
                if real("lm_empire", 18.6, n) { return }
                let wall = skin(Art.facade(.newYork, 1, lit: false), Art.facade(.newYork, 1, lit: true), 1, 3)
                put(SCNBox(width: 3.4, height: 7, length: 3.4, chamferRadius: 0), wall, on: n, at: V3(0, 3.5, 0)); put(SCNBox(width: 2.5, height: 4, length: 2.5, chamferRadius: 0), wall, on: n, at: V3(0, 9, 0))
                put(SCNBox(width: 1.6, height: 2.6, length: 1.6, chamferRadius: 0), wall, on: n, at: V3(0, 12.3, 0)); put(square(0.3, 1.2, 1.4), paint(0x8a8fa8), on: n, at: V3(0, 14.3, 0), turn: q)
                put(SCNCylinder(radius: 0.06, height: 3), paint(0xc8ccd8), on: n, at: V3(0, 16.5, 0)); put(SCNSphere(radius: 0.16), paint(0xff3b4a, glow: 2), on: n, at: V3(0, 18.1, 0))
            }
            stand(-0.22, 31) { n in put(square(0.9, 2.8, 16), glass(1, 5), on: n, at: V3(0, 8, 0), turn: q); put(SCNCylinder(radius: 0.05, height: 2.4), paint(0xdddddd), on: n, at: V3(0, 17.2, 0)) }       // a tapering tower of glass
        case .tokyo:
            stand(-0.2, 33, sink: 2) { n in                               // Mount Fuji, behind everything
                if real("lm_fuji", 10, n, width: 30) { n.enumerateHierarchy { c, _ in c.renderingOrder = -97 }; return }
                put(SCNCone(topRadius: 1.5, bottomRadius: 14, height: 10), paint(0x7a86b0), on: n, at: V3(0, 5, 0)).renderingOrder = -97
                put(SCNCone(topRadius: 1.5, bottomRadius: 4.6, height: 2.5), paint(0xf6f8ff), on: n, at: V3(0, 8.76, 0)).renderingOrder = -97
            }
            stand(0.2, 28) { n in                                          // Tokyo Tower, red and white
                if real("lm_tokyo", 16.2, n) { return }
                let iron = skin(Art.ironwork(0xe8402a, 0xf4f4f4), Art.ironwork(0xff8a3a, 0xffd9a0), 4, 1)
                put(square(1.5, 5.6, 5.5), iron, on: n, at: V3(0, 2.75, 0), turn: q); put(SCNBox(width: 2.2, height: 0.5, length: 2.2, chamferRadius: 0), paint(0xf4f4f4), on: n, at: V3(0, 5.6, 0))
                put(square(0.7, 1.5, 4.6), iron, on: n, at: V3(0, 8.1, 0), turn: q); put(SCNBox(width: 1.0, height: 0.4, length: 1.0, chamferRadius: 0), paint(0xf4f4f4), on: n, at: V3(0, 10.5, 0))
                put(square(0.1, 0.7, 5.2), iron, on: n, at: V3(0, 13.3, 0), turn: q); put(SCNSphere(radius: 0.14), paint(0xff3b4a, glow: 2), on: n, at: V3(0, 16, 0))
            }
        case .desMoines:
            for (az, d) in [(0.36, 33), (-0.38, 33), (0.02, 34)] as [(Float, Float)] {      // wind turbines out on the prairie, turning
                stand(az, d) { n in
                    put(SCNCylinder(radius: 0.12, height: 8), paint(0xf4f4f0), on: n, at: V3(0, 4, 0))
                    let rotor = SCNNode(); rotor.simdPosition = V3(0, 8, 0.2); n.addChildNode(rotor)
                    for k in 0..<3 { let arm = SCNNode(); arm.simdEulerAngles = V3(0, 0, Float(k) * 2.094); put(SCNBox(width: 0.22, height: 3.4, length: 0.05, chamferRadius: 0), paint(0xf4f4f0), on: arm, at: V3(0, 1.7, 0)); rotor.addChildNode(arm) }
                    rotor.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 6.283, duration: 5)))
                }
            }
            stand(-0.22, 30) { n in                                         // the tall tower with the pointed crown
                put(SCNBox(width: 3, height: 12, length: 3, chamferRadius: 0), glass(1, 5), on: n, at: V3(0, 6, 0)); put(SCNPyramid(width: 3, height: 2.6, length: 3), paint(0x6aa898), on: n, at: V3(0, 12, 0))
            }
            stand(0.2, 28) { n in                                          // the State Capitol: limestone wings, a columned porch, four corner domes and the great dome of gold
                let stone = paint(0xd8ccb0), light = paint(0xe6dcc6), dark = paint(0x3a3a40), slate = paint(0x6a7078), gold = paint(0xe8b830)
                put(SCNBox(width: 11.4, height: 0.5, length: 3.4, chamferRadius: 0), paint(0xc8bca0), on: n, at: V3(0, 0.25, 0))                 // the terrace it stands on
                put(SCNBox(width: 11, height: 2.4, length: 3, chamferRadius: 0), stone, on: n, at: V3(0, 1.7, 0))
                put(SCNBox(width: 11.2, height: 0.22, length: 3.2, chamferRadius: 0), light, on: n, at: V3(0, 2.95, 0))                         // the cornice
                for row in 0..<2 { for k in 0..<16 where abs(k - 8) > 2 || row == 1 {                                                          // two storeys of tall windows
                    put(SCNBox(width: 0.26, height: 0.62, length: 0.04, chamferRadius: 0), dark, on: n, at: V3(Float(k - 8) * 0.62 + 0.31, 1.05 + Float(row) * 1.05, 1.51)) } }
                put(SCNBox(width: 4.8, height: 1.0, length: 3.4, chamferRadius: 0), light, on: n, at: V3(0, 3.4, 0))                          // the raised centre block
                put(SCNBox(width: 3.9, height: 0.35, length: 0.9, chamferRadius: 0), light, on: n, at: V3(0, 0.62, 2.0))                       // steps up to the porch
                for k in 0..<6 { put(SCNCylinder(radius: 0.11, height: 1.85), light, on: n, at: V3(Float(k) * 0.66 - 1.65, 1.72, 2.05)) }        // its six columns
                put(SCNBox(width: 4.0, height: 0.32, length: 0.75, chamferRadius: 0), light, on: n, at: V3(0, 2.8, 2.0))
                put(SCNPyramid(width: 4.0, height: 0.75, length: 0.7), light, on: n, at: V3(0, 2.96, 2.0))                                     // the pediment
                for (sx, sz) in [(-1, -1), (1, -1), (-1, 1), (1, 1)] as [(Float, Float)] {                                                     // a small dome at each corner
                    let c = V3(sx * 4.75, 2.95, sz * 0.95)
                    put(SCNBox(width: 1.1, height: 0.7, length: 1.1, chamferRadius: 0), stone, on: n, at: c + V3(0, 0.35, 0))
                    put(SCNCylinder(radius: 0.45, height: 0.4), light, on: n, at: c + V3(0, 0.9, 0))
                    put(SCNSphere(radius: 0.46), slate, on: n, at: c + V3(0, 1.12, 0), scale: V3(1, 1.25, 1))
                    put(SCNCylinder(radius: 0.08, height: 0.4), light, on: n, at: c + V3(0, 1.8, 0)); put(SCNSphere(radius: 0.09), gold, on: n, at: c + V3(0, 2.05, 0))
                }
                put(SCNCylinder(radius: 1.75, height: 0.25), light, on: n, at: V3(0, 4.02, 0))                                                 // the drum, ringed with columns
                put(SCNCylinder(radius: 1.5, height: 1.5), stone, on: n, at: V3(0, 4.85, 0))
                for k in 0..<18 where sin(Float(k) * .pi / 9) > -0.25 { let a = Float(k) * .pi / 9; put(SCNCylinder(radius: 0.065, height: 1.35), light, on: n, at: V3(cos(a) * 1.62, 4.8, sin(a) * 1.62)) }
                put(SCNCylinder(radius: 1.78, height: 0.2), light, on: n, at: V3(0, 5.62, 0)); put(SCNCylinder(radius: 1.45, height: 0.45), stone, on: n, at: V3(0, 5.95, 0))
                put(SCNSphere(radius: 1.45), gold, on: n, at: V3(0, 6.15, 0), scale: V3(1, 1.18, 1))                                          // twenty-three-carat gold leaf
                put(SCNCylinder(radius: 0.32, height: 0.75), light, on: n, at: V3(0, 8.0, 0))                                                 // the lantern on top
                for k in 0..<8 where sin(Float(k) * .pi / 4) > -0.1 { let a = Float(k) * .pi / 4; put(SCNCylinder(radius: 0.035, height: 0.7), light, on: n, at: V3(cos(a) * 0.36, 8.0, sin(a) * 0.36)) }
                put(SCNSphere(radius: 0.36), gold, on: n, at: V3(0, 8.4, 0), scale: V3(1, 0.8, 1)); put(SCNCylinder(radius: 0.04, height: 0.7), gold, on: n, at: V3(0, 8.9, 0))
                put(SCNSphere(radius: 0.12), gold, on: n, at: V3(0, 9.3, 0))
            }
        case .beijing:
            stand(-0.22, 30) { n in                                          // the Gate of Heavenly Peace: a red wall pierced by five arches, a white balustrade, and the hall of red columns under two eaves of yellow tile
                let red = paint(0x9a2c24), hall = paint(0xa63228), tile = paint(0xd9a441), marble = paint(0xeeeae0), dark = paint(0x2a1a14), green = paint(0x2f6a5a)
                put(SCNBox(width: 11, height: 2.7, length: 2.6, chamferRadius: 0), red, on: n, at: V3(0, 1.35, 0))
                put(SCNBox(width: 11.2, height: 0.18, length: 2.8, chamferRadius: 0), paint(0x7a2a22), on: n, at: V3(0, 2.75, 0))
                for (x, w) in [(0, 0.95), (-1.9, 0.75), (1.9, 0.75), (-3.6, 0.6), (3.6, 0.6)] as [(Float, Float)] {                   // the five gateways, the middle one the emperor's
                    put(SCNBox(width: CGFloat(w), height: CGFloat(w * 1.1), length: 0.06, chamferRadius: 0), dark, on: n, at: V3(x, w * 0.55, 1.31))
                    put(SCNCylinder(radius: CGFloat(w / 2), height: 0.06), dark, on: n, at: V3(x, w * 1.1, 1.31), turn: V3(.pi / 2, 0, 0))
                }
                put(SCNBox(width: 10.6, height: 0.3, length: 0.08, chamferRadius: 0), marble, on: n, at: V3(0, 3.0, 1.26))                  // the white balustrade along the top
                for k in 0..<22 { put(SCNBox(width: 0.07, height: 0.42, length: 0.1, chamferRadius: 0), marble, on: n, at: V3(Float(k) * 0.5 - 5.25, 3.05, 1.26)) }
                put(SCNBox(width: 7.6, height: 0.25, length: 2.2, chamferRadius: 0), marble, on: n, at: V3(0, 2.97, 0))
                put(SCNBox(width: 7.0, height: 1.5, length: 1.7, chamferRadius: 0), hall, on: n, at: V3(0, 3.85, 0))
                for k in 0..<10 { put(SCNCylinder(radius: 0.085, height: 1.5), hall, on: n, at: V3(Float(k) * 0.76 - 3.42, 3.85, 0.98)) }
                put(SCNBox(width: 7.0, height: 0.22, length: 0.05, chamferRadius: 0), green, on: n, at: V3(0, 4.5, 1.0))                     // the painted beam under the eaves
                put(SCNPyramid(width: 9.2, height: 0.95, length: 3.4), tile, on: n, at: V3(0, 4.6, 0))                                       // the lower eave, swept wide
                put(SCNBox(width: 9.4, height: 0.07, length: 3.6, chamferRadius: 0), tile, on: n, at: V3(0, 4.6, 0))
                put(SCNBox(width: 5.6, height: 0.9, length: 1.3, chamferRadius: 0), hall, on: n, at: V3(0, 5.5, 0))
                put(SCNPyramid(width: 7.4, height: 1.55, length: 2.6), tile, on: n, at: V3(0, 5.95, 0))                                      // the upper roof
                put(SCNBox(width: 7.6, height: 0.07, length: 2.8, chamferRadius: 0), tile, on: n, at: V3(0, 5.95, 0))
                put(SCNBox(width: 3.4, height: 0.16, length: 0.16, chamferRadius: 0), tile, on: n, at: V3(0, 7.45, 0))                       // the ridge, a dragon's head at each end
                for s in [-1, 1] as [Float] { put(SCNBox(width: 0.2, height: 0.45, length: 0.2, chamferRadius: 0.04), tile, on: n, at: V3(s * 1.75, 7.6, 0)) }
                for s in [-1, 1] as [Float] { put(SCNSphere(radius: 0.17), paint(0xff3a2a, glow: 1.2), on: n, at: V3(s * 2.6, 4.2, 1.15)) }  // red lanterns under the eave
            }
            stand(0.2, 28) { n in                                          // the round temple: three blue roofs on a white terrace
                if real("lm_heaven", 9.2, n, width: 11) { return }
                let white = paint(0xf2efe6), red = paint(0xa63228), blue = paint(0x2f5fa8)
                for (k, r) in ([4.8, 4.0, 3.3] as [CGFloat]).enumerated() { put(SCNCylinder(radius: r, height: 0.5), white, on: n, at: V3(0, 0.25 + Float(k) * 0.5, 0)) }
                put(SCNCylinder(radius: 2.2, height: 1.5), red, on: n, at: V3(0, 2.25, 0)); put(SCNCone(topRadius: 1.7, bottomRadius: 3.1, height: 0.9), blue, on: n, at: V3(0, 3.45, 0))
                put(SCNCylinder(radius: 1.7, height: 1.0), red, on: n, at: V3(0, 4.4, 0)); put(SCNCone(topRadius: 1.2, bottomRadius: 2.5, height: 0.9), blue, on: n, at: V3(0, 5.35, 0))
                put(SCNCylinder(radius: 1.2, height: 0.9), red, on: n, at: V3(0, 6.25, 0)); put(SCNCone(topRadius: 0.05, bottomRadius: 2.0, height: 1.9), blue, on: n, at: V3(0, 7.65, 0))
                put(SCNSphere(radius: 0.26), paint(0xe8b84a, glow: 0.5), on: n, at: V3(0, 8.75, 0))
            }
        case .paris:
            stand(-0.22, 30) { n in                                          // the triumphal arch
                if real("lm_arc", 5.4, n, width: 6.5) { return }
                put(SCNBox(width: 5.2, height: 4.8, length: 2.2, chamferRadius: 0), paint(0xe0d4b8), on: n, at: V3(0, 2.4, 0)); put(SCNBox(width: 2.0, height: 3.0, length: 2.3, chamferRadius: 0), paint(0x6f6658), on: n, at: V3(0, 1.5, 0))
                put(SCNCylinder(radius: 1.0, height: 2.3), paint(0x6f6658), on: n, at: V3(0, 3.0, 0), turn: V3(.pi / 2, 0, 0)); put(SCNBox(width: 5.6, height: 0.5, length: 2.5, chamferRadius: 0), paint(0xece2c8), on: n, at: V3(0, 5.05, 0))
            }
            stand(0.2, 28) { n in                                          // the Eiffel Tower: iron by day, gold by night
                if real("lm_eiffel", 19.8, n) { return }
                let iron = skin(Art.ironwork(0x7a6248, 0x8a7458), Art.ironwork(0xffc45a, 0xffe2a0), 4, 1)
                put(square(2.9, 7.2, 4.6), iron, on: n, at: V3(0, 2.3, 0), turn: q); put(SCNBox(width: 3.4, height: 0.35, length: 3.4, chamferRadius: 0), paint(0x5a4a38), on: n, at: V3(0, 4.75, 0))
                put(square(1.4, 2.9, 3.8), iron, on: n, at: V3(0, 6.8, 0), turn: q); put(SCNBox(width: 1.8, height: 0.3, length: 1.8, chamferRadius: 0), paint(0x5a4a38), on: n, at: V3(0, 8.8, 0))
                put(square(0.22, 1.4, 8.6), iron, on: n, at: V3(0, 13.2, 0), turn: q); put(SCNBox(width: 0.5, height: 0.5, length: 0.5, chamferRadius: 0), paint(0x5a4a38), on: n, at: V3(0, 17.7, 0))
                put(SCNCylinder(radius: 0.04, height: 1.6), paint(0x5a4a38), on: n, at: V3(0, 18.7, 0)); put(SCNSphere(radius: 0.16), paint(0xfff0c0, glow: 2.5), on: n, at: V3(0, 19.6, 0))
            }
        case .london:
            stand(0.0, 33) { n in                                           // the Shard: eight leaning planes of glass that never quite meet, splintering at the top
                put(square(0.55, 2.8, 15.6), glass(1, 6), on: n, at: V3(0, 7.8, 0), turn: q)
                for k in 0..<4 { let a = Float(k) * .pi / 2 + .pi / 4
                    put(SCNBox(width: 0.5, height: 2.6, length: 0.05, chamferRadius: 0), glass(1, 1), on: n, at: V3(cos(a) * 0.36, 16.6, sin(a) * 0.36), turn: V3(-sin(a) * 0.1, -a + .pi / 2, cos(a) * 0.1))
                }
                put(SCNBox(width: 3.0, height: 0.6, length: 3.0, chamferRadius: 0), paint(0x8a9098), on: n, at: V3(0, 0.3, 0))
            }
            stand(-0.22, 30) { n in                                          // the great wheel on the river, turning
                if real("lm_eye", 10.6, n, width: 12) { return }
                for s in [-1, 1] as [Float] { put(SCNBox(width: 0.14, height: 6.4, length: 0.14, chamferRadius: 0), paint(0xe8eef4), on: n, at: V3(s * 1.5, 2.9, -0.2), turn: V3(0, 0, s * 0.42)) }
                let wheel = SCNNode(); wheel.simdPosition = V3(0, 5.6, 0); n.addChildNode(wheel)
                let rim = SCNTorus(ringRadius: 4.8, pipeRadius: 0.07); rim.ringSegmentCount = 48; put(rim, paint(0xe8eef4), on: wheel, at: V3(0, 0, 0), turn: V3(.pi / 2, 0, 0))
                for k in 0..<16 {
                    let a = Float(k) * 0.3927
                    put(SCNBox(width: 0.03, height: 4.8, length: 0.03, chamferRadius: 0), paint(0xc8d0d8), on: wheel, at: V3(cos(a + 1.5708) * 2.4, sin(a + 1.5708) * 2.4, 0), turn: V3(0, 0, a))
                    put(SCNSphere(radius: 0.2), paint(0x9fe8ff, glow: 0.9), on: wheel, at: V3(cos(a) * 4.8, sin(a) * 4.8, 0))
                }
                wheel.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 6.283, duration: 60)))
            }
            stand(0.2, 28) { n in                                          // the great clock tower
                if real("lm_bigben", 18, n) { return }
                let stone = paint(0xc2ab7e), face = Art.material(Art.clock, emission: Art.clock, glow: 0.3); landmarkGlow.append(face); _ = far(face)
                put(SCNBox(width: 1.9, height: 10.2, length: 1.9, chamferRadius: 0), stone, on: n, at: V3(0, 5.1, 0))
                for s in [-0.5, 0, 0.5] as [Float] { put(SCNBox(width: 0.16, height: 9.6, length: 1.94, chamferRadius: 0), paint(0xa8905e), on: n, at: V3(s, 5.1, 0)) }
                put(SCNBox(width: 2.4, height: 2.4, length: 2.4, chamferRadius: 0), paint(0xcdb486), on: n, at: V3(0, 11.4, 0))
                put(SCNPlane(width: 2.0, height: 2.0), face, on: n, at: V3(0, 11.4, 1.21)); put(SCNPlane(width: 2.0, height: 2.0), face, on: n, at: V3(1.21, 11.4, 0), turn: V3(0, .pi / 2, 0)); put(SCNPlane(width: 2.0, height: 2.0), face, on: n, at: V3(-1.21, 11.4, 0), turn: V3(0, -.pi / 2, 0))
                put(SCNBox(width: 2.0, height: 1.0, length: 2.0, chamferRadius: 0), paint(0x8a7a5a), on: n, at: V3(0, 13.1, 0)); put(SCNPyramid(width: 2.4, height: 2.8, length: 2.4), paint(0x3a4448), on: n, at: V3(0, 13.6, 0))
                put(SCNCylinder(radius: 0.05, height: 1.4), paint(0xe8b84a), on: n, at: V3(0, 17.1, 0)); put(SCNSphere(radius: 0.14), paint(0xe8b84a, glow: 0.6), on: n, at: V3(0, 17.9, 0))
            }
        case .cairo:
            stand(-0.1, 34, sink: 2) { n in                                 // the three pyramids of Giza in their line across the desert, behind everything
                if Models.has("lm_pyramid") {
                    for (x, z, s) in [(-6.5, 0, 8.0), (2, 1.5, 7.0), (8.5, 3, 3.8)] as [(Float, Float, Float)] { _ = real("lm_pyramid", s, n, width: s * 1.75, at: V3(x, 0, z)) }
                    return
                }
                for (x, z, s) in [(-6.5, 0, 8.0), (2, 1.5, 7.0), (8.5, 3, 3.8)] as [(Float, Float, CGFloat)] { put(SCNPyramid(width: s * 1.57, height: s, length: s * 1.57), paint(0xd9b878), on: n, at: V3(x, 0, z), turn: V3(0, 0.5, 0)) }
                put(SCNPyramid(width: 2.1, height: 1.35, length: 2.1), paint(0xf2e6c8), on: n, at: V3(2, 5.66, 1.5), turn: V3(0, 0.5, 0))                  // the smooth casing still on the tip of the second
            }
            stand(-0.24, 30) { n in                                         // a great mosque: one wide dome with half-domes at its shoulders, and two tall minarets
                if real("lm_mosque", 11.2, n, width: 13) { return }
                let stone = paint(0xe6d6b0), dome = paint(0xcfd8d0)
                put(SCNBox(width: 9, height: 3.2, length: 5, chamferRadius: 0), stone, on: n, at: V3(0, 1.6, 0))
                for s in [-1, 1] as [Float] { put(SCNSphere(radius: 1.5), dome, on: n, at: V3(s * 3.0, 3.2, 0)) }
                put(SCNCylinder(radius: 2.4, height: 1.0), stone, on: n, at: V3(0, 3.7, 0)); put(SCNSphere(radius: 2.4), dome, on: n, at: V3(0, 4.2, 0)); put(SCNCylinder(radius: 0.05, height: 1.0), paint(0xe0b04a, glow: 0.5), on: n, at: V3(0, 7.0, 0))
                for sx in [-1, 1] as [Float] {
                    put(SCNCylinder(radius: 0.3, height: 9.5), stone, on: n, at: V3(sx * 5.2, 4.75, 2.2)); put(SCNCylinder(radius: 0.5, height: 0.25), stone, on: n, at: V3(sx * 5.2, 6.4, 2.2))
                    put(SCNCone(topRadius: 0, bottomRadius: 0.36, height: 1.6), paint(0x6a9a8a), on: n, at: V3(sx * 5.2, 10.3, 2.2)); put(SCNSphere(radius: 0.12), paint(0x7dffb0, glow: 1.6), on: n, at: V3(sx * 5.2, 8.9, 2.2))
                }
            }
            stand(0.2, 28) { n in                                           // the tower by the Nile: a lattice shaft that opens at the top like a lotus
                if real("lm_cairotw", 17.8, n) { return }
                let lattice = skin(Art.ironwork(0xd8c8a0, 0xc8b68a), Art.ironwork(0xffd9a0, 0xffc45a), 3, 1)
                put(SCNCylinder(radius: 1.5, height: 1.2), paint(0xb8a888), on: n, at: V3(0, 0.6, 0)); put(SCNCylinder(radius: 0.8, height: 12), lattice, on: n, at: V3(0, 7.2, 0))
                put(SCNCone(topRadius: 1.5, bottomRadius: 0.8, height: 1.6), lattice, on: n, at: V3(0, 14.0, 0)); put(SCNCylinder(radius: 1.5, height: 0.9), paint(0xe8dcc0, glow: 0.25), on: n, at: V3(0, 15.25, 0))
                put(SCNCone(topRadius: 0.1, bottomRadius: 0.9, height: 1.8), paint(0xc8b68a), on: n, at: V3(0, 16.6, 0)); put(SCNSphere(radius: 0.14), paint(0xff3b4a, glow: 2), on: n, at: V3(0, 17.6, 0))
            }
        case .ukiyoe:
            func cut(_ img: UIImage, _ size: Float, _ n: SCNNode, at p: V3) { let m = far(Art.material(img, lighting: .constant)); m.isDoubleSided = true; put(SCNPlane(width: CGFloat(size), height: CGFloat(size) * img.size.height / max(1, img.size.width)), m, on: n, at: p) }      // (as wide as `size`, as tall as the picture is)
            if let print = Art.ukPrintBand() { let deg = Float.pi / 180; skyBand(print, span: 70 * deg, el0: -10 * deg, el1: 37 * deg) }      // Hokusai's print, ahead in the sky
            stand(0.12, 34, sink: 1) { n in cut(Art.ukFuji(), 30, n, at: V3(0, 7.5, 0)) }                       // Fuji, as the print-makers cut it
            stand(-0.42, 30, sink: 3) { n in cut(Art.hokusaiWave ?? Art.ukCut("wave"), 15, n, at: V3(0, 7.5, 0)) }      // the Great Wave itself - Hokusai's - rearing up off to one side (the print is ahead, in the sky)
            stand(0.3, 30) { n in                                           // a five-storeyed pagoda
                var y: Float = 0
                for k in 0..<5 { let s = 3.4 - Float(k) * 0.45; put(SCNBox(width: CGFloat(s * 0.7), height: 1.6, length: CGFloat(s * 0.7), chamferRadius: 0), paint(0x8a3a2a), on: n, at: V3(0, y + 0.8, 0)); put(square(CGFloat(s * 0.3), CGFloat(s * 1.25), 0.9), paint(0x3a3a42), on: n, at: V3(0, y + 2.05, 0), turn: q); y += 2.5 }
                put(SCNCylinder(radius: 0.08, height: 3), paint(0xb89a3a), on: n, at: V3(0, y + 1.5, 0))
            }
        case .moon:
            stand(0.02, 33) { n in                                          // a rocket on its pad, ready to go home
                put(SCNCylinder(radius: 5, height: 0.6), paint(0x5a5e66), on: n, at: V3(0, 0.3, 0)); put(SCNCylinder(radius: 1.4, height: 14), paint(0xeef0f4), on: n, at: V3(0, 7.6, 0))
                put(SCNCone(topRadius: 0, bottomRadius: 1.4, height: 4), paint(0xeef0f4), on: n, at: V3(0, 16.6, 0)); put(SCNCylinder(radius: 1.42, height: 1.2), paint(0x2a3a6a), on: n, at: V3(0, 11, 0))
                for k in 0..<4 { let a = Float(k) * .pi / 2; put(SCNBox(width: 0.2, height: 3, length: 2, chamferRadius: 0), paint(0xd8322a), on: n, at: V3(cos(a) * 1.8, 2.2, sin(a) * 1.8), turn: V3(0, -a, 0)) }
                put(SCNSphere(radius: 0.3), paint(0xff3a3a, glow: 2.4), on: n, at: V3(0, 18.8, 0))
            }
            stand(-0.3, 29) { n in                                          // the big radio telescope
                put(SCNCylinder(radius: 0.5, height: 8), paint(0x9aa0a8), on: n, at: V3(0, 4, 0)); put(SCNCone(topRadius: 8, bottomRadius: 0.8, height: 3.4), paint(0xe6e8ec), on: n, at: V3(0, 10, 0), turn: V3(-0.6, 0, 0))
                put(SCNCylinder(radius: 0.1, height: 5), paint(0x9aa0a8), on: n, at: V3(0, 12, -1.4), turn: V3(-0.6, 0, 0))
            }
            stand(0.28, 28) { n in                                          // the habitat: domes, lit
                for (x, r) in [(-4, 4.5), (2, 6), (7, 3.5)] as [(Float, Float)] { put(SCNSphere(radius: CGFloat(r)), paint(0xe6e8ec), on: n, at: V3(x, 0, 0), scale: V3(1, 0.75, 1)) }
                for k in 0..<6 { put(SCNSphere(radius: 0.25), paint(0xfff2c8, glow: 1.6), on: n, at: V3(-4 + Float(k) * 2, 2.2 + Float(k % 2) * 0.6, -4), scale: V3(1, 1, 0.3)) }
            }
        case .inkWash:
            func peak(_ n: SCNNode, _ r: Float, _ h: Float, at x: Float) {     // a cluster of peaks painted in wash, stood up in the mist
                let m = far(Art.material(Art.inkCut(Int(r) % 2 == 0 ? "peaks" : "peaks2"), lighting: .constant)); m.isDoubleSided = true
                put(SCNPlane(width: CGFloat(h * 1.1), height: CGFloat(h * 1.1)), m, on: n, at: V3(x, h * 0.55, 0))
            }
            let deg = Float.pi / 180
            for back in [false, true] { skyBand(Art.inkBand(), span: 160 * deg, el0: -6 * deg, el1: 40 * deg, behind: back) }      // the ranges, ahead and behind
            stand(-0.42, 38, sink: 0) { n in let m = far(Art.material(Art.inkPoem(), lighting: .constant)); m.isDoubleSided = true; put(SCNPlane(width: 9, height: 12), m, on: n, at: V3(0, 16.5, 0)) }      // Wang Wei's verse, high in the sky
            stand(0.02, 36, sink: 4) { n in                                 // a needle of rock with a pagoda on its tip
                peak(n, 5, 24, at: 0)
                var y: Float = 24
                for k in 0..<4 { let s = 1.6 - Float(k) * 0.25; put(SCNBox(width: CGFloat(s * 0.6), height: 0.7, length: CGFloat(s * 0.6), chamferRadius: 0), paint(0xf0ece4), on: n, at: V3(0, y + 0.6, 0)); put(square(CGFloat(s * 0.2), CGFloat(s * 1.1), 0.4), paint(0x3a3a3e), on: n, at: V3(0, y + 1.15, 0), turn: q); y += 1.1 }
            }
            stand(-0.3, 34, sink: 4) { n in peak(n, 7, 20, at: -4); peak(n, 5, 26, at: 5) }          // two clusters of peaks in the mist
            stand(0.32, 32, sink: 4) { n in peak(n, 6, 18, at: 0); put(SCNBox(width: 0.6, height: 10, length: 0.2, chamferRadius: 0), paint(0xf8f6f0), on: n, at: V3(2.4, 9, -4.6)) }      // and a waterfall down the side of one
        case .upsideDown:
            let goldStone = paint(0xe8d2a8), gold = paint(0xffc86a, glow: 0.9), night = paint(0x14183a), cyan = paint(0x3ae8ff, glow: 2.2), pink = paint(0xff4ac8, glow: 2.0), white = paint(0xfff6e8, glow: 2.6)
            stand(0.0, 34, sink: 0) { n in                                  // two towers, one standing and one hanging, their spires touching across the gap with light between
                put(SCNBox(width: 3.6, height: 13, length: 3.6, chamferRadius: 0), goldStone, on: n, at: V3(0, 6.5, 0)); put(SCNCone(topRadius: 0, bottomRadius: 1.8, height: 5), gold, on: n, at: V3(0, 15.5, 0))
                put(SCNBox(width: 3.4, height: 13, length: 3.4, chamferRadius: 0), night, on: n, at: V3(0, 31.5, 0)); put(SCNCone(topRadius: 0, bottomRadius: 1.7, height: 5), cyan, on: n, at: V3(0, 22.5, 0), turn: V3(.pi, 0, 0))
                for k in 0..<6 { put(SCNBox(width: 3.5, height: 0.15, length: 3.5, chamferRadius: 0), k % 2 == 0 ? cyan : pink, on: n, at: V3(0, 26 + Float(k) * 2, 0)) }
                put(SCNSphere(radius: 0.9), white, on: n, at: V3(0, 19, 0))
            }
            stand(-0.32, 30, sink: 0) { n in                                // a clock tower of the night city, hanging upside down
                put(SCNBox(width: 3, height: 12, length: 3, chamferRadius: 0), night, on: n, at: V3(0, 30, 0)); put(SCNCylinder(radius: 1.1, height: 0.2), white, on: n, at: V3(0, 25.5, -1.55), turn: V3(.pi / 2, 0, 0))
                put(square(0, 3.4, 4), pink, on: n, at: V3(0, 22, 0), turn: V3(.pi, .pi / 4, 0))
            }
            stand(0.3, 31, sink: 0) { n in                                  // a golden dome below and its twin, in neon, above
                put(SCNSphere(radius: 5), gold, on: n, at: V3(0, 0, 0), scale: V3(1, 0.7, 1)); put(SCNSphere(radius: 5), night, on: n, at: V3(0, 38, 0), scale: V3(1, 0.7, 1))
                put(SCNTorus(ringRadius: 5, pipeRadius: 0.15), cyan, on: n, at: V3(0, 37.8, 0))
            }
        case .broken:
            let grey = paint(0x9a9ca2), skin = paint(0xc8c4bc), magenta = paint(0xff00dc, glow: 1.4)
            stand(0.0, 34) { n in                                           // the placeholder man, standing in the pose every unfinished character stands in
                for x in [-1.1, 1.1] as [Float] { put(SCNBox(width: 1.2, height: 9, length: 1.2, chamferRadius: 0), grey, on: n, at: V3(x, 4.5, 0)) }
                put(SCNBox(width: 4, height: 7, length: 2, chamferRadius: 0), grey, on: n, at: V3(0, 12.5, 0)); put(SCNBox(width: 16, height: 1.1, length: 1.1, chamferRadius: 0), skin, on: n, at: V3(0, 15, 0))
                put(SCNSphere(radius: 1.6), skin, on: n, at: V3(0, 18, 0))
            }
            stand(-0.28, 30) { n in                                         // a tower half built: solid below, only its wireframe above
                let wire = far(Art.material(UIColor(hex: Art.BG.wire), lighting: .constant, emission: UIColor(hex: Art.BG.wire), glow: 1.4)); wire.fillMode = .lines
                let proto = far(Art.material(Art.protoGrid(256, base: Art.BG.orange, line: 0x5a2a0a), repeats: true))
                put(SCNBox(width: 6, height: 11, length: 6, chamferRadius: 0), proto, on: n, at: V3(0, 5.5, 0))
                let top = SCNBox(width: 6, height: 15, length: 6, chamferRadius: 0); top.widthSegmentCount = 3; top.heightSegmentCount = 8; top.lengthSegmentCount = 3
                put(top, wire, on: n, at: V3(0, 18.5, 0))
            }
            stand(0.3, 29) { n in                                           // a 404, turning in the sky, and a cube that never loaded
                let m = far(Art.material(Art.brokenCut("404"), lighting: .constant)); m.isDoubleSided = true
                put(SCNPlane(width: 14, height: 7), m, on: n, at: V3(0, 14, 0)).runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 9)))
                put(SCNBox(width: 4, height: 4, length: 4, chamferRadius: 0), far(Art.material(Art.bgMissing)), on: n, at: V3(6, 7, 0), turn: V3(0.5, 0.6, 0.3)).runAction(.repeatForever(.rotateBy(x: 1, y: 2, z: 0, duration: 5)))
                _ = magenta
            }
        case .glass:
            func clear(_ hex: UInt32, _ a: CGFloat) -> SCNMaterial { far(Art.clearGlass(hex, base: a, edge: 0.98, glow: 0.08)) }
            stand(0.02, 34) { n in                                          // the glass spire: a six-sided needle of glass round a column of quartz, the sunlight striking its tip and fanning out
                let shaft = SCNCylinder(radius: 1.5, height: 20); shaft.radialSegmentCount = 6; put(shaft, clear(0xd8f4ff, 0.5), on: n, at: V3(0, 10, 0))
                let tip = SCNCone(topRadius: 0, bottomRadius: 1.5, height: 5); tip.radialSegmentCount = 6; put(tip, clear(0xeefaff, 0.6), on: n, at: V3(0, 22.5, 0))
                for k in 0..<5 { let hh = Float(5 + k * 2), c = SCNCylinder(radius: CGFloat(0.5 + Float(k % 2) * 0.3), height: CGFloat(hh)); c.radialSegmentCount = 6; put(c, clear(Art.GL.tints[k % Art.GL.tints.count], 0.5), on: n, at: V3(Float(k) * 1.1 - 2.2, hh / 2, 1.5), turn: V3(0, 0, Float(k - 2) * 0.12)) }
                let fan = far(Art.material(Art.sunShaft, lighting: .constant)); fan.isDoubleSided = true; fan.transparency = 0.16      // laid over, faint: anything brighter blooms over the whole street
                for (k, a) in ([-0.5, -0.8, -1.1] as [Float]).enumerated() { put(SCNPlane(width: CGFloat(3 + k), height: 26), fan, on: n, at: V3(sin(a) * 13, 22 - cos(a) * 13, 0.5), turn: V3(0, 0, -a)) }
                put(SCNSphere(radius: 0.5), paint(0xffffff, glow: 2.4), on: n, at: V3(0, 25.2, 0))
            }
            stand(-0.3, 29) { n in                                          // a crystal palace: a long hall of glass under a barrel vault, the higher vault of its transept across the middle
                put(SCNCylinder(radius: 2.5, height: 18), clear(0xe8f8ff, 0.6), on: n, at: V3(0, 4, 0), turn: V3(0, 0, .pi / 2))      // the vaults first: the hall drawn after hides their lower halves
                put(SCNCylinder(radius: 3.4, height: 7), clear(0xf0faff, 0.62), on: n, at: V3(0, 5, 0), turn: V3(.pi / 2, 0, 0))
                put(SCNBox(width: 18, height: 4, length: 5, chamferRadius: 0), skin(Art.glassFacade(0, lit: false), Art.glassFacade(0, lit: true), 4, 1), on: n, at: V3(0, 2, 0))
                let arch = UIBezierPath()                                       // an iron rib over the vault: a half ring
                for i in 0...16 { let t = CGFloat(i) / 16 * .pi, p = CGPoint(x: cos(t) * 2.58, y: sin(t) * 2.58); if i == 0 { arch.move(to: p) } else { arch.addLine(to: p) } }
                for i in (0...16).reversed() { let t = CGFloat(i) / 16 * .pi; arch.addLine(to: CGPoint(x: cos(t) * 2.44, y: sin(t) * 2.44)) }
                arch.close()
                for k in 0..<9 { put(SCNShape(path: arch, extrusionDepth: 0.1), paint(0xf4fbff, glow: 0.5), on: n, at: V3(Float(k) * 2.2 - 8.8, 4, 0), turn: V3(0, .pi / 2, 0)) }
                put(SCNSphere(radius: 0.3), paint(0xffe08a, glow: 2), on: n, at: V3(0, 8.6, 0))
            }
            stand(0.3, 30) { n in                                           // a giant hourglass in a frame of polished steel, its pale sand running
                let gold = paint(0xc4ccd0), sand = paint(0xe6e2d8)
                for y in [0.4, 15.6] as [Float] { put(SCNCylinder(radius: 4.2, height: 0.8), gold, on: n, at: V3(0, y, 0)) }
                for k in 0..<3 { let a = Float(k) / 3 * 2 * .pi; put(SCNCylinder(radius: 0.25, height: 15), gold, on: n, at: V3(cos(a) * 3.8, 8, sin(a) * 3.8)) }
                put(SCNCone(topRadius: 0.3, bottomRadius: 3.4, height: 7.2), clear(0xeefaff, 0.4), on: n, at: V3(0, 4.4, 0)); put(SCNCone(topRadius: 3.4, bottomRadius: 0.3, height: 7.2), clear(0xeefaff, 0.4), on: n, at: V3(0, 11.6, 0))
                put(SCNCone(topRadius: 0, bottomRadius: 3.0, height: 2.6), sand, on: n, at: V3(0, 2.1, 0)); put(SCNCone(topRadius: 2.2, bottomRadius: 0.4, height: 2.4), sand, on: n, at: V3(0, 9.6, 0))
                put(SCNCylinder(radius: 0.08, height: 5.6), paint(0xeeeae2, glow: 0.4), on: n, at: V3(0, 5.6, 0))
            }
        case .lineCity:
            func drawn(_ kind: String, _ size: Float, _ n: SCNNode, at p: V3) { let m = far(Art.material(Art.lineCut(kind), lighting: .constant)); m.isDoubleSided = true; let pn = put(SCNPlane(width: CGFloat(size), height: CGFloat(size)), m, on: n, at: p); let c = SCNBillboardConstraint(); c.freeAxes = .Y; pn.constraints = [c] }
            stand(0.04, 33) { n in drawn("tower", 15, n, at: V3(0, 7, 0)) }                    // a tall tower, drawn
            stand(-0.3, 34, sink: 2) { n in drawn("mountain", 26, n, at: V3(0, 11, 0)) }       // mountains, drawn
            stand(0.3, 28) { n in drawn("tree", 14, n, at: V3(0, 6.5, 0)) }
        case .codeCity:
            let code = skin(Art.codeFacade(0, lit: false), Art.codeFacade(0, lit: true), 2, 6)
            stand(0.0, 32) { n in                                           // the Core: a black monolith of a tower, code pouring down it, a red light on its mast
                put(SCNBox(width: 3.4, height: 19, length: 3.4, chamferRadius: 0), code, on: n, at: V3(0, 9.5, 0)); put(SCNBox(width: 2.2, height: 3, length: 2.2, chamferRadius: 0), code, on: n, at: V3(0, 20.5, 0))
                put(SCNCylinder(radius: 0.06, height: 4), paint(0x0a1a0e), on: n, at: V3(0, 24, 0)); put(SCNSphere(radius: 0.22), paint(0xff3a3a, glow: 2.6), on: n, at: V3(0, 26.1, 0))
            }
            stand(-0.26, 28) { n in                                         // a globe of green light, turning
                let g = SCNNode(); g.simdPosition = V3(0, 9, 0); n.addChildNode(g)
                for k in 0..<4 { put(SCNTorus(ringRadius: 4.2, pipeRadius: 0.05), paint(0x3aff6a, glow: 1.8), on: g, at: V3(0, 0, 0), turn: V3(.pi / 2, Float(k) * .pi / 4, 0)) }
                put(SCNTorus(ringRadius: 4.2, pipeRadius: 0.05), paint(0x3aff6a, glow: 1.8), on: g, at: V3(0, 0, 0))
                put(SCNSphere(radius: 0.8), paint(0xd8ffe0, glow: 2.2), on: g, at: V3(0, 0, 0))
                g.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 16)))
                put(SCNCylinder(radius: 0.3, height: 4.8), paint(0x0a1a0e), on: n, at: V3(0, 2.4, 0))
            }
            stand(0.27, 30) { n in                                          // twin towers joined by bridges of light
                for x in [-2.2, 2.2] as [Float] { put(SCNBox(width: 2.4, height: 15, length: 2.4, chamferRadius: 0), code, on: n, at: V3(x, 7.5, 0)) }
                for y in [6, 10, 13] as [Float] { put(SCNBox(width: 2.0, height: 0.25, length: 0.6, chamferRadius: 0), paint(0x3aff6a, glow: 2), on: n, at: V3(0, y, 0)) }
            }
        case .starryNight:
            let cyp = far(Art.material(Art.skin("vgcypress"), repeats: true)), hill = far(Art.material(Art.skin("vghill"), repeats: true)), stone = far(Art.material(Art.skin("vgstone"), repeats: true)), spire = far(Art.material(Art.skin("vgroof"), repeats: true))
            stand(0.22, 26) { n in                                          // the great cypress of the painting's foreground: a dark flame licking at the sky
                for k in 0..<10 { let t = Float(k) / 9, r = 1.9 * (1 - t * 0.8); put(SCNSphere(radius: 1), cyp, on: n, at: V3(sin(t * 4.2) * 0.6 * t, 1.4 + t * 14, cos(t * 3.1) * 0.3 * t), scale: V3(r, 2.0, r * 0.9)) }
                put(SCNCone(topRadius: 0.02, bottomRadius: 0.35, height: 2.6), cyp, on: n, at: V3(sin(4.2) * 0.6, 16.6, 0))
            }
            stand(0.02, 31) { n in                                          // the church below the hills, its steeple as thin as a needle
                put(SCNBox(width: 4.2, height: 2.2, length: 2.0, chamferRadius: 0), stone, on: n, at: V3(0, 1.1, 0)); put(SCNPyramid(width: 4.4, height: 1.2, length: 2.2), paint(0x1d3266), on: n, at: V3(0, 2.2, 0))
                put(SCNBox(width: 1.2, height: 4.6, length: 1.2, chamferRadius: 0), stone, on: n, at: V3(1.6, 2.3, 0)); put(SCNCone(topRadius: 0.02, bottomRadius: 0.7, height: 6.5), spire, on: n, at: V3(1.6, 7.85, 0))
                for k in 0..<3 { put(SCNBox(width: 0.3, height: 0.42, length: 0.05, chamferRadius: 0), paint(0xf4c84a, glow: 1.6), on: n, at: V3(-1.2 + Float(k) * 0.9, 1.2, 1.02)) }
            }
            stand(-0.3, 34, sink: 2) { n in                                 // the Alpilles, rolling blue
                put(SCNSphere(radius: 1), hill, on: n, at: V3(0, 0, 0), scale: V3(16, 6, 5)).renderingOrder = -97
                put(SCNSphere(radius: 1), hill, on: n, at: V3(-11, -0.5, 1), scale: V3(10, 4.2, 4)).renderingOrder = -97
            }
        }
        return (p, landmarks, landmarkGlow, landmarkHaze)
    }

    /// The city's surfaces as they will be dressed (sky photograph, ground, walls, crates), on spare materials: handed to the renderer
    /// ahead of time, their pictures are loaded and their shaders built before the real ones are switched over to them.
    private static func look(_ t: Theme) -> [SCNMaterial] {
        var out: [SCNMaterial] = []
        let deck = SCNMaterial(); Art.deck(deck, t); out.append(deck)
        let own: String? = t.place == .desMoines ? "barn" : t.place == .beijing ? "citywall" : nil
        for i in 0..<Art.facades.count {
            let m = Art.material(Art.facades[i], emission: Art.facadeGlow, glow: 0.3, repeats: true)
            if let own { if !Art.real(m, skin: own) { m.diffuse.contents = Art.skin(own) } } else { Art.facade(m, t.place, i) }
            out.append(m)
        }
        let crate = Art.material(Art.crate); crate.diffuse.contents = Art.crateSkin(t.place); out.append(crate)
        let wall = Art.material(UIColor(hex: 0x232842)); wall.diffuse.contents = Art.wallSkin(t.place); wall.emission.contents = Art.wallSkin(t.place, lit: true); out.append(wall)
        if let photo = Art.pic(t.sky.file) { let sky = SCNMaterial(); sky.diffuse.contents = photo; sky.diffuse.mipFilter = .linear; out.append(sky) }
        if t.place == .codeCity { let sky = SCNMaterial(); sky.diffuse.contents = Art.codeSky(); out.append(sky) }
        if t.place == .lineCity || t.place.world { let sky = SCNMaterial(); sky.diffuse.contents = Art.worldSky(t.place); out.append(sky) }
        if t.place == .starryNight {                                        // the painted sky, and the swirl and the easel's canvas, painted ahead too
            let sky = SCNMaterial(); sky.diffuse.contents = Art.starrySky(); sky.diffuse.mipFilter = .linear; out.append(sky)
            let swirl = Art.material(Art.swirlDisc, lighting: .constant, emission: Art.swirlDisc, glow: 0.9); swirl.isDoubleSided = true; swirl.writesToDepthBuffer = false; out.append(swirl)
            out.append(Art.material(Art.skin("vgcanvas"), emission: Art.skin("vgcanvaslit"), glow: 0.8))
        }
        return out
    }

    /// Props for the opening chase: a pipe to slide under, a crate to vault, and the drone that is after him. Gone once the title is up.
    private func buildIntroSet() {
        func add(_ g: SCNGeometry, _ m: SCNMaterial, to parent: SCNNode, at p: V3, turn: V3 = V3(0, 0, 0)) {
            g.materials = [m]; let n = SCNNode(geometry: g); n.simdPosition = p; n.simdEulerAngles = turn; parent.addChildNode(n)
        }
        let pipe = Art.material(Art.hazard, repeats: true); pipe.diffuse.contentsTransform = SCNMatrix4MakeScale(1, 14, 1)
        add(SCNCylinder(radius: 0.17, height: 9.6), pipe, to: introSet, at: V3(0, 1.42, -31), turn: V3(0, 0, .pi / 2))
        for s in [-1, 1] as [Float] { add(SCNCylinder(radius: 0.12, height: 1.6), tint(0x2a2f42), to: introSet, at: V3(s * 4.6, 0.8, -31)) }
        add(SCNBox(width: 1.7, height: 1.0, length: 1.3, chamferRadius: 0.05), Art.material(Art.crate), to: introSet, at: V3(-2.2, 0.5, -20))
        add(SCNBox(width: 1.5, height: 0.38, length: 0.85, chamferRadius: 0.12), tint(0x2a2f42), to: introDrone, at: V3(0, 0, 0))
        add(SCNBox(width: 1.05, height: 0.1, length: 0.87, chamferRadius: 0), tint(0xff3b4a, 2), to: introDrone, at: V3(0, -0.11, 0))
        for s in [-1, 1] as [Float] { add(SCNCylinder(radius: 0.46, height: 0.04), tint(0x9aa3b5), to: introDrone, at: V3(s * 0.86, 0.24, 0)) }
        add(SCNSphere(radius: 0.12), tint(0xff3b4a, 2.5), to: introDrone, at: V3(-0.22, -0.05, 0.45))      // it is the police: red and blue
        add(SCNSphere(radius: 0.12), tint(0x3b6bff, 2.5), to: introDrone, at: V3(0.22, -0.05, 0.45))
        introSet.isHidden = true; introDrone.isHidden = true
        scene.rootNode.addChildNode(introSet); scene.rootNode.addChildNode(introDrone)
    }

    /// Life beyond the rooftops: streets and traffic far below, aircraft lights crossing the sky, weather - and the props for a lost run.
    private func buildCityLife() {
        let root = scene.rootNode
        for i in 0..<5 {                                                    // aircraft: small lights crossing high up, blinking
            let pivot = SCNNode(), s = SCNSphere(radius: 0.14); s.segmentCount = 8
            let m = Art.material(UIColor.white, lighting: .constant, emission: UIColor(hex: i % 2 == 0 ? 0xffffff : 0xff5a5a), glow: 2); m.writesToDepthBuffer = false; m.readsFromDepthBuffer = false
            s.materials = [m]
            let n = SCNNode(geometry: s); n.simdPosition = V3(0, 9 + Float(i) * 3.2, 36); n.renderingOrder = -94; n.castsShadow = false
            pivot.addChildNode(n); planes.addChildNode(pivot)
        }
        backdrop.addChildNode(planes)

        weather.particleImage = Art.dot; weather.birthRate = 0; weather.isLightingEnabled = false; weather.isLocal = false
        weatherNode.addParticleSystem(weather); root.addChildNode(weatherNode)

        // a lost run: tears, and his own small rain cloud
        tears.particleImage = Art.dot; tears.birthRate = 0; tears.particleLifeSpan = 0.55; tears.particleSize = 0.035; tears.particleSizeVariation = 0.01; tears.stretchFactor = 0.03
        tears.particleVelocity = 1.3; tears.particleVelocityVariation = 0.5; tears.emittingDirection = SCNVector3(0, 0.6, 1); tears.spreadingAngle = 70
        tears.acceleration = SCNVector3(0, -7, 0); tears.particleColor = UIColor(hex: 0xcfeeff, alpha: 1); tears.isLightingEnabled = false
        let eyes = SCNNode(); eyes.simdPosition = V3(0, 0.98, 0.3); eyes.addParticleSystem(tears); heroHolder.addChildNode(eyes)
        let cp = SCNPlane(width: 1.5, height: 0.7), cm = Art.material(Art.cloud, lighting: .constant); cm.multiply.contents = UIColor(hex: 0x717a94); cm.isDoubleSided = true; cm.writesToDepthBuffer = false
        cp.materials = [cm]; sadCloud.geometry = cp; sadCloud.simdPosition = V3(0, 1.66, 0.1); sadCloud.constraints = [SCNBillboardConstraint()]; sadCloud.opacity = 0; sadCloud.castsShadow = false
        heroHolder.addChildNode(sadCloud)
        sadRain.particleImage = Art.dot; sadRain.birthRate = 0; sadRain.particleLifeSpan = 0.36; sadRain.particleSize = 0.02; sadRain.particleVelocity = 4.2; sadRain.stretchFactor = 0.012
        sadRain.emittingDirection = SCNVector3(0, -1, 0); sadRain.spreadingAngle = 3; sadRain.emitterShape = SCNBox(width: 1.0, height: 0.02, length: 0.4, chamferRadius: 0)
        sadRain.particleColor = UIColor(hex: 0xd8ecff, alpha: 0.95); sadRain.isLightingEnabled = false
        sadRainNode.simdPosition = V3(0, 1.56, 0.1); sadRainNode.addParticleSystem(sadRain); heroHolder.addChildNode(sadRainNode)
        for n in marks {                                                    // the little signs that float over him: stars, sweat, sparks of temper
            let p = SCNPlane(width: 0.26, height: 0.26), m = SCNMaterial(); m.lightingModel = .constant; m.isDoubleSided = true; m.writesToDepthBuffer = false
            p.materials = [m]; n.geometry = p; n.constraints = [SCNBillboardConstraint()]; n.castsShadow = false; n.isHidden = true; n.renderingOrder = 20
            heroHolder.addChildNode(n)
        }
    }

    /// Stars round a dizzy head, a bead of sweat, sparks of temper, lightning: whatever goes with the way he is taking it.
    private func showMarks(_ act: Int, _ dt: Float) {
        if act != marksFor {
            marksFor = act
            let sign = act == 1 ? "⚡️" : act == 2 ? "💢" : act == 3 ? "⭐️" : "💧"
            for n in marks { n.isHidden = true; n.opacity = 1; if act > 0 { n.geometry?.firstMaterial?.diffuse.contents = Art.emoji(sign) } }
            sadCloud.geometry?.firstMaterial?.multiply.contents = UIColor(hex: act == 1 ? 0x3d4258 : 0x717a94)      // a thundercloud is darker
            sadCloud.simdPosition.y = act == 1 ? 2.32 : 1.66; sadRainNode.simdPosition.y = act == 1 ? 2.2 : 1.56
            sadCloud.simdScale = V3(repeating: act == 1 ? 1.25 : 1)
        }
        guard act > 0 else { return }
        let t = phaseT
        switch act {
        case 1:                                                             // lightning out of the cloud, and the whole roof lit by it
            boltIn -= dt; boltT -= dt
            if boltIn < 0 { boltIn = rnd(0.9, 2.1); boltT = Calm.on ? 0.9 : 0.16; if !Calm.on { lightDim = 2.1 }; Sound.shared.play(.impact, volume: 0.22) }      // (Reduce Flashing: the bolt stays a while and lights nothing)
            for (i, n) in marks.enumerated() { n.isHidden = i > 1 || boltT <= 0; n.simdPosition = V3(i == 0 ? -0.5 : 0.46, 1.98 - 0.12 * Float(i), 0.12); n.simdScale = V3(repeating: 1.5) }
        case 2:                                                             // temper flaring off him
            for (i, n) in marks.enumerated() {
                let u = (t * 1.5 + Float(i) * 0.37).truncatingRemainder(dividingBy: 1)
                n.isHidden = i > 2; n.simdPosition = V3(-0.45 + 0.45 * Float(i), 0.7 + 0.55 * u, -0.55 + 0.3 * Float(i)); n.simdScale = V3(repeating: 0.6 + 0.9 * sin(u * .pi)); n.opacity = CGFloat(1 - u * u)
            }
        case 3:                                                             // stars going round his head
            for (i, n) in marks.enumerated() {
                let a = t * 4.2 + Float(i) * .pi / 2
                n.isHidden = false; n.simdPosition = V3(cos(a) * 0.32, 1.1 + 0.04 * sin(a * 2), 0.06 + sin(a) * 0.32); n.simdScale = V3(repeating: 0.72)
            }
        default:                                                            // a bead of sweat, over and over
            for (i, n) in marks.enumerated() {
                let u = (t * 0.9 + Float(i) * 0.5).truncatingRemainder(dividingBy: 1)
                n.isHidden = i > 1; n.simdPosition = V3(i == 0 ? 0.2 : -0.17, 1.86 - 0.26 * u, 0.12); n.simdScale = V3(repeating: 0.55); n.opacity = CGFloat(min(1, 3 * u) * (1 - u * u))
            }
        }
    }

    /// The time tunnel: a tube of light round the track, built once. While he is inside, the city is put away and the tube is shown instead.
    private func buildTunnelScene() {
        let t = SCNCylinder(radius: 8.5, height: 320); t.radialSegmentCount = 32; t.materials = [tubeMat]
        tubeMat.isDoubleSided = true
        tubeMat.diffuse.contentsTransform = SCNMatrix4MakeScale(3, 14, 1); tubeMat.emission.contentsTransform = SCNMatrix4MakeScale(3, 14, 1)
        tubeNode.geometry = t; tubeNode.simdEulerAngles = V3(.pi / 2, 0, 0); tubeNode.castsShadow = false; tubeNode.isHidden = true
        scene.rootNode.addChildNode(tubeNode)
    }

    private var inTunnel: Bool { inRealm != nil }
    /// Swaps the city for the tunnel, Heaven or Hell, and back again. The skyline, the towers and the weather are put away while he is
    /// inside; each of the three has its own surroundings and its own air (the fog), and in Heaven he wears a halo and in Hell horns.
    private func setRealm(_ r: Realm?) {
        guard r != inRealm else { return }
        if let r { if r == .tunnel { Records.add(.tunnels) } else { Records.saw(.realms, [.heaven: 1, .hell: 2, .bruce: 3][r] ?? 0) } }
        if r == .bruce && wearing == .king { Records.best(.kingHome, 1) }   // TRUE SELF: King Bruce comes home
        if inRealm == nil { savedFog = (scene.fogStartDistance, scene.fogEndDistance, (scene.fogColor as? UIColor) ?? UIColor.black) }
        inRealm = r
        let on = r != nil
        backdrop.isHidden = on; scenery.root.isHidden = on; weatherNode.isHidden = on
        world.showTunnel(on); tubeNode.isHidden = r != .tunnel
        heavenSky.isHidden = r != .heaven; hellSky.isHidden = r != .hell; embers.birthRate = r == .hell ? 120 : 0
        bruceSky.isHidden = r != .bruce; confetti.birthRate = r == .bruce ? 90 : 0
        halo.isHidden = r != .heaven; horns.isHidden = r != .hell; crown.isHidden = r != .bruce
        switch r {
        case .tunnel: scene.fogStartDistance = 30; scene.fogEndDistance = 170; scene.fogColor = UIColor(hex: 0x060512)
        case .heaven: scene.fogStartDistance = 55; scene.fogEndDistance = 260; scene.fogColor = UIColor(hex: 0xa9c4e6)
        case .hell: scene.fogStartDistance = 25; scene.fogEndDistance = 160; scene.fogColor = UIColor(hex: 0x3a0805)
        case .bruce: scene.fogStartDistance = 40; scene.fogEndDistance = 220; scene.fogColor = UIColor(hex: 0x2a0a3a)
        case nil: if let f = savedFog { scene.fogStartDistance = f.0; scene.fogEndDistance = f.1; scene.fogColor = f.2 }
        }
    }

    // Heaven's sky (blue overhead, gold at the horizon, a sun throwing rays, clouds all round) and Hell's (black and red, volcanoes,
    // a blood moon, embers drifting up). Both ride with the camera like the city's sky, drawn first and never written to depth.
    private let heavenSky = SCNNode(), hellSky = SCNNode(), halo = SCNNode(), horns = SCNNode(), embers = SCNParticleSystem()
    private let bruceSky = SCNNode(), crown = SCNNode(), confetti = SCNParticleSystem()
    private func buildRealmSkies() {
        func far(_ g: SCNGeometry, _ img: UIImage, to parent: SCNNode, at p: V3 = V3(0, 0, 0), order: Int, add: Bool = false, inside: Bool = false) -> SCNNode {
            let m = Art.material(img, lighting: .constant); m.writesToDepthBuffer = false; m.readsFromDepthBuffer = false
            if add { m.blendMode = .add }
            if inside { m.cullMode = .front } else { m.isDoubleSided = true }
            g.materials = [m]; let n = SCNNode(geometry: g); n.simdPosition = p; n.renderingOrder = order; n.castsShadow = false; parent.addChildNode(n); return n
        }
        for (node, sky, ring, ringY) in [(heavenSky, Art.heavenSky, Art.cloudRing, Float(-1.5)), (hellSky, Art.hellSky, Art.volcanoRing, Float(1.0)), (bruceSky, Art.bruceSky, Art.stadium, Float(0.5))] {
            let dome = SCNSphere(radius: 40); dome.segmentCount = 32
            _ = far(dome, sky, to: node, order: -100, inside: true)
            let band = SCNCylinder(radius: 34, height: 9); band.radialSegmentCount = 48
            let bn = far(band, ring, to: node, at: V3(0, ringY, 0), order: -97, inside: true)
            bn.geometry?.materials = [bn.geometry!.materials[0], SCNMaterial(), SCNMaterial()].map { m in if m.diffuse.contents == nil { m.transparency = 0; m.writesToDepthBuffer = false }; return m }
            bn.geometry?.firstMaterial?.diffuse.contentsTransform = SCNMatrix4MakeScale(node === bruceSky ? -3 : 3, 1, 1); bn.geometry?.firstMaterial?.diffuse.wrapS = .repeat      // seen from inside, so the stadium's lettering is flipped back
            node.isHidden = true; scene.rootNode.addChildNode(node)
        }
        // Heaven: the sun, and its rays turning slowly
        let sun = SCNPlane(width: 7, height: 7)
        let sn = far(sun, Art.glow(0xffd76a), to: heavenSky, at: V3(9, 17, 30), order: -96, add: true); sn.constraints = [SCNBillboardConstraint()]; sn.opacity = 0.85
        let rays = SCNNode(); rays.simdPosition = V3(9, 17, 29.5); rays.opacity = 0.3; heavenSky.addChildNode(rays)
        for k in 0..<8 {
            let ray = SCNPlane(width: 2.4, height: 30)
            let rn = far(ray, Art.ray(0xfff3c0), to: rays, at: V3(0, 0, 0), order: -95, add: true)
            rn.pivot = SCNMatrix4MakeTranslation(0, -15, 0); rn.simdEulerAngles = V3(0, 0, Float(k) / 8 * 2 * .pi)
        }
        rays.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 6.283, duration: 40)))
        // Hell: a blood moon low over the volcanoes, and embers rising round him
        let moon = SCNPlane(width: 9, height: 9)
        let mn = far(moon, Art.glow(0xff2a10), to: hellSky, at: V3(-8, 7, 33), order: -96, add: true); mn.constraints = [SCNBillboardConstraint()]
        embers.particleImage = Art.dot; embers.birthRate = 0; embers.particleLifeSpan = 3; embers.particleLifeSpanVariation = 1; embers.particleSize = 0.07; embers.particleSizeVariation = 0.04
        embers.particleVelocity = 2.2; embers.particleVelocityVariation = 1.2; embers.emittingDirection = SCNVector3(0.1, 1, 0); embers.spreadingAngle = 30
        embers.emitterShape = SCNBox(width: 24, height: 1, length: 40, chamferRadius: 0); embers.blendMode = .additive; embers.isLightingEnabled = false
        embers.particleColor = UIColor(hex: 0xff7a1a, alpha: 0.9); embers.propertyControllers = [.opacity: fade()]
        let en = SCNNode(); en.simdPosition = V3(0, -3, 10); en.addParticleSystem(embers); hellSky.addChildNode(en)
        // His world: his face for the moon, spotlights sweeping the sky, and confetti coming down
        let moonFace = SCNPlane(width: 8, height: 8)
        let mf = far(moonFace, Art.faceDisc, to: bruceSky, at: V3(-8, 10, 30), order: -96); mf.constraints = [SCNBillboardConstraint()]
        for k in 0..<5 {
            let beam = SCNPlane(width: 2.2, height: 34)
            let bn = far(beam, Art.ray(k % 2 == 0 ? 0xffe9a8 : 0xff8fd0), to: bruceSky, at: V3(Float(k - 2) * 8, -6, 28), order: -95, add: true)
            bn.pivot = SCNMatrix4MakeTranslation(0, -17, 0); bn.simdEulerAngles = V3(0, 0, Float(k - 2) * 0.25)
            bn.runAction(.repeatForever(.sequence([.rotateTo(x: 0, y: 0, z: CGFloat(Float(k - 2) * 0.25 + 0.45), duration: Double(2.2 + Float(k) * 0.3)), .rotateTo(x: 0, y: 0, z: CGFloat(Float(k - 2) * 0.25 - 0.45), duration: Double(2.2 + Float(k) * 0.3))])))
        }
        confetti.particleImage = Art.dot; confetti.birthRate = 0; confetti.particleLifeSpan = 3.5; confetti.particleSize = 0.08; confetti.particleSizeVariation = 0.04
        confetti.particleVelocity = 2; confetti.particleVelocityVariation = 1; confetti.emittingDirection = SCNVector3(0, -1, 0); confetti.spreadingAngle = 40
        confetti.particleColor = UIColor(hex: 0xffc61a); confetti.particleColorVariation = SCNVector4(1, 0.3, 0.2, 0); confetti.particleAngularVelocity = 200
        confetti.emitterShape = SCNBox(width: 24, height: 1, length: 36, chamferRadius: 0); confetti.isLightingEnabled = false
        let cf = SCNNode(); cf.simdPosition = V3(0, 9, 12); cf.addParticleSystem(confetti); bruceSky.addChildNode(cf)
        // Heaven, Hell and his own world are handed to the renderer a few seconds after launch (while the opening plays), so that the
        // first time he goes through one of their gates nothing has to be built on the spot.
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, let v = self.view else { return }
            v.prepare(self.world.realmMaterials() + [self.heavenSky, self.hellSky, self.bruceSky]) { _ in }
        }
    }

    /// Everything that keeps the city alive each frame: weather round the camera, the streets below, aircraft, fireworks, light and colour.
    private func cityLife(_ dt: Float) {
        var f = camLook - camPos; f.y = 0
        let len = simd_length(f); f = len > 0.01 ? f / len : V3(0, 0, 1)
        weatherNode.simdPosition = camPos + f * 18 + V3(0, weatherLift, 0)
        if Theme.current.place == .codeCity, !inTunnel {                    // Code City: the code falls - in the sky and down every tower
            skyDusk.geometry?.firstMaterial?.diffuse.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(10, 5, 1), SCNMatrix4MakeTranslation(0, -clock * 0.22, 0))
            scenery.scrollCode(clock); world.scrollCode(clock)
        }
        scenery.root.simdPosition.y = world.baseY - Theme.current.drop        // the ground stays where it is: it is the course that climbs and falls above it
        scenery.update(cam: camPos, dt: dt)
        for (i, p) in planes.childNodes.enumerated() {
            p.simdEulerAngles = V3(0, clock * (0.03 + 0.012 * Float(i)) * (i % 2 == 0 ? 1 : -1) + Float(i) * 1.7, 0)
            p.childNodes.first?.opacity = sin(clock * 6 + Float(i)) > 0.2 ? 1 : 0.25
        }
        if phase == .playing, nightness > 0.6, !Theme.current.place.painted { fireworkIn -= dt; if fireworkIn < 0 { firework(); fireworkIn = rnd(1.4, 4.5) } }
        lightDim += (1 - lightDim) * (1 - exp(-9 * dt))
        ambient.intensity = CGFloat(baseAmbient * lightDim); sun.intensity = CGFloat(baseSun * lightDim)
        let grey = phase == .dying || (phase == .over && !overBest) || (phase == .intro && introFrozen)      // the colour drains out of a lost run, and out of the freeze-frame
        let post = inTunnel ? nil : Post.kind(Theme.current.place)      // Thermal City and Comic Pop City are seen through a filter, taken off in the tunnel
        if post != postKind || !postSet { postSet = true; postKind = post; DispatchQueue.main.async { [weak self] in self?.view?.technique = post.flatMap { Post.technique($0) } } }
        sat += ((grey ? 0.3 : Theme.current.place == .lineCity && !inTunnel ? 0 : Theme.current.place == .starryNight && !inTunnel ? 1.22 : 1) - sat) * (1 - exp(-2.5 * dt)); camera.saturation = CGFloat(sat)      // the painting's colours stay as strong as oils
        let act = phase == .over && !overBest && !fell && phaseT > 0.75 ? lossAct : -1     // which of his five ways of taking it is on show
        showMarks(act, dt)
        tears.birthRate = act == 0 ? 16 : 0; sadRain.birthRate = act == 0 ? 42 : act == 1 ? 110 : 0
        sadCloud.opacity += ((act == 0 || act == 1 ? 1 : 0) - sadCloud.opacity) * CGFloat(1 - exp(-4 * dt))
    }

    /// A ring of light racing out across the roof: take-offs, landings, power-ups.
    private func ring(at p: V3, color: UInt32, to scale: CGFloat = 7, time: Double = 0.55) {
        let t = SCNTorus(ringRadius: 1, pipeRadius: 0.035); t.ringSegmentCount = 40; t.pipeSegmentCount = 6
        t.materials = [Art.material(UIColor(hex: color), lighting: .constant, emission: UIColor(hex: color), glow: 2)]
        let n = SCNNode(geometry: t); n.simdPosition = p; n.simdScale = V3(0.3, 0.3, 0.3); n.castsShadow = false
        scene.rootNode.addChildNode(n)
        n.runAction(.sequence([.group([.scale(to: scale, duration: time), .fadeOut(duration: time)]), .removeFromParentNode()]))
    }

    /// One firework, somewhere in the sky ahead of the camera.
    private func firework(after delay: Double = 0) {
        let s = SCNParticleSystem(), hex: UInt32 = [0xff5fa8, 0x7df9ff, 0xffd23f, 0x8dff8a, 0xff8a2a, 0xc77dff].randomElement()!
        s.particleImage = Art.dot; s.loops = false; s.emissionDuration = 0.05; s.birthRate = 110 / 0.05
        s.particleLifeSpan = 1.15; s.particleLifeSpanVariation = 0.3; s.particleSize = 0.3; s.particleSizeVariation = 0.12
        s.particleVelocity = 7; s.particleVelocityVariation = 1.5; s.spreadingAngle = 180; s.dampingFactor = 1.8
        s.acceleration = SCNVector3(0, -1.6, 0); s.particleColor = UIColor(hex: hex); s.blendMode = .additive; s.isLightingEnabled = false; s.isLocal = true
        s.propertyControllers = [.opacity: fade()]
        let f = camLook - camPos, az = atan2(f.x, f.z) + rnd(-0.85, 0.85), el = rnd(0.2, 0.55), n = SCNNode()
        n.simdPosition = V3(sin(az) * cos(el), sin(el), cos(az) * cos(el)) * 30
        backdrop.addChildNode(n)
        n.runAction(.sequence([.wait(duration: delay), .run { node in node.addParticleSystem(s); Sound.shared.play(.firework, volume: 0.5) }, .wait(duration: 2.2), .removeFromParentNode()]))
    }

    private func fade() -> SCNParticlePropertyController {
        let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 1.0; a.toValue = 0.0
        return SCNParticlePropertyController(animation: a)
    }

    /// n: 0 as a run starts, 1 far into it. Blends the two looks of the style that is picked.
    private func applyTimeOfDay(_ n: Float) {
        night = n
        let t = Theme.current, k = CGFloat(n)
        func mix(_ a: UInt32, _ b: UInt32) -> UIColor { UIColor(hex: a).mixed(UIColor(hex: b), k) }
        nightness = lerp(t.a.night, t.b.night, n)
        skyNight.opacity = k; skyNight.isHidden = t.place.painted          // the painted sky is one picture all night: the second sphere is not needed
        sunSprite.opacity = 0                                               // the photographed sky has its own sun
        if !inTunnel { scene.fogColor = eraFog ?? mix(t.sky.haze, t.b.fog) }      // (Through Time keeps the haze of the age he is in)
        scene.lightingEnvironment.intensity = t.sky.light * CGFloat(lerp(1, 0.2, n)) * Game.envScale
        ambient.color = mix(t.a.ambient, t.b.ambient); baseAmbient = lerp(t.a.ambientI, t.b.ambientI, n)
        sun.color = mix(t.a.sun, t.b.sun); baseSun = lerp(t.a.sunI, t.b.sunI, n)
        let tint = mix(t.a.building, t.b.building), glow = CGFloat(lerp(t.a.glow, t.b.glow, n))
        world.setLook(tint: tint, glow: glow)
        scenery.setLook(tint: tint, glow: glow, night: nightness)
        for m in landmarkGlow { m.emission.intensity = glow }
        let air = mix(t.sky.haze, t.b.fog)                                  // things far off are paler and bluer: a little of the haze is laid over them
        let printed = t.place == .ukiyoe || t.place == .inkWash             // (a print or a painting has no air in it: its colours stay as they were printed)
        for m in landmarkHaze { m.emission.contents = air; m.emission.intensity = printed ? 0 : 0.3; m.multiply.contents = UIColor(white: printed ? 1 : 0.78, alpha: 1) }
        weather.birthRate = weatherRate * (t.weather == .fireflies ? CGFloat(smooth(0.3, 0.8, nightness)) : 1)      // fireflies come out as the light goes
        skylineMat.multiply.contents = mix(t.a.skyline, t.b.skyline); skylineMat.emission.intensity = 0.15 + 0.7 * glow
        cloudMat.multiply.contents = mix(t.a.cloud, t.b.cloud)
        clouds.opacity = CGFloat(lerp(1, 0.55, nightness)); moon.opacity = CGFloat(smooth(0.35, 0.9, nightness)); beams.opacity = CGFloat(0.55 * smooth(0.5, 1, nightness))
        if t.place.painted { clouds.opacity = 0; moon.opacity = 0; beams.opacity = 0 }      // the painted sky has its own moon, and no searchlights
    }

    static let envScale: CGFloat = UserDefaults.standard.object(forKey: "env") != nil ? CGFloat(UserDefaults.standard.float(forKey: "env")) : 1      // `-env X` (testing): the sky's light, scaled
    /// How far the photographed skies are turned so that their sun stands where the game's sunlight comes from.
    /// How far the painted sky is turned so that the great swirl and the moon stand ahead of him (`-starTurn D` to try others).
    static let starTurn: Float = (UserDefaults.standard.object(forKey: "starTurn") != nil ? UserDefaults.standard.float(forKey: "starTurn") : 0) * .pi / 180
    static let skyTurn: Float = UserDefaults.standard.object(forKey: "skyTurn") != nil ? UserDefaults.standard.float(forKey: "skyTurn") * .pi / 180 : 0

    /// Switches the whole city to the style picked in Settings: skies, rooftops, haze and weather.
    /// Dresses the world as the current city. A city door does it in stages, one a frame, behind the flash of light (`staged`), so no
    /// single frame has to swap the buildings, the sky, the light, the roofs, the walls and the landmarks all at once; the city left
    /// behind is let go last. Anything still waiting from a door is finished first.
    private var themeQueue: [() -> Void] = [], oldScenery: Scenery?
    private func applyTheme(staged: Bool = false) {
        while !themeQueue.isEmpty { themeQueue.removeFirst()() }
        let t = Theme.current, w = weather
        Models.warm(t.place); World.paintAhead(t.place)                     // (already in hand when a door or the switch made it ready ahead)
        let pairSwap = scenery.map { Theme.partner($0.place) == t.place } ?? false      // one half of a paired city to the other: the half left is kept, hidden
        let back = pairSwap && kept?.scenery.place == t.place ? kept : nil  // ...and the half come back to may be kept already
        var steps: [() -> Void] = []
        steps.append { [self] in                                            // the city itself (built ahead of time while he ran up to the door)
            scene.fogStartDistance = t.haze.0; scene.fogEndDistance = t.haze.1
            Sound.shared.setTune(Theme.index)                               // and the city's own music
            lock.lock(); let ready = nextScenery; nextScenery = nil; warmingFor = nil; preparedFor = nil; lock.unlock()
            let fresh = back?.scenery ?? (ready?.theme == Theme.index ? ready!.made : Scenery.make(t))
            if pairSwap { scenery?.root.isHidden = true; if let s = scenery { kept = (s, currentMarks) } }      // hidden, not let go: for the switch back
            else {
                if let k = kept { k.scenery.root.removeFromParentNode(); kept = nil }      // a city of another pair: the kept half goes
                if staged { oldScenery?.root.removeFromParentNode(); scenery?.root.isHidden = true; oldScenery = scenery } else { scenery?.root.removeFromParentNode() }
            }
            scenery = fresh
            fresh.root.simdPosition = V3(0, world.baseY - t.drop, 0); fresh.root.isHidden = inTunnel
            sun.maximumShadowDistance = t.drop < 30 ? 120 : 60; sun.shadowCascadeCount = t.drop < 30 ? 2 : 1      // over low ground the barns, trees and houses beside him throw shadows across it
            fresh.lay(from: phase == .playing ? runner.pos.z : 0)
            if fresh.root.parent == nil { scene.rootNode.addChildNode(fresh.root) }
        }
        steps.append { [self] in                                            // the sky: a photograph of a real one
            if t.place == .starryNight {                                    // ...or, in the Starry Night, the painted one (the upper half of the sphere only)
                let img = Art.starrySky()
                for node in [skyDusk, skyNight] { if let m = node.geometry?.firstMaterial { m.diffuse.contents = img; m.diffuse.mipFilter = .linear; m.diffuse.wrapT = .clamp; m.diffuse.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(1, Float(180 / Art.skyTop), 1), SCNMatrix4MakeTranslation(0, Float(1 - 90 / Art.skyTop), 0)) }; node.simdEulerAngles = V3(0, Game.starTurn, 0) }
                return
            }
            if t.place == .lineCity || t.place.world {                     // ...or the paper, with the sun and clouds sketched on it (or one of the five worlds' own skies)
                #if DEBUG
                if UserDefaults.standard.bool(forKey: "dumpSky"), let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first { try? Art.worldSky(t.place).pngData()?.write(to: dir.appendingPathComponent("sky-\(t.place).png")); if t.place == .comic { for k in ["pow", "boomBalloon", "meanwhile"] { try? Art.comicCut(k).pngData()?.write(to: dir.appendingPathComponent("cmcut-\(k).png")) } }; if t.place == .ukiyoe { try? Art.ukPrintBand()?.pngData()?.write(to: dir.appendingPathComponent("ukprintband.png")) }; if t.place == .inkWash { try? Art.inkBand().pngData()?.write(to: dir.appendingPathComponent("inkband.png")); try? Art.inkPoem().pngData()?.write(to: dir.appendingPathComponent("inkpoem.png")) } }      // `-dumpSky YES`: the painted sky, to look at
                #endif
                for node in [skyDusk, skyNight] { if let m = node.geometry?.firstMaterial { m.diffuse.contents = Art.worldSky(t.place); m.diffuse.magnificationFilter = .linear; m.diffuse.mipFilter = .linear; m.diffuse.contentsTransform = SCNMatrix4Identity; m.diffuse.wrapS = .clamp; m.diffuse.wrapT = .clamp }; node.simdEulerAngles = V3(0, 0, 0) }
                return
            }
            if t.place == .codeCity {                                       // ...or the falling code, which update() keeps scrolling down
                for node in [skyDusk, skyNight] { if let m = node.geometry?.firstMaterial { m.diffuse.contents = Art.codeSky(); m.diffuse.mipFilter = .linear; m.diffuse.wrapS = .repeat; m.diffuse.wrapT = .repeat; m.diffuse.contentsTransform = SCNMatrix4MakeScale(10, 5, 1) }; node.simdEulerAngles = V3(0, 0, 0) }
                return
            }
            for node in [skyDusk, skyNight] { node.geometry?.firstMaterial?.diffuse.contentsTransform = SCNMatrix4Identity; node.geometry?.firstMaterial?.diffuse.wrapS = .clamp; node.geometry?.firstMaterial?.diffuse.wrapT = .clamp }; skyNight.simdEulerAngles = V3(0, 0, 0)
            skyNight.geometry?.firstMaterial?.diffuse.contents = Art.sky(t.b)
            if let photo = Art.pic(t.sky.file), let sm = skyDusk.geometry?.firstMaterial {
                sm.diffuse.contents = photo; sm.diffuse.mipFilter = .linear
                skyDusk.simdEulerAngles = V3(0, Game.skyTurn, 0)
            } else { skyDusk.geometry?.firstMaterial?.diffuse.contents = Art.sky(t.a) }
        }
        steps.append { [self] in Art.udNight = false; world.setDeck(t); styleHero(wearing) }      // the roofs underfoot (and him, if the world changes him)
        steps.append { [self] in world.setPlace(t.place, trim: t.trim, drop: t.drop, band: t.band) }      // the walls, crates and parapets
        steps.append { [self] in                                            // the skyline and the landmarks
            lock.lock(); let marks = nextMarks, made = nextSkyline; nextMarks = nil; nextSkyline = nil; lock.unlock()
            let sm = skylines[t.place] ?? (made?.place == t.place ? made!.mat : Game.skyline(t.place))
            if !pairSwap { skylines = [:] }
            skylines[t.place] = sm; skylineMat = sm; skylineRing?.replaceMaterial(at: 0, with: sm)
            if pairSwap {                                                   // the half left keeps its landmarks, hidden; the half come to shows its own
                currentMarks?.root.isHidden = true
                let use = back?.marks ?? (marks?.place == t.place ? marks! : buildLandmarks(t.place))
                if use.root.parent == nil { landmarks.addChildNode(use.root) }
                use.root.isHidden = false; landmarkGlow = use.glow; landmarkHaze = use.haze; currentMarks = use
            } else { raiseLandmarks(marks) }
        }
        let light = { [self] in                                             // the light: the sky photograph lights the city
            if t.place == .starryNight { scene.lightingEnvironment.contents = Art.starryLight(); scene.lightingEnvironment.contentsTransform = SCNMatrix4MakeRotation(Game.starTurn, 0, 1, 0) }
            else if t.place == .lineCity || t.place.world { scene.lightingEnvironment.contents = Art.worldLight(t.place); scene.lightingEnvironment.contentsTransform = SCNMatrix4Identity }
            else if t.place == .codeCity { scene.lightingEnvironment.contents = Art.codeLight(); scene.lightingEnvironment.contentsTransform = SCNMatrix4Identity }
            else if Art.realFile(t.sky.file) != nil {
                scene.lightingEnvironment.contents = Art.light(t.sky.file)
                scene.lightingEnvironment.contentsTransform = SCNMatrix4MakeRotation(Game.skyTurn, 0, 1, 0)
            }
        }
        if staged { steps.insert(light, at: 0) } else { steps.append(light) }      // (first, the moment the screen is covered: a new light is worked out afresh on the GPU, a stall of 80 ms - unseen behind the cover, and done long before it lifts)
        steps.append { [self] in                                            // the weather, and the time of day
            w.particleImage = t.weather == .code ? Art.glyph : nil
            w.birthRate = 0; w.stretchFactor = 0; w.spreadingAngle = 0; w.particleAngularVelocity = 0; w.particleSizeVariation = 0; w.acceleration = SCNVector3(0, 0, 0); w.blendMode = .alpha; w.particleColorVariation = SCNVector4(0, 0, 0, 0)
            weatherRate = 0
            switch t.weather {
            case .clear: break
            case .rain, .drizzle:
                let light = t.weather == .drizzle
                weatherRate = light ? 300 : 520; w.particleLifeSpan = 0.6; w.particleSize = light ? 0.024 : 0.03; w.particleVelocity = light ? 22 : 30; w.particleVelocityVariation = 4; w.stretchFactor = 0.05
                w.emittingDirection = SCNVector3(0.06, -1, 0); w.particleColor = UIColor(hex: 0xbfdcff, alpha: light ? 0.32 : 0.42)
                w.emitterShape = SCNBox(width: 30, height: 1, length: 46, chamferRadius: 0); weatherLift = 12
            case .petals:
                weatherRate = 80; w.particleLifeSpan = 3.4; w.particleSize = 0.11; w.particleSizeVariation = 0.05; w.particleVelocity = 2.2; w.particleVelocityVariation = 1
                w.emittingDirection = SCNVector3(0.35, -1, 0); w.spreadingAngle = 40; w.particleAngularVelocity = 120; w.particleColor = UIColor(hex: 0xffb7d1, alpha: 0.92)
                w.emitterShape = SCNBox(width: 30, height: 1, length: 50, chamferRadius: 0); weatherLift = 8
            case .code:                                                 // the code falling through the air round him, glyph by glyph
                weatherRate = 110; w.particleImage = Art.glyph; w.particleLifeSpan = 1.6; w.particleSize = 0.16; w.particleSizeVariation = 0.06; w.particleVelocity = 6; w.particleVelocityVariation = 3
                w.emittingDirection = SCNVector3(0, -1, 0); w.spreadingAngle = 4; w.particleColor = UIColor(hex: 0x3aff6a, alpha: 0.85); w.particleColorVariation = SCNVector4(0, 0, 0.3, 0)
                w.blendMode = .additive; w.emitterShape = SCNBox(width: 30, height: 1, length: 50, chamferRadius: 0); weatherLift = 9
            case .stardust:                                             // dabs of chrome yellow and pale blue drifting on the wind, as if the sky were shedding its paint
                weatherRate = 70; w.particleLifeSpan = 3.4; w.particleSize = 0.075; w.particleSizeVariation = 0.04; w.particleVelocity = 1.6; w.particleVelocityVariation = 0.9
                w.emittingDirection = SCNVector3(1, 0.3, 0); w.spreadingAngle = 70; w.particleColor = UIColor(hex: 0xf4c84a, alpha: 0.95); w.particleColorVariation = SCNVector4(0.12, 0.35, 0.25, 0)
                w.blendMode = .additive; w.emitterShape = SCNBox(width: 30, height: 8, length: 50, chamferRadius: 0); weatherLift = 3
            case .fireflies:
                weatherRate = 36; w.particleLifeSpan = 3.6; w.particleSize = 0.09; w.particleSizeVariation = 0.04; w.particleVelocity = 0.7; w.particleVelocityVariation = 0.5
                w.emittingDirection = SCNVector3(0, 1, 0); w.spreadingAngle = 180; w.particleColor = UIColor(hex: 0xd8ff6a, alpha: 0.95); w.blendMode = .additive
                w.emitterShape = SCNBox(width: 30, height: 7, length: 50, chamferRadius: 0); weatherLift = 3
            case .sand:                                                 // dust off the desert, blowing across the roofs
                weatherRate = 90; w.particleLifeSpan = 2.6; w.particleSize = 0.05; w.particleSizeVariation = 0.03; w.particleVelocity = 7; w.particleVelocityVariation = 3
                w.emittingDirection = SCNVector3(1, -0.12, 0); w.spreadingAngle = 14; w.particleColor = UIColor(hex: 0xf2d8a0, alpha: 0.7)
                w.emitterShape = SCNBox(width: 30, height: 8, length: 50, chamferRadius: 0); weatherLift = 3
            case .fluff:                                                // willow down: the white fluff that fills the air of a northern Chinese spring
                weatherRate = 46; w.particleLifeSpan = 4.2; w.particleSize = 0.085; w.particleSizeVariation = 0.04; w.particleVelocity = 1.1; w.particleVelocityVariation = 0.7
                w.emittingDirection = SCNVector3(0.5, -0.5, 0); w.spreadingAngle = 70; w.particleAngularVelocity = 40; w.particleColor = UIColor(hex: 0xffffff, alpha: 0.85)
                w.emitterShape = SCNBox(width: 30, height: 6, length: 50, chamferRadius: 0); weatherLift = 4
            case .motes:                                                // dust in the colony's air, catching the sun-line
                weatherRate = 40; w.particleImage = Art.dot; w.particleLifeSpan = 4.0; w.particleSize = 0.04; w.particleSizeVariation = 0.02; w.particleVelocity = 0.4; w.particleVelocityVariation = 0.3
                w.emittingDirection = SCNVector3(0.2, 0.3, 0); w.spreadingAngle = 180; w.particleColor = UIColor(hex: 0xfff4dc, alpha: 0.6); w.particleColorVariation = SCNVector4(0, 0, 0, 0)
                w.blendMode = .additive; w.emitterShape = SCNBox(width: 30, height: 8, length: 50, chamferRadius: 0); weatherLift = 3
            case .notes:                                                // the song's own notes, floating up out of it in every colour of the stage lights
                weatherRate = 16; w.particleImage = Art.musicNote; w.particleLifeSpan = 3.6; w.particleSize = 0.16; w.particleSizeVariation = 0.06; w.particleVelocity = 0.9; w.particleVelocityVariation = 0.4
                w.emittingDirection = SCNVector3(0, 1, 0); w.spreadingAngle = 40; w.particleAngularVelocity = 30; w.particleColor = UIColor(hex: 0xff6ad8, alpha: 0.9); w.particleColorVariation = SCNVector4(1, 0, 0, 0)
                w.blendMode = .additive; w.emitterShape = SCNBox(width: 30, height: 4, length: 50, chamferRadius: 0); weatherLift = 1
            case .holo:                                                 // sparks off the drawing: tiny crosses of white light, rising
                weatherRate = 28; w.particleImage = Art.star; w.particleLifeSpan = 3.0; w.particleSize = 0.04; w.particleSizeVariation = 0.02; w.particleVelocity = 0.5; w.particleVelocityVariation = 0.3
                w.emittingDirection = SCNVector3(0, 1, 0); w.spreadingAngle = 60; w.particleColor = UIColor(hex: 0xbfe8ff, alpha: 0.8); w.particleColorVariation = SCNVector4(0, 0, 0, 0)
                w.blendMode = .additive; w.emitterShape = SCNBox(width: 30, height: 6, length: 50, chamferRadius: 0); weatherLift = 2
            case .heat:                                                 // specks of heat rising off the roofs: hot, so they show bright
                weatherRate = 34; w.particleImage = Art.dot; w.particleLifeSpan = 3.0; w.particleSize = 0.035; w.particleSizeVariation = 0.02; w.particleVelocity = 0.9; w.particleVelocityVariation = 0.5
                w.emittingDirection = SCNVector3(0.1, 1, 0); w.spreadingAngle = 30; w.particleColor = UIColor(white: 0.75, alpha: 0.7); w.particleColorVariation = SCNVector4(0, 0, 0, 0)
                w.blendMode = .additive; w.emitterShape = SCNBox(width: 30, height: 4, length: 50, chamferRadius: 0); weatherLift = 1
            case .speed:                                                // speed lines: streaks of white rushing past him, as the artists draw going fast
                weatherRate = 50; w.particleImage = nil; w.particleLifeSpan = 0.45; w.particleSize = 0.018; w.particleSizeVariation = 0.008; w.particleVelocity = 34; w.particleVelocityVariation = 8
                w.emittingDirection = SCNVector3(0, 0, -1); w.spreadingAngle = 2; w.stretchFactor = 0.09; w.particleColor = UIColor(white: 1, alpha: 0.85); w.particleColorVariation = SCNVector4(0, 0, 0, 0)
                w.emitterShape = SCNBox(width: 26, height: 9, length: 30, chamferRadius: 0); weatherLift = 2
            case .embers:                                               // sparks of the sunset drifting across, the only lit things but the coins
                weatherRate = 26; w.particleImage = Art.dot; w.particleLifeSpan = 3.4; w.particleSize = 0.03; w.particleSizeVariation = 0.015; w.particleVelocity = 0.8; w.particleVelocityVariation = 0.4
                w.emittingDirection = SCNVector3(1, 0.4, 0); w.spreadingAngle = 50; w.particleColor = UIColor(hex: 0xffb060, alpha: 0.8); w.particleColorVariation = SCNVector4(0.05, 0, 0, 0)
                w.blendMode = .additive; w.emitterShape = SCNBox(width: 30, height: 7, length: 50, chamferRadius: 0); weatherLift = 3
            case .rising:                                               // motes of light falling upwards, from one city towards the other
                weatherRate = 60; w.particleLifeSpan = 3.2; w.particleSize = 0.08; w.particleSizeVariation = 0.04; w.particleVelocity = 1.6; w.particleVelocityVariation = 0.8
                w.emittingDirection = SCNVector3(0, 1, 0); w.spreadingAngle = 25; w.particleColor = UIColor(hex: 0xffd890, alpha: 0.9); w.particleColorVariation = SCNVector4(0.4, 0.3, 0.1, 0)
                w.blendMode = .additive; w.emitterShape = SCNBox(width: 30, height: 4, length: 50, chamferRadius: 0); weatherLift = -3
            case .glitch:                                               // bits of the world that never loaded, drifting loose
                weatherRate = 34; w.particleImage = Art.bgMissing; w.particleLifeSpan = 1.6; w.particleSize = 0.2; w.particleSizeVariation = 0.12; w.particleVelocity = 1.2; w.particleVelocityVariation = 1
                w.emittingDirection = SCNVector3(0, 0.3, -1); w.spreadingAngle = 90; w.particleColor = UIColor.white
                w.emitterShape = SCNBox(width: 30, height: 8, length: 50, chamferRadius: 0); weatherLift = 3
            case .glitter:                                              // glints of sunlight off all the glass, drifting on the air: white
                weatherRate = 36; w.particleImage = Art.star; w.particleLifeSpan = 3.0; w.particleSize = 0.03; w.particleSizeVariation = 0.015; w.particleVelocity = 0.8; w.particleVelocityVariation = 0.6
                w.emittingDirection = SCNVector3(0.3, 0.2, 0); w.spreadingAngle = 120; w.particleAngularVelocity = 90; w.particleColor = UIColor(white: 1, alpha: 0.45); w.particleColorVariation = SCNVector4(0, 0, 0, 0)
                w.blendMode = .additive; w.emitterShape = SCNBox(width: 30, height: 7, length: 50, chamferRadius: 0); weatherLift = 3
            }
            applyTimeOfDay(night)
        }
        if staged {
            steps.append { [self] in oldScenery?.root.removeFromParentNode(); oldScenery = nil }      // the city left behind, let go
            steps.append { Art.letGoAhead(keeping: Game.pairTags); Art.forget(allBut: Game.cityPair) }      // (a pair's other half's pictures kept too)
            themeQueue = steps
        } else { steps.forEach { $0() } }
    }

    // MARK: Input (called on the main thread)

    func swipe(_ s: Swipe) {
        lock.lock(); defer { lock.unlock() }
        switch phase {
        case .intro: pendingSkip = true
        case .menu: if !closeUp, !talking, !settingsOpen, !galleryOpen, !achievementsOpen, !leaderboardOpen, !miniOpen, !state.onboarding, !state.namePrompt, !state.welcome, !state.practicePick, s == .up { pendingStart = true }
        case .over: if s == .up { pendingStart = true; againAsBefore() }      // (a swipe up runs the same kind of run again, like RUN AGAIN)
        case .playing, .starting: if !paused { pending.append(s) }
        default: break
        }
    }
    func tap() {
        lock.lock(); defer { lock.unlock() }
        if phase == .intro { pendingSkip = true } else if phase == .playing, !paused { pending.append(.up) }
    }
    func start() { setCloseUp(false); lock.lock(); pendingStart = true; fastNext = false; againAsBefore(); lock.unlock(); Sound.shared.play(.tap) }      // (RUN AGAIN after a SAME RUN or PRACTICE runs it again)
    /// From the results, the next run is of the same kind (called with the lock held).
    private func againAsBefore() { sameNext = phase == .over && sameRun; practiceNext = phase == .over ? practice : nil }
    /// SAME RUN: today's course (the same for everyone, from the day's seed), from New York. The first attempt of the day counts.
    func startSame() { setCloseUp(false); lock.lock(); pendingStart = true; fastNext = false; sameNext = true; practiceNext = nil; lock.unlock(); Sound.shared.play(.tap) }
    /// PRACTICE from a city he owns at a start speed (0 start, 1 cruise, 2 top): no coins, nothing saved.
    func startPractice(theme: Int, speed: Int) { setCloseUp(false); state.practicePick = false; lock.lock(); pendingStart = true; fastNext = false; sameNext = false; practiceNext = (theme, speed); lock.unlock(); Sound.shared.play(.tap) }
    func setPracticePick(_ on: Bool) { state.practicePick = on; Sound.shared.play(.tap) }
    /// RESTART in a practice run (or an unscored SAME RUN): straight into it again, mid-run too.
    func restartPractice() { lock.lock(); if practiceRun { pendingStart = true; sameNext = sameRun; practiceNext = practice }; lock.unlock() }
    /// The metres a start speed stands for: World.far puts the pace where it is that far on (start 0, cruise 1222 m, top 4022 m).
    static func practiceFar(_ speed: Int) -> Float {
        let cruise = (World.cruiseSpeed - World.startSpeed) / World.gainPer100m * 100, top = cruise + (World.topSpeed - World.cruiseSpeed) / World.lateGainPer100m * 100
        return [0, cruise, top][max(0, min(2, speed))]
    }
    /// Today's SAME RUN record (a new day starts afresh).
    static var todaySameRun: (day: Int, best: Int, attempts: Int, skill: Int) {
        get {
            let day = Dice.dayNumber
            guard let d = UserDefaults.standard.dictionary(forKey: "todaySameRun"), d["day"] as? Int == day else { return (day, 0, 0, 0) }
            return (day, d["best"] as? Int ?? 0, d["attempts"] as? Int ?? 0, d["skill"] as? Int ?? 0)
        }
        set { UserDefaults.standard.set(["day": newValue.day, "best": newValue.best, "attempts": newValue.attempts, "skill": newValue.skill], forKey: "todaySameRun") }
    }
    static func sameRunDate(_ day: Int) -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date(timeIntervalSince1970: 1_767_225_600 + Double(day) * 86400))
    }
    /// The pace the course starts from when no practice says otherwise (`-far N` in testing).
    private static let farBase: Float = {
        #if DEBUG
        return UserDefaults.standard.float(forKey: "far")
        #else
        return 0
        #endif
    }()
    /// Sets up the kind of run asked for (at the top of beginRun): the course's stream, the start city and pace, and what is saved.
    private func beginMode() {
        if let h = modeHome { homeTheme = h; modeHome = nil }               // back to his own city after a SAME RUN or a practice
        lock.lock(); sameRun = sameNext; practice = practiceNext; sameNext = false; practiceNext = nil; lock.unlock()
        Dice.course = sameRun ? Dice.daySeed : nil
        World.far = practice.map { Game.practiceFar($0.speed) } ?? Game.farBase
        var city: Int?
        if sameRun {
            var t = Game.todaySameRun; sameScored = t.attempts == 0; t.attempts += 1; Game.todaySameRun = t      // one scored attempt a day; the rest are practice
            sameDay = t.day                                                 // (the day this course is of: a run that ends after midnight UTC is not saved under the next day's)
            city = Theme.all.firstIndex { $0.place == .newYork } ?? 0
        } else { sameScored = false }
        if let p = practice { city = p.theme }
        if let c = city, c != homeTheme { modeHome = homeTheme; homeTheme = c }
        let pr = practice != nil || (sameRun && !sameScored)
        lock.lock(); practiceRun = pr; lock.unlock()
        Records.off = pr
        if sameRun || practice != nil { fastNext = false }
        let same = sameRun
        lastChain = 0
        ui { $0.sameRun = same; $0.practiceRun = pr; $0.chain = 0 }
        NSLog("BR mode same=%d scored=%d practice=%d far=%.0f course=%@", same ? 1 : 0, sameScored ? 1 : 0, practice != nil ? 1 : 0, World.far, Dice.course.map { "\($0)" } ?? "none")
    }
    /// Fast Mode: a run that only gets faster (World.speed), on its own leaderboard.
    func startFast() { setCloseUp(false); lock.lock(); pendingStart = true; fastNext = true; sameNext = false; practiceNext = nil; lock.unlock(); Sound.shared.play(.tap) }

    // Menu close-up: tap his face to bring the camera right in, drag to turn him, tap again to step back.
    var isMenu: Bool { phase == .menu }
    var isRunning: Bool { phase == .playing || phase == .starting }
    var isCloseUp: Bool { closeUp }
    var isTalk: Bool { talking }
    /// The play with him, opened or shut: the camera comes in on him alone, full length, and the menu is put away (a sideways swipe on the menu, or its button).
    func setTalk(_ on: Bool) {
        guard on != talking, !on || (phase == .menu && !isSettings && !state.onboarding && !state.namePrompt && !state.welcome) else { return }
        if on { setCloseUp(false) }
        if !on, dancing { dance(false) }
        talking = on; menuYaw = (menuYaw / (2 * .pi)).rounded() * 2 * .pi; spinVel = 0; idleT = 0; bubbleUntil = 0
        if on { UserDefaults.standard.set(true, forKey: "talk.seen") }      // (he has found it: the menu's arrow to it is not shown again - TalkArrow)
        headHits = []; pokeTimes = []; flatUntil = 0; jogUntil = 0; faceAsk = (nil, 0)
        state.talk = on; state.bubble = nil
        Sound.shared.play(.tap); Haptics.tap(.light); Voice.hush()
        if on { Voice.warm() }                                              // (his recordings read now, not at the first touch - and not on this thread: App.swift has usually done it already)
        if on {                                                             // (once the camera is on him: the bubble goes where his head is)
            let l = Talk.hello[talkTurn % Talk.hello.count]; talkTurn += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in guard let self, self.talking else { return }; self.react(l, quiet: true) }
        }
    }
    /// The play with him: a touch on a part of him. He says the next thing that part has, and does it - and knocked on the head three
    /// times running, down he goes.
    func touch(_ part: Talk.Part) {
        #if DEBUG
        NSLog("BR touch %@ (%@)", "\(part)", talking && phase == .menu && menuAct == nil && clock >= flatUntil ? "taken" : "not now")
        #endif
        guard talking, phase == .menu, menuAct == nil, clock >= flatUntil else { return }
        Records.add(.pokes); idleT = 0
        pokeTimes = pokeTimes.filter { clock - $0 < 3 } + [clock]
        headHits = part == .hair || part == .face ? headHits.filter { clock - $0 < 2.4 } + [clock] : []
        if headHits.count >= 3 { headHits = []; pokeTimes = []; flatUntil = clock + Talk.down.hold; react(Talk.down); return }
        if pokeTimes.count >= 9 { pokeTimes = []; react(Talk.enough); return }
        guard let list = Talk.lines[part], !list.isEmpty else { return }
        let n = talkTurns[part, default: 0]; talkTurns[part] = n + 1
        react(list[n % list.count])
    }
    /// A finger stroked over his hair: he likes it (once a second at most).
    func pet() {
        guard talking, phase == .menu, menuAct == nil, clock >= flatUntil, clock - petAt > 1.1 else { return }
        petAt = clock; headHits = []; idleT = 0
        react(Talk.pet[petTurn % Talk.pet.count]); petTurn += 1
    }
    /// He says a line and does what goes with it: the move, the face, the hop - in his voice if the app has it, or with a sound.
    private func react(_ l: Talk.Line, quiet: Bool = false) {
        guard phase == .menu else { return }
        let heard = Voice.length(l.key), hold = max(l.hold, heard > 0 ? heard + 0.15 : 0)      // for as long as his voice runs: the bubble, the face - and the move, unless it is a hop (over when he lands)
        say(l.text, l.move == .run ? nil : l.move, hold: l.hop > 0 ? l.hold : hold, shown: hold)
        faceAsk = (l.face, hold)
        if l.hop > 0, menuAct == nil { menuAct = (l.move, clock, 0.45, l.hop, false) }
        DispatchQueue.main.async {
            if !Voice.play(l.key), !quiet { Sound.shared.play(l.sfx, volume: 0.8) }
            if !quiet { Haptics.tap(l.heavy ? .heavy : .light) }
        }
    }
    /// The buttons down the side of the play with him.
    enum TalkAct { case dance, flip, spin, run, outfit }
    func talkAct(_ a: TalkAct) {
        guard talking, phase == .menu, clock >= flatUntil else { return }
        idleT = 0; headHits = []
        switch a {
        case .dance:                                                        // a dance of a few seconds (a finger held on him: for as long as it is held)
            if dancing { dance(false); return }
            dance(true); danceRun += 1; let mine = danceRun
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in guard let self, self.dancing, self.danceRun == mine else { return }; self.dance(false) }
        case .flip: menuTrick()
        case .spin: guard menuAct == nil else { return }; menuYaw += 2 * .pi; react(Talk.spin)
        case .run: guard menuAct == nil else { return }; jogUntil = clock + Talk.run.hold; react(Talk.run)
        case .outfit:                                                       // the next of the outfits he owns
            let mine = Outfit.shelf.filter { $0 == .none || Shop.ownsOutfit($0.rawValue) }
            guard mine.count > 1 else { react(Talk.oneOutfit); return }
            let at = mine.firstIndex(of: wearing) ?? 0
            wear(mine[(at + 1) % mine.count].rawValue)
        }
    }
    var facePoint: SCNVector3 { SCNVector3(0, hero.eyeY, 0) }
    var topPoint: SCNVector3 { SCNVector3(0, hero.height, 0) }
    var feetPoint: SCNVector3 { SCNVector3(0, 0.05, 0) }
    /// The menu: a finger dragged sideways turns him round (and he keeps turning a little when it lets go).
    func spinHero(by dx: Float) { let d = dx * 0.013; menuYaw += d; spinVel = d * 60; spinIdle = 0 }
    func releaseSpin() { spinIdle = 0 }
    /// The menu: a tap on him. He does something, and says something - and poked over and over he gets fed up, then gives in.
    func poke(face: Bool) {
        guard phase == .menu, !closeUp, !talking else { return }
        pokeTimes = pokeTimes.filter { clock - $0 < 3 } + [clock]
        if pokeTimes.count == 6 { say("OK, OK! I'm up!", .tantrum); Records.add(.pokes); return }
        if pokeTimes.count >= 10 { pokeTimes = []; menuTrick(); say("Fine, a backflip. Happy?", nil); Records.add(.pokes); return }
        let lines: [(Move, String)] = face
            ? [(.tantrum, "Not the face! It's insured."), (.why, "Careful, that's a national treasure."), (.dizzy, "You poked me in the handsome."), (.shrug, "Yes, it's real. All of it.")]
            : [(.wave, "Hi! Yes, it's really me."), (.cheer, "Admit it. I'm handsome."), (.shrug, "Being this handsome is hard."), (.dizzy, "Stop poking, I'm getting dizzy!"),
               (.tantrum, "Don't touch the hair!"), (.why, "Why are you poking a superstar?"), (.cheer, "360 degrees of pure handsome."), (.wave, "Autographs are 10 coins."),
               (.cheer, "Tap RUN. I was born ready."), (.shrug, "Too handsome to catch.")]
        let pick = lines[(pokeTurn * 7 + Int.random(in: 0..<lines.count)) % lines.count]; pokeTurn += 1
        if pick.1.hasPrefix("360") { menuYaw += 2 * .pi }                   // and he shows you every side
        say(pick.1, pick.0)
        Sound.shared.play(face ? .crash : .tap, volume: face ? 0.35 : 0.8); Haptics.tap()
        Records.add(.pokes)
    }
    /// He says something in a bubble over his head (above his hat, if he has one on), and does something with it.
    private func say(_ line: String, _ move: Move?, hold: Float = 1.7, shown: Float? = nil) {
        guard phase == .menu, !closeUp, let view else { return }
        #if DEBUG
        NSLog("BR says: %@", line)
        #endif
        if let move { pokeMove = move; pokeAt = clock; pokeHold = hold }
        spinIdle = 0; idleT = 0
        let head = view.projectPoint(SCNVector3(0, hero.height + (outfitHead[wearing] != nil ? 0.32 : 0.12), 0))
        bubbleUntil = clock + max(2.4, (shown ?? hold) + 0.5)
        ui { $0.bubble = T(line); $0.bubbleAt = CGPoint(x: CGFloat(head.x), y: CGFloat(head.y)) }
    }
    /// The menu: a swipe down on him - a backflip, right there.
    func menuTrick() {
        guard phase == .menu, !closeUp, menuAct == nil, clock >= flatUntil else { return }
        menuAct = (.flip, clock, 0.85, 1.0, true); idleT = 0
        let n = Int.random(in: 0..<3)
        if talking { say(Talk.flip[n].text, nil); DispatchQueue.main.async { _ = Voice.play(Talk.flip[n].key) } }
        else if pokeTimes.count < 10 { say(["Watch this!", "Like this?", "Ta-da!"][n], nil) }
        Sound.shared.play(.flip); Haptics.tap(.medium)
    }
    /// The menu: a finger held on him - he dances until it lets go.
    func dance(_ on: Bool) {
        guard on != dancing, !on || (phase == .menu && !closeUp && clock >= flatUntil) else { return }
        dancing = on; idleT = 0
        if !on { danceRun += 1 }                                            // (the side button's few seconds are over with it: its timer must not stop a later dance)
        #if DEBUG
        NSLog("BR dance %d", on ? 1 : 0)
        #endif
        if on { if talking { react(Talk.dance, quiet: true) } else { say("Let's dance!", nil) }; Haptics.tap(.light) } else { heroHolder.simdPosition.y = 0 }
    }
    /// The phone shaken on the menu: the ground moves under him.
    func shook() {
        guard phase == .menu, !closeUp, clock >= flatUntil else { return }
        if talking { react(Talk.quake) } else { say("Whoa! Earthquake!", .dizzy); Sound.shared.play(.stumble) }; Haptics.fail()
    }
    /// The first thing he says when the menu comes up: hello for the time of day - or, after a run, what he thinks of it.
    private func greet() {
        if let line = afterRunLine { afterRunLine = nil; say(line.0, line.1); return }
        let h = Calendar.current.component(.hour, from: Date())
        let line = h < 5 || h >= 23 ? "It's late... one last run?" : h < 12 ? "Good morning! Ready to run?" : h < 18 ? "Good afternoon! Let's go!" : "Good evening! One more run?"
        say(line, .wave)
    }
    /// Left alone on the menu, he finds something to do - and now and then says how else he can be played with.
    private func idle() {
        if talking {                                                        // (in the play with him: he asks to be touched - every other time; in between he only fidgets)
            if idleTurn % 2 == 0 { react(Talk.idle[(idleTurn / 2) % Talk.idle.count], quiet: true) } else { pokeMove = [.shrug, .wave][(idleTurn / 2) % 2]; pokeAt = clock; pokeHold = 1.7 }
            idleTurn += 1; return
        }
        let acts: [(Move, String?)] = [(.wave, "Ready when you are."), (.shrug, "*yawn*... let's run?"), (.cheer, nil), (.wave, "Tap me. I dare you."), (.shrug, "Spin me round!"), (.cheer, "Swipe down on me!"), (.wave, "Hold me to dance!"), (.wave, "Swipe sideways. Let's play!"), (.cheer, "Double-tap my face. Close-up!")]
        let a = acts[idleTurn % acts.count]; idleTurn += 1
        if let line = a.1 { say(line, a.0) } else { pokeMove = a.0; pokeAt = clock }
    }
    func setCloseUp(_ on: Bool) {
        if !on, talking { setTalk(false) }                                  // (whatever shuts the close-up - a page opening, a run starting - ends the talk too)
        guard on != closeUp, !on || phase == .menu else { return }
        closeUp = on; closeYaw = (menuYaw / (2 * .pi)).rounded() * 2 * .pi; state.closeUp = on
        if on { Sound.shared.play(.tap); Haptics.tap(.light) }
    }
    func turnCloseUp(by dx: Float) { closeYaw = clamp(closeYaw + dx * 0.012, -1.9, 1.9) }
    func menu() { lock.lock(); pendingMenu = true; lock.unlock(); Sound.shared.play(.tap) }

    // Settings: city style, app icon, language
    var isSettings: Bool { settingsOpen || achievementsOpen || galleryOpen || dailyOpen || leaderboardOpen || miniOpen }
    func setDaily(_ on: Bool) { dailyOpen = on; state.daily = on; state.dailyClaimable = Daily.claimable; if on { setCloseUp(false) }; Sound.shared.play(.tap); fitToHeat() }
    /// Pays a finished challenge of the day (0-2) or the bonus for all three (3).
    func claimDaily(_ i: Int) -> Bool {
        let coins = Daily.claim(i); guard coins > 0 else { return false }
        if i == Daily.count { PhotoBox.give(); toastNow("📦 " + T("+1 PHOTO BOX - open it in the Shop")) }      // all of them done: a Photo Box too
        Shop.earn(coins); refreshShop(); Sound.shared.play(.best); Haptics.win(); return true
    }
    /// The reward for coming back today.
    func claimLogin() -> Bool {
        let week = Daily.streakToday == Daily.loginRewards.count             // the 7th day of the week: a Super Box too
        let coins = Daily.claimLogin(); guard coins > 0 else { return false }
        if week { PhotoBox.give(superBox: true); toastNow("🌟 " + T("+1 SUPER BOX - open it in the Shop")) }
        Shop.earn(coins); refreshShop(); Sound.shared.play(.best); Haptics.win(); return true
    }
    /// Something counted towards today's challenges; any it finishes get a cheer.
    private func daily(_ k: Daily.Kind, _ v: Int = 1, place: Place? = nil) {
        if practiceRun { return }                                           // (practice counts for nothing)
        let done = Daily.note(k, v, place: place.map { Theme.city($0) })      // either half of a paired city is that city
        guard !done.isEmpty else { return }
        popup("📅 " + T("DAILY CHALLENGE DONE!"), -1); Sound.shared.play(.best); ui { $0.dailyClaimable = Daily.claimable }
    }
    func setLeaderboard(_ on: Bool) { leaderboardOpen = on; state.leaderboard = on; if on { setCloseUp(false) }; Sound.shared.play(.tap); fitToHeat() }
    /// A mini game on screen covers the city, so the city is hardly drawn while it is (its frames go to the game).
    func miniPlaying(_ on: Bool) { miniOn = on; fitToHeat() }
    func setMiniGames(_ on: Bool) { miniOpen = on; state.miniGames = on; if on { setCloseUp(false) }; Sound.shared.play(.tap); fitToHeat() }
    /// OPTIONS (Corners.swift) open or shut.
    func setOptions(_ on: Bool) { state.options = on; Sound.shared.play(.tap); DispatchQueue.main.async { [weak self] in self?.fitToHeat() } }
    /// His name for the world leaderboard: asked once, when he first comes to the menu after the guide, and again whenever he likes.
    func askName() { state.namePrompt = true; setCloseUp(false); Sound.shared.play(.tap) }
    func closeNamePrompt() { state.namePrompt = false; UserDefaults.standard.set(true, forKey: "nameAsked"); Sound.shared.play(.tap) }
    /// Each change of name after the first costs coins (his wish, 2026-10-20); the first is free, and so is keeping the one he has.
    static let renamePrice = 50
    /// Takes a name for the board: false if it is a change and the wallet cannot pay for it.
    func setName(_ name: String) -> Bool {
        if let old = Profile.name, old != name {
            guard Shop.pay(Game.renamePrice) else { Sound.shared.play(.sad, volume: 0.5); return false }
            state.coins = Shop.coins
        }
        Profile.name = name; closeNamePrompt(); return true
    }
    private func askNameOnce() {
        let d = UserDefaults.standard
        guard Profile.name == nil, !d.bool(forKey: "nameAsked"), !d.bool(forKey: "autopilot"), !d.bool(forKey: "noUI") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.state.namePrompt = true }
    }
    func setAchievements(_ on: Bool) { achievementsOpen = on; state.achievements = on; state.claimable = Achievement.claimable; if on { setCloseUp(false) }; Sound.shared.play(.tap); fitToHeat() }
    /// Cashes in a finished achievement.
    func claim(_ a: Achievement) -> Bool {
        guard a.done, !a.claimed else { return false }
        var c = Records.claimed; c.insert(a.id); Records.claimed = c
        Shop.earn(a.reward); let wallet = Shop.coins
        state.coins = wallet; state.claimable = Achievement.claimable; Sound.shared.play(.best); Haptics.win()
        return true
    }
    func setSettings(_ on: Bool) { settingsOpen = on; state.settings = on; if on { setCloseUp(false) }; Sound.shared.play(.tap); fitToHeat() }
    // the welcome week (Welcome.swift)
    func claimWelcome() -> [Welcome.Received] {
        let got = Welcome.claim()
        if !got.isEmpty { refreshShop(); Sound.shared.play(.best); Haptics.win() }
        return got
    }
    /// A word across the top for a moment ("+1 PHOTO BOX").
    func toastNow(_ text: String) {
        state.toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in if self?.state.toast == text { self?.state.toast = nil } }
    }
    func showWelcome() { state.welcome = true; setCloseUp(false); Sound.shared.play(.tap) }
    func closeWelcome() { state.welcome = false; UserDefaults.standard.set(Daily.today, forKey: "welcome.shownDay"); state.dailyClaimable = Daily.claimable; Sound.shared.play(.tap) }
    /// CHOOSE NOW: Settings, opened at the part where a pick is spent.
    func openSettings(at part: String) { if state.welcome { closeWelcome() }; if state.daily { setDaily(false) }; state.settingsJump = part; setSettings(true) }
    /// Once a day, on the menu, while there is a gift waiting (after the guide and his name).
    private func welcomeOnce() {
        let d = UserDefaults.standard
        guard Welcome.canClaim, d.string(forKey: "welcome.shownDay") != Daily.today, !d.bool(forKey: "autopilot"), !d.bool(forKey: "noUI") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.state.welcome = true }
    }
    /// The photo gallery is a page of its own; closing it returns to Settings if that is where it was opened from.
    func setGallery(_ on: Bool) {
        galleryOpen = on; state.gallery = on; Sound.shared.play(.tap)
        view?.rendersContinuously = !on; view?.isPlaying = !on                    // the city stops drawing behind the gallery, so its scrolling has the phone to itself
    }
    func pickTheme(_ i: Int) {
        guard Theme.all.indices.contains(i), Shop.canPlay(i) else { return }
        lock.lock(); pendingTheme = i; lock.unlock()
        state.theme = i; UserDefaults.standard.set(i, forKey: "theme"); Sound.shared.play(.tap)
    }
    func pickLanguage(_ i: Int) {
        guard let l = Lang(rawValue: i) else { return }
        Loc.lang = l; UserDefaults.standard.set(i, forKey: "lang"); state.lang = i; state.bestText = bestText(); Sound.shared.play(.tap)
    }
    /// The app icons: the main one, then the alternates in the asset catalogue (the last six painted for the shop).
    /// The coin is the main one since 2026-10-28; the sunset that was the main one took its place, third.
    static let iconNames: [String?] = [nil, "IconNeon", "IconSunset", "IconComic", "IconSky", "IconJersey", "IconMoon", "IconFire",
                                       "IconGalaxy", "IconLegend", "IconCyber", "IconHolo", "IconGraffiti", "IconThunder", "IconDuality", "IconWanted"]
    func pickIcon(_ i: Int) {
        guard Game.iconNames.indices.contains(i), Shop.ownsIcon(i), UIApplication.shared.supportsAlternateIcons else { return }
        Sound.shared.play(.tap)
        UIApplication.shared.setAlternateIconName(Game.iconNames[i]) { [state] error in
            DispatchQueue.main.async {
                let now = UIApplication.shared.alternateIconName
                if let error, now != Game.iconNames[i] { NSLog("BR icon %d failed: %@", i, error.localizedDescription); return }      // an error, but the icon did change (the simulator does this): it counts
                NSLog("BR icon %d set%@", i, error == nil ? "" : " (despite: \(error!.localizedDescription))")
                state.icon = i; UserDefaults.standard.set(i, forKey: "icon")
            }
        }
    }
    /// His farthest run in metres, on the board the run belongs to: the leaderboards rank by how far, and since 1.1 the results, the
    /// menu and the share card say so too (the score is only the run's own count on the HUD; players asked why their score was not on the board).
    private func bestMetres(fast: Bool = false) -> Int { Leaderboard.runs(fast ? .fast : .normal).first?.metres ?? 0 }
    private func bestText(fast: Bool = false) -> String { T("BEST") + "  " + bestMetres(fast: fast).formatted() + " m" }

    // MARK: The shop

    /// Copies the wallet and what it owns into the state the screens draw from.
    func refreshShop() {
        let s = state
        s.coins = Shop.coins; s.unlimited = Shop.unlimited; s.ownedCities = Shop.cities; s.ownedPhotos = Shop.photos; s.powerLevels = Power.allCases.map { Upgrades.level($0) }
        s.photoBoxes = PhotoBox.boxes; s.superBoxes = PhotoBox.superBoxes; s.freeLegendaryPicks = Shop.freeLegendaryPicks
        s.lastRunUnlocked = LastRun.unlocked; s.freeOutfitPicks = Shop.freeOutfitPicks; s.freeCityPicks = Shop.freeCityPicks; s.freeUpgrades = Upgrades.freeLeft
        s.ownedIcons = Shop.icons; s.iconPicksLeft = Shop.freeIconPicksLeft; s.ownedOutfits = Shop.outfits; s.outfit = Shop.outfit; s.onboarding = !Shop.onboarded && !Shop.everything; s.dailyClaimable = Daily.claimable; s.claimable = Achievement.claimable
    }
    /// At launch: a home city he no longer owns gives way to one he does; test runs own everything and skip the guide.
    func prepareShop() {
        Shop.renumberPhotos()                                               // once: photo 17 was taken out
        Shop.cutFreePhotos()                                                // once: 45 free photos became 30 (a player from before keeps his)
        Shop.renumberPhotos2()                                              // once: eleven photos with other people's marks went (2026-10-25)
        Shop.renumberPhotos3()                                              // once: four more with company logos went (2026-10-27)
        Shop.moveGift()                                                     // whenever new photos have gone in before the Last Run's gift
        Unlocks.settle()                                                    // once: a player from before has everything open (Unlocks.swift)
        if state.icon == 2, UIApplication.shared.alternateIconName != "IconSunset" { state.icon = 0; UserDefaults.standard.set(0, forKey: "icon") }      // the coin he picked third before 2026-10-28 is the main icon now
        #if DEBUG
        _ = Game.special                                                   // (testing switches first, so `-outfit` is in place)
        #endif
        wearing = Outfit(rawValue: Shop.outfit) ?? .none
        #if DEBUG
        if let c = UserDefaults.standard.string(forKey: "redeemTest") { NSLog("BR redeem test: %@", "\(redeem(c))") }      // `-redeemTest CODE`
        #endif
        #if DEBUG
        if Game.autopilot || UserDefaults.standard.bool(forKey: "allCities") { Shop.everything = true }      // `-allCities YES`: as if every city were bought
        let u = UserDefaults.standard
        if u.bool(forKey: "resetShop") {                                    // `-resetShop YES`: a first launch again
            for k in ["coins", "coinsUnlimited", "onboarded", "ownedCities", "ownedPhotos", "ownedIcons", "iconPicksUsed"] { u.removeObject(forKey: k) }
        }
        if let n = u.string(forKey: "setCoins").flatMap(Int.init) { Shop.coins = n }                     // `-setCoins 1500`
        if let n = u.string(forKey: "giveBoxes").flatMap(Int.init) { PhotoBox.boxes = n; PhotoBox.superBoxes = n; PhotoBox.fullAt = 0 }      // `-giveBoxes 3`: that many of each box to open, and the shop's full
        if u.bool(forKey: "legendaryPick") { Shop.freeLegendaryPicks = 1 }                              // `-legendaryPick YES`
        if let c = u.string(forKey: "ownCities") {                                                    // `-ownCities 0,4,5`: those three, guide done
            Shop.cities = Set(c.split(separator: ",").compactMap { Int($0) }); Shop.onboarded = true
        }
        #endif
        if let own = Game.ownCity(insteadOf: Theme.index) { pickTheme(own) }      // (THIS WEEK's city is his only for its week)
        if Shop.unlimited && !Records.allDone { Achievement.unlockAll() }
        if LastRun.completed { LastRun.giveGift() }                         // (finished before the gift was a photo too)   // his code, redeemed before it unlocked the achievements too
        refreshShop()
        #if DEBUG
        if let n = UserDefaults.standard.string(forKey: "welcomeDay").flatMap({ Int($0) }) {      // `-welcomeDay N` (testing): day N's gift is waiting
            for k in ["welcome.lastDay", "welcome.shownDay"] { UserDefaults.standard.removeObject(forKey: k) }
            UserDefaults.standard.set(max(0, n - 1), forKey: "welcome.claimed")
        }
        if UserDefaults.standard.bool(forKey: "welcomeClaim") { for r in claimWelcome() { NSLog("BR welcome got: %@%@", r.text, r.photo.map { " (photo \($0))" } ?? "") } }      // `-welcomeClaim YES` (testing)
        #endif
        if Shop.onboarded || Shop.everything { askAsUnlocked() }            // (a new player: once the runs have opened them, Unlocks)
        Task.detached(priority: .utility) { await WorldBoard.catchUp() }    // a best that could not be sent last time (or a deletion that did not get through)
    }
    /// A city of his own to go to when the one he is in is not his to play: THIS WEEK's, not bought, once its week is over. Nil: he may stay.
    private static func ownCity(insteadOf i: Int) -> Int? { Shop.onboarded && !Shop.canPlay(i) ? Shop.cities.sorted().first : nil }
    /// The same on the menu: when he comes back to it, or to the app after some days (a run that starts looks again, beginRun).
    func leaveLentCity() {
        guard phase == .menu, let own = Game.ownCity(insteadOf: state.theme) else { return }
        pickTheme(own)
    }
    /// The end of the first-launch guide: the three cities he picked are his, and the first of them is where he starts.
    func finishOnboarding(cities picked: [Int]) {
        Shop.cities = Set(picked + picked.compactMap { Theme.partner($0) }); Shop.onboarded = true      // a pair comes whole
        if let first = picked.first, !picked.contains(Theme.index) { pickTheme(first) }
        refreshShop(); Sound.shared.play(.best); askAsUnlocked()            // (a new player has run nothing yet: the welcome week comes after his first run)
    }
    /// The welcome week's gift once TODAY is open (after the first run); his name for the world leaderboard straight after the guide (the leaderboards are open from the first launch).
    func askAsUnlocked() {
        if Unlocks.open(.leaderboard) { askNameOnce() }
        if Unlocks.open(.today) { welcomeOnce() }
    }
    @discardableResult func buyCity(_ i: Int) -> Bool {
        guard !Shop.ownsCity(i), !Shop.giftOnly(i) else { return false }   // (Code City is the welcome week's, never sold)
        if Shop.freeCityPicks > 0 { Shop.freeCityPicks -= 1 } else if !Shop.pay(Shop.price(city: i)) { return false }      // a free pick first
        var c = Shop.cities; c.insert(i); if let j = Theme.partner(i) { c.insert(j) }; Shop.cities = c      // a pair is one city: both halves
        refreshShop(); Sound.shared.play(.best); pickTheme(i); return true
    }
    @discardableResult func buyPhoto(_ i: Int) -> Bool {
        guard !Shop.ownsPhoto(i), Shop.pay(Shop.photoPrice) else { return false }
        var p = Shop.photos; p.insert(i); Shop.photos = p
        refreshShop(); Sound.shared.play(.tap); return true
    }
    /// An icon not yet his: one of his free picks while he has any left, otherwise bought with coins. Then it is put on.
    @discardableResult func getIcon(_ i: Int) -> Bool {
        guard !Shop.ownsIcon(i) else { pickIcon(i); return true }
        if Shop.freeIconPicksLeft > 0 { Shop.iconPicksUsed += 1 } else if !Shop.pay(Shop.iconPrice) { return false }
        var o = Shop.icons; o.insert(i); Shop.icons = o
        refreshShop(); pickIcon(i); return true
    }
    /// What a code gave, for the alert that answers it.
    enum Redeemed: Equatable { case home, everything, gifts([String]), used, wrong }
    /// A code typed in Settings. A secret word: the way home (an achievement). The gift codes (Shop.gifts): his own EVERYTHING - unlimited
    /// coins, every city, photo, app icon and outfit, every achievement and every upgrade at the top - and the ones he hands out, each
    /// good once on a phone: a pack (a city or world, an app icon and a normal outfit of one's choice, and a Super Box), a city or world
    /// of one's choice, a legendary outfit of one's choice, 9,999 coins.
    func redeem(_ code: String) -> Redeemed {
        if Shop.isHomeCode(code) {                                          // his own name: the way home (an achievement, nothing unlocked)
            Records.best(.homeCode, 1); state.claimable = Achievement.claimable; Sound.shared.play(.best); Haptics.win(); return .home
        }
        guard let (key, gift) = Shop.gift(code) else { Sound.shared.play(.sad, volume: 0.5); return .wrong }
        if gift != .everything, Shop.giftUsed(key) { Sound.shared.play(.sad, volume: 0.5); return .used }
        Shop.useGift(key)
        var got: [String] = []
        switch gift {
        case .everything:
            Shop.unlimited = true
            Shop.cities = Set(Theme.all.indices)
            Shop.photos = Set(0..<Gallery.count)
            Shop.icons = Set(1..<Game.iconNames.count)
            Shop.outfits = Shop.outfits.union(Outfit.collectable.map(\.rawValue))      // (every outfit there is to collect: the hidden one comes only from its own code - one he already has stays his)
            for p in Power.allCases { Upgrades.set(p, Upgrades.maxLevel) }
            Achievement.unlockAll()                                         // and every achievement (his wish, 2026-10-19)
            if !Shop.onboarded { Shop.onboarded = true }
            refreshShop(); Sound.shared.play(.best); return .everything
        case .starterPack: cityPick(&got); iconPick(&got); outfitPick(.normal, &got); PhotoBox.give(superBox: true); got.append(T("A Super Box - a photo you don't have yet"))
        case .cityPick: cityPick(&got)
        case .legendaryPick: outfitPick(.legendary, &got)
        case .coins(let n): Shop.earn(n); got.append("+" + n.formatted() + " " + T("coins"))
        case .outfit(let i):                                                // the hidden outfit: his, and on him at once
            guard let o = Outfit(rawValue: i) else { return .wrong }
            var mine = Shop.outfits; mine.insert(i); Shop.outfits = mine
            refreshShop(); wear(i); Haptics.win()
            return .gifts([o.emoji + " " + T(o.name) + " - " + T("a hidden LEGENDARY outfit. It is yours, in Dress Up.")])
        }
        refreshShop(); Sound.shared.play(.best); Haptics.win()
        return .gifts(got)
    }

    // A pick from a code - or, when there is nothing left of that kind for it to take (he has every city, icon or outfit of the kind
    // but those his free picks already have coming), its worth in coins instead, so that it is never a pick he can never spend.
    private func cityPick(_ got: inout [String]) {
        if Theme.picks.filter({ !Shop.ownsCity($0) }).count <= Shop.freeCityPicks { Shop.earn(Shop.cityPrice); got.append("+" + Shop.cityPrice.formatted() + " " + T("coins")); return }
        Shop.freeCityPicks += 1; got.append(T("A city of your choice - free in City Style"))
    }
    private func iconPick(_ got: inout [String]) {
        if (1..<Game.iconNames.count).filter({ !Shop.ownsIcon($0) }).count <= Shop.freeIconPicksLeft { Shop.earn(Shop.iconPrice); got.append("+" + Shop.iconPrice.formatted() + " " + T("coins")); return }
        Shop.bonusIconPicks += 1; got.append(T("An app icon of your choice - free in the Shop"))
    }
    private func outfitPick(_ kind: Outfit.Rarity, _ got: inout [String]) {
        let left = Outfit.collectable.filter { $0.rarity == kind && $0.gift == nil && !Shop.ownsOutfit($0.rawValue) }
        guard left.count > (kind == .legendary ? Shop.freeLegendaryPicks : Shop.freeOutfitPicks) else { let worth = kind == .legendary ? 4500 : 999; Shop.earn(worth); got.append("+" + worth.formatted() + " " + T("coins")); return }      // (what most of them cost, 2026-10-27)
        if kind == .legendary { Shop.freeLegendaryPicks += 1; got.append(T("A LEGENDARY outfit of your choice, any world - free in Dress Up")) }
        else { Shop.freeOutfitPicks += 1; got.append(T("A normal outfit of your choice - free in Dress Up")) }
    }

    func setPaused(_ on: Bool) {
        #if DEBUG
        if Game.autopilot && on && !Game.pauseTest { return }               // self-play test runs must not stall when the simulator loses focus
        #endif
        guard phase == .playing || !on else { return }
        resumeTicket += 1
        if on || phase != .playing { paused = on; state.paused = on; state.countdown = 0; Sound.shared.pause(on); return }
        guard paused else { return }
        state.paused = false                                                // back to the run - but after a 3-2-1, never straight into full speed
        let ticket = resumeTicket
        for (k, n) in [3, 2, 1, -1].enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(k) * 0.7) { [self] in
                guard ticket == resumeTicket, phase == .playing else { return }
                state.countdown = n; Haptics.tap(n == -1 ? .medium : .light)
                if n == -1 {
                    paused = false; Sound.shared.pause(false); Sound.shared.play(.whoosh, volume: 0.6)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [self] in if ticket == resumeTicket { state.countdown = 0 } }
                }
            }
        }
    }
    /// From the pause screen straight back to the menu.
    func quitToMenu() { resumeTicket += 1; paused = false; state.paused = false; state.countdown = 0; Sound.shared.pause(false); menu() }
    func toggleSound() { Sound.shared.enabled.toggle(); state.soundOn = Sound.shared.enabled }

    private func ui(_ change: @escaping (GameState) -> Void) { DispatchQueue.main.async { [state] in change(state) } }
    private func go(_ p: Phase) {
        if doorSettle >= 0 { doorSettle = -1; frozenUntil = 0 }             // (a door's light never outlasts the run it was in)
        if p != .playing { perkReady = nil }                                // (his outfit's button belongs to the run it was offered in)
        phase = p; phaseT = 0; ui { $0.phase = p; if p != .playing { $0.doorCover = false; $0.perk = -1 } }
    }

    // MARK: Frame

    private var updateStart: CFAbsoluteTime = 0, updateEnd: CFAbsoluteTime = 0, lastUpdate = 0.0, lastDraw = 0.0, lastServe = 0.0      // (the last three: where the frame before went - said with a freeze)
    func renderer(_ renderer: SCNSceneRenderer, willRenderScene scene: SCNScene, atTime time: TimeInterval) {
        let now = CFAbsoluteTimeGetCurrent()
        if updateStart > 0 { perfUpdate += now - updateStart; lastUpdate = now - updateStart }      // (the game's own work this frame)
        #if DEBUG
        if updateStart > 0, now - updateStart > 0.02, phase == .playing { NSLog("BR slow update %.1f ms", (now - updateStart) * 1000) }
        #endif
        updateEnd = now
    }
    func renderer(_ renderer: SCNSceneRenderer, didRenderScene scene: SCNScene, atTime time: TimeInterval) {
        let now = CFAbsoluteTimeGetCurrent()
        if updateEnd > 0 { perfDraw += now - updateEnd; lastDraw = now - updateEnd }      // (SceneKit handing the picture to the graphics chip)
        #if DEBUG
        if updateEnd > 0, now - updateEnd > 0.02, phase == .playing { NSLog("BR slow render %.1f ms", (now - updateEnd) * 1000) }
        #endif
    }
    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let serveAt = CFAbsoluteTimeGetCurrent()
        TrueMesh.serve()                                                    // first: the true shapes a city being built on another thread waits for
        TrueMesh.mergeOneLater()                                            // and one of the things made at launch merged, now it can be
        let before = (update: lastUpdate * 1000, draw: lastDraw * 1000, shapes: lastServe * 1000)      // (where the frame before this one went)
        lastServe = CFAbsoluteTimeGetCurrent() - serveAt
        func spent() -> String { String(format: " [before: update %.0f, draw %.0f, shapes %.0f ms]", before.update, before.draw, before.shapes) }
        #if DEBUG
        let hitchOver = 0.034
        #else
        let hitchOver = 0.06                                                // (the shipped game: only a freeze he would notice)
        #endif
        if phase == .playing, lastTime > 0, time - lastTime > hitchOver { NSLog("BR hitch %.0f ms at %dm%@%@", (time - lastTime) * 1000, Int(runner.distance), doorSettle >= 0 ? " (door)" : switchTo != nil ? " (switching)" : "", spent()) }
        else if phase != .playing, lastTime > 0, !paused {                  // off the run too (the menu, the play with him, the pages): a freeze well past the rate being drawn at
            lock.lock(); let fps = paceFps; lock.unlock()
            if time - lastTime > max(0.1, 3 / Double(max(1, fps))) { NSLog("BR hitch %.0f ms off the run (%@, %d fps)%@", (time - lastTime) * 1000, "\(phase)", fps, spent()) }
        }
        updateStart = CFAbsoluteTimeGetCurrent()
        frameReal = lastTime == 0 ? 1.0 / 60 : time - lastTime
        let raw = lastTime == 0 ? 1 / 60 : Float(min(1 / 20, time - lastTime)); lastTime = time; frameDt = raw
        do {                                                                // at rest? (thirty frames a second then: fitToHeat)
            let rest = (phase == .menu && idleT > 4 && phaseT > 6 && !dancing && menuAct == nil && pokeMove == nil && bubbleUntil == 0 && abs(spinVel) < 0.02 && !talking && !closeUp)
                || (phase == .over && phaseT > 2) || (paused && phase == .playing)
            lock.lock(); let was = restful; restful = rest; lock.unlock()
            if rest != was { DispatchQueue.main.async { [weak self] in self?.fitToHeat() } }
        }
        if paused { return }
        #if DEBUG
        if Game.stopAt > 0, phase == .playing, runner.distance >= Game.stopAt { return }      // `-stopAt M` (testing): everything stands still M metres in, for a picture
        #endif
        var dt = raw
        clock += raw; phaseT += raw

        lock.lock()
        let inputs = pending; pending.removeAll()
        let wantStart = pendingStart, wantMenu = pendingMenu, skip = pendingSkip, wantSwitch = pendingSwitch, wantPerk = pendingPerk
        pendingStart = false; pendingMenu = false; pendingSkip = false; pendingSwitch = false; pendingPerk = false
        if phase == .starting, let last = inputs.last { pending.append(last) }      // a swipe during the run-up is kept for his first step
        let newTheme = pendingTheme; pendingTheme = nil
        lock.unlock()
        measureFrameRate(raw)
        if !themeQueue.isEmpty {                                            // one stage of a city switch a frame
            #if DEBUG
            let t0 = CFAbsoluteTimeGetCurrent(), left = themeQueue.count
            #endif
            themeQueue.removeFirst()()
            #if DEBUG
            NSLog("BR step %d took %.1f ms", left, (CFAbsoluteTimeGetCurrent() - t0) * 1000)
            #endif
        }
        remakeCity()
        if wantSwitch { switchHalf() }                                      // the switch button, pressed (handled here, where the run is)
        if wantPerk { usePerk() }                                           // and his outfit's power-up button
        if let t = newTheme { Theme.index = t; homeTheme = t; applyTheme(); if phase == .menu { world.reset() } }      // the roofs are refurnished for the new city
        if phase == .menu, phaseT > 1.5, let other = Theme.partner(Theme.index) {      // a paired city: its other half made ready while he is on the menu, so even the first switch is instant
            lock.lock(); let busy = warmingFor == other || nextScenery?.0 == other; lock.unlock()
            if !busy { warm(other) }
        }
        #if DEBUG
        if phase == .menu, phaseT > 0.6, !debugDone {
            debugDone = true
            if Game.openSettings { DispatchQueue.main.async { self.setSettings(true) } }
            if Game.openGallery { DispatchQueue.main.async { self.setGallery(true) } }
            if UserDefaults.standard.bool(forKey: "leaderboard") { DispatchQueue.main.async { self.setLeaderboard(true) } }      // `-leaderboard YES`
            if UserDefaults.standard.bool(forKey: "achievements") { DispatchQueue.main.async { self.setAchievements(true) } }      // `-achievements YES`
            if UserDefaults.standard.bool(forKey: "todayPage") { DispatchQueue.main.async { self.setDaily(true) } }      // `-todayPage YES`
            if UserDefaults.standard.bool(forKey: "miniGames") { DispatchQueue.main.async { self.setMiniGames(true) } }      // `-miniGames YES`
            if UserDefaults.standard.bool(forKey: "lastRunEnd") { DispatchQueue.main.async { self.state.lastRunEnd = true } }      // `-lastRunEnd YES`: the Last Run's finale on its own
            if UserDefaults.standard.bool(forKey: "closeup") { DispatchQueue.main.async { self.setCloseUp(true) } }
            if UserDefaults.standard.bool(forKey: "talk") { DispatchQueue.main.async { self.setTalk(true) } }      // `-talk YES`: straight to the play with him
            if UserDefaults.standard.bool(forKey: "voiceTest") { Voice.check() }
            if let f = UserDefaults.standard.string(forKey: "face") { hero.setFace(f) }                                  // `-face smile|cry|shock`: wear that face on the menu       // `-closeup YES`: straight to the close-up of his face
            if let i = Game.tryIcon { DispatchQueue.main.asyncAfter(deadline: .now() + 6) { self.pickIcon(i) } }
            if let i = UserDefaults.standard.string(forKey: "buyUpgrade").flatMap({ Int($0) }) { DispatchQueue.main.async { let ok = self.buyUpgrade(i); NSLog("BR upgrade %d bought %d: level %d, %.1f s", i, ok ? 1 : 0, Power(rawValue: i).map { Upgrades.level($0) } ?? -1, Power(rawValue: i)?.duration ?? 0) } }      // `-buyUpgrade N` (testing)      // once the app is up and active: iOS turns a change down while it is still launching
            if UserDefaults.standard.bool(forKey: "showcase") { world.showcase(); heroHolder.isHidden = true }
        }
        #endif
        #if DEBUG
        if Game.autopilot, (phase == .intro && phaseT > 0.3) || (phase == .menu && phaseT > Game.menuWait) || (phase == .over && phaseT > (Game.clumsy ? 7 : 1.0)) {
            if phase == .intro { ui { $0.logo = true }; go(.menu) } else {
                switch UserDefaults.standard.string(forKey: "mode") {      // `-mode same` / `-mode practice` (`-practiceCity N -practiceSpeed 0|1|2`): self-play starts that kind of run
                case "same": sameNext = true; practiceNext = nil
                case "practice": sameNext = false; practiceNext = (UserDefaults.standard.integer(forKey: "practiceCity"), UserDefaults.standard.integer(forKey: "practiceSpeed"))
                default: break
                }
                beginRun()
            }
        }
        #endif
        if wantMenu, phase == .over || phase == .playing { toMenu() }
        if wantStart, phase == .menu || phase == .over || (practiceRun && (phase == .playing || phase == .dying || phase == .starting)) { beginRun() }      // (practice: RESTART works mid-run)

        var anim = AnimInput()
        switch phase {
        case .intro:
            #if DEBUG
            if Game.introHold > 0 { phaseT = Game.introHold }               // `-introAt 4.9`: hold the opening at that moment for a look
            if Game.dressCam != nil || IconPose.current != nil || UserDefaults.standard.bool(forKey: "skipIntro"), phaseT < Game.titleAt { lock.lock(); pendingSkip = true; lock.unlock() }      // `-dressCam`, `-iconPose`, `-skipIntro YES`: straight past the opening (as a tap would)
            #endif
            if skip && phaseT < Game.titleAt { phaseT = Game.titleAt; introStep = Game.titleCue; preStep = 99; caption(nil); ui { $0.quote = false } }
            intro(&anim)
        case .menu:
            anim.move = phaseT < 1.6 && shownLogoWave ? .wave : .idle
            if let m = pokeMove { if clock - pokeAt < pokeHold { anim.move = m } else { pokeMove = nil; pokeHold = 1.7 } }      // poked: he reacts
            if let f = faceAsk { faceAsk = nil; hero.setFace(f.name); faceUntil = f.name == nil ? 0 : clock + f.hold }      // the face that goes with it (Talk.swift), for as long
            if faceUntil > 0, clock > faceUntil { faceUntil = 0; hero.setFace(nil) }
            if flatUntil > 0, clock >= flatUntil { flatUntil = 0; if talking { react(Talk.up) } }      // knocked flat: up again
            if let a = menuAct {                                            // a backflip on the spot
                let u = (clock - a.t0) / a.dur
                if u < 1 { anim.move = a.move; if a.spin { anim.spin = u; anim.spinDir = -1 }; heroHolder.simdPosition.y = a.lift * 4 * u * (1 - u) } else { menuAct = nil; heroHolder.simdPosition.y = 0 }
            } else if clock < jogUntil {                                    // the play with him: running on the spot
                anim.move = .run; anim.phase = clock * 9; anim.k = 0.6; idleT = 0
            } else if dancing {                                             // dancing: a move to every beat, a bounce, a sway
                let b = clock / 0.42, moves: [Move] = [.cheer, .wave, .shrug, .cheer, .air, .wave]
                anim.move = moves[Int(b) % moves.count]; anim.phase = clock * 9; heroHolder.simdPosition.y = 0.12 * abs(sin(.pi * b)); menuYaw += sin(clock * 3.2) * 0.012; idleT = 0
            }
            idleT += raw
            if !greeted, phaseT > 1.4 { greeted = true; greet() }
            else if idleT > (talking ? 10 : 11), !dancing, menuAct == nil, pokeMove == nil, bubbleUntil == 0 { idleT = 0; idle() }
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "trickTest"), phaseT > 4, menuAct == nil, Int(phaseT) % 3 == 0 { menuTrick() }      // `-trickTest YES`: a backflip every few seconds on the menu
            #endif
            if bubbleUntil > 0, clock > bubbleUntil { bubbleUntil = 0; ui { $0.bubble = nil } }
            menuYaw += spinVel * raw; spinVel *= exp(-2.6 * raw); spinIdle += raw
            if spinIdle > 5 { let home = (menuYaw / (2 * .pi)).rounded() * 2 * .pi; menuYaw += (home - menuYaw) * (1 - exp(-1.6 * raw)) }      // left alone, he turns back to face you
            if closeUp {                                                    // right up to his face, background thrown out of focus
                anim.move = .idle; anim.still = 1
                let head = hero.height - hero.eyeY, d = 9.2 * head
                follow(pos: V3(0, hero.eyeY + head * 0.3, d), look: V3(0, hero.eyeY + head * 0.22, 0), rate: 6, raw)
                fov += (40 - fov) * (1 - exp(-6 * raw))
                camera.focusDistance = CGFloat(simd_distance(camPos, V3(0, hero.eyeY, 0.08)))
            } else if talking {                                             // the play with him: him alone, head to foot, a little below the middle (his bubble is over his head)
                follow(pos: V3(0, hero.height * 0.62, 4.5), look: V3(0, hero.height * 0.57, 0), rate: 5, raw)
                fov += (40 - fov) * (1 - exp(-5 * raw))
            } else {
                let sway = sin(clock * 0.5) * 0.35
                follow(pos: V3(-1.0 + sway, hero.height * 0.74, 6.1), look: V3(0, hero.height * 0.58, 0), rate: 3.5, raw)      // framed between the title and the buttons
                fov += (50 - fov) * (1 - exp(-4 * raw))
            }
            #if DEBUG
            if let s = IconPose.current {                                   // `-iconPose` (IconShot.swift): held in a pose and framed, for the app icons
                anim.move = s.move; anim.phase = s.phase; anim.k = 1; anim.spin = s.spin
                menuYaw = s.yaw * .pi / 180; spinVel = 0; spinIdle = 0; heroHolder.simdPosition = V3(0, s.lift, 0)
                follow(pos: s.cam, look: s.look, rate: 30, raw); fov += (s.fov - fov) * (1 - exp(-8 * raw))
                if UserDefaults.standard.bool(forKey: "heroOnly") || Game.studioGreen {      // `-heroOnly YES`: nothing but him and the sky; the icon studio: nothing but him, on green
                    world.root.isHidden = true; scenery.root.isHidden = true; weatherNode.isHidden = true; trail.birthRate = 0
                    for c in backdrop.childNodes where c !== skyDusk && c !== skyNight && c !== sunSprite { c.isHidden = true }
                    if Game.studioGreen { skyDusk.isHidden = true; skyNight.isHidden = true; sunSprite.isHidden = true; scene.background.contents = (IconStudio.index.map { IconStudio.specs.indices.contains($0) && IconStudio.specs[$0].magenta } ?? false) ? UIColor(red: 1, green: 0, blue: 1, alpha: 1) : UIColor(red: 0, green: 1, blue: 0, alpha: 1); camera.bloomIntensity = 0 }
                }
                if IconStudio.index != nil { heroHolder.isHidden = Game.studioHideHero }      // nothing else may show him or hide him while the studio is shooting
                if IconStudio.index != nil, Game.studioHideHero { world.root.isHidden = true }      // and the world behind him is the city and its sky, not the course (its signs and coins)
                if IconStudio.index != nil, !studioStarted, phaseT > 2.5 { studioStarted = true; DispatchQueue.main.async { [self] in runIconStudio() } }
                if let t = UserDefaults.standard.object(forKey: "tod").map({ _ in UserDefaults.standard.float(forKey: "tod") }), abs(night - t) > 0.01 { applyTimeOfDay(t) }      // `-tod 0...1`: the hour, dusk to night
            }
            if let a = Game.dressCam {                                      // `-dressCam deg` (Regalia.swift): a full-length look at his outfit from that side
                if Game.dressRun { anim.move = .run; anim.phase = clock * 9; anim.k = 0.6 }
                menuYaw = a * .pi / 180; spinVel = 0; spinIdle = 0
                let near = Game.dressZoom, y = near ? hero.eyeY + 0.05 : hero.height * 0.6
                follow(pos: V3(0, y + (near ? 0.12 : 0.25), near ? 1.5 : 3.7), look: V3(0, y, 0), rate: 30, raw); fov += (42 - fov) * (1 - exp(-8 * raw))
            }
            #endif
            heroYaw += ((closeUp ? closeYaw : menuYaw) - heroYaw) * (1 - exp(-10 * raw))
            Sound.shared.setMusic(volume: 0.2, rate: 1)
        case .starting:
            anim.move = phaseT < 0.55 ? .ready : .run; anim.phase = phaseT * 9; anim.k = 0.3
            let u = smooth(0, 1, phaseT / 0.9), ang = lerp(0.16, .pi, u), r = lerp(6.2, 6.6, u)
            follow(pos: V3(sin(ang) * r * -1, lerp(1.3, 3.3, u), cos(ang) * r), look: V3(0, lerp(1.3, 1.8, u), lerp(0, 14, u)), rate: 9, raw)
            fov += (lerp(50, 74, u) - fov) * (1 - exp(-6 * raw))
            if phaseT >= 0.9 {
                runner.speed = World.fast ? World.fastStart : World.startSpeed; Sound.shared.play(.go); go(.playing)
                perkReady = wearing.perk                                        // a legendary outfit brings its power-up: on a button, to be set off once in the run, when he likes
                let n = perkReady?.rawValue ?? -1; ui { $0.perk = n }           // (until 1.1 it went off by itself as the run began. His wish, 2026-12-05: "a button on screen during the run, the start effect once")
            }
        case .playing:
            let now = CFAbsoluteTimeGetCurrent()
            if now >= frozenFrom && now < frozenUntil {                     // the screen is covered (a switch, a reboot): the world holds still behind it
                if !themeQueue.isEmpty && frozenUntil - now < 0.05 && frozenUntil - frozenFrom < 2 { frozenUntil = now + 0.05 }      // until the new half is wholly set up (a second at most)
                if doorSettle >= 0 {                                        // a door: the light lifts once the place behind it has drawn smoothly four frames running
                    lock.lock(); let due = 1.6 / Double(max(30, paceFps)); lock.unlock()      // (smooth: within a frame and a half of the rate being drawn at)
                    if themeQueue.isEmpty { doorSettle = frameReal < due ? doorSettle + 1 : 0 }
                    if (doorSettle >= 4 && now - doorSince > 0.2) || now - doorSince > 2.4 {
                        NSLog("BR door settled in %.0f ms", (now - doorSince) * 1000)
                        doorSettle = -1; frozenUntil = now; ui { $0.doorCover = false }
                    }
                }
                if switchTo != nil { tickSwitch() }
                anim = frozenAnim
                break
            }
            if doorSettle >= 0 { doorSettle = -1; ui { $0.doorCover = false } }      // (never left covered)
            for s in inputs { runner.input(s) }
            if tipSlowT > 0 { tipSlowT -= raw; dt = raw * lerp(0.35, 1, smooth(Game.tipSlow, 0, tipSlowT)) }      // a new move: a moment of slow motion to try it in
            play(dt: dt, &anim)
            frozenAnim = anim
        case .dying:
            dt = raw * 0.3                                              // wipeouts play out in slow motion
            runner.update(dt: dt, world: world)
            anim.move = runner.move; anim.vy = runner.vy
            let ang = clock * 0.35
            if runner.falling { follow(pos: V3(deathPos.x * 0.4, deathPos.y + 5, deathPos.z - 6), look: runner.pos, rate: 3, raw) }
            else { follow(pos: runner.pos + V3(sin(ang) * 4.4, 4.4, cos(ang) * -4.4), look: runner.pos + V3(0, 0.3, 0), rate: 2.2, raw) }      // high enough to see over pipes and walls
            fov += (58 - fov) * (1 - exp(-3 * raw))
            Sound.shared.setMusic(volume: 0.1, rate: 0.9)
            if phaseT > (runner.falling ? 1.0 : 1.25) { finishRun() }
        case .over:
            runner.update(dt: raw, world: world)
            if fell {                                                   // he went over the edge: he is gone, and there is nothing to act out - only the drop he left behind
                let sway = 0.35 * sin(clock * 0.4)
                follow(pos: V3(deathPos.x * 0.4 + sin(sway) * 2.2, deathPos.y + 5.5, deathPos.z - 6.5), look: V3(deathPos.x, deathPos.y - 3, deathPos.z + 2.5), rate: 2, raw)
                fov += (56 - fov) * (1 - exp(-2 * raw))
            } else {                                                    // the loss sinks in, one of five ways; a new best has him cheering instead
                cryPos = runner.pos
                let act = Game.acts[overBest ? 0 : lossAct]
                anim.move = overBest ? .cheer : (phaseT < 0.45 ? .crash : act.move)
                overYaw += ((overBest ? .pi : act.yaw) - overYaw) * (1 - exp(-7 * raw))      // he turns his back on whatever stopped him, towards the clear roof where the camera can see his face
                let sway = 0.45 * sin(clock * 0.5)
                let mid = cryPos + (act.move == .tantrum && !overBest ? V3(-sin(overYaw), 0, -cos(overYaw)) * 0.5 : V3(0, 0, 0))      // lying down, the middle of him is half a metre from his hips
                follow(pos: mid + V3(sin(sway) * act.dist, act.height, -cos(sway) * act.dist), look: mid + V3(0, act.look, 0), rate: 2.6, raw)
                fov += (46 - fov) * (1 - exp(-2 * raw))
            }
            Sound.shared.setMusic(volume: 0.08, rate: 0.86)
        }

        let riding = phase == .playing && runner.has(.board) && !runner.flying
        if phase == .over { heroHolder.simdPosition = cryPos }
        else if fightStage > 0 && phase == .playing { }                     // (placed by the fight: fightFrame)
        else if phase != .intro && phase != .menu && phase != .starting {
            heroHolder.simdPosition = runner.pos + V3(0, riding ? 0.16 + 0.03 * sin(clock * 5) : 0, 0)       // the board hovers
        } else { heroHolder.simdPosition = phase == .intro ? V3(introX, introLift, introZ) : V3(0, 0, 0) }
        updateGear(riding: riding)
        heroHolder.simdEulerAngles = V3(0, phase == .menu ? heroYaw : phase == .over ? overYaw : 0, 0)
        let wantDof = (closeUp && phase == .menu) || (phase == .intro && introDof)
        if wantDof != dofOn { dofOn = wantDof; camera.wantsDepthOfField = wantDof; camera.fStop = 1.6; camera.focalBlurSampleCount = 16 }
        hero.update(dt: phase == .intro ? dt * introSlow : dt, anim)
        world.update(playerZ: phase == .playing || phase == .dying || phase == .over ? runner.pos.z : 0, time: clock)

        // camera
        shake = max(0, shake - raw * 1.8)
        let jitter = V3(rnd(-1, 1), rnd(-1, 1), 0) * (shake * shake * 0.5)
        cameraNode.simdPosition = camPos + jitter
        cameraNode.simdLook(at: camLook + jitter, up: V3(0, 1, 0), localFront: V3(0, 0, -1))
        camera.fieldOfView = CGFloat(fov)
        backdrop.simdPosition = camPos; heavenSky.simdPosition = camPos; hellSky.simdPosition = camPos; bruceSky.simdPosition = camPos
        cityLife(raw)
        worldsLife(raw)
        clouds.simdEulerAngles = V3(0, clock * 0.004, 0)
        for (i, pivot) in beams.childNodes.enumerated() { pivot.simdEulerAngles = V3(0, beamAz[i] + .pi, 0.5 * sin(clock * 0.35 + Float(i) * 1.7)) }
        let lap = (clock * 0.011).truncatingRemainder(dividingBy: 1)
        blimp.simdPosition = V3(21, 9 + 0.4 * sin(clock * 0.3), 38 - 76 * lap); blimp.simdEulerAngles = V3(0, 0, 0.03 * sin(clock * 0.5))
        sunNode.simdPosition = heroHolder.simdPosition
    }

    /// Runs at 120 frames a second where the screen and the phone can keep it up; where they cannot, a steady 60 is smoother than a wobbly 90.
    private func measureFrameRate(_ raw: Float) {
        #if DEBUG
        if raw > 0.025, phase == .playing || phase == .starting { NSLog("BR hitch %.0f ms at %.1f s (%@%@)", raw * 1000, runTime, switchTo != nil ? "switching " : "", themeQueue.isEmpty ? "" : "staging") }
        #endif
        if phase == .playing || talking {                                   // logged so a run - his own on his phone, or a self-play one - shows whether frames are being dropped, and where the time goes
            perfT += raw; perfN += 1; perfWorst = max(perfWorst, frameReal); if frameReal > 0.025 { perfSlow += 1 }
            if perfT >= 15 {
                let n = Double(max(1, perfN))
                NSLog("BR perf %@: avg %.1f ms (update %.1f, draw %.1f), worst %.0f ms, %d of %d frames over 25 ms, heat %d", phase == .playing ? "run" : "play with him", Double(perfT) / n * 1000, perfUpdate / n * 1000, perfDraw / n * 1000,
                      perfWorst * 1000, perfSlow, perfN, ProcessInfo.processInfo.thermalState.rawValue)
                perfT = 0; perfN = 0; perfWorst = 0; perfSlow = 0; perfUpdate = 0; perfDraw = 0
            }
        } else { perfT = 0; perfN = 0; perfWorst = 0; perfSlow = 0; perfUpdate = 0; perfDraw = 0 }
        keepPace(raw)
        guard !fpsSettled, phase == .playing, phaseT > 2 else { return }
        fpsT += raw; fpsN += 1
        guard fpsT >= 4 else { return }
        let fps = Float(fpsN) / fpsT
        fpsSettled = true
        NSLog("BR frame rate %.0f", fps)
    }

    /// What he wears and rides: the jetpack on his back, the hoverboard under his feet, the magnet's rings.
    private func buildGear() {
        func mat(_ hex: UInt32, glow: CGFloat = 0) -> SCNMaterial {
            glow > 0 ? Art.material(UIColor(hex: hex), lighting: .constant, emission: UIColor(hex: hex), glow: glow) : Art.material(UIColor(hex: hex))
        }
        func add(_ g: SCNGeometry, _ m: SCNMaterial, to parent: SCNNode, at p: V3, turn: V3 = V3(0, 0, 0)) {
            g.materials = [m]; let n = SCNNode(geometry: g); n.simdPosition = p; n.simdEulerAngles = turn; n.castsShadow = false; parent.addChildNode(n)
        }
        // the police drone he has hijacked: he hangs from the bar under it, its rotors whirl and its lights flash red and blue
        jetpack.simdPosition = V3(0, hero.height * 1.16, 0)
        add(SCNCylinder(radius: 0.025, height: 0.62), mat(0x9aa3b5), to: jetpack, at: V3(0, 0, 0), turn: V3(0, 0, .pi / 2))      // the bar in his hands
        for s in [-1, 1] as [Float] { add(SCNCylinder(radius: 0.02, height: 0.3), mat(0x9aa3b5), to: jetpack, at: V3(s * 0.26, 0.15, 0)) }
        add(SCNBox(width: 0.66, height: 0.2, length: 0.92, chamferRadius: 0.07), mat(0x1c2233), to: jetpack, at: V3(0, 0.36, 0))
        add(SCNBox(width: 0.68, height: 0.06, length: 0.5, chamferRadius: 0.02), mat(0xf2f4f8), to: jetpack, at: V3(0, 0.42, 0))      // the white police band
        for (sx, sz) in [(-1, -1), (1, -1), (-1, 1), (1, 1)] as [(Float, Float)] {
            add(SCNBox(width: 0.5, height: 0.05, length: 0.06, chamferRadius: 0.01), mat(0x2a2f42), to: jetpack, at: V3(sx * 0.42, 0.4, sz * 0.36), turn: V3(0, sx * sz * 0.6, 0))
            let rotor = SCNNode(); rotor.simdPosition = V3(sx * 0.62, 0.46, sz * 0.52); jetpack.addChildNode(rotor)
            add(SCNCylinder(radius: 0.3, height: 0.01), Art.material(UIColor(white: 0.85, alpha: 0.25), lighting: .constant), to: rotor, at: V3(0, 0, 0))
            add(SCNBox(width: 0.58, height: 0.012, length: 0.05, chamferRadius: 0), mat(0x2a2f42), to: rotor, at: V3(0, 0.01, 0))
            rotor.runAction(.repeatForever(.rotateBy(x: 0, y: sx * sz > 0 ? 6.283 : -6.283, z: 0, duration: 0.11)))
        }
        for (hex, x) in [(0xff3b4a, Float(-0.18)), (0x3b6bff, Float(0.18))] as [(UInt32, Float)] {
            let light = SCNNode(); light.simdPosition = V3(x, 0.5, 0.2); jetpack.addChildNode(light)
            add(SCNSphere(radius: 0.08), mat(hex, glow: 2.6), to: light, at: V3(0, 0, 0))
            light.runAction(.repeatForever(.sequence([.fadeOpacity(to: x < 0 ? 1 : 0.15, duration: 0.18), .fadeOpacity(to: x < 0 ? 0.15 : 1, duration: 0.18)])))
        }
        jetFire.particleImage = Art.dot; jetFire.birthRate = 0; jetFire.particleLifeSpan = 0.3; jetFire.particleLifeSpanVariation = 0.08; jetFire.particleSize = 0.12; jetFire.particleSizeVariation = 0.05
        jetFire.particleVelocity = 6; jetFire.particleVelocityVariation = 2; jetFire.emittingDirection = SCNVector3(0, -1, 0); jetFire.spreadingAngle = 18
        jetFire.emitterShape = SCNBox(width: 1.2, height: 0.02, length: 1.0, chamferRadius: 0); jetFire.blendMode = .additive
        jetFire.particleColor = UIColor(white: 1, alpha: 0.28); jetFire.isLightingEnabled = false; jetFire.propertyControllers = [.opacity: fade()]
        jetFire.isLocal = true                                              // the downwash of its rotors, blowing past him
        let nozzle = SCNNode(); nozzle.simdPosition = V3(0, 0.36, 0); nozzle.addParticleSystem(jetFire); jetpack.addChildNode(nozzle)
        jetpack.isHidden = true; heroHolder.addChildNode(jetpack)

        // sunglasses for Handsome Mode: they ride on his head
        let head = hero.anim.rig.head, hu = max(0.001, simd_length(head.simdConvertVector(V3(0, 1, 0), to: nil)))
        shades.simdScale = V3(repeating: 1 / hu); shades.simdPosition = head.simdConvertPosition(V3(0, hero.eyeY, Game.shadesZ), from: nil)
        for s in [-1, 1] as [Float] {
            add(SCNBox(width: 0.07, height: 0.042, length: 0.012, chamferRadius: 0.008), mat(0x08080a), to: shades, at: V3(s * 0.038, 0, 0))
            add(SCNBox(width: 0.01, height: 0.012, length: 0.11, chamferRadius: 0), mat(0x08080a), to: shades, at: V3(s * 0.076, 0.008, -0.055))
        }
        add(SCNBox(width: 0.03, height: 0.012, length: 0.012, chamferRadius: 0), mat(0x08080a), to: shades, at: V3(0, 0.01, 0))
        shades.isHidden = true; head.addChildNode(shades)
        // a halo for Heaven and horns for Hell: they ride on his head too
        let top = head.simdConvertPosition(V3(0, hero.height + 0.13, 0), from: nil)
        halo.simdScale = V3(repeating: 1 / hu); halo.simdPosition = top
        let haloRing = SCNTorus(ringRadius: 0.16, pipeRadius: 0.022); haloRing.ringSegmentCount = 24; haloRing.pipeSegmentCount = 6
        add(haloRing, mat(0xffd23f, glow: 2), to: halo, at: V3(0, 0, 0))
        halo.isHidden = true; head.addChildNode(halo)
        horns.simdScale = V3(repeating: 1 / hu); horns.simdPosition = head.simdConvertPosition(V3(0, hero.height - 0.04, 0.02), from: nil)
        for s in [-1, 1] as [Float] { add(SCNCone(topRadius: 0, bottomRadius: 0.05, height: 0.2), mat(0xe01818, glow: 1.0), to: horns, at: V3(s * 0.07, 0.08, 0), turn: V3(0, 0, -s * 0.45)) }
        horns.isHidden = true; head.addChildNode(horns)
        crown.simdScale = V3(repeating: 1 / hu); crown.simdPosition = head.simdConvertPosition(V3(0, hero.height + 0.02, 0), from: nil)      // and a crown in his own world
        let band = SCNCylinder(radius: 0.13, height: 0.07); band.radialSegmentCount = 18
        add(band, mat(0xffc61a, glow: 0.4), to: crown, at: V3(0, 0, 0))
        for k in 0..<6 {
            let a = Float(k) / 6 * 2 * .pi
            add(SCNCone(topRadius: 0, bottomRadius: 0.035, height: 0.09), mat(0xffc61a, glow: 0.4), to: crown, at: V3(cos(a) * 0.12, 0.075, sin(a) * 0.12))
            add(SCNSphere(radius: 0.018), mat(k % 2 == 0 ? 0xff2a4a : 0x2a7aff, glow: 1.2), to: crown, at: V3(cos(a) * 0.132, 0.0, sin(a) * 0.132))
        }
        crown.isHidden = true; head.addChildNode(crown)
        // and the gold sparkle that comes off him
        glam.particleImage = Art.dot; glam.birthRate = 0; glam.particleLifeSpan = 0.55; glam.particleLifeSpanVariation = 0.2; glam.particleSize = 0.1; glam.particleSizeVariation = 0.05
        glam.particleVelocity = 1.4; glam.particleVelocityVariation = 0.8; glam.spreadingAngle = 180; glam.emitterShape = SCNSphere(radius: 0.7); glam.blendMode = .additive
        glam.particleColor = UIColor(hex: 0xffe27a, alpha: 0.85); glam.isLightingEnabled = false; glam.propertyControllers = [.opacity: fade()]
        let gn = SCNNode(); gn.simdPosition = V3(0, 1.0, 0); gn.addParticleSystem(glam); heroHolder.addChildNode(gn)

        // the bodyguard's shield: a bubble of light round him, a ring at his feet, and it takes the next hit (or fall) for him
        let bubble = SCNSphere(radius: 1.05); bubble.segmentCount = 24
        let shield = Art.material(UIColor(hex: 0x7df9ff, alpha: 0.16), lighting: .constant, emission: UIColor(hex: 0x7df9ff), glow: 0.25)
        shield.blendMode = .add; shield.writesToDepthBuffer = false; shield.isDoubleSided = true
        add(bubble, shield, to: board, at: V3(0, 0.95, 0))
        let ring = SCNTorus(ringRadius: 0.8, pipeRadius: 0.03); ring.ringSegmentCount = 32; ring.pipeSegmentCount = 6
        add(ring, mat(0x7df9ff, glow: 1.8), to: board, at: V3(0, 0.05, 0))
        board.isHidden = true; heroHolder.addChildNode(board)

        // the magnet: two rings turning round him, one red and one blue
        for (hex, tilt) in [(0xff6fae, Float(0)), (0xffd23f, Float.pi / 2)] as [(UInt32, Float)] {      // pink and gold: his charm
            let t = SCNTorus(ringRadius: 0.78, pipeRadius: 0.022); t.ringSegmentCount = 28; t.pipeSegmentCount = 6
            add(t, mat(hex, glow: 1.4), to: aura, at: V3(0, 0, 0), turn: V3(tilt, 0, 0))
        }
        aura.simdPosition = V3(0, 0.95, 0); aura.isHidden = true; heroHolder.addChildNode(aura)
        buildOutfits()
    }

    // MARK: The Upside-Down City and Broken Game

    static let flipTime: Float = { () -> Float in
        #if DEBUG
        let f = UserDefaults.standard.float(forKey: "flipTime"); if f > 0 { return f }      // `-flipTime 4`: the world turns slowly, to look at
        #endif
        return 1.05
    }()
    private var udAngle: Float = 0, flipFrom: Float = 0, flipT: Float = -1, flipSwapped = false, udBlend: Float = 0
    private var brokenFrom: Float = 0, glitch: Float = 0, lastGlitchShown: Double = -1
    /// Through a gravity gate: he jumps, and the whole world swings round him - the city overhead comes down under his feet, the one
    /// he was on goes up over his head, the sky turns over, and the course takes on the look of the city he has landed in.
    private func gravityFlip() {
        flipT = 0; flipSwapped = false
        #if DEBUG
        NSLog("BR gravity flip at %.0fm (to the %@ city)", runner.pos.z, Art.udNight ? "gold" : "night")
        #endif
        runner.shield(for: Game.flipTime + 0.4)
        runner.input(.up)
        Sound.shared.play(.warp, volume: 0.9); Sound.shared.play(.whoosh, volume: 0.8); Haptics.tap(.heavy); shake = max(shake, 0.6)
    }
    /// One frame of the two worlds that move by themselves: the turn of the Upside-Down City, the falling apart of Broken Game.
    private var tubeAngle: Float = 0, shownEra: Era?, eraFog: UIColor?, lastPlaceShown = -2
    #if DEBUG
    static var studioGreen = false, studioHideHero = false
    private var studioStarted = false
    /// `-iconStudio N` (IconStudio.swift): makes icon N. The pictures are real screenshots of the simulator (a SceneKit snapshot leaves
    /// him out): the world with him hidden, then him alone on green. The studio script takes each one when the log asks for it and drops
    /// it into Documents (shot-world.png, shot-hero.png); this waits for them, keys him out and writes Documents/icon-N.png.
    private func runIconStudio() {
        guard let i = IconStudio.index, IconStudio.specs.indices.contains(i) else { return }
        let spec = IconStudio.specs[i], dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        func wait(for name: String, then: @escaping (UIImage) -> Void) {
            let url = dir.appendingPathComponent(name)
            Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { t in
                guard let data = try? Data(contentsOf: url), let img = UIImage(data: data) else { return }
                t.invalidate(); try? FileManager.default.removeItem(at: url); then(img)
            }
        }
        func hero(world: UIImage?) {
            IconPose.current = spec.pose; Game.studioHideHero = false; Game.studioGreen = true
            NSLog("BR studio: shoot the hero"); wait(for: "shot-hero.png") { shot in
                guard let cut = IconStudio.key(shot, magenta: spec.magenta) else { NSLog("BR icon %d: keying failed", i); return }
                let icon = IconStudio.compose(spec, world: world, hero: cut)
                if let png = icon.pngData() { try? png.write(to: dir.appendingPathComponent("icon-\(i).png")); NSLog("BR icon %d done (%@)", i, spec.name) }
            }
        }
        if let w = spec.world { IconPose.current = w; Game.studioHideHero = true; NSLog("BR studio: shoot the world"); wait(for: "shot-world.png") { hero(world: $0) } }
        else { hero(world: nil) }
    }
    #endif
    #if DEBUG
    static let onBeatTest = UserDefaults.standard.bool(forKey: "onBeatTest")      // `-onBeatTest YES`: every jump counts as on the beat
    #else
    static let onBeatTest = false
    #endif
    private var songHere: Bool { !inTunnel && Theme.current.place == .song }
    private var keyGlows: [SCNNode] = [], nextKeyGlow = 0, onBeat = false
    /// The Song Is the World: the key under his foot lights up and sounds its note.
    private func playKey() {
        let p = runner.pos
        guard let r = world.roof(atZ: p.z, x: p.x) else { Sound.shared.play(.step, volume: 0.4); return }
        let k = Int(floor((p.z - r.z0) / Art.SG.keyLength)), note = ((k % 7) + 7) % 7
        Sound.shared.play(.key(note), volume: 0.75)
        if keyGlows.isEmpty {
            for i in 0..<6 {
                let pl = SCNPlane(width: CGFloat(World.lane) * 1.1, height: CGFloat(Art.SG.keyLength) - 0.06), m = Art.material(UIColor(hex: Art.SG.leds[i % 3]), lighting: .constant)
                m.blendMode = .add; m.writesToDepthBuffer = false; m.isDoubleSided = true; pl.materials = [m]
                let n = SCNNode(geometry: pl); n.simdEulerAngles = V3(-.pi / 2, 0, 0); n.opacity = 0; n.castsShadow = false; n.renderingOrder = 5; scene.rootNode.addChildNode(n); keyGlows.append(n)
            }
        }
        let n = keyGlows[nextKeyGlow]; nextKeyGlow = (nextKeyGlow + 1) % keyGlows.count
        n.removeAllActions(); n.simdPosition = V3(p.x, r.y + 0.02, r.z0 + (Float(k) + 0.5) * Art.SG.keyLength); n.opacity = 0.5      // the key goes down under his foot: lit where he stands
        n.runAction(.fadeOut(duration: 0.35))
    }
    static let tubeTurn: Float = UserDefaults.standard.object(forKey: "tubeTurn") != nil ? UserDefaults.standard.float(forKey: "tubeTurn") : 0.42      // how far round the tube turns for each lane (`-tubeTurn` to try others)
    private func worldsLife(_ dt: Float) {
        let place = inTunnel ? nil : Optional(Theme.current.place)
        if place == .upsideDown {
            if phase == .playing, let g = world.flipGates.first, runner.pos.z >= g { world.flipGates.removeFirst(); gravityFlip() }
            #if DEBUG
            if phase == .playing, UserDefaults.standard.bool(forKey: "flipEvery"), flipT < 0, runTime > 3, Int(runTime) % 9 == 0 { gravityFlip() }      // `-flipEvery YES`: a flip every nine seconds, to watch
            #endif
            if flipT >= 0 {
                flipT += dt / Game.flipTime
                udAngle = flipFrom + .pi * smooth(0, 1, min(1, flipT))
                if !flipSwapped && flipT >= 0.5 {                           // halfway round: the city under him is now the other one
                    flipSwapped = true; Art.udNight.toggle()
                    let t = Theme.current; world.setPlace(t.place, trim: t.trim, drop: t.drop, band: t.band); world.setDeck(t); ui { $0.flash += 1 }
                }
                if flipT >= 1 { flipT = -1; flipFrom = udAngle }
            }
            scenery.flip(udAngle); backdrop.simdEulerAngles = V3(0, 0, udAngle)
            let want: Float = Art.udNight ? 1 : 0
            if abs(udBlend - want) > 0.01 { udBlend += (want - udBlend) * min(1, dt * 3.5); applyTimeOfDay(udBlend) }
        } else if Theme.current.place != .upsideDown, udAngle != 0 || Art.udNight {      // left the world (not just gone into the tunnel): right way up again
            udAngle = 0; flipFrom = 0; flipT = -1; Art.udNight = false; udBlend = 0; backdrop.simdEulerAngles = V3(0, 0, 0)
        }
        let here = place.map { $0.rawValue } ?? -1
        if here != lastPlaceShown { lastPlaceShown = here; ui { $0.place = here } }
        if place == .song {                                                 // The Song Is the World: everything keeps the music's beat
            let beat = Sound.shared.musicTime().map { Float($0) * Sound.songBPM / 60 } ?? clock * Sound.songBPM / 60
            World.songBeat = beat; Art.setBeat(beat, ground: scenery.root.simdWorldPosition.y)
        }
        if place == .blueprint { Art.setPrint(phase == .menu ? 30 : runner.pos.z + 40) }      // Blueprint City: the print line, running on ahead of him - solid round him, still a drawing further off
        if place == .timeTravel {                                           // Through Time: the year comes up as he passes into each age, and the haze turns to its colour
            let z = runner.pos.z, e = Era.at(z), into = z - floor(z / Era.length) * Era.length, before = Era(rawValue: (e.rawValue + 6) % 7)!
            if phase == .playing, runTime > 1, e != shownEra { shownEra = e; popup("⏳ " + T(e.title), -1); Sound.shared.play(.warp, volume: 0.45) }
            eraFog = UIColor(hex: before.fog).mixed(UIColor(hex: e.fog), CGFloat(smooth(0, 18, into))); scene.fogColor = eraFog!
        } else { shownEra = nil; eraFog = nil }
        if place == .tube {                                                 // Tube World: when he changes lanes the whole tube turns round him
            let want = phase == .playing || phase == .dying ? Float(runner.lane) * Game.tubeTurn : 0
            tubeAngle += (want - tubeAngle) * min(1, dt * 5); scenery.flip(tubeAngle)
        } else if tubeAngle != 0 { tubeAngle = 0 }
        if place == .broken {
            let d = runner.distance - brokenFrom
            if phase == .playing, d > Game.brokenReboot, !lastRunOn {                   // the game reboots: clean again, for a while - and while the screen is black, it hangs (as a crashed game does), so nothing hits him
                brokenFrom = runner.distance; ui { $0.reboot += 1 }; Sound.shared.play(.warp, volume: 0.7); NSLog("BR reboot at %dm", Int(runner.distance))
                let now = CFAbsoluteTimeGetCurrent(); frozenFrom = now; frozenUntil = now + 1.45; runner.shield(0.8)
            }
            glitch = phase == .playing ? smooth(80, Game.brokenReboot * 0.82, runner.distance - brokenFrom) : 0.18
        } else { glitch = 0 }
        Art.setGlitch(glitch)
        if glitch > 0 || styledKey.hasSuffix("broken") || styledKey == "glitch" { let n = NSNumber(value: styledKey == "glitch" ? max(glitch, 0.3) : glitch); for m in sketchMats { m.setValue(n, forKey: "glitch") } }      // (the Glitch outfit: a little broken everywhere)
        let shown = Double((glitch * 20).rounded() / 20)
        if shown != lastGlitchShown { lastGlitchShown = shown; ui { $0.glitch = shown } }
    }
    /// The Upside-Down City is always entered right way up, with the gold city underfoot.
    private func resetWorlds() {
        let flippedBack = Art.udNight
        udAngle = 0; flipFrom = 0; flipT = -1; udBlend = 0; Art.udNight = false; backdrop.simdEulerAngles = V3(0, 0, 0); scenery?.flip(0)
        brokenFrom = 0; tubeAngle = 0
        if flippedBack, Theme.current.place == .upsideDown { let t = Theme.current; world.setPlace(t.place, trim: t.trim, drop: t.drop, band: t.band); world.setDeck(t); applyTimeOfDay(0) }
    }
    /// What Broken Game does to him: bands of him in the wrong colours, scan lines, slices of him missing - more as it gets worse.
    private static let glitchHeroShader = """
    #pragma arguments
    float glitch;
    #pragma body
    float t = floor(scn_frame.time * 12.0);
    float band = fract(sin(floor(_surface.position.y * 9.0) * 12.9898 + t * 7.13) * 43758.5453);
    float3 c = _output.color.rgb;
    if (band < glitch * 0.22) { c = float3(c.b, c.r, c.g) * 1.5 + float3(0.25, 0.0, 0.2); }
    c *= 1.0 - step(0.5, fract(_surface.position.y * 70.0)) * 0.14 * glitch;
    if (band > 1.0 - glitch * 0.05) { discard_fragment(); }
    _output.color.rgb = c;
    """

    // MARK: Dress-up (Outfits.swift)

    private var outfitHead: [Outfit: SCNNode] = [:], outfitBack: [Outfit: [SCNNode]] = [:], outfitTrails: [Outfit: [(SCNParticleSystem, CGFloat)]] = [:]
    private var capes: [Outfit: Cloth] = [:], frameDt: Float = 1 / 60
    private var outfitTicks: [Outfit: [(GearFrame) -> Void]] = [:]      // gear that moves by itself each frame (Regalia.swift: wings, the Demon's tail)
    private var wearing = Outfit(rawValue: Shop.outfit) ?? .none { didSet { if wearing != oldValue { styleHero(wearing); suitUp(wearing == .ceo) } } }
    private var streamers: [Outfit: [(cloth: Cloth, anchor: SCNNode, along: [V3])]] = [:]
    private var sketchMats: [SCNMaterial] = [], styledKey = "none"
    private var dragonSegs: [SCNNode] = [], dragonPearl: SCNNode?, bolts: [SCNNode] = [], stormMat: SCNMaterial?, codeRainMat: SCNMaterial?
    /// Every outfit, built once and hung on him hidden; the one he wears is shown. Head pieces ride on his head bone, wings and capes on
    /// his spine, orbiting things round his body; the trails are emitters at his heels and back that leave their particles where he was.
    private func buildOutfits() {
        func m(_ hex: UInt32, glow: CGFloat = 0) -> SCNMaterial { glow > 0 ? Art.material(UIColor(hex: hex), lighting: .constant, emission: UIColor(hex: hex), glow: glow) : Art.material(UIColor(hex: hex)) }
        func metal(_ hex: UInt32) -> SCNMaterial { let x = SCNMaterial(); Art.solid(x, hex, metal: true); return x }
        @discardableResult func add(_ g: SCNGeometry, _ mt: SCNMaterial, to parent: SCNNode, at p: V3, turn: V3 = V3(0, 0, 0), scale: V3 = V3(1, 1, 1)) -> SCNNode {
            g.materials = [mt]; let n = SCNNode(geometry: g); n.simdPosition = p; n.simdEulerAngles = turn; n.simdScale = scale; n.castsShadow = false; parent.addChildNode(n); return n
        }
        let head = hero.anim.rig.head, hu = max(0.001, simd_length(head.simdConvertVector(V3(0, 1, 0), to: nil)))
        let spine = hero.anim.rig.spine, su = max(0.001, simd_length(spine.simdConvertVector(V3(0, 1, 0), to: nil)))
        func onHead(_ o: Outfit, at y: Float) -> SCNNode {                  // y: a height on him, at rest (the top of his head, his eyes)
            let n = SCNNode(); n.simdScale = V3(repeating: 1 / hu); n.simdPosition = head.simdConvertPosition(V3(0, y, 0), from: nil); n.isHidden = true
            head.addChildNode(n); outfitHead[o] = n; return n
        }
        func onBack(_ o: Outfit) -> SCNNode {
            let n = SCNNode(); n.simdScale = V3(repeating: 1 / su); n.simdPosition = V3(0, 0.30, -0.15) / su; n.isHidden = true
            spine.addChildNode(n); outfitBack[o, default: []].append(n); return n
        }
        /// A cape of real cloth (Cloth.swift): its top pinned along his shoulders every frame (updateGear), the rest free to fly.
        func cloak(_ o: Outfit, _ c: Cloth) { c.node.isHidden = true; hero.root.addChildNode(c.node); capes[o] = c }
        /// A streamer of cloth hung from points on a piece of his gear (`along`, in its space): a headband's tails, a mane.
        func streamer(_ o: Outfit, _ c: Cloth, from anchor: SCNNode, along: [V3]) { c.node.isHidden = true; hero.root.addChildNode(c.node); streamers[o, default: []].append((c, anchor, along)) }
        /// A bar of light from a to b.
        func link(_ a: V3, _ b: V3, _ r: Float, _ mt: SCNMaterial, to parent: SCNNode) {
            let d = b - a, l = simd_length(d), c = SCNCylinder(radius: CGFloat(r), height: CGFloat(l)); c.radialSegmentCount = 5; c.materials = [mt]
            let n = SCNNode(geometry: c); n.simdPosition = (a + b) / 2; n.simdOrientation = simd_quatf(from: V3(0, 1, 0), to: d / max(l, 1e-4)); n.castsShadow = false; parent.addChildNode(n)
        }
        func onBody(_ o: Outfit) -> SCNNode {
            let n = SCNNode(); n.simdPosition = V3(0, 1.05, 0); n.isHidden = true; heroHolder.addChildNode(n); outfitBack[o, default: []].append(n); return n
        }
        func trail(_ o: Outfit, _ img: UIImage, _ hex: UInt32, alpha: CGFloat = 0.9, size: CGFloat, life: CGFloat, rate: CGFloat, speed: CGFloat = 0.3, spread: CGFloat = 180,
                   at p: V3, additive: Bool = true, fall: Float = 0, spin: CGFloat = 0, hue: CGFloat = 0, up: Bool = false) {
            let ps = SCNParticleSystem(); ps.particleImage = img; ps.birthRate = 0; ps.particleLifeSpan = life; ps.particleLifeSpanVariation = life * 0.3
            ps.particleSize = size * 0.8; ps.particleSizeVariation = size * 0.28; ps.particleVelocity = speed; ps.particleVelocityVariation = speed * 0.6
            ps.spreadingAngle = spread; ps.emittingDirection = SCNVector3(0, up ? 1 : 0, up ? 0 : -1)
            ps.particleColor = UIColor(hex: hex, alpha: alpha * (additive ? 0.45 : 0.8)); ps.blendMode = additive ? .additive : .alpha; ps.isLightingEnabled = false; ps.isLocal = false      // toned down: glowing dots pile up into glare behind him
            ps.emitterShape = SCNSphere(radius: 0.16)
            if fall != 0 { ps.acceleration = SCNVector3(0, fall, 0) }
            if spin != 0 { ps.particleAngularVelocity = spin; ps.particleAngularVelocityVariation = spin }
            if hue > 0 { ps.particleColorVariation = SCNVector4(hue, 0.15, 0.1, 0) }
            ps.propertyControllers = [.opacity: fade()]
            let n = SCNNode(); n.simdPosition = p; n.addParticleSystem(ps); heroHolder.addChildNode(n)
            outfitTrails[o, default: []].append((ps, rate))
        }
        let top = hero.height, eyes = hero.eyeY, waist = V3(0, 0.95, -0.25), heels = V3(0, 0.12, -0.15), shoulders = V3(0, 1.35, -0.3)

        // ANGEL, DEMON and KING BRUCE are built in Regalia.swift: feathered wings and bat wings that fold as he runs and open when he
        // leaps, the Demon's horns and tail, the King's imperial crown, ermine-edged mantle, chain and sceptre
        do {
            func onBone(_ o: Outfit, _ bone: SCNNode) -> SCNNode {          // its own space is his space standing
                let n = SCNNode(); bone.addChildNode(n); n.simdWorldTransform = hero.root.simdWorldTransform; n.isHidden = true
                outfitBack[o, default: []].append(n); return n
            }
            func emit(_ o: Outfit, _ ps: SCNParticleSystem, _ rate: CGFloat, _ on: SCNNode?, _ p: V3) {
                let n = SCNNode(); n.simdPosition = p; n.addParticleSystem(ps); (on ?? heroHolder).addChildNode(n); outfitTrails[o, default: []].append((ps, rate))
            }
            let d = Dresser(rig: hero.anim.rig, top: top, eyes: eyes, onHead: onHead, onBone: onBone, cloak: cloak, emit: emit,
                            tick: { [unowned self] o, f in self.outfitTicks[o, default: []].append(f) })
            d.angel(); d.demon(); d.king()
        }

        // FROST - a crown of ice crystals, three shards of ice circling him, snowflakes and icy mist
        do {
            let h = onHead(.frost, at: top - 0.03)
            let ice = Art.material(UIColor(hex: 0xdff9ff), lighting: .constant, emission: UIColor(hex: 0x8fe2ff), glow: 1.3); ice.transparency = 0.9; ice.isDoubleSided = true
            for k in 0..<9 {
                let a = Float(k) / 9 * 2 * .pi, tall: Float = [0.26, 0.12, 0.18, 0.11, 0.22, 0.11, 0.18, 0.12, 0.15][k]
                add(SCNPyramid(width: 0.065, height: CGFloat(tall), length: 0.065), ice, to: h, at: V3(cos(a) * 0.135, 0.0, sin(a) * 0.135), turn: V3(sin(a) * 0.22, a, -cos(a) * 0.22))
            }
            add(SCNTorus(ringRadius: 0.14, pipeRadius: 0.018), ice, to: h, at: V3(0, 0.01, 0))
            let orbit = onBody(.frost)
            for k in 0..<3 { let a = Float(k) / 3 * 2 * .pi; add(SCNPyramid(width: 0.08, height: 0.22, length: 0.08), ice, to: orbit, at: V3(cos(a) * 0.55, 0.15 * sin(a * 2), sin(a) * 0.55), turn: V3(0.4, a, 0.3)) }
            orbit.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 2.6)))
            trail(.frost, Art.snowflake, 0xffffff, size: 0.12, life: 1.8, rate: 26, speed: 0.5, spread: 160, at: shoulders, fall: -0.5, spin: 90)
            trail(.frost, Art.dot, 0xbfefff, size: 0.32, life: 0.8, rate: 55, speed: 0.1, at: heels)
        }

        // CYBER - a neon visor and headset, a holographic ring on his back, a stream of pixels and an electric streak
        do {
            let h = onHead(.cyber, at: eyes)
            add(SCNBox(width: 0.2, height: 0.045, length: 0.03, chamferRadius: 0.012), m(0x00f0ff, glow: 2.2), to: h, at: V3(0, 0, 0.1))
            for s in [-1, 1] as [Float] {
                add(SCNCylinder(radius: 0.035, height: 0.025), m(0x14161e), to: h, at: V3(s * 0.097, 0, 0), turn: V3(0, 0, .pi / 2))
                add(SCNTorus(ringRadius: 0.03, pipeRadius: 0.006), m(0xff2ad0, glow: 2.4), to: h, at: V3(s * 0.111, 0, 0), turn: V3(0, 0, .pi / 2))
            }
            add(SCNCylinder(radius: 0.006, height: 0.16), m(0x14161e), to: h, at: V3(0.1, 0.09, -0.02)); add(SCNSphere(radius: 0.016), m(0x00f0ff, glow: 3), to: h, at: V3(0.1, 0.17, -0.02))
            let back = onBack(.cyber)
            let holo = SCNNode(); holo.simdPosition = V3(0, 0.05, -0.08); back.addChildNode(holo)
            add(SCNTorus(ringRadius: 0.32, pipeRadius: 0.011), m(0x00f0ff, glow: 2.2), to: holo, at: V3(0, 0, 0), turn: V3(.pi / 2, 0, 0))
            add(SCNTorus(ringRadius: 0.24, pipeRadius: 0.007), m(0xff2ad0, glow: 2.2), to: holo, at: V3(0, 0, 0), turn: V3(.pi / 2, 0, 0))
            for k in 0..<6 { let a = Float(k) / 6 * 2 * .pi; add(SCNBox(width: 0.04, height: 0.04, length: 0.01, chamferRadius: 0), m(0x00f0ff, glow: 2), to: holo, at: V3(cos(a) * 0.32, sin(a) * 0.32, 0)) }
            holo.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 6.283, duration: 3)))
            trail(.cyber, Art.pixel, 0x00f0ff, size: 0.09, life: 0.9, rate: 70, speed: 0.3, at: waist, hue: 0.25)
            trail(.cyber, Art.dot, 0x00f0ff, size: 0.14, life: 0.3, rate: 110, speed: 0.05, at: waist)
        }

        // UNICORN - a spiral horn of mother-of-pearl wound with gold, little pink ears, a rainbow mane of cloth flying from the back of
        // his head, a rainbow arching over him, and hearts, stars and rainbow sparkles behind
        do {
            let h = onHead(.unicorn, at: eyes + 0.08)
            let pearl = Art.material(Art.pearl, lighting: .constant, emission: Art.pearl, glow: 0.4), gold = m(0xffd23f, glow: 1.2)
            let horn = SCNNode(); horn.simdPosition = V3(0, 0.025, 0.075); horn.simdEulerAngles = V3(0.5, 0, 0); h.addChildNode(horn)
            add(SCNCone(topRadius: 0.003, bottomRadius: 0.034, height: 0.3), pearl, to: horn, at: V3(0, 0.15, 0))
            let wound = SCNNode()                                               // the spiral: a gold ridge wound three and a half times up it
            var last: V3? = nil
            for i in 0...84 {
                let t = Float(i) / 84, a = t * 3.5 * 2 * .pi, r = 0.034 * (1 - t) + 0.004
                let p = V3(cos(a) * r, t * 0.29, sin(a) * r)
                if let q = last { link(q, p, 0.0055 * (1 - t * 0.6), gold, to: wound) }
                last = p
            }
            horn.addChildNode(TrueMesh.merged(wound))
            add(SCNTorus(ringRadius: 0.036, pipeRadius: 0.007), gold, to: horn, at: V3(0, 0.005, 0))
            let pink = m(0xffb0d8), inner = m(0xff7ad0, glow: 0.4)
            for s in [-1, 1] as [Float] {
                let ear = SCNNode(); ear.simdPosition = V3(s * 0.085, 0.035, -0.02); ear.simdEulerAngles = V3(-0.2, 0, -s * 0.45); h.addChildNode(ear)
                add(SCNCone(topRadius: 0, bottomRadius: 0.032, height: 0.08), pink, to: ear, at: V3(0, 0.04, 0), scale: V3(1, 1, 0.55))
                add(SCNCone(topRadius: 0, bottomRadius: 0.02, height: 0.06), inner, to: ear, at: V3(0, 0.035, 0.01), scale: V3(1, 1, 0.4))
            }
            let mane = Art.material(Art.rainbowMane, emission: Art.rainbowMane, glow: 0.35); mane.isDoubleSided = true
            streamer(.unicorn, Cloth(top: 0.15, bottom: 0.26, length: 0.62, cols: 5, rows: 10, material: mane), from: h,
                     along: (0..<5).map { i in let t = Float(i) / 4, bulge = sin(Float.pi * t); return V3(-0.075 + 0.15 * t, 0.06 + 0.012 * bulge, -0.115 - 0.02 * bulge) })
            let back = onBack(.unicorn)
            let arc = SCNPlane(width: 1.3, height: 0.65); let am = Art.material(Art.rainbowArc, lighting: .constant); am.isDoubleSided = true; am.writesToDepthBuffer = false; am.transparency = 0.6
            let an = add(arc, am, to: back, at: V3(0, 0.3, -0.2)); an.renderingOrder = 20      // after the roofs: it writes no depth, so anything drawn later would paint over it
            an.runAction(.repeatForever(.sequence([.fadeOpacity(to: 0.7, duration: 1.2), .fadeOpacity(to: 1, duration: 1.2)])))
            for s in [-1, 1] as [Float] {                                       // a puff of cloud at each foot of it
                for k in 0..<3 { add(SCNSphere(radius: CGFloat(0.07 - Float(k) * 0.012)), m(0xffffff), to: back, at: V3(s * (0.56 + Float(k) * 0.06), -0.02 + Float(k % 2) * 0.03, -0.2)) }
            }
            trail(.unicorn, Art.heart, 0xff7ad0, alpha: 1, size: 0.13, life: 1.3, rate: 16, speed: 0.7, spread: 120, at: shoulders, additive: false, fall: 0.4, hue: 0.9)
            trail(.unicorn, Art.dot, 0xff7ad0, size: 0.22, life: 0.7, rate: 120, speed: 0.1, at: waist, hue: 1.0)
            trail(.unicorn, Art.star, 0xffffff, size: 0.1, life: 1.0, rate: 25, speed: 0.6, at: shoulders)
        }

        // GALAXY (legendary) - a spiral galaxy turning over his head with planets on glowing orbits round it, a cloak of night sky and
        // nebulae with a violet hem that streams out behind him, a ring of stars circling him, and stardust, nebula and a comet's tail
        do {
            let h = onHead(.galaxy, at: top + 0.1)
            let tilt = SCNNode(); tilt.simdEulerAngles = V3(0.32, 0, 0.12); h.addChildNode(tilt)
            func additive(_ img: UIImage) -> SCNMaterial { let x = Art.material(img, lighting: .constant); x.blendMode = .add; x.writesToDepthBuffer = false; x.isDoubleSided = true; return x }
            let disc = add(SCNPlane(width: 0.62, height: 0.62), additive(Art.spiralGalaxy), to: tilt, at: V3(0, 0, 0), turn: V3(-.pi / 2, 0, 0))
            disc.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -6.283, duration: 7)))
            add(SCNSphere(radius: 0.024), m(0xffffff, glow: 3.5), to: tilt, at: V3(0, 0.005, 0))
            let planets: [(UInt32, Float, Float, Double)] = [(0xff8a3a, 0.024, 0.2, 2.6), (0x5aa8ff, 0.032, 0.27, 3.6), (0xff4fb0, 0.02, 0.33, 4.4), (0x7dffb0, 0.028, 0.4, 5.6)]
            for (k, pl) in planets.enumerated() {
                let orbit = SCNTorus(ringRadius: CGFloat(pl.2), pipeRadius: 0.0025); orbit.ringSegmentCount = 48; orbit.pipeSegmentCount = 4
                let om = Art.material(UIColor(hex: 0xb48aff, alpha: 0.5), lighting: .constant, emission: UIColor(hex: 0xb48aff), glow: 1.2); om.blendMode = .add; om.writesToDepthBuffer = false
                add(orbit, om, to: tilt, at: V3(0, 0, 0))
                let spin = SCNNode(); spin.simdEulerAngles = V3(0, Float(k) * 1.7, 0); tilt.addChildNode(spin)
                let ball = add(SCNSphere(radius: CGFloat(pl.1)), m(pl.0, glow: 1.1), to: spin, at: V3(pl.2, 0, 0))
                if k == 1 { add(SCNTorus(ringRadius: 0.062, pipeRadius: 0.006), m(0xe8d8ff, glow: 1.8), to: ball, at: V3(0, 0, 0), turn: V3(0.5, 0, 0.35)) }
                spin.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: pl.3)))
            }
            let starMat = additive(Art.star)
            for k in 0..<8 {                                                    // stars twinkling round his head
                let a = Float(k) / 8 * 2 * .pi
                let st = add(SCNPlane(width: 0.06, height: 0.06), starMat, to: h, at: V3(cos(a) * 0.3, 0.05 + 0.08 * sin(a * 3), sin(a) * 0.3))
                st.constraints = [SCNBillboardConstraint()]
                st.runAction(.repeatForever(.sequence([.wait(duration: Double(k) * 0.17), .fadeOpacity(to: 0.2, duration: 0.5), .fadeOpacity(to: 1, duration: 0.5)])))
            }
            let cm = Art.material(Art.starCape, lighting: .constant, emission: Art.starCape, glow: 0.35); cm.isDoubleSided = true
            cloak(.galaxy, Cloth(top: 0.34, bottom: 0.74, length: 1.08, material: cm))
            let worlds = onBody(.galaxy)                                        // the Earth floating at his left hand, the Moon at his right
            for (img, r, x, y, turn, bob) in [(Art.earth, Float(0.17), Float(0.82), Float(0.5), 9.0, 1.6), (Art.moonSurface, Float(0.09), Float(-0.78), Float(0.7), 16.0, 2.1)] {
                let holder = SCNNode(); holder.simdPosition = V3(x, y, 0.05); worlds.addChildNode(holder)
                let ball = SCNSphere(radius: CGFloat(r)); ball.segmentCount = 32
                let bn = add(ball, Art.material(img, lighting: .lambert, emission: img, glow: 0.4), to: holder, at: V3(0, 0, 0), turn: V3(0.41, 0, 0.2))
                bn.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: turn)))
                holder.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.07, z: 0, duration: bob), .moveBy(x: 0, y: -0.07, z: 0, duration: bob)])))
                let halo = Art.material(Art.glow(r > 0.1 ? 0x6ab4ff : 0xdcdcd0), lighting: .constant); halo.blendMode = .add; halo.writesToDepthBuffer = false
                add(SCNPlane(width: CGFloat(r * 3.2), height: CGFloat(r * 3.2)), halo, to: holder, at: V3(0, 0, 0)).constraints = [SCNBillboardConstraint()]      // its air, or its glow
            }
            let ring = onBody(.galaxy)
            let tiltRing = SCNNode(); tiltRing.simdEulerAngles = V3(0.35, 0, 0.2); ring.addChildNode(tiltRing)
            for k in 0..<14 {
                let a = Float(k) / 14 * 2 * .pi, hues: [UInt32] = [0xffffff, 0xb48aff, 0x7fd8ff]
                add(SCNSphere(radius: k % 3 == 0 ? 0.03 : 0.018), m(hues[k % 3], glow: 2.6), to: tiltRing, at: V3(cos(a) * 0.62, 0, sin(a) * 0.62))
            }
            tiltRing.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 4.5)))
            trail(.galaxy, Art.star, 0xcfd8ff, size: 0.12, life: 1.6, rate: 55, speed: 0.4, at: waist, hue: 0.2)
            trail(.galaxy, Art.glow(0x8a4aff), 0xffffff, alpha: 0.55, size: 0.8, life: 1.1, rate: 26, speed: 0.1, at: waist, hue: 0.12)
            trail(.galaxy, Art.dot, 0x9fe8ff, size: 0.16, life: 0.4, rate: 120, speed: 0.05, at: shoulders)
        }

        // STARRY PAINTER (legendary: found in the Starry Night) - his straw hat with its blue band, a cape that is the painting itself,
        // stars as he painted them wheeling round him, and dabs of chrome yellow and cobalt flying off behind
        do {
            let h = onHead(.starry, at: top - 0.07)
            let straw = Art.material(Art.straw, repeats: true)
            add(SCNCylinder(radius: 0.135, height: 0.14), straw, to: h, at: V3(0, 0.07, 0))
            add(SCNCylinder(radius: 0.3, height: 0.014), straw, to: h, at: V3(0, 0.0, 0.01), turn: V3(-0.08, 0, 0))
            add(SCNTorus(ringRadius: 0.137, pipeRadius: 0.02), m(0x1e429c), to: h, at: V3(0, 0.025, 0))
            cloak(.starry, Cloth(top: 0.34, bottom: 0.7, length: 1.02, material: Art.material(Art.miniStarry(256, 384, lit: false))))
            let ring = onBody(.starry), wheel = SCNNode(); ring.addChildNode(wheel)
            let sm = Art.material(Art.paintedStar, lighting: .constant); sm.isDoubleSided = true; sm.writesToDepthBuffer = false
            for k in 0..<3 { let a = Float(k) / 3 * 2 * .pi; add(SCNPlane(width: 0.34, height: 0.34), sm, to: wheel, at: V3(cos(a) * 0.7, 0.3 + 0.18 * Float(k), sin(a) * 0.7)).constraints = [SCNBillboardConstraint()] }
            wheel.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 3.6)))
            trail(.starry, Art.paintDab, 0xf4c84a, alpha: 0.95, size: 0.22, life: 0.9, rate: 38, speed: 0.6, spread: 120, at: waist, additive: false, spin: 60)
            trail(.starry, Art.paintDab, 0x3f7ac7, alpha: 0.95, size: 0.22, life: 0.9, rate: 38, speed: 0.6, spread: 120, at: shoulders, additive: false, spin: 60)
        }

        // HACKER (legendary: found in Code City) - a long black coat flying out behind him, dark glasses, and the code itself falling
        // round him in a column of green rain
        do {
            let coatMat = Art.material(Art.coat, lighting: .blinn); coatMat.specular.contents = UIColor(white: 0.45, alpha: 1); coatMat.shininess = 0.35
            cloak(.hacker, Cloth(top: 0.38, bottom: 0.82, length: 1.3, cols: 7, rows: 14, material: coatMat))
            let column = onBody(.hacker), rain = Art.codeRain(512, 256, cols: 26, seed: 21, clear: true)
            let rm = Art.material(rain, lighting: .constant, emission: rain, glow: 1.3, repeats: true); rm.blendMode = .add; rm.writesToDepthBuffer = false; rm.isDoubleSided = true
            let none = Art.material(UIColor.black, lighting: .constant); none.transparency = 0
            let cyl = SCNCylinder(radius: 0.64, height: 2.3); cyl.radialSegmentCount = 30; cyl.materials = [rm, none, none]
            let cn = SCNNode(geometry: cyl); cn.simdPosition = V3(0, 0.05, 0); cn.castsShadow = false; cn.opacity = 0.55; column.addChildNode(cn); codeRainMat = rm
            trail(.hacker, Art.glyph, 0x3aff6a, alpha: 0.95, size: 0.13, life: 1.2, rate: 40, speed: 0.4, spread: 60, at: shoulders, fall: -2.5)
            trail(.hacker, Art.dot, 0x3aff6a, size: 0.1, life: 0.35, rate: 70, speed: 0.05, at: waist)
        }

        // DRAGON - a red-and-gold dragon coiling round and round him after its flaming pearl, gold antlers, embers and cloud behind
        do {
            let h = onHead(.dragon, at: top - 0.04), gold = metal(0xffc61a)
            for s in [-1, 1] as [Float] {
                let base = SCNNode(); base.simdPosition = V3(s * 0.07, 0, -0.01); base.simdEulerAngles = V3(-0.35, 0, -s * 0.35); h.addChildNode(base)
                add(SCNCone(topRadius: 0.012, bottomRadius: 0.024, height: 0.2), gold, to: base, at: V3(0, 0.1, 0))
                add(SCNCone(topRadius: 0.005, bottomRadius: 0.014, height: 0.09), gold, to: base, at: V3(s * 0.03, 0.13, 0.02), turn: V3(0.3, 0, -s * 0.8))
            }
            let body = onBody(.dragon), scales = Art.material(Art.dragonScales, emission: UIColor(hex: 0x4a0606), glow: 0.5, repeats: true)
            scales.diffuse.contentsTransform = SCNMatrix4MakeScale(2, 2, 1)
            let n = 40
            for i in 0..<n {
                let r = 0.125 * (1 - Float(i) / Float(n) * 0.78)
                let seg = add(SCNSphere(radius: CGFloat(r)), scales, to: body, at: V3(0, 0, 0), scale: V3(1, 0.85, 1.6))
                if i % 3 == 1 { add(SCNCone(topRadius: 0, bottomRadius: CGFloat(r * 0.45), height: CGFloat(r * 1.2)), gold, to: seg, at: V3(0, r * 0.95, 0)) }      // the fin along its back
                dragonSegs.append(seg)
            }
            let head = dragonSegs[0]
            add(SCNBox(width: 0.14, height: 0.1, length: 0.22, chamferRadius: 0.04), scales, to: head, at: V3(0, 0.01, 0.11))
            add(SCNBox(width: 0.12, height: 0.03, length: 0.16, chamferRadius: 0.01), gold, to: head, at: V3(0, -0.045, 0.13))      // the jaw
            for s in [-1, 1] as [Float] {
                add(SCNSphere(radius: 0.021), m(0xffd23f, glow: 2.6), to: head, at: V3(s * 0.05, 0.05, 0.14))
                add(SCNCone(topRadius: 0, bottomRadius: 0.018, height: 0.14), gold, to: head, at: V3(s * 0.045, 0.09, 0.0), turn: V3(-1.0, 0, -s * 0.3))
                add(SCNCylinder(radius: 0.004, height: 0.24), gold, to: head, at: V3(s * 0.08, -0.02, 0.22), turn: V3(1.2, 0, s * 0.6))      // whiskers
            }
            let pearl = add(SCNSphere(radius: 0.06), m(0xffb03a, glow: 2.6), to: body, at: V3(0, 0, 0))
            let pg = Art.material(Art.glow(0xff8a1a), lighting: .constant); pg.blendMode = .add; pg.writesToDepthBuffer = false
            add(SCNPlane(width: 0.38, height: 0.38), pg, to: pearl, at: V3(0, 0, 0)).constraints = [SCNBillboardConstraint()]
            dragonPearl = pearl
            trail(.dragon, Art.dot, 0xff7a1a, size: 0.08, life: 0.9, rate: 45, speed: 0.9, spread: 70, at: waist, up: true)
            trail(.dragon, Art.dot, 0xffffff, alpha: 0.5, size: 0.4, life: 1.0, rate: 12, speed: 0.3, at: heels, additive: false)
        }

        // THUNDER - a storm cloud over his head, lightning striking down round him, two balls of lightning circling, sparks behind
        do {
            let storm = onBody(.thunder)
            let cloud = SCNNode(); cloud.simdPosition = V3(0, top + 0.42 - 1.05, -0.05); storm.addChildNode(cloud)
            let cm = Art.material(UIColor(hex: 0x4a5266), emission: UIColor(hex: 0x8fb8ff), glow: 0.05); stormMat = cm
            for (q, r) in [(V3(0, 0, 0), 0.2), (V3(0.18, -0.02, 0.03), 0.15), (V3(-0.19, -0.02, -0.02), 0.16), (V3(0.06, 0.08, -0.06), 0.15), (V3(-0.08, 0.06, 0.07), 0.13), (V3(0.3, -0.05, -0.04), 0.1), (V3(-0.3, -0.05, 0.02), 0.1)] as [(V3, Float)] {
                add(SCNSphere(radius: CGFloat(r)), cm, to: cloud, at: q, scale: V3(1, 0.7, 1))
            }
            cloud.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.03, z: 0, duration: 1.2), .moveBy(x: 0, y: -0.03, z: 0, duration: 1.2)])))
            let boltMat = m(0xdff6ff, glow: 3.2)
            for k in 0..<4 {                                                    // bolts from the cloud down to the roof round him
                let a = Float(k) / 4 * 2 * .pi + 0.4, bolt = SCNNode(); bolt.isHidden = true; storm.addChildNode(bolt)
                var p = V3(cos(a) * 0.22, top + 0.3 - 1.05, sin(a) * 0.22)
                let end = V3(cos(a) * 0.8, -1.05, sin(a) * 0.8)
                for i in 1...7 {
                    let t = Float(i) / 7, j: Float = i == 7 ? 0 : 0.09
                    let q = p + (end - p) / Float(8 - i) + V3(Float.random(in: -j...j), 0, Float.random(in: -j...j))
                    link(p, q, 0.012, boltMat, to: bolt); _ = t; p = q
                }
                bolts.append(bolt)
            }
            let spin = SCNNode(); storm.addChildNode(spin)
            for s in [-1, 1] as [Float] { add(SCNSphere(radius: 0.05), m(0x9fe0ff, glow: 3), to: spin, at: V3(s * 0.55, -0.1, 0)) }
            spin.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 0.9)))
            trail(.thunder, Art.dot, 0x8fd8ff, size: 0.07, life: 0.4, rate: 90, speed: 1.6, spread: 160, at: waist)
            trail(.thunder, Art.dot, 0xffffff, size: 0.12, life: 0.25, rate: 40, speed: 0.1, at: heels)
        }

        // SKETCH (legendary: found in Line City) - he turns into a pencil drawing of himself: paper white, inked round his edges and
        // cross-hatched in his shadows (styleHero). A cape of sketch paper with his B drawn on it, a scribbled halo, a pencil
        // circling him that leaves a line of ink wherever it goes, and scribbles flying off behind
        do {
            let h = onHead(.sketch, at: top + 0.1)
            let ink = Art.material(Art.scribbleRing, lighting: .constant); ink.isDoubleSided = true; ink.writesToDepthBuffer = false
            let ring = add(SCNPlane(width: 0.42, height: 0.42), ink, to: h, at: V3(0, 0, -0.02), turn: V3(-.pi / 2 + 0.2, 0, 0))
            ring.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 6.283, duration: 5)))
            h.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.02, z: 0, duration: 0.8), .moveBy(x: 0, y: -0.02, z: 0, duration: 0.8)])))
            let paper = Art.material(Art.sketchPaper, lighting: .constant); paper.isDoubleSided = true
            cloak(.sketch, Cloth(top: 0.34, bottom: 0.62, length: 0.95, material: paper))
            /// An ink line round a solid: the same shape again, a little bigger, inside-out and black.
            func inked(_ n: SCNNode, _ t: Float = 0.006) {
                guard let g = n.geometry?.copy() as? SCNGeometry else { return }
                let lm = SCNMaterial(); lm.lightingModel = .constant; lm.diffuse.contents = UIColor(hex: Art.LN.ink); lm.cullMode = .front
                lm.shaderModifiers = [.geometry: "_geometry.position.xyz += normalize(_geometry.normal) * \(t);"]
                g.materials = [lm]; let o = SCNNode(geometry: g); o.castsShadow = false; n.addChildNode(o)
            }
            func flat(_ hex: UInt32) -> SCNMaterial { Art.material(UIColor(hex: hex), lighting: .constant) }
            let orbit = onBody(.sketch)
            let pencil = SCNNode(); pencil.simdPosition = V3(0.62, 0.1, 0); pencil.simdEulerAngles = V3(0.5, 0, 0.6); orbit.addChildNode(pencil)
            let body = SCNCylinder(radius: 0.024, height: 0.3); body.radialSegmentCount = 6
            inked(add(body, flat(0xf4f4f0), to: pencil, at: V3(0, 0, 0)))
            inked(add(SCNCylinder(radius: 0.025, height: 0.035), flat(0x9a9a9a), to: pencil, at: V3(0, 0.165, 0)))
            inked(add(SCNCylinder(radius: 0.023, height: 0.04), flat(0xd8d8d4), to: pencil, at: V3(0, 0.2, 0)))
            inked(add(SCNCone(topRadius: 0.008, bottomRadius: 0.024, height: 0.07), flat(0xe8e2d6), to: pencil, at: V3(0, -0.185, 0), turn: V3(.pi, 0, 0)))
            add(SCNCone(topRadius: 0, bottomRadius: 0.008, height: 0.025), flat(Art.LN.ink), to: pencil, at: V3(0, -0.232, 0), turn: V3(.pi, 0, 0))
            let tip = SCNNode(); tip.simdPosition = V3(0, -0.245, 0); pencil.addChildNode(tip)
            let line = SCNParticleSystem(); line.particleImage = Art.dot; line.birthRate = 0; line.particleLifeSpan = 0.9; line.particleSize = 0.045; line.particleVelocity = 0
            line.particleColor = UIColor(hex: Art.LN.ink, alpha: 0.9); line.blendMode = .alpha; line.isLightingEnabled = false; line.isLocal = false; line.propertyControllers = [.opacity: fade()]
            tip.addParticleSystem(line); outfitTrails[.sketch, default: []].append((line, 260))
            orbit.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 1.8)))
            trail(.sketch, Art.scribble, Art.LN.ink, alpha: 1, size: 0.2, life: 1.0, rate: 14, speed: 0.6, spread: 140, at: shoulders, additive: false, fall: -0.3, spin: 200)
            trail(.sketch, Art.pixel, 0xffffff, alpha: 1, size: 0.05, life: 0.9, rate: 30, speed: 0.8, spread: 160, at: waist, additive: false, fall: -1.2, spin: 300)      // eraser crumbs
        }

        // RONIN (normal: found in the Great Wave) - a wide straw kasa tied under his chin, a haori of indigo printed with the waves
        // flying from his shoulders, a katana at his left hip, sea foam, spray and cherry petals behind
        do {
            let h = onHead(.ronin, at: top - 0.05)
            let straw = Art.material(Art.straw); straw.isDoubleSided = true
            let kasa = SCNCone(topRadius: 0.03, bottomRadius: 0.34, height: 0.15); kasa.radialSegmentCount = 28
            add(kasa, straw, to: h, at: V3(0, 0.06, 0)); add(SCNTorus(ringRadius: 0.34, pipeRadius: 0.009), m(0x6a4a32), to: h, at: V3(0, -0.015, 0))
            add(SCNSphere(radius: 0.022), m(0x6a4a32), to: h, at: V3(0, 0.14, 0))
            for s in [-1, 1] as [Float] { link(V3(s * 0.11, 0, 0.02), V3(s * 0.035, -0.22, 0.075), 0.004, m(0xf2ead6), to: h) }      // the cords under his chin
            let haori = Art.material(Art.seigaiha(256, back: Art.UK.indigo, ring: Art.UK.prussian, line: Art.UK.pale)); haori.isDoubleSided = true
            cloak(.ronin, Cloth(top: 0.36, bottom: 0.62, length: 0.82, material: haori))
            let back = onBack(.ronin)
            let sword = SCNNode(); sword.simdPosition = V3(0.21, -0.44, 0.12); sword.simdEulerAngles = V3(1.25, 0, 0.12); back.addChildNode(sword)
            add(SCNCylinder(radius: 0.021, height: 0.7), m(0x16141a), to: sword, at: V3(0, -0.2, 0), scale: V3(1, 1, 0.7))
            add(SCNCylinder(radius: 0.04, height: 0.012), metal(0xc8a050), to: sword, at: V3(0, 0.16, 0))
            add(SCNCylinder(radius: 0.018, height: 0.2), m(0xf2ead6), to: sword, at: V3(0, 0.27, 0))
            for k in 0..<5 { add(SCNBox(width: 0.024, height: 0.012, length: 0.04, chamferRadius: 0.004), m(0x24305a), to: sword, at: V3(0, 0.19 + Float(k) * 0.035, 0), turn: V3(0, Float(k % 2) * 1.57 + 0.78, 0)) }
            trail(.ronin, Art.dot, 0xf2ead6, alpha: 0.8, size: 0.14, life: 0.8, rate: 70, speed: 1.2, spread: 120, at: heels, additive: false, fall: -2.5, up: true)      // foam
            trail(.ronin, Art.dot, 0x8fb4c8, size: 0.26, life: 0.45, rate: 60, speed: 0.1, at: heels)
            trail(.ronin, Art.feather, 0xffb7d1, alpha: 0.95, size: 0.07, life: 1.6, rate: 10, speed: 0.8, spread: 140, at: shoulders, additive: false, fall: -0.5, spin: 200)      // cherry petals
        }

        // ASTRONAUT (legendary: found on the Moon) - a glass helmet round his head (his face shows through), a white collar ring, a
        // life-support pack on his back with its antenna and a little flag with his B, moon dust and stars behind
        do {
            let h = onHead(.astronaut, at: eyes + 0.02)
            let glass = SCNMaterial(); glass.lightingModel = .constant; glass.writesToDepthBuffer = false; glass.blendMode = .alpha      // clear where he looks through it, a blue sheen round its curve
            glass.shaderModifiers = [.fragment: "#pragma transparent\n#pragma body\nfloat rim = 1.0 - abs(dot(normalize(_surface.normal), normalize(_surface.view)));\nfloat a = 0.05 + 0.65 * pow(rim, 2.5);\n_output.color = float4(float3(0.78, 0.9, 1.0) * a, a);"]
            let bubble = SCNSphere(radius: 0.215); bubble.segmentCount = 32; add(bubble, glass, to: h, at: V3(0, 0, 0.005))
            add(SCNTorus(ringRadius: 0.16, pipeRadius: 0.036), m(0xf2f2f4), to: h, at: V3(0, -0.2, -0.01))
            add(SCNTorus(ringRadius: 0.16, pipeRadius: 0.012), metal(0xc8ccd4), to: h, at: V3(0, -0.17, -0.01))
            let back = onBack(.astronaut)
            add(SCNBox(width: 0.34, height: 0.44, length: 0.17, chamferRadius: 0.04), m(0xf2f2f4), to: back, at: V3(0, -0.06, -0.06))
            for s in [-1, 1] as [Float] { add(SCNCylinder(radius: 0.05, height: 0.36), metal(0xc8ccd4), to: back, at: V3(s * 0.1, -0.08, -0.16)) }
            add(SCNBox(width: 0.14, height: 0.08, length: 0.02, chamferRadius: 0.01), m(0x2a3a6a), to: back, at: V3(0, 0.08, -0.15))
            for (k, c) in [0x3aff6a, 0xffd23f, 0xff3a3a].enumerated() { add(SCNSphere(radius: 0.012), m(UInt32(c), glow: 2), to: back, at: V3(-0.04 + Float(k) * 0.04, 0.08, -0.162)) }
            add(SCNCylinder(radius: 0.006, height: 0.34), metal(0xc8ccd4), to: back, at: V3(0.14, 0.32, -0.08)); add(SCNSphere(radius: 0.018), m(0xff3a3a, glow: 2.4), to: back, at: V3(0.14, 0.5, -0.08))
            add(SCNCylinder(radius: 0.005, height: 0.4), metal(0xc8ccd4), to: back, at: V3(-0.14, 0.34, -0.08))
            let flag = Art.material(Art.medallion); flag.isDoubleSided = true
            add(SCNPlane(width: 0.14, height: 0.1), flag, to: back, at: V3(-0.07, 0.48, -0.08))
            trail(.astronaut, Art.dot, 0xb8b8bc, alpha: 0.5, size: 0.4, life: 1.2, rate: 40, speed: 0.4, spread: 160, at: heels, additive: false, fall: 0.15)      // dust that hangs, there being no air to carry it off
            trail(.astronaut, Art.star, 0xffffff, size: 0.08, life: 1.4, rate: 18, speed: 0.4, at: shoulders)
        }

        // WANDERING SWORDSMAN (normal: found in the Ink Mountains) - a white silk robe painted with mountains, streaming from his
        // shoulders; a ribbon tied in his hair, its ends flying; a straight sword across his back with a red tassel; a wine gourd at
        // his hip; ink spattering and mist behind him
        do {
            let h = onHead(.swordsman, at: top - 0.06)
            add(SCNTorus(ringRadius: 0.118, pipeRadius: 0.012), m(0x1e1e20), to: h, at: V3(0, 0, 0), scale: V3(1, 1, 1.08))
            add(SCNSphere(radius: 0.03), m(0x1e1e20), to: h, at: V3(0, 0.0, -0.13))
            for s in [-1, 1] as [Float] {
                let rib = Art.material(UIColor(hex: 0xf4f1ea)); rib.isDoubleSided = true
                streamer(.swordsman, Cloth(top: 0.03, bottom: 0.05, length: 0.66, cols: 2, rows: 9, material: rib), from: h, along: [V3(s * 0.012 - 0.015, -0.01, -0.145), V3(s * 0.012 + 0.015, -0.01, -0.145)])
            }
            let robe = Art.material(Art.inkRobe); robe.isDoubleSided = true
            cloak(.swordsman, Cloth(top: 0.38, bottom: 0.78, length: 1.12, material: robe))
            let back = onBack(.swordsman)
            let jian = SCNNode(); jian.simdPosition = V3(0, 0.02, -0.06); jian.simdEulerAngles = V3(0, 0, 0.72); back.addChildNode(jian)
            add(SCNBox(width: 0.03, height: 0.68, length: 0.008, chamferRadius: 0.004), metal(0xe0e4ec), to: jian, at: V3(0, -0.1, 0))
            add(SCNBox(width: 0.1, height: 0.025, length: 0.03, chamferRadius: 0.01), metal(0xc8a050), to: jian, at: V3(0, 0.25, 0))
            add(SCNCylinder(radius: 0.016, height: 0.18), m(0x2a1e18), to: jian, at: V3(0, 0.35, 0)); add(SCNSphere(radius: 0.022), metal(0xc8a050), to: jian, at: V3(0, 0.45, 0))
            add(SCNCone(topRadius: 0.004, bottomRadius: 0.03, height: 0.16), m(0xc0302a), to: jian, at: V3(0, 0.53, 0), turn: V3(.pi, 0, 0))      // the tassel
            let gourd = SCNNode(); gourd.simdPosition = V3(0.22, -0.42, 0.06); back.addChildNode(gourd)
            add(SCNSphere(radius: 0.07), m(0xc8a050), to: gourd, at: V3(0, 0, 0)); add(SCNSphere(radius: 0.05), m(0xc8a050), to: gourd, at: V3(0, 0.1, 0)); add(SCNTorus(ringRadius: 0.03, pipeRadius: 0.008), m(0xc0302a), to: gourd, at: V3(0, 0.055, 0))
            gourd.runAction(.repeatForever(.sequence([.rotateTo(x: 0, y: 0, z: 0.25, duration: 0.3, usesShortestUnitArc: true), .rotateTo(x: 0, y: 0, z: -0.2, duration: 0.3, usesShortestUnitArc: true)])))
            trail(.swordsman, Art.dot, 0x1e1e20, alpha: 0.75, size: 0.1, life: 0.9, rate: 50, speed: 1.4, spread: 140, at: waist, additive: false, fall: -2)      // ink, flicked off the brush
            trail(.swordsman, Art.dot, 0xf4f1ea, alpha: 0.4, size: 0.5, life: 1.0, rate: 30, speed: 0.2, at: heels, additive: false)                       // mist
        }

        // 8-BIT BRUCE (1400 coins) - he turns into a sprite of himself: his colours cut down to a few, a grid of
        // big pixels over him (styleHero). Block sunglasses, a pixel heart floating over his head, a sword of cubes on his back, and a
        // stream of coloured pixels behind
        do {
            let h = onHead(.pixelBruce, at: eyes)
            let black = Art.material(UIColor(hex: 0x14141e), lighting: .constant), white = Art.material(UIColor.white, lighting: .constant)
            for s in [-1, 1] as [Float] {
                for (dx, dy) in [(0, 0), (1, 0), (2, 0), (0, -1), (1, -1)] as [(Float, Float)] { add(SCNBox(width: 0.026, height: 0.026, length: 0.02, chamferRadius: 0), black, to: h, at: V3(s * (0.018 + dx * 0.026), dy * 0.026 + 0.008, 0.112)) }
                add(SCNBox(width: 0.012, height: 0.012, length: 0.022, chamferRadius: 0), white, to: h, at: V3(s * 0.031, 0.012, 0.114))
            }
            add(SCNBox(width: 0.24, height: 0.022, length: 0.02, chamferRadius: 0), black, to: h, at: V3(0, 0.022, 0.108))
            let heart = SCNNode(); heart.simdPosition = head.simdConvertPosition(V3(0, top + 0.26, 0), from: nil) - h.simdPosition; h.addChildNode(heart)
            let rows = [".RR...RR.", "RWRR.RRRR", "RWRRRRRRR", "RRRRRRRRR", ".RRRRRRR.", "..RRRRR..", "...RRR...", "....R...."]
            let red = Art.material(UIColor(hex: 0xe83a3a), lighting: .constant, emission: UIColor(hex: 0xe83a3a), glow: 0.4)
            for (y, row) in rows.enumerated() { for (x, c) in row.enumerated() where c != "." { add(SCNBox(width: 0.026, height: 0.026, length: 0.026, chamferRadius: 0), c == "W" ? white : red, to: heart, at: V3((Float(x) - 4) * 0.026, (3.5 - Float(y)) * 0.026, 0)) } }
            heart.runAction(.repeatForever(.group([.rotateBy(x: 0, y: 6.283, z: 0, duration: 2.2), .sequence([.moveBy(x: 0, y: 0.03, z: 0, duration: 0.55), .moveBy(x: 0, y: -0.03, z: 0, duration: 0.55)])])))
            let back = onBack(.pixelBruce), sword = SCNNode(); sword.simdPosition = V3(0, 0.0, -0.06); sword.simdEulerAngles = V3(0, 0, 0.75); back.addChildNode(sword)
            let blade = Art.material(UIColor(hex: 0x4ae8f8), lighting: .constant, emission: UIColor(hex: 0x4ae8f8), glow: 0.5), hilt = m(0x8a5a2a), guardM = m(0xffd84a)
            for k in 0..<10 { add(SCNBox(width: 0.05, height: 0.05, length: 0.03, chamferRadius: 0), blade, to: sword, at: V3(0, -0.36 + Float(k) * 0.05, 0)) }
            for x in -2...2 { add(SCNBox(width: 0.05, height: 0.05, length: 0.035, chamferRadius: 0), guardM, to: sword, at: V3(Float(x) * 0.05, 0.16, 0)) }
            for k in 0..<3 { add(SCNBox(width: 0.045, height: 0.05, length: 0.03, chamferRadius: 0), hilt, to: sword, at: V3(0, 0.21 + Float(k) * 0.05, 0)) }
            trail(.pixelBruce, Art.pixel, 0xff4a8a, alpha: 1, size: 0.1, life: 0.9, rate: 70, speed: 0.6, spread: 160, at: waist, additive: false, fall: -1, hue: 1.0)
            trail(.pixelBruce, Art.pixel, 0xffd84a, alpha: 1, size: 0.14, life: 0.5, rate: 30, speed: 0.2, at: heels, additive: false)
        }

        // TOP STUDENT (1100 coins) - a graduation cap with its gold tassel swinging, round gold glasses, an A+
        // circling him, and his perfect test papers fluttering down behind with gold stars
        do {
            let h = onHead(.scholar, at: top - 0.03), black = m(0x16161c), gold = metal(0xffc61a)
            add(SCNCylinder(radius: 0.125, height: 0.07), black, to: h, at: V3(0, 0.02, 0), scale: V3(1, 1, 1.08))
            add(SCNBox(width: 0.36, height: 0.016, length: 0.36, chamferRadius: 0.004), black, to: h, at: V3(0, 0.062, 0), turn: V3(0.08, .pi / 4, 0))
            add(SCNSphere(radius: 0.016), gold, to: h, at: V3(0, 0.074, 0))
            let tassel = SCNNode(); tassel.simdPosition = V3(0.17, 0.068, 0.0); h.addChildNode(tassel)
            add(SCNCylinder(radius: 0.005, height: 0.17), gold, to: tassel, at: V3(0, -0.085, 0)); add(SCNCone(topRadius: 0.006, bottomRadius: 0.02, height: 0.06), gold, to: tassel, at: V3(0, -0.19, 0))
            tassel.runAction(.repeatForever(.sequence([.rotateTo(x: 0.3, y: 0, z: 0.2, duration: 0.4, usesShortestUnitArc: true), .rotateTo(x: -0.2, y: 0, z: -0.15, duration: 0.4, usesShortestUnitArc: true)])))
            link(V3(0, 0.074, 0), V3(0.17, 0.068, 0), 0.004, gold, to: h)
            let eyesNode = SCNNode(); eyesNode.simdPosition = V3(0, eyes - (top - 0.03), 0); h.addChildNode(eyesNode)
            for s in [-1, 1] as [Float] {
                add(SCNTorus(ringRadius: 0.031, pipeRadius: 0.0035), gold, to: eyesNode, at: V3(s * 0.036, 0.004, 0.112), turn: V3(.pi / 2, 0, 0))
                link(V3(s * 0.067, 0.006, 0.108), V3(s * 0.1, 0.012, 0.02), 0.003, gold, to: eyesNode)
            }
            add(SCNCylinder(radius: 0.003, height: 0.012), gold, to: eyesNode, at: V3(0, 0.008, 0.114), turn: V3(0, 0, .pi / 2))
            let orbit = onBody(.scholar)
            let badge = Art.material(Art.aPlus, lighting: .constant); badge.isDoubleSided = true
            let b = add(SCNPlane(width: 0.22, height: 0.22), badge, to: orbit, at: V3(0.6, 0.45, 0)); b.constraints = [SCNBillboardConstraint()]
            orbit.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 2.4)))
            trail(.scholar, Art.perfectScore, 0xffffff, alpha: 1, size: 0.18, life: 1.8, rate: 8, speed: 0.7, spread: 120, at: shoulders, additive: false, fall: -0.6, spin: 160)
            trail(.scholar, Art.star, 0xffd23f, size: 0.09, life: 1.0, rate: 24, speed: 0.6, at: waist)
        }

        // CRYSTAL PRINCE (normal: found in Glass World) - all of it clear glass, as Glass World is: a crown of glass spires round a
        // cut diamond, fans of glass blades spread from his back like wings (they breathe open and shut), three glass prisms circling him,
        // white glints and falling splinters behind
        do {
            func crystal(_ hex: UInt32, _ a: CGFloat = 0.45) -> SCNMaterial { Art.clearGlass(hex, base: a, edge: 0.98, glow: 0.22) }
            func spire(_ r: Float, _ len: Float, _ mt: SCNMaterial, on parent: SCNNode, at p: V3, turn: V3) {
                let s = SCNNode(); s.simdPosition = p; s.simdEulerAngles = turn; parent.addChildNode(s)
                let c = SCNCylinder(radius: CGFloat(r), height: CGFloat(len)); c.radialSegmentCount = 6; add(c, mt, to: s, at: V3(0, len / 2, 0))
                let t = SCNCone(topRadius: 0, bottomRadius: CGFloat(r), height: CGFloat(r * 2.4)); t.radialSegmentCount = 6; add(t, mt, to: s, at: V3(0, len + r * 1.2, 0))
            }
            let h = onHead(.crystal, at: top - 0.05), ice = crystal(0xe8f8ff, 0.6)
            add(SCNTorus(ringRadius: 0.126, pipeRadius: 0.014), ice, to: h, at: V3(0, 0, 0), scale: V3(1, 1, 1.08))
            for k in 0..<11 {
                let a = Float(k) / 11 * 2 * .pi, front = cos(a), len: Float = 0.07 + 0.09 * max(0, front) + (k % 2 == 0 ? 0.03 : 0)
                spire(0.019, len, crystal([Art.GL.clear, Art.GL.frost][k % 2]), on: h, at: V3(sin(a) * 0.126, 0.005, cos(a) * 0.126 * 1.08), turn: V3(cos(a) * 0.18, 0, -sin(a) * 0.18))
            }
            let gem = SCNNode(); gem.simdPosition = V3(0, 0.045, 0.146); h.addChildNode(gem)
            for s in [-1, 1] as [Float] { let c = SCNCone(topRadius: 0, bottomRadius: 0.034, height: 0.042); c.radialSegmentCount = 8; add(c, m(0xf4fbff, glow: 1.4), to: gem, at: V3(0, s * 0.021, 0), turn: V3(s < 0 ? .pi : 0, 0, 0)) }      // a diamond
            gem.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 3)))
            let back = onBack(.crystal)
            for s in [-1, 1] as [Float] {
                let wing = SCNNode(); wing.simdPosition = V3(s * 0.09, -0.02, -0.12); back.addChildNode(wing)
                for (k, len) in ([0.62, 0.8, 0.76, 0.66, 0.54, 0.42, 0.3] as [Float]).enumerated() {
                    let fan = s * (0.55 + Float(k) * 0.2)
                    spire(0.032 - Float(k) * 0.002, len, crystal([Art.GL.clear, Art.GL.frost, Art.GL.clear, Art.GL.edge][k % 4], 0.4), on: wing, at: V3(0, 0, -Float(k) * 0.01), turn: V3(-0.35, 0, -fan))
                }
                wing.runAction(.repeatForever(.sequence([.rotateBy(x: 0, y: 0, z: CGFloat(-s * 0.14), duration: 0.7), .rotateBy(x: 0, y: 0, z: CGFloat(s * 0.14), duration: 0.7)])))
            }
            let orbit = onBody(.crystal)
            let tri = UIBezierPath(); tri.move(to: CGPoint(x: -0.06, y: -0.04)); tri.addLine(to: CGPoint(x: 0.06, y: -0.04)); tri.addLine(to: CGPoint(x: 0, y: 0.065)); tri.close()
            for k in 0..<3 {
                let a = Float(k) / 3 * 2 * .pi, p = SCNShape(path: tri, extrusionDepth: 0.12)
                let pn = add(p, crystal(Art.GL.clear, 0.4), to: orbit, at: V3(cos(a) * 0.62, 0.2 + Float(k) * 0.18, sin(a) * 0.62))
                pn.runAction(.repeatForever(.rotateBy(x: 3.1, y: 6.283, z: 0, duration: 2.2 + Double(k) * 0.4)))
            }
            orbit.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 2.8)))
            trail(.crystal, Art.star, 0xffffff, size: 0.09, life: 1.2, rate: 40, speed: 0.5, at: shoulders)                                              // white glints, as off cut glass
            trail(.crystal, Art.shard, 0xd8f8ff, alpha: 0.95, size: 0.07, life: 0.8, rate: 26, speed: 0.8, spread: 140, at: heels, additive: false, fall: -2.2, spin: 320)      // glass, falling
        }

        // RING RIDER (normal: found in Tube World) - a visor of cyan light, and two rings turning round him like the colony round its axis
        do {
            let h = onHead(.ringRider, at: eyes + 0.01)
            add(SCNBox(width: 0.2, height: 0.04, length: 0.05, chamferRadius: 0.02), m(Art.TB.cyan, glow: 1.8), to: h, at: V3(0, 0, 0.115))
            add(SCNCylinder(radius: 0.006, height: 0.12), metal(0xd8dee4), to: h, at: V3(0.09, 0.1, 0.02), turn: V3(0, 0, -0.3))
            let ring = onBody(.ringRider), white = metal(0xeef0f2), cyan = m(Art.TB.cyan, glow: 1.6)
            for (k, tilt) in ([0.35, -0.5] as [Float]).enumerated() {
                let pivot = SCNNode(); pivot.simdEulerAngles = V3(tilt, 0, Float(k) * 0.6); ring.addChildNode(pivot)
                add(SCNTorus(ringRadius: 0.52 + CGFloat(k) * 0.1, pipeRadius: 0.018), white, to: pivot, at: V3(0, 0, 0))
                for j in 0..<6 { let a = Float(j) / 6 * 6.28; add(SCNSphere(radius: 0.022), cyan, to: pivot, at: V3(cos(a) * (0.52 + Float(k) * 0.1), 0, sin(a) * (0.52 + Float(k) * 0.1))) }
                pivot.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat(k == 0 ? 6.283 : -6.283), z: 0, duration: 1.4 + Double(k) * 0.5)))
            }
            trail(.ringRider, Art.dot, Art.TB.cyan, size: 0.05, life: 0.9, rate: 34, speed: 0.4, at: waist)
        }

        // DJ BRUCE (normal: found in The Song Is the World) - headphones, a stack of level lights on his back leaping to the music, notes behind
        do {
            let h = onHead(.dj, at: eyes + 0.02), black = m(0x16141c), pink = m(Art.SG.pink, glow: 1.8)
            add(SCNTorus(ringRadius: 0.125, pipeRadius: 0.012), black, to: h, at: V3(0, 0.02, 0), turn: V3(0, 0, .pi / 2), scale: V3(1, 1.15, 0.5))
            for s in [-1, 1] as [Float] {
                add(SCNCylinder(radius: 0.055, height: 0.05), black, to: h, at: V3(s * 0.125, -0.03, 0.0), turn: V3(0, 0, .pi / 2))
                add(SCNTorus(ringRadius: 0.05, pipeRadius: 0.008), pink, to: h, at: V3(s * 0.152, -0.03, 0.0), turn: V3(0, 0, .pi / 2))
            }
            let back = onBack(.dj), bars: [SCNNode] = (0..<5).map { k in add(SCNBox(width: 0.05, height: 0.3, length: 0.02, chamferRadius: 0.005), m(Art.SG.leds[k % 3], glow: 1.8), to: back, at: V3((Float(k) - 2) * 0.07, 0, -0.02)) }
            outfitTicks[.dj, default: []].append { f in                     // the levels jump on the song's beat (or a beat of their own away from it)
                let beat = Theme.current.place == .song ? World.songBeat : f.t * 2
                for (k, b) in bars.enumerated() { let lv = 0.25 + 0.75 * abs(sin(Float(k) * 1.9 + floor(beat) * 2.3)) * (1 - 0.5 * (beat - floor(beat))); b.simdScale = V3(1, lv, 1); b.simdPosition.y = -0.15 * (1 - lv) }
            }
            trail(.dj, Art.musicNote, Art.SG.pink, alpha: 1, size: 0.11, life: 1.2, rate: 14, speed: 0.6, spread: 90, at: shoulders, hue: 1.0, up: true)
        }

        // TIME TRAVELLER (normal: found in Through Time) - brass goggles, a clock dial behind his head with its hands racing, gears circling him
        do {
            let h = onHead(.timeTraveller, at: eyes + 0.06), brass = metal(0xc8a050)
            for s in [-1, 1] as [Float] { add(SCNCylinder(radius: 0.038, height: 0.04), brass, to: h, at: V3(s * 0.045, 0, 0.11), turn: V3(.pi / 2, 0, 0)); add(SCNCylinder(radius: 0.03, height: 0.042), m(0x8ac8e0, glow: 0.6), to: h, at: V3(s * 0.045, 0, 0.112), turn: V3(.pi / 2, 0, 0)) }
            add(SCNTorus(ringRadius: 0.125, pipeRadius: 0.008), m(0x4a3420), to: h, at: V3(0, 0, 0), scale: V3(1, 1, 1.08))
            let dial = SCNNode(); dial.simdPosition = V3(0, 0.12, -0.24); dial.simdScale = V3(repeating: 0.62); h.addChildNode(dial)      // high behind his head, like a halo
            let face = Art.material(Art.timeClock, lighting: .constant); face.isDoubleSided = true
            add(SCNPlane(width: 0.36, height: 0.36), face, to: dial, at: V3(0, 0, 0), turn: V3(0, .pi, 0))
            for (len, secs) in [(0.1, 3.0), (0.14, 0.5)] as [(Float, Double)] {
                let p = SCNNode(); p.simdPosition = V3(0, 0, -0.005); dial.addChildNode(p)
                add(SCNBox(width: 0.012, height: CGFloat(len), length: 0.004, chamferRadius: 0), m(0x2a2014), to: p, at: V3(0, len / 2, 0))
                p.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: 6.283, duration: secs)))
            }
            let orbit = onBody(.timeTraveller)
            for k in 0..<3 {
                let a = Float(k) / 3 * 6.28, g = SCNCylinder(radius: CGFloat(0.06 + Double(k) * 0.02), height: 0.02); g.radialSegmentCount = 12
                let gn = add(g, brass, to: orbit, at: V3(cos(a) * 0.55, Float(k) * 0.2 - 0.1, sin(a) * 0.55), turn: V3(.pi / 2, 0, 0))
                for t in 0..<8 { let ta = Float(t) / 8 * 6.28; add(SCNBox(width: 0.025, height: 0.022, length: 0.025, chamferRadius: 0), brass, to: gn, at: V3(cos(ta) * Float(0.07 + Double(k) * 0.02), 0, sin(ta) * Float(0.07 + Double(k) * 0.02))) }
                gn.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat(k % 2 == 0 ? 6.283 : -6.283), z: 0, duration: 1.5)))
            }
            orbit.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 3.2)))
            trail(.timeTraveller, Art.star, 0xffd890, size: 0.07, life: 1.0, rate: 30, speed: 0.4, at: shoulders)
        }

        // HOLOGRAM BRUCE (legendary: found in Blueprint City) - he is a hologram himself (styleHero): see-through cyan, scan lines running
        // up him (no projector under him: only him, his wish)
        do {
            trail(.hologram, Art.pixel, Art.BP.cyan, size: 0.05, life: 0.8, rate: 30, speed: 0.3, at: waist)
        }

        // SILHOUETTE (legendary: found in Silhouette City) - he is a black shape edged with sunset (styleHero), a long black scarf flying
        do {
            let scarf = SCNMaterial(); Art.silhouettify(scarf); scarf.isDoubleSided = true
            cloak(.shadow, Cloth(top: 0.2, bottom: 0.28, length: 1.25, cols: 5, rows: 12, material: scarf))
            trail(.shadow, Art.dot, Art.SL.rim, size: 0.04, life: 0.8, rate: 24, speed: 0.4, at: shoulders)
        }

        // FLIPSIDE (normal: found in the Upside-Down City) - a crown hanging upside down over his head, turning; two half-rings, gold and
        // night, spinning round him like a gyroscope; motes of light falling upwards behind him
        do {
            let h = onHead(.flipside, at: top + 0.22), gold = metal(0xd8a83a), neon = m(0x3ae8ff, glow: 1.8)
            let crown = SCNNode(); crown.simdEulerAngles = V3(.pi, 0, 0); h.addChildNode(crown)
            add(SCNTorus(ringRadius: 0.11, pipeRadius: 0.014), gold, to: crown, at: V3(0, 0, 0))
            for k in 0..<7 { let a = Float(k) / 7 * 6.28; add(SCNCone(topRadius: 0, bottomRadius: 0.022, height: 0.08), gold, to: crown, at: V3(cos(a) * 0.11, 0.04, sin(a) * 0.11)) }
            crown.runAction(.repeatForever(.rotateBy(x: 0, y: 6.283, z: 0, duration: 4)))
            let gyro = onBody(.flipside)
            for (k, mt) in [gold, neon].enumerated() {
                let pivot = SCNNode(); pivot.simdEulerAngles = V3(0, Float(k) * .pi, 0); gyro.addChildNode(pivot)
                let half = UIBezierPath(arcCenter: .zero, radius: 0.62, startAngle: 0, endAngle: .pi, clockwise: true); half.addArc(withCenter: .zero, radius: 0.58, startAngle: .pi, endAngle: 0, clockwise: false); half.close()
                add(SCNShape(path: half, extrusionDepth: 0.03), mt, to: pivot, at: V3(0, 0, 0))
            }
            gyro.runAction(.repeatForever(.rotateBy(x: 6.283, y: 0, z: 0, duration: 2.2)))
            trail(.flipside, Art.dot, 0xffd27a, size: 0.05, life: 1.4, rate: 30, speed: 0.2, at: heels, fall: 2.2, hue: 0.4, up: true)
        }

        // GLITCH (normal: found in Broken Game) - he breaks up as Broken Game does (styleHero), an error box hanging by his head,
        // jumping about, and squares of missing texture shed behind him
        do {
            let h = onHead(.glitch, at: top + 0.18)
            let err = Art.material(Art.brokenCut("dialog2"), lighting: .constant); err.isDoubleSided = true
            let box = add(SCNPlane(width: 0.36, height: 0.22), err, to: h, at: V3(0.22, 0, 0)); box.constraints = [SCNBillboardConstraint()]
            outfitTicks[.glitch, default: []].append { f in
                let k: Float = floor(f.t * 7), dx: Float = 0.04 * sin(k * 3.1), dy: Float = 0.03 * sin(k * 5.7), blink: Float = k * 0.37 - floor(k * 0.37)
                box.simdPosition = V3(0.22 + dx, dy, 0); box.isHidden = blink < 0.08
            }
            trail(.glitch, Art.bgMissing, 0xffffff, alpha: 1, size: 0.07, life: 0.7, rate: 22, speed: 0.4, at: waist, additive: false, spin: 0)
        }

        // STICK FIGURE - nothing of him but black lines along his bones, and his own face in the ring of the head
        do {
            let stick = SCNNode(); stick.isHidden = true; hero.root.addChildNode(stick); outfitBack[.stick, default: []].append(stick)
            let ink = Art.material(UIColor(hex: 0x111111), lighting: .constant)
            let rig = hero.anim.rig, ru = max(0.001, simd_length(hero.root.simdConvertVector(V3(0, 1, 0), to: nil)))
            let lines: [SCNNode] = (0..<10).map { _ in let c = SCNCylinder(radius: 0.032, height: 1); c.radialSegmentCount = 6; c.materials = [ink]; let n = SCNNode(geometry: c); n.castsShadow = true; stick.addChildNode(n); return n }
            let faceImg = Art.image(256, 256, opaque: false) { g, w, h in
                g.addEllipse(in: CGRect(x: 0, y: 0, width: w, height: h)); g.clip()
                if let f = Character.faceImage { let crop = w * 1.3; f.draw(in: CGRect(x: -(crop - w) / 2, y: -(crop - h) * 0.55, width: crop, height: crop)) }
                g.resetClip(); g.setStrokeColor(UIColor(hex: 0x111111).cgColor); g.setLineWidth(14); g.strokeEllipse(in: CGRect(x: 7, y: 7, width: w - 14, height: h - 14))
            }
            let fm = Art.material(faceImg, lighting: .constant); fm.isDoubleSided = true; Regalia.cutOut(fm, below: 0.3)
            let head = SCNNode(geometry: SCNPlane(width: 0.34, height: 0.34)); head.geometry?.materials = [fm]; head.constraints = [SCNBillboardConstraint()]; stick.addChildNode(head)
            func at(_ b: SCNNode, _ local: V3 = V3(0, 0, 0)) -> V3 { hero.root.simdConvertPosition(b.simdConvertPosition(local, to: nil), from: nil) }
            func bar(_ n: SCNNode, _ a: V3, _ b: V3) { let d = b - a, l = max(1e-4, simd_length(d)); n.simdPosition = (a + b) / 2; n.simdScale = V3(1 / ru, l, 1 / ru); n.simdOrientation = simd_quatf(from: V3(0, 1, 0), to: d / l) }
            outfitTicks[.stick, default: []].append { _ in
                let neck = at(rig.head), hips = at(rig.pelvis), shL = at(rig.shL), shR = at(rig.shR), elL = at(rig.elL), elR = at(rig.elR)
                let hdL = at(rig.elL, rig.elL.simdPosition * 0.95), hdR = at(rig.elR, rig.elR.simdPosition * 0.95)
                let hipL = at(rig.hipL), hipR = at(rig.hipR), knL = at(rig.knL), knR = at(rig.knR), ftL = at(rig.ftL), ftR = at(rig.ftR)
                let shoulder = (shL + shR) / 2
                bar(lines[0], neck, hips); bar(lines[1], shoulder, elL); bar(lines[2], elL, hdL); bar(lines[3], shoulder, elR); bar(lines[4], elR, hdR)
                bar(lines[5], hips, knL); bar(lines[6], knL, ftL); bar(lines[7], hips, knR); bar(lines[8], knR, ftR); bar(lines[9], (hipL + hipR) / 2, hips)
                head.simdPosition = neck + simd_normalize(neck - hips) * 0.16 / ru
            }
        }

        // AGENT (normal: found in Thermal City) - night-vision goggles of four tubes flipped down over his eyes, their lenses
        // glowing green, on a strap round his head; an earpiece and its coiled wire; a radio on his back, its whip aerial, a red light blinking
        do {
            let h = onHead(.agent, at: eyes - 0.035), black = m(0x15171a), lens = m(0x9aff6a, glow: 2.2)
            add(SCNTorus(ringRadius: 0.097, pipeRadius: 0.008), black, to: h, at: V3(0, 0.05, -0.01), scale: V3(1, 1, 1.2))
            add(SCNBox(width: 0.06, height: 0.04, length: 0.035, chamferRadius: 0.01), black, to: h, at: V3(0, 0.05, 0.122))
            for (k, x) in ([-0.072, -0.026, 0.026, 0.072] as [Float]).enumerated() {
                let out: Float = k == 0 ? 0.25 : k == 3 ? -0.25 : 0
                let tube = add(SCNCylinder(radius: 0.019, height: 0.075), black, to: h, at: V3(x, 0.012, 0.155), turn: V3(.pi / 2, out, 0))
                add(SCNCylinder(radius: 0.015, height: 0.004), lens, to: tube, at: V3(0, 0.039, 0))
            }
            add(SCNCylinder(radius: 0.016, height: 0.022), black, to: h, at: V3(0.104, -0.012, 0.0), turn: V3(0, 0, .pi / 2))
            add(SCNCylinder(radius: 0.003, height: 0.13), black, to: h, at: V3(0.1, -0.085, -0.02), turn: V3(0.25, 0, 0.1))      // its wire, down to his collar
            let back = onBack(.agent)
            add(SCNBox(width: 0.2, height: 0.24, length: 0.08, chamferRadius: 0.02), m(0x2a2e26), to: back, at: V3(0, 0, -0.04))
            add(SCNCylinder(radius: 0.005, height: 0.5), black, to: back, at: V3(0.07, 0.36, -0.05))
            let led = add(SCNSphere(radius: 0.012), m(0xff2a2a, glow: 2.6), to: back, at: V3(-0.06, 0.09, -0.085))
            outfitTicks[.agent, default: []].append { f in led.isHidden = f.t.truncatingRemainder(dividingBy: 1.2) > 0.25 }
            trail(.agent, Art.dot, 0x9aff6a, size: 0.035, life: 0.7, rate: 24, speed: 0.3, at: waist)
        }

        // COMIC HERO (normal: found in Comic Pop City) - a blue mask with blank white eyes, its ends flying from the knot, a red cape,
        // his initial on his chest in a yellow badge, and speed lines streaming off him as he runs
        do {
            let h = onHead(.comicHero, at: eyes - 0.035), blue = m(0x1a5fd8), white = m(0xffffff, glow: 0.3)
            add(SCNTorus(ringRadius: 0.1, pipeRadius: 0.017), blue, to: h, at: V3(0, 0, -0.005), scale: V3(1, 1.45, 1.22))
            for s in [-1, 1] as [Float] { add(SCNSphere(radius: 0.03), white, to: h, at: V3(s * 0.045, 0.002, 0.136), scale: V3(1.3, 0.72, 0.3)) }
            let tie = Art.material(UIColor(hex: 0x1a5fd8)); tie.isDoubleSided = true; tie.emission.contents = UIColor(hex: 0x0a2a6a)
            streamer(.comicHero, Cloth(top: 0.05, bottom: 0.07, length: 0.3, cols: 3, rows: 6, material: tie), from: h, along: [V3(-0.025, 0.01, -0.13), V3(0, 0.01, -0.135), V3(0.025, 0.01, -0.13)])
            let cape = Art.material(UIColor(hex: 0xe8202a)); cape.isDoubleSided = true; cape.emission.contents = UIColor(hex: 0x8a0e14)      // lit from inside a little: a hero's cape is red even in shadow
            cloak(.comicHero, Cloth(top: 0.34, bottom: 0.78, length: 1.1, material: cape))
            let badgeImg = Art.image(128, 128, opaque: false) { g, w, h in
                g.setFillColor(UIColor(hex: Art.CM.yellow).cgColor); g.fillEllipse(in: CGRect(x: 6, y: 6, width: w - 12, height: h - 12))
                g.setStrokeColor(UIColor(hex: Art.CM.ink).cgColor); g.setLineWidth(10); g.strokeEllipse(in: CGRect(x: 6, y: 6, width: w - 12, height: h - 12))
                Art.letter(g, "B", size: 96, at: CGPoint(x: w / 2 + 3, y: h / 2 + 4), fill: Art.CM.red, tilt: -0.08)
            }
            let chest = SCNNode(); chest.simdScale = V3(repeating: 1 / su); chest.simdPosition = V3(0, 0.27, 0.135) / su; chest.isHidden = true; spine.addChildNode(chest); outfitBack[.comicHero, default: []].append(chest)
            let bm = Art.material(badgeImg, lighting: .constant); bm.shaderModifiers = [.surface: "if (_surface.diffuse.a < 0.3) { discard_fragment(); }"]
            add(SCNPlane(width: 0.15, height: 0.15), bm, to: chest, at: V3(0, 0, 0))
            let lines = SCNParticleSystem(); lines.birthRate = 0; lines.particleLifeSpan = 0.3; lines.particleLifeSpanVariation = 0.1; lines.particleSize = 0.012; lines.particleSizeVariation = 0.005
            lines.particleVelocity = 7; lines.particleVelocityVariation = 2; lines.emittingDirection = SCNVector3(0, 0, -1); lines.spreadingAngle = 3; lines.stretchFactor = 0.18
            lines.particleColor = UIColor(white: 1, alpha: 0.9); lines.isLightingEnabled = false; lines.isLocal = false; lines.emitterShape = SCNBox(width: 0.9, height: 1.7, length: 0.2, chamferRadius: 0)
            let ln = SCNNode(); ln.simdPosition = V3(0, 0.95, -0.2); ln.addParticleSystem(lines); heroHolder.addChildNode(ln); outfitTrails[.comicHero, default: []].append((lines, 70))
            trail(.comicHero, Art.star, 0xffd21a, size: 0.07, life: 0.6, rate: 10, speed: 0.6, at: shoulders)
        }
        do {                                                                // CEO BRUCE, the hidden one (Suit.swift): a suit tailored on him in layers - the shirt is him, repainted (suitUp)
            let rig = hero.anim.rig
            /// Cloth lit as he is (so the worlds that redraw him - styleHero - redraw his suit with him); `cut`: only where its picture is not clear.
            func cloth(_ contents: Any, rough: CGFloat = 0.88, cut: Bool = false, around: Float = 1) -> SCNMaterial {
                let x = SCNMaterial(); x.lightingModel = .physicallyBased; x.diffuse.contents = contents; x.diffuse.intensity = 0.9; x.metalness.contents = 0.0; x.roughness.contents = rough
                x.diffuse.mipFilter = .linear; x.diffuse.maxAnisotropy = 4
                if cut { x.isDoubleSided = true; x.shaderModifiers = [.surface: "if (_surface.diffuse.a < 0.5) { discard_fragment(); }"] }
                if around != 1 { x.diffuse.wrapS = .repeat; x.diffuse.wrapT = .repeat; x.diffuse.contentsTransform = SCNMatrix4MakeScale(around, 1, 1) }
                return x
            }
            func piece(on joint: SCNNode) -> SCNNode { let n = SCNNode(); n.isHidden = true; joint.addChildNode(n); outfitBack[.ceo, default: []].append(n); return n }
            func wool(_ around: Float) -> SCNMaterial { cloth(Suit.stripe, around: around) }      // the jacket's cloth round a leg or an arm: as many chalk stripes as its girth takes
            let white = cloth(UIColor(hex: Suit.shirt), rough: 0.8), pin = metal(Suit.gold), horn = cloth(UIColor(hex: 0x05070d), rough: 0.45)
            func tube(_ top: CGFloat, _ bottom: CGFloat, _ height: CGFloat) -> SCNCone { let c = SCNCone(topRadius: top, bottomRadius: bottom, height: height); c.radialSegmentCount = 20; return c }
            func ball(_ r: CGFloat) -> SCNSphere { let b = SCNSphere(radius: r); b.segmentCount = 16; return b }
            // the trousers: one leg from the hip to the knee, the knee, and one from there down onto the shoe
            for hip in [rig.hipL, rig.hipR] { add(tube(0.108, 0.085, 0.43), wool(34), to: piece(on: hip), at: V3(0, -0.243, 0.003)) }
            for kn in [rig.knL, rig.knR] {
                let leg = piece(on: kn)
                add(ball(0.0855), wool(28), to: leg, at: V3(0, 0, 0.001))
                add(tube(0.085, 0.073, 0.45), wool(26), to: leg, at: V3(0, -0.222, -0.008))
            }
            // the sleeves: a padded shoulder, down to the elbow, the elbow, down to the wrist; the shirt's cuff showing, a gold link in it, three buttons
            for sh in [rig.shL, rig.shR] {
                let arm = piece(on: sh)
                add(ball(0.081), wool(26), to: arm, at: V3(0, 0.002, 0), scale: V3(1, 0.9, 1))
                add(tube(0.079, 0.061, 0.33), wool(24), to: arm, at: V3(0, -0.16, 0.002))
            }
            for (k, el) in [rig.elL, rig.elR].enumerated() {
                let arm = piece(on: el), side: Float = k == 0 ? 1 : -1
                add(ball(0.0612), wool(20), to: arm, at: V3(0, 0, 0.002))
                add(tube(0.061, 0.047, 0.25), wool(18), to: arm, at: V3(0, -0.125, 0.002))
                let cuff = SCNCylinder(radius: 0.0425, height: 0.03); cuff.radialSegmentCount = 16
                add(cuff, white, to: arm, at: V3(0, -0.258, 0.002))
                add(ball(0.0075), pin, to: arm, at: V3(side * 0.042, -0.26, 0.002))
                for b in 0..<3 { add(ball(0.0052), horn, to: arm, at: V3(side * 0.018, -0.2 - Float(b) * 0.014, -0.045)) }
            }
            // on his chest: the tie between shirt and jacket, the shirt's collar, the jacket, and what lies on the jacket
            let chest = piece(on: rig.spine)
            add(Suit.blade(), cloth(Suit.silk, rough: 0.42), to: chest, at: V3(0, 0, 0))
            add(Suit.knot(), cloth(UIColor(hex: Suit.tie), rough: 0.42), to: chest, at: V3(0, 0.607, 0.062), turn: V3(-0.5, 0, 0))
            add(SCNBox(width: 0.052, height: 0.007, length: 0.006, chamferRadius: 0.002), pin, to: chest, at: V3(0, 0.34, 0.1415))      // a gold tie bar
            add(Suit.collar(), cloth(Suit.collarPicture, rough: 0.8, cut: true), to: chest, at: V3(0, 0, 0))
            let band = SCNTube(innerRadius: 0.058, outerRadius: 0.0665, height: 0.05); band.radialSegmentCount = 20      // (the collar's band, right round his neck)
            add(band, white, to: chest, at: V3(0, 0.628, -0.02))
            add(Suit.jacket(), cloth(Suit.jacketPicture, cut: true), to: chest, at: V3(0, 0, 0))
            add(Suit.trim(), cloth(Suit.trimPicture, rough: 0.7, cut: true), to: chest, at: V3(0, 0, 0))
            trail(.ceo, Suit.card, 0xffffff, alpha: 1, size: 0.12, life: 1.6, rate: 4, speed: 0.6, spread: 120, at: waist, additive: false, fall: -0.5, spin: 220)      // his business cards, left behind him
            trail(.ceo, Art.star, Suit.gold, size: 0.06, life: 0.8, rate: 12, speed: 0.4, at: shoulders)
        }
        styleHero(wearing); suitUp(wearing == .ceo)
    }
    /// The suit on or off: every piece of him repainted as the suit, or as he was (Suit.swift). The same materials are kept - only
    /// what they show changes - so whatever a world lays over him (a silhouette, heat, a woodblock print) still lies over the suit.
    private var suitWas: [(SCNMaterial, Any?, Any?)] = [], suitHid: [SCNNode] = [], suited = false
    private func suitUp(_ on: Bool) {
        guard hero != nil, on != suited else { return }
        suited = on
        if !on { for (m, d, r) in suitWas { m.diffuse.contents = d; m.roughness.contents = r }; suitWas = []; for n in suitHid { n.isHidden = false }; suitHid = []; return }
        /// What the suit covers altogether - his short sleeves and arms, the legs of his shorts and his bare legs - is put away: left
        /// in, the wider pieces (the shorts' legs) stood out through the trousers.
        func putAway(_ joint: String, _ k: Int) {
            for name in [String(joint.dropLast()) + "L", String(joint.dropLast()) + "R"] { if let list = hero.meshes[name], list.indices.contains(k) { list[k].isHidden = true; suitHid.append(list[k]) } }
        }
        func paint(_ joint: String, _ k: Int, _ contents: Any, rough: CGFloat = 0.9) {
            for name in joint.hasSuffix("*") ? [String(joint.dropLast()) + "L", String(joint.dropLast()) + "R"] : [joint] {
                guard let list = hero.meshes[name], list.indices.contains(k), let m = list[k].geometry?.firstMaterial else { continue }
                suitWas.append((m, m.diffuse.contents, m.roughness.contents)); m.diffuse.contents = contents; m.roughness.contents = rough
            }
        }
        let navy = UIColor(hex: Suit.navy)
        paint("spine", 0, Suit.shirtPicture, rough: 0.8)                    // his T-shirt: the shirt, white where the jacket is open
        putAway("sh*", 0); putAway("sh*", 1); putAway("el*", 0)             // under the sleeves (his hands stay)
        putAway("hip*", 0); putAway("hip*", 1); putAway("kn*", 0)           // under the trousers
        paint("pelvis", 0, navy)                                            // the seat of the trousers
        paint("kn*", 1, UIColor(hex: 0x0d1018))                             // socks
        paint("ft*", 0, UIColor(hex: 0x0a0908), rough: 0.9); paint("ft*", 1, UIColor(hex: 0x050506), rough: 0.82)      // soles, and black leather (any shinier and the sky in it turns it grey)
    }

    /// Pins a cape to the tops of his shoulders as they are now (read off his bones, in his own space), and moves the cloth on a frame:
    /// pulled back by the air he runs through (or a breeze on the menu), down when he goes up.
    private func flyCape(_ c: Cloth, running: Bool) {
        let f = bodyFrame()
        var top: [V3] = []
        for i in 0..<7 { let t = Float(i) / 6, bulge = sin(Float.pi * t); top.append(f.L + f.across * (0.12 + 0.76 * t) + f.up * (0.075 + 0.03 * bulge) + f.back * (0.06 + 0.05 * bulge)) }
        c.step(top: top, dt: frameDt, wind: capeWind(running), back: (f.mid + f.back * 0.11, f.back, f.P.y - 0.3, f.mid.y + 0.2), t: clock)
    }
    /// A streamer (a headband's tails, a mane): its top row pinned to the gear it hangs from, kept off his back like a cape.
    private func flyStreamer(_ s: (cloth: Cloth, anchor: SCNNode, along: [V3]), running: Bool) {
        let f = bodyFrame(), root = hero.root
        let top = s.along.map { root.simdConvertPosition(s.anchor.simdConvertPosition($0, to: nil), from: nil) }
        s.cloth.step(top: top, dt: frameDt, wind: capeWind(running), back: (f.mid + f.back * 0.11, f.back, f.P.y - 0.3, f.mid.y + 0.2), t: clock)
    }
    /// His shoulders, the way his back faces and his pelvis, as they are now, in his own space.
    private func bodyFrame() -> (L: V3, across: V3, mid: V3, up: V3, back: V3, P: V3) {
        let rig = hero.anim.rig, root = hero.root
        func here(_ n: SCNNode) -> V3 { root.simdConvertPosition(n.simdWorldPosition, from: nil) }
        let L = here(rig.shL), R = here(rig.shR), P = here(rig.pelvis), across = R - L, mid = (L + R) / 2
        let up = simd_normalize(mid - P)
        var back = simd_normalize(simd_cross(across, up)); if back.z > 0 { back = -back }
        return (L, across, mid, up, back, P)
    }
    private func capeWind(_ running: Bool) -> V3 { running ? V3(0, -runner.vy * 0.4, -min(20, runner.speed * 0.7)) : V3(0.6, 0, -1.4) }
    /// The outfits that change him himself: the Sketch draws every part of him in pencil - paper white where he is light, hatched
    /// where he is dark, inked round his edges; 8-Bit Bruce cuts his colours down to a few and lays a grid of big pixels over him.
    private func styleHero(_ o: Outfit) {
        let style: Outfit = [.sketch, .pixelBruce, .hologram, .shadow, .glitch, .stick].contains(o) ? o : .none, broken = style == .none && !inTunnel && Theme.current.place == .broken      // Broken Game breaks him up too, unless his outfit already changes him
        let shadow = style == .none && !inTunnel && Theme.current.place == .silhouette && !UserDefaults.standard.bool(forKey: "plainHero")      // and in Silhouette City he is a black shape like everything else (`-plainHero YES`: not, for an icon)
        let plain = style == .none && !inTunnel && !UserDefaults.standard.bool(forKey: "plainHero"), uki = plain && Theme.current.place == .ukiyoe, inked = plain && Theme.current.place == .inkWash      // in the Great Wave he is printed, in the ink mountains painted
        let hot = plain && Theme.current.place == .thermal                // and in Thermal City he is the hottest thing there is
        let key = broken ? "broken" : shadow ? "silhouette" : uki ? "uki" : inked ? "ink" : hot ? "hot" : "\(style)"
        guard hero != nil, key != styledKey else { return }
        styledKey = key
        if sketchMats.isEmpty {
            var found: [SCNMaterial] = []
            hero.root.enumerateHierarchy { n, _ in for m in n.geometry?.materials ?? [] where m.lightingModel == .physicallyBased && !found.contains(m) { found.append(m) } }
            sketchMats = found
        }
        for m in sketchMats {                                               // his face and anything printed: graphite; plain cloth: hatched
            var d = m.shaderModifiers ?? [:]; d[.fragment] = style == .sketch ? (m.diffuse.contents is UIImage ? Game.sketchTexShader : Game.sketchShader) : style == .pixelBruce ? Game.pixelShader : style == .hologram ? Game.hologramShader : style == .stick ? Game.goneShader : style == .shadow || shadow ? Art.silhouetteRim : style == .glitch || broken ? Game.glitchHeroShader : uki ? Game.woodblockShader : hot ? Game.heatHeroShader : inked ? Game.inkHeroShader : nil
            m.shaderModifiers = d.isEmpty ? nil : d
        }
    }
    /// In Thermal City he is the hottest thing there is (Post's filter turns heat to colour): white where he faces the camera, cooling a
    /// little towards yellow at his edges, his bare skin hotter than his clothes.
    private static let heatHeroShader = """
    #pragma body
    float facing = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
    float3 c = _surface.diffuse.rgb;
    float skin = step(0.06, c.r - c.b) * step(c.b, c.g) * step(0.2, c.r);
    _output.color.rgb = float3(0.8 + 0.2 * pow(facing, 0.7) + 0.12 * skin);
    """
    /// In the Great Wave he is a woodblock print like everything round him: flat colours, a key line round him, the warmth of the paper.
    private static let woodblockShader = """
    #pragma body
    float3 c = floor(_output.color.rgb * 4.0 + 0.5) / 4.0;
    float facing = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
    c = mix(c, float3(0.13, 0.11, 0.09), smoothstep(0.34, 0.16, facing));
    _output.color.rgb = c * float3(1.0, 0.96, 0.87);
    """
    /// In the ink mountains he is painted in ink: the light of him the paper, the dark of him ink in washes, a darker line round him.
    private static let inkHeroShader = """
    #pragma body
    float l = dot(_output.color.rgb, float3(0.3, 0.59, 0.11));
    float t = floor(smoothstep(0.06, 0.8, l) * 5.0 + 0.5) / 5.0;
    float3 c = mix(float3(0.11, 0.11, 0.12), float3(0.95, 0.93, 0.88), t);
    float facing = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
    _output.color.rgb = mix(c, float3(0.08, 0.08, 0.09), smoothstep(0.3, 0.14, facing));
    """
    /// Hologram Bruce: see-through cyan, brighter at his edges, scan lines climbing him.
    private static let hologramShader = """
    #pragma transparent
    #pragma body
    float facing = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
    float rim = pow(1.0 - facing, 2.0);
    float lum = dot(_output.color.rgb, float3(0.3, 0.59, 0.11));
    float scan = 0.55 + 0.45 * step(0.5, fract(_surface.position.y * 36.0 - scn_frame.time * 1.5));
    float3 c = float3(0.45, 0.85, 1.0) * (0.3 + lum) * scan + float3(0.6, 0.92, 1.0) * rim * 0.9;
    float a = 0.42 + 0.5 * rim;
    _output.color = float4(c * a, a);
    """
    /// The Stick Figure: his body is not drawn at all (the lines and his face are drawn instead).
    private static let goneShader = """
    #pragma body
    discard_fragment();
    """
    private static let pixelShader = """
    #pragma body
    float3 c = floor(_output.color.rgb * 5.0 + 0.5) / 5.0;
    float3 sp = _surface.position * 15.0;
    float2 g = fract(sp.xy);
    c *= 1.0 - step(0.84, max(g.x, g.y)) * 0.32;
    _output.color.rgb = c;
    """
    private static let sketchTexShader = """
    #pragma body
    float rim = 1.0 - abs(dot(normalize(_surface.normal), normalize(_surface.view)));
    float g = sqrt(clamp(dot(_surface.diffuse.rgb, float3(0.299, 0.587, 0.114)), 0.0, 1.0));
    float k = smoothstep(0.2, 0.6, g);
    float3 sp = _surface.position * 34.0;
    float h1 = step(0.75, fract(sp.x + sp.y));
    float3 c = mix(float3(0.1, 0.1, 0.11), float3(0.96, 0.955, 0.94), k);
    c = mix(c, float3(0.08, 0.08, 0.09), max(smoothstep(0.66, 0.84, rim), h1 * step(k, 0.55) * 0.55));
    _output.color.rgb = c;
    """
    private static let sketchShader = """
    #pragma body
    float3 nn = normalize(_surface.normal);
    float rim = 1.0 - abs(dot(nn, normalize(_surface.view)));
    float tone = clamp(dot(_surface.diffuse.rgb, float3(0.299, 0.587, 0.114)) * 1.7, 0.0, 1.0);
    float3 sp = _surface.position * 34.0;
    float h1 = step(0.72, fract(sp.x + sp.y));
    float h2 = step(0.72, fract(sp.x - sp.y));
    float ink = max(smoothstep(0.62, 0.8, rim), max(h1 * step(tone, 0.72), h2 * step(tone, 0.42)));
    ink = max(ink, step(tone, 0.14) * 0.9);
    _output.color.rgb = mix(float3(0.96, 0.955, 0.94), float3(0.08, 0.08, 0.09), ink);
    """
    /// The Dragon coiling round him: each piece of its body follows the head along a rising, turning spiral; the pearl ahead of it.
    private func coilDragon() {
        let n = dragonSegs.count
        func at(_ u: Float) -> V3 { V3(cos(u) * 0.82, 0.55 * sin(u * 0.62) + 0.05, sin(u) * 0.82) }      // a ring round him that rises and falls as it goes
        let head = clock * 2.2
        for (i, s) in dragonSegs.enumerated() {
            let u = head - Float(i) * 0.16
            s.simdPosition = at(u)
            if let p = s.parent { s.simdLook(at: p.simdConvertPosition(at(u + 0.1), to: nil), up: V3(0, 1, 0), localFront: V3(0, 0, 1)) }      // facing along its path (the target is in the world's space)
        }
        _ = n
        dragonPearl?.simdPosition = at(head + 0.75) + V3(0, 0.05 * sin(clock * 6), 0)
    }

    /// Puts on an outfit he has (0 takes it off).
    func wear(_ i: Int) {
        guard Shop.ownsOutfit(i), let o = Outfit(rawValue: i) else { return }
        capes[o]?.forget(); for st in streamers[o] ?? [] { st.cloth.forget() }
        Shop.outfit = i; wearing = o; state.outfit = i; Sound.shared.play(i == 0 ? .tap : .power)
        if i != 0 || talking { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [self] in if talking { react(Talk.look, quiet: true) } else { say("How do I look?", .cheer) } } }      // (seen once the shop is shut; in the play with him, his own clothes get the question too)
    }
    /// A power-up made a level better (Upgrades.swift).
    @discardableResult func buyUpgrade(_ i: Int) -> Bool {
        guard let p = Power(rawValue: i), let price = Upgrades.price(p) else { return false }
        if Upgrades.freeLeft > 0 { Upgrades.freeLeft -= 1 } else if !Shop.pay(price) { return false }      // the welcome week's free ones first
        Upgrades.set(p, Upgrades.level(p) + 1); Haptics.tap(.medium)
        refreshShop(); return true
    }
    @discardableResult func buyOutfit(_ i: Int) -> Bool {
        guard let o = Outfit(rawValue: i), !Shop.ownsOutfit(i), o.gift == nil, !o.secret, o.onPick || (o.needs.map({ Shop.ownsCity($0.rawValue) }) ?? true) else { return false }      // its world first (a pick takes it anyway)
        if o.legendaryPick { Shop.freeLegendaryPicks -= 1 }                 // a legendary set on the welcome week's legendary pick
        else if o.freePick { Shop.freeOutfitPicks -= 1 }                    // a normal set on its outfit pick
        else { guard o.price > 0, Shop.pay(o.price) else { return false } }
        var s = Shop.outfits; s.insert(i); Shop.outfits = s
        refreshShop(); wear(i); return true
    }

    private func updateGear(riding: Bool) {
        let o = wearing
        for (k, n) in outfitHead { n.isHidden = k != o }
        for (k, list) in outfitBack { for n in list { n.isHidden = k != o } }
        let running = phase == .playing && !fell, trailK: CGFloat = (running ? 0.4 : phase == .menu || phase == .intro ? 0.12 : 0) * (heat >= 2 ? 0.5 : 1)      // trails are lighter than first built, and lighter still when the phone is hot
        for (k, list) in outfitTrails { for (ps, rate) in list { ps.birthRate = k == o ? rate * trailK : 0 } }
        let lean = running ? min(1.15, 0.3 + runner.speed * 0.026) : 0.12
        _ = lean
        for (k, c) in capes { c.node.isHidden = k != o }
        if let c = capes[o] { flyCape(c, running: running) }
        for (k, list) in streamers { for st in list { st.cloth.node.isHidden = k != o } }
        for st in streamers[o] ?? [] { flyStreamer(st, running: running) }
        if let ticks = outfitTicks[o] {
            let g = GearFrame(menu: phase == .menu, running: running, grounded: !running || runner.grounded, speed: runner.speed, vy: running ? runner.vy : 0, t: clock, dt: frameDt)
            for f in ticks { f(g) }
        }
        if o == .dragon { coilDragon() }
        if o == .thunder {                                                  // lightning, now and then (Reduce Flashing: one bolt at a time, slowly, and no flash of the cloud)
            if Calm.on { for (i, b) in bolts.enumerated() { b.isHidden = Int(clock * 0.8) % max(1, bolts.count) != i }; stormMat?.emission.intensity = 0.3 }
            else { var any = false; for b in bolts { b.isHidden = Float.random(in: 0...1) > 0.06; any = any || !b.isHidden }; stormMat?.emission.intensity = any ? 1.4 : 0.05 }
        }
        if o == .hacker, let rm = codeRainMat { let t = SCNMatrix4Mult(SCNMatrix4MakeScale(3, 1.2, 1), SCNMatrix4MakeTranslation(0, -clock * 0.6, 0)); rm.diffuse.contentsTransform = t; rm.emission.contentsTransform = t }
        camera.exposureOffset = inRealm == .heaven ? -0.6 : Theme.current.place == .glass ? -0.25 : 0      // Heaven is toned down: bright, not blinding (and Glass World a little: all that glass)
        if o != .none { halo.isHidden = true; horns.isHidden = true; crown.isHidden = true }      // his outfit's own headpiece wins over a realm's
        else { halo.isHidden = inRealm != .heaven; horns.isHidden = inRealm != .hell; crown.isHidden = inRealm != .bruce }
        let playing = phase == .playing, flying = playing && runner.flying, magnet = playing && runner.has(.magnet)
        jetpack.isHidden = !flying; jetFire.birthRate = !flying ? 0 : runner.gliding ? 70 : 280
        let dashing = playing && runner.handsome
        shades.isHidden = !(dashing || Game.showShades || inRealm == .bruce || wearing == .king || wearing == .hacker); glam.birthRate = dashing ? 110 : (playing && runner.has(.gold) ? 40 : 0)
        let paper = !inTunnel && (Theme.current.place == .ukiyoe || Theme.current.place == .inkWash)      // paper does not glow: bloom there only laid a haze over the print
        camera.bloomIntensity = heat >= 2 || paper ? 0 : dashing ? 0.9 : inRealm == .heaven ? 0.12 : 0.5      // Heaven is bright enough without it; none when the phone is hot
        if fightStage == 0 { board.isHidden = !riding || lastRunOn }       // (no bodyguard's bubble in the Last Run's run: nothing can hurt him there anyway; in its fight, the shield skill shows it)
        if riding { board.simdScale = V3(repeating: megaS * (1 + 0.04 * sin(clock * 6))); board.simdEulerAngles = V3(0, clock * 1.5, 0) }
        jetpack.simdPosition.y = hero.height * 1.16 * megaS
        let big = playing && runner.has(.mega); megaS += ((big ? 1.8 : 1) - megaS) * 0.1; hero.root.simdScale = V3(repeating: megaS)     // Mega Bruce is bigger
        aura.isHidden = !magnet
        if magnet { aura.simdEulerAngles = V3(0.35 * sin(clock * 2.3), clock * 4, 0.35 * cos(clock * 1.9)); aura.simdScale = V3(repeating: 1 + 0.1 * sin(clock * 9)) }
        let grace = playing && runner.graceT > 0 && !lastRunOn && (inRealm == nil || inRealm == .tunnel)
        heroHolder.isHidden = grace && sin(clock * 34) > 0.45 && !Calm.on; heroHolder.opacity = grace && Calm.on ? 0.55 : 1      // (Reduce Flashing: see-through, not blinking)      // he flickers while nothing can touch him (not all through the Last Run)
        #if DEBUG
        if IconStudio.index != nil { heroHolder.isHidden = Game.studioHideHero }      // the icon studio says whether he is in the shot
        #endif
        if phase != .intro { introSet.isHidden = true; introDrone.isHidden = true }
        if !playing { coinSpark.birthRate = 0; coinSparkT = 0 }             // or a coin picked up just before quitting would leave him sparkling on the menu for ever
    }

    private var shownLogoWave = false
    static let logTricks = UserDefaults.standard.bool(forKey: "autopilot")
    static let testNight = UserDefaults.standard.bool(forKey: "night")      // `-night YES` (testing): each city's far-into-the-run look from the first step
    static let showShades = UserDefaults.standard.bool(forKey: "shades")      // `-shades YES`: wear the sunglasses on the menu, to check the fit
    static let shadesZ: Float = 0.105                                         // how far in front of the middle of his head his eyes are

    private func follow(pos: V3, look: V3, rate: Float, _ dt: Float) {
        let k = 1 - exp(-rate * dt)
        camPos += (pos - camPos) * k; camLook += (look - camLook) * k
    }

    /// Opening: a rooftop chase, cut like a film trailer. A security drone is after him: he sprints at the camera, slides under a pipe,
    /// vaults a crate (the drone does not make it), and leaps - the picture freezes in mid-air on his name card - then he flips
    /// out of it and lands as the title slams in.
    /// Before the chase, a prologue: the camera comes in high over the city towards its landmarks, the trailer's three lines slam in,
    /// and it dives down onto him standing at the far end of the roof - landing exactly where the chase's first shot begins.
    /// First of all, the cold open: his portrait in black and white and his own words, then the law: bars, GUILTY, sirens, and a jailbreak.
    /// (A little shorter since 2026-10-21, his wish: the cold open played a touch faster, the flight, the freeze and the bow cut down.)
    static let coldPace: Float = 1.15                                       // the cold open's own clock, against the real one (QuoteCard runs on it too)
    static let coldOpen: Float = 4.7 / coldPace, flight: Float = 2.5
    static let prologue: Float = coldOpen + flight
    static let titleAt: Float = titleT + prologue, titleCue = 7
    private static let freezeAt: Float = 4.3, freezeFor: Float = 0.95, titleT: Float = 4.77 + freezeFor
    private var preStep = 0
    private func intro(_ anim: inout AnimInput) {
        let h = hero.height, lane: Float = -2.2
        if phaseT < Game.prologue {
            let c = Game.coldOpen, p = max(0, phaseT - c), start = V3(lane, 0, -43), k = 1 / Game.coldPace
            let cues: [(Float, () -> Void)] = [
                (0, { [self] in
                    var hold = -1.0
                    #if DEBUG
                    if Game.introHold > 0 && Game.introHold < c { hold = Double(Game.introHold) }
                    #endif
                    ui { $0.quote = true; $0.quoteHold = hold } }),
                (0.3 * k, { Sound.shared.play(.whoosh, volume: 0.35) }),
                (2.55 * k, { Sound.shared.play(.tap, volume: 0.7) }),                                                  // his signature
                (2.95 * k, { Sound.shared.play(.crash, volume: 0.7); Sound.shared.play(.impact); Haptics.tap(.heavy) }),  // the bars come down
                (3.45 * k, { Sound.shared.play(.impact, volume: 0.9); Haptics.tap(.medium) }),                         // GUILTY
                (4.0 * k, { Sound.shared.play(.warp, volume: 0.8); Sound.shared.play(.power, volume: 0.6); Haptics.win() }),  // and he is out
                (c - 0.06, { [self] in ui { $0.quote = false; $0.flash += 1 } }),
                (c + 0.05, { [self] in Sound.shared.play(.whoosh, volume: 0.7); introSet.isHidden = false; caption(String(format: T("WANTED IN %d WORLDS."), Theme.picks.count)) }),
                (c + 0.8, { [self] in Sound.shared.play(.impact, volume: 0.45); caption(T("CRIME: BEING TOO HANDSOME.")) }),
                (c + 1.55, { [self] in Sound.shared.play(.impact, volume: 0.8); Haptics.tap(.light); caption(T("CATCH HIM IF YOU CAN.")) }),
                (Game.prologue - 0.12, { [self] in Sound.shared.play(.whoosh, volume: 0.9); caption(nil) }),
            ]
            while preStep < cues.count, phaseT >= cues[preStep].0 { cues[preStep].1(); preStep += 1 }
            Sound.shared.setMusic(volume: phaseT < c ? 0.03 : 0.06 + 0.05 * p / Game.flight, rate: 1)
            introX = lane; introZ = -43; introLift = 0; introSlow = 1; introFrozen = false; introDof = false; introDrone.isHidden = true
            trail.birthRate = 0; speedLines.birthRate = p > Game.flight * 0.7 ? 120 : 0
            anim.move = p < Game.flight - 0.8 ? .idle : .ready              // he waits at the edge, then drops into a crouch as the camera arrives
            // the flight: high over the city looking at its skyline, then down in one long dive to the spot the chase starts from
            let a = smooth(0, 1, p / Game.flight), b = smooth(0.35, 1, p / Game.flight)
            let high = V3(9, 30, -110), mid = V3(2, 8, -62), end = V3(lane - 0.7, 1.9, start.z - 3.4)      // ends at his shoulder, then the chase cuts in
            func along(_ u: V3, _ v: V3, _ k: Float) -> V3 { u + (v - u) * k }
            camPos = a < 0.5 ? along(high, mid, smooth(0, 1, a * 2)) : along(mid, end, smooth(0, 1, (a - 0.5) * 2))
            camLook = along(V3(0, 16, 80), V3(lane + 0.4, 1.3, start.z + 9), b)
            fov = 64 - 8 * b
            return
        }
        let t = phaseT - Game.prologue
        let frozen = t >= Game.freezeAt && t < Game.freezeAt + Game.freezeFor
        let tau = t < Game.freezeAt ? t : frozen ? Game.freezeAt : t - Game.freezeFor      // the action's own clock: it stands still for the freeze-frame
        let z = min(0, -43 + 9 * tau)
        Sound.shared.setMusic(volume: t >= Game.titleT ? 0.22 : frozen ? 0 : 0.1, rate: 1)
        let cues: [(Float, () -> Void)] = [
            (0.0, { [self] in Sound.shared.play(.whoosh, volume: 0.8); introSet.isHidden = false; introDrone.isHidden = false; caption(nil) }),
            (1.12, { Sound.shared.play(.slide) }),
            (2.36, { Sound.shared.play(.mantle); Sound.shared.play(.jump, volume: 0.6) }),
            (3.167, { [self] in                                             // the drone meets the crate
                Sound.shared.play(.crash, volume: 0.55); shake = 0.45; introDrone.isHidden = true
                burst(at: V3(lane, 0.9, -20), color: UIColor(hex: 0xff8a2a, alpha: 0.9), count: 46, speed: 6, size: 0.24, up: false) }),
            (3.94, { [self] in Sound.shared.play(.jump); ring(at: V3(lane, 0.05, -7.5), color: 0x7df9ff) }),
            (Game.freezeAt, { [self] in Sound.shared.play(.freeze); Haptics.tap(.medium); sat = 0.25; ui { $0.card = true; $0.flash += 1 } }),
            (Game.freezeAt + Game.freezeFor, { [self] in Sound.shared.play(.flip); sat = 1; ui { $0.card = false } }),
            (Game.titleT, { [self] in                                      // cue 7: he lands and the title lands with him (a skip jumps straight here)
                Sound.shared.play(.land); Sound.shared.play(.impact); Haptics.tap(.heavy); shake = 0.8; shownLogoWave = true; hero.anim.land(26)
                sat = 1; introSet.isHidden = true; introDrone.isHidden = true
                ring(at: V3(0, 0.05, 0), color: 0xffc61a); ring(at: V3(0, 0.05, 0), color: 0xffffff, to: 4, time: 0.4)
                burst(at: V3(0, 0.1, 0), color: UIColor(white: 0.95, alpha: 0.6), count: 44, speed: 4.5, size: 0.34, up: true)
                for i in 0..<6 { firework(after: 0.15 + Double(i) * 0.24) }
                ui { $0.card = false; $0.logo = true; $0.flash += 1 } }),
        ]
        while introStep < cues.count, t >= cues[introStep].0 { cues[introStep].1(); introStep += 1 }
        introLift = 0; introDof = false; introX = lane; introZ = z; introSlow = frozen ? 0 : 1; introFrozen = frozen; trail.birthRate = 0; speedLines.birthRate = 0
        introDrone.simdPosition = V3(lane + 0.5 * sin(t * 5), lerp(2.5, 0.75, smooth(1.9, 2.9, tau)) + 0.08 * sin(t * 9), z - 5.5)      // on his tail, dropping lower as it closes in
        introDrone.simdEulerAngles = V3(0.2, 0, 0.15 * sin(t * 5))
        func run() {
            anim.move = .run; anim.phase = tau * 15; anim.k = 1
            let k = Int(tau * 6.2); if k != lastStep { lastStep = k; Sound.shared.play(.step, volume: 0.5) }
        }
        if t >= Game.titleT {                                               // down on one knee, then up with both arms as the fireworks go
            introX = 0; introZ = 0
            let v = t - Game.titleT
            anim.move = v < 0.5 ? .ready : v < 1.7 ? .cheer : .idle
            follow(pos: V3(-1.0, h * 0.74, 6.1), look: V3(0, h * 0.58, 0), rate: 3.2, 1 / 60)
            fov += (50 - fov) * 0.05
            if t > Game.titleT + 1.5 { go(.menu); phaseT = 0 }
        } else if tau < 1.05 {                                              // sprinting straight at the camera, the drone over his shoulder
            camPos = V3(lane + 1.0, 0.45, z + 4.6); camLook = V3(lane, 1.05, z); fov = 56
            run()
        } else if tau < 1.95 {                                              // under the pipe, seen low from the side
            camPos = V3(0.2, 0.35, -26.6); camLook = V3(lane, 0.6, z + 0.6); fov = 56
            if tau > 1.12 && tau < 1.72 { anim.move = .slide } else { run() }
        } else if tau < 3.25 {                                              // over the crate - and the drone straight into it
            camPos = V3(-0.3, 1.5, -15.5); camLook = V3(lane, 1.35, min(z, -18.6)); fov = 70     // just behind his photos, which stand at -14.8
            let u = (tau - 2.36) / 0.48
            if u > 0 && u < 1 { introLift = 1.3 * 4 * u * (1 - u); anim.move = .vault } else { run() }
        } else if tau < 3.94 {                                              // from behind, the edge of the roof coming up
            camPos = V3(lane - 0.75, 2.7, z - 5.4); camLook = V3(lane * 0.5, 1.5, z + 12); fov = 72; speedLines.birthRate = 160      // kept to the left of the photo stands
            run()
        } else {                                                            // the leap: up, the freeze on his name, then a flip out of it and down
            let u = (tau - 3.94) / 0.83, hang = frozen ? (t - Game.freezeAt) / Game.freezeFor : (tau > Game.freezeAt ? 1 : 0)
            introLift = 3.0 * 4 * u * (1 - u); introX = lerp(lane, 0, smooth(0, 1, u))
            camPos = V3(introX + 1.6 - 0.7 * hang, max(0.5, introLift - 0.5 + 0.3 * hang), z + 3.3 - 0.5 * hang); camLook = V3(introX, 0.95 + introLift, z); fov = lerp(54, 47, hang)
            if tau <= Game.freezeAt { anim.move = .air; anim.vy = 3 }
            else { let f = (tau - Game.freezeAt) / (4.77 - Game.freezeAt); anim.move = .flip; anim.spin = min(0.999, f); anim.twist = smooth(0, 1, f) }
        }
    }
    private func caption(_ text: String?) { ui { $0.caption = text } }

    /// Everything far away: the skyline ring, clouds, moon, searchlights and his blimp. It all rides with the camera and is drawn
    /// before the real scene without touching depth, so it always sits behind the city and the fog never swallows it.
    private func buildFarScenery() {
        func far(_ m: SCNMaterial, lit: Bool = false) { if !lit { m.lightingModel = .constant }; m.writesToDepthBuffer = false; m.readsFromDepthBuffer = false }
        func onSky(_ az: Float, _ el: Float, _ r: Float) -> V3 { V3(sin(az) * cos(el), sin(el), cos(az) * cos(el)) * r }

        let ring = SCNCylinder(radius: 34, height: 9.5); ring.radialSegmentCount = 48
        skylineMat.diffuse.contents = Art.skyline(lit: false); skylineMat.emission.contents = Art.skyline(lit: true); far(skylineMat); skylineMat.cullMode = .front
        let none = SCNMaterial(); none.transparency = 0; far(none)
        ring.materials = [skylineMat, none, none]; skylineRing = ring
        let ringNode = SCNNode(geometry: ring); ringNode.simdPosition = V3(0, 3.7, 0); ringNode.renderingOrder = -96; ringNode.castsShadow = false
        backdrop.addChildNode(ringNode)

        cloudMat.diffuse.contents = Art.cloud; far(cloudMat); cloudMat.isDoubleSided = true
        for i in 0..<11 {
            let w = rnd(14, 26), p = SCNPlane(width: CGFloat(w), height: CGFloat(w * 0.45)); p.materials = [cloudMat]
            let n = SCNNode(geometry: p); n.simdPosition = onSky(Float(i) * 0.571 + rnd(-0.2, 0.2), rnd(0.22, 0.75), 36)
            n.constraints = [SCNBillboardConstraint()]; n.renderingOrder = -97; n.castsShadow = false; n.opacity = CGFloat(rnd(0.55, 0.95))
            clouds.addChildNode(n)
        }
        backdrop.addChildNode(clouds)

        let mp = SCNPlane(width: 7, height: 7), mm = Art.material(Art.moon, lighting: .constant, emission: Art.moon, glow: 0.6); far(mm)
        mp.materials = [mm]; moon.geometry = mp; moon.simdPosition = onSky(-0.55, 0.62, 37); moon.constraints = [SCNBillboardConstraint()]; moon.renderingOrder = -98; moon.castsShadow = false
        backdrop.addChildNode(moon)

        for az in beamAz {                                                  // searchlights sweeping the night sky
            let p = SCNPlane(width: 1.5, height: 26), m = Art.material(Art.beam, lighting: .constant); far(m); m.blendMode = .add; m.isDoubleSided = true
            p.materials = [m]
            let beam = SCNNode(geometry: p); beam.simdPosition = V3(0, 13, 0); beam.castsShadow = false; beam.renderingOrder = -95
            let pivot = SCNNode(); pivot.simdPosition = V3(sin(az) * 33, -1, cos(az) * 33); pivot.simdEulerAngles = V3(0, az + .pi, 0)
            pivot.addChildNode(beam); beams.addChildNode(pivot)
        }
        backdrop.addChildNode(beams)

        // the blimp: his own airship doing laps of the city, slogan on the side
        func part(_ g: SCNGeometry, _ hex: UInt32, at p: V3, order: Int) -> SCNNode {
            let m = Art.material(UIColor(hex: hex)); far(m, lit: true); g.materials = [m]
            let n = SCNNode(geometry: g); n.simdPosition = p; n.renderingOrder = order; n.castsShadow = false; blimp.addChildNode(n); return n
        }
        for (g, p) in [(SCNBox(width: 0.1, height: 1.5, length: 1.1, chamferRadius: 0), V3(0, 0, 2.3)), (SCNBox(width: 1.5, height: 0.1, length: 1.1, chamferRadius: 0), V3(0, 0, 2.3))] { _ = part(g, 0xff8a2a, at: p, order: -95) }
        let hull = SCNCapsule(capRadius: 1.0, height: 5.4); hull.radialSegmentCount = 24
        part(hull, 0xf1ece2, at: V3(0, 0, 0), order: -94).simdEulerAngles = V3(.pi / 2, 0, 0)
        _ = part(SCNBox(width: 0.55, height: 0.4, length: 1.3, chamferRadius: 0.1), 0x2a2f42, at: V3(0, -1.12, -0.2), order: -93)
        let sign = SCNPlane(width: 3.3, height: 1.03), sm = Art.sign("BRUCE RUN", color: 0xff8a2a); let signMat = Art.material(sm, lighting: .constant, emission: sm, glow: 0.9); far(signMat); signMat.isDoubleSided = true
        sign.materials = [signMat]
        let sn = SCNNode(geometry: sign); sn.simdPosition = V3(-1.03, 0, 0); sn.simdEulerAngles = V3(0, -.pi / 2, 0); sn.renderingOrder = -93; sn.castsShadow = false; blimp.addChildNode(sn)
        backdrop.addChildNode(blimp)
    }

    private func beginRun() {
        Dice.seed(nil); beginMode()
        if !sameRun, practice == nil, let own = Game.ownCity(insteadOf: homeTheme) {      // THIS WEEK's city, and its week has ended since he picked it
            homeTheme = own; UserDefaults.standard.set(own, forKey: "theme"); ui { $0.theme = own }
        }
        runBestMult = 1; runCounts = [:]; Records.saw(.cities, Theme.index)
        fastRun = fastNext || Game.fastTest; fastNext = false
        lastRunOn = Theme.all[homeTheme].place == .lastRun && LastRun.unlocked      // a run in its world is the Last Run
        if lastRunOn { fastRun = false; beginLastRun() }
        World.lastRun = lastRunOn; World.fast = fastRun; ui { [fast = fastRun] in $0.fastRun = fast }
        runTime = 0; switchAt = 0; lastSwitch = -3; lastAuto = -1; switchTo = nil; switchSwapAt = .infinity; switchSince = 0; lastHead = ""; lastChips = []; lastDanger = false; flyK = 0; trailHex = nil; overYaw = 0; lastLetters = -1; lastHandsome = -2; path = []
        setRealm(nil)
        backHome()
        world.tutorial = runs < 3 && !lastRunOn && !sameRun && practice == nil      // (SAME RUN: the same course for everyone; practice: the run he asked for)                           // after three runs the course is random from the very first roof
        runDoors = 0; runPowers = 0; cityFrom = 0; dailyWords = 0; weekCoinsFrom = 0; weekCoins = 0; weekMetres = 0
        runWeek = Weekly.week; ui { [w = Weekly.city(of: runWeek)] in $0.weekCity = w }
        bestAtStart = Float(Records.value(.bestRun)); world.bestMark = bestAtStart > 60 ? bestAtStart : nil; passedBest = false      // a flag where his best run ended (set before the first roofs are laid)
        world.reset(); runner.reset(); hero.setFace(nil); resetWorlds()
        heroHolder.isHidden = false; fell = false; lastMetres = -1; lastDoorIn = -2
        #if DEBUG
        if let w = Game.testWord { runner.skip(toWord: w); world.setWord(runner.word, holding: 0) }
        if UserDefaults.standard.string(forKey: "realm") != nil { runner.spellAll() }
        #endif
        heroHolder.simdPosition = V3(0, 0, 0)
        camY = 0; shownLogoWave = false
        trail.birthRate = 0; speedLines.birthRate = 0; sparks.birthRate = 0
        if !practiceRun { runs += 1; UserDefaults.standard.set(runs, forKey: "runs") }      // (practice counts for nothing)
        tipShown = nil; tipAt = -99; tipSlowT = 0; untaught = Set(Stunt.allCases.filter { $0.needsTip })
        readyDrop(); itemPending = false
        if lastRunOn || practiceRun { dropNext = .infinity }      // (nor in practice: nothing to win)                            // (nothing drops in the Last Run: it is all his already)
        shown = (-1, -1, 0, -1, false, nil)
        applyTimeOfDay(0)
        ui { $0.logo = false; $0.newBest = false; $0.popups = []; $0.hint = nil; $0.moveTip = nil; $0.score = 0; $0.orbs = 0; $0.mult = 1; $0.flow = 0; $0.rush = false; $0.letters = 0; $0.powers = []; $0.danger = false; $0.handsome = false; $0.looks = Runner.maxLooks
             $0.metres = 0; $0.doorIn = -1; $0.ticker.headline = "0"; $0.ticker.metres = 0; $0.ticker.orbs = 0; $0.ticker.kmh = 0 }
        go(.starting)
    }

    private func toMenu() {
        if lastRunOn { endLastRun() }                                       // (from the end of the world, or the pause menu)
        World.fast = false
        let ran = runner.distance                                            // what he thinks of the run, said once he is back on the menu
        afterRunLine = ran < 1 ? nil : state.newBest ? ("New record! Did you see that?", .cheer) : ran < 300 ? ("Again! One more!", .shrug) : state.shortBy > 0 && state.shortBy < 25 ? ("So close! Try again?", .why) : nil
        Dice.seed(nil)
        if let h = modeHome { homeTheme = h; modeHome = nil }               // (after a SAME RUN or a practice: his own city again)
        Dice.course = nil; World.far = Game.farBase; Records.off = false
        lock.lock(); sameRun = false; practice = nil; practiceRun = false; lock.unlock()      // (with the lock: the frame loop reads them)
        ui { $0.sameRun = false; $0.practiceRun = false; $0.chain = 0 }
        setRealm(nil)
        backHome()
        world.reset(); runner.reset(); camY = 0; overYaw = 0; hero.setFace(nil)
        heroHolder.isHidden = false; fell = false
        trail.birthRate = 0; speedLines.birthRate = 0; sparks.birthRate = 0
        hero.anim.snap(to: .idle)
        applyTimeOfDay(0)
        camPos = V3(-3.5, 2.2, 6.5)
        let text = bestText()
        ui { $0.logo = true; $0.paused = false; $0.bestText = text }
        greeted = afterRunLine == nil; dancing = false; menuAct = nil
        paused = false
        go(.menu)
        DispatchQueue.main.async { [weak self] in self?.leaveLentCity(); self?.askAsUnlocked() }   // the welcome week and his name, once the runs have opened them
    }

    /// A run that went through doors ended in another city: the next one starts back in the city he picked.
    private func backHome() {
        lock.lock()
        let keep = Theme.index == homeTheme && nextScenery.map { Theme.partner(homeTheme) == $0.0 } == true      // the other half of his city, made ready on the menu: kept for the switch
        if !keep { nextScenery = nil; nextMarks = nil; nextSkyline = nil; warmingFor = nil; preparedFor = nil }
        lock.unlock()
        warmFor = nil; if !keep { warmed = []; Art.letGoAhead(keeping: Game.pairTags) }
        if Theme.index != homeTheme { Theme.index = homeTheme; applyTheme(); Art.forget(allBut: Game.cityPair) }
    }

    /// Through a city door (his choice: it stands in one lane only): behind a flash of light the whole world becomes the city on the other side.
    /// The stretch of the run in the city he is leaving (or ending the run in), counted for THIS WEEK if that city is the week's.
    private func weeklyLeg() {
        if Theme.city(Theme.index) == Weekly.city(of: runWeek) { weekCoins += runner.orbs - weekCoinsFrom; if !fastRun { weekMetres += Int(runner.distance - cityFrom) } }
        weekCoinsFrom = runner.orbs
    }
    private func enterCity(_ d: World.Door) {
        weeklyLeg()
        if !fastRun { let m = Int(runner.distance - cityFrom); daily(.cityRun, m, place: Theme.current.place); daily(.cityDay, m, place: Theme.current.place) }; cityFrom = runner.distance      // the city he is leaving, for today's challenge      // the city he is leaving, for today's challenge
        var mark = CFAbsoluteTimeGetCurrent(), laps: [String] = []
        func lap(_ s: String) { let n = CFAbsoluteTimeGetCurrent(); laps.append(String(format: "%@ %.0f", s, (n - mark) * 1000)); mark = n }
        world.enter(d); lap("enter")
        Theme.index = d.theme; applyTheme(staged: !UserDefaults.standard.bool(forKey: "noStage")); lap("theme")
        Records.saw(.cities, d.theme)
        Records.add(.doors); runDoors += 1; daily(.doors, runDoors)
        switchSince = runTime; switchTo = nil                               // a new city: its own while before it changes by itself
        let now = CFAbsoluteTimeGetCurrent(); frozenFrom = now; frozenUntil = now + 2.5; runner.shield(0.6)      // behind the door's light the run holds still until the city is set up and drawing smoothly (doorSettle)
        doorSettle = 0; doorSince = now; ui { $0.doorCover = true }
        if UserDefaults.standard.bool(forKey: "noStage") { Art.letGoAhead(keeping: Game.pairTags); Art.forget(allBut: Game.cityPair) }
        let t = Theme.current, p = runner.pos
        Sound.shared.play(.warp, volume: 0.6); Sound.shared.play(.power, volume: 0.7); Haptics.win(); ui { $0.flash += 1 }; lap("sound")
        popup(t.icon + " " + T(t.name), -1)
        ring(at: V3(p.x, p.y + 0.05, p.z + 1), color: 0xffd23f, to: 6)
        burst(at: p + V3(0, 1.2, 1), color: UIColor(hex: 0xffe27a, alpha: 0.9), count: 36, speed: 6, size: 0.14, up: false); lap("fx")
        NSLog("BR door to %@ at %dm (%@)", t.name, Int(runner.distance), laps.joined(separator: ", "))
    }

    private func play(dt: Float, _ anim: inout AnimInput) {
        if fightStage > 0 { fightFrame(dt, &anim); return }                 // the Last Run's fight: he stands and fights instead
        #if DEBUG
        if Game.autopilot { autopilot() }
        #endif
        let steps = max(1, Int((runner.speed * dt / 0.9).rounded(.up)))      // in steps of under a metre, so that at Fast Mode's speeds nothing is run clean through between two frames
        for _ in 0..<steps where !runner.dead { runner.update(dt: dt / Float(steps), world: world) }
        world.realmsOpen = runner.wordsDone >= Glory.all.count              // all three words spelt: his own world can turn up (Heaven and Hell ask only for 4000 m)
        let p = runner.pos
        if runner.grounded && !runner.grinding { lastSafe = p }
        for q in world.poofs { burst(at: q, color: UIColor(hex: 0xffc21a, alpha: 0.9), count: 18, speed: 3, size: 0.2, up: false) }      // gold where Golden Touch turned something to coins
        world.poofs = []             // where he is put back to weep if he goes over the edge
        for e in runner.events { handle(e) }
        runner.events.removeAll(keepingCapacity: true)
        if onBeat { onBeat = false; runner.award("ON BEAT", 30, flow: 0.5) }

        anim.move = runner.move; anim.phase = runner.phase; anim.k = smooth(6, 15, runner.speed); anim.vy = runner.vy; anim.lean = runner.lean
        anim.spin = runner.rollT >= 0 ? runner.rollT : runner.spin; anim.spinDir = runner.rollT >= 0 ? 1 : runner.spinDir
        anim.twist = runner.twist >= 0 ? smooth(0, 1, runner.twist) * runner.twistDir : 0

        // camera: behind and above, easing after him so jumps read clearly
        camY += (p.y - camY) * (1 - exp(-3 * dt))
        let wallTilt: Float = runner.wall.map { Float($0.side.signum()) * 0.9 } ?? 0
        flyK += ((runner.flying ? 1 : 0) - flyK) * (1 - exp(-3 * dt))      // on the jetpack the camera drops back and looks down over the roofs
        // The camera runs in his footsteps: it is where he was when he passed this point, so it goes through the same gap in a row
        // of walls that he did instead of ploughing into the wall beside it.
        let camZ = p.z - 6.6 - 1.4 * flyK
        path.append((p.z, p.x))
        while path.count > 2, path[1].z <= camZ { path.removeFirst() }
        let wasX = path.count > 1 && path[1].z > path[0].z ? lerp(path[0].x, path[1].x, clamp((camZ - path[0].z) / (path[1].z - path[0].z), 0, 1)) : p.x
        follow(pos: V3(wasX * 0.9 + wallTilt, camY + 3.3 + 0.7 * flyK, camZ), look: V3(p.x * 0.88, camY + 1.8 - 1.7 * flyK, p.z + 14), rate: 5, dt)
        camPos.z = p.z - 6.6 - 1.4 * flyK; camLook.z = p.z + 14
        #if DEBUG
        if Game.lift > 0 { camPos = V3(wasX * 0.9 + Game.lift * 0.5, camY + 3.3 + Game.lift, p.z - 6.6 - Game.lift * 1.1); camLook = V3(p.x * 0.88, camY + 1.8 - Game.lift * 0.25, p.z + 14 + Game.lift) }      // `-lift N`: a look from higher up and off to one side, to see the city
        #endif
        let wantFov = min(96, 76 + (runner.speed - 12) * 0.35 + (runner.rush ? 4 : 0) + (runner.flying ? 4 : 0) + (runner.handsome ? 5 : 0) - (runner.has(.slowmo) ? 6 : 0) + (runner.has(.sprint) ? 5 : 0))
        fov += (wantFov - fov) * (1 - exp(-1.5 * dt))
        speedLines.birthRate = CGFloat(min(160, max(0, (runner.speed - 15) * 10)) + (runner.rush || runner.flying || runner.has(.sprint) ? 90 : 0) + (runner.handsome ? 170 : 0))
        sparks.birthRate = runner.grinding ? 240 : 0
        coinSparkT -= dt; coinSpark.birthRate = coinSparkT > 0 ? 80 : 0
        sparkNode.simdPosition = p + V3(0, 0.03, 0.1)
        if let d = world.doors.first {                                      // a city door ahead
            if d !== warmFor && switchTo == nil {                           // as soon as it is in sight the city behind it is painted and handed to the renderer, well before he gets there
                warmFor = d
                warm(d.theme)
            }
            if !d.open, d.z - p.z < runner.speed * 1.7 + 5 { world.open(d); Sound.shared.play(.whoosh, volume: 0.45) }
            if p.z >= d.z {                                                 // level with it: through it only if he is in its lane and under its lintel; otherwise he has chosen to stay
                if abs(p.x - d.x) < 0.85, p.y - d.y < d.top - 1.3, !runner.flying { enterCity(d) }
                else {                                                      // the city he did not go to need not be kept painted
                    world.skip(d); warmed = []; lock.lock(); nextScenery = nil; nextMarks = nil; nextSkyline = nil; warmingFor = nil; preparedFor = nil; lock.unlock(); Art.letGoAhead(keeping: Game.pairTags); Art.forget(allBut: Game.cityPair)
                    if Game.logTricks { NSLog("BR door passed by at %dm", Int(runner.distance)) }
                }
            }
        }
        let inside = runner.warping, here = inside ? world.warp(at: p.z) : nil
        if let here { tubeY = here.y }
        setRealm(inside ? (here?.realm ?? inRealm ?? .tunnel) : nil)
        if inRealm == .tunnel {                                             // the tube of light goes with him, and its streaks run past
            tubeNode.simdPosition = V3(0, tubeY + 2.4, p.z + 100)
            let scroll = SCNMatrix4Mult(SCNMatrix4MakeScale(3, 14, 1), SCNMatrix4MakeTranslation(0, Float(-p.z * 0.045), 0))
            tubeMat.diffuse.contentsTransform = scroll; tubeMat.emission.contentsTransform = scroll
        }
        let glow: UInt32? = runner.handsome ? runner.glory.color : runner.rush ? 0xff8a2a : runner.has(.double) ? 0xffd23f : runner.has(.sneakers) ? 0x7dff6a : runner.has(.slowmo) ? 0x9ad8ff : runner.has(.frenzy) ? 0x6dff9a : runner.has(.sprint) ? 0xff7a1a : nil      // a trail at his heels in the colour of whatever he is on
        if glow != trailHex { trailHex = glow; if let glow { trail.particleColor = UIColor(hex: glow, alpha: 0.3) } }
        trail.birthRate = glow == nil || runner.flying ? 0 : 70
        trailNode.simdPosition = p + V3(0, 0.22, -0.25)                 // at his heels, so the glow never hides him

        lookForDrop(p)
        #if DEBUG
        if Game.pauseTest, runTime > 6, !pauseTested { pauseTested = true; DispatchQueue.main.async { [self] in setPaused(true); DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [self] in setPaused(false) } } }      // `-pauseTest YES`: pause six seconds in, resume, and count down
        #endif
        if !passedBest, bestAtStart > 60, runner.distance > bestAtStart { passedBest = true; popup("🏁 " + T("PAST YOUR BEST!"), -1); Sound.shared.play(.best); Haptics.win() }
        if runner.wordsDone > dailyWords { if dailyWords == 0 && runner.realm == nil { daily(.spellIn, 1, place: Theme.current.place) }; dailyWords = runner.wordsDone }      // BRUCE, spelt (for today's challenge)
        let n = Game.testNight ? 1 : smooth(300, 2300, runner.distance)
        if abs(n - night) > 0.01, Theme.current.place != .upsideDown { applyTimeOfDay(n) }      // the Upside-Down City's light is the city underfoot's (worldsLife)
        Sound.shared.setMusic(volume: 0.34, rate: lerp(1.0, 1.28, clamp((runner.speed - 12) / 18, 0, 1)) * (runner.handsome ? 1.08 : 1) * (runner.has(.slowmo) ? 0.8 : 1))

        // HUD
        let hint: String? = runs <= 6 ? world.hints.first(where: { p.z >= $0.z0 && p.z < $0.z1 }).map { T($0.text) } : nil
        offerMoveTip(p, quiet: hint == nil)
        let flowBar = runner.rush ? runner.rushT / Runner.rushTime * 20 : (runner.flow - floor(runner.flow)) * 20      // in RUSH the bar is the time left
        runTime += dt
        let tick = Int(clock * 30), head = tick != lastTick ? "\(Int(runner.distance))" : lastHead, danger = runner.dangerT > 0, looks = runner.looks      // the score ticks over 30 times a second, not every frame
        let chips = Power.timed.filter { runner.has($0) }.map { PowerChip(id: $0.rawValue, icon: $0.icon, left: Upgrades.endless($0) ? 1 : Double((runner.powerLeft[$0.rawValue] / $0.duration * 16).rounded(.up)) / 16) }
        let now = (orbs: runner.orbs, mult: runner.multiplier, flow: Int(flowBar), rush: runner.rush, hint: hint)
        runBestMult = max(runBestMult, now.mult)
        let held = runner.letterMask | runner.word << 10, glory = runner.glory, glamour = runner.handsome ? Int((runner.handsomeT / glory.time * 20).rounded(.up)) : -1
        let metres = Int(runner.distance), door = world.doors.first, doorIn = door.map { max(0, Int(($0.z - p.z) / 10) * 10) } ?? -1
        if metres != lastMetres { lastMetres = metres; ui { $0.ticker.metres = metres } }      // (the metres: the HUD's ticker only, GameState at the end of the run)
        if doorIn != lastDoorIn {
            lastDoorIn = doorIn
            let to = door.map { d in (d.lane < 0 ? "←  " : "") + Theme.all[d.theme].icon + " " + T(Theme.all[d.theme].name) + (d.lane > 0 ? "  →" : d.lane == 0 ? "  ↑" : "") } ?? ""      // and which lane it is in
            ui { $0.doorIn = doorIn; if doorIn >= 0 { $0.doorTo = to } }
        }
        if lastRunOn { tickLastRun() }
        if let r = inRealm, r != .tunnel { runner.shield(0.4) }            // Heaven, Hell and his own world: nothing ends a run there (his wish, 2026-10-19)
        tickSwitch()
        if fastRun { let k = Int(runner.speed * 3.6); if k != lastKmh { lastKmh = k; ui { $0.ticker.kmh = k } } }      // Fast Mode's speedometer
        let other = inTunnel || lastRunOn ? nil : Theme.partner(Theme.current.place)      // the switch button: -2 none here, -1 switching, 0 ready, else the seconds it still rests
        let sw = other == nil ? -2 : switchTo != nil ? -1 : !world.doors.isEmpty ? -3 : max(0, Int((switchAt - runTime).rounded(.up)))      // (-3: a city door on the course - no switching till it is passed)
        let auto = other == nil || switchTo != nil || sameRun ? -1 : max(0, Int((switchSince + Game.switchAuto - runTime).rounded(.up)))      // and how soon the city changes by itself (shown in the last few seconds)
        if sw != lastSwitch || (auto <= 5) != (lastAuto <= 5) || (auto <= 5 && auto != lastAuto) {
            lastSwitch = sw; lastAuto = auto
            let name = other.map { Theme.all[$0.rawValue].icon + " " + T(Theme.all[$0.rawValue].name) } ?? ""
            ui { $0.switchLeft = sw; $0.switchTo = name; $0.switchAuto = auto }
        }
        if head != lastHead { lastHead = head; lastTick = tick; ui { $0.ticker.headline = head } }      // the score and the coins: the HUD's ticker only (Ticker)
        if now.orbs != shown.orbs { shown.orbs = now.orbs; ui { $0.ticker.orbs = now.orbs } }
        do { let ch = runner.chain >= 2 ? runner.chain : 0; if ch != lastChain { lastChain = ch; ui { $0.chain = ch } } }      // CHAIN x<n> under the multiplier (GAMEPLAY-10 A4)
        if chips != lastChips || danger != lastDanger || looks != lastLooks || held != lastLetters || glamour != lastHandsome || now.mult != shown.mult || now.flow != shown.flow || now.rush != shown.rush || now.hint != shown.hint {
            lastChips = chips; lastDanger = danger; lastLooks = looks; lastLetters = held; lastHandsome = glamour; shown = (0, now.orbs, now.mult, now.flow, now.rush, now.hint)
            ui { $0.powers = chips; $0.danger = danger; $0.looks = looks; $0.mult = now.mult; $0.flow = Double(now.flow) / 20; $0.rush = now.rush; $0.hint = now.hint
                 $0.letters = held & 1023; $0.word = Glory.all[held >> 10].word; $0.gloryName = glory.name; $0.gloryIcon = glory.icon; $0.gloryHex = glory.color
                 $0.handsome = glamour >= 0; $0.handsomeLeft = Double(max(0, glamour)) / 20 }
        }
        #if DEBUG
        if Game.testHandsome, Int((runTime + 11) / 16) != Int((runTime - dt + 11) / 16) { runner.startHandsome(Game.testTier) }      // `-handsome YES`: Handsome Mode every sixteen seconds
        #endif
        #if DEBUG
        if let k = Game.testPower, runTime > 3, Int(runTime / 9) != Int((runTime - dt) / 9) { runner.grant(k) }      // `-power N`: hand him that power-up every few seconds
        #endif
    }

    // MARK: Box drops (PhotoBox.swift)

    /// Past 1500 m, every 250 m there is a chance a Photo Box drops on the course, at most one a run; his own world always drops a
    /// Super Box. Picked up, it is kept to open (in the gallery, or straight from the results).
    static let dropEvery: Float = 250
    static let dropFrom: Float = { let a = UserDefaults.standard.float(forKey: "dropAt"); return a > 0 ? a : 1500 }()      // `-dropAt N` (testing): from N metres, every time
    static let dropChance: Float = UserDefaults.standard.float(forKey: "dropAt") > 0 ? 1 : 0.3
    private var dropNext: Float = 0, dropGot = false, bruceDrop = false
    private func readyDrop() {
        dropNext = Game.dropFrom; dropGot = false; bruceDrop = false
        ui { $0.droppedBox = nil }
    }
    private var itemPending = false
    /// Heaven, Hell and his own world each drop their outfit once a visit, a little way in (no city drops one any more, 2026-10-22).
    private func lookForItem(_ p: V3) {
        if practiceRun { return }                                           // (no outfits found in practice)
        if itemPending, let r = runner.realm, let o = Outfit.found(in: r), world.itemDrop == nil, world.dropItem(o, near: p.z + runner.speed * 5) { itemPending = false; NSLog("BR item %@ dropped", o.name) }
        guard let d = world.itemDrop else { return }
        let reach: Float = runner.has(.magnet) || runner.realm != nil ? 3.4 : 1.35      // (a realm's own outfit is caught from the next lane too: it is the prize of the visit)
        if abs(p.z - d.p.z) < 1.5, abs(p.x - d.p.x) < reach, p.y > d.p.y - 3.2, p.y < d.p.y + 1.4 { takeItem(d.outfit, at: d.p) }
        else if p.z > d.p.z + 4 { world.clearItemDrop() }
    }
    private func takeItem(_ i: Int, at q: V3) {
        world.clearItemDrop()
        guard let o = Outfit(rawValue: i) else { return }
        Sound.shared.play(.best); Sound.shared.play(.power); Haptics.win(); shake = 0.5
        burst(at: q, color: UIColor(hex: o.glow, alpha: 0.95), count: 60, speed: 6, size: 0.18, up: false); ring(at: V3(q.x, runner.pos.y + 0.05, q.z), color: o.glow, to: 7)
        if Shop.ownsOutfit(i) {                                             // already his: a purse of coins instead
            Shop.earn(150); let c = Shop.coins
            popup(o.emoji + " " + T("ALREADY YOURS") + "  +150", -1); ui { $0.coins = c; $0.flash += 1 }
        } else {
            var s = Shop.outfits; s.insert(i); Shop.outfits = s; Shop.outfit = i; wearing = o
            let owned = s
            popup(o.emoji + " " + String(format: T("%@ SET UNLOCKED!"), T(o.name)), -1); ui { $0.ownedOutfits = owned; $0.outfit = i; $0.flash += 1 }
        }
        NSLog("BR item %@ taken", o.name)
    }
    private func lookForDrop(_ p: V3) {
        lookForItem(p)
        if bruceDrop, runner.realm == .bruce, world.photoDrop == nil, world.dropBox(superBox: true, near: p.z + runner.speed * 2.5) { bruceDrop = false; NSLog("BR super box drop in his own world") }      // his own world always drops a Super Box
        if !dropGot, runner.distance >= dropNext, !runner.warping {
            dropNext += Game.dropEvery
            if world.photoDrop == nil, Float.random(in: 0..<1) < Game.dropChance, world.dropBox(superBox: false, near: p.z + runner.speed * 3.2) { NSLog("BR box drop at %dm", Int(runner.distance)) }
        }
        guard let d = world.photoDrop else { return }
        let reach: Float = runner.has(.magnet) || runner.realm != nil ? 3.4 : 1.35
        if abs(p.z - d.p.z) < 1.5, abs(p.x - d.p.x) < reach, p.y > d.p.y - 3.2, p.y < d.p.y + 1.4 { takeBox(superBox: d.index < -1, at: d.p) }
        else if p.z > d.p.z + 4 { NSLog("BR box missed: it was at x %.1f y %.1f, he passed at x %.1f y %.1f", d.p.x, d.p.y, p.x, p.y); world.clearPhotoDrop() }      // missed it: another may drop further on
    }
    private func takeBox(superBox: Bool, at q: V3) {
        world.clearPhotoDrop(); if superBox { bruceDrop = false } else { dropGot = true }
        PhotoBox.give(superBox: superBox)
        let n = PhotoBox.boxes, m = PhotoBox.superBoxes
        Sound.shared.play(.power); Sound.shared.play(.best, volume: 0.5); Haptics.win()
        popup((superBox ? "🌟 " : "📦 ") + T(superBox ? "SUPER BOX!" : "PHOTO BOX!"), -1)
        burst(at: q, color: UIColor(hex: superBox ? 0xffd23f : 0xc8a0ff, alpha: 0.9), count: 40, speed: 5, size: 0.16, up: false); ring(at: V3(q.x, runner.pos.y + 0.05, q.z), color: 0xffc61a, to: 6)
        ui { $0.droppedBox = superBox; $0.photoBoxes = n; $0.superBoxes = m; $0.flash += 1 }
        NSLog("BR box got (super %d) at %dm", superBox ? 1 : 0, Int(runner.distance))
    }

    private func popup(_ text: String, _ points: Int) {
        popupID += 1
        let p = Popup(id: popupID, text: text, points: points)
        DispatchQueue.main.async { [state] in
            state.popups.append(p); if state.popups.count > 3 { state.popups.removeFirst() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { state.popups.removeAll { $0.id == p.id } }
        }
    }

    private func burst(at p: V3, color: UIColor, count: Int, speed: Float, size: Float, up: Bool) {
        let s = SCNParticleSystem()
        s.particleImage = Art.dot; s.loops = false; s.emissionDuration = 0.05; s.birthRate = CGFloat(count) / 0.05
        s.particleLifeSpan = 0.5; s.particleLifeSpanVariation = 0.2; s.particleSize = CGFloat(size); s.particleSizeVariation = CGFloat(size * 0.5)
        s.particleVelocity = CGFloat(speed); s.particleVelocityVariation = CGFloat(speed * 0.6)
        s.emittingDirection = SCNVector3(0, 1, 0); s.spreadingAngle = up ? 75 : 180
        s.particleColor = color; s.blendMode = up ? .alpha : .additive; s.isLightingEnabled = false
        s.acceleration = SCNVector3(0, up ? -3 : 0, 0); s.propertyControllers = [.opacity: fade()]
        scene.addParticleSystem(s, transform: SCNMatrix4MakeTranslation(p.x, p.y, p.z))
    }

    private func handle(_ e: RunnerEvent) {
        let p = runner.pos, dust = UIColor(white: 0.92, alpha: 0.55)
        switch e {
        case .jump: Sound.shared.play(.jump)
            if songHere { let ph = World.songBeat - World.songBeat.rounded(); if abs(ph) < 0.14 || Game.onBeatTest { onBeat = true } }      // The Song Is the World: a jump on the beat scores (given once these events are done with)
            #if DEBUG
            if Game.logTricks, Theme.current.place == .song { NSLog("BR jump at beat %.2f (in tunnel %d, music %@)", World.songBeat, inTunnel ? 1 : 0, Sound.shared.musicTime().map { String(format: "%.2f", $0) } ?? "none") }
            #endif
        case .flip: Sound.shared.play(.flip); Haptics.tap(.light); daily(.flips)
        case .twist: Sound.shared.play(.flip, volume: 0.7); Haptics.tap(.light)
        case .vault: Sound.shared.play(.mantle); Sound.shared.play(.jump, volume: 0.6); Haptics.tap(.medium)
        case .grind: Sound.shared.play(.slide); Haptics.tap(.medium)
        case .land(let v): Sound.shared.play(.land, volume: clamp(v / 15, 0.25, 0.9)); hero.anim.land(v); burst(at: p, color: dust, count: 10, speed: 1.6, size: 0.22, up: true)
        case .heavyLand: Sound.shared.play(.land); hero.anim.land(22); shake = 0.25; Haptics.tap(.medium); burst(at: p, color: dust, count: 22, speed: 2.4, size: 0.3, up: true)
        case .roll: Sound.shared.play(.roll); Haptics.tap(.light); burst(at: p, color: dust, count: 18, speed: 2.2, size: 0.26, up: true)
        case .slide: daily(.slides); Sound.shared.play(.slide); burst(at: p, color: dust, count: 14, speed: 2, size: 0.24, up: true)
        case .lane: Sound.shared.play(.lane, volume: 0.7)
        case .stumble: Sound.shared.play(.stumble); shake = 0.5; Haptics.tap(.heavy); popup(T("LOOKS -1"), 0)
        case .trainTop: runCounts[.trainTops, default: 0] += 1; daily(.trainTops)
        case .power(let k):
            Sound.shared.play(k == .jetpack ? .jet : .power); Haptics.win(); popup(T(k.name), -1); runPowers += 1; daily(.powerUps, runPowers)
            burst(at: p + V3(0, 1, 0.4), color: UIColor(hex: k.color, alpha: 0.7), count: 20, speed: 4, size: 0.09, up: false); ring(at: V3(p.x, p.y + 0.05, p.z + 1), color: k.color, to: 5)
            if k == .jetpack { ui { $0.flash += 1 } }
            if Game.logTricks { NSLog("BR power %@ at %dm", k.name, Int(runner.distance)) }
        case .powerEnd: Sound.shared.play(.powerEnd, volume: 0.8)
        case .letter(let g):
            Sound.shared.play(.orb(min(7, runner.letterMask.nonzeroBitCount + 3))); Sound.shared.play(.power, volume: 0.5); Haptics.tap(.medium); popup(g, -1)
            ring(at: V3(p.x, p.y + 0.05, p.z + 1), color: 0xffc21a, to: 4)
        case .handsomeOn:
            let g = runner.glory, legend = runner.tier == 2; Sound.shared.play(legend ? .legend : .handsome); Sound.shared.play(.rush, volume: 0.6); Haptics.win(); shake = 0.5; popup(g.icon + " " + T(g.name), -1)
            ring(at: V3(p.x, p.y + 0.05, p.z), color: 0xffe27a); ring(at: V3(p.x, p.y + 0.05, p.z), color: 0xffffff, to: 5, time: 0.4)
            for i in 0..<(legend ? 9 : 5) { firework(after: Double(i) * 0.25) }
            ui { $0.flash += 1 }
            hero.setFace("smile")                                          // he knows how good he looks
            NSLog("BR handsome mode %d at %dm", runner.tier, Int(runner.distance))
        case .handsomeOff: Sound.shared.play(.powerEnd); hero.setFace(nil)
        case .carried(let at):
            Sound.shared.play(.shield); shake = 0.5; Haptics.tap(.heavy); popup(T("CARRIED OVER"), -1)
            burst(at: at, color: UIColor(hex: 0x9ff3ff, alpha: 0.9), count: 50, speed: 7, size: 0.2, up: false)
        case .warpIn:
            let r = runner.realm ?? .tunnel
            Sound.shared.play(.warp); Haptics.win(); shake = 0.4; ui { $0.flash += 1 }
            switch r {
            case .tunnel: popup(T("TIME TUNNEL"), -1)
            case .heaven: itemPending = true; popup("😇 " + T("WELCOME TO HEAVEN"), -1); Sound.shared.play(.best, volume: 0.7)
            case .hell: itemPending = true; popup("😈 " + T("WELCOME TO HELL"), -1); Sound.shared.play(.crash, volume: 0.6); shake = 0.8
            case .bruce: bruceDrop = true; itemPending = true; popup("👑 " + T("BRUCE'S OWN WORLD"), -1); Sound.shared.play(.best, volume: 0.8); Sound.shared.play(.power, volume: 0.6); Haptics.win()
            }
            NSLog("BR %@ at %dm", r == .tunnel ? "time tunnel" : World.name(r), Int(runner.distance))
        case .warpOut:
            bruceDrop = false; itemPending = false
            Sound.shared.play(.warp, volume: 0.6); ui { $0.flash += 1 }; popup(T("BACK TO THE ROOFS"), -1)
        case .smash(let at):
            Sound.shared.play(.shield, volume: 0.5); Haptics.tap(.medium); shake = max(shake, 0.3); popup(T(runner.handsome ? "TOO HANDSOME" : "SMASH!"), 30 * runner.multiplier * runner.gain)      // Mega Bruce is not being handsome, just big
            burst(at: at, color: UIColor(hex: 0xffe27a, alpha: 0.95), count: 40, speed: 7, size: 0.2, up: false)
        case .saved(let at):
            Sound.shared.play(.shield); shake = 0.6; Haptics.tap(.heavy); popup(T("BODYGUARD TOOK THE HIT"), -1)
            burst(at: at, color: UIColor(hex: 0x7df9ff, alpha: 0.9), count: 60, speed: 7, size: 0.2, up: false)
            if Game.logTricks { NSLog("BR board save at %dm", Int(runner.distance)) }
        case .mantle: Sound.shared.play(.mantle); Haptics.tap(.medium); popup(T("CLIMB"), -1)
        case .wallStart: Sound.shared.play(.wall); Haptics.tap(.medium)
        case .wallJump: Sound.shared.play(.jump)
        case .bounce: Sound.shared.play(.bounce); Haptics.tap(.heavy); shake = 0.3
        case .step: if songHere { playKey() } else { Sound.shared.play(.step, volume: 0.4) }
        case .rushOn: Sound.shared.play(.rush); Haptics.win(); ui { $0.flash += 1 }
        case .rushOff: break
        case .orb(let i): Sound.shared.play(.orb(i), volume: 0.8); coinSparkT = 0.1
        case .trick(let name, let pts):
            switch name { case "KONG VAULT": runCounts[.vaults, default: 0] += 1; daily(.vaults); case "WALL RUN": runCounts[.wallRuns, default: 0] += 1; daily(.wallRuns); case "NEAR MISS": runCounts[.nearMisses, default: 0] += 1; daily(.nearMisses); default: break }
            if let m = Stunt.allCases.first(where: { $0.trick == name }) { Stunt.didTrick(name); untaught.remove(m); if tipShown == m { tipUntil = min(tipUntil, clock + 0.7) } }      // he has found it
            popup(name.hasPrefix("CHAIN x") ? T("CHAIN") + name.dropFirst(5) : T(name), pts); if Game.logTricks { NSLog("BR trick %@ at %dm", name, Int(runner.distance)) }
        case .crash(let why): Sound.shared.play(.crash); shake = 0.9; Haptics.fail(); die(why)
        case .fall(let why): Sound.shared.play(.fall); Haptics.fail(); die(why)
        }
    }

    /// The first city of a launch is built before anything is drawn, when SceneKit has only stand-ins for its boxes, tubes and balls,
    /// so most of it could not be merged into a few draw calls (TrueMesh). Once drawing has begun it is built again on another thread,
    /// merged, while he is in the opening or on the menu, and swapped in for the one there: the very same city, at a fraction of the
    /// draw calls (2026-10-23: Paris 8978 of them, and as many again for its shadows, against 639).
    private var remade: (theme: Int, city: Scenery)?, remadeFor: ObjectIdentifier?
    private func remakeCity() {
        let quiet = themeQueue.isEmpty && switchTo == nil && kept == nil   // (no city switch under way)
        if quiet, phase == .intro || phase == .menu, clock > 0.5, let s = scenery, s.standIns > 0, remadeFor != ObjectIdentifier(s) {
            remadeFor = ObjectIdentifier(s); let t = Theme.current, at = Theme.index
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let city = Scenery.built(t)
                guard city.standIns == 0, let self else { return }        // (still not: the one there stays)
                self.view?.prepare([city.root]) { [weak self] _ in guard let self else { return }; self.lock.lock(); self.remade = (at, city); self.lock.unlock() }
            }
        }
        guard quiet else { return }                                         // (ready in the middle of a switch: it waits)
        lock.lock(); let r = remade; remade = nil; lock.unlock()
        guard let r, r.theme == Theme.index, let old = scenery, remadeFor == ObjectIdentifier(old), old.place == r.city.place else { return }
        let city = r.city                                                   // (he may be running by now: it looks just the same, so it goes in all the same)
        city.root.simdPosition = old.root.simdPosition; city.root.isHidden = old.root.isHidden
        city.lay(from: phase == .menu || phase == .intro ? 0 : runner.pos.z)      // (where he is: in a run, or on the screen after one)
        if let p = old.root.parent { p.replaceChildNode(old.root, with: city.root) } else { scene.rootNode.addChildNode(city.root) }
        scenery = city; applyTimeOfDay(night)
        #if DEBUG
        NSLog("BR remade %@ merged", Theme.current.name)
        #endif
    }

    /// A city painted and handed to the renderer ahead of time, so that going there costs nothing but the swap: its sky and surfaces,
    /// buildings, landmarks, props and music (a door in sight, or a paired city's other half when he asks for it).
    private func warm(_ to: Int) {
        Sound.shared.prepareTune(to)
        lock.lock(); preparedFor = nil; warmingFor = to; lock.unlock()
        Art.warm(Theme.all[to]) { [weak self] images in
            let t = Theme.all[to]
            var mats = images.map { img -> SCNMaterial in let m = SCNMaterial(); m.diffuse.contents = img; return m }
            let city = Scenery.built(t)
            guard let self else { return }
            World.paintAhead(t.place)                                       // its course's trains and containers too
            let marks = self.buildLandmarks(t.place)
            let props = Models.used(by: t.place).compactMap { Models.node($0) }
            let sky = Game.skyline(t.place); mats.append(sky)
            mats += Art.decodingAhead(for: to) { Game.look(t) }
            if Theme.partner(to) == Theme.index { let here = Theme.current; mats += Art.decodingAhead(for: here.place.rawValue) { Game.look(here) } }      // the half he is in, too: so the way back decodes nothing either
            self.lock.lock()
            guard self.warmingFor == to else { self.lock.unlock(); return }      // something else asked for since (a door, the switch): this one is not wanted - it once took the place of the half the switch was waiting for, which never came
            self.nextScenery = (to, city); self.nextMarks = marks; self.nextSkyline = (t.place, sky); self.lock.unlock()
            let prepAt = CFAbsoluteTimeGetCurrent()
            NSLog("BR prep %@ start", t.name)
            self.view?.prepare(mats + [city.root, marks.root] + props) { [weak self] _ in      // its shaders compiled: only now is a switch to it smooth (the first into Glass World hung 7.8 s without this)
                NSLog("BR prep %@ done %.0f ms", t.name, (CFAbsoluteTimeGetCurrent() - prepAt) * 1000)
                guard let self else { return }
                self.lock.lock(); if self.nextScenery?.0 == to { self.preparedFor = to }; self.lock.unlock()
            }
            DispatchQueue.main.async { self.warmed = mats }
        }
    }
    /// The city he is in, and its other half if it is one of a pair: what is kept painted.
    static var cityPair: [Theme] { [Theme.current] + (Theme.partner(Theme.index).map { [Theme.all[$0]] } ?? []) }
    static var pairTags: Set<Int> { Set(cityPair.map { $0.place.rawValue }) }
    private var preparedFor: Int?, warmingFor: Int?                         // (under `lock`) the city painted, built and compiled ahead; the one being made ready
    private var nextSkyline: (place: Place, mat: SCNMaterial)?              // (under `lock`) its skyline
    /// A city's skyline, far off on the ring round him.
    static func skyline(_ p: Place) -> SCNMaterial {
        let m = SCNMaterial(); m.diffuse.contents = Art.horizon(p, lit: false); m.emission.contents = Art.horizon(p, lit: true)
        m.lightingModel = .constant; m.writesToDepthBuffer = false; m.readsFromDepthBuffer = false; m.cullMode = .front
        return m
    }

    // MARK: The Last Run (LastRun.swift, LastWorld.swift)
    //
    // His world at the end of the list. It begins as a run (20 s through every world's streets at once, his outfits changing, his photos
    // flying by); then the inner demon (心魔) comes down out of the sky, the roofs fall away, and he stands on a golden ring at the end of
    // the world and fights it with his skills (LastRun.skills, buttons on the screen): it throws fire, slams, burns a laser - and he dodges,
    // shields, strikes and beams. When it is nearly beaten FINAL MOVE lights up: every Bruce, one in each outfit, comes out of the light,
    // they leap together and strike it down, and then the light, his video and his last line (LastRunFinale).

    private var lastRunOn = false, lastRunEnding = false, lastRunWore: Outfit = .none
    private var lastRunLook = 0, lastRunLookAt: Float = 0, lastRunPowerAt: Float = .infinity
    private var snapNext: Outfit?, spare: [Outfit: (node: SCNNode, joints: [(String, SCNNode)])] = [:]      // (him in each outfit, ready for the final move)
    /// The run is the Last Run: everything set as it starts.
    private func beginLastRun() {
        lastRunWore = wearing; lastRunEnding = false
        clearFight(); setUpDemon(); prewarmLooks()
        Gallery.warmTiny(Array(0..<Gallery.regular))                        // his photos, small, for flying by (PhotoRiver, the end)
        lastRunLook = 0; lastRunLookAt = Float(LastRunTitle.length); lastRunPowerAt = Float(LastRunTitle.length) + 0.5
        let show = LastRun.Show(look: wearing.rawValue, started: Date())
        ui { $0.lastRun = show; $0.lastRunEnd = false }
        NSLog("BR last run begins")
    }
    /// A frame of the run: nothing can stop him; a new outfit every two seconds; a power-up now and then; and when the time is up (and
    /// he is on a roof), the demon.
    private func tickLastRun() {
        runner.shield(0.6)
        guard fightStage == 0, !lastRunEnding else { return }
        if let o = snapNext, !runner.handsome || o == .king || o == .hacker { snapNext = nil; if spare[o] == nil { spare[o] = teammate(o) } }      // a frame after he puts it on: him in it, copied for the final move (made there, 27 at once, it stalled every frame)
        if runTime >= lastRunLookAt, lastRunLook < LastRun.looks.count { dress(LastRun.looks[lastRunLook]); snapNext = LastRun.looks[lastRunLook]; lastRunLook += 1; lastRunLookAt = runTime + LastRun.lookEvery }      // every one of his outfits, in turn, before the demon comes
        if runTime >= lastRunPowerAt { lastRunPowerAt = runTime + 6; runner.grant(Dice.pick(LastRun.powers)) }
        if runTime >= LastRun.runFor, lastRunLook >= LastRun.looks.count, runner.grounded, !runner.flying { startFight() }
    }
    /// Through it all: the light, his video, the last line (LastRunFinale).
    private func lastRunFinish() {
        lastRunEnding = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.view?.preferredFramesPerSecond = 10 }      // the finale covers it all: the world behind need hardly be drawn (and the video plays the smoother)
        let now = CFAbsoluteTimeGetCurrent(); frozenFrom = now + 0.45; frozenUntil = .greatestFiniteMagnitude      // held still once the light has covered it
        runner.shield(9999); ui { $0.lastRunEnd = true }
        NSLog("BR last run: the finish")
    }
    /// An outfit put on for a while (not kept): a burst of its colour round him.
    private func dress(_ o: Outfit) {
        capes[o]?.forget(); for st in streamers[o] ?? [] { st.cloth.forget() }
        wearing = o
        let p = heroHolder.simdPosition, i = o.rawValue, now = Date()
        burst(at: p + V3(0, 1.1, 0), color: UIColor(hex: o.glow, alpha: 0.8), count: 22, speed: 4, size: 0.11, up: false); ring(at: V3(p.x, p.y + 0.05, p.z), color: o.glow, to: 4)      // (a light touch: more washed the screen out)
        Sound.shared.play(.power, volume: 0.5)
        ui { $0.outfit = i; $0.lastRun?.look = i; $0.lastRun?.lookAt = now }
        #if DEBUG
        NSLog("BR last run: wearing %@ at %.1f s", o.name, runTime)
        #endif
    }
    /// BACK TO MENU at the very end: the world marked done.
    func finishLastRun() {
        fitToHeat()                                                         // the world drawn at its full rate again
        LastRun.completed = true; LastRun.giveGift(); refreshShop(); state.lastRunEnd = false; Sound.shared.pause(false)
        NSLog("BR last run completed")
        menu()
    }
    /// The Last Run over (done, or left from the pause menu): his own outfit, and the world as it always is.
    private func endLastRun() {
        if lastRunEnding { DispatchQueue.main.async { [weak self] in self?.fitToHeat() } }      // (left during the finale: the frame rate back)
        clearFight()
        lastRunOn = false; lastRunEnding = false; World.lastRun = false; frozenFrom = 0; frozenUntil = 0
        wearing = lastRunWore
        let i = lastRunWore.rawValue
        ui { $0.lastRun = nil; $0.lastRunEnd = false; $0.outfit = i }
    }
    /// From the menu's button: to its world, and run.
    func startLastRun() {
        guard LastRun.unlocked else { return }
        if Theme.index != Place.lastRun.rawValue { pickTheme(Place.lastRun.rawValue) }
        start()
    }

    // MARK: The fight with the inner demon

    private var demon: Character?
    private let demonHolder = SCNNode(), teamNode = SCNNode(), arena = SCNNode()
    /// 0 running; 1 the demon coming down; 2 the fight; 3 it is nearly beaten (FINAL MOVE waits); 4 the final move.
    private var fightStage = 0, fightT: Float = 0, fightPos = V3(0, 0, 0)
    private var demonRage = 0
    private var demonHP: Float = 1, heroHP: Float = 1, demonShake: Float = 0, demonState = 0, demonArms: Float = 0, shownHP: Double = 1, shownHero: Double = 1
    private var nextAttack: Float = 0, attack: (kind: Int, hitAt: Float, from: Float)?, warnNode: SCNNode?, laserNode: SCNNode?
    private var heroAct = 0, heroActT: Float = 0, dodgeT: Float = -9, dodgeSide: Float = 1, shieldUntil: Float = -9, downUntil: Float = -9
    private var skillReady = [Float](repeating: 0, count: LastRun.skills.count), pendingSkills: [Int] = [], pendingFinal = false
    private var finalT: Float = 0, team: [(node: SCNNode, look: Outfit)] = [], teamBeams: [SCNNode] = []
    private struct Shot { let node: SCNNode; var t: Float; let len: Float; let from: V3; let to: () -> V3; let mine: Bool; let damage: Float; let colour: UInt32 }
    private var shots: [Shot] = []
    static let demonSize: Float = 4.6
    private var demonChest: V3 { demonHolder.simdPosition + V3(0, (demon?.height ?? 1.75) * Game.demonSize * 0.58, 0) }
    private var heroChest: V3 { heroHolder.simdPosition + V3(0, 1.2, 0) }

    /// The demon: Bruce again, four and a half times his size, black as a hole with a red rim of light, red eyes, horns, smoke and embers.
    private func setUpDemon() {
        demonHP = 1; heroHP = 1; demonShake = 0; demonState = 0; fightStage = 0; shownHP = 1; shownHero = 1
        if demon == nil, let d = Character(id: "real") {
            let dark = SCNMaterial(); dark.lightingModel = .constant; dark.diffuse.contents = UIColor(white: 0.025, alpha: 1)
            dark.shaderModifiers = [.fragment: "float rim = 1.0 - saturate(dot(normalize(_surface.normal), normalize(_surface.view)));\n_output.color.rgb = mix(_output.color.rgb, float3(1.0, 0.07, 0.2), pow(rim, 2.2) * 0.95);"]
            func paint(_ n: SCNNode) { if let g = n.geometry { g.materials = [dark] }; n.childNodes.forEach(paint) }
            paint(d.root)
            let head = d.anim.rig.head, hu = max(0.001, simd_length(head.simdConvertVector(V3(0, 1, 0), to: nil)))
            let red = Art.material(UIColor(hex: 0xff1a3a), lighting: .constant, emission: UIColor(hex: 0xff1a3a), glow: 2)
            for side: Float in [-1, 1] {
                let eye = SCNNode(geometry: SCNSphere(radius: 0.022)); eye.geometry?.materials = [red]; eye.simdScale = V3(repeating: 1 / hu)
                eye.simdPosition = head.simdConvertPosition(V3(side * 0.033, d.eyeY, Game.shadesZ - 0.005), from: nil); head.addChildNode(eye)
                let horn = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.028, height: 0.12)); horn.geometry?.materials = [dark]; horn.simdScale = V3(repeating: 1 / hu)
                horn.simdPosition = head.simdConvertPosition(V3(side * 0.06, d.eyeY + 0.1, 0.01), from: nil); horn.simdEulerAngles = V3(-0.3, 0, -side * 0.45); head.addChildNode(horn)
            }
            let smoke = SCNParticleSystem(); smoke.particleImage = Art.dot; smoke.birthRate = 45; smoke.particleLifeSpan = 1.3; smoke.particleSize = 1.6; smoke.particleColor = UIColor(white: 0, alpha: 0.55)
            smoke.emitterShape = SCNSphere(radius: 0.4); smoke.particleVelocity = 0.6; smoke.spreadingAngle = 180; smoke.blendMode = .alpha; smoke.particleSizeVariation = 0.8
            smoke.propertyControllers = [.opacity: SCNParticlePropertyController(animation: { let a = CAKeyframeAnimation(); a.values = [0, 1, 0]; a.keyTimes = [0, 0.3, 1]; return a }())]
            let embers = SCNParticleSystem(); embers.particleImage = Art.dot; embers.birthRate = 70; embers.particleLifeSpan = 1.1; embers.particleSize = 0.14; embers.particleColor = UIColor(hex: 0xff3a1a)
            embers.emitterShape = SCNSphere(radius: 0.45); embers.particleVelocity = 1.5; embers.acceleration = SCNVector3(0, 2.5, 0); embers.blendMode = .additive; embers.spreadingAngle = 120
            let core = SCNNode(); core.simdPosition = V3(0, d.height * 0.55, 0); core.addParticleSystem(smoke); core.addParticleSystem(embers); d.root.addChildNode(core)
            d.root.simdScale = V3(repeating: Game.demonSize); d.root.simdEulerAngles = V3(0, .pi, 0)      // facing him
            demonHolder.addChildNode(d.root); demon = d
        }
        for n in [demonHolder, teamNode, arena] where n.parent == nil { scene.rootNode.addChildNode(n) }
        demonHolder.isHidden = true; arena.isHidden = true
    }
    /// Time's up: the demon comes down, the roofs fall away, and he stands on the ring at the end of the world.
    private func startFight() {
        fightStage = 1; fightT = 0; fightPos = runner.pos; demonState = 1; guideRead = false
        world.root.isHidden = true                                          // the course is gone: only the worlds round about, and the ring
        buildArena()
        demonHolder.isHidden = false; demonHolder.simdPosition = fightPos + V3(0, 26, 12)
        speedLines.birthRate = 0; trail.birthRate = 0
        Sound.shared.play(.warp); Sound.shared.play(.impact, volume: 0.9); shake = 0.9; Haptics.tap(.heavy)
        callout("THE INNER DEMON", red: true)
        ui { $0.flash += 1; $0.lastRun?.stage = 1; $0.lastRun?.guide = true }      // and how to fight it, while it comes down (FightGuide)
        NSLog("BR last run: the demon comes at %dm", Int(runner.distance))
    }
    /// The ring of gold he fights on, light rising round its rim.
    private func buildArena() {
        if !arena.childNodes.isEmpty { arena.simdPosition = fightPos; arena.isHidden = false; arena.opacity = 0; arena.runAction(.fadeIn(duration: 0.6)); return }      // (made once, at the start of the run: makeArena)
        makeArena(); buildArena()
    }
    private func makeArena() {
        arena.childNodes.forEach { $0.removeFromParentNode() }
        let gold = Art.material(UIColor(hex: 0xffd23f), lighting: .constant, emission: UIColor(hex: 0xffd23f), glow: 1.6)
        let floorM = Art.material(UIColor(hex: 0x1a0f2e), lighting: .constant, emission: UIColor(hex: 0x3a1a5a), glow: 0.6)
        let disc = SCNNode(geometry: SCNCylinder(radius: 8, height: 0.3)); disc.geometry?.materials = [floorM]; disc.simdPosition = V3(0, -0.15, 3); arena.addChildNode(disc)
        for (r, w) in [(8.0, 0.22), (6.2, 0.08), (3.4, 0.06)] as [(CGFloat, CGFloat)] {
            let ring = SCNNode(geometry: SCNTorus(ringRadius: r, pipeRadius: w)); ring.geometry?.materials = [gold]; ring.simdPosition = V3(0, 0.02, 3); arena.addChildNode(ring)
        }
        let glowM = Art.material(UIColor(hex: 0xfff2c0, alpha: 0.3), lighting: .constant, emission: UIColor(hex: 0xfff2c0), glow: 1); glowM.blendMode = .add; glowM.isDoubleSided = true; glowM.writesToDepthBuffer = false
        for k in 0..<12 {                                                   // pillars of light round the rim
            let a = Float(k) / 12 * 2 * .pi
            let p = SCNNode(geometry: SCNCylinder(radius: 0.18, height: 40)); p.geometry?.materials = [glowM]; p.simdPosition = V3(sin(a) * 8, 20, 3 + cos(a) * 8); arena.addChildNode(p)
        }
        arena.enumerateHierarchy { n, _ in n.castsShadow = false }
        arena.isHidden = true
    }
    /// The guide read (FIGHT! on it): the fight begins once the demon is down.
    private var guideRead = false
    func fightGuideDone() { guideRead = true; state.lastRun?.guide = false; Sound.shared.play(.tap) }
    /// A skill, pressed on the screen (main thread): done on the next frame.
    func fightSkill(_ k: Int) { lock.lock(); pendingSkills.append(k); lock.unlock() }
    func finalMove() { lock.lock(); pendingFinal = true; lock.unlock() }
    /// A frame of the fight, in place of a frame of running: he stands, the demon hovers and attacks, and his skills answer it.
    private func fightFrame(_ dt: Float, _ anim: inout AnimInput) {
        fightT += dt; runner.shield(1)
        lock.lock(); let skills = pendingSkills, wantFinal = pendingFinal; pendingSkills.removeAll(); pendingFinal = false; lock.unlock()
        #if DEBUG
        if Game.autopilot { fightBot() }
        #endif
        guard let demon else { return }
        let t = fightT
        // the demon: down out of the sky, then hovering opposite him, shaken when hit
        demonShake = max(0, demonShake - dt * 2.5); demonArms = max(0, demonArms - dt)
        let hover = fightPos + V3(sin(t * 0.7) * 1.4, 3.0 + sin(t * 1.6) * 0.4, 12)
        let want = hover + V3(Float.random(in: -1...1), Float.random(in: -0.5...0.5), 0) * demonShake * 0.5
        demonHolder.simdPosition += (want - demonHolder.simdPosition) * min(1, dt * (fightStage == 1 ? 2.2 : 6))
        let staggered = fightStage == 3
        demon.update(dt: dt, AnimInput(move: staggered ? .dizzy : demonArms > 0 ? .cheer : demonShake > 0.6 ? .stumble : .ready, phase: t * 4, k: 0.6))
        if fightStage == 1, t > 2.6, guideRead { fightStage = 2; nextAttack = t + 1.5; callout("FIGHT!", red: false); Sound.shared.play(.go); ui { $0.lastRun?.stage = 2 } }
        if fightStage == 2 || fightStage == 3 { for k in skills { useSkill(k) } }
        if fightStage == 2 { demonAI(t) }
        if fightStage == 2, demonRage < 2, demonHP < (demonRage == 0 ? 0.66 : 0.33) {      // a third gone, and two: it roars, and comes on harder
            demonRage += 1; demonArms = 1.2; shake = max(shake, 0.9); Sound.shared.play(.crash); Sound.shared.play(.riser, volume: 0.8); Haptics.tap(.heavy)
            callout(demonRage == 1 ? "IT'S GETTING ANGRY!" : "IT'S FURIOUS!", red: true); nextAttack = min(nextAttack, t + 0.8)
            burst(at: demonChest, color: UIColor(hex: 0xff1a3a, alpha: 0.9), count: 120, speed: 12, size: 0.45, up: false); ring(at: demonHolder.simdPosition, color: 0xff1a3a, to: 14, time: 0.8)
        }
        if fightStage == 2, demonHP <= LastRun.finalAt {                    // nearly beaten: it staggers, and FINAL MOVE lights up
            fightStage = 3; attack = nil; warnNode?.removeFromParentNode(); warnNode = nil; laserNode?.removeFromParentNode(); laserNode = nil
            callout("FINAL MOVE!", red: false); Sound.shared.play(.legend); Haptics.win()
            ui { $0.lastRun?.stage = 3 }
        }
        if fightStage == 3, wantFinal { fightStage = 4; finalT = 0; ui { $0.lastRun?.stage = 4 }; NSLog("BR last run: the final move") }
        if fightStage == 4 { tickFinal(dt) }
        tickShots(dt)
        // him: where he stands (stepping aside to dodge), what he does
        heroActT = max(0, heroActT - dt)
        let dodging = t - dodgeT < 0.6, dk = dodging ? sin((t - dodgeT) / 0.6 * .pi) : 0
        heroHolder.simdPosition = fightPos + V3(dodgeSide * 1.7 * dk, 0, 0)
        if t < downUntil { anim.move = .crash; anim.phase = 0 }
        else if dodging { anim.move = .roll; anim.spin = (t - dodgeT) / 0.6; anim.spinDir = 1 }
        else if heroActT > 0 { anim.move = heroAct == 1 ? .cheer : .vault; anim.phase = t * 8 }
        else { anim.move = fightStage == 4 ? .cheer : .ready; anim.phase = t * 2 }
        anim.k = 0.4
        board.isHidden = t > shieldUntil                                     // the bodyguard's bubble while the shield is up
        // the camera: over his shoulder, looking up at it; for the final move, back and up to see them all
        let back: Float = fightStage == 4 ? 1 : 0
        follow(pos: fightPos + V3(1.4 - 1.4 * back, 1.6 + 3.4 * back, -6.5 - 4.5 * back), look: fightPos + V3(-0.6 + 0.6 * back, 3.6, 10), rate: fightStage == 1 ? 1.6 : 3, dt)      // over his shoulder: him low in the frame, it filling the sky above him
        fov += ((fightStage == 4 ? 70 : 64) - fov) * (1 - exp(-2 * dt))
        Sound.shared.setMusic(volume: 0.32, rate: 1)
        let hp = Double(max(0, demonHP)), hh = Double(max(0, heroHP))
        if abs(hp - shownHP) > 0.004 || abs(hh - shownHero) > 0.004 { shownHP = hp; shownHero = hh; ui { $0.lastRun?.hp = hp; $0.lastRun?.heroHP = hh } }
    }
    /// The demon's turn: every two or three seconds (quicker as it weakens) one of three attacks, each warned of before it lands.
    private func demonAI(_ t: Float) {
        if let a = attack {
            if a.kind == 2, let l = laserNode {                              // the laser grows from a thread to a beam
                let k = clamp((t - a.from) / (a.hitAt - a.from), 0, 1), from = demonChest + V3(0, 1.2, 0), to = heroChest, d = to - from, len = simd_length(d)
                l.simdPosition = from + d / 2; l.simdOrientation = simd_quatf(from: V3(0, 1, 0), to: d / max(0.001, len)); l.simdScale = V3(0.2 + 2.2 * k, len, 0.2 + 2.2 * k)
            }
            if t >= a.hitAt { attack = nil; land(kind: a.kind) }
            return
        }
        guard t >= nextAttack else { return }
        let hard = 1 - demonHP, kind = demonHP < 0.66 ? Dice.int(0...2) : Dice.int(0...1)
        let warn: Float = [1.25, 1.35, 1.5][kind] - Float(hard) * 0.25
        attack = (kind, t + warn, t); demonArms = 0.8
        nextAttack = t + warn + max(0.8, 1.8 - Float(hard) * 0.9)
        let now = Date(); ui { $0.lastRun?.warnAt = now; $0.lastRun?.warnKind = kind; $0.lastRun?.warnFor = Double(warn) }
        switch kind {
        case 0:                                                             // a ball of black fire, thrown at him
            Sound.shared.play(.whoosh, volume: 0.7)
            shots.append(Shot(node: shotNode(0, size: 0.6, dark: true), t: 0, len: warn, from: demonChest + V3(0, 1.4, 0), to: { [unowned self] in self.heroChest }, mine: false, damage: 0, colour: 0xff1a3a))
        case 1:                                                             // it leaps and slams: a red ring under him first
            let r = SCNNode(geometry: SCNTorus(ringRadius: 2.2, pipeRadius: 0.12)); r.geometry?.materials = [Art.material(UIColor(hex: 0xff1a3a), lighting: .constant, emission: UIColor(hex: 0xff1a3a), glow: 2)]
            r.simdPosition = fightPos + V3(0, 0.06, 0); r.castsShadow = false; scene.rootNode.addChildNode(r); warnNode = r
            r.runAction(.repeatForever(.sequence([.scale(to: 0.7, duration: 0.2), .scale(to: 1.0, duration: 0.2)])))
            Sound.shared.play(.riser, volume: 0.6)
        default:                                                            // its eyes charge, and a laser grows
            let l = SCNNode(geometry: SCNCylinder(radius: 0.05, height: 1)); l.geometry?.materials = [Art.material(UIColor(hex: 0xff2a4a), lighting: .constant, emission: UIColor(hex: 0xff2a4a), glow: 2.5)]
            l.castsShadow = false; scene.rootNode.addChildNode(l); laserNode = l; Sound.shared.play(.riser, volume: 0.7)
        }
    }
    /// An attack arrives: dodged (and a counter if it was close), stopped by the shield, or it hurts.
    private func land(kind: Int) {
        warnNode?.removeFromParentNode(); warnNode = nil; laserNode?.removeFromParentNode(); laserNode = nil
        let t = fightT, damage: Float = [0.13, 0.2, 0.17][kind]
        if kind == 1 { burst(at: fightPos + V3(0, 0.3, 0), color: UIColor(hex: 0xff3a1a, alpha: 0.9), count: 70, speed: 9, size: 0.3, up: true); ring(at: fightPos + V3(0, 0.05, 0), color: 0xff1a3a, to: 9); shake = max(shake, 0.6) }
        if t - dodgeT < 0.6 {
            if t - dodgeT < 0.45 { callout("PERFECT DODGE! COUNTER!", red: false); fire(big: true, damage: LastRun.counterDamage) } else { callout("DODGED!", red: false) }
        } else if t < shieldUntil {
            shieldUntil = t; callout("BLOCKED!", red: false); Sound.shared.play(.shield); burst(at: heroChest, color: UIColor(hex: 0x7df9ff, alpha: 0.9), count: 60, speed: 7, size: 0.25, up: false)
        } else {
            heroHP -= damage; shake = max(shake, 0.7); Haptics.tap(.heavy); Sound.shared.play(.crash, volume: 0.6)
            burst(at: heroChest, color: UIColor(hex: 0xff2a1a, alpha: 0.9), count: 50, speed: 6, size: 0.25, up: false)
            let now = Date(); ui { $0.lastRun?.hurtAt = now }; callout("OUCH!", red: true)
            if heroHP <= 0 { heroHP = 0.5; downUntil = t + 1.4; callout("GET UP, BRUCE!", red: false) }      // he cannot lose here: down, and up again
        }
    }
    private func useSkill(_ k: Int) {
        let t = fightT
        guard k >= 0, k < LastRun.skills.count, t >= skillReady[k], t >= downUntil || k == 2 else { return }
        skillReady[k] = t + Float(LastRun.skills[k].cooldown)
        let now = Date(); ui { $0.lastRun?.skillAt[k] = now }
        switch k {
        case 0: heroAct = 0; heroActT = 0.25; fire(big: false, damage: LastRun.strikeDamage)
        case 1: heroAct = 1; heroActT = 0.7; fire(big: true, damage: LastRun.beamDamage); Sound.shared.play(.legend, volume: 0.6); shake = max(shake, 0.25)
        case 2: dodgeT = t; dodgeSide = Dice.bool() ? 1 : -1; Sound.shared.play(.whoosh, volume: 0.5); downUntil = min(downUntil, t)
        default: shieldUntil = t + 2.5; Sound.shared.play(.shield); ring(at: fightPos + V3(0, 0.05, 0), color: 0x7df9ff, to: 3)
        }
    }
    /// A blow from him, in the colour of what he wears.
    private func fire(big: Bool, damage: Float) {
        let c = wearing == .none ? 0xffe27a : wearing.glow
        shots.append(Shot(node: shotNode(c, size: big ? 0.7 : 0.3, dark: false), t: 0, len: big ? 0.4 : 0.32, from: heroChest + V3(0, 0.2, 0.4), to: { [unowned self] in self.demonChest }, mine: true, damage: damage, colour: c))
    }
    private func tickShots(_ dt: Float) {
        var keep: [Shot] = []
        for var s in shots {
            s.t += dt / s.len
            let e = min(1, s.t), to = s.to()
            s.node.simdPosition = s.from + (to - s.from) * e + V3(0, sin(e * .pi) * (s.mine ? 0.8 : 1.6), 0)
            if s.t >= 1 {
                s.node.removeFromParentNode()
                if s.mine {
                    demonHP -= s.damage; demonShake = max(demonShake, s.damage > 0.05 ? 1 : 0.35)
                    if fightStage == 3 || fightStage == 4 { demonHP = max(demonHP, 0.02) }      // (only the final move ends it)
                    burst(at: demonChest, color: UIColor(hex: s.colour, alpha: 0.95), count: s.damage > 0.05 ? 90 : 26, speed: s.damage > 0.05 ? 9 : 5, size: s.damage > 0.05 ? 0.4 : 0.25, up: false)
                    Sound.shared.play(s.damage > 0.05 ? .impact : .shield, volume: s.damage > 0.05 ? 0.8 : 0.3)
                    let now = Date(); ui { $0.lastRun?.hitAt = now }
                }
            } else { keep.append(s) }
        }
        shots = keep
    }
    private func shotNode(_ colour: UInt32, size: CGFloat, dark: Bool) -> SCNNode {
        let n = SCNNode(geometry: SCNSphere(radius: size))
        n.geometry?.materials = [dark ? Art.material(UIColor(white: 0.03, alpha: 1), lighting: .constant, emission: UIColor(hex: 0x6a0010), glow: 1) : Art.material(UIColor(hex: colour), lighting: .constant, emission: UIColor(hex: colour), glow: 2)]
        let trail = SCNParticleSystem(); trail.particleImage = Art.dot; trail.birthRate = 160; trail.particleLifeSpan = 0.3; trail.particleSize = size * 1.4; trail.particleColor = UIColor(hex: dark ? 0xff2a1a : colour)
        trail.blendMode = .additive; trail.emitterShape = SCNSphere(radius: size * 0.6); trail.particleVelocity = 0.2; trail.isLocal = false
        n.addParticleSystem(trail); n.castsShadow = false
        scene.rootNode.addChildNode(n); return n
    }
    private func callout(_ text: String, red: Bool) { let now = Date(); ui { $0.lastRun?.callout = text; $0.lastRun?.calloutRed = red; $0.lastRun?.calloutAt = now } }

    /// FINAL MOVE: every other Bruce, one in each outfit, comes out of the light round him in a ring; they leap together; every one of them
    /// strikes at once; and the demon is gone.
    private func tickFinal(_ dt: Float) {
        finalT += dt
        let t = finalT, others = LastRun.looks.filter { $0 != wearing }
        if team.count == 0 && t >= 0.05 { callout("ALL TOGETHER!", red: false); Sound.shared.play(.legend); Haptics.win() }
        if team.count < others.count, t >= 0.2 + Float(team.count) * 0.04 { addTeammate(others[team.count]) }      // one a frame, each in its own flash
        for (k, m) in team.enumerated() {
            let row = k / 9, i = k % 9, a = (Float(i) - 4) / 4 * 1.25, r: Float = 3 + Float(row) * 1.8
            let leap = t > 1.1 && t < 2.1 ? sin((t - 1.1) / 1.0 * .pi) * 2.6 : 0                  // all together: up
            m.node.simdPosition = fightPos + V3(sin(a) * r, Float(leap) + abs(sin(fightT * 6 + Float(k))) * 0.06, -cos(a) * r * 0.55 - 0.6)
            m.node.simdEulerAngles = V3(0, -a * 0.25, 0)
        }
        if t > 1.1 && t < 2.1 { heroHolder.simdPosition.y = fightPos.y + sin((t - 1.1) / 1.0 * .pi) * 2.6 }
        if t >= 2.0, t < 3.4 {                                              // every Bruce strikes at once
            if teamBeams.isEmpty {
                for m in [(heroHolder, wearing)] + team.map({ ($0.node, $0.look) }) {
                    let b = SCNNode(geometry: SCNCylinder(radius: 0.07, height: 1)); let c = m.1 == .none ? 0xffe27a : m.1.glow
                    b.geometry?.materials = [Art.material(UIColor(hex: c), lighting: .constant, emission: UIColor(hex: c), glow: 2)]; b.castsShadow = false; scene.rootNode.addChildNode(b); teamBeams.append(b)
                }
                Sound.shared.play(.legend); Sound.shared.play(.power); shake = max(shake, 0.5)
            }
            let target = demonChest
            for (k, b) in teamBeams.enumerated() {
                let from = (k == 0 ? heroHolder.simdPosition : team[k - 1].node.simdPosition) + V3(0, 1.3, 0), d = target - from, len = simd_length(d)
                b.simdPosition = from + d / 2; b.simdOrientation = simd_quatf(from: V3(0, 1, 0), to: d / max(0.001, len)); b.simdScale = V3(1 + 0.3 * sin(fightT * 40 + Float(k)), len, 1)
            }
            demonHP = max(0, 0.06 * (1 - (t - 2.0) / 1.4)); demonShake = 1
        }
        if t >= 3.4, demonState == 1 {                                      // and it is gone
            demonState = 2; demonHP = 0; demonHolder.isHidden = true; teamBeams.forEach { $0.removeFromParentNode() }; teamBeams = []
            let at = demonChest
            burst(at: at, color: UIColor(white: 1, alpha: 1), count: 220, speed: 16, size: 0.5, up: false); burst(at: at, color: UIColor(hex: 0xff1a3a, alpha: 0.9), count: 160, speed: 11, size: 0.45, up: false)
            ring(at: at, color: 0xffe27a, to: 16, time: 0.9); shake = 1.2; Sound.shared.play(.crash); Sound.shared.play(.firework); Haptics.win()
            callout("THE INNER DEMON IS GONE", red: false); ui { $0.lastRun?.hp = 0; $0.flash += 1 }
        }
        if t >= 5.2, !lastRunEnding { lastRunFinish() }
    }
    /// A Bruce in another of his outfits: him as he is this instant, dressed so, copied whole and set beside him.
    private func addTeammate(_ o: Outfit) {
        let made = spare.removeValue(forKey: o) ?? {                        // (made during the run; only if it never was - a quick test run - made here, at a stall's cost)
            let keep = wearing
            wearing = o; updateGear(riding: false)
            let t = teammate(o)
            wearing = keep; updateGear(riding: false)
            return t
        }()
        if heroJoints.isEmpty { hero.root.enumerateHierarchy { n, _ in if let k = n.name, !k.isEmpty, k != "body" { heroJoints[k] = n } } }
        for (k, j) in made.joints { if let h = heroJoints[k] { j.simdTransform = h.simdTransform } }      // in his pose of this instant
        let holder = SCNNode(); holder.addChildNode(made.node)
        teamNode.addChildNode(holder); team.append((holder, o))
        burst(at: fightPos + V3(0, 1, 0), color: UIColor(hex: o.glow, alpha: 0.95), count: 20, speed: 5, size: 0.22, up: true)
    }
    private var heroJoints: [String: SCNNode] = [:]
    /// Him in the outfit he has on, copied whole (a flattened copy lost his head and legs) with only what shows of him, nothing that moves of
    /// itself; and his joints, to pose it by.
    private func teammate(_ o: Outfit) -> (node: SCNNode, joints: [(String, SCNNode)]) {
        let copy = frozenHero(stripped: true)
        copy.simdScale = V3(1, 1, 1)                                        // (not Mega Bruce's size, if he was)
        var joints: [(String, SCNNode)] = []
        copy.enumerateHierarchy { n, _ in n.castsShadow = false; if let k = n.name, !k.isEmpty, k != "body" { joints.append((k, n)) } }
        return (copy, joints)
    }
    /// Him as he is this instant, copied whole - and with copies of his materials, so his own later changes of look (Game.styleHero
    /// works on the materials themselves) do not reach the copy.
    private func frozenHero(stripped: Bool = false) -> SCNNode {
        let copy = hero.root.clone()
        func strip(_ n: SCNNode) { n.removeAllParticleSystems(); n.constraints = nil; for c in n.childNodes { if c.isHidden { c.removeFromParentNode() } else { strip(c) } } }
        if stripped { strip(copy) }                                         // (what does not show taken off first: the rest copied the quicker)
        copy.enumerateHierarchy { n, _ in
            guard let g = n.geometry, let g2 = g.copy() as? SCNGeometry else { return }
            g2.materials = g.materials.map { m in
                let key = "\(ObjectIdentifier(m).hashValue).\(styledKey)"
                if let c = frozenMats[key] { return c }
                let c = (m.copy() as? SCNMaterial) ?? m; frozenMats[key] = c; return c
            }
            n.geometry = g2
        }
        return copy
    }
    private var frozenMats: [String: SCNMaterial] = [:]                     // (one copy of each of his materials per look: the clones in the same look share them)
    /// Before the Last Run gets going: every outfit's pieces and every look he can take handed to the renderer, so that putting each on
    /// (every two seconds) and the final move's crowd cost no shader compiling mid-run - a stall every time on a phone.
    private func prewarmLooks() {
        guard let view else { return }
        // (copies, never the nodes being drawn: SceneKit's prepare on a node in the live scene crashed it)
        var objs: [Any] = outfitBack.values.flatMap { $0 }.map { n -> SCNNode in let c = n.clone(); c.enumerateHierarchy { k, _ in k.isHidden = false }; return c }      // what he wears on his back
        if arena.childNodes.isEmpty { makeArena() }
        for n in [demonHolder, arena] { let c = n.clone(); c.enumerateHierarchy { k, _ in k.isHidden = false }; objs.append(c) }      // the demon and the ring it is fought on (a stall as it came down, else)
        let keep = wearing
        for o in Set(LastRun.looks.map { [.sketch, .pixelBruce, .hologram, .shadow, .glitch, .stick].contains($0) ? $0 : .none }) {      // him in each look that changes him, with every hat and cape on
            wearing = o; let c = frozenHero(); c.enumerateHierarchy { k, _ in k.isHidden = false }; objs.append(c)
        }
        wearing = keep
        let at = CFAbsoluteTimeGetCurrent()
        view.prepare(objs) { _ in NSLog("BR last run: looks ready in %.0f ms", (CFAbsoluteTimeGetCurrent() - at) * 1000) }
    }
    /// All of it taken away again.
    private func clearFight() {
        shots.forEach { $0.node.removeFromParentNode() }; shots = []
        teamBeams.forEach { $0.removeFromParentNode() }; teamBeams = []
        team.forEach { $0.node.removeFromParentNode() }; team = []; spare = [:]; snapNext = nil
        warnNode?.removeFromParentNode(); warnNode = nil; laserNode?.removeFromParentNode(); laserNode = nil; attack = nil
        demonHolder.isHidden = true; demonState = 0; arena.isHidden = true; world.root.isHidden = false
        fightStage = 0; fightT = 0; demonRage = 0; skillReady = [Float](repeating: 0, count: LastRun.skills.count); dodgeT = -9; shieldUntil = -9; downUntil = -9; heroHP = 1; demonHP = 1
        lock.lock(); pendingSkills = []; pendingFinal = false; lock.unlock()
    }
    #if DEBUG
    /// `-autopilot YES` in the Last Run: it fights for itself - strikes, beams, dodges what comes, and the final move.
    private func fightBot() {
        let t = fightT
        if fightStage == 1, t > 3.2, !guideRead { guideRead = true; ui { $0.lastRun?.guide = false } }      // (it reads the guide at once)
        if fightStage == 3 { pendingFinal = true; return }
        guard fightStage == 2 else { return }
        if let a = attack, a.hitAt - t < 0.35, t >= skillReady[2] { pendingSkills.append(2); return }
        if t >= skillReady[1] { pendingSkills.append(1) } else if t >= skillReady[0] { pendingSkills.append(0) }
        if attack != nil, t >= skillReady[3], Dice.unit() < 0.01 { pendingSkills.append(3) }
    }
    #endif

    // MARK: The paired cities' switch (Theme.pairs)

    /// He pressed the switch (or he has been long enough in one half: `switchAuto`): the other half is painted ahead (warm); once it is
    /// ready the transition starts (SwitchFX, its own for each pair) and, with the screen covered, the city becomes the other half where he
    /// stands (swapSwitch). Then the switch rests (`switchRest`).
    /// The switch button: the press is handed to the render thread, where the run and the city live (pressed on the main thread, it
    /// once read the course and the city being made ready while they were changing).
    func pressSwitch() { lock.lock(); pendingSwitch = true; lock.unlock() }
    /// The button with his outfit's power-up, pressed: it starts now, and the button is gone for the rest of the run.
    func pressPerk() { lock.lock(); pendingPerk = true; lock.unlock() }
    private func usePerk() {
        let now = CFAbsoluteTimeGetCurrent()
        guard phase == .playing, !paused, !runner.dead, !(now >= frozenFrom && now < frozenUntil), let p = perkReady else { return }      // (not behind a covered screen: it would run out unseen)
        perkReady = nil; runner.grant(p)
        #if DEBUG
        NSLog("BR perk used: %@ at %.1f s", p.name, runTime)
        #endif
        ui { $0.perk = -1 }
        DispatchQueue.main.async { Haptics.tap(.medium) }
    }
    private func switchHalf(auto: Bool = false) {
        guard phase == .playing, !paused, !inTunnel, switchTo == nil, let other = Theme.partner(Theme.current.place), auto || runTime >= switchAt, world.doors.isEmpty else { return }
        switchTo = other.rawValue; switchSwapAt = .infinity
        lock.lock(); let have = nextScenery?.0 == other.rawValue || warmingFor == other.rawValue || kept?.scenery.place == other; lock.unlock()
        if !have { warm(other.rawValue) }
        switchAsked = runTime
        if !auto { DispatchQueue.main.async { Haptics.tap(.medium) }; Records.add(.switches); daily(.switches) }      // (SWITCH IT UP and today's challenge count the ones he presses)
        Sound.shared.play(.whoosh, volume: 0.5)
    }
    static let switchRest: Float = 25, switchAuto: Float = 40
    private var switchAsked: Float = 0
    static let brokenReboot: Float = 1000                                   // Broken Game: how far it holds together before it crashes and reboots (it was 640: too quick)
    /// A frame of the switch: start the transition once the other half is ready, and swap halfway through it.
    private func tickSwitch() {
        guard let to = switchTo else {
            guard !lastRunOn, let other = Theme.partner(Theme.current.place), !inTunnel else { return }      // (the Last Run moves on by itself: tickLastRun)
            if !sameRun, runTime - switchSince >= Game.switchAuto { switchHalf(auto: true); return }      // he has stayed: the city changes by itself (not in a SAME RUN: it would change at another place for each player)
            lock.lock(); let busy = warmingFor == other.rawValue || nextScenery?.0 == other.rawValue || kept?.scenery.place == other; lock.unlock()
            if !busy && world.doors.isEmpty && runTime - switchSince > 2 { warm(other.rawValue) }      // the other half made ready quietly, so the switch is instant when he wants it
            return
        }
        if inTunnel || phase != .playing { switchTo = nil; return }
        if switchSwapAt == .infinity {
            lock.lock(); let ready = kept?.scenery.place.rawValue == to || (nextScenery?.0 == to && preparedFor == to)
            let coming = ready || warmingFor == to || nextScenery?.0 == to; lock.unlock()
            if !coming { warm(to) }                                         // what was being made ready for it was let go (a door passed by): again
            if !ready && runTime - switchAsked > 10 { switchTo = nil; switchAt = runTime; return }      // never stuck: after 10 s the button is his again
            guard ready else { return }
            let kind = SwitchFX.Kind.of(Theme.current.place)
            let now = CFAbsoluteTimeGetCurrent()
            switchSwapAt = now + SwitchFX.coverAt                           // (in real time: the transition runs in real time, Bullet Time or not)
            frozenFrom = now + SwitchFX.fullAt; frozenUntil = now + SwitchFX.liftAt      // while it is wholly covered the run stands still
            runner.shield(1.8)                                              // and while it comes over and goes, nothing he cannot see can hurt him
            ui { s in
                let show = SwitchFX.Show(kind: kind, toward: Theme.all[to].place, start: Date()); s.switchFX = show
                DispatchQueue.main.asyncAfter(deadline: .now() + SwitchFX.length) { if s.switchFX == show { s.switchFX = nil } }
            }
            NSLog("BR switch fx %@ to %@", "\(kind)", Theme.all[to].name)
        } else if CFAbsoluteTimeGetCurrent() >= switchSwapAt { swapSwitch(to) }
    }
    private func swapSwitch(_ to: Int) {
        world.switchCity(to: to, at: runner.pos.z)
        Theme.index = to; applyTheme(staged: true)
        Records.saw(.cities, to)
        switchTo = nil; switchSince = runTime; switchAt = runTime + Game.switchRest
        let t = Theme.current
        popup(t.icon + " " + T(t.name), -1)
        Sound.shared.play(.warp, volume: 0.5); Haptics.win()
        NSLog("BR switch to %@ at %dm", t.name, Int(runner.distance))
    }
    static let fastTest = UserDefaults.standard.bool(forKey: "fastTest")      // `-fastTest YES` (testing): every run is Fast Mode
    static let autoSwitch = UserDefaults.standard.bool(forKey: "autoSwitch")      // `-autoSwitch YES` (testing): the autopilot presses it whenever it can
    #if DEBUG
    /// Test driver, switched on with the launch argument `-autopilot YES`: plays the course itself and logs how each run ends,
    /// so the level generator can be checked for sections that cannot be cleared.
    static let autopilot = UserDefaults.standard.bool(forKey: "autopilot")
    static let stopAt = UserDefaults.standard.float(forKey: "stopAt")
    static let perkAt: Float = UserDefaults.standard.object(forKey: "perkAt") != nil ? UserDefaults.standard.float(forKey: "perkAt") : 4
    static var powersWere = ""
    static let weaveTest = UserDefaults.standard.bool(forKey: "weaveTest"), lateDodge = UserDefaults.standard.bool(forKey: "lateDodge")      // `-weaveTest YES`: self-play follows the weaving coin lines; `-lateDodge YES`: it leaves a wall's lane at the last moment (GAMEPLAY-10 tests)
    static let restartEvery = UserDefaults.standard.float(forKey: "restartEvery")      // `-restartEvery S`: self-play presses RESTART S seconds into each practice run
    static let weaveLook: Float = UserDefaults.standard.object(forKey: "weaveLook") != nil ? UserDefaults.standard.float(forKey: "weaveLook") : 0.12
    static let menuWait: Float = UserDefaults.standard.object(forKey: "menuWait") != nil ? UserDefaults.standard.float(forKey: "menuWait") : 0.5      // `-menuWait S`: self-play waits that long on the menu (time for the first city to be remade merged)
    static let testPower = UserDefaults.standard.string(forKey: "power").flatMap { Int($0) }.flatMap { Power(rawValue: $0) }
    static let introHold = UserDefaults.standard.float(forKey: "introAt"), openSettings = UserDefaults.standard.bool(forKey: "settings"), openGallery = UserDefaults.standard.bool(forKey: "gallery")
    static let testTier = UserDefaults.standard.integer(forKey: "tier")          // `-tier N`: which show `-handsome YES` starts (0 Handsome, 1 Super, 2 Legendary)
    static let tryIcon = UserDefaults.standard.string(forKey: "tryIcon").flatMap { Int($0) }
    static let testHandsome = UserDefaults.standard.bool(forKey: "handsome")
    static let testWord = UserDefaults.standard.string(forKey: "word").flatMap { Int($0) }       // `-word N`: start on word N (1 HANDSOME, 2 LEGENDARY)
    static let special: Bool = {
        World.moreSpecials = UserDefaults.standard.bool(forKey: "special"); World.moreFresh = UserDefaults.standard.bool(forKey: "fresh")
        World.far = UserDefaults.standard.float(forKey: "far")             // `-far N`: the pace and the course as they are N metres on
        if UserDefaults.standard.bool(forKey: "warp") { World.warpFrom = 60; World.warpChance = 0.6 }
        if let n = UserDefaults.standard.string(forKey: "outfit").flatMap({ Int($0) }), Outfit(rawValue: n) != nil {      // `-outfit N`: own and wear that one
            if n > 0 { var s = Shop.outfits; s.insert(n); Shop.outfits = s }
            Shop.outfit = n
        }
        if let n = UserDefaults.standard.string(forKey: "unownOutfit").flatMap({ Int($0) }) { var s = Shop.outfits; s.remove(n); Shop.outfits = s; if Shop.outfit == n { Shop.outfit = 0 } }      // `-unownOutfit N`
        if UserDefaults.standard.bool(forKey: "catchTest") { NSLog("BR catch test: %@", objcTry({ NSException(name: .genericException, reason: "test", userInfo: nil).raise() }) ? "not caught" : "caught") }      // `-catchTest YES`
        if let r = UserDefaults.standard.string(forKey: "realm") {          // `-realm heaven|hell`: that one, early and often
            World.warpFrom = 60; World.realmFrom = 60; World.warpChance = 0; World.heavenChance = r == "heaven" ? 0.6 : 0; World.hellChance = r == "hell" ? 0.6 : 0
            World.bruceChance = r == "bruce" ? 0.6 : 0
        }      // `-warp YES`: a time tunnel within the first few hundred metres
        if UserDefaults.standard.bool(forKey: "door") { World.doorFirst = 110; World.doorGap = 170...230 }  // `-door YES`: city doors early and often, and the autopilot goes through them
        if UserDefaults.standard.bool(forKey: "noDoors") { World.doorFirst = .infinity }      // `-noDoors YES` (testing): no city doors at all
        return World.moreSpecials
    }()      // `-special YES`
    static let seekDoors = UserDefaults.standard.bool(forKey: "door")
    static let lift = UserDefaults.standard.float(forKey: "lift")
    static let clumsy = UserDefaults.standard.bool(forKey: "clumsy")
    static let rideTest = UserDefaults.standard.bool(forKey: "ride")         // `-ride YES`: the autopilot jumps onto oncoming trains instead of dodging them       // `-clumsy YES`: after a few seconds he stops dodging, to check that runs really end
    private func autopilot() {
        if Game.autoSwitch && runTime > 8 { switchHalf() }      // (`-autoSwitch YES`)
        if practiceRun, Game.restartEvery > 0, runTime > Game.restartEvery { restartPractice(); return }
        if perkReady != nil && runTime > Game.perkAt { usePerk() }      // (his outfit's power-up: the test presses its button four seconds in - `-perkAt S`: S seconds in)
        let onNow = Power.timed.filter { runner.has($0) }.map(\.name).joined(separator: "+")      // (which powers are running, said when it changes: a stutter can be set against it)
        if onNow != Game.powersWere { Game.powersWere = onNow; NSLog("BR powers on: [%@] at %.1f s, %dm", onNow, runTime, Int(runner.distance)) }
        if Game.clumsy && runTime > 8 { return }
        if Game.testPower == .board && runner.has(.board) { return }       // let the hoverboard take a hit
        let p = runner.pos, v = runner.speed
        var want = runner.lane
        if let d = world.photoDrop, d.p.z > p.z, d.p.z - p.z < 45, let l = World.lanes.first(where: { abs(World.x($0) - d.p.x) < 0.5 }) { want = l }      // go and get a dropped photo
        if let d = world.itemDrop, d.p.z > p.z, d.p.z - p.z < 45, let l = World.lanes.first(where: { abs(World.x($0) - d.p.x) < 0.5 }) { want = l }       // or a legendary outfit
        if Game.weaveTest, let o = world.orbs.filter({ $0.weave > 0 && !$0.taken && $0.p.z > p.z && $0.p.z - p.z < max(2.5, v * Game.weaveLook) }).min(by: { $0.p.z < $1.p.z }) {      // (`-weaveTest YES`: along the weave)
            want = World.lanes.min { abs(World.x($0) - o.p.x) < abs(World.x($1) - o.p.x) } ?? want
        }
        if let w = world.walls.first(where: { $0.z1 > p.z + 2 && $0.z0 < p.z + 45 }) { want = w.side }
        if let b = world.roofs.first(where: { $0.isRail && $0.z1 > p.z && $0.z0 < p.z + 45 }) { want = Int((-(b.xMin + b.xMax) / 2 / World.lane).rounded()) }
        var wallRow: Float?
        for o in world.obstacles where !o.done && o.z1 > p.z - 0.6 {        // still alongside counts: do not cut in behind a wall too early
            let d = o.z0 - p.z, vv = v + o.closing                          // some things come to meet him: allow for it
            if d > v + 14 { break }
            if d > vv * 1.0 { continue }
            switch o.kind {
            case .wall where (o.why == "Ran into a shipping container" || o.why == "Ran into a train" || Game.rideTest && o.why == "Run over by a train") && abs(World.x(runner.lane) - o.x) < 0.5:      // a container or parked train in his lane: jump up onto it
                let rise = o.y1 - p.y
                if UserDefaults.standard.bool(forKey: "trainJump") { if d < vv * 0.2, d > 0, runner.grounded { runner.input(.up) }; break }      // `-trainJump YES`: one plain jump at every train, as a player might
                let ramped = { (x: Float) in self.world.roofs.contains { $0.kind == .top && abs(($0.xMin + $0.xMax) / 2 - x) < 0.5 && $0.z1 > p.z && abs($0.z1 - o.z0) < 30 } }
                if ramped(o.x) { break }                                    // a ramp up its tail: just run up it
                if rise > 1.7 {                                             // a train taller than a jump: take a lane with a ramp, or a clear one, if there is one near
                    let stuck = { (lane: Int) -> Bool in let x = World.x(lane); return !ramped(x) && self.world.obstacles.contains { $0.climb && !$0.done && abs($0.x - x) < 0.5 && $0.z1 > o.z0 - 4 && $0.z0 < o.z0 + 4 } }
                    if d > vv * 0.45, let alt = World.lanes.sorted(by: { abs($0 - runner.lane) < abs($1 - runner.lane) }).first(where: { !stuck($0) && abs($0 - runner.lane) <= 1 }), alt != runner.lane { want = alt; break }
                }
                if rise > 1.7 {                                             // ...if not, jump and flip
                    if d < vv * 0.42, d > 0, runner.grounded { runner.input(.up) }
                    else if !runner.grounded, runner.jumps == 1, runner.vy < 1.0, d > 0 { runner.input(.up) }
                } else if d < vv * 0.3, d > 0, runner.grounded { runner.input(.up) }
            case .wall:
                if let z = wallRow, abs(o.z0 - z) > 0.5 { continue }       // only the nearest row of walls matters right now
                wallRow = o.z0
                let blocked = { (lane: Int) in self.world.obstacles.contains { $0.kind == .wall && abs($0.z0 - o.z0) < 0.5 && abs(World.x(lane) - $0.x) < ($0.motion == nil ? 0.5 : $0.halfW + 0.9) } }
                if blocked(want), !Game.lateDodge || d < vv * 0.2 { want = World.lanes.sorted { abs($0 - runner.lane) < abs($1 - runner.lane) }.first { !blocked($0) } ?? want }      // (`-lateDodge YES`: only at the last moment)
            case .low:
                if o.why == "Ran into a train" { continue }                  // a train's nose: the train itself decides how to get up it
                if o.motion == nil, wallRow == nil, d > vv * 0.15 {               // a mixed row: step into its clear lane rather than jump, as a player would
                    let blocked = { (lane: Int) in self.world.obstacles.contains { !$0.done && ($0.kind == .wall || $0.kind == .low) && $0.motion == nil && abs($0.z0 - o.z0) < 1.2 && abs(World.x(lane) - $0.x) < 0.5 } }
                    if blocked(runner.lane), let free = World.lanes.sorted(by: { abs($0 - runner.lane) < abs($1 - runner.lane) }).first(where: { !blocked($0) && abs($0 - runner.lane) <= 1 }) { want = free; wallRow = o.z0; break }
                }
                if abs(World.x(runner.lane) - o.x) < o.halfW + (o.motion == nil ? 0 : 1.2), d < vv * 0.25, runner.grounded { runner.input(.up) }
            case .bar, .drone:
                if abs(World.x(want) - o.x) >= o.halfW + 0.3 && abs(p.x - o.x) >= o.halfW + 0.3 { break }      // (spec v2 G4: a hurdle in another lane is none of his business: no slide, and no dive that kills a jump over a crate)
                if d < vv * 0.3, runner.grounded, runner.slideT <= 0 { runner.input(.down) }
                else if d < vv * 0.32, !runner.grounded, runner.wall == nil, runner.vy > -17, p.y < o.y1 + 0.5, world.roof(atZ: o.z0, x: p.x) != nil { runner.input(.down) }      // in the air as it comes: dive, and land in a roll under it
            case .pad: break
            }
        }
        if want == runner.lane, wallRow == nil, let k = world.letters.first(where: { !$0.taken && $0.p.z > p.z && $0.p.z - p.z < v * 1.1 }) {
            want = Int((-k.p.x / World.lane).rounded())
            if k.p.y > p.y + 1.8, k.p.z - p.z < v * 0.3, runner.grounded, want == runner.lane { runner.input(.up) }
        }
        if want == runner.lane, wallRow == nil, let k = world.pickups.first(where: { !$0.taken && $0.p.z > p.z && $0.p.z - p.z < v * 1.1 }) { want = Int((-k.p.x / World.lane).rounded()) }
        if Game.seekDoors, wallRow == nil, let d = world.doors.first, d.z - p.z < v * 1.4 { want = d.lane }      // `-door YES`: it takes every door it can
        if runner.grinding, world.roofs.contains(where: { $0.isRail && $0.z1 > p.z + 1 && $0.z0 < p.z }) { want = runner.lane }      // never step off a rail half way along
        if want != runner.lane { runner.input(want > runner.lane ? .right : .left) }
        let ahead = world.roof(atZ: p.z + v * 0.06 + 0.25, x: p.x)
        if runner.grounded, ahead == nil, runner.wall == nil, !world.walls.contains(where: { $0.side == runner.lane && p.z > $0.z0 - 1 && p.z < $0.z1 }) { runner.input(.up) }
        if !runner.grounded, runner.wall == nil, runner.vy < -3, runner.jumps == 1, world.roof(atZ: p.z, x: p.x) == nil,
           let next = world.roofs.filter({ $0.z0 > p.z && $0.xMax - $0.xMin > 3 }).min(by: { $0.z0 < $1.z0 }), p.y < next.y + 0.5 { runner.input(.up) }
    }
    #endif

    static let tipSlow: Float = 1.8

    /// The moves the first runs never teach (Moves.swift): the first time one of them can be done, a card says how, with a moment of slow
    /// motion to try it in. One card at a time, never over a beginner's hint, and none in his first run.
    private func offerMoveTip(_ p: V3, quiet: Bool) {
        if let m = tipShown {
            if clock > tipUntil { tipShown = nil; ui { $0.moveTip = nil } }
            else if m == .wallKick, runner.wall == nil, tipSlowT <= 0 { tipUntil = min(tipUntil, clock + 0.5) }      // he is off the wall: nothing left to try
            return
        }
        guard !untaught.isEmpty, !lastRunOn, quiet, runs >= 2, runTime > 5, runTime - tipAt > 9, runner.realm == nil, !runner.flying, !runner.dead, runner.mantle == nil else { return }
        let r = runner, air = !r.grounded && r.wall == nil
        var c: [Stunt] = []
        if r.wall != nil { c.append(.wallKick) }
        if r.grounded, r.slideT > 0.4 { c.append(.backflip) }
        if r.grounded, world.obstacles.contains(where: { !$0.done && $0.kind == .low && $0.y1 - $0.y0 > 0.6 && $0.z0 - p.z > r.speed * 0.5 && $0.z0 - p.z < r.speed * 1.0 && abs(p.x - $0.x) < $0.halfW + 0.28 }) { c.append(.kong) }
        if !r.flying, world.walls.contains(where: { $0.z0 - p.z > r.speed * 0.9 && $0.z0 - p.z < r.speed * 1.7 }) { c.append(.wallRun) }
        if air, r.vy > 4, r.jumps < 2 { c.append(.twist); if Stunt.learned.contains(Stunt.twist.rawValue) { c.append(.corkscrew) } }
        if air, r.vy < -1, let roof = world.roof(atZ: p.z + r.speed * 0.35, x: p.x), p.y - roof.y > 2.2 { c.append(.dive) }
        guard let m = c.first(where: { untaught.contains($0) && $0.needsTip }) else { return }
        m.markTipped(); untaught.remove(m)
        tipShown = m; tipAt = runTime; tipUntil = clock + 4.2; tipSlowT = Game.tipSlow
        Haptics.tap(.light); NSLog("BR move tip %@ at %dm", m.rawValue, Int(r.distance))
        ui { $0.moveTip = m }
    }

    private func die(_ why: String) {
        if tipShown != nil { tipShown = nil; tipSlowT = 0; ui { $0.moveTip = nil } }
        NSLog("BR run %d ended: %@ at %dm, score %d, orbs %d, x%d", runs, why, Int(runner.distance), runner.score, runner.orbs, runner.multiplier)
        deathPos = V3(runner.pos.x, camY, runner.pos.z)
        trail.birthRate = 0; speedLines.birthRate = 0; sparks.birthRate = 0; coinSpark.birthRate = 0; jetFire.birthRate = 0
        burst(at: runner.pos + V3(0, 1, 0), color: UIColor(white: 1, alpha: 0.8), count: 30, speed: 4, size: 0.2, up: false)
        let said = T(why)
        fell = runner.falling
        hero.setFace("shock")                                               // the wipeout shows on his face: shock as it happens, then tears - or a grin for a new best
        lastChain = 0                                                       // the CHAIN capsule goes with the run (review, 2026-12-06)
        ui { $0.reason = said; $0.hint = nil; $0.rush = false; $0.powers = []; $0.danger = false; $0.handsome = false; $0.chain = 0 }
        go(.dying)
    }

    private func finishRun() {
        let d = UserDefaults.standard, orbs = runner.orbs, score = runner.score, metres = Int(runner.distance)
        let pr = practiceRun                                                // practice (or a SAME RUN already scored today) saves nothing
        let old = bestMetres(fast: fastRun), isBest = !pr && metres > old && metres > 0      // his best is how far he ran, on this run's own board (a Fast Mode run against Fast Mode's)
        let board = RunRecord(metres: metres, score: score, date: Date(), place: Theme.city(homeTheme), outfit: wearing.rawValue)
        let rank = pr ? nil : Leaderboard.add(board, to: fastRun ? .fast : .normal)      // by how far, not the score; the Moon's metres count too (his wish, 2026-10-27)
        if !pr { weeklyLeg() } else { weekCoins = 0; weekMetres = 0 }                                                  // THIS WEEK: the coins picked up in the week's city count twice, and how far he ran in it goes on its board
        let weekCity = Weekly.city(of: runWeek)
        let weekRank = weekMetres > 0 ? Leaderboard.add(RunRecord(metres: weekMetres, score: score, date: Date(), place: weekCity, outfit: wearing.rawValue), to: .week, week: runWeek) : nil
        if rank == 1 || weekRank == 1 { Task.detached(priority: .utility) { await WorldBoard.submit() } }      // a new best of his own goes to the world leaderboard
        #if DEBUG
        NSLog("BR week %@ (%@): +%d coins, %d m, rank %d", Weekly.key(of: runWeek), Theme.all[weekCity].name, weekCoins, weekMetres, weekRank ?? 0)
        #endif
        if weekCoins > 0 { let bonus = weekCoins; Shop.earn(bonus); ui { [weak self] _ in self?.toastNow(Theme.all[weekCity].icon + " " + String(format: T("%@ WEEK"), T(Theme.all[weekCity].name)) + ":  +" + bonus.formatted() + " " + T("coins") + " (×2)") } }
        overBest = isBest; fell = runner.falling
        if fell { heroHolder.isHidden = true }                              // a fall has no last scene: he is already gone
        else if !isBest {                                                   // a wipeout is taken one of five ways, never the same twice running
            repeat { lossAct = Int.random(in: 0..<Game.acts.count) } while lossAct == lastAct
            #if DEBUG
            if let n = UserDefaults.standard.string(forKey: "loss").flatMap({ Int($0) }), Game.acts.indices.contains(n) { lossAct = n }      // `-loss N`: always that one
            #endif
            lastAct = lossAct; boltIn = 0.9; boltT = 0
        }
        let act = Game.acts[lossAct]
        hero.setFace(isBest ? "smile" : act.face)
        if score > d.integer(forKey: "best") && !fastRun && !pr { d.set(score, forKey: "best") }      // (the best score is still kept, though nothing shows it now)
        if isBest { Sound.shared.play(.best); Haptics.win() } else { Sound.shared.play(.sad, volume: fell ? 0.6 : 0.9) }
        if !pr { Shop.earn(orbs) }                                          // every coin of the run goes into the wallet (none in practice)
        let runsBefore = Unlocks.runs
        Records.best(.bestRun, metres); Records.add(.totalDistance, metres); Records.add(.totalCoins, orbs); Records.add(.runs)      // for the achievements
        let runsNow = Unlocks.runs, opened = Unlocks.opened(from: runsBefore, to: runsNow)      // what this run opened (Unlocks.swift)
        ui { [weak self] s in
            s.runsDone = runsNow
            if !opened.isEmpty { self?.toastNow("🔓 " + T("NEW") + ": " + opened.map { T($0.name) }.joined(separator: " · ")); Sound.shared.play(.legend, volume: 0.6) }
        }
        daily(.coins, orbs); daily(.coinsDay, orbs); daily(.runs); daily(.words, runner.wordsDone)      // and for today's challenges: distance by Fast Mode counts only for its own one
        if fastRun { daily(.fastFar, metres) }
        else { let m = Int(runner.distance - cityFrom); daily(.cityRun, m, place: Theme.current.place); daily(.cityDay, m, place: Theme.current.place); daily(.runFar, metres); daily(.dayDistance, metres); daily(.score, score) }
        Records.best(.wordsInRun, runner.wordsDone); Records.best(.bestMult, runBestMult); Records.best(.longestRun, Int(runTime))
        for (k, n) in runCounts { Records.add(k, n) }; runCounts = [:]
        let ready = Achievement.claimable; ui { $0.claimable = ready }
        let wallet = Shop.coins
        DispatchQueue.main.async { [weak self] in self?.state.coins = wallet }
        let best = bestText(fast: fastRun), mood = isBest ? "🏆" : fell ? "🕳️" : act.mood, line = isBest ? "Bruce is proud of you" : fell ? "Bruce is long gone" : act.line      // (the run is on its board by now: the best includes it)
        ui { $0.title = isBest ? "NEW BEST!" : "WIPEOUT"; $0.resultText = metres.formatted() + " m"; $0.orbs = orbs; $0.metres = metres; $0.newBest = isBest; $0.bestText = best; $0.shortBy = isBest ? 0 : old - metres
             $0.metres = metres; $0.doorIn = -1; $0.mood = mood; $0.moodLine = line; $0.boardRank = rank }
        // The skill of the run, under the distance, and the best kept ("bestSkill"); today's SAME RUN (GAMEPLAY-10 A5, B1)
        let skill = runner.skill, bestSkill = d.integer(forKey: "bestSkill")
        if !pr && skill > bestSkill { d.set(skill, forKey: "bestSkill") }
        if sameRun && sameScored && Dice.dayNumber == sameDay { var t = Game.todaySameRun; t.best = max(t.best, metres); t.skill = max(t.skill, skill); Game.todaySameRun = t }
        let skillLine = String(format: T("%d close calls · %d threads · best chain x%d"), runner.closeCalls, runner.threads, runner.bestChain)
        let mode = sameRun ? T("SAME RUN") + " · " + Game.sameRunDate(sameDay) + (sameScored && Dice.dayNumber == sameDay ? "" : " · " + T("PRACTICE")) : practice != nil ? T("PRACTICE") + " · " + T("nothing saved") : ""
        ui { $0.skill = skill; $0.skillLine = skillLine; $0.modeLine = mode; $0.newBestSkill = !pr && skill > bestSkill && skill > 0 }
        NSLog("BR skill %d (best %d): %d close calls, %d threads, best chain x%d, mode '%@'", skill, pr ? bestSkill : max(skill, bestSkill), runner.closeCalls, runner.threads, runner.bestChain, mode)
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "showDrop") { ui { $0.droppedBox = false } }      // `-showDrop YES` (testing): the results as if a box had dropped
        #endif
        go(.over)
    }
}
