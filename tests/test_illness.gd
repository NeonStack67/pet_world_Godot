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
	var path: String = "res://.godot/illness_test_%d.json" % OS.get_process_id()
	var now: int = int(Time.get_unix_time_from_system())
	var state = StateScript.new()
	state.save_path = path
	state.satiety = 6
	state.hydration = 4
	state.affection = 4
	state.excitement = 4
	var healthy: Dictionary = state.to_save_data()
	check(state.treat_cat().contains("无需治疗") and state.money == 20, "Healthy treatment costs nothing")
	state.satiety = 5
	state.poop_count = 3
	state.feed_cat_food()
	check(state.poop_count == 4 and absi(state.dirty_since_unix - now) <= 1, "First threshold crossing records the actual time")
	var first_dirty: int = state.dirty_since_unix
	state.sync_time(now + 10799)
	check(not state.is_sick and state.dirty_since_unix == first_dirty, "Less than three dirty hours must not cause illness or reset timer")
	state.sync_time(first_dirty + 10800)
	check(state.is_sick and not state.is_dead(), "Exactly three dirty hours causes illness independently of decay")
	state.clean_room()
	check(state.poop_count == 0 and state.dirty_since_unix == 0 and state.is_sick, "Cleaning cancels timer but cannot cure an existing illness")
	check(state.load_game() and state.is_sick and state.poop_count == 0, "Illness survives cleaning and restart")
	state.money = 19
	var poor: Dictionary = state.to_save_data()
	check(state.treat_cat().contains("金钱不足") and state.to_save_data() == poor, "Insufficient funds preserve illness and all resources")
	state.money = 20
	state.satiety = 3
	state.cleanliness = 20
	state.poop_count = 4
	state.dirty_since_unix = first_dirty
	var inventory_before: Dictionary = state.inventory.duplicate(true)
	check(state.treat_cat().contains("治疗成功"), "Treatment available even with a dirty litter box")
	check(not state.is_sick and state.money == 0 and state.satiety == 5 and state.cleanliness == 48 and state.poop_count == 0 and state.dirty_since_unix == 0, "Original treatment effects are applied atomically")
	check(state.inventory == inventory_before, "Treatment consumes no inventory")
	check(state.load_game() and not state.is_sick and state.money == 0, "Treatment and balance persist across restart")
	state.treat_cat()
	check(state.money == 0, "Repeated treatment cannot charge healthy pets")
	# Cleaning before the deadline prevents illness; a new dirty period starts fresh.
	write_json(path, healthy)
	state.load_game()
	state.poop_count = 4
	state.dirty_since_unix = now - 10799
	state.clean_room()
	state.sync_time(now + 10800)
	check(not state.is_sick, "Early cleaning prevents pending illness")
	state.poop_count = 3
	state.satiety = 5
	state.feed_cat_food()
	check(absi(state.dirty_since_unix - int(Time.get_unix_time_from_system())) <= 1, "A later dirty period starts a new timer")
	# Offline settlement uses the saved dirty timestamp, not load time.
	var offline: Dictionary = healthy.duplicate(true)
	offline["environment"]["poop_count"] = 4
	offline["environment"]["dirty_since_unix"] = now - 10800
	write_json(path, offline)
	check(state.load_game() and state.is_sick and state.dirty_since_unix == now - 10800, "Offline dirty duration causes illness on load")
	check(state.load_game() and state.is_sick, "Restart cannot clear illness")
	state.save_path = "res://.godot/missing_%d/treatment.json" % OS.get_process_id()
	var before_failure: Dictionary = state.to_save_data()
	check(state.treat_cat().contains("已取消") and state.to_save_data() == before_failure, "Failed save rolls back payment, cure, cleanliness and timer")
	state.save_path = path
	# The clock cannot make an already sick pet healthy by moving backwards.
	state.sync_time(now - 86400)
	check(state.is_sick and state.dirty_since_unix == now - 10800, "Clock rollback cannot cure or reset dirty timestamp")
	# Zero cleanliness itself is only a warning, not another illness trigger.
	write_json(path, healthy)
	state.load_game()
	state.cleanliness = 0
	state.sync_time(now)
	check(not state.is_sick and not state.is_dead(), "Cleanliness zero follows warning rule, not illness rule")
	for version in range(1, 10):
		var legacy: Dictionary = healthy.duplicate(true)
		legacy["version"] = version
		legacy.erase("health")
		legacy["environment"].erase("dirty_since_unix")
		legacy["environment"]["poop_count"] = 4
		write_json(path, legacy)
		check(state.load_game() and not state.is_sick and absi(state.dirty_since_unix - now) <= 2, "Legacy dirty saves start timer now without retroactive illness")
	for invalid in [null, 1, "false", {}]:
		var bad: Dictionary = healthy.duplicate(true)
		bad["health"]["is_sick"] = invalid
		write_json(path, bad)
		check(not state.load_game(), "Non-boolean illness state rejects whole save")
		check(state.treat_cat().contains("存档未能读取"), "Bad-save lock prevents treatment")
	for invalid in [null, -1, 1.5, true, "0", 253402300800]:
		var bad: Dictionary = healthy.duplicate(true)
		bad["environment"]["dirty_since_unix"] = invalid
		write_json(path, bad)
		check(not state.load_game(), "Invalid dirty timestamp rejects whole save")
	write_json(path, offline)
	state.load_game()
	state.affection = -1
	check(state.treat_cat().contains("已死亡"), "Treatment cannot resurrect")
	state.readopt_pet("新猫")
	check(not state.is_sick and state.dirty_since_unix == 0, "Readoption resets both disease and dirty timer")
	state.free()
	# Real UI and temporary data only.
	var shared = root.get_node("GameState")
	var original_path: String = shared.save_path
	var original_message: String = shared.storage_message
	shared.save_path = path
	write_json(path, offline)
	shared.load_game()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.menu_buttons[2].pressed.emit()
	var scroll = main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll")
	var button = scroll.get_node("Actions/TreatButton")
	check(main.get_node("Margin/Layout/Header/Row/Title").text.contains("生病"), "Global header displays illness")
	check(main.get_node("Margin/Layout/StatusPage/Content/Center/Message/Description").text.contains("生病"), "Status page displays illness")
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	scroll.ensure_control_visible(button)
	await process_frame
	check(scroll.get_global_rect().encloses(button.get_global_rect()), "Treatment button remains accessible by scrolling")
	button.pressed.emit()
	check(not shared.is_sick and shared.money == 0, "Treatment button applies cure and payment")
	check(main.get_node("Margin/Layout/Header/Row/Title").text == "Pet World", "Cure clears illness header")
	main.menu_buttons[1].pressed.emit()
	await process_frame
	await process_frame
	check(main.get_node("Margin/Layout/MenuBar").get_global_rect().end.y <= 720, "Health status fits alongside fixed navigation")
	main.free()
	shared.save_path = original_path
	shared.load_game()
	shared.storage_message = original_message
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("Illness/treatment tests complete. Failures: %d" % failures)
	quit(0 if failures == 0 else 1)
