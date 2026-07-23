extends RefCounted

const InputFrame = preload("res://scripts/input/input_frame.gd")

# Pure fixed-step planar kart model. It has no scene, input-device, UI, or network
# dependencies and can therefore run identically in tests and host simulation.

const STATE_GRIP := "GRIP"
const STATE_ROTATION := "ROTATION"
const STATE_CONTROLLED_SLIDE := "CONTROLLED_SLIDE"
const STATE_OVERROTATION := "OVERROTATION"
const STATE_SPIN_RECOVERY := "SPIN_RECOVERY"
const STATE_AIRBORNE := "AIRBORNE"
const STATE_LANDING_RECOVERY := "LANDING_RECOVERY"
const GRAVITY := 9.81
const DRIVE_TRACTION_RESERVE := 1.25
const DEFAULT_GEAR_RATIOS := [2.8, 2.15, 1.72, 1.4, 1.18, 0.98]
const GEAR_REVERSE := -1
const GEAR_NEUTRAL := 0
const MODE_AUTOMATIC := "AUTO"
const MODE_MANUAL_ASSIST := "MANUAL_ASSIST"
const MODE_MANUAL_RAW := "MANUAL_RAW"


static func initial_state() -> Dictionary:
	return {
		"forward_speed": 0.0,
		"lateral_speed": 0.0,
		"yaw_rate": 0.0,
		"inside_rear_load": 1.0,
		"front_load": 1.0,
		"rear_load": 1.0,
		"rear_saturation": 0.0,
		"drive_slip": 0.0,
		"gear": 1,
		"engine_rpm": 1600.0,
		"manual_transmission": false,
		"transmission_mode": MODE_AUTOMATIC,
		"clutch_engagement": 0.0,
		"clutch_temperature": 0.0,
		"engine_stalled": false,
		"engine_braking_acceleration": 0.0,
		"drivetrain_stress": 0.0,
		"driveline_shock": 0.0,
		"money_shift": false,
		"shift_rejected": false,
		"shift_rejected_reason": "",
		"handbrake_force": 0.0,
		"handbrake_holding": false,
		"burnout_active": false,
		"burnout_heat": 0.0,
		"burnout_ready": false,
		"burnout_overheated": false,
		"burnout_launch_timer": 0.0,
		"burnout_launch_strength": 0.0,
		"burnout_launch_awarded": false,
		"shift_cooldown": 0.0,
		"shift_torque_cut": 0.0,
		"gear_changed": false,
		"over_throttle_exposure": 0.0,
		"drift_assist_level": 0.0,
		"drift_assist_hold_time": 0.0,
		"handling_state": STATE_GRIP,
		"candidate_state": STATE_GRIP,
		"state_time": 0.0,
		"transition_time": 0.0,
		"grounded": true,
		"air_time": 0.0,
		"landing_recovery": 0.0,
		"landing_impact": 0.0,
		"chassis_squat": 0.0,
		"air_flip_charge": 1.0,
		"jump_was_held": false,
		"slope_degrees": 0.0,
		"invalid_recovered": false,
		"input_rejected": false,
	}


static func derive_parameters(stats: Dictionary, config: Dictionary) -> Dictionary:
	var weight := maxf(_number(stats.get("weight"), 100.0), 1.0)
	var acceleration := maxf(_number(stats.get("acceleration"), 16.0), 0.1)
	var top_speed := maxf(_number(stats.get("top_speed"), 36.0), 1.0)
	var grip := maxf(_number(stats.get("grip"), 1.0), 0.05)
	var handling := maxf(_number(stats.get("handling"), 1.0), 0.05)
	var drift := maxf(_number(stats.get("drift"), 1.0), 0.05)
	return {
		"mass_scale": weight / 100.0,
		"engine_acceleration": acceleration,
		"top_speed": top_speed,
		"grip_scale": grip,
		"steering_scale": handling,
		# Higher drift makes rear breakaway arrive at slightly less slip and makes
		# saturation build faster. It does not multiply Flow or score.
		"rear_peak_slip_degrees": _number(config.get("rear_peak_slip_degrees"), 10.0) / clampf(drift, 0.65, 1.35),
		"rear_saturation_scale": clampf(drift, 0.65, 1.35),
		"rear_recovery_scale": 1.0 / clampf(drift, 0.65, 1.35),
	}


