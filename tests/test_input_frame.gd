extends SceneTree

const InputFrame = preload("res://scripts/input/input_frame.gd")

var _failures := 0


func _init() -> void:
	var frame := InputFrame.create(1, 100, 0.72, 0.0, -0.35, true, false, false, false, false, false, true, 0.65, 0.4, true)
	_expect(InputFrame.validate(frame).is_empty(), "Canonical constructed frame must validate")
	_expect(frame.keys().size() == InputFrame.FIELD_NAMES.size(), "Canonical frame must have one exact shape")
	_expect(frame.format_version == 3 and frame.transmission_toggle and is_equal_approx(frame.clutch, 0.65) and is_equal_approx(frame.handbrake, 0.4) and frame.reverse_select, "InputFrame v3 must carry clutch, brake and direction intents")
	var braking := InputFrame.create(2, 101, 0.8, 0.6, 0.0, false, false)
	_expect(braking.throttle == 0.8 and braking.brake == 0.6 and InputFrame.is_valid(braking), "Canonical frame must preserve simultaneous pedal intent for front-brake burnout and advanced driving")
	var replay := InputFrame.from_signed_replay(3, 102, -0.75, 0.2, true, false)
	_expect(replay.throttle == 0.0 and replay.brake == 0.75 and replay.weight_transfer, "Signed replay axis must map to the same canonical frame")

	var extra: Dictionary = frame.duplicate(true)
	extra["peer_id"] = 7
	_expect(not InputFrame.validate(extra).is_empty(), "Unknown identity fields must reject")
	var missing: Dictionary = frame.duplicate(true)
	missing.erase("boost")
	_expect(not InputFrame.validate(missing).is_empty(), "Missing fields must reject")
	var hostile: Dictionary = frame.duplicate(true)
	hostile.steer = NAN
	_expect(not InputFrame.validate(hostile).is_empty(), "Non-finite axes must reject")
	var wrong_bool: Dictionary = frame.duplicate(true)
	wrong_bool.boost = 1
	_expect(not InputFrame.validate(wrong_bool).is_empty(), "Numeric flags must not pass as booleans")
	var wrong_counter: Dictionary = frame.duplicate(true)
	wrong_counter.sequence = 1.0
	_expect(not InputFrame.validate(wrong_counter).is_empty(), "Counter fields must be integers, not merely integral numbers")
	var hostile_clutch: Dictionary = frame.duplicate(true)
	hostile_clutch.clutch = 1.2
	_expect(not InputFrame.validate(hostile_clutch).is_empty(), "Imported clutch values outside 0..1 must reject")
	var legacy_live: Dictionary = frame.duplicate(true)
	legacy_live.format_version = 2
	_expect(not InputFrame.validate(legacy_live).is_empty(), "Live InputFrame v2 must reject instead of bypassing replay migration")
	var shift_conflict: Dictionary = frame.duplicate(true)
	shift_conflict.transmission_toggle = false
	shift_conflict.shift_up = true
	shift_conflict.shift_down = true
	_expect(not InputFrame.validate(shift_conflict).is_empty(), "Imported simultaneous up/down shifts must reject")

	_expect(InputFrame.validate_progression(InputFrame.create(2, 101, 0.0, 0.0, 0.0, false, false), 1, 100).is_empty(), "Next sequence/tick must pass")
	_expect(not InputFrame.validate_progression(frame, 1, 100).is_empty(), "Duplicate sequence/tick must reject")
	_expect(not InputFrame.validate_progression(InputFrame.create(500, 101, 0.0, 0.0, 0.0, false, false), 1, 100).is_empty(), "Excessive future sequence must reject")
	_expect(not InputFrame.validate_progression(InputFrame.create(2, 500, 0.0, 0.0, 0.0, false, false), 1, 100).is_empty(), "Excessive future tick must reject")

	if _failures > 0:
		push_error("INPUT_FRAME_TESTS_FAILED count=%d" % _failures)
		quit(1)
		return
	print("INPUT_FRAME_TESTS_OK")
	quit(0)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("INPUT FRAME EXPECTATION FAILED: " + message)
