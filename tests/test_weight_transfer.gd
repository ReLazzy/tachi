extends SceneTree

const PhysicsModel = preload("res://scripts/vehicle/hybrid_kart_physics.gd")
const InputFrame = preload("res://scripts/input/input_frame.gd")
const Service = preload("res://scripts/config/config_service.gd")
const DT := 1.0 / 60.0

var _failures := 0
var _input_sequence := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var service := Service.new()
	root.add_child(service)
	if not service.reload_all():
		push_error("WEIGHT_TRANSFER_TESTS_FAILED: configuration cannot load: " + str(service.errors))
		service.queue_free()
		quit(1)
		return
	var config: Dictionary = service.ruleset.physics
	var asphalt: Dictionary = service.surfaces.asphalt.modifiers
	var balanced: Dictionary = service.calculate_build({
		"base_id": "balanced",
		"parts": {"wheels": "grip_wheels", "power_unit": "sprint_engine"},
	})
	var stats: Dictionary = balanced.stats

	_test_initial_load_neutral(stats, asphalt, config)
	_test_load_shift_direction(stats, asphalt, config)
	_test_trail_brake_rotates_more_than_power(stats, asphalt, config)
	_test_airborne_returns_to_neutral(stats, asphalt, config)

	if _failures > 0:
		push_error("WEIGHT_TRANSFER_TESTS_FAILED count=%d" % _failures)
		service.queue_free()
		quit(1)
		return
	print("WEIGHT_TRANSFER_TESTS_OK")
	service.queue_free()
	quit(0)


func _test_initial_load_neutral(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var state := PhysicsModel.initial_state()
	_expect(state.has("front_load") and state.has("rear_load"), "State must expose front/rear load fields")
	_expect(
		is_equal_approx(float(state.front_load), 1.0)
		and is_equal_approx(float(state.rear_load), 1.0),
		"Initial state must start with neutral longitudinal load"
	)
	# Neutral gear + released clutch removes engine-braking noise; only rolling
	# drag remains, which produces a small forward load bias.
	state.gear = PhysicsModel.GEAR_NEUTRAL
	state.clutch_engagement = 0.0
	state.forward_speed = 8.0
	for _frame in 20:
		state = _step(state, {}, stats, surface, config)
	_expect(
		absf(float(state.front_load) - 1.0) < 0.1
		and absf(float(state.rear_load) - 1.0) < 0.1,
		"Neutral-gear coast must keep load close to neutral (front %.3f rear %.3f)" % [state.front_load, state.rear_load]
	)


func _test_load_shift_direction(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	# Short pulses so the kart does not lose all forward motion before the
	# transfer has time to saturate. load_response_per_second is 4.5, so 15
	# frames (~0.25 s) is enough to see a clear directional shift.
	var brake_state := PhysicsModel.initial_state()
	var power_state := PhysicsModel.initial_state()
	brake_state.forward_speed = 15.0
	power_state.forward_speed = 15.0
	for _frame in 15:
		brake_state = _step(brake_state, {"brake": 1.0}, stats, surface, config)
		power_state = _step(power_state, {"throttle": 1.0}, stats, surface, config)
	_expect(
		float(brake_state.front_load) > 1.05 and float(brake_state.rear_load) < 0.95,
		"Braking must shift load forward (front %.3f rear %.3f)" % [brake_state.front_load, brake_state.rear_load]
	)
	_expect(
		float(power_state.rear_load) > 1.05 and float(power_state.front_load) < 0.95,
		"Throttle must shift load rearward (front %.3f rear %.3f)" % [power_state.front_load, power_state.rear_load]
	)
	# Arcade-bounded — no doubling of grip.
	_expect(
		float(brake_state.front_load) < 1.4 and float(power_state.rear_load) < 1.4,
		"Load transfer must remain arcade-bounded, not simulate full pitch"
	)


func _test_trail_brake_rotates_more_than_power(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	# Same steer input, contrasting throttle/brake. Trail-braking must produce
	# a larger body angle than sustained throttle because the front axle keeps
	# more load. Use a mid gear so engine_braking is subtle; keep tail long
	# enough that speed stays > 1 m/s (front tire force requires motion).
	var brake_state := _corner_state()
	var power_state := _corner_state()
	for _frame in 30:
		brake_state = _step(brake_state, {"steer": 0.6, "brake": 0.45}, stats, surface, config)
		power_state = _step(power_state, {"steer": 0.6, "throttle": 1.0}, stats, surface, config)
	_expect(
		float(brake_state.forward_speed) > 2.0,
		"Trail-brake reference must not stall the kart (speed %.2f)" % brake_state.forward_speed
	)
	var brake_angle := absf(float(brake_state.body_angle_degrees))
	var power_angle := absf(float(power_state.body_angle_degrees))
	_expect(
		brake_angle > power_angle,
		"Trail-braking must rotate the kart more than sustained throttle (brake %.2f° power %.2f°)" % [brake_angle, power_angle]
	)
	_expect(
		float(brake_state.front_load) > float(power_state.front_load),
		"Under equal steer, trail-braking must load the front more than throttling (brake %.3f power %.3f)" % [brake_state.front_load, power_state.front_load]
	)


func _test_airborne_returns_to_neutral(stats: Dictionary, surface: Dictionary, config: Dictionary) -> void:
	var state := PhysicsModel.initial_state()
	state.forward_speed = 15.0
	for _frame in 20:
		state = _step(state, {"brake": 1.0}, stats, surface, config)
	_expect(float(state.front_load) > 1.05, "Loaded reference state must have forward bias")
	# In the air the model has no ground contact so the load must relax back to
	# neutral regardless of what the throttle asks for.
	for _frame in 60:
		state = _step_contact(state, {"throttle": 1.0}, stats, surface, config, {"grounded": false, "vertical_speed": -1.5})
	_expect(
		absf(float(state.front_load) - 1.0) < 0.05
		and absf(float(state.rear_load) - 1.0) < 0.05,
		"Airborne kart must relax to neutral load (front %.3f rear %.3f)" % [state.front_load, state.rear_load]
	)


func _corner_state() -> Dictionary:
	var state := PhysicsModel.initial_state()
	state.forward_speed = 15.0
	state.lateral_speed = 0.5
	state.gear = 3
	state.transmission_mode = PhysicsModel.MODE_MANUAL_ASSIST
	state.manual_transmission = true
	state.clutch_engagement = 1.0
	state.engine_rpm = 7500.0
	return state


func _step(current: Dictionary, legacy_controls: Dictionary, stats: Dictionary, surface: Dictionary, config: Dictionary) -> Dictionary:
	_input_sequence += 1
	var frame := InputFrame.from_legacy_controls(_input_sequence, _input_sequence, legacy_controls)
	return PhysicsModel.step(current, frame, stats, surface, config, DT)


func _step_contact(current: Dictionary, legacy_controls: Dictionary, stats: Dictionary, surface: Dictionary, config: Dictionary, contact: Dictionary) -> Dictionary:
	_input_sequence += 1
	var frame := InputFrame.from_legacy_controls(_input_sequence, _input_sequence, legacy_controls)
	return PhysicsModel.step(current, frame, stats, surface, config, DT, contact)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("WEIGHT TRANSFER EXPECTATION FAILED: " + message)
