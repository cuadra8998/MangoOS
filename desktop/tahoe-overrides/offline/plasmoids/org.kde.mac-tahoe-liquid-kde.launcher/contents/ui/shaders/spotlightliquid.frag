// MangoOS: Spotlight's liquid opening (macOS 26). The search bar and the four
// mode circles drawn as ONE shape: smooth unions of a capsule and circles, so
// the circles grow out of the bar's end as a blob, neck off and bead apart.
// Compile: qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o spotlightliquid.frag.qsb spotlightliquid.frag
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;        // item size (logical px)
    float barRight;   // right end of the bar
    float barHeight;  // the bar's height; everything is centred on it
    vec4 centers;     // x of the four circles' centres
    float radius;     // the circles' radius
    vec4 stretch;     // each circle's width over its height (it comes off stretched)
    float blend;      // how far the drip melts into the circles
    vec4 gaps;        // how far each circle melts into the next (xyz: left to right)
    float barBlend;   // how far the circles melt into the bar
    float tail;       // half-thickness of the drip joining the circles (0: none)
    float rimWidth;
    float pixel;      // one device pixel in logical px (antialiasing)
    vec4 fill;        // straight (not premultiplied) colours
    vec4 rim;
};

float smin(float a, float b, float k)
{
    if (k <= 0.0)
        return min(a, b);
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

float circle(vec2 p, float cx, float sx, float cy)
{
    vec2 q = vec2((p.x - cx) / max(sx, 0.01), p.y - cy);
    return length(q) - radius;
}

void main()
{
    vec2 p = qt_TexCoord0 * size;
    float half_ = barHeight * 0.5;
    float x = clamp(p.x, half_, max(half_, barRight - half_));
    float bar = length(p - vec2(x, half_)) - half_;
    float c = circle(p, centers.x, stretch.x, half_);
    c = smin(c, circle(p, centers.y, stretch.y, half_), gaps.x);
    c = smin(c, circle(p, centers.z, stretch.z, half_), gaps.y);
    c = smin(c, circle(p, centers.w, stretch.w, half_), gaps.z);
    if (tail > 0.05) {
        float tx = clamp(p.x, centers.x, centers.w);
        c = smin(c, length(p - vec2(tx, half_)) - tail, blend);
    }
    float d = radius > 0.05 ? smin(bar, c, barBlend) : bar;

    float inside = clamp(0.5 - d / pixel, 0.0, 1.0);
    float band = abs(d + rimWidth * 0.5) - rimWidth * 0.5;
    float edge = clamp(0.5 - band / pixel, 0.0, 1.0) * inside * rim.a;
    vec4 col = vec4(fill.rgb * fill.a, fill.a) * inside;
    col = vec4(rim.rgb, 1.0) * edge + col * (1.0 - edge);
    fragColor = col * qt_Opacity;
}
