extends RefCounted

# Pure canonicalization, validation, and source-shape migration helpers. This
# script intentionally has no global class_name dependency.

const FORMAT_VERSION := 1
const STAT_KEYS := ["weight", "acceleration", "top_speed", "grip", "handling", "drift"]
const MAX_ID_LENGTH := 64
const MAX_TEXT_LENGTH := 512
const MAX_REPLAY_FRAMES := 60 * 180
const PHYSICS_RANGES := {
	"wheelbase": [1.0, 4.0],
	"front_axle_distance": [0.2, 3.0],
	"rear_axle_distance": [0.2, 3.0],
	"maximum_steering_degrees": [5.0, 60.0],
	"normal_steering_degrees": [2.0, 30.0],
	"high_speed_steering_ratio": [0.1, 1.0],
	"front_peak_slip_degrees": [2.0, 30.0],
	"rear_peak_slip_degrees": [2.0, 30.0],
	"post_peak_grip": [0.05, 1.0],
	"tire_falloff": [0.01, 2.0],
	"engine_falloff_speed_ratio": [1.0, 3.0],
	"rolling_drag": [0.0, 2.0],
	"brake_deceleration": [1.0, 60.0],
	"reverse_speed_ratio": [0.05, 0.75],
	"reverse_tire_authority": [0.05, 1.5],
	"reverse_yaw_boost": [0.5, 6.0],
	"drive_grip_usage": [0.05, 2.0],
	"unload_turn_gain": [0.0, 2.0],
	"unload_brake_gain": [0.0, 1.0],
	"unload_drift_assist": [0.0, 1.0],
	"load_response_per_second": [0.1, 30.0],
	"longitudinal_load_transfer_gain": [0.0, 1.0],
	"drift_assist_min_speed": [0.0, 30.0],
	"saturation_build_rate": [0.1, 30.0],
	"saturation_recovery_rate": [0.1, 30.0],
	"lateral_acceleration_gain": [0.1, 30.0],
	"yaw_acceleration_gain": [0.1, 20.0],
	"maximum_yaw_rate": [0.1, 8.0],
	"normal_yaw_assist": [0.0, 20.0],
	"grip_yaw_damping": [0.0, 20.0],
	"slide_yaw_damping": [0.0, 20.0],
	"grip_lateral_damping": [0.0, 20.0],
	"slide_lateral_damping": [0.0, 20.0],
	"rotation_angle_degrees": [1.0, 30.0],
	"controlled_slide_min_degrees": [2.0, 45.0],
	"controlled_slide_max_degrees": [5.0, 70.0],
	"overrotation_angle_degrees": [20.0, 89.0],
	"rotation_saturation": [0.0, 1.0],
	"controlled_saturation": [0.0, 1.0],
	"controlled_yaw_rate_max": [0.1, 8.0],
	"state_entry_seconds": [0.0, 1.0],
	"overrotation_to_spin_seconds": [0.05, 3.0],
	"spin_recovery_min_seconds": [0.05, 3.0],
	"overthrottle_threshold": [0.5, 1.0],
	"overthrottle_saturation": [0.0, 1.0],
	"overthrottle_build_per_second": [0.1, 10.0],
	"overthrottle_recovery_per_second": [0.1, 10.0],
	"overthrottle_warning_seconds": [0.05, 3.0],
	"overthrottle_overrotation_seconds": [0.1, 5.0],
	"overthrottle_yaw_gain": [0.0, 10.0],
	"boost_acceleration": [0.0, 30.0],
	"drift_assist_active_seconds": [0.05, 1.0],
	"drift_assist_attack_per_second": [1.0, 60.0],
	"drift_assist_release_per_second": [1.0, 60.0],
	"gravity": [1.0, 40.0],
	"slope_gravity_scale": [0.0, 2.0],
	"air_yaw_damping": [0.0, 10.0],
	"air_yaw_authority": [0.0, 10.0],
	"air_flip_impulse": [0.0, 10.0],
	"air_lateral_damping": [0.0, 10.0],
	"minimum_air_time": [0.01, 2.0],
	"landing_recovery_seconds": [0.01, 3.0],
	"landing_grip_multiplier": [0.05, 1.0],
	"chassis_squat_impact_scale": [1.0, 50.0],
	"chassis_squat_recovery_per_second": [0.1, 20.0],
}
const FLOW_RANGES := {
	"minimum_speed": [0.0, 50.0],
	"ideal_angle_degrees": [1.0, 60.0],
	"angle_tolerance_degrees": [1.0, 60.0],
	"ideal_saturation": [0.0, 1.0],
	"saturation_tolerance": [0.05, 1.0],
	"ideal_throttle": [0.0, 1.0],
	"throttle_tolerance": [0.05, 1.0],
	"points_per_second": [1.0, 1000.0],
	"combo_gain_per_second": [0.0, 10.0],
	"combo_decay_per_second": [0.0, 10.0],
	"combo_maximum": [1.0, 20.0],
	"style_gain_per_second": [1.0, 200.0],
	"style_decay_per_second": [0.0, 100.0],
	"style_decay_delay_seconds": [0.0, 10.0],
	"clean_exit_minimum_seconds": [0.05, 10.0],
	"boost_conversion": [0.0, 5.0],
	"boost_capacity": [1.0, 1000.0],
	"boost_spend_per_second": [0.1, 500.0],
	"boost_minimum_activation": [0.0, 100.0],
	"rank_c_meter": [0.0, 100.0],
	"rank_b_meter": [0.0, 100.0],
	"rank_a_meter": [0.0, 100.0],
	"rank_s_meter": [0.0, 100.0],
	"rank_ss_meter": [0.0, 100.0],
	"rank_sss_meter": [0.0, 100.0],
}


