extends SceneTree

const StateScript = preload("res://scripts/game_state.gd")
var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _write(path: String, content: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()


func _run() -> void:
	var path: String = "res://.godot/test_save_%d.json" % OS.get_process_id()
	_test_drinks(path)
	_test_work(path)
	_test_affection(path)
	_test_play(path)
	_test_training()
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	var state = StateScript.new()
	state.save_path = path
	state._ready()
	_check(FileAccess.file_exists(path), "First launch should create a save")
	state.feed_cat_food()
	_check(state.satiety == 4 and state.inventory["cat_food"] == 4, "Feeding must change both values")
	var previous: String = FileAccess.get_file_as_string(path)
	state.feed_cat_food()
	_check(FileAccess.get_file_as_string(path + ".bak") == previous, "Backup must preserve previous save")
	var restored = StateScript.new()
	restored.save_path = path
	_check(restored.load_game(), "Saved JSON should load")
	_check(restored.satiety == 5 and restored.inventory["cat_food"] == 3, "Values should survive a new instance")
	state.feed_cat_food()
	var full_save: String = FileAccess.get_file_as_string(path)
	var full_food_result: String = state.feed_cat_food()
	_check(state.satiety == 6 and state.inventory["cat_food"] == 1, "Full pet must consume one food like Java")
	_check(full_food_result.contains("饱食度 +0") and full_food_result.contains("仍消耗"), "Full feeding feedback must explain actual effect and cost")
	_check(FileAccess.get_file_as_string(path) != full_save, "Full feeding must persist inventory consumption")
	var full_reloaded = StateScript.new()
	full_reloaded.save_path = path
	_check(full_reloaded.load_game() and full_reloaded.satiety == 6 and full_reloaded.inventory["cat_food"] == 1, "Full ordinary feeding consumption must survive reload")
	full_reloaded.free()
	state.satiety = 2
	state.inventory["cat_food"] = 0
	state.feed_cat_food()
	_check(state.satiety == 2 and state.inventory["cat_food"] == 0, "Empty inventory must not feed")
	# Validate the whole document before changing any live values.
	var valid: Dictionary = restored.to_save_data()
	for invalid_value in [-1000000001, 7, 1.5, "3", true, null]:
		var bad: Dictionary = valid.duplicate(true)
		bad["pet"]["satiety"] = invalid_value
		_write(path, JSON.stringify(bad))
		_check(not restored.load_game(), "Invalid satiety should be rejected")
		_check(restored.satiety == 5, "Rejected load must leave live state unchanged")
	for invalid_value in [-1, 1.5, "5", true, null]:
		var bad: Dictionary = valid.duplicate(true)
		bad["resources"]["inventory"]["cat_food"] = invalid_value
		_write(path, JSON.stringify(bad))
		_check(not restored.load_game(), "Invalid inventory should be rejected")
	var future: Dictionary = valid.duplicate(true)
	future["version"] = 99
	_write(path, JSON.stringify(future))
	_check(not restored.load_game(), "Unknown save version must be rejected")
	var missing: Dictionary = valid.duplicate(true)
	missing.erase("resources")
	_write(path, JSON.stringify(missing))
	_check(not restored.load_game(), "Missing data must be rejected")
	_write(path, "{broken")
	_check(not restored.load_game(), "Malformed JSON must be rejected")
	_check(not restored.save_game(), "Corrupt save must be protected against overwrite")
	var blocked_satiety: int = restored.satiety
	restored.feed_cat_food()
	_check(restored.satiety == blocked_satiety, "Feeding must stop after a bad load")
	_check(FileAccess.get_file_as_string(path) == "{broken", "Corrupt file must remain intact")
	_write(path, JSON.stringify(valid))
	_check(restored.load_game() and not restored.load_blocked, "A repaired save must unlock gameplay")
	restored.save_path = "res://.godot/missing_%d/save.json" % OS.get_process_id()
	_check(not restored.save_game(), "Write failures must return failure")
	restored.feed_cat_food()
	_check(restored.satiety == 6 and restored.inventory["cat_food"] == 2, "Failed save should retain this session's action")
	# Super food: capped gain, inventory, rejected actions, and persistence.
	var super_state = StateScript.new()
	super_state.save_path = path
	super_state.inventory["super_food"] = 3
	var ordinary_food: int = super_state.inventory["cat_food"]
	var super_money: int = super_state.money
	super_state.feed_super_food()
	_check(super_state.satiety == 5 and super_state.inventory["super_food"] == 2, "Super food must add two and consume one")
	_check(super_state.inventory["cat_food"] == ordinary_food and super_state.money == super_money, "Super feeding must not consume ordinary food or money")
	var capped_result: String = super_state.feed_super_food()
	_check(super_state.satiety == 6 and super_state.inventory["super_food"] == 1, "Super food must cap at six")
	_check(capped_result.contains("饱食度 +1"), "Feedback must report the actual capped gain")
	super_state.clean_room() # Two super meals now require cleaning before more care.
	var super_save: String = FileAccess.get_file_as_string(path)
	var full_super_result: String = super_state.feed_super_food()
	_check(super_state.inventory["super_food"] == 0, "Full pet must consume one super food like Java")
	_check(full_super_result.contains("饱食度 +0") and full_super_result.contains("仍消耗"), "Full super feeding feedback must explain actual effect and cost")
	_check(FileAccess.get_file_as_string(path) != super_save, "Full super feeding must save consumption")
	var empty_super_save: String = FileAccess.get_file_as_string(path)
	_check(super_state.feed_super_food().contains("用完") and super_state.inventory["super_food"] == 0, "Full pet with no super food must not underflow inventory")
	_check(FileAccess.get_file_as_string(path) == empty_super_save, "No inventory must not rewrite save")
	super_state.satiety = 3
	super_state.inventory["super_food"] = 0
	_check(super_state.feed_super_food().contains("用完"), "Empty super inventory should explain rejection")
	_check(super_state.satiety == 3, "Empty super inventory must not feed")
	super_state.inventory["super_food"] = 1
	super_state.load_blocked = true
	super_state.feed_super_food()
	_check(super_state.satiety == 3 and super_state.inventory["super_food"] == 1, "Bad-save lock must block super food")
	super_state.load_blocked = false
	_check(super_state.load_game(), "Super feeding save must load")
	_check(super_state.satiety == 6 and super_state.inventory["super_food"] == 0, "Full super feeding consumption must persist")
	super_state.save_path = "res://.godot/missing_%d/super.json" % OS.get_process_id()
	super_state.satiety = 3
	super_state.inventory["super_food"] = 1
	var super_failed_result: String = super_state.feed_super_food()
	_check(super_failed_result.contains("保存失败"), "Super food must report failed saves")
	_check(super_state.satiety == 5 and super_state.inventory["super_food"] == 0, "Super food save failure should retain this session's action")
	super_state.free()
	# Match Java's price table and verify each transaction persists across loads.
	var shop = StateScript.new()
	shop.save_path = path
	var expected_prices: Dictionary = {"cat_food": 5, "super_food": 9, "milk": 7, "fish": 15, "ball": 8}
	for item_key in expected_prices:
		shop.money = int(expected_prices[item_key])
		shop.inventory[item_key] = 0
		_check(shop.SHOP_ITEMS[item_key]["price"] == expected_prices[item_key], "Price must match Java")
		shop.buy_item(item_key)
		_check(shop.money == 0 and shop.inventory[item_key] == 1, "Exact balance should buy one item")
		var purchased_save: String = FileAccess.get_file_as_string(path)
		shop.buy_item(item_key)
		_check(shop.money == 0 and shop.inventory[item_key] == 1, "Insufficient funds must change nothing")
		_check(FileAccess.get_file_as_string(path) == purchased_save, "Rejected purchase must not save")
		var reopened = StateScript.new()
		reopened.save_path = path
		_check(reopened.load_game(), "Purchase save should load in a new instance")
		_check(reopened.money == 0 and reopened.inventory[item_key] == 1, "Purchase must persist")
		reopened.free()
	shop.money = 30
	var stock_before: Dictionary = shop.inventory.duplicate(true)
	shop.buy_item("unknown")
	_check(shop.money == 30 and shop.inventory == stock_before, "Invalid item must change nothing")
	shop.load_blocked = true
	shop.buy_item("cat_food")
	_check(shop.money == 30 and shop.inventory == stock_before, "Bad-save lock must block purchases")
	shop.load_blocked = false
	shop.inventory["cat_food"] = 1000000
	shop.buy_item("cat_food")
	_check(shop.money == 30 and shop.inventory["cat_food"] == 1000000, "Inventory cap must not charge money")
	shop.inventory["cat_food"] = 0
	shop.save_path = "res://.godot/missing_%d/shop.json" % OS.get_process_id()
	var failed_purchase: String = shop.buy_item("cat_food")
	_check(shop.money == 25 and shop.inventory["cat_food"] == 1, "Save failure should retain session purchase")
	_check(failed_purchase.contains("保存失败"), "Purchase save failure should be visible")
	shop.free()
	_write(path, JSON.stringify(valid))
	# Exercise actual button signals, navigation, and synchronized labels.
	var shared = root.get_node("GameState")
	var original: Dictionary = shared.to_save_data()
	var original_path: String = shared.save_path
	var original_blocked: bool = shared.load_blocked
	var original_message: String = shared.storage_message
	shared.save_path = path
	shared.load_game()
	shared.inventory["fish"] = 2
	shared.last_fish_date = ""
	shared.feed_fish()
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var training = main.get_node("Margin/Layout/TrainingPage/Game")
	training.sound_button.button_pressed = false
	var resources_before_training: Dictionary = shared.to_save_data()
	main.menu_buttons[4].pressed.emit()
	training.start_button.pressed.emit()
	training.game.advance(0.5)
	var letter_event: InputEventKey = InputEventKey.new()
	letter_event.pressed = true
	letter_event.physical_keycode = training.game.target.unicode_at(0)
	training._unhandled_key_input(letter_event)
	_check(training.game.hits == 1, "Training must handle actual physical letter events")
	training._unhandled_key_input(letter_event)
	_check(training.game.hits == 1, "Same target must not score twice")
	var training_time: float = training.game.remaining
	main.menu_buttons[0].pressed.emit()
	_check(training.game.mode == "paused", "Leaving training must pause it")
	training.game.advance(5.0)
	_check(training.game.remaining == training_time, "Hidden training must not consume time")
	main.menu_buttons[4].pressed.emit()
	_check(training.game.mode == "paused", "Returning must not silently resume")
	training.pause_button.pressed.emit()
	_check(training.game.mode == "running", "Continue button must resume")
	training.game.advance(0.4)
	training.game.advance(0.5)
	letter_event.physical_keycode = training.game.target.unicode_at(0)
	letter_event.echo = true
	training._unhandled_key_input(letter_event)
	_check(training.game.hits == 1, "Held-key repeats must not score")
	letter_event.echo = false
	letter_event.ctrl_pressed = true
	training._unhandled_key_input(letter_event)
	_check(training.game.hits == 1, "Keyboard shortcuts must not score")
	training._notification(Control.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(training.game.mode == "paused", "Focus loss must pause training")
	training.toggle_pause()
	training.game.remaining = 0.01
	training._process(0.02)
	_check(training.game.mode == "finished" and training.feedback.text.contains("训练结束"), "Round timeout must display results")
	resources_before_training["training"]["tickets"] = int(resources_before_training["training"]["tickets"]) - 1
	_check(shared.to_save_data() == resources_before_training, "Failed training should only consume its entry ticket")
	main.menu_buttons[0].pressed.emit()
	_check(main.pages.size() == 7 and main.menu_buttons.size() == 7, "Navigation must include the work page")
	for page_index in range(main.pages.size()):
		main.menu_buttons[page_index].pressed.emit()
		for other_index in range(main.pages.size()):
			_check(main.pages[other_index].visible == (other_index == page_index), "Exactly the selected page must be visible")
			_check(main.menu_buttons[other_index].button_pressed == (other_index == page_index), "Exactly the selected menu must be highlighted")
	_check(main.pages[5].name == "WorkPage" and main.menu_buttons[5].text == "打工", "Work button must map to work page")
	var before_satiety: int = shared.satiety
	var before_food: int = shared.inventory["cat_food"]
	main.menu_buttons[2].pressed.emit()
	main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/FeedButton").pressed.emit()
	_check(shared.satiety == before_satiety + 1, "Feed button should call game logic")
	_check(shared.inventory["cat_food"] == before_food - 1, "Feed button should consume one item")
	main.menu_buttons[1].pressed.emit()
	_check(main.pages[1].visible and not main.pages[2].visible, "Status navigation should still work")
	var status_text: String = main.get_node("Margin/Layout/StatusPage/Content/Center/Message/Description").text
	_check(status_text.contains("%d / 6" % shared.satiety), "Status page should show the latest satiety")
	main.menu_buttons[0].pressed.emit()
	_check(main.pages[0].visible, "Returning to the room should still work")
	main.menu_buttons[3].pressed.emit()
	var shop_rows: Node = main.get_node("Margin/Layout/ShopPage/Content/Products/Rows")
	var money_before: int = shared.money
	var food_before_buy: int = shared.inventory["cat_food"]
	shop_rows.get_node("cat_food/BuyButton").pressed.emit()
	_check(shared.money == money_before - 5, "Shop button must deduct the Java price")
	_check(shared.inventory["cat_food"] == food_before_buy + 1, "Shop button must add one cat food")
	_check(shop_rows.get_node("cat_food/Owned").text == "已有：%d" % shared.inventory["cat_food"], "Shop stock label must refresh")
	main.menu_buttons[1].pressed.emit()
	status_text = main.get_node("Margin/Layout/StatusPage/Content/Center/Message/Description").text
	_check(status_text.contains("金钱：%d" % shared.money), "Status balance must refresh after buying")
	shared.money = 0
	main.menu_buttons[3].pressed.emit()
	shop_rows.get_node("cat_food/BuyButton").pressed.emit()
	_check(main.get_node("Margin/Layout/ShopPage/Content/Feedback").text.contains("金钱不足"), "Insufficient balance feedback must be visible")
	shared.satiety = 3
	shared.inventory["super_food"] = 1
	main.menu_buttons[2].pressed.emit()
	main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/SuperFeedButton").pressed.emit()
	_check(shared.satiety == 5 and shared.inventory["super_food"] == 0, "Super food UI button must feed")
	_check(main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/Description").text.contains("超级猫粮：0"), "Super inventory must refresh immediately")
	main.menu_buttons[1].pressed.emit()
	status_text = main.get_node("Margin/Layout/StatusPage/Content/Center/Message/Description").text
	_check(status_text.contains("5 / 6") and status_text.contains("超级猫粮：0"), "Status page must reflect super feeding")
	main.menu_buttons[3].pressed.emit()
	_check(shop_rows.get_node("super_food/Owned").text == "已有：0", "Shop inventory must reflect super feeding")
	shared.load_blocked = true
	main._refresh_data()
	_check(main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/SuperFeedButton").disabled, "Bad-save lock must disable super feed button")
	for item_key in shared.ITEM_KEYS:
		_check(shop_rows.get_node(item_key + "/BuyButton").disabled, "Bad-save lock must disable purchase buttons")
	shared.load_blocked = false
	shared.clean_room()
	shared.excitement = 2
	shared.inventory["ball"] = 1
	main.menu_buttons[2].pressed.emit()
	main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/PlayButton").pressed.emit()
	_check(shared.excitement == 3 and shared.inventory["ball"] == 0, "Play button must increase excitement and consume one ball")
	main.menu_buttons[1].pressed.emit()
	_check(main.get_node("Margin/Layout/StatusPage/Content/Center/Message/Description").text.contains("兴奋度：3 / 4"), "Status must show excitement")
	main.menu_buttons[3].pressed.emit()
	_check(shop_rows.get_node("ball/Owned").text == "已有：0", "Shop must show consumed ball")
	shared.hydration = 2
	shared.inventory["milk"] = 1
	main.menu_buttons[2].pressed.emit()
	main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/WaterButton").pressed.emit()
	_check(shared.hydration == 3, "Water UI button should restore hydration")
	main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/MilkButton").pressed.emit()
	_check(shared.satiety == 6 and shared.hydration == 4 and shared.inventory["milk"] == 0, "Milk UI button should update both stats and stock")
	main.menu_buttons[1].pressed.emit()
	_check(main.get_node("Margin/Layout/StatusPage/Content/Center/Message/Description").text.contains("口渴度：4 / 4"), "Status should show hydration")
	main.menu_buttons[3].pressed.emit()
	_check(shop_rows.get_node("milk/Owned").text == "已有：0", "Shop should reflect consumed milk")
	# Let containers arrange the real scene, then check the shop fits its page.
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	for menu_button in main.menu_buttons:
		_check(menu_button.size.x >= menu_button.get_minimum_size().x, "Menu labels must fit")
		_check(menu_button.get_global_rect().end.x <= main.size.x, "Seven-button menu must stay inside viewport")
	var products = main.get_node("Margin/Layout/ShopPage/Content/Products")
	var shop_page = main.pages[3]
	_check(products.size.y > 0, "Products must have visible space")
	_check(products.get_global_rect().end.y <= shop_page.get_global_rect().end.y, "Product list must stay inside shop")
	main.menu_buttons[2].pressed.emit()
	await process_frame
	await process_frame
	var interaction_page = main.pages[2]
	var super_button = main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/SuperFeedButton")
	var feedback = main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/Feedback")
	_check(super_button.get_global_rect().end.y <= interaction_page.get_global_rect().end.y, "Super button must fit inside interaction page")
	_check(feedback.get_global_rect().end.y <= interaction_page.get_global_rect().end.y, "Feed feedback must fit inside interaction page")
	shared.affection = 2
	var pet_inventory: Dictionary = shared.inventory.duplicate(true)
	var pet_money: int = shared.money
	main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/PetButton").pressed.emit()
	_check(shared.affection == 3 and shared.inventory == pet_inventory and shared.money == pet_money, "Pet button must increase affection without consuming resources")
	main.menu_buttons[1].pressed.emit()
	_check(main.get_node("Margin/Layout/StatusPage/Content/Center/Message/Description").text.contains("亲密度：3 / 4"), "Status must show new affection")
	shared.load_blocked = true
	main._refresh_data()
	_check(main.get_node("Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/PetButton").disabled, "Bad-save lock must disable petting")
	shared.load_blocked = false
	main.menu_buttons[5].pressed.emit()
	main.work_content.get_node("Actions/NextButton").pressed.emit()
	var work_money_before: int = shared.money
	main.work_content.get_node("Answer").text = shared.work_quiz.idiom.substr(shared.work_quiz.missing_index, 1)
	main.work_content.get_node("Actions/SubmitButton").pressed.emit()
	_check(shared.money == work_money_before + 5, "Work UI should award five yuan")
	_check(main.work_content.get_node("Actions/SubmitButton").disabled, "Answered question should disable submission")
	main._submit_work()
	_check(shared.money == work_money_before + 5, "Repeated submission must not reward twice")
	main.menu_buttons[3].pressed.emit()
	_check(main.get_node("Margin/Layout/ShopPage/Content/Balance").text == "当前金钱：%d 元" % shared.money, "Shop should show work earnings")
	main.menu_buttons[5].pressed.emit()
	main.work_content.get_node("Actions/NextButton").pressed.emit()
	main.work_content.get_node("Answer").text = shared.work_quiz.idiom.substr(shared.work_quiz.missing_index, 1)
	main.work_content.get_node("Answer").text_submitted.emit(main.work_content.get_node("Answer").text)
	_check(shared.money == work_money_before + 10, "Enter should submit the next answer")
	shared.load_blocked = true
	main._refresh_data()
	_check(main.work_content.get_node("Actions/SubmitButton").disabled and main.work_content.get_node("Actions/NextButton").disabled, "Bad-save lock must disable work actions")
	shared.load_blocked = false
	main._refresh_data()
	await process_frame
	await process_frame
	_check(main.work_content.get_global_rect().position.y >= main.pages[5].get_global_rect().position.y, "Work content must fit above")
	_check(main.work_content.get_global_rect().end.y <= main.pages[5].get_global_rect().end.y, "Work content must fit below")
	main.free()
	shared.pet_name = original["pet"]["name"]
	shared.satiety = int(original["pet"]["satiety"])
	shared.hydration = int(original["pet"]["hydration"])
	shared.affection = int(original["pet"]["affection"])
	shared.excitement = int(original["pet"]["excitement"])
	shared.cleanliness = int(original["pet"]["cleanliness"])
	shared.training_tickets = int(original["training"]["tickets"])
	shared.training_level = int(original["training"]["level"])
	shared.last_fish_date = original["training"]["last_fish_date"]
	shared.training_active = false
	shared.money = int(original["resources"]["money"])
	shared.inventory = original["resources"]["inventory"].duplicate(true)
	shared.save_path = original_path
	shared.load_blocked = original_blocked
	shared.storage_message = original_message
	state.free()
	restored.free()
	for suffix in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("Save/UI tests complete. Failures: %d" % failures)
	quit(0 if failures == 0 else 1)


func _test_work(path: String) -> void:
	var quiz = StateScript.WorkQuiz.new()
	_check(quiz.load_bank(), "Original word bank must load")
	_check(quiz.idioms.size() > 29000, "Imported bank must include original four-character idioms")
	for first_character in ["班", "计", "论", "照"]:
		quiz.idiom = "照功行赏"
		quiz.question = "□功行赏"
		quiz.missing_index = 0
		quiz.answered = false
		_check(quiz.check_answer(first_character)["correct"], "Every bank-backed completion must count as correct")
		_check(not quiz.check_answer(first_character)["accepted"], "Alternate answers must not bypass repeat-submission protection")
	quiz.idiom = "照功行赏"
	quiz.question = "□功行赏"
	quiz.missing_index = 0
	quiz.answered = false
	_check(not quiz.check_answer("？")["correct"], "Unknown completion must be rejected")
	for attempt in range(30):
		_check(quiz.next_question(), "Question generation must succeed")
		_check(quiz.question.length() == 4 and quiz.question.count("□") == 1, "Question must hide exactly one character")
		var complete: String = quiz.question.replace("□", quiz.idiom.substr(quiz.missing_index, 1))
		_check(complete == quiz.idiom, "Masked question must correspond to its answer")
		_check(quiz.check_answer(quiz.idiom.substr(quiz.missing_index, 1))["correct"], "Selected source idiom must remain accepted")
	var bank_path: String = path + ".bank.txt"
	_write(bank_path, "\n 一心一意 \n不够\n画蛇添足\n12345\n")
	_check(quiz.load_bank(bank_path) and quiz.idioms.size() == 2, "Word bank must trim and filter lines like Java")
	_check(not quiz.idiom_lookup.has("论功行赏"), "Reloading the bank must clear stale answer entries")
	_write(bank_path, "空\n")
	_check(not quiz.load_bank(bank_path) and not quiz.next_question(), "Empty filtered bank must fail safely")
	_check(not quiz.load_bank(path + ".missing-bank"), "Missing bank must fail safely")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bank_path))
	var state = StateScript.new()
	state.save_path = path
	state.next_work_question()
	var money_before: int = state.money
	var inventory_before: Dictionary = state.inventory.duplicate(true)
	state.work_quiz.idiom = "照功行赏"
	state.work_quiz.question = "□功行赏"
	state.work_quiz.missing_index = 0
	state.work_quiz.answered = false
	var answer: String = "论"
	_check(state.submit_work_answer(" " + answer + "多余字 ").contains("回答正确"), "Alternate correct idiom must award money, preserving first-character input")
	_check(state.money == money_before + 5 and state.inventory == inventory_before, "Correct answer must add exactly five without consuming goods")
	state.submit_work_answer(answer)
	_check(state.money == money_before + 5, "Same question must reward only once")
	var restored = StateScript.new()
	restored.save_path = path
	_check(restored.load_game() and restored.money == money_before + 5, "Work earnings must persist")
	restored.free()
	state.next_work_question()
	var complete_idiom: String = state.work_quiz.idiom
	var wrong: String = state.submit_work_answer("？")
	_check(wrong.contains(complete_idiom) and state.money == money_before + 5, "Wrong answer reveals idiom without penalty")
	state.next_work_question()
	_check(state.submit_work_answer("   ").contains("什么也没填") and state.work_quiz.answered, "Empty input ends attempt without reward like Java")
	_check(state.money == money_before + 5, "Empty answer must not change money")
	state.next_work_question()
	state.load_blocked = true
	state.submit_work_answer(state.work_quiz.idiom.substr(state.work_quiz.missing_index, 1))
	_check(not state.work_quiz.answered and state.money == money_before + 5, "Bad-save lock must block rewards")
	state.load_blocked = false
	state.money = 1000000000
	state.submit_work_answer(state.work_quiz.idiom.substr(state.work_quiz.missing_index, 1))
	_check(state.money == 1000000000, "Work must respect saved money upper bound")
	state.money = 20
	state.save_path = "res://.godot/missing_%d/work.json" % OS.get_process_id()
	var failed: String = state.submit_work_answer(state.work_quiz.idiom.substr(state.work_quiz.missing_index, 1))
	_check(failed.contains("保存失败") and state.money == 25 and state.work_quiz.answered, "Failed save must report session reward and prevent double claims")
	state.free()


func _test_training() -> void:
	var game = load("res://scripts/letter_mole_game.gd").new()
	game.start()
	_check(game.mode == "running" and game.remaining == 30.0, "Round starts with thirty seconds")
	_check(game.slot >= 0 and game.slot < 9 and game.target.length() == 1, "Spawn must choose one valid letter and hole")
	_check(game.press_letter(game.target) == "ignored", "Appearance animation must not penalize early input")
	game.advance(0.5)
	var target: String = game.target
	var wrong: String = "B" if target == "A" else "A"
	_check(game.press_letter(wrong) == "wrong" and game.mistakes == 1 and game.target == target, "Wrong input must not remove target")
	_check(game.press_letter(target.to_lower()) == "hit" and game.hits == 1, "Matching key must hit regardless of case")
	_check(game.press_letter(target) == "ignored" and game.hits == 1, "Cleared target must not score twice")
	_check(game.accuracy() == 50, "Accuracy must reflect hits and wrong keys")
	game.advance(0.4)
	var paused_target: String = game.target
	var paused_time: float = game.remaining
	game.pause()
	game.advance(10.0)
	_check(game.target == paused_target and game.remaining == paused_time, "Pause must freeze targets and round time")
	_check(game.press_letter(paused_target) == "ignored", "Paused keys must be ignored")
	game.resume()
	_check(game.advance(3.5) == "miss" and game.misses == 1, "Expired mole must count as missed")
	game.advance(0.4)
	game.remaining = 0.1
	_check(game.advance(0.2) == "finished" and game.target.is_empty(), "Round expiry must finish and clear target")
	game.press_letter("A")
	_check(game.hits == 1, "Finished round must ignore input")
	game.start()
	_check(game.hits == 0 and game.mistakes == 0 and game.misses == 0 and game.remaining == 30.0, "Restart must reset all round state")
	game.finish()
	_check(game.mode == "finished", "Manual finish must stop the round")


func _test_play(path: String) -> void:
	var state = StateScript.new()
	state.save_path = path
	var before: Dictionary = state.to_save_data()
	_check(state.play_with_ball().contains("没有球"), "No ball should explain why play is unavailable")
	_check(state.excitement == 2, "No ball must leave excitement unchanged")
	state.inventory["ball"] = 3
	state.play_with_ball()
	_check(state.excitement == 3 and state.inventory["ball"] == 2, "Play adds one excitement and consumes one ball")
	_check(state.money == before["resources"]["money"] and state.satiety == before["pet"]["satiety"] and state.hydration == before["pet"]["hydration"] and state.affection == before["pet"]["affection"], "Play must not change unrelated fields")
	var restored = StateScript.new()
	restored.save_path = path
	_check(restored.load_game() and restored.excitement == 3 and restored.inventory["ball"] == 2, "Play must persist")
	restored.free()
	state.play_with_ball()
	var full_result: String = state.play_with_ball()
	_check(state.excitement == 4 and state.inventory["ball"] == 0, "Full excitement must still consume a ball like Java")
	_check(full_result.contains("还是消耗"), "Full excitement feedback must explain consumption")
	var full_save: String = FileAccess.get_file_as_string(path)
	state.play_with_ball()
	_check(FileAccess.get_file_as_string(path) == full_save, "No-ball rejection must not rewrite save")
	for old_version in [1, 2, 3]:
		var legacy: Dictionary = state.to_save_data()
		legacy["version"] = old_version
		legacy["pet"].erase("excitement")
		if old_version < 3:
			legacy["pet"].erase("affection")
		if old_version < 2:
			legacy["pet"].erase("hydration")
		var legacy_text: String = JSON.stringify(legacy)
		_write(path, legacy_text)
		_check(state.load_game() and state.excitement == 2, "Old saves must receive default excitement")
		_check(state.money == before["resources"]["money"] and state.inventory["cat_food"] == before["resources"]["inventory"]["cat_food"], "Old progress must survive migration")
		_check(FileAccess.get_file_as_string(path) == legacy_text, "Migration must not overwrite during load")
		state.inventory["ball"] = 1
		state.play_with_ball()
		_check(FileAccess.get_file_as_string(path + ".bak") == legacy_text, "First upgraded save must preserve backup")
	for invalid_value in [-1000000001, 5, 1.5, "2", true, null]:
		var bad: Dictionary = state.to_save_data()
		bad["pet"]["excitement"] = invalid_value
		_write(path, JSON.stringify(bad))
		_check(not state.load_game() and state.excitement == 3, "Invalid excitement must reject entire save")
		state.inventory["ball"] = 1
		state.play_with_ball()
		_check(state.inventory["ball"] == 1 and not state.save_game(), "Bad-save lock must prevent play and writing")
	var missing: Dictionary = state.to_save_data()
	missing["pet"].erase("excitement")
	_write(path, JSON.stringify(missing))
	_check(not state.load_game(), "Current format must require excitement")
	state.load_blocked = false
	state.save_path = "res://.godot/missing_%d/play.json" % OS.get_process_id()
	_check(state.play_with_ball().contains("保存失败") and state.excitement == 4 and state.inventory["ball"] == 0, "Save failure must keep session action and report error")
	state.free()


func _test_affection(path: String) -> void:
	var state = StateScript.new()
	state.save_path = path
	var before: Dictionary = state.to_save_data()
	state.pet_cat()
	_check(state.affection == 3, "Petting adds one affection")
	_check(state.money == before["resources"]["money"] and state.inventory == before["resources"]["inventory"], "Petting costs no resources")
	_check(state.satiety == before["pet"]["satiety"] and state.hydration == before["pet"]["hydration"], "Petting must leave other needs unchanged")
	var restored = StateScript.new()
	restored.save_path = path
	_check(restored.load_game() and restored.affection == 3, "Affection must survive reload")
	restored.free()
	state.pet_cat()
	var full_save: String = FileAccess.get_file_as_string(path)
	state.pet_cat()
	_check(state.affection == 4 and FileAccess.get_file_as_string(path) == full_save, "Full affection must neither increase nor rewrite the save")
	for old_version in [1, 2]:
		var legacy: Dictionary = state.to_save_data()
		legacy["version"] = old_version
		legacy["pet"].erase("affection")
		if old_version == 1:
			legacy["pet"].erase("hydration")
		var old_text: String = JSON.stringify(legacy)
		_write(path, old_text)
		_check(state.load_game() and state.affection == 2, "Older saves should gain default affection")
		_check(state.money == before["resources"]["money"] and state.inventory == before["resources"]["inventory"], "Migration must preserve resources")
		_check(FileAccess.get_file_as_string(path) == old_text, "Migration load must preserve old file")
		state.pet_cat()
		_check(FileAccess.get_file_as_string(path + ".bak") == old_text, "First new save must back up old format")
	for invalid_value in [-1000000001, 5, 1.5, "2", true, null]:
		var bad: Dictionary = state.to_save_data()
		bad["pet"]["affection"] = invalid_value
		_write(path, JSON.stringify(bad))
		_check(not state.load_game() and state.affection == 3, "Invalid affection must reject entire save")
		state.pet_cat()
		_check(state.affection == 3 and not state.save_game(), "Bad-save lock must block petting and save")
	var missing: Dictionary = state.to_save_data()
	missing["pet"].erase("affection")
	_write(path, JSON.stringify(missing))
	_check(not state.load_game(), "Current format must require affection")
	state.load_blocked = false
	state.save_path = "res://.godot/missing_%d/pet.json" % OS.get_process_id()
	_check(state.pet_cat().contains("保存失败") and state.affection == 4, "Failed save should report error and retain session action")
	state.free()


func _test_drinks(path: String) -> void:
	var state = StateScript.new()
	state.save_path = path
	var initial_money: int = state.money
	var initial_inventory: Dictionary = state.inventory.duplicate(true)
	state.drink_water()
	_check(state.hydration == 3 and state.satiety == 3, "Water restores hydration only")
	_check(state.money == initial_money and state.inventory == initial_inventory, "Water must be free and consume no items")
	state.drink_water()
	var full_water_save: String = FileAccess.get_file_as_string(path)
	state.drink_water()
	_check(state.hydration == 4, "Water caps at four")
	_check(FileAccess.get_file_as_string(path) == full_water_save, "Full hydration must not rewrite save")
	for stats in [[3, 2, 4, 3], [6, 2, 6, 3], [3, 4, 4, 4], [5, 3, 6, 4]]:
		state.satiety = stats[0]
		state.hydration = stats[1]
		state.inventory["milk"] = 1
		var result: String = state.feed_milk()
		_check(state.satiety == stats[2] and state.hydration == stats[3], "Milk must restore each stat independently")
		_check(state.inventory["milk"] == 0 and state.money == initial_money, "Milk consumes exactly one bottle without charging money")
		_check(result.contains("饱食度 +%d" % (stats[2] - stats[0])) and result.contains("口渴度 +%d" % (stats[3] - stats[1])), "Milk should report actual gains")
		var reopened = StateScript.new()
		reopened.save_path = path
		_check(reopened.load_game() and reopened.hydration == stats[3] and reopened.inventory["milk"] == 0, "Milk and hydration must persist")
		reopened.free()
	state.inventory["milk"] = 2
	state.feed_milk()
	_check(state.inventory["milk"] == 2, "Both full stats must not consume milk")
	state.satiety = 3
	state.hydration = 2
	state.inventory["milk"] = 0
	_check(state.feed_milk().contains("用完"), "Empty milk should explain rejection")
	_check(state.satiety == 3 and state.hydration == 2, "Empty milk must change neither stat")
	state.inventory["milk"] = 1
	state.load_blocked = true
	state.drink_water()
	state.feed_milk()
	_check(state.satiety == 3 and state.hydration == 2 and state.inventory["milk"] == 1, "Bad-save lock must block drinks")
	state.load_blocked = false
	# Version 1 migration must preserve player progress and keep original file intact.
	var legacy: Dictionary = state.to_save_data()
	legacy["version"] = 1
	legacy["pet"].erase("hydration")
	legacy["pet"]["name"] = "旧存档小猫"
	legacy["resources"]["money"] = 11
	legacy["resources"]["inventory"]["super_food"] = 7
	var legacy_text: String = JSON.stringify(legacy)
	_write(path, legacy_text)
	state.hydration = 0
	_check(state.load_game() and state.hydration == 2, "Legacy saves should receive default hydration")
	_check(state.pet_name == "旧存档小猫" and state.money == 11 and state.inventory["super_food"] == 7, "Migration must preserve other fields")
	_check(FileAccess.get_file_as_string(path) == legacy_text, "Loading legacy save must not overwrite it")
	state.drink_water()
	var upgraded: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(upgraded["version"] == StateScript.SAVE_VERSION and upgraded["pet"]["hydration"] == 3, "Next action should upgrade the save version")
	_check(FileAccess.get_file_as_string(path + ".bak") == legacy_text, "Legacy save should be backed up on upgrade")
	for invalid_value in [-1000000001, 5, 1.5, "2", true, null]:
		var bad: Dictionary = state.to_save_data()
		bad["pet"]["hydration"] = invalid_value
		_write(path, JSON.stringify(bad))
		_check(not state.load_game() and state.hydration == 3, "Invalid hydration must reject the entire save")
		_check(not state.save_game(), "Invalid hydration file must not be overwritten")
	var missing: Dictionary = state.to_save_data()
	missing["pet"].erase("hydration")
	_write(path, JSON.stringify(missing))
	_check(not state.load_game(), "Version 2 must contain hydration")
	state.load_blocked = false
	state.save_path = "res://.godot/missing_%d/drinks.json" % OS.get_process_id()
	state.hydration = 1
	_check(state.drink_water().contains("保存失败") and state.hydration == 2, "Water must report failed saves and retain session state")
	state.satiety = 3
	state.inventory["milk"] = 1
	_check(state.feed_milk().contains("保存失败") and state.satiety == 4 and state.hydration == 3 and state.inventory["milk"] == 0, "Milk must report failed saves and retain session state")
	state.free()
