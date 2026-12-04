extends Node2D
## Deprem Masası (CLAUDE.md §8.4).
##
## Evin kesiti komik bir sallama masasının üstünde durur. Çocuk soldaki çapraz
## destekleri bölmelere sürükler, sağdan hafif ya da ağır çatıyı seçer ve büyük
## düğmeye basar. Masa artan şiddette sallanır. Evin kaç bölme ve kaç kat olduğu
## veriden gelir (HouseData.shape); bölmeler ekrana sığacak kadar küçülür.
##   Ayakta kalırsa damga vurulur; damgaya dokununca komşu taşınır.
##   Çökerse çatı şapka gibi uçar, duvarlar yumuşakça yatar, ev kendini toplar
##   ve usta bir ipucu parlatır. Kimse zarar görmez, yıkım sesi yok.
##
## Sonuç QuakeLogic'ten gelir (deterministik); buradaki sallanma ve çökme yalnızca
## o sonuca göre oynatılan animasyondur. Çizimler geçicidir.

const BAY_MAX := 220.0  # tek katlı, üç bölmeli evde bir bölmenin kenarı
const HOUSE_TOP := 30.0  # çatının çıkabileceği en üst nokta
const PLATFORM_Y := 655.0
const TABLE_WIDTH := 800.0
## Masa görselinde tabla + yayların bittiği yer ve düğmenin merkezi (oran olarak).
const TABLE_SPLIT := 0.5
const TABLE_BUTTON := Vector2(0.254, 0.755)
const SIDE := 760.0  # tepsi ve çatı düğmelerinin ortadan uzaklığı
const BUTTON_RADIUS := 70.0
const TRAY_RADIUS := 75.0
const ROOF_RADIUS := 95.0
const STAMP_RADIUS := 130.0
const LEVEL_SECONDS := 1.6
const COLLAPSE_SECONDS := 2.6
const AMPLITUDES: Array[float] = [8.0, 18.0, 32.0, 40.0, 48.0]
const NEXT_SCENE := "res://scenes/house_play.tscn"
const DRAFT_KEY := "quake_draft"  # kayıtta yarım kalan yerleşim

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
var columns := 1
var floors := 1
var bay := BAY_MAX  # bir bölmenin kenarı (piksel)
## Önce zemin kat (soldan sağa), sonra üst kat.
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
var going_to := ""


func _ready() -> void:
	Doodles.center_tall(self)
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
	var shape := HouseData.shape(house_id)
	columns = shape.x
	floors = shape.y
	for i in columns * floors:
		braces.append(false)
	# Çocuk bulmacayı yarım bıraktıysa destekler ve çatı bıraktığı gibi durur.
	var draft: Variant = Save.get_house_value(house_id, DRAFT_KEY)
	var saved := QuakeLogic.braces_from(draft, braces.size(), budget)
	if not saved.is_empty():
		braces = saved
		heavy = typeof(draft.get("heavy")) == TYPE_BOOL and draft["heavy"]
	bay = fit_bay(columns, floors)

	helper = HelperApprentice.new()
	helper.help_offered.connect(_on_help_offered)
	add_child(helper)


func _process(delta: float) -> void:
	Doodles.center_tall(self)
	time += delta
	t += delta
	Sfx.duck_bgm(mode == Mode.SHAKING or mode == Mode.COLLAPSE)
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
				hint = QuakeLogic.hint(braces, heavy, levels, budget, columns)
				Sfx.play("pop")
				helper.note_fail()
	# Her karede çizilir: bu sahnede durgun an yok (IDLE'da "bana bas" halkası
	# atar, SAFE'te damga parlar). Koşullu yapılırsa yönlendirme donar.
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
		drag_pos = to_local(event.position)


func _press(pos: Vector2) -> void:
	if helper == null or going_to != "":  # sahne kurulamadı, atlanıyor ya da çıkılıyor
		return
	if Doodles.home_hit(to_global(pos)):
		go_home()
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
	var hit := bay_at(pos)
	if hit >= 0 and braces[hit]:
		braces[hit] = false  # yerindeki desteği eline alır
		mode = Mode.DRAG
		Sfx.play("tap")


