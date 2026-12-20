class_name ChunkLib
extends RefCounted
## The Waiting Room greybox chunks (M1a). Each is 48 m: entry (z=0) -> exit (z=-48).
## Rules every chunk obeys (the Director/validator in M4 will enforce): first 6 m and last 4 m are
## clear full-width floor; every hazard has a route in `route`; threats register for the chaos check.

const LEN := 48.0

const IDS := ["vault_row", "shutter_row", "wallrun_pit", "double_gap", "ambush_lane", "wet_shutters",
	"crawler_drop", "whistle_line", "bell_lane", "mattress_gap"]


static func build(id: String, parent: Node3D, mirror: float) -> ChunkBuilder:
	var c := ChunkBuilder.new(parent, LEN, mirror)
	match id:
		"vault_row": _vault_row(c)
		"shutter_row": _shutter_row(c)
		"wallrun_pit": _wallrun_pit(c)
		"double_gap": _double_gap(c)
		"ambush_lane": _ambush_lane(c)
		"wet_shutters": _wet_shutters(c)
		"crawler_drop": _crawler_drop(c)
		"whistle_line": _whistle_line(c)
		"bell_lane": _bell_lane(c)
		"mattress_gap": _mattress_gap(c)
		"start": _start(c)
	c.lights()
	return c


static func _start(c: ChunkBuilder) -> void:
	c.length = 30.0
	c.floor_seg(0.0, -30.0)
	c.walls()
	c.window(-18.0, 1.0)
	c.sign("NOW SERVING\n    0000", Vector3(0, 4.5, -29.0), 0.0, 0.05)
	c.sign("PLEASE TAKE A NUMBER.\nPLEASE TAKE ANOTHER.", Vector3(-5.9, 3.2, -12.0), 90.0, 0.018)


static func _vault_row(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.bench(-12.0, -6.0, 1.0)
	c.bench(-24.0, -1.0, 6.0)
	c.bench(-36.0, -6.0, 1.5)
	c.step(-12.0, 3.5, "jump")
	c.step(-24.0, -3.5, "jump")
	c.step(-36.0, 3.5, "jump")
	c.window(-30.0, 1.0)
	c.sign("STAFF WELCOME.\nSTAFF, YOU ARE LATE.", Vector3(-5.9, 3.0, -20.0), 90.0, 0.016)


static func _shutter_row(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.shutter(-12.0, true, 0.0)
	c.shutter(-25.0, false, 0.5)
	c.shutter(-38.0, true, 1.0)
	c.step(-12.0, 0.0, "slide")
	c.step(-25.0, 0.0, "jump")
	c.step(-38.0, 0.0, "slide")
	c.sign("SLIDE UNDER THE HIGH ONES\nJUMP THE LOW ONES", Vector3(5.9, 3.0, -6.0), -90.0, 0.014, Color(1.0, 0.7, 0.4))


static func _wallrun_pit(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -14.0)
	c.floor_seg(-30.0, -LEN)
	c.pit(-14.0, -30.0)
	c.walls([[-10.0, -34.0]])      # violet wall-run stretch over and around the pit
	c.threat(-14.0, "pit", 2.0, 16.0)
	c.step(-13.2, 0.0, "gap", {"len": 16.0})
	c.bench(-42.0, -6.0, 1.0)
	c.step(-42.0, 3.5, "jump")
	c.sign("WALL-RUN (violet)", Vector3(-5.9, 3.2, -8.0), 90.0, 0.016, Color(0.75, 0.55, 1.0))


static func _double_gap(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -12.0)
	c.floor_seg(-18.0, -30.0)
	c.floor_seg(-39.0, -LEN)
	c.pit(-12.0, -18.0)
	c.pit(-30.0, -39.0)
	c.walls()
	c.window(-24.0, 1.0)
	c.threat(-12.0, "pit", 2.0, 6.0)
	c.threat(-30.0, "pit", 2.0, 9.0)
	c.step(-11.4, 0.0, "gap", {"len": 6.0})
	c.step(-29.4, 0.0, "gap", {"len": 9.0})


static func _ambush_lane(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	# cover rows against the side walls: Queue Jumpers wait in the 1 m gap behind them
	c.box(Vector3(-3.6, 0.5, -14.0), Vector3(2.8, 1.0, 12.0), "concrete")
	c.box(Vector3(3.6, 0.5, -30.0), Vector3(2.8, 1.0, 12.0), "concrete")
	c.queue_jumper(-14.0, -5.5, 20.0)
	c.queue_jumper(-30.0, 5.5, 20.0)
	c.bench(-42.0, -6.0, 1.0)
	c.step(-42.0, 3.5, "jump")
	c.step(-14.0, 0.0, "none")
	c.window(-22.0, -1.0)
	c.sign("PLEASE FORM AN ORDERLY QUEUE", Vector3(5.9, 3.2, -20.0), -90.0, 0.014, Color(1.0, 0.7, 0.5))


static func _wet_shutters(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.wet(-6.0, -30.0, -3.0, 3.0)
	c.window(-20.0, -1.0)
	c.shutter(-33.0, true, 0.0)
	c.shutter(-42.0, false, 0.7)
	c.step(-6.0, 0.0, "slide_hold", {"until": -35.5})
	c.step(-42.0, 0.0, "jump")
	c.threat(-6.0, "wet", 0.5, 24.0)


static func _crawler_drop(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.window(-20.0, 1.0)
	c.crawler(-14.0, 0.0)
	c.crawler(-27.0, 2.5)
	c.bench(-40.0, -6.0, 1.0)
	c.step(-40.0, 3.5, "jump")
	c.sign("MIND THE CEILING.\nSTAFF ONLY ABOVE THIS POINT.", Vector3(-5.9, 3.2, -8.0), 90.0, 0.014)


static func _whistle_line(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.window(-30.0, -1.0)
	c.whistle(-14.0, 1.5)
	c.bench(-26.0, -6.0, 1.0)
	c.step(-26.0, 3.5, "jump")
	c.whistle(-38.0, -2.0)
	c.sign("PLEASE DO NOT\nBLOW THE WHISTLE.", Vector3(5.9, 3.2, -8.0), -90.0, 0.015, Color(1.0, 0.8, 0.5))


static func _bell_lane(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -LEN)
	c.walls()
	c.bell(-8.0, 0.0)
	c.shutter(-17.0, true, 0.0)
	c.shutter(-28.0, false, 0.5)
	c.queue_jumper(-38.0, 5.5, 20.0)
	c.step(-17.0, 0.0, "slide")
	c.step(-28.0, 0.0, "jump")
	c.sign("RING FOR SERVICE", Vector3(5.9, 3.2, -4.0), -90.0, 0.016, Color(1.0, 0.85, 0.4))


static func _mattress_gap(c: ChunkBuilder) -> void:
	c.floor_seg(0.0, -14.0)
	c.floor_seg(-27.0, -LEN)
	c.pit(-14.0, -27.0)
	c.walls()
	c.window(-36.0, 1.0)
	c.mattress(-10.0, -4.0, 4.0)
	c.threat(-14.0, "pit", 2.0, 13.0)
	c.bench(-40.0, -6.0, 1.0)
	c.step(-9.0, 0.0, "mattress")
	c.step(-40.0, 3.5, "jump")
	c.sign("COMPLIMENTARY BOUNCE", Vector3(-5.9, 3.2, -6.0), 90.0, 0.016, Color(1.0, 0.6, 0.8))
