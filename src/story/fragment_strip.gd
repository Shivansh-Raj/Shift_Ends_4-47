class_name FragmentStrip
extends Control
## story-3 (doc 18 section 5): a memory fragment as one or two comic panels, rendered once from the office set through the
## comic pass and then frozen like print. Used on the SEATED screen (the fragment you just earned) and at THE COUNTER.
## A fragment's "panels" in config/fragments.json use the prologue's panel format (shot, set, anim, captions, at).
## Without a renderer (headless tests) the panels are paper placeholders with their note.

const PANEL := Vector2(400, 225)
const GAP := 18.0

var views: Array[PanelView] = []
var shown_id := ""
var _vp: SubViewport
var _set: OfficeSet


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _renderer() -> bool:
	return RenderingServer.get_rendering_device() != null and not Game.is_test


func clear() -> void:
	for v in views:
		v.queue_free()
	views.clear()
	shown_id = ""
	visible = false


func show_fragment(fr: Dictionary) -> void:
	clear()
	var ps: Array = fr.get("panels", [])
	if ps.is_empty():
		return
	visible = true
	shown_id = String(fr.get("id", ""))
	var with_set := _renderer()
	if with_set and _set == null:
		_vp = SubViewport.new()
		_vp.world_3d = World3D.new()
		_vp.size = Vector2i(4, 4)
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_vp)
		_set = OfficeSet.new()
		_vp.add_child(_set)
		_set.build()
	size = Vector2(ps.size() * PANEL.x + (ps.size() - 1) * GAP, PANEL.y)
	for i in ps.size():
		var p: Dictionary = PanelSequence.resolve(ps[i], Game.disturbing, Game.comfort_roll)
		p["dur"] = float(p.get("dur", 6.0))
		var v := PanelView.new()
		v.panel = p
		v.rect = Rect2(Vector2(i * (PANEL.x + GAP), 0), PANEL)
		v.render_scale = 1.6
		v.world = _vp.world_3d if with_set else null
		v.render_3d = with_set
		add_child(v)
		v.position = v.rect.position
		views.append(v)
	for i in views.size():
		var v := views[i]
		var p := v.panel
		var at := float(p.get("at", p.dur * 0.6))
		if _set:
			_set.state.clear()
			_set.apply(p)
			var t := 0.0
			while t < at:
				t += 0.1
				_set.animate(p, t, 0.1)
		v.start()
		v.tick(at, 0.5)
		v.reveal_all()
		if with_set:
			for k in 3:
				await RenderingServer.frame_post_draw
			if not is_instance_valid(v):
				return
		v.freeze()
