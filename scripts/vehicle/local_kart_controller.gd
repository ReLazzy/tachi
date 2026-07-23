extends CharacterBody3D

signal telemetry_updated(snapshot: Dictionary)

const PhysicsModel = preload("res://scripts/vehicle/hybrid_kart_physics.gd")
const FlowSystem = preload("res://scripts/vehicle/flow_system.gd")
const DriftGuidance = preload("res://scripts/vehicle/drift_guidance.gd")
const FeelTuning = preload("res://scripts/vehicle/feel_tuning.gd")
const InputReplay = preload("res://scripts/replay/input_replay.gd")
const InputFrame = preload("res://scripts/input/input_frame.gd")
const KeyboardSmoothing = preload("res://scripts/input/keyboard_smoothing.gd")
const FALL_RESET_HEIGHT := -4.0
const DEMO_REPLAY_PATH := "res://data/replays/rwd_ring_demo.json"

@export var base_id := "balanced"
@export var wheels_id := "grip_wheels"
@export var power_unit_id := "sprint_engine"
@export var default_surface_id := "asphalt"

var physics_state: Dictionary = PhysicsModel.initial_state()
var flow_state: Dictionary = FlowSystem.initial_state()
var drift_guidance: Dictionary = DriftGuidance.initial_state()
var feel_overrides: Dictionary = FeelTuning.defaults()
var build: Dictionary = {}
var initialized := false
var active_surface_id := "asphalt"
var replay = InputReplay.new()
var replay_status := "F5 запись · F6 последний · F7 demo"
var _last_input_frame: Dictionary = InputFrame.neutral()
var _spawn_transform: Transform3D
var _generated_sequence := 0
var _generated_tick := -1
var _last_accepted_sequence := -1
var _last_accepted_tick := -1
var _last_input_source := "none"
var _input_rejection_count := 0
var _last_input_error := ""
var _last_surface_modifiers: Dictionary = {}
var _last_conditions: Dictionary = {}
var _collision_impact := 0.0
var _collision_recovery := 0.0
var _smoothed_throttle := 0.0
var _smoothed_brake := 0.0
var _smoothed_steer := 0.0
var _space_held_seconds := 0.0
var _auto_reverse_charge := 0.0
var _auto_forward_charge := 0.0

const SPACE_WEIGHT_TRANSFER_WINDOW := 0.15
const SPACE_HANDBRAKE_RAMP_SECONDS := 0.1
const AUTO_REVERSE_ARM_SECONDS := 0.25
const AUTO_REVERSE_SPEED_THRESHOLD := 0.4
const GEAR_NEUTRAL_INDEX := 0
const GEAR_REVERSE_INDEX := -1

@onready var _surface_ray: RayCast3D = $SurfaceRay


func _ready() -> void:
	_spawn_transform = global_transform
	active_surface_id = default_surface_id
	replay.state_changed.connect(_on_replay_state_changed)
	replay.playback_finished.connect(_on_replay_finished)
	call_deferred("_initialize")


func _initialize() -> void:
	var config_service := get_node_or_null("/root/ConfigService")
	if config_service == null:
		push_error("Local kart cannot find the canonical configuration service")
		set_physics_process(false)
		return
	if not config_service.ready_ok and not config_service.reload_all():
		push_error("Local kart cannot start without valid canonical configuration")
		set_physics_process(false)
		return
	build = config_service.calculate_build({
		"base_id": base_id,
		"parts": {"wheels": wheels_id, "power_unit": power_unit_id},
	})
	if build.is_empty():
		push_error("Local kart build selection is invalid")
		set_physics_process(false)
		return
	initialized = true
	telemetry_updated.emit(get_telemetry())


