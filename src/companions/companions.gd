class_name Companions
extends CanvasLayer
## OPERATIONS (left shoulder; id azrael) and FACILITIES (right shoulder; id malice): office voices since 2026-12-26.
##  - BANTER: data-driven (config/banter.json). Gameplay events trigger lines, some with a reply.
##  - SHOULDER VOTE: they each suggest something; press 1 or 2 within the window. Three kinds:
##      rule  - which rule rewrite happens          tactic - which power gets a recharge buff
##      risk  - safe heal vs a damage-trading deal
## Also shows the active rule chip + the "RULE REWRITTEN" banner (the visual tell).

signal vote_opened(vote: Dictionary)
signal vote_resolved(choice: String, vote: Dictionary)
signal line_spoken(who: String, text: String)

const VOTE_TIME := 8.0
## 2026-12-26: the two voices are office voices (aligned with THE SHIFT). Ids stay azrael / malice inside the code and data;
## everything the player reads says these names.
const NAMES := {"azrael": "OPERATIONS", "malice": "FACILITIES"}
const KILLS_PER_VOTE := 6
const VOTE_COOLDOWN := 30.0

var data: Dictionary = {}
var player: PlayerController
var combat: PlayerCombat

var votes_enabled := true
var vote: Dictionary = {}
var vote_left := 0.0
var _vote_gap := 0.0
var _kills := 0
var _last_line_t := -99.0
var _clock := 0.0
var _idle_t := 0.0
var _queue: Array = []     # [{who,text,delay}]
var _cooldown_trigger := {}
var _vote_idx := 0
var _run_voice := false   ## M5: in Run Mode the LineDirector speaks; the old trigger() banter stays for the Gym

# ui
var _bubbles := {}         # who -> Label
var _bubble_t := {"azrael": 0.0, "malice": 0.0}
var _chip: Label
var _banner: Label
var _banner_sub: Label
var _banner_t := 0.0
var _vote_panel: PanelContainer
var _vote_prompt: Label
var _vote_a: Label
var _vote_b: Label
var _vote_bar: ColorRect
var _buff_label: Label
var _flash: ColorRect


static func display_name(who: String) -> String:
	return String(NAMES.get(who.to_lower(), who.to_upper()))


func _ready() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var f := FileAccess.open("res://config/banter.json", FileAccess.READ)
	if f:
		var j: Variant = JSON.parse_string(f.get_as_text())
		if j is Dictionary:
			data = j
	_build_ui()
	Rules.rule_changed.connect(_on_rule_changed)
	Rules.buff_changed.connect(_refresh_buffs)
	_connect_player.call_deferred()


func _connect_player() -> void:
	player = get_tree().get_first_node_in_group("player") as PlayerController
	if player == null:
		return
	combat = player.combat
	var lvl := get_tree().get_first_node_in_group("run_level") as RunLevel
	if lvl and lvl.voice:
		lvl.voice.say_cb = func(who: String, text: String) -> void: _show_line(who, text)
		_run_voice = true
	combat.hit_landed.connect(_on_hit)
	combat.parried.connect(func() -> void: trigger("parry"))
	player.dodged.connect(func() -> void: trigger("dodge"))
	player.damaged.connect(func(_a: float) -> void:
		if player.health < player.max_health * 0.3:
			trigger("low_hp")
		else:
			trigger("hurt"))


# ------------------------------------------------------------------ events

func _on_hit(kind: String, _weak: bool, killed: bool) -> void:
	if kind == "detonate":
		trigger("detonate", true)
	elif kind == "freeze":
		trigger("freeze")
	if killed:
		_kills += 1
		trigger("kill")
		if votes_enabled and _kills >= KILLS_PER_VOTE and _vote_gap <= 0.0 and vote.is_empty():
			_kills = 0
			offer()


func _on_rule_changed(def: Dictionary) -> void:
	if def.is_empty():
		_chip.visible = false
		return
	var col := Rules.color_of(def)
	_chip.visible = true
	_chip.text = "RULE: %s" % def.name
	_chip.add_theme_color_override("font_color", col)
	_banner.text = "RULE REWRITTEN"
	_banner_sub.text = "%s  -  %s" % [def.name, def.desc]
	_banner_sub.add_theme_color_override("font_color", col)
	_banner_t = 3.0
	_flash.color = Color(col.r, col.g, col.b, 0.0)
	_flash.set_meta("a", 0.55)
	Juice.play("rule_" + def.id, -2.0)
	Juice.shake(0.35)
	Juice.pulse(0.6, 0.015)
	Juice.flash(col, 0.3)
	if data.get("lines", {}).has("rule_" + def.id):
		trigger("rule_" + def.id, true)
	else:
		trigger("rule", true)


