class_name ShiftInspector
extends CanvasLayer
## DEV (F1, dev builds): what Shift knows right now (docs/office/PLAN.md 3.14). Clock and stall, the employee's room and pace,
## NOW SERVING, flags, counters, the next scheduled events and the last trace entries (actions, events, effects, errors).
## Phase 3: what is in your hands, the print queue and jobs, every task with its objective checks.
## Phase 4: every issued policy with its state, the compliance ledger's last entries, and the LAST VERDICT's trace (which
## rule governed the action and why every other candidate did or did not apply).
## Later phases add: composure, anomalies.
## compose() is pure (tested headless); the layer just shows it.

var label: Label


func _ready() -> void:
	layer = 60
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.62)
	bg.position = Vector2(12, 60)
	bg.size = Vector2(560, 600)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	label = Label.new()
	label.position = Vector2(22, 66)
	label.size = Vector2(540, 590)
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.85))
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)


func _process(_dt: float) -> void:
	if visible:
		label.text = compose(Shift)


static func compose(sh: Node, trace_lines := 14) -> String:
	var ws: WorldState = sh.ws
	if ws == null or not sh.active:
		return "SHIFT: not running"
	var d := ws.d
	var lines: Array[String] = []
	lines.append("SHIFT %s   %s (%s)%s   beat %s" % [d.shift_id, ShiftTime.format(ws.t()), ShiftTime.format_12h(ws.t()),
		"  STALLED" if d.stalled else "", ShiftTime.format(int(d.beat))])
	lines.append("room %s   pace %s   NOW SERVING %s" % [d.player.room, d.player.speed_class, d.narrative.now_serving])
	lines.append("flags %s" % _kv(d.flags))
	lines.append("counters %s" % _kv(d.counters))
	var next: Array[String] = []
	for e: Dictionary in d.scheduler.slice(0, 5):
		next.append("%s %s%s" % [ShiftTime.format(int(e.at)), e.id, "" if e.on == "t" else " (beat)"])
	lines.append("next: %s" % (", ".join(next) if not next.is_empty() else "-"))
	if sh.items:
		var h: String = sh.items.held()
		lines.append("hands: %s" % ("-" if h == "" else Carry.describe(sh.items.get_stack(h))))
		var q: Array = d.print_queue.map(func(e: Dictionary) -> String: return "%s v%s" % [sh.docs.title(e.doc), e.version])
		var jobs: Array = d.print_jobs.filter(func(j: Dictionary) -> bool: return j.status == "printing").map(func(j: Dictionary) -> String:
			return "%s %d×v%s %s until %s" % [j.printer, int(j.copies), j.version, j.job_ref, ShiftTime.format(int(j.t_done))])
		lines.append("print queue: %s   printing: %s" % [", ".join(q) if not q.is_empty() else "-", ", ".join(jobs) if not jobs.is_empty() else "-"])
		var tids: Array = d.tasks.keys()
		tids.sort()
		for tid: String in tids:
			var inst: Dictionary = d.tasks[tid]
			lines.append("TASK %s %s%s" % [tid, inst.status, (" -> " + String(inst.outcome).to_upper()) if inst.outcome != "" else ""])
			var oids: Array = inst.objectives.keys()
			oids.sort()
			for oid: String in oids:
				var r: Dictionary = inst.objectives[oid]
				lines.append("    %s %s: %s" % ["ok" if r.ok else "..", oid, r.detail])
	if sh.policies:
		var pids: Array = d.policies.keys()
		pids.sort()
		lines.append("policies: %s" % ", ".join(pids.map(func(p: String) -> String: return "%s %s" % [sh.policies._ref(p), sh.policies.state_at(p, ws.t())])))
		for e: Dictionary in (d.ledgers.compliance as Array).slice(-3):
			lines.append("VIOLATION %s %s §%s (sev %d, %s): %s" % [ShiftTime.format(int(e.t)), e.ref, e.rule, int(e.severity), e.enforce, e.text])
		if not sh.last_verdict.is_empty():
			var lv: Dictionary = sh.last_verdict
			lines.append("last verdict %s %s %s -> %s%s" % [ShiftTime.format(int(lv.t)), lv.verb, _kv(lv.args),
				"allowed" if lv.verdict.allowed else "REFUSED", ("  governed by " + ", ".join(lv.verdict.governing)) if not (lv.verdict.governing as Array).is_empty() else ""])
			for tr: Dictionary in lv.verdict.trace:
				lines.append("    %s §%s %s: %s" % [tr.ref, tr.rule, String(tr.status).to_upper(), tr.why])
	lines.append("trace #%d:" % sh.trace_hash)
	var tr: Array = sh.trace
	for i in range(maxi(0, tr.size() - trace_lines), tr.size()):
		lines.append("  " + describe_entry(tr[i]))
	return "\n".join(lines)


static func describe_entry(e: Dictionary) -> String:
	var t := ShiftTime.format(int(e.get("t", 0)))
	match String(e.get("kind", "")):
		"action":
			return "%s DO %s %s%s" % [t, e.verb, _kv(e.args), "" if e.allowed else "  REFUSED " + String(e.get("refused", ""))]
		"violation":
			return "%s VIOLATION %s §%s (sev %d)" % [t, e.ref, e.rule, int(e.severity)]
		"policy":
			return "%s POLICY %s %s" % [t, e.policy, e.what]
		"settle":
			return "%s SETTLED %s -> %s (%s)" % [t, e.task, String(e.outcome).to_upper(), e.why]
		"event":
			return "%s EVENT %s" % [t, e.id]
		"effect":
			var ef: Dictionary = e.effect
			var rest := ef.duplicate()
			rest.erase("type")
			return "%s   %s %s" % [t, ef.get("type", "?"), _kv(rest)]
		"error":
			return "%s ERROR %s" % [t, e.text]
	return "%s %s" % [t, e.get("kind", "?")]


static func _kv(d: Dictionary) -> String:
	var keys := d.keys()
	keys.sort()
	return "{" + ", ".join(keys.map(func(k: Variant) -> String: return "%s=%s" % [k, str(d[k])])) + "}"
