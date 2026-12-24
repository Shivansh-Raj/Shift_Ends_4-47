extends Node
## Screenshots the home screen (windowed run): godot --path . res://tools/menu_shot.tscn -- out=docs/home/home.png [t=4] [focus=story] [settings] [fragments]
var out := "docs/home/home.png"
var wait := 4.0
var focus := ""
var panel := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): out = a.substr(4)
		elif a.begins_with("t="): wait = float(a.substr(2))
		elif a.begins_with("focus="): focus = a.substr(6)
		elif a in ["settings", "fragments"]: panel = a
	var m := MainMenu.new()
	add_child(m)
	await get_tree().create_timer(1.6).timeout
	if focus != "":
		m._buttons[focus].grab_focus()
	if panel != "":
		m._buttons[panel].pressed.emit()
	await get_tree().create_timer(wait).timeout
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()
