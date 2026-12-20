class_name DialSystem
extends Node
## THE DIAL (M3): owns the current reality state of the run (only gravity in M3) and performs rewrites.
## Composition, not inheritance: `Rules` is an autoload, so the Dial USES it (Rules.activate / clear) and adds what
## Run Mode needs: the Gap reward, the telemetry/juice event and a guarantee that a rewrite is safe.
##   flipped == false : normal gravity     flipped == true : "INVERSION" (you run on the ceiling)

signal rewritten(flipped: bool)

var level: RunLevel
var flipped := false
var rewrites := 0


func reset() -> void:
	flipped = false
	Rules.clear()
	Game.reset_gravity()


func rewrite(source: String = "glyph") -> void:
	flipped = not flipped
	rewrites += 1
	if flipped:
		Rules.activate("inversion")          # sets gravity UP; the Companions chip shows RULE: INVERSION + the banner
	else:
		Rules.clear()                        # gravity back DOWN
	if level:
		level.pursuer.change(Pursuer.D_REWRITE, "rewrite")
		level.telemetry.juice("rewrite")
	Juice.play("rule_inversion", -4.0, 1.0 if flipped else 1.35)
	Juice.flash(Color("7affd9") if flipped else Color(1.0, 0.92, 0.65), 0.18)    # inside the juice-budget caps
	Juice.pulse(0.25, 0.01)
	rewritten.emit(flipped)
	if OS.get_environment("RUN_TRACE") != "":
		print("   REWRITE (%s) -> flipped=%s" % [source, flipped])
