extends MarginContainer

@export var kart_path: NodePath
@export var recorder_path: NodePath

@onready var _state_label: Label = $Panel/Margin/Rows/State
@onready var _page_header: Label = $Panel/Margin/Rows/PageHeader
@onready var _hint_label: Label = $Panel/Margin/Rows/Hint
@onready var _telemetry_label: Label = $Panel/Margin/Rows/Telemetry
@onready var _rank_label: Label = $"../BottomFeedback/Panel/Margin/Rows/Rank"
@onready var _flow_label: Label = $Panel/Margin/Rows/Flow
@onready var _warning_label: Label = $Panel/Margin/Rows/Warning
@onready var _throttle_text: Label = $"../BottomFeedback/Panel/Margin/Rows/ThrottleText"
@onready var _throttle_meter: Control = $"../BottomFeedback/Panel/Margin/Rows/ThrottleMeter"
@onready var _bottom_feedback: Control = $"../BottomFeedback"
@onready var _weight_transfer_label: Label = $Panel/Margin/Rows/WeightTransfer
@onready var _recording_label: Label = $Panel/Margin/Rows/Recording
@onready var _camera_mode_label: Label = $Panel/Margin/Rows/CameraMode
@onready var _feel_summary_label: Label = $Panel/Margin/Rows/FeelSummary
@onready var _replay_label: Label = $Panel/Margin/Rows/Replay
@onready var _input_frame_label: Label = $Panel/Margin/Rows/InputFrame
# Split-out HUD widgets. The old single-panel Telemetry stays alive as the
# DATA overlay (Tab); these three carry the always-visible DRIVE strip.
@onready var _speed_gauge: Control = $"../SpeedGauge"
@onready var _speed_big: Label = $"../SpeedGauge/Panel/Margin/Rows/SpeedBig"
@onready var _speed_unit: Label = $"../SpeedGauge/Panel/Margin/Rows/SpeedUnit"
@onready var _gear_mode: Label = $"../SpeedGauge/Panel/Margin/Rows/GearMode"
@onready var _style_card: Control = $"../StyleCard"
@onready var _rank_big: Label = $"../StyleCard/Panel/Margin/Rows/RankBig"
@onready var _flow_score_line: Label = $"../StyleCard/Panel/Margin/Rows/FlowScore"
@onready var _boost_line: Label = $"../StyleCard/Panel/Margin/Rows/BoostLine"
@onready var _tiny_hint: Label = $"../StyleCard/Panel/Margin/Rows/TinyHint"
@onready var _warnings_panel: Control = $"../WarningsPanel"
@onready var _compact_state: Label = $"../WarningsPanel/Panel/Margin/Rows/CompactState"
@onready var _compact_hint: Label = $"../WarningsPanel/Panel/Margin/Rows/CompactHint"
@onready var _compact_warning: Label = $"../WarningsPanel/Panel/Margin/Rows/CompactWarning"

var _recorder: Node
var _last_rank := ""
var _page := 0
var _guidance_active := false
var _hud_visible := true
var _replay_mode := "idle"
var _replay_frame := 0

func _ready() -> void:
	_apply_page_visibility()
	var kart := get_node_or_null(kart_path) if not kart_path.is_empty() else null
	if kart == null:
		kart = get_tree().get_first_node_in_group("local_kart")
	if kart == null:
		_state_label.text = "TELEMETRY UNAVAILABLE"
		return
	_recorder = get_node_or_null(recorder_path) if not recorder_path.is_empty() else null
	if _recorder == null:
		_recorder = get_tree().get_first_node_in_group("physics_telemetry_recorder")
	kart.telemetry_updated.connect(_on_telemetry_updated)
	if _recorder != null:
		_recorder.recording_status_changed.connect(_on_recording_status_changed)
		_on_recording_status_changed(
			_recorder.active,
			_recorder.display_path,
			_recorder.status_message
		)
	_on_telemetry_updated(kart.get_telemetry())


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_H:
		set_hud_visible(not _hud_visible)
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_TAB and _hud_visible:
		show_page((_page + 1) % 2)
		get_viewport().set_input_as_handled()


func show_page(page_index: int) -> void:
	_page = clampi(page_index, 0, 1)
	_apply_page_visibility()


func get_page_name() -> String:
	return "DRIVE" if _page == 0 else "DATA"


func set_hud_visible(value: bool) -> void:
	_hud_visible = value
	(get_parent() as CanvasLayer).visible = value


func is_hud_visible() -> bool:
	return _hud_visible


