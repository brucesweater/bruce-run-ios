// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import Foundation
import CryptoKit

/// The coin economy. Every coin picked up on a run is kept in the wallet, and the wallet buys cities, photos and app icons.
/// A new player picks three cities to start with; the first 30 photos are open to everyone; three app icons (besides the original)
/// can be claimed free. Everything is kept on the phone (UserDefaults).
enum Shop {
    static let cityPrice = 3000, worldPrice = 2700, photoPrice = 300, iconPrice = 300      // (his prices, 2026-10-19; cities were 600, photos 50; the worlds 300 less, 2026-10-27)
    /// What a place costs: a world on its own (Place.world: the Moon, the Upside-Down City…) 2,700, a city 3,000 - and a double city,
    /// though its other half is a world, 3,000 (it is bought as its city).
    static func price(city i: Int) -> Int { Theme.all.indices.contains(i) && Theme.all[i].place.world && Theme.partner(i) == nil ? worldPrice : cityPrice }
    private static let paidForCity = 600                                    // what a city cost when the moves below were made: what they pay back
    static let freeCities = 3, freePhotos = 30, freeIconPicks = 3      // (photos: 45 until 2026-10-19 - cutFreePhotos)
    private static let d = UserDefaults.standard

    static var coins: Int { get { d.integer(forKey: "coins") } set { d.set(max(0, newValue), forKey: "coins") } }
    /// Set by his redemption code: the wallet never runs out.
    static var unlimited: Bool { get { d.bool(forKey: "coinsUnlimited") } set { d.set(newValue, forKey: "coinsUnlimited") } }
    /// Whether the first-launch guide has been through (and the starting cities picked).
    static var onboarded: Bool { get { d.bool(forKey: "onboarded") } set { d.set(newValue, forKey: "onboarded") } }

    static var cities: Set<Int> { get { pairCities(); return everything ? Set(Theme.all.indices) : set("ownedCities") } set { put(newValue, "ownedCities") } }
    /// Self-play test runs (`-autopilot`) own every city, so a door can lead anywhere.
    static var everything = false
    static var photos: Set<Int> { get { set("ownedPhotos") } set { put(newValue, "ownedPhotos"); Art.refreshOpenPhotos() } }      // and the course may now show it
    static var icons: Set<Int> { get { set("ownedIcons") } set { put(newValue, "ownedIcons") } }
    static var iconPicksUsed: Int { get { d.integer(forKey: "iconPicksUsed") } set { d.set(newValue, forKey: "iconPicksUsed") } }
    static var freeIconPicksLeft: Int { max(0, freeIconPicks + bonusIconPicks - iconPicksUsed) }      // (and the welcome week's)

