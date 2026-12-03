extends Node2D
## Deprem Masası (CLAUDE.md §8.4).
##
## Evin kesiti komik bir sallama masasının üstünde durur. Çocuk soldaki çapraz
## destekleri bölmelere sürükler, sağdan hafif ya da ağır çatıyı seçer ve büyük
## düğmeye basar. Masa artan şiddette sallanır.
##   Ayakta kalırsa damga vurulur; damgaya dokununca komşu taşınır.
##   Çökerse çatı şapka gibi uçar, duvarlar yumuşakça yatar, ev kendini toplar
##   ve usta bir ipucu parlatır. Kimse zarar görmez, yıkım sesi yok.
##
## Sonuç QuakeLogic'ten gelir (deterministik); buradaki sallanma ve çökme yalnızca
## o sonuca göre oynatılan animasyondur. Çizimler geçicidir.

const BAY := Vector2(260.0, 280.0)
const PLATFORM_Y := 800.0
const SIDE := 760.0  # tepsi ve çatı düğmelerinin ortadan uzaklığı
const BUTTON_RADIUS := 66.0
const TRAY_RADIUS := 75.0
const ROOF_RADIUS := 95.0
const STAMP_RADIUS := 130.0
const LEVEL_SECONDS := 1.6
const COLLAPSE_SECONDS := 2.6
const AMPLITUDES: Array[float] = [8.0, 18.0, 32.0, 40.0, 48.0]
const NEXT_SCENE := "res://scenes/house_play.tscn"

const CREAM := Color("FFF6E9")
const SIMIT := Color("C98A4B")
const TOMATO := Color("E5624B")
const OLIVE := Color("8DB36B")
const SUNFLOWER := Color("F4C95D")
const PLUM := Color("7A5C8E")
const INK := Color("3D2E2A")
const BRICK := Color("B5553C")
const CONCRETE := Color("A9A39A")

enum Mode { IDLE, DRAG, SHAKING, COLLAPSE, SAFE }

var house_id := ""
var levels := 3
var budget := 0
var braces: Array[bool] = []
var heavy := false
var sloppy := false  # çırak yaptıysa destekler yamuk durur
var hint: Dictionary = {}

var mode := Mode.IDLE
var touch_index := -1
var drag_pos := Vector2.ZERO
var t := 0.0  # içinde bulunulan aşamanın süresi
var failing_at := 0  # bu sallamada evin çökeceği şiddet (0 = çökmez)
var time := 0.0
var help_visible := false
var helper: HelperApprentice


func _ready() -> void:
	house_id = HouseData.current_id
	var house := HouseData.get_house(house_id)
	if house.is_empty():
		push_error("Deprem Masası: ev bulunamadı")
		set_process(false)
		return
	if Save.data["settings"].get("hide_quake", false):
		# Ebeveyn Deprem Masası'nı gizlemiş: komşu doğrudan taşınır.
		set_process(false)
		Save.mark_moved_in(house_id, house["rewards"])
		get_tree().change_scene_to_file.call_deferred(NEXT_SCENE)
		return
	levels = int(house["quake"]["levels"])
	budget = int(house["quake"]["brace_budget"])
	var bays := int(house["quake"].get("bays", house["plan"]["rooms"].size()))
	for i in bays:
		braces.append(false)

	helper = HelperApprentice.new()
	helper.help_offered.connect(_on_help_offered)
	add_child(helper)


func _process(delta: float) -> void:
	time += delta
	t += delta
	match mode:
		Mode.SHAKING:
			if failing_at > 0 and t >= (failing_at - 0.4) * LEVEL_SECONDS:
				mode = Mode.COLLAPSE
				t = 0.0
				Sfx.play("whoosh")
			elif t >= levels * LEVEL_SECONDS:
				mode = Mode.SAFE
				t = 0.0
				help_visible = false
				helper.note_success()
				Sfx.play("stamp")
		Mode.COLLAPSE:
			if t >= COLLAPSE_SECONDS:
				# Ev kendini toplar; usta eksik yeri gösterir.
				mode = Mode.IDLE
				hint = QuakeLogic.hint(braces, heavy, levels, budget)
				Sfx.play("pop")
				helper.note_fail()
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
		drag_pos = event.position


