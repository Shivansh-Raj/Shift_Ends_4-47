shader_type spatial;
// The Waiting Room's walls, floor and ceiling. Axis-aligned boxes, so ONE projection per face (picked from the normal) instead of triplanar's three.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D wood_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile = 0.5;
uniform float wainscot = 0.0;     // 1 = wood panelling up to 1.35 m with a rail and a skirting board
uniform float bow = 0.0;          // metres the ceiling breathes
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform vec3 tint : source_color = vec3(1.0);   // office expansion: a floor's own colour cast (1 = unchanged)
uniform float floor_y = 0.0;                     // office expansion: the floor the panelling stands on (Floor 2: 4 m)
varying vec3 wp;
varying vec2 uvw;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (bow > 0.0 && n.y < -0.5) {
		// each 1 m tile sags and recovers at its own pace, as if something were lying on top of it
		vec2 c = floor(w.xz);
		float h = fract(sin(dot(c, vec2(12.9898, 78.233))) * 43758.5453);
		vec2 f = fract(w.xz);
		float dome = sin(f.x * PI) * sin(f.y * PI);
		float breathe = 0.5 + 0.5 * sin(TIME * 0.74 + h * 6.28);
		w.y -= dome * bow * (0.25 + breathe) * step(0.55, h) * 1.6;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	}
	vec3 t;
	if (abs(n.y) > 0.5) { uvw = w.xz; t = vec3(1.0, 0.0, 0.0); }
	else if (abs(n.x) > 0.5) { uvw = vec2(w.z * -sign(n.x), -w.y); t = vec3(0.0, 0.0, -sign(n.x)); }
	else { uvw = vec2(w.x * sign(n.z), -w.y); t = vec3(sign(n.z), 0.0, 0.0); }
	TANGENT = normalize((inverse(MODEL_MATRIX) * vec4(t, 0.0)).xyz);
	BINORMAL = normalize(cross(NORMAL, TANGENT));
	wp = w;
}

void fragment() {
	vec2 u = uvw * tile;
	vec3 a = texture(albedo_tex, u).rgb;
	vec3 o = texture(orm_tex, u).rgb;
	vec3 n = texture(normal_tex, u).rgb;
	float ro = o.g;
	if (wainscot > 0.5) {
		float y = wp.y - floor_y;
		if (y < 1.35 && y > -0.02) {
			vec2 wu = vec2(uvw.x * 0.5, (1.35 - y) / 1.35);
			a = texture(wood_tex, wu).rgb;
			n = texture(wood_nrm, wu).rgb;
			ro = 0.5;
		}
		float rail = smoothstep(0.065, 0.05, abs(y - 1.38)) + smoothstep(0.10, 0.085, abs(y - 0.08));
		a = mix(a, vec3(0.085, 0.045, 0.025) * (1.0 + 1.5 * smoothstep(0.02, 0.05, y - 1.38)), clamp(rail, 0.0, 1.0));
		float crown = smoothstep(6.55, 6.6, y);
		a = mix(a, vec3(0.12, 0.10, 0.07), crown);
		a *= mix(1.0, 0.45, smoothstep(4.6, 6.6, y));        // the corners of the room never quite get lit
	}
	ALBEDO = a * tint;
	ROUGHNESS = ro;
	SPECULAR = 0.4;
	NORMAL_MAP = n;
	EMISSION = emission * emission_energy * (0.35 + a);
}
