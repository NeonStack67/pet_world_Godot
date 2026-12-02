extends SceneTree

const StateScript = preload("res://scripts/game_state.gd")
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	var path: String = "res://.godot/sickness_restrictions_%d.json" % OS.get_process_id()
	var state = StateScript.new()
	state.save_path = path
	state.is_sick = true
	state.training_tickets = 2
	state.inventory["ball"] = 3
	state.inventory["fish"] = 1
	state.inventory["milk"] = 1
	var before: Dictionary = state.to_save_data()
	check(state.play_with_ball().contains("先点击“治疗”"), "Sick play explains treatment requirement")
	check(not state.begin_training()["ok"], "Sick pets cannot begin training")
	check(state.to_save_data() == before, "Rejected play and training spend neither ball nor ticket")
	state.training_active = true
	check(state.finish_training(true).contains("正在生病") and state.training_active and state.training_level == 0, "Direct settlement cannot award success while sick")
	state.finish_training(false)
	check(not state.training_active and state.training_tickets == 2, "Sick player can explicitly abandon a round")
	state.feed_cat_food()
	check(state.satiety == 4, "Sickness allows ordinary food")
	state.feed_milk()
	check(state.satiety == 5 and state.hydration == 3, "Sickness allows milk")
	state.drink_water()
	check(state.hydration == 4, "Sickness allows water")
	state.pet_cat()
	check(state.affection == 3, "Sickness allows petting")
	state.cleanliness = 10
	state.bathe_cat()
	check(state.cleanliness == 34 and state.is_sick, "Sickness allows bathing without curing")
	state.feed_fish()
	check(state.training_tickets == 3, "Sickness allows fish to earn a future opportunity")
	state.buy_item("ball")
	check(state.money == 12 and state.inventory["ball"] == 4, "Sickness allows shopping")
	state.next_work_question()
	state.submit_work_answer(state.work_quiz.idiom.substr(state.work_quiz.missing_index, 1))
	check(state.money == 17, "Sickness allows work for treatment funds")
	state.poop_count = 4
	state.clean_room()
	check(state.is_sick and state.poop_count == 0, "Sick player can clean without curing")
	state.money = 20
	state.treat_cat()
	state.play_with_ball()
	check(not state.is_sick and state.inventory["ball"] == 3, "Treatment immediately unlocks play")
	check(state.begin_training()["ok"], "Treatment immediately unlocks training")
	state.finish_training(false)
	state.is_sick = true
	state.satiety = 4
	state.hydration = 4
	state.affection = 4
	state.excitement = 4
	state.cleanliness = 48
	var now: int = int(Time.get_unix_time_from_system())
	state.last_decay_unix = now
	state.sync_time(now + 10800)
	check(state.satiety == 3 and state.hydration == 3 and state.affection == 3 and state.excitement == 3 and state.cleanliness == 42, "Sickness does not accelerate decay")
	state.is_sick = false
	state.last_decay_unix = now
	state.training_tickets = 1
	state.money = 20
	state.save_game()
	state.free()
	# Real training: becoming sick pauses the exact round, cure enables manual resume.
	var shared = root.get_node("GameState")
	var original_path: String = shared.save_path
	var original_message: String = shared.storage_message
	shared.save_path = path
	shared.load_game()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.menu_buttons[4].pressed.emit()
	var panel = main.get_node("Margin/Layout/TrainingPage/Game")
	panel.sound_button.button_pressed = false
	panel.set_process(false)
	panel.start_training()
	var remaining: float = panel.game.remaining
	shared.poop_count = 4
	shared.dirty_since_unix = now - 10800
	shared.sync_time(now)
	check(shared.is_sick and panel.game.mode == "paused" and shared.training_active, "Illness automatically pauses an active round")
	panel._process(5.0)
	check(panel.game.remaining == remaining, "Illness pause freezes round timer")
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = KEY_A
	panel._unhandled_key_input(event)
	check(panel.game.hits == 0 and panel.game.mistakes == 0, "Illness pause ignores letter input")
	panel.toggle_pause()
	check(panel.game.mode == "paused" and panel.feedback.text.contains("治疗"), "Sick round cannot resume")
	shared.clean_room()
	check(shared.is_sick and panel.game.mode == "paused", "Cleaning alone cannot unlock training")
	shared.treat_cat()
	check(not shared.is_sick and panel.game.mode == "paused", "Cure does not silently restart the round")
	panel.toggle_pause()
	check(panel.game.mode == "running" and shared.training_tickets == 0, "Cured round resumes without spending another ticket")
	panel.leave_page()
	shared.is_sick = true
	shared.changed.emit()
	panel.toggle_pause()
	check(panel.game.mode == "paused", "Previously paused round also respects illness")
	shared.money = 20
	shared.treat_cat()
	panel.toggle_pause()
	check(panel.game.mode == "running", "Cure unlocks a previously paused round")
	panel.game.hits = 10
	panel.game.mistakes = 0
	panel.game.remaining = 0.01
	panel._process(0.02)
	check(shared.training_level == 1 and not shared.training_active, "Resumed training settles exactly once")
	main.free()
	shared.save_path = original_path
	shared.load_game()
	shared.storage_message = original_message
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("Sickness restriction tests complete. Failures: %d" % failures)
	quit(0 if failures == 0 else 1)