func _press(pos: Vector2) -> void:
	if helper == null:  # sahne kurulamadı ya da atlanıyor
		return
	drag_pos = pos
	if mode == Mode.SAFE:
		if t >= 0.6 and pos.distance_to(stamp_pos()) <= STAMP_RADIUS:
			_finish()
		return
	if mode != Mode.IDLE:
		return
	helper.note_activity()
	if help_visible and pos.distance_to(help_pos()) <= Doodles.HELPER_RADIUS:
		_apprentice_solve()
		return
	if pos.distance_to(button_pos()) <= BUTTON_RADIUS:
		_start_shake()
		return
	for is_heavy: bool in [false, true]:
		if pos.distance_to(roof_pos(is_heavy)) <= ROOF_RADIUS:
			if heavy != is_heavy:
				heavy = is_heavy
				hint = {}
				Sfx.play("thunk" if heavy else "tap")
			return
	for k in remaining():
		if pos.distance_to(tray_pos(k)) <= TRAY_RADIUS:
			mode = Mode.DRAG
			Sfx.play("tap")
			return
	var bay := bay_at(pos)
	if bay >= 0 and braces[bay]:
		braces[bay] = false  # yerindeki desteği eline alır
		mode = Mode.DRAG
		Sfx.play("tap")


func _release() -> void:
	if mode != Mode.DRAG:
		return
	var bay := bay_at(drag_pos)
	if bay >= 0 and not braces[bay]:
		braces[bay] = true
		sloppy = false
		hint = {}
		Sfx.play("snap")
	else:
		Sfx.play("pop")  # tepsiye geri döner
	mode = Mode.IDLE


func _start_shake() -> void:
	mode = Mode.SHAKING
	t = 0.0
	hint = {}
	failing_at = QuakeLogic.fail_level(braces, heavy, levels)
	Sfx.play("rumble")


# --- Çırak, bitiş ---

func _on_help_offered() -> void:
	if mode != Mode.SAFE:
		help_visible = true
		Sfx.play("apprentice_hey")


## Çırak destekleri yamuk yumuk takar ve çatıyı seçer; düğmeye çocuk basar.
func _apprentice_solve() -> void:
	help_visible = false
	helper.dismiss()
	var solution := QuakeLogic.auto_solution(braces.size(), budget, levels)
	if solution.is_empty():
		push_warning("Çırak bu evi sağlamlaştıramadı")
		return
	braces.assign(solution["braces"])
	heavy = solution["heavy"]
	sloppy = true
	hint = {}
	Sfx.play("snap")


func _finish() -> void:
	set_process(false)
	var house := HouseData.get_house(house_id)
	Save.set_house_value(house_id, "quake_layout", {"braces": braces.duplicate(), "heavy": heavy})
	Save.mark_puzzle_solved(house_id, "quake")
	Save.mark_moved_in(house_id, house["rewards"])
	get_tree().change_scene_to_file(NEXT_SCENE)


# --- Yerleşim ---

## Tepside duran destek sayısı (eldeki hariç).
func remaining() -> int:
	return budget - QuakeLogic.count(braces) - (1 if mode == Mode.DRAG else 0)


func center_x() -> float:
	return get_viewport_rect().size.x / 2.0


func bay_rect(i: int) -> Rect2:
	var left := center_x() - braces.size() * BAY.x / 2.0
	return Rect2(left + i * BAY.x, PLATFORM_Y - BAY.y, BAY.x, BAY.y)


func bay_at(pos: Vector2) -> int:
	for i in braces.size():
		if bay_rect(i).has_point(pos):
			return i
	return -1


func tray_pos(k: int) -> Vector2:
	return Vector2(center_x() - SIDE, 300.0 + k * 165.0)


func roof_pos(is_heavy: bool) -> Vector2:
	return Vector2(center_x() + SIDE, 560.0 if is_heavy else 330.0)


func button_pos() -> Vector2:
	return Vector2(center_x(), PLATFORM_Y + 178.0)


func stamp_pos() -> Vector2:
	return Vector2(center_x(), PLATFORM_Y - BAY.y / 2.0)


func help_pos() -> Vector2:
	return Vector2(center_x() - SIDE, 920.0)


## Masanın o anki yatay kayması.
func shake_offset() -> float:
	if mode != Mode.SHAKING:
		return 0.0
	var level := mini(int(t / LEVEL_SECONDS), AMPLITUDES.size() - 1)
	return sin(t * 28.0) * AMPLITUDES[level]


# --- Çizim (geçici, kodla) ---

