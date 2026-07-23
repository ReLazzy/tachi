extends RefCounted

const InputFrame = preload("res://scripts/input/input_frame.gd")

const PHASE_OFF := "OFF"
const PHASE_ENTRY := "ENTRY"
const PHASE_HOLD := "HOLD"
const PHASE_DANGER := "DANGER"


static func initial_state() -> Dictionary:
	return {
		"active": false,
		"phase": PHASE_OFF,
		"target_throttle": 0.0,
		"green_half_width": 0.0,
		"quality": 0.0,
		"inside_throttle_zone": false,
		"reason": "",
		"speed_quality": 0.0,
		"angle_quality": 0.0,
		"saturation_quality": 0.0,
		"yaw_quality": 0.0,
		"throttle_quality": 0.0,
		"countersteer_quality": 0.0,
	}


static func evaluate(
	metrics: Dictionary,
	controls: Dictionary,
	surface_modifiers: Dictionary,
	flow_config: Dictionary,
	physics_config: Dictionary,
) -> Dictionary:
	var result := initial_state()
	var frame := controls if InputFrame.is_valid(controls) else InputFrame.neutral()
	var state := String(metrics.get("handling_state", "GRIP"))
	var speed := absf(_number(metrics.get("forward_speed"), 0.0))
	var minimum_speed := _number(flow_config.get("minimum_speed"), 7.0)
	var exposure := maxf(_number(metrics.get("over_throttle_exposure"), 0.0), 0.0)
	var warning_seconds := _number(physics_config.get("overthrottle_warning_seconds"), 0.35)
	var phase := PHASE_OFF
	if state == "OVERROTATION" or exposure >= warning_seconds:
		phase = PHASE_DANGER
	elif state == "ROTATION":
		phase = PHASE_ENTRY
	elif state == "CONTROLLED_SLIDE":
		phase = PHASE_HOLD
	if phase == PHASE_OFF or speed < minimum_speed:
		return result

	var angle := absf(_number(metrics.get("body_angle_degrees"), 0.0))
	var signed_angle := _number(metrics.get("signed_body_angle_degrees"), angle)
	var saturation := clampf(_number(metrics.get("rear_saturation"), 0.0), 0.0, 1.0)
	var yaw := absf(_number(metrics.get("yaw_rate"), 0.0))
	var rear_slip := absf(_number(metrics.get("rear_slip_degrees"), 0.0))
	var throttle := clampf(_number(frame.get("throttle"), 0.0), 0.0, 1.0)
	var steer := clampf(_number(frame.get("steer"), 0.0), -1.0, 1.0)
	var ideal_angle := _number(flow_config.get("ideal_angle_degrees"), 12.0)
	var angle_tolerance := maxf(_number(flow_config.get("angle_tolerance_degrees"), 8.0), 0.1)
	var ideal_saturation := _number(flow_config.get("ideal_saturation"), 0.6)
	var saturation_tolerance := maxf(_number(flow_config.get("saturation_tolerance"), 0.45), 0.05)
	var maximum_yaw := maxf(_number(physics_config.get("controlled_yaw_rate_max"), 2.2), 0.1)
	var surface_grip := clampf(_number(surface_modifiers.get("grip_multiplier"), 1.0), 0.1, 2.0)
	var overrotation_seconds := maxf(
		_number(physics_config.get("overthrottle_overrotation_seconds"), 1.15),
		warning_seconds + 0.01
	)

	var speed_quality := clampf((speed - minimum_speed) / 6.0, 0.0, 1.0)
	var angle_quality := _centered_quality(angle, ideal_angle, angle_tolerance)
	var saturation_quality := _centered_quality(saturation, ideal_saturation, saturation_tolerance)
	var yaw_quality := clampf(1.0 - yaw / maximum_yaw, 0.0, 1.0)
	var exposure_ratio := clampf(exposure / overrotation_seconds, 0.0, 1.0)

	var target := _number(flow_config.get("ideal_throttle"), 0.62)
	target += clampf((ideal_saturation - saturation) / saturation_tolerance, -1.0, 1.0) * 0.13
	target += clampf((ideal_angle - angle) / angle_tolerance, -1.0, 1.0) * 0.10
	target -= clampf(yaw / maximum_yaw, 0.0, 1.0) * 0.08
	target -= clampf(1.0 - surface_grip, 0.0, 0.9) * 0.16
	target -= exposure_ratio * 0.24
	if phase == PHASE_ENTRY and rear_slip < ideal_angle * 0.7:
		target += 0.04
	if phase == PHASE_DANGER:
		target -= 0.10
	target = clampf(target, 0.18, 0.90)

	var stability := pow(
		maxf(speed_quality, 0.001)
		* maxf(angle_quality, 0.001)
		* maxf(saturation_quality, 0.001)
		* maxf(yaw_quality, 0.001),
		0.25
	)
	var half_width := lerpf(0.055, 0.15, stability)
	if phase == PHASE_DANGER:
		half_width = minf(half_width, 0.06)
	var throttle_quality := exp(-pow(throttle - target, 2.0) / (2.0 * pow(maxf(half_width, 0.02), 2.0)))
	var countersteer_quality := 0.65
	if absf(steer) >= 0.05 and absf(signed_angle) >= 1.0:
		countersteer_quality = 1.0 if signf(steer) != signf(signed_angle) else 0.45
	var exposure_quality := 1.0 - exposure_ratio
	var quality := pow(
		maxf(speed_quality, 0.001)
		* maxf(angle_quality, 0.001)
		* maxf(saturation_quality, 0.001)
		* maxf(yaw_quality, 0.001)
		* maxf(throttle_quality, 0.001)
		* maxf(countersteer_quality, 0.001),
		1.0 / 6.0
	) * exposure_quality

	result.active = true
	result.phase = phase
	result.target_throttle = target
	result.green_half_width = half_width
	result.quality = clampf(quality, 0.0, 1.0)
	result.inside_throttle_zone = absf(throttle - target) <= half_width
	result.speed_quality = speed_quality
	result.angle_quality = angle_quality
	result.saturation_quality = saturation_quality
	result.yaw_quality = yaw_quality
	result.throttle_quality = throttle_quality
	result.countersteer_quality = countersteer_quality
	result.reason = _reason_for(
		phase,
		throttle,
		target,
		half_width,
		angle,
		ideal_angle,
		saturation,
		ideal_saturation,
		yaw,
		maximum_yaw,
		exposure_ratio
	)
	return result


