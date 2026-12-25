// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// The thirteen cities and five worlds: New York, Tokyo, Des Moines, Beijing, Paris, London, Cairo, Seoul, Dezhou, Hong Kong - the Starry Night, a city painted
// rather than built (Starry.swift) - Code City, made of falling green code (CodeCity.swift) - and Line City, drawn in black ink on white paper (LineCity.swift). Each is a real place rather than a colour scheme: its own buildings, skyline and landmarks, rooftop furniture,
// its own look for every obstacle, two obstacles found nowhere else, and its own weather. Each also has two "looks" - how the place
// is when a run starts and how it is far into the run - and the game drifts from the first to the second with distance.

enum Place: Int { case newYork, tokyo, desMoines, beijing, paris, london, cairo, starryNight, codeCity, lineCity, ukiyoe, moon, inkWash, glass, upsideDown, broken, tube, song, timeTravel, blueprint, silhouette, thermal, comic, lastRun }      // (append only: saves keep places by number)

/// One moment of a city's day: sky, light, haze and how the buildings are tinted.
struct Look {
    let sky: [(CGFloat, UInt32)]            // gradient from straight up (0) to below the horizon (1); the horizon is at 0.5
    let stars: Bool
    let fog, ambient, sun, building, skyline, cloud: UInt32
    let ambientI, sunI: Float               // strength of the fill light and of the sun
    let glow: Float                         // how brightly the windows burn
    let night: Float                        // 0 day ... 1 night: brings out the moon, searchlights and fireworks
    let sunDisc: Float                      // how much of the low sun shows
}

enum Weather { case clear, rain, drizzle, petals, fireflies, sand, fluff, stardust, code, rising, glitch, glitter, motes, notes, holo, embers, heat, speed }

struct Theme {
    let name: String, icon: String, place: Place
    let a: Look, b: Look
    let roof: UInt32, line: UInt32          // the rooftops he runs on, and their lane markings
    let trim: UInt32                        // parapets and posts
    let weather: Weather
    let fogStart: CGFloat, fogEnd: CGFloat

    static var index: Int = { Shop.renumberCities(); Shop.renumberCities2(); return min(all.count - 1, max(0, UserDefaults.standard.integer(forKey: "theme"))) }()
    static var current: Theme { all[index] }

