shader_type canvas_item;
// THE NIGHT SHIFT (doc 18): the comic-panel pass. A 3D panel render becomes a printed manga panel:
//   pen contours (Sobel on luminance AND on depth-free colour edges), solid blacks, a 45-degree dot screentone for the
//   mid-tones, paper for the lights, and SPOT COLOUR only where the scene is warm (threats, the match: red-orange) or
//   white-gold (the glyph, the guard's torch). Everything else is ink on paper, so the first warm colour (panel 11)
//   is an event. Runs on the TextureRect that shows the panel's SubViewport.

uniform vec2 src_size = vec2(1600.0, 900.0);     // the panel render, in pixels
uniform float tone_cell = 7.0;                    // screentone cell, in render pixels
uniform float pen = 1.0;                          // contour strength
uniform float black_level : hint_range(0.0, 0.5) = 0.13;   // below this: solid ink
uniform float paper_level : hint_range(0.3, 1.0) = 0.70;   // above this: bare paper
uniform float spot : hint_range(0.0, 1.0) = 1.0;           // how much spot colour survives (0 = pure black and white)
uniform float exposure = 1.35;
uniform float fade : hint_range(0.0, 1.0) = 0.0;           // to paper (panel transitions)
uniform float vignette : hint_range(0.0, 1.0) = 0.0;       // falloff away from the focal point: the focal is the brightest, the rest drops off
uniform vec2 vig_center = vec2(0.5, 0.5);                    // (panel UV) the focal point
uniform float vig_radius : hint_range(0.1, 2.0) = 0.75;      // where the falloff is complete, as a fraction of the panel's longer half-side
uniform float fill : hint_range(0.0, 0.5) = 0.0;             // lifts the darkest values a little (a fill floor), before the tone is cut
uniform sampler2D paper_tex : filter_linear, repeat_enable;

const vec3 W = vec3(0.3, 0.59, 0.11);
const vec3 INK = vec3(0.06, 0.055, 0.07);
const vec3 PAPER = vec3(0.94, 0.91, 0.84);

#define lum(uv) dot(texture(TEXTURE, uv).rgb * exposure, W)

void fragment() {
	vec2 uv = UV;
	vec3 col = texture(TEXTURE, uv).rgb * exposure;
	float aspect = src_size.x / src_size.y;
	float vd = length((uv - vig_center) * vec2(aspect, 1.0)) / (vig_radius * 0.5 * max(aspect, 1.0));
	col = col * (1.0 - vignette * smoothstep(0.25, 1.0, vd)) + vec3(fill) * (1.0 - vignette * smoothstep(0.25, 1.0, vd) * 0.6);
	float l = dot(col, W);
	vec2 px = 1.0 / src_size;
	// pen: Sobel at 1.6 px (a slightly heavy nib), normalised by local brightness so dark rooms still get lines
	vec2 q = px * 1.6;
	float a00 = lum(uv + q * vec2(-1, -1)), a10 = lum(uv + q * vec2(0, -1)), a20 = lum(uv + q * vec2(1, -1));
	float a01 = lum(uv + q * vec2(-1, 0)), a21 = lum(uv + q * vec2(1, 0));
	float a02 = lum(uv + q * vec2(-1, 1)), a12 = lum(uv + q * vec2(0, 1)), a22 = lum(uv + q * vec2(1, 1));
	float gx = a20 + 2.0 * a21 + a22 - a00 - 2.0 * a01 - a02;
	float gy = a02 + 2.0 * a12 + a22 - a00 - 2.0 * a10 - a20;
	float line = smoothstep(0.09, 0.30, length(vec2(gx, gy)) / (0.18 + l)) * pen;
	// tone: solid black / dot screen / paper
	float tone = pow(clamp(l, 0.0, 1.0), 0.8);
	vec2 p = uv * src_size;
	vec2 r = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * p / tone_cell;
	float d = length(fract(r) - 0.5);                       // 0 at a dot centre, ~0.7 at the corners
	float cover = clamp((paper_level - tone) / max(paper_level - black_level, 0.01), 0.0, 1.0);   // 0 = paper .. 1 = black
	float dot_r = sqrt(cover) * 0.72;
	float ink_amt = 1.0 - smoothstep(dot_r - 0.06, dot_r + 0.06, d);
	ink_amt = max(ink_amt, step(tone, black_level));
	vec3 paper = PAPER * (0.90 + 0.12 * texture(paper_tex, uv * vec2(src_size.x / src_size.y, 1.0) * 1.3).r);
	vec3 outc = mix(paper, INK, ink_amt);
	// spot colour: warm threats (saturated red/orange) and white-gold (bright, warm, low saturation)
	float mx = max(col.r, max(col.g, col.b)), mn = min(col.r, min(col.g, col.b));
	float sat = (mx - mn) / max(mx, 0.02);
	float warm = smoothstep(0.45, 0.75, sat) * step(col.b * 1.4, col.r) * smoothstep(0.10, 0.30, mx);
	float gold = smoothstep(0.82, 0.98, mx) * smoothstep(0.10, 0.28, sat) * (1.0 - smoothstep(0.38, 0.5, sat)) * step(col.b * 1.15, col.r) * (1.0 - warm);
	vec3 warm_c = mix(vec3(0.78, 0.16, 0.08), vec3(1.0, 0.55, 0.16), smoothstep(0.3, 0.9, l));
	vec3 gold_c = vec3(1.0, 0.93, 0.66);
	outc = mix(outc, mix(outc * 0.25 + warm_c, warm_c, 0.75), warm * spot);
	outc = mix(outc, gold_c, gold * spot * 0.9);
	outc = mix(outc, INK, line * (1.0 - 0.6 * max(warm, gold) * spot));
	outc = mix(outc, PAPER, fade);
	COLOR = vec4(outc, 1.0);
}
