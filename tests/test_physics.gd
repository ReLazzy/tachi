extends SceneTree

const PhysicsModel = preload("res://scripts/vehicle/hybrid_kart_physics.gd")
const InputFrame = preload("res://scripts/input/input_frame.gd")
const Service = preload("res://scripts/config/config_service.gd")
const DT := 1.0 / 60.0

var _failures := 0
var _input_sequence := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var physics_script: Script = PhysicsModel
	if not physics_script.can_instantiate():
		push_error("HYBRID_PHYSICS_TESTS_FAILED: model script cannot instantiate")
		quit(1)
		return
	var service := Service.new()
	root.add_child(service)
	if not service.reload_all():
		push_error("HYBRID_PHYSICS_TESTS_FAILED: configuration cannot load: " + str(service.errors))
		service.queue_free()
		quit(1)
		return
	var config: Dictionary = service.ruleset.physics
	var asphalt: Dictionary = service.surfaces.asphalt.modifiers
	var gravel: Dictionary = service.surfaces.gravel.modifiers
	var sand: Dictionary = service.surfaces.sand.modifiers
	var snow: Dictionary = service.surfaces.snow.modifiers
	var water: Dictionary = service.surfaces.shallow_water.modifiers
	var balanced_build: Dictionary = service.calculate_build({
		"base_id": "balanced",
		"parts": {"wheels": "grip_wheels", "power_unit": "sprint_engine"},
	})
	var stats: Dictionary = balanced_build.stats

	_test_acceleration_and_numerical_stability(stats, asphalt, config)
	_test_drivetrain(stats, asphalt, config)
	_test_launch_clutch_and_engine_braking(stats, asphalt, config)
	_test_money_shift_and_lockouts(stats, asphalt, config)
	_test_handbrake_on_slope(stats, asphalt, config)
	_test_burnout_launch(stats, asphalt, config)
	_test_brake_and_reverse(stats, asphalt, config)
	_test_every_public_stat(stats, asphalt, config)
	_test_solid_axle_unloading(stats, asphalt, config)
	_test_combined_grip(stats, asphalt, config)
	_test_surfaces(stats, asphalt, gravel, sand, snow, water, config)
	_test_slope_air_and_landing(stats, asphalt, config)
	_test_states(config)
	_test_over_throttle(stats, asphalt, config)
	_test_invalid_state_recovery(stats, asphalt, config)
	if _failures > 0:
		push_error("HYBRID_PHYSICS_TESTS_FAILED count=%d" % _failures)
		service.queue_free()
		quit(1)
		return
	print("HYBRID_PHYSICS_TESTS_OK")
	service.queue_free()
	quit(0)


