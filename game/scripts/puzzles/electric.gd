extends Node2D
## Elektrik bulmacası (CLAUDE.md §8.3).
##
## Duvarın içi röntgen gibi görünür. Çocuk alttaki tepsiden kablo ve anahtar
## sürükleyip karelere bırakır; parça komşularına göre kendiliğinden döner ve
## yanındaki boşta kalmış kablolar da ona doğru döner.
## Pilden çıkıp pile dönen halka tamamlanınca akım parlayarak akar, lambalar
## yanar; hepsi yanınca disko topu iner. Disko topuna dokununca devam edilir.
##
## Dokunuşlar: tepsiden sürükle = yeni parça · parçayı sürükle = taşı / tepsiye at
## · kabloya dokun = döndür · anahtara dokun = aç/kapat · pile dokun = devreyi dürt
## (devre açıksa boştaki uçlardan kıvılcım çıkar, kedi kabarır).
##
## Kablolar kodla çizilir (akım animasyonu için); öbür çizimler geçicidir.

const CELL := 160.0
const TOP := 110.0
const TRAY_RADIUS := 90.0
const BALL_RADIUS := 110.0
const DRAG_THRESHOLD := 30.0
const NEXT_SCENE := "res://scenes/puzzles/quake.tscn"
const DRAFT_KEY := "electric_draft"  # kayıtta yarım kalan devre
const TRAY_TYPES: Array[String] = ["wire_straight", "wire_corner", "switch"]

const CREAM := Color("FFF6E9")
const TOMATO := Color("E5624B")
const OLIVE := Color("8DB36B")
const SKY := Color("8CC7E0")
const SUNFLOWER := Color("F4C95D")
const PLUM := Color("7A5C8E")
const INK := Color("3D2E2A")
const CONCRETE := Color("A9A39A")
const PARTY: Array[Color] = [Color("E5624B"), Color("8CC7E0"), Color("F4C95D"), Color("8DB36B"), Color("7A5C8E")]

enum Mode { IDLE, PRESSED, DRAG, BUSY }

var house_id := ""
var grid := Vector2i.ZERO
var battery := Vector2i.ZERO
var bulbs: Array[Vector2i] = []
var available: Dictionary = {}  # evin verdiği toplam parça
var counts: Dictionary = {}  # tepside kalan parça
var board: Dictionary = {}
var live: Dictionary = {}
var all_lit := false
var won := false  # bütün lambalar en az bir kez yandı

var mode := Mode.IDLE
var touch_index := -1
var held: Dictionary = {}
var drag_pos := Vector2.ZERO
var press_pos := Vector2.ZERO
var press_cell := Vector2i.ZERO

var time := 0.0
var ball_t := 0.0  # 0 = yukarıda, 1 = indi
var cat_puff := 0.0
var sparks: Array[Dictionary] = []  # {"pos", "t"}
var help_visible := false
var helper: HelperApprentice
var going_to := ""


func _ready() -> void:
	Doodles.center_tall(self)
	house_id = HouseData.current_id
	var house := HouseData.get_house(house_id)
	if house.is_empty():
		push_error("Elektrik bulmacası: ev bulunamadı")
		set_process(false)
		return
	var data: Dictionary = house["electric"]
	grid = _cell(data["grid"])
	battery = _cell(data["battery"])
	board[battery] = {"type": "battery"}
	for b: Array in data["bulbs"]:
		bulbs.append(_cell(b))
		board[_cell(b)] = {"type": "bulb"}
	for type in TRAY_TYPES:
		available[type] = int(data["available"].get(type, 0))
	# Çocuk bulmacayı yarım bıraktıysa parçalar bıraktığı yerde durur.
	counts = ElectricLogic.restore(board, Save.get_house_value(house_id, DRAFT_KEY), grid, available)

	helper = HelperApprentice.new()
	helper.help_offered.connect(_on_help_offered)
	add_child(helper)
	_refresh()


func _process(delta: float) -> void:
	Doodles.center_tall(self)
	time += delta
	cat_puff = maxf(0.0, cat_puff - delta)
	if won:
		ball_t = minf(1.0, ball_t + delta / 1.2)
	for s in sparks:
		s["t"] += delta / 0.6
	sparks.assign(sparks.filter(func(s: Dictionary) -> bool: return s["t"] < 1.0))
	var active_anim := (not live.is_empty()) or cat_puff > 0.0 or won or (not sparks.is_empty()) or help_visible or mode == Mode.DRAG
	if active_anim:
		queue_redraw()


