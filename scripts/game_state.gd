extends Node

signal changed
signal clock_changed

const SAVE_VERSION: int = 11
const ASCENSION_DAY: int = 31
const NOTICE_DAYS: int = 7
const SICKNESS_SECONDS: int = 3 * 60 * 60
const TREATMENT_COST: int = 20
const MIN_PET_VALUE: int = -1000000000
# terminal-neko Timekeeper.decayBy3Hours / CatConditionFile.degrade.
const DECAY_SECONDS: int = 3 * 60 * 60
const MAX_TIMESTAMP: int = 253402300799
const CLEANING_THRESHOLD: int = 4
const MAX_CLEANLINESS: int = 48
const BATH_GAIN: int = 24
const MAX_TRAINING_LEVEL: int = 999
const MAX_SATIETY: int = 6
const MAX_HYDRATION: int = 4
const DEFAULT_HYDRATION: int = 2
const MAX_AFFECTION: int = 4
const DEFAULT_AFFECTION: int = 2
const MAX_EXCITEMENT: int = 4
const DEFAULT_EXCITEMENT: int = 2
const WorkQuiz = preload("res://scripts/idiom_work.gd")
const ITEM_KEYS: Array[String] = ["cat_food", "super_food", "milk", "fish", "ball"]
# Prices and one-item purchases match terminal-neko Main.java::doShopping().
const SHOP_ITEMS: Dictionary = {
	"cat_food": {"name": "猫粮", "price": 5},
	"super_food": {"name": "超级猫粮", "price": 9},
	"milk": {"name": "牛奶", "price": 7},
	"fish": {"name": "鱼", "price": 15},
	"ball": {"name": "球", "price": 8},
}

# All pages read this one shared state. Only plain data goes into JSON.
var pet_name: String = "Niko"
var satiety: int = 3
var hydration: int = DEFAULT_HYDRATION
var affection: int = DEFAULT_AFFECTION
var excitement: int = DEFAULT_EXCITEMENT
var cleanliness: int = MAX_CLEANLINESS
var poop_count: int = 0
var dirty_since_unix: int = 0
var is_sick: bool = false
var is_ascended: bool = false
var notice_days: int = 0
var last_notice_date: String = ""
var angel_count: int = 0
var ascension_count: int = 0
# Real-time checkpoints are independent of feeding and manual saves.
var last_decay_unix: int = int(Time.get_unix_time_from_system())
var last_date: String = Time.get_date_string_from_system()
var day_count: int = 1
var _clock_elapsed: float = 0.0
var _clock_needs_save: bool = false
var time_message: String = ""
var money: int = 20
var inventory: Dictionary = {
	"cat_food": 5, "super_food": 0, "milk": 0, "fish": 0, "ball": 0,
}
var save_path: String = "user://save.json"
var storage_message: String = ""
var load_blocked: bool = false
var work_quiz = WorkQuiz.new()
var training_tickets: int = 0
var training_level: int = 0
var last_fish_date: String = ""
# A running minigame is not restored after loading or restarting.
var training_active: bool = false


func _ready() -> void:
	if FileAccess.file_exists(save_path):
		load_game()
		if _clock_needs_save and not load_blocked:
			_clock_needs_save = not save_game()
	else:
		save_game()


func _process(delta: float) -> void:
	_clock_elapsed += delta
	if _clock_elapsed < 1.0:
		return
	_clock_elapsed = 0.0
	sync_time()
	clock_changed.emit()


func clock_text() -> String:
	return "第 %d 天 · %s" % [day_count, Time.get_time_string_from_system().left(5)]


