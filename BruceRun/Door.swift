// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import UIKit

// Art for two things: the doors that lead from one city to another, and the small signs that float over him when a run is lost.

extension Art {
    private static var kept: [String: UIImage] = [:]
    private static let keptLock = NSLock()
    /// Painted once and kept. Unlike the cities' own art this may be asked for from a background queue (a door's pictures are painted
    /// while he is still running towards it), so the store is locked.
    private static func keep(_ key: String, _ make: () -> UIImage) -> UIImage {
        keptLock.lock(); let have = kept[key]; keptLock.unlock()
        if let have { return have }
        let img = make()
        keptLock.lock(); kept[key] = img; keptLock.unlock()
        return img
    }

    /// The board over a city door: where it leads.
    static func doorSign(_ t: Theme) -> UIImage {
        keep("sign\(t.place.rawValue).\(Loc.lang.rawValue)") {
            image(1024, 170) { g, w, h in
                g.setFillColor(UIColor(hex: 0x0d1024).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                g.setStrokeColor(UIColor(hex: 0xffd23f).cgColor); g.setLineWidth(10); g.stroke(CGRect(x: 5, y: 5, width: w - 10, height: h - 10))
                let p = NSMutableParagraphStyle(); p.alignment = .center
                let text = "\(t.icon)  \(T(t.name))  \(t.icon)" as NSString
                var size: CGFloat = 112                                     // the longest names are set a little smaller so they fit the board
                while size > 50, text.size(withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: .black)]).width > w - 60 { size -= 6 }
                let font = UIFont.systemFont(ofSize: size, weight: .black)
                text.draw(in: CGRect(x: 0, y: (h - font.lineHeight) / 2, width: w, height: font.lineHeight), withAttributes: [.font: font, .foregroundColor: UIColor(hex: 0xffe27a), .paragraphStyle: p])
            }
        }
    }

    /// What shows in the doorway: the city on the other side - its sky and its skyline, with a shimmer of light across it.
    static func doorView(_ t: Theme) -> UIImage {
        keep("view\(t.place.rawValue)") {
            let far = horizon(t.place, lit: false)
            return image(512, 512) { g, w, h in
                let stops = t.a.sky.filter { $0.0 <= 0.56 }                 // the sky from straight up down to just under the horizon
                let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops.map { UIColor(hex: $0.1).cgColor } as CFArray, locations: stops.map { $0.0 / 0.56 })!
                g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: h), options: [.drawsAfterEndLocation])
                // the skyline, a stretch of it from the middle of the painting where the landmarks stand, standing on the bottom edge
                if let cut = far.cgImage?.cropping(to: CGRect(x: 768, y: 0, width: 512, height: 256)) {
                    g.saveGState(); g.translateBy(x: 0, y: h); g.scaleBy(x: 1, y: -1)
                    g.setBlendMode(.multiply); g.setFillColor(UIColor(hex: t.a.skyline).cgColor)
                    g.draw(cut, in: CGRect(x: 0, y: 0, width: w, height: h * 0.5))
                    g.restoreGState()
                }
                g.setBlendMode(.normal)
                let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 1, alpha: 0.5).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 1])!
                g.drawRadialGradient(glow, startCenter: CGPoint(x: w / 2, y: h * 0.52), startRadius: 0, endCenter: CGPoint(x: w / 2, y: h * 0.52), endRadius: w * 0.6, options: [])
                g.setFillColor(UIColor(white: 1, alpha: 0.10).cgColor)
                for i in 0..<5 { let x = w * (0.08 + 0.2 * CGFloat(i)); g.move(to: CGPoint(x: x, y: 0)); g.addLine(to: CGPoint(x: x + 46, y: 0)); g.addLine(to: CGPoint(x: x - 90, y: h)); g.addLine(to: CGPoint(x: x - 136, y: h)); g.closePath(); g.fillPath() }
            }
        }
    }

    /// One leaf of a city door: panelled, studded and banded in brass.
    static let doorLeaf: UIImage = image(256, 512) { g, w, h in
        g.setFillColor(UIColor(hex: 0x1c4f5e).cgColor); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for row in 0..<3 { for col in 0..<2 {
            let r = CGRect(x: 22 + CGFloat(col) * 114, y: 26 + CGFloat(row) * 162, width: 98, height: 138)
            g.setFillColor(UIColor(hex: 0x143b47).cgColor); g.fill(r)
            g.setStrokeColor(UIColor(hex: 0x2f7d90).cgColor); g.setLineWidth(5); g.stroke(r.insetBy(dx: 7, dy: 7))
        } }
        g.setFillColor(UIColor(hex: 0xe0b040).cgColor)
        for y in [10, 176, 338, 496] as [CGFloat] { g.fill(CGRect(x: 0, y: y, width: w, height: 8)) }
        g.fill(CGRect(x: 0, y: 0, width: 8, height: h)); g.fill(CGRect(x: w - 8, y: 0, width: 8, height: h))
        for y in stride(from: CGFloat(14), to: h, by: 40.5) { for x in [14, w - 14] as [CGFloat] { g.fillEllipse(in: CGRect(x: x - 5, y: y - 5, width: 10, height: 10)) } }
    }

    /// A single emoji as a sprite: the stars, sweat drops and cross marks that float over him when a run is lost.
    static func emoji(_ s: String) -> UIImage {
        keep("emoji" + s) {
            image(96, 96, opaque: false) { g, w, h in
                let p = NSMutableParagraphStyle(); p.alignment = .center
                (s as NSString).draw(in: CGRect(x: 0, y: 8, width: w, height: h), withAttributes: [.font: UIFont.systemFont(ofSize: 66), .paragraphStyle: p])
            }
        }
    }

    /// Paints everything a city needs before he gets there, off the render thread, so that stepping through a door does not cost a frame.
    static func warm(_ t: Theme, then done: @escaping ([UIImage]) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            var all = [sky(t.a), sky(t.b), horizon(t.place, lit: false), horizon(t.place, lit: true), crateSkin(t.place), wallSkin(t.place), wallSkin(t.place, lit: true)]
            for i in 0..<3 { all.append(facade(t.place, i, lit: false)); all.append(facade(t.place, i, lit: true)) }
            all.append(facade(.desMoines, 2, lit: false)); all.append(facade(.desMoines, 2, lit: true))      // glass for the landmarks
            all.append(deck(t)); for k in skinNames(t.place) { all.append(skin(k)) }                           // the ground, the roofs and walls of its own buildings
            done(all)
        }
    }
}
