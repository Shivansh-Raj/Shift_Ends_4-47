shader_type canvas_item;
// Full-screen presentation pass for the low-res 3D render.
// Runs on a plain 2D TextureRect, so it works identically on desktop and in
// WebGL2 (no depth/normal texture needed). Also the home of future juice:
// aberration / distortion / impact flash are just uniforms.

uniform sampler2D screen_tex : source_color, filter_linear, repeat_disable;
uniform vec2 src_size = vec2(480.0, 270.0);   // internal render resolution
uniform float scale = 3.0;                     // screen pixels per internal pixel
uniform float outline : hint_range(0.0, 1.0) = 0.45;
uniform float posterize = 28.0;                // colour levels per channel
uniform float dither : hint_range(0.0, 1.0) = 0.5;
uniform float vignette : hint_range(0.0, 1.0) = 0.38;
uniform float aberration : hint_range(0.0, 0.05) = 0.0;
uniform float distortion : hint_range(0.0, 1.0) = 0.0;
uniform float speed_fx : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash : source_color = vec4(1.0, 1.0, 1.0, 0.0);  // rgb colour, a amount
uniform vec3 tint = vec3(1.0, 1.0, 1.0);
uniform float glare : hint_range(0.0, 1.0) = 0.0;   // Run Mode: the Usher's lamp, warm light creeping in from the screen borders

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int idx = x + y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[idx] / 16.0 - 0.5;
}

// "Sharp bilinear": crisp texel centres, smoothed edges, so non-integer
// upscales don't produce uneven pixel widths.
vec2 sharp_uv(vec2 uv) {
	vec2 texel = uv * src_size;
	vec2 fl = floor(texel);
	vec2 s = fract(texel);
	vec2 region = vec2(0.5 - 0.5 / max(scale, 1.0));
	vec2 cd = s - 0.5;
	vec2 f = (cd - clamp(cd, -region, region)) * max(scale, 1.0) + 0.5;
	return (fl + f) / src_size;
}

vec3 grab(vec2 uv) {
	return texture(screen_tex, uv).rgb;
}

void fragment() {
	vec2 uv = UV;
	vec2 c = uv - 0.5;
	// screen distortion (shockwave-style bulge, driven by juice later)
	uv += c * dot(c, c) * distortion * 1.5;

	float ab = aberration + speed_fx * 0.004 * length(c) * 2.0;
	vec2 suv = sharp_uv(uv);
	vec3 col;
	col.r = grab(sharp_uv(uv + c * ab)).r;
	col.g = grab(suv).g;
	col.b = grab(sharp_uv(uv - c * ab)).b;

	// Edge darkening from luminance discontinuities (pixel outlines).
	vec2 px = 1.0 / src_size;
	vec2 cuv = (floor(uv * src_size) + 0.5) / src_size;
	float l0 = dot(grab(cuv), vec3(0.3, 0.59, 0.11));
	float lx = dot(grab(cuv + vec2(px.x, 0.0)), vec3(0.3, 0.59, 0.11));
	float ly = dot(grab(cuv + vec2(0.0, px.y)), vec3(0.3, 0.59, 0.11));
	float lnx = dot(grab(cuv - vec2(px.x, 0.0)), vec3(0.3, 0.59, 0.11));
	float lny = dot(grab(cuv - vec2(0.0, px.y)), vec3(0.3, 0.59, 0.11));
	float edge = max(max(abs(l0 - lx), abs(l0 - ly)), max(abs(l0 - lnx), abs(l0 - lny)));
	// only the darker side of an edge gets the line, so bright trim stays bright
	float is_dark_side = step(l0, max(max(lx, ly), max(lnx, lny)));
	col *= 1.0 - smoothstep(0.10, 0.35, edge) * outline * is_dark_side;

	// ordered dither + posterize on the internal pixel grid
	float d = bayer4(floor(uv * src_size)) * dither / posterize;
	col = floor((col + d) * posterize + 0.5) / posterize;

	col *= tint;

	// vignette + speed darkening at the edges
	float v = smoothstep(0.35, 0.95, length(c) * 1.25);
	col *= 1.0 - v * (vignette + speed_fx * 0.35);

	// edge glare: warm, additive, strongest at the borders, with a slow flicker (the projector lamp)
	float g = smoothstep(0.32, 0.8, length(c) * 1.3) * glare;
	g *= 0.9 + 0.1 * sin(TIME * 24.0 + c.x * 6.0);
	vec3 warm = mix(vec3(1.0, 0.62, 0.22), vec3(1.0, 0.95, 0.78), g * g);
	col = mix(col * (1.0 - 0.3 * g), warm, clamp(g * 0.85, 0.0, 1.0));

	col = mix(col, flash.rgb, flash.a);
	COLOR = vec4(col, 1.0);
}
