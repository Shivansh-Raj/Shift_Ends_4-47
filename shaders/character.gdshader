shader_type spatial;
// The ONE shader for every character, hand, weapon and gib (one shader = one first-run compile, about 3 s saved per extra one).
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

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
instance uniform float viewmodel = 0.0;   // >0: first-person. The value re-scales x/y to the hands' own FOV; depth is squeezed so hands never clip into walls

varying vec3 local_pos;

float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vnoise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
			mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void vertex() {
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
		emis += vec3(1.0, 0.32, 0.05) * smoothstep(0.52, 0.75, n) * burn * 3.0;
	}
	if (impact > 0.0) {
		// graphic two-tone frame: lit side white, shaded side black
		float l = step(0.45, dot(NORMAL, normalize(vec3(0.35, 0.8, 0.5))) * 0.5 + 0.5);
		alb = mix(alb, vec3(0.0), impact);
		emis = mix(emis, vec3(l * 2.4), impact);
		rough = mix(rough, 1.0, impact);
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal * 0.45;     // no reflection probes in a streamed corridor: full metal would render black
	SPECULAR = 0.45;
	EMISSION = emis;
}
