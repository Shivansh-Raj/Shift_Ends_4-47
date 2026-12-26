class_name DeskStation
extends Node3D
## THE EMPLOYEE'S DESK (design_refinement 5.1/5.6/5.7, Phase 5): the primary hub. Built from the SAME office-kit pieces at
## the SAME offsets as the prologue's comic desk (OfficeSet._employee_desk), so the comic can cut straight into it.
## Local frame: the desk at the origin, the chair on +Z, the employee faces -Z (the monitor).
##
## What is here, and how it moves (all presentation; anything that matters is an action through Shift.perform):
##   monitor      a LIVE screen: the Workstation UI renders into a SubViewport that IS the screen's texture. It WAKES
##                (0.5 s brightness ease + a glow light on the desk) when you use it or when mail arrives, and dims after a
##                while without you. Focus mode shows the same texture enlarged (OfficeHud's overlay): one UI, two views
##   keyboard     the left hand types on it (finger taps follow the keys you press while focused)
##   mouse        moves under the right hand as the cursor moves; the index finger clicks
##   chair        the Seat (seat.desk_0447) rolls it in and out
##   mug          drink: the hand takes it, lifts it, the head tips back, it goes back down (1.45 s, the action is instant)
##   lamp         eases off and on (0.15 s)
##   drawer       slides out and back (0.3 s); what is inside stays inside (the access card)
##   badge · notepad · card   read in the HUD reader (their words are here, not in the scene)
##   tray         rcpt.desk_tray

const SCREEN_SIZE := Vector2(0.55, 0.32)
const UI_SIZE := Vector2i(960, 560)
const SLEEP_AFTER := 90.0              ## real seconds without focus before the screen dims

@export var desk_id: StringName = &"desk_0447"

var screen: MeshInstance3D
var screen_mat: StandardMaterial3D
var glow: OmniLight3D
var vp: SubViewport
var ui: Workstation
var keyboard: Node3D
var mouse: Node3D
var seat: Seat
var phone: DeskPhone
var _cup: DeskProp                    ## H4: the things a desk change moves (restored from the state on load)
var _cardm: Node3D
var _badge: Node3D
var _badge_label: Label3D
var _rest := {}
var _edits_drawn := 0
var _edit_acc := 0.0
var drawer: Node3D
var lamp: SpotLight3D
var mug: MeshInstance3D
var wake := 0.0                        ## 0 asleep .. 1 awake (eased)
var _wake_target := 0.0
var _idle := 0.0
var _mouse_off := Vector2.ZERO
var _drawer_open := false
var _lamp_on := true
var _lamp_energy := 6.0
var _tw: Tween
var _card_mesh: MeshInstance3D
var coat: MeshInstance3D


## The coat is on the chair from the moment the return note says so (it was not there before).
func _coat_check(_id: String) -> void:
	if coat:
		coat.visible = (Shift.active and Shift.ws.d.mail.has("mail.return_note") and not bool(Shift.ws.flag("enc.coat_gone"))) \
			or (Shift.active and bool(Shift.ws.flag("end.begun")))       # H5: then on the Kitchenette chair; H9: back on yours


func _ready() -> void:
	OfficeProps.put(self, "WorkDesk", Vector3.ZERO)       # the comic's prologue keeps its own kit desk (office.glb)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.5, 0.76, 0.72)
	cs.shape = bs
	cs.position = Vector3(0, 0.38, -0.11)                 # front face at z 0.25: the drawer's handle is in front of it
	body.add_child(cs)
	add_child(body)
	_monitor()
	keyboard = OfficeProps.put(self, "Keyboard104", Vector3(0, 0.74, 0.12))
	_mouse()
	_lamp()
	_props()
	_drawer()
	var chair := OfficeProps.put(self, "TaskChair", Vector3(0, 0, 0.62), PI)   # the employee's chair: olive, his alone
	OfficeKit.put(self, "Bin", Vector3(0.75, 0, 0.3))
	seat = Seat.new()
	seat.name = "Seat"
	seat.object_id = StringName("seat." + String(desk_id))
	seat.tags = PackedStringArray(["seat", "assigned"])
	seat.position = Vector3(0, 0, 0.66)
	seat.set_meta("desk", self)
	add_child(seat)
	seat.chair = chair
	seat.chair_path = seat.get_path_to(chair)
	seat.set("_chair_rest", chair.transform)
	coat = OfficeProps.put(chair, "Coat")             # gate fix: the coat the return note mentions (hidden until then)
	coat.visible = false
	Shift.mail_received.connect(_coat_check)
	Shift.state_restored.connect(_coat_check.bind(""))
	Shift.shift_started.connect(_coat_check.bind(""))
	Shift.state_changed.connect(func(path: String) -> void: if path == "flag.end.begun": _coat_check(""))
	Shift.state_restored.connect(sync_edits.bind(true))             # H4: the desk as the state has it
	Shift.shift_started.connect(sync_edits.bind(true))
	Shift.state_changed.connect(func(path: String) -> void: if path == "desk.edits": sync_edits())
	chair.transform = seat._rolled(1.0)
	var tray := Receptacle.new()
	tray.name = "DeskTray"
	tray.object_id = &"rcpt.desk_tray"
	tray.display_name = "DESK TRAY"
	tray.tags = PackedStringArray(["desk_tray"])
	tray.serves_room = &"room.desk_pod"
	tray.size = Vector3(0.34, 0.06, 0.26)
	tray.label_px = 0.0011
	add_child(tray)
	tray.position = Vector3(0.56, 0.77, -0.2)
	Shift.mail_received.connect(_on_mail)