# Explicit arguments make real hours and offline settlement testable without waiting.
func sync_time(now_unix: int = -1, today: String = "") -> int:
	if load_blocked:
		return 0
	if now_unix < 0:
		now_unix = int(Time.get_unix_time_from_system())
	if today.is_empty():
		today = Time.get_date_string_from_system()
	if is_ascended:
		if _clock_needs_save:
			_clock_needs_save = not save_game()
			changed.emit()
		return 0
	# Only settle time before the qualifying local midnight. A long absence
	# must not deduct time spent in heaven, or bypass death before ascension.
	var settle_until: int = now_unix
	var projected_day: int = day_count
	if today > last_date:
		projected_day += int((Time.get_unix_time_from_datetime_string(today) - Time.get_unix_time_from_datetime_string(last_date)) / 86400)
	if day_count < ASCENSION_DAY and projected_day >= ASCENSION_DAY:
		var threshold_midnight: int = Time.get_unix_time_from_datetime_string(last_date) + (ASCENSION_DAY - day_count) * 86400 - int(Time.get_time_zone_from_system()["bias"]) * 60
		settle_until = mini(now_unix, threshold_midnight)
	var health_changed: bool = _sync_dirty_health(settle_until)
	var days: int = 0
	if today > last_date:
		days = int((Time.get_unix_time_from_datetime_string(today) - Time.get_unix_time_from_datetime_string(last_date)) / 86400)
		day_count = mini(10000000, day_count + days)
		last_date = today
	# Never move checkpoints backwards when the computer clock is changed.
	var steps: int = maxi(0, int((settle_until - last_decay_unix) / DECAY_SECONDS))
	if is_dead():
		steps = 0
	if steps > 0:
		satiety = maxi(MIN_PET_VALUE, satiety - steps)
		hydration = maxi(MIN_PET_VALUE, hydration - steps)
		affection = maxi(MIN_PET_VALUE, affection - steps)
		excitement = maxi(MIN_PET_VALUE, excitement - steps)
		cleanliness = maxi(MIN_PET_VALUE, cleanliness - steps * 6)
		last_decay_unix += steps * DECAY_SECONDS
		time_message = "已结算 %d 个三小时周期：饱食度、口渴度、亲密度、兴奋度各 -%d，清洁度 -%d；到 0 警告，低于 0 死亡。" % [steps, steps, steps * 6]
	if is_dead():
		training_active = false
	var ascended_now: bool = day_count >= ASCENSION_DAY and not is_dead()
	if ascended_now:
		is_ascended = true
		day_count = ASCENSION_DAY
		last_date = today
		notice_days = 0
		last_notice_date = ""
		angel_count = mini(1000000, angel_count + 1)
		ascension_count = mini(1000000, ascension_count + 1)
		training_active = false
		time_message = "达成“满月飞升”：获得 1 只天使猫。修行期间暂停衰减，请连续七天张贴寻猫启事。"
	if steps > 0 or days > 0 or health_changed or ascended_now or _clock_needs_save:
		_clock_needs_save = not save_game()
		changed.emit()
	return steps


# This timer starts at the dirty threshold, independently of attribute decay.
func _sync_dirty_health(now_unix: int) -> bool:
	if not environment_dirty():
		if dirty_since_unix != 0:
			dirty_since_unix = 0
			return true
		return false
	if is_dead():
		return false
	if dirty_since_unix == 0:
		dirty_since_unix = now_unix
		return true
	if not is_sick and now_unix - dirty_since_unix >= SICKNESS_SECONDS:
		is_sick = true
		return true
	return false


func _add_waste(amount: int) -> void:
	var was_dirty: bool = environment_dirty()
	poop_count += amount
	if not was_dirty and environment_dirty():
		dirty_since_unix = int(Time.get_unix_time_from_system())


func illness_status() -> String:
	if is_ascended:
		return "天堂修行中"
	if is_dead():
		return "已死亡"
	if is_sick:
		return "生病（需治疗）"
	if environment_dirty():
		return "健康（猫砂盆脏乱中，三小时内打扫）"
	return "健康"


# Death is derived from the saved attributes, so loading cannot lose the outcome.
func vital_values() -> Dictionary:
	return {"饱食度": satiety, "口渴度": hydration, "亲密度": affection, "兴奋度": excitement, "清洁度": cleanliness}


func is_dead() -> bool:
	for value in vital_values().values():
		if int(value) < 0:
			return true
	return false


func health_message() -> String:
	if is_ascended:
		return heaven_message()
	var negative: PackedStringArray = []
	var zero: PackedStringArray = []
	for label in vital_values():
		var value: int = int(vital_values()[label])
		if value < 0:
			negative.append(label)
		elif value == 0:
			zero.append(label)
	if not negative.is_empty():
		return "%s 已死亡：%s低于 0。本局已结束。" % [pet_name, "、".join(negative)]
	var illness: String = "%s 已生病，请到宠物互动点击“治疗”（%d 元）。" % [pet_name, TREATMENT_COST] if is_sick else ""
	if not zero.is_empty():
		return illness + "警告：%s已到 0，请及时照顾；低于 0 将死亡。" % "、".join(zero)
	return illness


func feed_cat_food() -> String:
	return _feed_food("cat_food", 1)


func feed_super_food() -> String:
	return _feed_food("super_food", 2)


func _feed_food(item_key: String, gain: int) -> String:
	sync_time()
	if is_ascended:
		return heaven_message()
	if is_dead():
		return health_message()
	if load_blocked:
		return "存档未能读取，暂时不能喂食。请先检查设置页的提示。"
	if environment_dirty():
		return cleaning_required_message()
	var item_name: String = SHOP_ITEMS[item_key]["name"]
	if int(inventory[item_key]) <= 0:
		return "%s已经用完了，请先到商店补货。没有进行喂食。" % item_name
	var actual_gain: int = mini(gain, MAX_SATIETY - satiety)
	inventory[item_key] = int(inventory[item_key]) - 1
	satiety += actual_gain
	# Original Java counts the food's nominal gain, only if satiety increased.
	if actual_gain > 0:
		_add_waste(gain)
	var saved: bool = save_game()
	changed.emit()
	var result: String = "喂食成功，饱食度 +%d，%s -1。" % [actual_gain, item_name]
	if actual_gain == 0:
		result = "%s 已经吃饱了，饱食度 +0，但仍消耗了 1 份%s。" % [pet_name, item_name]
	if not saved:
		return result + "自动保存失败，请到设置页重试。"
	return result + "进度已自动保存。"


