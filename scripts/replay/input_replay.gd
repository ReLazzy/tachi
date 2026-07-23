extends RefCounted

const InputFrame = preload("res://scripts/input/input_frame.gd")

signal state_changed(mode_name: String, current_frame: int, total_frames: int)
signal playback_finished

const FORMAT_VERSION := 4
const V3_FORMAT_VERSION := 3
const V2_FORMAT_VERSION := 2
const LEGACY_FORMAT_VERSION := 1
const PHYSICS_HZ := 60
const MAX_FRAMES := PHYSICS_HZ * 180
const MAX_SEGMENTS := 1024
const MAX_FILE_BYTES := 2 * 1024 * 1024
const MAX_METADATA_KEYS := 12
const MAX_METADATA_TEXT := 256
const MAX_ABS_ORIGIN := 100000.0
const LAST_REPLAY_PATH := "user://replays/last_input_replay.json"

enum Mode { IDLE, RECORDING, PLAYBACK }

var mode := Mode.IDLE
var frames: Array = []
var playback_index := 0
var start_transform := Transform3D.IDENTITY
var metadata: Dictionary = {}
var demo_id := ""
var last_error := ""


func begin_recording(at: Transform3D, replay_metadata: Dictionary) -> bool:
	last_error = ""
	var errors := _validate_start_transform(at)
	errors.append_array(_validate_metadata(replay_metadata))
	if not errors.is_empty():
		last_error = errors[0]
		return false
	mode = Mode.RECORDING
	frames.clear()
	playback_index = 0
	start_transform = at
	metadata = replay_metadata.duplicate(true)
	demo_id = ""
	state_changed.emit(mode_name(), 0, 0)
	return true


func capture(input_frame: Dictionary) -> bool:
	if mode != Mode.RECORDING:
		return false
	var input_errors := InputFrame.validate(input_frame)
	if not input_errors.is_empty():
		last_error = "cannot capture invalid input frame: " + input_errors[0]
		return false
	if frames.size() >= MAX_FRAMES:
		finish_recording()
		return false
	frames.append(_encode_frame(input_frame))
	state_changed.emit(mode_name(), frames.size(), frames.size())
	return true


func finish_recording(save_to_disk := true, path := LAST_REPLAY_PATH) -> bool:
	if mode != Mode.RECORDING:
		return false
	mode = Mode.IDLE
	var has_frames := not frames.is_empty()
	var saved := not save_to_disk or (has_frames and save_to(path))
	state_changed.emit(mode_name(), frames.size(), frames.size())
	return has_frames and saved


func begin_last_playback(expected_ruleset_hash: String, expected_build_hash: String) -> bool:
	if not load_from(LAST_REPLAY_PATH):
		return false
	return begin_playback(expected_ruleset_hash, expected_build_hash, Engine.physics_ticks_per_second)


func begin_playback(
	expected_ruleset_hash: String,
	expected_build_hash: String,
	expected_physics_hz := PHYSICS_HZ,
	expected_environment_hash := "",
	expected_weather_id := "",
	expected_time_id := "",
) -> bool:
	last_error = ""
	if frames.is_empty():
		last_error = "replay has no frames"
		return false
	if String(metadata.get("ruleset_hash", "")) != expected_ruleset_hash:
		last_error = "ruleset hash mismatch"
		return false
	if String(metadata.get("build_hash", "")) != expected_build_hash:
		last_error = "build hash mismatch"
		return false
	if int(metadata.get("physics_hz", 0)) != expected_physics_hz or expected_physics_hz != PHYSICS_HZ:
		last_error = "physics rate mismatch"
		return false
	if not expected_environment_hash.is_empty() and String(metadata.get("environment_hash", "")) != expected_environment_hash:
		last_error = "environment hash mismatch"
		return false
	if not expected_weather_id.is_empty() and String(metadata.get("weather_id", "")) != expected_weather_id:
		last_error = "weather mismatch"
		return false
	if not expected_time_id.is_empty() and String(metadata.get("time_id", "")) != expected_time_id:
		last_error = "time-of-day mismatch"
		return false
	mode = Mode.PLAYBACK
	playback_index = 0
	state_changed.emit(mode_name(), 0, frames.size())
	return true


