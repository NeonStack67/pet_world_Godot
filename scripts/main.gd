extends Control

# The header and menu stay in place; only the central page changes.
@onready var pages: Array[Control] = [
	$Margin/Layout/Room,
	$Margin/Layout/StatusPage,
	$Margin/Layout/InteractionPage,
	$Margin/Layout/ShopPage,
	$Margin/Layout/TrainingPage,
	$Margin/Layout/WorkPage,
	$Margin/Layout/SettingsPage,
]
@onready var menu_buttons: Array[Button] = [
	$Margin/Layout/MenuBar/ActivityButton,
	$Margin/Layout/MenuBar/StatusButton,
	$Margin/Layout/MenuBar/InteractionButton,
	$Margin/Layout/MenuBar/ShopButton,
	$Margin/Layout/MenuBar/TrainingButton,
	$Margin/Layout/MenuBar/WorkButton,
	$Margin/Layout/MenuBar/SettingsButton,
]
@onready var work_content: VBoxContainer = $Margin/Layout/WorkPage/Content/Center/Message


var readopt_dialog: ConfirmationDialog
var readopt_name: LineEdit
var quiet_dialog: AcceptDialog
var testimony_dialog: AcceptDialog


func _ready() -> void:
	quiet_dialog = _make_reading_dialog("安静片刻", "res://resources/quiet_moment.txt", "回到房间")
	testimony_dialog = _make_reading_dialog("作者见证", "res://resources/author_testimony.txt", "关闭")
	$Margin/Layout/Room/FaithMark.quiet_requested.connect(_open_quiet_moment)
	$Margin/Layout/SettingsPage/Content/Title/TestimonyButton.pressed.connect(_open_testimony)
	readopt_dialog = ConfirmationDialog.new()
	readopt_dialog.title = "重新领养"
	readopt_dialog.ok_button_text = "确认领养"
	readopt_dialog.cancel_button_text = "暂不领养"
	var content := VBoxContainer.new()
	var explanation := Label.new()
	explanation.text = "金钱和物品库存保留。\n新猫状态全满；天数、训练度、训练机会和排泄物重置。\n请给新猫起名（留空使用 Niko）："
	content.add_child(explanation)
	readopt_name = LineEdit.new()
	readopt_name.max_length = 40
	readopt_name.placeholder_text = "Niko"
	content.add_child(readopt_name)
	readopt_dialog.add_child(content)
	add_child(readopt_dialog)
	readopt_dialog.confirmed.connect(_confirm_readopt)
	$Margin/Layout/Room/Content/PetCenter/Pet/ReadoptButton.pressed.connect(_ask_readopt)
	$Margin/Layout/Room/Content/PetCenter/Pet/NoticeButton.pressed.connect(_post_notice)
	for index in range(menu_buttons.size()):
		menu_buttons[index].pressed.connect(_show_page.bind(index))
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/FeedButton.pressed.connect(_feed)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/SuperFeedButton.pressed.connect(_feed_super)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/WaterButton.pressed.connect(_drink_water)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/MilkButton.pressed.connect(_feed_milk)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/PetButton.pressed.connect(_pet_cat)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/PlayButton.pressed.connect(_play)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/FishButton.pressed.connect(_feed_fish)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/BathButton.pressed.connect(_bathe)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/CleanButton.pressed.connect(_clean)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/TreatButton.pressed.connect(_treat)
	$Margin/Layout/SettingsPage/Content/Center/Message/SaveButton.pressed.connect(_save)
	$Margin/Layout/SettingsPage/Content/Center/Message/LoadButton.pressed.connect(_load_save)
	work_content.get_node("Actions/SubmitButton").pressed.connect(_submit_work)
	work_content.get_node("Answer").text_submitted.connect(_submit_work)
	work_content.get_node("Actions/NextButton").pressed.connect(_next_work)
	for item_key in GameState.ITEM_KEYS:
		var row: Node = $Margin/Layout/ShopPage/Content/Products/Rows.get_node(item_key)
		row.get_node("BuyButton").pressed.connect(_buy.bind(item_key))
	GameState.changed.connect(_refresh_data)
	GameState.clock_changed.connect(_refresh_clock)
	_refresh_data()
	_show_page(0)


