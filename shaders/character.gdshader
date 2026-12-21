shader_type spatial;
// The ONE shader for every character, hand, weapon and gib (one shader = one first-run compile, about 3 s saved per extra one).
// cull_disabled: a torn or cut body shows its INSIDE (back faces = hollow papier-mache, ink-soaked stuffing, brass cogs).
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_black, filter_linear_mipmap, repeat_enable;   // r = glow mask, g = roughness, b = metal
uniform float normal_depth : hint_range(0.0, 2.0) = 1.0;
uniform vec3 tint : source_color = vec3(1.0);

instance uniform vec4 glow : source_color = vec4(1.0, 0.1, 0.03, 0.0);  // colour + strength, lights the masked area (bib, blade)
instance uniform float impact = 0.0;      // >0: black/white impact frame
instance uniform float frost = 0.0;       // 0..1 ice creeping up the body
instance uniform float burn = 0.0;
instance uniform float dissolve = 0.0;    // 0..1 fade by dithered discard (no sorting, no second shader)
instance uniform float rim = 0.35;        // warm rim so threats separate from the cool room
instance uniform float viewmodel = 0.0;
// GORE (looks only). Positions are in REST space (the mesh's colour attribute), so wounds stay put however the body moves.
// wound: xyz = centre, w = radius (> 0 tears a hole with a torn rim; < 0 only soaks/stains: gloves, Off-safe marks)
instance uniform vec4 wound0 = vec4(0.0);
instance uniform vec4 wound1 = vec4(0.0);
instance uniform vec4 wound2 = vec4(0.0);
instance uniform vec4 wound3 = vec4(0.0);
instance uniform vec4 cut = vec4(0.0);       // a sword cut: discard where dot(rest, cut.xyz) > cut.w (jagged). xyz = 0: no cut
instance uniform float crumple = 0.0;        // 0..1 the body crushes in on itself like a paper bag (parry kills, shutters)
uniform float gore_tier = 1.0;               // 0 off (no holes, no cuts), 1 stylised (ink, paper, stuffing), 2 extreme (wet ichor)   // >0: first-person. The value re-scales x/y to the hands' own FOV; depth is squeezed so hands never clip into walls

varying vec3 local_pos;
varying vec3 rest;

float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vnoise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
			mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}

float wound_m(vec3 p, vec4 w) {
	if (w.w == 0.0) { return -9.0; }
	return 1.0 - length(p - w.xyz) / abs(w.w) + (vnoise(p * 38.0) - 0.5) * 0.55;
}

// gear teeth in the plane across the body (brass works behind the chest: they are not quite people)
float cogs(vec3 p) {
	vec2 q = p.xz * 9.0;
	vec2 c = floor(q + 0.5);
	vec2 f = q - c;
	float r = length(f);
	float a = atan(f.y, f.x);
	float teeth = 0.36 + 0.07 * step(0.0, sin(a * 10.0 + hash(vec3(c, 1.0)) * 6.0));
	return step(r, teeth) * (1.0 - step(r, 0.1)) * step(0.14, abs(r - 0.25));
}

void vertex() {
	rest = vec3(COLOR.r * 2.0 - 1.0, COLOR.g * 2.4 - 0.2, COLOR.b * 2.0 - 1.0);
	if (crumple > 0.0) {
		vec3 n = vec3(vnoise(rest * 7.0), vnoise(rest * 7.0 + 13.1), vnoise(rest * 7.0 + 27.7)) - 0.5;
		VERTEX += (n * 0.22 - NORMAL * 0.09 * (0.5 + n.x)) * crumple;
	}
	local_pos = VERTEX;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (viewmodel > 0.01) {
		POSITION.xy *= viewmodel;
		// reversed depth: 1 = near. Keep x/y/w, move z into the nearest tenth of the range
		POSITION.z = mix(POSITION.w, POSITION.z, 0.1);
	}
}

