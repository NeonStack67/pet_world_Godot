extends RefCounted

const ROUND_SECONDS: float = 30.0
const TARGET_SECONDS: float = 3.0
const APPEAR_SECONDS: float = 0.36
const GAP_SECONDS: float = 0.35

var mode: String = "ready"
var remaining: float = ROUND_SECONDS
var hits: int = 0
var mistakes: int = 0
var misses: int = 0
var target: String = ""
var slot: int = -1
var age: float = 0.0
var gap: float = 0.0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	rng.randomize()


func start() -> void:
	mode = "running"
	remaining = ROUND_SECONDS
	hits = 0
	mistakes = 0
	misses = 0
	target = ""
	slot = -1
	_spawn()


func _spawn() -> void:
	var old_slot: int = slot
	slot = rng.randi_range(0, 8)
	if slot == old_slot:
		slot = (slot + 1) % 9
	target = String.chr(65 + rng.randi_range(0, 25))
	age = 0.0
	gap = 0.0


func advance(delta: float) -> String:
	if mode != "running" or delta <= 0.0:
		return ""
	remaining = maxf(0.0, remaining - delta)
	if remaining <= 0.0:
		finish()
		return "finished"
	if target.is_empty():
		gap -= delta
		if gap <= 0.0:
			_spawn()
		return ""
	age += delta
	if age >= APPEAR_SECONDS + TARGET_SECONDS:
		misses += 1
		target = ""
		gap = GAP_SECONDS
		return "miss"
	return ""


func press_letter(letter: String) -> String:
	if mode != "running" or target.is_empty() or age < APPEAR_SECONDS:
		return "ignored"
	if letter.to_upper() != target:
		mistakes += 1
		return "wrong"
	hits += 1
	target = ""
	gap = GAP_SECONDS
	return "hit"


func pause() -> void:
	if mode == "running":
		mode = "paused"


func resume() -> void:
	if mode == "paused":
		mode = "running"


func finish() -> void:
	if mode == "running" or mode == "paused":
		mode = "finished"
		target = ""


func accuracy() -> int:
	if hits + mistakes == 0:
		return 0
	return floori(100.0 * hits / (hits + mistakes))
