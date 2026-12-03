extends Node
## Ev verileri (autoload: HouseData). Her ev bir JSON dosyasıdır (CLAUDE.md §8.1).
##
## Kaynak dosyalar depo kökündeki data\houses\ altında durur. Editörden
## çalışırken doğrudan oradan okunur; dışa aktarılan sürümde dosyalar
## res://data/houses/ altına kopyalanmış olmalıdır.

const EXPORT_DIR := "res://data/houses"
const SOURCE_DIR := "res://../data/houses"
const ROOM_TYPES: Array[String] = ["bedroom", "kitchen", "bath", "living"]

var houses: Dictionary = {}
var errors: Array[String] = []
## Şu an oynanan ev. Mahalle sahnesi değiştirir; varsayılan ilk evdir.
var current_id := ""


func _ready() -> void:
	load_all()


func load_all() -> void:
	houses.clear()
	errors.clear()
	# Editörde her zaman kaynak klasör okunur; res://data/houses yalnızca
	# tools\export.ps1'in dışa aktarma için aldığı kopyadır ve eski kalabilir.
	var dir_path := EXPORT_DIR
	if OS.has_feature("editor"):
		dir_path = ProjectSettings.globalize_path(SOURCE_DIR)
	var dir := DirAccess.open(dir_path)
	if dir == null:
		errors.append("Ev klasörü açılamadı: %s" % dir_path)
		push_error(errors[-1])
		return
	var files := dir.get_files()
	files.sort()
	for file_name in files:
		if not file_name.ends_with(".json"):
			continue
		var house: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir_path.path_join(file_name)))
		var problems := validate(house)
		if problems.is_empty():
			houses[house["id"]] = house
		else:
			for problem in problems:
				errors.append("%s: %s" % [file_name, problem])
				push_error(errors[-1])
	if not houses.has(current_id) and not houses.is_empty():
		current_id = houses.keys()[0]


func ids() -> Array:
	return houses.keys()


func get_house(id: String) -> Dictionary:
	return houses.get(id, {})


## Yaş grubuna göre ayarlar ("6-7" ya da "8-10").
func variant_for(id: String, age_group: String) -> Dictionary:
	return get_house(id).get("age_variants", {}).get(age_group, {})


## Sorunların listesini döndürür; boş liste = geçerli ev.
static func validate(house: Variant) -> Array[String]:
	var problems: Array[String] = []
	if typeof(house) != TYPE_DICTIONARY:
		return ["JSON okunamadı ya da nesne değil"]
	for key: String in ["id", "neighbor", "request", "plan", "electric", "quake", "rewards", "age_variants"]:
		if not house.has(key):
			problems.append("eksik alan: %s" % key)
	if not problems.is_empty():
		return problems

	var plan: Dictionary = house["plan"]
	if not _is_cell(plan.get("grid")):
		problems.append("plan.grid [genişlik, yükseklik] olmalı")
	else:
		var needed := 0
		for room: Variant in plan.get("rooms", []):
			if typeof(room) != TYPE_DICTIONARY or not ROOM_TYPES.has(room.get("type")):
				problems.append("plan.rooms: bilinmeyen oda %s" % str(room))
				continue
			needed += int(room.get("min_cells", 0))
		if plan.get("rooms", []).is_empty():
			problems.append("plan.rooms boş")
		if needed > int(plan["grid"][0]) * int(plan["grid"][1]):
			problems.append("plan: odalar arsaya sığmıyor")

	var electric: Dictionary = house["electric"]
	if not _is_cell(electric.get("grid")):
		problems.append("electric.grid [genişlik, yükseklik] olmalı")
	else:
		var cells: Array = [electric.get("battery")] + electric.get("bulbs", [])
		for cell: Variant in cells:
			if not _is_cell(cell) or cell[0] >= electric["grid"][0] or cell[1] >= electric["grid"][1]:
				problems.append("electric: hücre alanın dışında: %s" % str(cell))
		if electric.get("bulbs", []).is_empty():
			problems.append("electric.bulbs boş")

	var quake: Dictionary = house["quake"]
	if int(quake.get("levels", 0)) < 1 or int(quake.get("brace_budget", -1)) < 0:
		problems.append("quake: levels >= 1 ve brace_budget >= 0 olmalı")
	return problems


static func _is_cell(value: Variant) -> bool:
	return typeof(value) == TYPE_ARRAY and value.size() == 2 \
		and typeof(value[0]) == TYPE_FLOAT and typeof(value[1]) == TYPE_FLOAT \
		and value[0] >= 0 and value[1] >= 0