static func step(
	current: Dictionary,
	controls: Dictionary,
	stats: Dictionary,
	surface_modifiers: Dictionary,
	config: Dictionary,
	delta: float,
	contact_context := {},
) -> Dictionary:
	var safe_delta := clampf(delta if is_finite(delta) else 0.0, 0.0, 0.05)
	var recovered := not _state_is_finite(current)
	var state := initial_state() if recovered else current.duplicate(true)
	var input_rejected := not InputFrame.is_valid(controls)
	var frame := InputFrame.neutral() if input_rejected else controls
	var parameters := derive_parameters(stats, config)
	var contact := _update_contact(state, contact_context, config, safe_delta)
	var grounded: bool = bool(contact.grounded)
	var traction: float = float(contact.traction)

	var throttle := _bounded_control(frame.get("throttle"), 0.0, 1.0)
	var brake := _bounded_control(frame.get("brake"), 0.0, 1.0)
	var steer := _bounded_control(frame.get("steer"), -1.0, 1.0)
	var boost := 1.0 if frame.get("boost", false) is bool and frame.get("boost", false) else 0.0
	var drift_assist: bool = (
		frame.get("weight_transfer", false) is bool
		and frame.get("weight_transfer", false) == true
	)
	var handbrake := _bounded_control(frame.get("handbrake"), 0.0, 1.0)

	var forward_speed := _number(state.get("forward_speed"), 0.0)
	var lateral_speed := _number(state.get("lateral_speed"), 0.0)
	var yaw_rate := _number(state.get("yaw_rate"), 0.0)
	var inside_rear_load := clampf(_number(state.get("inside_rear_load"), 1.0), 0.05, 1.0)
	var front_load := clampf(_number(state.get("front_load"), 1.0), 0.5, 1.5)
	var rear_load := clampf(_number(state.get("rear_load"), 1.0), 0.5, 1.5)
	var chassis_squat := clampf(_number(state.get("chassis_squat"), 0.0), 0.0, 1.0)
	var air_flip_charge := clampf(_number(state.get("air_flip_charge"), 1.0), 0.0, 1.0)
	var jump_was_held := bool(state.get("jump_was_held", false))
	var jump_pressed := bool(frame.get("jump", false))
	var rear_saturation := clampf(_number(state.get("rear_saturation"), 0.0), 0.0, 1.0)
	var drive_slip := clampf(_number(state.get("drive_slip"), 0.0), 0.0, 1.0)
	var gear := int(_number(state.get("gear"), 1.0))
	var engine_rpm := maxf(_number(state.get("engine_rpm"), 1600.0), 0.0)
	var transmission_mode := String(state.get("transmission_mode", MODE_MANUAL_ASSIST if bool(state.get("manual_transmission", false)) else MODE_AUTOMATIC))
	# MANUAL_RAW is retired — legacy states/replays that carried it degrade to
	# MANUAL_ASSIST (a manual gear pick without raw-clutch simulation).
	if transmission_mode == MODE_MANUAL_RAW:
		transmission_mode = MODE_MANUAL_ASSIST
	if transmission_mode not in [MODE_AUTOMATIC, MODE_MANUAL_ASSIST]:
		transmission_mode = MODE_AUTOMATIC
	var manual_transmission := transmission_mode != MODE_AUTOMATIC
	var clutch_engagement := clampf(_number(state.get("clutch_engagement"), 0.0), 0.0, 1.0)
	var clutch_temperature := clampf(_number(state.get("clutch_temperature"), 0.0), 0.0, 1.0)
	var engine_stalled := bool(state.get("engine_stalled", false))
	var drivetrain_stress := clampf(_number(state.get("drivetrain_stress"), 0.0), 0.0, 1.0)
	var driveline_shock := maxf(_number(state.get("driveline_shock"), 0.0) - safe_delta * 3.5, 0.0)
	var shift_cooldown := maxf(_number(state.get("shift_cooldown"), 0.0) - safe_delta, 0.0)
	var shift_torque_cut := maxf(_number(state.get("shift_torque_cut"), 0.0) - safe_delta, 0.0)
	var over_throttle_exposure := maxf(_number(state.get("over_throttle_exposure"), 0.0), 0.0)
	var drift_assist_level := clampf(_number(state.get("drift_assist_level"), 0.0), 0.0, 1.0)
	var drift_assist_hold_time := maxf(_number(state.get("drift_assist_hold_time"), 0.0), 0.0)
	var previous_burnout_active := bool(state.get("burnout_active", false))
	var burnout_heat := clampf(_number(state.get("burnout_heat"), 0.0), 0.0, 1.0)
	var burnout_launch_timer := maxf(_number(state.get("burnout_launch_timer"), 0.0) - safe_delta, 0.0)
	var burnout_launch_strength := clampf(_number(state.get("burnout_launch_strength"), 0.0), -1.0, 1.0)
	if burnout_launch_timer <= 0.0:
		burnout_launch_strength = 0.0
	var burnout_launch_awarded := false
	var speed := absf(forward_speed)

	var surface_speed := maxf(_number(surface_modifiers.get("speed_multiplier"), 1.0), 0.05)
	var surface_grip := maxf(_number(surface_modifiers.get("grip_multiplier"), 1.0), 0.05)
	var surface_stability := maxf(_number(surface_modifiers.get("stability_multiplier"), 1.0), 0.05)
	var surface_drag := maxf(_number(surface_modifiers.get("rolling_drag_multiplier"), 1.0), 0.05)
	var surface_brake := maxf(_number(surface_modifiers.get("brake_multiplier"), 1.0), 0.05)
	var effective_top_speed: float = float(parameters.top_speed) * surface_speed
	var mass_scale: float = maxf(float(parameters.mass_scale), 0.1)
	var grip_scale: float = float(parameters.grip_scale) * surface_grip
	var drivetrain: Dictionary = Dictionary(config.get("drivetrain", {}))
	var gear_ratios: Array = Array(drivetrain.get("gear_ratios", DEFAULT_GEAR_RATIOS))
	if gear_ratios.size() < 2:
		gear_ratios = DEFAULT_GEAR_RATIOS.duplicate()
	gear = clampi(gear, GEAR_REVERSE, gear_ratios.size())
	var idle_rpm := _number(drivetrain.get("idle_rpm"), 1600.0)
	var redline_rpm := maxf(_number(drivetrain.get("redline_rpm"), 13000.0), idle_rpm + 1000.0)
	var mechanical_limit_rpm := maxf(_number(drivetrain.get("mechanical_limit_rpm"), 15200.0), redline_rpm + 250.0)
	var final_drive := maxf(_number(drivetrain.get("final_drive"), 8.5), 0.1)
	var drive_wheel_radius := maxf(_number(drivetrain.get("wheel_radius"), 0.28), 0.05)
	var reverse_ratio := maxf(_number(drivetrain.get("reverse_ratio"), 2.6), 0.1)
	var wheel_rpm := speed / (TAU * drive_wheel_radius) * 60.0
	var current_ratio := _gear_ratio(gear, gear_ratios, reverse_ratio)
	var coupled_rpm := wheel_rpm * current_ratio * final_drive
	var gear_changed := false
	var shift_rejected := false
	var shift_rejected_reason := ""
	var money_shift := false
	var money_shift_severity := 0.0
	if bool(frame.get("transmission_toggle", false)):
		# Binary toggle between AUTO and MANUAL_ASSIST. MANUAL_RAW is retired.
		transmission_mode = MODE_MANUAL_ASSIST if transmission_mode == MODE_AUTOMATIC else MODE_AUTOMATIC
		manual_transmission = transmission_mode != MODE_AUTOMATIC
	if shift_cooldown <= 0.0:
		# Sequence-based shifting: R ↔ N ↔ 1 ↔ 2 ↔ … ↔ 6.
		# shift_up walks toward 6, shift_down toward R. The retired reverse_select
		# field is still present in InputFrame v3 for replay compat but no longer
		# drives gear changes. Automatic mode still auto-picks 1..6 by RPM; it
		# never enters R/N on its own — that requires an explicit shift_down.
		var requested_gear := gear
		var shift_up_pressed := bool(frame.get("shift_up", false))
		var shift_down_pressed := bool(frame.get("shift_down", false))
		var reverse_lockout: float = _number(drivetrain.get("reverse_lockout_speed"), 0.75)
		if shift_up_pressed:
			if gear == GEAR_REVERSE:
				requested_gear = GEAR_NEUTRAL
			elif gear == GEAR_NEUTRAL:
				requested_gear = 1
			else:
				requested_gear = mini(gear + 1, gear_ratios.size())
		elif shift_down_pressed:
			if gear == GEAR_NEUTRAL:
				requested_gear = GEAR_REVERSE
			elif gear == GEAR_REVERSE:
				requested_gear = GEAR_REVERSE
			elif gear == 1:
				requested_gear = GEAR_NEUTRAL
			else:
				requested_gear = gear - 1
		elif transmission_mode == MODE_AUTOMATIC and gear > 0:
			if coupled_rpm >= _number(drivetrain.get("automatic_upshift_rpm"), 11200.0):
				requested_gear = mini(gear + 1, gear_ratios.size())
			elif coupled_rpm <= _number(drivetrain.get("automatic_downshift_rpm"), 5200.0):
				requested_gear = maxi(gear - 1, 1)
		# Direction-change lockout: crossing N↔R or R↔N requires low speed so a
		# careless tap while rolling does not slam the drivetrain into reverse.
		if (
			(gear == GEAR_NEUTRAL and requested_gear == GEAR_REVERSE)
			or (gear == GEAR_REVERSE and requested_gear == GEAR_NEUTRAL)
		) and speed > reverse_lockout:
			shift_rejected = true
			shift_rejected_reason = "DIRECTION_LOCKOUT"
			requested_gear = gear
		requested_gear = clampi(requested_gear, GEAR_REVERSE, gear_ratios.size())
		var requested_ratio := _gear_ratio(requested_gear, gear_ratios, reverse_ratio)
		var predicted_rpm := wheel_rpm * requested_ratio * final_drive
		var is_forward_downshift := requested_gear > 0 and gear > requested_gear
		if is_forward_downshift and predicted_rpm > mechanical_limit_rpm:
			shift_rejected = true
			shift_rejected_reason = "OVERREV"
			shift_cooldown = _number(drivetrain.get("shift_cooldown_seconds"), 0.18) * 0.5
		elif requested_gear != gear:
			gear = requested_gear
			gear_changed = true
			shift_cooldown = _number(drivetrain.get("shift_cooldown_seconds"), 0.18)
			shift_torque_cut = _number(drivetrain.get("shift_torque_cut_seconds"), 0.11)
			current_ratio = requested_ratio
			coupled_rpm = predicted_rpm
			if is_forward_downshift and predicted_rpm > redline_rpm:
				money_shift = true
				money_shift_severity = clampf(
					(predicted_rpm - redline_rpm) / maxf(mechanical_limit_rpm - redline_rpm, 1.0),
					0.05,
					1.5
				)
				driveline_shock = maxf(driveline_shock, money_shift_severity)
				drivetrain_stress = clampf(
					drivetrain_stress
					+ money_shift_severity * _number(drivetrain.get("money_shift_stress_gain"), 0.45),
					0.0,
					1.0
				)

	# A standing RWD burnout uses the service brake to hold the front while first
	# gear drives the rear axle. This is derived from independent pedal axes; the
	# handbrake is deliberately excluded because it acts on the rear axle.
	var burnout_min_throttle := _number(drivetrain.get("burnout_min_throttle"), 0.65)
	var burnout_min_brake := _number(drivetrain.get("burnout_min_brake"), 0.55)
	var burnout_max_speed := _number(drivetrain.get("burnout_max_speed"), 1.25)
	var burnout_active := (
		grounded
		and gear == 1
		and not engine_stalled
		and speed <= burnout_max_speed
		and throttle >= burnout_min_throttle
		and brake >= burnout_min_brake
		and handbrake <= 0.05
	)
	var optimal_min := _number(drivetrain.get("burnout_optimal_min"), 0.42)
	var optimal_max := _number(drivetrain.get("burnout_optimal_max"), 0.68)
	var overheat_threshold := _number(drivetrain.get("burnout_overheat_threshold"), 0.88)
	var released_to_launch := (
		previous_burnout_active
		and not burnout_active
		and grounded
		and gear == 1
		and throttle >= burnout_min_throttle
		and brake < burnout_min_brake
	)
	if burnout_active:
		burnout_launch_timer = 0.0
		burnout_launch_strength = 0.0
		burnout_heat = minf(
			burnout_heat
			+ throttle * _number(drivetrain.get("burnout_heat_per_second"), 0.38) * safe_delta,
			1.0
		)
	else:
		if released_to_launch:
			if burnout_heat >= optimal_min and burnout_heat <= optimal_max:
				var optimal_center := (optimal_min + optimal_max) * 0.5
				var optimal_half_width := maxf((optimal_max - optimal_min) * 0.5, 0.001)
				burnout_launch_strength = clampf(
					1.0 - absf(burnout_heat - optimal_center) / optimal_half_width * 0.45,
					0.55,
					1.0
				)
				burnout_launch_timer = _number(drivetrain.get("burnout_launch_seconds"), 0.8)
				burnout_launch_awarded = true
			elif burnout_heat > optimal_max:
				burnout_launch_strength = -clampf(
					(burnout_heat - optimal_max) / maxf(overheat_threshold - optimal_max, 0.001),
					0.2,
					1.0
				)
				burnout_launch_timer = _number(drivetrain.get("burnout_penalty_seconds"), 0.9)
		burnout_heat = move_toward(
			burnout_heat,
			0.0,
			_number(drivetrain.get("burnout_cooling_per_second"), 0.2) * safe_delta
		)
	var burnout_ready := burnout_active and burnout_heat >= optimal_min and burnout_heat <= optimal_max
	var burnout_overheated := (
		(burnout_active and burnout_heat >= overheat_threshold)
		or (burnout_launch_timer > 0.0 and burnout_launch_strength < 0.0)
	)

	var first_ratio := float(gear_ratios[0])
	var ratio_factor := current_ratio / maxf(first_ratio, 0.1) if gear != GEAR_NEUTRAL else 0.0
	# In automatic and assisted-manual modes the same simulated clutch protects
	# launch and shifts. Raw mode maps the pedal directly (0 released, 1 pressed).
	var clutch_target := 0.0
	if gear != GEAR_NEUTRAL and not engine_stalled:
		# Both AUTO and MANUAL_ASSIST use the same simulated clutch: launch
		# protection near idle, throttle-assisted engagement, and a brief cut
		# during shifts. Raw pedal control is gone.
		var launch_coupling := clampf(coupled_rpm / maxf(idle_rpm, 1.0), 0.0, 1.0)
		clutch_target = clampf(launch_coupling + throttle * 0.55 * ratio_factor, 0.06, 1.0)
		if coupled_rpm >= idle_rpm:
			clutch_target = 1.0
		if shift_torque_cut > 0.0:
			clutch_target = minf(clutch_target, 0.12)
	clutch_engagement = move_toward(
		clutch_engagement,
		clutch_target,
		_number(drivetrain.get("clutch_response_per_second"), 8.0) * safe_delta
	)
	if engine_stalled and (gear == GEAR_NEUTRAL or throttle >= 0.1):
		engine_stalled = false
		engine_rpm = idle_rpm

	var free_engine_target := idle_rpm + throttle * (redline_rpm - idle_rpm) * 0.86
	var target_engine_rpm := lerpf(free_engine_target, coupled_rpm, clutch_engagement)
	if burnout_active:
		target_engine_rpm = maxf(target_engine_rpm, redline_rpm * 0.72)
	if not engine_stalled:
		target_engine_rpm = maxf(target_engine_rpm, idle_rpm * 0.82)
	if money_shift:
		target_engine_rpm = maxf(target_engine_rpm, minf(coupled_rpm, mechanical_limit_rpm * 1.15))
	engine_rpm = move_toward(
		engine_rpm,
		0.0 if engine_stalled else target_engine_rpm,
		redline_rpm * _number(drivetrain.get("rpm_response_per_second"), 9.0) * safe_delta
	)
	# A wheel-driven over-rev is a mechanical coupling event, not combustion
	# acceleration, so the ordinary RPM response/limiter cannot smooth it away.
	if money_shift:
		engine_rpm = maxf(engine_rpm, minf(coupled_rpm, mechanical_limit_rpm * 1.15))
	# Standing stall is no longer reachable through raw clutch dumps; only a
	# money-shift can leave the engine in an unhealthy state, and the assisted
	# clutch will re-engage on the next tick.
	var clutch_slip := absf(engine_rpm - coupled_rpm) / maxf(redline_rpm, 1.0)
	var clutch_heat := clutch_slip * clutch_engagement * throttle * _number(drivetrain.get("clutch_heat_per_second"), 0.32)
	var clutch_cooling := (
		_number(drivetrain.get("clutch_cooling_per_second"), 0.06)
		* (1.0 - clampf(clutch_slip * clutch_engagement * throttle * 4.0, 0.0, 1.0))
	)
	clutch_temperature = clampf(
		clutch_temperature
		+ clutch_heat * safe_delta
		- clutch_cooling * safe_delta,
		0.0,
		1.0
	)
	drivetrain_stress = maxf(
		drivetrain_stress - _number(drivetrain.get("stress_recovery_per_second"), 0.018) * safe_delta,
		0.0
	)
	var torque_peak_rpm := _number(drivetrain.get("torque_peak_rpm"), 8500.0)
	var torque_band_rpm := maxf(_number(drivetrain.get("torque_band_rpm"), 5600.0), 500.0)
	var rpm_torque := clampf(1.0 - absf(engine_rpm - torque_peak_rpm) / torque_band_rpm, 0.38, 1.0)
	# Ratio now directly affects wheel leverage; sixth gear can no longer launch
	# almost as strongly as first.
	var gear_torque := 1.16 * ratio_factor
	var redline_cut := clampf((redline_rpm * 1.03 - engine_rpm) / (redline_rpm * 0.08), 0.0, 1.0)
	var shift_torque := 0.12 if shift_torque_cut > 0.0 else 1.0
	var clutch_torque := clutch_engagement * lerpf(1.0, 0.55, clutch_temperature)

	# Longitudinal force: engine output fades with speed and drag rises smoothly.
	# A safety cap remains only to contain invalid/tunnelling states.
	var forward_throttle := throttle
	var falloff_ratio := maxf(_number(config.get("engine_falloff_speed_ratio"), 1.2), 1.0)
	var normalized_speed := speed / maxf(effective_top_speed * falloff_ratio, 0.1)
	var engine_curve := maxf(0.0, 1.0 - normalized_speed * normalized_speed)
	var engine_accel: float = (
		float(parameters.engine_acceleration)
		* engine_curve
		* rpm_torque
		* gear_torque
		* redline_cut
		* shift_torque
		* clutch_torque
		/ sqrt(mass_scale)
	)
	if engine_stalled or gear == GEAR_NEUTRAL:
		engine_accel = 0.0
	var drive_direction := -1.0 if gear == GEAR_REVERSE else (1.0 if gear > 0 else 0.0)
	var requested_drive_accel := (
		drive_direction * forward_throttle * engine_accel
		+ (boost * _number(config.get("boost_acceleration"), 0.0) * engine_curve if gear > 0 else 0.0)
	) * traction
	if burnout_launch_timer > 0.0 and burnout_launch_strength < 0.0:
		requested_drive_accel *= lerpf(1.0, 0.55, -burnout_launch_strength)
	var drive_capacity := (
		GRAVITY
		* grip_scale
		* DRIVE_TRACTION_RESERVE
		/ maxf(_number(config.get("drive_grip_usage"), 0.72), 0.05)
		* traction
	)
	var delivered_drive_accel := signf(requested_drive_accel) * minf(absf(requested_drive_accel), drive_capacity)
	var target_drive_slip := (
		clampf(1.0 - absf(delivered_drive_accel) / absf(requested_drive_accel), 0.0, 1.0)
		if absf(requested_drive_accel) > 0.01
		else 0.0
	)
	if burnout_active:
		delivered_drive_accel = 0.0
		target_drive_slip = maxf(target_drive_slip, clampf(throttle * 0.95, 0.65, 1.0))
	drive_slip = move_toward(
		drive_slip,
		target_drive_slip,
		(8.0 if target_drive_slip > drive_slip else 4.0) * safe_delta
	)
	var longitudinal_accel := delivered_drive_accel
	if burnout_launch_timer > 0.0 and burnout_launch_strength > 0.0 and grounded and throttle >= 0.2:
		longitudinal_accel += (
			_number(drivetrain.get("burnout_launch_acceleration"), 5.0)
			* burnout_launch_strength
			* traction
		)
	var engine_braking_acceleration := 0.0
	if grounded and gear != GEAR_NEUTRAL and not engine_stalled and speed > 0.05:
		engine_braking_acceleration = (
			_number(drivetrain.get("engine_braking_acceleration"), 3.2)
			* ratio_factor
			* clutch_engagement
			* (1.0 - throttle)
			* clampf(engine_rpm / maxf(idle_rpm, 1.0), 0.35, 2.5)
			* traction
		)
		longitudinal_accel -= signf(forward_speed) * engine_braking_acceleration
	if grounded and driveline_shock > 0.0 and speed > 0.05:
		longitudinal_accel -= signf(forward_speed) * _number(drivetrain.get("money_shift_deceleration"), 12.0) * driveline_shock * traction
	if brake > 0.0 and grounded and speed > 0.01:
		longitudinal_accel -= signf(forward_speed) * _number(config.get("brake_deceleration"), 22.0) * brake * surface_brake / sqrt(mass_scale)
	var slope_accel := 0.0
	if grounded:
		slope_accel = -_number(config.get("gravity"), 19.6) * float(contact.slope_forward) * _number(config.get("slope_gravity_scale"), 1.0)
	var handbrake_holding := false
	if grounded and handbrake > 0.0:
		if speed < 0.35:
			var held_slope := move_toward(
				slope_accel,
				0.0,
				handbrake * _number(drivetrain.get("handbrake_hold_acceleration"), 12.0) * surface_brake
			)
			handbrake_holding = absf(slope_accel) > 0.001 and is_zero_approx(held_slope)
			slope_accel = held_slope
		else:
			longitudinal_accel -= signf(forward_speed) * handbrake * _number(drivetrain.get("handbrake_deceleration"), 18.0) * surface_brake / sqrt(mass_scale)
	longitudinal_accel += slope_accel
	longitudinal_accel -= forward_speed * _number(config.get("rolling_drag"), 0.12) * surface_drag
	# Longitudinal weight transfer: braking pushes load forward (helps rotate),
	# throttle pushes load rearward (planted rear, front lifts). Arcade-tuned and
	# soft — uses sqrt() when applied to tire forces so the effect never doubles
	# grip suddenly. Airborne skips it because there is no ground contact.
	if grounded:
		var load_shift := clampf(
			longitudinal_accel / GRAVITY * _number(config.get("longitudinal_load_transfer_gain"), 0.28),
			-0.35,
			0.35
		)
		var target_front_load := 1.0 - load_shift
		var target_rear_load := 1.0 + load_shift
		var load_transfer_rate := _number(config.get("load_response_per_second"), 4.5) * safe_delta
		front_load = clampf(move_toward(front_load, target_front_load, load_transfer_rate), 0.5, 1.5)
		rear_load = clampf(move_toward(rear_load, target_rear_load, load_transfer_rate), 0.5, 1.5)
	else:
		var neutral_rate := _number(config.get("load_response_per_second"), 4.5) * safe_delta
		front_load = clampf(move_toward(front_load, 1.0, neutral_rate), 0.5, 1.5)
		rear_load = clampf(move_toward(rear_load, 1.0, neutral_rate), 0.5, 1.5)
	# Landing no longer multiplicatively cuts forward_speed. The already-tuned
	# traction dip inside _update_contact (landing_grip_multiplier scaled by
	# landing_recovery) handles the short "wobble" without deleting horizontal
	# momentum. Vertical energy becomes chassis_squat for the visual layer.
	if bool(contact.just_landed):
		chassis_squat = maxf(
			chassis_squat,
			clampf(float(contact.landing_impact) / _number(config.get("chassis_squat_impact_scale"), 12.0), 0.0, 1.0)
		)
	chassis_squat = maxf(
		chassis_squat - _number(config.get("chassis_squat_recovery_per_second"), 3.0) * safe_delta,
		0.0
	)
	var speed_before_integration := forward_speed
	forward_speed += longitudinal_accel * safe_delta
	if burnout_active:
		forward_speed = move_toward(
			forward_speed,
			0.0,
			brake * _number(config.get("brake_deceleration"), 22.0) * safe_delta
		)
	if (
		absf(speed_before_integration) > 0.001
		and signf(speed_before_integration) != signf(forward_speed)
		and (brake > 0.0 or handbrake > 0.0 or engine_braking_acceleration > 0.0 or driveline_shock > 0.0)
	):
		forward_speed = 0.0
	var reverse_cap := effective_top_speed * _number(config.get("reverse_speed_ratio"), 0.28)
	forward_speed = clampf(forward_speed, -reverse_cap, effective_top_speed * 1.35)
	speed = absf(forward_speed)
	var travel_sign := signf(forward_speed) if speed > 0.05 else 0.0
	# Tire forces need actual rolling contact. Steering at rest changes only the
	# wheel angle; it cannot manufacture lateral velocity or yaw.
	var motion_authority := clampf(speed / 1.0, 0.0, 1.0)
	# Reverse is a bounded low-speed manoeuvre, not a second drift mode. The
	# signed bicycle/yaw target supplies its arc; front tire force is scaled so
	# the axle can still bite the pavement (players expect the wheel to turn
	# the kart when backing up) without dragging the chassis into a wrong-way
	# spin.
	var directional_tire_authority := (
		_number(config.get("reverse_tire_authority"), 0.55)
		if travel_sign < 0.0
		else 1.0
	)

	# Steering authority decreases progressively with speed but never disappears.
	var speed_ratio := clampf(speed / maxf(effective_top_speed, 0.1), 0.0, 1.0)
	var high_speed_ratio := _number(config.get("high_speed_steering_ratio"), 0.55)
	var steering_speed_scale := lerpf(1.0, high_speed_ratio, speed_ratio)
	var steering_angle := deg_to_rad(
		steer
		* _number(config.get("maximum_steering_degrees"), 31.0)
		* float(parameters.steering_scale)
		* steering_speed_scale
	)
	var surface_steering_authority := clampf(
		sqrt(surface_grip * surface_stability),
		0.18,
		1.15
	)

	# Solid rear axle approximation. Tight turning, braking, and the accessibility
	# assist unload the inside rear. High load resists rotation; excessive unload
	# plus rear drive makes breakaway easier.
	var wheelbase := maxf(_number(config.get("wheelbase"), 2.25), 0.1)
	var turn_demand := clampf(
		absf(steering_angle) * speed * speed / maxf(GRAVITY * wheelbase * 2.0, 0.1),
		0.0,
		1.0
	) * traction * surface_steering_authority
	var unload := turn_demand * _number(config.get("unload_turn_gain"), 0.65)
	unload += brake * absf(steer) * _number(config.get("unload_brake_gain"), 0.18)
	unload += handbrake * absf(steer) * _number(drivetrain.get("handbrake_unload_gain"), 0.3)
	var assist_target := 0.0
	if drift_assist and grounded:
		drift_assist_hold_time += safe_delta
		if drift_assist_hold_time <= _number(config.get("drift_assist_active_seconds"), 0.32):
			assist_target = 1.0
	else:
		drift_assist_hold_time = 0.0
	var assist_rate := (
		_number(config.get("drift_assist_attack_per_second"), 18.0)
		if assist_target > drift_assist_level
		else _number(config.get("drift_assist_release_per_second"), 7.0)
	)
	drift_assist_level = move_toward(drift_assist_level, assist_target, assist_rate * safe_delta)
	if drift_assist_level > 0.0 and speed >= _number(config.get("drift_assist_min_speed"), 7.0) and absf(steer) >= 0.1:
		unload += _number(config.get("unload_drift_assist"), 0.28) * drift_assist_level * absf(steer)
	var target_inside_load := 1.0 - clampf(unload, 0.0, 0.95)
	inside_rear_load = move_toward(
		inside_rear_load,
		target_inside_load,
		_number(config.get("load_response_per_second"), 4.5) * safe_delta
	)

	var front_distance := _number(config.get("front_axle_distance"), wheelbase * 0.5)
	var rear_distance := _number(config.get("rear_axle_distance"), wheelbase * 0.5)
	var safe_speed := maxf(speed, 1.0)
	# Express slip in the current direction of travel. This reverses the front
	# force/yaw sign when backing up while keeping the physical wheel angle intact.
	var front_slip := (
		atan2((lateral_speed + yaw_rate * front_distance) * travel_sign, safe_speed)
		- steering_angle * travel_sign
	)
	var rear_slip := atan2(
		(lateral_speed - yaw_rate * rear_distance) * travel_sign,
		safe_speed
	)
	var front_peak := deg_to_rad(_number(config.get("front_peak_slip_degrees"), 11.0))
	var rear_peak := deg_to_rad(float(parameters.rear_peak_slip_degrees))
	var front_force := (
		_tire_force(front_slip, front_peak, config)
		* grip_scale
		* sqrt(front_load)
		* traction
		* motion_authority
		* directional_tire_authority
	)

	var rear_load_grip := lerpf(0.82, 1.0, inside_rear_load)
	var rear_grip := grip_scale * rear_load_grip * sqrt(rear_load)
	var drive_usage := (
		absf(requested_drive_accel)
		/ maxf(GRAVITY * rear_grip, 0.1)
		* _number(config.get("drive_grip_usage"), 0.72)
	)
	var rear_brake_usage := maxf(
		handbrake * _number(drivetrain.get("handbrake_rear_grip_usage"), 0.96),
		driveline_shock
	)
	var longitudinal_usage := clampf(maxf(drive_usage, rear_brake_usage), 0.0, 0.98)
	var rear_lateral_capacity := sqrt(maxf(0.04, 1.0 - longitudinal_usage * longitudinal_usage))
	var rear_force := (
		_tire_force(rear_slip, rear_peak, config)
		* rear_grip
		* rear_lateral_capacity
		* traction
		* motion_authority
		* directional_tire_authority
	)

	var slip_saturation := clampf(absf(rear_slip) / maxf(rear_peak, 0.001) - 0.35, 0.0, 1.0)
	var throttle_turn_saturation := forward_throttle * absf(steer)
	var drive_saturation := maxf(
		maxf(maxf(1.0 - rear_lateral_capacity, drive_slip), maxf(handbrake, driveline_shock)),
		throttle_turn_saturation
	)
	var unload_saturation := (1.0 - inside_rear_load) * absf(steer)
	var target_saturation := clampf(
		maxf(drive_saturation, maxf(slip_saturation, unload_saturation))
		* float(parameters.rear_saturation_scale),
		0.0,
		1.0
	)
	if burnout_active:
		target_saturation = maxf(target_saturation, clampf(0.55 + burnout_heat * 0.4, 0.0, 1.0))
	var saturation_rate := (
		_number(config.get("saturation_build_rate"), 3.8) * float(parameters.rear_saturation_scale)
		if target_saturation > rear_saturation
		else _number(config.get("saturation_recovery_rate"), 2.2) * float(parameters.rear_recovery_scale)
	)
	rear_saturation = move_toward(rear_saturation, target_saturation, saturation_rate * safe_delta)

	# Sustained full throttle while the rear is already saturated is not an
	# instant scripted spin. Exposure builds over time, first becoming a warning
	# and then adding a bounded destabilizing yaw moment.
	var over_throttle_active := (
		grounded
		and
		forward_throttle >= _number(config.get("overthrottle_threshold"), 0.88)
		and rear_saturation >= _number(config.get("overthrottle_saturation"), 0.55)
		and speed >= _number(config.get("drift_assist_min_speed"), 7.0)
		and absf(steer) >= 0.15
	)
	if over_throttle_active:
		over_throttle_exposure += _number(config.get("overthrottle_build_per_second"), 1.0) * safe_delta
	else:
		over_throttle_exposure = move_toward(
			over_throttle_exposure,
			0.0,
			_number(config.get("overthrottle_recovery_per_second"), 1.4) * safe_delta
		)
	var exposure_cap := _number(config.get("overthrottle_overrotation_seconds"), 1.15) * 1.5
	over_throttle_exposure = clampf(over_throttle_exposure, 0.0, exposure_cap)
	var over_throttle_warning := _number(config.get("overthrottle_warning_seconds"), 0.35)
	if over_throttle_exposure > over_throttle_warning:
		var destabilize_direction := signf(yaw_rate) if absf(yaw_rate) > 0.05 else signf(steer)
		yaw_rate += (
			destabilize_direction
			* (over_throttle_exposure - over_throttle_warning)
			* _number(config.get("overthrottle_yaw_gain"), 1.8)
			* safe_delta
		)
	if driveline_shock > 0.0 and speed > 3.0 and absf(steer) > 0.05:
		yaw_rate += signf(steer) * driveline_shock * _number(drivetrain.get("money_shift_yaw_gain"), 1.1) * safe_delta

	# High inside-wheel load represents axle scrub and resists yaw. Once unloaded,
	# front/rear force imbalance can rotate the kart naturally.
	var rear_lock_resistance := inside_rear_load * absf(steer) * clampf(speed / 12.0, 0.0, 1.0) * 0.45
	var yaw_acceleration := (
		(front_force * front_distance - rear_force * rear_distance)
		* _number(config.get("yaw_acceleration_gain"), 3.4)
		/ mass_scale
	)
	yaw_rate += yaw_acceleration * safe_delta
	# Arcade air control: while grounded the flip charge refills; while airborne
	# the player can nudge yaw with steer and, once per jump, spend the charge on
	# a snappy flip impulse in the steered direction. There is no torque model,
	# no vertical roll and no free forward speed — this is a readability aid, not
	# a simulation of aerial dynamics.
	if grounded:
		air_flip_charge = 1.0
		jump_was_held = false
	else:
		yaw_rate += steer * _number(config.get("air_yaw_authority"), 1.2) * safe_delta
		if jump_pressed and not jump_was_held and air_flip_charge > 0.0:
			var flip_dir := signf(steer) if absf(steer) >= 0.05 else signf(yaw_rate)
			if flip_dir == 0.0:
				flip_dir = 1.0
			yaw_rate += flip_dir * _number(config.get("air_flip_impulse"), 2.4) * air_flip_charge
			air_flip_charge = 0.0
		jump_was_held = jump_pressed
	# Kinematic yaw target: same direction the tire slip would suggest, but
	# without the coupling to actual side force. In reverse the front-tire
	# force is deliberately capped (`reverse_tire_authority`) to preserve the
	# correct geometry — but that leaves the kart feeling like the wheel does
	# nothing. `reverse_yaw_boost` amplifies the kinematic target so backing up
	# with the wheel turned still visibly rotates the kart.
	var reverse_boost := (
		_number(config.get("reverse_yaw_boost"), 2.4)
		if travel_sign < 0.0
		else 1.0
	)
	var normal_yaw_target := (
		steer
		* forward_speed
		/ wheelbase
		* tan(deg_to_rad(_number(config.get("normal_steering_degrees"), 10.0)))
		* float(parameters.steering_scale)
		* surface_steering_authority
		* (1.0 - rear_lock_resistance)
		* reverse_boost
	)
	var max_yaw := _number(config.get("maximum_yaw_rate"), 2.4)
	normal_yaw_target = clampf(normal_yaw_target, -max_yaw, max_yaw)
	yaw_rate = move_toward(
		yaw_rate,
		normal_yaw_target,
		_number(config.get("normal_yaw_assist"), 3.2) * (1.0 - rear_saturation) * safe_delta * traction
	)
	var yaw_damping := (
		lerpf(
			_number(config.get("grip_yaw_damping"), 2.3),
			_number(config.get("slide_yaw_damping"), 0.35),
			rear_saturation
		)
		if grounded
		else _number(config.get("air_yaw_damping"), 0.45)
	)
	if grounded:
		yaw_damping *= clampf(surface_stability, 0.12, 1.25)
	yaw_rate *= maxf(0.0, 1.0 - yaw_damping * safe_delta)
	yaw_rate = clampf(yaw_rate, -max_yaw * 1.25, max_yaw * 1.25)

	lateral_speed += (
		(front_force + rear_force)
		* _number(config.get("lateral_acceleration_gain"), 8.5)
		/ mass_scale
		* safe_delta
	)
	var lateral_damping := (
		lerpf(
			_number(config.get("grip_lateral_damping"), 3.6),
			_number(config.get("slide_lateral_damping"), 0.2),
			rear_saturation
		)
		if grounded
		else _number(config.get("air_lateral_damping"), 0.08)
	)
	if grounded:
		lateral_damping *= clampf(surface_stability * sqrt(surface_grip), 0.08, 1.25)
	lateral_speed *= maxf(0.0, 1.0 - lateral_damping * safe_delta)

	var signed_body_angle := rad_to_deg(atan2(lateral_speed * travel_sign, maxf(speed, 0.1)))
	var body_angle := absf(signed_body_angle)
	var metrics := {
		"speed": speed,
		"body_angle_degrees": body_angle,
		"signed_body_angle_degrees": signed_body_angle,
		"rear_saturation": rear_saturation,
		"drive_slip": drive_slip,
		"gear": gear,
		"engine_rpm": engine_rpm,
		"manual_transmission": manual_transmission,
		"transmission_mode": transmission_mode,
		"clutch_engagement": clutch_engagement,
		"clutch_temperature": clutch_temperature,
		"engine_stalled": engine_stalled,
		"engine_braking_acceleration": engine_braking_acceleration,
		"drivetrain_stress": drivetrain_stress,
		"driveline_shock": driveline_shock,
		"money_shift": money_shift,
		"shift_rejected": shift_rejected,
		"shift_rejected_reason": shift_rejected_reason,
		"handbrake_force": handbrake,
		"handbrake_holding": handbrake_holding,
		"burnout_active": burnout_active,
		"burnout_heat": burnout_heat,
		"burnout_ready": burnout_ready,
		"burnout_overheated": burnout_overheated,
		"burnout_launch_timer": burnout_launch_timer,
		"burnout_launch_strength": burnout_launch_strength,
		"burnout_launch_awarded": burnout_launch_awarded,
		"shift_cooldown": shift_cooldown,
		"shift_torque_cut": shift_torque_cut,
		"gear_changed": gear_changed,
		"yaw_rate": yaw_rate,
		"over_throttle_exposure": over_throttle_exposure,
		"drift_assist_level": drift_assist_level,
		"drift_assist_hold_time": drift_assist_hold_time,
	}
	var classified := classify_state(state, metrics, config, safe_delta)
	if not grounded:
		classified = {
			"handling_state": STATE_AIRBORNE,
			"candidate_state": STATE_AIRBORNE,
			"state_time": float(contact.air_time),
			"transition_time": 0.0,
		}
	elif float(contact.landing_recovery) > 0.0:
		classified = {
			"handling_state": STATE_LANDING_RECOVERY,
			"candidate_state": STATE_LANDING_RECOVERY,
			"state_time": _number(config.get("landing_recovery_seconds"), 0.32) - float(contact.landing_recovery),
			"transition_time": 0.0,
		}

	return {
		"forward_speed": forward_speed,
		"lateral_speed": lateral_speed,
		"yaw_rate": yaw_rate,
		"inside_rear_load": inside_rear_load,
		"front_load": front_load,
		"rear_load": rear_load,
		"rear_saturation": rear_saturation,
		"drive_slip": drive_slip,
		"gear": gear,
		"engine_rpm": engine_rpm,
		"manual_transmission": manual_transmission,
		"transmission_mode": transmission_mode,
		"clutch_engagement": clutch_engagement,
		"clutch_temperature": clutch_temperature,
		"clutch_slip_rpm": absf(engine_rpm - coupled_rpm),
		"engine_stalled": engine_stalled,
		"engine_braking_acceleration": engine_braking_acceleration,
		"drivetrain_stress": drivetrain_stress,
		"driveline_shock": driveline_shock,
		"money_shift": money_shift,
		"shift_rejected": shift_rejected,
		"shift_rejected_reason": shift_rejected_reason,
		"handbrake_force": handbrake,
		"handbrake_holding": handbrake_holding,
		"burnout_active": burnout_active,
		"burnout_heat": burnout_heat,
		"burnout_ready": burnout_ready,
		"burnout_overheated": burnout_overheated,
		"burnout_launch_timer": burnout_launch_timer,
		"burnout_launch_strength": burnout_launch_strength,
		"burnout_launch_awarded": burnout_launch_awarded,
		"shift_cooldown": shift_cooldown,
		"shift_torque_cut": shift_torque_cut,
		"gear_changed": gear_changed,
		"over_throttle_exposure": over_throttle_exposure,
		"drift_assist_level": drift_assist_level,
		"drift_assist_hold_time": drift_assist_hold_time,
		"handling_state": classified.handling_state,
		"candidate_state": classified.candidate_state,
		"state_time": classified.state_time,
		"transition_time": classified.transition_time,
		"grounded": grounded,
		"air_time": float(contact.air_time),
		"landing_recovery": float(contact.landing_recovery),
		"landing_impact": float(contact.landing_impact),
		"chassis_squat": chassis_squat,
		"air_flip_charge": air_flip_charge,
		"jump_was_held": jump_was_held,
		"slope_degrees": float(contact.slope_degrees),
		"slope_forward": float(contact.slope_forward),
		"traction_multiplier": traction,
		"invalid_recovered": recovered,
		"input_rejected": input_rejected,
		"longitudinal_acceleration": longitudinal_accel,
		"steering_angle_degrees": rad_to_deg(steering_angle),
		"body_angle_degrees": body_angle,
		"front_slip_degrees": rad_to_deg(front_slip),
		"rear_slip_degrees": rad_to_deg(rear_slip),
		"front_lateral_force": front_force,
		"rear_lateral_force": rear_force,
		"rear_lateral_capacity": rear_lateral_capacity,
		"engine_curve": engine_curve,
		"effective_top_speed": effective_top_speed,
	}


