#version 440
// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Setup Assistant: Tahoe's Liquid Glass on a glass tube (the
// handwritten hello and welcome), as the Control Centre's tiles.
//
// The glass maths (convex rim refraction, edge lens depth, RGB drift, rim
// highlight) is MacTahoe Liquid KDE's Acrylic Glass effect, carried over from
// its KWin shaders (glass_core.glsl, distort.glsl, highlight.glsl):
//
// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.
//
// KWin draws that glass on rounded rectangles; here the shape is a stroked
// word, so its edge distance and normal come from a blurred copy of the
// strokes (heightSource) instead of a rounded-rectangle distance field.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;              // the word, in pixels
    vec2 pad;               // the backdrop reaches this far past the word
    float halfWidth;        // half the tube's thickness, in pixels
    float refractionWidth;  // Tahoe material values (Control Centre)
    float edgeLensDepth;
    float rgbDriftStrength;
    float highlightWidth;
    float highlightStrength;
    float brightness;
    float surface;          // how much of its surroundings the tube reflects
    float lensReach;        // how far (in tube widths) the lens gathers from
};
layout(binding = 1) uniform sampler2D maskSource;    // the strokes, sharp
layout(binding = 2) uniform sampler2D heightSource;  // the strokes, blurred
layout(binding = 3) uniform sampler2D backdrop;      // blurred wallpaper behind

// distort.glsl
float lgLensScale(float displacement, float reach)
{
    if (displacement <= 0.5 * reach) return 1.0;
    float ratio = reach / displacement;
    return ratio * (1.0 - 0.25 * ratio);
}

// highlight.glsl
float lgRimAngularWeight(vec2 outNorm)
{
    return 0.65 + 0.55 * clamp(-outNorm.y * 0.5 + 0.5, 0.0, 1.0);
}

vec3 lgApplyHighlight(vec3 color, float inside, vec2 outNorm, float width, float strength)
{
    float band = max(width, 1.0);
    float rim = exp(-inside * (3.0 / band)) * smoothstep(0.0, 2.0, inside);
    float intensity = rim * strength * lgRimAngularWeight(outNorm);
    return mix(color, vec3(0.87, 0.93, 1.0), clamp(intensity, 0.0, 0.95));
}

void main()
{
    float mask = texture(maskSource, qt_TexCoord0).a;
    if (mask <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }
    // Edge distance and outward normal of the tube, from its depth.
    vec2 texel = 1.5 / size;
    float h = texture(heightSource, qt_TexCoord0).a;
    // The slope of the depth (the opacity stack is uneven, so take it on k).
    #define K(o) log(max(1.0 - texture(heightSource, qt_TexCoord0 + (o)).a, 0.0005))
    float hx = K(-vec2(texel.x, 0.0)) - K(vec2(texel.x, 0.0));
    float hy = K(-vec2(0.0, texel.y)) - K(vec2(0.0, texel.y));
    vec2 grad = vec2(hx, hy);
    vec2 outNorm = length(grad) > 1e-5 ? -normalize(grad) : vec2(0.0, -1.0);
    // h = 1 - 0.75^k over the k nested strokes a point is inside (each 1/8
    // of the half width further in).
    float k = log(max(1.0 - h, 0.0005)) / log(0.75);
    float inside = clamp(k / 8.0, 0.0, 1.0) * halfWidth;

    // glass_core.glsl: a convex rim. Near the edge the surface shows the
    // backdrop from further inside, along the normal, following a circular
    // cap profile that flattens out across the refraction band.
    float reach = max(halfWidth, 0.001);
    float refrBand = min(max(refractionWidth, 1.0), reach);
    float edgeT = smoothstep(-refrBand, 0.0, -inside);
    float edgeQ = edgeT * edgeT * edgeT;
    float x = clamp(inside / refrBand, 0.0, 1.0);
    float cap = 1.0 - sqrt(max(1.0 - (1.0 - x) * (1.0 - x), 0.0));
    // A tube is all rim: let the lens gather from a few tube widths around.
    float depth = edgeLensDepth * lgLensScale(edgeLensDepth, reach * lensReach);
    vec2 full = size + 2.0 * pad;
    vec2 here = (qt_TexCoord0 * size + pad) / full;
    vec2 lensUV = clamp(here - outNorm * depth * cap / full, 0.0, 1.0);
    vec3 col = texture(backdrop, lensUV).rgb;

    // distort.glsl: the RGB split, only within the refractive rim.
    if (rgbDriftStrength > 0.0 && edgeQ > 0.0) {
        vec2 drift = outNorm * (rgbDriftStrength / full);
        vec3 split = vec3(texture(backdrop, clamp(lensUV + drift, 0.0, 1.0)).r,
                          texture(backdrop, clamp(lensUV + drift * 0.30, 0.0, 1.0)).g,
                          texture(backdrop, clamp(lensUV - drift * 0.25, 0.0, 1.0)).b);
        col = mix(col, split, edgeQ);
    }
    col *= brightness;

    // A glass tube, as macOS 26's hello: a cylinder lit from the upper left.
    // Its round surface (n) reflects sky-light where it faces up and pale
    // stone where it faces down, more toward its edges; a specular line runs
    // inside the lit edge, and a thin dark line rims the silhouette.
    float across = clamp(inside / halfWidth, 0.0, 1.0);
    float off = 1.0 - across;                        // 0 on the axis, 1 at the edge
    vec3 n = normalize(vec3(outNorm * off, sqrt(max(1.0 - off * off, 0.0))));
    vec3 light = normalize(vec3(-0.45, -0.75, 0.5)); // y grows downwards
    float facing = smoothstep(-0.8, 0.8, n.y);       // 0 up, 1 down
    vec3 env = mix(vec3(0.58, 0.79, 1.0), vec3(0.70, 0.72, 0.76), facing);
    float fresnel = surface + (1.0 - surface) * pow(off, 3.0);
    col = mix(col, env, clamp(fresnel, 0.0, 1.0));
    col *= 0.88 + 0.22 * max(dot(n, light), 0.0);
    float spec = pow(max(dot(reflect(-light, n), vec3(0.0, 0.0, 1.0)), 0.0), 40.0);
    col += vec3(0.9, 0.95, 1.0) * spec * 0.5;
    col = mix(col, vec3(0.16, 0.22, 0.3), 0.5 * exp(-inside * 1.4));
    col = lgApplyHighlight(col, inside, outNorm, highlightWidth, highlightStrength);
    fragColor = vec4(col, 1.0) * (mask * qt_Opacity);
}