func begin_demo(path: String, at: Transform3D, replay_metadata: Dictionary) -> bool:
	last_error = ""
	var start_errors := _validate_start_transform(at)
	start_errors.append_array(_validate_metadata(replay_metadata))
	if not start_errors.is_empty():
		last_error = start_errors[0]
		return false
	var parsed: Variant = _read_bounded_json(path)
	if not parsed is Dictionary:
		return false
	var errors := validate_demo(parsed)
	if not errors.is_empty():
		last_error = errors[0]
		return false
	var expanded: Array = []
	for segment_value in parsed.segments:
		var segment: Dictionary = segment_value
		var encoded := _encode_demo_segment(segment)
		for _tick in int(segment.ticks):
			expanded.append(encoded.duplicate())
	frames = expanded
	start_transform = at
	metadata = replay_metadata.duplicate(true)
	demo_id = String(parsed.get("id", ""))
	return begin_playback(
		String(metadata.ruleset_hash),
		String(metadata.build_hash),
		int(metadata.physics_hz)
	)


func next_input(sequence := 0, client_tick := 0) -> Dictionary:
	if mode != Mode.PLAYBACK:
		return neutral_input(sequence, client_tick)
	if playback_index >= frames.size():
		mode = Mode.IDLE
		state_changed.emit(mode_name(), frames.size(), frames.size())
		playback_finished.emit()
		return neutral_input(sequence, client_tick)
	var result := _decode_frame(frames[playback_index], sequence, client_tick)
	playback_index += 1
	state_changed.emit(mode_name(), playback_index, frames.size())
	return result


func cancel_active() -> void:
	if mode == Mode.IDLE:
		return
	mode = Mode.IDLE
	state_changed.emit(mode_name(), current_frame(), frames.size())


func save_to(path: String) -> bool:
	last_error = ""
	if frames.is_empty():
		last_error = "replay has no frames"
		return false
	var document := export_document()
	var errors := validate_document(document)
	if not errors.is_empty():
		last_error = errors[0]
		return false
	var directory := ProjectSettings.globalize_path(path.get_base_dir())
	if not DirAccess.dir_exists_absolute(directory) and DirAccess.make_dir_recursive_absolute(directory) != OK:
		last_error = "cannot create replay directory"
		return false
	var encoded := JSON.stringify(document)
	if encoded.to_utf8_buffer().size() > MAX_FILE_BYTES:
		last_error = "replay exceeds byte limit"
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		last_error = "cannot open replay for writing"
		return false
	file.store_string(encoded)
	file.flush()
	return true


func load_from(path: String) -> bool:
	last_error = ""
	var parsed: Variant = _read_bounded_json(path)
	if not parsed is Dictionary:
		return false
	return import_document(parsed)


func import_document(document: Dictionary) -> bool:
	last_error = ""
	var errors := validate_document(document)
	if not errors.is_empty():
		last_error = errors[0]
		return false
	var source_version := int(document.get("format_version", LEGACY_FORMAT_VERSION))
	frames.clear()
	for encoded in document.frames:
		frames.append(_migrate_encoded_frame(Array(encoded), source_version))
	metadata = Dictionary(document.metadata).duplicate(true)
	var start: Dictionary = document.start
	var origin: Array = start.origin
	start_transform = Transform3D(
		Basis(Vector3.UP, float(start.yaw)),
		Vector3(float(origin[0]), float(origin[1]), float(origin[2]))
	)
	playback_index = 0
	mode = Mode.IDLE
	demo_id = ""
	return true


