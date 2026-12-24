extends Node
## Central input: defines the action map in code, timestamps presses for input
## buffering, accumulates mouse-look, and offers a "sim" mode so headless tests
## can drive the player with exactly the same code path as real input.

const BINDINGS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"sprint": [KEY_SHIFT],
	"slide": [KEY_C, KEY_CTRL],
	"dash": [KEY_F, KEY_ALT],
	"parry": [KEY_V],
	"vote_a": [KEY_1],
	"vote_b": [KEY_2],
	"debug_rule": [KEY_F3],
	"debug_vote": [KEY_F4],
	"freeze": [KEY_Q],
	"ignite": [KEY_E],
	"debug_toggle": [KEY_F1],
	"debug_gap": [KEY_F6],
	"debug_assist": [KEY_F8],
	"debug_pin": [KEY_F7],
	"mode_toggle": [KEY_F9],
	"debug_chunk": [KEY_F10],
	"comfort_roll": [KEY_F11],
	"art_grade": [KEY_F5],
	"art_brutality": [KEY_B],
	"art_face": [KEY_N],
	"art_perf": [KEY_P],
	"restart_run": [KEY_R],
	"tuning_toggle": [KEY_F2],
	"debug_gravity": [KEY_G],
	"debug_respawn": [KEY_R],
	"debug_spawn": [KEY_T],
	"debug_spawn_echo": [KEY_Y],
	# --- THE SHIFT (office game, docs/office/conventions.md). These share keys with runner actions on purpose: the two
	# games never run at the same time, and the runner's global debug handlers in Main only exist while its HUD does.
	"interact": [KEY_E],        ## primary use; HOLD it to inspect
	"secondary": [KEY_R],       ## the secondary verb (read a label, swap...)
	"phone": [KEY_TAB],
	"put_away": [KEY_G],
	"hurry": [KEY_SHIFT],
	"dev_console": [KEY_QUOTELEFT],   ## ` (dev builds only)
}

var look_sensitivity := 0.0035  ## radians per pixel at sensitivity 1.0 (scaled by Game.mouse_sens)

const MOUSE_BINDINGS := {
	"attack": MOUSE_BUTTON_LEFT,
	"shoot": MOUSE_BUTTON_RIGHT,
	"count_up": MOUSE_BUTTON_WHEEL_UP,      ## THE SHIFT: how many copies to place
	"count_down": MOUSE_BUTTON_WHEEL_DOWN,
}

var sim := false  ## when true, real keyboard/mouse are ignored (tests)
var _sim_held := {}
var _press_frame := {}  ## action -> physics frame of last unconsumed press
var _look := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action: String in BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key: int in BINDINGS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key as Key
			InputMap.action_add_event(action, ev)
	for action: String in MOUSE_BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BINDINGS[action] as MouseButton
		InputMap.action_add_event(action, mb)


func _input(event: InputEvent) -> void:
	if sim:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look += (event as InputEventMouseMotion).relative
		return
	for action: String in BINDINGS:
		if event.is_action_pressed(action, false, true):
			_press_frame[action] = Engine.get_physics_frames()
	# mouse buttons only count while the mouse is captured (the capture click must not swing the sword)
	if event is InputEventMouseButton and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		for action: String in MOUSE_BINDINGS:
			if event.is_action_pressed(action, false, true):
				_press_frame[action] = Engine.get_physics_frames()


# --- queries ---------------------------------------------------------------

func held(action: String) -> bool:
	if sim:
		return _sim_held.get(action, false)
	return Input.is_action_pressed(action)


## True if `action` was pressed within the last `window` seconds and not yet
## consumed. This is the input buffer.
func buffered(action: String, window: float) -> bool:
	if not _press_frame.has(action):
		return false
	var age := float(Engine.get_physics_frames() - int(_press_frame[action])) / Engine.physics_ticks_per_second
	return age <= window


func consume(action: String) -> void:
	_press_frame.erase(action)


func axis(neg: String, pos: String) -> float:
	return (1.0 if held(pos) else 0.0) - (1.0 if held(neg) else 0.0)


## Mouse movement accumulated since last call, in pixels.
func take_look() -> Vector2:
	var l := _look
	_look = Vector2.ZERO
	return l


# --- simulation (tests) -----------------------------------------------------

func sim_hold(action: String, down: bool) -> void:
	_sim_held[action] = down


func sim_press(action: String) -> void:
	_press_frame[action] = Engine.get_physics_frames()
	_sim_held[action] = true


func sim_release(action: String) -> void:
	_sim_held[action] = false


func sim_look(pixels: Vector2) -> void:
	_look += pixels


func sim_reset() -> void:
	_sim_held.clear()
	_press_frame.clear()
	_look = Vector2.ZERO
