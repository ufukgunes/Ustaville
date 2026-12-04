extends Node
## Kayıt sistemi (autoload: Save).
##
## Atomik yazma: önce save.json.tmp yazılır, eski kayıt save.bak olur, sonra
## geçici dosya save.json adını alır. Hangi adımda kesilirse kesilsin ya
## save.json ya da save.bak geçerli kalır; yükleme ikisini sırayla dener.

const VERSION := 1
const PATH := "user://save.json"
const TMP_PATH := "user://save.json.tmp"
const BACKUP_PATH := "user://save.bak"
const PUZZLES: Array[String] = ["plan", "electric", "quake"]

var data: Dictionary = {}


func _ready() -> void:
	load_game()


static func default_data() -> Dictionary:
	return {
		"version": VERSION,
		"age_group": "6-7",
		"houses": {},
		"unlocked": [],
		"free_build": [],
		"settings": {"hide_quake": false, "mute_bgm": false},
	}


func load_game() -> void:
	for path: String in [PATH, BACKUP_PATH]:
		var loaded: Variant = _read(path)
		if loaded != null:
			data = _migrate(loaded)
			return
	data = default_data()


func save_game() -> bool:
	var file := FileAccess.open(TMP_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Kayıt yazılamadı: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	if _read(TMP_PATH) == null:
		push_error("Kayıt doğrulanamadı; eski kayıt korunuyor.")
		return false

	var dir := DirAccess.open("user://")
	if dir.file_exists("save.json"):
		if dir.file_exists("save.bak"):
			dir.remove("save.bak")
		dir.rename("save.json", "save.bak")
	var err := dir.rename("save.json.tmp", "save.json")
	if err != OK:
		push_error("Kayıt yeniden adlandırılamadı: %s" % error_string(err))
		return false
	return true


## Evleri ve ödülleri siler; yaş grubu ve ebeveyn ayarları kalır.
func reset_progress() -> void:
	data["houses"] = {}
	data["unlocked"] = []
	save_game()


func mark_puzzle_solved(house_id: String, puzzle: String) -> void:
	_house(house_id)[puzzle] = true
	save_game()


func is_puzzle_solved(house_id: String, puzzle: String) -> bool:
	return bool(data["houses"].get(house_id, {}).get(puzzle, false))


## Eve ait serbest bir değer (ör. çocuğun kurduğu plan). Kaydetmez;
## ardından mark_puzzle_solved ya da save_game çağrılır.
func set_house_value(house_id: String, key: String, value: Variant) -> void:
	_house(house_id)[key] = value


func get_house_value(house_id: String, key: String, default: Variant = null) -> Variant:
	return data["houses"].get(house_id, {}).get(key, default)


## set_house_value gibi kaydetmez.
func erase_house_value(house_id: String, key: String) -> void:
	if data["houses"].has(house_id):
		data["houses"][house_id].erase(key)


func mark_moved_in(house_id: String, rewards: Array) -> void:
	_house(house_id)["moved_in"] = true
	for reward: Variant in rewards:
		if not data["unlocked"].has(reward):
			data["unlocked"].append(reward)
	save_game()


func is_unlocked(item: String) -> bool:
	return data["unlocked"].has(item)


func _house(house_id: String) -> Dictionary:
	if not data["houses"].has(house_id):
		data["houses"][house_id] = {}
	return data["houses"][house_id]


## Geçerli bir kayıt sözlüğü ya da null döndürür.
func _read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("version"):
		return null
	return parsed


## Eski sürüm kayıtlarını günceller ve eksik alanları varsayılanla doldurur.
func _migrate(loaded: Dictionary) -> Dictionary:
	var result := default_data()
	for key: String in result:
		if loaded.has(key) and typeof(loaded[key]) == typeof(result[key]):
			result[key] = loaded[key]
	var defaults: Dictionary = default_data()["settings"]
	for s_key: String in defaults:
		if not result["settings"].has(s_key):
			result["settings"][s_key] = defaults[s_key]
	result["version"] = VERSION
	return result