func _draw() -> void:
	if braces.is_empty():
		return
	var cx := center_x()
	var dx := shake_offset()

	# Masa: gövde sabit, tabla ve yaylar sallanır.
	draw_rect(Rect2(cx - 520.0, PLATFORM_Y + 96.0, 1040.0, 170.0), PLUM)
	draw_rect(Rect2(cx - 520.0, PLATFORM_Y + 96.0, 1040.0, 170.0), INK, false, 8.0)
	for k in 4:
		var sx := cx - 390.0 + k * 260.0
		var points := PackedVector2Array()
		for j in 7:
			points.append(Vector2(sx + dx * (1.0 - j / 6.0) + (36.0 if j % 2 == 0 else -36.0), PLATFORM_Y + 36.0 + j * 10.0))
		draw_polyline(points, CONCRETE, 12.0)
	draw_rect(Rect2(cx - 560.0 + dx, PLATFORM_Y, 1120.0, 36.0), SIMIT)
	draw_rect(Rect2(cx - 560.0 + dx, PLATFORM_Y, 1120.0, 36.0), INK, false, 8.0)
	_draw_button()

	_draw_house(dx)
	_draw_tray()
	for is_heavy: bool in [false, true]:
		_draw_roof_button(is_heavy)
	if hint.has("bay"):
		var glow := bay_rect(hint["bay"]).grow(-14.0)
		draw_rect(glow, Color(SUNFLOWER, 0.35 + 0.25 * sin(time * 6.0)))
		draw_rect(glow, SUNFLOWER, false, 10.0)
	if help_visible:
		Doodles.helper(self, help_pos(), time)
	if mode == Mode.DRAG:
		_draw_brace(drag_pos, 120.0, 0.0)
	if mode == Mode.SAFE:
		_draw_stamp()


func _draw_button() -> void:
	var p := button_pos()
	var pressed := mode == Mode.SHAKING or mode == Mode.COLLAPSE
	var r := BUTTON_RADIUS * (0.9 if pressed else 1.0 + 0.05 * sin(time * 4.0))
	draw_circle(p + Vector2(0, 8), r, INK)
	draw_circle(p, r, TOMATO.darkened(0.2) if pressed else TOMATO)
	draw_arc(p, r, 0.0, TAU, 40, INK, 6.0)
	# Şiddet lambaları: sallama ilerledikçe sırayla yanar.
	for level in levels:
		var lit := mode == Mode.SHAKING and t >= level * LEVEL_SECONDS
		var lp := p + Vector2(150.0 + level * 70.0, 0.0)
		draw_circle(lp, 22.0 + level * 5.0, SUNFLOWER if lit else PLUM.darkened(0.4))
		draw_arc(lp, 22.0 + level * 5.0, 0.0, TAU, 24, INK, 5.0)


