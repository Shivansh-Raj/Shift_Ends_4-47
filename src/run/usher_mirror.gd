class_name UsherMirror
extends RefCounted
## Cheap "reflections" of the Usher (a planar FAKE, not a real reflection): dark glass windows on the corridor
## walls and a glossy sheen on wet floors. While he is near they show a tall silhouette with a bright
## projector-lamp head, growing and sharpening as the Gap closes. All instances share TWO materials, which
## UsherFx updates once per frame (so there is no per-prop material cost, and nothing to compile at runtime).

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, cull_disabled;
uniform float presence = 0.0;     // 0 = nothing there, 1 = on top of you
uniform float figx = 0.0;         // lateral wander of the figure (-1..1), follows the beam sweep
uniform bool floor_mode = false;
uniform vec3 glass = vec3(0.20, 0.32, 0.34);

float figure(vec2 q, float s) {
	// q: x -0.5..0.5 across, y 0..1 up from the feet. A long coat, narrow shoulders, round lamp for a head.
	float top = 0.80 * s;
	float w = mix(0.17, 0.07, clamp(q.y / max(top, 0.01), 0.0, 1.0)) * s * 1.6;
	float body = (1.0 - smoothstep(w * 0.8, w, abs(q.x))) * step(0.0, q.y) * (1.0 - smoothstep(top - 0.02, top, q.y));
	float head = 1.0 - smoothstep(0.045 * s, 0.06 * s, length(vec2(q.x, (q.y - (top + 0.05 * s)))));
	return max(body * 0.9, head);
}

void fragment() {
	vec2 uv = UV;
	float y = floor_mode ? uv.y : 1.0 - uv.y;
	vec2 q = vec2(uv.x - 0.5 - figx * 0.18, y);
	vec3 col = glass;
	float a = 1.0;
	if (floor_mode) {
		// wet sheen: faint streaks, translucent
		col = vec3(0.22, 0.55, 0.78) + 0.06 * sin(uv.x * 40.0);
		a = 0.8;
	} else {
		// window: faint corridor-light streaks + gradient
		col += vec3(0.04, 0.07, 0.06) * (1.0 - uv.y) + vec3(0.03) * step(0.5, fract(uv.x * 9.0)) * 0.3;
		float edge = min(min(uv.x, 1.0 - uv.x) * 3.0, min(uv.y, 1.0 - uv.y) * 2.2);
		col = mix(vec3(0.75, 0.62, 0.38), col, smoothstep(0.03, 0.06, edge));   // brass frame
	}
	float s = mix(0.45, 1.0, presence);
	float f = figure(q, s) * smoothstep(0.08, 0.30, presence);
	float lamp = 1.0 - smoothstep(0.0, 0.18 * s, length(vec2(q.x, q.y - (0.85 * s))));
	lamp *= smoothstep(0.08, 0.30, presence) * (0.85 + 0.15 * sin(TIME * 21.0));
	col = mix(col, vec3(0.02, 0.02, 0.03), f * 0.9);
	col += vec3(1.0, 0.8, 0.45) * lamp * (0.4 + 0.9 * presence);
	ALBEDO = col;
	ALPHA = a;
}
"""

static var wall_mat: ShaderMaterial
static var floor_mat: ShaderMaterial


static func _mat(is_floor: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	m.shader = sh
	m.set_shader_parameter("floor_mode", is_floor)
	return m


static func materials() -> Array[ShaderMaterial]:
	if wall_mat == null:
		wall_mat = _mat(false)
		floor_mat = _mat(true)
	return [wall_mat, floor_mat]


## A window on a side wall. `side` = -1 left wall, +1 right wall (already mirrored by the caller).
static func window(parent: Node3D, z: float, side: float, w := 4.0, h := 3.4, y := 3.2) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	mi.mesh = q
	mi.material_override = materials()[0]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = Vector3(side * 5.97, y, z)
	mi.rotation.y = -side * PI * 0.5
	mi.add_to_group("usher_mirror")
	return mi


## Glossy overlay on a wet floor stretch.
static func floor_sheen(parent: Node3D, cx: float, z0: float, z1: float, w: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w, absf(z1 - z0))
	q.orientation = PlaneMesh.FACE_Y
	mi.mesh = q
	mi.material_override = materials()[1]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = Vector3(cx, 0.025, (z0 + z1) * 0.5)
	mi.add_to_group("usher_mirror")
	return mi
