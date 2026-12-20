extends "res://spike/gallery.gd"
## Contact sheet of first-person clips: -- shot=all|name,name out=<dir>
const LIST := ["idle", "run", "slide", "dash", "wall_l", "swing1", "swing2", "swing3", "heavy", "parry", "parry_hit", "fire", "fin_flick", "freeze", "ignite", "shove"]
var hv: HandsView

func _auto(args: Dictionary) -> void:
	cam.fov = 92.0
	cam.position = Vector3(0, 1.6, 4)
	hv = HandsView.new()
	cam.add_child(hv)
	_spawn(1)
	get_viewport().msaa_3d = Viewport.MSAA_2X
	var big: bool = args.has("big")
	var w := 1600 if big else 400
	var h := 900 if big else 225
	get_window().size = Vector2i(w, h)
	var want: PackedStringArray = args.shot.split(",")
	if args.shot == "all": want = PackedStringArray(LIST)
	var n := 6
	var sheet := Image.create(400 * n, 225 * want.size(), false, Image.FORMAT_RGB8)
	hv.set_process(false)
	for r in want.size():
		var c := want[r]
		hv._track = {"R": [], "L": []}
		hv.stance = c if HandsView.STANCE.has(c) else "idle"
		for i in 60: hv._process(0.016)
		var dur := 0.5
		match c:
			"swing1", "swing2": hv.play_melee(int(c.right(1)) - 1, 0.05, 0.09, 0.17); dur = 0.31
			"swing3": hv.play_melee(2, 0.09, 0.12, 0.30); dur = 0.51
			"heavy": hv.play_heavy(0.12, 0.13, 0.36); dur = 0.61
			"parry": hv.play_parry(0.16, 0.28); dur = 0.40
			"parry_hit": hv.parry_success(); hv.frozen_view = 0; dur = 0.42
			"fire": hv.play_shot(); dur = 0.3
			"fin_flick": hv._play("fin_flick", 0.36); dur = 0.36
			"freeze", "ignite": hv.play_power(c); dur = 0.5
			"shove": hv.shove(); dur = 0.55
		for k in n:
			for s in 6:
				if k > 0 or s == 0: hv._process(dur / (n - 1) / 6.0 if k > 0 else 0.001)
			var im := await _snap(args.get("out", "/tmp") + "/hand_%s_%d.png" % [c, k] if big else "")
			im.convert(Image.FORMAT_RGB8)
			im.resize(400, 225)
			sheet.blit_rect(im, Rect2i(0, 0, 400, 225), Vector2i(k * 400, r * 225))
	sheet.save_png(args.get("out", "/tmp") + "/hands.png")
