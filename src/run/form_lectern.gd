class_name FormLectern
extends StaticBody3D
## STAMP THE FORM (doc 19 2.4): paperwork as a verb. A lectern holds a form glowing white-gold, with ONE huge word for a title
## (SHUTTERS, QUEUE, LIGHTS, WET, or Dunmore's 7-B: DO NOT READ). Hit it with the sword or shoot it: STAMPED. Its rule
## holds for the next two chunks, then lapses (RunLevel.apply_form):
##   12 PERMIT: SHUTTERS    shutters stay open                          (Azrael's neat hand)
##   31 DISMISSAL: QUEUE    dormant Queue Jumpers stay dormant           (Azrael)
##   9  POWER: LIGHTS OUT   no beam; hazards lit only by their own tells (Malice's scrawl)
##   40 FACILITIES: WET     every floor a boost lane; you cannot stop    (Malice)
##   7-B (Dunmore's)        do not read: one of the above, revealed when stamped
## A hit target like the Parry Bell (enemy layer, aim-assist target), so the sword, the revolver and aim assist just work.

signal stamped(rule: String)

const FORMS := {
	"shutters": {"no": "12", "kind": "PERMIT", "word": "SHUTTERS", "by": "azrael", "line": "Shutters stay open. Two rooms."},
	"queue": {"no": "31", "kind": "DISMISSAL", "word": "QUEUE", "by": "azrael", "line": "The queue is dismissed."},
	"lights": {"no": "9", "kind": "POWER", "word": "LIGHTS", "by": "malice", "line": "LIGHTS OUT. You're welcome."},
	"wet": {"no": "40", "kind": "FACILITIES", "word": "WET", "by": "malice", "line": "Wet floors. No brakes, Boss."},
	"7b": {"no": "7-B", "kind": "DUNMORE", "word": "DO NOT READ", "by": "dunmore", "line": ""},
}
const RULES := ["shutters", "queue", "lights", "wet"]

var form := "shutters"
var rule := ""                 ## what it actually does (7-B: decided when stamped)
var done := false
var by_what := ""              ## (tests) "sword" / "gun" / ...
var _sheet: MeshInstance3D
var _stamp: Label3D
var _glow: StandardMaterial3D
var _t := 0.0


func _ready() -> void:
	add_to_group("form_lectern")
	add_to_group("assist_target")
	collision_layer = PlayerController.LAYER_ENEMY
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.9, 1.5, 0.7)
	cs.shape = bs
	cs.position = Vector3(0, 0.95, 0)
	add_child(cs)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.16, 0.13, 0.11)
	_box(Vector3(0.12, 1.1, 0.12), Vector3(0, 0.55, 0), dark)
	_box(Vector3(0.6, 0.05, 0.45), Vector3(0, 0.03, 0), dark)
	var top := _box(Vector3(0.8, 0.06, 0.6), Vector3(0, 1.15, 0), dark)
	top.rotation.x = 0.45
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.albedo_color = Color(1.0, 0.95, 0.78)
	_sheet = _box(Vector3(0.62, 0.01, 0.46), Vector3(0, 1.19, 0.0), _glow)
	_sheet.rotation.x = 0.45
	var f: Dictionary = FORMS[form]
	# the ONE word, huge, readable at a glance; the form number and whose handwriting, small
	var word := _label(String(f.word), Vector3(0, 2.5, 0.0), 0.016 if form != "7b" else 0.011, Color(1.0, 0.95, 0.8), 72)
	word.name = "Word"
	_label("FORM %s  %s" % [f.no, f.kind], Vector3(0, 1.72, 0.0), 0.0035, Color(0.95, 0.9, 0.75), 40)
	var hand: String = {"azrael": "(neatly) A.", "malice": "(scrawled) M!!", "dunmore": "(stamped) Mr. D."}[String(f.by)]
	_label(hand, Vector3(0, 1.5, 0.0), 0.0028, Color(0.9, 0.85, 0.7), 36)
	_stamp = _label("APPROVED", Vector3(0, 1.95, 0.08), 0.008, Color(0.75, 0.12, 0.1), 72)
	_stamp.rotation.z = 0.25
	_stamp.visible = false
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.94, 0.78)
	l.light_energy = 1.2
	l.omni_range = 3.5
	add_child(l)
	l.position = Vector3(0, 1.6, 0.6)


func _box(size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = pos
	return mi


static var _bold: FontVariation

## heavy lettering: the ink grade draws a pen line along both edges of every stroke, so thin letters go dark at range
static func bold_font() -> FontVariation:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 1.4
	return _bold


func _label(t: String, pos: Vector3, px: float, col: Color, fs: int) -> Label3D:
	var l := Label3D.new()
	l.font = bold_font()
	l.text = t
	l.pixel_size = px
	l.font_size = fs
	l.modulate = col
	l.outline_size = 0                                   # (an outline pass could sort over the fill: bright letters alone read)
	l.shaded = false
	# (faces +Z, the way you come; a billboard label rendered its fill dark under the ink grade)
	add_child(l)
	l.position = pos
	return l


func aim_point() -> Vector3:
	return global_position + global_basis.y * 1.3


func take_hit(info: DamageInfo) -> bool:
	stamp(String(info.kind) if info else "hit")
	return false


## Returns true if this call stamped it.
func stamp(by: String) -> bool:
	if done:
		return false
	done = true
	by_what = by
	rule = form if form != "7b" else RULES[randi() % RULES.size()]
	_stamp.visible = true
	_stamp.text = "APPROVED" if form != "7b" else "APPROVED\n(%s)" % String(FORMS[rule].word)
	_glow.albedo_color = Color(0.55, 0.52, 0.45)
	Juice.play("g_snap1", -2.0)
	Juice.play("pr_paper", -6.0)
	Juice.shake(0.15)
	Progress.set_flag("seen_forms")
	stamped.emit(rule)
	return true


var _called := false

func _process(dt: float) -> void:
	_t += dt
	if not _called and not done:
		var lv := get_tree().get_first_node_in_group("run_level") as RunLevel
		if lv and lv.player and get_parent() is Node3D:
			var ahead := (get_parent() as Node3D).to_local(lv.player.global_position).z - position.z
			if ahead > 0.0 and ahead < 40.0:
				_called = true
				lv.voice.event("form_ahead")
	if not done:
		_glow.albedo_color = Color(1.0, 0.95, 0.78) * (0.92 + 0.08 * sin(_t * 5.0))
