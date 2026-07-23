extends Node3D

@export var maximum_segments := 500
@export var minimum_sample_distance := 0.08
@export var mark_material: Material

var _kart: Node3D
var _mesh := ImmediateMesh.new()
var _segments: Array[PackedVector3Array] = []
var _previous_left := Vector3.ZERO
var _previous_right := Vector3.ZERO
var _has_previous := false
var _inactive_seconds := 0.0


func _ready() -> void:
	_kart = get_tree().get_first_node_in_group("local_kart") as Node3D
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "TireMarks"
	mesh_instance.mesh = _mesh
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_instance)


func _physics_process(delta: float) -> void:
	if _kart == null:
		_kart = get_tree().get_first_node_in_group("local_kart") as Node3D
		return
	var telemetry: Dictionary = _kart.get_telemetry()
	var should_mark := should_emit_marks(telemetry)
	var ray := _kart.get_node_or_null("SurfaceRay") as RayCast3D
	if ray == null or not ray.is_colliding():
		_has_previous = false
		_inactive_seconds = 0.0
		return
	if not should_mark:
		_inactive_seconds += delta
		if _inactive_seconds > 0.18:
			_has_previous = false
		return
	_inactive_seconds = 0.0
	var center := ray.get_collision_point() + Vector3.UP * 0.018
	var rear := _kart.global_transform.basis.z.normalized() * 0.76
	var right := _kart.global_transform.basis.x.normalized() * 0.68
	var left_point := to_local(center + rear - right)
	var right_point := to_local(center + rear + right)
	var sample_distance := left_point.distance_to(_previous_left)
	if _has_previous and sample_distance >= minimum_sample_distance and sample_distance <= 2.5:
		_append_tire_quad(_previous_left, left_point)
		_append_tire_quad(_previous_right, right_point)
		_rebuild_mesh()
	_previous_left = left_point
	_previous_right = right_point
	_has_previous = true


func should_emit_marks(snapshot: Dictionary) -> bool:
	return (
		float(snapshot.get("speed_kph", 0.0)) >= 18.0
		and absf(float(snapshot.get("rear_slip_degrees", 0.0))) >= 3.0
		and float(snapshot.get("rear_saturation", 0.0)) >= 0.28
	)


func get_segment_count() -> int:
	return _segments.size()


func has_mesh_geometry() -> bool:
	return _mesh.get_surface_count() > 0


func _append_tire_quad(from: Vector3, to: Vector3) -> void:
	var direction := to - from
	if direction.length_squared() < 0.0001:
		return
	var side := direction.normalized().cross(Vector3.UP).normalized() * 0.085
	_segments.append(PackedVector3Array([from - side, from + side, to + side, to - side]))
	while _segments.size() > maximum_segments:
		_segments.pop_front()


func _rebuild_mesh() -> void:
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mark_material)
	for quad in _segments:
		_add_vertex(quad[0])
		_add_vertex(quad[1])
		_add_vertex(quad[2])
		_add_vertex(quad[0])
		_add_vertex(quad[2])
		_add_vertex(quad[3])
	_mesh.surface_end()


func _add_vertex(position: Vector3) -> void:
	_mesh.surface_set_normal(Vector3.UP)
	_mesh.surface_add_vertex(position)