static func canonicalize(value: Variant) -> Variant:
	if value is Dictionary:
		var result := {}
		var keys: Array = value.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return String(a) < String(b))
		for key in keys:
			result[String(key)] = canonicalize(value[key])
		return result
	if value is Array:
		var result: Array = []
		for item in value:
			result.append(canonicalize(item))
		return result
	return value


static func canonical_json(value: Variant) -> String:
	return JSON.stringify(canonicalize(value), "", false, true)


static func canonical_hash(value: Variant) -> String:
	return "sha256:" + canonical_json(value).sha256_text()


static func valid_id(value: Variant) -> bool:
	if not value is String:
		return false
	var text := String(value)
	if text.is_empty() or text.length() > MAX_ID_LENGTH:
		return false
	for index in text.length():
		var code := text.unicode_at(index)
		var allowed := (
			(code >= 97 and code <= 122)
			or (code >= 48 and code <= 57)
			or code == 45
			or code == 46
			or code == 95
		)
		if not allowed:
			return false
	return true


static func finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func integer_number(value: Variant) -> bool:
	return finite_number(value) and is_equal_approx(float(value), roundf(float(value)))


static func validate_base(value: Dictionary) -> Array[String]:
	var errors := _common_errors(value, "vehicle_base")
	var stats: Variant = value.get("base_stats")
	if not stats is Dictionary:
		errors.append("base_stats must be a dictionary")
		return errors
	for stat in STAT_KEYS:
		if not finite_number(stats.get(stat)):
			errors.append("base_stats.%s must be finite" % stat)
	var slots: Variant = value.get("allowed_slots")
	if not slots is Array or slots != ["wheels", "power_unit"]:
		errors.append("allowed_slots must be [wheels, power_unit]")
	return errors


static func validate_part(value: Dictionary) -> Array[String]:
	var errors := _common_errors(value, "part")
	if value.get("slot") not in ["wheels", "power_unit"]:
		errors.append("slot must be wheels or power_unit")
	var modifiers: Variant = value.get("stat_modifiers")
	if not modifiers is Dictionary:
		errors.append("stat_modifiers must be a dictionary")
		return errors
	for stat in STAT_KEYS:
		if not finite_number(modifiers.get(stat)):
			errors.append("stat_modifiers.%s must be finite" % stat)
	return errors


