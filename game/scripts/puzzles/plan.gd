extends Node2D
## Plan bulmacası (CLAUDE.md §8.2).
##
## Üstten görünen arsa, çevresinde komşunun bahçesi. Odalar minicik başlar ve
## mobilyalar içinden taşar. Çocuk odayı sürükler, köşesinden çekip büyütür.
## Her mobilya bir kare ister: oda yeterince büyüyünce hepsi rahatça oturur.
## Bütün odalar tamam olunca kapı parlar; kapıya dokununca ev yükselir.
##
## Görseller hazır olana kadar her şey paletteki renklerle kodla çizilir.

const CELL := 120.0
const MARGIN := Vector2i(2, 1)  # arsanın çevresindeki bahçe (kare)
const HANDLE_RADIUS := 60.0
const DOOR_RADIUS := 90.0
const HELP_RADIUS := 90.0
const BUILD_SECONDS := 1.6
const NEXT_SCENE := "res://scenes/puzzles/electric.tscn"

const CREAM := Color("FFF6E9")
const SIMIT := Color("C98A4B")
const TOMATO := Color("E5624B")
const OLIVE := Color("8DB36B")
const SUNFLOWER := Color("F4C95D")
const INK := Color("3D2E2A")
const ROOM_COLORS := {
	"bedroom": Color("7A5C8E"),
	"kitchen": Color("F4C95D"),
	"bath": Color("8CC7E0"),
	"living": Color("E5624B"),
}
const CORNERS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]

enum Mode { IDLE, MOVE, RESIZE, BUSY, BUILDING }

var house_id := ""
var plot := Vector2i.ZERO
var types: Array[String] = []
var mins: Array[int] = []
var rects: Array[Rect2i] = []
var order: Array[int] = []  # çizim sırası; sonuncu en üstte
var show_numbers := false
var sloppy := false  # çırak yaptıysa mobilyalar yamuk durur
var solved := false
var overflowing := false

var mode := Mode.IDLE
var active := -1
var touch_index := -1
var drag_start := Rect2i()
var grab_offset := Vector2.ZERO
var anchor := Vector2i.ZERO
var resize_dir := Vector2i.ONE

var time := 0.0
var shake: Dictionary = {}  # oda -> kalan saniye
var cat_angry := 0.0
var build_t := 0.0
var help_visible := false
var helper: HelperApprentice


func _ready() -> void:
	house_id = HouseData.current_id
	var house := HouseData.get_house(house_id)
	if house.is_empty():
		push_error("Plan bulmacası: ev bulunamadı")
		set_process(false)
		return
	plot = Vector2i(int(house["plan"]["grid"][0]), int(house["plan"]["grid"][1]))
	for room: Dictionary in house["plan"]["rooms"]:
		types.append(str(room["type"]))
		mins.append(int(room["min_cells"]))
	rects = PlanLogic.start_layout(types.size(), plot)
	order.assign(range(types.size()))
	show_numbers = bool(HouseData.variant_for(house_id, Save.data["age_group"]).get("show_numbers", false))

	helper = HelperApprentice.new()
	helper.help_offered.connect(_on_help_offered)
	add_child(helper)
	_refresh()


func _process(delta: float) -> void:
	time += delta
	cat_angry = maxf(0.0, cat_angry - delta)
	for i: int in shake.keys():
		shake[i] -= delta
		if shake[i] <= 0.0:
			shake.erase(i)
	if mode == Mode.BUILDING:
		build_t += delta
		if build_t >= BUILD_SECONDS:
			_finish()
	queue_redraw()


# --- Dokunma (tek parmak) ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if touch_index == -1:
				touch_index = event.index
				_press(event.position)
		elif event.index == touch_index:
			touch_index = -1
			_release()
	elif event is InputEventScreenDrag and event.index == touch_index:
		_drag(event.position)


func _press(pos: Vector2) -> void:
	if mode != Mode.IDLE:
		return
	helper.note_activity()
	# Kapı bir köşe tutamağına yakınsa, parmağa hangisi daha yakınsa o kazanır.
	var door_dist := pos.distance_to(door_pos())
	if solved and door_dist <= DOOR_RADIUS and door_dist <= _nearest_corner_dist(pos):
		_start_build()
		return
	if help_visible and pos.distance_to(help_pos()) <= HELP_RADIUS:
		_apprentice_solve()
		return
	for k in range(order.size() - 1, -1, -1):
		var i := order[k]
		var r := rects[i]
		var px := room_px(r)
		for f in CORNERS:
			if pos.distance_to(px.position + px.size * Vector2(f)) <= HANDLE_RADIUS:
				mode = Mode.RESIZE
				anchor = r.position + r.size * (Vector2i.ONE - f)
				resize_dir = f * 2 - Vector2i.ONE
				_grab(i)
				return
		if px.has_point(pos):
			mode = Mode.MOVE
			grab_offset = to_cell(pos) - Vector2(r.position)
			_grab(i)
			return


