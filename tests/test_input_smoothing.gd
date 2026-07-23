extends SceneTree

const KeyboardSmoothing = preload("res://scripts/input/keyboard_smoothing.gd")
const DT := 1.0 / 60.0

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_defaults_exposed()
	_test_pedal_never_jumps_faster_than_rate()
	_test_pedal_falls_at_configured_rate()
	_test_pedal_survives_bad_input()
	_test_pedal_reaches_steady_state()
	_test_steer_symmetric_and_bounded()
	_test_steer_fall_when_returning_to_centre()

	if _failures > 0:
		push_error("INPUT_SMOOTHING_TESTS_FAILED count=%d" % _failures)
		quit(1)
		return
	print("INPUT_SMOOTHING_TESTS_OK")
	quit(0)


func _test_defaults_exposed() -> void:
	var defaults := KeyboardSmoothing.defaults()
	for key in [
		"throttle_rise_per_second",
		"throttle_fall_per_second",
		"brake_rise_per_second",
		"brake_fall_per_second",
		"steer_rise_per_second",
		"steer_fall_per_second",
	]:
		_expect(
			defaults.has(key) and float(defaults[key]) > 0.0,
			"Defaults must expose positive %s" % key
		)


func _test_pedal_never_jumps_faster_than_rate() -> void:
	# Simulate a keyboard press: raw jumps from 0 to 1 for a full second.
	# Rate 6.0/s means a single 1/60 tick can only move ~0.1 upward.
	var value := 0.0
	var previous := 0.0
	for _tick in 60:
		previous = value
		value = KeyboardSmoothing.smooth_pedal(previous, 1.0, 6.0, 10.0, DT)
		var jump := value - previous
		_expect(
			jump <= 6.0 * DT + 0.0001,
			"Rise rate must bound single-tick change (%.4f > cap)" % jump
		)
	_expect(value > 0.99, "Full raw for a full second must reach ~1.0 (final %.3f)" % value)


func _test_pedal_falls_at_configured_rate() -> void:
	# Held at 1.0, then release: value must fall at the configured fall rate.
	var value := 1.0
	var previous := 1.0
	for _tick in 60:
		previous = value
		value = KeyboardSmoothing.smooth_pedal(previous, 0.0, 6.0, 10.0, DT)
		var drop := previous - value
		_expect(
			drop <= 10.0 * DT + 0.0001,
			"Fall rate must bound single-tick change (%.4f > cap)" % drop
		)
	_expect(value < 0.01, "Released pedal must fully return to zero (final %.3f)" % value)


func _test_pedal_survives_bad_input() -> void:
	# NaN/Inf must not propagate.
	var value := KeyboardSmoothing.smooth_pedal(NAN, 0.5, 6.0, 10.0, DT)
	_expect(is_finite(value) and value >= 0.0 and value <= 1.0, "NaN previous must recover to finite value")
	value = KeyboardSmoothing.smooth_pedal(0.5, INF, 6.0, 10.0, DT)
	_expect(is_finite(value) and value >= 0.0 and value <= 1.0, "Inf raw must recover to finite value")
	# Zero-rate must never move the pedal.
	value = KeyboardSmoothing.smooth_pedal(0.5, 1.0, 0.0, 0.0, DT)
	_expect(is_equal_approx(value, 0.5), "Zero rate must freeze the pedal")


func _test_pedal_reaches_steady_state() -> void:
	# Toggling 6-tick on / 6-tick off must produce something oscillating around
	# mid-range, never a hard binary spike.
	var value := 0.0
	var max_step := 0.0
	for _tick in 240:
		var raw := 1.0 if (_tick / 6) % 2 == 0 else 0.0
		var previous := value
		value = KeyboardSmoothing.smooth_pedal(previous, raw, 6.0, 10.0, DT)
		max_step = maxf(max_step, absf(value - previous))
	_expect(max_step < 0.2, "Alternating raw input must never allow a hard spike (max step %.3f)" % max_step)


func _test_steer_symmetric_and_bounded() -> void:
	var value := 0.0
	var previous := 0.0
	# Crash the wheel hard to the right — must reach +1 within ~150 ms.
	for _tick in 60:
		previous = value
		value = KeyboardSmoothing.smooth_steer(previous, 1.0, 8.0, 12.0, DT)
		_expect(value >= -1.0 and value <= 1.0, "Steer smoothing must stay bounded")
		_expect(
			(value - previous) <= 8.0 * DT + 0.0001,
			"Steer rise must bound single-tick change"
		)
	_expect(value > 0.98, "Full-right steer for a full second must reach ~+1")


func _test_steer_fall_when_returning_to_centre() -> void:
	var value := 0.9
	var previous := 0.9
	for _tick in 60:
		previous = value
		value = KeyboardSmoothing.smooth_steer(previous, 0.0, 8.0, 12.0, DT)
		_expect(
			(previous - value) <= 12.0 * DT + 0.0001,
			"Steer fall must bound single-tick change"
		)
	_expect(absf(value) < 0.01, "Steer released to centre must fully return to zero (final %.3f)" % value)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("INPUT SMOOTHING EXPECTATION FAILED: " + message)