func _physics_process(delta: float) -> void:
	if not initialized:
		return
	_update_surface()
	_collision_impact = move_toward(_collision_impact, 0.0, 12.0 * delta)
	_collision_recovery = maxf(_collision_recovery - delta, 0.0)
	var source := "replay" if replay.is_playing() else "device"
	var frame: Dictionary
	if replay.is_playing():
		frame = replay.next_input(_next_sequence(), _next_client_tick())
	else:
		frame = _sample_device_frame()
	if replay.is_recording():
		replay.capture(frame)
	if not simulate_input_frame(frame, delta, source):
		frame = InputFrame.neutral(_next_sequence(), _next_client_tick())
		simulate_input_frame(frame, delta, "neutral-recovery")
	var gravity := float(get_node("/root/ConfigService").ruleset.physics.gravity)
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = -0.5
	var horizontal_before_move := Vector2(velocity.x, velocity.z)
	move_and_slide()
	if get_slide_collision_count() > 0:
		var horizontal_after_move := Vector2(velocity.x, velocity.z)
		var measured_impact := (horizontal_before_move - horizontal_after_move).length()
		if measured_impact > _collision_impact:
			_collision_impact = measured_impact
			_collision_recovery = maxf(_collision_recovery, clampf(measured_impact / 18.0, 0.0, 1.0) * 0.7)
	if global_position.y < FALL_RESET_HEIGHT:
		replay.cancel_active()
		replay_status = "Replay отменён: выход за границы"
		reset_to_spawn()
	telemetry_updated.emit(get_telemetry())


func _unhandled_input(event: InputEvent) -> void:
	if not initialized or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_F5:
			if replay.is_recording():
				stop_replay_recording()
			else:
				start_replay_recording()
			get_viewport().set_input_as_handled()
		KEY_F6:
			play_last_replay()
			get_viewport().set_input_as_handled()
		KEY_F7:
			play_demo_replay()
			get_viewport().set_input_as_handled()


func simulate_input_frame(frame: Dictionary, delta: float, source := "external") -> bool:
	if not initialized:
		return false
	var input_errors := InputFrame.validate_progression(
		frame,
		_last_accepted_sequence,
		_last_accepted_tick
	)
	if not input_errors.is_empty():
		_input_rejection_count += 1
		_last_input_error = input_errors[0]
		return false
	_last_accepted_sequence = int(frame.sequence)
	_last_accepted_tick = int(frame.client_tick)
	_last_input_frame = frame.duplicate(true)
	_last_input_source = source
	_last_input_error = ""
	if bool(frame.reset_request):
		replay.cancel_active()
		reset_to_spawn()
		return true
	var forward := -global_transform.basis.z.normalized()
	var right := global_transform.basis.x.normalized()
	var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
	physics_state.forward_speed = horizontal_velocity.dot(forward)
	physics_state.lateral_speed = horizontal_velocity.dot(right)

	var config_service := get_node("/root/ConfigService")
	var flow_config: Dictionary = config_service.ruleset.flow
	var effective: Dictionary = FeelTuning.apply(build.stats, config_service.ruleset.physics, feel_overrides)
	var effective_physics: Dictionary = effective.physics
	var effective_stats: Dictionary = effective.stats
	var simulation_frame := frame.duplicate(true)
	var boost_requested: bool = bool(frame.boost)
	simulation_frame.boost = (
		boost_requested
		and float(flow_state.get("boost_charge", 0.0)) >= float(flow_config.boost_minimum_activation)
	)
	var surface: Dictionary = config_service.surfaces.get(
		active_surface_id,
		config_service.surfaces.asphalt
	)
	var environment := get_tree().get_first_node_in_group("environment_state")
	var surface_modifiers: Dictionary = (
		environment.call("get_surface_modifiers", surface)
		if environment != null and environment.has_method("get_surface_modifiers")
		else surface.modifiers
	)
	_last_surface_modifiers = surface_modifiers.duplicate(true)
	_last_conditions = Dictionary(environment.get("conditions")).duplicate(true) if environment != null else {}
	physics_state = PhysicsModel.step(
		physics_state,
		simulation_frame,
		effective_stats,
		surface_modifiers,
		effective_physics,
		delta,
		_contact_context()
	)
	flow_state = FlowSystem.step(
		flow_state,
		simulation_frame,
		physics_state,
		surface_modifiers,
		flow_config,
		effective_physics,
		delta
	)
	drift_guidance = DriftGuidance.evaluate(
		physics_state,
		simulation_frame,
		surface_modifiers,
		flow_config,
		effective_physics
	)
	rotate_y(-float(physics_state.yaw_rate) * delta)
	# Recompose using the pre-rotation basis. The body turns while world momentum
	# remains inertial, so sideslip is not accidentally erased each frame.
	var next_horizontal := (
		forward * float(physics_state.forward_speed)
		+ right * float(physics_state.lateral_speed)
	)
	velocity.x = next_horizontal.x
	velocity.z = next_horizontal.z
	return true