static func _update_contact(
	state: Dictionary,
	context: Variant,
	config: Dictionary,
	delta: float,
) -> Dictionary:
	var contact: Dictionary = context if context is Dictionary else {}
	var was_grounded := bool(state.get("grounded", true))
	var grounded := bool(contact.get("grounded", true))
	var previous_air_time := maxf(_number(state.get("air_time"), 0.0), 0.0)
	var air_time := 0.0 if grounded else previous_air_time + delta
	var landing_recovery := maxf(_number(state.get("landing_recovery"), 0.0) - delta, 0.0)
	var landing_impact := _number(state.get("landing_impact"), 0.0) if landing_recovery > 0.0 else 0.0
	var just_landed := false
	if grounded and not was_grounded and previous_air_time >= _number(config.get("minimum_air_time"), 0.08):
		just_landed = true
		landing_recovery = _number(config.get("landing_recovery_seconds"), 0.32)
		landing_impact = maxf(-_number(contact.get("vertical_speed"), 0.0), 0.0)
	var recovery_total := maxf(_number(config.get("landing_recovery_seconds"), 0.32), 0.01)
	var recovery_ratio := clampf(landing_recovery / recovery_total, 0.0, 1.0)
	var traction := 0.0 if not grounded else lerpf(1.0, _number(config.get("landing_grip_multiplier"), 0.62), recovery_ratio)
	return {
		"grounded": grounded,
		"air_time": air_time,
		"landing_recovery": landing_recovery,
		"landing_impact": landing_impact,
		"just_landed": just_landed,
		"traction": traction,
		"slope_degrees": clampf(_number(contact.get("slope_degrees"), 0.0), 0.0, 89.0),
		"slope_forward": clampf(_number(contact.get("slope_forward"), 0.0), -1.0, 1.0),
	}


