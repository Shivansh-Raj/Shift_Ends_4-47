extends Node
## Headless movement tests. Run with tools/test.sh (uses --fixed-fps 120 so the
## sim is deterministic and fast). Drives the player through InputRouter's sim
## API - the same code path real input uses.

var game: Node
var router: Node
var arena: TestArena
var player: PlayerController
var results: Array[String] = []
var failed := 0
var _events: Array[String] = []


func _ready() -> void:
	game = get_node("/root/Game")
	router = get_node("/root/InputRouter")
	game.is_test = true
	router.sim = true
	arena = load("res://scenes/levels/test_arena.tscn").instantiate()
	add_child(arena)
	run.call_deferred()


func step(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func until(cond: Callable, max_ticks: int) -> int:
	for i in max_ticks:
		if cond.call():
			return i
		await get_tree().physics_frame
	return -1


func check(name: String, ok: bool, detail := "") -> void:
	if not ok:
		failed += 1
	results.append("%s  %s  %s" % ["PASS" if ok else "FAIL", name, detail])
	print(results[-1])


func place(pos: Vector3, yaw := 0.0) -> void:
	router.sim_reset()
	game.reset_gravity()
	player.teleport(pos, yaw)
	player.respawn_xform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), pos)
	_events.clear()
	await step(40)  # settle onto the floor


