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
	var path: String = "res://.godot/cleaning_test_%d.json" % OS.get_process_id()
	var state = StateScript.new()
	state.save_path = path
	state.satiety = 0
	state.inventory["super_food"] = 3
	state.inventory["milk"] = 3
	state.inventory["fish"] = 1
	state.inventory["ball"] = 1
	state.training_tickets = 1
	state.feed_cat_food()
	check(state.poop_count == 1, "Ordinary meal adds one waste")
	state.feed_super_food()
	check(state.poop_count == 3, "Super meal adds two waste")
	var before: Dictionary = state.to_save_data()
	check(state.clean_room().contains("暂时不需要") and state.to_save_data() == before, "Original rules do not allow early cleaning")
	state.feed_milk()
	check(state.poop_count == 4 and state.environment_dirty(), "Milk that increases satiety reaches the dirty threshold")
	before = state.to_save_data()
	for action in ["feed_cat_food", "feed_super_food", "feed_milk", "drink_water", "pet_cat", "play_with_ball", "bathe_cat", "feed_fish"]:
		check(state.call(action).contains("先点击“打扫”"), "Dirty environment should explain blocked care: " + action)
	check(not state.begin_training()["ok"], "Dirty environment blocks training without spending tickets")
	check(state.to_save_data() == before, "Blocked care cannot consume items or alter stats")
	state.buy_item("cat_food")
	check(state.money == 15 and state.inventory["cat_food"] == 5, "Shopping remains available when dirty")
	state.next_work_question()
	state.submit_work_answer(state.work_quiz.idiom.substr(state.work_quiz.missing_index, 1))
	check(state.money == 20, "Work remains available when dirty")
	var reopened = StateScript.new()
	reopened.save_path = path
	check(reopened.load_game() and reopened.poop_count == 4, "Waste and dirty gate persist across restart")
	before = reopened.to_save_data()
	before["environment"]["poop_count"] = 0
	before["environment"]["dirty_since_unix"] = 0
	check(reopened.clean_room().contains("已清零") and reopened.to_save_data() == before, "Cleaning changes only waste and costs nothing")
	check(reopened.load_game() and reopened.poop_count == 0, "Cleaning must persist")
	check(reopened.begin_training()["ok"], "Cleaning unlocks training")
	reopened.finish_training(false)
	reopened.free()
	state.poop_count = 0
	state.satiety = 5
	state.feed_super_food()
	check(state.satiety == 6 and state.poop_count == 2, "Capped super meal still adds two waste like Java")
	state.feed_super_food()
	state.feed_cat_food()
	check(state.poop_count == 2, "Eating at full satiety does not add waste")
	state.hydration = 0
	state.feed_milk()
	check(state.hydration == 1 and state.poop_count == 2, "Hydration-only milk does not add waste")
	state.drink_water()
	check(state.poop_count == 2, "Water does not add waste")
	var valid: Dictionary = state.to_save_data()
	for version in range(1, 7):
		var legacy: Dictionary = valid.duplicate(true)
		legacy["version"] = version
		legacy.erase("environment")
		write_json(path, legacy)
		check(state.load_game() and state.poop_count == 0, "Legacy saves start with a clean environment")
		check(state.money == valid["resources"]["money"] and state.satiety == 6, "Migration preserves existing progress")
	for bad_value in [-1, 1000001, 1.5, "4", true, null]:
		var bad: Dictionary = valid.duplicate(true)
		bad["environment"]["poop_count"] = bad_value
		write_json(path, bad)
		check(not state.load_game(), "Invalid waste must reject whole save")
		check(state.clean_room().contains("存档未能读取"), "Bad-save lock blocks cleaning")
	var missing: Dictionary = valid.duplicate(true)
	missing.erase("environment")
	write_json(path, missing)
	check(not state.load_game(), "Current saves require environment data")
	state.load_blocked = false
	state.poop_count = 4
	state.save_path = "res://.godot/missing_%d/clean.json" % OS.get_process_id()
	check(state.clean_room().contains("保存失败") and state.poop_count == 0, "Save failure is reported and session action retained")
	state.free()
	# Real UI: cleaning unlocks a paused training round without charging twice.
	var shared = root.get_node("GameState")
	var original_path: String = shared.save_path
	var original_message: String = shared.storage_message
	shared.save_path = path
	valid["environment"]["poop_count"] = 0
	valid["training"]["tickets"] = 1
	write_json(path, valid)
	shared.load_game()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var panel = main.get_node("Margin/Layout/TrainingPage/Game")
	panel.set_process(false)
	panel.sound_button.button_pressed = false
	main.menu_buttons[4].pressed.emit()
	panel.start_training()
	main.menu_buttons[2].pressed.emit()
	shared.poop_count = 4
	shared.changed.emit()
	main.menu_buttons[4].pressed.emit()
	panel.toggle_pause()
	check(panel.game.mode == "paused" and panel.feedback.text.contains("打扫"), "Paused round cannot resume while dirty")
	main.menu_buttons[2].pressed.emit()
	var scroll = main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll")
	var button = scroll.get_node("Actions/CleanButton")
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	scroll.ensure_control_visible(button)
	await process_frame
	check(scroll.get_global_rect().encloses(button.get_global_rect()), "Cleaning button must be reachable by scrolling")
	button.pressed.emit()
	check(shared.poop_count == 0, "Clean button calls game logic")
	check(main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/Description").text.contains("排泄物：0 / 4"), "Interaction count refreshes")
	main.menu_buttons[1].pressed.emit()
	check(main.get_node("Margin/Layout/StatusPage/Content/Center/Message/Description").text.contains("排泄物：0 / 4"), "Status count refreshes")
	main.menu_buttons[4].pressed.emit()
	panel.toggle_pause()
	check(panel.game.mode == "running" and shared.training_tickets == 0, "Cleaning unlocks resume without charging again")
	panel.end_training()
	shared.load_blocked = true
	main._refresh_data()
	check(button.disabled, "Bad-save lock disables cleaning button")
	main.free()
	shared.save_path = original_path
	shared.load_game()
	shared.storage_message = original_message
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("Cleaning tests complete. Failures: %d" % failures)
	quit(0 if failures == 0 else 1)