static func _reason_for(
	phase: String,
	throttle: float,
	target: float,
	width: float,
	angle: float,
	ideal_angle: float,
	saturation: float,
	ideal_saturation: float,
	yaw: float,
	maximum_yaw: float,
	exposure_ratio: float,
) -> String:
	if phase == PHASE_DANGER or exposure_ratio > 0.3:
		return "Снизь газ: задняя ось перегружена и угол растёт"
	if yaw > maximum_yaw * 0.75:
		return "Стабилизируй yaw контррулём, затем дозируй газ"
	if saturation > ideal_saturation + 0.18:
		return "Задняя ось пересыщена — немного отпусти газ"
	if saturation < ideal_saturation - 0.18 or angle < ideal_angle * 0.65:
		return "Вход неглубокий — добавь перенос веса или немного газа"
	if throttle < target - width:
		return "Добавь газ до динамической зоны"
	if throttle > target + width:
		return "Уменьши газ до динамической зоны"
	return "Газ в зоне; удерживай угол и контрруль"


static func _centered_quality(value: float, ideal: float, tolerance: float) -> float:
	return clampf(1.0 - absf(value - ideal) / maxf(tolerance, 0.001), 0.0, 1.0)


static func _number(value: Variant, fallback: float) -> float:
	if (value is int or value is float) and is_finite(float(value)):
		return float(value)
	return fallback