# ------------------------------------------------------------------ the monitor

func _monitor() -> void:
	var mon := OfficeProps.put(self, "Monitor24", Vector3(0, 0.74, -0.2))
	vp = SubViewport.new()
	vp.name = "ScreenUI"
	vp.size = UI_SIZE
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.gui_embed_subwindows = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	ui = Workstation.new()
	ui.desk = self
	vp.add_child(ui)
	screen = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = SCREEN_SIZE
	screen.mesh = q
	screen_mat = StandardMaterial3D.new()
	screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen_mat.albedo_texture = vp.get_texture()
	screen_mat.albedo_color = Color(0.08, 0.09, 0.1)
	screen.material_override = screen_mat
	mon.add_child(screen)
	screen.position = Vector3(0, 0.32, -0.026)
	glow = OmniLight3D.new()
	glow.light_color = Color(0.75, 0.85, 1.0)
	glow.light_energy = 0.0
	glow.omni_range = 2.2
	glow.shadow_enabled = false
	mon.add_child(glow)
	glow.position = Vector3(0, 0.32, 0.25)
	var term := Terminal.new()
	term.name = "Terminal"
	term.object_id = StringName("obj.terminal_" + String(desk_id).trim_prefix("desk_"))
	term.desk = self
	mon.add_child(term)
	term.position = screen.position


## The four corners of the screen in world space (the overlay projects them).
func screen_corners() -> Array[Vector3]:
	var t := screen.global_transform
	var hx := SCREEN_SIZE.x * 0.5
	var hy := SCREEN_SIZE.y * 0.5
	return [t * Vector3(-hx, hy, 0), t * Vector3(hx, hy, 0), t * Vector3(hx, -hy, 0), t * Vector3(-hx, -hy, 0)]


func screen_center() -> Vector3:
	return screen.global_position


func wake_up() -> void:
	_idle = 0.0
	if _wake_target < 1.0:
		_wake_target = 1.0
		ui.on_wake()


func _on_mail(_id: String) -> void:
	wake_up()                           # a notification lights the screen, also when nobody is there to see it


func _process(dt: float) -> void:
	_edit_acc += dt
	if _edit_acc > 0.5:                                  # H4: a change made while you were away, once the desk is out of sight
		_edit_acc = 0.0
		sync_edits()
	var p := _player()
	var using := p != null and p.focused and p.seat == seat
	if using:
		_idle = 0.0
	else:
		_idle += dt
		if _idle > SLEEP_AFTER and _wake_target > 0.0:
			_wake_target = 0.0
	wake = move_toward(wake, _wake_target, dt / 0.5)
	var k := smoothstep(0.0, 1.0, wake)
	screen_mat.albedo_color = Color(0.08, 0.09, 0.1).lerp(Color.WHITE, k)
	glow.light_energy = 0.75 * k
	_mouse_off = _mouse_off.lerp(Vector2.ZERO, 1.0 - exp(-1.5 * dt)) if not using else _mouse_off
	mouse.position = Vector3(0.3 + _mouse_off.x, 0.751, 0.14 + _mouse_off.y)


func _player() -> OfficePlayer:
	var w := OfficeWorld.of(self)
	return w.player if w else null


# ------------------------------------------------------------------ keyboard and mouse (moved by the hands)

func _mouse() -> void:
	OfficeProps.put(self, "MousePad", Vector3(0.3, 0.74, 0.14))
	mouse = OfficeProps.put(self, "Mouse", Vector3(0.3, 0.751, 0.14))