static func classify_state(current: Dictionary, metrics: Dictionary, config: Dictionary, delta: float) -> Dictionary:
	var current_name := String(current.get("handling_state", STATE_GRIP))
	var state_time := maxf(_number(current.get("state_time"), 0.0), 0.0)
	var transition_time := maxf(_number(current.get("transition_time"), 0.0), 0.0)
	var speed := maxf(_number(metrics.get("speed"), 0.0), 0.0)
	var angle := absf(_number(metrics.get("body_angle_degrees"), 0.0))
	var saturation := clampf(_number(metrics.get("rear_saturation"), 0.0), 0.0, 1.0)
	var yaw := absf(_number(metrics.get("yaw_rate"), 0.0))
	var over_throttle_exposure := maxf(_number(metrics.get("over_throttle_exposure"), 0.0), 0.0)

	var candidate := STATE_GRIP
	if current_name == STATE_SPIN_RECOVERY:
		if state_time < _number(config.get("spin_recovery_min_seconds"), 0.4):
			candidate = STATE_SPIN_RECOVERY
		elif angle >= _number(config.get("rotation_angle_degrees"), 6.0):
			candidate = STATE_ROTATION
	elif (
		angle >= _number(config.get("overrotation_angle_degrees"), 58.0)
		or yaw > _number(config.get("maximum_yaw_rate"), 2.4)
		or over_throttle_exposure >= _number(config.get("overthrottle_overrotation_seconds"), 1.15)
	):
		candidate = STATE_OVERROTATION
	elif (
		speed >= _number(config.get("drift_assist_min_speed"), 7.0)
		and angle >= _number(config.get("controlled_slide_min_degrees"), 10.0)
		and angle <= _number(config.get("controlled_slide_max_degrees"), 42.0)
		and saturation >= _number(config.get("controlled_saturation"), 0.35)
		and yaw <= _number(config.get("controlled_yaw_rate_max"), 2.2)
	):
		candidate = STATE_CONTROLLED_SLIDE
	elif (
		angle >= _number(config.get("rotation_angle_degrees"), 6.0)
		or (
			saturation >= _number(config.get("rotation_saturation"), 0.25)
			and angle >= _number(config.get("rotation_angle_degrees"), 6.0) * 0.5
		)
	):
		candidate = STATE_ROTATION

	if current_name == STATE_OVERROTATION and candidate == STATE_OVERROTATION and state_time + delta >= _number(config.get("overrotation_to_spin_seconds"), 0.35):
		candidate = STATE_SPIN_RECOVERY

	if candidate == current_name:
		state_time += delta
		transition_time = 0.0
	else:
		transition_time += delta
		if transition_time >= _number(config.get("state_entry_seconds"), 0.06) or candidate == STATE_SPIN_RECOVERY:
			current_name = candidate
			state_time = 0.0
			transition_time = 0.0

	return {
		"handling_state": current_name,
		"candidate_state": candidate,
		"state_time": state_time,
		"transition_time": transition_time,
	}