static func validate_surface(value: Dictionary) -> Array[String]:
	var errors := _common_errors(value, "surface")
	var modifiers: Variant = value.get("modifiers")
	if not modifiers is Dictionary:
		errors.append("modifiers must be a dictionary")
		return errors
	for key in ["speed_multiplier", "grip_multiplier", "flow_multiplier"]:
		if not finite_number(modifiers.get(key)) or float(modifiers.get(key, 0.0)) <= 0.0:
			errors.append("modifiers.%s must be finite and positive" % key)
	if modifiers.has("stability_multiplier") and (
		not finite_number(modifiers.stability_multiplier) or float(modifiers.stability_multiplier) <= 0.0
	):
		errors.append("modifiers.stability_multiplier must be finite and positive")
	for key in ["rolling_drag_multiplier", "brake_multiplier"]:
		if modifiers.has(key) and (not finite_number(modifiers.get(key)) or float(modifiers.get(key)) <= 0.0):
			errors.append("modifiers.%s must be finite and positive" % key)
	var response: Variant = value.get("condition_response", {})
	if not response is Dictionary:
		errors.append("condition_response must be a dictionary")
	else:
		for key in ["wet_grip_multiplier", "snow_grip_multiplier", "freeze_grip_multiplier"]:
			if response.has(key) and (not finite_number(response.get(key)) or float(response.get(key)) <= 0.0 or float(response.get(key)) > 2.0):
				errors.append("condition_response.%s must be within 0..2" % key)
		if response.has("water_drag_gain") and (not finite_number(response.water_drag_gain) or float(response.water_drag_gain) < 0.0 or float(response.water_drag_gain) > 20.0):
			errors.append("condition_response.water_drag_gain must be within 0..20")
	return errors


static func validate_environment(value: Dictionary) -> Array[String]:
	var errors := _common_errors(value, "environment")
	var weather_profiles: Variant = value.get("weather_profiles")
	var time_profiles: Variant = value.get("time_profiles")
	if not weather_profiles is Dictionary or weather_profiles.is_empty() or weather_profiles.size() > 16:
		errors.append("weather_profiles must be a bounded non-empty dictionary")
	else:
		for id in weather_profiles:
			if not valid_id(id) or not weather_profiles[id] is Dictionary:
				errors.append("weather profile is invalid")
				continue
			var item: Dictionary = weather_profiles[id]
			_validate_numeric_range(item, "wetness", 0.0, 1.0, errors, "weather.%s" % id)
			_validate_numeric_range(item, "snow_cover", 0.0, 1.0, errors, "weather.%s" % id)
			_validate_numeric_range(item, "water_depth", 0.0, 0.2, errors, "weather.%s" % id)
			_validate_numeric_range(item, "drag_multiplier", 0.5, 3.0, errors, "weather.%s" % id)
			_validate_numeric_range(item, "visibility", 0.1, 1.0, errors, "weather.%s" % id)
			_validate_numeric_range(item, "base_temperature_c", -60.0, 60.0, errors, "weather.%s" % id)
	if not time_profiles is Dictionary or time_profiles.is_empty() or time_profiles.size() > 16:
		errors.append("time_profiles must be a bounded non-empty dictionary")
	else:
		for id in time_profiles:
			if not valid_id(id) or not time_profiles[id] is Dictionary:
				errors.append("time profile is invalid")
				continue
			var item: Dictionary = time_profiles[id]
			_validate_numeric_range(item, "temperature_delta_c", -40.0, 40.0, errors, "time.%s" % id)
			_validate_numeric_range(item, "ambient_energy", 0.0, 2.0, errors, "time.%s" % id)
			_validate_numeric_range(item, "key_energy", 0.0, 3.0, errors, "time.%s" % id)
			_validate_numeric_range(item, "sky_light", 0.0, 2.0, errors, "time.%s" % id)
	for key in ["default_weather", "default_time"]:
		if not value.get(key) is String:
			errors.append("%s must be a string" % key)
	if weather_profiles is Dictionary and not weather_profiles.has(value.get("default_weather")):
		errors.append("default_weather must reference a profile")
	if time_profiles is Dictionary and not time_profiles.has(value.get("default_time")):
		errors.append("default_time must reference a profile")
	return errors


