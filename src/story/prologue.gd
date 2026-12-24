class_name Prologue
extends RefCounted
## THE NIGHT SHIFT (doc 18): where the prologue is played from.
##   * the first launch in Run Mode, after the content notice, before the first run (ends by handing off INTO the run)
##   * THE COUNTER: [0] "Form 0. The night in question. Please do not read it."   (replay: back to the Counter)
##   * the Esc menu: "Replay the prologue"                                         (replay: back to the menu)
## While it plays the tree is paused (the run waits behind it) and Game.cutscene is set so Main leaves pausing alone.

const PATH := "res://config/prologue.json"


static func needed() -> bool:
	Progress.ensure()
	return not Game.is_test and Game.run_mode and not Progress.flag("prologue_seen")


## The run keeps its own sound (the muzak, the hum, the keys) while it waits behind the comic: silence it while the comic plays,
## so the story has only its own sound and music. Players under `root` (the view) are paused; the ones we paused are returned.
static func hush(root: Node, on: bool, held: Array) -> void:
	if on:
		for pl: Node in root.find_children("*", "AudioStreamPlayer", true, false) + root.find_children("*", "AudioStreamPlayer3D", true, false):
			if not pl.stream_paused:
				pl.stream_paused = true
				held.append(pl)
	else:
		for pl: Variant in held:
			if is_instance_valid(pl):
				(pl as Node).stream_paused = false
		held.clear()


## Starts the prologue over everything. Returns the PanelSequence: await its `finished` (or `handoff`).
static func play(host: Node, replay: bool, path := PATH, handoff := false) -> PanelSequence:
	var tree := host.get_tree()
	var was_paused := tree.paused
	var was_mouse := Input.mouse_mode
	var seq := PanelSequence.new()
	seq.replay = replay
	seq.handoff_on_replay = handoff      # THE SHIFT's opening (replay mode, so no runner flag is set) still hands off
	var with_set := RenderingServer.get_rendering_device() != null and not Game.is_test
	seq.render_panels = with_set
	seq.setup(path, OfficeSet.new() if with_set else null)
	Game.cutscene = true
	tree.paused = true
	# the paused run behind the page needs no GPU while it cannot be seen: stop rendering it until the last panel
	var view: Variant = host.get("view") if "view" in host else null
	var vp: SubViewport = view.get("viewport") if view is Node and "viewport" in view else null
	var held: Array = []
	if view is Node:
		hush(view as Node, true, held)
	if vp:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		seq.panel_started.connect(func(i: int) -> void:
			if i >= seq.panels.size() - 1 and is_instance_valid(vp):
				vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	seq.finished.connect(func(_skipped: bool) -> void:
		Game.cutscene = false
		hush(view as Node, false, held) if view is Node else null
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