func pet_cat() -> String:
	sync_time()
	if is_ascended:
		return heaven_message()
	if is_dead():
		return health_message()
	if load_blocked:
		return "存档未能读取，暂时不能爱抚。请先检查设置页的提示。"
	if environment_dirty():
		return cleaning_required_message()
	if affection >= MAX_AFFECTION:
		return "%s 已经很黏你了，亲密度没有再增加。" % pet_name
	affection += 1
	var saved: bool = save_game()
	changed.emit()
	var result: String = "你轻轻地抚摸了%s，它发出满足的呼噜声，亲密度 +1。" % pet_name
	if not saved:
		return result + "自动保存失败，请到设置页重试。"
	return result + "进度已自动保存。"


func play_with_ball() -> String:
	sync_time()
	if is_ascended:
		return heaven_message()
	if is_dead():
		return health_message()
	if load_blocked:
		return "存档未能读取，暂时不能玩耍。请先检查设置页的提示。"
	if is_sick:
		return sickness_restriction_message()
	if environment_dirty():
		return cleaning_required_message()
	if int(inventory["ball"]) <= 0:
		return "已经没有球可以玩了，请先到商店购买。"
	# Java consumes one ball even when excitement is already full.
	inventory["ball"] = int(inventory["ball"]) - 1
	var gain: int = mini(1, MAX_EXCITEMENT - excitement)
	excitement += gain
	var result: String
	if gain > 0:
		result = "你和%s玩了一会儿球，兴奋度 +1，消耗 1 个球。" % pet_name
	else:
		result = "%s 已经非常兴奋了，兴奋度没有再增加，但还是消耗了 1 个球。" % pet_name
	var saved: bool = save_game()
	changed.emit()
	if not saved:
		return result + "自动保存失败，请到设置页重试。"
	return result + "进度已自动保存。"


func bathe_cat() -> String:
	sync_time()
	if is_ascended:
		return heaven_message()
	if is_dead():
		return health_message()
	if load_blocked:
		return "存档未能读取，暂时不能洗澡。请先检查设置页的提示。"
	if environment_dirty():
		return cleaning_required_message()
	if cleanliness >= MAX_CLEANLINESS:
		return "%s 已经非常干净了，清洁度没有再增加。" % pet_name
	var gain: int = mini(BATH_GAIN, MAX_CLEANLINESS - cleanliness)
	cleanliness += gain
	var saved: bool = save_game()
	changed.emit()
	var result: String = "你帮%s洗了个澡，清洁度 +%d（%d / %d）。" % [pet_name, gain, cleanliness, MAX_CLEANLINESS]
	if not saved:
		return result + "自动保存失败，请到设置页重试。"
	return result + "进度已自动保存。"


func environment_dirty() -> bool:
	return poop_count >= CLEANING_THRESHOLD


func cleaning_required_message() -> String:
	return "猫砂盆已有 %d 份排泄物，请先点击“打扫”再照顾宠物或训练。打工和购物仍可使用。" % poop_count


func clean_room() -> String:
	sync_time()
	if is_ascended:
		return heaven_message()
	if is_dead():
		return health_message()
	if load_blocked:
		return "存档未能读取，暂时不能打扫。请先检查设置页的提示。"
	if not environment_dirty():
		return "环境还算干净，暂时不需要大扫除（排泄物 %d / %d）。" % [poop_count, CLEANING_THRESHOLD]
	poop_count = 0
	dirty_since_unix = 0
	var saved: bool = save_game()
	changed.emit()
	var result: String = "你清理了猫砂盆，打扫了房间。排泄物已清零，打扫免费。"
	if is_sick:
		result += "宠物仍在生病，需要点击“治疗”。"
	if not saved:
		return result + "自动保存失败，请到设置页重试。"
	return result + "进度已自动保存。"


