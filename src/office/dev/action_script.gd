class_name ActionScript
extends RefCounted
## Plain-text scripts run against Shift (docs/office/PLAN.md 3.14): the golden-path and failure-path tests of every later
## phase, the dev console's engine, and a fast way to try content without walking. One command per line:
##   # comment
##   begin [seed] [HH:MM]            start a fresh shift
##   advance HH:MM | +MM             let time run to a clock time, or for MM minutes (events fire on the way)
##   do <verb> key=value ...         Shift.perform({verb, args})
##   effect <type> key=value ...     apply one effect directly
##   expect <fact> <op> <value>      check a fact (ops: == != > >= < <= has)
##   save <path> · load <path>
## Values: true/false, integers, HH:MM (only with the fact `time`), anything else is a string.
## run() returns {"lines": [...], "failed": n}; the lines say PASS / FAIL for every expect.

const OPS := {"==": "eq", "!=": "ne", ">": "gt", ">=": "gte", "<": "lt", "<=": "lte", "has": "has"}


static func run(text: String, sh: Node) -> Dictionary:
	var out: Array[String] = []
	var failed := 0
	var n := 0
	for raw in text.split("\n"):
		n += 1
		var line := raw.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var r := execute(line, sh)
		if r.begins_with("FAIL") or r.begins_with("ERROR"):
			failed += 1
		out.append("%3d  %s" % [n, r])
	return {"lines": out, "failed": failed}


## One command -> a one-line result. Also the dev console's interpreter.
static func execute(line: String, sh: Node) -> String:
	var p := line.split(" ", false)
	if p.is_empty():
		return ""
	var cmd := p[0]
	match cmd:
		"begin":
			sh.begin(int(p[1]) if p.size() > 1 else 1, p[2] if p.size() > 2 else "")
			return "ok   begin %s at %s" % [sh.ws.d.shift_id, ShiftTime.format(sh.ws.t())]
		"advance":
			if not sh.active:
				return "ERROR no shift"
			if p.size() < 2:
				return "ERROR advance needs HH:MM or +MM"
			if p[1].begins_with("+"):
				sh.advance_game(int(p[1].substr(1)) * 60)
			else:
				sh.advance_to(p[1])
			return "ok   now %s" % ShiftTime.format(sh.ws.t())
		"do":
			if p.size() < 2:
				return "ERROR do needs a verb"
			var v: Dictionary = sh.perform({"verb": p[1], "args": _args(p.slice(2))})
			return "ok   %s -> %s" % [p[1], "allowed" if v.allowed else "REFUSED"]
		"effect":
			if p.size() < 2:
				return "ERROR effect needs a type"
			var e := _args(p.slice(2))
			e["type"] = p[1]
			var probs := Effects.check_shape(e, "effect")
			if not probs.is_empty():
				return "ERROR " + "; ".join(probs)
			sh.apply_effects([e], "script")
			return "ok   effect %s" % p[1]
		"expect":
			if p.size() < 4 or not OPS.has(p[2]):
				return "ERROR expect <fact> <op> <value>"
			var cond := {"fact": p[1]}
			cond[OPS[p[2]]] = _value(" ".join(p.slice(3)))
			var facts := Callable(sh, "fact")
			var ok := Conditions.eval(cond, facts)
			return "%s %s" % ["PASS" if ok else "FAIL", Conditions.describe(cond, facts)]
		"save":
			return "ok   saved" if sh.save(p[1] if p.size() > 1 else "") else "ERROR save failed"
		"load":
			return "ok   loaded at %s" % ShiftTime.format(sh.ws.t()) if sh.load_from(p[1] if p.size() > 1 else "") else "ERROR load failed"
	return "ERROR unknown command '%s'" % cmd


static func _args(parts: PackedStringArray) -> Dictionary:
	var out := {}
	for kv in parts:
		var i := kv.find("=")
		if i > 0:
			out[kv.substr(0, i)] = _value(kv.substr(i + 1))
	return out


static func _value(s: String) -> Variant:
	if s == "true":
		return true
	if s == "false":
		return false
	if s.is_valid_int():
		return int(s)
	return s