static func _tire_force(slip_angle: float, peak_angle: float, config: Dictionary) -> float:
	var normalized := absf(slip_angle) / maxf(peak_angle, 0.001)
	var magnitude := normalized
	if normalized > 1.0:
		magnitude = maxf(
			_number(config.get("post_peak_grip"), 0.45),
			1.0 - (normalized - 1.0) * _number(config.get("tire_falloff"), 0.32)
		)
	return -signf(slip_angle) * clampf(magnitude, 0.0, 1.0)


static func _bounded_control(value: Variant, minimum: float, maximum: float) -> float:
	if not (value is int or value is float) or not is_finite(float(value)):
		return 0.0
	return clampf(float(value), minimum, maximum)


static func _number(value: Variant, fallback: float) -> float:
	if (value is int or value is float) and is_finite(float(value)):
		return float(value)
	return fallback


static func _gear_ratio(gear: int, ratios: Array, reverse_ratio: float) -> float:
	if gear == GEAR_REVERSE:
		return reverse_ratio
	if gear == GEAR_NEUTRAL or ratios.is_empty():
		return 0.0
	return float(ratios[clampi(gear, 1, ratios.size()) - 1])


static func _state_is_finite(state: Dictionary) -> bool:
	for key in ["forward_speed", "lateral_speed", "yaw_rate", "inside_rear_load", "front_load", "rear_load", "rear_saturation", "drive_slip", "gear", "engine_rpm", "clutch_engagement", "clutch_temperature", "drivetrain_stress", "driveline_shock", "handbrake_force", "burnout_heat", "burnout_launch_timer", "burnout_launch_strength", "shift_cooldown", "shift_torque_cut", "over_throttle_exposure", "drift_assist_level", "drift_assist_hold_time", "state_time", "transition_time", "air_time", "landing_recovery", "landing_impact", "chassis_squat", "air_flip_charge", "slope_degrees"]:
		var value: Variant = state.get(key)
		if not (value is int or value is float) or not is_finite(float(value)):
			return false
	return true
