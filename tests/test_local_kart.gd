extends SceneTree

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	_expect(packed != null, "Physics laboratory scene must load")
	if packed == null:
		_finish()
		return
	var instance := packed.instantiate()
	root.add_child(instance)
	await process_frame
	await physics_frame
	var kart := instance.get_node_or_null("Kart")
	_expect(kart != null, "Laboratory must contain the local kart")
	var state_label := instance.get_node_or_null("PhysicsHUD/Telemetry/Panel/Margin/Rows/State") as Label
	_expect(state_label != null, "Laboratory HUD must expose a handling-state label")
	if state_label != null:
		_expect(state_label.text != "TELEMETRY UNAVAILABLE", "HUD must resolve the local kart without relying on a fragile relative path")
	_expect(instance.get_node_or_null("PhysicsHUD/BottomFeedback/Panel/Margin/Rows/ThrottleMeter") != null, "Bottom feedback must expose the correct-throttle zone")
	_expect(instance.get_node_or_null("PhysicsHUD/BottomFeedback/Panel/Margin/Rows/Rank") != null, "Style rank must live in the bottom feedback card")
	_expect(instance.get_node_or_null("PhysicsHUD/Telemetry/Panel/Margin/Rows/Replay") != null, "DATA HUD must expose replay state")
	_expect(instance.get_node_or_null("PhysicsHUD/Telemetry/Panel/Margin/Rows/InputFrame") != null, "DATA HUD must expose input-frame acceptance state")
	_expect(instance.get_node_or_null("Kart/LeanPivot/SmokeL") != null, "Kart presentation must contain rear tire smoke")
	_expect(instance.get_node_or_null("Kart/KartAudio/EngineLoop") != null and instance.get_node_or_null("Kart/KartAudio/TireLoop") != null and instance.get_node_or_null("Kart/KartAudio/ShiftAndImpact") != null, "Kart must expose procedural engine, tire and effect audio players")
	_expect(instance.get_node_or_null("Kart/LeanPivot/HeadlightSpotL") != null, "Adapted kart must contain working headlights")
	_expect(instance.get_node_or_null("Kart/LeanPivot/SpoilerWing") != null, "Adapted kart must expose the modular silhouette")
	_expect(instance.get_node_or_null("SkidMarks") != null, "Laboratory must contain world-space tire marks")
	_expect(instance.get_node_or_null("CourseMarkings/SkidpadRing") != null, "Expanded laboratory must expose a marked drift ring")
	_expect(instance.get_node_or_null("SurfaceZones/Sand") is Area3D and instance.get_node_or_null("SurfaceZones/Snow") is Area3D and instance.get_node_or_null("SurfaceZones/Ice") is Area3D and instance.get_node_or_null("SurfaceZones/ShallowWater") is Area3D, "Terrain patches must be non-blocking material zones")
	_expect(instance.get_node_or_null("TerrainFeatures/JumpRamp") != null and instance.get_node_or_null("TerrainFeatures/Bumps") != null, "Laboratory must expose slope, jump and bump geometry")
	_expect(instance.get_node_or_null("TerrainFeatures/DownhillCourse/Climb") != null and instance.get_node_or_null("TerrainFeatures/DownhillCourse/DescentTurnA") != null and instance.get_node_or_null("TerrainFeatures/DownhillCourse/DescentTurnB") != null, "Laboratory must expose an accessible climb and turning descent")
	_expect(instance.get_node_or_null("WeatherPresentation/Rain") != null and instance.get_node_or_null("WeatherPresentation/Snow") != null and instance.get_node_or_null("WeatherPresentation/Clouds") != null, "Environment must build visible precipitation and cloud layers")
	_expect(instance.get_node_or_null("Boundaries/EndNorthCollision") != null, "Expanded laboratory must have safe outer boundaries")
	_expect(instance.get_node_or_null("Moon") != null and instance.get_node_or_null("PracticalVioletRing") != null, "Laboratory must expose night and practical lighting")
	var hud := instance.get_node("PhysicsHUD/Telemetry")
	var speed_gauge := instance.get_node("PhysicsHUD/SpeedGauge")
	var style_card := instance.get_node("PhysicsHUD/StyleCard")
	var warnings_panel := instance.get_node("PhysicsHUD/WarningsPanel")
	_expect(speed_gauge.visible and style_card.visible and warnings_panel.visible, "Split HUD panels must be visible in the default DRIVE state")
	_expect(hud.get_page_name() == "DRIVE", "HUD must open on the DRIVE state (DATA overlay hidden)")
	_expect(not hud.visible, "DATA overlay must be hidden until Tab is pressed")
	hud.show_page(1)
	_expect(hud.get_page_name() == "DATA", "Tab must expose the DATA overlay")
	_expect(hud.visible, "DATA overlay must appear when the page flips to DATA")
	_expect(speed_gauge.visible and style_card.visible and warnings_panel.visible, "Split panels must stay visible even when DATA is on")
	hud.show_page(0)
	_expect(not hud.visible, "Tab back must hide the DATA overlay again")
	hud.set_hud_visible(false)
	_expect(not hud.is_hud_visible() and not instance.get_node("PhysicsHUD").visible, "H contract must hide the complete gameplay HUD")
	hud.set_hud_visible(true)
	_expect(hud.is_hud_visible() and instance.get_node("PhysicsHUD").visible, "Hidden HUD must be restorable")
	var marks := instance.get_node("SkidMarks")
	_expect(marks.should_emit_marks({"speed_kph": 30.0, "rear_slip_degrees": 5.0, "rear_saturation": 0.4}), "Tire marks must follow continuous physical slip instead of a state label")
	_expect(not marks.should_emit_marks({"speed_kph": 10.0, "rear_slip_degrees": 8.0, "rear_saturation": 0.8}), "Tire marks must not appear while nearly stationary")
	marks._append_tire_quad(Vector3.ZERO, Vector3(0.0, 0.0, 1.0))
	marks._rebuild_mesh()
	_expect(marks.get_segment_count() == 1 and marks.has_mesh_geometry(), "Tire-mark renderer must build visible mesh geometry")
	if kart != null:
		_expect(kart.initialized, "Local kart must resolve its canonical build")
		for action in ["drive_throttle", "drive_brake", "drive_left", "drive_right", "drive_weight_transfer", "drive_boost", "drive_shift_up", "drive_shift_down", "drive_manual_toggle", "drive_reset"]:
			_expect(InputMap.has_action(action), "Unified device sampler requires action %s" % action)
		_expect(_action_has_gamepad_event("drive_throttle") and _action_has_gamepad_event("drive_left"), "Unified device input must include analog gamepad mappings")
		_expect(kart.active_surface_id == "asphalt", "Spawn surface must resolve to asphalt")
		_expect(instance.conditions.weather_id == "clear" and instance.conditions.time_id == "night", "Environment must start from validated canonical defaults")
		var dry_grip: float = instance.get_surface_modifiers(instance.get_node("/root/ConfigService").surfaces.asphalt).grip_multiplier
		instance.weather_id = "rain"
		instance._apply_environment()
		_expect(instance.get_surface_modifiers(instance.get_node("/root/ConfigService").surfaces.asphalt).grip_multiplier < dry_grip, "Scene weather selection must reach runtime surface physics")
		_expect(instance.get_node("WeatherPresentation/Rain").emitting and not instance.get_node("WeatherPresentation/Snow").emitting, "Rain profile must visibly enable rain particles")
		instance.weather_id = "snowfall"
		instance._apply_environment()
		_expect(instance.get_node("WeatherPresentation/Snow").emitting and not instance.get_node("WeatherPresentation/Rain").emitting, "Snowfall profile must visibly enable snow particles")
		instance.weather_id = "clear"
		instance._apply_environment()
		kart.global_position.x = 10.0
		kart.get_node("SurfaceRay").force_raycast_update()
		await physics_frame
		_expect(kart.active_surface_id == "gravel", "Scene ray must resolve the gravel collider metadata")
		kart.reset_to_spawn()
		kart._reset_runtime_to_transform(Transform3D(Basis.IDENTITY, Vector3(10.0, 0.35, 43.0)))
		kart.velocity = Vector3(0.0, 0.0, -11.0)
		var saw_sand := false
		var material_start_z: float = kart.global_position.z
		for _frame in 90:
			await physics_frame
			saw_sand = saw_sand or kart.active_surface_id == "sand"
		_expect(saw_sand and kart.global_position.z < material_start_z - 5.0, "Kart must enter and cross a material zone without hitting a raised border")
		kart.reset_to_spawn()
		for _frame in 120:
			kart.simulate_input_frame(
				kart.make_input_frame(1.0, 0.0, 0.35, false, false),
				1.0 / 60.0,
				"test-device"
			)
		_expect(kart.physics_state.forward_speed > 0.0, "Local controller must advance the pure model")
		_expect(is_finite(kart.physics_state.yaw_rate), "Local controller state must stay finite")
		var telemetry: Dictionary = kart.get_telemetry()
		_expect(telemetry.gear >= 1 and telemetry.engine_rpm > 0.0 and telemetry.has("transmission_mode") and telemetry.has("clutch_engagement") and telemetry.has("drivetrain_stress") and telemetry.has("burnout_heat"), "Local telemetry must expose complete authoritative drivetrain and burnout state")
		var drivetrain_frame: Dictionary = kart.make_input_frame(0.0, 0.0, 0.0, false, false, false, false, false, false, false, 0.7, 0.8, true)
		_expect(is_equal_approx(drivetrain_frame.clutch, 0.7) and is_equal_approx(drivetrain_frame.handbrake, 0.8) and drivetrain_frame.reverse_select, "Local controller must route all InputFrame v3 drivetrain intents")
		var audio := kart.get_node("KartAudio")
		audio._consume_telemetry({"engine_rpm": 9000.0, "input_throttle": 0.8, "rear_slip_degrees": 12.0, "drive_slip": 0.4, "rear_saturation": 0.5, "gear": 2, "collision_impact": 8.0, "money_shift": true, "engine_stalled": false})
		_expect(audio.engine_pitch_hz > 100.0 and audio.tire_level > 0.5 and audio.shift_trigger_count > 0 and audio.impact_trigger_count > 0 and audio.money_shift_trigger_count > 0, "Procedural test audio must respond to RPM, slip, shifts, money shift and collision telemetry")
		_expect(telemetry.has("handling_state"), "HUD telemetry must expose handling state")
		_expect(telemetry.has("flow_rank") and telemetry.has("boost_charge"), "HUD telemetry must expose Flow rank and earned boost")
		_expect(telemetry.has("replay_mode") and telemetry.has("replay_status"), "HUD telemetry must expose replay progress")
		_expect(telemetry.has("weather_id") and telemetry.has("slope_degrees") and telemetry.has("grounded"), "HUD telemetry must expose environment and vertical contact")
		_expect(telemetry.input_source == "test-device" and telemetry.input_sequence > 0, "Telemetry must expose accepted input source and sequence")
		_expect(telemetry.surface_id == "asphalt", "Spawn surface must resolve to asphalt")
		var progression_frame: Dictionary = kart.make_input_frame(0.4, 0.0, 0.0, false, false)
		_expect(kart.simulate_input_frame(progression_frame, 1.0 / 60.0, "test-device"), "Controller must accept the next canonical frame")
		var rejected_before: int = kart.get_telemetry().input_rejection_count
		_expect(not kart.simulate_input_frame(progression_frame, 1.0 / 60.0, "test-duplicate"), "Controller must reject a duplicate sequence/tick")
		var rejected_telemetry: Dictionary = kart.get_telemetry()
		_expect(rejected_telemetry.input_rejection_count == rejected_before + 1 and not String(rejected_telemetry.input_last_error).is_empty(), "Rejected frame must leave bounded telemetry diagnostics")
		var replay_path := "/tmp/tachi-local-replay-%d.json" % Time.get_ticks_usec()
		_expect(kart.start_replay_recording(), "Local controller must start a compatible solo recording")
		kart.replay.capture(kart.make_input_frame(0.75, 0.0, 0.2, true, false))
		_expect(kart.stop_replay_recording(true, replay_path), "Local controller must save a non-empty recording")
		_expect(kart.play_last_replay(replay_path), "Local controller must load its compatible recording")
		var replay_ids: Dictionary = kart.make_input_frame(0.0, 0.0, 0.0, false, false)
		var replay_controls: Dictionary = kart.replay.next_input(replay_ids.sequence, replay_ids.client_tick)
		_expect(is_equal_approx(replay_controls.throttle, 0.75) and replay_controls.weight_transfer, "Playback must decode into the merge-owned input frame")
		kart.replay.cancel_active()
		_expect(kart.play_demo_replay(), "Local controller must wire the migrated built-in demo")
		var demo_peak_speed := 0.0
		while kart.replay.is_playing():
			var demo_ids: Dictionary = kart.make_input_frame(0.0, 0.0, 0.0, false, false)
			kart.simulate_input_frame(
				kart.replay.next_input(demo_ids.sequence, demo_ids.client_tick),
				1.0 / 60.0,
				"test-replay"
			)
			demo_peak_speed = maxf(demo_peak_speed, float(kart.physics_state.forward_speed))
		_expect(demo_peak_speed > 1.0 and is_finite(kart.physics_state.yaw_rate), "Demo inputs must drive the canonical merged simulation and stay finite")
		kart.flow_state.boost_charge = 50.0
		kart.simulate_input_frame(
			kart.make_input_frame(1.0, 0.0, 0.0, false, true),
			1.0 / 60.0,
			"test-device"
		)
		_expect(kart.flow_state.boost_active, "Local controller must activate earned boost")
		_expect(kart.flow_state.boost_charge < 50.0, "Local controller must consume boost charge")
		var rear_wheel := kart.get_node("LeanPivot/WheelRL") as Node3D
		var wheel_basis_before := rear_wheel.transform.basis
		kart.get_node("LeanPivot")._process(1.0 / 60.0)
		_expect(rear_wheel.transform.basis != wheel_basis_before, "Wheel presentation must rotate from physical speed")
		kart.simulate_input_frame(
			kart.make_input_frame(0.2, 0.0, -1.0, false, false),
			1.0 / 60.0,
			"test-steer-left"
		)
		kart.get_node("LeanPivot")._process(0.5)
		_expect(float(kart.get_node("LeanPivot")._steer_yaw) > 0.0, "Canonical left input must visually turn the front wheels left")
		kart.reset_to_spawn()
		for _frame in 90:
			kart.simulate_input_frame(
				kart.make_input_frame(1.0, 1.0, 0.0, false, false),
				1.0 / 60.0,
				"test-burnout"
			)
		var burnout_front_angle_before := float(kart.get_node("LeanPivot")._roll_angles[0])
		var burnout_rear_angle_before := float(kart.get_node("LeanPivot")._roll_angles[2])
		kart.get_node("LeanPivot")._process(1.0 / 60.0)
		_expect(kart.physics_state.burnout_active and kart.physics_state.burnout_ready, "Local keyboard-equivalent W+S must reach the prepared-launch window")
		_expect(kart.get_node("LeanPivot/SmokeL").emitting and kart.get_node("LeanPivot/SmokeR").emitting, "Stationary burnout must emit rear tire smoke")
		_expect(is_equal_approx(float(kart.get_node("LeanPivot")._roll_angles[0]), burnout_front_angle_before) and not is_equal_approx(float(kart.get_node("LeanPivot")._roll_angles[2]), burnout_rear_angle_before), "Stationary burnout must spin rear wheels without inventing front-wheel motion")
		kart.simulate_input_frame(
			kart.make_input_frame(1.0, 0.0, 0.0, false, false),
			1.0 / 60.0,
			"test-burnout-release"
		)
		_expect(kart.physics_state.burnout_launch_awarded, "Local release in the HUD window must award the prepared launch")
		var camera := kart.get_node("Camera3D")
		var mode_names: Array[String] = [camera.get_mode_name()]
		var physics_before: Dictionary = kart.physics_state.duplicate(true)
		for _mode in 3:
			mode_names.append(camera.cycle_camera())
		_expect(mode_names == ["CHASE", "CLOSE", "HOOD", "WIDE"], "C must cycle all four documented camera modes")
		_expect(kart.physics_state == physics_before, "Camera cycling must not mutate physical state")
		kart._reset_runtime_to_transform(Transform3D(Basis.IDENTITY, Vector3(24.0, 0.5, -7.5)))
		kart.velocity = Vector3(0.0, 0.0, -20.0)
		var maximum_ramp_height: float = float(kart.global_position.y)
		var saw_slope := false
		var saw_airborne := false
		var saw_landing := false
		for _frame in 150:
			await physics_frame
			maximum_ramp_height = maxf(maximum_ramp_height, kart.global_position.y)
			saw_slope = saw_slope or float(kart.physics_state.get("slope_degrees", 0.0)) > 4.0
			saw_airborne = saw_airborne or String(kart.physics_state.get("handling_state", "")) == "AIRBORNE"
			saw_landing = saw_landing or String(kart.physics_state.get("handling_state", "")) == "LANDING_RECOVERY"
		_expect(maximum_ramp_height > 1.8 and saw_slope, "Authored ramp must create a measured incline in the real controller")
		_expect(saw_airborne and saw_landing, "Ramp traversal must produce real AIRBORNE and LANDING_RECOVERY states")
		_expect(is_finite(kart.global_position.y) and is_finite(float(kart.physics_state.forward_speed)), "Terrain traversal must remain finite")
		var descent_basis := Basis(Vector3.UP, PI - deg_to_rad(12.0))
		kart._reset_runtime_to_transform(Transform3D(descent_basis, Vector3(43.0, 4.2, -50.0)))
		kart.velocity = -descent_basis.z.normalized() * 12.0
		var descent_start_height := float(kart.global_position.y)
		var descent_minimum_height := descent_start_height
		var saw_downhill_contact := false
		for _frame in 50:
			await physics_frame
			descent_minimum_height = minf(descent_minimum_height, kart.global_position.y)
			saw_downhill_contact = saw_downhill_contact or float(kart.physics_state.get("slope_degrees", 0.0)) > 5.0
		_expect(saw_downhill_contact and descent_minimum_height < descent_start_height - 0.6, "Turning descent must produce a measured downhill traversal in the real controller")
	instance.queue_free()
	await process_frame
	packed = null
	_finish()


func _action_has_gamepad_event(action: StringName) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:
			return true
	return false


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("LOCAL KART EXPECTATION FAILED: " + message)


func _finish() -> void:
	if _failures > 0:
		push_error("LOCAL_KART_TESTS_FAILED count=%d" % _failures)
		quit(1)
		return
	print("LOCAL_KART_TESTS_OK")
	quit(0)
