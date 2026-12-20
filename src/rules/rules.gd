extends Node
## RULES (autoload). Data-driven in config/rules.json. One "rewrite" is active at a time, plus any
## number of timed buffs (from Shoulder Votes). Systems ask Rules.mod("key") - the product of every
## active source's multiplier for that key (default 1.0). Nothing else needs to know which rule is on.

signal rule_changed(def: Dictionary)      ## {} when cleared
signal buff_changed

var defs: Array = []
var active: Dictionary = {}
var buffs: Array = []     ## {name, mods, left}
var _flipped := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var f := FileAccess.open("res://config/rules.json", FileAccess.READ)
	if f:
		var j: Variant = JSON.parse_string(f.get_as_text())
		if j is Dictionary:
			defs = j.rules


func _process(dt: float) -> void:
	if buffs.is_empty():
		return
	var changed := false
	for b in buffs.duplicate():
		b.left -= dt
		if b.left <= 0.0:
			buffs.erase(b)
			changed = true
	if changed:
		buff_changed.emit()


func mod(key: String) -> float:
	var m := 1.0
	if active.has("mods") and active.mods.has(key):
		m *= float(active.mods[key])
	for b in buffs:
		if b.mods.has(key):
			m *= float(b.mods[key])
	return m


func find(id: String) -> Dictionary:
	for d in defs:
		if d.id == id:
			return d
	return {}


func activate(id: String) -> bool:
	var d := find(id)
	if d.is_empty():
		return false
	_unflip()
	active = d
	if mod("flip_gravity") > 0.5:
		_flipped = true
		Game.set_gravity_dir(Vector3.UP)
	rule_changed.emit(d)
	return true


func clear() -> void:
	_unflip()
	active = {}
	rule_changed.emit({})


func add_buff(buff_name: String, mods: Dictionary, dur: float) -> void:
	for b in buffs:
		if b.name == buff_name:
			b.left = dur
			buff_changed.emit()
			return
	buffs.append({"name": buff_name, "mods": mods, "left": dur})
	buff_changed.emit()


func clear_buffs() -> void:
	buffs.clear()
	buff_changed.emit()


## Debug: cycle none -> every rule -> none.
func cycle() -> void:
	var idx := -1
	for i in defs.size():
		if defs[i].id == active.get("id", ""):
			idx = i
	if idx + 1 >= defs.size():
		clear()
	else:
		activate(defs[idx + 1].id)


func color_of(d: Dictionary) -> Color:
	return Color.html(d.get("color", "ffffff"))


func _unflip() -> void:
	if _flipped:
		_flipped = false
		Game.reset_gravity()
