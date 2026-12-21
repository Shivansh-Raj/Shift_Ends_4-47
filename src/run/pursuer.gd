class_name Pursuer
extends Node
## THE USHER's brain: the GAP. Measured in seconds between you and him; it IS your health in Run Mode.
## Passive: he runs at 0.92 x max(your 5 s average speed, CRUISE_FLOOR). Hold ~10+ m/s and the Gap
## holds; sprint and it grows; stop and it collapses (~1.7 s per second).
## Events (hit/fall/kill/...) add or remove Gap directly (doc 6.3). Gap <= 0 = SEATED.

signal gap_changed(delta: float, reason: String)
signal phase_changed(phase: int)
signal seated
signal reach_broken

enum Phase { SHADOWING, CLOSING, REACHING, SEATED }

const MAX_GAP := 12.0
const START_GAP := 9.0
const USHER_SPEED_FACTOR := 1.0
const CRUISE_FLOOR := 12.5
const AVG_WINDOW := 5.0

## Gap deltas (seconds), from the design bible
const D_HIT_PER_DAMAGE := 0.1     ## 15 damage -> -1.5 s
const D_FALL := -2.5
const D_SLAM := -1.0
const D_CHAIN := 0.4
const D_KILL := 0.3
const D_NEAR_MISS := 0.2
const D_REWRITE := 1.0
const D_PARRY := 0.3
const D_BELL := 0.4
const D_WHISTLE := -1.5          ## the Whistle-Blower blows and the Usher's pace jumps
const D_WHISTLE_KILL := 0.5      ## killed before it could blow
const D_REACH_BREAK := 1.6       ## a dash or slide while his glove is on you knocks it away (pushes the Gap back above 1.5)
const REACH_COOLDOWN := 2.5
const REACH_AT := 1.5

var gap := START_GAP
var phase := Phase.SHADOWING
var active := false
var dev_pin := 0.0            ## DEV: >0 pins the Gap to this many seconds (F7), so the Usher presentation can be inspected
var player: PlayerController
var avg_speed := 12.0
var elapsed := 0.0
var min_gap := START_GAP
var last_reason := ""
var reach_cd := 0.0           ## > 0: the glove was just broken; it cannot grab again / be broken again yet
var hold_t := 0.0             ## variety-1: > 0 = you are still in his beam, "seated": he passes on, the Gap does not drain
var noticed_t := 0.0          ## variety-1: > 0 = his beam caught you moving; his glove reaches whatever the Gap
var _grip_cost := 0.0
var _speed_hist: Array[float] = []
var _hist_t := 0.0
var _chain := 0
var _chain_t := 0.0
var _prev_state := -1


func _ready() -> void:
	add_to_group("pursuer")


func begin(p: PlayerController) -> void:
	player = p
	gap = START_GAP
	min_gap = gap
	elapsed = 0.0
	avg_speed = 12.0
	_speed_hist.clear()
	_chain = 0
	phase = Phase.SHADOWING
	active = true
	last_reason = ""
	reach_cd = 0.0
	hold_t = 0.0
	noticed_t = 0.0
	if not player.damaged.is_connected(_on_damaged):
		player.damaged.connect(_on_damaged)
		player.dodged.connect(func() -> void: change(D_NEAR_MISS, "dodge"))
		player.combat.hit_landed.connect(_on_hit)
		player.combat.parried.connect(func() -> void:
			_chain_action("parry")
			change(D_PARRY, "parry"))
		player.jumped.connect(func(_k: String) -> void: _chain_action("jump"))
		player.dashed.connect(func() -> void:
			_chain_action("dash")
			try_break_reach())
		player.state_changed.connect(_on_state)


## 0 = no glove, 1 = fingers on your collar (Gap 1.5 -> 0). Hidden while the break cooldown runs.
func reach_amount() -> float:
	if active and noticed_t > 0.0 and reach_cd <= 0.0:
		return maxf(0.55, clampf(1.0 - gap / REACH_AT, 0.0, 1.0))
	if not active or reach_cd > 0.0 or gap >= REACH_AT:
		return 0.0
	return clampf(1.0 - gap / REACH_AT, 0.05, 1.0)


