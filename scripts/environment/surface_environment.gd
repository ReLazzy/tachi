extends RefCounted

# Pure composition of base material and session-owned environmental conditions.


static func resolve(profile: Dictionary, weather_id: String, time_id: String) -> Dictionary:
	var weather_profiles: Dictionary = profile.get("weather_profiles", {})
	var time_profiles: Dictionary = profile.get("time_profiles", {})
	var safe_weather := weather_id if weather_profiles.has(weather_id) else String(profile.get("default_weather", "clear"))
	var safe_time := time_id if time_profiles.has(time_id) else String(profile.get("default_time", "night"))
	var weather: Dictionary = weather_profiles.get(safe_weather, {})
	var time: Dictionary = time_profiles.get(safe_time, {})
	return {
		"weather_id": safe_weather,
		"time_id": safe_time,
		"wetness": _bounded(weather.get("wetness"), 0.0, 1.0, 0.0),
		"snow_cover": _bounded(weather.get("snow_cover"), 0.0, 1.0, 0.0),
		"water_depth": _bounded(weather.get("water_depth"), 0.0, 0.2, 0.0),
		"weather_drag_multiplier": _bounded(weather.get("drag_multiplier"), 0.5, 3.0, 1.0),
		"visibility": _bounded(weather.get("visibility"), 0.1, 1.0, 1.0),
		"temperature_c": _number(weather.get("base_temperature_c"), 10.0) + _number(time.get("temperature_delta_c"), 0.0),
		"ambient_energy": _bounded(time.get("ambient_energy"), 0.0, 2.0, 0.5),
		"key_energy": _bounded(time.get("key_energy"), 0.0, 3.0, 0.8),
		"sky_light": _bounded(time.get("sky_light"), 0.0, 2.0, 0.5),
	}


static func apply(surface: Dictionary, conditions: Dictionary) -> Dictionary:
	var base: Dictionary = surface.get("modifiers", {})
	var response: Dictionary = surface.get("condition_response", {})
	var wetness := _bounded(conditions.get("wetness"), 0.0, 1.0, 0.0)
	var snow_cover := _bounded(conditions.get("snow_cover"), 0.0, 1.0, 0.0)
	var water_depth := _bounded(conditions.get("water_depth"), 0.0, 0.2, 0.0)
	var temperature := _number(conditions.get("temperature_c"), 10.0)
	var freeze_amount := wetness * clampf(-temperature / 8.0, 0.0, 1.0)
	var base_grip := _positive(base.get("grip_multiplier"), 1.0)
	var grip := base_grip
	grip *= lerpf(1.0, _positive(response.get("wet_grip_multiplier"), 0.8), wetness)
	grip *= lerpf(1.0, _positive(response.get("snow_grip_multiplier"), 0.7), snow_cover)
	grip *= lerpf(1.0, _positive(response.get("freeze_grip_multiplier"), 0.5), freeze_amount)
	var drag := _positive(base.get("rolling_drag_multiplier"), 1.0)
	drag *= _positive(conditions.get("weather_drag_multiplier"), 1.0)
	drag *= 1.0 + water_depth * _bounded(response.get("water_drag_gain"), 0.0, 20.0, 4.0)
	var brake := _positive(base.get("brake_multiplier"), 1.0)
	brake *= lerpf(1.0, maxf(grip / maxf(base_grip, 0.05), 0.2), 0.7)
	return {
		"speed_multiplier": _positive(base.get("speed_multiplier"), 1.0),
		"grip_multiplier": maxf(grip, 0.05),
		"flow_multiplier": _positive(base.get("flow_multiplier"), 1.0),
		"stability_multiplier": _positive(base.get("stability_multiplier"), 1.0),
		"rolling_drag_multiplier": drag,
		"brake_multiplier": maxf(brake, 0.1),
		"wetness": wetness,
		"snow_cover": snow_cover,
		"water_depth": water_depth,
		"freeze_amount": freeze_amount,
		"temperature_c": temperature,
	}


static func _positive(value: Variant, fallback: float) -> float:
	return maxf(_number(value, fallback), 0.05)


static func _bounded(value: Variant, minimum: float, maximum: float, fallback: float) -> float:
	return clampf(_number(value, fallback), minimum, maximum)


static func _number(value: Variant, fallback: float) -> float:
	return float(value) if (value is int or value is float) and is_finite(float(value)) else fallback
