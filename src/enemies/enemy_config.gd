class_name EnemyConfig
extends Resource
## Enemy tuning (config/enemies.tres, F2 in game).

@export_group("Rusher")
@export_range(10.0, 300.0, 1.0) var rusher_hp := 60.0
@export_range(3.0, 20.0, 0.1) var rusher_speed := 9.5
@export_range(1.5, 8.0, 0.1) var rusher_attack_range := 3.6
@export_range(0.2, 1.5, 0.01) var rusher_telegraph := 0.55      ## the readable wind-up: parry/dash/shoot window
@export_range(10.0, 40.0, 0.5) var rusher_lunge_speed := 22.0
@export_range(0.1, 0.6, 0.01) var rusher_lunge_time := 0.28
@export_range(1.0, 50.0, 1.0) var rusher_damage := 15.0
@export_range(0.2, 2.0, 0.05) var rusher_recover := 0.8         ## exposed after a lunge
@export_range(1.0, 3.0, 0.05) var rusher_exposed_mult := 1.75   ## WEAKNESS: damage multiplier while exposed
@export_range(0.5, 4.0, 0.1) var rusher_stun := 1.8             ## after being parried
@export_range(1.0, 3.0, 0.05) var rusher_stun_mult := 2.0
@export_range(0.0, 0.6, 0.01) var rusher_flinch := 0.22
@export_range(1, 6, 1) var max_attackers := 2                   ## simultaneous telegraph/lunge slots (fairness)
@export_range(3.0, 12.0, 0.5) var circle_distance := 6.0

@export_group("Echo")
@export_range(20.0, 300.0, 1.0) var echo_hp := 90.0
@export_range(0.0, 1.0, 0.05) var echo_resist := 0.25           ## damage multiplier vs the category it is countering
@export_range(1.0, 6.0, 0.1) var echo_fire_interval := 2.6
@export_range(0.3, 1.5, 0.05) var echo_telegraph := 0.7
@export_range(2.0, 12.0, 0.1) var echo_speed := 5.0
@export_range(5.0, 20.0, 0.5) var echo_keep_distance := 11.0
@export_range(1.0, 40.0, 1.0) var echo_damage := 12.0
@export_range(5.0, 30.0, 0.5) var echo_orb_speed := 16.0
