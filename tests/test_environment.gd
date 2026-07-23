extends SceneTree

const Codec = preload("res://scripts/config/config_codec.gd")
const SurfaceEnvironment = preload("res://scripts/environment/surface_environment.gd")
const Service = preload("res://scripts/config/config_service.gd")

var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var service := Service.new()
	root.add_child(service)
	_expect(service.reload_all(), "Environment and surface data must load")
	_expect(service.surfaces.has("sand") and service.surfaces.has("snow") and service.surfaces.has("ice") and service.surfaces.has("shallow_water"), "Required terrain materials must be canonical data")
	var clear := SurfaceEnvironment.resolve(service.environment, "clear", "day")
	var rain := SurfaceEnvironment.resolve(service.environment, "rain", "day")
	var cold_rain := SurfaceEnvironment.resolve(service.environment, "rain", "night")
	var frozen := SurfaceEnvironment.resolve(service.environment, "snowfall", "night")
	var dry_asphalt := SurfaceEnvironment.apply(service.surfaces.asphalt, clear)
	var wet_asphalt := SurfaceEnvironment.apply(service.surfaces.asphalt, rain)
	var cold_wet_asphalt := SurfaceEnvironment.apply(service.surfaces.asphalt, cold_rain)
	var frozen_asphalt := SurfaceEnvironment.apply(service.surfaces.asphalt, frozen)
	_expect(wet_asphalt.grip_multiplier < dry_asphalt.grip_multiplier, "Rain must reduce asphalt grip")
	_expect(wet_asphalt.rolling_drag_multiplier > dry_asphalt.rolling_drag_multiplier, "Standing water must add rolling drag")
	_expect(cold_wet_asphalt.freeze_amount > 0.0 and cold_wet_asphalt.grip_multiplier < wet_asphalt.grip_multiplier, "Time-of-day temperature must affect wet road only through freezing")
	_expect(frozen_asphalt.freeze_amount > 0.0 and frozen_asphalt.grip_multiplier < wet_asphalt.grip_multiplier, "Cold moisture must create an additional ice penalty")
	var sand := SurfaceEnvironment.apply(service.surfaces.sand, clear)
	var snow := SurfaceEnvironment.apply(service.surfaces.snow, clear)
	var ice := SurfaceEnvironment.apply(service.surfaces.ice, clear)
	var water := SurfaceEnvironment.apply(service.surfaces.shallow_water, clear)
	_expect(sand.rolling_drag_multiplier > dry_asphalt.rolling_drag_multiplier, "Sand must add measurable drag")
	_expect(ice.grip_multiplier < snow.grip_multiplier and snow.grip_multiplier < sand.grip_multiplier, "Ice, snow and sand must have distinct ordered grip")
	_expect(water.rolling_drag_multiplier > sand.rolling_drag_multiplier and water.speed_multiplier < sand.speed_multiplier, "Shallow water must be the strongest drive-through drag")
	var hostile: Dictionary = service.environment.duplicate(true)
	hostile.weather_profiles.rain.wetness = NAN
	_expect(not Codec.validate_environment(hostile).is_empty(), "Non-finite environment data must reject")
	service.queue_free()
	if _failures > 0:
		push_error("ENVIRONMENT_TESTS_FAILED count=%d" % _failures)
		quit(1)
		return
	print("ENVIRONMENT_TESTS_OK")
	quit(0)


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("ENVIRONMENT EXPECTATION FAILED: " + message)
