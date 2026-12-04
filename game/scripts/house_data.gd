extends Node
## Ev verileri (autoload: HouseData). Her ev bir JSON dosyasıdır (CLAUDE.md §8.1).
##
## Kaynak dosyalar depo kökündeki data\houses\ altında durur. Editörden
## çalışırken doğrudan oradan okunur; dışa aktarılan sürümde dosyalar
## res://data/houses/ altına kopyalanmış olmalıdır.
##
## Yeni ev eklemek veri işidir: evler dosya adı sırasına göre mahalleye dizilir
## ve sırayla açılır. CLAUDE.md §8.1'deki alanlara ek olarak isteğe bağlı:
##   "residents": ["ad", ...]  evde yaşayanların ayrı görselleri (assets\ad.png);
##                             verilmezse `neighbor` görseli tek kişi sayılır
##   "plan.floors": 1 | 2      kat sayısı; odalar katlara eşit bölünür
##   "name": "Teyzenin evi"    ebeveyn panelinde görünen ad (çocuk ekranında yazı yok)
## `validate` yalnızca biçime değil, evin oynanabilir olduğuna da bakar: çırak
## üç bulmacayı da çözebilmelidir, yoksa çocuk takılıp kalır (§6.5).

const EXPORT_DIR := "res://data/houses"
const SOURCE_DIR := "res://../data/houses"
const ROOM_TYPES: Array[String] = ["bedroom", "kitchen", "bath", "living"]
const SECTIONS: Array[String] = ["request", "plan", "electric", "quake", "age_variants"]
## Ekrana sığan en büyük arsa (Plan) ve duvar (Elektrik), kare olarak.
const MAX_PLOT := Vector2i(8, 6)
const MAX_WALL := Vector2i(8, 4)
const MAX_FLOORS := 2
const MAX_COLUMNS := 4  # bir kattaki oda sayısı
const MAX_LEVELS := 5
## Taşınınca açılabilen ödüller (CLAUDE.md §6.6). Evde oyun ve serbest mod bunları tanır.
const REWARDS: Array[String] = ["slide", "disco_ball", "treehouse", "secret_passage"]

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
		if problems.is_empty() and houses.has(house["id"]):
			problems.append("aynı kimlikli ikinci ev: %s" % house["id"])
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


## Evin yandan görünüşü: Vector2i(bir kattaki oda sayısı, kat sayısı).
func shape(id: String) -> Vector2i:
	return shape_of(get_house(id))


static func shape_of(house: Dictionary) -> Vector2i:
	var plan: Dictionary = house.get("plan", {})
	var floors := clampi(int(plan.get("floors", 1)), 1, MAX_FLOORS)
	var count: int = plan.get("rooms", []).size()
	return Vector2i(ceili(float(count) / floors), floors)


## Evde yaşayanların görsel adları (assets\<ad>.png). `residents` verilmemişse
## komşunun kendi görselidir.
func residents(id: String) -> Array[String]:
	var house := get_house(id)
	var result: Array[String] = []
	for resident: Variant in house.get("residents", [house.get("neighbor", "")]):
		result.append(str(resident))
	return result


## Ödül açık mı: kayıtta açılmış ya da taşınılmış bir evin ödülü. Ev verisine
## sonradan eklenen ödül, o eve çoktan taşınmış eski kayıtlarda da açılır.
func is_unlocked(item: String) -> bool:
	if Save.is_unlocked(item):
		return true
	for id: String in houses:
		if Save.get_house_value(id, "moved_in", false) == true and houses[id]["rewards"].has(item):
			return true
	return false


## Sorunların listesini döndürür; boş liste = geçerli ve oynanabilir ev.
static func validate(house: Variant) -> Array[String]:
	var problems: Array[String] = []
	if typeof(house) != TYPE_DICTIONARY:
		return ["JSON okunamadı ya da nesne değil"]
	for key: String in ["id", "neighbor", "request", "plan", "electric", "quake", "rewards", "age_variants"]:
		if not house.has(key):
			problems.append("eksik alan: %s" % key)
	for key in SECTIONS:
		if house.has(key) and typeof(house[key]) != TYPE_DICTIONARY:
			problems.append("%s bir nesne olmalı" % key)
	if house.has("rewards") and typeof(house["rewards"]) != TYPE_ARRAY:
		problems.append("rewards bir liste olmalı")
	elif house.has("rewards"):
		for reward: Variant in house["rewards"]:
			if not REWARDS.has(reward):
				problems.append("bilinmeyen ödül: %s" % str(reward))
	if not problems.is_empty():
		return problems

	var people: Array = [house["neighbor"]]
	if house.has("residents"):
		if typeof(house["residents"]) != TYPE_ARRAY or house["residents"].is_empty():
			problems.append("residents boş olmayan bir liste olmalı")
		else:
			people.append_array(house["residents"])
	for person: Variant in people:
		if not ResourceLoader.exists("res://assets/%s.png" % str(person)):
			problems.append("görsel yok: assets/%s.png" % str(person))

	problems.append_array(_validate_plan(house["plan"]))
	problems.append_array(_validate_electric(house["electric"]))

	var quake: Dictionary = house["quake"]
	var levels := int(quake.get("levels", 0))
	var budget := int(quake.get("brace_budget", -1))
	if levels < 1 or levels > MAX_LEVELS or budget < 0:
		problems.append("quake: levels 1..%d ve brace_budget >= 0 olmalı" % MAX_LEVELS)
	elif problems.is_empty():
		var shape := shape_of(house)
		if QuakeLogic.auto_solution(shape.x * shape.y, budget, levels, shape.x).is_empty():
			problems.append("quake: bu destek sayısıyla ev hiçbir çatıyla ayakta kalamıyor")
	return problems


