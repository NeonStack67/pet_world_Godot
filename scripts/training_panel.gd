extends VBoxContainer

const MoleGame = preload("res://scripts/letter_mole_game.gd")
var game = MoleGame.new()
var _illness_blocked: bool = false

@onready var board: Control = $Board
@onready var stats: Label = $Stats
@onready var feedback: Label = $Feedback
@onready var start_button: Button = $Actions/StartButton
@onready var pause_button: Button = $Actions/PauseButton
@onready var end_button: Button = $Actions/EndButton
@onready var sound_button: CheckButton = $Actions/SoundButton
@onready var bgm: AudioStreamPlayer = $Bgm


func _ready() -> void:
	board.game = game
	start_button.pressed.connect(start_training)
	pause_button.pressed.connect(toggle_pause)
	end_button.pressed.connect(end_training)
	sound_button.toggled.connect(_sound_changed)
	GameState.changed.connect(_on_game_state_changed)
	var music: AudioStreamWAV = bgm.stream.duplicate()
	music.loop_mode = AudioStreamWAV.LOOP_FORWARD
	music.loop_end = roundi(music.get_length() * music.mix_rate)
	bgm.stream = music
	_on_game_state_changed()


func start_training() -> void:
	if game.mode == "running" or game.mode == "paused":
		return
	var admission: Dictionary = GameState.begin_training()
	if not admission["ok"]:
		feedback.text = admission["message"]
		_update_display()
		return
	game.start()
	board.flash_remaining = 0.0
	feedback.text = "已扣除 1 次训练机会。完成 30 秒，命中至少 10 次且准确率至少 80%。"
	start_button.release_focus()
	if sound_button.button_pressed:
		bgm.stream_paused = false
		bgm.play()
	_update_display()


func toggle_pause() -> void:
	GameState.sync_time()
	if GameState.is_ascended:
		feedback.text = GameState.heaven_message()
		return
	if GameState.is_dead():
		feedback.text = GameState.health_message()
		return
	if _pause_for_illness():
		return
	if game.mode == "running":
		leave_page()
	elif game.mode == "paused":
		if GameState.environment_dirty():
			feedback.text = GameState.cleaning_required_message()
			return
		game.resume()
		bgm.stream_paused = false
		feedback.text = "训练继续。"
		_update_display()
	pause_button.release_focus()


func leave_page() -> void:
	if game.mode == "running":
		game.pause()
		bgm.stream_paused = true
		feedback.text = "训练已暂停，点击“继续”恢复。"
		_update_display()


func end_training() -> void:
	GameState.sync_time()
	if not GameState.training_active:
		return
	# If illness arrives at the final frame, keep the completed round paused.
	if GameState.is_sick and game.mode == "finished" and game.remaining <= 0.0:
		game.mode = "paused"
		_pause_for_illness()
		return
	var success: bool = game.remaining <= 0.0 and game.hits >= 10 and game.hits * 100 >= (game.hits + game.mistakes) * 80
	game.finish()
	bgm.stop()
	var result: String = GameState.finish_training(success)
	feedback.text = "训练结束：命中 %d，按错 %d，漏掉 %d，准确率 %d%%。%s" % [game.hits, game.mistakes, game.misses, game.accuracy(), result]
	_update_display()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		leave_page()


func _process(delta: float) -> void:
	if _pause_for_illness():
		return
	if not is_visible_in_tree():
		leave_page()
		return
	var result: String = game.advance(delta)
	if game.mode == "running":
		board.flash_remaining = maxf(0.0, board.flash_remaining - delta)
	if result == "miss":
		feedback.text = "地鼠跑掉了，看准下一只。"
		_play_sound($MissSound)
	elif result == "finished":
		end_training()
	_update_display()


func _unhandled_key_input(event: InputEvent) -> void:
	if _pause_for_illness():
		return
	if not is_visible_in_tree() or game.mode != "running":
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key < KEY_A or key > KEY_Z:
		return
	var slot_before: int = game.slot
	var result: String = game.press_letter(String.chr(key))
	get_viewport().set_input_as_handled()
	if result == "hit":
		board.flash_slot = slot_before
		board.flash_remaining = 0.25
		feedback.text = "击中了！"
		_play_sound($HitSound)
	elif result == "wrong":
		feedback.text = "按错了，请按牌子上的字母。"
		_play_sound($WrongSound)
	_update_display()


func _play_sound(player: AudioStreamPlayer) -> void:
	if sound_button.button_pressed:
		player.play()


func _sound_changed(enabled: bool) -> void:
	if not enabled:
		bgm.stop()
		$HitSound.stop()
		$MissSound.stop()
		$WrongSound.stop()
	elif game.mode == "running":
		bgm.play()
	elif game.mode == "paused":
		bgm.play()
		bgm.stream_paused = true


func _update_display() -> void:
	$Title.text = "训练 · 字母打地鼠    机会：%d 次    训练度：%d / 999" % [GameState.training_tickets, GameState.training_level]
	stats.text = "剩余 %d 秒    命中 %d    按错 %d    漏掉 %d    准确率 %d%%" % [ceili(game.remaining), game.hits, game.mistakes, game.misses, game.accuracy()]
	start_button.disabled = game.mode == "running" or game.mode == "paused" or GameState.load_blocked or GameState.is_dead() or GameState.is_sick or GameState.is_ascended or GameState.training_tickets <= 0
	start_button.tooltip_text = GameState.sickness_restriction_message() if GameState.is_sick else ""
	start_button.text = "再次训练" if game.mode == "finished" else "开始训练"
	pause_button.disabled = game.mode != "running" and game.mode != "paused"
	pause_button.text = "继续" if game.mode == "paused" else "暂停"
	end_button.disabled = game.mode != "running" and game.mode != "paused"
	board.queue_redraw()


func _on_game_state_changed() -> void:
	if (game.mode == "running" or game.mode == "paused") and (GameState.load_blocked or GameState.is_dead() or not GameState.training_active):
		game.finish()
		bgm.stop()
		if GameState.training_active:
			GameState.finish_training(false)
		feedback.text = GameState.health_message() if GameState.is_dead() else "已读档或存档异常，本轮训练结束，不再发放奖励。"
	if GameState.is_ascended:
		_illness_blocked = false
		feedback.text = GameState.heaven_message()
	elif GameState.is_dead() or GameState.load_blocked:
		_illness_blocked = false
	elif _pause_for_illness():
		return
	elif _illness_blocked:
		_illness_blocked = false
		feedback.text = "已恢复健康，点击“继续”恢复训练，不会再次扣除机会。" if game.mode == "paused" else "已恢复健康，可以开始训练。"
	_update_display()


func _pause_for_illness() -> bool:
	if not GameState.is_sick or GameState.is_dead() or GameState.is_ascended or GameState.load_blocked:
		return false
	_illness_blocked = true
	game.pause()
	bgm.stream_paused = true
	$HitSound.stop()
	$MissSound.stop()
	$WrongSound.stop()
	feedback.text = GameState.sickness_restriction_message()
	_update_display()
	return true
