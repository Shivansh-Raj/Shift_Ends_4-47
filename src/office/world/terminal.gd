@tool
class_name Terminal
extends Interactable
## The computer's screen as something you aim at (design_refinement 5.1). E: sit down if you are standing at this desk,
## then lean in and use it (focus). The Workstation UI itself lives in the DeskStation's SubViewport; OfficeHud shows the
## same texture enlarged while you are focused and forwards your mouse and keys to it.

var desk: DeskStation


func aim_size() -> Vector3:
	return Vector3(DeskStation.SCREEN_SIZE.x, DeskStation.SCREEN_SIZE.y, 0.08)


func prompt(ctx: Dictionary) -> Dictionary:
	var p: OfficePlayer = ctx.player
	if p.focused:
		return {}
	if p.seat == desk.seat:
		return {"primary": "Use the computer"}
	if p.seat == null:
		return {"primary": "Sit down and use the computer"}
	return {}


func primary(ctx: Dictionary) -> void:
	var p: OfficePlayer = ctx.player
	if p.seat == null and not p.sit_at(desk.seat):
		return
	if p.seat != desk.seat:
		return
	desk.wake_up()
	p.set_focus(true, desk.screen_center())
