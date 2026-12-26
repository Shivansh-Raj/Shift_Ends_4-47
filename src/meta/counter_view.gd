class_name CounterView
extends Control
## THE COUNTER (M6, minimal): Mr. Dunmore's desk between runs. View the fragments you have; look at the Permits you
## cannot buy yet (the shop is a shell until Phase 2). Opened with C on the Seated screen; C / Esc closes it. 0 = Form 0 (the prologue).

const LIST_ROWS := 5
const PERMITS := [
	["MANTLE", "Grab ledges.", 120], ["SLIDE-KICK", "Kick through a low enemy.", 150], ["COYOTE VAULT", "A late jump still counts.", 90],
	["OPERATIONS: BARRIER", "Absorbs one hit.", 200], ["FACILITIES: ABSORB", "A parry refunds a dash.", 200], ["APPEAL (LONG)", "More reach, slower swings.", 180]]

var _body: Label
var _list: Label
var _pick := 0
var strip: FragmentStrip        ## story-3: the selected fragment's panels


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.045, 0.04, 0.94)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_body = _mk(Vector2(80, 36), 22, Color(0.95, 0.88, 0.7))
	_list = _mk(Vector2(80, 214), 18, Color(0.85, 0.85, 0.8))
	strip = FragmentStrip.new()
	strip.position = Vector2(930, 190)
	strip.vertical = true
	add_child(strip)
	visible = false


func _mk(pos: Vector2, size: int, col: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.size = Vector2(820, 600)                    # (the fragment's panels sit to the right of the text)
	add_child(l)
	return l


func open() -> void:
	visible = true
	_pick = 0
	refresh()


func refresh() -> void:
	Progress.ensure()
	var have: Array = Progress.data.fragments
	_body.text = "THE COUNTER.\nMR. DUNMORE (stamp-rack, short sleeves, one straight eyebrow): \"Form 7-B. Please do not read it. Thank you.\"\n\nSTUBS: %d      BEST: %d m      RUNS: %d" % [int(Progress.data.stubs), int(Progress.data.best.distance), Progress.count("runs")]
	var frs := Meta.load_fragments()
	var n_got := frs.filter(func(f: Dictionary) -> bool: return have.has(f.id)).size()
	var t := "MEMORY FRAGMENTS  %d of %d   (Up/Down to read)\n" % [n_got, frs.size()]
	var first := clampi(_pick - 2, 0, maxi(0, frs.size() - LIST_ROWS))      # a window: the whole list does not fit on screen
	for i in range(first, mini(first + LIST_ROWS, frs.size())):
		var fr: Dictionary = frs[i]
		var got := have.has(fr.id)
		t += "%s %d. %s\n" % [">" if i == _pick else " ", i + 1, fr.title if got else "? ? ?"]
	if _pick < frs.size() and have.has(frs[_pick].id):
		t += "\n    " + "\n    ".join(frs[_pick].text) + "\n    (%s)\n" % Companions.display_name(String(frs[_pick].voiced_by))
		if strip and strip.shown_id != String(frs[_pick].id):
			strip.show_fragment(frs[_pick])
	elif strip:
		strip.clear()
	t += "\nPERMITS  (not yet issued)   " + ",  ".join(PERMITS.map(func(p: Array) -> String: return String(p[0]))) + "\n"
	t += "\nFORM 0  \"The night in question. Please do not read it.\"   [0] read it anyway"
	t += "\n[C] / [ESC] back to your seat"
	_list.text = t


func _unhandled_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey) or not e.pressed:
		return
	match (e as InputEventKey).keycode:
		KEY_UP: _pick = maxi(0, _pick - 1)
		KEY_DOWN: _pick = mini(Meta.load_fragments().size() - 1, _pick + 1)
		KEY_0, KEY_KP_0:
			Prologue.play(get_tree().current_scene, true)     # the prologue again; back to the Counter afterwards
		KEY_C, KEY_ESCAPE:
			visible = false
	refresh()
	get_viewport().set_input_as_handled()
