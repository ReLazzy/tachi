extends SceneTree

const InputReplay = preload("res://scripts/replay/input_replay.gd")
const InputFrame = preload("res://scripts/input/input_frame.gd")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var metadata := {
		"ruleset_id": "official.lan-lab.v1",
		"ruleset_hash": "ruleset-test-hash",
		"build_hash": "build-test-hash",
		"physics_hz": 60,
		"environment_hash": "environment-test-hash",
		"weather_id": "clear",
		"time_id": "night",
		"feel_overrides": {"grip": 0.94, "rotation": 1.08},
	}
	var start := Transform3D(Basis(Vector3.UP, 0.4), Vector3(3.0, 2.0, -5.0))
	var replay := InputReplay.new()
	_expect(replay.begin_recording(start, metadata), "Valid metadata and start transform must begin recording")
	_expect(replay.capture(InputFrame.create(1, 1, 0.62, 0.0, -0.4, true, false, false, false, false, false, true, 0.45, 0.0, false)), "Canonical transmission/clutch frame must be recordable")
	_expect(replay.capture(InputFrame.create(2, 2, 0.4, 0.7, 0.0, false, true, true, false, true, false, false, 0.0, 0.8, true)), "Canonical simultaneous-pedal boost/shift/reverse frame must be recordable")
	_expect(not replay.capture({"throttle": 1.0}), "Legacy or incomplete dictionaries must not enter replay recording")
	_expect(replay.finish_recording(false), "Recorded frames must be retained without disk output")
	_expect(replay.frames.size() == 2, "Recording must retain one compact frame per tick")
	var document: Dictionary = replay.export_document()
	_expect(InputReplay.validate_document(document).is_empty(), "Recorder output must pass deep import validation")

	var path := "/tmp/tachi-input-replay-%d.json" % Time.get_ticks_usec()
	_expect(replay.save_to(path), "Validated replay must save to an explicit path")
	var loaded := InputReplay.new()
	_expect(loaded.load_from(path), "Saved replay must load through the bounded file path")
	_expect(not loaded.begin_playback("wrong-hash", "build-test-hash", 60), "Wrong ruleset hash must reject playback")
	_expect(not loaded.begin_playback("ruleset-test-hash", "wrong-build", 60), "Wrong build hash must reject playback")
	_expect(not loaded.begin_playback("ruleset-test-hash", "build-test-hash", 30), "Wrong physics rate must reject playback")
	_expect(not loaded.begin_playback("ruleset-test-hash", "build-test-hash", 60, "environment-test-hash", "rain", "night"), "Weather mismatch must reject deterministic playback")
	_expect(loaded.begin_playback("ruleset-test-hash", "build-test-hash", 60, "environment-test-hash", "clear", "night"), "Matching compatibility metadata must start playback")
	var first: Dictionary = loaded.next_input(20, 200)
	_expect(InputFrame.is_valid(first) and first.sequence == 20 and is_equal_approx(first.throttle, 0.62) and first.weight_transfer and first.transmission_toggle and is_equal_approx(first.clutch, 0.45), "Replay v4 must map clutch and transmission toggle into a fresh canonical frame")
	var second: Dictionary = loaded.next_input(21, 201)
	_expect(is_equal_approx(second.throttle, 0.4) and is_equal_approx(second.brake, 0.7) and second.jump and second.boost and second.shift_up and is_equal_approx(second.handbrake, 0.8) and second.reverse_select, "Replay v4 must preserve simultaneous pedals, boost, shift, handbrake and reverse intent")
	loaded.next_input(22, 202)
	_expect(not loaded.is_playing(), "Playback must stop after the final frame")

	var non_finite: Dictionary = document.duplicate(true)
	var non_finite_frames: Array = non_finite.frames
	var non_finite_first: Array = non_finite_frames[0]
	non_finite_first[0] = NAN
	_expect(not InputReplay.validate_document(non_finite).is_empty(), "Non-finite imported axes must reject")
	var bad_flag: Dictionary = document.duplicate(true)
	var bad_flag_frames: Array = bad_flag.frames
	var bad_flag_first: Array = bad_flag_frames[0]
	bad_flag_first[3] = 0.5
	_expect(not InputReplay.validate_document(bad_flag).is_empty(), "Non-integral or non-binary imported flags must reject")
	var bad_start: Dictionary = document.duplicate(true)
	bad_start.start.origin[1] = INF
	_expect(not InputReplay.validate_document(bad_start).is_empty(), "Non-finite start transforms must reject")
	var bad_metadata: Dictionary = document.duplicate(true)
	bad_metadata.metadata.ruleset_id = "x".repeat(InputReplay.MAX_METADATA_TEXT + 1)
	_expect(not InputReplay.validate_document(bad_metadata).is_empty(), "Oversized metadata strings must reject")
	var legacy_document: Dictionary = document.duplicate(true)
	legacy_document.format_version = 1
	legacy_document.frames = []
	for encoded in document.frames:
		var values := Array(encoded)
		var signed_throttle := -float(values[1]) if float(values[1]) > 0.001 else float(values[0])
		legacy_document.frames.append([signed_throttle, values[2], values[3], values[4]])
	var legacy := InputReplay.new()
	_expect(legacy.import_document(legacy_document), "Replay v1 must migrate into Replay v4 storage")
	_expect(legacy.begin_playback("ruleset-test-hash", "build-test-hash", 60, "environment-test-hash", "clear", "night"), "Migrated replay v1 must remain playable")
	var legacy_frame := legacy.next_input(30, 300)
	_expect(InputFrame.is_valid(legacy_frame) and not legacy_frame.shift_up and not legacy_frame.transmission_toggle and not legacy_frame.boost and is_zero_approx(legacy_frame.clutch) and is_zero_approx(legacy_frame.handbrake), "Replay v1 migration must neutralize v2/v3-only intents")
	var v2_document: Dictionary = document.duplicate(true)
	v2_document.format_version = 2
	v2_document.frames = []
	for encoded in document.frames:
		var values := Array(encoded)
		var signed_throttle := -float(values[1]) if float(values[1]) > 0.001 else float(values[0])
		v2_document.frames.append([signed_throttle, values[2], values[3], values[4], values[5], values[6], values[7], values[8], values[9]])
	var v2 := InputReplay.new()
	_expect(v2.import_document(v2_document), "Replay v2 must migrate into Replay v4 storage")
	_expect(v2.begin_playback("ruleset-test-hash", "build-test-hash", 60, "environment-test-hash", "clear", "night"), "Migrated replay v2 must remain playable")
	var v2_frame := v2.next_input(31, 301)
	_expect(InputFrame.is_valid(v2_frame) and is_zero_approx(v2_frame.clutch) and is_zero_approx(v2_frame.handbrake) and not v2_frame.reverse_select, "Replay v2 migration must neutralize v3-only intents")
	var v3_document: Dictionary = document.duplicate(true)
	v3_document.format_version = 3
	v3_document.frames = []
	for encoded in document.frames:
		var values := Array(encoded)
		var signed_throttle := -float(values[1]) if float(values[1]) > 0.001 else float(values[0])
		v3_document.frames.append([signed_throttle, values[2], values[3], values[4], values[5], values[6], values[7], values[8], values[9], values[10], values[11], values[12]])
	var v3 := InputReplay.new()
	_expect(v3.import_document(v3_document), "Replay v3 must import into dual-pedal Replay v4 storage")
	_expect(v3.begin_playback("ruleset-test-hash", "build-test-hash", 60, "environment-test-hash", "clear", "night"), "Migrated replay v3 must remain playable")
	var v3_frame := v3.next_input(32, 302)
	_expect(InputFrame.is_valid(v3_frame) and is_equal_approx(v3_frame.throttle, 0.62) and is_zero_approx(v3_frame.brake) and is_equal_approx(v3_frame.clutch, 0.45), "Replay v3 migration must recover the signed pedal and preserve drivetrain intents")
	var oversized_demo := {
		"format_version": 1,
		"id": "oversized",
		"segments": [{
			"ticks": InputReplay.MAX_FRAMES + 1,
			"throttle": 0.0,
			"steer": 0.0,
			"drift": false,
			"jump": false,
		}],
	}
	_expect(not InputReplay.validate_demo(oversized_demo).is_empty(), "Demo aggregate limit must reject before expansion")

	var demo := InputReplay.new()
	var demo_started := demo.begin_demo("res://data/replays/rwd_ring_demo.json", start, metadata)
	_expect(demo_started, "Validated built-in demo must begin playback: %s" % demo.last_error)
	_expect(demo.frames.size() == 253, "Migrated run-length demo must expand deterministically")
	var consumed := 0
	while demo.is_playing():
		var demo_frame: Dictionary = demo.next_input(consumed + 1, consumed + 1)
		_expect(InputFrame.is_valid(demo_frame), "Every expanded demo value must decode to the canonical frame")
		consumed += 1
	_expect(consumed == 254 and demo.progress() == 1.0, "Demo must finish predictably after all expanded frames")

	_finish()


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("REPLAY EXPECTATION FAILED: " + message)


func _finish() -> void:
	if _failures > 0:
		push_error("REPLAY_TESTS_FAILED count=%d" % _failures)
		quit(1)
		return
	print("REPLAY_TESTS_OK")
	quit(0)
