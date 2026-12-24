class_name Carry
extends Node
## What is in the employee's hands: at most ONE stack of paper (docs/office/PLAN.md 3.1, "contextual, not an inventory").
## A stack is {doc, title, version, copies, job_ref}. Picking up an identical stack (same doc, version and job ref) merges;
## a different one is refused ("hands full"). `place_n` is how many copies the next placement puts down (mouse wheel),
## always 1..copies. Placing ALL of them needs a second press (`confirm_all`), so a stack is never dropped by accident.
##
## Phase 1 keeps the stack here. Phase 3 moves stacks into WorldState.items (every copy has one location there, and moves
## become actions); this class then becomes a thin view over the held item, with the same API.

signal changed

var stack: Dictionary = {}
var place_n := 1
var confirm_all := false


func holding() -> bool:
	return not stack.is_empty() and int(stack.get("copies", 0)) > 0


func copies() -> int:
	return int(stack.get("copies", 0)) if holding() else 0


static func identity(s: Dictionary) -> String:
	return "%s|%s|%s" % [s.get("doc", ""), s.get("version", ""), s.get("job_ref", "")]


func can_take(s: Dictionary) -> bool:
	return not holding() or identity(s) == identity(stack)


## Take a whole stack into the hands. False (and nothing changes) if the hands hold something different.
func take(s: Dictionary) -> bool:
	if int(s.get("copies", 0)) <= 0 or not can_take(s):
		return false
	if holding():
		stack.copies = int(stack.copies) + int(s.copies)
	else:
		stack = s.duplicate()
		place_n = 1
	confirm_all = false
	changed.emit()
	return true


func adjust(delta: int) -> void:
	if not holding():
		return
	place_n = clampi(place_n + delta, 1, copies())
	confirm_all = false
	changed.emit()


## Remove n copies from the hands and return them as a stack ({} if n is invalid). Clears the hands at 0.
func split(n: int) -> Dictionary:
	if not holding() or n <= 0 or n > copies():
		return {}
	var out := stack.duplicate()
	out.copies = n
	stack.copies = copies() - n
	if copies() == 0:
		stack = {}
	place_n = clampi(place_n, 1, maxi(copies(), 1))
	confirm_all = false
	changed.emit()
	return out


func clear() -> void:
	stack = {}
	place_n = 1
	confirm_all = false
	changed.emit()


## "4 of 5 · Q4 Report v3 · OPS-1215" (n < 0: just the stack). The prompt always shows the whole truth.
static func describe(s: Dictionary, n := -1) -> String:
	var head := ("%d of %d" % [n, int(s.get("copies", 0))]) if n >= 0 else ("%d" % int(s.get("copies", 0)))
	var parts := [head, "%s v%s" % [s.get("title", s.get("doc", "?")), s.get("version", "?")]]
	if String(s.get("job_ref", "")) != "":
		parts.append(String(s.job_ref))
	return " · ".join(parts)
