extends Control
## Yetişkin kapısı (Mahallo'daki ile aynı mantık): 3 parmakla 2 saniye basılı tut.
## Açılınca ebeveyn paneline geçer. Sol üstteki düğme mahalleye döner.
## Masaüstü hata ayıklama derlemesinde: sağ fare tuşunu basılı tut.

const HOLD_SECONDS := 2.0
const FINGERS := 3
const PANEL := "res://scenes/parent_panel.tscn"

const CREAM := Color("FFF6E9")
const OLIVE := Color("8DB36B")
const INK := Color("3D2E2A")
const BRICK := Color("B5553C")

var touches: Dictionary = {}
var held := 0.0
var going_to := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			touches[event.index] = true
			if touches.size() == 1 and Doodles.home_hit(event.position):
				go_home()
			queue_redraw()
		else:
			touches.erase(event.index)
			queue_redraw()


func _process(delta: float) -> void:
	if going_to != "":
		return
	var holding := touches.size() >= FINGERS
	if OS.is_debug_build() and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		holding = true
	var was_holding := held > 0.0
	held = held + delta if holding else 0.0
	if holding or was_holding:
		queue_redraw()
	if held >= HOLD_SECONDS:
		Sfx.play("ding")
		_go(PANEL)


func _go(path: String) -> void:
	if going_to == "":
		going_to = path
		get_tree().change_scene_to_file(path)


## Mahalleye döner (ev düğmesi ya da Android geri tuşu).
func go_home() -> void:
	_go(Flow.TOWN)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), CREAM)
	var c := size / 2.0
	for x: float in [-130.0, 0.0, 130.0]:
		draw_circle(c + Vector2(x, 0.0), 48.0, Color(INK, 0.25))
	draw_arc(c, 260.0, -PI / 2.0, -PI / 2.0 + TAU * held / HOLD_SECONDS, 64, OLIVE, 18.0, true)
	Doodles.home_button(self)
