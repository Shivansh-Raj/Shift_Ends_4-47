class_name AudioDirector
extends Node
## H1: the AudioDirector (PLAN Phase 7 starts here). The building's BED: the hum of the tubes and the air, level by where you
## are and what is on. Everything it decides comes from WorldState, so a save keeps it and the director can be tested without
## sound:
##   * a room with its lights switched off does not hum (the tubes are off);
##   * the copy room is louder (the machines), the desk pod and the lobbies quieter;
##   * THE MISSING HUM: while WorldState.horror.hum is "missing" the bed drops to nothing, fast, and comes back slowly. The
##     player notices the SILENCE, not an event. (A beat of H1; later phases reuse it.)
## Levels move toward their target at a fixed rate (dB per second) so nothing ever jumps.

const BASE_DB := -27.0
const ROOM_DB := {"copy_room": -23.0, "archive": -29.0, "meeting_room": -31.0, "lobby": -30.0, "reception": -29.0, "break": -25.0}
const SILENT_DB := -70.0
const FALL_DB_S := 70.0                 ## the hum drops out quickly
const RISE_DB_S := 9.0                  ## and returns slowly

var player: AudioStreamPlayer
var level_db := SILENT_DB
var target_db := BASE_DB


## The bed level for a situation (pure; tests use it).
static func bed_db(room_tags: Array, lights_on: bool, hum: String) -> float:
	if hum == "missing":
		return SILENT_DB
	if not lights_on:
		return -44.0
	var db := BASE_DB
	for tag: String in ROOM_DB:
		if room_tags.has(tag):
			db = float(ROOM_DB[tag])
			break
	return db


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	player = AudioStreamPlayer.new()
	player.stream = SfxSynth.get_sfx("pr_tube_loop")
	player.volume_db = SILENT_DB
	add_child(player)
	player.play()


func situation_db() -> float:
	if not Shift.active:
		return SILENT_DB
	var rid := String(Shift.ws.d.player.room)
	var tags: Array = (Shift.places.get(rid, {}) as Dictionary).get("tags", [])
	var lights: bool = Shift.fact("%s.lights" % rid) != false
	return bed_db(tags, lights, String(Shift.ws.d.get("horror", {}).get("hum", "normal")))


func step(dt: float) -> void:
	target_db = situation_db()
	var rate := FALL_DB_S if target_db < level_db else RISE_DB_S
	level_db = move_toward(level_db, target_db, rate * dt)
	player.volume_db = level_db


func _process(dt: float) -> void:
	step(dt)
