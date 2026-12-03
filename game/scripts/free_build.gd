extends Node2D
## Serbest mod (CLAUDE.md §7): hedef yok, sınır yok. Çocuk alttaki tepsiden
## parça sürükleyip çimene dizer; parçalar görünmez bir ızgaraya oturur.
##
##   Tepsiden sürükle = yeni parça (sınırsız)
##   Parçayı sürükle = taşı · tepsiye geri bırak = sil
##   Sol üstteki ev düğmesi mahalleye döner. Kurulan şey kaydedilir.
##
## Bulmacalarla açılan ödül parçaları (disko topu, kaydırak) tepsiye eklenir.

const GROUND := 820.0
const SNAP := Vector2(80.0, 160.0)
const TRAY_TOP := 880.0
const TRAY_Y := 980.0
const SLOT := 190.0
const SLOT_RADIUS := 85.0
const HOME_RADIUS := 62.0
## Parça -> ekrandaki genişliği. Yükseklik görselin oranından gelir.
const WIDTHS := {
	"wall_brick": 160.0, "wall_window": 160.0, "door": 104.0, "door_wide": 160.0,
	"roof_light": 340.0, "roof_heavy": 340.0, "ramp": 320.0, "floor_tile": 320.0,
	"disco_ball": 150.0, "slide": 400.0,
}
const BASE_TYPES: Array[String] = ["wall_brick", "wall_window", "door", "door_wide",
		"roof_light", "roof_heavy", "ramp", "floor_tile"]
const REWARD_TYPES: Array[String] = ["disco_ball", "slide"]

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
		if Save.is_unlocked(type):
			types.append(type)
	for saved: Dictionary in Save.data.get("free_build", []):
		if WIDTHS.has(saved.get("type")):
			pieces.append({"type": saved["type"], "pos": Vector2(saved["x"], saved["y"])})


func _process(_delta: float) -> void:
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
	if pos.distance_to(home_pos()) <= HOME_RADIUS:
		going_to = Flow.TOWN
		Sfx.play("tap")
		get_tree().change_scene_to_file(going_to)
		return
	for k in types.size():
		if pos.distance_to(slot_pos(k)) <= SLOT_RADIUS:
			held = {"type": types[k], "pos": pos + Vector2(0, piece_size(types[k]).y / 2.0)}
			grab = held["pos"] - pos
			Sfx.play("tap")
			return
	for i in range(pieces.size() - 1, -1, -1):
		if piece_rect(pieces[i]).has_point(pos):
			held = pieces[i]
			pieces.remove_at(i)
			grab = held["pos"] - pos
			Sfx.play("tap")
			return


func _drag(pos: Vector2) -> void:
	drag_pos = pos
	if not held.is_empty():
		held["pos"] = pos + grab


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
	var texture := Doodles.tex(type)
	var width: float = WIDTHS[type]
	return Vector2(width, width * texture.get_height() / texture.get_width())


func piece_rect(piece: Dictionary) -> Rect2:
	var size := piece_size(piece["type"])
	return Rect2(piece["pos"] - Vector2(size.x / 2.0, size.y), size)


func slot_pos(k: int) -> Vector2:
	return Vector2(get_viewport_rect().size.x / 2.0 + (k - (types.size() - 1) / 2.0) * SLOT, TRAY_Y)


func home_pos() -> Vector2:
	return Vector2(100.0, 100.0)


# --- Çizim ---

func _draw() -> void:
	var vp := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp), SKY.lightened(0.35))
	draw_rect(Rect2(0, GROUND, vp.x, vp.y - GROUND), OLIVE)
	for piece in pieces:
		draw_texture_rect(Doodles.tex(piece["type"]), piece_rect(piece), false)

	draw_rect(Rect2(0, TRAY_TOP, vp.x, vp.y - TRAY_TOP), CREAM)
	draw_line(Vector2(0, TRAY_TOP), Vector2(vp.x, TRAY_TOP), INK, 6.0)
	for k in types.size():
		var p := slot_pos(k)
		draw_circle(p, SLOT_RADIUS, Color(INK, 0.1))
		var size := piece_size(types[k])
		size *= minf(130.0 / size.x, 130.0 / size.y)  # simge kutusuna sığdır
		draw_texture_rect(Doodles.tex(types[k]), Rect2(p - size / 2.0, size), false)

	if not held.is_empty():
		draw_texture_rect(Doodles.tex(held["type"]), piece_rect(held), false, Color(1, 1, 1, 0.85))

	var hp := home_pos()
	Doodles.button(self, hp, HOME_RADIUS, CREAM)
	draw_rect(Rect2(hp + Vector2(-22, -4), Vector2(44, 30)), BRICK)
	draw_set_transform(hp + Vector2(0, -4), 0.0, Vector2.ONE)
	Doodles.roof(self, false, 70.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