func _nearest_corner_dist(pos: Vector2) -> float:
	var best := INF
	for r in rects:
		var px := room_px(r)
		for f in CORNERS:
			best = minf(best, pos.distance_to(px.position + px.size * Vector2(f)))
	return best


func _grab(i: int) -> void:
	active = i
	drag_start = rects[i]
	order.erase(i)
	order.append(i)
	Sfx.play("tap")


func _drag(pos: Vector2) -> void:
	var next: Rect2i
	if mode == Mode.MOVE:
		var p := Vector2i((to_cell(pos) - grab_offset).round())
		var size := rects[active].size
		next = Rect2i(p.clamp(-MARGIN, plot + MARGIN - size), size)
	elif mode == Mode.RESIZE:
		var corner := Vector2i(to_cell(pos).round()).clamp(-MARGIN, plot + MARGIN)
		next = PlanLogic.resize(anchor, corner, resize_dir)
	else:
		return
	if next != rects[active]:
		rects[active] = next
		sloppy = false
		Sfx.play("stretch")
		_refresh()


func _release() -> void:
	if mode != Mode.MOVE and mode != Mode.RESIZE:
		return
	if PlanLogic.overlaps_any(active, rects):
		# Odalar üst üste binmez: oda sallanarak eski yerine döner.
		rects[active] = drag_start
		shake[active] = 0.4
		Sfx.play("boing")
		helper.note_fail()
	elif PlanLogic.overflow_cells(rects[active], plot) > 0:
		# Duvar komşunun bahçesine taştı: kedi kızgın bakar.
		cat_angry = 2.0
		Sfx.play("meow_grumpy")
		helper.note_fail()
	mode = Mode.IDLE
	active = -1
	_refresh()


func _refresh() -> void:
	var was_solved := solved
	solved = PlanLogic.is_solved(rects, mins, plot)
	overflowing = false
	for r in rects:
		if PlanLogic.overflow_cells(r, plot) > 0:
			overflowing = true
	if solved and not was_solved:
		Sfx.play("sparkle")


# --- Çırak, inşaat ---

func _on_help_offered() -> void:
	if mode != Mode.BUILDING and not solved:
		help_visible = true
		Sfx.play("apprentice_hey")


## Çırak işi yapar: odalar tek tek, sallanarak yerine oturur; mobilyalar yamuk kalır.
func _apprentice_solve() -> void:
	var target := PlanLogic.auto_layout(mins, plot)
	help_visible = false
	helper.dismiss()
	if target.is_empty():
		push_warning("Çırak bu arsaya yerleşim bulamadı")
		return
	mode = Mode.BUSY
	sloppy = true
	# Önce hepsini kenara çek ki yerleşirken üst üste binmesinler.
	for i in rects.size():
		rects[i] = Rect2i(Vector2i(-MARGIN.x, -MARGIN.y + i), Vector2i.ONE)
	var tween := create_tween()
	for i in rects.size():
		tween.tween_interval(0.5)
		tween.tween_callback(_apprentice_place.bind(i, target[i]))
	tween.tween_interval(0.3)
	tween.tween_callback(func() -> void: mode = Mode.IDLE)


func _apprentice_place(i: int, target: Rect2i) -> void:
	rects[i] = target
	shake[i] = 0.4
	Sfx.play("boing")
	_refresh()


func _start_build() -> void:
	mode = Mode.BUILDING
	build_t = 0.0
	help_visible = false
	helper.note_success()
	Sfx.play("build")


