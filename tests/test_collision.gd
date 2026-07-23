extends SceneTree

const CollisionResponse = preload("res://scripts/vehicle/kart_collision_response.gd")

var _failures := 0


func _init() -> void:
	var a := {"mass": 100.0, "position": Vector2(-1.0, 0.0), "velocity": Vector2(12.0, 0.0), "yaw_rate": 0.0}
	var b := {"mass": 100.0, "position": Vector2(1.0, 0.0), "velocity": Vector2(-8.0, 0.0), "yaw_rate": 0.0}
	var before_momentum: Vector2 = a.velocity * a.mass + b.velocity * b.mass
	var before_energy := _energy(a) + _energy(b)
	var head_on := CollisionResponse.resolve_pair(a, b, {"normal": Vector2.RIGHT, "penetration": 0.2})
	var after_momentum: Vector2 = head_on.body_a.velocity * head_on.body_a.mass + head_on.body_b.velocity * head_on.body_b.mass
	var after_energy := _energy(head_on.body_a) + _energy(head_on.body_b)
	_expect(head_on.resolved and head_on.impact_speed > 19.0, "Closing head-on pair must resolve with measured severity")
	_expect(after_momentum.distance_to(before_momentum) < 0.001, "Pair impulse must conserve linear momentum")
	_expect(after_energy <= before_energy + 0.001, "Inelastic collision must not create kinetic energy")
	_expect(head_on.body_a.position.x < a.position.x and head_on.body_b.position.x > b.position.x, "Penetration correction must separate both bodies")

	var separating := CollisionResponse.resolve_pair(
		{"mass": 90.0, "position": Vector2(-1.0, 0.0), "velocity": Vector2(-2.0, 0.0)},
		{"mass": 110.0, "position": Vector2(1.0, 0.0), "velocity": Vector2(3.0, 0.0)},
		{"normal": Vector2.RIGHT}
	)
	_expect(not separating.resolved and separating.normal_impulse == 0.0, "Separating pair must receive no impulse")

	var glancing := CollisionResponse.resolve_pair(
		{"mass": 85.0, "position": Vector2(-1.0, 0.0), "velocity": Vector2(14.0, 4.0), "yaw_rate": 0.0, "yaw_inertia": 70.0},
		{"mass": 120.0, "position": Vector2(1.0, 0.0), "velocity": Vector2.ZERO, "yaw_rate": 0.0, "yaw_inertia": 105.0},
		{"normal": Vector2.RIGHT, "offset_a": Vector2(0.0, 0.7), "offset_b": Vector2(0.0, -0.6)}
	)
	_expect(glancing.resolved and absf(glancing.tangent_impulse) > 0.0, "Glancing contact must apply bounded tangential friction")
	_expect(absf(glancing.body_a.yaw_rate) > 0.01 or absf(glancing.body_b.yaw_rate) > 0.01, "Off-center impulse must create yaw")
	_expect(glancing.recovery_seconds > 0.04 and glancing.recovery_seconds <= 0.7, "Impact recovery must be bounded by closing speed")

	if _failures > 0:
		push_error("COLLISION_TESTS_FAILED count=%d" % _failures)
		quit(1)
		return
	print("COLLISION_TESTS_OK")
	quit(0)


func _energy(body: Dictionary) -> float:
	return 0.5 * float(body.mass) * Vector2(body.velocity).length_squared()


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("COLLISION EXPECTATION FAILED: " + message)