func export_document() -> Dictionary:
	return {
		"format_version": FORMAT_VERSION,
		"physics_hz": PHYSICS_HZ,
		"metadata": metadata.duplicate(true),
		"start": {
			"origin": [start_transform.origin.x, start_transform.origin.y, start_transform.origin.z],
			"yaw": start_transform.basis.get_euler().y,
		},
		"frames": frames.duplicate(true),
	}


func is_recording() -> bool:
	return mode == Mode.RECORDING


func is_playing() -> bool:
	return mode == Mode.PLAYBACK


func mode_name() -> String:
	match mode:
		Mode.RECORDING:
			return "recording"
		Mode.PLAYBACK:
			return "playback"
		_:
			return "idle"


func current_frame() -> int:
	return frames.size() if mode == Mode.RECORDING else playback_index


func progress() -> float:
	if frames.is_empty():
		return 0.0
	return clampf(float(current_frame()) / float(frames.size()), 0.0, 1.0)


func neutral_input(sequence := 0, client_tick := 0) -> Dictionary:
	return InputFrame.neutral(sequence, client_tick)


static func validate_document(document: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var version: Variant = document.get("format_version")
	if not _integer(version) or int(version) not in [LEGACY_FORMAT_VERSION, V2_FORMAT_VERSION, V3_FORMAT_VERSION, FORMAT_VERSION]:
		errors.append("unsupported replay format")
	var parsed_version := int(version) if _integer(version) else -1
	if not _integer(document.get("physics_hz")) or int(document.get("physics_hz", 0)) != PHYSICS_HZ:
		errors.append("invalid physics rate")
	var metadata_value: Variant = document.get("metadata")
	if not metadata_value is Dictionary:
		errors.append("metadata must be a dictionary")
	else:
		errors.append_array(_validate_metadata(metadata_value))
	var start_value: Variant = document.get("start")
	if not start_value is Dictionary:
		errors.append("start must be a dictionary")
	else:
		errors.append_array(_validate_start_dictionary(start_value))
	var frames_value: Variant = document.get("frames")
	if not frames_value is Array or frames_value.is_empty() or frames_value.size() > MAX_FRAMES:
		errors.append("frames must be a bounded non-empty array")
		return errors
	var expected_frame_size := 4 if parsed_version == LEGACY_FORMAT_VERSION else (9 if parsed_version == V2_FORMAT_VERSION else (12 if parsed_version == V3_FORMAT_VERSION else 13))
	for frame_value in frames_value:
		if not frame_value is Array or frame_value.size() != expected_frame_size:
			errors.append("frame has wrong value count for replay version")
			continue
		if expected_frame_size == 13:
			if not _positive_unit_number(frame_value[0]) or not _positive_unit_number(frame_value[1]) or not _unit_number(frame_value[2]):
				errors.append("frame pedal/steer axes must be finite and in canonical ranges")
		else:
			if not _unit_number(frame_value[0]) or not _unit_number(frame_value[1]):
				errors.append("frame axes must be finite and within -1..1")
		var flag_indices := [3, 4, 5, 6, 7, 8, 9, 12] if expected_frame_size == 13 else (range(2, expected_frame_size) if expected_frame_size < 12 else [2, 3, 4, 5, 6, 7, 8, 11])
		for flag_index in flag_indices:
			if not _binary_integer(frame_value[flag_index]):
				errors.append("frame flags must be integer 0 or 1")
		if expected_frame_size == 12 and (not _positive_unit_number(frame_value[9]) or not _positive_unit_number(frame_value[10])):
			errors.append("clutch and handbrake must be finite within 0..1")
		if expected_frame_size == 13 and (not _positive_unit_number(frame_value[10]) or not _positive_unit_number(frame_value[11])):
			errors.append("clutch and handbrake must be finite within 0..1")
		if expected_frame_size == 13 and int(frame_value[6]) == 1 and int(frame_value[7]) == 1:
			errors.append("replay shift flags are mutually exclusive")
		elif expected_frame_size >= 9 and expected_frame_size < 13 and int(frame_value[5]) == 1 and int(frame_value[6]) == 1:
			errors.append("replay shift flags are mutually exclusive")
	return errors


static func validate_demo(document: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var version: Variant = document.get("format_version")
	if not _integer(version) or int(version) not in [LEGACY_FORMAT_VERSION, V2_FORMAT_VERSION, V3_FORMAT_VERSION, FORMAT_VERSION]:
		errors.append("unsupported replay format")
	var id_value: Variant = document.get("id", "")
	if not id_value is String or id_value.is_empty() or id_value.length() > MAX_METADATA_TEXT:
		errors.append("demo id must be a bounded string")
	var segments_value: Variant = document.get("segments")
	if not segments_value is Array or segments_value.is_empty() or segments_value.size() > MAX_SEGMENTS:
		errors.append("segments must be a bounded non-empty array")
		return errors
	var total_frames := 0
	for segment_value in segments_value:
		if not segment_value is Dictionary:
			errors.append("segment must be a dictionary")
			continue
		var ticks: Variant = segment_value.get("ticks")
		if not _integer(ticks) or int(ticks) < 1:
			errors.append("segment ticks must be a positive integer")
			continue
		total_frames += int(ticks)
		if total_frames > MAX_FRAMES:
			errors.append("expanded replay exceeds frame limit")
		if not _unit_number(segment_value.get("throttle")) or not _unit_number(segment_value.get("steer")):
			errors.append("segment axes must be finite and within -1..1")
		if not segment_value.get("drift") is bool or not segment_value.get("jump") is bool:
			errors.append("segment flags must be boolean")
	return errors


func _encode_frame(input_frame: Dictionary) -> Array:
	return [
		float(input_frame.throttle),
		float(input_frame.brake),
		float(input_frame.steer),
		1 if bool(input_frame.weight_transfer) else 0,
		1 if bool(input_frame.jump) else 0,
		1 if bool(input_frame.boost) else 0,
		1 if bool(input_frame.shift_up) else 0,
		1 if bool(input_frame.shift_down) else 0,
		1 if bool(input_frame.transmission_toggle) else 0,
		1 if bool(input_frame.reset_request) else 0,
		float(input_frame.clutch),
		float(input_frame.handbrake),
		1 if bool(input_frame.reverse_select) else 0,
	]


func _encode_demo_segment(segment: Dictionary) -> Array:
	var signed_throttle := clampf(float(segment.throttle), -1.0, 1.0)
	return [
		maxf(signed_throttle, 0.0),
		maxf(-signed_throttle, 0.0),
		clampf(float(segment.steer), -1.0, 1.0),
		1 if bool(segment.drift) else 0,
		1 if bool(segment.jump) else 0,
		0,
		0,
		0,
		0,
		0,
		0.0,
		0.0,
		0,
	]


func _decode_frame(encoded: Array, sequence: int, client_tick: int) -> Dictionary:
	var source_version := LEGACY_FORMAT_VERSION if encoded.size() == 4 else (V2_FORMAT_VERSION if encoded.size() == 9 else (V3_FORMAT_VERSION if encoded.size() == 12 else FORMAT_VERSION))
	var migrated := _migrate_encoded_frame(encoded, source_version)
	return InputFrame.create(
		sequence,
		client_tick,
		float(migrated[0]),
		float(migrated[1]),
		float(migrated[2]),
		int(migrated[3]) == 1,
		int(migrated[5]) == 1,
		int(migrated[4]) == 1,
		int(migrated[9]) == 1,
		int(migrated[6]) == 1,
		int(migrated[7]) == 1,
		int(migrated[8]) == 1,
		float(migrated[10]),
		float(migrated[11]),
		int(migrated[12]) == 1
	)


static func _migrate_encoded_frame(encoded: Array, source_version: int) -> Array:
	if source_version == FORMAT_VERSION and encoded.size() == 13:
		return encoded.duplicate()
	var old_frame: Array
	if source_version == LEGACY_FORMAT_VERSION or encoded.size() == 4:
		old_frame = [encoded[0], encoded[1], encoded[2], encoded[3], 0, 0, 0, 0, 0, 0.0, 0.0, 0]
	elif source_version == V2_FORMAT_VERSION or encoded.size() == 9:
		old_frame = encoded.duplicate() + [0.0, 0.0, 0]
	else:
		old_frame = encoded.duplicate()
	var signed_throttle := float(old_frame[0])
	return [
		maxf(signed_throttle, 0.0),
		maxf(-signed_throttle, 0.0),
		old_frame[1], old_frame[2], old_frame[3], old_frame[4], old_frame[5],
		old_frame[6], old_frame[7], old_frame[8], old_frame[9], old_frame[10], old_frame[11],
	]


func _read_bounded_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		last_error = "replay file does not exist"
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = "cannot open replay file"
		return null
	if file.get_length() <= 0 or file.get_length() > MAX_FILE_BYTES:
		last_error = "replay file size is invalid"
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		last_error = "replay JSON must be a dictionary"
		return null
	return parsed


static func _validate_metadata(value: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if value.keys().size() > MAX_METADATA_KEYS:
		errors.append("metadata has too many fields")
	for key in ["ruleset_id", "ruleset_hash", "build_hash"]:
		var field: Variant = value.get(key)
		if not field is String or field.is_empty() or field.length() > MAX_METADATA_TEXT:
			errors.append("metadata %s must be a bounded string" % key)
	for key in ["environment_hash", "weather_id", "time_id"]:
		if value.has(key) and (not value.get(key) is String or String(value.get(key)).is_empty() or String(value.get(key)).length() > MAX_METADATA_TEXT):
			errors.append("metadata %s must be a bounded string" % key)
	if not _integer(value.get("physics_hz")) or int(value.get("physics_hz", 0)) != PHYSICS_HZ:
		errors.append("metadata physics rate is invalid")
	var feel: Variant = value.get("feel_overrides", {})
	if not feel is Dictionary or feel.keys().size() > 12:
		errors.append("feel metadata must be a bounded dictionary")
	else:
		for multiplier in feel.values():
			if not _finite_number(multiplier) or absf(float(multiplier)) > 4.0:
				errors.append("feel metadata value is invalid")
	return errors


static func _validate_start_dictionary(value: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var origin: Variant = value.get("origin")
	if not origin is Array or origin.size() != 3:
		errors.append("start origin must contain three values")
	else:
		for component in origin:
			if not _finite_number(component) or absf(float(component)) > MAX_ABS_ORIGIN:
				errors.append("start origin component is invalid")
	var yaw: Variant = value.get("yaw")
	if not _finite_number(yaw) or absf(float(yaw)) > 1000.0:
		errors.append("start yaw is invalid")
	return errors


static func _validate_start_transform(value: Transform3D) -> Array[String]:
	return _validate_start_dictionary({
		"origin": [value.origin.x, value.origin.y, value.origin.z],
		"yaw": value.basis.get_euler().y,
	})


static func _finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


static func _unit_number(value: Variant) -> bool:
	return _finite_number(value) and absf(float(value)) <= 1.0


static func _positive_unit_number(value: Variant) -> bool:
	return _finite_number(value) and float(value) >= 0.0 and float(value) <= 1.0


static func _integer(value: Variant) -> bool:
	# JSON numbers do not retain a distinct integer type after parsing, so enforce
	# mathematical integrality instead of relying on Variant's runtime tag.
	return _finite_number(value) and is_equal_approx(float(value), roundf(float(value)))


static func _binary_integer(value: Variant) -> bool:
	return _integer(value) and int(value) in [0, 1]