func _test_acceleration_and_numerical_stability(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var state := PhysicsModel.initial_state()
	for _frame in 600:
		state = _step(state, {"throttle": 1.0, "brake": 0.0, "steer": 0.0, "drift_assist": false}, stats, surface, config, DT)
	_expect(state.forward_speed > 20.0, "Full throttle must accelerate the kart")
	_expect(state.forward_speed < state.effective_top_speed * 1.35, "Engine/drag model must stay below safety cap")
	_expect(is_finite(state.forward_speed) and is_finite(state.yaw_rate), "Long run must remain finite")
	_expect(state.handling_state == PhysicsModel.STATE_GRIP, "Straight acceleration must remain in grip")
	_expect(state.gear > 1 and state.engine_rpm >= 1600.0 and state.engine_rpm <= 15000.0, "Automatic sequential transmission must shift and keep bounded RPM")


func _test_drivetrain(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var manual := PhysicsModel.initial_state()
	manual.forward_speed = 8.0
	manual = _step(manual, {"throttle": 0.6, "transmission_toggle": true}, stats, surface, config, DT)
	_expect(manual.manual_transmission and manual.gear == 1, "Transmission toggle must enter manual mode without changing gear")
	var held := _step(manual, {"throttle": 1.0}, stats, surface, config, DT)
	var shifted := _step(manual, {"throttle": 1.0, "shift_up": true}, stats, surface, config, DT)
	_expect(shifted.gear == 2 and shifted.gear_changed, "Manual shift-up intent must advance exactly one gear")
	_expect(shifted.shift_torque_cut > 0.0 and shifted.longitudinal_acceleration < held.longitudinal_acceleration, "A real shift must create a bounded torque cut")
	for _frame in 20:
		shifted = _step(shifted, {"throttle": 0.2}, stats, surface, config, DT)
	shifted = _step(shifted, {"shift_down": true}, stats, surface, config, DT)
	_expect(shifted.gear == 1 and shifted.gear_changed, "Manual shift-down intent must return one gear after cooldown")
	for _frame in 20:
		shifted = _step(shifted, {}, stats, surface, config, DT)
	shifted.forward_speed = 0.0
	shifted = _step(shifted, {"shift_down": true}, stats, surface, config, DT)
	_expect(shifted.gear == 0, "Manual sequential path must expose neutral below first gear")


func _test_launch_clutch_and_engine_braking(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var first := PhysicsModel.initial_state()
	var sixth := PhysicsModel.initial_state()
	sixth.gear = 6
	sixth.transmission_mode = PhysicsModel.MODE_MANUAL_ASSIST
	sixth.manual_transmission = true
	for _frame in 120:
		first = _step(first, {"throttle": 1.0}, stats, surface, config, DT)
		sixth = _step(sixth, {"throttle": 1.0}, stats, surface, config, DT)
	_expect(first.forward_speed > sixth.forward_speed * 2.0, "First gear must launch far more strongly than sixth (first %.2f sixth %.2f)" % [first.forward_speed, sixth.forward_speed])
	_expect(sixth.clutch_temperature > 0.0, "Assisted high-gear launch must create measurable clutch slip/heat")

	# Legacy MANUAL_RAW mode is retired. States that still request it must
	# degrade to MANUAL_ASSIST and never stall from a "dumped clutch": arcade
	# karts must not punish the player for a sim-only mistake.
	var legacy_raw := PhysicsModel.initial_state()
	legacy_raw.gear = 6
	legacy_raw.transmission_mode = PhysicsModel.MODE_MANUAL_RAW
	legacy_raw.manual_transmission = true
	for _frame in 45:
		legacy_raw = _step(legacy_raw, {"throttle": 0.5, "clutch": 0.0}, stats, surface, config, DT)
	_expect(
		String(legacy_raw.transmission_mode) == PhysicsModel.MODE_MANUAL_ASSIST,
		"Legacy MANUAL_RAW state must degrade to MANUAL_ASSIST"
	)
	_expect(not legacy_raw.engine_stalled, "Retired raw mode must not stall the engine any more")

	var low := PhysicsModel.initial_state()
	low.gear = 1
	low.forward_speed = 12.0
	low.clutch_engagement = 1.0
	var high := low.duplicate(true)
	high.gear = 6
	var neutral := low.duplicate(true)
	neutral.gear = 0
	neutral.clutch_engagement = 0.0
	low = _step_contact(low, {}, stats, surface, config, {"grounded": true, "slope_forward": -0.18})
	high = _step_contact(high, {}, stats, surface, config, {"grounded": true, "slope_forward": -0.18})
	neutral = _step_contact(neutral, {}, stats, surface, config, {"grounded": true, "slope_forward": -0.18})
	_expect(low.engine_braking_acceleration > high.engine_braking_acceleration and high.engine_braking_acceleration > neutral.engine_braking_acceleration, "Lower gear must provide stronger downhill engine braking than high gear or neutral")
	_expect(low.longitudinal_acceleration < high.longitudinal_acceleration and high.longitudinal_acceleration < neutral.longitudinal_acceleration, "Downhill equilibrium tendency must distinguish low, high and neutral gears")


func _test_money_shift_and_lockouts(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var assisted := PhysicsModel.initial_state()
	assisted.gear = 2
	assisted.forward_speed = 20.0
	assisted.transmission_mode = PhysicsModel.MODE_MANUAL_ASSIST
	assisted.manual_transmission = true
	assisted.clutch_engagement = 1.0
	assisted = _step(assisted, {"shift_down": true}, stats, surface, config, DT)
	_expect(assisted.gear == 2 and assisted.shift_rejected and assisted.shift_rejected_reason == "OVERREV", "Assisted manual mode must reject a mechanically impossible downshift")

	# Money-shift is now reached through an assisted-manual downshift whose
	# predicted RPM lands in (redline, mechanical_limit]. That downshift is
	# accepted (no OVERREV) but expensive — driveline shock and stress build.
	var money := PhysicsModel.initial_state()
	money.gear = 3
	money.forward_speed = 22.0
	money.transmission_mode = PhysicsModel.MODE_MANUAL_ASSIST
	money.manual_transmission = true
	money.clutch_engagement = 1.0
	money = _step(money, {"shift_down": true}, stats, surface, config, DT)
	_expect(money.gear == 2 and money.money_shift and money.drivetrain_stress > 0.0 and money.driveline_shock > 0.0, "A downshift into the redline-band must expose deterministic money-shift stress and axle shock")
	_expect(money.engine_rpm > config.drivetrain.redline_rpm, "Wheel-driven money shift must exceed the combustion rev limiter")

	# Sequence-based direction lockout: shift_down from N → R is only allowed
	# below reverse_lockout_speed. Above it, the request is rejected and the
	# gear stays put.
	var direction_lock := PhysicsModel.initial_state()
	direction_lock.gear = PhysicsModel.GEAR_NEUTRAL
	direction_lock.forward_speed = 5.0
	direction_lock = _step(direction_lock, {"shift_down": true}, stats, surface, config, DT)
	_expect(
		direction_lock.gear == PhysicsModel.GEAR_NEUTRAL
		and direction_lock.shift_rejected
		and direction_lock.shift_rejected_reason == "DIRECTION_LOCKOUT",
		"Downshift from N to R must be blocked above the direction lockout speed"
	)


func _test_handbrake_on_slope(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var rolling := PhysicsModel.initial_state()
	rolling.gear = 0
	rolling.clutch_engagement = 0.0
	var held := rolling.duplicate(true)
	for _frame in 60:
		rolling = _step_contact(rolling, {}, stats, surface, config, {"grounded": true, "slope_forward": -0.2})
		held = _step_contact(held, {"handbrake": 1.0}, stats, surface, config, {"grounded": true, "slope_forward": -0.2})
	_expect(rolling.forward_speed > 1.0, "Neutral kart must roll downhill under gravity")
	_expect(absf(held.forward_speed) < 0.05 and held.handbrake_holding, "Handbrake must hold the reference slope without anchoring normal motion")

	var moving := PhysicsModel.initial_state()
	moving.forward_speed = 12.0
	moving.clutch_engagement = 1.0
	var coast := _step(moving, {"steer": 0.45}, stats, surface, config, DT)
	var locked := _step(moving, {"steer": 0.45, "handbrake": 1.0}, stats, surface, config, DT)
	_expect(locked.forward_speed < coast.forward_speed and locked.rear_lateral_capacity < coast.rear_lateral_capacity, "Handbrake at speed must decelerate and consume rear lateral grip")


func _test_burnout_launch(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var prepared := PhysicsModel.initial_state()
	for _frame in 90:
		prepared = _step(prepared, {"throttle": 1.0, "brake": 1.0}, stats, surface, config, DT)
	_expect(prepared.burnout_active and prepared.burnout_ready, "Overlapping pedals in first gear must enter the deterministic burnout window")
	_expect(absf(prepared.forward_speed) < 0.1 and prepared.drive_slip > 0.6, "Front-brake burnout must hold the chassis while the rear axle spins")
	prepared = _step(prepared, {"throttle": 1.0}, stats, surface, config, DT)
	_expect(prepared.burnout_launch_awarded and prepared.burnout_launch_strength > 0.0, "Releasing the brake in the optimal window must award a bounded launch")
	var normal := PhysicsModel.initial_state()
	for _frame in 30:
		prepared = _step(prepared, {"throttle": 1.0}, stats, surface, config, DT)
		normal = _step(normal, {"throttle": 1.0}, stats, surface, config, DT)
	_expect(prepared.forward_speed > normal.forward_speed, "Prepared burnout launch must beat an otherwise identical cold launch briefly")

	var late := PhysicsModel.initial_state()
	for _frame in 150:
		late = _step(late, {"throttle": 1.0, "brake": 1.0}, stats, surface, config, DT)
	late = _step(late, {"throttle": 1.0}, stats, surface, config, DT)
	_expect(late.burnout_overheated and late.burnout_launch_strength < 0.0, "Holding past the window must create a temporary launch penalty")


func _test_brake_and_reverse(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var moving := PhysicsModel.initial_state()
	moving.forward_speed = 8.0
	var braking := _step(moving, {"brake": 1.0}, stats, surface, config, DT)
	_expect(braking.forward_speed < moving.forward_speed, "Separate brake axis must slow forward motion")
	# Sequence shifting into R: 1 → N → R via two shift_down taps (each fires
	# once, then the cooldown enforces separation). Wait out the cooldown
	# between them by burning empty frames.
	var reversing := PhysicsModel.initial_state()
	reversing = _step(reversing, {"shift_down": true}, stats, surface, config, DT)
	_expect(reversing.gear == PhysicsModel.GEAR_NEUTRAL, "First shift_down from 1 must land in N")
	for _frame in 30:
		reversing = _step(reversing, {}, stats, surface, config, DT)
	reversing = _step(reversing, {"shift_down": true}, stats, surface, config, DT)
	_expect(reversing.gear == -1, "Second shift_down from N must land in R")
	for _frame in 60:
		reversing = _step(reversing, {"throttle": 1.0}, stats, surface, config, DT)
	_expect(reversing.forward_speed < -1.0, "Reverse gear plus throttle must drive backward")
	# Symmetric shift_up walk back out of R must go through N, never straight
	# to first — same reason the physical drivetrain would refuse it.
	var walking_out := PhysicsModel.initial_state()
	walking_out.gear = -1
	walking_out.forward_speed = 0.0
	walking_out = _step(walking_out, {"shift_up": true}, stats, surface, config, DT)
	_expect(walking_out.gear == PhysicsModel.GEAR_NEUTRAL, "shift_up from R must land in N first")
	for _frame in 30:
		walking_out = _step(walking_out, {}, stats, surface, config, DT)
	walking_out = _step(walking_out, {"shift_up": true}, stats, surface, config, DT)
	_expect(walking_out.gear == 1, "Second shift_up from N must land in first")
	var brake_only := PhysicsModel.initial_state()
	for _frame in 60:
		brake_only = _step(brake_only, {"brake": 1.0}, stats, surface, config, DT)
	_expect(absf(brake_only.forward_speed) < 0.01, "Service brake at rest must never become reverse drive")

	var stationary := PhysicsModel.initial_state()
	for _frame in 120:
		stationary = _step(stationary, {"steer": -1.0}, stats, surface, config, DT)
	_expect(
		absf(stationary.forward_speed) < 0.0001
		and absf(stationary.lateral_speed) < 0.0001
		and absf(stationary.yaw_rate) < 0.0001,
		"Steering at standstill must turn only the wheels and create no chassis motion"
	)

	var forward_left := PhysicsModel.initial_state()
	var reverse_left := PhysicsModel.initial_state()
	forward_left.forward_speed = 5.0
	reverse_left.forward_speed = -5.0
	for _frame in 45:
		forward_left = _step(forward_left, {"throttle": 0.25, "steer": -0.7}, stats, surface, config, DT)
		reverse_left.gear = -1
		reverse_left = _step(reverse_left, {"throttle": 0.55, "steer": -0.7}, stats, surface, config, DT)
	_expect(
		forward_left.yaw_rate * reverse_left.yaw_rate < 0.0,
		"The same wheel angle must rotate the chassis in opposite directions in forward and reverse"
	)
	var reverse_left_arc_x := _simulate_reverse_arc_x(stats, surface, config, -0.7)
	_expect(
		reverse_left_arc_x < -0.35,
		"Left steering in reverse must move the kart backward along a leftward arc (x=%.3f)" % reverse_left_arc_x
	)


func _test_every_public_stat(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var moving := PhysicsModel.initial_state()
	moving.forward_speed = 18.0
	moving.lateral_speed = 1.5

	var light_stats := stats.duplicate(true)
	var heavy_stats := stats.duplicate(true)
	light_stats.weight = 80.0
	heavy_stats.weight = 130.0
	var light := _step(moving, {"throttle": 1.0, "steer": 0.4}, light_stats, surface, config, DT)
	var heavy := _step(moving, {"throttle": 1.0, "steer": 0.4}, heavy_stats, surface, config, DT)
	_expect(light.longitudinal_acceleration > heavy.longitudinal_acceleration, "Weight must affect acceleration response")
	_expect(absf(light.yaw_rate) > absf(heavy.yaw_rate), "Weight must affect yaw inertia")

	var low_accel := stats.duplicate(true)
	var high_accel := stats.duplicate(true)
	low_accel.acceleration = 10.0
	high_accel.acceleration = 20.0
	var slow_drive := _step(PhysicsModel.initial_state(), {"throttle": 1.0}, low_accel, surface, config, DT)
	var fast_drive := _step(PhysicsModel.initial_state(), {"throttle": 1.0}, high_accel, surface, config, DT)
	_expect(fast_drive.longitudinal_acceleration > slow_drive.longitudinal_acceleration, "Acceleration stat must change engine response")

	var low_top := stats.duplicate(true)
	var high_top := stats.duplicate(true)
	low_top.top_speed = 28.0
	high_top.top_speed = 44.0
	var high_speed_state := PhysicsModel.initial_state()
	high_speed_state.forward_speed = 27.0
	var short_geared := _step(high_speed_state, {"throttle": 1.0}, low_top, surface, config, DT)
	var long_geared := _step(high_speed_state, {"throttle": 1.0}, high_top, surface, config, DT)
	_expect(long_geared.engine_curve > short_geared.engine_curve, "Top-speed stat must change high-speed engine falloff")

	var low_grip := stats.duplicate(true)
	var high_grip := stats.duplicate(true)
	low_grip.grip = 0.7
	high_grip.grip = 1.3
	var loose := _step(moving, {"throttle": 0.3, "steer": 0.55}, low_grip, surface, config, DT)
	var planted := _step(moving, {"throttle": 0.3, "steer": 0.55}, high_grip, surface, config, DT)
	_expect(absf(planted.front_lateral_force) > absf(loose.front_lateral_force), "Grip stat must change tire force")

	var low_handling := stats.duplicate(true)
	var high_handling := stats.duplicate(true)
	low_handling.handling = 0.7
	high_handling.handling = 1.3
	var lazy := _step(moving, {"throttle": 0.3, "steer": 0.6}, low_handling, surface, config, DT)
	var responsive := _step(moving, {"throttle": 0.3, "steer": 0.6}, high_handling, surface, config, DT)
	_expect(absf(responsive.steering_angle_degrees) > absf(lazy.steering_angle_degrees), "Handling stat must change steering response")

	var low_drift := stats.duplicate(true)
	var high_drift := stats.duplicate(true)
	low_drift.drift = 0.7
	high_drift.drift = 1.3
	var stable_parameters: Dictionary = PhysicsModel.derive_parameters(low_drift, config)
	var drift_parameters: Dictionary = PhysicsModel.derive_parameters(high_drift, config)
	_expect(drift_parameters.rear_peak_slip_degrees < stable_parameters.rear_peak_slip_degrees, "Drift stat must make rear breakaway earlier")
	_expect(drift_parameters.rear_saturation_scale > stable_parameters.rear_saturation_scale, "Drift stat must affect saturation rather than score")


func _test_solid_axle_unloading(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var base := PhysicsModel.initial_state()
	base.forward_speed = 14.0
	var without_assist := base.duplicate(true)
	var with_assist := base.duplicate(true)
	for _frame in 20:
		without_assist = _step(without_assist, {"throttle": 0.55, "steer": 0.7, "drift_assist": false}, stats, surface, config, DT)
		with_assist = _step(with_assist, {"throttle": 0.55, "steer": 0.7, "drift_assist": true}, stats, surface, config, DT)
	_expect(without_assist.inside_rear_load < 1.0, "Cornering must unload the inside rear wheel")
	_expect(with_assist.inside_rear_load < without_assist.inside_rear_load, "Drift control must assist weight transfer, not inject lateral speed")
	_expect(with_assist.rear_saturation > without_assist.rear_saturation, "Additional unload must make rear breakaway more available")
	var peak_assist: float = with_assist.drift_assist_level
	for _frame in 40:
		with_assist = _step(with_assist, {"throttle": 0.55, "steer": 0.7, "drift_assist": true}, stats, surface, config, DT)
		peak_assist = maxf(peak_assist, float(with_assist.drift_assist_level))
	_expect(peak_assist > 0.8, "Weight-transfer input must deliver a readable turn-in impulse")
	_expect(with_assist.drift_assist_level < peak_assist * 0.25, "Holding weight transfer must decay instead of behaving like a handbrake")
	with_assist = _step(with_assist, {"throttle": 0.55, "steer": 0.7, "drift_assist": false}, stats, surface, config, DT)
	with_assist = _step(with_assist, {"throttle": 0.55, "steer": 0.7, "drift_assist": true}, stats, surface, config, DT)
	_expect(with_assist.drift_assist_level > 0.0, "Releasing and tapping again must re-arm weight transfer")


func _test_combined_grip(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	# Run long enough for the clutch to fully engage and drive_slip/drive_usage
	# to saturate; a single step underrepresents combined-grip loss because the
	# drivetrain has not yet coupled to the wheels.
	var balanced := PhysicsModel.initial_state()
	balanced.forward_speed = 16.0
	balanced.lateral_speed = 2.0
	var overpowered := balanced.duplicate(true)
	for _frame in 20:
		balanced = _step(balanced, {"throttle": 0.25, "steer": 0.55}, stats, surface, config, DT)
		overpowered = _step(overpowered, {"throttle": 1.0, "steer": 0.55}, stats, surface, config, DT)
	_expect(overpowered.rear_lateral_capacity < balanced.rear_lateral_capacity, "Drive torque must consume rear lateral grip")
	_expect(absf(overpowered.rear_lateral_force) < absf(balanced.rear_lateral_force), "Combined grip must reduce rear corner force under power")


func _test_surfaces(
	stats: Dictionary,
	asphalt: Dictionary,
	gravel: Dictionary,
	sand: Dictionary,
	snow: Dictionary,
	water: Dictionary,
	config: Dictionary,
) -> void:
	var state := PhysicsModel.initial_state()
	state.forward_speed = 12.0
	state.lateral_speed = 1.0
	var road := _step(state, {"throttle": 0.4, "steer": 0.5}, stats, asphalt, config, DT)
	var loose := _step(state, {"throttle": 0.4, "steer": 0.5}, stats, gravel, config, DT)
	_expect(loose.effective_top_speed < road.effective_top_speed, "Surface speed modifier must affect engine target")
	_expect(absf(loose.front_lateral_force) < absf(road.front_lateral_force), "Surface grip modifier must affect tire force")

	var asphalt_launch := PhysicsModel.initial_state()
	var sand_launch := PhysicsModel.initial_state()
	var snow_launch := PhysicsModel.initial_state()
	for _frame in 90:
		asphalt_launch = _step(asphalt_launch, {"throttle": 1.0}, stats, asphalt, config, DT)
		sand_launch = _step(sand_launch, {"throttle": 1.0}, stats, sand, config, DT)
		snow_launch = _step(snow_launch, {"throttle": 1.0}, stats, snow, config, DT)
	_expect(asphalt_launch.drive_slip < 0.08, "Dry asphalt must deliver normal launch traction")
	_expect(
		sand_launch.drive_slip > 0.35 and snow_launch.drive_slip > 0.35,
		"Sand and snow must both produce visible drive slip (sand %.3f snow %.3f)" % [sand_launch.drive_slip, snow_launch.drive_slip]
	)
	_expect(asphalt_launch.forward_speed > sand_launch.forward_speed and sand_launch.forward_speed > snow_launch.forward_speed, "Loose surfaces must measurably reduce delivered acceleration")

	var braking_state := PhysicsModel.initial_state()
	braking_state.forward_speed = 15.0
	var asphalt_braking := _step(braking_state, {"brake": 1.0}, stats, asphalt, config, DT)
	var water_braking := _step(braking_state, {"brake": 1.0}, stats, water, config, DT)
	_expect(water_braking.forward_speed > asphalt_braking.forward_speed, "Shallow water must retain more forward momentum under braking than asphalt")
	var sliding_state := braking_state.duplicate(true)
	sliding_state.lateral_speed = 3.0
	var asphalt_coast := _step(sliding_state, {"steer": 0.7}, stats, asphalt, config, DT)
	var water_coast := _step(sliding_state, {"steer": 0.7}, stats, water, config, DT)
	_expect(absf(water_coast.lateral_speed) > absf(asphalt_coast.lateral_speed), "Low-stability water must preserve lateral momentum instead of snapping to the body direction")
	_expect(absf(water_coast.yaw_rate) < absf(asphalt_coast.yaw_rate), "Shallow water must strongly reduce steering authority")


func _test_slope_air_and_landing(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var moving := PhysicsModel.initial_state()
	moving.forward_speed = 10.0
	var flat := _step_contact(moving, {}, stats, surface, config, {"grounded": true, "slope_forward": 0.0})
	var uphill := _step_contact(moving, {}, stats, surface, config, {"grounded": true, "slope_forward": 0.2, "slope_degrees": 11.5})
	var downhill := _step_contact(moving, {}, stats, surface, config, {"grounded": true, "slope_forward": -0.2, "slope_degrees": 11.5})
	_expect(uphill.longitudinal_acceleration < flat.longitudinal_acceleration and downhill.longitudinal_acceleration > flat.longitudinal_acceleration, "Signed slope gravity must distinguish uphill and downhill")
	var airborne := moving.duplicate(true)
	for _frame in 8:
		airborne = _step_contact(airborne, {"throttle": 1.0, "steer": 1.0}, stats, surface, config, {"grounded": false, "vertical_speed": -2.0})
	_expect(airborne.handling_state == PhysicsModel.STATE_AIRBORNE and airborne.air_time > 0.1, "Loss of contact must enter AIRBORNE after measured air time")
	_expect(is_zero_approx(float(airborne.front_lateral_force)) and is_zero_approx(float(airborne.rear_lateral_force)), "Airborne tires must not create lateral force")
	_expect(float(airborne.yaw_rate) > 0.1, "Air yaw authority must let steering nudge yaw while airborne (yaw %.3f)" % airborne.yaw_rate)
	# Flip charge test: fresh airborne kart, tap jump once — yaw jumps in
	# steered direction. Second tap in the same jump does nothing.
	var flip_state := moving.duplicate(true)
	for _frame in 4:
		flip_state = _step_contact(flip_state, {"steer": 1.0}, stats, surface, config, {"grounded": false, "vertical_speed": -2.0})
	var yaw_before_flip := float(flip_state.yaw_rate)
	_expect(float(flip_state.air_flip_charge) > 0.99, "Fresh airborne kart must have a full flip charge")
	flip_state = _step_contact(flip_state, {"steer": 1.0, "jump": true}, stats, surface, config, {"grounded": false, "vertical_speed": -2.0})
	_expect(
		float(flip_state.yaw_rate) - yaw_before_flip > 1.5,
		"First jump in air must apply a bounded flip impulse (delta %.3f)" % (flip_state.yaw_rate - yaw_before_flip)
	)
	_expect(float(flip_state.air_flip_charge) < 0.01, "Flip must fully consume the charge")
	var yaw_after_flip := float(flip_state.yaw_rate)
	# Release jump then press again — no second flip.
	flip_state = _step_contact(flip_state, {"steer": 1.0, "jump": false}, stats, surface, config, {"grounded": false, "vertical_speed": -2.0})
	flip_state = _step_contact(flip_state, {"steer": 1.0, "jump": true}, stats, surface, config, {"grounded": false, "vertical_speed": -2.0})
	_expect(
		absf(float(flip_state.yaw_rate) - yaw_after_flip) < 0.4,
		"Second jump within one air phase must not create another flip impulse (yaw was %.3f now %.3f)" % [yaw_after_flip, flip_state.yaw_rate]
	)
	# Land — flip charge must refill.
	flip_state = _step_contact(flip_state, {}, stats, surface, config, {"grounded": true})
	_expect(float(flip_state.air_flip_charge) > 0.99, "Grounded contact must refill flip charge for the next jump")
	var speed_before_landing := absf(float(airborne.forward_speed))
	var landing := _step_contact(airborne, {}, stats, surface, config, {"grounded": true, "vertical_speed": -8.0})
	_expect(landing.handling_state == PhysicsModel.STATE_LANDING_RECOVERY and landing.landing_impact >= 8.0, "Ground reacquisition must expose bounded landing recovery and impact")
	_expect(landing.traction_multiplier < 1.0, "Landing must restore grip progressively")
	# Landing must preserve horizontal momentum. Previously forward_speed was
	# multiplied by (1 - landing_impact * loss); now only the traction dip
	# applies. Allow 5% drift for the single-tick rolling_drag pass.
	_expect(
		absf(float(landing.forward_speed)) >= speed_before_landing * 0.95,
		"Landing must preserve forward momentum (before %.2f after %.2f)" % [speed_before_landing, landing.forward_speed]
	)
	_expect(
		float(landing.chassis_squat) > 0.1,
		"Landing impact must charge chassis_squat for the visual layer (squat %.2f)" % landing.chassis_squat
	)
	for _frame in 30:
		landing = _step_contact(landing, {}, stats, surface, config, {"grounded": true})
	_expect(landing.handling_state != PhysicsModel.STATE_LANDING_RECOVERY and is_zero_approx(float(landing.landing_recovery)), "Landing recovery must end deterministically")
	_expect(
		float(landing.chassis_squat) < 0.01,
		"Chassis squat must decay back to zero (squat %.3f)" % landing.chassis_squat
	)


func _test_states(config: Dictionary) -> void:
	var classification := PhysicsModel.initial_state()
	var controlled := {"speed": 15.0, "body_angle_degrees": 20.0, "rear_saturation": 0.6, "yaw_rate": 1.0}
	for _frame in 5:
		classification.merge(PhysicsModel.classify_state(classification, controlled, config, DT), true)
	_expect(classification.handling_state == PhysicsModel.STATE_CONTROLLED_SLIDE, "Stable useful slip must classify as controlled slide")

	var excessive := {"speed": 15.0, "body_angle_degrees": 65.0, "rear_saturation": 0.8, "yaw_rate": 2.5}
	for _frame in 30:
		classification.merge(PhysicsModel.classify_state(classification, excessive, config, DT), true)
	_expect(classification.handling_state == PhysicsModel.STATE_SPIN_RECOVERY, "Persistent overrotation must progress into recovery")


func _test_invalid_state_recovery(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var invalid := PhysicsModel.initial_state()
	invalid.forward_speed = NAN
	var recovered := PhysicsModel.step(invalid, {"throttle": NAN, "steer": INF}, stats, surface, config, DT)
	_expect(recovered.invalid_recovered, "Non-finite internal state must recover to safe state")
	_expect(recovered.input_rejected, "Non-canonical or non-finite input must be neutralized explicitly")
	_expect(is_finite(recovered.forward_speed) and is_finite(recovered.yaw_rate), "Recovery must not propagate NaN/Inf")


func _test_over_throttle(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var full_gas := PhysicsModel.initial_state()
	var balanced_gas := PhysicsModel.initial_state()
	full_gas.forward_speed = 15.0
	balanced_gas.forward_speed = 15.0
	for _frame in 75:
		full_gas = _step(full_gas, {
			"throttle": 1.0,
			"steer": 0.7,
			"drift_assist": true,
		}, stats, surface, config, DT)
		balanced_gas = _step(balanced_gas, {
			"throttle": 0.62,
			"steer": 0.7,
			"drift_assist": true,
		}, stats, surface, config, DT)
	_expect(full_gas.over_throttle_exposure >= config.overthrottle_warning_seconds, "Sustained full gas on a saturated rear must cross the warning threshold (exposure %.3f saturation %.3f speed %.2f)" % [full_gas.over_throttle_exposure, full_gas.rear_saturation, full_gas.forward_speed])
	_expect(balanced_gas.over_throttle_exposure < config.overthrottle_warning_seconds, "Balanced throttle must not trigger over-throttle exposure")
	_expect(absf(full_gas.yaw_rate) > absf(balanced_gas.yaw_rate), "Over-throttle exposure must create a measurable destabilizing yaw response")


func _simulate_reverse_arc_x(stats: Dictionary, surface: Dictionary, config: Dictionary, steer: float) -> float:
	var state := PhysicsModel.initial_state()
	state.forward_speed = -4.0
	state.gear = -1
	var heading := 0.0
	var position_x := 0.0
	for _frame in 120:
		state = _step(state, {"throttle": 0.55, "steer": steer}, stats, surface, config, DT)
		var forward_x := -sin(heading)
		var right_x := cos(heading)
		position_x += (
			forward_x * float(state.forward_speed)
			+ right_x * float(state.lateral_speed)
		) * DT
		heading -= float(state.yaw_rate) * DT
	return position_x


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("PHYSICS EXPECTATION FAILED: " + message)


func _step(current: Dictionary, legacy_controls: Dictionary, stats: Dictionary, surface: Dictionary, config: Dictionary, delta: float) -> Dictionary:
	_input_sequence += 1
	var frame := InputFrame.from_legacy_controls(_input_sequence, _input_sequence, legacy_controls)
	return PhysicsModel.step(current, frame, stats, surface, config, delta)


func _step_contact(current: Dictionary, legacy_controls: Dictionary, stats: Dictionary, surface: Dictionary, config: Dictionary, contact: Dictionary) -> Dictionary:
	_input_sequence += 1
	var frame := InputFrame.from_legacy_controls(_input_sequence, _input_sequence, legacy_controls)
	return PhysicsModel.step(current, frame, stats, surface, config, DT, contact)
