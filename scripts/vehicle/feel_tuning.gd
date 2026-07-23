extends RefCounted

const DEFINITIONS := {
	"steering": {"min": 0.7, "max": 1.3, "label": "Руление"},
	"grip": {"min": 0.7, "max": 1.3, "label": "Общее сцепление"},
	"rear_breakaway": {"min": 0.7, "max": 1.4, "label": "Срыв задней оси"},
	"rotation": {"min": 0.6, "max": 1.5, "label": "Скорость вращения"},
	"slide_stability": {"min": 0.5, "max": 1.8, "label": "Стабильность скольжения"},
	"weight_transfer": {"min": 0.5, "max": 1.5, "label": "Импульс переноса веса"},
}


static func defaults() -> Dictionary:
	var result := {}
	for key in DEFINITIONS:
		result[key] = 1.0
	return result


static func sanitize(candidate: Dictionary) -> Dictionary:
	var result := defaults()
	for key in DEFINITIONS:
		var value: Variant = candidate.get(key, 1.0)
		if value is int or value is float:
			var numeric := float(value)
			if is_finite(numeric):
				result[key] = clampf(numeric, float(DEFINITIONS[key].min), float(DEFINITIONS[key].max))
	return result


static func apply(base_stats: Dictionary, base_physics: Dictionary, candidate: Dictionary) -> Dictionary:
	var overrides := sanitize(candidate)
	var stats := base_stats.duplicate(true)
	var physics := base_physics.duplicate(true)
	stats.grip = float(stats.get("grip", 1.0)) * float(overrides.grip)
	physics.maximum_steering_degrees = float(physics.maximum_steering_degrees) * float(overrides.steering)
	physics.normal_steering_degrees = float(physics.normal_steering_degrees) * float(overrides.steering)
	physics.drive_grip_usage = float(physics.drive_grip_usage) * float(overrides.rear_breakaway)
	physics.unload_turn_gain = float(physics.unload_turn_gain) * sqrt(float(overrides.rear_breakaway))
	physics.rear_peak_slip_degrees = float(physics.rear_peak_slip_degrees) / sqrt(float(overrides.rear_breakaway))
	physics.yaw_acceleration_gain = float(physics.yaw_acceleration_gain) * float(overrides.rotation)
	physics.normal_yaw_assist = float(physics.normal_yaw_assist) * float(overrides.rotation)
	physics.slide_yaw_damping = float(physics.slide_yaw_damping) * float(overrides.slide_stability)
	physics.slide_lateral_damping = float(physics.slide_lateral_damping) * float(overrides.slide_stability)
	physics.unload_drift_assist = float(physics.unload_drift_assist) * float(overrides.weight_transfer)
	return {"stats": stats, "physics": physics, "overrides": overrides}