static func validate_ruleset(value: Dictionary, require_physics := true) -> Array[String]:
	var errors := _common_errors(value, "ruleset")
	if not value.get("version") is String or String(value.get("version")).length() > MAX_ID_LENGTH:
		errors.append("version must be a bounded string")
	var max_players: Variant = value.get("max_players")
	if not integer_number(max_players) or int(max_players) < 1 or int(max_players) > 8:
		errors.append("max_players must be an integer from 1 to 8")
	var limits: Variant = value.get("stat_limits")
	if not limits is Dictionary:
		errors.append("stat_limits must be a dictionary")
	else:
		for stat in STAT_KEYS:
			var range_value: Variant = limits.get(stat)
			if not range_value is Dictionary:
				errors.append("stat_limits.%s must be a dictionary" % stat)
				continue
			if not finite_number(range_value.get("min")) or not finite_number(range_value.get("max")):
				errors.append("stat_limits.%s bounds must be finite" % stat)
			elif float(range_value.min) > float(range_value.max):
				errors.append("stat_limits.%s min exceeds max" % stat)
	var bases: Variant = value.get("allowed_vehicle_bases")
	if not bases is Array or bases.is_empty() or bases.size() > 32:
		errors.append("allowed_vehicle_bases must be a bounded non-empty array")
	var parts: Variant = value.get("allowed_parts")
	if not parts is Dictionary or parts.keys().size() != 2:
		errors.append("allowed_parts must contain exactly two slots")
	else:
		for slot in ["wheels", "power_unit"]:
			var ids: Variant = parts.get(slot)
			if not ids is Array or ids.is_empty() or ids.size() > 32:
				errors.append("allowed_parts.%s must be a bounded non-empty array" % slot)
	var physics: Variant = value.get("physics")
	if not physics is Dictionary:
		if require_physics:
			errors.append("physics must be a dictionary")
	else:
		if not integer_number(physics.get("fixed_hz")) or int(physics.get("fixed_hz", 0)) < 30 or int(physics.get("fixed_hz", 0)) > 240:
			errors.append("physics.fixed_hz must be an integer from 30 to 240")
		for key in PHYSICS_RANGES:
			var bounds: Array = PHYSICS_RANGES[key]
			var parameter: Variant = physics.get(key)
			if not finite_number(parameter):
				errors.append("physics.%s must be finite" % key)
			elif float(parameter) < float(bounds[0]) or float(parameter) > float(bounds[1]):
				errors.append("physics.%s is out of schema range" % key)
		if finite_number(physics.get("front_axle_distance")) and finite_number(physics.get("rear_axle_distance")) and finite_number(physics.get("wheelbase")):
			var axle_sum := float(physics.front_axle_distance) + float(physics.rear_axle_distance)
			if absf(axle_sum - float(physics.wheelbase)) > 0.05:
				errors.append("physics axle distances must sum to wheelbase")
		if finite_number(physics.get("controlled_slide_min_degrees")) and finite_number(physics.get("controlled_slide_max_degrees")) and float(physics.controlled_slide_min_degrees) >= float(physics.controlled_slide_max_degrees):
			errors.append("controlled slide angle range is reversed")
		if finite_number(physics.get("controlled_slide_max_degrees")) and finite_number(physics.get("overrotation_angle_degrees")) and float(physics.controlled_slide_max_degrees) >= float(physics.overrotation_angle_degrees):
			errors.append("overrotation angle must exceed controlled slide maximum")
		if physics.has("drivetrain"):
			errors.append_array(_validate_drivetrain(physics.drivetrain))
	var flow: Variant = value.get("flow")
	if not flow is Dictionary:
		if require_physics:
			errors.append("flow must be a dictionary")
	else:
		for key in FLOW_RANGES:
			var bounds: Array = FLOW_RANGES[key]
			var parameter: Variant = flow.get(key)
			if not finite_number(parameter):
				errors.append("flow.%s must be finite" % key)
			elif float(parameter) < float(bounds[0]) or float(parameter) > float(bounds[1]):
				errors.append("flow.%s is out of schema range" % key)
		var rank_keys := ["rank_c_meter", "rank_b_meter", "rank_a_meter", "rank_s_meter", "rank_ss_meter", "rank_sss_meter"]
		for index in range(1, rank_keys.size()):
			if finite_number(flow.get(rank_keys[index - 1])) and finite_number(flow.get(rank_keys[index])) and float(flow.get(rank_keys[index - 1])) >= float(flow.get(rank_keys[index])):
				errors.append("flow rank thresholds must be strictly increasing")
	return errors


