extends SceneTree

const Guidance = preload("res://scripts/vehicle/drift_guidance.gd")
const InputFrame = preload("res://scripts/input/input_frame.gd")
const Service = preload("res://scripts/config/config_service.gd")

var _failures := 0
var _input_sequence := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var service := Service.new()
	root.add_child(service)
	if not service.reload_all():
		push_error("GUIDANCE_TESTS_FAILED: configuration cannot load")
		quit(1)
		return
	var flow: Dictionary = service.ruleset.flow
	var physics: Dictionary = service.ruleset.physics
	var asphalt: Dictionary = service.surfaces.asphalt.modifiers
	var gravel: Dictionary = service.surfaces.gravel.modifiers
	var base := {
		"handling_state": "ROTATION",
		"forward_speed": 15.0,
		"body_angle_degrees": 9.0,
		"signed_body_angle_degrees": 9.0,
		"rear_slip_degrees": 8.0,
		"rear_saturation": 0.45,
		"yaw_rate": 0.6,
		"over_throttle_exposure": 0.0,
	}
	var controls := _frame({"throttle": 0.62, "steer": -0.4})

	var grip_metrics := base.duplicate(true)
	grip_metrics.handling_state = "GRIP"
	var off := Guidance.evaluate(grip_metrics, controls, asphalt, flow, physics)
	_expect(not off.active and off.phase == Guidance.PHASE_OFF, "Ordinary grip must hide drift guidance")

	var entry := Guidance.evaluate(base, controls, asphalt, flow, physics)
	_expect(entry.active and entry.phase == Guidance.PHASE_ENTRY, "Physical rotation must show ENTRY guidance")
	var hold_metrics := base.duplicate(true)
	hold_metrics.handling_state = "CONTROLLED_SLIDE"
	hold_metrics.body_angle_degrees = flow.ideal_angle_degrees
	hold_metrics.signed_body_angle_degrees = flow.ideal_angle_degrees
	hold_metrics.rear_saturation = flow.ideal_saturation
	var hold := Guidance.evaluate(hold_metrics, controls, asphalt, flow, physics)
	_expect(hold.active and hold.phase == Guidance.PHASE_HOLD, "Controlled slide must show HOLD guidance")

	var low_saturation := base.duplicate(true)
	low_saturation.rear_saturation = 0.2
	var high_saturation := base.duplicate(true)
	high_saturation.rear_saturation = 0.9
	var low_target := Guidance.evaluate(low_saturation, controls, asphalt, flow, physics)
	var high_target := Guidance.evaluate(high_saturation, controls, asphalt, flow, physics)
	_expect(low_target.target_throttle > high_target.target_throttle, "Low rear saturation must request more throttle than excessive saturation")

	var loose := Guidance.evaluate(base, controls, gravel, flow, physics)
	_expect(loose.target_throttle < entry.target_throttle, "Loose surface must move the safe throttle target down")
	var unstable_metrics := hold_metrics.duplicate(true)
	unstable_metrics.yaw_rate = physics.controlled_yaw_rate_max * 0.9
	var unstable := Guidance.evaluate(unstable_metrics, controls, asphalt, flow, physics)
	_expect(unstable.green_half_width < hold.green_half_width, "High yaw must narrow the dynamic green interval")

	var at_target_controls := controls.duplicate(true)
	at_target_controls.throttle = hold.target_throttle
	var at_target := Guidance.evaluate(hold_metrics, at_target_controls, asphalt, flow, physics)
	var outside_controls := controls.duplicate(true)
	outside_controls.throttle = 1.0
	var outside := Guidance.evaluate(hold_metrics, outside_controls, asphalt, flow, physics)
	_expect(at_target.throttle_quality > outside.throttle_quality, "Throttle near the dynamic target must score better")
	_expect(unstable.quality < at_target.quality, "Being near throttle target must not hide poor yaw stability")

	var danger_metrics := hold_metrics.duplicate(true)
	danger_metrics.over_throttle_exposure = physics.overthrottle_warning_seconds + 0.1
	var danger := Guidance.evaluate(danger_metrics, _frame({"throttle": 1.0, "steer": 0.4}), asphalt, flow, physics)
	_expect(danger.phase == Guidance.PHASE_DANGER, "Exposure warning must switch guidance to DANGER")
	_expect(danger.target_throttle < hold.target_throttle, "Danger must request less throttle")
	_finish(service)


func _frame(legacy_controls: Dictionary) -> Dictionary:
	_input_sequence += 1
	return InputFrame.from_legacy_controls(_input_sequence, _input_sequence, legacy_controls)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("GUIDANCE EXPECTATION FAILED: " + message)


func _finish(service: Node) -> void:
	service.queue_free()
	if _failures > 0:
		push_error("GUIDANCE_TESTS_FAILED count=%d" % _failures)
		quit(1)
		return
	print("GUIDANCE_TESTS_OK")
	quit(0)
