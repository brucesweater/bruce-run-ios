// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SwiftUI
import UIKit

// The look shared by the guide and the Settings page: an aurora drifting over the live city behind frosted glass, glass cards for
// sections, and the cities as postcards (a real view of each one, from Cards/card0…9.jpg).

/// Slow coloured light moving over the city, which still runs behind, blurred.
struct AuroraBackground: View {
    var dim: Double = 0.62
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Color(red: 0.03, green: 0.02, blue: 0.09).opacity(dim)
            TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                Canvas { c, size in
                    let blobs: [(Color, Double, Double, Double)] = [(Color(red: 1, green: 0.42, blue: 0.16), 0.11, 0, 0.62), (Color(red: 0.62, green: 0.25, blue: 1), 0.08, 2.1, 0.7),
                                                                    (Color(red: 0.16, green: 0.8, blue: 1), 0.07, 4.2, 0.55), (Color(red: 1, green: 0.82, blue: 0.25), 0.05, 1.3, 0.45)]
                    for (col, speed, phase, r) in blobs {
                        let x = size.width * (0.5 + 0.42 * sin(t * speed + phase)), y = size.height * (0.5 + 0.4 * cos(t * speed * 0.8 + phase * 1.7))
                        let rad = max(size.width, size.height) * r
                        c.fill(Path(ellipseIn: CGRect(x: x - rad / 2, y: y - rad / 2, width: rad, height: rad)),
                               with: .radialGradient(Gradient(colors: [col.opacity(0.42), col.opacity(0)]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: rad / 2))
                    }
                    for i in 0..<28 {                                        // sparks drifting up
                        let s = Double(i) * 37.7, px = (Double(i) * 0.618034).truncatingRemainder(dividingBy: 1) * size.width, speed = 14 + (s.truncatingRemainder(dividingBy: 9)) * 3
                        let py = size.height - ((t * speed + s * 40).truncatingRemainder(dividingBy: size.height + 40)) + 20
                        let a = 0.25 + 0.35 * (sin(t * 2 + s) * 0.5 + 0.5)
                        c.fill(Path(ellipseIn: CGRect(x: px, y: py, width: 3, height: 3)), with: .color(.white.opacity(a)))
                    }
                }
            }
            .blendMode(.screen)
        }
        .ignoresSafeArea()
    }
}

/// The home screen's glass (1.1, the home screen pass of 2026-12-06: "make the menu look better"): every chip, round button and bar on
/// the menu is the same dark frosted glass with a hairline of light along its top edge. Gold is kept for the run button and for money;
/// a `ring` marks something switched on (the outfit strip open, THIS WEEK's city being played).
struct MenuGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    var ring: Color? = nil
    var tint: Color = .black.opacity(0.26)
    func body(content: Content) -> some View {
        content
            .background(tint, in: shape)
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(ring.map { AnyShapeStyle($0) } ?? AnyShapeStyle(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom)), lineWidth: ring == nil ? 1 : 1.5))
            .shadow(color: .black.opacity(0.28), radius: 8, y: 3)
    }
}
extension View {
    func menuGlass<S: InsettableShape>(_ shape: S, ring: Color? = nil, tint: Color = .black.opacity(0.26)) -> some View { modifier(MenuGlass(shape: shape, ring: ring, tint: tint)) }
}

/// A section of frosted glass.
struct GlassCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

/// A section's title: an icon, the words, and something on the right.
struct SectionTitle: View {
    let icon: String, title: String
    var trailing: String? = nil
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(gold)
            Text(title).tracking(2)
            Spacer()
            if let trailing { Text(trailing).foregroundStyle(.white.opacity(0.6)) }
        }
        .font(.system(size: 13, weight: .black, design: .rounded)).foregroundStyle(.white)
    }
}

enum CityCards {
    private static var cache: [Int: UIImage] = [:]
    static func image(_ i: Int) -> UIImage? {
        if let c = cache[i] { return c }
        let img = Bundle.main.path(forResource: "card\(i)", ofType: "jpg").flatMap { UIImage(contentsOfFile: $0) }
        cache[i] = img; return img
    }
}