    static let all: [Theme] = [
        Theme(name: "NEW YORK", icon: "🗽", place: .newYork,
              a: Look(sky: [(0, 0x23357e), (0.3, 0x7a5aa6), (0.42, 0xf08a6e), (0.485, 0xffc46b), (0.5, 0xffe2a0), (0.53, 0xd98a78), (1, 0x5a4a66)], stars: false,
                      fog: 0xe89a7c, ambient: 0xffe1cc, sun: 0xfff0dc, building: 0xffffff, skyline: 0xc79aa6, cloud: 0xffc7a8, ambientI: 640, sunI: 880, glow: 0.3, night: 0, sunDisc: 1),
              b: Look(sky: [(0, 0x05060f), (0.34, 0x0d1230), (0.47, 0x2a1d5a), (0.5, 0x5a2a6e), (0.53, 0x1a1636), (1, 0x06070f)], stars: true,
                      fog: 0x141737, ambient: 0x9fb0ff, sun: 0xc4d4ff, building: 0xdfe0f2, skyline: 0x474c7c, cloud: 0x4a5488, ambientI: 520, sunI: 640, glow: 1.8, night: 1, sunDisc: 0),
              roof: 0x6a6f80, line: 0xffffff, trim: 0x8d93a6, weather: .clear, fogStart: 70, fogEnd: 240),

        Theme(name: "TOKYO", icon: "🗼", place: .tokyo,
              a: Look(sky: [(0, 0x02030c), (0.3, 0x0b0a2e), (0.44, 0x3c1173), (0.495, 0xff4fb0), (0.51, 0x7a2a9a), (0.54, 0x150a33), (1, 0x05040f)], stars: true,
                      fog: 0x1c0d42, ambient: 0xb8a4ff, sun: 0xd0c0ff, building: 0xffffff, skyline: 0x8a6ad0, cloud: 0x6a3fa8, ambientI: 600, sunI: 560, glow: 2.3, night: 1, sunDisc: 0),
              b: Look(sky: [(0, 0x01020a), (0.3, 0x06102e), (0.45, 0x0f3a7a), (0.495, 0x35e0ff), (0.51, 0x1a5a9a), (0.54, 0x081a33), (1, 0x03050f)], stars: true,
                      fog: 0x0b1f42, ambient: 0xa0c4ff, sun: 0xb5d5ff, building: 0xeaf2ff, skyline: 0x5a8ad0, cloud: 0x3f6aa8, ambientI: 600, sunI: 560, glow: 2.5, night: 1, sunDisc: 0),
              roof: 0x45455f, line: 0xff7ad0, trim: 0x2a2f42, weather: .rain, fogStart: 60, fogEnd: 220),

        Theme(name: "DES MOINES", icon: "🌽", place: .desMoines,
              a: Look(sky: [(0, 0x2a5aa8), (0.3, 0x6fa0d8), (0.43, 0xffd08a), (0.49, 0xffe9b0), (0.5, 0xfff3c8), (0.53, 0xe0b070), (1, 0x7a7a4a)], stars: false,
                      fog: 0xf0d49a, ambient: 0xfff0d8, sun: 0xffe2b0, building: 0xffffff, skyline: 0xf2dcb4, cloud: 0xffe6c0, ambientI: 660, sunI: 860, glow: 0.2, night: 0, sunDisc: 1),
              b: Look(sky: [(0, 0x030614), (0.33, 0x0a1638), (0.46, 0x24386a), (0.5, 0x6a5a7a), (0.53, 0x1a2030), (1, 0x080a10)], stars: true,
                      fog: 0x121c38, ambient: 0xa8b8ff, sun: 0xc8d4ff, building: 0xdde0f0, skyline: 0x55628c, cloud: 0x44507c, ambientI: 520, sunI: 620, glow: 1.7, night: 1, sunDisc: 0),
              roof: 0x7c7668, line: 0xffe08a, trim: 0x9a2f2a, weather: .fireflies, fogStart: 80, fogEnd: 270),

        Theme(name: "BEIJING", icon: "🏮", place: .beijing,
              a: Look(sky: [(0, 0x4a5aa8), (0.3, 0xb08ac8), (0.44, 0xffb89a), (0.5, 0xffe6c0), (0.53, 0xe0a080), (1, 0x8a6a70)], stars: false,
                      fog: 0xf2c0a0, ambient: 0xffeee0, sun: 0xfff0e0, building: 0xffffff, skyline: 0xe0b0a0, cloud: 0xffd8c8, ambientI: 660, sunI: 800, glow: 0.3, night: 0, sunDisc: 0.9),
              b: Look(sky: [(0, 0x0d0620), (0.32, 0x241047), (0.46, 0x6a2a5a), (0.5, 0xe07a5a), (0.53, 0x3a1638), (1, 0x0f0718)], stars: true,
                      fog: 0x2a1030, ambient: 0xd8b0ff, sun: 0xffc8c0, building: 0xf0d8e0, skyline: 0x7a4a6a, cloud: 0x7a3f68, ambientI: 540, sunI: 600, glow: 1.9, night: 1, sunDisc: 0),
              roof: 0x6f6a72, line: 0xffd27a, trim: 0xa63228, weather: .petals, fogStart: 70, fogEnd: 240),

        Theme(name: "PARIS", icon: "🥐", place: .paris,
              a: Look(sky: [(0, 0x4a4f9a), (0.3, 0x9a84c8), (0.43, 0xf5b0b8), (0.495, 0xffe0c0), (0.53, 0xd8a0a8), (1, 0x7a6a80)], stars: false,
                      fog: 0xe8c0c8, ambient: 0xfff0ee, sun: 0xffeedd, building: 0xffffff, skyline: 0xe0c4d0, cloud: 0xffd8d8, ambientI: 660, sunI: 800, glow: 0.35, night: 0.1, sunDisc: 0.9),
              b: Look(sky: [(0, 0x040818), (0.32, 0x0c1840), (0.46, 0x2a3a7a), (0.5, 0xd8a060), (0.53, 0x2a2440), (1, 0x0a0a14)], stars: true,
                      fog: 0x18203e, ambient: 0xb0b8ff, sun: 0xffd8b0, building: 0xe8e0e8, skyline: 0x6a6a9a, cloud: 0x4a4a78, ambientI: 540, sunI: 600, glow: 2.0, night: 1, sunDisc: 0),
              roof: 0x6a7480, line: 0xf5e6c8, trim: 0x556270, weather: .petals, fogStart: 70, fogEnd: 250),

        Theme(name: "LONDON", icon: "💂", place: .london,
              a: Look(sky: [(0, 0x5a6a80), (0.35, 0x8a98aa), (0.47, 0xc0c8d0), (0.5, 0xd8dce0), (0.53, 0xa8b0b8), (1, 0x70787f)], stars: false,
                      fog: 0xb8c0c8, ambient: 0xe8eef4, sun: 0xf0f0f0, building: 0xffffff, skyline: 0xc4ccd6, cloud: 0xd8dde2, ambientI: 700, sunI: 480, glow: 0.6, night: 0.2, sunDisc: 0.15),
              b: Look(sky: [(0, 0x05070c), (0.33, 0x10182a), (0.46, 0x2a3040), (0.5, 0x8a6a40), (0.53, 0x2a2420), (1, 0x0a0a0c)], stars: false,
                      fog: 0x2c2a2c, ambient: 0xb8c0d8, sun: 0xffd9a0, building: 0xd8d8e0, skyline: 0x5a5c6a, cloud: 0x3a3c48, ambientI: 540, sunI: 520, glow: 1.9, night: 0.9, sunDisc: 0),
              roof: 0x5c6066, line: 0xffd23f, trim: 0x2a2c30, weather: .drizzle, fogStart: 42, fogEnd: 180),

        Theme(name: "CAIRO", icon: "🐫", place: .cairo,
              a: Look(sky: [(0, 0x3a6aa8), (0.3, 0x8ab0d0), (0.42, 0xf2c98a), (0.49, 0xffd98a), (0.5, 0xffe8b0), (0.53, 0xd8a868), (1, 0x8a6a40)], stars: false,
                      fog: 0xe8c890, ambient: 0xfff0d0, sun: 0xffe6b8, building: 0xffffff, skyline: 0xe0c090, cloud: 0xf8dcae, ambientI: 680, sunI: 900, glow: 0.2, night: 0, sunDisc: 1),
              b: Look(sky: [(0, 0x04061a), (0.32, 0x0c1238), (0.46, 0x3a2a5a), (0.5, 0xc87a3a), (0.53, 0x2a1c2a), (1, 0x0a0810)], stars: true,
                      fog: 0x1e1a30, ambient: 0xb0b0ff, sun: 0xffd0a0, building: 0xe8dcd0, skyline: 0x6a5a6a, cloud: 0x4a4060, ambientI: 520, sunI: 620, glow: 1.8, night: 1, sunDisc: 0),
              roof: 0x9a8262, line: 0xfff0c0, trim: 0xc8a878, weather: .sand, fogStart: 60, fogEnd: 220),

        Theme(name: "STARRY NIGHT", icon: "🌌", place: .starryNight,          // Van Gogh's night over Saint-Rémy: always night, the sky painted (Starry.swift)
              a: Look(sky: [(0, 0x0b1035), (0.3, 0x122264), (0.45, 0x1e429c), (0.5, 0x8abbdc), (0.53, 0x1a2a5a), (1, 0x0b1035)], stars: true,
                      fog: 0x1c2c64, ambient: 0xa8bcff, sun: 0xfff0b8, building: 0xffffff, skyline: 0xc8d4ff, cloud: 0x3a5aa8, ambientI: 640, sunI: 560, glow: 2.0, night: 1, sunDisc: 0),
              b: Look(sky: [(0, 0x070a26), (0.3, 0x0e1a52), (0.45, 0x1a3a8a), (0.5, 0x7aaad0), (0.53, 0x141f48), (1, 0x070a26)], stars: true,
                      fog: 0x141f4c, ambient: 0x98acff, sun: 0xffe6a0, building: 0xf0f2ff, skyline: 0xb0c0f0, cloud: 0x2a4a98, ambientI: 600, sunI: 520, glow: 2.4, night: 1, sunDisc: 0),
              roof: 0x2a3566, line: 0xf4c84a, trim: 0x1d2c5a, weather: .stardust, fogStart: 80, fogEnd: 300),

        Theme(name: "CODE CITY", icon: "💻", place: .codeCity,                 // a city of falling green code (CodeCity.swift): always night, the sky and the towers raining
              a: Look(sky: [(0, 0x000000), (0.45, 0x021006), (0.5, 0x0a3a14), (0.55, 0x010402), (1, 0x000000)], stars: false,
                      fog: 0x02140a, ambient: 0x7aff9a, sun: 0xc8ffd8, building: 0xffffff, skyline: 0xa8ffb8, cloud: 0x0a3a14, ambientI: 520, sunI: 420, glow: 2.2, night: 1, sunDisc: 0),
              b: Look(sky: [(0, 0x000000), (0.45, 0x010a04), (0.5, 0x06280e), (0.55, 0x000200), (1, 0x000000)], stars: false,
                      fog: 0x010c06, ambient: 0x6aff8a, sun: 0xb8ffc8, building: 0xf0fff2, skyline: 0x8aff9a, cloud: 0x06280e, ambientI: 480, sunI: 380, glow: 2.6, night: 1, sunDisc: 0),
              roof: 0x041008, line: 0x3aff6a, trim: 0x0a2a12, weather: .code, fogStart: 60, fogEnd: 260),

        Theme(name: "LINE CITY", icon: "✏️", place: .lineCity,                // black lines on white paper and nothing else (LineCity.swift)
              a: Look(sky: [(0, 0xf6f4ee), (1, 0xf6f4ee)], stars: false,
                      fog: 0xf6f4ee, ambient: 0xffffff, sun: 0xffffff, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 760, sunI: 620, glow: 0.2, night: 0, sunDisc: 0),
              b: Look(sky: [(0, 0xf6f4ee), (1, 0xf6f4ee)], stars: false,
                      fog: 0xf6f4ee, ambient: 0xffffff, sun: 0xffffff, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 760, sunI: 620, glow: 0.2, night: 0, sunDisc: 0),
              roof: 0xf6f4ee, line: 0x161616, trim: 0x161616, weather: .clear, fogStart: 90, fogEnd: 380),
        Theme(name: "GREAT WAVE", icon: "🌊", place: .ukiyoe,                // Hokusai's wave off Kanagawa, printed from woodblocks (UkiyoE.swift)
              a: Look(sky: [(0, 0xe6dcc4), (1, 0xe6dcc4)], stars: false,
                      fog: 0xe6dcc4, ambient: 0xfff4e0, sun: 0xfff0d8, building: 0xffffff, skyline: 0xffffff, cloud: 0xf4ecd8, ambientI: 700, sunI: 650, glow: 0.3, night: 0, sunDisc: 0),
              b: Look(sky: [(0, 0xe0cca8), (1, 0xe0cca8)], stars: false,
                      fog: 0xe0cca8, ambient: 0xffe8d0, sun: 0xffe2c0, building: 0xffffff, skyline: 0xffffff, cloud: 0xf0dcc0, ambientI: 680, sunI: 620, glow: 0.4, night: 0, sunDisc: 0),
              roof: 0xc8a878, line: 0x24305a, trim: 0x6a4a32, weather: .petals, fogStart: 90, fogEnd: 400),

        Theme(name: "MOON BASE", icon: "🌕", place: .moon,                // a base on the Moon: black sky, the Earth ahead, low gravity (Moon.swift)
              a: Look(sky: [(0, 0x05060c), (1, 0x05060c)], stars: false,
                      fog: 0x05060c, ambient: 0x8890a8, sun: 0xffffff, building: 0xffffff, skyline: 0xffffff, cloud: 0x000000, ambientI: 560, sunI: 1400, glow: 1.4, night: 0.7, sunDisc: 0),
              b: Look(sky: [(0, 0x05060c), (1, 0x05060c)], stars: false,
                      fog: 0x05060c, ambient: 0x8088a0, sun: 0xfff4e8, building: 0xffffff, skyline: 0xffffff, cloud: 0x000000, ambientI: 520, sunI: 1300, glow: 1.6, night: 0.8, sunDisc: 0),
              roof: 0x7a7e86, line: 0x3ad8ff, trim: 0xc8ccd4, weather: .clear, fogStart: 160, fogEnd: 600),

        Theme(name: "INK MOUNTAINS", icon: "🏔️", place: .inkWash,                // a landscape washed in ink on rice paper (InkWash.swift)
              a: Look(sky: [(0, 0xece6da), (1, 0xece6da)], stars: false,
                      fog: 0xece6da, ambient: 0xffffff, sun: 0xffffff, building: 0xffffff, skyline: 0xffffff, cloud: 0xf2ede2, ambientI: 760, sunI: 560, glow: 0.1, night: 0, sunDisc: 0),
              b: Look(sky: [(0, 0xe6e0d4), (1, 0xe6e0d4)], stars: false,
                      fog: 0xe6e0d4, ambient: 0xfffaf2, sun: 0xfff6ea, building: 0xffffff, skyline: 0xffffff, cloud: 0xece6da, ambientI: 740, sunI: 540, glow: 0.1, night: 0, sunDisc: 0),
              roof: 0xf2ede2, line: 0x1e1e20, trim: 0x3a3a3e, weather: .clear, fogStart: 50, fogEnd: 320),

        Theme(name: "GLASS WORLD", icon: "🔮", place: .glass,                // a city where everything is real, clear glass: mirror towers on steel, glass floors, quartz, glassware as big as houses (Glass.swift)
              a: Look(sky: [(0, 0xc2d7e8), (1, 0xc2d7e8)], stars: false,
                      fog: 0xc2d7e8, ambient: 0xf2f6f8, sun: 0xfffaf0, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 560, sunI: 820, glow: 0.2, night: 0, sunDisc: 0),
              b: Look(sky: [(0, 0xccd6de), (1, 0xccd6de)], stars: false,
                      fog: 0xccd6de, ambient: 0xfbf7f0, sun: 0xffecd2, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 520, sunI: 760, glow: 0.4, night: 0, sunDisc: 0),      // the afternoon getting on: warmer light, no colour of its own
              roof: 0xc2d3d2, line: 0xffffff, trim: 0xb4bcc0, weather: .glitter, fogStart: 110, fogEnd: 480),

        Theme(name: "UPSIDE-DOWN CITY", icon: "🙃", place: .upsideDown,        // two cities facing each other across the sky; gravity gates swing the world round (UpsideDown.swift)
              a: Look(sky: [(0, 0xe8a878), (1, 0xe8a878)], stars: false,
                      fog: 0xe8a878, ambient: 0xfff0d8, sun: 0xffd8a0, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 700, sunI: 900, glow: 0.6, night: 0, sunDisc: 0),
              b: Look(sky: [(0, 0x3a2a6a), (1, 0x3a2a6a)], stars: false,
                      fog: 0x3a2a6a, ambient: 0xb8b0ff, sun: 0xd8c8ff, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 620, sunI: 520, glow: 1.6, night: 0.8, sunDisc: 0),
              roof: 0xd8b888, line: 0xb8862a, trim: 0x8a5a2a, weather: .rising, fogStart: 120, fogEnd: 560),

        Theme(name: "BROKEN GAME", icon: "⚠️", place: .broken,                  // the game falling apart round him, rebooting now and then (Broken.swift)
              a: Look(sky: [(0, 0xb8c4d8), (1, 0xb8c4d8)], stars: false,
                      fog: 0xb8c4d8, ambient: 0xffffff, sun: 0xffffff, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 720, sunI: 760, glow: 0.3, night: 0, sunDisc: 0),
              b: Look(sky: [(0, 0xa8b4cc), (1, 0xa8b4cc)], stars: false,
                      fog: 0xa8b4cc, ambient: 0xf2f4ff, sun: 0xf8f8ff, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 700, sunI: 720, glow: 0.4, night: 0, sunDisc: 0),
              roof: 0x6a6c72, line: 0xf2d21a, trim: 0x1a1a1e, weather: .glitch, fogStart: 100, fogEnd: 440),

        Theme(name: "TUBE WORLD", icon: "🌀", place: .tube,                     // inside a turning space colony: the city wraps all the way round him, and turns when he does (Tube.swift)
              a: Look(sky: [(0, 0xd6e2ea), (1, 0xd6e2ea)], stars: false,
                      fog: 0xcfdbe4, ambient: 0xf4f8ff, sun: 0xfff6e8, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 760, sunI: 620, glow: 0.3, night: 0, sunDisc: 0),
              b: Look(sky: [(0, 0x1c2440), (1, 0x1c2440)], stars: false,
                      fog: 0x1e2844, ambient: 0x8a9ad8, sun: 0xb8c4ff, building: 0xc8d0ff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 460, sunI: 300, glow: 1.4, night: 0.7, sunDisc: 0),      // the sun-line dims: the lights come on all round the tube
              roof: 0xdfe6ea, line: 0x3ad8ff, trim: 0x8a96a0, weather: .motes, fogStart: 100, fogEnd: 420),

        Theme(name: "THE SONG IS THE WORLD", icon: "🎵", place: .song,          // a world inside a song: equaliser towers on the beat, a road of piano keys (Song.swift)
              a: Look(sky: [(0, 0x140a2e), (1, 0x140a2e)], stars: false,
                      fog: 0x1c0f3e, ambient: 0xb8a8ff, sun: 0xff9ad8, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 560, sunI: 440, glow: 1.4, night: 0.8, sunDisc: 0),
              b: Look(sky: [(0, 0x0a0618), (1, 0x0a0618)], stars: false,
                      fog: 0x120a28, ambient: 0x9a8aff, sun: 0x8ad8ff, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 520, sunI: 400, glow: 1.8, night: 0.9, sunDisc: 0),
              roof: 0x16141e, line: 0xffffff, trim: 0x2a2838, weather: .notes, fogStart: 90, fogEnd: 420),

        Theme(name: "THROUGH TIME", icon: "⏳", place: .timeTravel,            // every hundred metres, centuries go by: huts to temples to castles to chimneys to towers to the future to ruins (TimeTravel.swift)
              a: Look(sky: [(0, 0xcfd8e0), (1, 0xcfd8e0)], stars: false,
                      fog: 0xd8d2c6, ambient: 0xfff4e6, sun: 0xfff0d8, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 700, sunI: 820, glow: 0.3, night: 0, sunDisc: 0),
              b: Look(sky: [(0, 0xe8b088), (1, 0xe8b088)], stars: false,
                      fog: 0xd8aa8a, ambient: 0xffe2cc, sun: 0xffbc80, building: 0xfff0e0, skyline: 0xffffff, cloud: 0xffffff, ambientI: 640, sunI: 760, glow: 0.8, night: 0.2, sunDisc: 0),
              roof: 0x8a8070, line: 0xf2e6c8, trim: 0x5a5048, weather: .clear, fogStart: 110, fogEnd: 480),

        Theme(name: "BLUEPRINT CITY", icon: "📐", place: .blueprint,          // a city still on the drawing board: white lines on blueprint blue, printed solid where he runs (Blueprint.swift)
              a: Look(sky: [(0, 0x0f2f6e), (1, 0x0f2f6e)], stars: false,
                      fog: 0x143a80, ambient: 0xffffff, sun: 0xffffff, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 760, sunI: 500, glow: 1.0, night: 0, sunDisc: 0),
              b: Look(sky: [(0, 0x0a2458), (1, 0x0a2458)], stars: false,
                      fog: 0x0f2e6c, ambient: 0xe8f0ff, sun: 0xffffff, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 740, sunI: 480, glow: 1.2, night: 0, sunDisc: 0),
              roof: 0x15408f, line: 0xe8f4ff, trim: 0x8fc8ff, weather: .holo, fogStart: 90, fogEnd: 440),

        Theme(name: "SILHOUETTE CITY", icon: "🌇", place: .silhouette,        // nothing but black shapes against a burning sunset - him too (Silhouette.swift)
              a: Look(sky: [(0, 0xf6a070), (1, 0xf6a070)], stars: false,
                      fog: 0xf6a070, ambient: 0xffffff, sun: 0xffffff, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 400, sunI: 300, glow: 0.2, night: 0, sunDisc: 0),
              b: Look(sky: [(0, 0xc8607a), (1, 0xc8607a)], stars: false,
                      fog: 0xc8607a, ambient: 0xffffff, sun: 0xffffff, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 380, sunI: 280, glow: 0.3, night: 0, sunDisc: 0),      // the sun gone down: the glow turns pink, then purple
              roof: 0x050505, line: 0x3a1e1a, trim: 0x000000, weather: .embers, fogStart: 30, fogEnd: 380),

        Theme(name: "THERMAL CITY", icon: "🌡️", place: .thermal,             // the city at night through a heat camera: the cold black and violet, the hot yellow, him white (Thermal.swift, Post.swift)
              a: Look(sky: [(0, 0x080808), (1, 0x080808)], stars: false,
                      fog: 0x0a0a0a, ambient: 0xffffff, sun: 0xffffff, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 520, sunI: 190, glow: 1.0, night: 0, sunDisc: 0),
              b: Look(sky: [(0, 0x060606), (1, 0x060606)], stars: false,
                      fog: 0x070707, ambient: 0xffffff, sun: 0xffffff, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 480, sunI: 170, glow: 1.2, night: 0, sunDisc: 0),      // later in the night: colder
              roof: 0x1e1e1e, line: 0x333333, trim: 0x2a2a2a, weather: .heat, fogStart: 60, fogEnd: 360),

        Theme(name: "COMIC POP CITY", icon: "💥", place: .comic,              // a city printed in a comic book: inked lines, colour in dots of red, yellow and blue, POW! and BOOM! (Comic.swift, Post.swift)
              a: Look(sky: [(0, 0x8fd0ff), (1, 0x8fd0ff)], stars: false,
                      fog: 0xbfe4ff, ambient: 0xffffff, sun: 0xfff6e0, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 520, sunI: 1000, glow: 0.3, night: 0, sunDisc: 0),
              b: Look(sky: [(0, 0xffd8a0), (1, 0xffd8a0)], stars: false,
                      fog: 0xffd8b0, ambient: 0xffeedd, sun: 0xffd8a0, building: 0xffffff, skyline: 0xffffff, cloud: 0xffffff, ambientI: 500, sunI: 960, glow: 0.5, night: 0, sunDisc: 0),      // the last page: evening light
              roof: 0xece2cc, line: 0x111114, trim: 0xe8202a, weather: .speed, fogStart: 110, fogEnd: 520),

        Theme(name: "THE LAST RUN", icon: "✨", place: .lastRun,              // the world at the end of the list: every world before it, side by side, under the sky at the end of the world (LastRun.swift, LastWorld.swift)
              a: Look(sky: [(0, 0x0a0420), (0.3, 0x2a0f5a), (0.43, 0x8a2a9a), (0.49, 0xffb84a), (0.5, 0xfff0b0), (0.53, 0xc85aa0), (1, 0x1a0a30)], stars: true,
                      fog: 0x4a2470, ambient: 0xe8d8ff, sun: 0xffe2a0, building: 0xffffff, skyline: 0xb88ad8, cloud: 0xffc8f0, ambientI: 620, sunI: 820, glow: 1.4, night: 0.6, sunDisc: 1),
              b: Look(sky: [(0, 0x02010a), (0.3, 0x0f0628), (0.45, 0x3a1060), (0.5, 0xffd23f), (0.52, 0x5a1a7a), (1, 0x05020f)], stars: true,
                      fog: 0x1a0a36, ambient: 0xc8b8ff, sun: 0xffe8b0, building: 0xeee6ff, skyline: 0x6a4aa0, cloud: 0x7a4aa8, ambientI: 560, sunI: 700, glow: 2.0, night: 1, sunDisc: 0.6),
              roof: 0x2a2440, line: 0xffd23f, trim: 0xffd23f, weather: .stardust, fogStart: 100, fogEnd: 480),
    ]
}