func reset_to_spawn() -> void:
	_reset_runtime_to_transform(_spawn_transform)


func _reset_runtime_to_transform(target: Transform3D) -> void:
	global_transform = target
	velocity = Vector3.ZERO
	physics_state = PhysicsModel.initial_state()
	flow_state = FlowSystem.initial_state()
	drift_guidance = DriftGuidance.initial_state()
	_collision_impact = 0.0
	_collision_recovery = 0.0
	_last_input_frame = InputFrame.neutral(
		maxi(_last_accepted_sequence, 0),
		maxi(_last_accepted_tick, 0)
	)
	active_surface_id = default_surface_id
	_surface_ray.force_raycast_update()
	telemetry_updated.emit(get_telemetry())


func start_replay_recording() -> bool:
	replay.cancel_active()
	_reset_runtime_to_transform(_spawn_transform)
	var started := replay.begin_recording(global_transform, _replay_metadata())
	replay_status = "● REC 00000 / %05d" % InputReplay.MAX_FRAMES if started else "Replay: " + replay.last_error
	telemetry_updated.emit(get_telemetry())
	return started


func stop_replay_recording(save_to_disk := true, path := InputReplay.LAST_REPLAY_PATH) -> bool:
	var frame_count: int = replay.frames.size()
	var saved := replay.finish_recording(save_to_disk, path)
	replay_status = (
		"Запись сохранена: %d кадров · %s" % [frame_count, path]
		if saved else "Replay: запись пуста или не сохранена"
	)
	telemetry_updated.emit(get_telemetry())
	return saved


func play_last_replay(path := InputReplay.LAST_REPLAY_PATH) -> bool:
	replay.cancel_active()
	if not replay.load_from(path):
		replay_status = "Replay: " + replay.last_error
		telemetry_updated.emit(get_telemetry())
		return false
	if not replay.begin_playback(
		String(get_node("/root/ConfigService").ruleset_hash),
		String(build.build_hash),
		Engine.physics_ticks_per_second,
		String(get_node("/root/ConfigService").environment_hash),
		String(_current_conditions().get("weather_id", "clear")),
		String(_current_conditions().get("time_id", "night"))
	):
		replay_status = "Replay: " + replay.last_error
		telemetry_updated.emit(get_telemetry())
		return false
	_reset_runtime_to_transform(replay.start_transform)
	replay_status = "▶ PLAY 00000 / %05d" % replay.frames.size()
	return true


func play_demo_replay(path := DEMO_REPLAY_PATH) -> bool:
	replay.cancel_active()
	if not replay.begin_demo(path, _spawn_transform, _replay_metadata()):
		replay_status = "Replay demo: " + replay.last_error
		telemetry_updated.emit(get_telemetry())
		return false
	_reset_runtime_to_transform(replay.start_transform)
	replay_status = "▶ DEMO 00000 / %05d" % replay.frames.size()
	return true


func _replay_metadata() -> Dictionary:
	var config_service := get_node("/root/ConfigService")
	return {
		"ruleset_id": String(config_service.ruleset.id),
		"ruleset_hash": String(config_service.ruleset_hash),
		"build_hash": String(build.build_hash),
		"physics_hz": InputReplay.PHYSICS_HZ,
		"environment_hash": String(config_service.environment_hash),
		"weather_id": String(_current_conditions().get("weather_id", "clear")),
		"time_id": String(_current_conditions().get("time_id", "night")),
		"feel_overrides": feel_overrides.duplicate(true),
	}


