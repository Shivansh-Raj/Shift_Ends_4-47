class_name Meta
extends RefCounted
## M6 meta-loop: closes a run into Progress (Stubs, best, fragments, run history) and answers "what did this run unlock?".

static var fragments: Array = []


static func load_fragments() -> Array:
	if fragments.is_empty():
		var f := FileAccess.open("res://config/fragments.json", FileAccess.READ)
		var j: Variant = JSON.parse_string(f.get_as_text()) if f else null
		fragments = (j as Dictionary).fragments if j is Dictionary else []
	return fragments


## The next fragment, if its condition is met. Strictly in order: never skips ahead.
static func next_fragment(run: Dictionary) -> Dictionary:
	Progress.ensure()
	var have: Array = Progress.data.fragments
	for fr in load_fragments():
		if have.has(fr.id) or fr.get("secret", false):
			continue
		var u: Dictionary = fr.unlock
		var ok := true
		if u.has("event") and u.event == "seated":
			ok = true
		if u.has("distance") and int(run.get("distance", 0)) < int(u.distance):
			ok = false
		if u.has("kills_total") and Progress.count("kills_total") < int(u.kills_total):
			ok = false
		if u.has("rewrites_total") and Progress.count("rewrites_total") < int(u.rewrites_total):
			ok = false
		if u.has("runs") and Progress.count("runs") < int(u.runs):
			ok = false
		return fr if ok else {}
	return {}


## variety-2: SECRET fragments (f_013) unlock out of story order, the moment their flag is set
static func next_secret() -> Dictionary:
	Progress.ensure()
	var have: Array = Progress.data.fragments
	for fr in load_fragments():
		if fr.get("secret", false) and not have.has(fr.id) and Progress.flag(String(fr.unlock.get("flag", ""))):
			return fr
	return {}


## Credit the run. Returns {stubs, total_stubs, pb, fragment}
static func close_run(run: Dictionary) -> Dictionary:
	Progress.ensure()
	var pb: bool = int(run.distance) > int(Progress.data.best.distance)
	run["pb"] = pb
	var stubs := RunScore.stubs_for(run)
	Progress.data.stubs = int(Progress.data.stubs) + stubs
	if pb:
		Progress.data.best.distance = int(run.distance)
		Progress.data.best.time = float(run.get("time", 0.0))
	Progress.data.best.stubs = maxi(int(Progress.data.best.stubs), stubs)
	var fr := next_secret()
	if fr.is_empty():
		fr = next_fragment(run)
	if not fr.is_empty():
		(Progress.data.fragments as Array).append(fr.id)
	var hist: Array = Progress.data.runs
	hist.append({"distance": int(run.distance), "stubs": stubs, "pb": pb, "when": Time.get_datetime_string_from_system()})
	while hist.size() > 20:
		hist.remove_at(0)
	Progress.save()
	return {"stubs": stubs, "total_stubs": int(Progress.data.stubs), "pb": pb, "fragment": fr}