func _refresh_buffs() -> void:
	var parts: Array[String] = []
	for b in Rules.buffs:
		parts.append("%s %ds" % [b.name, ceili(b.left)])
	_buff_label.text = "   ".join(parts)


# ------------------------------------------------------------------ banter

func trigger(key: String, force := false) -> bool:
	if _run_voice:
		return false
	var lines: Array = data.get("lines", {}).get(key, [])
	if lines.is_empty():
		return false
	var gap: float = data.get("global_cooldown", 3.5)
	if not force and _clock - _last_line_t < gap:
		return false
	if not force and _cooldown_trigger.get(key, -99.0) + gap * 2.0 > _clock:
		return false
	_cooldown_trigger[key] = _clock
	_last_line_t = _clock
	_idle_t = 0.0
	var l: Dictionary = lines[randi() % lines.size()]
	_say(l.who, l.text, 0.0)
	if l.has("reply"):
		_say(l.reply.who, l.reply.text, 1.7)
	return true


func _say(who: String, text: String, delay: float) -> void:
	_queue.append({"who": who, "text": text, "delay": delay})


func _show_line(who: String, text: String) -> void:
	var lab: Label = _bubbles[who]
	lab.text = text
	lab.visible = true
	_bubble_t[who] = 4.0
	line_spoken.emit(who, text)


# ------------------------------------------------------------------ voting

func offer(id := "") -> bool:
	if not vote.is_empty():
		return false
	var votes: Array = data.get("votes", [])
	if votes.is_empty():
		return false
	var v: Dictionary = {}
	if id != "":
		for c in votes:
			if c.id == id:
				v = c
	else:
		v = votes[_vote_idx % votes.size()]
		_vote_idx += 1
	if v.is_empty():
		return false
	vote = v
	vote_left = VOTE_TIME
	_vote_prompt.text = v.prompt
	_vote_a.text = "[1]  %s: %s" % [data.companions[v.a.who].name, v.a.label]
	_vote_b.text = "[2]  %s: %s" % [data.companions[v.b.who].name, v.b.label]
	_vote_a.add_theme_color_override("font_color", Color.html(data.companions[v.a.who].color))
	_vote_b.add_theme_color_override("font_color", Color.html(data.companions[v.b.who].color))
	_vote_panel.visible = true
	Juice.play("vote_open", -6.0)
	trigger("vote_open", true)
	vote_opened.emit(v)
	return true


func choose(which: String) -> void:
	if vote.is_empty():
		return
	var opt: Dictionary = vote[which]
	var v := vote
	vote = {}
	_vote_panel.visible = false
	_vote_gap = VOTE_COOLDOWN
	_apply(opt.effect)
	Juice.play("vote_pick", -4.0)
	trigger("vote_win_" + opt.who, true)
	vote_resolved.emit(which, v)


func _apply(e: Dictionary) -> void:
	if e.has("rule"):
		Rules.activate(e.rule)
	if e.has("buff"):
		var b: Dictionary = e.buff
		Rules.add_buff(b.name, b.mods, b.dur)
		_event_text("%s  (%ds)" % [b.name, int(b.dur)])
	if e.has("heal") and player:
		player.health = minf(player.max_health, player.health + float(e.heal))
		_event_text("+%d HP" % int(e.heal))


func _event_text(t: String) -> void:
	_banner.text = t
	_banner_sub.text = ""
	_banner_t = 1.8


func _expire_vote() -> void:
	vote = {}
	_vote_panel.visible = false
	_vote_gap = VOTE_COOLDOWN * 0.5
	trigger("vote_ignored", true)
	vote_resolved.emit("", {})


# -------------------------------------------------------------------- tick

