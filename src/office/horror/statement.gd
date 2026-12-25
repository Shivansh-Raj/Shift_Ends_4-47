class_name Statement
extends RefCounted
## H7: The Statement (docs/office/horror_direction.md, the signature sequence). The exit statement's suggestions: your
## night, accurately, from the records (the time you came in, your first print, where you walked, what you checked, the
## phone, how often you tried to leave), then the present tense ("I am writing this at my desk."). Then the text goes on
## without you (CONTINUATION); the last line is FINAL. Pure (reads Shift; changes nothing).

const CONTINUATION := ["He stops typing.", "He looks at the desk pod.", "He stands up."]
const FINAL := "He sits down."


static func lines(shift: Node) -> Array[String]:
	var ws: WorldState = shift.ws
	var out: Array[String] = ["I came in at %s and sat down at desk %s." % [ShiftTime.format_12h(Content.shift_start_s() - 120), Content.employee_id()]]
	var prints: Array = (ws.d.get("replay", {}) as Dictionary).get("prints", [])
	if not prints.is_empty():
		var p: Dictionary = prints[0]
		out.append("At %s I printed %d %s of the %s%s." % [ShiftTime.format_12h(int(p.t)), int(p.copies), "copy" if int(p.copies) == 1 else "copies",
			shift.docs.title(String(p.doc)), (" under " + String(p.job_ref)) if String(p.job_ref) != "" else ""])
	var track: Array = (ws.d.get("replay", {}) as Dictionary).get("track", [])
	var seen := {}
	for i in range(0, track.size(), maxi(1, track.size() / 4)):
		var room := String(track[i][5])
		if room != "" and not seen.has(room) and seen.size() < 2 and room != shift.desk_room():
			seen[room] = true
			out.append("At %s I was in the %s." % [ShiftTime.format_12h(int(track[i][0])), shift._label(room)])
	var insp: Dictionary = ws.d.get("inspected", {})
	if insp.has("obj.fire_panel"):
		out.append("At %s I checked the fire panel. It said NORMAL." % ShiftTime.format_12h(int(insp["obj.fire_panel"])))
	for id: String in (ws.d.get("calls", {}) as Dictionary):
		var c: Dictionary = ws.d.calls[id]
		out.append("At %s the phone rang%s." % [ShiftTime.format_12h(int(c.t)), "" if String(c.state) in ["answered", "connected"] else " and I let it"])
		break
	var tries := int((ws.d.get("exit", {}) as Dictionary).get("attempts", 0))
	if tries > 0:
		out.append("I tried to leave %d time%s." % [tries, "" if tries == 1 else "s"])
	out.append("I am writing this at my desk.")
	out.append("I can hear the building.")
	return out
