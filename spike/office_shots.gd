extends Node
## THE SHIFT viewpoint screenshots (greybox review now; Phase 7's per-room sheet later).
## godot --path . res://spike/office_shots.tscn -- out=<dir>      (needs a renderer: not headless)
## Each shot: place the player, aim, optionally open doors / pick up paper / run dev-console lines / show the inspector,
## wait, save <dir>/<name>.png.

const SHOTS := [
	{"name": "1_spawn_corridor", "pos": Vector3(-4, 0.05, 2.6), "look": Vector3(10, 1.5, 1.5)},
	{"name": "2_copy_room_printers", "pos": Vector3(8.0, 0.05, 4.2), "look": Vector3(8.0, 1.0, 8.4), "open": ["obj.door_copy"]},
	{"name": "3_room204_glass_and_tray", "pos": Vector3(14.2, 0.05, 2.5), "look": Vector3(12.0, 1.0, -1.5), "open": ["obj.door_204"]},
	{"name": "4_archive_trays", "pos": Vector3(20.0, 0.05, 6.6), "look": Vector3(20.0, 0.9, 8.8), "open": ["obj.door_archive"]},
	{"name": "5_holding_paper_at_tray", "pos": Vector3(12.35, 0.05, 1.4), "look": Vector3(12.35, 0.95, 0.3), "carry": true, "wheel": 3},
	{"name": "6_inspector_after_walking", "pos": Vector3(20.0, 0.05, 1.5), "look": Vector3(30, 1.5, 1.5), "inspector": true,
		"console": ["skip 34", "serve", "flag phase2_demo true"]},
	{"name": "7_printer_panel_ops1215", "pos": Vector3(9.3, 0.05, 6.9), "look": Vector3(9.22, 0.98, 7.78), "open": ["obj.door_copy"],
		"console": ["demo ops1215"], "panel": {"sel": 1, "ref_i": 1, "copies": 5}},
	{"name": "8_inspector_task_after_release", "pos": Vector3(9.3, 0.05, 6.9), "look": Vector3(9.7, 1.13, 8.08), "inspector": true,
		"console": ["do print printer=obj.printer_02 doc=doc.q4_report version=3 copies=5 job_ref=OPS-1215", "skip 1"]},
	{"name": "9_204_sign_and_note", "pos": Vector3(12.55, 0.05, 1.3), "look": Vector3(12.55, 1.40, 0.0)},
	{"name": "10_violation_entering_204", "pos": Vector3(14.0, 0.05, -2.0), "look": Vector3(14.0, 0.8, -4.0), "inspector": true,
		"console": ["time 00:34", "issue pol.0117", "effect room_state room=room.conf_204 key=occupied value=true", "do enter room=room.corridor_a", "do enter room=room.conf_204"]},
]

var out := "user://office_shots"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	Game.is_test = true          # no mouse capture, no pause card
	InputRouter.sim = true
	var om := OfficeMain.new()
	add_child(om)
	await get_tree().process_frame
	var w := om.world()
	for s: Dictionary in SHOTS:
		for id: String in s.get("open", []):
			(w.node(StringName(id)).door as Door).open()
		if s.get("carry", false):
			Shift.apply_effects([{"type": "spawn_stack", "doc": "doc.q4_report", "version": "3", "copies": 5, "job_ref": "OPS-1215", "at": "rcpt.desk_tray"}])
			Shift.perform({"verb": "take", "args": {"from": "rcpt.desk_tray"}})
			w.player.carry.adjust(int(s.get("wheel", 0)))
		elif w.player.carry.holding():
			Shift.perform({"verb": "place", "args": {"to": "rcpt.desk_tray", "n": w.player.carry.copies()}})
		w.player.teleport(s.pos)
		w.player.look_at_point(s.look)
		for line: String in s.get("console", []):
			print("CONSOLE ", line, " -> ", DevConsole.run_line(line))
		if om.inspector:
			om.inspector.visible = s.get("inspector", false)
		if s.has("panel"):
			var pn := w.node(&"obj.printer_02") as PrinterPanel
			pn.sel = s.panel.sel
			pn.ref_i = s.panel.ref_i
			pn.copies = s.panel.copies
		for i in 40:
			await get_tree().process_frame
		var path := "%s/%s.png" % [out, s.name]
		get_viewport().get_texture().get_image().save_png(path)
		print("SHOT ", path)
	get_tree().quit()
