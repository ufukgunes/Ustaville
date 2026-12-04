class_name ElectricLogic
extends RefCounted
## Elektrik bulmacasının kuralları (CLAUDE.md §8.3). Durum tutmaz, çizim yapmaz.
##
## Tahta: Vector2i hücre -> parça sözlüğü {"type", "rot", "closed"}.
## Türler: battery, bulb, wire_straight, wire_corner, switch.
## Pil ve lamba dört yandan bağlanır; kablolar yalnızca uçlarından.
## Bir lamba ancak pilden çıkıp pile dönen kapalı bir halkanın üstündeyse yanar.
## Halka aramak genel bir çizge araması olduğu için lambaların dallanmasıyla
## seri / paralel devreler de aynı kuralla çalışır.

const UP := 1
const RIGHT := 2
const DOWN := 4
const LEFT := 8
const ALL := 15
const SIDES: Array[int] = [UP, RIGHT, DOWN, LEFT]
const DIRS := {UP: Vector2i(0, -1), RIGHT: Vector2i(1, 0), DOWN: Vector2i(0, 1), LEFT: Vector2i(-1, 0)}
const CORNER_SIDES: Array[int] = [UP | RIGHT, RIGHT | DOWN, DOWN | LEFT, LEFT | UP]
const WIRE_TYPES: Array[String] = ["wire_straight", "wire_corner", "switch"]


static func opposite(side: int) -> int:
	return ((side << 2) | (side >> 2)) & ALL


## Parçanın bağlantı uçları (yan bit maskesi).
static func sides_of(piece: Dictionary) -> int:
	var rot := int(piece.get("rot", 0))
	match piece["type"]:
		"wire_straight", "switch":
			return (LEFT | RIGHT) if rot % 2 == 0 else (UP | DOWN)
		"wire_corner":
			return CORNER_SIDES[rot % 4]
	return ALL


static func conducts(piece: Dictionary) -> bool:
	return piece["type"] != "switch" or bool(piece.get("closed", true))