func _on_replay_state_changed(mode_name: String, current_frame: int, total_frames: int) -> void:
	match mode_name:
		"recording":
			replay_status = "● REC %05d / %05d" % [current_frame, InputReplay.MAX_FRAMES]
		"playback":
			replay_status = "▶ PLAY %05d / %05d" % [current_frame, total_frames]
		"idle":
			if replay_status.begins_with("●") or replay_status.begins_with("▶"):
				replay_status = "Replay остановлен · F5 запись · F6 повтор"


func _on_replay_finished() -> void:
	replay_status = "Replay завершён · F6 повторить · F7 demo"


func get_telemetry() -> Dictionary:
	return {
		"speed_kph": absf(float(physics_state.get("forward_speed", 0.0))) * 3.6,
		"forward_speed": float(physics_state.get("forward_speed", 0.0)),
		"lateral_speed": float(physics_state.get("lateral_speed", 0.0)),
		"yaw_rate": float(physics_state.get("yaw_rate", 0.0)),
		"handling_state": String(physics_state.get("handling_state", PhysicsModel.STATE_GRIP)),
		"body_angle_degrees": float(physics_state.get("body_angle_degrees", 0.0)),
		"front_slip_degrees": float(physics_state.get("front_slip_degrees", 0.0)),
		"rear_slip_degrees": float(physics_state.get("rear_slip_degrees", 0.0)),
		"steering_angle_degrees": float(physics_state.get("steering_angle_degrees", 0.0)),
		"front_lateral_force": float(physics_state.get("front_lateral_force", 0.0)),
		"rear_lateral_force": float(physics_state.get("rear_lateral_force", 0.0)),
		"rear_lateral_capacity": float(physics_state.get("rear_lateral_capacity", 1.0)),
		"rear_saturation": float(physics_state.get("rear_saturation", 0.0)),
		"drive_slip": float(physics_state.get("drive_slip", 0.0)),
		"gear": int(physics_state.get("gear", 1)),
		"engine_rpm": float(physics_state.get("engine_rpm", 1600.0)),
		"manual_transmission": bool(physics_state.get("manual_transmission", false)),
		"transmission_mode": String(physics_state.get("transmission_mode", PhysicsModel.MODE_AUTOMATIC)),
		"clutch_engagement": float(physics_state.get("clutch_engagement", 0.0)),
		"clutch_temperature": float(physics_state.get("clutch_temperature", 0.0)),
		"clutch_slip_rpm": float(physics_state.get("clutch_slip_rpm", 0.0)),
		"engine_stalled": bool(physics_state.get("engine_stalled", false)),
		"engine_braking_acceleration": float(physics_state.get("engine_braking_acceleration", 0.0)),
		"drivetrain_stress": float(physics_state.get("drivetrain_stress", 0.0)),
		"driveline_shock": float(physics_state.get("driveline_shock", 0.0)),
		"money_shift": bool(physics_state.get("money_shift", false)),
		"shift_rejected": bool(physics_state.get("shift_rejected", false)),
		"shift_rejected_reason": String(physics_state.get("shift_rejected_reason", "")),
		"handbrake_force": float(physics_state.get("handbrake_force", 0.0)),
		"handbrake_holding": bool(physics_state.get("handbrake_holding", false)),
		"burnout_active": bool(physics_state.get("burnout_active", false)),
		"burnout_heat": float(physics_state.get("burnout_heat", 0.0)),
		"burnout_ready": bool(physics_state.get("burnout_ready", false)),
		"burnout_overheated": bool(physics_state.get("burnout_overheated", false)),
		"burnout_launch_timer": float(physics_state.get("burnout_launch_timer", 0.0)),
		"burnout_launch_strength": float(physics_state.get("burnout_launch_strength", 0.0)),
		"burnout_launch_awarded": bool(physics_state.get("burnout_launch_awarded", false)),
		"gear_changed": bool(physics_state.get("gear_changed", false)),
		"shift_torque_cut": float(physics_state.get("shift_torque_cut", 0.0)),
		"collision_impact": _collision_impact,
		"collision_recovery": _collision_recovery,
		"over_throttle_exposure": float(physics_state.get("over_throttle_exposure", 0.0)),
		"over_throttle_warning": bool(flow_state.get("over_throttle_warning", false)),
		"weight_transfer_level": float(physics_state.get("drift_assist_level", 0.0)),
		"inside_rear_load": float(physics_state.get("inside_rear_load", 1.0)),
		"front_load": float(physics_state.get("front_load", 1.0)),
		"rear_load": float(physics_state.get("rear_load", 1.0)),
		"flow_score": float(flow_state.get("score", 0.0)),
		"flow_style_meter": float(flow_state.get("style_meter", 0.0)),
		"flow_combo": float(flow_state.get("combo_multiplier", 1.0)),
		"flow_rank": String(flow_state.get("rank", "D")),
		"flow_quality": float(flow_state.get("quality", 0.0)),
		"flow_chain_seconds": float(flow_state.get("chain_seconds", 0.0)),
		"boost_charge": float(flow_state.get("boost_charge", 0.0)),
		"boost_active": bool(flow_state.get("boost_active", false)),
		"flow_bonus_awarded": float(flow_state.get("bonus_awarded", 0.0)),
		"guidance_active": bool(drift_guidance.get("active", false)),
		"guidance_phase": String(drift_guidance.get("phase", DriftGuidance.PHASE_OFF)),
		"guidance_target_throttle": float(drift_guidance.get("target_throttle", 0.0)),
		"guidance_green_half_width": float(drift_guidance.get("green_half_width", 0.0)),
		"guidance_quality": float(drift_guidance.get("quality", 0.0)),
		"guidance_inside_zone": bool(drift_guidance.get("inside_throttle_zone", false)),
		"guidance_reason": String(drift_guidance.get("reason", "")),
		"input_sequence": int(_last_input_frame.get("sequence", 0)),
		"input_client_tick": int(_last_input_frame.get("client_tick", 0)),
		"input_source": _last_input_source,
		"input_rejection_count": _input_rejection_count,
		"input_last_error": _last_input_error,
		"input_throttle": clampf(float(_last_input_frame.get("throttle", 0.0)), 0.0, 1.0),
		"input_brake": clampf(float(_last_input_frame.get("brake", 0.0)), 0.0, 1.0),
		"input_steer": clampf(float(_last_input_frame.get("steer", 0.0)), -1.0, 1.0),
		"input_weight_transfer": bool(_last_input_frame.get("weight_transfer", false)),
		"input_boost": bool(_last_input_frame.get("boost", false)),
		"input_shift_up": bool(_last_input_frame.get("shift_up", false)),
		"input_shift_down": bool(_last_input_frame.get("shift_down", false)),
		"input_transmission_toggle": bool(_last_input_frame.get("transmission_toggle", false)),
		"input_clutch": clampf(float(_last_input_frame.get("clutch", 0.0)), 0.0, 1.0),
		"input_handbrake": clampf(float(_last_input_frame.get("handbrake", 0.0)), 0.0, 1.0),
		"input_reverse_select": bool(_last_input_frame.get("reverse_select", false)),
		"feel_overrides": feel_overrides.duplicate(true),
		"replay_mode": replay.mode_name(),
		"replay_frame": replay.current_frame(),
		"replay_total_frames": replay.frames.size(),
		"replay_progress": replay.progress(),
		"replay_status": replay_status,
		"surface_id": active_surface_id,
		"surface_grip_multiplier": float(_last_surface_modifiers.get("grip_multiplier", 1.0)),
		"surface_drag_multiplier": float(_last_surface_modifiers.get("rolling_drag_multiplier", 1.0)),
		"weather_id": String(_last_conditions.get("weather_id", "clear")),
		"time_id": String(_last_conditions.get("time_id", "night")),
		"temperature_c": float(_last_conditions.get("temperature_c", 0.0)),
		"wetness": float(_last_surface_modifiers.get("wetness", 0.0)),
		"freeze_amount": float(_last_surface_modifiers.get("freeze_amount", 0.0)),
		"grounded": bool(physics_state.get("grounded", true)),
		"air_time": float(physics_state.get("air_time", 0.0)),
		"landing_impact": float(physics_state.get("landing_impact", 0.0)),
		"chassis_squat": float(physics_state.get("chassis_squat", 0.0)),
		"air_flip_charge": float(physics_state.get("air_flip_charge", 1.0)),
		"longitudinal_acceleration": float(physics_state.get("longitudinal_acceleration", 0.0)),
		"slope_degrees": float(physics_state.get("slope_degrees", 0.0)),
		"position": {
			"x": global_position.x,
			"y": global_position.y,
			"z": global_position.z,
		},
	}


