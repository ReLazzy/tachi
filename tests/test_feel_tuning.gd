extends SceneTree

const FeelTuning = preload("res://scripts/vehicle/feel_tuning.gd")
const Service = preload("res://scripts/config/config_service.gd")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var service := Service.new()
	root.add_child(service)
	if not service.reload_all():
		push_error("FEEL_TUNING_TESTS_FAILED: configuration cannot load")
		quit(1)
		return
	var build: Dictionary = service.calculate_build({
		"base_id": "balanced",
		"parts": {"wheels": "grip_wheels", "power_unit": "sprint_engine"},
	})
	var original_stats: Dictionary = build.stats.duplicate(true)
	var original_physics: Dictionary = service.ruleset.physics.duplicate(true)
	var applied := FeelTuning.apply(build.stats, service.ruleset.physics, {
		"steering": 99.0,
		"grip": 0.7,
		"rear_breakaway": 1.4,
		"rotation": 1.5,
		"slide_stability": 1.8,
		"weight_transfer": 1.5,
	})
	_expect(applied.overrides.steering == 1.3, "Runtime steering override must clamp to its safe maximum")
	_expect(applied.stats.grip < original_stats.grip, "Grip override must affect only the runtime stat copy")
	_expect(applied.physics.maximum_steering_degrees > original_physics.maximum_steering_degrees, "Steering override must affect steering authority")
	_expect(applied.physics.drive_grip_usage > original_physics.drive_grip_usage, "Breakaway override must increase rear drive grip use")
	_expect(applied.physics.yaw_acceleration_gain > original_physics.yaw_acceleration_gain, "Rotation override must affect yaw response")
	_expect(applied.physics.slide_yaw_damping > original_physics.slide_yaw_damping, "Stability override must affect slide damping")
	_expect(applied.physics.unload_drift_assist > original_physics.unload_drift_assist, "Weight-transfer override must affect pulse strength")
	_expect(build.stats == original_stats, "Feel tuning must not mutate the canonical build stats")
	_expect(service.ruleset.physics == original_physics, "Feel tuning must not mutate the loaded canonical ruleset")
	var defaults := FeelTuning.sanitize({"grip": NAN, "rotation": INF})
	_expect(defaults.grip == 1.0 and defaults.rotation == 1.0, "Non-finite overrides must fall back to canonical multipliers")
	service.queue_free()
	if _failures > 0:
		push_error("FEEL_TUNING_TESTS_FAILED count=%d" % _failures)
		quit(1)
		return
	print("FEEL_TUNING_TESTS_OK")
	quit(0)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FEEL TUNING EXPECTATION FAILED: " + message)
