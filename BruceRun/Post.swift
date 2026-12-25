// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Bruce Gao

import SceneKit
import Metal

// The two worlds that are a way of seeing: Thermal City through a heat camera, Comic Pop City printed on newsprint. Each is a filter laid
// over the whole picture after it is drawn - so everything is seen that way, him, the trains, the coins, the sky - and taken off again
// in the tunnel between worlds. The filters are compiled when first wanted, from the source below (no Metal files to build).

enum Post {
    enum Kind: String { case thermal, comic }
    private static var made: [Kind: SCNTechnique] = [:]
    private static let lock = NSLock()
    private static var library: MTLLibrary?, tried = false

    /// The filter for a world, made once. Safe off the main thread (the first one compiles the shaders).
    static func technique(_ k: Kind) -> SCNTechnique? {
        lock.lock(); defer { lock.unlock() }
        if let t = made[k] { return t }
        if !tried {
            tried = true
            do { library = try MTLCreateSystemDefaultDevice()?.makeLibrary(source: source, options: nil) }
            catch { NSLog("BR post: shaders failed: %@", "\(error)") }
        }
        guard let library else { return nil }
        let inputs: [String: Any] = ["colorSampler": "post_color", "depthSampler": "post_depth"]      // both read the depth: drawn without it, nothing stands in front of anything
        let d: [String: Any] = [
            "passes": [
                "post_scene": ["draw": "DRAW_SCENE", "inputs": [String: Any](), "outputs": ["color": "post_color", "depth": "post_depth"]],
                "post_filter": ["draw": "DRAW_QUAD", "metalVertexShader": "post_vertex", "metalFragmentShader": k.rawValue + "_fragment",
                                "inputs": inputs, "outputs": ["color": "COLOR"]],
            ],
            "sequence": ["post_scene", "post_filter"],
            "targets": ["post_color": ["type": "color", "format": "rgba16f"], "post_depth": ["type": "depth"]],
        ]
        guard let t = SCNTechnique(dictionary: d) else { NSLog("BR post: the %@ filter could not be made", k.rawValue); return nil }
        t.library = library
        made[k] = t; return t
    }
    /// Compiles both filters on a background thread soon after launch, so the first door into either world has nothing to wait for.
    static func warmUp() { DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 4) { _ = technique(.thermal); _ = technique(.comic) } }
    /// The filter for where he is now, if it has one.
    static func kind(_ p: Place?) -> Kind? {
        #if DEBUG
        if let s = UserDefaults.standard.string(forKey: "postTest") { return Kind(rawValue: s) }
        #endif
        return p == .thermal ? .thermal : p == .comic ? .comic : nil
    }

    private static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct post_in { float4 position [[attribute(0)]]; };
    struct post_out { float4 position [[position]]; float2 uv; };

    vertex post_out post_vertex(post_in in [[stage_in]]) {
        post_out out;
        out.position = in.position;
        out.uv = float2((in.position.x + 1.0) * 0.5, 1.0 - (in.position.y + 1.0) * 0.5);
        return out;
    }

    static float lum(float3 c) { return dot(c, float3(0.299, 0.587, 0.114)); }
    static float hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }

    // ---- Thermal City

    // Heat to colour, the way a thermal camera shows it: black and indigo for the cold, through magenta and red, to orange and
    // yellow, and white for the hottest thing there is.
    static float3 ironbow(float h) {
        const float3 c0 = float3(0.00, 0.00, 0.03), c1 = float3(0.12, 0.02, 0.32), c2 = float3(0.48, 0.03, 0.55), c3 = float3(0.85, 0.16, 0.30);
        const float3 c4 = float3(0.99, 0.45, 0.04), c5 = float3(1.00, 0.78, 0.10), c6 = float3(1.00, 0.97, 0.70), c7 = float3(1.00, 1.00, 1.00);
        h = clamp(h, 0.0, 1.0) * 7.0;
        float f = fract(h); int i = int(floor(h));
        float3 a = i <= 0 ? c0 : i == 1 ? c1 : i == 2 ? c2 : i == 3 ? c3 : i == 4 ? c4 : i == 5 ? c5 : c6;
        float3 b = i <= 0 ? c1 : i == 1 ? c2 : i == 2 ? c3 : i == 3 ? c4 : i == 4 ? c5 : i == 5 ? c6 : c7;
        return mix(a, b, smoothstep(0.0, 1.0, f));
    }

    fragment half4 thermal_fragment(post_out v [[stage_in]], texture2d<float, access::sample> colorSampler [[texture(0)]],
                                    depth2d<float, access::sample> depthSampler [[texture(1)]]) {
        constexpr sampler s(coord::normalized, filter::linear, address::clamp_to_edge);
        constexpr sampler sn(coord::normalized, filter::nearest, address::clamp_to_edge);
        float2 size = float2(colorSampler.get_width(), colorSampler.get_height()), e = 1.5 / size;
        float3 c = colorSampler.sample(s, v.uv).rgb * 0.4;                // a heat camera's picture is soft: a little of each neighbour in every pixel
        c += (colorSampler.sample(s, v.uv + float2(e.x, 0)).rgb + colorSampler.sample(s, v.uv - float2(e.x, 0)).rgb
            + colorSampler.sample(s, v.uv + float2(0, e.y)).rgb + colorSampler.sample(s, v.uv - float2(0, e.y)).rgb) * 0.15;
        float h = pow(clamp(lum(c), 0.0, 1.4), 0.8);
        // and, the way the good ones do, a faint line of detail traced over it where one thing stands in front of another
        float2 f = e * 1.2;
        float n0 = depthSampler.sample(sn, v.uv), nl = depthSampler.sample(sn, v.uv - float2(f.x, 0)), nr = depthSampler.sample(sn, v.uv + float2(f.x, 0));
        float nu = depthSampler.sample(sn, v.uv - float2(0, f.y)), nd = depthSampler.sample(sn, v.uv + float2(0, f.y));
        float top = max(max(max(nl, nr), max(nu, nd)), n0) + 1e-6;
        float edge = smoothstep(0.04, 0.12, max(max(abs(nl - n0), abs(nr - n0)), max(abs(nu - n0), abs(nd - n0))) / top);
        h += edge * 0.07;
        float grain = hash(floor(v.uv * size * 0.5)) - 0.5;              // the sensor's noise
        float3 o = ironbow(h + grain * 0.035);
        o *= 0.96 + 0.04 * sin(v.uv.y * size.y * 1.3);                   // and its faint lines
        return half4(half3(o), 1.0);
    }

    // ---- Comic Pop City

    // The inks: a red, a yellow, a blue, black - on paper.
    constant float3 paper = float3(1.00, 0.97, 0.88);
    constant float3 inkRed = float3(0.93, 0.11, 0.14), inkYellow = float3(1.00, 0.84, 0.00), inkBlue = float3(0.05, 0.38, 0.85), inkBlack = float3(0.06, 0.05, 0.08);

    // Whether this pixel falls inside a printed dot of a screen at `angle`, `cell` pixels apart, for ink covering `cover` of the paper.
    static float dotAt(float2 px, float cell, float angle, float cover) {
        if (cover <= 0.02) return 0.0;
        if (cover >= 0.9) return 1.0;
        float ca = cos(angle), sa = sin(angle);
        float2 p = float2(ca * px.x - sa * px.y, sa * px.x + ca * px.y) / cell;
        float2 f = fract(p) - 0.5;
        float r = sqrt(cover) * 0.62;
        return 1.0 - smoothstep(r - 0.06, r + 0.06, length(f));
    }

    fragment half4 comic_fragment(post_out v [[stage_in]], texture2d<float, access::sample> colorSampler [[texture(0)]],
                                  depth2d<float, access::sample> depthSampler [[texture(1)]]) {
        constexpr sampler s(coord::normalized, filter::linear, address::clamp_to_edge);
        constexpr sampler sn(coord::normalized, filter::nearest, address::clamp_to_edge);
        float2 size = float2(colorSampler.get_width(), colorSampler.get_height());
        float2 px = v.uv * size;
        float k = max(1.0, size.y / 1000.0);                              // lines and dots in proportion to the screen
        float2 e = k * 1.6 / size;

        // ink round everything: where nearness (the depth, which runs as one over the distance) jumps - an outline - or bends - a crease
        float n0 = depthSampler.sample(sn, v.uv);
        float nl = depthSampler.sample(sn, v.uv - float2(e.x, 0)), nr = depthSampler.sample(sn, v.uv + float2(e.x, 0));
        float nu = depthSampler.sample(sn, v.uv - float2(0, e.y)), nd = depthSampler.sample(sn, v.uv + float2(0, e.y));
        float top = max(max(max(nl, nr), max(nu, nd)), n0) + 1e-6;
        float jump = max(max(abs(nl - n0), abs(nr - n0)), max(abs(nu - n0), abs(nd - n0))) / top;
        float bend = (abs(nl + nr - 2.0 * n0) + abs(nu + nd - 2.0 * n0)) / top;
        float line = max(smoothstep(0.035, 0.07, jump), smoothstep(0.012, 0.03, bend));

        // and where the colour changes sharply
        float3 c = colorSampler.sample(s, v.uv).rgb;
        float gl = lum(colorSampler.sample(s, v.uv - float2(e.x, 0)).rgb), gr = lum(colorSampler.sample(s, v.uv + float2(e.x, 0)).rgb);
        float gu = lum(colorSampler.sample(s, v.uv - float2(0, e.y)).rgb), gd = lum(colorSampler.sample(s, v.uv + float2(0, e.y)).rgb);
        line = max(line, smoothstep(0.22, 0.34, length(float2(gr - gl, gd - gu))));

        // the colour: which ink it is, how much of it, and how deep the shadow
        c = clamp(c, 0.0, 1.0);
        float mx = max(c.r, max(c.g, c.b)), mn = min(c.r, min(c.g, c.b));
        float sat = mx > 0.001 ? (mx - mn) / mx : 0.0;
        float hue = 0.0;
        if (mx - mn > 0.001) {
            if (mx == c.r) hue = fmod((c.g - c.b) / (mx - mn) + 6.0, 6.0);
            else if (mx == c.g) hue = (c.b - c.r) / (mx - mn) + 2.0;
            else hue = (c.r - c.g) / (mx - mn) + 4.0;
        }
        hue *= 60.0;
        float cell = 7.0 * k, cover = smoothstep(0.17, 0.85, sat);
        float3 o = paper;
        if (sat > 0.17) {                                                  // the inks lie on the paper in dots, each screen at its own angle; greens and purples are two inks over each other
            bool red = hue < 30.0 || hue >= 300.0, yellow = hue >= 30.0 && hue < 90.0, green = hue >= 90.0 && hue < 165.0, blue = hue >= 165.0 && hue < 260.0;
            if (red || hue >= 260.0) o = mix(o, inkRed, dotAt(px, cell, 0.26, cover));
            if (yellow || green) o = mix(o, inkYellow, dotAt(px, cell, 0.0, cover));
            if (blue || green || hue >= 260.0) o = min(o, mix(paper, inkBlue, dotAt(px + 3.0 * k, cell, 1.31, cover)));
        }
        float shade = 1.0 - smoothstep(0.18, 0.62, mx);                    // shadow: black hatching in the half-dark, solid black in the dark
        o = mix(o, inkBlack, step(fract((px.x + px.y) / (5.0 * k)), shade * 0.55));
        o = mix(o, inkBlack, smoothstep(0.1, 0.04, mx));
        o = mix(o, inkBlack, line);
        return half4(half3(o), 1.0);
    }
    """
}
