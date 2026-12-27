# Bruce Run

An endless parkour runner for iPhone, starring me. You run over the rooftops of ten cities, jump, slide and grab power-ups, and doors
in the middle of a run drop you into another city.

- **Play it:** on the [App Store](https://apps.apple.com/us/app/id6827835863), or in the browser at [brucesweater.github.io/bruce-run](https://brucesweater.github.io/bruce-run/)
- **Made with:** Swift, SceneKit and SwiftUI. No game engine and no outside packages.

![Three pictures of the game](Docs/game.jpg)

## What's interesting in the code

- **Music and sound effects are synthesized.** There are no music files; `Audio.swift` and `Song.swift` make them when the app starts.
- **The cities are mostly drawn in code.** `World.swift` and `Scenery.swift` build them, and `Theme.swift` gives each its look.
- **Worlds in other styles:** a woodblock print (`UkiyoE.swift`), a comic (`Comic.swift`), ink wash (`InkWash.swift`), a blueprint
  (`Blueprint.swift`), a heat camera (`Thermal.swift`) and more.
- **Five languages:** English, Chinese, Japanese, Korean and Spanish (`Loc.swift`).

## Build it

You need a Mac with Xcode 26. The game runs on iOS 17 and later.

1. Open `BruceRun.xcodeproj`.
2. Pick an iPhone simulator and press Run.

To run it on your own iPhone, choose your team under *Signing & Capabilities* and change the bundle identifier `com.example.brucerun`.
The world leaderboard uses iCloud, so it also needs a paid Apple developer account and a CloudKit container of your own, named
`iCloud.` plus your bundle identifier. With a free Apple account, clear the *Code Signing Entitlements* build setting: the game then runs
without the leaderboard. That has only been tried in the simulator.

## What's different from the App Store version

This is the code of version 1.1 with some later fixes. My Apple team ID and gift codes are left out, and the bundle identifier is an
example. The support and privacy links on the game's pages are mine, so change them in `About.swift` if you publish your own version.
Some comments mention a `Tools/` folder; those scripts made the models and are not included.

## License

- **Code:** GNU GPL, version 3 only. You may use, change and share it. If you share a changed version, you must share its code under the
  same license. See [LICENSE](LICENSE).
- **My face, photos, voice, video and the name "Bruce Run":** all rights reserved. See [ASSETS.md](ASSETS.md).
- **Models and textures made by others:** see [CREDITS.md](CREDITS.md).

Copyright (C) 2026 Bruce Gao
