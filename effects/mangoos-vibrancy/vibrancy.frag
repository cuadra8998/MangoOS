#version 140
// SPDX-License-Identifier: GPL-2.0-or-later
// MangoOS Vibrancy: draws the volume/brightness HUD window. Most of it
// (title, level bar) is drawn as KWin draws any window: from the window's
// colours to the screen's, then blended over the glass. Its symbols and
// dots are drawn by the HUD in a marker colour (see desktop/osd/Osd.qml,
// symbolTone); here they become light added onto the glass under them,
// 50% grey, as macOS 26's plus-lighter vibrancy does. The light is added
// after KWin's colour conversion, which would otherwise discard it (it
// divides each colour by its opacity, and added light has none).
#include "colormanagement.glsl"

uniform sampler2D sampler;
uniform vec4 modulation;

in vec2 texcoord0;
out vec4 fragColor;

// The marker, premultiplied, and the light it stands for (sRGB grey).
const float MARKER_ALPHA = 0.75;
const float LIGHT = 0.502;

vec4 toNits(vec4 color)
{
    color = encodingToNits(color, sourceNamedTransferFunction, sourceTransferFunctionParams.x, sourceTransferFunctionParams.y);
    color.rgb = (colorimetryTransform * vec4(color.rgb, 1.0)).rgb;
    return color;
}

void main()
{
    vec4 tex = texture(sampler, texcoord0);
    // The marker is the only colour in the HUD with chroma: blue above red
    // above green, in fixed proportions (the title and bar are neutral).
    bool marker = tex.a > 0.02
        && tex.b - tex.g > 0.06 * tex.a
        && tex.r - tex.g > 0.02 * tex.a
        && tex.b - tex.r > 0.02 * tex.a;
    if (marker) {
        float coverage = clamp(tex.a / MARKER_ALPHA, 0.0, 1.0);
        vec4 light = toNits(vec4(vec3(LIGHT), 1.0));
        light.rgb = doTonemapping(light.rgb);
        light = nitsToDestinationEncoding(light);
        // No opacity: premultiplied blending adds it to what is beneath.
        fragColor = vec4(light.rgb * coverage * modulation.a, 0.0);
        return;
    }
    vec4 result = toNits(tex);
    result *= modulation;
    result.rgb = doTonemapping(result.rgb);
    fragColor = nitsToDestinationEncoding(result);
}