## variety-1 THE BEAM PASS: caught moving in his beam. Costs `cost` now; the glove reaches for `grip_s`: a dash or slide
## knocks it away (no Gap reward: being noticed is never worth it), otherwise it costs `grip_cost` more when it closes.
func notice(cost: float, grip_s: float, grip_cost: float) -> void:
	if not active:
		return
	change(cost, "beam")
	noticed_t = grip_s
	_grip_cost = grip_cost


## variety-1: you are standing still in his beam this frame
func beam_hold(dt: float) -> void:
	hold_t = maxf(hold_t, dt * 2.0)


## Dash or slide while REACHING: knocks the glove back. Returns true if it broke.
func try_break_reach() -> bool:
	if active and noticed_t > 0.0 and reach_cd <= 0.0 and gap >= REACH_AT:
		noticed_t = 0.0                            # the beam's grip: knocked away, no reward
		reach_cd = REACH_COOLDOWN
		reach_broken.emit()
		return true
	if not active or reach_cd > 0.0 or gap >= REACH_AT:
		return false
	reach_cd = REACH_COOLDOWN
	change(D_REACH_BREAK, "reach_break")
	reach_broken.emit()
	return true


func closeness() -> float:
	## 0 = far away (gap >= 9), 1 = on top of you (gap <= 0.5)
	return clampf(1.0 - (gap - 0.5) / 8.5, 0.0, 1.0)


func change(delta: float, reason: String) -> void:
	if not active:
		return
	gap = clampf(gap + delta, 0.0, MAX_GAP)
	min_gap = minf(min_gap, gap)
	last_reason = reason
	gap_changed.emit(delta, reason)
	_update_phase()


func _update_phase() -> void:
	var np := Phase.SHADOWING
	if gap <= 0.0:
		np = Phase.SEATED
	elif gap < 1.5:
		np = Phase.REACHING
	elif gap < 6.0:
		np = Phase.CLOSING
	if np != phase:
		phase = np
		phase_changed.emit(phase)
		if phase == Phase.SEATED:
			active = false
			seated.emit()


func _on_damaged(amount: float) -> void:
	change(-amount * D_HIT_PER_DAMAGE, "hit")


func _on_hit(_kind: String, _weak: bool, killed: bool) -> void:
	if killed:
		change(D_KILL, "kill")
		_chain_action("kill")


func _on_state(_old: int, new: int) -> void:
	match new:
		PlayerController.State.SLIDE:
			_chain_action("slide")
			try_break_reach()
		PlayerController.State.WALLRUN: _chain_action("wallrun")


## 3+ distinct actions with <= 2 s between them = a clean chain.
func _chain_action(_what: String) -> void:
	if not active:
		return
	_chain += 1
	_chain_t = 2.0
	if _chain >= 3:
		_chain = 0
		change(D_CHAIN, "chain")


func _physics_process(dt: float) -> void:
	if not active or player == null:
		return
	elapsed += dt
	reach_cd = maxf(0.0, reach_cd - dt)
	hold_t = maxf(0.0, hold_t - dt)
	if noticed_t > 0.0:
		noticed_t -= dt
		if noticed_t <= 0.0 and reach_cd <= 0.0:
			change(_grip_cost, "beam_grip")             # he had your sleeve
	if dev_pin > 0.0 and Game.dev:
		gap = dev_pin
		_update_phase()
		return
	if _chain_t > 0.0:
		_chain_t -= dt
		if _chain_t <= 0.0:
			_chain = 0
	var v := player.horizontal_speed()
	_hist_t += dt
	if _hist_t >= 0.1:
		_hist_t = 0.0
		_speed_hist.append(v)
		if _speed_hist.size() > int(AVG_WINDOW / 0.1):
			_speed_hist.pop_front()
		var s := 0.0
		for x in _speed_hist:
			s += x
		avg_speed = s / _speed_hist.size()
	var usher_v := USHER_SPEED_FACTOR * maxf(avg_speed, CRUISE_FLOOR)
	var rate := (v - usher_v) / maxf(v, 6.0)       # seconds of Gap per second
	rate = clampf(rate, -2.2, 0.35)
	if hold_t > 0.0:
		rate = maxf(rate, 0.0)                       # seated in his beam: he passes on
	if absf(rate) > 0.0:
		gap = clampf(gap + rate * dt, 0.0, MAX_GAP)
		min_gap = minf(min_gap, gap)
		_update_phase()