func _draw_house(dx: float) -> void:
	var n := braces.size()
	var fall := 0.0  # 0 = dik, 1 = yatmış
	if mode == Mode.COLLAPSE:
		fall = ease(clampf(t / 1.4, 0.0, 1.0), 0.5)
		if t > COLLAPSE_SECONDS - 0.4:  # ev kendini toplar
			fall *= (COLLAPSE_SECONDS - t) / 0.4
	var wobble := 0.0
	if mode == Mode.SHAKING:
		wobble = shake_offset() / 900.0

	for i in n:
		var r := bay_rect(i)
		r.position.x += dx
		# Sol yarıdaki bölmeler sola, sağ yarıdakiler sağa yatar; ortadaki hafifçe eğilir.
		var side := signf(i - (n - 1) / 2.0)
		var pivot := Vector2(r.position.x if side < 0.0 else r.end.x, r.end.y)
		if side == 0.0:
			pivot.x = r.get_center().x
		var angle := wobble + side * fall * 1.25 + (fall * 0.12 if side == 0.0 else 0.0)
		draw_set_transform(pivot, angle, Vector2.ONE)
		var local := Rect2(r.position - pivot, r.size)
		draw_rect(local, CREAM)
		if braces[i]:
			_draw_brace(local.get_center(), minf(BAY.x, BAY.y) - 50.0, sin(i * 5.1) * 0.12 if sloppy else 0.0)
			draw_set_transform(pivot, angle, Vector2.ONE)
		draw_rect(local, BRICK, false, 22.0)
		draw_rect(local.grow(11.0), INK, false, 6.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Çatı: çökünce şapka gibi havalanıp yana konar.
	var base := Vector2(center_x() + dx, PLATFORM_Y - BAY.y - 11.0)
	var roof_angle := wobble * 1.5
	if mode == Mode.COLLAPSE:
		var u := clampf(t / 1.8, 0.0, 1.0)
		var back := 1.0
		if t > COLLAPSE_SECONDS - 0.4:
			back = (COLLAPSE_SECONDS - t) / 0.4
		base += Vector2(120.0 * u, -520.0 * sin(u * PI) + 60.0 * u) * back
		roof_angle = sin(u * PI) * 0.9 * back
	draw_set_transform(base, roof_angle, Vector2.ONE)
	_draw_roof(heavy, n * BAY.x + 80.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Tabanı (0,0)'da ortalanmış çatı. Ağır çatı yüksek, kiremitli ve bacalıdır.
func _draw_roof(is_heavy: bool, width: float) -> void:
	var height := width * (0.26 if is_heavy else 0.13)
	var shape := PackedVector2Array([Vector2(-width / 2.0, 0), Vector2(0, -height), Vector2(width / 2.0, 0)])
	if is_heavy:
		var chimney := Rect2(width * 0.2, -height * 0.95, width * 0.09, height * 0.7)
		draw_rect(chimney, CONCRETE)
		draw_rect(chimney, INK, false, 6.0)
	draw_colored_polygon(shape, BRICK if is_heavy else SUNFLOWER)
	if is_heavy:  # kiremit sıraları
		for k in range(1, 4):
			var y := -height * k / 4.0
			var half := width / 2.0 * (1.0 - k / 4.0)
			draw_line(Vector2(-half, y), Vector2(half, y), INK, 5.0)
	shape.append(shape[0])
	draw_polyline(shape, INK, 7.0)


func _draw_roof_button(is_heavy: bool) -> void:
	var p := roof_pos(is_heavy)
	var selected := heavy == is_heavy
	draw_circle(p, ROOF_RADIUS, Color(SUNFLOWER, 0.5) if selected else Color(INK, 0.12))
	if selected:
		draw_arc(p, ROOF_RADIUS, 0.0, TAU, 40, INK, 6.0)
	if hint.get("roof") == "light" and not is_heavy:
		draw_arc(p, ROOF_RADIUS + 10.0 + 6.0 * sin(time * 6.0), 0.0, TAU, 40, SUNFLOWER, 10.0)
	draw_set_transform(p + Vector2(0, 30.0 if is_heavy else 12.0), 0.0, Vector2.ONE)
	_draw_roof(is_heavy, 150.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_tray() -> void:
	for k in budget:
		draw_circle(tray_pos(k), TRAY_RADIUS, Color(INK, 0.12))
	for k in remaining():
		_draw_brace(tray_pos(k), 110.0, 0.0)


## Çapraz destek: zeytin yeşili X ve beş cıvata. Geçerli transform'a göre çizer.
func _draw_brace(c: Vector2, size: float, tilt: float) -> void:
	var h := size / 2.0
	for diagonal: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
		var a := c - (diagonal * h).rotated(tilt)
		var b := c + (diagonal * h).rotated(tilt)
		draw_line(a, b, INK, 30.0)
		draw_line(a, b, OLIVE, 18.0)
		for bolt: Vector2 in [a, b]:
			draw_circle(bolt, 15.0, INK)
			draw_circle(bolt, 10.0, CONCRETE)
	draw_circle(c, 17.0, INK)
	draw_circle(c, 12.0, CONCRETE)


## "Güvenli" damgası: yazısız, yıldızlı mühür. Vurulurken büyükten küçülür.
func _draw_stamp() -> void:
	var p := stamp_pos()
	var s := 1.0 + 1.5 * (1.0 - ease(clampf(t / 0.35, 0.0, 1.0), 0.3))
	draw_set_transform(p, -0.25, Vector2(s, s))
	draw_circle(Vector2.ZERO, STAMP_RADIUS, Color(OLIVE, 0.9))
	draw_arc(Vector2.ZERO, STAMP_RADIUS, 0.0, TAU, 48, INK, 8.0)
	draw_arc(Vector2.ZERO, STAMP_RADIUS - 20.0, 0.0, TAU, 48, CREAM, 6.0)
	var star := PackedVector2Array()
	for k in 10:
		star.append(Vector2.from_angle(k * TAU / 10.0 - PI / 2.0) * (78.0 if k % 2 == 0 else 34.0))
	draw_colored_polygon(star, CREAM)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if t >= 0.6:  # "bana dokun" halkası
		draw_arc(p, STAMP_RADIUS + 14.0 + 6.0 * sin(time * 5.0), 0.0, TAU, 48, SUNFLOWER, 8.0)
