extends Control

const BACKGROUND = preload("res://assets/training_mole/PNG/MOLE_BACKGROUND.png")
const NORMAL = preload("res://assets/training_mole/PNG/MOLE_NORMAL.png")
const APPEAR = preload("res://assets/training_mole/PNG/MOLE_APPEAR.png")
const HIDE = preload("res://assets/training_mole/PNG/MOLE_HIDE.png")
const HIT = preload("res://assets/training_mole/PNG/MOLE_HIT.png")

var game: RefCounted
var flash_slot: int = -1
var flash_remaining: float = 0.0


func slot_position(index: int) -> Vector2:
	return Vector2(60 + (index % 5) * 200, 8 + floori(index / 5.0) * 150)


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var zoom: float = minf(size.x / 1000.0, size.y / 300.0)
	var origin: Vector2 = (size - Vector2(1000, 300) * zoom) / 2.0
	draw_set_transform(origin, 0.0, Vector2(zoom, zoom))
	# Crop the borrowed background above its original baked-in Qt HUD.
	draw_texture_rect_region(BACKGROUND, Rect2(0, 0, 1000, 300), Rect2(20, 200, 760, 228))
	for index in range(9):
		draw_texture_rect_region(HIDE, Rect2(slot_position(index) + Vector2(0, 101), Vector2(100, 21)), Rect2(0, 128, 126, 26))
	if flash_remaining > 0.0 and flash_slot >= 0:
		draw_texture_rect(HIT, Rect2(slot_position(flash_slot), Vector2(100, 122)), false)
	if game != null and not game.target.is_empty():
		var position: Vector2 = slot_position(game.slot)
		if game.age < game.APPEAR_SECONDS:
			var frame: int = 0 if game.age < game.APPEAR_SECONDS / 2.0 else 1
			draw_texture_rect_region(APPEAR, Rect2(position, Vector2(100, 122)), Rect2(frame * 126, 0, 126, 154))
		else:
			draw_texture_rect(NORMAL, Rect2(position, Vector2(100, 122)), false)
			var font: Font = ThemeDB.fallback_font
			var letter: String = game.target
			var width: float = font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 29).x
			draw_string(font, position + Vector2(71 - width / 2.0, 34), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 29, Color.BLACK)
			var seconds: String = str(ceili(game.APPEAR_SECONDS + game.TARGET_SECONDS - game.age))
			draw_string(font, position + Vector2(88, 34), seconds, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.DARK_RED)
	if game != null and game.mode != "running":
		var overlay: String = "点击开始训练"
		if game.mode == "paused":
			overlay = "已暂停，点击继续"
		elif game.mode == "finished":
			overlay = "本局结束"
		draw_rect(Rect2(250, 110, 500, 70), Color(0, 0, 0, 0.7))
		draw_string(ThemeDB.fallback_font, Vector2(250, 155), overlay, HORIZONTAL_ALIGNMENT_CENTER, 500, 30, Color.WHITE)
