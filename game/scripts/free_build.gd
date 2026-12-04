extends Node2D
## Serbest mod (CLAUDE.md §7): hedef yok, sınır yok. Çocuk alttaki tepsiden
## parça sürükleyip çimene dizer; parçalar görünmez bir ızgaraya oturur.
##
##   Tepsiden sürükle = yeni parça (sınırsız)
##   Parçayı sürükle = taşı · tepsiye geri bırak = sil
##   Sol üstteki ev düğmesi mahalleye döner. Kurulan şey kaydedilir.
##
## Bulmacalarla açılan ödül parçaları (disko topu, kaydırak, ağaç ev, gizli
## geçidin kitaplığı) tepsiye eklenir. Parça çoğaldıkça tepsideki yuvalar
## sıklaşır; dokunma alanı yine de MIN_TOUCH'tan küçülmez.

const GROUND := 820.0
const SNAP := Vector2(80.0, 160.0)
const TRAY_TOP := 880.0
const TRAY_Y := 980.0
const SLOT := 190.0
const SLOT_RADIUS := 85.0
## Parça -> ekrandaki genişliği. Yükseklik görselin oranından gelir.
const WIDTHS := {
	"wall_brick": 160.0, "wall_window": 160.0, "door": 104.0, "door_wide": 160.0,
	"roof_light": 340.0, "roof_heavy": 340.0, "ramp": 320.0, "floor_tile": 320.0,
	"disco_ball": 150.0, "slide": 400.0,
}
const BASE_TYPES: Array[String] = ["wall_brick", "wall_window", "door", "door_wide",
		"roof_light", "roof_heavy", "ramp", "floor_tile"]
const REWARD_TYPES: Array[String] = ["disco_ball", "slide", "treehouse", "secret_passage"]
## Görseli olmayan, Doodles'ta kodla çizilen parçalar -> ekrandaki boyutu.
const DRAWN := {"treehouse": Vector2(260.0, 260.0 * Doodles.TREE_HEIGHT), "secret_passage": Vector2(110.0, 215.0)}
const MIN_TOUCH := 120.0
const TRAY_MARGIN := 60.0

const CREAM := Color("FFF6E9")
const OLIVE := Color("8DB36B")
const SKY := Color("8CC7E0")
const INK := Color("3D2E2A")
const BRICK := Color("B5553C")

var types: Array[String] = []
## Yerdeki parçalar: {"type", "pos"}; pos parçanın alt-orta noktasıdır.
var pieces: Array[Dictionary] = []
var held: Dictionary = {}
var grab := Vector2.ZERO
var drag_pos := Vector2.ZERO
var touch_index := -1
var going_to := ""


func _ready() -> void:
	types.assign(BASE_TYPES)
	for type in REWARD_TYPES:
		if HouseData.is_unlocked(type):
			types.append(type)
	for saved: Dictionary in Save.data.get("free_build", []):
		if WIDTHS.has(saved.get("type")) or DRAWN.has(saved.get("type")):
			pieces.append({"type": saved["type"], "pos": Vector2(saved["x"], saved["y"])})
	queue_redraw()


func _process(_delta: float) -> void:
	if not held.is_empty():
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
	if going_to != "":
		return
	drag_pos = pos
	if Doodles.home_hit(pos):
		go_home()
		return
	for k in types.size():
		if pos.distance_to(slot_pos(k)) <= slot_radius():
			held = {"type": types[k], "pos": pos + Vector2(0, piece_size(types[k]).y / 2.0)}
			grab = held["pos"] - pos
			Sfx.play("tap")
			queue_redraw()
			return
	for i in range(pieces.size() - 1, -1, -1):
		if piece_rect(pieces[i]).has_point(pos):
			held = pieces[i]
			pieces.remove_at(i)
			grab = held["pos"] - pos
			Sfx.play("tap")
			queue_redraw()
			return


## Mahalleye döner (ev düğmesi ya da Android geri tuşu). Kurulan şey zaten kayıtlıdır.
func go_home() -> void:
	if going_to == "":
		going_to = Flow.TOWN
		Sfx.play("tap")
		get_tree().change_scene_to_file(going_to)


