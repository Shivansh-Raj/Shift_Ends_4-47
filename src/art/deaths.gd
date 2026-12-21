class_name Deaths
extends RefCounted
## Which death an enemy gets (gore-chaos section 2). Gameplay never reads this: it only picks what you SEE and HEAR.
## Classified from the killing hit (weapon, weak spot), the enemy's state (frozen, stunned/parried, launched) and, for
## blade kills while running, YOUR state: those are the running FINISHERS. A finisher never takes control and never
## slows anything: it is the same hit, drawn differently.
##
##   weapon deaths   sword (light combo), sword_heavy, headshot, bodyshot, parry (shockwave / reflected shot), blast, burn
##   world deaths    crush (shutter), fall (pit), slam (killed in the air: splats on the nearest surface), gravity (a flip
##                   drops it onto the other surface), shatter (frozen, by anything but a blade)
##   finishers       fin_slide  low sweep: the legs stay standing, the rest goes over your head
##                   fin_air    from above: split down the middle, halves fall apart
##                   fin_wall   from a wall-run: head driven along the wall, a long smear
##                   fin_back   from behind: through the back and out of the bib, slides off the blade
##                   fin_frozen a frozen body shatters around the blade; the head stays whole and rolls after you
##                   fin_parried a stunned one folds backward in half and is batted down the corridor as a ball
##                   fin_dash   dashed through: it comes apart in ribbons

const WEAPON := ["sword", "sword_heavy", "headshot", "bodyshot", "parry", "blast", "burn"]
const WORLD := ["crush", "fall", "slam", "gravity", "shatter"]
const FINISHERS := ["fin_slide", "fin_air", "fin_wall", "fin_back", "fin_frozen", "fin_parried", "fin_dash"]

## every death so far this session, for tests and the report: recipe -> count
static var counts := {}
static var last := ""


static func all() -> Array:
	return WEAPON + WORLD + FINISHERS


static func classify(e: Node, info: DamageInfo) -> String:
	var r := _classify(e, info)
	counts[r] = int(counts.get(r, 0)) + 1
	last = r
	return r


static func _classify(e: Node, info: DamageInfo) -> String:
	if info == null:
		return "sword"
	var k := info.kind
	if k in WORLD:
		return k
	var frozen: bool = float(e.get("frozen_t")) > 0.0 or e.get("_shatter_next") == true
	var blade := k == "melee" or k == "heavy"
	if blade and Game.run_mode:
		var f := finisher_for(e, frozen)
		if f != "":
			return f
	if frozen:
		return "shatter"
	match k:
		"blast": return "blast"
		"burn", "fire": return "burn"
		"shock", "reflect": return "parry"
		"gun": return "headshot" if info.weak else "bodyshot"
		"heavy": return "sword_heavy"
	if e.get("launched"):
		return "slam"
	return "sword"


## The running finisher for a blade kill, or "" (then it is a plain sword death).
static func finisher_for(e: Node, frozen: bool) -> String:
	var p := e.get_tree().get_first_node_in_group("player") as PlayerController
	if p == null:
		return ""
	if frozen:
		return "fin_frozen"
	if e is Rusher and (e as Rusher).st == Rusher.St.STUN:
		return "fin_parried"
	match p.state:
		PlayerController.State.WALLRUN: return "fin_wall"
		PlayerController.State.SLIDE: return "fin_slide"
		PlayerController.State.DASH: return "fin_dash"
		PlayerController.State.AIR:
			if (p.global_position - (e as Node3D).global_position).dot(p.up) > 0.5:
				return "fin_air"
	# from behind: it faces away from you (its +Z is where it looks)
	var n := e as Node3D
	var face := n.global_basis.z
	face = (face - p.up * face.dot(p.up)).normalized()
	var to_it := n.global_position - p.global_position
	to_it = (to_it - p.up * to_it.dot(p.up)).normalized()
	if e is Rusher and (e as Rusher).dormant == false and face.dot(to_it) > 0.6:
		return "fin_back"
	return ""
