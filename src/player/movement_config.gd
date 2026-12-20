class_name MovementConfig
extends Resource
## All movement tuning lives here. Edit config/movement.tres in the Godot
## inspector, or press F2 in-game for live sliders. Units: metres, seconds.

@export_group("Ground")
@export var auto_sprint := true  ## true: you sprint by default and Shift slows you to a walk
@export_range(2.0, 15.0, 0.1) var walk_speed := 7.5
@export_range(4.0, 20.0, 0.1) var sprint_speed := 12.0
@export_range(10.0, 200.0, 1.0) var ground_accel := 90.0
@export_range(1.0, 30.0, 0.1) var ground_friction := 11.0

@export_group("Jump & Air")
@export_range(5.0, 18.0, 0.1) var jump_velocity := 10.0
@export_range(5.0, 18.0, 0.1) var double_jump_velocity := 9.0
@export_range(0.0, 1.0, 0.05) var double_jump_redirect := 0.5  ## how much the double jump steers toward input
@export_range(0, 3, 1) var air_jumps := 1
@export_range(10.0, 80.0, 0.5) var gravity := 30.0
@export_range(1.0, 2.5, 0.05) var fall_gravity_mult := 1.35
@export_range(0.0, 1.0, 0.05) var jump_cut := 0.5  ## upward velocity kept when jump is released early
@export_range(10.0, 100.0, 1.0) var terminal_velocity := 55.0
@export_range(2.0, 20.0, 0.1) var air_speed := 12.0  ## input can accelerate up to this in the air
@export_range(1.0, 80.0, 0.5) var air_accel := 38.0
@export_range(0.0, 10.0, 0.1) var air_turn_rate := 3.2  ## rad/s: steer air momentum toward input without gaining speed
@export_range(0.0, 0.3, 0.01) var coyote_time := 0.13
@export_range(0.0, 0.3, 0.01) var jump_buffer := 0.14

@export_group("Slide")
@export_range(4.0, 25.0, 0.1) var slide_start_speed := 15.0
@export_range(0.0, 10.0, 0.1) var slide_friction := 1.6
@export_range(0.0, 3.0, 0.05) var slope_gravity_mult := 1.0
@export_range(0.0, 10.0, 0.1) var slide_turn_rate := 1.6
@export_range(0.5, 8.0, 0.1) var slide_end_speed := 4.0
@export_range(0.0, 1.5, 0.05) var slide_cooldown := 0.35
@export_range(1.0, 1.6, 0.01) var slide_jump_boost := 1.12
@export_range(0.0, 0.4, 0.01) var slide_buffer := 0.18  ## press slide this long before landing to slide on touchdown

@export_group("Dash")
@export_range(10.0, 60.0, 0.5) var dash_speed := 32.0
@export_range(0.05, 0.4, 0.01) var dash_time := 0.17
@export_range(4.0, 40.0, 0.5) var dash_exit_speed := 17.0
@export_range(1, 5, 1) var dash_charges := 2
@export_range(0.2, 4.0, 0.05) var dash_recharge := 1.1
@export_range(0.0, 0.5, 0.01) var dash_cooldown := 0.12

@export_group("Wall run")
@export_range(0.0, 20.0, 0.1) var wallrun_min_speed := 6.0
@export_range(2.0, 25.0, 0.1) var wallrun_speed := 13.0
@export_range(0.2, 6.0, 0.1) var wallrun_max_time := 2.4
@export_range(0.0, 3.0, 0.1) var wallrun_hold_time := 1.0  ## seconds the run holds its height before sinking
@export_range(0.0, 1.0, 0.01) var wallrun_gravity_scale := 0.3  ## gravity multiplier once sinking
@export_range(0.3, 1.5, 0.05) var wall_probe_dist := 0.85
@export_range(0.0, 10.0, 0.1) var wallrun_enter_lift := 2.5
@export_range(0.0, 0.8, 0.01) var wallrun_cooldown := 0.25

@export_group("Wall jump")
@export_range(2.0, 20.0, 0.1) var walljump_away_speed := 9.0
@export_range(4.0, 20.0, 0.1) var walljump_up_speed := 10.5
@export_range(0.0, 0.4, 0.01) var wall_coyote := 0.16
@export_range(0.0, 0.8, 0.01) var walljump_same_wall_lock := 0.35
@export_range(0.0, 0.6, 0.01) var walljump_steer_lock := 0.2  ## air-steering is off this long after a wall-jump so the push-off isn't bent back

@export_group("Camera & feel")
@export_range(70.0, 120.0, 1.0) var base_fov := 90.0
@export_range(0.0, 30.0, 0.5) var speed_fov_kick := 14.0
@export_range(0.0, 20.0, 0.5) var dash_fov_kick := 12.0
@export_range(0.0, 20.0, 0.5) var wallrun_tilt_deg := 11.0
@export_range(0.0, 0.2, 0.005) var bob_amount := 0.045
@export_range(0.0, 0.5, 0.01) var landing_dip := 0.16
