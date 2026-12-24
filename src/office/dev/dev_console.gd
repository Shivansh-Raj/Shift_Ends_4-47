class_name DevConsole
extends CanvasLayer
## DEV (` backtick, dev builds): type ActionScript commands into the running shift (docs/office/PLAN.md 3.14), plus:
##   time HH:MM (= advance)   skip MM (= advance +MM)   flag <name> [value]   event <id>   serve   dump   help
##   assign <task>   queue <doc> <version>   demo ops1215 (assign OPS-1215 and queue v2 + v3 of the Q4 report: the greybox
##   way to play the assignment before the desk UI exists, Phase 5)
## Every line goes through ActionScript.execute, so the console and the golden tests speak one language.

var input: LineEdit
var output: Label
var _history: Array[String] = []


func _ready() -> void:
	layer = 70
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.03, 0.85)
	bg.position = Vector2(0, 470)
	bg.size = Vector2(1280, 250)
	add_child(bg)
	output = Label.new()
	output.position = Vector2(14, 478)
	output.size = Vector2(1250, 196)
	output.add_theme_font_size_override("font_size", 13)
	output.add_theme_color_override("font_color", Color(0.85, 0.95, 0.85))
	output.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	output.clip_text = true
	add_child(output)
	input = LineEdit.new()
	input.position = Vector2(10, 684)
	input.size = Vector2(1260, 30)
	input.placeholder_text = "help · time 00:50 · skip 5 · do enter room=room.copy · flag x true · event ev.x · expect time >= 00:20 · dump"
	input.text_submitted.connect(_submit)
	add_child(input)
	visibility_changed.connect(func() -> void:
		if visible:
			input.grab_focus.call_deferred())


func _submit(line: String) -> void:
	input.clear()
	if line.strip_edges() == "":
		return
	_print("> " + line)
	_print(run_line(line))


func _print(s: String) -> void:
	_history.append(s)
	while _history.size() > 12:
		_history.pop_front()
	output.text = "\n".join(_history)


## The console's own words, then ActionScript (tested headless).
static func run_line(line: String) -> String:
	var p := line.strip_edges().split(" ", false)
	match p[0]:
		"help":
			return "time HH:MM · skip MM · flag NAME [VALUE] · event ID · serve · dump · assign TASK · queue DOC V · demo ops1215 · begin [seed] [HH:MM] · do VERB k=v · effect TYPE k=v · expect FACT OP VALUE · save/load [path]"
		"time":
			return ActionScript.execute("advance " + (p[1] if p.size() > 1 else ""), Shift)
		"skip":
			return ActionScript.execute("advance +" + (p[1] if p.size() > 1 else "1"), Shift)
		"flag":
			if p.size() < 2:
				return "ERROR flag NAME [VALUE]"
			return ActionScript.execute("effect set_flag flag=%s value=%s" % [p[1], p[2] if p.size() > 2 else "true"], Shift)
		"event":
			if p.size() < 2:
				return "ERROR event ID"
			return ActionScript.execute("effect trigger event=" + p[1], Shift)
		"serve":
			return ActionScript.execute("effect serve_next", Shift)
		"dump":
			return ShiftInspector.compose(Shift, 4)
		"assign":
			return ActionScript.execute("effect assign_task task=" + (p[1] if p.size() > 1 else ""), Shift)
		"queue":
			if p.size() < 3:
				return "ERROR queue DOC VERSION"
			return ActionScript.execute("do queue_print doc=%s version=%s" % [p[1], p[2]], Shift)
		"demo":
			if p.size() > 1 and p[1] == "ops1215":
				var out: Array[String] = []
				if Shift.ws.t() < Content.time("00:10"):
					out.append(ActionScript.execute("advance 00:12", Shift))
				out.append(ActionScript.execute("effect assign_task task=task.ops_1215", Shift))
				out.append(ActionScript.execute("do queue_print doc=doc.q4_report version=2", Shift))
				out.append(ActionScript.execute("do queue_print doc=doc.q4_report version=3", Shift))
				return " | ".join(out)
			return "ERROR demo ops1215"
	return ActionScript.execute(line, Shift)