/// Two places that are one city (his wish, 2026-10-19): Tokyo and the Great Wave (Tokyo was Edo, the city of the prints), Beijing and
/// the Ink Mountains, New York and Silhouette City, London and Through Time (London is its present: the eras are London's own past and
/// future), Cairo and Glass World, Paris and The Song Is the World, Des Moines and Thermal City. A pair is one card in Settings (half of
/// each: the half he taps is the one he starts in) and one purchase; in a run the switch on the HUD - or the city itself, if he stays
/// long enough in one half - turns it into the other, behind a transition of its own (Game.switchHalf, SwitchFX).
extension Theme {
    static let pairs: [(Place, Place)] = [(.tokyo, .ukiyoe), (.beijing, .inkWash), (.newYork, .silhouette), (.london, .timeTravel), (.cairo, .glass), (.paris, .song), (.desMoines, .thermal)]      // (append only: the save's migration counts them)
    /// The other half of a place's city, if it has one.
    static func partner(_ p: Place) -> Place? { for (a, b) in pairs { if p == a { return b }; if p == b { return a } }; return nil }
    static func partner(_ i: Int) -> Int? { all.indices.contains(i) ? partner(all[i].place)?.rawValue : nil }      // (Theme.all is in Place order)
    /// The city a place belongs to: the first of its pair, or itself.
    static func city(_ i: Int) -> Int { pairs.first { $0.1.rawValue == i }.map { $0.0.rawValue } ?? i }
    static func city(_ p: Place) -> Place { pairs.first { $0.1 == p }?.0 ?? p }
    /// The cities as he picks them: every place once, a pair under its first.
    static let picks: [Int] = all.indices.filter { i in !pairs.contains { $0.1.rawValue == i } && i != Place.lastRun.rawValue }      // (the Last Run's world is not a city to pick, buy or be sent to: Settings shows it at the end of the list)
    /// A city's name: a pair's is both, "TOKYO × GREAT WAVE".
    static func cityName(_ i: Int) -> String { let c = city(i); return partner(c).map { T(all[c].name) + " × " + T(all[$0].name) } ?? T(all[c].name) }
    /// How many of the cities (picks) are his.
    static func owned(_ cities: Set<Int>) -> Int { picks.filter { cities.contains($0) || partner($0).map(cities.contains) == true }.count }
}

