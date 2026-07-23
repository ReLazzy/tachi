extends Node3D

# Procedural placeholders. They deliberately consume telemetry only and can be
# replaced by licensed samples without touching authoritative simulation.

const MIX_RATE := 22050.0
const MAX_PUSH_FRAMES := 1024

@onready var _kart: Node = get_parent()

var engine_pitch_hz := 30.0
var engine_level := 0.0
var tire_level := 0.0
var shift_trigger_count := 0
var impact_trigger_count := 0
var money_shift_trigger_count := 0

var _engine_player: AudioStreamPlayer3D
var _tire_player: AudioStreamPlayer3D
var _effects_player: AudioStreamPlayer3D
var _engine_phase := 0.0
var _tire_phase := 0.0
var _effect_phase := 0.0
var _shift_envelope := 0.0
var _impact_envelope := 0.0
var _last_gear := 1
var _last_impact := 0.0
var _last_money_shift := false


func _ready() -> void:
	_engine_player = _make_player("EngineLoop", 4.0)
	_tire_player = _make_player("TireLoop", 3.0)
	_effects_player = _make_player("ShiftAndImpact", 5.0)
	_consume_telemetry(_kart.get_telemetry())


func _process(_delta: float) -> void:
	if not _kart.initialized:
		return
	_consume_telemetry(_kart.get_telemetry())
	if DisplayServer.get_name() == "headless":
		return
	_fill_engine()
	_fill_tire()
	_fill_effects()


func _exit_tree() -> void:
	for player in [_engine_player, _tire_player, _effects_player]:
		if player != null:
			player.stop()
			player.stream = null


func _consume_telemetry(snapshot: Dictionary) -> void:
	var rpm := clampf(float(snapshot.get("engine_rpm", 1600.0)), 500.0, 16000.0)
	var throttle := clampf(float(snapshot.get("input_throttle", 0.0)), 0.0, 1.0)
	engine_pitch_hz = clampf(rpm / 60.0, 24.0, 280.0)
	engine_level = 0.0 if bool(snapshot.get("engine_stalled", false)) else lerpf(0.035, 0.13, throttle)
	tire_level = clampf(
		absf(float(snapshot.get("rear_slip_degrees", 0.0))) / 28.0
		+ float(snapshot.get("drive_slip", 0.0)) * 0.8
		+ float(snapshot.get("rear_saturation", 0.0)) * 0.3,
		0.0,
		1.0
	)
	var gear := int(snapshot.get("gear", 1))
	if gear != _last_gear:
		_last_gear = gear
		_shift_envelope = 0.12
		shift_trigger_count += 1
	var impact := maxf(float(snapshot.get("collision_impact", 0.0)), 0.0)
	if impact > maxf(_last_impact + 0.5, 1.5):
		_impact_envelope = clampf(impact / 12.0, 0.08, 0.35)
		impact_trigger_count += 1
	_last_impact = impact
	var money_shift := bool(snapshot.get("money_shift", false))
	if money_shift and not _last_money_shift:
		_impact_envelope = maxf(_impact_envelope, 0.32)
		money_shift_trigger_count += 1
	_last_money_shift = money_shift


func _make_player(node_name: String, max_distance: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = node_name
	player.max_distance = max_distance * 20.0
	player.unit_size = max_distance
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = MIX_RATE
	generator.buffer_length = 0.15
	player.stream = generator
	add_child(player)
	if DisplayServer.get_name() != "headless":
		player.play()
	return player


func _fill_engine() -> void:
	var playback := _engine_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	for _index in mini(playback.get_frames_available(), MAX_PUSH_FRAMES):
		_engine_phase = fmod(_engine_phase + TAU * engine_pitch_hz / MIX_RATE, TAU)
		var sample := (sin(_engine_phase) + sin(_engine_phase * 2.0) * 0.28 + sin(_engine_phase * 0.5) * 0.18) * engine_level
		playback.push_frame(Vector2(sample, sample))


func _fill_tire() -> void:
	var playback := _tire_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	for _index in mini(playback.get_frames_available(), MAX_PUSH_FRAMES):
		_tire_phase = fmod(_tire_phase + 0.173, TAU)
		var noise := sin(_tire_phase * 17.0) * sin(_tire_phase * 7.3) * sin(_tire_phase * 2.1)
		var sample := noise * tire_level * 0.11
		playback.push_frame(Vector2(sample, sample))


func _fill_effects() -> void:
	var playback := _effects_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return
	for _index in mini(playback.get_frames_available(), MAX_PUSH_FRAMES):
		_effect_phase = fmod(_effect_phase + TAU * 92.0 / MIX_RATE, TAU)
		var shift_sample := sin(_effect_phase * 1.7) * clampf(_shift_envelope / 0.12, 0.0, 1.0) * 0.18
		var impact_noise := sin(_effect_phase * 13.1) * sin(_effect_phase * 3.7)
		var impact_sample := impact_noise * clampf(_impact_envelope / 0.35, 0.0, 1.0) * 0.28
		var sample := shift_sample + impact_sample
		playback.push_frame(Vector2(sample, sample))
		_shift_envelope = maxf(_shift_envelope - 1.0 / MIX_RATE, 0.0)
		_impact_envelope = maxf(_impact_envelope - 1.0 / MIX_RATE, 0.0)
