extends RefCounted

# Pure style/reward layer. It observes physical outcomes; it never creates a
# drift or changes tire forces. Its only gameplay output is earned boost charge.

const InputFrame = preload("res://scripts/input/input_frame.gd")

const RANK_D := "D"
const RANK_C := "C"
const RANK_B := "B"
const RANK_A := "A"
const RANK_S := "S"
const RANK_SS := "SS"
const RANK_SSS := "SSS"


static func initial_state() -> Dictionary:
	return {
		"score": 0.0,
		"style_meter": 0.0,
		"combo_multiplier": 1.0,
		"rank": RANK_D,
		"quality": 0.0,
		"chain_seconds": 0.0,
		"chain_flow": 0.0,
		"time_since_quality": 0.0,
		"boost_charge": 0.0,
		"boost_active": false,
		"bonus_awarded": 0.0,
		"over_throttle_warning": false,
		"last_handling_state": "GRIP",
	}


static func step(
	current: Dictionary,
	controls: Dictionary,
	metrics: Dictionary,
	surface_modifiers: Dictionary,
	flow_config: Dictionary,
	physics_config: Dictionary,
	delta: float,
) -> Dictionary:
	var safe_delta := clampf(delta if is_finite(delta) else 0.0, 0.0, 0.05)
	var state := current.duplicate(true) if _state_is_finite(current) else initial_state()
	var frame := controls if InputFrame.is_valid(controls) else InputFrame.neutral()
	var handling_state := String(metrics.get("handling_state", "GRIP"))
	var previous_handling_state := String(state.get("last_handling_state", "GRIP"))
	var drivetrain_fault := bool(metrics.get("money_shift", false))
	var controlled := handling_state == "CONTROLLED_SLIDE" and not drivetrain_fault
	var throttle := _bounded(frame.get("throttle"), 0.0, 1.0)
	var steer := _bounded(frame.get("steer"), -1.0, 1.0)
	var speed := absf(_number(metrics.get("forward_speed"), 0.0))
	var angle := absf(_number(metrics.get("body_angle_degrees"), 0.0))
	var signed_angle := _number(metrics.get("signed_body_angle_degrees"), angle)
	var saturation := clampf(_number(metrics.get("rear_saturation"), 0.0), 0.0, 1.0)
	var yaw := absf(_number(metrics.get("yaw_rate"), 0.0))
	var exposure := maxf(_number(metrics.get("over_throttle_exposure"), 0.0), 0.0)
	var warning_seconds := _number(physics_config.get("overthrottle_warning_seconds"), 0.35)
	var overrotation_seconds := maxf(
		_number(physics_config.get("overthrottle_overrotation_seconds"), 1.15),
		warning_seconds + 0.01
	)
	var over_throttle_warning := exposure >= warning_seconds

	var speed_quality := clampf(
		(speed - _number(flow_config.get("minimum_speed"), 7.0)) / 6.0,
		0.0,
		1.0
	)
	var angle_quality := _centered_quality(
		angle,
		_number(flow_config.get("ideal_angle_degrees"), 24.0),
		_number(flow_config.get("angle_tolerance_degrees"), 20.0)
	)
	var saturation_quality := _centered_quality(
		saturation,
		_number(flow_config.get("ideal_saturation"), 0.6),
		_number(flow_config.get("saturation_tolerance"), 0.45)
	)
	var throttle_quality := _centered_quality(
		maxf(throttle, 0.0),
		_number(flow_config.get("ideal_throttle"), 0.62),
		_number(flow_config.get("throttle_tolerance"), 0.45)
	)
	var yaw_quality := clampf(
		1.0 - yaw / maxf(_number(physics_config.get("controlled_yaw_rate_max"), 2.2), 0.1),
		0.0,
		1.0
	)
	var countersteer_quality := 0.65
	if absf(steer) >= 0.05 and absf(signed_angle) >= 1.0:
		countersteer_quality = 1.0 if signf(steer) != signf(signed_angle) else 0.45
	var exposure_quality := clampf(
		1.0 - maxf(0.0, exposure - warning_seconds) / (overrotation_seconds - warning_seconds),
		0.0,
		1.0
	)
	var quality := 0.0
	if controlled:
		var quality_product := (
			maxf(speed_quality, 0.001)
			* maxf(angle_quality, 0.001)
			* maxf(saturation_quality, 0.001)
			* maxf(throttle_quality, 0.001)
			* maxf(yaw_quality, 0.001)
			* maxf(countersteer_quality, 0.001)
		)
		quality = pow(quality_product, 1.0 / 6.0) * exposure_quality

	var score := maxf(_number(state.get("score"), 0.0), 0.0)
	var style_meter := clampf(_number(state.get("style_meter"), 0.0), 0.0, 100.0)
	var combo := clampf(
		_number(state.get("combo_multiplier"), 1.0),
		1.0,
		_number(flow_config.get("combo_maximum"), 5.0)
	)
	var chain_seconds := maxf(_number(state.get("chain_seconds"), 0.0), 0.0)
	var chain_flow := maxf(_number(state.get("chain_flow"), 0.0), 0.0)
	var time_since_quality := maxf(_number(state.get("time_since_quality"), 0.0), 0.0)
	var boost_charge := clampf(
		_number(state.get("boost_charge"), 0.0),
		0.0,
		_number(flow_config.get("boost_capacity"), 100.0)
	)
	var bonus_awarded := 0.0
	var surface_flow := maxf(_number(surface_modifiers.get("flow_multiplier"), 1.0), 0.05)

	if controlled and quality > 0.0:
		time_since_quality = 0.0
		var base_gain := _number(flow_config.get("points_per_second"), 120.0) * quality * surface_flow * safe_delta
		score += base_gain * combo
		combo = minf(
			combo + _number(flow_config.get("combo_gain_per_second"), 0.55) * quality * safe_delta,
			_number(flow_config.get("combo_maximum"), 5.0)
		)
		style_meter = minf(
			style_meter + _number(flow_config.get("style_gain_per_second"), 28.0) * quality * surface_flow * safe_delta,
			100.0
		)
		chain_seconds += safe_delta
		chain_flow += _number(flow_config.get("style_gain_per_second"), 28.0) * quality * surface_flow * safe_delta
	else:
		time_since_quality += safe_delta
		combo = move_toward(combo, 1.0, _number(flow_config.get("combo_decay_per_second"), 0.5) * safe_delta)
		var decay_scale := 2.0 if handling_state in ["OVERROTATION", "SPIN_RECOVERY"] else 1.0
		if time_since_quality >= _number(flow_config.get("style_decay_delay_seconds"), 1.5):
			style_meter = move_toward(
				style_meter,
				0.0,
				_number(flow_config.get("style_decay_per_second"), 7.0) * decay_scale * safe_delta
			)

	if previous_handling_state == "CONTROLLED_SLIDE" and not controlled:
		if chain_seconds >= _number(flow_config.get("clean_exit_minimum_seconds"), 0.7) and handling_state in ["GRIP", "ROTATION"]:
			bonus_awarded = chain_flow * _number(flow_config.get("boost_conversion"), 0.7)
			boost_charge = minf(
				boost_charge + bonus_awarded,
				_number(flow_config.get("boost_capacity"), 100.0)
			)
		chain_seconds = 0.0
		chain_flow = 0.0
	if drivetrain_fault:
		quality = 0.0
		combo = 1.0
		chain_seconds = 0.0
		chain_flow = 0.0

	var boost_requested: bool = bool(frame.boost)
	var boost_active: bool = (
		boost_requested
		and boost_charge >= _number(flow_config.get("boost_minimum_activation"), 5.0)
	)
	if boost_active:
		boost_charge = move_toward(
			boost_charge,
			0.0,
			_number(flow_config.get("boost_spend_per_second"), 32.0) * safe_delta
		)

	return {
		"score": score,
		"style_meter": style_meter,
		"combo_multiplier": combo,
		"rank": _rank_for_meter(style_meter, flow_config),
		"quality": quality,
		"chain_seconds": chain_seconds,
		"chain_flow": chain_flow,
		"time_since_quality": time_since_quality,
		"boost_charge": boost_charge,
		"boost_active": boost_active,
		"bonus_awarded": bonus_awarded,
		"over_throttle_warning": over_throttle_warning,
		"last_handling_state": handling_state,
	}


