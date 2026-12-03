extends Node2D
## Bitmiş evde serbest oyun (CLAUDE.md §7). Hedef yok, puan yok; ev bir oyuncaktır.
##
##   Komşu, kedi, mobilyalar: sürükle = taşı (bırakınca yere iner), dokun = zıplar
##   Lambalar: dokun = o odanın ışığı açılır / kapanır
##   Disko topu (ödül): dokun = parti ışıkları
##   Kaydırak (ödül): dokun = komşu ve kedi çatıdan kayar
##   Sol üstteki ev düğmesi mahalleye döner.
##
## Odalar çocuğun Plan bulmacasında kurduğu sırayla dizilir; çatı Deprem
## Masası'nda seçtiği çatıdır.

const ROOM := Vector2(330.0, 300.0)
const GROUND := 900.0
const DRAG_THRESHOLD := 30.0
const GRAVITY := 1400.0
const HOP_SECONDS := 0.5
const SLIDE_SECONDS := 1.4
const SLIDE_HEIGHT := 290.0
const BULB_RADIUS := 75.0
const BALL_RADIUS := 120.0
const HOME_RADIUS := 62.0

const CREAM := Color("FFF6E9")
const OLIVE := Color("8DB36B")
const SKY := Color("8CC7E0")
const INK := Color("3D2E2A")
const BRICK := Color("B5553C")
const PARTY: Array[Color] = [Color("E5624B"), Color("8CC7E0"), Color("F4C95D"), Color("8DB36B"), Color("7A5C8E")]

enum Mode { IDLE, PRESSED, DRAG }

var house_id := ""
var rooms: Array[String] = []
var heavy := false
var lights: Array[bool] = []
var has_slide := false
var has_ball := false
var has_ramp := false
var party := false
var slide_t := -1.0  # < 0: kimse kaymıyor
## Oynanabilir şeyler: {"kind": furniture|cat|neighbor, "type", "pos" (ayak noktası), "hop"}
var things: Array[Dictionary] = []

var neighbor_tex: Texture2D
var bulb_on: Texture2D = preload("res://assets/bulb_on.png")
var bulb_off: Texture2D = preload("res://assets/bulb_off.png")
var ball_tex: Texture2D = preload("res://assets/disco_ball.png")
var ramp_tex: Texture2D = preload("res://assets/ramp.png")
var slide_tex: Texture2D = preload("res://assets/slide.png")

var mode := Mode.IDLE
var touch_index := -1
var active := -1
var press_pos := Vector2.ZERO
var grab := Vector2.ZERO
var time := 0.0
var going_to := ""


func _ready() -> void:
	house_id = HouseData.current_id
	var house := HouseData.get_house(house_id)
	if house.is_empty():
		push_error("Evde oyun: ev bulunamadı")
		set_process(false)
		return
	var layout: Array = Save.get_house_value(house_id, "plan_layout", [])
	if layout.is_empty():
		layout = house["plan"]["rooms"]
	else:
		layout = layout.duplicate()
		layout.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["x"] < b["x"])
	for room: Dictionary in layout:
		rooms.append(str(room["type"]))
		lights.append(true)
	heavy = bool(Save.get_house_value(house_id, "quake_layout", {}).get("heavy", false))
	has_slide = Save.is_unlocked("slide")
	has_ball = Save.is_unlocked("disco_ball")
	has_ramp = bool(house["request"].get("ramp", false))
	var path := "res://assets/%s.png" % house.get("neighbor", "")
	neighbor_tex = load(path) if ResourceLoader.exists(path) else preload("res://assets/usta.png")

	for i in rooms.size():
		var r := room_rect(i)
		for k in 2:
			things.append({"kind": "furniture", "type": rooms[i], "pos": Vector2(r.position.x + r.size.x * (0.3 + k * 0.4), floor_y()), "hop": 0.0})
	things.append({"kind": "cat", "type": "", "pos": Vector2(room_rect(0).get_center().x, floor_y()), "hop": 0.0})
	things.append({"kind": "neighbor", "type": "", "pos": Vector2(room_rect(rooms.size() - 1).get_center().x, floor_y()), "hop": 0.0})
	_restore_layout()


