class_name Ending
extends RefCounted
## H9: the ending (docs/office/horror_direction.md, "The Revolving Door"). From 04:30, with every requirement met but the
## one nobody can meet (exit processing, staffed from 04:47), the revolving door turns, night air comes in, and you face
## the lobby again: a fresh card in the clock (IN · 23:00), the PA kindly ("Good evening. Your shift begins in a moment."),
## every room dark but the way back to your desk, and your coat on your chair. The last choice is not a dialogue:
##   sit      walk to your desk and sit down: "Please remain seated." The night begins again, as someone else's first.
##   door     keep pushing the door: the lobby lights go out one by one toward you; the clock prints PRESENT · 04:47.
## What the reading player gets on top: the ending's documents name what happened (from what you actually read).
## Pure text here; Shift runs the state, EndingView the presentation.

const FROM := "04:30"
const PUSHES := 3                   ## more pushes of the door once it has turned you back for good
const LIT := ["room.reception", "room.corridor_a", "room.desk_pod"]


## The closing card: what happened, as plainly as your reading allows.
static func text(path: String, reads: Dictionary) -> String:
	var out := []
	if path == "sit":
		out.append("You sit down.\n\n“Please remain seated.”\n\nThe screen wakes. A new assignment: TS-2300, your timesheet for Desk 3B.\nThe clock in the corner says 11:00 PM. It is someone's first night.")
	else:
		out.append("You push the door. It turns, and gives you back the lobby.\n\nThe lights go out, one by one, toward you.\nThe time clock prints a card: PRESENT · 04:47.")
	var known := []
	if reads.has("doc.q4_report"):
		known.append("Q4 report, page 9: desk 0447 — VACATED, effective 04:47.")
	if reads.has("doc.personnel_summary"):
		known.append("Personnel summary: file CLOSED, 04:47. Handover complete.")
	if reads.has("doc.attendance_query") or reads.has("doc.attendance_0447"):
		known.append("Attendance: PRESENT · 04:47 (14 November, and tonight).")
	if reads.has("doc.handover_notes"):
		known.append("Handover notes, desk 0447: “Nothing happens at 4:47. That is the point.”")
	if known.size() >= 2:
		known.append("Timesheets on file for desk 0447: 31. All identical.")
		out.append("\n".join(known))
	elif known.size() == 1:
		out.append(known[0] + "\n\nThe rest of the file is somewhere you did not look.")
	else:
		out.append("Whether it was the job, or the night, or something you did not read, nobody tells you.")
	return "\n\n".join(out)
