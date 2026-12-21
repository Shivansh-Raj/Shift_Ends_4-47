class_name StoryAudio
extends Node
## The sound under a comic (doc 18): per-panel loops (a bed that carries across panels until a panel names new ones) and
## timed one-shots. Panel data:
##   "loops": ["pr_hvac_loop", ...]          the beds from this panel on ([] = silence: the "silence drop")
##   "audio": [{"id": "pr_type", "at": 0.4, "db": -10, "pitch": 1.0}, ...]
## Runs while the tree is paused. Ids go through SfxSynth (so "pr_" ids come from StorySfx and run ids work too).

var _loops := {}                     ## id -> AudioStreamPlayer
var _fired := {}
var _panel_id := ""
var _pool: Array[AudioStreamPlayer] = []
var played: Array[String] = []        ## (tests)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func panel(p: Dictionary) -> void:
	_panel_id = String(p.get("id", ""))
	_fired.clear()
	if p.has("loops"):
		var want: Array = p.loops
		for id: String in _loops.keys():
			if not want.has(id):
				var pl: AudioStreamPlayer = _loops[id]
				var tw := create_tween()
				tw.tween_property(pl, "volume_db", -60.0, 0.25)
				tw.tween_callback(pl.queue_free)
				_loops.erase(id)
		for e: Variant in want:
			var id2 := String(e)
			if not _loops.has(id2):
				var pl2 := AudioStreamPlayer.new()
				pl2.stream = SfxSynth.get_sfx(id2)
				pl2.volume_db = float(p.get("loop_db", {}).get(id2, -14.0))
				add_child(pl2)
				pl2.play()
				_loops[id2] = pl2


func tick(p: Dictionary, t: float) -> void:
	var cues: Array = p.get("audio", [])
	for k in cues.size():
		var c: Dictionary = cues[k]
		if t >= float(c.get("at", 0.0)) and not _fired.has(k):
			_fired[k] = true
			play(String(c.id), float(c.get("db", -8.0)), float(c.get("pitch", 1.0)))


func play(id: String, db := -8.0, pitch := 1.0) -> void:
	played.append(id)
	var pl: AudioStreamPlayer = null
	for q in _pool:
		if not q.playing:
			pl = q
			break
	if pl == null:
		if _pool.size() >= 8:
			return
		pl = AudioStreamPlayer.new()
		add_child(pl)
		_pool.append(pl)
	pl.stream = SfxSynth.get_sfx(id)
	pl.volume_db = db
	pl.pitch_scale = pitch
	pl.play()


func stop_all() -> void:
	for pl: AudioStreamPlayer in _loops.values():
		pl.stop()
	_loops.clear()
	for q in _pool:
		q.stop()


func loop_ids() -> Array:
	return _loops.keys()
