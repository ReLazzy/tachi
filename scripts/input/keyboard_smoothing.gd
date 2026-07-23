extends RefCounted

# Pure per-axis input smoother. Keyboards produce binary 0/1 values that make
# throttle/brake/steer feel snappy and unrealistic in an arcade kart. This helper
# applies asymmetric rise/fall rates so keyboard input becomes readable and
# analog input (already smooth) is only mildly delayed. It has no scene, input
# device or ruleset dependency and is fully testable in isolation.


static func defaults() -> Dictionary:
	return {
		"throttle_rise_per_second": 6.0,
		"throttle_fall_per_second": 10.0,
		"brake_rise_per_second": 8.0,
		"brake_fall_per_second": 14.0,
		"steer_rise_per_second": 8.0,
		"steer_fall_per_second": 12.0,
	}


static func smooth_pedal(previous: float, raw: float, rise: float, fall: float, delta: float) -> float:
	var safe_delta := clampf(delta if is_finite(delta) else 0.0, 0.0, 0.05)
	var safe_previous := 0.0 if not is_finite(previous) else clampf(previous, 0.0, 1.0)
	var safe_raw := 0.0 if not is_finite(raw) else clampf(raw, 0.0, 1.0)
	var rate := maxf(rise if safe_raw > safe_previous else fall, 0.0)
	return clampf(move_toward(safe_previous, safe_raw, rate * safe_delta), 0.0, 1.0)


static func smooth_steer(previous: float, raw: float, rise: float, fall: float, delta: float) -> float:
	var safe_delta := clampf(delta if is_finite(delta) else 0.0, 0.0, 0.05)
	var safe_previous := 0.0 if not is_finite(previous) else clampf(previous, -1.0, 1.0)
	var safe_raw := 0.0 if not is_finite(raw) else clampf(raw, -1.0, 1.0)
	# Fall when the input is heading back toward zero from either side; rise
	# when moving away from zero or crossing centre.
	var moving_away := absf(safe_raw) > absf(safe_previous)
	var rate := maxf(rise if moving_away else fall, 0.0)
	return clampf(move_toward(safe_previous, safe_raw, rate * safe_delta), -1.0, 1.0)