func treat_cat() -> String:
	sync_time()
	if is_ascended:
		return heaven_message()
	if load_blocked:
		return "存档未能读取，暂时不能治疗。请先检查设置页的提示。"
	if is_dead():
		return health_message()
	if not is_sick:
		return "%s 很健康，无需治疗，没有扣钱。" % pet_name
	if money < TREATMENT_COST:
		return "治疗需要 %d 元，当前只有 %d 元，金钱不足，没有扣钱。可以先去打工挣钱。" % [TREATMENT_COST, money]
	var previous: Dictionary = {"money": money, "satiety": satiety, "cleanliness": cleanliness, "poop": poop_count, "dirty": dirty_since_unix}
	money -= TREATMENT_COST
	is_sick = false
	poop_count = 0
	dirty_since_unix = 0
	satiety = mini(MAX_SATIETY, satiety + 2)
	cleanliness = MAX_CLEANLINESS
	if not save_game():
		money = int(previous["money"])
		satiety = int(previous["satiety"])
		cleanliness = int(previous["cleanliness"])
		poop_count = int(previous["poop"])
		dirty_since_unix = int(previous["dirty"])
		is_sick = true
		changed.emit()
		return "保存失败，治疗已取消，没有扣钱，原状态保持不变。"
	changed.emit()
	return "治疗成功，花费 %d 元。已恢复健康、清空排泄物、清洁度回满，饱食度 +2（不超过上限）。进度已保存。" % TREATMENT_COST


func drink_water() -> String:
	sync_time()
	if is_ascended:
		return heaven_message()
	if is_dead():
		return health_message()
	if load_blocked:
		return "存档未能读取，暂时不能喝水。请先检查设置页的提示。"
	if environment_dirty():
		return cleaning_required_message()
	if hydration >= MAX_HYDRATION:
		return "%s 已经不渴了，无需喝水。" % pet_name
	hydration += 1
	return _save_drink_result("喝水成功，口渴度 +1（越高越不渴）。喝水免费。")


func feed_milk() -> String:
	sync_time()
	if is_ascended:
		return heaven_message()
	if is_dead():
		return health_message()
	if load_blocked:
		return "存档未能读取，暂时不能喂牛奶。请先检查设置页的提示。"
	if environment_dirty():
		return cleaning_required_message()
	if satiety >= MAX_SATIETY and hydration >= MAX_HYDRATION:
		return "%s 既不饿也不渴，没有消耗牛奶。" % pet_name
	if int(inventory["milk"]) <= 0:
		return "牛奶已经用完了，请先到商店补货。没有进行喂食。"
	var food_gain: int = mini(1, MAX_SATIETY - satiety)
	var water_gain: int = mini(1, MAX_HYDRATION - hydration)
	inventory["milk"] = int(inventory["milk"]) - 1
	satiety += food_gain
	if food_gain > 0:
		_add_waste(1)
	hydration += water_gain
	return _save_drink_result(
		"喂牛奶成功，饱食度 +%d，口渴度 +%d，牛奶 -1。" % [food_gain, water_gain]
	)


func _save_drink_result(result: String) -> String:
	var saved: bool = save_game()
	changed.emit()
	if not saved:
		return result + "自动保存失败，请到设置页重试。"
	return result + "进度已自动保存。"


func buy_item(item_key: String) -> String:
	sync_time()
	if is_dead():
		return health_message()
	if load_blocked:
		return "存档未能读取，暂时不能购买。请先检查设置页的提示。"
	if not SHOP_ITEMS.has(item_key):
		return "商品不存在，没有扣除金钱。"
	var item: Dictionary = SHOP_ITEMS[item_key]
	var price: int = int(item["price"])
	var item_name: String = item["name"]
	if money < price:
		return "金钱不足，购买%s需要 %d 元，当前只有 %d 元。" % [item_name, price, money]
	if int(inventory[item_key]) >= 1000000:
		return "%s库存已达上限，没有扣除金钱。" % item_name
	money -= price
	inventory[item_key] = int(inventory[item_key]) + 1
	var saved: bool = save_game()
	changed.emit()
	if not saved:
		return "已购买 1 件%s，花费 %d 元；自动保存失败，请到设置页重试。" % [item_name, price]
	return "已购买 1 件%s，花费 %d 元。进度已自动保存。" % [item_name, price]


func next_work_question() -> String:
	sync_time()
	if is_dead():
		return health_message()
	if load_blocked:
		return "存档未能读取，暂时不能打工。请先检查设置页的提示。"
	if work_quiz.idioms.is_empty() and not work_quiz.load_bank():
		return work_quiz.bank_error
	if not work_quiz.next_question():
		return "暂时无法出题，请检查成语库。"
	return "请填写缺失的汉字，答对 +5 元；答错不扣钱。"


func submit_work_answer(input: String) -> String:
	sync_time()
	if is_dead():
		return health_message()
	if load_blocked:
		return "存档未能读取，暂时不能打工。请先检查设置页的提示。"
	if money > 1000000000 - WorkQuiz.REWARD:
		return "金钱已接近上限，暂时无法领取打工奖励。"
	var result: Dictionary = work_quiz.check_answer(input)
	if not result["correct"]:
		return result["message"]
	money += WorkQuiz.REWARD
	var saved: bool = save_game()
	changed.emit()
	if not saved:
		return result["message"] + "自动保存失败，请到设置页重试。"
	return result["message"] + "进度已自动保存。"


