class_name CoffeeMachine
extends Interactable
## H5: the Kitchenette's coffee machine. E makes a coffee: about six seconds of pouring (you wait, facing the machine),
## then the brew CLICKS and it is done (the make_coffee action). Ordinary, on purpose: it is where the Coat Pile happens.

var _brewing := 0.0
var _player: OfficePlayer


func aim_size() -> Vector3:
	return Vector3(0.8, 0.5, 0.3)


func prompt(_ctx: Dictionary) -> Dictionary:
	if _brewing > 0.0:
		return {"info": "Pouring…"}
	return {"primary": "Make a coffee"}


func primary(ctx: Dictionary) -> void:
	if _brewing > 0.0:
		return
	_player = ctx.get("player", null)
	if _player:
		_player.hands.reach(global_position, "press")
	Juice.play("pr_vend", -12.0, 1.0)
	_brewing = 6.0


func _process(dt: float) -> void:
	if _brewing <= 0.0:
		return
	_brewing -= dt
	if _brewing <= 0.0:
		_brewing = 0.0
		Juice.play("pr_coin", -10.0, 0.6)            # the click
		Shift.perform({"verb": "make_coffee", "args": {}})


func brewing() -> bool:
	return _brewing > 0.0
