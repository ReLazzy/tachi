extends Node

signal recording_status_changed(active: bool, path: String, message: String)

@export var kart_path: NodePath
@export var enabled := true
@export_range(1.0, 60.0, 1.0) var sample_hz := 10.0
@export var output_directory := "user://telemetry"
@export var max_file_bytes := 4 * 1024 * 1024
@export var write_in_headless := false

var active := false
var output_path := ""
var display_path := ""
var status_message := "disabled"
var _kart: Node
var _file: FileAccess
var _elapsed := 0.0
var _sample_accumulator := 0.0
var _flush_accumulator := 0.0


func _ready() -> void:
	_kart = get_node_or_null(kart_path)
	if not enabled:
		return
	if DisplayServer.get_name() == "headless" and not write_in_headless:
		status_message = "headless-disabled"
		return
	start_recording()


func _physics_process(delta: float) -> void:
	if not active or _kart == null:
		return
	_elapsed += delta
	_sample_accumulator += delta
	_flush_accumulator += delta
	var interval := 1.0 / maxf(sample_hz, 1.0)
	if _sample_accumulator >= interval:
		_sample_accumulator = fmod(_sample_accumulator, interval)
		record_snapshot(_kart.get_telemetry())
	if _flush_accumulator >= 1.0:
		_flush_accumulator = 0.0
		_file.flush()


func start_recording(directory_override: String = "") -> bool:
	if active:
		return true
	var directory := output_directory if directory_override.is_empty() else directory_override
	var absolute_directory := ProjectSettings.globalize_path(directory)
	var directory_error := DirAccess.make_dir_recursive_absolute(absolute_directory)
	if directory_error != OK:
		_set_failure("cannot create telemetry directory: %s" % error_string(directory_error))
		return false
	output_path = directory.path_join("physics_latest.jsonl")
	display_path = ProjectSettings.globalize_path(output_path)
	_file = FileAccess.open(output_path, FileAccess.WRITE)
	if _file == null:
		_set_failure("cannot open telemetry file: %s" % error_string(FileAccess.get_open_error()))
		return false
	active = true
	status_message = "recording"
	_write_line({
		"event": "session_start",
		"format_version": 1,
		"utc": Time.get_datetime_string_from_system(true),
		"sample_hz": sample_hz,
	})
	_file.flush()
	recording_status_changed.emit(true, display_path, status_message)
	return true


func record_snapshot(snapshot: Dictionary) -> bool:
	if not active or _file == null:
		return false
	if _file.get_position() >= max_file_bytes:
		stop_recording("size-limit")
		return false
	_write_line({
		"event": "physics_sample",
		"physics_frame": Engine.get_physics_frames(),
		"elapsed_seconds": snappedf(_elapsed, 0.0001),
		"snapshot": snapshot,
	})
	return true


func stop_recording(reason: String = "stopped") -> void:
	if _file != null:
		if active:
			_write_line({"event": "session_end", "reason": reason})
		_file.flush()
		_file.close()
	_file = null
	active = false
	status_message = reason
	recording_status_changed.emit(false, display_path, status_message)


func _exit_tree() -> void:
	stop_recording("scene-exit")


func _write_line(value: Dictionary) -> void:
	_file.store_line(JSON.stringify(value))


func _set_failure(message: String) -> void:
	active = false
	status_message = message
	push_error("Physics telemetry: " + message)
	recording_status_changed.emit(false, display_path, status_message)