func feed_fish() -> String:
	sync_time()
	if is_ascended:
		return heaven_message()
	if is_dead():
		return health_message()
	if load_blocked:
		return "存档未能读取，暂时不能喂鱼。请先检查设置页的提示。"
	if environment_dirty():
		return cleaning_required_message()
	if int(inventory["fish"]) <= 0:
		return "没有鱼了，请先到商店购买。"
	var today: String = Time.get_date_string_from_system()
	var grant: bool = last_fish_date.is_empty() or today > last_fish_date
	if grant and training_tickets >= 1000000:
		return "训练机会已达上限，没有消耗鱼。"
	var old_date: String = last_fish_date
	inventory["fish"] = int(inventory["fish"]) - 1
	if grant:
		training_tickets += 1
		last_fish_date = today
	if not save_game():
		inventory["fish"] = int(inventory["fish"]) + 1
		if grant:
			training_tickets -= 1
		last_fish_date = old_date
		changed.emit()
		return "保存失败，本次喂鱼已取消，没有消耗鱼。请到设置页重试保存。"
	changed.emit()
	if grant:
		return "喂了 1 条鱼，获得 1 次训练机会。进度已自动保存。"
	return "喂了 1 条鱼，但今日训练机会已经领过了，没有增加机会。进度已自动保存。"


func sickness_restriction_message() -> String:
	return "%s 正在生病，暂时不能玩耍或训练，请先点击“治疗”（%d 元）。" % [pet_name, TREATMENT_COST]


func begin_training() -> Dictionary:
	sync_time()
	if is_ascended:
		return {"ok": false, "message": heaven_message()}
	if is_dead():
		return {"ok": false, "message": health_message()}
	if load_blocked:
		return {"ok": false, "message": "存档未能读取，暂时不能训练。"}
	if is_sick:
		return {"ok": false, "message": sickness_restriction_message()}
	if environment_dirty():
		return {"ok": false, "message": cleaning_required_message()}
	if training_active:
		return {"ok": false, "message": "已有一场训练，请继续或结束当前训练。"}
	if training_tickets <= 0:
		return {"ok": false, "message": "没有训练机会，请先喂鱼。每日首次喂鱼可获得 1 次。"}
	training_tickets -= 1
	if not save_game():
		training_tickets += 1
		changed.emit()
		return {"ok": false, "message": "扣次保存失败，未开始训练，训练机会已退回。"}
	training_active = true
	changed.emit()
	return {"ok": true, "message": "已消耗 1 次机会，训练开始。"}


func finish_training(success: bool) -> String:
	sync_time()
	if is_ascended:
		return heaven_message()
	if is_dead():
		return health_message()
	if not training_active:
		return "本轮已结算或已读档，不会重复发放训练奖励。"
	if is_sick and success:
		return sickness_restriction_message()
	training_active = false
	if load_blocked:
		changed.emit()
		return "存档异常，本轮不发放奖励。"
	if not success:
		changed.emit()
		return "本轮未达标或提前结束，没有增加训练度，机会不退还。"
	if training_level >= MAX_TRAINING_LEVEL:
		changed.emit()
		return "训练达标，训练度已达 999 上限。"
	training_level += 1
	var saved: bool = save_game()
	changed.emit()
	if not saved:
		return "训练达标，训练度 +1；保存失败，请到设置页重试。"
	return "训练达标，训练度 +1。进度已自动保存。"


