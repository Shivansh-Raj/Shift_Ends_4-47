class_name Mechanics
extends RefCounted
## Gameplay variety (doc 19): which mechanic chunks may appear where, and which variant. Data in config/mechanics.json.
##   * nothing before its first_after_m in a run; a variant not before its after_m
##   * TEACH, THEN TWIST: until you have passed one (Progress flag seen_<mechanic>), only variant 0 (the teaching one),
##     and never as the first thing in a hot stretch (the Director only deals it when the target heat is <= 2)
##   * a variant marked flip_ok false never appears upside down

const CHUNKS := {"beam_hall": "beam", "beam_pews": "beam", "number_fork": "lanes", "form_hall": "forms", "door_fork": "doors", "staff_corridor": "staff"}


static func mechanic_of(id: String) -> String:
	return CHUNKS.get(id, "")


static func data(mech: String) -> Dictionary:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://config/mechanics.json"))
	return (j as Dictionary).get(mech, {}) if j is Dictionary else {}


static func variants(id: String) -> Array:
	var m := mechanic_of(id)
	if m == "":
		return []
	return data(m).get("variants", {}).get(id, [])


static func allowed_variants(id: String, dist: float, flip: bool, ctx := {}) -> Array[int]:
	var out: Array[int] = []
	var m := mechanic_of(id)
	var vs := variants(id)
	var first := float(data(m).get("first_after_m", 0.0))
	if dist < first:
		return out
	var taught := Progress.flag("seen_" + m)
	for i in vs.size():
		var v: Dictionary = vs[i]
		if dist < float(v.get("after_m", 0.0)):
			continue
		if flip and not v.get("flip_ok", true):
			continue
		if not taught and i != 0:
			continue
		if v.has("needs") and String(ctx.get(String(v.needs), "")) == "":
			continue                                   # e.g. a memory fork needs a number shown before
		out.append(i)
	return out


## the Director: may this chunk be dealt now? (`want` = target heat)
static func allowed(id: String, dist: float, flip: bool, want: int, ctx := {}) -> bool:
	if mechanic_of(id) == "":
		return true
	var a := allowed_variants(id, dist, flip, ctx)
	if a.is_empty():
		return false
	if not Progress.flag("seen_" + mechanic_of(id)) and want > 2:
		return false                                   # never introduced inside a combo
	return true


static func pick_variant(id: String, dist: float, flip: bool, rng: RandomNumberGenerator, forced := -1, ctx := {}) -> int:
	var a := allowed_variants(id, dist, flip, ctx)
	if forced >= 0:
		var vs := variants(id)
		if forced < vs.size() and (not flip or vs[forced].get("flip_ok", true)):
			return forced
		return 0
	if a.is_empty():
		return 0
	var vs2 := variants(id)
	for i in a:
		if vs2[i].has("needs"):
			return i                                   # a prepared twist (the number was shown) is used at once
	return a[rng.randi() % a.size()]
