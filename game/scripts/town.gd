extends Node2D
## Mahalle sokağı (CLAUDE.md §7). Her ev bir arsada durur:
##   bitmemiş ev -> komşu arsada bekler, üstünde istek balonu; dokununca istek kartı
##   bitmiş ev   -> ev ve komşusu görünür; dokununca evde oyun
## Evler sırayla açılır: bir sonraki komşu, önceki eve taşınılınca arsasına gelir.
## Sol üstte serbest mod, sağ üstte yetişkin kapısı düğmesi vardır.

## Arka plan görselindeki üç arsanın ön-orta noktası (görselin oranı olarak).
const PLOTS: Array[Vector2] = [Vector2(0.283, 0.775), Vector2(0.5, 0.775), Vector2(0.716, 0.775)]
const TAP_RADIUS := 170.0
const CORNER_RADIUS := 62.0
const UPPER_FLOOR := 130.0  # arsadaki evde her üst katın yüksekliği

const CREAM := Color("FFF6E9")
const SUNFLOWER := Color("F4C95D")
const SKY := Color("8CC7E0")
const INK := Color("3D2E2A")
const BRICK := Color("B5553C")
const TOMATO := Color("E5624B")

var background: Texture2D = preload("res://assets/town_bg.png")
var usta: Texture2D = preload("res://assets/usta.png")
var door: Texture2D = preload("res://assets/door.png")
var neighbors: Dictionary = {}  # ev kimliği -> komşunun dokusu
var time := 0.0
var usta_hop := 0.0
var going_to := ""
var touch_index := -1


func _ready() -> void:
	queue_redraw()


func _process(delta: float) -> void:
	time += delta
	var hopping := usta_hop > 0.0
	usta_hop = maxf(0.0, usta_hop - delta)
	if hopping or has_waiting_neighbor():
		queue_redraw()


func has_waiting_neighbor() -> bool:
	var ids := HouseData.ids()
	for i in mini(ids.size(), PLOTS.size()):
		if is_open(i) and not is_moved_in(ids[i]):
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and touch_index == -1:
		touch_index = event.index
		_press(event.position)
	elif event is InputEventScreenTouch and not event.pressed and event.index == touch_index:
		touch_index = -1


func _press(pos: Vector2) -> void:
	if going_to != "":
		return
	if pos.distance_to(free_build_pos()) <= CORNER_RADIUS:
		_go(Flow.FREE_BUILD)
		return
	if pos.distance_to(parent_pos()) <= CORNER_RADIUS:
		_go(Flow.PARENT_GATE)
		return
	var ids := HouseData.ids()
	for i in mini(ids.size(), PLOTS.size()):
		if not is_open(i):
			continue
		if pos.distance_to(plot_pos(i) - Vector2(0, 130)) <= TAP_RADIUS or pos.distance_to(bubble_pos(i)) <= 90.0:
			HouseData.current_id = ids[i]
			_go(Flow.HOUSE_PLAY if is_moved_in(ids[i]) else Flow.REQUEST_CARD)
			return
	if pos.distance_to(usta_pos() - Vector2(0, 170)) <= TAP_RADIUS:
		usta_hop = 0.5
		Sfx.play("giggle")
		queue_redraw()


func _go(path: String) -> void:
	going_to = path
	Sfx.play("tap")
	get_tree().change_scene_to_file(path)


func is_moved_in(id: String) -> bool:
	return Save.get_house_value(id, "moved_in", false) == true


## Arsa oynanabilir mi? İlk ev hep açıktır; sonrakiler bir önceki ev bitince.
func is_open(i: int) -> bool:
	return i == 0 or is_moved_in(HouseData.ids()[i - 1])


# --- Yerleşim ---

## Arka plan ekranı kırpmadan doldurur (cover).
func bg_rect() -> Rect2:
	var vp := get_viewport_rect().size
	var tex := Vector2(background.get_width(), background.get_height())
	var size := tex * maxf(vp.x / tex.x, vp.y / tex.y)
	return Rect2((vp - size) / 2.0, size)


func plot_pos(i: int) -> Vector2:
	var r := bg_rect()
	return r.position + PLOTS[i] * r.size


func bubble_pos(i: int) -> Vector2:
	return plot_pos(i) + Vector2(120.0, -330.0)


## Usta kaldırımda, ilk arsanın solunda durur. Arsalar gibi o da arka planla
## birlikte yer değiştirir (geniş ekranda ilk komşunun üstüne binmesin); arka
## planın kırpılan kenarlarında bile ekranın içinde kalır.
func usta_pos() -> Vector2:
	var r := bg_rect()
	var feet := minf(r.position.y + 0.97 * r.size.y, get_viewport_rect().size.y - 30.0)
	return Vector2(maxf(r.position.x + r.size.x / 6.0, 130.0), feet)