## The cursor moved (pixels on the UI): the mouse moves under the hand, a little, and drifts back to centre later.
func move_mouse(delta_px: Vector2) -> void:
	_mouse_off = (_mouse_off + delta_px * 0.00006).limit_length(0.05)


func press_key(_col: float) -> void:
	Juice.play("pr_type", -24.0, randf_range(0.95, 1.08))


## Where a hand rests (world space). working = typing / on the mouse; otherwise resting on the desk edge.
func hand_anchor(h: String, working: bool) -> Dictionary:
	var g := global_transform
	if working:
		if h == "L":
			return {"pos": g * Vector3(-0.09, 0.80, 0.2), "dir": g.basis * Vector3(0.25, -0.55, -1), "up": g.basis * Vector3(0, 1, 0.1), "wrist": Vector3(-14, 0, 0), "pose": "type"}
		return {"pos": mouse.global_position + g.basis * Vector3(0.0, 0.045, 0.075), "dir": g.basis * Vector3(-0.05, -0.55, -1), "up": g.basis * Vector3(0, 1, 0.1), "wrist": Vector3(-6, 0, 0), "pose": "cup"}
	if h == "L":
		return {"pos": g * Vector3(-0.24, 0.775, 0.33), "dir": g.basis * Vector3(0.35, -0.3, -1), "up": g.basis * Vector3(0, 1, 0), "wrist": Vector3(-6, 0, 0), "pose": "rest"}
	return {"pos": g * Vector3(0.26, 0.775, 0.33), "dir": g.basis * Vector3(-0.35, -0.3, -1), "up": g.basis * Vector3(0, 1, 0), "wrist": Vector3(-6, 0, 0), "pose": "rest"}


# ------------------------------------------------------------------ the lamp

func _lamp() -> void:
	OfficeProps.put(self, "DeskLamp2", Vector3(-0.56, 0.74, -0.2), 0.5)
	lamp = SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.94, 0.82)
	lamp.light_energy = _lamp_energy
	lamp.spot_range = 3.5
	lamp.spot_angle = 52.0
	lamp.shadow_enabled = false
	add_child(lamp)
	lamp.position = Vector3(-0.45, 1.1, -0.05)
	lamp.rotation_degrees = Vector3(-80, -20, 0)
	var sw := _prop("obj.lamp_0447", Vector3(-0.5, 0.98, -0.16), Vector3(0.22, 0.3, 0.22))
	sw.prompt_fn = func(_c: Dictionary) -> Dictionary: return {"primary": "Turn the lamp %s" % ("off" if _lamp_on else "on")}
	sw.primary_fn = func(c: Dictionary) -> void:
		_lamp_on = not _lamp_on
		(c.player as OfficePlayer).hands.reach(sw.global_position, "press")
		Juice.play("pr_coin", -26.0, 2.2)
		var t := create_tween()
		t.tween_property(lamp, "light_energy", _lamp_energy if _lamp_on else 0.0, 0.15)


# ------------------------------------------------------------------ small things on the desk

