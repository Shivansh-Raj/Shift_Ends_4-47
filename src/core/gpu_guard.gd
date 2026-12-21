class_name GpuGuard
extends RefCounted
## BLOCKERS #0 containment (rare MoltenVK GPU hang). Two layers:
##  1. a hang ends the process: the NEXT launch starts in the safe look (SpikeLook._guard, guard file).
##  2. WATCHDOG (this): a single frame over TRIP_MS outside loading is a near-hang the driver recovered from (seen once:
##     4.5 s, in 1,483 stress rebuilds). Drop to the safe look for the rest of the session before the next one is fatal.
## Plus: restarts rebuild the level with the Usher's shadowed spot OFF for RESTART_DARK_S (the hangs happen on rebuilds,
## and that light is the strongest suspect from the bisect).

const TRIP_MS := 1500.0
const RESTART_DARK_S := 1.0
const GRACE_S := 3.0                   ## no tripping this long after a (re)start: first-use compiles are allowed then

var tripped := false
var trips := 0
var worst_ms := 0.0
var _grace := GRACE_S


func restart() -> void:
	_grace = GRACE_S


## feed one frame (real time). Returns true on the frame it trips.
func feed(frame_ms: float, dt_s: float, loading: bool) -> bool:
	if loading:
		_grace = GRACE_S
		return false
	if _grace > 0.0:
		_grace -= minf(dt_s, 0.1)
		return false
	worst_ms = maxf(worst_ms, frame_ms)
	if frame_ms > TRIP_MS and not tripped:
		tripped = true
		trips += 1
		return true
	return false