# --- Dokunma (tek parmak) ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if touch_index == -1:
				touch_index = event.index
				_press(to_local(event.position))
		elif event.index == touch_index:
			touch_index = -1
			_release()
	elif event is InputEventScreenDrag and event.index == touch_index:
		_drag(to_local(event.position))


func _press(pos: Vector2) -> void:
	if helper == null or going_to != "":
		return
	if Doodles.home_hit(to_global(pos)):
		go_home()
		return
	if mode != Mode.IDLE:
		return
	helper.note_activity()
	drag_pos = pos
	if won and ball_t >= 1.0 and pos.distance_to(ball_pos()) <= BALL_RADIUS:
		_finish()
		return
	if help_visible and pos.distance_to(help_pos()) <= Doodles.HELPER_RADIUS:
		_apprentice_solve()
		return
	for k in TRAY_TYPES.size():
		var type := TRAY_TYPES[k]
		if counts[type] > 0 and pos.distance_to(tray_pos(k)) <= TRAY_RADIUS:
			counts[type] -= 1
			held = {"type": type, "rot": 0, "closed": true}
			mode = Mode.DRAG
			Sfx.play("tap")
			return
	var cell := cell_at(pos)
	if not board.has(cell):
		return
	match board[cell]["type"]:
		"battery":
			_poke()
		"bulb":
			Sfx.play("tap")
		_:
			mode = Mode.PRESSED
			press_pos = pos
			press_cell = cell


func _drag(pos: Vector2) -> void:
	drag_pos = pos
	if mode == Mode.PRESSED and pos.distance_to(press_pos) > DRAG_THRESHOLD:
		held = board[press_cell]
		board.erase(press_cell)
		mode = Mode.DRAG
		_refresh()
	elif mode == Mode.DRAG:
		queue_redraw()


func _release() -> void:
	if mode == Mode.PRESSED:
		var piece: Dictionary = board[press_cell]
		if piece["type"] == "switch":
			piece["closed"] = not piece["closed"]
			Sfx.play("click")
		else:
			piece["rot"] = (int(piece["rot"]) + 1) % 4
			Sfx.play("turn")
	elif mode == Mode.DRAG:
		var cell := cell_at(drag_pos)
		if in_grid(cell) and not board.has(cell):
			held["rot"] = ElectricLogic.best_rot(board, cell, held["type"], grid)
			board[cell] = held
			# Yanındaki boşta kalmış kablolar yeni parçaya doğru döner.
			ElectricLogic.settle_neighbors(board, cell, grid)
			Sfx.play("snap")
		else:
			counts[held["type"]] += 1  # tepsiye geri döner
			Sfx.play("pop")
		held = {}
	else:
		return
	mode = Mode.IDLE
	_refresh()


func _refresh() -> void:
	live = ElectricLogic.live_cells(board, battery)
	var was_lit := all_lit
	all_lit = bulbs.all(func(b: Vector2i) -> bool: return live.has(b))
	if all_lit and not was_lit:
		Sfx.play("lights_on")
	if all_lit and not won:
		won = true
		help_visible = false
		helper.note_success()
		Sfx.play("party")
	queue_redraw()


## Pile dokunmak devreyi dürter: devre açıksa boştaki uçlardan kıvılcım çıkar.
func _poke() -> void:
	if all_lit:
		Sfx.play("tap")
		return
	var ends := ElectricLogic.dangling(board)
	if ends.is_empty():
		sparks.append({"pos": cell_center(battery), "t": 0.0})
	for e in ends:
		var dir: Vector2i = ElectricLogic.DIRS[e["side"]]
		sparks.append({"pos": cell_center(e["cell"]) + Vector2(dir) * CELL * 0.5, "t": 0.0})
	cat_puff = 2.0
	Sfx.play("zap")
	helper.note_fail()
	queue_redraw()


# --- Çırak, bitiş ---

func _on_help_offered() -> void:
	if not won:
		help_visible = true
		Sfx.play("apprentice_hey")
		queue_redraw()


## Çırak her şeyi tepsiye döküp halkayı baştan, parça parça kurar.
func _apprentice_solve() -> void:
	help_visible = false
	helper.dismiss()
	var solution := ElectricLogic.auto_solution(battery, bulbs, available)
	if solution.is_empty():
		push_warning("Çırak bu devreyi kuramadı")
		return
	mode = Mode.BUSY
	for cell: Vector2i in board.keys():
		if ElectricLogic.WIRE_TYPES.has(board[cell]["type"]):
			board.erase(cell)
	counts = available.duplicate()
	_refresh()
	var tween := create_tween()
	for step in solution:
		tween.tween_interval(0.25)
		tween.tween_callback(_apprentice_place.bind(step))
	tween.tween_interval(0.3)
	tween.tween_callback(func() -> void: mode = Mode.IDLE)