static func _validate_drivetrain(value: Variant) -> Array[String]:
	var errors: Array[String] = []
	if not value is Dictionary:
		return ["physics.drivetrain must be a dictionary"]
	var ratios: Variant = value.get("gear_ratios")
	if not ratios is Array or ratios.size() < 2 or ratios.size() > 8:
		errors.append("physics.drivetrain.gear_ratios must contain 2..8 values")
	else:
		var previous := INF
		for ratio in ratios:
			if not finite_number(ratio) or float(ratio) < 0.1 or float(ratio) > 6.0:
				errors.append("physics.drivetrain gear ratio is invalid")
			elif float(ratio) >= previous:
				errors.append("physics.drivetrain gear ratios must strictly descend")
			previous = float(ratio) if finite_number(ratio) else previous
	var ranges := {
		"final_drive": Vector2(1.0, 20.0),
		"reverse_ratio": Vector2(0.1, 6.0),
		"wheel_radius": Vector2(0.1, 1.0),
		"idle_rpm": Vector2(500.0, 5000.0),
		"stall_rpm": Vector2(100.0, 4500.0),
		"redline_rpm": Vector2(4000.0, 25000.0),
		"mechanical_limit_rpm": Vector2(4500.0, 30000.0),
		"torque_peak_rpm": Vector2(1000.0, 20000.0),
		"torque_band_rpm": Vector2(500.0, 15000.0),
		"automatic_upshift_rpm": Vector2(2000.0, 24000.0),
		"automatic_downshift_rpm": Vector2(500.0, 15000.0),
		"shift_cooldown_seconds": Vector2(0.02, 1.0),
		"shift_torque_cut_seconds": Vector2(0.0, 0.5),
		"rpm_response_per_second": Vector2(0.5, 60.0),
		"clutch_response_per_second": Vector2(0.5, 60.0),
		"clutch_heat_per_second": Vector2(0.0, 5.0),
		"clutch_cooling_per_second": Vector2(0.0, 5.0),
		"engine_braking_acceleration": Vector2(0.0, 20.0),
		"reverse_lockout_speed": Vector2(0.05, 5.0),
		"money_shift_deceleration": Vector2(0.0, 40.0),
		"money_shift_yaw_gain": Vector2(0.0, 10.0),
		"money_shift_stress_gain": Vector2(0.0, 2.0),
		"stress_recovery_per_second": Vector2(0.0, 1.0),
		"handbrake_deceleration": Vector2(1.0, 60.0),
		"handbrake_hold_acceleration": Vector2(1.0, 60.0),
		"handbrake_rear_grip_usage": Vector2(0.0, 1.0),
		"handbrake_unload_gain": Vector2(0.0, 2.0),
		"burnout_min_throttle": Vector2(0.1, 1.0),
		"burnout_min_brake": Vector2(0.1, 1.0),
		"burnout_max_speed": Vector2(0.1, 5.0),
		"burnout_heat_per_second": Vector2(0.05, 5.0),
		"burnout_cooling_per_second": Vector2(0.01, 5.0),
		"burnout_optimal_min": Vector2(0.05, 0.95),
		"burnout_optimal_max": Vector2(0.05, 0.99),
		"burnout_overheat_threshold": Vector2(0.1, 1.0),
		"burnout_launch_seconds": Vector2(0.05, 3.0),
		"burnout_launch_acceleration": Vector2(0.0, 20.0),
		"burnout_penalty_seconds": Vector2(0.05, 3.0),
	}
	for key in ranges:
		var bounds: Vector2 = ranges[key]
		var number: Variant = value.get(key)
		if not finite_number(number) or float(number) < bounds.x or float(number) > bounds.y:
			errors.append("physics.drivetrain.%s is invalid" % key)
	if finite_number(value.get("idle_rpm")) and finite_number(value.get("redline_rpm")) and float(value.idle_rpm) >= float(value.redline_rpm):
		errors.append("physics.drivetrain idle must be below redline")
	if finite_number(value.get("stall_rpm")) and finite_number(value.get("idle_rpm")) and float(value.stall_rpm) >= float(value.idle_rpm):
		errors.append("physics.drivetrain stall RPM must be below idle")
	if finite_number(value.get("mechanical_limit_rpm")) and finite_number(value.get("redline_rpm")) and float(value.mechanical_limit_rpm) <= float(value.redline_rpm):
		errors.append("physics.drivetrain mechanical limit must exceed redline")
	if finite_number(value.get("automatic_downshift_rpm")) and finite_number(value.get("automatic_upshift_rpm")) and float(value.automatic_downshift_rpm) >= float(value.automatic_upshift_rpm):
		errors.append("physics.drivetrain shift thresholds are reversed")
	if finite_number(value.get("burnout_optimal_min")) and finite_number(value.get("burnout_optimal_max")) and float(value.burnout_optimal_min) >= float(value.burnout_optimal_max):
		errors.append("physics.drivetrain burnout optimal range is reversed")
	if finite_number(value.get("burnout_optimal_max")) and finite_number(value.get("burnout_overheat_threshold")) and float(value.burnout_optimal_max) >= float(value.burnout_overheat_threshold):
		errors.append("physics.drivetrain burnout overheat must exceed optimal maximum")
	return errors


