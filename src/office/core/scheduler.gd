class_name Scheduler
extends RefCounted
## Timed triggers (docs/office/PLAN.md 3.12). Lives in WorldState.scheduler (so a save keeps what is still pending), always
## sorted by (on, at, id): entries due at the same moment fire in id order, every time, on every machine.
## Entries run on `t` (the office clock: almost everything) or on `beat` (always advancing: the 04:44 stall stage).

var ws: WorldState


func _init(state: WorldState) -> void:
	ws = state


func add(at: int, id: String, on := "t") -> void:
	var q: Array = ws.d.scheduler
	q.append({"at": at, "on": on, "id": id})
	q.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.on != b.on:
			return a.on == "t"
		if int(a.at) != int(b.at):
			return int(a.at) < int(b.at)
		return String(a.id) < String(b.id))


func has(id: String) -> bool:
	for e in ws.d.scheduler:
		if e.id == id:
			return true
	return false


## Remove and return every entry that is due now, in firing order.
func pop_due() -> Array[Dictionary]:
	var due: Array[Dictionary] = []
	var keep: Array = []
	for e: Dictionary in ws.d.scheduler:
		var now := int(ws.d.t) if e.on == "t" else int(ws.d.beat)
		if int(e.at) <= now:
			due.append(e)
		else:
			keep.append(e)
	ws.d.scheduler = keep
	return due


func next_at() -> Dictionary:
	return ws.d.scheduler[0] if not ws.d.scheduler.is_empty() else {}