## Çocuğun bıraktığı düzen: eşyaların yeri (ekran ortasına göre x) ve ışıklar.
## Oda sayısı değiştiyse (plan yeniden kurulduysa) eski düzen yok sayılır.
func _restore_layout() -> void:
	var saved: Dictionary = Save.get_house_value(house_id, "play_layout", {})
	var xs: Array = saved.get("things", [])
	var saved_lights: Array = saved.get("lights", [])
	if xs.size() != things.size() or saved_lights.size() != lights.size():
		return
	for i in things.size():
		var x := clampf(center_x() + float(xs[i]), 40.0, get_viewport_rect().size.x - 40.0)
		things[i]["pos"] = Vector2(x, rest_y(x))
	for i in lights.size():
		lights[i] = bool(saved_lights[i])


func _store_layout() -> void:
	var xs: Array = []
	for thing in things:
		xs.append(roundf(thing["pos"].x - center_x()))
	Save.set_house_value(house_id, "play_layout", {"things": xs, "lights": lights.duplicate()})
	Save.save_game()


func _process(delta: float) -> void:
	time += delta
	if slide_t >= 0.0:
		slide_t += delta / SLIDE_SECONDS
		if slide_t >= 1.3:
			slide_t = -1.0
	for i in things.size():
		var thing := things[i]
		thing["hop"] = maxf(0.0, thing["hop"] - delta)
		if mode == Mode.DRAG and i == active:
			continue
		var riding := _slide_progress(thing)
		if riding >= 0.0:
			thing["pos"] = slide_top().lerp(slide_bottom(), ease(riding, 1.6))
		elif thing["pos"].y < rest_y(thing["pos"].x):
			thing["pos"].y = minf(rest_y(thing["pos"].x), thing["pos"].y + GRAVITY * delta)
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
	if going_to != "" or rooms.is_empty():
		return
	if pos.distance_to(home_pos()) <= HOME_RADIUS:
		going_to = Flow.TOWN
		Sfx.play("tap")
		get_tree().change_scene_to_file(going_to)
		return
	for i in range(things.size() - 1, -1, -1):
		if thing_rect(things[i]).has_point(pos):
			mode = Mode.PRESSED
			active = i
			press_pos = pos
			grab = things[i]["pos"] - pos
			return
	for i in rooms.size():
		if pos.distance_to(bulb_pos(i)) <= BULB_RADIUS:
			lights[i] = not lights[i]
			Sfx.play("click")
			_store_layout()
			return
	if has_ball and pos.distance_to(ball_pos()) <= BALL_RADIUS:
		party = not party
		Sfx.play("party" if party else "click")
		return
	if has_slide and slide_t < 0.0 and _near_slide(pos):
		slide_t = 0.0
		Sfx.play("wheee")


func _drag(pos: Vector2) -> void:
	if mode == Mode.PRESSED and pos.distance_to(press_pos) > DRAG_THRESHOLD:
		mode = Mode.DRAG
	if mode == Mode.DRAG:
		var vp := get_viewport_rect().size
		things[active]["pos"] = (pos + grab).clamp(Vector2(40.0, 120.0), Vector2(vp.x - 40.0, GROUND))


func _release() -> void:
	if mode == Mode.PRESSED:
		things[active]["hop"] = HOP_SECONDS
		Sfx.play({"cat": "meow", "neighbor": "giggle"}.get(things[active]["kind"], "boing"))
	elif mode == Mode.DRAG:
		Sfx.play("pop")
		_store_layout()
	mode = Mode.IDLE
	active = -1


# --- Yerleşim ---

func center_x() -> float:
	return get_viewport_rect().size.x / 2.0


func house_rect() -> Rect2:
	var width := rooms.size() * ROOM.x
	return Rect2(center_x() - width / 2.0, GROUND - ROOM.y, width, ROOM.y)


func room_rect(i: int) -> Rect2:
	var h := house_rect()
	return Rect2(h.position.x + i * ROOM.x, h.position.y, ROOM.x, ROOM.y)


func floor_y() -> float:
	return GROUND - 14.0


## Bırakılan şeyin ineceği yükseklik: evin içinde döşeme, dışında çimen.
func rest_y(x: float) -> float:
	var h := house_rect()
	return floor_y() if x > h.position.x and x < h.end.x else GROUND


func bulb_pos(i: int) -> Vector2:
	return Vector2(room_rect(i).get_center().x, room_rect(i).position.y + 70.0)


func ball_pos() -> Vector2:
	return Vector2(house_rect().position.x - 180.0, 330.0)


func home_pos() -> Vector2:
	return Vector2(100.0, 100.0)


## Kaydırak görselinin ekrandaki yeri: direği evin sağ duvarına yaslanır.
func slide_rect() -> Rect2:
	var size := Vector2(SLIDE_HEIGHT * slide_tex.get_width() / slide_tex.get_height(), SLIDE_HEIGHT)
	return Rect2(house_rect().end.x - 6.0, GROUND - size.y + 6.0, size.x, size.y)