func _show_page(selected_index: int) -> void:
	if selected_index != 4:
		$Margin/Layout/TrainingPage/Game.leave_page()
	for index in range(pages.size()):
		pages[index].visible = index == selected_index
		menu_buttons[index].set_pressed_no_signal(index == selected_index)
	if selected_index == 5:
		if GameState.work_quiz.question.is_empty():
			_next_work()
		if not GameState.load_blocked and not GameState.work_quiz.answered:
			work_content.get_node("Answer").grab_focus()
	_refresh_data()


func _refresh_clock() -> void:
	$Margin/Layout/Header/Row/Clock.text = GameState.clock_text()


func _refresh_data() -> void:
	_refresh_clock()
	$Margin/Layout/Room/Content/PetCenter/Pet/Name.text = GameState.pet_name
	$Margin/Layout/StatusPage/Content/Center/Message/Heading.text = GameState.pet_name
	$Margin/Layout/StatusPage/Content/Center/Message/Description.text = (
		"健康状态：%s    天使猫：%d\n饱食度：%d / %d\n口渴度：%d / %d（越高越不渴）\n亲密度：%d / %d\n兴奋度：%d / %d\n清洁度：%d / %d    排泄物：%d / %d（达到 4 需打扫）\n金钱：%d    训练机会：%d 次    训练度：%d / 999\n猫粮：%d    超级猫粮：%d\n牛奶：%d    鱼：%d    玩具球：%d"
		% [GameState.illness_status(), GameState.angel_count, GameState.satiety, GameState.MAX_SATIETY,
		GameState.hydration, GameState.MAX_HYDRATION,
		GameState.affection, GameState.MAX_AFFECTION,
		GameState.excitement, GameState.MAX_EXCITEMENT, GameState.cleanliness, GameState.MAX_CLEANLINESS,
		GameState.poop_count, GameState.CLEANING_THRESHOLD,
		GameState.money, GameState.training_tickets, GameState.training_level,
		GameState.inventory["cat_food"], GameState.inventory["super_food"],
		GameState.inventory["milk"], GameState.inventory["fish"], GameState.inventory["ball"]]
	)
	$Margin/Layout/InteractionPage/Content/Center/Message/Description.text = (
		"饱食度：%d / %d    口渴度：%d / %d    亲密度：%d / %d    清洁度：%d / %d    排泄物：%d / %d\n兴奋度：%d / %d    玩具球：%d 个（满兴奋度仍消耗）    鱼：%d 条    训练机会：%d 次\n猫粮：%d 份（+1）    超级猫粮：%d 份（+2）    牛奶：%d 份（饱食度和口渴度各 +1）"
		% [GameState.satiety, GameState.MAX_SATIETY,
		GameState.hydration, GameState.MAX_HYDRATION,
		GameState.affection, GameState.MAX_AFFECTION,
		GameState.cleanliness, GameState.MAX_CLEANLINESS, GameState.poop_count, GameState.CLEANING_THRESHOLD,
		GameState.excitement, GameState.MAX_EXCITEMENT, GameState.inventory["ball"], GameState.inventory["fish"], GameState.training_tickets,
		GameState.inventory["cat_food"], GameState.inventory["super_food"], GameState.inventory["milk"]]
	)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/FeedButton.disabled = (GameState.load_blocked or GameState.is_dead() or GameState.is_ascended)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/SuperFeedButton.disabled = (GameState.load_blocked or GameState.is_dead() or GameState.is_ascended)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/WaterButton.disabled = (GameState.load_blocked or GameState.is_dead() or GameState.is_ascended)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/MilkButton.disabled = (GameState.load_blocked or GameState.is_dead() or GameState.is_ascended)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/PetButton.disabled = (GameState.load_blocked or GameState.is_dead() or GameState.is_ascended)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/PlayButton.disabled = (GameState.load_blocked or GameState.is_dead() or GameState.is_ascended)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/FishButton.disabled = (GameState.load_blocked or GameState.is_dead() or GameState.is_ascended)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/BathButton.disabled = (GameState.load_blocked or GameState.is_dead() or GameState.is_ascended)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/CleanButton.disabled = (GameState.load_blocked or GameState.is_dead() or GameState.is_ascended)
	$Margin/Layout/InteractionPage/Content/Center/Message/ActionsScroll/Actions/TreatButton.disabled = (GameState.load_blocked or GameState.is_dead() or GameState.is_ascended)
	$Margin/Layout/InteractionPage/Content/Center/Message/Heading.text = "照顾与互动 · " + GameState.illness_status()
	$Margin/Layout/ShopPage/Content/Balance.text = "当前金钱：%d 元" % GameState.money
	for item_key in GameState.ITEM_KEYS:
		var row: Node = $Margin/Layout/ShopPage/Content/Products/Rows.get_node(item_key)
		var item: Dictionary = GameState.SHOP_ITEMS[item_key]
		row.get_node("ItemName").text = item["name"]
		row.get_node("Price").text = "%d 元 / 件" % int(item["price"])
		row.get_node("Owned").text = "已有：%d" % int(GameState.inventory[item_key])
		row.get_node("BuyButton").disabled = (GameState.load_blocked or GameState.is_dead())
	$Margin/Layout/SettingsPage/Content/Center/Message/Description.text = (
		GameState.storage_message + "\n真实时间每 3 小时：四项属性各 -1，清洁度 -6；离线也结算。\n" + GameState.time_message + "\n\n存档位置：\n" + ProjectSettings.globalize_path(GameState.save_path)
	)
	var health: String = GameState.health_message()
	$Margin/Layout/PrototypeNote.text = health if not health.is_empty() else GameState.storage_message
	var health_color: Color = Color(1.0, 0.35, 0.35) if GameState.is_dead() else Color(1.0, 0.75, 0.25)
	$Margin/Layout/PrototypeNote.add_theme_color_override("font_color", health_color if not health.is_empty() else Color(0.65, 0.65, 0.7))
	$Margin/Layout/Header/Row/Title.text = "Pet World · 已死亡" if GameState.is_dead() else ("Pet World · 天堂修行" if GameState.is_ascended else ("Pet World · 生病" if GameState.is_sick else ("Pet World · 警告" if not health.is_empty() else "Pet World")))
	$Margin/Layout/Header/Row/Title.tooltip_text = health
	$Margin/Layout/Room/Content/PetCenter/Pet/Activity.text = health if not health.is_empty() else "正在房间里悠闲地休息……"
	$Margin/Layout/Room/Content/PetCenter/Pet/Activity.visible = not GameState.is_dead()
	$Margin/Layout/Room/Content/PetCenter/Pet/ReadoptButton.visible = GameState.is_dead()
	$Margin/Layout/Room/Content/PetCenter/Pet/ReadoptButton.disabled = GameState.load_blocked
	$Margin/Layout/Room/Content/PetCenter/Pet/Portrait.visible = not GameState.is_ascended
	$Margin/Layout/Room/Content/PetCenter/Pet/HeavenlySymbol.visible = GameState.is_ascended
	$Margin/Layout/Room/Content/PetCenter/Pet/NoticeButton.visible = GameState.is_ascended
	$Margin/Layout/Room/Content/PetCenter/Pet/NoticeButton.disabled = GameState.load_blocked or GameState.last_notice_date >= Time.get_date_string_from_system()
	if GameState.is_ascended:
		$Margin/Layout/Room/Content/Caption.text = "满月飞升 · 每日张贴一次，连续七天迎接回归；断一天重新计数。"
	elif GameState.ascension_count > 0:
		$Margin/Layout/Room/Content/Caption.text = "已达成满月飞升 %d 次 · 天使猫：%d。所有猫都可修行，信仰标志仅作装饰。" % [GameState.ascension_count, GameState.angel_count]
	$Margin/Layout/Room/Content/PetCenter/Pet/Portrait.modulate = Color(0.45, 0.45, 0.45) if GameState.is_dead() else Color.WHITE
	$Margin/Layout/WorkPage/Content/Balance.text = "当前金钱：%d 元" % GameState.money
	work_content.get_node("Question").text = GameState.work_quiz.question if not GameState.work_quiz.question.is_empty() else "等待出题"
	var answer_enabled: bool = not (GameState.load_blocked or GameState.is_dead()) and not GameState.work_quiz.answered and not GameState.work_quiz.question.is_empty()
	work_content.get_node("Answer").editable = answer_enabled
	work_content.get_node("Actions/SubmitButton").disabled = not answer_enabled
	work_content.get_node("Actions/NextButton").disabled = (GameState.load_blocked or GameState.is_dead())


