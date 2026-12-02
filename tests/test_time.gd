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
	var path: String = "res://.godot/time_test_%d.json" % OS.get_process_id()
	var state = StateScript.new()
	state.save_path = path
	var now: int = int(Time.get_unix_time_from_system())
	var today: String = Time.get_date_string_from_system()
	state.last_decay_unix = now
	state.satiety = 6
	state.hydration = 4
	state.affection = 4
	state.excitement = 4
	state.cleanliness = 48
	var original: Dictionary = state.to_save_data()
	check(state.sync_time(now + 10799, today) == 0 and state.to_save_data() == original, "Partial three-hour interval must not decay")
	check(state.sync_time(now + 10800, today) == 1, "Exact three-hour boundary settles once")
	check(state.satiety == 5 and state.hydration == 3 and state.affection == 3 and state.excitement == 3 and state.cleanliness == 42, "Decay amounts match Java")
	check(state.to_save_data()["resources"] == original["resources"] and state.poop_count == 0, "Time must not spend money/items or generate waste")
	check(state.sync_time(now + 10800, today) == 0, "Same timestamp cannot settle twice")
	check(state.sync_time(now + 10800 + 7200, today) == 0, "Remainder must wait for next full interval")
	state.save_game()
	check(state.last_decay_unix == now + 10800, "Manual save cannot reset decay checkpoint")
	check(state.sync_time(now + 21600, today) == 1 and state.cleanliness == 36, "Partial interval is retained across actions/saves")
	var before_rollback: Dictionary = state.to_save_data()
	check(state.sync_time(now - 1000, today) == 0 and state.to_save_data() == before_rollback, "Clock rollback cannot grant attributes or reset checkpoint")
	state.sync_time(now + 10800 * 10000, today)
	check(state.is_dead() and state.satiety < 0 and state.cleanliness < 0, "Long absence can cause death below zero")
	# Local calendar days, not 24-hour durations since launch.
	state.last_date = "2024-02-28"
	state.day_count = 1
	state.sync_time(now, "2024-03-01")
	check(state.day_count == 3 and state.last_date == "2024-03-01", "Calendar days handle leap day")
	state.sync_time(now, "2024-02-28")
	check(state.day_count == 3 and state.last_date == "2024-03-01", "Calendar rollback cannot reduce days")
	# Real load settles offline intervals and preserves their remainder on disk.
	var offline: Dictionary = original.duplicate(true)
	offline["clock"]["last_decay_unix"] = now - 10800 - 120
	write_json(path, offline)
	var restored = StateScript.new()
	restored.save_path = path
	check(restored.load_game(), "Current save loads")
	check(restored.satiety == 5 and restored.cleanliness == 42 and restored.last_decay_unix == now - 120, "Offline load settles full intervals and keeps remainder")
	check(restored.load_game() and restored.satiety == 5 and restored.last_decay_unix == now - 120, "Restart cannot duplicate offline decay")
	# An action must settle overdue time before applying its own effect.
	restored.last_decay_unix = now - 10800
	restored.satiety = 6
	restored.poop_count = 0
	restored.feed_cat_food()
	check(restored.satiety == 6 and restored.poop_count == 1, "Feeding settles overdue decay before checking fullness")
	# Versions 1..7 have no reliable start date; begin counting now without penalty.
	for version in range(1, 8):
		var legacy: Dictionary = original.duplicate(true)
		legacy["version"] = version
		legacy.erase("clock")
		write_json(path, legacy)
		check(restored.load_game() and restored.satiety == 6 and restored.cleanliness == 48 and restored.day_count == 1, "Old saves migrate without retroactive decay")
		check(absi(restored.last_decay_unix - int(Time.get_unix_time_from_system())) <= 1, "Migration starts the real-time checkpoint now")
		restored.sync_time()
		check(JSON.parse_string(FileAccess.get_file_as_string(path))["version"] == StateScript.SAVE_VERSION, "Migration checkpoint persists on first tick")
	var valid: Dictionary = original.duplicate(true)
	for field in ["last_decay_unix", "last_date", "day_count"]:
		for value in [null, true, {}, -1, 1.5, "bad"]:
			var bad: Dictionary = valid.duplicate(true)
			bad["clock"][field] = value
			write_json(path, bad)
			check(not restored.load_game(), "Malformed clock field must reject whole save: " + field)
			var blocked: Dictionary = restored.to_save_data()
			restored.sync_time(now + 10800 * 10000, today)
			check(restored.to_save_data() == blocked, "Bad-save lock prevents time mutations")
	var missing: Dictionary = valid.duplicate(true)
	missing.erase("clock")
	write_json(path, missing)
	check(not restored.load_game(), "Version eight must contain clock data")
	write_json(path, valid)
	restored.load_game()
	restored.save_path = "res://.godot/missing_%d/time.json" % OS.get_process_id()
	restored.last_decay_unix = now - 10800
	check(restored.sync_time(now, today) == 1 and restored.storage_message.contains("无法写入"), "Time save failure is visible")
	var decayed: int = restored.satiety
	restored.save_path = path
	restored.sync_time(now, today)
	check(restored.satiety == decayed and not restored._clock_needs_save, "Retry saves checkpoint without duplicate decay")
	state.free()
	restored.free()
	# Integrated live timer and real scene labels use a temporary save only.
	var shared = root.get_node("GameState")
	var original_path: String = shared.save_path
	var original_message: String = shared.storage_message
	shared.save_path = path
	write_json(path, valid)
	shared.load_game()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	shared.last_decay_unix = int(Time.get_unix_time_from_system()) - 10800
	shared._process(1.0)
	check(shared.satiety == 5, "Online poll settles elapsed intervals")
	check(main.get_node("Margin/Layout/Header/Row/Clock").text == shared.clock_text(), "Header shows real local time and day")
	check(main.get_node("Margin/Layout/StatusPage/Content/Center/Message/Description").text.contains("饱食度：5 / 6"), "Status refreshes after automatic decay")
	check(main.get_node("Margin/Layout/SettingsPage/Content/Center/Message/Description").text.contains("3 小时"), "Settings explain real and offline time")
	shared._process(1.0)
	check(shared.satiety == 5, "Repeated online polls do not duplicate decay")
	shared.time_message = "已结算 10000 个三小时周期：饱食度、口渴度、亲密度、兴奋度各 -10000，清洁度 -60000，最低为 0。"
	main.menu_buttons[6].pressed.emit()
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	check(main.get_node("Margin/Layout/MenuBar").get_global_rect().end.y <= 720, "Time explanation must not push navigation outside viewport")
	check(main.get_node("Margin/Layout/Header").global_position.y >= 0, "Time explanation must not push header above viewport")
	main.free()
	shared.save_path = original_path
	shared.load_game()
	shared.storage_message = original_message
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("Time tests complete. Failures: %d" % failures)
	quit(0 if failures == 0 else 1)