## Kayışın başı ve sonu: görseldeki oluğun üst ucu ve yerdeki dudağı.
func slide_top() -> Vector2:
	var r := slide_rect()
	return r.position + r.size * Vector2(0.27, 0.13)


func slide_bottom() -> Vector2:
	var r := slide_rect()
	return Vector2(r.position.x + r.size.x * 0.8, GROUND)


func _near_slide(pos: Vector2) -> bool:
	var closest := Geometry2D.get_closest_point_to_segment(pos, slide_top(), slide_bottom())
	return pos.distance_to(closest) <= 80.0


## Şey şu an kaydıraktaysa 0..1 ilerleme, değilse -1. Kedi komşunun arkasından gelir.
func _slide_progress(thing: Dictionary) -> float:
	if slide_t < 0.0 or thing["kind"] == "furniture":
		return -1.0
	var p := slide_t - (0.3 if thing["kind"] == "cat" else 0.0)
	return p if p >= 0.0 and p <= 1.0 else -1.0


func thing_rect(thing: Dictionary) -> Rect2:
	var p: Vector2 = thing["pos"]
	match thing["kind"]:
		"neighbor":
			return Rect2(p + Vector2(-80, -290), Vector2(160, 290))
		"cat":
			return Rect2(p + Vector2(-65, -110), Vector2(130, 120))
	return Rect2(p + Vector2(-70, -110), Vector2(140, 120))


# --- Çizim ---

func _draw() -> void:
	if rooms.is_empty():
		return
	var vp := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp), SKY.lightened(0.35))
	draw_rect(Rect2(0, GROUND, vp.x, vp.y - GROUND), OLIVE)
	var h := house_rect()

	if has_ramp:
		var ramp_size := Vector2(ramp_tex.get_width(), ramp_tex.get_height()) * (300.0 / ramp_tex.get_width())
		draw_texture_rect(ramp_tex, Rect2(h.position.x - 300.0, GROUND - ramp_size.y + 8.0, 300.0, ramp_size.y), false)
	if has_slide:
		draw_texture_rect(slide_tex, slide_rect(), false)


	for i in rooms.size():
		var r := room_rect(i)
		draw_rect(r, CREAM)
		draw_rect(Rect2(r.position.x, floor_y(), r.size.x, 14.0), Doodles.SIMIT)
		Doodles.sprite(self, bulb_on if lights[i] else bulb_off, bulb_pos(i) + Vector2(0, 50), 100.0)
	for thing in things:
		_draw_thing(thing)
	for i in rooms.size():
		var r := room_rect(i)
		if not lights[i]:
			draw_rect(r, Color(INK, 0.5))  # karanlık oda
		elif party:
			draw_rect(r, Color(PARTY[(i + int(time * 4.0)) % PARTY.size()], 0.3))
		draw_rect(r, BRICK, false, 22.0)
		draw_rect(r.grow(11.0), INK, false, 6.0)
	draw_set_transform(Vector2(center_x(), h.position.y - 11.0), 0.0, Vector2.ONE)
	Doodles.roof(self, heavy, h.size.x + 80.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if has_ball:
		var b := ball_pos()
		draw_line(Vector2(b.x, 0), b - Vector2(0, 110), Doodles.CONCRETE, 8.0)
		draw_set_transform(b, sin(time * 3.0) * 0.15 if party else 0.0, Vector2.ONE)
		Doodles.sprite(self, ball_tex, Vector2(0, 130), 260.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Mahalleye dönüş: küçük ev simgesi.
	var hp := home_pos()
	Doodles.button(self, hp, HOME_RADIUS, CREAM)
	draw_rect(Rect2(hp + Vector2(-22, -4), Vector2(44, 30)), BRICK)
	draw_set_transform(hp + Vector2(0, -4), 0.0, Vector2.ONE)
	Doodles.roof(self, false, 70.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_thing(thing: Dictionary) -> void:
	var p: Vector2 = thing["pos"] - Vector2(0, sin(thing["hop"] / HOP_SECONDS * PI) * 50.0)
	match thing["kind"]:
		"neighbor":
			Doodles.sprite(self, neighbor_tex, p, 290.0)
		"cat":
			Doodles.cat(self, p - Vector2(0, 52), false, time)
		_:
			draw_set_transform(p - Vector2(0, 48), 0.0, Vector2.ONE)
			Doodles.furniture(self, thing["type"], 120.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