func run() -> void:
	player = arena.player
	player.jumped.connect(func(k: String) -> void: _events.append("jump:" + k))
	player.landed.connect(func(_i: float) -> void: _events.append("land"))
	player.dashed.connect(func() -> void: _events.append("dash"))
	await step(10)

	await t_ground_speed()
	await t_jump_height()
	await t_double_jump()
	await t_coyote()
	await t_buffer()
	await t_slide()
	await t_slide_tunnel()
	await t_dash()
	await t_wallrun()
	await t_gravity_flip()

	print("\n=== MOVEMENT TESTS ===")
	for r in results:
		print(r)
	print("%d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func t_ground_speed() -> void:
	await place(Vector3(0, 0.05, 8))
	router.sim_hold("move_forward", true)
	await step(90)
	var sprint := player.horizontal_speed()
	check("auto-sprint reaches sprint speed", absf(sprint - player.cfg.sprint_speed) < 0.5, "%.2f" % sprint)
	router.sim_hold("sprint", true)  # shift = walk when auto_sprint
	await step(140)
	var walk := player.horizontal_speed()
	check("shift slows to walk speed", absf(walk - player.cfg.walk_speed) < 0.5, "%.2f" % walk)
	router.sim_reset()
	await step(60)
	check("stops when input released", player.horizontal_speed() < 0.2, "%.2f" % player.horizontal_speed())


func t_jump_height() -> void:
	await place(Vector3(0, 0.05, 8))
	var y0 := player.global_position.y
	router.sim_press("jump")
	var maxy := y0
	for i in 120:
		await get_tree().physics_frame
		maxy = maxf(maxy, player.global_position.y)
	var h := maxy - y0
	var expected := player.cfg.jump_velocity * player.cfg.jump_velocity / (2.0 * player.cfg.gravity)
	check("full jump height", absf(h - expected) < 0.25, "%.2f m (expected %.2f)" % [h, expected])


func t_double_jump() -> void:
	await place(Vector3(0, 0.05, 8))
	var y0 := player.global_position.y
	router.sim_press("jump")
	await step(24)   # near apex
	router.sim_press("jump")
	var maxy := y0
	for i in 150:
		await get_tree().physics_frame
		maxy = maxf(maxy, player.global_position.y)
	check("double jump goes higher", maxy - y0 > 2.5, "%.2f m" % (maxy - y0))
	check("only one air jump", _events.count("jump:double") == 1, str(_events))
	await place(Vector3(0, 0.05, 8))
	router.sim_press("jump")
	await step(20)
	router.sim_press("jump")
	await step(10)
	router.sim_press("jump")
	await step(10)
	check("third jump press ignored", _events.count("jump:double") == 1, str(_events))


func t_coyote() -> void:
	# platform P1: x 6..10, z -2..-6, top y=1.0. walk off its +X edge.
	await place(Vector3(8, 1.05, -4), -90.0)
	router.sim_hold("move_forward", true)
	var n := await until(func() -> bool: return player.state == PlayerController.State.AIR, 200)
	check("walked off ledge", n >= 0)
	await step(int(0.07 * 120))   # inside coyote window
	_events.clear()
	router.sim_press("jump")
	await step(6)
	check("coyote jump inside window is a ground jump", _events.has("jump:jump"), str(_events))

	await place(Vector3(18, 3.25, -14), 90.0)
	router.sim_hold("move_forward", true)
	await until(func() -> bool: return player.state == PlayerController.State.AIR, 200)
	await step(int(0.22 * 120))   # outside coyote window
	_events.clear()
	router.sim_press("jump")
	await step(6)
	check("late press is NOT a ground jump", not _events.has("jump:jump"), str(_events))


func t_buffer() -> void:
	await place(Vector3(0, 0.9, 8))
	_events.clear()
	# fall; press jump when still ~0.4m up (before landing)
	await until(func() -> bool: return player.global_position.y < 0.45 and player.velocity.y < 0.0, 200)
	router.sim_press("jump")
	await step(30)
	check("buffered jump fires on landing as ground jump", _events.has("jump:jump") and not _events.has("jump:double"), str(_events))


func t_slide() -> void:
	await place(Vector3(0, 0.05, 8))
	router.sim_hold("move_forward", true)
	await step(80)
	router.sim_press("slide")
	await step(4)
	check("slide starts", player.state == PlayerController.State.SLIDE)
	var s0 := player.horizontal_speed()
	check("slide boosts speed", s0 > player.cfg.sprint_speed + 1.5, "%.2f" % s0)
	check("collider shrinks in slide", player._shape.height < 1.0, "%.2f" % player._shape.height)
	var n := await until(func() -> bool: return player.state != PlayerController.State.SLIDE, 400)
	check("slide ends on its own", n >= 0, "%.2fs" % (n / 120.0))
	await step(30)
	check("stands up after slide", absf(player._shape.height - PlayerController.STAND_HEIGHT) < 0.01)
	# slide-jump keeps momentum
	await place(Vector3(0, 0.05, 8))
	router.sim_hold("move_forward", true)
	await step(80)
	router.sim_press("slide")
	await step(10)
	router.sim_press("jump")
	await step(15)
	check("slide-jump carries momentum", player.horizontal_speed() > player.cfg.sprint_speed, "%.2f" % player.horizontal_speed())


func t_slide_tunnel() -> void:
	await place(Vector3(0, 0.05, -86), 0.0)
	var respawns := [0]
	player.respawned.connect(func() -> void: respawns[0] += 1)
	router.sim_hold("move_forward", true)
	await step(30)
	# press slide at the bottom of the ramp and hold through the tunnel (z -103..-117)
	await until(func() -> bool: return player.global_position.z < -100.0, 600)
	router.sim_press("slide")
	var n := await until(func() -> bool: return player.global_position.z < -124.0, 1500)
	check("passes the low tunnel by sliding", n >= 0 and respawns[0] == 0, "z=%.1f respawns=%d" % [player.global_position.z, respawns[0]])


func t_dash() -> void:
	await place(Vector3(0, 0.05, 8))
	router.sim_hold("move_forward", true)
	await step(60)
	var z0 := player.global_position.z
	router.sim_press("dash")
	await step(int(0.3 * 120))
	var dist := z0 - player.global_position.z
	check("dash covers distance", dist > 5.0, "%.2f m in 0.3s" % dist)
	check("dash used a charge", player.dash_charges_float() < 1.5, "%.2f" % player.dash_charges_float())
	router.sim_press("dash")
	await step(int(0.3 * 120))
	_events.clear()
	router.sim_press("dash")
	await step(int(0.2 * 120))
	check("no dash with 0 charges", not _events.has("dash"), "%.2f charges" % player.dash_charges_float())
	await step(int(player.cfg.dash_recharge * 120) + 20)
	router.sim_press("dash")
	await step(10)
	check("dash recharges", _events.has("dash"))


func t_wallrun() -> void:
	await place(Vector3(0, 0.05, -129), 0.0)
	router.sim_hold("move_forward", true)
	await step(25)
	router.sim_press("jump")
	router.sim_hold("move_left", true)
	var n := await until(func() -> bool: return player.state == PlayerController.State.WALLRUN, 200)
	check("wall-run starts at violet wall", n >= 0, "state=%s x=%.1f z=%.1f" % [PlayerController.State.keys()[player.state], player.global_position.x, player.global_position.z])
	if n < 0:
		return
	var z_start := player.global_position.z
	var y_start := player.global_position.y
	await step(60)
	check("wall-run holds height", player.state == PlayerController.State.WALLRUN and absf(player.global_position.y - y_start) < 1.2, "dy=%.2f" % (player.global_position.y - y_start))
	check("wall-run travels along wall", z_start - player.global_position.z > 4.0, "%.1f m" % (z_start - player.global_position.z))
	router.sim_hold("move_left", false)
	_events.clear()
	router.sim_press("jump")
	await step(12)
	check("wall-jump fires", _events.has("jump:wall"), str(_events))
	check("wall-jump pushes away from wall", player.velocity.x > 4.0, "vx=%.1f" % player.velocity.x)
	# then catch the opposite wall (zig-zag)
	router.sim_hold("move_right", true)
	var m := await until(func() -> bool: return player.state == PlayerController.State.WALLRUN, 120)
	check("zig-zag: catches opposite wall", m >= 0, "x=%.1f" % player.global_position.x)


func t_gravity_flip() -> void:
	await place(Vector3(0, 6, -20))
	game.set_gravity_dir(Vector3.UP)
	await step(240)
	var ceiling_ok := player.is_on_floor() and player.up.dot(Vector3.DOWN) > 0.98
	check("gravity flip: lands on ceiling", ceiling_ok, "y=%.2f up=%s floor=%s" % [player.global_position.y, str(player.up.snapped(Vector3.ONE * 0.01)), str(player.is_on_floor())])
	router.sim_hold("move_forward", true)
	var p0 := player.global_position
	await step(90)
	var moved := player.global_position.distance_to(p0)
	check("gravity flip: can run on ceiling", moved > 8.0 and player.horizontal_speed() > 10.0, "moved %.1f speed %.1f" % [moved, player.horizontal_speed()])
	router.sim_press("jump")
	await step(20)
	check("gravity flip: jump goes 'up' (toward floor)", (player.global_position.y) < 16.0 - 0.8, "y=%.2f" % player.global_position.y)
	router.sim_reset()
	game.set_gravity_dir(Vector3.LEFT)
	await step(240)
	check("gravity to side wall: stands on wall", player.is_on_floor() and player.up.dot(Vector3.RIGHT) > 0.98, "x=%.2f up=%s" % [player.global_position.x, str(player.up.snapped(Vector3.ONE * 0.01))])
	game.reset_gravity()
	await step(240)
	check("gravity restored: back on floor", player.is_on_floor() and player.up.dot(Vector3.UP) > 0.98, "y=%.2f" % player.global_position.y)