extension Art {
    private static var painted: [String: UIImage] = [:]
    private static let paintLock = NSLock()
    /// Nothing that glows (black), and nothing at all (clear): for cities with no lit windows.
    static let blank: UIImage = image(8, 8) { g, w, h in g.setFillColor(UIColor.black.cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
    static let clearPixel: UIImage = image(8, 8, opaque: false) { _, _, _ in }
    /// Paints an image once and keeps it: skies, facades and skylines are asked for again every time the city changes. A city behind a door
    /// is painted on a background queue while he runs towards it, so the store is locked.
    static func once(_ key: String, _ make: () -> UIImage) -> UIImage {
        paintLock.lock(); let have = painted[key]; paintLock.unlock()
        if let have { return have }
        let img = make()
        paintLock.lock(); painted[key] = img; paintLock.unlock()
        return img
    }
    private static func skyKey(_ k: Look) -> String { "sky" + k.sky.map { "\($0.1)" }.joined(separator: ".") + (k.stars ? "s" : "") }
    /// A run through several doors would otherwise keep every city it has seen: all the big paintings but those of the cities named are let go.
    static func forget(allBut keep: [Theme]) {
        var held: Set<String> = ["facade\(Place.desMoines.rawValue).2.false", "facade\(Place.desMoines.rawValue).2.true"]      // the glass every city's modern towers are skinned in
        for t in keep {
            let p = t.place.rawValue
            held.formUnion([skyKey(t.a), skyKey(t.b), "roof\(t.roof).\(t.line)", "horizon\(p).false", "horizon\(p).true", "crate\(p)", "wall\(p).false", "wall\(p).true"])
            for v in 0..<3 { held.insert("facade\(p).\(v).false"); held.insert("facade\(p).\(v).true") }
            if t.place == .starryNight { held.formUnion(["starrysky", "starrylight"]) }      // the painted sky: big, so let go when the city is
            if t.place == .codeCity { held.insert("codelight") }
            if t.place == .lineCity { held.formUnion(["linesky", "linelight"]) }
            held.formUnion(worldKeys(t.place))
            held.insert("deck\(p)"); held.insert("realdeck\(p)"); for k in skinNames(t.place) { held.insert("skin." + k); held.insert("relief." + k) }
            held.formUnion(World.courseKeys(t.place))                       // its trains' and containers' liveries
        }
        Models.forget(allBut: keep.reduce(into: Set<String>()) { $0.formUnion(Models.used(by: $1.place)) })      // and the real props of cities left behind
        paintLock.lock()
        for k in painted.keys where !held.contains(k) && (["sky", "starry", "roof", "horizon", "crate", "wall", "facade", "skin.", "relief.", "deck", "realdeck", "course."] + worldKeyPrefixes).contains(where: { k.hasPrefix($0) }) { painted[k] = nil }
        paintLock.unlock()
    }
    /// What a real wall has that a drawing of one lacks: grit, stains running down from the sills, patches a shade off.
    private static func weather(_ g: CGContext, _ w: CGFloat, _ h: CGFloat, seed: UInt64) {
        let r = dice(seed &+ 99)
        for _ in 0..<2600 { let v = r() - 0.5; g.setFillColor(UIColor(white: v > 0 ? 1 : 0, alpha: abs(v) * 0.14).cgColor); g.fill(CGRect(x: r() * w, y: r() * h, width: 2 + r() * 9, height: 2 + r() * 9)) }
        for _ in 0..<34 { g.setFillColor(UIColor(white: 0, alpha: r() * 0.11).cgColor); g.fill(CGRect(x: r() * w, y: r() * h, width: 3 + r() * 10, height: 40 + r() * 260)) }
        for _ in 0..<10 { g.setFillColor(UIColor(white: r() < 0.5 ? 0 : 1, alpha: 0.03 + r() * 0.05).cgColor); g.fill(CGRect(x: r() * w, y: r() * h, width: 60 + r() * 260, height: 60 + r() * 200)) }
    }
    private static func dice(_ seed: UInt64) -> () -> CGFloat {
        var s = seed &* 0x9E3779B97F4A7C15 | 1
        return { s = s &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((s >> 33) % 10000) / 10000 }
    }

    /// Sky wrapped round a sphere for one look: the gradient, stars if it is dark, and a far haze of buildings along the horizon.
    static func sky(_ k: Look) -> UIImage {
        once(skyKey(k)) { image(1024, 512) { g, w, h in
            let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: k.sky.map { UIColor(hex: $0.1).cgColor } as CFArray, locations: k.sky.map { $0.0 })!
            g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [])
            if k.stars { for _ in 0..<900 {
                let y = CGFloat.random(in: 0..<(h * 0.46)), s = CGFloat.random(in: 0.6...1.6)
                g.setFillColor(UIColor(white: 1, alpha: .random(in: 0.25...0.95)).cgColor); g.fillEllipse(in: CGRect(x: .random(in: 0..<w), y: y, width: s, height: s))
            } }
        } }
    }

    // MARK: Buildings

