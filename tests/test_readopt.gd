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
	var path: String = "res://.godot/readopt_test_%d.json" % OS.get_process_id()
	var state = StateScript.new()
	state.save_path = path
	var alive: Dictionary = state.to_save_data()
	check(state.readopt_pet("新猫").contains("仍然活着") and state.to_save_data() == alive, "Living pets cannot be replaced")
	state.affection = -1
	state.money = 185
	state.inventory["fish"] = 8
	state.training_tickets = 3
	state.training_level = 21
	state.last_fish_date = Time.get_date_string_from_system()
	state.day_count = 9
	state.last_decay_unix -= 10800 * 10
	state.poop_count = 4
	state.save_game()
	var dead: Dictionary = state.to_save_data()
	var dead_text: String = FileAccess.get_file_as_string(path)
	check(state.readopt_pet("猫".repeat(41)).contains("最多 40") and state.to_save_data() == dead, "Invalid name leaves original progress intact")
	check(state.readopt_pet("  Kris  ").contains("已重新领养") and state.pet_name == "Kris", "Readoption trims and applies new name")
	check(not state.is_dead() and state.satiety == 6 and state.hydration == 4 and state.affection == 4 and state.excitement == 4 and state.cleanliness == 48, "New kitten matches original full template")
	check(state.to_save_data()["resources"] == dead["resources"], "Money and every inventory item survive")
	check(state.poop_count == 0 and state.training_level == 0 and state.training_tickets == 0 and state.last_fish_date == "", "Pet progress resets")
	check(state.day_count == 1 and absi(state.last_decay_unix - int(Time.get_unix_time_from_system())) <= 1, "New kitten starts day one with a fresh clock")
	check(FileAccess.get_file_as_string(path + ".bak") == dead_text, "Old save is backed up before successful readoption")
	check(state.load_game() and state.pet_name == "Kris" and state.money == 185 and state.affection == 4, "Readopted kitten survives restart without old offline penalties")
	state.affection = -1
	state.save_path = "res://.godot/missing_%d/readopt.json" % OS.get_process_id()
	var before_failure: Dictionary = state.to_save_data()
	check(state.readopt_pet("另一只").contains("已取消") and state.to_save_data() == before_failure, "Failed persistence rolls back all changes")
	state.load_blocked = true
	check(state.readopt_pet("新猫").contains("未能读取"), "Corrupt-save lock prevents replacement")
	state.load_blocked = false
	state.save_path = path
	check(state.readopt_pet("   ").contains("Niko") and state.pet_name == "Niko", "Blank name uses default")
	state.affection = -1
	state.save_game()
	state.free()
	var shared = root.get_node("GameState")
	var original_path: String = shared.save_path
	var original_message: String = shared.storage_message
	shared.save_path = path
	shared.load_game()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var button = main.get_node("Margin/Layout/Room/Content/PetCenter/Pet/ReadoptButton")
	check(button.visible, "Dead room exposes readoption")
	var before_dialog: Dictionary = shared.to_save_data()
	button.pressed.emit()
	check(main.readopt_dialog.visible, "Button asks confirmation before resetting progress")
	main.readopt_dialog.hide()
	check(shared.to_save_data() == before_dialog, "Cancel does not alter progress")
	button.pressed.emit()
	main.readopt_name.text = "新伙伴"
	main.readopt_dialog.confirmed.emit()
	main.readopt_dialog.hide()
	check(shared.pet_name == "新伙伴" and not shared.is_dead() and not button.visible, "Confirm readoption refreshes room")
	check(main.get_node("Margin/Layout/Header/Row/Title").text == "Pet World", "Death header clears")
	check(not main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/PetButton").disabled, "Pet care unlocks")
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	check(main.get_node("Margin/Layout/MenuBar").get_global_rect().end.y <= 720, "New kitten room stays inside viewport")
	main.free()
	shared.save_path = original_path
	shared.load_game()
	shared.storage_message = original_message
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("Readoption tests complete. Failures: %d" % failures)
	quit(0 if failures == 0 else 1)
