extends CanvasLayer

const FeelTuning = preload("res://scripts/vehicle/feel_tuning.gd")

@onready var _overlay: Control = $Overlay
@onready var _sliders: VBoxContainer = $Overlay/Panel/Margin/Rows/Sliders
@onready var _status: Label = $Overlay/Panel/Margin/Rows/Status
@onready var _reset: Button = $Overlay/Panel/Margin/Rows/Buttons/Reset
@onready var _close: Button = $Overlay/Panel/Margin/Rows/Buttons/Close

var _kart: Node
var _controls: Dictionary = {}
var _open := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_overlay.visible = false
	_kart = get_tree().get_first_node_in_group("local_kart")
	_build_sliders()
	_reset.pressed.connect(_reset_defaults)
	_close.pressed.connect(func() -> void: _set_open(false))


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F1 or event.physical_keycode == KEY_F1:
		_set_open(not _open)
		get_viewport().set_input_as_handled()
	elif _open and event.keycode == KEY_ESCAPE:
		_set_open(false)
		get_viewport().set_input_as_handled()


func _build_sliders() -> void:
	for key in FeelTuning.DEFINITIONS:
		var definition: Dictionary = FeelTuning.DEFINITIONS[key]
		var row := HBoxContainer.new()
		var label := Label.new()
		label.custom_minimum_size.x = 210.0
		label.text = String(definition.label)
		var slider := HSlider.new()
		slider.custom_minimum_size.x = 230.0
		slider.min_value = float(definition.min)
		slider.max_value = float(definition.max)
		slider.step = 0.01
		slider.value = 1.0
		var value_label := Label.new()
		value_label.custom_minimum_size.x = 60.0
		value_label.text = "×1.00"
		slider.value_changed.connect(func(value: float) -> void:
			value_label.text = "×%.2f" % value
			_apply_current()
		)
		row.add_child(label)
		row.add_child(slider)
		row.add_child(value_label)
		_sliders.add_child(row)
		_controls[key] = slider


func _set_open(value: bool) -> void:
	_open = value
	_overlay.visible = value
	get_tree().paused = value
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if value else Input.MOUSE_MODE_CAPTURED
	if value:
		_kart = get_tree().get_first_node_in_group("local_kart")
		_status.text = "LOCAL LAB · JSON и build hash не изменяются"


func _apply_current() -> void:
	if _kart == null:
		return
	var values := {}
	for key in _controls:
		values[key] = float((_controls[key] as HSlider).value)
	var applied: Dictionary = _kart.set_feel_overrides(values)
	_status.text = "Применено runtime: " + JSON.stringify(applied)


func _reset_defaults() -> void:
	for key in _controls:
		(_controls[key] as HSlider).set_value_no_signal(1.0)
		var row := (_controls[key] as HSlider).get_parent()
		(row.get_child(2) as Label).text = "×1.00"
	if _kart != null:
		_kart.reset_feel_overrides()
	_status.text = "Сброшено к canonical ×1.00"


func _exit_tree() -> void:
	if get_tree() != null:
		get_tree().paused = false
