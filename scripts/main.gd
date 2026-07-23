extends Node3D

# Phase 1 composition root. Keep this script independent from global class-name
# registration so a clean checkout starts before Godot has built `.godot` caches.

const SurfaceEnvironment = preload("res://scripts/environment/surface_environment.gd")
const STATUS_TEXT := "Tachi · terrain and environment physics laboratory"
const WEATHER_ORDER := ["clear", "rain", "snowfall"]
const TIME_ORDER := ["night", "dawn", "day", "dusk"]

var weather_id := "clear"
var time_id := "night"
var conditions: Dictionary = {}
var _status_label: Label
var _rain_particles: GPUParticles3D
var _snow_particles: GPUParticles3D
var _cloud_particles: GPUParticles3D
var _cloud_process: ParticleProcessMaterial


func _ready() -> void:
	add_to_group("environment_state")
	_build_weather_presentation()
	var layer := CanvasLayer.new()
	layer.name = "BootUI"
	add_child(layer)

	var background := ColorRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color(0.03, 0.045, 0.07, 0.72)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchor(SIDE_BOTTOM, 0.0)
	background.offset_bottom = 74.0
	layer.add_child(background)

	_status_label = Label.new()
	_status_label.name = "Status"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_status_label.offset_left = 24.0
	_status_label.add_theme_font_size_override("font_size", 20)
	_status_label.add_theme_color_override("font_color", Color("d7e2ee"))
	background.add_child(_status_label)
	call_deferred("_initialize_environment")

	print("TACHI_MERGE_BOOT_OK")


func _initialize_environment() -> void:
	var service := get_node_or_null("/root/ConfigService")
	if service == null or not service.ready_ok:
		return
	weather_id = String(service.environment.default_weather)
	time_id = String(service.environment.default_time)
	_apply_environment()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_F2:
		weather_id = WEATHER_ORDER[(_index_or_zero(WEATHER_ORDER, weather_id) + 1) % WEATHER_ORDER.size()]
		_apply_environment()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_F3:
		time_id = TIME_ORDER[(_index_or_zero(TIME_ORDER, time_id) + 1) % TIME_ORDER.size()]
		_apply_environment()
		get_viewport().set_input_as_handled()


func get_surface_modifiers(surface: Dictionary) -> Dictionary:
	return SurfaceEnvironment.apply(surface, conditions)


func _apply_environment() -> void:
	var service := get_node("/root/ConfigService")
	conditions = SurfaceEnvironment.resolve(service.environment, weather_id, time_id)
	_status_label.text = "%s · F2 WEATHER %s · F3 TIME %s · %.0f°C" % [
		STATUS_TEXT,
		weather_id.to_upper(),
		time_id.to_upper(),
		float(conditions.temperature_c),
	]
	var world := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world != null and world.environment != null:
		world.environment.ambient_light_energy = float(conditions.ambient_energy)
		world.environment.fog_density = lerpf(0.0022, 0.012, 1.0 - float(conditions.visibility))
		_apply_sky(world.environment)
	var key := get_node_or_null("Moon") as DirectionalLight3D
	if key != null:
		key.light_energy = float(conditions.key_energy)
		key.light_color = _time_color(time_id)
		key.rotation_degrees = _key_rotation(time_id)
	var fill := get_node_or_null("SkyFill") as DirectionalLight3D
	if fill != null:
		fill.light_energy = float(conditions.sky_light) * 0.35
	_apply_precipitation()


func _time_color(id: String) -> Color:
	match id:
		"day": return Color("fff1cf")
		"dawn": return Color("ffb78f")
		"dusk": return Color("bd82d9")
		_: return Color("7a9eff")


func _key_rotation(id: String) -> Vector3:
	match id:
		"day": return Vector3(-52.0, -35.0, 0.0)
		"dawn": return Vector3(-12.0, -75.0, 0.0)
		"dusk": return Vector3(-8.0, 75.0, 0.0)
		_: return Vector3(-48.0, -28.0, 0.0)


func _index_or_zero(values: Array, value: String) -> int:
	var index := values.find(value)
	return maxi(index, 0)