/// A city as a postcard: a real view of it, its name, and whether it is his, picked, or still to buy.
struct CityPostcard: View {
    let index: Int
    var selected = false
    var locked = false
    var playing = false
    var free = false                                                        // a free city pick is waiting (the welcome week)
    var body: some View {
        let t = Theme.all[index]
        ZStack(alignment: .bottomLeading) {
            Group {
                if let img = CityCards.image(index) { Image(uiImage: img).resizable().scaledToFill() }
                else { LinearGradient(colors: [hex(t.a.sky[0].1), hex(t.a.fog)], startPoint: .top, endPoint: .bottom) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
            .saturation(locked ? 0.15 : 1).brightness(locked ? -0.12 : 0)
            LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
            HStack(spacing: 6) {
                Text(t.icon).font(.system(size: 20))
                Text(T(t.name)).font(display(17)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
            }
            .padding(10)
        }
        .aspectRatio(4 / 3, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? gold : .white.opacity(0.18), lineWidth: selected ? 3.5 : 1))
        .overlay(alignment: .topTrailing) {
            if locked && index == Place.lastRun.rawValue { Image(systemName: "lock.fill").font(.system(size: 18, weight: .black)).foregroundStyle(.white).frame(width: 40, height: 40).background(Color.black.opacity(0.62), in: Circle()).padding(6) }      // the Last Run's world: not for sale
            else if locked && Shop.giftOnly(index) { GiftBadge(day: Welcome.codeCityDay).scaleEffect(0.8).padding(6) }      // Code City: the welcome week's
            else if locked { LockBadge(price: Shop.price(city: index), free: free).scaleEffect(0.8).padding(6) }
            else if selected { Image(systemName: "checkmark.circle.fill").font(.system(size: 26, weight: .bold)).foregroundStyle(ink, gold).padding(7).transition(.scale.combined(with: .opacity)) }
        }
        .overlay(alignment: .topLeading) {
            if playing { Text(T("PLAYING")).font(.system(size: 10, weight: .black, design: .rounded)).tracking(1).foregroundStyle(ink).padding(.horizontal, 8).frame(height: 20).background(gold, in: Capsule()).padding(8) }
        }
        .shadow(color: selected ? gold.opacity(0.55) : .clear, radius: 14)
        .scaleEffect(selected ? 1.0 : 0.97)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: selected)
    }
}

/// A paired city (Theme.pairs) as one postcard: half of each, split on a slant, both names. The half he taps is the one he starts in
/// (a gate in the run takes him to the other); it is ringed in gold, the other half a little dimmer.
struct PairPostcard: View {
    let a: Int, b: Int
    var chosen: Int? = nil
    var locked = false
    var free = false
    var pick: (Int) -> Void = { _ in }
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                half(a, w: w, h: h, left: true).clipShape(Slant(left: true))
                half(b, w: w, h: h, left: false).clipShape(Slant(left: false))
                Path { p in p.move(to: CGPoint(x: w * 0.58, y: 0)); p.addLine(to: CGPoint(x: w * 0.42, y: h)) }.stroke(Color.white.opacity(0.9), lineWidth: 3)
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom).allowsHitTesting(false)
                VStack {
                    Spacer()
                    HStack(alignment: .bottom) { name(a); Spacer(minLength: 6); name(b, trailing: true) }.padding(10)
                }
                if let c = chosen { Slant(left: c == a).stroke(gold, lineWidth: 4) }
                Text("×").font(display(22)).foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 3).position(x: w * 0.5, y: 18)
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { v in pick(v.location.x < w * (0.58 - 0.16 * v.location.y / max(1, h)) ? a : b) })
        }
        .aspectRatio(4 / 3, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(chosen != nil ? gold : .white.opacity(0.18), lineWidth: chosen != nil ? 3.5 : 1))
        .overlay(alignment: .topTrailing) { if locked { LockBadge(price: Shop.cityPrice, free: free).scaleEffect(0.8).padding(6) } }
        .overlay(alignment: chosen == b ? .topTrailing : .topLeading) {
            if chosen != nil { Text(T("PLAYING")).font(.system(size: 10, weight: .black, design: .rounded)).tracking(1).foregroundStyle(ink).padding(.horizontal, 8).frame(height: 20).background(gold, in: Capsule()).padding(8) }
        }
        .shadow(color: chosen != nil ? gold.opacity(0.55) : .clear, radius: 14)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: chosen)
    }
    private func half(_ i: Int, w: CGFloat, h: CGFloat, left: Bool) -> some View {
        Group {
            if let img = CityCards.image(i) { Image(uiImage: img).resizable().scaledToFill() }
            else { LinearGradient(colors: [hex(Theme.all[i].a.sky[0].1), hex(Theme.all[i].a.fog)], startPoint: .top, endPoint: .bottom) }
        }
        .frame(width: w * 0.62, height: h).clipped()
        .frame(width: w, height: h, alignment: left ? .leading : .trailing)
        .saturation(locked ? 0.15 : 1).brightness(locked ? -0.12 : chosen != nil && chosen != i ? -0.18 : 0)
    }
    private func name(_ i: Int, trailing: Bool = false) -> some View {      // (two lines when it must: "SILHOUETTE CITY" beside "NEW YORK" was cut to "SILHOUETTE C…")
        HStack(spacing: 4) { Text(Theme.all[i].icon).font(.system(size: 15)); Text(T(Theme.all[i].name)).font(display(13)).foregroundStyle(.white).lineLimit(2).multilineTextAlignment(trailing ? .trailing : .leading).minimumScaleFactor(0.6) }
    }
}
/// One half of a paired postcard: the left side of a slanted cut, or the right.
struct Slant: Shape {
    let left: Bool
    func path(in r: CGRect) -> Path {
        var p = Path(); let top = r.width * 0.58, bottom = r.width * 0.42
        if left { p.move(to: .zero); p.addLine(to: CGPoint(x: top, y: 0)); p.addLine(to: CGPoint(x: bottom, y: r.height)); p.addLine(to: CGPoint(x: 0, y: r.height)) }
        else { p.move(to: CGPoint(x: top, y: 0)); p.addLine(to: CGPoint(x: r.width, y: 0)); p.addLine(to: CGPoint(x: r.width, y: r.height)); p.addLine(to: CGPoint(x: bottom, y: r.height)) }
        p.closeSubpath(); return p
    }
}
