class_name ReplayEngine
extends RefCounted
## R1: the Replay, lightweight (docs/office/horror_direction.md, condition 3). Never stated: your own night, repeated by
## something, a little later. The engine only REMEMBERS what you did and says WHEN a sighting may happen; the presentation
## (ReplayView, Printer, Elevator) decides where it can be seen without popping in.
##
## What is remembered (WorldState.replay, saved):
##   track   [[t, x, y, z, yaw, room], …] sparse breadcrumbs of where you walked (one every TRACK_STEP metres, capped)
##   prints  your own print jobs (doc, version, copies, job_ref, printer), the material for the printer imitation
##   rides   floors you rode the lift to
## Stages (beats content/beats/replay_*.json pick them; at most one sighting every 20 minutes, the director's group gap):
##   distant  a figure stands on a point of your own route from 15–120 minutes ago, facing the way you went, seen at range
##   desk     seated at YOUR desk, in your posture, typing; seen from across the floor
##   printer  a job in the printer's log, released by 0447 at a time you were somewhere else (your own last job, again)
##   lift     the lift's button for the floor you were about to choose is already lit
## Rules: never a chase; never close with its face visible; every sighting maps to something you actually did; the
## record is never work (an imitated print job is LOGGED, not printed, so it counts for nothing).
## Engine rule: no Node here.

const TRACK_STEP := 1.5            ## metres between breadcrumbs
const TRACK_CAP := 1500
const ECHO_MIN_AGE := 15 * 60      ## a sighting replays something at least this old (game seconds)
const ECHO_MAX_AGE := 120 * 60
const STAGES := ["distant", "desk", "printer", "lift"]
const STAGE_SECS := {"distant": 240, "desk": 360, "printer": 3000, "lift": 4500}   ## how long a sighting may wait to be seen (beat = game seconds, 5 per real second)

var ws: WorldState
var notes: Array = []              ## shared with Effects (Shift flushes them)
var printers: Callable             ## () -> Array of printer object ids (from Shift.places)
var trace_fn: Callable


func setup(state: WorldState, effect_notes: Array, log_fn: Callable) -> void:
	ws = state
	notes = effect_notes
	trace_fn = log_fn


static func fresh_state() -> Dictionary:
	return {"track": [], "prints": [], "rides": [], "active": {}, "log": [], "printer_echo": {}, "lift_echo": {}}


func st() -> Dictionary:
	if not ws.d.has("replay"):
		ws.d["replay"] = fresh_state()
	for k: String in fresh_state():
		if not ws.d.replay.has(k):
			ws.d.replay[k] = fresh_state()[k]
	return ws.d.replay


# ------------------------------------------------------------------------------------------------------------ remembering

## The presentation reports where the player is (every frame is fine: only a new breadcrumb every TRACK_STEP metres).
func note_position(pos: Vector3, yaw: float, room: String) -> void:
	var tr: Array = st().track
	if not tr.is_empty():
		var last: Array = tr.back()
		if Vector3(float(last[1]), float(last[2]), float(last[3])).distance_to(pos) < TRACK_STEP:
			return
	tr.append([ws.t(), snappedf(pos.x, 0.01), snappedf(pos.y, 0.01), snappedf(pos.z, 0.01), snappedf(yaw, 0.01), room])
	if tr.size() > TRACK_CAP:
		tr.pop_front()


func note_print(job: Dictionary) -> void:
	(st().prints as Array).append({"t": ws.t(), "doc": String(job.doc), "version": String(job.version), "copies": int(job.copies),
		"job_ref": String(job.job_ref), "printer": String(job.printer)})


func note_ride(lift: String, to_floor: int) -> void:
	(st().rides as Array).append({"t": ws.t(), "lift": lift, "floor": to_floor})


## Breadcrumbs old enough to be echoed now (oldest first). Not in the room the player is in.
func echo_points(now := -1) -> Array:
	var t := ws.t() if now < 0 else now
	var room := String(ws.d.player.room)
	return (st().track as Array).filter(func(p: Array) -> bool:
		return int(p[0]) <= t - ECHO_MIN_AGE and int(p[0]) >= t - ECHO_MAX_AGE and String(p[5]) != room)


