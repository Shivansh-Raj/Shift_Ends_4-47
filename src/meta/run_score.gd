class_name RunScore
extends Node
## M6: what a run was WORTH. Distance, kills, near-misses, parries, rewrites, and CHAINS: style actions less than 2.5 s
## apart (kill, near-miss, parry, wall-run, slide under a shutter, rewrite, reach break). Every run also keeps its three
## best HIGHLIGHTS for the Incident Report. STUBS are credited from the score automatically: no pickups.
##   stubs = floor(distance / 100) + kills + 2 * near_misses + 2 * parries + 3 * rewrites + best_chain + (5 if personal best)

const CHAIN_GAP := 2.5

var level: RunLevel
var kills := 0
var doors_malice := 0                  ## variety-4: Malice's doors taken (their chunks pay double, as a flat bonus)
var near_misses := 0
var parries := 0
var rewrites := 0
var reach_breaks := 0
var chain := 0
var best_chain := 0
var highlights: Array[Dictionary] = []      ## {t, text, score}
var _last_style := -99.0
var _t := 0.0


func begin() -> void:
	doors_malice = 0
	kills = 0; near_misses = 0; parries = 0; rewrites = 0; reach_breaks = 0; chain = 0; best_chain = 0
	highlights.clear()
	_last_style = -99.0
	_t = 0.0


func _process(dt: float) -> void:
	_t += dt


func style(what: String) -> void:
	if _t - _last_style <= CHAIN_GAP:
		chain += 1
	else:
		chain = 1
	_last_style = _t
	if chain > best_chain:
		best_chain = chain
		if chain >= 5 and chain % 5 == 0:
			highlight("a chain of %d" % chain, 2.0 + chain * 0.3)
	match what:
		"kill": kills += 1
		"near_miss": near_misses += 1
		"parry": parries += 1
		"rewrite": rewrites += 1
		"reach_break": reach_breaks += 1


func highlight(text: String, score: float) -> void:
	highlights.append({"t": snappedf(_t, 0.1), "text": text, "score": score})
	highlights.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	if highlights.size() > 3:
		highlights.resize(3)


static func stubs_for(r: Dictionary) -> int:
	return int(floor(float(r.get("distance", 0)) / 100.0)) + int(r.get("kills", 0)) + 2 * int(r.get("near_misses", 0)) + 2 * int(r.get("parries", 0)) \
		+ 3 * int(r.get("rewrites", 0)) + int(r.get("best_chain", 0)) + (5 if r.get("pb", false) else 0) \
		+ EventDirector.STUBS * int(r.get("events", 0)) + (EventDirector.STUBS_BIG - EventDirector.STUBS) * int(r.get("events_big", 0)) \
		+ int(Mechanics.data("doors").get("stubs_malice", 8)) * int(r.get("doors_malice", 0))


func summary(distance: float, time_s: float) -> Dictionary:
	return {"distance": int(distance), "time": snappedf(time_s, 0.1), "kills": kills, "near_misses": near_misses, "parries": parries,
		"rewrites": rewrites, "reach_breaks": reach_breaks, "doors_malice": doors_malice, "best_chain": best_chain, "highlights": highlights.duplicate(true)}
