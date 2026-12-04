extends Node2D
## İstek kartı (CLAUDE.md §7): komşunun isteği yazısız, resimlerle anlatılır.
## Konuşma balonunda simgeler sırayla belirir: her yatak odası için bir yatak,
## tek katlı ev, tekerlekli sandalye (= rampa ve geniş kapı), evcil hayvan.
## Çekiçli düğmeye dokununca evin sıradaki bulmacası açılır.

const ICON := 230.0
const GO_RADIUS := 105.0

const CREAM := Color("FFF6E9")
const SUNFLOWER := Color("F4C95D")
const PLUM := Color("7A5C8E")
const SKY := Color("8CC7E0")
const INK := Color("3D2E2A")
const BRICK := Color("B5553C")
const CONCRETE := Color("A9A39A")
const SIMIT := Color("C98A4B")

var house_id := ""
var icons: Array[String] = []
var neighbor: Texture2D
var usta: Texture2D = preload("res://assets/usta.png")
var time := 0.0
var shown := 0  # ses için: şimdiye kadar beliren simge sayısı
var going_to := ""
var touch_index := -1


func _ready() -> void:
	Doodles.center_tall(self)
	house_id = HouseData.current_id
	var house := HouseData.get_house(house_id)
	var request: Dictionary = house.get("request", {})
	for i in int(request.get("bedrooms", 0)):
		icons.append("bed")
	if request.get("single_floor", false):
		icons.append("one_floor")
	if request.get("ramp", false):
		icons.append("wheelchair")
	if request.get("pet") != null:
		icons.append("cat")
	var path := "res://assets/%s.png" % house.get("neighbor", "")
	neighbor = load(path) if ResourceLoader.exists(path) else usta


func _process(delta: float) -> void:
	Doodles.center_tall(self)
	time += delta
	var visible_now := icons_visible()
	if visible_now > shown:
		shown = visible_now
		Sfx.play("pop")
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and touch_index == -1:
		touch_index = event.index
		_press(to_local(event.position))
	elif event is InputEventScreenTouch and not event.pressed and event.index == touch_index:
		touch_index = -1


## Mahalleye döner (ev düğmesi ya da Android geri tuşu).
func go_home() -> void:
	if going_to == "":
		going_to = Flow.TOWN
		Sfx.play("tap")
		get_tree().change_scene_to_file(going_to)


func _press(pos: Vector2) -> void:
	if Doodles.home_hit(to_global(pos)):
		go_home()
	elif going_to == "" and pos.distance_to(go_pos()) <= GO_RADIUS:
		var solved := {}
		for puzzle in Flow.PUZZLE_ORDER:
			solved[puzzle] = Save.is_puzzle_solved(house_id, puzzle)
		going_to = Flow.next_step(solved, Save.get_house_value(house_id, "moved_in", false) == true)
		Sfx.play("tap")
		get_tree().change_scene_to_file(going_to)


## Simgeler yarım saniye arayla belirir.
func icons_visible() -> int:
	return clampi(int((time - 0.4) / 0.5) + 1, 0, icons.size()) if time >= 0.4 else 0


func center_x() -> float:
	return get_viewport_rect().size.x / 2.0


func go_pos() -> Vector2:
	return Vector2(center_x() + 300.0, 880.0)


func bubble_rect() -> Rect2:
	return Rect2(center_x() - 220.0, 130.0, 1040.0, 560.0)


func _draw() -> void:
	var cx := center_x()
	Doodles.sprite_fit(self, neighbor, Vector2(cx - 590.0, 1010.0), Vector2(700.0, 760.0))

	var bubble := bubble_rect()
	var tail := PackedVector2Array([bubble.position + Vector2(0, 330), bubble.position + Vector2(-110, 420), bubble.position + Vector2(0, 430)])
	draw_colored_polygon(tail, Color.WHITE)
	draw_polyline(tail, INK, 8.0)
	draw_rect(bubble, Color.WHITE)
	draw_rect(bubble, INK, false, 8.0)
	draw_line(bubble.position + Vector2(0, 336), bubble.position + Vector2(0, 424), Color.WHITE, 10.0)

	var cols := mini(icons.size(), 4)
	var rows := ceili(icons.size() / 4.0)
	for k in icons_visible():
		var cell := Vector2(k % 4 - (cols - 1) / 2.0, k / 4 - (rows - 1) / 2.0) * ICON
		var age := time - 0.4 - k * 0.5
		var s := 1.0 + 0.5 * maxf(0.0, 1.0 - age / 0.2)  # belirirken büyükten küçülür
		draw_set_transform(bubble.get_center() + cell, 0.0, Vector2(s, s))
		_draw_icon(icons[k])
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	Doodles.sprite(self, usta, Vector2(cx + 640.0, 1040.0), 420.0)
	var g := go_pos()
	Doodles.button(self, g, GO_RADIUS * (1.0 + 0.05 * sin(time * 4.0)), SUNFLOWER)
	draw_set_transform(g, -0.6, Vector2.ONE)  # çekiç
	draw_rect(Rect2(-9, -30, 18, 90), SIMIT)
	draw_rect(Rect2(-9, -30, 18, 90), INK, false, 4.0)
	draw_rect(Rect2(-42, -62, 84, 40), CONCRETE)
	draw_rect(Rect2(-42, -62, 84, 40), INK, false, 5.0)
	Doodles.home_button(self)


## Geçerli transform'un (0,0) noktasına ortalı simge çizer.
func _draw_icon(icon: String) -> void:
	match icon:
		"bed":
			draw_rect(Rect2(-80, -50, 18, 100), SIMIT)
			draw_rect(Rect2(-80, -50, 18, 100), INK, false, 5.0)
			draw_rect(Rect2(-62, 0, 142, 40), PLUM)
			draw_rect(Rect2(-62, 0, 142, 40), INK, false, 5.0)
			draw_rect(Rect2(-56, -26, 50, 26), CREAM)
			draw_rect(Rect2(-56, -26, 50, 26), INK, false, 5.0)
			draw_rect(Rect2(64, 40, 14, 22), INK)
		"one_floor":
			draw_rect(Rect2(-62, -10, 124, 70), BRICK)
			draw_rect(Rect2(-62, -10, 124, 70), INK, false, 5.0)
			draw_rect(Rect2(-14, 16, 28, 44), CREAM)
			var roof := PackedVector2Array([Vector2(-82, -10), Vector2(0, -62), Vector2(82, -10), Vector2(-82, -10)])
			draw_colored_polygon(roof, SUNFLOWER)
			draw_polyline(roof, INK, 5.0)
		"wheelchair":
			draw_arc(Vector2(-6, 30), 46.0, 0.0, TAU, 32, INK, 9.0)
			draw_circle(Vector2(-6, 30), 8.0, INK)
			draw_arc(Vector2(62, 62), 14.0, 0.0, TAU, 16, INK, 7.0)
			draw_polyline([Vector2(-34, -60), Vector2(-34, 4), Vector2(34, 4), Vector2(62, 52)], SKY.darkened(0.3), 12.0)
			draw_polyline([Vector2(-34, -60), Vector2(-34, 4), Vector2(34, 4), Vector2(62, 52)], INK, 4.0)
			draw_line(Vector2(-56, -60), Vector2(-34, -60), INK, 8.0)
		"cat":
			Doodles.cat(self, Vector2.ZERO, false, time)
