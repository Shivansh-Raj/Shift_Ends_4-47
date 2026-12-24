class_name OfficeMovementConfig
extends Resource
## Movement and camera tuning for THE SHIFT's walker (config/office_movement.tres; F2 tuning panel later).
## An office pace, not the runner's: walking is the default, hurrying is audible (policies may prohibit it),
## carrying paper caps your speed. Units: metres, seconds, degrees.

@export_group("Walk")
@export_range(1.0, 6.0, 0.1) var walk_speed := 3.2
@export_range(2.0, 8.0, 0.1) var hurry_speed := 4.6
@export_range(1.0, 6.0, 0.1) var carry_speed := 3.0       ## cap while holding a stack of paper
@export_range(5.0, 80.0, 1.0) var accel := 24.0
@export_range(5.0, 80.0, 1.0) var friction := 30.0         ## m/s^2 of braking with no input (you stop within a step)
@export_range(5.0, 40.0, 0.5) var gravity := 20.0

@export_group("Camera")
@export_range(60.0, 100.0, 1.0) var base_fov := 75.0
@export_range(0.0, 15.0, 0.5) var focus_fov_narrow := 8.0  ## WORK TUNNEL: FOV lost at full focus (Phase 9)
@export_range(0.0, 0.1, 0.002) var bob_amount := 0.018
@export_range(0.5, 4.0, 0.1) var bob_rate := 1.8           ## bob cycles per metre walked