func _apprentice_place(step: Dictionary) -> void:
	board[step["cell"]] = step["piece"].duplicate()
	counts[step["piece"]["type"]] -= 1
	Sfx.play("snap")
	_refresh()


func _finish() -> void:
	set_process(false)
	_save_solution()
	going_to = NEXT_SCENE
	get_tree().change_scene_to_file(going_to)


func _save_solution() -> void:
	Save.set_house_value(house_id, "electric_layout", ElectricLogic.pieces(board))
	Save.erase_house_value(house_id, DRAFT_KEY)
	Save.mark_puzzle_solved(house_id, "electric")


## Şu an çıkılsa kaybolmaması gerekeni kaydeder (mahalleye dönerken ya da
## uygulama arka plana atılırken). Lambalar bir kez yandıysa bulmaca çözülmüş
## sayılır; yoksa tahtadaki parçalar taslak olarak saklanır ve çocuk döndüğünde
## kaldığı yerden sürer. Elde tutulan parça tepsiye dönmüş sayılır.
func checkpoint() -> void:
	if helper == null or going_to != "":
		return
	if won:
		_save_solution()
		return
	Save.set_house_value(house_id, DRAFT_KEY, ElectricLogic.pieces(board))
	Save.save_game()


## Mahalleye döner (ev düğmesi ya da Android geri tuşu).
func go_home() -> void:
	if going_to != "":
		return
	checkpoint()
	going_to = Flow.TOWN
	Sfx.play("tap")
	get_tree().change_scene_to_file(going_to)


# --- Koordinatlar ---

func _cell(value: Array) -> Vector2i:
	return Vector2i(int(value[0]), int(value[1]))


func origin() -> Vector2:
	return Vector2((get_viewport_rect().size.x - grid.x * CELL) / 2.0, TOP)


func cell_at(pos: Vector2) -> Vector2i:
	return Vector2i(((pos - origin()) / CELL).floor())


func in_grid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid.x and cell.y < grid.y


func cell_center(cell: Vector2i) -> Vector2:
	return origin() + (Vector2(cell) + Vector2(0.5, 0.5)) * CELL


func tray_pos(k: int) -> Vector2:
	return Vector2(get_viewport_rect().size.x / 2.0 + (k - 1) * 340.0, TOP + grid.y * CELL + 120.0)


func side_x(right: bool) -> float:
	var o := origin().x
	return o + grid.x * CELL + o / 2.0 if right else o / 2.0


## Sahnenin koordinatında ekranın üst kenarı (uzun ekranda sahne ortalanır).
func screen_top() -> float:
	return -position.y


## Disko topu ekranın üstünden iner.
func ball_pos() -> Vector2:
	return Vector2(side_x(true), lerpf(screen_top() - 140.0, 330.0, ease(ball_t, 0.4)))


func help_pos() -> Vector2:
	return Vector2(side_x(false), 720.0)


# --- Çizim ---

func _draw() -> void:
	if grid == Vector2i.ZERO:
		return
	var o := origin()
	var wall := Rect2(o, Vector2(grid) * CELL)
	if all_lit:  # parti ışıkları
		for k in 6:
			var p := Vector2(get_viewport_rect().size.x * (k + 0.5) / 6.0, screen_top() + 60.0 + 40.0 * sin(time * 3.0 + k))
			draw_circle(p, 150.0, Color(PARTY[(k + int(time * 4.0)) % PARTY.size()], 0.35))
	draw_rect(wall, PLUM.darkened(0.55))
	var line := Color(SKY, 0.25)
	for x in range(1, grid.x):
		draw_line(o + Vector2(x * CELL, 0), o + Vector2(x * CELL, wall.size.y), line, 3.0)
	for y in range(1, grid.y):
		draw_line(o + Vector2(0, y * CELL), o + Vector2(wall.size.x, y * CELL), line, 3.0)
	draw_rect(wall, INK, false, 8.0)

	for cell: Vector2i in board:
		var flow: int = live.get(cell, -1)
		if not ElectricLogic.WIRE_TYPES.has(board[cell]["type"]):
			# Pil ve lambadan, bağlı olduğu kablolara doğru kısa uçlar çıkar.
			for n in ElectricLogic.links(board, cell):
				var tip := cell_center(cell) + Vector2(n - cell) * CELL * 0.5
				draw_line(cell_center(cell), tip, INK, 40.0)
				draw_line(cell_center(cell), tip, _wire_color(flow if live.has(n) else -1), 26.0)
		_draw_piece(cell_center(cell), board[cell], flow)
	_draw_tray()
	Doodles.cat(self, Vector2(side_x(true), 820.0), cat_puff > 0.0, time)
	for s in sparks:
		Doodles.spark(self, s["pos"], s["t"])
	if won:
		_draw_ball()
	if help_visible:
		Doodles.helper(self, help_pos(), time)
	if mode == Mode.DRAG:
		_draw_piece(drag_pos, held, -1)
	Doodles.home_button(self)