# Java resetForReAdopt resets pet/progress, while goods_condition.txt survives.
func readopt_pet(new_name: String) -> String:
	if load_blocked:
		return "存档未能读取，暂时不能重新领养。请先修复存档。"
	if not is_dead():
		return "当前宠物仍然活着，无需重新领养。"
	new_name = new_name.strip_edges()
	if new_name.is_empty():
		new_name = "Niko"
	if new_name.length() > 40:
		return "名字最多 40 个字符，没有进行重新领养。"
	var previous: Dictionary = to_save_data()
	var old_time_message: String = time_message
	var old_pending: bool = _clock_needs_save
	pet_name = new_name
	satiety = MAX_SATIETY
	hydration = MAX_HYDRATION
	affection = MAX_AFFECTION
	excitement = MAX_EXCITEMENT
	cleanliness = MAX_CLEANLINESS
	poop_count = 0
	dirty_since_unix = 0
	is_sick = false
	is_ascended = false
	notice_days = 0
	last_notice_date = ""
	training_tickets = 0
	training_level = 0
	last_fish_date = ""
	training_active = false
	day_count = 1
	last_date = Time.get_date_string_from_system()
	last_decay_unix = int(Time.get_unix_time_from_system())
	_clock_needs_save = false
	time_message = ""
	if not save_game():
		pet_name = previous["pet"]["name"]
		satiety = int(previous["pet"]["satiety"])
		hydration = int(previous["pet"]["hydration"])
		affection = int(previous["pet"]["affection"])
		excitement = int(previous["pet"]["excitement"])
		cleanliness = int(previous["pet"]["cleanliness"])
		poop_count = int(previous["environment"]["poop_count"])
		dirty_since_unix = int(previous["environment"]["dirty_since_unix"])
		is_sick = previous["health"]["is_sick"]
		is_ascended = previous["heaven"]["is_ascended"]
		notice_days = int(previous["heaven"]["notice_days"])
		last_notice_date = previous["heaven"]["last_notice_date"]
		training_tickets = int(previous["training"]["tickets"])
		training_level = int(previous["training"]["level"])
		last_fish_date = previous["training"]["last_fish_date"]
		day_count = int(previous["clock"]["day_count"])
		last_date = previous["clock"]["last_date"]
		last_decay_unix = int(previous["clock"]["last_decay_unix"])
		_clock_needs_save = old_pending
		time_message = old_time_message
		changed.emit()
		return "保存失败，重新领养已取消，原进度保持不变。"
	work_quiz = WorkQuiz.new()
	_clock_elapsed = 0.0
	changed.emit()
	clock_changed.emit()
	return "已重新领养 %s，金钱和库存保留，新猫状态全满，从第 1 天开始。进度已保存。" % pet_name


func heaven_message() -> String:
	return "%s 正在天堂修行。寻猫启事连续 %d / %d 天；暂停衰减和生病计时。" % [pet_name, notice_days, NOTICE_DAYS]


func post_notice(today: String = "", now_unix: int = -1) -> String:
	if today.is_empty():
		today = Time.get_date_string_from_system()
	if now_unix < 0:
		now_unix = int(Time.get_unix_time_from_system())
	if not _valid_fish_date(today) or today.is_empty():
		return "日期无效，没有张贴启事。"
	sync_time(now_unix, today)
	if load_blocked:
		return "存档未能读取，暂时不能张贴启事。"
	if not is_ascended:
		return "宠物目前不在天堂，无需张贴寻猫启事。"
	if today < last_date:
		return "日期早于修行记录，没有张贴启事。请恢复正确日期。"
	if not last_notice_date.is_empty() and today <= last_notice_date:
		return "今天已经张贴过，或日期早于上次记录，不会重复计数。"
	var fields: Array[String] = ["notice_days", "last_notice_date", "is_ascended", "angel_count", "satiety", "hydration", "affection", "excitement", "cleanliness", "is_sick", "poop_count", "dirty_since_unix", "day_count", "last_date", "last_decay_unix", "time_message"]
	var previous: Dictionary = {}
	for field in fields:
		previous[field] = get(field)
	var consecutive: bool = not last_notice_date.is_empty() and Time.get_unix_time_from_datetime_string(today) - Time.get_unix_time_from_datetime_string(last_notice_date) == 86400
	notice_days = notice_days + 1 if consecutive else 1
	last_notice_date = today
	var result: String = "已张贴寻猫启事：连续 %d / %d 天。" % [notice_days, NOTICE_DAYS]
	if notice_days >= NOTICE_DAYS:
		is_ascended = false
		notice_days = 0
		last_notice_date = ""
		angel_count = mini(1000000, angel_count + 1)
		satiety = MAX_SATIETY
		hydration = MAX_HYDRATION
		affection = MAX_AFFECTION
		excitement = MAX_EXCITEMENT
		cleanliness = MAX_CLEANLINESS
		is_sick = false
		poop_count = 0
		dirty_since_unix = 0
		day_count = 1
		last_date = today
		last_decay_unix = now_unix
		time_message = "修行结束，健康回归，从当前时间重新计时。"
		result = "%s 听见呼唤，健康回家了！五项属性全满，疾病和排泄物清除，获得 1 只天使猫。" % pet_name
	if not save_game():
		for field in fields:
			set(field, previous[field])
		changed.emit()
		return "保存失败，本次张贴或回归已取消，进度保持不变。"
	changed.emit()
	clock_changed.emit()
	return result + "进度已保存。"


