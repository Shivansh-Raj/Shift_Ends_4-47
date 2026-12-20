class_name DamageInfo
extends RefCounted
## Everything a target needs to know about a hit. Targets implement
## `take_hit(info: DamageInfo) -> bool` (returns true if the hit killed it).

var amount := 10.0
var kind := "melee"            ## melee | heavy | gun | reflect | (later: freeze, fire, blast)
var source_pos := Vector3.ZERO
var direction := Vector3.FORWARD   ## horizontal-ish push direction
var knockback := 0.0
var launch := 0.0              ## upward launch speed (launcher)
var weak := false              ## hit a weak spot (damage already multiplied by the attacker)
var heavy := false
