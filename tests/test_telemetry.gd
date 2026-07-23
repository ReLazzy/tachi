extends SceneTree

const Recorder = preload("res://scripts/telemetry/physics_telemetry_recorder.gd")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var recorder := Recorder.new()
	recorder.enabled = false
	root.add_child(recorder)
	var directory := "/tmp/tachi-merge-telemetry-%d" % Time.get_ticks_usec()
	_expect(recorder.start_recording(directory), "Recorder must open an explicit writable directory")
	_expect(recorder.record_snapshot({
		"handling_state": "CONTROLLED_SLIDE",
		"speed_kph": 54.0,
		"body_angle_degrees": 18.0,
		"rear_saturation": 0.58,
		"flow_rank": "S",
		"flow_score": 1234.0,
		"boost_charge": 42.0,
		"gear": 4,
		"engine_rpm": 9800.0,
		"manual_transmission": true,
		"transmission_mode": "MANUAL_ASSIST",
		"clutch_engagement": 0.9,
		"engine_stalled": false,
		"drivetrain_stress": 0.35,
		"handbrake_force": 0.6,
		"collision_impact": 7.5,
		"guidance_phase": "HOLD",
		"guidance_target_throttle": 0.62,
		"guidance_quality": 0.84,
		"feel_overrides": {"grip": 0.94, "rotation": 1.08},
		"replay_mode": "playback",
		"replay_frame": 120,
		"replay_total_frames": 253,
	}), "Recorder must accept a physics snapshot")
	recorder.stop_recording("test-complete")

	var path: String = recorder.output_path
	_expect(FileAccess.file_exists(path), "Recorder must create physics_latest.jsonl")
	if FileAccess.file_exists(path):
		var lines := FileAccess.get_file_as_string(path).split("\n", false)
		_expect(lines.size() == 3, "Telemetry must contain session start, sample, and session end")
		if lines.size() == 3:
			var start: Variant = JSON.parse_string(lines[0])
			var sample: Variant = JSON.parse_string(lines[1])
			var ending: Variant = JSON.parse_string(lines[2])
			_expect(start is Dictionary and start.get("event") == "session_start", "First JSONL event must describe session start")
			_expect(sample is Dictionary and sample.get("event") == "physics_sample", "Second JSONL event must be a physics sample")
			_expect(
				sample is Dictionary
				and sample.get("snapshot", {}).get("handling_state") == "CONTROLLED_SLIDE",
				"Sample must preserve the derived handling state"
			)
			_expect(
				sample is Dictionary
				and sample.get("snapshot", {}).get("flow_rank") == "S"
				and sample.get("snapshot", {}).get("boost_charge") == 42.0,
				"Sample must preserve Flow rank and bonus charge"
			)
			_expect(
				sample is Dictionary
				and sample.get("snapshot", {}).get("guidance_phase") == "HOLD"
				and sample.get("snapshot", {}).get("feel_overrides", {}).get("rotation") == 1.08,
				"Sample must preserve contextual guidance and local feel overrides"
			)
			_expect(
				sample is Dictionary
				and sample.get("snapshot", {}).get("replay_mode") == "playback"
				and sample.get("snapshot", {}).get("replay_frame") == 120,
				"Sample must preserve replay source and progress"
			)
			_expect(
				sample is Dictionary
				and sample.get("snapshot", {}).get("gear") == 4
				and sample.get("snapshot", {}).get("manual_transmission") == true
				and sample.get("snapshot", {}).get("transmission_mode") == "MANUAL_ASSIST"
				and sample.get("snapshot", {}).get("drivetrain_stress") == 0.35
				and sample.get("snapshot", {}).get("collision_impact") == 7.5,
				"Sample must preserve drivetrain and collision diagnostics"
			)
			_expect(ending is Dictionary and ending.get("reason") == "test-complete", "Final JSONL event must preserve stop reason")

	if _failures > 0:
		push_error("TELEMETRY_TESTS_FAILED count=%d" % _failures)
		quit(1)
		return
	print("TELEMETRY_TESTS_OK path=" + path)
	quit(0)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("TELEMETRY EXPECTATION FAILED: " + message)