func to_save_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"pet": {"name": pet_name, "satiety": satiety, "hydration": hydration, "affection": affection, "excitement": excitement, "cleanliness": cleanliness},
		"resources": {"money": money, "inventory": inventory.duplicate(true)},
		"environment": {"poop_count": poop_count, "dirty_since_unix": dirty_since_unix},
		"health": {"is_sick": is_sick},
		"heaven": {"is_ascended": is_ascended, "notice_days": notice_days, "last_notice_date": last_notice_date, "angel_count": angel_count, "ascension_count": ascension_count},
		"clock": {"last_decay_unix": last_decay_unix, "last_date": last_date, "day_count": day_count},
		"training": {"tickets": training_tickets, "level": training_level, "last_fish_date": last_fish_date},
	}


func save_game() -> bool:
	if load_blocked:
		storage_message = "存档读取失败，已阻止写入，以保留原文件。请修复存档后重新读取。"
		return false
	var temporary_path: String = save_path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary_path, FileAccess.WRITE)
	if file == null:
		storage_message = "无法写入存档，请检查目录权限或磁盘空间。"
		return false
	file.store_string(JSON.stringify(to_save_data(), "\t"))
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		storage_message = "存档写入失败，之前的存档仍然保留。"
		return false
	# Keep the previous save before replacing it with the completed temporary file.
	if FileAccess.file_exists(save_path):
		var backup_error: Error = DirAccess.copy_absolute(
			ProjectSettings.globalize_path(save_path),
			ProjectSettings.globalize_path(save_path + ".bak")
		)
		if backup_error != OK:
			storage_message = "无法备份旧存档，已取消本次保存，旧存档仍然保留。"
			return false
	var replace_error: Error = DirAccess.rename_absolute(
		ProjectSettings.globalize_path(temporary_path),
		ProjectSettings.globalize_path(save_path)
	)
	if replace_error != OK:
		storage_message = "无法替换存档，之前的存档仍然保留。"
		return false
	storage_message = "进度已保存。照顾宠物、购买或打工挣钱后自动保存。"
	return true


func load_game() -> bool:
	var file: FileAccess = FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return _load_failed("无法打开存档，当前数据保持不变。")
	var json: JSON = JSON.new()
	var parse_error: Error = json.parse(file.get_as_text())
	file.close()
	if parse_error != OK:
		return _load_failed("JSON 格式错误：第 %d 行。原文件未被覆盖。" % json.get_error_line())
	var data: Variant = json.data
	if not _valid_save(data):
		return _load_failed("存档版本、字段或数值不正确。原文件未被覆盖。")
	# Apply only after every field has passed validation.
	pet_name = data["pet"]["name"]
	satiety = int(data["pet"]["satiety"])
	# Version 1 did not store hydration; preserve all other saved values.
	hydration = int(data["pet"].get("hydration", DEFAULT_HYDRATION))
	affection = int(data["pet"].get("affection", DEFAULT_AFFECTION))
	excitement = int(data["pet"].get("excitement", DEFAULT_EXCITEMENT))
	cleanliness = int(data["pet"].get("cleanliness", MAX_CLEANLINESS))
	poop_count = int(data.get("environment", {}).get("poop_count", 0))
	dirty_since_unix = int(data.get("environment", {}).get("dirty_since_unix", int(Time.get_unix_time_from_system()) if environment_dirty() else 0))
	is_sick = data.get("health", {}).get("is_sick", false)
	var heaven: Dictionary = data.get("heaven", {})
	is_ascended = heaven.get("is_ascended", false)
	notice_days = int(heaven.get("notice_days", 0))
	last_notice_date = heaven.get("last_notice_date", "")
	angel_count = int(heaven.get("angel_count", 0))
	ascension_count = int(heaven.get("ascension_count", 0))
	money = int(data["resources"]["money"])
	var training: Dictionary = data.get("training", {})
	training_tickets = int(training.get("tickets", 0))
	training_level = int(training.get("level", 0))
	last_fish_date = training.get("last_fish_date", "")
	training_active = false
	var clock: Dictionary = data.get("clock", {})
	last_decay_unix = int(clock.get("last_decay_unix", int(Time.get_unix_time_from_system())))
	last_date = clock.get("last_date", Time.get_date_string_from_system())
	day_count = int(clock.get("day_count", 1))
	_clock_needs_save = not data.has("clock") or not data.has("health") or not data.get("environment", {}).has("dirty_since_unix") or not data.has("heaven")
	time_message = ""
	for item_key in ITEM_KEYS:
		inventory[item_key] = int(data["resources"]["inventory"][item_key])
	load_blocked = false
	storage_message = "存档已读取。照顾宠物、购买或打工挣钱后会自动保存。"
	# Old formats begin now; current saves immediately settle offline time.
	if data.has("clock") and int(data["version"]) >= 10:
		sync_time()
	changed.emit()
	clock_changed.emit()
	return true


func _load_failed(message: String) -> bool:
	load_blocked = true
	storage_message = message + " 暂停宠物照顾、购买、打工和保存；修复文件后可重新读取。"
	changed.emit()
	return false


