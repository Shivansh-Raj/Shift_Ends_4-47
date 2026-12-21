class_name Prologue
extends RefCounted
## THE NIGHT SHIFT (doc 18): where the prologue is played from.
##   * the first launch in Run Mode, after the content notice, before the first run (ends by handing off INTO the run)
##   * THE COUNTER: [P] "Form 0. The night in question. Please do not read it."   (replay: back to the Counter)
##   * the Esc menu: "Replay the prologue"                                         (replay: back to the menu)
## While it plays the tree is paused (the run waits behind it) and Game.cutscene is set so Main leaves pausing alone.

const PATH := "res://config/prologue.json"


static func needed() -> bool:
	Progress.ensure()
	return not Game.is_test and Game.run_mode and not Progress.flag("prologue_seen")


## Starts the prologue over everything. Returns the PanelSequence: await its `finished` (or `handoff`).
static func play(host: Node, replay: bool, path := PATH) -> PanelSequence:
	var tree := host.get_tree()
	var was_paused := tree.paused
	var was_mouse := Input.mouse_mode
	var seq := PanelSequence.new()
	seq.replay = replay
	var with_set := RenderingServer.get_rendering_device() != null and not Game.is_test
	seq.render_panels = with_set
	seq.setup(path, OfficeSet.new() if with_set else null)
	Game.cutscene = true
	tree.paused = true
	# the paused run behind the page needs no GPU while it cannot be seen: stop rendering it until the last panel
	var view: Variant = host.get("view") if "view" in host else null
	var vp: SubViewport = view.get("viewport") if view is Node and "viewport" in view else null
	if vp:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		seq.panel_started.connect(func(i: int) -> void:
			if i >= seq.panels.size() - 1 and is_instance_valid(vp):
				vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	seq.finished.connect(func(_skipped: bool) -> void:
		Game.cutscene = false
		if vp and is_instance_valid(vp):
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		if replay:
			tree.paused = was_paused
			Input.mouse_mode = was_mouse
		else:
			tree.paused = false
			if not OS.has_feature("web"):
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	host.add_child(seq)
	return seq
