// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// The worlds that came after the cities - the Great Wave, Moon Base, Ink Mountains, Glass World, the Upside-Down City, Broken Game and the rest -
// each painted in its own file (UkiyoE, Moon, InkWash, Glass, UpsideDown, Broken). Here is where the rest of the game asks for their
// pictures, so that every place that knows about cities needs only one line for all of them.

extension Place {
    /// A sky of its own painting rather than a photograph: the Starry Night and everything after it.
    var painted: Bool { rawValue >= Place.starryNight.rawValue }
    /// Drawn or printed: lit flat, with no shading at all.
    var flat: Bool { self == .lineCity || self == .ukiyoe || self == .inkWash || self == .blueprint || self == .silhouette }
    /// One of the worlds painted in their own files.
    var world: Bool { rawValue >= Place.ukiyoe.rawValue }
}

extension Art {
    static func worldSky(_ p: Place) -> UIImage {
        switch p {
        case .ukiyoe: return ukSky()
        case .moon: return moonSky()
        case .inkWash: return inkSky()
        case .glass: return glassSky()
        case .upsideDown: return udSky()
        case .broken: return brokenSky()
        case .tube: return tubeSky()
        case .song: return songSky()
        case .timeTravel: return timeSky()
        case .blueprint: return blueprintSky()
        case .silhouette: return silhouetteSky()
        case .thermal: return thermalSky()
        case .comic: return comicSky()
        case .lastRun: return lastRunSky()
        case .lineCity: return lineSky()
        default: return blank
        }
    }
    static func worldLight(_ p: Place) -> UIImage {
        switch p {
        case .ukiyoe: return ukLight()
        case .moon: return moonLight()
        case .inkWash: return inkLight()
        case .glass: return glassLight()
        case .upsideDown: return udLight()
        case .broken: return brokenLight()
        case .tube: return tubeLight()
        case .song: return songLight()
        case .timeTravel: return timeLight()
        case .blueprint: return blueprintLight()
        case .silhouette: return silhouetteLight()
        case .thermal: return thermalLight()
        case .comic: return comicLight()
        case .lastRun: return lastRunLight()
        default: return lineLight()
        }
    }
    /// The names its sky and light are kept under, so a run that leaves the world can let them go.
    static func worldKeys(_ p: Place) -> [String] {
        switch p {
        case .ukiyoe: return ["ukisky", "ukilight"]
        case .moon: return ["moonsky", "moonlight"]
        case .inkWash: return ["inksky", "inklight"]
        case .glass: return ["glasssky", "glasslight"]
        case .upsideDown: return ["udsky", "udlight"]
        case .broken: return ["brokensky", "brokenlight"]
        case .tube: return ["tubesky", "tubelight"]
        case .song: return ["songsky", "songlight"]
        case .timeTravel: return ["timesky", "timelight"]
        case .blueprint: return ["bpsky", "bplight"]
        case .silhouette: return ["silsky", "sillight"]
        case .thermal: return ["thsky", "thlight"]
        case .comic: return ["cmsky", "cmlight"]
        case .lastRun: return ["lrsky", "lrlight", "lrground"]
        default: return []
        }
    }
    static let worldKeyPrefixes = ["ukisky", "moonsky", "inksky", "glasssky", "udsky", "brokensky", "tubesky", "songsky", "timesky", "bpsky", "silsky", "thsky", "cmsky", "lrsky", "lrground"]
    static func worldFacade(_ p: Place, _ v: Int, lit: Bool) -> UIImage? {
        switch p {
        case .ukiyoe: return lit ? blank : ukFacade(v)
        case .moon: return moonFacade(v, lit: lit)
        case .inkWash: return lit ? blank : inkFacade(v)
        case .glass: return glassFacade(v, lit: lit)
        case .upsideDown: return udFacade(v, night: udNight, lit: lit)
        case .broken: return lit ? blank : brokenFacade(v)
        case .tube: return tubeFacade(v, lit: lit)
        case .song: return songFacade(v, lit: lit)
        case .timeTravel: return lit ? blank : timeStrata()
        case .blueprint: return lit ? blank : blueprintFacade(v)
        case .silhouette: return silhouetteBlack
        case .thermal: return lit ? blank : thermalFacade(v)
        case .comic: return lit ? blank : comicFacade(v)
        case .lastRun: return lastRunFacade(v, lit: lit)
        default: return nil
        }
    }
    static func worldHorizon(_ p: Place, lit: Bool) -> UIImage? {
        switch p {
        case .ukiyoe: return lit ? clearPixel : ukHorizon()
        case .moon: return moonHorizon(lit: lit)
        case .inkWash: return lit ? clearPixel : inkHorizon()
        case .glass: return glassHorizon(lit: lit)
        case .upsideDown: return clearPixel                             // the other city is the skyline
        case .broken: return lit ? clearPixel : brokenHorizon()
        case .tube: return clearPixel                                   // nothing beyond the tube's wall
        case .song: return songHorizon(lit: lit)
        case .timeTravel: return timeHorizon(lit: lit)
        case .blueprint: return lit ? clearPixel : blueprintHorizon()
        case .silhouette: return lit ? clearPixel : silhouetteHorizon()
        case .thermal: return thermalHorizon(lit: lit)
        case .comic: return comicHorizon(lit: lit)
        case .lastRun: return lastRunHorizon(lit: lit)
        default: return nil
        }
    }
    static func worldDeck(_ p: Place) -> UIImage? {
        switch p {
        case .ukiyoe: return ukDeck()
        case .moon: return moonDeck()
        case .inkWash: return inkDeck()
        case .glass: return glassDeck()
        case .upsideDown: return udDeck(night: udNight)
        case .broken: return brokenDeck()
        case .tube: return tubeDeck()
        case .song: return songDeck()
        case .timeTravel: return timeDeck()
        case .blueprint: return blueprintDeck()
        case .silhouette: return silhouetteDeck()
        case .thermal: return thermalDeck()
        case .comic: return comicDeck()
        case .lastRun: return lastRunDeck()
        default: return nil
        }
    }
    static func worldGround(_ p: Place) -> UIImage? {
        switch p {
        case .ukiyoe: return ukSea
        case .moon: return moonGround
        case .inkWash: return inkGround
        case .glass: return glassGround
        case .upsideDown: return udGround(night: false)
        case .broken: return brokenGround
        case .tube: return tubeGround
        case .song: return songGround
        case .timeTravel: return timeGround
        case .blueprint: return blueprintGround
        case .silhouette: return silhouetteBlack
        case .thermal: return thermalGround
        case .comic: return comicGround
        case .lastRun: return lastRunGround
        default: return nil
        }
    }
    static func worldCrate(_ p: Place) -> UIImage? {
        switch p {
        case .ukiyoe: return ukCrate()
        case .moon: return moonCrate()
        case .inkWash: return inkCrate()
        case .glass: return glassCrate()
        case .upsideDown: return udCrate(night: udNight)
        case .broken: return brokenCrate()
        case .tube: return tubeCrate()
        case .song: return songCrate()
        case .timeTravel: return timeCrate()
        case .blueprint: return blueprintCrate()
        case .silhouette: return silhouetteCrate()
        case .thermal: return thermalCrate()
        case .comic: return comicCrate()
        case .lastRun: return lastRunCrate()
        default: return nil
        }
    }
    static func worldWall(_ p: Place, lit: Bool) -> UIImage? {
        switch p {
        case .ukiyoe: return lit ? blank : ukWall()
        case .moon: return moonWall(lit: lit)
        case .inkWash: return lit ? blank : inkWall()
        case .glass: return glassWall(lit: lit)
        case .upsideDown: return udWall(night: udNight, lit: lit)
        case .broken: return lit ? blank : brokenWall()
        case .tube: return tubeWall(lit: lit)
        case .song: return songWall(lit: lit)
        case .timeTravel: return timeWall(lit: lit)
        case .blueprint: return lit ? blank : blueprintWall()
        case .silhouette: return lit ? blank : silhouetteWall()
        case .thermal: return thermalWall(lit: lit)
        case .comic: return comicWall(lit: lit)
        case .lastRun: return lastRunWall(lit: lit)
        default: return nil
        }
    }
    /// What the course itself is built of, where a world has its own (the sides of its blocks): Tube World's floating platforms.
    static func worldCourse(_ p: Place, _ v: Int) -> UIImage? {
        switch p {
        case .tube: return tubeHull()
        case .song: return songRiser()
        case .timeTravel: return timeStrata()
        case .blueprint: return blueprintSection()
        case .silhouette: return silhouetteBlack
        case .thermal: return thermalSlab()
        case .comic: return comicSlab()
        default: return nil
        }
    }
    /// Sets a material up the way the world shows its pictures: flat for prints and paintings, unsmoothed for pixels.
    static func worldStyle(_ m: SCNMaterial, _ p: Place) {
        if p.flat { m.lightingModel = .constant; m.normal.contents = nil }
        if p == .glass { glassFinish(m) }                                   // Glass World: everything a mirror of the sky
        if p == .broken { glitchify(m) }                                    // Broken Game: it falls apart as he runs
    }
}
