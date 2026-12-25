// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import UIKit

// The time tunnel's own look: the walls of light round him, the spiral that opens each portal, and the grid of the track inside.

extension Art {
    /// The tunnel's walls: deep blue, with streaks of light running along it in the four tunnel colours.
    static let tunnelWall: UIImage = image(512, 512) { g, w, h in
        g.setFillColor(UIColor(hex: 0x0a0822).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let cols: [UInt32] = [0x7df9ff, 0xff5fd8, 0x9a7bff, 0xffd23f]
        for i in 0..<56 {
            let x = CGFloat(i) * w / 56 + CGFloat.random(in: -1.5...1.5), y = CGFloat.random(in: -40...h)
            let len = CGFloat.random(in: 40...220), a = CGFloat.random(in: 0.3...0.95)
            g.setFillColor(UIColor(hex: cols[i % cols.count], alpha: a).cgColor)
            g.fill(CGRect(x: x, y: y, width: CGFloat.random(in: 1.5...4.5), height: len))
        }
        for i in 0..<4 { g.setFillColor(UIColor(hex: 0x3b2a7a, alpha: 0.35).cgColor); g.fill(CGRect(x: 0, y: CGFloat(i) * h / 4 + 30, width: w, height: 24)) }
    }

    /// The portal's disc: three arms of light spiralling out from the middle, glowing white at the heart.
    static let swirl: UIImage = image(512, 512, opaque: false) { g, w, h in
        let c = CGPoint(x: w / 2, y: h / 2), colors: [UInt32] = [0x7df9ff, 0xff5fd8, 0xffd23f]
        for arm in 0..<3 {
            g.setStrokeColor(UIColor(hex: colors[arm], alpha: 0.9).cgColor); g.setLineWidth(7); g.setLineCap(.round)
            g.beginPath()
            for s in 0...140 {
                let t = CGFloat(s), a = t * 0.09 + CGFloat(arm) * 2.094, r = 4 + t * 1.75
                let p = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                if s == 0 { g.move(to: p) } else { g.addLine(to: p) }
            }
            g.strokePath()
        }
        let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(hex: 0xffffff, alpha: 0.9).cgColor, UIColor(hex: 0x9a7bff, alpha: 0).cgColor] as CFArray, locations: [0, 1])!
        g.drawRadialGradient(glow, startCenter: c, startRadius: 0, endCenter: c, endRadius: w / 2, options: [])
    }

    /// The track inside the tunnel: a dark floor with a cyan grid, tiled along the way.
    static let grid: UIImage = image(128, 128, opaque: false) { g, w, h in
        g.setFillColor(UIColor(hex: 0x05061a, alpha: 0.82).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        g.setStrokeColor(UIColor(hex: 0x7df9ff, alpha: 1).cgColor); g.setLineWidth(5); g.stroke(CGRect(x: 0, y: 0, width: w, height: h))
        g.setStrokeColor(UIColor(hex: 0x7df9ff, alpha: 0.5).cgColor); g.setLineWidth(2)
        g.move(to: CGPoint(x: w / 2, y: 0)); g.addLine(to: CGPoint(x: w / 2, y: h)); g.strokePath()
    }
}