static func _rank_for_meter(meter: float, config: Dictionary) -> String:
	if meter >= _number(config.get("rank_sss_meter"), 92.0):
		return RANK_SSS
	if meter >= _number(config.get("rank_ss_meter"), 80.0):
		return RANK_SS
	if meter >= _number(config.get("rank_s_meter"), 64.0):
		return RANK_S
	if meter >= _number(config.get("rank_a_meter"), 48.0):
		return RANK_A
	if meter >= _number(config.get("rank_b_meter"), 32.0):
		return RANK_B
	if meter >= _number(config.get("rank_c_meter"), 18.0):
		return RANK_C
	return RANK_D


static func _centered_quality(value: float, ideal: float, tolerance: float) -> float:
	return clampf(1.0 - absf(value - ideal) / maxf(tolerance, 0.001), 0.0, 1.0)


static func _bounded(value: Variant, minimum: float, maximum: float) -> float:
	if not (value is int or value is float) or not is_finite(float(value)):
		return 0.0
	return clampf(float(value), minimum, maximum)


static func _number(value: Variant, fallback: float) -> float:
	if (value is int or value is float) and is_finite(float(value)):
		return float(value)
	return fallback


static func _state_is_finite(state: Dictionary) -> bool:
	for key in ["score", "style_meter", "combo_multiplier", "quality", "chain_seconds", "chain_flow", "time_since_quality", "boost_charge", "bonus_awarded"]:
		var value: Variant = state.get(key)
		if not (value is int or value is float) or not is_finite(float(value)):
			return false
	return true