static func validate_map(value: Dictionary) -> Array[String]:
	var errors := _common_errors(value, "map")
	if not value.get("version") is String or String(value.get("version")).length() > MAX_ID_LENGTH:
		errors.append("version must be a bounded string")
	var scene: Variant = value.get("scene")
	if not scene is String or String(scene).length() > 256 or not String(scene).begins_with("res://") or not String(scene).ends_with(".tscn"):
		errors.append("scene must be a bounded res:// .tscn path")
	return errors


static func migrate_base(source: Dictionary) -> Dictionary:
	return {
		"format_version": FORMAT_VERSION,
		"kind": "vehicle_base",
		"id": String(source.get("id", "")),
		"display_name": String(source.get("display_name", source.get("id", ""))),
		"description": String(source.get("description", "")),
		"base_stats": Dictionary(source.get("base_stats", {})).duplicate(true),
		"allowed_slots": ["wheels", "power_unit"],
		"color": _normalize_color(source.get("color", "ffffff")),
	}


static func migrate_part(source: Dictionary) -> Dictionary:
	return {
		"format_version": FORMAT_VERSION,
		"kind": "part",
		"id": String(source.get("id", "")),
		"slot": "power_unit" if String(source.get("slot", "")) in ["power_unit", "power_units"] else String(source.get("slot", "")),
		"display_name": String(source.get("display_name", source.get("id", ""))),
		"description": String(source.get("description", "")),
		"stat_modifiers": Dictionary(source.get("stat_modifiers", {})).duplicate(true),
	}


static func migrate_surface(source: Dictionary) -> Dictionary:
	var source_modifiers: Dictionary = source.get("modifiers", source)
	var modifiers := {
		"speed_multiplier": source_modifiers.get("speed_multiplier"),
		"grip_multiplier": source_modifiers.get("grip_multiplier"),
		"flow_multiplier": source_modifiers.get("flow_multiplier", source_modifiers.get("drift_flow_multiplier")),
	}
	if source_modifiers.has("stability_multiplier"):
		modifiers["stability_multiplier"] = source_modifiers.stability_multiplier
	return {
		"format_version": FORMAT_VERSION,
		"kind": "surface",
		"id": String(source.get("id", "")),
		"display_name": String(source.get("display_name", source.get("id", ""))),
		"modifiers": modifiers,
		"color": _normalize_color(source.get("color", source.get("readability", {}).get("color", "ffffff"))),
	}


