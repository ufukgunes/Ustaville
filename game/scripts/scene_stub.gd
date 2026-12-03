extends Node2D
## Geçici sahne taslağı. Sahnenin adını gösterir, dokununca akıştaki bir
## sonraki sahneye geçer. Gerçek sahne yazıldıkça bu betik o sahneden
## kaldırılır; ekrandaki yazı yalnızca geliştirici içindir.

@export var title := ""
@export_file("*.tscn") var next_scene := ""


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var center := get_viewport_rect().size / 2.0
	draw_circle(center, 60.0, Color("F4C95D"))
	draw_string(font, center + Vector2(-400, 140), title, HORIZONTAL_ALIGNMENT_CENTER, 800, 48, Color("3D2E2A"))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and next_scene != "":
		Sfx.play("tap")
		get_tree().change_scene_to_file(next_scene)