func set_feel_overrides(candidate: Dictionary) -> Dictionary:
	feel_overrides = FeelTuning.sanitize(candidate)
	telemetry_updated.emit(get_telemetry())
	return feel_overrides.duplicate(true)


func reset_feel_overrides() -> void:
	feel_overrides = FeelTuning.defaults()
	telemetry_updated.emit(get_telemetry())


func make_input_frame(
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
	return InputFrame.create(
		_next_sequence(),
		_next_client_tick(),
		throttle,
		brake,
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


func _sample_device_frame() -> Dictionary:
	var raw_throttle := maxf(
		Input.get_action_strength("drive_throttle"),
		Input.get_action_strength("ui_up")
	)
	var raw_brake := maxf(
		Input.get_action_strength("drive_brake"),
		Input.get_action_strength("ui_down")
	)
	var steer_left := maxf(
		Input.get_action_strength("drive_left"),
		Input.get_action_strength("ui_left")
	)
	var steer_right := maxf(
		Input.get_action_strength("drive_right"),
		Input.get_action_strength("ui_right")
	)
	var raw_steer := steer_right - steer_left
	var smoothing: Dictionary = _current_input_smoothing()
	var delta := get_physics_process_delta_time()
	_smoothed_throttle = KeyboardSmoothing.smooth_pedal(
		_smoothed_throttle,
		raw_throttle,
		float(smoothing.get("throttle_rise_per_second", 6.0)),
		float(smoothing.get("throttle_fall_per_second", 10.0)),
		delta
	)
	_smoothed_brake = KeyboardSmoothing.smooth_pedal(
		_smoothed_brake,
		raw_brake,
		float(smoothing.get("brake_rise_per_second", 8.0)),
		float(smoothing.get("brake_fall_per_second", 14.0)),
		delta
	)
	_smoothed_steer = KeyboardSmoothing.smooth_steer(
		_smoothed_steer,
		raw_steer,
		float(smoothing.get("steer_rise_per_second", 8.0)),
		float(smoothing.get("steer_fall_per_second", 12.0)),
		delta
	)
	# Space is now a single input: a short tap fires the weight-transfer impulse
	# for drift entry, a hold gradually applies the handbrake. This keeps the
	# arcade feel of a single "drift button" while still allowing an aggressive
	# rear-lock stop for anyone who really wants one.
	var space_pressed := Input.is_action_pressed("drive_weight_transfer")
	if space_pressed:
		_space_held_seconds += delta
	else:
		_space_held_seconds = 0.0
	var weight_transfer_bool := space_pressed and _space_held_seconds <= SPACE_WEIGHT_TRANSFER_WINDOW
	var handbrake_strength := 0.0
	if space_pressed and _space_held_seconds > SPACE_WEIGHT_TRANSFER_WINDOW:
		handbrake_strength = clampf(
			(_space_held_seconds - SPACE_WEIGHT_TRANSFER_WINDOW) / SPACE_HANDBRAKE_RAMP_SECONDS,
			0.0,
			1.0
		)
	# Auto-reverse: holding the brake at rest in a forward gear arms a one-shot
	# shift_down after ~0.25 s; symmetric hold-throttle in R walks back to N.
	# Sequence-based shifting takes it the rest of the way, so tap S once →
	# through N → into R without pressing any extra key.
	var speed_abs := absf(float(physics_state.get("forward_speed", 0.0)))
	var current_gear := int(physics_state.get("gear", 1))
	var manual_shift_up := Input.is_action_just_pressed("drive_shift_up")
	var manual_shift_down := Input.is_action_just_pressed("drive_shift_down")
	var auto_shift_down := false
	var auto_shift_up := false
	if (
		speed_abs < AUTO_REVERSE_SPEED_THRESHOLD
		and _smoothed_brake > 0.5
		and _smoothed_throttle < 0.05
		and current_gear >= GEAR_NEUTRAL_INDEX
	):
		_auto_reverse_charge += delta
		if _auto_reverse_charge >= AUTO_REVERSE_ARM_SECONDS:
			auto_shift_down = true
			_auto_reverse_charge = 0.0
	else:
		_auto_reverse_charge = 0.0
	if (
		speed_abs < AUTO_REVERSE_SPEED_THRESHOLD
		and _smoothed_throttle > 0.3
		and current_gear == GEAR_REVERSE_INDEX
	):
		_auto_forward_charge += delta
		if _auto_forward_charge >= AUTO_REVERSE_ARM_SECONDS:
			auto_shift_up = true
			_auto_forward_charge = 0.0
	else:
		_auto_forward_charge = 0.0
	# InputFrame forbids simultaneous shift_up + shift_down. Manual player input
	# always wins; auto only fires if the player isn't already asking to shift.
	var shift_up_final := manual_shift_up or (auto_shift_up and not manual_shift_down)
	var shift_down_final := manual_shift_down or (auto_shift_down and not manual_shift_up)
	return make_input_frame(
		_smoothed_throttle,
		_smoothed_brake,
		_smoothed_steer,
		weight_transfer_bool,
		Input.is_action_pressed("drive_boost"),
		false,
		Input.is_action_pressed("drive_reset"),
		shift_up_final,
		shift_down_final,
		Input.is_action_just_pressed("drive_manual_toggle"),
		0.0,
		handbrake_strength,
		false
	)


func _next_sequence() -> int:
	_generated_sequence = mini(_generated_sequence + 1, InputFrame.MAX_COUNTER)
	return _generated_sequence


func _next_client_tick() -> int:
	_generated_tick = mini(
		maxi(_generated_tick + 1, int(Engine.get_physics_frames())),
		InputFrame.MAX_COUNTER
	)
	return _generated_tick


func _update_surface() -> void:
	if not _surface_ray.is_colliding():
		active_surface_id = default_surface_id
		return
	var collider := _surface_ray.get_collider()
	if collider != null:
		var candidate := String(collider.get_meta("surface_id", default_surface_id))
		var config_service := get_node("/root/ConfigService")
		active_surface_id = candidate if config_service.surfaces.has(candidate) else default_surface_id


func _contact_context() -> Dictionary:
	var grounded := is_on_floor()
	var normal := Vector3.UP
	if _surface_ray.is_colliding():
		normal = _surface_ray.get_collision_normal().normalized()
		var ray_distance := _surface_ray.global_position.distance_to(_surface_ray.get_collision_point())
		grounded = grounded or (ray_distance <= 1.2 and velocity.y <= 0.1)
	var forward := -global_transform.basis.z.normalized()
	var tangent := forward.slide(normal).normalized()
	return {
		"grounded": grounded,
		"vertical_speed": velocity.y,
		"slope_degrees": rad_to_deg(acos(clampf(normal.dot(Vector3.UP), -1.0, 1.0))),
		"slope_forward": tangent.y if not tangent.is_zero_approx() else 0.0,
	}


func _current_conditions() -> Dictionary:
	var environment := get_tree().get_first_node_in_group("environment_state")
	return Dictionary(environment.get("conditions")) if environment != null else {}


func _current_input_smoothing() -> Dictionary:
	var config_service := get_node_or_null("/root/ConfigService")
	if config_service == null:
		return KeyboardSmoothing.defaults()
	var physics := Dictionary(config_service.ruleset.get("physics", {}))
	var smoothing := Dictionary(physics.get("input_smoothing", {}))
	return smoothing if not smoothing.is_empty() else KeyboardSmoothing.defaults()
