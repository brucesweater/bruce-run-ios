// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit

#if DEBUG
/// `-iconPose "move,phase,spin,lift,yaw,camX,camY,camZ,lookX,lookY,lookZ,fov"` (testing): on the menu, holds him in a pose - a run, a
/// leap, a flip at some point of it, lifted off the roof - turned to `yaw` degrees, and frames him with the camera there looking there.
/// The app icons were shot this way, in the game itself (with `-theme`, `-outfit` and `-noUI`), then cropped square.
struct IconPose {
    let move: Move, phase: Float, spin: Float, lift: Float, yaw: Float, cam: V3, look: V3, fov: Float
    static var current: IconPose? = {
        if let i = IconStudio.index, IconStudio.specs.indices.contains(i) { return IconStudio.specs[i].world ?? IconStudio.specs[i].pose }      // the icon studio starts from its own
        guard let s = UserDefaults.standard.string(forKey: "iconPose") else { return nil }
        let p = s.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
        guard p.count == 12, let move = Move.allCases.first(where: { "\($0)" == p[0] }) else { return nil }
        let f = p.dropFirst().compactMap { Float($0) }
        guard f.count == 11 else { return nil }
        return IconPose(move: move, phase: f[0], spin: f[1], lift: f[2], yaw: f[3], cam: V3(f[4], f[5], f[6]), look: V3(f[7], f[8], f[9]), fov: f[10])
    }()
}
#endif
