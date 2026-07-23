extends Control

var throttle := 0.0
var sweet := 0.62
var sigma := 0.12
var quality := 0.0
var warning := false

const SEGMENTS := 48
const COLD := Color(0.62, 0.12, 0.18, 1.0)
const HOT := Color(0.18, 0.82, 0.42, 1.0)


func set_guidance(value: float, target: float, half_width: float, current_quality: float, is_warning: bool) -> void:
	throttle = clampf(value, 0.0, 1.0)
	sweet = clampf(target, 0.0, 1.0)
	sigma = maxf(half_width, 0.025)
	quality = clampf(current_quality, 0.0, 1.0)
	warning = is_warning
	queue_redraw()


func _draw() -> void:
	var bar := Rect2(Vector2.ZERO, size)
	draw_rect(bar, Color("101923"), true)
	var segment_width := size.x / float(SEGMENTS)
	for index in SEGMENTS:
		var sample := (float(index) + 0.5) / float(SEGMENTS)
		var distance := sample - sweet
		var bell := exp(-(distance * distance) / (2.0 * sigma * sigma))
		var color := COLD.lerp(HOT, bell)
		color = color.darkened((1.0 - quality) * 0.18)
		draw_rect(
			Rect2(Vector2(float(index) * segment_width, 2.0), Vector2(segment_width + 0.5, size.y - 4.0)),
			color,
			true
		)
	var sweet_x := sweet * size.x
	draw_line(Vector2(sweet_x, 0.0), Vector2(sweet_x, size.y), Color(1, 1, 1, 0.65), 1.0)
	var marker_color := Color("ff4d6d") if warning else Color.WHITE
	var marker_x := clampf(size.x * throttle, 2.0, maxf(2.0, size.x - 2.0))
	draw_rect(Rect2(Vector2(marker_x - 2.0, 0.0), Vector2(4.0, size.y)), marker_color, true)
	draw_rect(bar, Color("6f8498"), false, 1.0)