func _valid_save(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if not _valid_integer(data.get("version"), 1, SAVE_VERSION):
		return false
	var pet: Variant = data.get("pet")
	var resources: Variant = data.get("resources")
	if not pet is Dictionary or not resources is Dictionary:
		return false
	var saved_name: Variant = pet.get("name")
	if not saved_name is String:
		return false
	if saved_name.strip_edges().is_empty() or saved_name.length() > 40:
		return false
	var minimum: int = MIN_PET_VALUE if int(data["version"]) >= 9 else 0
	if not _valid_integer(pet.get("satiety"), minimum, MAX_SATIETY):
		return false
	if int(data["version"]) >= 2 or pet.has("hydration"):
		if not _valid_integer(pet.get("hydration"), minimum, MAX_HYDRATION):
			return false
	if int(data["version"]) >= 3 or pet.has("affection"):
		if not _valid_integer(pet.get("affection"), minimum, MAX_AFFECTION):
			return false
	if not _valid_integer(resources.get("money"), 0, 1000000000):
		return false
	if int(data["version"]) >= 4 or pet.has("excitement"):
		if not _valid_integer(pet.get("excitement"), minimum, MAX_EXCITEMENT):
			return false
	var items: Variant = resources.get("inventory")
	if int(data["version"]) >= 6 or pet.has("cleanliness"):
		if not _valid_integer(pet.get("cleanliness"), minimum, MAX_CLEANLINESS):
			return false
	if not items is Dictionary:
		return false
	for item_key in ITEM_KEYS:
		if not _valid_integer(items.get(item_key), 0, 1000000):
			return false
	if int(data["version"]) >= 5 or data.has("training"):
		var training: Variant = data.get("training")
		if not training is Dictionary:
			return false
		if not _valid_integer(training.get("tickets"), 0, 1000000):
			return false
		if not _valid_integer(training.get("level"), 0, MAX_TRAINING_LEVEL):
			return false
		if not _valid_fish_date(training.get("last_fish_date")):
			return false
	if int(data["version"]) >= 7 or data.has("environment"):
		var environment: Variant = data.get("environment")
		if not environment is Dictionary:
			return false
		if not _valid_integer(environment.get("poop_count"), 0, 1000000):
			return false
	if int(data["version"]) >= 8 or data.has("clock"):
		var clock: Variant = data.get("clock")
		if not clock is Dictionary:
			return false
		if not _valid_integer(clock.get("last_decay_unix"), 1, MAX_TIMESTAMP):
			return false
		if not _valid_integer(clock.get("day_count"), 1, 10000000):
			return false
		if not _valid_fish_date(clock.get("last_date")) or clock["last_date"].is_empty():
			return false
	if int(data["version"]) >= 10 or data.has("health"):
		var health: Variant = data.get("health")
		if not health is Dictionary or not health.get("is_sick") is bool:
			return false
	if int(data["version"]) >= 10 or data.get("environment", {}).has("dirty_since_unix"):
		if not _valid_integer(data.get("environment", {}).get("dirty_since_unix"), 0, MAX_TIMESTAMP):
			return false
	if int(data["version"]) >= 11 or data.has("heaven"):
		var heaven: Variant = data.get("heaven")
		if not heaven is Dictionary or not heaven.get("is_ascended") is bool:
			return false
		if not _valid_integer(heaven.get("notice_days"), 0, NOTICE_DAYS - 1) or not _valid_fish_date(heaven.get("last_notice_date")):
			return false
		if (int(heaven["notice_days"]) == 0) != heaven["last_notice_date"].is_empty():
			return false
		if not heaven["is_ascended"] and int(heaven["notice_days"]) != 0:
			return false
		for key in ["angel_count", "ascension_count"]:
			if not _valid_integer(heaven.get(key), 0, 1000000):
				return false
		if heaven["is_ascended"]:
			for key in ["satiety", "hydration", "affection", "excitement", "cleanliness"]:
				if int(pet.get(key, 0)) < 0:
					return false
	return true


func _valid_fish_date(value: Variant) -> bool:
	if not value is String:
		return false
	if value.is_empty():
		return true
	if RegEx.create_from_string("^[0-9]{4}-[0-9]{2}-[0-9]{2}$").search(value) == null:
		return false
	var parts: PackedStringArray = value.split("-")
	var year: int = int(parts[0])
	var month: int = int(parts[1])
	var day: int = int(parts[2])
	if year < 1970 or month < 1 or month > 12 or day < 1:
		return false
	var days: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	if year % 400 == 0 or (year % 4 == 0 and year % 100 != 0):
		days[1] = 29
	return day <= days[month - 1]


func _valid_integer(value: Variant, minimum: int, maximum: int) -> bool:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and number == floor(number) and number >= minimum and number <= maximum