func _process(dt: float) -> void:
	_clock += dt
	_vote_gap = maxf(0.0, _vote_gap - dt)
	_idle_t += dt
	if _idle_t > data.get("idle_after", 22.0):
		_idle_t = 0.0
		trigger("idle", true)
	# speech queue
	for q in _queue.duplicate():
		q.delay -= dt
		if q.delay <= 0.0:
			_queue.erase(q)
			_show_line(q.who, q.text)
	for who in _bubble_t:
		if _bubble_t[who] > 0.0:
			_bubble_t[who] -= dt
			if _bubble_t[who] <= 0.0:
				_bubbles[who].visible = false
	# vote
	if not vote.is_empty():
		vote_left -= dt
		_vote_bar.anchor_right = clampf(vote_left / VOTE_TIME, 0.0, 1.0)
		if InputRouter.buffered("vote_a", 0.2):
			InputRouter.consume("vote_a")
			choose("a")
		elif InputRouter.buffered("vote_b", 0.2):
			InputRouter.consume("vote_b")
			choose("b")
		elif vote_left <= 0.0:
			_expire_vote()
	elif InputRouter.buffered("debug_vote", 0.1):
		InputRouter.consume("debug_vote")
		offer()
	# banner + flash
	if _banner_t > 0.0:
		_banner_t -= dt
		var a := clampf(_banner_t * 2.0, 0.0, 1.0)
		_banner.modulate.a = a
		_banner_sub.modulate.a = a
	else:
		_banner.modulate.a = 0.0
		_banner_sub.modulate.a = 0.0
	if _flash.has_meta("a"):
		var fa: float = _flash.get_meta("a") - dt * 1.4
		_flash.color.a = maxf(fa, 0.0) * 0.5
		if fa <= 0.0:
			_flash.remove_meta("a")
		else:
			_flash.set_meta("a", fa)
	if _buff_label.text != "" or not Rules.buffs.is_empty():
		_refresh_buffs()


# ---------------------------------------------------------------------- UI

func _label(size: int, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_flash)

	# shoulder portraits + speech
	for who in ["azrael", "malice"]:
		var info: Dictionary = data.get("companions", {}).get(who, {"name": display_name(who), "color": "ffffff", "side": "left"})
		var col := Color.html(info.color)
		var left: bool = info.side == "left"
		var portrait := ColorRect.new()
		portrait.color = Color(col.r, col.g, col.b, 0.85)
		portrait.anchor_top = 1.0; portrait.anchor_bottom = 1.0
		portrait.anchor_left = 0.0 if left else 1.0; portrait.anchor_right = portrait.anchor_left
		portrait.offset_left = 18 if left else -78
		portrait.offset_right = portrait.offset_left + 60
		portrait.offset_top = -210; portrait.offset_bottom = -150
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(portrait)
		var initial := _label(34, Color(0, 0, 0, 0.8))
		initial.text = info.name.substr(0, 1)
		initial.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		portrait.add_child(initial)
		var nm := _label(14, col)
		nm.text = info.name
		nm.position = Vector2(0, 62)
		portrait.add_child(nm)
		var b := _label(17, col.lightened(0.35))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(300, 0)
		b.size = Vector2(300, 0)
		b.anchor_top = 1.0; b.anchor_bottom = 1.0
		b.anchor_left = portrait.anchor_left; b.anchor_right = portrait.anchor_left
		b.offset_left = 84 if left else -384
		b.offset_right = b.offset_left + 300
		b.offset_top = -205; b.offset_bottom = -150
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT
		b.visible = false
		root.add_child(b)
		_bubbles[who] = b

	# rule chip (top centre-left) + buffs
	_chip = _label(18)
	_chip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_chip.offset_top = 12; _chip.offset_left = -200; _chip.offset_right = 200
	_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chip.visible = false
	root.add_child(_chip)
	_buff_label = _label(15, Color(0.9, 0.9, 1.0))
	_buff_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_buff_label.offset_top = 36; _buff_label.offset_left = -300; _buff_label.offset_right = 300
	_buff_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_buff_label)

	# banner
	_banner = _label(44)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 90; _banner.offset_left = -400; _banner.offset_right = 400
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.modulate.a = 0.0
	root.add_child(_banner)
	_banner_sub = _label(22)
	_banner_sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner_sub.offset_top = 148; _banner_sub.offset_left = -500; _banner_sub.offset_right = 500
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.modulate.a = 0.0
	root.add_child(_banner_sub)

	# vote panel
	_vote_panel = PanelContainer.new()
	_vote_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_vote_panel.offset_left = -300; _vote_panel.offset_right = 300
	_vote_panel.offset_top = 70; _vote_panel.offset_bottom = 190
	_vote_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.03, 0.08, 0.82)
	sb.border_color = Color(0.8, 0.7, 1.0, 0.9)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(10)
	_vote_panel.add_theme_stylebox_override("panel", sb)
	_vote_panel.visible = false
	root.add_child(_vote_panel)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vote_panel.add_child(vb)
	_vote_prompt = _label(22)
	_vote_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_vote_prompt)
	_vote_a = _label(18)
	vb.add_child(_vote_a)
	_vote_b = _label(18)
	vb.add_child(_vote_b)
	var barbg := Control.new()
	barbg.custom_minimum_size = Vector2(0, 6)
	barbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(barbg)
	_vote_bar = ColorRect.new()
	_vote_bar.color = Color(0.8, 0.7, 1.0, 0.9)
	_vote_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vote_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	barbg.add_child(_vote_bar)
