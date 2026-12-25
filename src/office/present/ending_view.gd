class_name EndingView
extends CanvasLayer
## H9: the ending, presented (Ending, Shift._end). On the cue:
##   sit    "Please remain seated." (the prologue's instruction), a slow fade to black, the closing card
##   door   the lobby's lights go out one by one toward you (the far ones first, a click each), then black, the card
## The card is the ending's text (it names what you read) and one button: back to the home screen.

var world: OfficeWorld
var hud: OfficeHud
var home: Callable                  ## OfficeMain.go_home
var card: PanelContainer
var card_text: Label
var black: ColorRect
var shown := false


func _ready() -> void:
	layer = 60
	black = ColorRect.new()
	black.color = Color(0, 0, 0, 0)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	card = PanelContainer.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.custom_minimum_size = Vector2(700, 0)
	card.offset_left = -350
	card.offset_right = 350
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	card.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 24)
	card.add_child(col)
	card_text = Label.new()
	card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_text.add_theme_font_size_override("font_size", 21)
	card_text.modulate = Color(0.92, 0.9, 0.84)
	col.add_child(card_text)
	var b := Button.new()
	b.text = "Home screen"
	b.pressed.connect(func() -> void: if home.is_valid(): home.call())
	col.add_child(b)
	Shift.cue.connect(_on_cue)


func _on_cue(kind: String, args: Dictionary) -> void:
	if kind != "ending" or shown:
		return
	shown = true
	if String(args.get("path", "")) == "door":
		await _lights_out()
	else:
		if hud:
			hud.say("Please remain seated.")
		await get_tree().create_timer(2.4).timeout
	var t := create_tween()
	t.tween_property(black, "color:a", 1.0, 1.6)
	await t.finished
	card_text.text = String((Shift.ws.d.get("ending", {}) as Dictionary).get("text", "")) if Shift.ws else ""
	card.visible = true
	card.modulate.a = 0.0
	create_tween().tween_property(card, "modulate:a", 1.0, 1.2)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if world and world.player:
		world.player.set_locked(true)                 # the night is over: the card holds the screen


## The lobby's lights, far to near, toward you.
func _lights_out() -> void:
	var room := world.rooms.get(&"room.reception") as Room if world else null
	if room == null:
		return
	var p := world.player.global_position
	var ls := room.lights.duplicate()
	ls.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool: return a.global_position.distance_to(p) > b.global_position.distance_to(p))
	for l: OmniLight3D in ls:
		l.visible = false
		Juice.play("pr_coin", -18.0, 0.4)
		await get_tree().create_timer(0.6).timeout
	await get_tree().create_timer(0.8).timeout


func text() -> String:
	return card_text.text