func _props() -> void:
	OfficeKit.put(self, "Notepad", Vector3(-0.38, 0.74, 0.12), 0.25)
	OfficeProps.put(self, "DeskPhone", Vector3(-0.6, 0.74, 0.06), 0.25)        # set dressing: a working desk, not props
	phone = DeskPhone.new()                         # T3: it rings (calls), E answers
	phone.name = "Phone"
	phone.object_id = &"obj.desk_phone"
	phone.display_name = "Desk phone"
	phone.position = Vector3(-0.6, 0.8, 0.06)
	phone.rotation.y = 0.25
	add_child(phone)
	OfficeProps.put(self, "PenCup", Vector3(-0.36, 0.74, -0.1))
	OfficeProps.put(self, "Stapler", Vector3(0.17, 0.74, -0.08), 0.3)
	OfficeProps.put(self, "Folders", Vector3(-0.3, 0.74, -0.26), PI * 0.5 + 0.05)
	var note := _prop("obj.notepad_0447", Vector3(-0.38, 0.76, 0.12), Vector3(0.2, 0.06, 0.26))
	note.prompt_fn = func(_c: Dictionary) -> Dictionary: return {"primary": "Read the notepad"}
	note.primary_fn = func(c: Dictionary) -> void:
		(c.player as OfficePlayer).hands.reach(note.global_position, "grab")
		_read(c, "TO DO\n\n- Q4 numbers (again)\n- timesheet\n- call home%s\n\nA circle, drawn over and over in fountain pen. It never quite closes." % (
			"\n- don't fall asleep here" if _edited("notepad_line") else ""))
	mug = OfficeProps.put(self, "Mug2", Vector3(0.36, 0.74, -0.02))
	var cup := _prop("obj.mug_0447", Vector3(0.36, 0.8, -0.02), Vector3(0.12, 0.14, 0.12))
	_cup = cup
	cup.prompt_fn = func(c: Dictionary) -> Dictionary:
		return {"primary": "Drink the coffee"} if (c.player as OfficePlayer).seat == seat else {"info": "Your coffee. Cold by now. (There is fresh in the Kitchenette.)"}
	cup.primary_fn = func(c: Dictionary) -> void:
		var p: OfficePlayer = c.player
		if p.seat != seat or p.hands.is_busy():
			return
		Shift.perform({"verb": "drink", "args": {}})
		p.hands.drink(mug)
	var cardm := OfficeProps.put(self, "TentCard", Vector3(0.24, 0.74, -0.31), deg_to_rad(-18))   # a folded card
	_cardm = cardm
	var card := _prop("obj.card_0447", cardm.position + Vector3(0, 0.07, 0), Vector3(0.14, 0.18, 0.08))
	card.prompt_fn = func(_c: Dictionary) -> Dictionary: return {"primary": "Look at the card"}
	card.primary_fn = func(c: Dictionary) -> void:
		(c.player as OfficePlayer).hands.reach(card.global_position, "grab")
		_read(c, ("The card lies face down. You turn it over.\n\n" if _edited("card_down") else "A card propped against the monitor.\n\n") + "\"Don't work too hard, love.\"")
	var badge := OfficeProps.put(self, "IDBadge", Vector3(-0.2, 0.74, 0.24), 0.35)
	var bl := Label3D.new()
	bl.text = "EMPLOYEE\n%s" % Content.employee_id()
	bl.pixel_size = 0.0007
	bl.modulate = Color(0.1, 0.12, 0.2)
	bl.outline_size = 0
	bl.rotation_degrees = Vector3(-90, 0, 0)
	bl.position = Vector3(0, 0.0036, 0.005)
	badge.add_child(bl)
	_badge = badge
	_badge_label = bl
	var bp := _prop("obj.badge_0447", badge.position + Vector3(0, 0.02, 0), Vector3(0.1, 0.05, 0.12))
	bp.prompt_fn = func(_c: Dictionary) -> Dictionary: return {"primary": "Look at your badge"}
	bp.primary_fn = func(c: Dictionary) -> void:
		(c.player as OfficePlayer).hands.reach(bp.global_position, "grab")
		_read(c, ("Your badge is face down. You turn it over.\n\n" if _edited("badge_down") else "") + "EMPLOYEE %s\nOperations\n\nThe name is smudged. It has been smudged for a long time." % Content.employee_id())


# ------------------------------------------------------------------ H4: desk changes (DeskChanges; WorldState.desk_edits)

func _edited(edit: String) -> bool:
	return Shift.active and Shift.desk_changes != null and Shift.desk_changes.has(edit)


func _remember_rest() -> void:
	for n: Node3D in [mug, _cup, _cardm, _badge]:
		if n:
			_rest[n] = n.transform


## Draw the changes the state has and the desk does not show yet. A change made while you were away waits until the desk is
## out of your sight; one made in a microsleep is drawn at once (it is dark). `restore` redraws everything from the state.
func sync_edits(restore := false) -> void:
	if not Shift.active or Shift.desk_changes == null:
		return
	if _rest.is_empty():
		_remember_rest()
	if restore:
		for n: Node3D in _rest:
			n.transform = _rest[n]
		if _badge_label:
			_badge_label.visible = true
		_edits_drawn = 0
	var list: Array = Shift.desk_changes.edits()
	while _edits_drawn < list.size():
		var e: Dictionary = list[_edits_drawn]
		if not restore and String(e.via) == "away" and _desk_seen():
			return
		_draw_edit(String(e.edit), restore)
		_edits_drawn += 1


func _draw_edit(edit: String, quiet: bool) -> void:
	match edit:
		"mug_moved":
			for n: Node3D in [mug, _cup]:
				if n:
					n.position = Vector3(0.06, n.position.y, 0.22)
			if mug:
				mug.rotation.y += 1.3
		"lamp_off":
			_lamp_on = false
			if lamp:
				lamp.light_energy = 0.0
		"card_down":
			if _cardm:
				_cardm.rotation = Vector3(-PI * 0.5, _cardm.rotation.y, 0)
				_cardm.position.y = 0.745
		"badge_down":
			if _badge:
				_badge.rotation.z = PI
				_badge.position.y = 0.745
			if _badge_label:
				_badge_label.visible = false
		"screen_app":
			if ui and not quiet:
				ui.open_app("notices")


