extends Node3D

const WHEEL_RADIUS := 0.28
const STEER_MAX_DEGREES := 22.0
const VISUAL_STEER_SIGN := -1.0
const SMOKE_FADE_SECONDS := 0.45

@onready var _kart: Node = get_parent()
@onready var _wheels: Array[Node3D] = [$WheelFL, $WheelFR, $WheelRL, $WheelRR]
@onready var _smoke: Array[GPUParticles3D] = [$SmokeL, $SmokeR]
@onready var _exhaust_l: MeshInstance3D = $ExhaustL

var _wheel_rest: Array[Transform3D] = []
var _roll_angles := [0.0, 0.0, 0.0, 0.0]
var _steer_yaw := 0.0
var _smoke_fade := 0.0
var _exhaust_material: StandardMaterial3D


func _ready() -> void:
	for wheel in _wheels:
		_wheel_rest.append(wheel.transform)
	for particles in _smoke:
		particles.emitting = false
	_exhaust_material = _exhaust_l.get_surface_override_material(0) as StandardMaterial3D


func _process(delta: float) -> void:
	if not _kart.initialized:
		return
	var telemetry: Dictionary = _kart.get_telemetry()
	var wheelspin := float(telemetry.get("drive_slip", 0.0)) * float(telemetry.input_throttle)
	var rolling_speed := float(telemetry.forward_speed) / WHEEL_RADIUS
	var rear_angular_speed := rolling_speed * (1.0 + wheelspin * 1.8) + wheelspin * 44.0
	# The kart faces local -Z. Positive yaw points the mesh to local left, while
	# the canonical input uses positive values for right, hence the visual sign.
	var target_steer := deg_to_rad(
		float(telemetry.input_steer) * STEER_MAX_DEGREES * VISUAL_STEER_SIGN
	)
	_steer_yaw = lerpf(_steer_yaw, target_steer, clampf(delta * 12.0, 0.0, 1.0))
	for index in _wheels.size():
		var wheel_speed := rolling_speed if index < 2 else rear_angular_speed
		_roll_angles[index] = fposmod(float(_roll_angles[index]) + wheel_speed * delta, TAU)
		var rest: Transform3D = _wheel_rest[index]
		var wheel_basis := rest.basis
		if index < 2:
			wheel_basis = Basis(Vector3.UP, _steer_yaw) * wheel_basis
		wheel_basis = wheel_basis * Basis(Vector3.UP, float(_roll_angles[index]))
		_wheels[index].transform = Transform3D(wheel_basis, rest.origin)

	var state := String(telemetry.handling_state)
	var rear_slip := absf(float(telemetry.rear_slip_degrees))
	var saturation := float(telemetry.rear_saturation)
	var speed_ready := float(telemetry.speed_kph) >= 22.0
	var burnout_active := bool(telemetry.get("burnout_active", false))
	var smoke_on := (
		burnout_active
		or (
			speed_ready
			and rear_slip >= 3.5
			and saturation >= 0.35
			and state in ["ROTATION", "CONTROLLED_SLIDE", "OVERROTATION"]
		)
	)
	if smoke_on:
		_smoke_fade = SMOKE_FADE_SECONDS
	else:
		_smoke_fade = move_toward(_smoke_fade, 0.0, delta)
	var smoke_active := smoke_on or _smoke_fade > 0.0
	var intensity := clampf(
		maxf(
			(saturation - 0.25) * 1.4 + rear_slip / 35.0,
			0.35 + float(telemetry.get("burnout_heat", 0.0)) * 0.65 if burnout_active else 0.0
		),
		0.15,
		1.0
	)
	for particles in _smoke:
		particles.emitting = smoke_active
		particles.amount_ratio = intensity if smoke_active else 0.0

	# Presentation-only chassis attitude. Roll comes from centripetal load
	# (yaw_rate * speed) plus a bit of raw lateral velocity; pitch comes from
	# longitudinal acceleration and the just-landed squat. This layer never
	# influences physics — the pivot's parent CollisionShape3D is a direct
	# child of the Kart root, not of LeanPivot.
	var centripetal_load := float(telemetry.get("yaw_rate", 0.0)) * float(telemetry.forward_speed) * 0.02
	var lateral_component := -float(telemetry.lateral_speed) * 0.012
	var roll_target := clampf(centripetal_load + lateral_component, -0.16, 0.16)
	rotation.z = lerpf(rotation.z, roll_target, clampf(delta * 7.0, 0.0, 1.0))
	var accel := float(telemetry.get("longitudinal_acceleration", 0.0))
	var squat := float(telemetry.get("chassis_squat", 0.0))
	var pitch_target := clampf(accel * 0.012 - squat * 0.14, -0.14, 0.10)
	rotation.x = lerpf(rotation.x, pitch_target, clampf(delta * 8.0, 0.0, 1.0))
	if _exhaust_material != null:
		var exhaust_target := 5.5 if bool(telemetry.boost_active) else 1.0
		_exhaust_material.emission_energy_multiplier = lerpf(
			_exhaust_material.emission_energy_multiplier,
			exhaust_target,
			clampf(delta * 8.0, 0.0, 1.0)
		)