func _feed() -> void:
	$Margin/Layout/InteractionPage/Content/Center/Message/Feedback.text = GameState.feed_cat_food()
	_refresh_data()


func _feed_super() -> void:
	$Margin/Layout/InteractionPage/Content/Center/Message/Feedback.text = GameState.feed_super_food()
	_refresh_data()


func _drink_water() -> void:
	$Margin/Layout/InteractionPage/Content/Center/Message/Feedback.text = GameState.drink_water()
	_refresh_data()


func _feed_milk() -> void:
	$Margin/Layout/InteractionPage/Content/Center/Message/Feedback.text = GameState.feed_milk()
	_refresh_data()


func _pet_cat() -> void:
	$Margin/Layout/InteractionPage/Content/Center/Message/Feedback.text = GameState.pet_cat()
	_refresh_data()


func _play() -> void:
	$Margin/Layout/InteractionPage/Content/Center/Message/Feedback.text = GameState.play_with_ball()
	_refresh_data()


func _feed_fish() -> void:
	$Margin/Layout/InteractionPage/Content/Center/Message/Feedback.text = GameState.feed_fish()
	_refresh_data()


func _bathe() -> void:
	$Margin/Layout/InteractionPage/Content/Center/Message/Feedback.text = GameState.bathe_cat()
	_refresh_data()


