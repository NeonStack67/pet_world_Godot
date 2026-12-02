extends SceneTree

const StateScript = preload("res://scripts/game_state.gd")
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func write_json(path: String, data: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()

func _run() -> void:
	var path: String = "res://.godot/bath_test_%d.json" % OS.get_process_id()
	var state = StateScript.new()
	state.save_path = path
	state.cleanliness = 0
	var expected: Dictionary = state.to_save_data()
	state.bathe_cat()
	check(state.cleanliness == 24, "Bath restores twenty-four cleanliness")
	expected["pet"]["cleanliness"] = 24
	check(state.to_save_data() == expected, "Bath must not consume resources or change other stats")
	var restored = StateScript.new()
	restored.save_path = path
	check(restored.load_game() and restored.cleanliness == 24, "Cleanliness must survive reload")
	restored.free()
	state.cleanliness = 45
	var capped_result: String = state.bathe_cat()
	check(state.cleanliness == 48 and capped_result.contains("清洁度 +3"), "Bath must cap at forty-eight and report actual gain")
	var full_save: String = FileAccess.get_file_as_string(path)
	check(state.bathe_cat().contains("非常干净") and state.cleanliness == 48, "Full cleanliness should explain no effect")
	check(FileAccess.get_file_as_string(path) == full_save, "Full cleanliness should not rewrite save")
	for old_version in range(1, 6):
		var legacy: Dictionary = state.to_save_data()
		legacy["version"] = old_version
		legacy["pet"].erase("cleanliness")
		if old_version < 5:
			legacy.erase("training")
		if old_version < 4:
			legacy["pet"].erase("excitement")
		if old_version < 3:
			legacy["pet"].erase("affection")
		if old_version < 2:
			legacy["pet"].erase("hydration")
		var legacy_text: String = JSON.stringify(legacy)
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(legacy_text)
		file.close()
		check(state.load_game() and state.cleanliness == 48, "Old saves should gain original initial cleanliness")
		check(state.money == 20 and state.inventory["cat_food"] == 5, "Migration must preserve resources")
		check(FileAccess.get_file_as_string(path) == legacy_text, "Migration must not overwrite during load")
		state.cleanliness = 24
		state.bathe_cat()
		check(FileAccess.get_file_as_string(path + ".bak") == legacy_text, "Next action should preserve original backup")
	var valid: Dictionary = state.to_save_data()
	for invalid_value in [-1000000001, 49, 1.5, "24", true, null]:
		var bad: Dictionary = valid.duplicate(true)
		bad["pet"]["cleanliness"] = invalid_value
		write_json(path, bad)
		check(not state.load_game(), "Invalid cleanliness must reject entire save")
		state.cleanliness = 12
		state.bathe_cat()
		check(state.cleanliness == 12 and not state.save_game(), "Bad-save lock must prevent bathing and writing")
	var missing: Dictionary = valid.duplicate(true)
	missing["pet"].erase("cleanliness")
	write_json(path, missing)
	check(not state.load_game(), "Current format must contain cleanliness")
	state.load_blocked = false
	state.cleanliness = 12
	state.save_path = "res://.godot/missing_%d/bath.json" % OS.get_process_id()
	check(state.bathe_cat().contains("保存失败") and state.cleanliness == 36, "Failed save should report the error and retain session action")
	state.free()
	# Actual UI and future overflow: only the action list may scroll.
	var shared = root.get_node("GameState")
	var original_path: String = shared.save_path
	var original_message: String = shared.storage_message
	shared.save_path = path
	write_json(path, valid)
	shared.load_game()
	shared.cleanliness = 12
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.menu_buttons[2].pressed.emit()
	root.size = Vector2i(1280, 720)
	var scroll = main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll")
	var actions = scroll.get_node("Actions")
	var bath_button = actions.get_node("BathButton")
	bath_button.pressed.emit()
	check(shared.cleanliness == 36, "Bath button must call game logic")
	check(main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/Description").text.contains("清洁度：36 / 48"), "Interaction should show new cleanliness")
	main.menu_buttons[1].pressed.emit()
	check(main.get_node("Margin/Layout/StatusPage/Content/Center/Message/Description").text.contains("清洁度：36 / 48"), "Status should show new cleanliness")
	main.menu_buttons[2].pressed.emit()
	shared.load_blocked = true
	main._refresh_data()
	check(bath_button.disabled, "Bad-save lock must disable bathing")
	shared.load_blocked = false
	await process_frame
	await process_frame
	var feedback = main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/Feedback")
	var menu = main.get_node("Margin/Layout/MenuBar")
	check(actions.size.y > scroll.size.y, "Nine actions should scroll inside the action area at 1280x720")
	check(menu.get_global_rect().end.y <= root.size.y, "Bottom navigation must remain inside viewport")
	var feedback_before: Vector2 = feedback.global_position
	var menu_before: Vector2 = menu.global_position
	var last_button: Button
	for index in range(12):
		last_button = Button.new()
		last_button.text = "预留操作 %d" % index
		last_button.custom_minimum_size = Vector2(240, 56)
		actions.add_child(last_button)
	await process_frame
	await process_frame
	await process_frame
	check(actions.size.y > scroll.size.y, "Many future actions must overflow inside the scroll area")
	check(feedback.global_position.is_equal_approx(feedback_before) and menu.global_position.is_equal_approx(menu_before), "Adding actions must not move feedback or navigation")
	scroll.ensure_control_visible(last_button)
	await process_frame
	check(scroll.scroll_vertical > 0, "Future actions must remain reachable by scrolling")
	check(feedback.get_global_rect().end.y <= main.pages[2].get_global_rect().end.y, "Feedback must fit inside page")
	main.free()
	shared.save_path = original_path
	shared.load_game()
	shared.storage_message = original_message
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("Bath/layout tests complete. Failures: %d" % failures)
	quit(0 if failures == 0 else 1)