func _apply_page_visibility() -> void:
	# R2.4 rework: three small corner panels (SpeedGauge, StyleCard,
	# WarningsPanel) are always visible; the wide old "Telemetry" container
	# now serves as the DATA overlay and appears only when Tab requests it.
	var replay_badge := ""
	if _replay_mode == "recording":
		replay_badge = "  ·  ● REC %d" % _replay_frame
	elif _replay_mode == "playback":
		replay_badge = "  ·  ▶ PLAY %d" % _replay_frame
	_page_header.text = "DATA%s  ·  Tab — скрыть" % replay_badge
	_speed_gauge.visible = true
	_style_card.visible = true
	_warnings_panel.visible = true
	self.visible = _page == 1
	_bottom_feedback.visible = _guidance_active
	_throttle_text.visible = _guidance_active
	_throttle_meter.visible = _guidance_active


func _on_telemetry_updated(snapshot: Dictionary) -> void:
	var state := String(snapshot.handling_state)
	var presentation := _state_presentation(state)
	_state_label.text = presentation.title
	_state_label.add_theme_color_override("font_color", presentation.color)
	_hint_label.text = presentation.hint
	var surface_id := String(snapshot.surface_id)
	var surface_presentation := _surface_presentation(surface_id)
	if surface_id != "asphalt":
		_state_label.text += " · " + String(surface_presentation.title)
		if state == "GRIP":
			_hint_label.text = String(surface_presentation.hint)
	_telemetry_label.text = (
		"%5.1f km/h  body %4.1f°  rear slip %4.1f°  saturation %.0f%%  wheelspin %.0f%%\n"
		+ "inside-rear %.0f%%  yaw %+.2f  surface: %s  grip ×%.2f  drag ×%.2f\n"
		+ "%s / %s  %.0f°C  wet %.0f%%  slope %.1f°  air %.2fs\n"
		+ "%s %s · %.0f rpm\n"
		+ "clutch %.0f%% · heat %.0f%% · stress %.0f%%\n"
		+ "e-brake %.1f · HB %.0f%% · hit %.1f"
	) % [
		float(snapshot.speed_kph),
		float(snapshot.body_angle_degrees),
		float(snapshot.rear_slip_degrees),
		float(snapshot.rear_saturation) * 100.0,
		float(snapshot.drive_slip) * 100.0,
		float(snapshot.inside_rear_load) * 100.0,
		float(snapshot.yaw_rate),
		String(snapshot.surface_id),
		float(snapshot.surface_grip_multiplier),
		float(snapshot.surface_drag_multiplier),
		String(snapshot.weather_id).to_upper(),
		String(snapshot.time_id).to_upper(),
		float(snapshot.temperature_c),
		float(snapshot.wetness) * 100.0,
		float(snapshot.slope_degrees),
		float(snapshot.air_time),
		_mode_text(String(snapshot.transmission_mode)),
		_gear_text(int(snapshot.gear)),
		float(snapshot.engine_rpm),
		float(snapshot.clutch_engagement) * 100.0,
		float(snapshot.clutch_temperature) * 100.0,
		float(snapshot.drivetrain_stress) * 100.0,
		float(snapshot.engine_braking_acceleration),
		float(snapshot.handbrake_force) * 100.0,
		float(snapshot.collision_impact),
	]
	var rank := String(snapshot.flow_rank)
	_rank_label.text = "STYLE RANK  %s     %.0f / 100" % [rank, float(snapshot.flow_style_meter)]
	_rank_label.add_theme_color_override("font_color", _rank_color(rank))
	if not _last_rank.is_empty() and rank != _last_rank:
		_rank_label.scale = Vector2(1.18, 1.18)
		var rank_tween := create_tween()
		rank_tween.tween_property(_rank_label, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_last_rank = rank
	# Compact drive strip: big speed on top, then boost, then transmission line.
	# RPM is only useful in MANUAL mode — otherwise it's dev noise.
	var mode_text := _mode_text(String(snapshot.transmission_mode))
	var transmission_line := "%s %s" % [mode_text, _gear_text(int(snapshot.gear))]
	if mode_text != "AUTO":
		transmission_line += " · %.0f rpm" % float(snapshot.engine_rpm)
	_flow_label.text = (
		"%3.0f km/h        FLOW %06d  x%.2f\n"
		+ "BOOST %3.0f / 100%s\n"
		+ "%s"
	) % [
		float(snapshot.speed_kph),
		int(roundf(float(snapshot.flow_score))),
		float(snapshot.flow_combo),
		float(snapshot.boost_charge),
		"  ● ACTIVE" if bool(snapshot.boost_active) else "",
		transmission_line,
	]
	# --- New split panels (R2.4) ---
	_speed_big.text = "%d" % int(roundf(float(snapshot.speed_kph)))
	_gear_mode.text = _format_gear_line(String(snapshot.transmission_mode), int(snapshot.gear), float(snapshot.engine_rpm))
	_rank_big.text = rank
	_rank_big.add_theme_color_override("font_color", _rank_color(rank))
	_flow_score_line.text = "FLOW %06d  x%.2f" % [
		int(roundf(float(snapshot.flow_score))),
		float(snapshot.flow_combo),
	]
	_boost_line.text = "BOOST %d / 100%s" % [
		int(roundf(float(snapshot.boost_charge))),
		"  ●" if bool(snapshot.boost_active) else "",
	]
	_compact_state.text = presentation.title
	_compact_state.add_theme_color_override("font_color", presentation.color)
	_compact_hint.text = presentation.hint if surface_id == "asphalt" or state != "GRIP" else String(surface_presentation.hint)
	_flow_label.add_theme_color_override("font_color", _rank_color(rank))
	var throttle := maxf(float(snapshot.input_throttle), 0.0)
	_guidance_active = bool(snapshot.guidance_active)
	if _guidance_active:
		var target := float(snapshot.guidance_target_throttle)
		var width := float(snapshot.guidance_green_half_width)
		_throttle_meter.set_guidance(
			throttle,
			target,
			width,
			float(snapshot.guidance_quality),
			String(snapshot.guidance_phase) == "DANGER"
		)
		_throttle_text.text = "%s · газ %.0f%% · цель %.0f–%.0f%% · общая готовность %.0f%%\n%s" % [
			String(snapshot.guidance_phase),
			throttle * 100.0,
			maxf(0.0, target - width) * 100.0,
			minf(1.0, target + width) * 100.0,
			float(snapshot.guidance_quality) * 100.0,
			String(snapshot.guidance_reason),
		]
	var camera := get_tree().get_first_node_in_group("local_camera")
	_camera_mode_label.text = "КАМЕРА  %s  ·  C — сменить" % (camera.get_mode_name() if camera != null else "—")
	var feel: Dictionary = snapshot.get("feel_overrides", {})
	_replay_mode = String(snapshot.get("replay_mode", "idle"))
	_replay_frame = int(snapshot.get("replay_frame", 0))
	_replay_label.text = String(snapshot.get("replay_status", "F5 запись · F6 последний · F7 demo"))
	_replay_label.add_theme_color_override(
		"font_color",
		Color("ff657a") if _replay_mode == "recording" else Color("6ed6ff")
	)
	_input_frame_label.text = "INPUT %s · seq %d · tick %d · rejected %d" % [
		String(snapshot.input_source).to_upper(),
		int(snapshot.input_sequence),
		int(snapshot.input_client_tick),
		int(snapshot.input_rejection_count),
	]
	if not String(snapshot.input_last_error).is_empty():
		_input_frame_label.text += "\n" + String(snapshot.input_last_error)
	_feel_summary_label.text = (
		"FEEL  steer ×%.2f · grip ×%.2f · rear ×%.2f\n"
		+ "rotation ×%.2f · stability ×%.2f · transfer ×%.2f · F1 — настроить"
	) % [
		float(feel.get("steering", 1.0)), float(feel.get("grip", 1.0)),
		float(feel.get("rear_breakaway", 1.0)), float(feel.get("rotation", 1.0)),
		float(feel.get("slide_stability", 1.0)), float(feel.get("weight_transfer", 1.0)),
	]
	_apply_page_visibility()
	var transfer_level := float(snapshot.weight_transfer_level)
	var handbrake_level := float(snapshot.get("handbrake_force", 0.0))
	if transfer_level > 0.01:
		_weight_transfer_label.text = "SPACE (тап): импульс переноса веса %.0f%% — вход в дрифт" % (transfer_level * 100.0)
		_weight_transfer_label.add_theme_color_override("font_color", Color("7dd3fc"))
	elif handbrake_level > 0.05:
		_weight_transfer_label.text = "SPACE (hold): ручник %.0f%%" % (handbrake_level * 100.0)
		_weight_transfer_label.add_theme_color_override("font_color", Color("ffd166"))
	else:
		_weight_transfer_label.text = "SPACE: тап — вход в дрифт, hold — ручник · F4 — MANUAL/AUTO"
		_weight_transfer_label.add_theme_color_override("font_color", Color("9fb3c8"))
	var warning := _select_warning(snapshot)
	_warning_label.text = warning.text
	_warning_label.add_theme_color_override("font_color", warning.color)
	_compact_warning.text = warning.text
	_compact_warning.add_theme_color_override("font_color", warning.color)


func _on_recording_status_changed(is_active: bool, path: String, message: String) -> void:
	if is_active:
		_recording_label.text = "● REC  %s  (10 Hz, max 4 MiB)" % path
		_recording_label.add_theme_color_override("font_color", Color("ff657a"))
	else:
		_recording_label.text = "○ telemetry: %s" % message
		_recording_label.add_theme_color_override("font_color", Color("8fa3b8"))


func _gear_text(gear: int) -> String:
	if gear < 0:
		return "R"
	if gear == 0:
		return "N"
	return "G%d" % gear


func _mode_text(mode: String) -> String:
	return mode_display_text(mode)


static func mode_display_text(mode: String) -> String:
	# The retired MANUAL_RAW state degrades to AUTO in display so any legacy
	# telemetry never surprises the player with a removed mode name.
	match mode:
		"MANUAL_ASSIST":
			return "MANUAL"
		_:
			return "AUTO"


static func should_show_guidance(handling_state: String, guidance_active: bool) -> bool:
	# Guidance overlay must never appear in ordinary grip driving; only physical
	# rotation/slide/danger states justify covering the bottom of the screen.
	if not guidance_active:
		return false
	return handling_state in ["ROTATION", "CONTROLLED_SLIDE", "OVERROTATION"]


static func format_gear_line(mode: String, gear: int, engine_rpm: float) -> String:
	# Compact "AUTO G3" / "MANUAL G3 · 8420 rpm" for the split speed panel. In
	# AUTO the RPM is developer noise; MANUAL players care about it for shift
	# timing so we expose the rounded value.
	var mode_label := mode_display_text(mode)
	var gear_label := "R" if gear < 0 else ("N" if gear == 0 else "G%d" % gear)
	if mode_label == "AUTO":
		return "%s %s" % [mode_label, gear_label]
	return "%s %s · %d rpm" % [mode_label, gear_label, int(roundf(engine_rpm))]


func _select_warning(snapshot: Dictionary) -> Dictionary:
	# Priority-ordered banner selection. Matches the order previously coded
	# inline; extracting it makes both the DATA overlay and the compact top-
	# left card write the same text without divergence.
	if bool(snapshot.get("money_shift", false)):
		return {
			"text": "⚠ MONEY SHIFT — удар по задней оси, stress %.0f%%" % (float(snapshot.get("drivetrain_stress", 0.0)) * 100.0),
			"color": Color("ff3b4f"),
		}
	if bool(snapshot.get("shift_rejected", false)):
		return {
			"text": "⚠ ПЕРЕКЛЮЧЕНИЕ ОТКЛОНЕНО: %s" % String(snapshot.get("shift_rejected_reason", "")),
			"color": Color("ff9f43"),
		}
	if bool(snapshot.get("engine_stalled", false)):
		return {
			"text": "⚠ ДВИГАТЕЛЬ ЗАГЛОХ — тапни Q в N и добавь газ",
			"color": Color("ff657a"),
		}
	if bool(snapshot.get("handbrake_holding", false)):
		return {
			"text": "РУЧНИК УДЕРЖИВАЕТ КАРТ НА СКЛОНЕ",
			"color": Color("7dd3fc"),
		}
	if bool(snapshot.get("burnout_overheated", false)):
		return {
			"text": "⚠ BURNOUT ПЕРЕДЕРЖАН — отпусти S, стартовый зацеп ослаблен",
			"color": Color("ff5f56"),
		}
	if bool(snapshot.get("burnout_ready", false)):
		return {
			"text": "BURNOUT READY %.0f%% — отпусти S, газ держи" % (float(snapshot.get("burnout_heat", 0.0)) * 100.0),
			"color": Color("54e68b"),
		}
	if bool(snapshot.get("burnout_active", false)):
		return {
			"text": "BURNOUT %.0f%% — W+S, дождись зелёного окна" % (float(snapshot.get("burnout_heat", 0.0)) * 100.0),
			"color": Color("ffd166"),
		}
	if float(snapshot.get("burnout_launch_timer", 0.0)) > 0.0 and float(snapshot.get("burnout_launch_strength", 0.0)) > 0.0:
		return {
			"text": "PERFECT LAUNCH ×%.2f" % float(snapshot.get("burnout_launch_strength", 0.0)),
			"color": Color("54e68b"),
		}
	if float(snapshot.get("collision_impact", 0.0)) > 1.5:
		return {
			"text": "⚠ УДАР %.1f m/s — стабилизируй траекторию" % float(snapshot.get("collision_impact", 0.0)),
			"color": Color("ff8a5b"),
		}
	if bool(snapshot.get("over_throttle_warning", false)):
		return {
			"text": "⚠ ПЕРЕДЕРЖАНИЕ ГАЗА — отпусти газ, иначе сорвёт в разворот",
			"color": Color("ff5f56"),
		}
	if float(snapshot.get("flow_bonus_awarded", 0.0)) > 0.0:
		return {
			"text": "+%.0f BOOST за чистый выход из дрифта" % float(snapshot.get("flow_bonus_awarded", 0.0)),
			"color": Color("54e68b"),
		}
	return {
		"text": "Q/E — передачи · F — boost · SPACE — дрифт · Tab — DATA",
		"color": Color("9fb3c8"),
	}


func _format_gear_line(mode: String, gear: int, engine_rpm: float) -> String:
	return format_gear_line(mode, gear, engine_rpm)


func _state_presentation(state: String) -> Dictionary:
	match state:
		"AIRBORNE":
			return {
				"title": "В ВОЗДУХЕ · AIRBORNE",
				"hint": "Сохраняй направление — шины и двигатель вернутся после контакта.",
				"color": Color("c79cff"),
			}
		"LANDING_RECOVERY":
			return {
				"title": "ПРИЗЕМЛЕНИЕ · RECOVERY",
				"hint": "Сцепление восстанавливается — не делай резкого перекладывания.",
				"color": Color("85e0ff"),
			}
		"ROTATION":
			return {
				"title": "ВРАЩЕНИЕ · ROTATION",
				"hint": "Задняя ось разгружается — дозируй газ или готовь контрруль.",
				"color": Color("ffd166"),
			}
		"CONTROLLED_SLIDE":
			return {
				"title": "КОНТРОЛИРУЕМЫЙ ДРИФТ",
				"hint": "Удерживай стабильный угол газом и контррулём.",
				"color": Color("54e68b"),
			}
		"OVERROTATION":
			return {
				"title": "СЛИШКОМ БОЛЬШОЙ УГОЛ · OVERROTATION",
				"hint": "Контрруль и меньше газа — карт близок к развороту.",
				"color": Color("ff7a59"),
			}
		"SPIN_RECOVERY":
			return {
				"title": "ВОССТАНОВЛЕНИЕ ПОСЛЕ РАЗВОРОТА",
				"hint": "Выпрями руль, стабилизируй карт и снова набери скорость.",
				"color": Color("ff4d6d"),
			}
		_:
			return {
				"title": "СЦЕПЛЕНИЕ · GRIP",
				"hint": "Стабильное сцепление — строй траекторию и сохраняй скорость.",
				"color": Color("5cc8ff"),
			}


func _surface_presentation(surface_id: String) -> Dictionary:
	match surface_id:
		"gravel":
			return {"title": "GRAVEL", "hint": "Рыхлое покрытие — тормози раньше и плавнее работай рулём."}
		"sand":
			return {"title": "SAND", "hint": "Песок: ведущие колёса буксуют, скорость гасится, резкий газ съедает боковое сцепление."}
		"snow":
			return {"title": "SNOW", "hint": "Снег: сильная буксовка и длинное торможение — сохраняй мягкие управляющие действия."}
		"ice":
			return {"title": "ICE", "hint": "Лёд почти не меняет инерцию: заранее сбрасывай скорость и не жди мгновенного поворота."}
		"shallow_water":
			return {"title": "WATER", "hint": "Вода: карт продолжает движение по инерции, руль и тормоз резко слабее, сопротивление растёт."}
		"mud":
			return {"title": "MUD", "hint": "Грязь сильно гасит скорость и ухудшает торможение и стабилизацию."}
		_:
			return {"title": "ASPHALT", "hint": "Асфальт даёт базовые сцепление и торможение."}


func _rank_color(rank: String) -> Color:
	match rank:
		"SSS":
			return Color("ff4fd8")
		"SS":
			return Color("ff5f79")
		"S":
			return Color("ff9f43")
		"A":
			return Color("ffe66d")
		"B":
			return Color("64e572")
		"C":
			return Color("5cc8ff")
		_:
			return Color("a9b5c2")