    /// The wall of a building in each city, 8 m square with four storeys of windows. `lit` paints only what glows at night;
    /// both versions draw the same random numbers so the lights line up with the windows.
    static func facade(_ p: Place, _ v: Int, lit: Bool) -> UIImage {
        if p == .starryNight { return starryFacade(v, lit: lit) }
        if p == .codeCity { return codeFacade(v, lit: lit) }
        if p == .lineCity { return lit ? blank : lineFacade(v) }
        if let f = worldFacade(p, v, lit: lit) { return f }
        return once("facade\(p.rawValue).\(v).\(lit)") {
            let next = dice(UInt64(p.rawValue * 31 + v * 7 + 3))
            let k: CGFloat = lit ? 2 : 4                                  // painted on a 256 grid but four times the size (twice for the night lights): the same design, with edges that stay crisp close to
            return image(Int(256 * k), Int(256 * k)) { g, bigW, bigH in
                g.scaleBy(x: k, y: k); let w: CGFloat = 256, h: CGFloat = 256
                defer { if !lit { g.scaleBy(x: 1 / k, y: 1 / k); weather(g, bigW, bigH, seed: UInt64(p.rawValue * 17 + v)); grain(g, bigW, bigH, p) } }
                func fill(_ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }
                let all = CGRect(x: 0, y: 0, width: w, height: h)
                switch p {
                case .newYork:                                          // brick and brownstone, sash windows with pale surrounds
                    fill(lit ? 0x000000 : [0x7d4b3f, 0x5a6072, 0x6d5a48][v % 3], all)
                    if !lit { for y in stride(from: 0, to: 256, by: 8) { fill(0x000000, CGRect(x: 0, y: CGFloat(y), width: w, height: 1.5), 0.11) } }
                    for r in 0..<4 { for c in 0..<4 {
                        let on = next() < 0.42, warm = next() < 0.75, rect = CGRect(x: CGFloat(c) * 64 + 14, y: CGFloat(r) * 64 + 12, width: 36, height: 42)
                        if lit { if on { fill(warm ? 0xffd27a : 0x9fe8ff, rect) } }
                        else { fill(0xe6ddcc, rect.insetBy(dx: -3, dy: -3)); fill(on ? 0xe9c98a : 0x1f2a44, rect); fill(0xe6ddcc, CGRect(x: rect.minX, y: rect.midY - 1, width: rect.width, height: 2)) }
                    } }
                case .tokyo:                                            // dark glass in ribbons, and a neon sign running down the edge of every bay
                    fill(lit ? 0x000000 : [0x1b2140, 0x261c40, 0x162a36][v % 3], all)
                    for r in 0..<8 { for c in 0..<4 {
                        let on = next() < 0.5, cool = next() < 0.5, rect = CGRect(x: CGFloat(c) * 64 + 24, y: CGFloat(r) * 32 + 8, width: 36, height: 16)
                        if lit { if on { fill(cool ? 0xbfe6ff : 0xffe2a8, rect) } } else { fill(on ? 0x9fc4e8 : 0x0c1024, rect) }
                    } }
                    let sign: UInt32 = [0xff3fa4, 0x35e0ff, 0xffd23f][v % 3]
                    fill(lit ? 0x000000 : 0x0a0a14, CGRect(x: 2, y: 0, width: 16, height: h))
                    for k in 0..<10 {                                       // blocks standing in for the characters
                        let hollow = next() < 0.5, r = CGRect(x: 4, y: CGFloat(k) * 25.6 + 4, width: 12, height: 17)
                        fill(sign, r); fill(lit ? 0x000000 : 0x0a0a14, r.insetBy(dx: 3, dy: hollow ? 6 : 3))
                    }
                case .desMoines:                                        // a Midwest downtown: old brick warehouses, limestone offices, one glass tower
                    let glass = v % 3 == 2
                    fill(lit ? 0x000000 : [0x8a4a38, 0xd4c8ac, 0x4a7498][v % 3], all)
                    if !lit && v % 3 == 0 { for y in stride(from: 0, to: 256, by: 8) { fill(0x000000, CGRect(x: 0, y: CGFloat(y), width: w, height: 1.5), 0.12) } }
                    for r in 0..<4 { for c in 0..<4 {
                        let on = next() < 0.4, warm = next() < 0.8
                        let rect = glass ? CGRect(x: CGFloat(c) * 64 + 3, y: CGFloat(r) * 64 + 4, width: 58, height: 54) : CGRect(x: CGFloat(c) * 64 + 14, y: CGFloat(r) * 64 + 14, width: 36, height: 40)
                        if lit { if on { fill(warm ? 0xffd27a : 0xbfe6ff, rect) } }
                        else if glass { fill(on ? 0xa8d0e8 : 0x35607f, rect); fill(0xffffff, CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 14), 0.12) }
                        else { fill(0xe2d8c0, CGRect(x: rect.minX - 4, y: rect.minY - 6, width: rect.width + 8, height: 6)); fill(on ? 0xe9c98a : 0x202a3c, rect); fill(0xe2d8c0, CGRect(x: rect.minX - 4, y: rect.maxY, width: rect.width + 8, height: 4)) }
                    } }
                case .beijing:                                          // palace red (or grey brick), a painted beam under each pair of storeys, gold lattice windows
                    fill(lit ? 0x000000 : [0xa63228, 0x8e2a22, 0x6a6c74][v % 3], all)
                    for r in 0..<2 {
                        let y = CGFloat(r) * 128
                        if !lit {
                            fill(0x2c7a68, CGRect(x: 0, y: y, width: w, height: 14)); fill(0xe0b04a, CGRect(x: 0, y: y + 14, width: w, height: 4))
                            for k in 0..<16 { fill(0xe0b04a, CGRect(x: CGFloat(k) * 16 + 5, y: y + 4, width: 6, height: 6)) }
                        }
                        for rr in 0..<2 { for c in 0..<4 {
                            let on = next() < 0.45, rect = CGRect(x: CGFloat(c) * 64 + 14, y: y + 30 + CGFloat(rr) * 50, width: 36, height: 34)
                            if lit { if on { fill(0xffb347, rect) } }
                            else {
                                fill(0xe0b04a, rect.insetBy(dx: -3, dy: -3)); fill(on ? 0xffd9a0 : 0x3a1a16, rect)
                                for k in 1..<3 { fill(0xe0b04a, CGRect(x: rect.minX + CGFloat(k) * 12 - 1, y: rect.minY, width: 2, height: rect.height)); fill(0xe0b04a, CGRect(x: rect.minX, y: rect.minY + CGFloat(k) * 11 - 1, width: rect.width, height: 2)) }
                            }
                        } }
                    }
                case .paris:                                            // cut stone, tall French windows with shutters, an iron balcony on every floor
                    fill(lit ? 0x000000 : [0xe9dfc6, 0xdfd3b8, 0xf0e6d0][v % 3], all)
                    for r in 0..<4 {
                        let y = CGFloat(r) * 64
                        if !lit { fill(0x000000, CGRect(x: 0, y: y, width: w, height: 2), 0.1); fill(0x1c1c1c, CGRect(x: 0, y: y + 54, width: w, height: 2.5)); for k in 0..<32 { fill(0x1c1c1c, CGRect(x: CGFloat(k) * 8 + 2, y: y + 46, width: 1.5, height: 9)) } }
                        for c in 0..<4 {
                            let on = next() < 0.4, rect = CGRect(x: CGFloat(c) * 64 + 20, y: y + 8, width: 24, height: 44)
                            if lit { if on { fill(0xffd9a0, rect) } }
                            else { fill(0x8fa4b8, rect.insetBy(dx: -8, dy: 0)); fill(on ? 0xf2d9a8 : 0x2a3040, rect); fill(0xf6f0e0, CGRect(x: rect.midX - 1, y: rect.minY, width: 2, height: rect.height)) }
                        }
                    }
                case .london:                                           // yellow stock brick or red brick with white sash windows, or pale stone and glass
                    fill(lit ? 0x000000 : [0xb39a6c, 0x8a3f30, 0xc9c8c0][v % 3], all)
                    if !lit && v % 3 != 2 { for y in stride(from: 0, to: 256, by: 7) { fill(0x000000, CGRect(x: 0, y: CGFloat(y), width: w, height: 1.4), 0.13) } }
                    for r in 0..<4 { for c in 0..<4 {
                        let on = next() < 0.45, rect = CGRect(x: CGFloat(c) * 64 + 16, y: CGFloat(r) * 64 + 10, width: 32, height: 44)
                        if lit { if on { fill(0xffd8a0, rect) } }
                        else {
                            fill(0xf4f2ea, rect.insetBy(dx: -4, dy: -4)); fill(on ? 0xf0d8a8 : (v % 3 == 2 ? 0x5a7080 : 0x1e2630), rect)
                            fill(0xf4f2ea, CGRect(x: rect.minX, y: rect.midY - 1, width: rect.width, height: 2)); fill(0xf4f2ea, CGRect(x: rect.midX - 1, y: rect.minY, width: 2, height: rect.height))
                        }
                    } }
                case .cairo:                                            // sand plaster, bare red brick in a concrete frame, pale stone: arched windows behind wooden screens
                    let kind = v % 3
                    fill(lit ? 0x000000 : [0xd6bc8a, 0xa8563c, 0xe4d6b0][kind], all)
                    if !lit && kind == 1 {
                        for y in stride(from: 0, to: 256, by: 8) { fill(0x000000, CGRect(x: 0, y: CGFloat(y), width: w, height: 1.5), 0.14) }
                        for k in 0..<5 { fill(0xb9b2a4, CGRect(x: 0, y: CGFloat(k) * 64 - 3, width: w, height: 6)); fill(0xb9b2a4, CGRect(x: CGFloat(k) * 64 - 3, y: 0, width: 6, height: h)) }     // the concrete frame
                    }
                    for r in 0..<4 { for c in 0..<4 {
                        let on = next() < 0.4, rect = CGRect(x: CGFloat(c) * 64 + 18, y: CGFloat(r) * 64 + 20, width: 28, height: 34)
                        let arch = CGRect(x: rect.minX, y: rect.minY - 12, width: rect.width, height: 24)
                        if lit { if on { fill(0xffc878, rect); g.setFillColor(UIColor(hex: 0xffc878).cgColor); g.fillEllipse(in: arch) } }
                        else {
                            g.setFillColor(UIColor(hex: on ? 0xf2cf8a : 0x3a2a20).cgColor); g.fillEllipse(in: arch); fill(on ? 0xf2cf8a : 0x3a2a20, rect)
                            for k in 1..<4 { fill(0x6a4428, CGRect(x: rect.minX, y: rect.minY + CGFloat(k) * 8.5, width: rect.width, height: 1.5), 0.8); fill(0x6a4428, CGRect(x: rect.minX + CGFloat(k) * 7, y: rect.minY, width: 1.5, height: rect.height), 0.8) }      // the wooden screen
                            fill(0x8a6a48, CGRect(x: rect.minX - 4, y: rect.maxY, width: rect.width + 8, height: 3))
                        }
                    } }
                default: break                  // the painted cities and the worlds: painted in their own files
                }
            }
        }
    }

    /// The far skyline, wrapped right round the horizon: what lies behind the city (a mountain, farmland, a hill), the city itself,
    /// and its landmarks in silhouette. Everything is painted twice round the ring so some of it is always ahead.
    static func horizon(_ p: Place, lit: Bool) -> UIImage {
        if p == .starryNight { return starryHorizon(lit: lit) }
        if p == .codeCity { return codeHorizon(lit: lit) }
        if p == .lineCity { return lit ? clearPixel : lineHorizon() }
        if let f = worldHorizon(p, lit: lit) { return f }
        return once("horizon\(p.rawValue).\(lit)") {
            let r = dice(UInt64(77 + p.rawValue * 1013)), rb = dice(UInt64(911 + p.rawValue * 7))      // r: the buildings and their windows, identical for both versions
            return image(2048, 256, opaque: false) { g, w, h in
                func ink(_ hex: UInt32, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor) }
                func slab(_ x: CGFloat, _ up: CGFloat, _ bw: CGFloat, _ bh: CGFloat) { g.fill(CGRect(x: x, y: h - up - bh, width: bw, height: bh)) }
                func peak(_ x: CGFloat, _ half: CGFloat, _ height: CGFloat, _ up: CGFloat = 0) {
                    g.move(to: CGPoint(x: x - half, y: h - up)); g.addLine(to: CGPoint(x: x, y: h - up - height)); g.addLine(to: CGPoint(x: x + half, y: h - up)); g.closePath(); g.fillPath()
                }
                func disc(_ x: CGFloat, _ up: CGFloat, _ rad: CGFloat) { g.fillEllipse(in: CGRect(x: x - rad, y: h - up - rad, width: 2 * rad, height: 2 * rad)) }
                func line(_ x0: CGFloat, _ u0: CGFloat, _ x1: CGFloat, _ u1: CGFloat, _ hex: UInt32, _ lw: CGFloat) {
                    g.setStrokeColor(UIColor(hex: hex).cgColor); g.setLineWidth(lw); g.move(to: CGPoint(x: x0, y: h - u0)); g.addLine(to: CGPoint(x: x1, y: h - u1)); g.strokePath()
                }
                let twice: [CGFloat] = [0, 1024]

                // 1. what lies behind the city
                if !lit { switch p {
                case .tokyo:                                            // Mount Fuji
                    for o in twice { ink(0x8892b8); peak(o + 520, 340, 205); ink(0xf6f8ff); peak(o + 520, 86, 52, 153); ink(0x8892b8); for k in -2...2 { peak(o + 520 + CGFloat(k) * 34, 12, 20, 140) } }
                case .desMoines:                                        // farmland to the horizon: fields, barns, silos and wind turbines
                    var x: CGFloat = 0
                    while x < w { let y = 38 + 15 * sin(x / 140) + 8 * sin(x / 53); ink(0x86a857); slab(x, 0, 8, y); ink(0xdcc463); slab(x, y - 7, 8, Int(x / 8) % 5 < 3 ? 7 : 3); x += 8 }
                    for k in 0..<12 {
                        let tx = CGFloat(k) * 170 + rb() * 80, base = 38 + 15 * sin(tx / 140), a0 = rb() * 2
                        line(tx, base, tx, base + 52, 0xf4f4f0, 2.4)
                        for b in 0..<3 { let a = a0 + CGFloat(b) * 2.094; line(tx, base + 52, tx + cos(a) * 20, base + 52 + sin(a) * 20, 0xf4f4f0, 2) }
                    }
                    for k in 0..<8 {
                        let bx = CGFloat(k) * 256 + 60 + rb() * 90, base = 36 + 15 * sin(bx / 140)
                        ink(0xa83a30); slab(bx, base, 28, 16); peak(bx + 14, 17, 10, base + 16); ink(0xe8e8e4); slab(bx + 32, base, 10, 28); disc(bx + 37, base + 28, 5)
                    }
                case .beijing:                                          // hills with the Great Wall along their crests
                    var x: CGFloat = 0
                    while x < w { let y = 78 + 34 * sin(x / 95) + 20 * sin(x / 41 + 1); ink(0x7d8f76); slab(x, 0, 8, y); ink(0xc4b79a); slab(x, y, 8, 5); if Int(x / 8) % 9 == 0 { slab(x, y, 10, 13) }; x += 8 }
                case .paris:                                            // the hill of Montmartre with the white basilica on top
                    for o in twice {
                        ink(0x9aa890); g.fillEllipse(in: CGRect(x: o + 560, y: h - 96, width: 300, height: 260))
                        ink(0xf4f1ea); slab(o + 688, 94, 44, 24); disc(o + 710, 122, 15); slab(o + 706, 134, 8, 14); for s in [-24, 24] as [CGFloat] { slab(o + 706 + s, 94, 10, 30); disc(o + 711 + s, 126, 7) }
                        slab(o + 748, 92, 10, 58); peak(o + 753, 6, 14, 150)
                    }
                case .newYork:                                          // a suspension bridge across the river
                    for o in twice {
                        ink(0x6a7088); slab(o + 80, 30, 520, 5); for tx in [200, 480] as [CGFloat] { slab(o + tx - 7, 0, 14, 120) }
                        for k in 0..<27 { let u = CGFloat(k) / 26, x = o + 80 + u * 520, sag = 34 + 80 * pow(abs(sin(u * .pi * 1.86 - 0.43)), 1.6); line(x, 35, x, sag, 0x6a7088, 1) }
                    }
                case .london: break                                     // nothing but weather behind London
                case .cairo:                                            // dunes, and the three pyramids out on the plateau
                    var x: CGFloat = 0
                    while x < w { let y = 30 + 12 * sin(x / 170) + 6 * sin(x / 61 + 2); ink(0xd9b878); slab(x, 0, 8, y); x += 8 }
                    let three: [(CGFloat, CGFloat, CGFloat)] = [(420, 150, 150), (640, 120, 118), (800, 70, 68)]
                    for o in twice { for (cx, half, ht) in three {
                        ink(0xdcb872); peak(o + cx, half, ht, 18)
                        ink(0xb8904e); g.move(to: CGPoint(x: o + cx, y: h - 18 - ht)); g.addLine(to: CGPoint(x: o + cx + half, y: h - 18)); g.addLine(to: CGPoint(x: o + cx + half * 0.25, y: h - 18)); g.closePath(); g.fillPath()      // the face in shadow
                    } }
                default: break
                } }

                // 2. the city itself
                let (tallOdds, lo, hi, tallLo, tallHi): (CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) = {
                    switch p { case .newYork: return (0.24, 44, 80, 120, 110); case .tokyo: return (0.2, 36, 60, 96, 80); case .desMoines: return (0.14, 20, 30, 64, 46)
                               case .beijing: return (0.05, 16, 20, 44, 30); case .paris: return (0.02, 20, 12, 36, 14); case .london: return (0.16, 22, 30, 78, 70)
                               case .cairo: return (0.06, 18, 22, 50, 30); 
                               case .starryNight: return (0, 14, 14, 30, 10); case .codeCity: return (0.4, 40, 60, 120, 100); default: return (0, 0, 0, 0, 0) }
                }()
                let walls: [UInt32] = { switch p { case .newYork: return [0x565c78, 0x76647a]; case .tokyo: return [0x2c3460, 0x3a2c5c]; case .desMoines: return [0x8a5a48, 0xc8bca0, 0x5a7a9a]
                                                  case .beijing: return [0x9a342c, 0x6e7078]; case .paris: return [0xe6dcc4, 0xddd0b6]; case .london: return [0xb39a72, 0x8a4a3a, 0x7a8a98]
                                                  case .cairo: return [0xd2b888, 0xb0684a, 0xe0d0aa]
                                                  case .starryNight: return Art.VG.walls; case .codeCity: return [0x020805]; default: return [0xffffff] } }()
                let neon = p == .tokyo
                var x: CGFloat = 0
                while x < w {
                    let bw = 18 + r() * 46, tall = r() < tallOdds, bh = (tall ? tallLo : lo) + r() * (tall ? tallHi : hi), pick = Int(r() * CGFloat(walls.count) * 0.999)
                    if !lit {
                        ink(walls[pick]); slab(x, 0, bw, bh)
                        if tall && p != .beijing && p != .paris { slab(x + bw / 2 - 1, bh, 2, 16) }
                        if p == .beijing { ink(0xd9a441); peak(x + bw / 2, bw * 0.62, 9, bh) }                // a yellow tiled roof on everything
                        if p == .paris { ink(0x6a7888); slab(x, bh, bw, 6); ink(0xb5673a); slab(x + bw * 0.3, bh + 6, 3, 4); slab(x + bw * 0.7, bh + 6, 3, 4) }      // zinc roofs and chimney pots
                        if p == .cairo && !tall && bw > 44 { ink(0xe8dcc0); disc(x + bw / 2, bh, bw * 0.28); slab(x + 2, bh, 4, 26); peak(x + 4, 3, 8, bh + 26) }       // a dome and a minaret on the wide low ones
                    }
                    for c in 0..<Int(bw / 7) { for row in 0..<Int(bh / 9) {
                        let on = r() < (neon ? 0.5 : 0.34), tone = r()
                        guard lit, on else { continue }
                        ink(neon ? (tone < 0.5 ? 0xff7ad0 : 0x9fe8ff) : (tone < 0.75 ? 0xffd27a : 0x9fe8ff)); g.fill(CGRect(x: x + 3 + CGFloat(c) * 7, y: h - bh + 4 + CGFloat(row) * 9, width: 3.5, height: 5))
                    } }
                    x += bw + r() * 4
                }

                // 3. landmarks in silhouette (the great ones stand in 3D in front of this)
                for o in twice { switch p {
                case .newYork:                                          // a tower with a tapering crown
                    if !lit { ink(0x5e6484); slab(o + 905, 0, 44, 150); for k in 0..<6 { peak(o + 927, 22 - CGFloat(k) * 3.4, 12, 150 + CGFloat(k) * 9) } }
                    else { ink(0xbfe6ff); for k in 0..<5 { slab(o + 921, 156 + CGFloat(k) * 9, 12, 2) } }
                case .tokyo:                                            // a slim broadcasting tower
                    if !lit { ink(0x7a86b0); slab(o + 240, 0, 6, 232); slab(o + 232, 150, 22, 10); slab(o + 235, 176, 16, 7) }
                    else { ink(0x9fe8ff); slab(o + 232, 152, 22, 4); slab(o + 240, 60, 6, 3); slab(o + 240, 110, 6, 3) }
                case .desMoines:                                        // a white arch bridge over the river
                    if !lit {
                        g.setStrokeColor(UIColor(hex: 0xf4f4f0).cgColor); g.setLineWidth(3.5); g.addArc(center: CGPoint(x: o + 560, y: h), radius: 74, startAngle: .pi, endAngle: 2 * .pi, clockwise: false); g.strokePath()
                        ink(0xf4f4f0); slab(o + 480, 8, 160, 4)
                    }
                case .beijing:                                          // a gate tower on its red wall
                    if !lit {
                        ink(0x9a2c24); slab(o + 800, 0, 190, 44); ink(0xa63228); slab(o + 840, 44, 110, 26); ink(0xd9a441); peak(o + 895, 78, 20, 70); ink(0xa63228); slab(o + 860, 76, 70, 16); ink(0xd9a441); peak(o + 895, 54, 20, 92)
                        ink(0x2a1a1a); slab(o + 880, 0, 30, 30); disc(o + 895, 30, 15)
                    } else { ink(0xffb347); for k in 0..<7 { disc(o + 812 + CGFloat(k) * 28, 50, 3.5) } }
                case .paris:                                            // the triumphal arch and the cathedral's two towers
                    if !lit {
                        ink(0xe0d4b8); slab(o + 900, 0, 56, 60); slab(o + 896, 60, 64, 7); ink(0x8a7c68); slab(o + 918, 0, 20, 36); disc(o + 928, 36, 10)
                        ink(0xcfc6b2); slab(o + 96, 0, 18, 70); slab(o + 124, 0, 18, 70); slab(o + 96, 0, 110, 44); line(o + 190, 44, o + 190, 96, 0x5a6470, 2.5); ink(0x3a4250); disc(o + 119, 34, 8)
                    } else { ink(0xffd9a0); slab(o + 900, 2, 56, 3); disc(o + 119, 34, 6) }
                case .london:                                           // Parliament, Tower Bridge, the great dome, and glass towers in the City
                    if !lit {
                        ink(0xc2ab7e); slab(o + 250, 0, 190, 42); for k in 0..<13 { peak(o + 258 + CGFloat(k) * 14.5, 3, 10, 42) }; slab(o + 232, 0, 28, 88); for s in [0, 22] as [CGFloat] { peak(o + 236 + s, 3, 12, 88) }
                        ink(0xb8b0a0); for tx in [70, 170] as [CGFloat] { slab(o + tx - 11, 0, 22, 98); peak(o + tx, 13, 22, 98) }
                        ink(0x5a9ac8); slab(o + 70, 72, 100, 7); slab(o + 20, 26, 200, 6); line(o + 20, 30, o + 60, 86, 0x5a9ac8, 2.5); line(o + 220, 30, o + 180, 86, 0x5a9ac8, 2.5)
                        ink(0xd8d4c8); slab(o + 640, 0, 44, 50); disc(o + 662, 54, 22); slab(o + 659, 74, 6, 14)
                        ink(0x8fb0c8); peak(o + 930, 20, 232); ink(0x5a7a8a); g.fillEllipse(in: CGRect(x: o + 572, y: h - 112, width: 34, height: 130))
                    } else { ink(0xffd9a0); for k in 0..<9 { disc(o + 76 + CGFloat(k) * 11, 76, 2) }; ink(0xbfe6ff); for k in 0..<10 { slab(o + 926, 20 + CGFloat(k) * 20, 8, 2) } }
                case .cairo:                                            // the lattice tower by the river, and a great mosque: dome and two minarets
                    if !lit {
                        ink(0xd8c8a0); slab(o + 236, 0, 9, 176); slab(o + 230, 150, 21, 14); peak(o + 240.5, 5, 22, 176)
                        ink(0xe6d6b0); slab(o + 880, 0, 96, 46); disc(o + 928, 50, 30)
                        for s in [-58, 58] as [CGFloat] { slab(o + 925 + s, 0, 6, 112); slab(o + 922 + s, 78, 12, 4); peak(o + 928 + s, 4, 14, 112) }
                    } else { ink(0xffd9a0); slab(o + 230, 152, 21, 3); for s in [-58, 58] as [CGFloat] { slab(o + 922 + s, 80, 12, 2) }; ink(0x7dffb0); disc(o + 928, 84, 2.5) }
                default: break
                } }
            }
        }
    }

    /// Ironwork for the lattice towers: bands of two colours with cross-bracing.
    static func ironwork(_ a: UInt32, _ b: UInt32) -> UIImage {
        once("iron\(a).\(b)") {
            image(64, 128) { g, w, h in
                for k in 0..<4 { g.setFillColor(UIColor(hex: k % 2 == 0 ? a : b).cgColor); g.fill(CGRect(x: 0, y: CGFloat(k) * 32, width: w, height: 32)) }
                g.setStrokeColor(UIColor(white: 0, alpha: 0.35).cgColor); g.setLineWidth(3)
                for k in 0..<4 { let y = CGFloat(k) * 32; g.move(to: CGPoint(x: 0, y: y)); g.addLine(to: CGPoint(x: w, y: y + 32)); g.move(to: CGPoint(x: w, y: y)); g.addLine(to: CGPoint(x: 0, y: y + 32)); g.move(to: CGPoint(x: 0, y: y)); g.addLine(to: CGPoint(x: w, y: y)) }
                g.strokePath()
            }
        }
    }

    /// The face of the great clock.
    static let clock: UIImage = image(128, 128) { g, w, h in
        g.setFillColor(UIColor(hex: 0xcdb486).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        g.setFillColor(UIColor(hex: 0xfff6dc).cgColor); g.fillEllipse(in: CGRect(x: 10, y: 10, width: 108, height: 108))
        g.setStrokeColor(UIColor(hex: 0x1a1a1a).cgColor); g.setLineWidth(5); g.strokeEllipse(in: CGRect(x: 10, y: 10, width: 108, height: 108))
        g.setLineWidth(3); for k in 0..<12 { let a = CGFloat(k) * .pi / 6; g.move(to: CGPoint(x: 64 + cos(a) * 42, y: 64 + sin(a) * 42)); g.addLine(to: CGPoint(x: 64 + cos(a) * 50, y: 64 + sin(a) * 50)) }
        g.strokePath(); g.setLineWidth(6); g.setLineCap(.round); g.move(to: CGPoint(x: 64, y: 64)); g.addLine(to: CGPoint(x: 64, y: 26)); g.move(to: CGPoint(x: 64, y: 64)); g.addLine(to: CGPoint(x: 90, y: 74)); g.strokePath()
    }

    // MARK: Obstacles and rooftops

    /// The box he hurdles, as each city would have it: a packing crate, a sake crate, a hay bale, a lacquer chest, a wine crate, a tea chest.
    static func crateSkin(_ p: Place) -> UIImage {
        if p == .newYork { return crate }
        if p == .starryNight { return starryCrate() }
        if p == .codeCity { return codeCrate() }
        if p == .lineCity { return lineCrate() }
        if let f = worldCrate(p) { return f }
        return once("crate\(p.rawValue)") {
            image(128, 128) { g, w, h in
                func fill(_ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }
                func glyph(_ s: String, _ size: CGFloat, _ hex: UInt32, _ y: CGFloat) {
                    let ps = NSMutableParagraphStyle(); ps.alignment = .center
                    (s as NSString).draw(in: CGRect(x: 0, y: y, width: w, height: size * 1.3), withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: .black), .foregroundColor: UIColor(hex: hex), .paragraphStyle: ps])
                }
                let all = CGRect(x: 0, y: 0, width: w, height: h)
                switch p {
                case .tokyo:
                    fill(0xc8322a, all); g.setFillColor(UIColor.white.cgColor); g.fillEllipse(in: all.insetBy(dx: 26, dy: 26)); glyph("酒", 58, 0x1a1a1a, 28)
                    g.setStrokeColor(UIColor(hex: 0x2a0d0a).cgColor); g.setLineWidth(6); g.stroke(all.insetBy(dx: 3, dy: 3))
                case .desMoines:                                        // a bale of straw, bound twice round
                    fill(0xdcb856, all)
                    for _ in 0..<420 { fill(Bool.random() ? 0xf2d880 : 0xb8923a, CGRect(x: .random(in: 0..<w), y: .random(in: 0..<h), width: .random(in: 6...18), height: 1.6), 0.8) }
                    for y in [34, 90] as [CGFloat] { fill(0x7a5a2a, CGRect(x: 0, y: y, width: w, height: 5)) }
                case .beijing:
                    fill(0xb02a22, all); g.setStrokeColor(UIColor(hex: 0xe0b04a).cgColor); g.setLineWidth(7); g.stroke(all.insetBy(dx: 5, dy: 5)); g.setLineWidth(2); g.stroke(all.insetBy(dx: 14, dy: 14))
                    glyph("福", 64, 0xe8bb52, 24)
                case .paris:                                            // a wine crate
                    fill(0xc9a26a, all); for k in 0..<4 { fill(0x000000, CGRect(x: 0, y: CGFloat(k) * 32, width: w, height: 2), 0.2) }
                    fill(0x6a1f2a, CGRect(x: 10, y: 40, width: 108, height: 50)); glyph("VIN 🍷", 26, 0xf2e2c0, 48)
                    g.setStrokeColor(UIColor(hex: 0x6a4a2a).cgColor); g.setLineWidth(6); g.stroke(all.insetBy(dx: 3, dy: 3))
                case .cairo:                                            // a block of sandstone, carved with an ankh
                    fill(0xd8b878, all)
                    for _ in 0..<160 { fill(Bool.random() ? 0xe8cc94 : 0xb8965a, CGRect(x: .random(in: 0..<w), y: .random(in: 0..<h), width: .random(in: 2...9), height: 1.5), 0.6) }
                    g.setStrokeColor(UIColor(hex: 0x7a5a2a).cgColor); g.setLineWidth(8); g.setLineCap(.round)
                    g.strokeEllipse(in: CGRect(x: 48, y: 22, width: 32, height: 40)); g.move(to: CGPoint(x: 64, y: 62)); g.addLine(to: CGPoint(x: 64, y: 108)); g.move(to: CGPoint(x: 40, y: 76)); g.addLine(to: CGPoint(x: 88, y: 76)); g.strokePath()
                    g.setLineWidth(5); g.stroke(all.insetBy(dx: 3, dy: 3))
                default:                                                // london: a tea chest
                    fill(0xd9c9a0, all); fill(0x1c3f94, CGRect(x: 0, y: 0, width: w, height: 22)); fill(0xc8102e, CGRect(x: 0, y: 106, width: w, height: 22))
                    glyph("TEA", 44, 0x1c3f94, 36); g.setStrokeColor(UIColor(hex: 0x6a5a3a).cgColor); g.setLineWidth(6); g.stroke(all.insetBy(dx: 3, dy: 3))
                }
            }
        }
    }

    /// The tall block he has to go round: a dark hoarding, a vending machine, a red barn, a palace door, a green poster column, a red telephone box.
    static func wallSkin(_ p: Place, lit: Bool = false) -> UIImage {
        if p == .starryNight { return starryWall(lit: lit) }
        if p == .codeCity { return codeWall(lit: lit) }
        if p == .lineCity { return lit ? blank : lineWall() }
        if let f = worldWall(p, lit: lit) { return f }
        return once("wall\(p.rawValue).\(lit)") {
            let next = dice(UInt64(p.rawValue + 900))
            return image(128, 256) { g, w, h in
                func fill(_ hex: UInt32, _ r: CGRect, _ a: CGFloat = 1) { g.setFillColor(UIColor(hex: hex, alpha: a).cgColor); g.fill(r) }
                let all = CGRect(x: 0, y: 0, width: w, height: h)
                switch p {
                case .newYork: fill(lit ? 0x000000 : 0x232842, all); if !lit { g.setStrokeColor(UIColor(hex: 0x3a4166).cgColor); g.setLineWidth(5); g.stroke(all.insetBy(dx: 5, dy: 5)) }
                case .tokyo:                                            // a vending machine, lit from inside
                    fill(lit ? 0x000000 : 0xe9eef6, all); fill(lit ? 0x8fb6d8 : 0xf8fbff, CGRect(x: 10, y: 12, width: 108, height: 150))
                    for r in 0..<4 { for c in 0..<5 { let hex: UInt32 = [0xff4d5e, 0x35b0ff, 0xffd23f, 0x4fd070, 0xff8a2a][Int(next() * 4.99)]; fill(hex, CGRect(x: 15 + CGFloat(c) * 21, y: 20 + CGFloat(r) * 36, width: 14, height: 26), lit ? 0.8 : 1) } }
                    fill(lit ? 0x000000 : 0xd42a2a, CGRect(x: 0, y: 176, width: w, height: 80)); fill(lit ? 0x000000 : 0x1a1a1a, CGRect(x: 30, y: 206, width: 68, height: 26)); fill(0xffd23f, CGRect(x: 100, y: 184, width: 12, height: 12), lit ? 0.9 : 1)
                case .desMoines:                                        // a red barn: boards, white trim, the big crossed door
                    fill(lit ? 0x000000 : 0xa8322a, all)
                    if !lit {
                        for k in 0..<8 { fill(0x000000, CGRect(x: CGFloat(k) * 16, y: 0, width: 1.5, height: h), 0.22) }
                        g.setStrokeColor(UIColor(hex: 0xf4f0e6).cgColor); g.setLineWidth(6); let door = CGRect(x: 22, y: 120, width: 84, height: 128); g.stroke(door)
                        g.move(to: CGPoint(x: door.minX, y: door.minY)); g.addLine(to: CGPoint(x: door.maxX, y: door.maxY)); g.move(to: CGPoint(x: door.maxX, y: door.minY)); g.addLine(to: CGPoint(x: door.minX, y: door.maxY)); g.strokePath()
                        g.stroke(CGRect(x: 44, y: 34, width: 40, height: 40)); g.stroke(all.insetBy(dx: 3, dy: 3))
                    }
                case .beijing:                                          // a palace door: red, with rows of gold studs
                    fill(lit ? 0x000000 : 0xa62a22, all)
                    if !lit { for r in 0..<9 { for c in 0..<5 { g.setFillColor(UIColor(hex: 0xe0b04a).cgColor); g.fillEllipse(in: CGRect(x: 14 + CGFloat(c) * 22, y: 16 + CGFloat(r) * 26, width: 12, height: 12)) } }
                        g.setStrokeColor(UIColor(hex: 0xe0b04a).cgColor); g.setLineWidth(6); g.stroke(all.insetBy(dx: 3, dy: 3)) }
                case .paris:                                            // a dark green poster column, plastered with bills
                    fill(lit ? 0x000000 : 0x24503c, all)
                    if !lit { for (k, hex) in ([0xf2e2c0, 0xe84a4a, 0xf2c84a] as [UInt32]).enumerated() { let r = CGRect(x: 16, y: 34 + CGFloat(k) * 66, width: 96, height: 56); fill(hex, r); fill(0x1a1a1a, CGRect(x: r.minX + 10, y: r.minY + 10, width: 76, height: 8)); fill(0x1a1a1a, CGRect(x: r.minX + 10, y: r.minY + 26, width: 50, height: 5), 0.6); fill(0x1a1a1a, CGRect(x: r.minX + 10, y: r.minY + 38, width: 62, height: 5), 0.6) }
                        fill(0xd9b04a, CGRect(x: 0, y: 14, width: w, height: 6)); fill(0xd9b04a, CGRect(x: 0, y: 236, width: w, height: 6)) }
                case .cairo:                                            // a painted mummy case: bands of gold and blue, the striped headcloth, the collar
                    fill(lit ? 0x000000 : 0xd9a441, all)
                    if !lit {
                        for k in 0..<10 { fill(0x1f4a9a, CGRect(x: 0, y: 96 + CGFloat(k) * 16, width: w, height: 7)) }
                        fill(0x1f4a9a, CGRect(x: 14, y: 8, width: 100, height: 70)); g.setFillColor(UIColor(hex: 0xe8b88a).cgColor); g.fillEllipse(in: CGRect(x: 36, y: 16, width: 56, height: 62))
                        for k in 0..<5 { fill(0xd9a441, CGRect(x: 14, y: 12 + CGFloat(k) * 14, width: 20, height: 6)); fill(0xd9a441, CGRect(x: 94, y: 12 + CGFloat(k) * 14, width: 20, height: 6)) }
                        fill(0x1a1a1a, CGRect(x: 46, y: 40, width: 14, height: 4)); fill(0x1a1a1a, CGRect(x: 68, y: 40, width: 14, height: 4)); fill(0x2a8a7a, CGRect(x: 30, y: 82, width: 68, height: 10))
                        g.setStrokeColor(UIColor(hex: 0x6a4a14).cgColor); g.setLineWidth(6); g.stroke(all.insetBy(dx: 3, dy: 3))
                    }
                default:                                                // london: a red telephone box, its windows lit
                    fill(lit ? 0x000000 : 0xc8102e, all)
                    fill(lit ? 0xfff0c0 : 0xf4f0e0, CGRect(x: 14, y: 14, width: 100, height: 22), lit ? 0.9 : 1); if !lit { fill(0x1a1a1a, CGRect(x: 26, y: 22, width: 76, height: 6)) }
                    for r in 0..<6 { for c in 0..<3 { fill(lit ? 0xffe6a8 : 0xcfe0e8, CGRect(x: 18 + CGFloat(c) * 32, y: 48 + CGFloat(r) * 30, width: 28, height: 25), lit ? 0.85 : 1) } }
                }
            }
        }
    }

    /// A cow's hide: white with black patches.
    static let cowHide: UIImage = image(128, 128) { g, w, h in
        g.setFillColor(UIColor(hex: 0xf4f2ec).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        g.setFillColor(UIColor(hex: 0x1c1c1e).cgColor)
        for (x, y, a, b) in [(10, 14, 50, 36), (70, 50, 46, 44), (24, 76, 40, 34), (88, 4, 36, 30), (58, 104, 44, 30)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] { g.fillEllipse(in: CGRect(x: x, y: y, width: a, height: b)) }
    }

    /// A letter of his name on a gold disc: collect all five for Handsome Mode.
    static func letterBadge(_ s: String) -> UIImage {
        once("letter" + s) {
            image(160, 160, opaque: false) { g, w, h in
                g.setFillColor(UIColor(hex: 0xffc21a).cgColor); g.fillEllipse(in: CGRect(x: 6, y: 6, width: w - 12, height: h - 12))
                g.setStrokeColor(UIColor(hex: 0xfff3b0).cgColor); g.setLineWidth(9); g.strokeEllipse(in: CGRect(x: 10, y: 10, width: w - 20, height: h - 20))
                g.setStrokeColor(UIColor(hex: 0x8a5a00).cgColor); g.setLineWidth(3); g.strokeEllipse(in: CGRect(x: 17, y: 17, width: w - 34, height: h - 34))
                let ps = NSMutableParagraphStyle(); ps.alignment = .center
                (s as NSString).draw(in: CGRect(x: 0, y: 22, width: w, height: 120), withAttributes: [.font: UIFont.systemFont(ofSize: 96, weight: .black), .foregroundColor: UIColor(hex: 0x3a2400), .paragraphStyle: ps])
            }
        }
    }

    /// A ring on the roof where something is about to come down.
    static let target: UIImage = image(128, 128, opaque: false) { g, w, h in
        g.setStrokeColor(UIColor(hex: 0xff5a4a).cgColor); g.setLineWidth(9); g.strokeEllipse(in: CGRect(x: 10, y: 10, width: 108, height: 108))
        g.setLineWidth(4); g.strokeEllipse(in: CGRect(x: 36, y: 36, width: 56, height: 56))
        g.setFillColor(UIColor(hex: 0xffffff).cgColor); for a in 0..<4 { let t = CGFloat(a) * .pi / 2; g.fill(CGRect(x: 64 + cos(t) * 46 - 4, y: 64 + sin(t) * 46 - 4, width: 8, height: 8)) }
    }

    /// The streets far below: dark blocks, lit avenues and street lamps. Tiled under the whole city.
    static let streets: UIImage = image(256, 256) { g, w, h in
        g.setFillColor(UIColor(hex: 0x0b0d16).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        g.setFillColor(UIColor(hex: 0x1d2030).cgColor)                 // two avenues crossing each tile
        g.fill(CGRect(x: 0, y: 112, width: w, height: 32)); g.fill(CGRect(x: 112, y: 0, width: 32, height: h))
        for i in 0..<8 {                                                // lamps along both
            let u = CGFloat(i) * 32 + 16
            for (x, y) in [(u, 108.0), (u, 148.0), (108.0, u), (148.0, u)] as [(CGFloat, CGFloat)] {
                g.setFillColor(UIColor(hex: 0xffc978, alpha: 0.9).cgColor); g.fillEllipse(in: CGRect(x: x - 2.5, y: y - 2.5, width: 5, height: 5))
                g.setFillColor(UIColor(hex: 0xffb04a, alpha: 0.16).cgColor); g.fillEllipse(in: CGRect(x: x - 9, y: y - 9, width: 18, height: 18))
            }
        }
        for _ in 0..<26 {                                               // the odd lit window or sign among the blocks
            let x = CGFloat.random(in: 0..<w), y = CGFloat.random(in: 0..<h)
            if (x > 100 && x < 156) || (y > 100 && y < 156) { continue }
            g.setFillColor(UIColor(hex: [0xffd27a, 0x9fe8ff, 0xff7ad0].randomElement()!, alpha: 0.7).cgColor); g.fill(CGRect(x: x, y: y, width: 3, height: 3))
        }
    }

    /// Traffic for those streets: head- and tail-lights strung along the avenues, drawn on clear so it can slide over the top.
    static let traffic: UIImage = image(256, 256, opaque: false) { g, w, h in
        for _ in 0..<22 {
            let u = CGFloat.random(in: 0..<w), white = Bool.random()
            g.setFillColor(UIColor(hex: white ? 0xfff6d8 : 0xff4a4a, alpha: 0.95).cgColor)
            g.fill(CGRect(x: white ? 118 : 132, y: u, width: 4, height: 7))
        }
    }
}