func _build_weather_presentation() -> void:
	var root := Node3D.new()
	root.name = "WeatherPresentation"
	add_child(root)

	_rain_particles = GPUParticles3D.new()
	_rain_particles.name = "Rain"
	_rain_particles.position.y = 18.0
	_rain_particles.amount = 2600
	_rain_particles.lifetime = 1.15
	_rain_particles.preprocess = 1.15
	_rain_particles.local_coords = false
	_rain_particles.visibility_aabb = AABB(Vector3(-90.0, -25.0, -100.0), Vector3(180.0, 50.0, 200.0))
	var rain_process := ParticleProcessMaterial.new()
	rain_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rain_process.emission_box_extents = Vector3(78.0, 2.0, 88.0)
	rain_process.direction = Vector3(0.08, -1.0, 0.02)
	rain_process.spread = 4.0
	rain_process.initial_velocity_min = 24.0
	rain_process.initial_velocity_max = 32.0
	rain_process.gravity = Vector3(1.5, -10.0, 0.5)
	rain_process.scale_min = 0.7
	rain_process.scale_max = 1.25
	_rain_particles.process_material = rain_process
	var rain_mesh := QuadMesh.new()
	rain_mesh.size = Vector2(0.035, 0.65)
	rain_mesh.material = _weather_material(Color(0.58, 0.78, 1.0, 0.78), true)
	_rain_particles.draw_pass_1 = rain_mesh
	_rain_particles.emitting = false
	root.add_child(_rain_particles)

	_snow_particles = GPUParticles3D.new()
	_snow_particles.name = "Snow"
	_snow_particles.position.y = 16.0
	_snow_particles.amount = 1500
	_snow_particles.lifetime = 5.0
	_snow_particles.preprocess = 5.0
	_snow_particles.local_coords = false
	_snow_particles.visibility_aabb = AABB(Vector3(-90.0, -22.0, -100.0), Vector3(180.0, 44.0, 200.0))
	var snow_process := ParticleProcessMaterial.new()
	snow_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	snow_process.emission_box_extents = Vector3(78.0, 2.0, 88.0)
	snow_process.direction = Vector3(0.18, -1.0, 0.08)
	snow_process.spread = 22.0
	snow_process.initial_velocity_min = 2.6
	snow_process.initial_velocity_max = 4.8
	snow_process.gravity = Vector3(0.7, -0.9, 0.25)
	snow_process.scale_min = 0.65
	snow_process.scale_max = 1.5
	_snow_particles.process_material = snow_process
	var snow_mesh := SphereMesh.new()
	snow_mesh.radius = 0.055
	snow_mesh.height = 0.11
	snow_mesh.radial_segments = 6
	snow_mesh.rings = 3
	snow_mesh.material = _weather_material(Color(0.9, 0.96, 1.0, 0.9), false)
	_snow_particles.draw_pass_1 = snow_mesh
	_snow_particles.emitting = false
	root.add_child(_snow_particles)

	_cloud_particles = GPUParticles3D.new()
	_cloud_particles.name = "Clouds"
	_cloud_particles.position.y = 24.0
	_cloud_particles.amount = 54
	_cloud_particles.amount_ratio = 0.25
	_cloud_particles.lifetime = 80.0
	_cloud_particles.preprocess = 80.0
	_cloud_particles.local_coords = false
	_cloud_particles.visibility_aabb = AABB(Vector3(-110.0, -10.0, -120.0), Vector3(220.0, 30.0, 240.0))
	_cloud_process = ParticleProcessMaterial.new()
	_cloud_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_cloud_process.emission_box_extents = Vector3(90.0, 3.0, 100.0)
	_cloud_process.direction = Vector3(1.0, 0.0, 0.18)
	_cloud_process.spread = 12.0
	_cloud_process.initial_velocity_min = 0.35
	_cloud_process.initial_velocity_max = 0.8
	_cloud_process.gravity = Vector3.ZERO
	_cloud_process.scale_min = 5.0
	_cloud_process.scale_max = 11.0
	_cloud_process.color = Color(0.5, 0.58, 0.7, 0.3)
	_cloud_particles.process_material = _cloud_process
	var cloud_mesh := SphereMesh.new()
	cloud_mesh.radius = 1.0
	cloud_mesh.height = 0.75
	cloud_mesh.radial_segments = 10
	cloud_mesh.rings = 5
	cloud_mesh.material = _weather_material(Color(0.9, 0.94, 1.0, 0.34), false)
	_cloud_particles.draw_pass_1 = cloud_mesh
	_cloud_particles.emitting = true
	root.add_child(_cloud_particles)


func _apply_precipitation() -> void:
	_rain_particles.emitting = weather_id == "rain"
	_snow_particles.emitting = weather_id == "snowfall"
	match weather_id:
		"rain":
			_cloud_particles.amount_ratio = 1.0
			_cloud_process.color = Color(0.3, 0.36, 0.46, 0.72)
		"snowfall":
			_cloud_particles.amount_ratio = 0.82
			_cloud_process.color = Color(0.65, 0.7, 0.78, 0.62)
		_:
			_cloud_particles.amount_ratio = 0.22
			_cloud_process.color = Color(0.72, 0.8, 0.92, 0.28)


func _apply_sky(environment: Environment) -> void:
	if environment.sky == null or not environment.sky.sky_material is ProceduralSkyMaterial:
		return
	var material := environment.sky.sky_material as ProceduralSkyMaterial
	var colors := _sky_colors(time_id)
	var cloudiness := 0.0 if weather_id == "clear" else (0.62 if weather_id == "rain" else 0.42)
	var overcast := Color(0.18, 0.22, 0.3)
	material.sky_top_color = colors.top.lerp(overcast, cloudiness)
	material.sky_horizon_color = colors.horizon.lerp(overcast.lightened(0.14), cloudiness)
	material.ground_bottom_color = colors.ground
	material.ground_horizon_color = colors.ground.lerp(colors.horizon, 0.35)


func _sky_colors(id: String) -> Dictionary:
	match id:
		"day":
			return {"top": Color("356fa8"), "horizon": Color("b6d5e8"), "ground": Color("263847")}
		"dawn":
			return {"top": Color("344b78"), "horizon": Color("e79a78"), "ground": Color("182235")}
		"dusk":
			return {"top": Color("282c62"), "horizon": Color("b56378"), "ground": Color("12172b")}
		_:
			return {"top": Color("07132f"), "horizon": Color("24385f"), "ground": Color("030711")}


func _weather_material(color: Color, billboard: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	if billboard:
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return material
