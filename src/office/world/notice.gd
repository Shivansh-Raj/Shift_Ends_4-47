@tool
class_name Notice
extends Interactable
## A notice on a wall: a room policy (FAC-022), a sign, or a handwritten note (docs/office/PLAN.md 3.5, 3.3.5).
## Its words come from CONTENT, never from the scene: `policy_id` names a policy or an unverified instruction
## (content/policies), and the notice shows that definition's text. A plain sign uses `sign_text` (decor, binds nothing).
## Reading it (E) is the `read` action (WorldState.read) and opens the HUD's reader with the exact text plus what the
## paper physically looks like: a verified notice carries its reference and the issuer's stamp; an unverified note says
## what it is ("handwritten, no reference, no stamp"), so a careful player can doubt it and check the Policy Register.

@export var policy_id: StringName
@export_multiline var sign_text := ""
@export var face_text := ""                    ## T3: what the paper shows from a distance (a binder's spine); E reads sign_text
@export var size := Vector3(0.5, 0.36, 0.02)

var _label3d: Label3D


func aim_size() -> Vector3:
	return Vector3(size.x, size.y, 0.12)


func _build() -> void:
	set_aim_box(aim_size())
	var verified: bool = bool(_def().get("verified", true))
	var board := make_box(size, Vector3.ZERO, "ceiling")
	board.set_meta("look", true)
	var paper := StandardMaterial3D.new()          # plain paper: text must read cleanly (no speckled texture under it)
	paper.albedo_color = Color(0.93, 0.91, 0.85) if verified else Color(0.96, 0.93, 0.72)
	paper.roughness = 1.0
	board.material_override = paper
	_label3d = make_label(_short_text(), Vector3(0, 0, size.z * 0.5 + 0.004), 0.0012, Color(0.1, 0.1, 0.12))
	_label3d.outline_size = 0
	_label3d.width = size.x / _label3d.pixel_size * 0.9      # wrap inside the paper, whatever its size
	_label3d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not verified:
		_label3d.modulate = Color(0.12, 0.18, 0.45)          # ballpoint blue
		_label3d.rotation_degrees.z = -3.0


func _def() -> Dictionary:
	if Engine.is_editor_hint() or policy_id == &"":
		return {}
	return Content.policies.get(String(policy_id), {})


func _short_text() -> String:
	if Engine.is_editor_hint():
		return String(policy_id) if policy_id != &"" else sign_text
	var p := _def()
	if p.is_empty():
		return face_text if face_text != "" else sign_text
	var body := "\n".join((p.get("rules", []) as Array).filter(func(r: Dictionary) -> bool: return r.effect != "set_env").map(func(r: Dictionary) -> String: return String(r.text)))
	if not bool(p.get("verified", true)):
		return body
	return "%s\n%s\n%s · %s" % [String(p.get("title", "")).to_upper(), body, p.get("ref", ""), String(p.authority).to_upper()]


## The reader's text: exact words + the physical facts of the paper (tested headless).
func reader_text() -> String:
	var p := _def()
	if p.is_empty():
		return sign_text
	if bool(p.get("verified", true)):
		return "%s\n\n%s\n\nReference %s · issued by %s · stamped" % [String(p.get("title", "")).to_upper(), _rules_text(p), p.get("ref", ""), String(p.authority).capitalize()]
	return "%s\n\n(%s)" % [_rules_text(p), String(p.get("appearance", "No reference number. No stamp."))]


func _rules_text(p: Dictionary) -> String:
	return "\n".join((p.get("rules", []) as Array).filter(func(r: Dictionary) -> bool: return r.effect != "set_env").map(func(r: Dictionary) -> String: return String(r.text)))


func prompt(_ctx: Dictionary) -> Dictionary:
	return {"primary": "Read"}


func primary(_ctx: Dictionary) -> void:
	if Shift.active:
		Shift.perform({"verb": "read", "args": {"notice": String(object_id)}})
	var w := OfficeWorld.of(self)
	if w:
		w.notice_read.emit(self)