void fragment() {
	if (dissolve > 0.0) {
		vec2 c = floor(FRAGCOORD.xy);
		float d = fract(52.9829189 * fract(dot(c, vec2(0.06711056, 0.00583715))));
		if (d < dissolve) { discard; }
	}
	// ---- gore: the cut, the holes, the rims (all cheap: a few noise taps, only on bodies that carry them)
	float soak = 0.0;            // how ink-soaked this spot is (darkens, wets)
	float fiber = 0.0;           // torn paper rim (pale, rough)
	float crack = 0.0;           // cracked mask lines
	bool head = rest.y > 1.63 && abs(rest.x) < 0.2;
	if (gore_tier > 0.5) {
		if (dot(cut.xyz, cut.xyz) > 0.0) {
			float e = dot(rest, cut.xyz) - cut.w + (vnoise(rest * 30.0) - 0.5) * 0.035;
			if (e > 0.0) { discard; }
			soak = max(soak, smoothstep(-0.09, 0.0, e));
			fiber = max(fiber, smoothstep(-0.012, 0.0, e));
		}
		float m = max(max(wound_m(rest, wound0), wound_m(rest, wound1)), max(wound_m(rest, wound2), wound_m(rest, wound3)));
		bool hole = (wound0.w > 0.0 && wound_m(rest, wound0) > 0.0) || (wound1.w > 0.0 && wound_m(rest, wound1) > 0.0) || (wound2.w > 0.0 && wound_m(rest, wound2) > 0.0) || (wound3.w > 0.0 && wound_m(rest, wound3) > 0.0);
		if (m > -0.6) {
			if (head) {
				// a mask cracks before it breaks: dark hairline cracks radiating out, a chunk gone only at the centre
				float v = abs(vnoise(rest * 55.0) - 0.5) + abs(vnoise(rest * 23.0 + 4.0) - 0.5) * 0.6;
				crack = (1.0 - smoothstep(0.015, 0.05, v)) * smoothstep(-0.6, 0.1, m);
				if (hole && m > 0.45) { discard; }
			} else {
				if (hole && m > 0.18) { discard; }
				fiber = max(fiber, hole ? smoothstep(0.02, 0.16, m) * (1.0 - smoothstep(0.16, 0.18, m)) : 0.0);
				soak = max(soak, smoothstep(-0.6, 0.2, m));
			}
		}
	}
	vec3 alb = texture(albedo_tex, UV).rgb * tint;
	vec3 orm = texture(orm_tex, UV).rgb;
	float rough = orm.g;
	float metal = orm.b;
	vec3 emis = glow.rgb * glow.a * orm.r;
	emis += glow.rgb * max(glow.a - 1.0, 0.0) * 0.42;        // a strong glow (the tell) sets the WHOLE silhouette alight, not just the bib
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	emis += vec3(1.0, 0.55, 0.22) * fres * rim * 0.5;
	if (frost > 0.0) {
		float n = vnoise(local_pos * 9.0) * 0.6 + vnoise(local_pos * 31.0) * 0.4;
		float edge = frost * 1.35 - n * 0.35;
		float f = smoothstep(0.0, 0.18, edge - clamp(local_pos.y / 2.0, 0.0, 1.0) * 0.9 * (1.0 - frost));
		f *= smoothstep(0.0, 0.1, frost);
		alb = mix(alb, mix(vec3(0.50, 0.74, 0.86), vec3(0.93, 0.98, 1.0), n), f * 0.86);
		rough = mix(rough, 0.12 + 0.3 * n, f);
		metal *= 1.0 - f;
		emis = mix(emis, vec3(0.01, 0.05, 0.08) + vec3(0.25, 0.6, 0.75) * fres * 0.8, f);
	}
	if (burn > 0.0) {
		float n = vnoise(local_pos * 14.0 + vec3(0.0, -TIME * 3.0, 0.0));
		alb *= mix(1.0, 0.25 + 0.5 * n, burn);
		emis += vec3(1.0, 0.32, 0.05) * smoothstep(0.52, 0.75, n) * burn * burn * 3.0;   // squared: a live burn (1.0) blazes, a charred corpse (0.25) only smoulders
	}
	if (impact > 0.0) {
		// graphic two-tone frame: lit side white, shaded side black
		float l = step(0.45, dot(NORMAL, normalize(vec3(0.35, 0.8, 0.5))) * 0.5 + 0.5);
		alb = mix(alb, vec3(0.0), impact);
		emis = mix(emis, vec3(l * 2.4), impact);
		rough = mix(rough, 1.0, impact);
	}
	vec3 ichor = gore_tier > 1.5 ? vec3(0.20, 0.018, 0.024) : vec3(0.028, 0.03, 0.05);
	if (soak > 0.0) {
		alb = mix(alb, ichor + alb * 0.08, soak * 0.88);
		rough = mix(rough, 0.18, soak * 0.8);     // wet
		emis *= 1.0 - soak;
	}
	if (fiber > 0.0) {
		alb = mix(alb, vec3(0.80, 0.74, 0.62), fiber);
		rough = mix(rough, 1.0, fiber);
	}
	if (crack > 0.0) {
		alb = mix(alb, ichor * 0.6, crack);
		emis *= 1.0 - crack;
	}
	if (!FRONT_FACING) {
		// THE INSIDE: hollow papier-mache, ink-soaked stuffing; brass cogs turning behind the chest
		float straw = smoothstep(0.5, 0.8, vnoise(rest * vec3(70.0, 9.0, 70.0)));
		alb = mix(ichor * 0.7, vec3(0.55, 0.42, 0.20) * 0.5, straw * 0.7);
		rough = 0.3 + straw * 0.5;
		metal = 0.0;
		if (rest.y > 1.15 && rest.y < 1.52) {
			float g = cogs(rest + vec3(0.0, 0.0, TIME * 0.02));
			alb = mix(alb, vec3(0.62, 0.43, 0.15), g);
			metal = g;
			rough = mix(rough, 0.35, g);
		}
		emis = vec3(0.0);
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal * 0.45;     // no reflection probes in a streamed corridor: full metal would render black
	SPECULAR = 0.45;
	EMISSION = emis;
}
