extends RefCounted

# Pure planar pair solver. A future host calls this once per unordered kart pair
# in stable entity-ID order; presentation and clients only consume its result.

const EPSILON := 0.00001


static func resolve_pair(
	body_a: Dictionary,
	body_b: Dictionary,
	contact: Dictionary,
	config := {},
) -> Dictionary:
	var mass_a := maxf(_number(body_a.get("mass"), 100.0), 1.0)
	var mass_b := maxf(_number(body_b.get("mass"), 100.0), 1.0)
	var velocity_a := _vector(body_a.get("velocity"))
	var velocity_b := _vector(body_b.get("velocity"))
	var position_a := _vector(body_a.get("position"))
	var position_b := _vector(body_b.get("position"))
	var normal := _vector(contact.get("normal")).normalized()
	if normal.is_zero_approx():
		normal = (position_b - position_a).normalized()
	if normal.is_zero_approx():
		normal = Vector2.RIGHT
	var relative_velocity := velocity_b - velocity_a
	var normal_velocity := relative_velocity.dot(normal)
	var base_result := {
		"body_a": body_a.duplicate(true),
		"body_b": body_b.duplicate(true),
		"normal_impulse": 0.0,
		"tangent_impulse": 0.0,
		"impact_speed": maxf(-normal_velocity, 0.0),
		"severity": 0.0,
		"recovery_seconds": 0.0,
		"resolved": false,
	}
	if normal_velocity >= -EPSILON:
		return base_result

	var inverse_mass_a := 1.0 / mass_a
	var inverse_mass_b := 1.0 / mass_b
	var inverse_mass_sum := inverse_mass_a + inverse_mass_b
	var restitution := clampf(_number(config.get("restitution"), 0.18), 0.0, 0.8)
	var friction := clampf(_number(config.get("friction"), 0.55), 0.0, 2.0)
	var normal_impulse := -(1.0 + restitution) * normal_velocity / inverse_mass_sum
	var tangent_velocity := relative_velocity - normal * normal_velocity
	var tangent := tangent_velocity.normalized()
	var tangent_impulse := 0.0
	if not tangent.is_zero_approx():
		tangent_impulse = clampf(
			-relative_velocity.dot(tangent) / inverse_mass_sum,
			-friction * normal_impulse,
			friction * normal_impulse
		)
	var impulse := normal * normal_impulse + tangent * tangent_impulse
	var next_velocity_a := velocity_a - impulse * inverse_mass_a
	var next_velocity_b := velocity_b + impulse * inverse_mass_b

	var penetration := maxf(_number(contact.get("penetration"), 0.0), 0.0)
	var correction_slop := maxf(_number(config.get("correction_slop"), 0.02), 0.0)
	var correction_ratio := clampf(_number(config.get("correction_ratio"), 0.65), 0.0, 1.0)
	var correction_length := maxf(penetration - correction_slop, 0.0) * correction_ratio
	var correction := normal * correction_length / inverse_mass_sum
	position_a -= correction * inverse_mass_a
	position_b += correction * inverse_mass_b

	var offset_a := _vector(contact.get("offset_a"))
	var offset_b := _vector(contact.get("offset_b"))
	var inertia_a := maxf(_number(body_a.get("yaw_inertia"), mass_a * 0.9), 1.0)
	var inertia_b := maxf(_number(body_b.get("yaw_inertia"), mass_b * 0.9), 1.0)
	var yaw_a := _number(body_a.get("yaw_rate"), 0.0) - _cross(offset_a, impulse) / inertia_a
	var yaw_b := _number(body_b.get("yaw_rate"), 0.0) + _cross(offset_b, impulse) / inertia_b
	var impact_speed := -normal_velocity
	var severity := clampf(impact_speed / maxf(_number(config.get("severe_impact_speed"), 18.0), 1.0), 0.0, 1.0)
	var recovery_seconds := lerpf(0.04, _number(config.get("maximum_recovery_seconds"), 0.7), severity * severity)

	var next_a := body_a.duplicate(true)
	next_a.mass = mass_a
	next_a.position = position_a
	next_a.velocity = next_velocity_a
	next_a.yaw_rate = yaw_a
	var next_b := body_b.duplicate(true)
	next_b.mass = mass_b
	next_b.position = position_b
	next_b.velocity = next_velocity_b
	next_b.yaw_rate = yaw_b
	return {
		"body_a": next_a,
		"body_b": next_b,
		"normal_impulse": normal_impulse,
		"tangent_impulse": tangent_impulse,
		"impact_speed": impact_speed,
		"severity": severity,
		"recovery_seconds": recovery_seconds,
		"resolved": true,
	}


static func _cross(a: Vector2, b: Vector2) -> float:
	return a.x * b.y - a.y * b.x


static func _vector(value: Variant) -> Vector2:
	if value is Vector2 and is_finite(value.x) and is_finite(value.y):
		return value
	return Vector2.ZERO


static func _number(value: Variant, fallback: float) -> float:
	return float(value) if (value is int or value is float) and is_finite(float(value)) else fallback