    /// Whether he can run in a city now: his own, or THIS WEEK's (Weekly.swift: open to everyone for its week).
    static func canPlay(_ i: Int) -> Bool { ownsCity(i) || Weekly.isCity(i) }
    static func ownsCity(_ i: Int) -> Bool { i == Place.lastRun.rawValue ? LastRun.unlocked : everything || cities.contains(i) }      // (the Last Run's world is his once everything else is)
    static func ownsPhoto(_ i: Int) -> Bool { i < freePhotos || photos.contains(i) }
    /// The free photos went from 45 to 30 (his wish, 2026-10-19): a player from before keeps the fifteen he had, as his own. Runs once,
    /// at launch; a first launch (no guide done yet) is a new player, who never had them.
    static func cutFreePhotos() {
        guard !d.bool(forKey: "freePhotos30") else { return }
        d.set(true, forKey: "freePhotos30")
        if onboarded { photos = photos.union(30..<45) }
    }
    /// Photo 17 was taken out (his wish, 2026-10-18) and every photo after it moved up one number, so the bought ones move up too
    /// and each keeps its picture. Runs once.
    static func renumberPhotos() {
        guard d.integer(forKey: "photoNumbering") < 1 else { return }
        d.set(1, forKey: "photoNumbering")
        let old = set("ownedPhotos")
        if !old.isEmpty { put(Set(old.compactMap { $0 == 16 ? nil : $0 > 16 ? $0 - 1 : $0 }), "ownedPhotos") }
    }
    /// Eleven photos showing other people's marks big and clear (the President's seal, Iron Man, FIFA, TNT, the Charging Bull, the
    /// Apple logo, WWE, Running Man) were taken out (his wish, 2026-10-25; the files are in Removed/2026-10-25-photos-with-logos) and
    /// every photo after each moved up, so the ones he owns and the one on his profile move with them; one of them he owned pays back
    /// 50 coins, as a photo he already has does from a box. Runs once, after the cuts before it.
    static let photosTakenOut2 = [3, 43, 48, 64, 65, 78, 80, 83, 119, 121, 140]      // (0 = g01, as they were numbered)
    static func renumberPhotos2() {
        guard d.integer(forKey: "photoNumbering") < 2 else { return }
        d.set(2, forKey: "photoNumbering")
        func move(_ i: Int) -> Int? { photosTakenOut2.contains(i) ? nil : i - photosTakenOut2.filter { $0 < i }.count }
        let old = set("ownedPhotos")
        if !old.isEmpty {
            put(Set(old.compactMap(move)), "ownedPhotos")
            coins += old.filter { photosTakenOut2.contains($0) && $0 >= freePhotos }.count * PhotoBox.duplicateCoins
        }
        if d.object(forKey: "profilePhoto") != nil { let p = d.integer(forKey: "profilePhoto"); d.set(p < 0 ? -1 : move(p) ?? -1, forKey: "profilePhoto") }
        Art.refreshOpenPhotos()                                             // (the course hangs the ones he has, by their new numbers)
    }
    /// Four more with company logos (Berkshire Hathaway, NVIDIA, Google, Spider-Man: g48, g70, g125, g143) were taken out (his wish,
    /// 2026-10-27; Removed/2026-10-27-photos-with-logos), the same way. The gift was at 143 (g144) then - or still at 133 in a save from
    /// before the ten photos of 2026-10-25 came in (no `giftPhoto` yet: moveGift had not run) - and is at 139 (g140) after; `giftPhoto`
    /// goes with it. Runs once, after renumberPhotos2 and before moveGift.
    static let photosTakenOut3 = [47, 69, 124, 142]                         // (0 = g01, as they were numbered on 2026-10-27)
    static func renumberPhotos3() {
        guard d.integer(forKey: "photoNumbering") < 3 else { return }
        d.set(3, forKey: "photoNumbering")
        let gift = d.object(forKey: "giftPhoto") == nil ? 133 : d.integer(forKey: "giftPhoto")
        func move(_ i: Int) -> Int? {
            let j = i == gift ? 143 : i                                     // (the gift: where it was on 2026-10-27)
            return photosTakenOut3.contains(j) ? nil : j - photosTakenOut3.filter { $0 < j }.count
        }
        let old = set("ownedPhotos")
        if !old.isEmpty {
            put(Set(old.compactMap(move)), "ownedPhotos")
            coins += old.filter { $0 != gift && photosTakenOut3.contains($0) && $0 >= freePhotos }.count * PhotoBox.duplicateCoins
        }
        if d.object(forKey: "profilePhoto") != nil { let p = d.integer(forKey: "profilePhoto"); d.set(p < 0 ? -1 : move(p) ?? -1, forKey: "profilePhoto") }
        d.set(143 - photosTakenOut3.count, forKey: "giftPhoto")
        Art.refreshOpenPhotos()
    }
    /// New photos go in before the Last Run's gift (the gallery's last, Gallery.gift), so the gift moves to the end each time: if he
    /// has it, or it is on his profile, it moves with it (the number it leaves is a new photo now). `giftPhoto` keeps where it was:
    /// 133 (g134) from renumberPhotos2 until the first new ones came in, 2026-10-25. Runs at launch, after the renumberings; one
    /// that takes photos out from now on moves `giftPhoto` with the rest.
    static func moveGift() {
        let was = d.object(forKey: "giftPhoto") == nil ? 133 : d.integer(forKey: "giftPhoto")
        guard was != Gallery.gift else { return }
        d.set(Gallery.gift, forKey: "giftPhoto")
        var owned = set("ownedPhotos")
        if owned.remove(was) != nil { owned.insert(Gallery.gift); put(owned, "ownedPhotos") }
        if d.object(forKey: "profilePhoto") != nil, d.integer(forKey: "profilePhoto") == was { d.set(Gallery.gift, forKey: "profilePhoto") }
        Art.refreshOpenPhotos()
    }
    /// Hong Kong, Pixel World and Bruce's Room were taken out (his wish, 2026-10-18) and every city after each moved up, so the ones
    /// he owns, the one he picked and the ones he has run in move with them; a city he had bought and lost is paid back. Runs once,
    /// before anything reads a city's number (Theme.index calls it).
    static func renumberCities() {
        guard d.integer(forKey: "cityNumbering") < 1 else { return }
        d.set(1, forKey: "cityNumbering")
        func move(_ i: Int) -> Int? { i == 9 || i == 16 || i == 17 ? nil : i < 9 ? i : i < 16 ? i - 1 : i == 18 ? 15 : i - 3 }
        let owned = set("ownedCities")
        if !owned.isEmpty { put(Set(owned.compactMap(move)), "ownedCities"); coins += owned.filter { move($0) == nil }.count * paidForCity }
        if let seen = d.array(forKey: "rec.cities") as? [Int] { d.set(seen.compactMap(move), forKey: "rec.cities") }
        if d.object(forKey: "theme") != nil { d.set(move(d.integer(forKey: "theme")) ?? 0, forKey: "theme") }
    }
    /// Then Seoul and Dezhou went too (2026-10-19): the same again, for the numbers after the first renumbering. Runs once, after it.
    static func renumberCities2() {
        guard d.integer(forKey: "cityNumbering") < 2 else { return }
        d.set(2, forKey: "cityNumbering")
        func move(_ i: Int) -> Int? { i == 7 || i == 8 ? nil : i < 7 ? i : i - 2 }
        let owned = set("ownedCities")
        if !owned.isEmpty { put(Set(owned.compactMap(move)), "ownedCities"); coins += owned.filter { move($0) == nil }.count * paidForCity }
        if let seen = d.array(forKey: "rec.cities") as? [Int] { d.set(seen.compactMap(move), forKey: "rec.cities") }
        if d.object(forKey: "theme") != nil { d.set(move(d.integer(forKey: "theme")) ?? 0, forKey: "theme") }
    }
    /// Paired places became one city each (Theme.pairs, 2026-10-19): owning either half now owns both, and a city bought twice pays one
    /// back. Each pair is merged once: `cityPairs` 1 meant the first two were done; it now holds how many pairs are (counted from 2).
    private static var pairsChecked = false
    static func pairCities() {
        guard !pairsChecked else { return }
        pairsChecked = true
        let v = d.integer(forKey: "cityPairs"), done = v == 0 ? 0 : v == 1 ? 2 : v
        guard done < Theme.pairs.count else { return }
        d.set(Theme.pairs.count, forKey: "cityPairs")
        var owned = set("ownedCities")
        for (a, b) in Theme.pairs[done...] {
            let hasA = owned.contains(a.rawValue), hasB = owned.contains(b.rawValue)
            if hasA && hasB { coins += paidForCity }
            if hasA || hasB { owned.insert(a.rawValue); owned.insert(b.rawValue) }
        }
        put(owned, "ownedCities")
    }
    static func ownsIcon(_ i: Int) -> Bool { i == 0 || icons.contains(i) }       // the original icon is always his

