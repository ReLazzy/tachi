extends SceneTree

const PhysicsHud = preload("res://scripts/ui/physics_hud.gd")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_mode_display_text()
	_test_should_show_guidance()
	_test_format_gear_line()

	if _failures > 0:
		push_error("HUD_TESTS_FAILED count=%d" % _failures)
		quit(1)
		return
	print("HUD_TESTS_OK")
	quit(0)


func _test_mode_display_text() -> void:
	_expect(
		PhysicsHud.mode_display_text("AUTOMATIC") == "AUTO",
		"AUTOMATIC must render as AUTO"
	)
	_expect(
		PhysicsHud.mode_display_text("MANUAL_ASSIST") == "MANUAL",
		"MANUAL_ASSIST must render as MANUAL (no M+A abbreviation)"
	)
	# The retired raw mode must not surface a distinct label; it degrades to
	# AUTO in display, matching the physics-side degradation to MANUAL_ASSIST.
	_expect(
		PhysicsHud.mode_display_text("MANUAL_RAW") == "AUTO",
		"Retired MANUAL_RAW label must fall back to AUTO"
	)
	_expect(
		PhysicsHud.mode_display_text("something-invalid") == "AUTO",
		"Unknown modes must never crash the HUD; must degrade to AUTO"
	)


func _test_should_show_guidance() -> void:
	# Guidance overlay must appear only when the physics layer already flagged
	# guidance_active AND we're in a physical rotation/slide/danger state.
	# GRIP and AIRBORNE must never trigger the bottom-of-screen advice.
	for state in ["GRIP", "AIRBORNE", "LANDING_RECOVERY", "SPIN_RECOVERY"]:
		_expect(
			not PhysicsHud.should_show_guidance(state, true),
			"Guidance must be hidden in %s even if guidance_active=true" % state
		)
	for state in ["ROTATION", "CONTROLLED_SLIDE", "OVERROTATION"]:
		_expect(
			PhysicsHud.should_show_guidance(state, true),
			"Guidance must appear in %s when active" % state
		)
	# guidance_active=false always hides.
	for state in ["ROTATION", "CONTROLLED_SLIDE", "OVERROTATION"]:
		_expect(
			not PhysicsHud.should_show_guidance(state, false),
			"Guidance must never appear when physics reports inactive (state %s)" % state
		)


func _test_format_gear_line() -> void:
	# AUTO hides RPM entirely (arcade default). MANUAL shows integer rpm so
	# the player can time the next Q/E shift.
	_expect(
		PhysicsHud.format_gear_line("AUTOMATIC", 3, 8420.0) == "AUTO G3",
		"AUTO must render just gear without RPM"
	)
	_expect(
		PhysicsHud.format_gear_line("MANUAL_ASSIST", 3, 8420.0) == "MANUAL G3 · 8420 rpm",
		"MANUAL must expose RPM alongside the gear"
	)
	_expect(
		PhysicsHud.format_gear_line("MANUAL_ASSIST", -1, 1600.0) == "MANUAL R · 1600 rpm",
		"Reverse gear must render as R"
	)
	_expect(
		PhysicsHud.format_gear_line("AUTOMATIC", 0, 0.0) == "AUTO N",
		"Neutral gear must render as N"
	)
	# Retired MANUAL_RAW label falls back to AUTO, matching the physics-side
	# degradation. Never surface a distinct name for a removed mode.
	_expect(
		PhysicsHud.format_gear_line("MANUAL_RAW", 2, 5000.0) == "AUTO G2",
		"Retired MANUAL_RAW label must degrade to AUTO"
	)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("HUD EXPECTATION FAILED: " + message)
