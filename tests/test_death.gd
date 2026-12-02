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
	var path: String = "res://.godot/death_test_%d.json" % OS.get_process_id()
	var state = StateScript.new()
	state.save_path = path
	var healthy: Dictionary = state.to_save_data()
	for field in ["satiety", "hydration", "affection", "excitement", "cleanliness"]:
		var fixture: Dictionary = healthy.duplicate(true)
		fixture["pet"][field] = 0
		write_json(path, fixture)
		check(state.load_game() and not state.is_dead() and state.health_message().contains("警告"), "Each zero vital warns without death: " + field)
		fixture["pet"][field] = -1
		write_json(path, fixture)
		check(state.load_game() and state.is_dead() and state.health_message().contains("已死亡"), "Each negative vital causes death: " + field)
		var before: Dictionary = state.to_save_data()
		for action in ["feed_cat_food", "feed_super_food", "feed_milk", "drink_water", "pet_cat", "play_with_ball", "bathe_cat", "clean_room", "feed_fish", "next_work_question"]:
			check(state.call(action).contains("已死亡"), "Death blocks direct gameplay call: " + action)
		state.buy_item("cat_food")
		state.submit_work_answer("有")
		check(not state.begin_training()["ok"], "Dead pets cannot spend training opportunities")
		state.finish_training(true)
		check(state.to_save_data() == before, "Dead gameplay cannot consume resources or grant rewards")
		check(state.save_game() and state.load_game() and state.is_dead(), "Death survives saving and restart")
		state.sync_time(int(Time.get_unix_time_from_system()) + 10800 * 100, Time.get_date_string_from_system())
		check(state.to_save_data() == before, "Dead attributes stop decaying")
	# Zero resources are normal, not warning/death conditions.
	write_json(path, healthy)
	state.load_game()
	state.money = 0
	for key in state.ITEM_KEYS:
		state.inventory[key] = 0
	check(state.health_message().is_empty() and not state.is_dead(), "Resources and tickets do not participate in vital checks")
	state.hydration = 0
	state.drink_water()
	check(state.hydration == 1 and state.health_message().is_empty(), "Care at zero is allowed and clears warning")
	# Three-hour boundaries: one to zero, the next below zero.
	write_json(path, healthy)
	state.load_game()
	state.hydration = 1
	var now: int = int(Time.get_unix_time_from_system())
	state.last_decay_unix = now
	state.sync_time(now + 10800)
	check(state.hydration == 0 and not state.is_dead(), "Decay to exactly zero must not kill")
	state.sync_time(now + 21600)
	check(state.hydration == -1 and state.is_dead(), "Next decay below zero kills")
	# Legacy negative fields remain invalid; zero fields remain recoverable.
	var legacy: Dictionary = healthy.duplicate(true)
	legacy["version"] = 8
	legacy["pet"]["satiety"] = -1
	write_json(path, legacy)
	check(not state.load_game(), "Old malformed negative saves must still be rejected")
	legacy["pet"]["satiety"] = 0
	write_json(path, legacy)
	check(state.load_game() and not state.is_dead(), "Old zero saves migrate as alive with warning")
	state.free()
	# Use only temporary save data for the real UI and active-training checks.
	var shared = root.get_node("GameState")
	var original_path: String = shared.save_path
	var original_message: String = shared.storage_message
	shared.save_path = path
	healthy["training"]["tickets"] = 1
	write_json(path, healthy)
	shared.load_game()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	shared.hydration = 0
	shared.changed.emit()
	check(main.get_node("Margin/Layout/Header/Row/Title").text.contains("警告"), "Header warns on every page")
	check(main.get_node("Margin/Layout/PrototypeNote").text.contains("口渴度"), "Warning names the zero stat")
	var actions = main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions")
	check(not actions.get_node("WaterButton").disabled, "Zero does not disable recovery")
	actions.get_node("WaterButton").pressed.emit()
	check(not main.get_node("Margin/Layout/Header/Row/Title").text.contains("警告"), "Warning clears immediately after recovery")
	var panel = main.get_node("Margin/Layout/TrainingPage/Game")
	panel.sound_button.button_pressed = false
	panel.set_process(false)
	main.menu_buttons[4].pressed.emit()
	panel.start_training()
	shared.last_decay_unix = now - 21600
	shared.sync_time(now)
	check(shared.is_dead() and not shared.training_active and panel.game.mode == "finished", "Death ends active training immediately")
	check(shared.training_level == 0 and panel.feedback.text.contains("已死亡"), "Death cannot award training success")
	check(actions.get_node("FeedButton").disabled and panel.start_button.disabled, "Death disables gameplay controls")
	check(main.get_node("Margin/Layout/Header/Row/Title").text.contains("已死亡"), "Death is visible globally")
	for page in range(main.pages.size()):
		main.menu_buttons[page].pressed.emit()
		check(main.pages[page].visible, "Death preserves page navigation")
	main.free()
	shared.save_path = original_path
	shared.load_game()
	shared.storage_message = original_message
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("Death/warning tests complete. Failures: %d" % failures)
	quit(0 if failures == 0 else 1)