func _release() -> void:
	if mode != Mode.DRAG:
		return
	var hit := bay_at(drag_pos)
	if hit >= 0 and not braces[hit]:
		braces[hit] = true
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
	failing_at = QuakeLogic.fail_level(braces, heavy, levels, columns)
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
	var solution := QuakeLogic.auto_solution(braces.size(), budget, levels, columns)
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
	_save_solution()
	going_to = NEXT_SCENE
	get_tree().change_scene_to_file(going_to)


func _save_solution() -> void:
	var house := HouseData.get_house(house_id)
	Save.set_house_value(house_id, "quake_layout", {"braces": braces.duplicate(), "heavy": heavy})
	Save.erase_house_value(house_id, DRAFT_KEY)
	Save.mark_puzzle_solved(house_id, "quake")
	Save.mark_moved_in(house_id, house["rewards"])


## Şu an çıkılsa kaybolmaması gerekeni kaydeder (mahalleye dönerken ya da
## uygulama arka plana atılırken). Damga vurulduysa ev bitmiş sayılır: komşu
## taşınır ve ödüller açılır. Yoksa destekler ve çatı taslak olarak saklanır;
## çocuk döndüğünde kaldığı yerden sürer. Elde tutulan destek tepsiye dönmüş sayılır.
func checkpoint() -> void:
	if helper == null or going_to != "":
		return
	if mode == Mode.SAFE:
		_save_solution()
		return
	Save.set_house_value(house_id, DRAFT_KEY, {"braces": braces.duplicate(), "heavy": heavy})
	Save.save_game()


## Mahalleye döner (ev düğmesi ya da Android geri tuşu).
func go_home() -> void:
	if going_to != "" or helper == null:
		return
	checkpoint()
	going_to = Flow.TOWN
	set_process(false)
	Sfx.play("tap")
	get_tree().change_scene_to_file(going_to)


# --- Yerleşim ---

## Tepside duran destek sayısı (eldeki hariç).
func remaining() -> int:
	return budget - QuakeLogic.count(braces) - (1 if mode == Mode.DRAG else 0)


func center_x() -> float:
	return get_viewport_rect().size.x / 2.0


## Evin (çatısıyla birlikte; en yüksek çatı ağır olandır) masaya ve ekrana
## sığdığı en büyük bölme kenarı.
static func fit_bay(cols: int, rows: int) -> float:
	var roof_per_width := Doodles.roof_height(true, 1.0)  # yükseklik / genişlik
	var eave := 80.0 / BAY_MAX  # çatının yanlardan taşan payı, bölme oranı olarak
	var per_bay := rows + (cols + eave) * roof_per_width + 11.0 / BAY_MAX
	return floorf(minf(BAY_MAX, minf((PLATFORM_Y - HOUSE_TOP) / per_bay, (TABLE_WIDTH - 40.0) / cols)))


## Çizgi kalınlıkları ve paylar bölmeyle birlikte küçülür.
func unit() -> float:
	return bay / BAY_MAX


func house_size() -> Vector2:
	return Vector2(columns * bay, floors * bay)


## `i`. bölme: zemin kat soldan sağa, sonra üst kat.
func bay_rect(i: int) -> Rect2:
	var left := center_x() - house_size().x / 2.0
	@warning_ignore("integer_division")
	var row := i / columns
	return Rect2(left + (i % columns) * bay, PLATFORM_Y - (row + 1) * bay, bay, bay)


func bay_at(pos: Vector2) -> int:
	for i in braces.size():
		if bay_rect(i).has_point(pos):
			return i
	return -1


## Destek tepsisi: üç desteğe kadar tek sütun, daha fazlası iki sütun.
func tray_pos(k: int) -> Vector2:
	if budget <= 3:
		return Vector2(center_x() - SIDE, 300.0 + k * 165.0)
	@warning_ignore("integer_division")
	var row := k / 2
	return Vector2(center_x() - SIDE + (k % 2 - 0.5) * 170.0, 300.0 + row * 165.0)


func roof_pos(is_heavy: bool) -> Vector2:
	return Vector2(center_x() + SIDE, 560.0 if is_heavy else 330.0)