func _clean() -> void:
	$Margin/Layout/InteractionPage/Content/Center/Message/Feedback.text = GameState.clean_room()
	_refresh_data()


func _save() -> void:
	GameState.save_game()
	_refresh_data()


func _buy(item_key: String) -> void:
	$Margin/Layout/ShopPage/Content/Feedback.text = GameState.buy_item(item_key)
	_refresh_data()


func _next_work() -> void:
	work_content.get_node("Answer").text = ""
	work_content.get_node("Feedback").text = GameState.next_work_question()
	_refresh_data()
	if pages[5].visible and not GameState.load_blocked and not GameState.work_quiz.answered:
		work_content.get_node("Answer").grab_focus()


func _submit_work(_input: String = "") -> void:
	work_content.get_node("Feedback").text = GameState.submit_work_answer(work_content.get_node("Answer").text)
	_refresh_data()


func _load_save() -> void:
	GameState.load_game()
	$Margin/Layout/InteractionPage/Content/Center/Message/Feedback.text = ""
	$Margin/Layout/ShopPage/Content/Feedback.text = ""
	_refresh_data()


func _ask_readopt() -> void:
	if GameState.load_blocked or not GameState.is_dead():
		return
	readopt_name.text = ""
	readopt_dialog.popup_centered(Vector2i(680, 190))
	readopt_name.grab_focus()


func _confirm_readopt() -> void:
	var result: String = GameState.readopt_pet(readopt_name.text)
	$Margin/Layout/Room/Content/Caption.text = result
	if not GameState.is_dead() and not GameState.load_blocked:
		$Margin/Layout/InteractionPage/Content/Center/Message/Feedback.text = "新猫已到家，可以开始照顾了。"
		$Margin/Layout/ShopPage/Content/Feedback.text = "金钱与库存已保留。"
		work_content.get_node("Answer").text = ""
		work_content.get_node("Feedback").text = "请选择题目开始打工。"
		_show_page(0)
	_refresh_data()


func _treat() -> void:
	$Margin/Layout/InteractionPage/Content/Center/Message/Feedback.text = GameState.treat_cat()
	_refresh_data()


func _post_notice() -> void:
	var was_ascended: bool = GameState.is_ascended
	var result: String = GameState.post_notice()
	$Margin/Layout/Room/Content/Caption.text = result
	_refresh_data()
	$Margin/Layout/Room/Content/Caption.text = result
	if was_ascended and not GameState.is_ascended and not GameState.load_blocked:
		_open_testimony()


func _make_reading_dialog(title_text: String, resource_path: String, close_text: String) -> AcceptDialog:
	var dialog := AcceptDialog.new()
	dialog.title = title_text
	dialog.ok_button_text = close_text
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(600, 290)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var body := Label.new()
	body.name = "Body"
	body.custom_minimum_size = Vector2(600, 0)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 18)
	body.text = FileAccess.get_file_as_string(resource_path).strip_edges()
	scroll.add_child(body)
	dialog.add_child(scroll)
	add_child(dialog)
	return dialog


func _open_quiet_moment() -> void:
	quiet_dialog.popup_centered(Vector2i(650, 390))


func _open_testimony() -> void:
	testimony_dialog.popup_centered(Vector2i(650, 440))
