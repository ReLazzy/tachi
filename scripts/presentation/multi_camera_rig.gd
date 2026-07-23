extends Camera3D

signal camera_mode_changed(mode_name: String)

const MODES := [
	{"name": "CHASE", "distance": 6.2, "height": 2.5, "look_height": 0.8, "fov": 70.0},
	{"name": "CLOSE", "distance": 4.2, "height": 1.65, "look_height": 0.65, "fov": 76.0},
	{"name": "HOOD", "distance": -0.35, "height": 1.05, "look_height": 0.75, "fov": 82.0},
	{"name": "WIDE", "distance": 8.4, "height": 3.8, "look_height": 0.7, "fov": 68.0},
]

@export var target_path: NodePath
@export var smoothing := 9.0

var mode_index := 0
var _target: Node3D


func _ready() -> void:
	add_to_group("local_camera")
	_target = get_node_or_null(target_path) as Node3D if not target_path.is_empty() else get_parent() as Node3D
	top_level = true
	current = true
	call_deferred("_snap_to_mode")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_C:
		cycle_camera()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _target == null:
		return
	var mode: Dictionary = MODES[mode_index]
	var forward := -_target.global_transform.basis.z.normalized()
	var desired := (
		_target.global_position
		- forward * float(mode.distance)
		+ Vector3.UP * float(mode.height)
	)
	var blend := 1.0 - exp(-smoothing * maxf(delta, 0.0))
	global_position = global_position.lerp(desired, blend)
	var look_point := _target.global_position + Vector3.UP * float(mode.look_height)
	if String(mode.name) == "HOOD":
		look_point += forward * 12.0
	look_at(look_point, Vector3.UP)
	fov = lerpf(fov, float(mode.fov), blend)


func cycle_camera() -> String:
	mode_index = (mode_index + 1) % MODES.size()
	var mode_name := get_mode_name()
	camera_mode_changed.emit(mode_name)
	return mode_name


func get_mode_name() -> String:
	return String(MODES[mode_index].name)


func _snap_to_mode() -> void:
	if _target == null:
		return
	var mode: Dictionary = MODES[mode_index]
	var forward := -_target.global_transform.basis.z.normalized()
	global_position = _target.global_position - forward * float(mode.distance) + Vector3.UP * float(mode.height)
	fov = float(mode.fov)
