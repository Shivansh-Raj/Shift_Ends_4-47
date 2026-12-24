extends Node
## Drives the REAL launch: main.tscn -> home screen -> a choice -> the game. godot --path . res://tools/menu_flow.tscn -- intent=endless|story|training|gym [out=x.png]
var intent := "endless"
var out := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("intent="): intent = a.substr(7)
		elif a.begins_with("out="): out = a.substr(4)
	Game.content_notice_seen = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var t := 0.0
	while not main.has_node("MainMenu") and t < 20.0:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	print("FLOW menu up after %.1f s" % t)
	await get_tree().create_timer(1.5).timeout
	(main.get_node("MainMenu")._buttons[intent] as Button).pressed.emit()
	t = 0.0
	while not main.ready_to_play and t < 90.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	print("FLOW intent=%s ready=%s after %.1f s; run_mode=%s level=%s cutscene=%s mouse=%d tutorial=%s" % [Game.start_intent, main.ready_to_play, t, Game.run_mode,
		main.view.level.get_class() if main.view and main.view.level else "none", Game.cutscene, Input.mouse_mode,
		str(main.view.level.tutorial.active) if main.view and main.view.level is RunLevel else "-"])
	if intent == "story":
		await get_tree().create_timer(2.0).timeout
		var sm := main.get_node_or_null("StoryMusic") as StoryMusic
		print("FLOW story music playing: ", sm != null and sm.player.playing, " db=", sm.player.volume_db if sm else 0.0)
		for n in _players(get_tree().root):
			print("FLOW playing: ", n.get_path(), " db=", n.volume_db, " paused=", n.stream_paused)
		print("FLOW prologue sequence present: ", main.get_children().any(func(c: Node) -> bool: return c is PanelSequence))
	await get_tree().create_timer(2.5).timeout
	if out != "":
		get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()


func _players(n: Node) -> Array:
	var r := []
	if (n is AudioStreamPlayer or n is AudioStreamPlayer3D) and n.playing and not n.stream_paused:
		r.append(n)
	for c in n.get_children():
		r.append_array(_players(c))
	return r
