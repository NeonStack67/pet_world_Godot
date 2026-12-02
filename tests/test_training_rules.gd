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
	var path: String = "res://.godot/training_test_%d.json" % OS.get_process_id()
	var state = StateScript.new()
	state.save_path = path
	check(not state.begin_training()["ok"], "Cannot start without a ticket")
	check(state.feed_fish().contains("没有鱼"), "Cannot earn tickets without fish")
	state.inventory["fish"] = 4
	var satiety_before: int = state.satiety
	state.feed_fish()
	check(state.training_tickets == 1 and state.inventory["fish"] == 3, "First fish grants one ticket and consumes one fish")
	check(state.last_fish_date == Time.get_date_string_from_system() and state.satiety == satiety_before, "Fish uses real date and does not change satiety")
	state.feed_fish()
	check(state.training_tickets == 1 and state.inventory["fish"] == 2, "Repeat fish consumes fish without extra ticket")
	var reopened = StateScript.new()
	reopened.save_path = path
	check(reopened.load_game() and reopened.training_tickets == 1, "Fish ticket must persist")
	reopened.feed_fish()
	check(reopened.training_tickets == 1 and reopened.inventory["fish"] == 1, "Reload must not reset daily allowance")
	reopened.free()
	state.last_fish_date = "2000-01-01"
	state.feed_fish()
	check(state.training_tickets == 2, "A later date grants another ticket and tickets accumulate")
	check(state.begin_training()["ok"] and state.training_tickets == 1 and state.training_active, "Starting consumes exactly one ticket")
	check(not state.begin_training()["ok"] and state.training_tickets == 1, "Double start cannot consume another ticket")
	state.finish_training(true)
	check(state.training_level == 1 and not state.training_active, "Success grants one training level")
	state.finish_training(true)
	check(state.training_level == 1, "Double settlement must not grant twice")
	state.begin_training()
	state.finish_training(false)
	check(state.training_tickets == 0 and state.training_level == 1, "Failure does not refund or grant level")
	state.training_tickets = 1
	state.begin_training()
	check(state.load_game() and state.training_tickets == 0 and not state.training_active, "Restart or reload must not restore a spent ticket or active round")
	state.finish_training(true)
	check(state.training_level == 1, "Cannot settle old round after reload")
	state.training_level = 999
	state.training_tickets = 1
	state.begin_training()
	state.finish_training(true)
	check(state.training_level == 999, "Training level caps at original 999")
	for old_version in [1, 2, 3, 4]:
		var legacy: Dictionary = state.to_save_data()
		legacy["version"] = old_version
		legacy.erase("training")
		write_json(path, legacy)
		check(state.load_game() and state.training_tickets == 0 and state.training_level == 0 and state.last_fish_date == "", "Legacy saves initialize training safely")
		check(state.inventory["fish"] == 1 and state.money == 20, "Migration must preserve inventory and money")
	var valid: Dictionary = state.to_save_data()
	for bad_training in [null, {}, {"tickets": -1, "level": 0, "last_fish_date": ""}, {"tickets": 0, "level": 1000, "last_fish_date": ""}, {"tickets": 0, "level": 0, "last_fish_date": "2026-02-30"}, {"tickets": 1.5, "level": 0, "last_fish_date": ""}]:
		var bad: Dictionary = valid.duplicate(true)
		bad["training"] = bad_training
		write_json(path, bad)
		check(not state.load_game(), "Invalid training fields must reject entire save")
		check(not state.begin_training()["ok"] and not state.save_game(), "Bad-save lock must prevent training and writing")
	state.load_blocked = false
	state.save_path = "res://.godot/missing_%d/training.json" % OS.get_process_id()
	state.inventory["fish"] = 1
	check(state.feed_fish().contains("保存失败") and state.inventory["fish"] == 1 and state.training_tickets == 0 and state.last_fish_date == "", "Failed fish save must roll back the entire action")
	state.training_tickets = 1
	check(not state.begin_training()["ok"] and state.training_tickets == 1 and not state.training_active, "Failed entry save must not consume a ticket or start")
	state.free()
	# Exercise real training controller and its success criteria.
	var shared = root.get_node("GameState")
	var original_path: String = shared.save_path
	var original_message: String = shared.storage_message
	shared.save_path = path
	write_json(path, valid)
	shared.load_game()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var training = main.get_node("Margin/Layout/TrainingPage/Game")
	training.sound_button.button_pressed = false
	main.menu_buttons[4].pressed.emit()
	check(training.start_button.disabled, "No-ticket start button must be disabled")
	shared.inventory["fish"] = 1
	main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/FishButton").pressed.emit()
	check(shared.training_tickets == 1 and not training.start_button.disabled, "Fish UI must unlock training")
	training.start_training()
	training.game.hits = 10
	training.game.mistakes = 2
	training.game.remaining = 0.01
	training._process(0.02)
	check(shared.training_level == 1 and shared.training_tickets == 0, "Natural timeout at 10 hits and 83% accuracy must succeed")
	training.end_training()
	check(shared.training_level == 1, "Repeated end button must not double reward")
	for scores in [[9, 0], [10, 3], [39, 10]]:
		shared.training_tickets = 1
		training.start_training()
		training.game.hits = scores[0]
		training.game.mistakes = scores[1]
		training.game.remaining = 0.01
		training._process(0.02)
		check(shared.training_level == 1 and shared.training_tickets == 0, "Both hit count and accuracy are required")
	shared.training_tickets = 1
	training.start_training()
	training.game.hits = 20
	training.end_training()
	check(shared.training_level == 1 and shared.training_tickets == 0, "Early ending must not reward even with enough hits")
	shared.training_tickets = 1
	training.start_training()
	main.menu_buttons[0].pressed.emit()
	check(training.game.mode == "paused" and shared.training_tickets == 0, "Leaving page pauses without refunding")
	shared.load_game()
	check(training.game.mode == "finished" and not shared.training_active, "Loading must cancel the old runtime round")
	main.menu_buttons[4].pressed.emit()
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	check(training.get_global_rect().end.y <= main.pages[4].get_global_rect().end.y, "Training UI must fit its page")
	main.menu_buttons[2].pressed.emit()
	await process_frame
	await process_frame
	var fish_button = main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/FishButton")
	check(fish_button.get_global_rect().end.x <= main.size.x, "New fish button must fit horizontally")
	main.free()
	shared.save_path = original_path
	shared.load_game()
	shared.storage_message = original_message
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("Fish/training tests complete. Failures: %d" % failures)
	quit(0 if failures == 0 else 1)