func _finish() -> void:
	set_process(false)
	var layout: Array = []
	for i in rects.size():
		var r := rects[i]
		layout.append({"type": types[i], "x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y})
	Save.set_house_value(house_id, "plan_layout", layout)
	Save.mark_puzzle_solved(house_id, "plan")
	get_tree().change_scene_to_file(NEXT_SCENE)


# --- Koordinatlar ---

## Arsanın sol üst köşesi (ekran pikseli). Arsa ve bahçe ekranda ortalanır.
func plot_origin() -> Vector2:
	var world := Vector2(plot + MARGIN * 2) * CELL
	return (get_viewport_rect().size - world) / 2.0 + Vector2(MARGIN) * CELL


func to_cell(pos: Vector2) -> Vector2:
	return (pos - plot_origin()) / CELL


func room_px(r: Rect2i) -> Rect2:
	return Rect2(plot_origin() + Vector2(r.position) * CELL, Vector2(r.size) * CELL)


## Kapı, en geniş odanın alt duvarının ortasındadır (eşitlikte en alttaki).
## Geniş oda seçilir ki kapı köşe tutamaklarının üstüne binmesin.
func door_pos() -> Vector2:
	var best := 0
	for i in rects.size():
		if rects[i].size.x > rects[best].size.x \
				or (rects[i].size.x == rects[best].size.x and rects[i].end.y > rects[best].end.y):
			best = i
	var px := room_px(rects[best])
	return Vector2(px.get_center().x, px.end.y)


func help_pos() -> Vector2:
	var left := plot_origin().x - MARGIN.x * CELL
	return Vector2(left - 120.0, get_viewport_rect().size.y / 2.0 + 200.0)


# --- Çizim (geçici, kodla) ---

func _draw() -> void:
	if plot == Vector2i.ZERO:
		return
	var o := plot_origin()
	var plot_px := Rect2(o, Vector2(plot) * CELL)
	var world := Rect2(o - Vector2(MARGIN) * CELL, Vector2(plot + MARGIN * 2) * CELL)
	draw_rect(world, OLIVE)
	draw_rect(plot_px, SIMIT.lightened(0.55))
	var grid := Color(INK, 0.18)
	for x in range(1, plot.x):
		draw_line(o + Vector2(x * CELL, 0), o + Vector2(x * CELL, plot_px.size.y), grid, 3.0)
	for y in range(1, plot.y):
		draw_line(o + Vector2(0, y * CELL), o + Vector2(plot_px.size.x, y * CELL), grid, 3.0)
	draw_rect(plot_px, INK, false, 6.0)
	_draw_cat(o)
	for i in order:
		_draw_room(i)
	if solved and mode != Mode.BUILDING:
		_draw_door()
	if help_visible:
		_draw_helper()


func _draw_room(i: int) -> void:
	var r := rects[i]
	var px := room_px(r)
	if shake.has(i):
		px.position.x += sin(time * 60.0) * 10.0
	var base: Color = ROOM_COLORS.get(types[i], SIMIT)
	if mode == Mode.BUILDING:
		# Ev yükselir: duvarın gövdesi altta kalır, tavan yukarı kayar.
		var lift := ease(minf(build_t / (BUILD_SECONDS * 0.75), 1.0), 0.4) * 48.0
		draw_rect(px, base.darkened(0.35))
		draw_rect(px, INK, false, 8.0)
		px.position.y -= lift
	var fill := base.lightened(0.5)
	if i == active and PlanLogic.overlaps_any(i, rects):
		fill = fill.lerp(TOMATO, 0.5)
	draw_rect(px, fill)
	for cx in r.size.x:
		for cy in r.size.y:
			var cell := r.position + Vector2i(cx, cy)
			if cell.x < 0 or cell.y < 0 or cell.x >= plot.x or cell.y >= plot.y:
				draw_rect(Rect2(px.position + Vector2(cx, cy) * CELL, Vector2(CELL, CELL)), Color(TOMATO, 0.45))
	draw_rect(px, INK, false, 8.0)
	_draw_furniture(i, px)
	if mode != Mode.BUILDING:
		for f in CORNERS:
			var c := px.position + px.size * Vector2(f)
			draw_circle(c, 18.0, CREAM)
			draw_arc(c, 18.0, 0.0, TAU, 24, INK, 5.0)
	if show_numbers:
		var a := PlanLogic.area(r)
		var text := "%d × %d = %d   (≥ %d)" % [r.size.x, r.size.y, a, mins[i]]
		var color := OLIVE.darkened(0.45) if a >= mins[i] else INK
		draw_string(ThemeDB.fallback_font, px.position + Vector2(14, -16), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 40, color)


## Her mobilya bir kare ister. Yer varsa kare başına bir tane dizilir;
## yoksa hepsi sıkışır, döner ve odadan taşar.
func _draw_furniture(i: int, px: Rect2) -> void:
	var r := rects[i]
	var cells := PlanLogic.area(r)
	var comfy := cells >= mins[i]
	for k in mins[i]:
		var slot := k % cells
		var center := px.position + (Vector2(slot % r.size.x, slot / r.size.x) + Vector2(0.5, 0.5)) * CELL
		var rot := 0.0
		var s := CELL * 0.62
		if not comfy:
			center += Vector2(sin(k * 2.1), cos(k * 1.7)) * CELL * 0.3
			rot = k * 0.8 + sin(time * 6.0 + k) * 0.35
			s = CELL * 0.7
		elif sloppy:
			rot = sin(k * 7.3 + i) * 0.3
		draw_set_transform(center, rot, Vector2.ONE)
		_draw_item(types[i], s)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_item(type: String, s: float) -> void:
	var body := Rect2(-s / 2.0, -s * 0.4, s, s * 0.8)
	draw_rect(body, ROOM_COLORS.get(type, SIMIT))
	draw_rect(body, INK, false, 4.0)
	match type:
		"bedroom":  # yatak: yastık
			draw_rect(Rect2(-s * 0.4, -s * 0.3, s * 0.3, s * 0.6), CREAM)
		"kitchen":  # ocak: iki göz
			draw_circle(Vector2(-s * 0.2, 0), s * 0.13, INK)
			draw_circle(Vector2(s * 0.2, 0), s * 0.13, INK)
		"bath":  # küvet: su
			draw_circle(Vector2.ZERO, s * 0.25, CREAM)
		_:  # koltuk: minder
			draw_rect(Rect2(-s * 0.3, -s * 0.1, s * 0.6, s * 0.35), CREAM)


func _draw_cat(o: Vector2) -> void:
	var angry := overflowing or cat_angry > 0.0
	var c := o + Vector2((plot.x + 1) * CELL, -CELL * 0.5)
	if angry:
		c.x += sin(time * 40.0) * 4.0
		for k in 10:  # kabarmış tüyler
			var dir := Vector2.from_angle(k * TAU / 10.0)
			draw_line(c + dir * 38.0, c + dir * 54.0, SIMIT.darkened(0.2), 6.0)
	draw_colored_polygon([c + Vector2(-34, -18), c + Vector2(-26, -52), c + Vector2(-6, -30)], SIMIT)
	draw_colored_polygon([c + Vector2(34, -18), c + Vector2(26, -52), c + Vector2(6, -30)], SIMIT)
	draw_circle(c, 38.0, SIMIT)
	draw_arc(c, 38.0, 0.0, TAU, 32, INK, 5.0)
	draw_circle(c + Vector2(-13, -4), 5.0, INK)
	draw_circle(c + Vector2(13, -4), 5.0, INK)
	if angry:
		draw_line(c + Vector2(-24, -20), c + Vector2(-6, -12), INK, 5.0)
		draw_line(c + Vector2(24, -20), c + Vector2(6, -12), INK, 5.0)
		draw_arc(c + Vector2(0, 22), 9.0, PI, TAU, 12, INK, 4.0)
	else:
		draw_arc(c + Vector2(0, 8), 9.0, 0.0, PI, 12, INK, 4.0)


func _draw_door() -> void:
	var p := door_pos()
	var pulse := 1.0 + 0.12 * sin(time * 5.0)
	draw_circle(p, DOOR_RADIUS * pulse, Color(SUNFLOWER, 0.55))
	var door := Rect2(p + Vector2(-38, -24), Vector2(76, 110))  # duvardan dışarı açılır
	draw_rect(door, TOMATO)
	draw_rect(door, INK, false, 6.0)
	draw_circle(p + Vector2(20, 34), 7.0, SUNFLOWER)


func _draw_helper() -> void:
	var p := help_pos() - Vector2(0, absf(sin(time * 4.0)) * 24.0)
	draw_circle(p, 72.0, CREAM)
	draw_arc(p, 72.0, 0.0, TAU, 40, INK, 6.0)
	draw_circle(p + Vector2(-22, 0), 7.0, INK)
	draw_circle(p + Vector2(22, 0), 7.0, INK)
	draw_arc(p + Vector2(0, 18), 22.0, 0.2, PI - 0.2, 16, INK, 5.0)
	draw_set_transform(p + Vector2(10, -58), 0.35, Vector2.ONE)  # yamuk kask
	draw_rect(Rect2(-62, -34, 124, 44), TOMATO)
	draw_rect(Rect2(-62, -34, 124, 44), INK, false, 6.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