## Masa görselinin ekrandaki yeri: tablanın üstü PLATFORM_Y'dedir.
func table_rect() -> Rect2:
	var table := Doodles.tex("quake_table")
	var height := TABLE_WIDTH * table.get_height() / table.get_width()
	return Rect2(center_x() - TABLE_WIDTH / 2.0, PLATFORM_Y, TABLE_WIDTH, height)


func button_pos() -> Vector2:
	var rect := table_rect()
	return rect.position + TABLE_BUTTON * rect.size


func stamp_pos() -> Vector2:
	return Vector2(center_x(), PLATFORM_Y - house_size().y / 2.0)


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

	# Masa: gövde sabit; tabla ve yaylar (görselin üst yarısı) sallanır.
	var table := Doodles.tex("quake_table")
	var rect := table_rect()
	var src := Vector2(table.get_width(), table.get_height())
	draw_texture_rect_region(table,
			Rect2(rect.position.x, rect.position.y + rect.size.y * TABLE_SPLIT, rect.size.x, rect.size.y * (1.0 - TABLE_SPLIT)),
			Rect2(0.0, src.y * TABLE_SPLIT, src.x, src.y * (1.0 - TABLE_SPLIT)))
	draw_texture_rect_region(table,
			Rect2(rect.position.x + dx, rect.position.y, rect.size.x, rect.size.y * TABLE_SPLIT),
			Rect2(0.0, 0.0, src.x, src.y * TABLE_SPLIT))
	_draw_button()
	_draw_house(dx)
	_draw_tray()
	for is_heavy: bool in [false, true]:
		_draw_roof_button(is_heavy)
	if hint.has("bay"):
		var glow := bay_rect(hint["bay"]).grow(-14.0 * unit())
		draw_rect(glow, Color(SUNFLOWER, 0.35 + 0.25 * sin(time * 6.0)))
		draw_rect(glow, SUNFLOWER, false, 10.0)
	if help_visible:
		Doodles.helper(self, help_pos(), time)
	if mode == Mode.DRAG:
		_draw_brace(drag_pos, 120.0, 0.0, 1.0)
	if mode == Mode.SAFE:
		_draw_stamp()
	Doodles.home_button(self)


## Düğme masa görselinin parçasıdır; burada yalnızca "bana bas" halkası ve
## sallama ilerledikçe sırayla yanan şiddet lambaları çizilir.
func _draw_button() -> void:
	var p := button_pos()
	if mode == Mode.IDLE:
		draw_arc(p, BUTTON_RADIUS + 6.0 * sin(time * 4.0), 0.0, TAU, 40, SUNFLOWER, 8.0)
	elif mode == Mode.SHAKING or mode == Mode.COLLAPSE:
		draw_circle(p, BUTTON_RADIUS * 0.72, Color(INK, 0.3))  # basılı
	var rect := table_rect()
	for level in levels:
		var lit := mode == Mode.SHAKING and t >= level * LEVEL_SECONDS
		var lp := rect.position + Vector2(0.44 + level * 0.09, 0.9) * rect.size
		draw_circle(lp, 14.0 + level * 3.0, SUNFLOWER if lit else PLUM.darkened(0.4))
		draw_arc(lp, 14.0 + level * 3.0, 0.0, TAU, 24, INK, 4.0)