func free_build_pos() -> Vector2:
	return Doodles.home_pos()


func parent_pos() -> Vector2:
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	var right_pad := 0.0
	var top_pad := 0.0
	if win.x > 0 and win.y > 0:
		right_pad = maxf(0.0, float(win.x - safe.end.x))
		top_pad = maxf(0.0, float(safe.position.y))
	return Vector2(get_viewport_rect().size.x - 100.0 - right_pad, 100.0 + top_pad)


# --- Çizim ---

func _draw() -> void:
	draw_texture_rect(background, bg_rect(), false)
	var ids := HouseData.ids()
	var count := mini(ids.size(), PLOTS.size())
	# Önce evler, sonra komşular: geniş aile görseli yandaki evin arkasında kalmasın.
	for i in count:
		if is_moved_in(ids[i]):
			_draw_house(plot_pos(i), ids[i])
	for i in count:
		if not is_open(i):
			continue
		var p := plot_pos(i)
		var neighbor := _neighbor_texture(ids[i])
		if is_moved_in(ids[i]):
			Doodles.sprite_fit(self, neighbor, p + Vector2(190.0, 20.0), Vector2(260.0, 210.0))
		else:
			Doodles.sprite_fit(self, neighbor, p, Vector2(380.0, 270.0))
			# İstek balonu: içinde minik bir ev, nabız gibi atar.
			var b := bubble_pos(i)
			var r := 78.0 + 6.0 * sin(time * 4.0)
			draw_colored_polygon([b + Vector2(-50, 40), b + Vector2(-95, 110), b + Vector2(-5, 70)], CREAM)
			draw_circle(b, r, CREAM)
			draw_arc(b, r, 0.0, TAU, 40, INK, 6.0)
			draw_rect(Rect2(b + Vector2(-32, -8), Vector2(64, 46)), BRICK)
			draw_set_transform(b + Vector2(0, -8), 0.0, Vector2.ONE)
			Doodles.roof(self, false, 96.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	Doodles.sprite(self, usta, usta_pos() - Vector2(0, sin(usta_hop / 0.5 * PI) * 40.0), 340.0)

	# Serbest mod: üst üste iki blok.
	var f := free_build_pos()
	Doodles.button(self, f, CORNER_RADIUS, SUNFLOWER)
	draw_rect(Rect2(f + Vector2(-30, 0), Vector2(60, 28)), TOMATO)
	draw_rect(Rect2(f + Vector2(-30, 0), Vector2(60, 28)), INK, false, 4.0)
	draw_rect(Rect2(f + Vector2(-16, -30), Vector2(32, 30)), SKY)
	draw_rect(Rect2(f + Vector2(-16, -30), Vector2(32, 30)), INK, false, 4.0)
	# Yetişkin kapısı: küçük, sönük bir kilit.
	var g := parent_pos()
	Doodles.button(self, g, CORNER_RADIUS, CREAM)
	draw_arc(g + Vector2(0, -10), 16.0, PI, TAU, 16, INK, 6.0)
	draw_rect(Rect2(g + Vector2(-22, -10), Vector2(44, 34)), INK)


## Arsadaki bitmiş ev: tuğla gövde, çocuğun seçtiği çatı, kapı. Üst katların
## her birinde iki pencere olur.
func _draw_house(p: Vector2, id: String) -> void:
	var upper := (HouseData.shape(id).y - 1) * UPPER_FLOOR
	var body := Rect2(p + Vector2(-150, -190 - upper), Vector2(300, 210 + upper))
	draw_rect(body, BRICK)
	draw_rect(body, INK, false, 6.0)
	for row in range(1, HouseData.shape(id).y):
		for x: float in [-80.0, 80.0]:
			var window := Rect2(p + Vector2(x - 36.0, -160.0 - row * UPPER_FLOOR), Vector2(72.0, 76.0))
			draw_rect(window, SKY.lightened(0.4))
			draw_rect(window, INK, false, 5.0)
			draw_line(window.position + Vector2(36, 0), window.position + Vector2(36, 76), INK, 4.0)
	var layout: Variant = Save.get_house_value(id, "quake_layout", {})
	draw_set_transform(body.position + Vector2(150, 0), 0.0, Vector2.ONE)
	Doodles.roof(self, bool(layout.get("heavy", false)), 360.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	Doodles.sprite(self, door, p + Vector2(0, 20), 150.0)


## Dokular burada saklanır: çizim komutu yalnızca kimliği tuttuğu için,
## referansı bırakılan doku ekrana gelmeden silinir ve beyaz kutu görünür.
func _neighbor_texture(id: String) -> Texture2D:
	if not neighbors.has(id):
		var path := "res://assets/%s.png" % HouseData.get_house(id).get("neighbor", "")
		neighbors[id] = load(path) if ResourceLoader.exists(path) else usta
	return neighbors[id]
