class_name Clock
extends RefCounted
## The game clock (docs/office/PLAN.md 2.7, design_refinement A2). Works directly on WorldState (t, beat, stalled), so it has
## nothing of its own to save except the sub-second remainder.
##   continuous   real time feeds it: game_per_real game seconds per real second (60 / real_seconds_per_game_minute)
##   discrete     time_skip() for long actions (print jobs, breaks, being seated)
##   stall        at stall_at (04:44) `t` freezes: the office clocks stop and deadlines can no longer be met, while `beat`
##                keeps running so the final stage can still be scheduled (on: "beat")
## Integer game seconds only: deterministic under any frame rate (the remainder carries over).

var ws: WorldState
var game_per_real := 5.0       ## 12 real s per game minute -> 5 game s per real s
var stall_at := -1             ## game seconds; -1 = never
var paused := false
var _remainder := 0.0


func setup(state: WorldState, real_seconds_per_game_minute: float, stall_t: int) -> void:
	ws = state
	game_per_real = 60.0 / maxf(real_seconds_per_game_minute, 0.001)
	stall_at = stall_t
	_remainder = 0.0
	_check_stall()


## Real seconds -> how many WHOLE game seconds are due (0 while paused); the fraction carries over. It does not advance:
## Shift advances in steps that stop at every scheduled moment, so each event sees its own time.
## `scale` = the relaxed-clock option (0.5).
func take_real(dt: float, scale := 1.0) -> int:
	if paused:
		return 0
	_remainder += dt * game_per_real * scale
	var whole := int(floorf(_remainder))
	_remainder -= whole
	return whole


func advance_game(seconds: int) -> void:
	if seconds <= 0:
		return
	ws.d.beat = int(ws.d.beat) + seconds
	if bool(ws.d.stalled):
		return
	var nt := int(ws.d.t) + seconds
	if stall_at >= 0 and nt >= stall_at:
		nt = stall_at
	ws.d.t = nt
	_check_stall()


## A discrete jump (being seated: +15 min). It is still bounded by the stall.
func time_skip(seconds: int) -> void:
	advance_game(seconds)


func _check_stall() -> void:
	if stall_at >= 0 and int(ws.d.t) >= stall_at:
		ws.d.stalled = true
