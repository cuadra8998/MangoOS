// SPDX-FileCopyrightText: 2026 MangoOS contributors
// SPDX-License-Identifier: GPL-2.0-or-later
//
// macOS "vibrancy" for the HUD: the item's shape becomes a premultiplied
// colour `tone` (rgb, alpha). Keep rgb <= alpha: a colour brighter than
// its opacity (macOS's plus-lighter, e.g. (0.5, 0.5, 0.5, 0)) only shows
// when KWin blends the window itself, and vanishes when the HUD goes to the
// display hardware directly. Osd.qml picks opacities that match macOS's
// brightness over the HUD's glass instead.
// Rebuild: /usr/lib64/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 -o vibrant.frag.qsb vibrant.frag
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 tone;
};
layout(binding = 1) uniform sampler2D source;
void main()
{
    fragColor = tone * texture(source, qt_TexCoord0).a * qt_Opacity;
}
