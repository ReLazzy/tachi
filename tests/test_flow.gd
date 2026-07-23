extends SceneTree

const FlowSystem = preload("res://scripts/vehicle/flow_system.gd")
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
		push_error("FLOW_TESTS_FAILED: configuration cannot load: " + str(service.errors))
		quit(1)
		return
	var flow_config: Dictionary = service.ruleset.flow
	var physics_config: Dictionary = service.ruleset.physics
	var surface: Dictionary = service.surfaces.asphalt.modifiers
	var ideal_metrics := {
		"handling_state": "CONTROLLED_SLIDE",
		"forward_speed": 15.0,
		"body_angle_degrees": 12.0,
		"signed_body_angle_degrees": 12.0,
		"rear_saturation": 0.6,
		"yaw_rate": 0.45,
		"over_throttle_exposure": 0.0,
	}
	var ideal_controls := _frame({"throttle": 0.62, "steer": -0.4})

	var state := FlowSystem.initial_state()
	for _frame in 240:
		state = FlowSystem.step(state, ideal_controls, ideal_metrics, surface, flow_config, physics_config, DT)
	_expect(state.score > 100.0, "Controlled physical drift must earn Flow points")
	_expect(state.combo_multiplier > 1.5, "Sustained quality must build a combo")
	_expect(state.rank in ["A", "S", "SS", "SSS"], "Sustained quality must raise the DMC-style rank")
	_expect(state.chain_seconds >= 3.9, "Controlled slide duration must be tracked")
	var money_shift_metrics := ideal_metrics.duplicate(true)
	money_shift_metrics.money_shift = true
	var broken_chain := FlowSystem.step(state, ideal_controls, money_shift_metrics, surface, flow_config, physics_config, DT)
	_expect(is_zero_approx(float(broken_chain.chain_seconds)) and is_zero_approx(float(broken_chain.quality)) and broken_chain.bonus_awarded == 0.0, "Money shift must break Flow without awarding a clean-exit bonus")

	var wrong_controls := _frame({"throttle": 1.0, "steer": 0.4})
	var exposed_metrics := ideal_metrics.duplicate(true)
	exposed_metrics.over_throttle_exposure = physics_config.overthrottle_warning_seconds + 0.4
	var ideal_once := FlowSystem.step(FlowSystem.initial_state(), ideal_controls, ideal_metrics, surface, flow_config, physics_config, DT)
	var poor_once := FlowSystem.step(FlowSystem.initial_state(), wrong_controls, exposed_metrics, surface, flow_config, physics_config, DT)
	_expect(ideal_once.quality > poor_once.quality, "Countersteer and balanced throttle must outscore over-throttle")
	_expect(poor_once.over_throttle_warning, "Flow diagnostics must expose the over-throttle warning")

	var exit_metrics := ideal_metrics.duplicate(true)
	exit_metrics.handling_state = "GRIP"
	exit_metrics.body_angle_degrees = 2.0
	exit_metrics.signed_body_angle_degrees = 2.0
	var exited := FlowSystem.step(state, _frame({"throttle": 0.5}), exit_metrics, surface, flow_config, physics_config, DT)
	_expect(exited.bonus_awarded > 0.0, "A sufficiently long clean drift exit must award boost")
	_expect(exited.boost_charge > 0.0, "Clean-exit bonus must become usable boost charge")
	_expect(exited.chain_seconds == 0.0, "Exiting must close the current drift chain")

	var charge_before: float = exited.boost_charge
	var spent := FlowSystem.step(exited, _frame({"boost": true}), exit_metrics, surface, flow_config, physics_config, DT)
	_expect(spent.boost_active, "Boost input must activate an earned charge")
	_expect(spent.boost_charge < charge_before, "Active boost must consume charge")

	var idle := FlowSystem.step(FlowSystem.initial_state(), _frame({}), exit_metrics, surface, flow_config, physics_config, 1.0)
	_expect(idle.score == 0.0, "Ordinary grip driving must not fabricate drift score")
	_test_physical_reachability(service, flow_config, physics_config, surface)
	_finish(service)


func _test_physical_reachability(service: Node, flow_config: Dictionary, physics_config: Dictionary, surface: Dictionary) -> void:
	var build: Dictionary = service.calculate_build({
		"base_id": "balanced",
		"parts": {"wheels": "drift_wheels", "power_unit": "sprint_engine"},
	})
	var physics := PhysicsModel.initial_state()
	physics.forward_speed = 15.0
	var flow := FlowSystem.initial_state()
	var controlled_frames := 0
	var maximum_chain := 0.0
	var total_bonus := 0.0
	var reached_rank_c := false
	for frame in 240:
		var controls := _frame({
			"throttle": 0.55,
			"steer": 1.0 if frame < 50 else -0.45,
			"drift_assist": frame < 90,
		})
		physics = PhysicsModel.step(physics, controls, build.stats, surface, physics_config, DT)
		flow = FlowSystem.step(flow, controls, physics, surface, flow_config, physics_config, DT)
		if physics.handling_state == "CONTROLLED_SLIDE":
			controlled_frames += 1
		maximum_chain = maxf(maximum_chain, float(flow.chain_seconds))
		total_bonus += float(flow.bonus_awarded)
		reached_rank_c = reached_rank_c or String(flow.rank) != "D"
	_expect(controlled_frames >= 24, "A measured input sequence must visibly sustain controlled slide")
	_expect(maximum_chain >= flow_config.clean_exit_minimum_seconds, "Reachable physical drift must satisfy the clean-exit duration")
	_expect(flow.score > 0.0, "Reachable physical drift must feed the Flow scorer")
	_expect(total_bonus > 0.0, "Reachable physical drift and clean exit must award boost")
	_expect(reached_rank_c, "A reachable physical drift must visibly advance the style rank beyond D")


func _frame(legacy_controls: Dictionary) -> Dictionary:
	_input_sequence += 1
	return InputFrame.from_legacy_controls(_input_sequence, _input_sequence, legacy_controls)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FLOW EXPECTATION FAILED: " + message)


func _finish(service: Node) -> void:
	service.queue_free()
	if _failures > 0:
		push_error("FLOW_TESTS_FAILED count=%d" % _failures)
		quit(1)
		return
	print("FLOW_TESTS_OK")
	quit(0)