## Is the desk in the player's sight right now (near enough, in front)?
func _desk_seen() -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var to := global_position + Vector3(0, 0.9, 0) - cam.global_position
	return to.length() < 22.0 and rad_to_deg((-cam.global_basis.z).angle_to(to.normalized())) < 60.0


func _prop(id: String, pos: Vector3, size: Vector3) -> DeskProp:
	var p := DeskProp.new()
	p.object_id = StringName(id)
	p.size = size
	add_child(p)
	p.position = pos
	return p


## The HUD reader (the same one notices use): exact words, the body locked while reading.
func _read(c: Dictionary, text: String) -> void:
	var w := OfficeWorld.of(self)
	if w:
		var r := _Readable.new()
		r.text = text
		w.notice_read.emit(r)


class _Readable:
	extends RefCounted
	var text := ""
	func reader_text() -> String:
		return text


# ------------------------------------------------------------------ the drawer

func _drawer() -> void:
	drawer = Node3D.new()
	drawer.name = "Drawer"
	add_child(drawer)
	drawer.position = Vector3(0.42, 0.6, -0.02)
	OfficeProps.put(drawer, "DeskDrawer")               # hollow: front at z 0.27 (flush with the pedestal), floor at -0.055
	var handle := _prop("obj.drawer_0447", Vector3(0.42, 0.6, 0.3), Vector3(0.36, 0.13, 0.08))
	handle.prompt_fn = func(_c: Dictionary) -> Dictionary: return {"primary": "%s the drawer" % ("Close" if _drawer_open else "Open")}
	handle.primary_fn = func(c: Dictionary) -> void:
		_drawer_open = not _drawer_open
		(c.player as OfficePlayer).hands.reach(handle.global_position, "grab")
		Juice.play("pr_paper", -20.0, 0.7)
		var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		t.tween_property(drawer, "position:z", 0.28 if _drawer_open else -0.02, 0.3)
		t.parallel().tween_property(handle, "position:z", 0.6 if _drawer_open else 0.3, 0.3)
	# what is inside rides with the drawer (content: narrative.json "drawer")
	var card_mesh := OfficeProps.put(drawer, "AccessCard", Vector3(0.05, -0.054, 0.05), 0.3)
	var take := DeskProp.new()
	take.object_id = &"obj.access_card_0447"
	take.size = Vector3(0.14, 0.08, 0.14)
	drawer.add_child(take)
	take.position = card_mesh.position + Vector3(0, 0.03, 0)
	take.prompt_fn = func(_c: Dictionary) -> Dictionary:
		return {"primary": "Take the access card"} if _drawer_open and Shift.active and (Shift.ws.d.drawer as Array).has("item.access_card") else {}
	take.primary_fn = func(c: Dictionary) -> void:
		if not _drawer_open:
			return
		if bool(Shift.perform({"verb": "take_item", "args": {"item": "item.access_card"}}).allowed):
			(c.player as OfficePlayer).hands.reach(take.global_position, "grab")
			card_mesh.visible = false
	_card_mesh = card_mesh
	# H3: the Handover Notes, left in the drawer for whoever has desk 0447 next (E reads them; they stay)
	var notes_mesh := OfficeProps.put(drawer, "ReportStack", Vector3(-0.07, -0.05, 0.02), 0.15)
	var notes := DeskProp.new()
	notes.object_id = &"obj.handover_notes"
	notes.size = Vector3(0.2, 0.06, 0.26)
	drawer.add_child(notes)
	notes.position = notes_mesh.position + Vector3(0, 0.02, 0)
	notes.prompt_fn = func(_c: Dictionary) -> Dictionary:
		return {"primary": "Read the handover notes"} if _drawer_open else {}
	notes.primary_fn = func(_c: Dictionary) -> void:
		if not _drawer_open:
			return
		if Shift.active:
			Shift.perform({"verb": "read", "args": {"notice": "obj.handover_notes"}})
		var w := OfficeWorld.of(self)
		if w:
			w.notice_read.emit(Paperwork.NotesReader.new())
	Shift.state_restored.connect(_restore_drawer)      # a method: auto-disconnected if the desk is freed


func _restore_drawer() -> void:
	_card_mesh.visible = (Shift.ws.d.drawer as Array).has("item.access_card")


func drawer_open() -> bool:
	return _drawer_open


func lamp_on() -> bool:
	return _lamp_on