## Hücrenin akım geçebilen komşuları: iki parçanın uçları birbirine bakmalı.
static func links(board: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var piece: Dictionary = board[cell]
	if not conducts(piece):
		return result
	var sides := sides_of(piece)
	for side in SIDES:
		if sides & side:
			var n: Vector2i = cell + DIRS[side]
			if board.has(n) and conducts(board[n]) and sides_of(board[n]) & opposite(side):
				result.append(n)
	return result


## Pilden geçen kapalı halkaların üstündeki hücreler: hücre -> halkadaki sırası.
## Sıra, akımın akış animasyonu için kullanılır.
static func live_cells(board: Dictionary, battery: Vector2i) -> Dictionary:
	var live := {}
	var path: Array[Vector2i] = [battery]
	_walk(board, battery, battery, path, live)
	return live


static func _walk(board: Dictionary, battery: Vector2i, cell: Vector2i, path: Array[Vector2i], live: Dictionary) -> void:
	for n in links(board, cell):
		if n == battery:
			if path.size() > 2:  # geldiği yoldan geri dönmek halka değildir
				for i in path.size():
					if not live.has(path[i]):
						live[path[i]] = i
		elif not path.has(n):
			path.append(n)
			_walk(board, battery, n, path, live)
			path.pop_back()


## Boşa bakan kablo uçları: [{"cell", "side"}]. Kıvılcımlar buradan çıkar.
static func dangling(board: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for cell: Vector2i in board:
		var piece: Dictionary = board[cell]
		if not WIRE_TYPES.has(piece["type"]):
			continue
		var sides := sides_of(piece)
		for side in SIDES:
			if sides & side:
				var n: Vector2i = cell + DIRS[side]
				if not board.has(n) or not (sides_of(board[n]) & opposite(side)):
					result.append({"cell": cell, "side": side})
	return result


## Bırakılan parçanın komşularına en iyi bağlanan yönü. Her uç için puan:
## kablo ucuna bağlanmak 4, pile ya da lambaya dayanmak 2, boş kareye bakmak 1,
## duvara ya da sırtını dönmüş bir kabloya bakmak 0.
static func best_rot(board: Dictionary, cell: Vector2i, type: String, grid: Vector2i) -> int:
	var best := 0
	var best_score := -1
	for rot in (4 if type == "wire_corner" else 2):
		var sides := sides_of({"type": type, "rot": rot})
		var score := 0
		for side in SIDES:
			if not (sides & side):
				continue
			var n: Vector2i = cell + DIRS[side]
			if not board.has(n):
				if n.x >= 0 and n.y >= 0 and n.x < grid.x and n.y < grid.y:
					score += 1
			elif sides_of(board[n]) & opposite(side):
				score += 4 if WIRE_TYPES.has(board[n]["type"]) else 2
		if score > best_score:
			best = rot
			best_score = score
	return best


## Parçanın, karşısında kendisine bakan bir uç bulan uçlarının sayısı.
static func connected_ends(board: Dictionary, cell: Vector2i) -> int:
	var sides := sides_of(board[cell])
	var result := 0
	for side in SIDES:
		if sides & side:
			var n: Vector2i = cell + DIRS[side]
			if board.has(n) and sides_of(board[n]) & opposite(side):
				result += 1
	return result


## `cell` karesine yeni parça konunca komşu kablolar yeniden yerleşir: bir komşu
## başka yöne dönünce daha çok uca bağlanacaksa döner. İki ucu da bağlı kablo
## yerinden oynamaz. Dönen kareleri döndürür.
static func settle_neighbors(board: Dictionary, cell: Vector2i, grid: Vector2i) -> Array[Vector2i]:
	var turned: Array[Vector2i] = []
	for side in SIDES:
		var n: Vector2i = cell + DIRS[side]
		if not board.has(n) or not WIRE_TYPES.has(board[n]["type"]):
			continue
		var piece: Dictionary = board[n]
		var old_rot := int(piece.get("rot", 0))
		var before := connected_ends(board, n)
		piece["rot"] = best_rot(board, n, piece["type"], grid)
		if connected_ends(board, n) > before:
			turned.append(n)
		else:
			piece["rot"] = old_rot
	return turned


## Tahtadaki kablo ve anahtarlar, kayda yazılacak biçimde:
## [{"type", "x", "y", "rot", "closed"}]. Pil ve lambalar evin verisinden gelir.
static func pieces(board: Dictionary) -> Array:
	var result: Array = []
	for cell: Vector2i in board:
		var piece: Dictionary = board[cell]
		if WIRE_TYPES.has(piece["type"]):
			result.append({"type": piece["type"], "x": cell.x, "y": cell.y,
					"rot": int(piece.get("rot", 0)), "closed": bool(piece.get("closed", true))})
	return result


## Kayıttaki yarım devreyi (pieces() çıktısı) tahtaya geri koyar ve tepside kalan
## parça sayılarını döndürür. Bu eve uymayan parça atlanır: alan dışında, dolu
## karede ya da o türden tepside kalmamışsa.
static func restore(board: Dictionary, saved: Variant, grid: Vector2i, available: Dictionary) -> Dictionary:
	var counts := available.duplicate()
	if typeof(saved) != TYPE_ARRAY:
		return counts
	for item: Variant in saved:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var x: Variant = item.get("x")
		var y: Variant = item.get("y")
		var rot: Variant = item.get("rot", 0)
		if not (_is_number(x) and _is_number(y) and _is_number(rot)):
			continue
		var type := str(item.get("type", ""))
		var cell := Vector2i(int(x), int(y))
		if not WIRE_TYPES.has(type) or int(counts.get(type, 0)) <= 0 or board.has(cell) \
				or cell.x < 0 or cell.y < 0 or cell.x >= grid.x or cell.y >= grid.y:
			continue
		var open: bool = typeof(item.get("closed")) == TYPE_BOOL and not item["closed"]
		board[cell] = {"type": type, "rot": posmod(int(rot), 4), "closed": not open}
		counts[type] = int(counts[type]) - 1
	return counts


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


## Çırağın çözümü: pil ve lambaları çevreleyen dikdörtgenin kenarından geçen
## halka. Saat yönünde sıralı [{"cell", "piece"}] döner; kuramazsa boş dizi.
static func auto_solution(battery: Vector2i, bulbs: Array[Vector2i], available: Dictionary) -> Array[Dictionary]:
	var special: Array[Vector2i] = [battery]
	special.append_array(bulbs)
	var box := Rect2i(battery, Vector2i.ONE)
	for cell in special:
		box = box.expand(cell).expand(cell + Vector2i.ONE)
	var a := box.position
	var b := box.end - Vector2i.ONE
	if b.x == a.x or b.y == a.y:
		return []
	for cell in special:
		if cell.x != a.x and cell.x != b.x and cell.y != a.y and cell.y != b.y:
			return []

	var ring: Array[Vector2i] = []
	for x in range(a.x, b.x):
		ring.append(Vector2i(x, a.y))
	for y in range(a.y, b.y):
		ring.append(Vector2i(b.x, y))
	for x in range(b.x, a.x, -1):
		ring.append(Vector2i(x, b.y))
	for y in range(b.y, a.y, -1):
		ring.append(Vector2i(a.x, y))

	var corner_rot := {a: 1, Vector2i(b.x, a.y): 2, b: 3, Vector2i(a.x, b.y): 0}
	var left := {
		"wire_straight": int(available.get("wire_straight", 0)),
		"wire_corner": int(available.get("wire_corner", 0)),
		"switch": int(available.get("switch", 0)),
	}
	var result: Array[Dictionary] = []
	for cell in ring:
		if special.has(cell):
			continue
		var piece := {"type": "wire_straight", "rot": 0 if (cell.y == a.y or cell.y == b.y) else 1, "closed": true}
		if corner_rot.has(cell):
			piece = {"type": "wire_corner", "rot": corner_rot[cell], "closed": true}
		elif left["wire_straight"] == 0:
			piece["type"] = "switch"
		if left[piece["type"]] == 0:
			return []
		left[piece["type"]] -= 1
		result.append({"cell": cell, "piece": piece})
	return result
