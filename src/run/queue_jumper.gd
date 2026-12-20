class_name QueueJumper
extends Rusher
## Waiting Room ambusher (a Rusher tuned for a runner). Waits behind the chair rows, then bursts
## out across your lane. Tell: numbered bib flashes red + NOW SERVING ding (the telegraph), then it
## lunges AHEAD of where you are running. Parry it, dash it, slide it, or just outrun it.

func _ready() -> void:
	dormant = true
	speed_mult = 1.75
	range_mult = 1.8
	tele_mult = 0.8
	lead = 0.22
	body_color = Color(0.7, 0.28, 0.12)
	super._ready()
