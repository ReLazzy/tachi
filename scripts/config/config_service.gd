extends Node

signal configuration_loaded(ok: bool)

const Codec = preload("res://scripts/config/config_codec.gd")
const RULESET_PATH := "res://data/rulesets/lan_lab.v1.json"
const BASE_DIR := "res://data/vehicle_bases"
const PART_DIRS := ["res://data/parts/wheels", "res://data/parts/power_units"]
const SURFACE_DIR := "res://data/surfaces"
const ENVIRONMENT_PATH := "res://data/environments/lab.json"

var ruleset: Dictionary = {}
var ruleset_hash := ""
var vehicle_bases: Dictionary = {}
var parts: Dictionary = {}
var surfaces: Dictionary = {}
var environment: Dictionary = {}
var environment_hash := ""
var errors: Array[String] = []
var ready_ok := false


func _ready() -> void:
	reload_all()


func reload_all() -> bool:
	errors.clear()
	vehicle_bases.clear()
	parts.clear()
	surfaces.clear()
	ruleset = _read_json(RULESET_PATH)
	environment = _read_json(ENVIRONMENT_PATH)
	_add_errors(RULESET_PATH, Codec.validate_ruleset(ruleset))
	_add_errors(ENVIRONMENT_PATH, Codec.validate_environment(environment))
	_load_directory(BASE_DIR, vehicle_bases, Callable(Codec, "validate_base"))
	for directory in PART_DIRS:
		_load_directory(directory, parts, Callable(Codec, "validate_part"))
	_load_directory(SURFACE_DIR, surfaces, Callable(Codec, "validate_surface"))
	_validate_references()
	ruleset_hash = Codec.canonical_hash(ruleset) if errors.is_empty() else ""
	environment_hash = Codec.canonical_hash(environment) if errors.is_empty() else ""
	ready_ok = errors.is_empty()
	configuration_loaded.emit(ready_ok)
	return ready_ok


func calculate_build(selection: Dictionary) -> Dictionary:
	if not ready_ok or not selection is Dictionary:
		return {}
	if selection.keys().size() != 2 or not selection.has("base_id") or not selection.has("parts"):
		return {}
	var base_id: Variant = selection.base_id
	var selected_parts: Variant = selection.parts
	if not base_id is String or not selected_parts is Dictionary or selected_parts.keys().size() != 2:
		return {}
	if base_id not in ruleset.allowed_vehicle_bases:
		return {}
	var resolved_parts: Array[Dictionary] = []
	for slot in ["wheels", "power_unit"]:
		var part_id: Variant = selected_parts.get(slot)
		if not part_id is String or part_id not in ruleset.allowed_parts[slot]:
			return {}
		var definition: Dictionary = parts.get(part_id, {})
		if definition.get("slot") != slot:
			return {}
		resolved_parts.append(definition)
	var base: Dictionary = vehicle_bases.get(base_id, {})
	if base.is_empty():
		return {}
	var stats: Dictionary = base.base_stats.duplicate(true)
	for definition in resolved_parts:
		for stat in Codec.STAT_KEYS:
			stats[stat] = float(stats[stat]) + float(definition.stat_modifiers[stat])
	for stat in Codec.STAT_KEYS:
		var bounds: Dictionary = ruleset.stat_limits[stat]
		stats[stat] = clampf(float(stats[stat]), float(bounds.min), float(bounds.max))
	var canonical_selection := {
		"base_id": String(base_id),
		"parts": {
			"wheels": String(selected_parts.wheels),
			"power_unit": String(selected_parts.power_unit),
		},
		"ruleset_id": String(ruleset.id),
		"ruleset_version": String(ruleset.version),
		"ruleset_hash": ruleset_hash,
	}
	return {
		"selection": canonical_selection,
		"stats": stats,
		"build_hash": Codec.canonical_hash(canonical_selection),
	}


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		errors.append("%s: missing file" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		errors.append("%s: expected JSON dictionary" % path)
		return {}
	return parsed


func _load_directory(path: String, target: Dictionary, validator: Callable) -> void:
	var filenames := DirAccess.get_files_at(path)
	filenames.sort()
	for filename in filenames:
		if not filename.ends_with(".json"):
			continue
		var full_path := path.path_join(filename)
		var definition := _read_json(full_path)
		_add_errors(full_path, validator.call(definition))
		var id: Variant = definition.get("id")
		if id is String:
			if target.has(id):
				errors.append("%s: duplicate id %s" % [full_path, id])
			else:
				target[id] = definition


func _validate_references() -> void:
	if not errors.is_empty():
		return
	for base_id in ruleset.allowed_vehicle_bases:
		if not vehicle_bases.has(base_id):
			errors.append("ruleset references missing base %s" % base_id)
	for slot in ["wheels", "power_unit"]:
		for part_id in ruleset.allowed_parts[slot]:
			if not parts.has(part_id) or parts[part_id].slot != slot:
				errors.append("ruleset references invalid %s part %s" % [slot, part_id])
	if not surfaces.has("asphalt"):
		errors.append("asphalt surface is required as safe fallback")


func _add_errors(path: String, new_errors: Array[String]) -> void:
	for message in new_errors:
		errors.append("%s: %s" % [path, message])
