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
const LABEL_FONT := 40
const LABEL_FONT_MIN := 22
const LABEL_INSET := 12.0
const LABEL_PAD := 8.0
const MARGIN := Vector2i(2, 1)  # arsanın çevresindeki bahçe (kare)
const HANDLE_RADIUS := 60.0
const DOOR_RADIUS := 90.0
const BUILD_SECONDS := 1.6
const NEXT_SCENE := "res://scenes/puzzles/electric.tscn"
const DRAFT_KEY := "plan_draft"  # kayıtta yarım kalan yerleşim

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
var going_to := ""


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
	# Çocuk bulmacayı yarım bıraktıysa odalar bıraktığı gibi durur.
	var draft := PlanLogic.layout_from(Save.get_house_value(house_id, DRAFT_KEY),
			types.size(), Rect2i(-MARGIN, plot + MARGIN * 2))
	if not draft.is_empty():
		rects = draft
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
	if _has_anim():
		queue_redraw()


func _has_anim() -> bool:
	if mode == Mode.MOVE or mode == Mode.RESIZE or mode == Mode.BUILDING or mode == Mode.BUSY:
		return true
	# overflowing: taşan duvara kızan kedi titrer.
	if cat_angry > 0.0 or overflowing or not shake.is_empty() or help_visible or solved:
		return true
	for i in rects.size():
		if PlanLogic.area(rects[i]) < mins[i]:
			return true
	return false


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
	if helper == null or going_to != "":
		return
	if Doodles.home_hit(pos):
		go_home()
		return
	if mode != Mode.IDLE:
		return
	helper.note_activity()
	# Kapı bir köşe tutamağına yakınsa, parmağa hangisi daha yakınsa o kazanır.
	var door_dist := pos.distance_to(door_pos())
	if solved and door_dist <= DOOR_RADIUS and door_dist <= _nearest_corner_dist(pos):
		_start_build()
		return
	if help_visible and pos.distance_to(help_pos()) <= Doodles.HELPER_RADIUS:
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
	queue_redraw()


# --- Çırak, inşaat ---

func _on_help_offered() -> void:
	if mode != Mode.BUILDING and not solved:
		help_visible = true
		Sfx.play("apprentice_hey")
		queue_redraw()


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
	_save_solution()
	going_to = NEXT_SCENE
	get_tree().change_scene_to_file(going_to)


func _save_solution() -> void:
	var layout: Array = []
	for i in rects.size():
		var r := rects[i]
		layout.append({"type": types[i], "x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y})
	Save.set_house_value(house_id, "plan_layout", layout)
	Save.erase_house_value(house_id, DRAFT_KEY)
	Save.mark_puzzle_solved(house_id, "plan")


## Şu an çıkılsa kaybolmaması gerekeni kaydeder (mahalleye dönerken ya da
## uygulama arka plana atılırken). Odalar taslak olarak saklanır; çocuk
## döndüğünde kaldığı yerden sürer. Plan geçerli olsa bile kapıya dokunulmadan
## bitmiş sayılmaz: çocuk evin yükselişini kaçırmasın.
func checkpoint() -> void:
	if helper == null or going_to != "":
		return
	if mode == Mode.BUILDING:  # kapıya dokunuldu: plan bitti
		_save_solution()
		return
	var layout := rects.duplicate()
	if active >= 0 and PlanLogic.overlaps_any(active, rects):
		layout[active] = drag_start  # elindeki oda bırakılsa eski yerine dönerdi
	Save.set_house_value(house_id, DRAFT_KEY, PlanLogic.layout_to(layout))
	Save.save_game()


## Mahalleye döner (ev düğmesi ya da Android geri tuşu). İnşaat başladıysa
## beklenir; o zaten sıradaki sahneye geçer.
func go_home() -> void:
	if going_to != "" or mode == Mode.BUILDING:
		return
	checkpoint()
	going_to = Flow.TOWN
	Sfx.play("tap")
	get_tree().change_scene_to_file(going_to)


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
	Doodles.cat(self, o + Vector2((plot.x + 1) * CELL, -CELL * 0.5), overflowing or cat_angry > 0.0, time)
	for i in order:
		_draw_room(i)
	# Etiketler bütün odalardan sonra: sonra çizilen oda etiketin üstünü örtmez.
	if show_numbers and mode != Mode.BUILDING:
		for i in order:
			_draw_label(i)
	if solved and mode != Mode.BUILDING:
		_draw_door()
	if help_visible:
		Doodles.helper(self, help_pos(), time)
	Doodles.home_button(self)


## Odanın ekrandaki dikdörtgeni; sığmayan oda titrerken sağa sola kayar.
func room_draw_px(i: int) -> Rect2:
	var px := room_px(rects[i])
	if shake.has(i):
		px.position.x += sin(time * 60.0) * 10.0
	return px


func _draw_room(i: int) -> void:
	var r := rects[i]
	var px := room_draw_px(i)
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


## 8-10 yaş: "3 × 2 = 6" ve "≥ 6", odanın sol üst köşesinde krem bir etiket.
## Etiket odanın içinde kalır: sığmazsa iki satıra bölünür, gerekirse küçülür.
func label_lines(i: int, width: float, height: float) -> Dictionary:
	var r := rects[i]
	var area := "%d × %d = %d" % [r.size.x, r.size.y, PlanLogic.area(r)]
	var need := "≥ %d" % mins[i]
	var font := ThemeDB.fallback_font
	var one := "%s   (%s)" % [area, need]
	if font.get_string_size(one, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT).x <= width:
		return {"lines": [one], "size": LABEL_FONT}
	var size := LABEL_FONT
	while size > LABEL_FONT_MIN and (font.get_string_size(area, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width
			or font.get_height(size) * 2.0 + LABEL_PAD > height):
		size -= 2
	return {"lines": [area, need], "size": size}


func _draw_label(i: int) -> void:
	var px := room_draw_px(i).grow(-LABEL_INSET)
	var fit := label_lines(i, px.size.x - LABEL_PAD * 2.0, px.size.y)
	var font := ThemeDB.fallback_font
	var size: int = fit["size"]
	var line_h := font.get_height(size)
	var width := 0.0
	for line: String in fit["lines"]:
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var box := Rect2(px.position, Vector2(width + LABEL_PAD * 2.0, line_h * fit["lines"].size() + LABEL_PAD))
	# Kapı belirince ona dokunulur: kapıyı örten etiket çizilmez.
	if solved and box.intersects(Rect2(door_pos() - Vector2.ONE * DOOR_RADIUS, Vector2.ONE * DOOR_RADIUS * 2.0)):
		return
	draw_rect(box, Color(CREAM, 0.92))
	draw_rect(box, INK, false, 3.0)
	var color := OLIVE.darkened(0.45) if PlanLogic.area(rects[i]) >= mins[i] else INK
	for k in fit["lines"].size():
		var baseline := box.position + Vector2(LABEL_PAD, LABEL_PAD * 0.5 + line_h * k + font.get_ascent(size))
		draw_string(font, baseline, fit["lines"][k], HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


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
	Doodles.furniture(self, type, s)


func _draw_door() -> void:
	var p := door_pos()
	var pulse := 1.0 + 0.12 * sin(time * 5.0)
	draw_circle(p, DOOR_RADIUS * pulse, Color(SUNFLOWER, 0.55))
	var door := Rect2(p + Vector2(-38, -24), Vector2(76, 110))  # duvardan dışarı açılır
	draw_rect(door, TOMATO)
	draw_rect(door, INK, false, 6.0)
	draw_circle(p + Vector2(20, 34), 7.0, SUNFLOWER)
