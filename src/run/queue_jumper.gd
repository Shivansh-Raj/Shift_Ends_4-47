class_name QueueJumper
extends Rusher
## Waiting Room ambusher (a Rusher tuned for a runner). Waits behind the chair rows, then bursts
## out across your lane. Tell: numbered bib flashes red + NOW SERVING ding (the telegraph), then it
## lunges AHEAD of where you are running. Parry it, dash it, slide it, or just outrun it.

var body: JumperBody
var _last_dir := Vector3.ZERO
var _last_kind := "melee"


func _ready() -> void:
	dormant = true
	speed_mult = 1.75
	range_mult = 1.8
	tele_mult = 0.8
	lead = 0.22
	body_color = Color(0.7, 0.28, 0.12)
	super._ready()
	if Game.new_art:
		for c in get_children():
			if c is MeshInstance3D:
				(c as MeshInstance3D).visible = false        # the capsule placeholder
		_hp_label.visible = false
		body = JumperBody.new()
		body.host = self
		add_child(body)


## TELEGRAPH RULE (doc 11, 4.5): the tell starts at a constant PLACE (about 11-13 m out) whatever your speed, and lasts
## 0.8 s at Cruise, 0.7 at Flow, 0.6 at Overdrive. Only with the new art: the placeholder keeps the M2 timing.
func telegraph_time() -> float:
	if body == null:
		return super.telegraph_time()
	return _tele * tele_mult / 0.8           # the tutorial slows the first one down (tele_mult 2.7)


var _tele := 0.8


func _own_death() -> bool:
	return Game.new_art and Gore.active()


func _early_tell() -> bool:
	return body != null


func _tell_distance() -> float:
	if body == null or _player == null:
		return super._tell_distance()
	var v := _player.horizontal_speed()
	_tele = clampf(remap(v, 14.0, 22.0, 0.8, 0.6), 0.6, 0.8)
	return clampf(v * _tele + 1.0, 6.5, 14.0)


func _crouch() -> void:
	if body == null:
		super._crouch()


func take_hit(info: DamageInfo) -> bool:
	if dead:
		return false
	_last_dir = info.direction
	_last_kind = info.kind if info.kind in ["blast", "heavy"] else ("shot" if info.weak else "melee")
	if body:
		body.hit(info.direction, 1.6 if info.heavy else 1.0)
		Gore.hit(aim_point(), info.direction, info.heavy)
	return super.take_hit(info)


func clear_frozen() -> void:
	_shatter_next = frozen_t > 0.0
	super.clear_frozen()


var _shatter_next := false

func _die() -> void:
	if body:
		var carry := _player.velocity if _player else Vector3.ZERO
		body.visible = true
		Gore.kill(body, _last_dir, _last_kind, frozen_t > 0.0 or _shatter_next, carry, get_parent())
		body = null
	super._die()
