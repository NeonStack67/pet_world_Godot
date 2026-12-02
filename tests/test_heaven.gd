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

func date_after(date: String, days: int) -> String:
	return Time.get_datetime_string_from_unix_time(Time.get_unix_time_from_datetime_string(date) + days * 86400).left(10)

func _run() -> void:
	var path: String = "res://.godot/heaven_test_%d.json" % OS.get_process_id()
	var now: int = int(Time.get_unix_time_from_system())
	var today: String = Time.get_date_string_from_system()
	var state = StateScript.new()
	state.save_path = path
	state.satiety = 6
	state.hydration = 4
	state.affection = 4
	state.excitement = 4
	state.day_count = 30
	var initial: Dictionary = state.to_save_data()
	state.sync_time(now, today)
	check(not state.is_ascended and state.angel_count == 0, "Displayed day thirty is not yet thirty elapsed dates")
	state.day_count = 31
	state.is_sick = true
	state.poop_count = 4
	state.dirty_since_unix = now - 60
	state.sync_time(now, today)
	check(state.is_ascended and state.angel_count == 1 and state.ascension_count == 1, "Day thirty-one ascends regardless of health")
	var ascended: Dictionary = state.to_save_data()
	state.sync_time(now + 20 * 86400, date_after(today, 20))
	check(state.to_save_data() == ascended, "Heaven freezes vitals, disease, dirty timer and displayed day")
	state.load_game()
	check(state.is_ascended and state.angel_count == 1 and state.is_sick, "Restart preserves journey without duplicate entry reward")
	for action in ["feed_cat_food", "feed_super_food", "feed_milk", "feed_fish", "drink_water", "pet_cat", "play_with_ball", "bathe_cat", "clean_room", "treat_cat"]:
		check(state.call(action).contains("天堂修行"), "Absent pet cannot receive care: " + action)
	check(not state.begin_training()["ok"], "Absent pet cannot spend a training ticket")
	check(state.to_save_data() == ascended, "Rejected care leaves every saved value intact")
	state.buy_item("cat_food")
	check(state.money == 15, "Shopping remains available during heaven")
	state.next_work_question()
	state.submit_work_answer(state.work_quiz.idiom.substr(state.work_quiz.missing_index, 1))
	check(state.money == 20, "Work remains available during heaven")
	check(state.post_notice(today, now).contains("1 / 7"), "First notice counts once")
	var first: Dictionary = state.to_save_data()
	check(state.post_notice(today, now).contains("不会重复") and state.to_save_data() == first, "Repeated same-day notices cannot advance or reward")
	check(state.post_notice(date_after(today, -1), now - 86400).contains("日期"), "Clock rollback cannot post before journey")
	state.post_notice(date_after(today, 1), now + 86400)
	check(state.notice_days == 2, "Consecutive date advances streak")
	state.post_notice(date_after(today, 3), now + 3 * 86400)
	check(state.notice_days == 1, "Missed day resets streak to one")
	var before_return_resources: Dictionary = state.to_save_data()["resources"]
	for day in range(4, 10):
		state.post_notice(date_after(today, day), now + day * 86400)
	check(not state.is_ascended and state.angel_count == 2 and state.notice_days == 0 and state.last_notice_date == "", "Seventh consecutive notice returns once with second angel reward")
	check(state.satiety == 6 and state.hydration == 4 and state.affection == 4 and state.excitement == 4 and state.cleanliness == 48 and not state.is_sick and state.poop_count == 0 and state.dirty_since_unix == 0, "Return restores full health and clears environment")
	check(state.day_count == 1 and state.last_decay_unix == now + 9 * 86400 and state.last_date == date_after(today, 9), "Return starts a new cycle from current date and timestamp")
	check(state.to_save_data()["resources"] == before_return_resources, "Return preserves money and inventory")
	check(state.load_game() and not state.is_ascended and state.angel_count == 2, "Return survives restart")
	state.post_notice(date_after(today, 9), now + 9 * 86400)
	check(state.angel_count == 2, "Cannot claim return reward again")
	# Failed writes retry entry without duplication; failed notices roll back.
	write_json(path, initial)
	state.load_game()
	state.day_count = 31
	state.save_path = "res://.godot/missing_%d/heaven.json" % OS.get_process_id()
	state.sync_time(now, today)
	check(state.is_ascended and state.angel_count == 1 and state._clock_needs_save, "Entry write failure retains one pending transition")
	state.save_path = path
	state.sync_time(now, today)
	check(state.angel_count == 1 and not state._clock_needs_save, "Retry persists same entry without extra angel")
	state.notice_days = 6
	state.last_notice_date = date_after(today, -1)
	var before_failed_return: Dictionary = state.to_save_data()
	state.save_path = "res://.godot/missing_%d/heaven.json" % OS.get_process_id()
	check(state.post_notice(today, now).contains("已取消") and state.to_save_data() == before_failed_return, "Failed seventh notice rolls back reward, return and recovery")
	state.save_path = path
	# Offline: settle pre-ascension time only, then freeze the entire heaven stay.
	var midnight: int = Time.get_unix_time_from_datetime_string(today) - int(Time.get_time_zone_from_system()["bias"]) * 60
	var offline: Dictionary = initial.duplicate(true)
	offline["clock"]["last_date"] = date_after(today, -1)
	offline["clock"]["last_decay_unix"] = midnight - 3600
	write_json(path, offline)
	state.load_game()
	check(state.is_ascended and state.satiety == 6 and state.hydration == 4, "Offline crossing freezes at qualifying midnight, not at login")
	var neglected: Dictionary = initial.duplicate(true)
	neglected["clock"]["day_count"] = 1
	neglected["clock"]["last_date"] = date_after(today, -31)
	neglected["clock"]["last_decay_unix"] = now - 31 * 86400
	write_json(path, neglected)
	state.load_game()
	check(state.is_dead() and not state.is_ascended and state.angel_count == 0, "Death before qualification cannot be bypassed by long offline absence")
	for name in ["Christian", "Niko", "普通小猫"]:
		write_json(path, initial)
		state.load_game()
		state.pet_name = name
		state.day_count = 31
		state.sync_time(now, today)
		check(state.is_ascended, "Every name has equal eligibility: " + name)
	# Legacy and malformed saves.
	var legacy: Dictionary = initial.duplicate(true)
	legacy["version"] = 10
	legacy.erase("heaven")
	write_json(path, legacy)
	check(state.load_game() and not state.is_ascended and state.angel_count == 0, "Old saves receive neutral journey defaults")
	for key in ["is_ascended", "notice_days", "last_notice_date", "angel_count", "ascension_count"]:
		var bad: Dictionary = initial.duplicate(true)
		bad["heaven"][key] = null
		write_json(path, bad)
		check(not state.load_game(), "Invalid heaven field blocks entire load: " + key)
	state.free()
	# Actual room and notice button use only temporary test data.
	var shared = root.get_node("GameState")
	var original_path: String = shared.save_path
	var original_message: String = shared.storage_message
	shared.save_path = path
	ascended["heaven"]["notice_days"] = 6
	ascended["heaven"]["last_notice_date"] = date_after(today, -1)
	write_json(path, ascended)
	shared.load_game()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var pet = main.get_node("Margin/Layout/Room/Content/PetCenter/Pet")
	check(not pet.get_node("Portrait").visible and pet.get_node("NoticeButton").visible, "Room shows absent cat and notice entry")
	check(main.get_node("Margin/Layout/Room/FaithMark") != null, "Room includes decorative faith mark")
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	check(main.get_node("Margin/Layout/MenuBar").get_global_rect().end.y <= 720, "Heaven room fits fixed navigation")
	pet.get_node("NoticeButton").pressed.emit()
	check(not shared.is_ascended and pet.get_node("Portrait").visible and not pet.get_node("NoticeButton").visible, "Seventh button click returns cat and updates room")
	check(shared.angel_count == 2 and not shared.is_sick, "UI return grants reward and cures prior disease")
	main.free()
	shared.save_path = original_path
	shared.load_game()
	shared.storage_message = original_message
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("Heaven journey tests complete. Failures: %d" % failures)
	quit(0 if failures == 0 else 1)
