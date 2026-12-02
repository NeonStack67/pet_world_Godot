extends Node2D

signal quiet_requested

# A room decoration; never used as an eligibility condition.
func _ready() -> void:
	var button := Button.new()
	button.name = "QuietButton"
	button.position = Vector2(-36, -40)
	button.size = Vector2(72, 100)
	button.flat = true
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.tooltip_text = "安静片刻"
	for style in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color.TRANSPARENT
	focus.set_border_width_all(1)
	focus.border_color = Color(1.0, 0.85, 0.45)
	button.add_theme_stylebox_override("focus", focus)
	button.pressed.connect(func(): quiet_requested.emit())
	add_child(button)
	GameState.changed.connect(queue_redraw)
	queue_redraw()


func _draw() -> void:
	if GameState.is_ascended:
		draw_circle(Vector2.ZERO, 45.0, Color(1.0, 0.8, 0.35, 0.08))
		draw_circle(Vector2.ZERO, 35.0, Color(1.0, 0.8, 0.35, 0.12))
	draw_rect(Rect2(-23, -32, 46, 64), Color(0.13, 0.11, 0.08))
	draw_rect(Rect2(-23, -32, 46, 64), Color(0.55, 0.43, 0.23), false, 2.0)
	var gold := Color(1.0, 0.85, 0.45) if GameState.is_ascended else Color(0.75, 0.63, 0.4)
	draw_rect(Rect2(-3, -23, 6, 46), gold)
	draw_rect(Rect2(-15, -10, 30, 6), gold)
	draw_string(ThemeDB.fallback_font, Vector2(-32, 51), "安静片刻", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, gold)
