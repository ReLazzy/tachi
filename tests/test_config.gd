extends SceneTree

const Codec = preload("res://scripts/config/config_codec.gd")
const Service = preload("res://scripts/config/config_service.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var service := Service.new()
	root.add_child(service)
	assert(service.reload_all(), "Canonical data must load: " + str(service.errors))
	assert(service.ruleset_hash.begins_with("sha256:"), "Ruleset hash must carry its algorithm")
	assert(Codec.validate_environment(service.environment).is_empty(), "Environment profiles must validate")
	assert(service.surfaces.size() >= 7, "Canonical terrain library must include road, loose, frozen and water surfaces")
	assert(service.ruleset.physics.drivetrain.gear_ratios.size() == 6, "Canonical ruleset must expose the six-speed drivetrain")
	var hostile_drivetrain: Dictionary = service.ruleset.duplicate(true)
	hostile_drivetrain.physics.drivetrain.gear_ratios = [1.0, 2.0]
	assert(not Codec.validate_ruleset(hostile_drivetrain).is_empty(), "Ascending or hostile gear ratios must reject")
	var hostile_limit: Dictionary = service.ruleset.duplicate(true)
	hostile_limit.physics.drivetrain.mechanical_limit_rpm = hostile_limit.physics.drivetrain.redline_rpm
	assert(not Codec.validate_ruleset(hostile_limit).is_empty(), "Mechanical limit at or below redline must reject")

	var build: Dictionary = service.calculate_build({
		"base_id": "balanced",
		"parts": {"wheels": "grip_wheels", "power_unit": "sprint_engine"},
	})
	assert(not build.is_empty(), "Allowed build must resolve")
	assert(is_equal_approx(build.stats.weight, 101.0), "Every selected part must affect weight")
	assert(is_equal_approx(build.stats.acceleration, 19.0), "Sprint acceleration must be deterministic")
	assert(is_equal_approx(build.stats.top_speed, 33.0), "Sprint top-speed trade-off must be deterministic")
	assert(is_equal_approx(build.stats.grip, 1.16), "Grip wheel effect must be deterministic")
	assert(is_equal_approx(build.stats.handling, 1.04), "Handling modifiers must combine")
	assert(is_equal_approx(build.stats.drift, 0.86), "Grip wheel drift trade-off must combine")
	assert(build.build_hash.begins_with("sha256:"), "Build hash must carry its algorithm")
	assert(service.calculate_build({"base_id": "unknown", "parts": {"wheels": "grip_wheels", "power_unit": "sprint_engine"}}).is_empty(), "Unknown base must reject")
	assert(service.calculate_build({"base_id": "balanced", "parts": {"wheels": "balanced_wheels", "power_unit": "sprint_engine"}}).is_empty(), "Disabled migration candidate must reject")
	assert(service.calculate_build({"base_id": "balanced", "parts": {"wheels": "grip_wheels", "power_unit": "sprint_engine"}, "stats": {}}).is_empty(), "Client-supplied extra build fields must reject")

	var first := {"z": 3, "a": {"y": 2, "x": 1}}
	var second := {"a": {"x": 1, "y": 2}, "z": 3}
	assert(Codec.canonical_json(first) == Codec.canonical_json(second), "Canonical JSON must ignore dictionary insertion order")
	assert(Codec.canonical_hash(first) == Codec.canonical_hash(second), "Canonical hash must ignore dictionary insertion order")

	_test_migrations()
	_test_hostile_replay()
	print("CONFIG_MIGRATION_TESTS_OK")
	service.queue_free()
	quit(0)


func _test_migrations() -> void:
	var a_base := Codec.migrate_base(_fixture("project_a/base.json"))
	var b_base := Codec.migrate_base(_fixture("project_b/base.json"))
	assert(Codec.validate_base(a_base).is_empty(), "Project A base fixture must migrate")
	assert(Codec.validate_base(b_base).is_empty(), "Project B base fixture must migrate")
	assert(a_base.color == "ffcc00", "Project A color prefix must normalize")
	assert(b_base.allowed_slots == ["wheels", "power_unit"], "Project B missing slots must migrate explicitly")

	var a_part := Codec.migrate_part(_fixture("project_a/part.json"))
	var b_part := Codec.migrate_part(_fixture("project_b/part.json"))
	assert(Codec.validate_part(a_part).is_empty(), "Project A part fixture must migrate")
	assert(Codec.validate_part(b_part).is_empty(), "Project B part fixture must migrate")

	var a_surface := Codec.migrate_surface(_fixture("project_a/surface.json"))
	var b_surface := Codec.migrate_surface(_fixture("project_b/surface.json"))
	assert(Codec.validate_surface(a_surface).is_empty(), "Project A surface fixture must migrate")
	assert(Codec.validate_surface(b_surface).is_empty(), "Project B surface fixture must migrate")
	assert(is_equal_approx(a_surface.modifiers.flow_multiplier, 0.9), "Project A drift_flow key must rename")
	assert(is_equal_approx(b_surface.modifiers.flow_multiplier, 1.2), "Project B flat modifiers must nest")

	var a_rules := Codec.migrate_ruleset(_fixture("project_a/ruleset.json"))
	var b_rules := Codec.migrate_ruleset(_fixture("project_b/ruleset.json"))
	assert(Codec.validate_ruleset(a_rules, false).is_empty(), "Project A core ruleset fields must migrate before manual physics selection")
	assert(Codec.validate_ruleset(b_rules, false).is_empty(), "Project B core ruleset fields must migrate before manual physics selection")
	assert(a_rules.allowed_parts.has("power_unit"), "Plural Project A slot must normalize")
	assert(is_equal_approx(b_rules.stat_limits.weight.min, 70.0), "Project B limit pairs must become named bounds")

	var map_value := Codec.migrate_map(_fixture("project_a/map.json"))
	assert(Codec.validate_map(map_value).is_empty(), "Project A map metadata must migrate")
	assert(map_value.id == "oval_ring", "Project A map ID must be preserved")
	assert(Codec.validate_replay(_fixture("project_b/replay.json")).is_empty(), "Project B replay fixture must validate")


func _test_hostile_replay() -> void:
	var invalid := {
		"format_version": 1,
		"segments": [{"ticks": 1, "throttle": 2.0, "steer": 0.0, "drift": "yes", "jump": false}],
	}
	var errors := Codec.validate_replay(invalid)
	assert(not errors.is_empty(), "Out-of-range and wrong-type replay fields must reject")
	var oversized := {
		"format_version": 1,
		"segments": [{"ticks": Codec.MAX_REPLAY_FRAMES + 1, "throttle": 0.0, "steer": 0.0, "drift": false, "jump": false}],
	}
	assert(not Codec.validate_replay(oversized).is_empty(), "Expanded replay limit must reject before playback")


func _fixture(relative_path: String) -> Dictionary:
	var path := "res://tests/fixtures/" + relative_path
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(parsed is Dictionary, "Fixture must be a JSON dictionary: %s" % path)
	return parsed
