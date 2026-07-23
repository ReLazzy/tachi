extends RefCounted

const FORMAT_VERSION := 3
const MAX_COUNTER := 2147483647
const MAX_SEQUENCE_ADVANCE := 120
const MAX_TICK_ADVANCE := 120
const FIELD_NAMES := [
	"format_version",
	"sequence",
	"client_tick",
	"throttle",
	"brake",
	"steer",
	"weight_transfer",
	"boost",
	"jump",
	"reset_request",
	"shift_up",
	"shift_down",
	"transmission_toggle",
	"clutch",
	"handbrake",
	"reverse_select",
]


static func create(
	sequence: int,
	client_tick: int,
	throttle: float,
	brake: float,
	steer: float,
	weight_transfer: bool,
	boost: bool,
	jump := false,
	reset_request := false,
	shift_up := false,
	shift_down := false,
	transmission_toggle := false,
	clutch := 0.0,
	handbrake := 0.0,
	reverse_select := false,
) -> Dictionary:
	var safe_brake := clampf(brake if is_finite(brake) else 0.0, 0.0, 1.0)
	var safe_throttle := clampf(throttle if is_finite(throttle) else 0.0, 0.0, 1.0)
	var safe_shift_up := bool(shift_up)
	var safe_shift_down := bool(shift_down)
	if safe_shift_up and safe_shift_down:
		safe_shift_up = false
		safe_shift_down = false
	return {
		"format_version": FORMAT_VERSION,
		"sequence": clampi(sequence, 0, MAX_COUNTER),
		"client_tick": clampi(client_tick, 0, MAX_COUNTER),
		"throttle": safe_throttle,
		"brake": safe_brake,
		"steer": clampf(steer if is_finite(steer) else 0.0, -1.0, 1.0),
		"weight_transfer": weight_transfer,
		"boost": boost,
		"jump": bool(jump),
		"reset_request": bool(reset_request),
		"shift_up": safe_shift_up,
		"shift_down": safe_shift_down,
		"transmission_toggle": bool(transmission_toggle),
		# Pedal convention: 0 = released/engaged driveline, 1 = fully pressed.
		"clutch": clampf(clutch if is_finite(clutch) else 0.0, 0.0, 1.0),
		"handbrake": clampf(handbrake if is_finite(handbrake) else 0.0, 0.0, 1.0),
		"reverse_select": bool(reverse_select),
	}


static func neutral(sequence := 0, client_tick := 0) -> Dictionary:
	return create(sequence, client_tick, 0.0, 0.0, 0.0, false, false, false, false, false, false, false)


static func from_signed_replay(
	sequence: int,
	client_tick: int,
	signed_throttle: float,
	steer: float,
	weight_transfer: bool,
	jump: bool,
	shift_up := false,
	shift_down := false,
	transmission_toggle := false,
	boost := false,
	reset_request := false,
	clutch := 0.0,
	handbrake := 0.0,
	reverse_select := false,
) -> Dictionary:
	return create(
		sequence,
		client_tick,
		maxf(signed_throttle, 0.0),
		maxf(-signed_throttle, 0.0),
		steer,
		weight_transfer,
		boost,
		jump,
		reset_request,
		shift_up,
		shift_down,
		transmission_toggle,
		clutch,
		handbrake,
		reverse_select
	)


static func from_legacy_controls(sequence: int, client_tick: int, controls: Dictionary) -> Dictionary:
	var signed_throttle := _finite_or(float(controls.get("throttle", 0.0)), 0.0)
	var explicit_brake := _finite_or(float(controls.get("brake", 0.0)), 0.0)
	var brake := maxf(explicit_brake, maxf(-signed_throttle, 0.0))
	return create(
		sequence,
		client_tick,
		maxf(signed_throttle, 0.0),
		brake,
		_finite_or(float(controls.get("steer", 0.0)), 0.0),
		bool(controls.get("weight_transfer", controls.get("drift_assist", false))),
		bool(controls.get("boost", false)),
		bool(controls.get("jump", false)),
		bool(controls.get("reset_request", controls.get("reset", false))),
		bool(controls.get("shift_up", false)),
		bool(controls.get("shift_down", false)),
		bool(controls.get("transmission_toggle", false)),
		_finite_or(float(controls.get("clutch", 0.0)), 0.0),
		_finite_or(float(controls.get("handbrake", 0.0)), 0.0),
		bool(controls.get("reverse_select", false))
	)


static func validate(candidate: Variant) -> Array[String]:
	var errors: Array[String] = []
	if not candidate is Dictionary:
		return ["input frame must be a dictionary"]
	if candidate.keys().size() != FIELD_NAMES.size():
		errors.append("input frame must have exact field count")
	for field in FIELD_NAMES:
		if not candidate.has(field):
			errors.append("input frame missing %s" % field)
	if not _integer(candidate.get("format_version")) or int(candidate.get("format_version", 0)) != FORMAT_VERSION:
		errors.append("unsupported input frame format")
	for field in ["sequence", "client_tick"]:
		var value: Variant = candidate.get(field)
		if not _integer(value) or int(value) < 0 or int(value) > MAX_COUNTER:
			errors.append("input frame %s is invalid" % field)
	for field in ["throttle", "brake", "clutch", "handbrake"]:
		if not _bounded_number(candidate.get(field), 0.0, 1.0):
			errors.append("input frame %s must be finite within 0..1" % field)
	if not _bounded_number(candidate.get("steer"), -1.0, 1.0):
		errors.append("input frame steer must be finite within -1..1")
	for field in ["weight_transfer", "boost", "jump", "reset_request", "shift_up", "shift_down", "transmission_toggle", "reverse_select"]:
		if not candidate.get(field) is bool:
			errors.append("input frame %s must be boolean" % field)
	if candidate.get("shift_up") is bool and candidate.get("shift_down") is bool and bool(candidate.shift_up) and bool(candidate.shift_down):
		errors.append("input frame shift_up and shift_down are mutually exclusive")
	return errors


static func validate_progression(
	candidate: Variant,
	last_sequence: int,
	last_client_tick: int,
	maximum_sequence_advance := MAX_SEQUENCE_ADVANCE,
	maximum_tick_advance := MAX_TICK_ADVANCE,
) -> Array[String]:
	var errors := validate(candidate)
	if not errors.is_empty() or last_sequence < 0:
		return errors
	var sequence := int(candidate.sequence)
	var client_tick := int(candidate.client_tick)
	if sequence <= last_sequence:
		errors.append("input frame sequence is duplicate or stale")
	elif sequence - last_sequence > maximum_sequence_advance:
		errors.append("input frame sequence is too far ahead")
	if client_tick <= last_client_tick:
		errors.append("input frame client_tick is duplicate or stale")
	elif client_tick - last_client_tick > maximum_tick_advance:
		errors.append("input frame client_tick is too far ahead")
	return errors


static func is_valid(candidate: Variant) -> bool:
	return validate(candidate).is_empty()


static func _finite_or(value: float, fallback: float) -> float:
	return value if is_finite(value) else fallback


static func _bounded_number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= minimum and float(value) <= maximum


static func _integer(value: Variant) -> bool:
	return value is int