## `flow` >= 0 ise parça canlı halkanın üstündedir; değer halkadaki sırasıdır.
func _draw_piece(c: Vector2, piece: Dictionary, flow: int) -> void:
	match piece["type"]:
		"battery":
			var height := 76.0 * (1.0 + 0.05 * sin(time * 4.0))  # "bana dokun" nabzı
			Doodles.sprite(self, Doodles.tex("battery"), c + Vector2(0, height / 2.0), height)
		"bulb":
			if flow >= 0:
				Doodles.sprite(self, Doodles.tex("bulb_on"), c + Vector2(0, 74), 150.0)
			else:
				Doodles.sprite(self, Doodles.tex("bulb_off"), c + Vector2(0, 68), 130.0)
		_:
			_draw_wire(c, piece, flow)


## Akım varsa halka boyunca ilerleyen parlaklık dalgası, yoksa düz kablo rengi.
func _wire_color(flow: int) -> Color:
	if flow < 0:
		return TOMATO
	return SUNFLOWER.lerp(CREAM, 0.5 + 0.5 * sin(time * 9.0 - flow * 0.9))


func _draw_wire(c: Vector2, piece: Dictionary, flow: int) -> void:
	var color := _wire_color(flow)
	var sides := ElectricLogic.sides_of(piece)
	var is_switch: bool = piece["type"] == "switch"
	var inner := 34.0 if is_switch else 0.0  # anahtarın ortası boştur
	for pass_color: Color in [INK, color]:
		var width := 40.0 if pass_color == INK else 26.0
		for side in ElectricLogic.SIDES:
			if sides & side:
				var dir := Vector2(ElectricLogic.DIRS[side])
				draw_line(c + dir * inner, c + dir * CELL * 0.5, pass_color, width)
		if not is_switch:
			draw_circle(c, width / 2.0, pass_color)
	if is_switch:
		var axis := Vector2.RIGHT if sides & ElectricLogic.RIGHT else Vector2.DOWN
		var pivot := c - axis * inner
		var tip := c + axis * inner
		if not piece.get("closed", true):  # açık: kol havada
			tip = pivot + (axis * 2.0 * inner).rotated(-0.9)
		draw_line(pivot, tip, INK, 16.0)
		draw_line(pivot, tip, CONCRETE, 8.0)
		draw_circle(pivot, 12.0, INK)
		draw_circle(tip, 16.0, INK)
		draw_circle(tip, 11.0, TOMATO)


func _draw_tray() -> void:
	for k in TRAY_TYPES.size():
		var type := TRAY_TYPES[k]
		var p := tray_pos(k)
		draw_circle(p, TRAY_RADIUS, Color(INK, 0.12))
		if counts[type] > 0:
			_draw_piece(p, {"type": type, "rot": 1 if type == "wire_corner" else 0, "closed": false}, -1)
		# Kalan parça sayısı rakamla değil, noktalarla gösterilir.
		for i in int(counts[type]):
			draw_circle(p + Vector2(-105.0 + (i % 8) * 30.0, 108.0 + (i / 8) * 28.0), 10.0, INK)


func _draw_ball() -> void:
	var p := ball_pos()
	draw_line(Vector2(p.x, screen_top() - 20.0), p - Vector2(0, 110), CONCRETE, 8.0)
	draw_set_transform(p, sin(time * 3.0) * 0.12 if all_lit else 0.0, Vector2.ONE)
	Doodles.sprite(self, Doodles.tex("disco_ball"), Vector2(0, 120), 240.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if ball_t >= 1.0:  # "bana dokun" halkası
		draw_arc(p + Vector2(0, 20), 104.0 + 6.0 * sin(time * 5.0), 0.0, TAU, 40, SUNFLOWER, 8.0)