func _draw_house(dx: float) -> void:
	var u := unit()
	var fall := 0.0  # 0 = dik, 1 = yatmış
	if mode == Mode.COLLAPSE:
		fall = ease(clampf(t / 1.4, 0.0, 1.0), 0.5)
		if t > COLLAPSE_SECONDS - 0.4:  # ev kendini toplar
			fall *= (COLLAPSE_SECONDS - t) / 0.4
	var wobble := 0.0
	if mode == Mode.SHAKING:
		wobble = shake_offset() / 900.0

	# Her sütun (üst üste bölmeler) tek parça yatar: sol yarıdakiler sola,
	# sağ yarıdakiler sağa; ortadaki hafifçe eğilir.
	for col in columns:
		var side := signf(col - (columns - 1) / 2.0)
		var foot := bay_rect(col)
		foot.position.x += dx
		var pivot := Vector2(foot.position.x if side < 0.0 else foot.end.x, foot.end.y)
		if side == 0.0:
			pivot.x = foot.get_center().x
		var angle := wobble + side * fall * 1.25 + (fall * 0.12 if side == 0.0 else 0.0)
		draw_set_transform(pivot, angle, Vector2.ONE)
		for row in floors:
			var i := row * columns + col
			var r := bay_rect(i)
			var local := Rect2(r.position + Vector2(dx, 0.0) - pivot, r.size)
			draw_rect(local, CREAM)
			if braces[i]:
				_draw_brace(local.get_center(), bay - 56.0 * u, sin(i * 5.1) * 0.12 if sloppy else 0.0, u)
			draw_rect(local, BRICK, false, 22.0 * u)
			draw_rect(local.grow(11.0 * u), INK, false, 6.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Çatı: sallanırken duvarların tepesiyle birlikte salınır; çökünce şapka gibi
	# havalanıp yana konar.
	var size := house_size()
	var base := Vector2(center_x() + dx + size.y * sin(wobble), PLATFORM_Y - size.y - 11.0 * u)
	var roof_angle := wobble * 1.5
	if mode == Mode.COLLAPSE:
		var k := clampf(t / 1.8, 0.0, 1.0)
		var back := 1.0
		if t > COLLAPSE_SECONDS - 0.4:
			back = (COLLAPSE_SECONDS - t) / 0.4
		base += Vector2(120.0 * k, -520.0 * sin(k * PI) + 60.0 * k) * back
		roof_angle = sin(k * PI) * 0.9 * back
	draw_set_transform(base, roof_angle, Vector2.ONE)
	_draw_roof(heavy, size.x + 80.0 * u)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Tabanı (0,0)'da ortalanmış çatı. Ağır çatı yüksek, kiremitli ve bacalıdır.
func _draw_roof(is_heavy: bool, width: float) -> void:
	Doodles.roof(self, is_heavy, width)


func _draw_roof_button(is_heavy: bool) -> void:
	var p := roof_pos(is_heavy)
	var selected := heavy == is_heavy
	draw_circle(p, ROOF_RADIUS, Color(SUNFLOWER, 0.5) if selected else Color(INK, 0.12))
	if selected:
		draw_arc(p, ROOF_RADIUS, 0.0, TAU, 40, INK, 6.0)
	if hint.get("roof") == "light" and not is_heavy:
		draw_arc(p, ROOF_RADIUS + 10.0 + 6.0 * sin(time * 6.0), 0.0, TAU, 40, SUNFLOWER, 10.0)
	draw_set_transform(p + Vector2(0, Doodles.roof_height(is_heavy, 150.0) / 2.0), 0.0, Vector2.ONE)
	_draw_roof(is_heavy, 150.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_tray() -> void:
	for k in budget:
		draw_circle(tray_pos(k), TRAY_RADIUS, Color(INK, 0.12))
	for k in remaining():
		_draw_brace(tray_pos(k), 110.0, 0.0, 1.0)


## Çapraz destek: zeytin yeşili X ve beş cıvata. Geçerli transform'a göre çizer;
## `u` kalınlık ölçeğidir (küçük bölmelerde incelir).
func _draw_brace(c: Vector2, size: float, tilt: float, u: float) -> void:
	var h := size / 2.0
	for diagonal: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
		var a := c - (diagonal * h).rotated(tilt)
		var b := c + (diagonal * h).rotated(tilt)
		draw_line(a, b, INK, 30.0 * u)
		draw_line(a, b, OLIVE, 18.0 * u)
		for bolt: Vector2 in [a, b]:
			draw_circle(bolt, 15.0 * u, INK)
			draw_circle(bolt, 10.0 * u, CONCRETE)
	draw_circle(c, 17.0 * u, INK)
	draw_circle(c, 12.0 * u, CONCRETE)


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


## Sahne sallanırken kapansa (ev düğmesi, geri tuşu) müzik kısık kalmasın.
func _exit_tree() -> void:
	Sfx.duck_bgm(false)
