class_name Items
extends RefCounted
## Every copy of paper in the office (docs/office/PLAN.md 3.1-3.2, design_refinement 5.4). A STACK is
##   {id, doc, version, copies, job_ref, content (FROZEN), loc: {kind, id}, seq}
## and lives in WorldState.items, so it is saved, and has exactly ONE location:
##   held (the employee's hands) · place (a receptacle, a printer's output tray, a surface) · shredded
## EVIDENCE INTEGRITY: `content` is written once, when the stack is created (printed or spawned), and never again. A split
## copies it; a merge happens only between stacks whose identity INCLUDING content is equal. Nothing in this class (or
## anywhere else) writes `content` after creation; tests/office_task_test checks it against later document changes.
## CONSERVATION: copies are created only by print jobs and spawn_stack, and leave the office only into the shredder (where
## they stay, as `shredded`). check_conservation() proves no copy appeared or vanished.
## Engine rule: no Node here.

var ws: WorldState


func _init(state: WorldState) -> void:
	ws = state


static func identity(st: Dictionary) -> String:
	return "%s|%s|%s|%s" % [st.doc, st.version, st.get("job_ref", ""), JSON.stringify(st.content, "", true)]


func get_stack(id: String) -> Dictionary:
	return ws.d.items.get(id, {})


## The stack in the employee's hands ("" if none).
func held() -> String:
	for id: String in _ids():
		if ws.d.items[id].loc.kind == "held":
			return id
	return ""


## Stacks at a place, oldest first (the last one is the "top": the one you would pick up).
func at_place(place_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in _ids():
		var st: Dictionary = ws.d.items[id]
		if st.loc.kind == "place" and st.loc.id == place_id:
			out.append(st)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.seq) < int(b.seq))
	return out


func copies_at(place_id: String) -> int:
	var n := 0
	for st in at_place(place_id):
		n += int(st.copies)
	return n


## New stack (print job, spawn). Merges into an identical stack already at the same location.
func create(doc: String, version: String, copies: int, job_ref: String, content: Dictionary, loc: Dictionary) -> String:
	ws.d.created_copies = int(ws.d.created_copies) + copies
	var st := {"doc": doc, "version": version, "copies": copies, "job_ref": job_ref, "content": content.duplicate(true), "loc": loc}
	return _put(st)


## Move n copies of a stack to a new location. Returns the id of the stack that now holds them.
func move(stack_id: String, n: int, loc: Dictionary) -> String:
	var src: Dictionary = ws.d.items[stack_id]
	if n <= 0 or n > int(src.copies):
		return ""
	var moved := src.duplicate(true)
	moved.erase("id")
	moved.copies = n
	moved.loc = loc
	src.copies = int(src.copies) - n
	if int(src.copies) == 0:
		ws.d.items.erase(stack_id)
	return _put(moved)


## Total copies anywhere (including the shredder), and what the office ever created: equal, always.
func check_conservation() -> Dictionary:
	var total := 0
	for id: String in ws.d.items:
		total += int(ws.d.items[id].copies)
	var ok := total == int(ws.d.created_copies)
	var one_held := 0
	for id: String in ws.d.items:
		if ws.d.items[id].loc.kind == "held":
			one_held += 1
	return {"ok": ok and one_held <= 1, "total": total, "created": int(ws.d.created_copies), "held_stacks": one_held}


func _put(st: Dictionary) -> String:
	var key := identity(st)
	for id: String in _ids():
		var other: Dictionary = ws.d.items[id]
		if other.loc.kind == st.loc.kind and other.loc.get("id", "") == st.loc.get("id", "") and identity(other) == key:
			other.copies = int(other.copies) + int(st.copies)
			other.seq = _next_seq()
			return id
	var id := "stk.%d" % int(ws.d.next_stack)
	ws.d.next_stack = int(ws.d.next_stack) + 1
	st.id = id
	st.seq = _next_seq()
	ws.d.items[id] = st
	return id


func _next_seq() -> int:
	ws.d.item_seq = int(ws.d.item_seq) + 1
	return int(ws.d.item_seq)


func _ids() -> Array:
	var k: Array = ws.d.items.keys()
	k.sort_custom(func(a: String, b: String) -> bool: return int(a.substr(4)) < int(b.substr(4)))
	return k
