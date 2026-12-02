extends RefCounted

# Source rules: terminal-neko Main.java::doWork().
const REWARD: int = 5
var idioms: Array[String] = []
var idiom_lookup: Dictionary = {}
var idiom: String = ""
var question: String = ""
var missing_index: int = 0
var answered: bool = true
var bank_error: String = ""


func load_bank(path: String = "res://resources/idiom.txt") -> bool:
	idioms.clear()
	idiom_lookup.clear()
	idiom = ""
	question = ""
	answered = true
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		bank_error = "无法读取成语库，暂时不能出题。"
		return false
	while not file.eof_reached():
		var line: String = file.get_line().strip_edges()
		if line.length() == 4:
			idioms.append(line)
			idiom_lookup[line] = true
	file.close()
	if idioms.is_empty():
		bank_error = "成语库中没有可用的四字成语，暂时不能出题。"
		return false
	bank_error = ""
	return true


func next_question() -> bool:
	if idioms.is_empty():
		return false
	idiom = idioms[randi_range(0, idioms.size() - 1)]
	missing_index = randi_range(0, 3)
	question = idiom.substr(0, missing_index) + "□" + idiom.substr(missing_index + 1)
	answered = false
	return true


func check_answer(input: String) -> Dictionary:
	if question.is_empty() or answered:
		return {"accepted": false, "correct": false, "message": "本题已结束，请点击“下一题”。"}
	# A CLI work attempt ends even when the player enters an empty line.
	answered = true
	var trimmed: String = input.strip_edges()
	if trimmed.is_empty():
		return {"accepted": true, "correct": false, "message": "你什么也没填，这次没有挣到钱。点击“下一题”继续。"}
	# Keep Java's first-character input, but accept every bank entry matching
	# the visible question, rather than only the randomly selected source idiom.
	var completed: String = question.substr(0, missing_index) + trimmed.substr(0, 1) + question.substr(missing_index + 1)
	if idiom_lookup.has(completed):
		return {"accepted": true, "correct": true, "message": "回答正确！你赚到了 5 元。"}
	return {"accepted": true, "correct": false, "message": "回答错误，这次没有挣到钱。参考答案是：「%s」。" % idiom}