    static func canAfford(_ price: Int) -> Bool { unlimited || coins >= price }
    /// Takes the price from the wallet if it holds enough. With unlimited coins nothing is taken.
    static func pay(_ price: Int) -> Bool {
        if unlimited { return true }
        guard coins >= price else { return false }
        coins -= price; return true
    }
    static func earn(_ n: Int) { if n > 0 { coins += n } }

    /// Codes are matched without regard to case or spaces.
    /// A secret word, typed as a code: WAY TO HOME (Achievements.swift).
    static func isHomeCode(_ code: String) -> Bool {
        SHA256.hash(data: Data(code.lowercased().filter { !$0.isWhitespace }.utf8)).map { String(format: "%02x", $0) }.joined() == "1065508b66a3fee278bc9e049756e24bc8884d54c0a07186288ec6b53d302bd2"
    }
    /// The gift codes he hands out. Kept here only as SHA-256 hashes, so the codes
    /// cannot be read out of the app. Matched without regard to case, spaces or dashes. Each works once on a phone - but EVERYTHING,
    /// his own, may be entered again (it only ever tops things up).
    enum Gift: Equatable {
        case everything                                                     // every city, photo, icon and outfit, every achievement, every upgrade at the top, unlimited coins
        case starterPack                                                    // a city or world of his choice, an app icon, a normal outfit, and a Super Box
        case cityPick                                                       // a city or world of his choice
        case legendaryPick                                                  // a legendary outfit of his choice
        case coins(Int)
        case outfit(Int)                                                    // one outfit, by its number: the hidden CEO BRUCE (Outfit.secret), which nothing else gives
    }
    /// The App Store version's codes are left out of the public source. To add one of your own, put in the SHA-256 of the code in lower
    /// case with letters and digits only:  printf 'mycode' | shasum -a 256
    private static let gifts: [String: Gift] = [:]
    /// The gift a code is for (and its key, to mark it used), if it is one.
    static func gift(_ code: String) -> (key: String, gift: Gift)? {
        let c = code.lowercased().filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) }
        let key = SHA256.hash(data: Data(c.utf8)).map { String(format: "%02x", $0) }.joined()
        return gifts[key].map { (key, $0) }
    }
    static func giftUsed(_ key: String) -> Bool { (d.array(forKey: "giftsUsed") as? [String] ?? []).contains(key) }
    static func useGift(_ key: String) { var a = d.array(forKey: "giftsUsed") as? [String] ?? []; if !a.contains(key) { a.append(key) }; d.set(a, forKey: "giftsUsed") }

    private static func set(_ key: String) -> Set<Int> { Set(d.array(forKey: key) as? [Int] ?? []) }
    private static func put(_ s: Set<Int>, _ key: String) { d.set(s.sorted(), forKey: key) }
}