static func migrate_ruleset(source: Dictionary) -> Dictionary:
	var limits := {}
	if source.get("stat_limits") is Dictionary:
		for stat in STAT_KEYS:
			var pair: Variant = source.stat_limits.get(stat, [])
			if pair is Array and pair.size() == 2:
				limits[stat] = {"min": pair[0], "max": pair[1]}
	else:
		var old_limits: Dictionary = source.get("limits", {})
		for stat in STAT_KEYS:
			limits[stat] = {
				"min": old_limits.get("minimum_" + stat),
				"max": old_limits.get("maximum_" + stat),
			}
	var old_parts: Dictionary = source.get("allowed_parts", {})
	return {
		"format_version": FORMAT_VERSION,
		"kind": "ruleset",
		"id": String(source.get("id", "")),
		"version": String(source.get("version", "")),
		"display_name": String(source.get("display_name", source.get("id", ""))),
		"description": String(source.get("description", "")),
		"max_players": int(source.get("max_players", source.get("limits", {}).get("max_players", 0))),
		"stat_limits": limits,
		"allowed_vehicle_bases": Array(source.get("allowed_vehicle_bases", [])).duplicate(),
		"allowed_parts": {
			"wheels": Array(old_parts.get("wheels", [])).duplicate(),
			"power_unit": Array(old_parts.get("power_unit", old_parts.get("power_units", []))).duplicate(),
		},
	}


static func migrate_map(source: Dictionary) -> Dictionary:
	return {
		"format_version": FORMAT_VERSION,
		"kind": "map",
		"id": String(source.get("id", "")),
		"version": String(source.get("version", "0.1.0")),
		"display_name": String(source.get("display_name", source.get("id", ""))),
		"description": String(source.get("description", "")),
		"scene": String(source.get("scene", "")),
	}


static func validate_replay(source: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if source.get("format_version") != FORMAT_VERSION:
		errors.append("unsupported replay format")
	var segments: Variant = source.get("segments")
	if not segments is Array or segments.is_empty() or segments.size() > 1024:
		errors.append("segments must be a bounded non-empty array")
		return errors
	var total_frames := 0
	for segment_value in segments:
		if not segment_value is Dictionary:
			errors.append("segment must be a dictionary")
			continue
		var segment: Dictionary = segment_value
		var ticks: Variant = segment.get("ticks")
		if not integer_number(ticks) or int(ticks) < 1:
			errors.append("segment ticks must be a positive integer")
			continue
		total_frames += int(ticks)
		for key in ["throttle", "steer"]:
			if not finite_number(segment.get(key)) or absf(float(segment.get(key, 2.0))) > 1.0:
				errors.append("segment %s must be finite and within -1..1" % key)
		for key in ["drift", "jump"]:
			if not segment.get(key) is bool:
				errors.append("segment %s must be boolean" % key)
	if total_frames > MAX_REPLAY_FRAMES:
		errors.append("expanded replay exceeds frame limit")
	return errors


static func _common_errors(value: Dictionary, expected_kind: String) -> Array[String]:
	var errors: Array[String] = []
	if value.get("format_version") != FORMAT_VERSION:
		errors.append("unsupported format_version")
	if value.get("kind") != expected_kind:
		errors.append("kind must be %s" % expected_kind)
	if not valid_id(value.get("id")):
		errors.append("id is invalid")
	for key in ["display_name", "description"]:
		if not value.get(key, "") is String or String(value.get(key, "")).length() > MAX_TEXT_LENGTH:
			errors.append("%s must be a bounded string" % key)
	return errors


static func _normalize_color(value: Variant) -> String:
	var text := String(value).trim_prefix("#").to_lower()
	return text if text.length() in [6, 8] else "ffffff"


static func _validate_numeric_range(
	value: Dictionary,
	key: String,
	minimum: float,
	maximum: float,
	errors: Array[String],
	prefix: String,
) -> void:
	if not finite_number(value.get(key)) or float(value.get(key, minimum - 1.0)) < minimum or float(value.get(key, maximum + 1.0)) > maximum:
		errors.append("%s.%s is invalid" % [prefix, key])