# ------------------------------------------------------------------------------------------------------------ facts

## replay.echo_points (how many breadcrumbs could be echoed now) · replay.prints · replay.rides · replay.active ("" or a
## stage) · replay.seen_<stage> (times that stage was actually seen) · replay.away_s (seconds since the player was last
## in the room of their desk; 0 while there)
func fact(key: String, desk_room: String) -> Variant:
	match key:
		"echo_points":
			return echo_points().size()
		"prints":                                   # your own print jobs old enough to be imitated
			return (st().prints as Array).filter(func(p: Dictionary) -> bool: return int(p.t) <= ws.t() - ECHO_MIN_AGE).size()
		"rides":
			return (st().rides as Array).size()
		"active":
			return String((st().active as Dictionary).get("stage", ""))
		"away_s":
			if String(ws.d.player.room) == desk_room:
				return 0
			var tr: Array = st().track
			for i in range(tr.size() - 1, -1, -1):
				if String(tr[i][5]) == desk_room:
					return ws.t() - int(tr[i][0])
			return 0
	if key.begins_with("seen_"):
		return (st().log as Array).filter(func(e: Dictionary) -> bool: return e.stage == key.substr(5) and bool(e.seen)).size()
	return null


# ------------------------------------------------------------------------------------------------------------ sightings

## The `replay {stage}` effect. distant/desk wait for the presentation to place them; printer/lift are records now.
func start(stage: String, source: String) -> void:
	var s := st()
	var a := {"stage": stage, "t": ws.t(), "until": int(ws.d.beat) + int(STAGE_SECS.get(stage, 45)), "source": source}
	match stage:
		"printer":
			var own: Array = (s.prints as Array).filter(func(p: Dictionary) -> bool: return int(p.t) <= ws.t() - ECHO_MIN_AGE)
			if own.is_empty():
				return
			var src: Dictionary = own.back()
			# LOGGED, never printed: status "logged" is neither "printing" nor "done", so no task counts it
			var job := {"id": "job.%d" % (ws.d.print_jobs.size() + 1), "printer": String(src.printer), "output": "", "doc": String(src.doc),
				"version": String(src.version), "copies": int(src.copies), "job_ref": String(src.job_ref), "status": "logged", "by": "0447",
				"t_sent": ws.t(), "t_done": ws.t(), "content": {}}
			(ws.d.print_jobs as Array).append(job)
			s.printer_echo = {"printer": String(src.printer), "job": job.id, "t": ws.t(), "of": int(src.t)}
			a["ref"] = "your print at %s" % ShiftTime.format_12h(int(src.t))
		"lift":
			var rides: Array = s.rides
			if rides.is_empty():
				return
			var last: Dictionary = rides.back()
			s.lift_echo = {"lift": String(last.lift), "t": ws.t(), "armed": true}
			a["ref"] = "your ride at %s" % ShiftTime.format_12h(int(last.t))
	s.active = a
	notes.append({"kind": "cue", "cue": "replay", "stage": stage})
	trace_fn.call({"kind": "replay", "t": ws.t(), "stage": stage})


## The presentation says how a sighting ended: seen (the player looked at it) or not; `ref` = what of yours it replayed.
func report(stage: String, seen: bool, ref := "") -> void:
	var s := st()
	var a: Dictionary = s.active
	(s.log as Array).append({"t": ws.t(), "stage": stage, "seen": seen, "ref": ref if ref != "" else String(a.get("ref", ""))})
	if String(a.get("stage", "")) == stage:
		s.active = {}
	if stage == "lift":
		s.lift_echo = {}
	trace_fn.call({"kind": "replay_end", "t": ws.t(), "stage": stage, "seen": seen})


## A sighting nobody saw lapses by itself (so it never holds the night).
func expire() -> void:
	var a: Dictionary = st().active
	if a.is_empty():
		return
	if int(ws.d.beat) >= int(a.until):
		report(String(a.stage), false)
		notes.append({"kind": "cue", "cue": "replay_end", "stage": String(a.stage)})


static func check_effect(e: Dictionary, where: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not String(e.get("stage", "")) in STAGES:
		out.append("%s: replay stage must be one of %s" % [where, ", ".join(STAGES)])
	return out
