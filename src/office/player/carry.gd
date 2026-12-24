class_name Carry
extends Node
## What is in the employee's hands, as the HANDS see it (docs/office/PLAN.md 3.1, "contextual, not an inventory").
## Phase 3: the stack itself lives in WorldState.items (Shift.items.held()); this node is a VIEW of it plus two bits of
## local UI state that are never saved:
##   place_n      how many copies the next placement puts down (mouse wheel), always 1..copies (reset when the stack changes)
##   confirm_all  placing ALL of them needs a second press, so a stack is never dropped by accident
## `stack` is a display copy: {id, doc, title, version, copies, job_ref}. Taking and placing are actions (Shift.perform),
## issued by the Receptacle you aim at, never by this node.

signal changed

var stack: Dictionary = {}
var place_n := 1
var confirm_all := false
var _held_id := ""


func _ready() -> void:
	Shift.items_changed.connect(refresh)
	Shift.state_restored.connect(refresh)
	Shift.shift_started.connect(refresh)
	refresh()


func refresh() -> void:
	var h := Shift.items.held() if Shift.active and Shift.items else ""
	if h == "":
		stack = {}
	else:
		var st := Shift.items.get_stack(h)
		stack = {"id": h, "doc": st.doc, "title": String(st.content.get("title", st.doc)), "version": st.version,
			"copies": int(st.copies), "job_ref": st.job_ref}
	if h != _held_id:
		place_n = 1
		_held_id = h
	place_n = clampi(place_n, 1, maxi(copies(), 1))
	confirm_all = false
	changed.emit()


func holding() -> bool:
	return not stack.is_empty() and int(stack.get("copies", 0)) > 0


func copies() -> int:
	return int(stack.get("copies", 0)) if holding() else 0


## Could the hands take this raw stack (from Shift.items)? Empty hands, or the very same paper (doc, version, ref, content).
func can_take(raw: Dictionary) -> bool:
	return not holding() or Items.identity(Shift.items.get_stack(String(stack.id))) == Items.identity(raw)


func adjust(delta: int) -> void:
	if not holding():
		return
	place_n = clampi(place_n + delta, 1, copies())
	confirm_all = false
	changed.emit()


## "4 of 5 · Q4 Report v3 · OPS-1215" (n < 0: just the stack). Works on display stacks and raw stacks (content.title).
static func describe(s: Dictionary, n := -1) -> String:
	var title := String(s.get("title", (s.get("content", {}) as Dictionary).get("title", s.get("doc", "?"))))
	var head := ("%d of %d" % [n, int(s.get("copies", 0))]) if n >= 0 else ("%d" % int(s.get("copies", 0)))
	var parts := [head, "%s v%s" % [title, s.get("version", "?")]]
	if String(s.get("job_ref", "")) != "":
		parts.append(String(s.job_ref))
	return " · ".join(parts)