func _drag(pos: Vector2) -> void:
	drag_pos = pos
	if not held.is_empty():
		held["pos"] = pos + grab
		queue_redraw()


func _release() -> void:
	if held.is_empty():
		return
	if drag_pos.y >= TRAY_TOP:
		Sfx.play("pop")  # tepsiye geri bırakılan parça silinir
	else:
		held["pos"] = snapped_pos(held["pos"])
		pieces.append(held)
		Sfx.play("snap")
	held = {}
	_persist()
	queue_redraw()


func _persist() -> void:
	var saved: Array = []
	for piece in pieces:
		saved.append({"type": piece["type"], "x": piece["pos"].x, "y": piece["pos"].y})
	Save.data["free_build"] = saved
	Save.save_game()


# --- Yerleşim ---

## Alt-orta noktayı ızgaraya oturtur: yatayda yarım duvar, dikeyde bir kat.
func snapped_pos(pos: Vector2) -> Vector2:
	var floors := clampf(round((GROUND - pos.y) / SNAP.y), 0.0, 4.0)
	var x := clampf(round(pos.x / SNAP.x) * SNAP.x, SNAP.x, get_viewport_rect().size.x - SNAP.x)
	return Vector2(x, GROUND - floors * SNAP.y)


func piece_size(type: String) -> Vector2:
	if DRAWN.has(type):
		return DRAWN[type]
	var texture := Doodles.tex(type)
	var width: float = WIDTHS[type]
	return Vector2(width, width * texture.get_height() / texture.get_width())


func piece_rect(piece: Dictionary) -> Rect2:
	var size := piece_size(piece["type"])
	return Rect2(piece["pos"] - Vector2(size.x / 2.0, size.y), size)


## Yuvalar arası: parça çoksa tepsi ekrana sığsın diye sıklaşır.
func slot_spacing() -> float:
	return minf(SLOT, (get_viewport_rect().size.x - 2.0 * TRAY_MARGIN) / types.size())


func slot_radius() -> float:
	return clampf(slot_spacing() / 2.0 - 4.0, MIN_TOUCH / 2.0, SLOT_RADIUS)


func slot_pos(k: int) -> Vector2:
	return Vector2(get_viewport_rect().size.x / 2.0 + (k - (types.size() - 1) / 2.0) * slot_spacing(), TRAY_Y)


func home_pos() -> Vector2:
	return Doodles.home_pos()


# --- Çizim ---

func _draw() -> void:
	var vp := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp), SKY.lightened(0.35))
	draw_rect(Rect2(0, GROUND, vp.x, vp.y - GROUND), OLIVE)
	for piece in pieces:
		_draw_piece(piece["type"], piece_rect(piece))

	draw_rect(Rect2(0, TRAY_TOP, vp.x, vp.y - TRAY_TOP), CREAM)
	draw_line(Vector2(0, TRAY_TOP), Vector2(vp.x, TRAY_TOP), INK, 6.0)
	var icon := slot_radius() * 1.5
	for k in types.size():
		var p := slot_pos(k)
		draw_circle(p, slot_radius(), Color(INK, 0.1))
		var size := piece_size(types[k])
		size *= minf(icon / size.x, icon / size.y)  # simge kutusuna sığdır
		_draw_piece(types[k], Rect2(p - size / 2.0, size))

	if not held.is_empty():
		_draw_piece(held["type"], piece_rect(held), 0.85)

	Doodles.home_button(self)


## Görselli parça dokusuyla, görselsiz parça Doodles çizimiyle `rect`e çizilir.
func _draw_piece(type: String, rect: Rect2, alpha := 1.0) -> void:
	if not DRAWN.has(type):
		draw_texture_rect(Doodles.tex(type), rect, false, Color(1, 1, 1, alpha))
		return
	var base: Vector2 = DRAWN[type]
	var k := rect.size.x / base.x
	draw_set_transform(Vector2(rect.get_center().x, rect.end.y), 0.0, Vector2(k, k))
	match type:
		"treehouse":
			Doodles.treehouse(self, base.x)
		"secret_passage":
			Doodles.bookcase(self, Rect2(-base.x / 2.0, -base.y, base.x, base.y), 0.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