static func _validate_plan(plan: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var rooms: Variant = plan.get("rooms", [])
	if typeof(rooms) != TYPE_ARRAY or rooms.is_empty():
		return ["plan.rooms boş"]
	var mins: Array[int] = []
	for room: Variant in rooms:
		if typeof(room) != TYPE_DICTIONARY or not ROOM_TYPES.has(room.get("type")) \
				or int(room.get("min_cells", 0)) < 1:
			problems.append("plan.rooms: bilinmeyen oda ya da min_cells < 1: %s" % str(room))
		else:
			mins.append(int(room["min_cells"]))

	var floors := int(plan.get("floors", 1))
	if floors < 1 or floors > MAX_FLOORS:
		problems.append("plan.floors 1..%d olmalı" % MAX_FLOORS)
	elif rooms.size() % floors != 0:
		problems.append("plan: oda sayısı kat sayısına tam bölünmeli")
	elif rooms.size() / floors > MAX_COLUMNS:
		problems.append("plan: bir katta en fazla %d oda olabilir" % MAX_COLUMNS)

	if not _is_cell(plan.get("grid")):
		problems.append("plan.grid [genişlik, yükseklik] olmalı")
		return problems
	var plot := Vector2i(int(plan["grid"][0]), int(plan["grid"][1]))
	if plot.x < 1 or plot.y < 1 or plot.x > MAX_PLOT.x or plot.y > MAX_PLOT.y:
		problems.append("plan.grid 1x1 ile %dx%d arasında olmalı" % [MAX_PLOT.x, MAX_PLOT.y])
	elif mins.size() == rooms.size() and PlanLogic.auto_layout(mins, plot).is_empty():
		problems.append("plan: çırak odaları arsaya sığdıramıyor")
	return problems


static func _validate_electric(electric: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	if not _is_cell(electric.get("grid")):
		return ["electric.grid [genişlik, yükseklik] olmalı"]
	var wall := Vector2i(int(electric["grid"][0]), int(electric["grid"][1]))
	if wall.x < 1 or wall.y < 1 or wall.x > MAX_WALL.x or wall.y > MAX_WALL.y:
		problems.append("electric.grid 1x1 ile %dx%d arasında olmalı" % [MAX_WALL.x, MAX_WALL.y])
	var bulb_cells: Variant = electric.get("bulbs", [])
	if typeof(bulb_cells) != TYPE_ARRAY or bulb_cells.is_empty():
		problems.append("electric.bulbs boş")
		return problems
	var cells: Array = [electric.get("battery")]
	cells.append_array(bulb_cells)
	var seen: Array[Vector2i] = []
	for cell: Variant in cells:
		if not _is_cell(cell) or cell[0] >= wall.x or cell[1] >= wall.y:
			problems.append("electric: hücre alanın dışında: %s" % str(cell))
		elif seen.has(Vector2i(int(cell[0]), int(cell[1]))):
			problems.append("electric: aynı karede iki parça: %s" % str(cell))
		else:
			seen.append(Vector2i(int(cell[0]), int(cell[1])))
	if typeof(electric.get("available")) != TYPE_DICTIONARY:
		problems.append("electric.available bir nesne olmalı")
	if problems.is_empty():
		var bulbs: Array[Vector2i] = []
		bulbs.assign(seen.slice(1))
		if ElectricLogic.auto_solution(seen[0], bulbs, electric["available"]).is_empty():
			problems.append("electric: çırak bu parçalarla devreyi kuramıyor (pil ve lambalar "
					+ "aynı dikdörtgenin kenarında olmalı, kablo yetmeli)")
	return problems


static func _is_cell(value: Variant) -> bool:
	return typeof(value) == TYPE_ARRAY and value.size() == 2 \
		and typeof(value[0]) == TYPE_FLOAT and typeof(value[1]) == TYPE_FLOAT \
		and value[0] >= 0 and value[1] >= 0
