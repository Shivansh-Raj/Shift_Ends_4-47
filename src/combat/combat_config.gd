class_name CombatConfig
extends Resource
## Melee / gun / parry tuning (config/combat.tres or F2 in game). Seconds, metres.

@export_group("Melee combo (3 hits)")
@export_range(1.0, 100.0, 1.0) var dmg_1 := 14.0
@export_range(1.0, 100.0, 1.0) var dmg_2 := 14.0
@export_range(1.0, 100.0, 1.0) var dmg_3 := 26.0
@export_range(0.0, 0.3, 0.005) var windup_1 := 0.05
@export_range(0.0, 0.3, 0.005) var windup_2 := 0.05
@export_range(0.0, 0.3, 0.005) var windup_3 := 0.09
@export_range(0.03, 0.3, 0.005) var active_1 := 0.09
@export_range(0.03, 0.3, 0.005) var active_2 := 0.09
@export_range(0.03, 0.3, 0.005) var active_3 := 0.12
@export_range(0.05, 0.6, 0.005) var recover_1 := 0.17
@export_range(0.05, 0.6, 0.005) var recover_2 := 0.17
@export_range(0.05, 0.8, 0.005) var recover_3 := 0.30
@export_range(0.0, 12.0, 0.1) var lunge_1 := 3.5
@export_range(0.0, 12.0, 0.1) var lunge_2 := 3.5
@export_range(0.0, 12.0, 0.1) var lunge_3 := 6.5
@export_range(0.0, 15.0, 0.1) var knock_1 := 3.0
@export_range(0.0, 15.0, 0.1) var knock_2 := 3.0
@export_range(0.0, 15.0, 0.1) var knock_3 := 9.0
@export_range(0.0, 0.25, 0.005) var hitstop_1 := 0.03
@export_range(0.0, 0.25, 0.005) var hitstop_2 := 0.03
@export_range(0.0, 0.25, 0.005) var hitstop_3 := 0.07
@export_range(0.0, 1.0, 0.05) var cancel_fraction := 0.5   ## fraction of recovery after which the next swing may start
@export_range(0.0, 1.0, 0.01) var combo_window := 0.35     ## time after a swing ends during which the combo continues
@export_range(0.0, 0.5, 0.01) var attack_buffer := 0.22
@export_range(1.0, 6.0, 0.1) var reach := 2.7
@export_range(0.3, 2.0, 0.05) var radius := 1.15
@export_range(-0.5, 1.0, 0.05) var cone_dot := 0.2         ## target must be within this dot of the look direction

@export_group("Launcher (hold attack)")
@export_range(0.15, 1.0, 0.01) var heavy_hold_time := 0.38
@export_range(10.0, 100.0, 1.0) var heavy_damage := 30.0
@export_range(0.0, 0.4, 0.005) var heavy_windup := 0.12
@export_range(0.03, 0.3, 0.005) var heavy_active := 0.13
@export_range(0.05, 0.8, 0.005) var heavy_recover := 0.36
@export_range(0.0, 30.0, 0.5) var heavy_launch := 15.0
@export_range(0.0, 15.0, 0.5) var heavy_player_hop := 6.0   ## lift the player when the launcher connects (air-combo setup)
@export_range(0.0, 0.3, 0.005) var heavy_hitstop := 0.09
@export_range(0.5, 4.0, 0.1) var heavy_reach_mult := 1.15

@export_group("Revolver")
@export_range(5.0, 100.0, 1.0) var gun_damage := 22.0
@export_range(1.0, 4.0, 0.1) var weak_mult := 2.0
@export_range(0.08, 1.0, 0.01) var gun_cooldown := 0.30
@export_range(0.0, 0.4, 0.01) var gun_buffer := 0.26   ## long enough to ride out a swing's windup+active lock
@export_range(1.0, 2.0, 0.05) var weave_mult := 1.35       ## gun damage right after a melee hit
@export_range(0.0, 2.0, 0.05) var weave_window := 0.8
@export_range(0.0, 0.1, 0.002) var gun_hitstop := 0.012
@export_range(0.0, 4.0, 0.1) var gun_kick_deg := 1.4
@export_range(20.0, 200.0, 5.0) var gun_range := 120.0
@export_range(0.0, 30.0, 0.5) var run_assist_cone := 11.0      ## Run Mode: degrees around the crosshair the gun snaps within
@export_range(1.0, 2.5, 0.05) var run_reach_mult := 1.35       ## Run Mode: sword reach (strikes pass through at speed)
@export_range(-0.5, 1.0, 0.05) var run_cone_dot := -0.1        ## Run Mode: sword cone is much wider

@export_group("Parry")
@export_range(0.05, 0.4, 0.005) var parry_window := 0.16    ## generous on purpose
@export_range(0.05, 0.8, 0.005) var parry_recover := 0.28   ## whiff penalty
@export_range(1.0, 8.0, 0.1) var parry_radius := 3.6
@export_range(1.0, 3.0, 0.05) var reflect_speed_mult := 1.7
@export_range(10.0, 200.0, 1.0) var reflect_damage := 60.0
@export_range(1.0, 2.5, 0.05) var riposte_mult := 1.5
@export_range(0.0, 2.0, 0.05) var riposte_window := 0.7
@export_range(0.0, 0.3, 0.005) var parry_hitstop := 0.08


func per_hit(prop: String, i: int) -> float:
	return float(get("%s_%d" % [prop, i + 1]))


@export_group("Powers")
@export_range(10.0, 120.0, 1.0) var power_range := 60.0
@export_range(0.0, 0.2, 0.005) var power_assist := 0.06      ## aim-assist cone (radians-ish) so bolts are forgiving
@export_range(0.2, 0.6, 0.01) var power_buffer := 0.26
@export_range(0.5, 10.0, 0.1) var freeze_cooldown := 2.5
@export_range(1.0, 10.0, 0.1) var freeze_time := 5.0
@export_range(0.0, 8.0, 0.1) var freeze_radius := 3.0         ## nearby enemies freeze too: set up the combo
@export_range(0.5, 10.0, 0.1) var ignite_cooldown := 1.5
@export_range(1.0, 10.0, 0.1) var burn_time := 4.0
@export_range(0.0, 40.0, 0.5) var burn_dps := 9.0
@export_range(1.0, 12.0, 0.1) var detonate_radius := 5.5
@export_range(10.0, 300.0, 1.0) var detonate_damage := 80.0   ## centre; falls off to 40% at the edge
@export_range(0.0, 20.0, 0.5) var detonate_launch := 9.0
@export_range(0.0, 20.0, 0.5) var detonate_knockback := 7.0
@export_range(1.0, 2.0, 0.05) var frozen_damage_mult := 1.25  ## frozen targets are brittle
@export_range(0.0, 0.3, 0.01) var detonate_hitstop := 0.09
