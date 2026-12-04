extends Control
## Ebeveyn paneli. Yetişkinler içindir, yazı içerir.
##   - Her evde hangi bulmacaların çözüldüğü
##   - Yaş grubu: 6-7 (sayısız) / 8-10 (sayılı)
##   - Deprem Masası'nı gizle (CLAUDE.md §8.4)
##   - Fon müziğini aç / kapat
##   - İlerlemeyi sıfırla (iki kez basınca; test oturumları arasında işe yarar)

const CREAM := Color("FFF6E9")
const INK := Color("3D2E2A")
const OLIVE := Color("8DB36B")
const SIMIT := Color("C98A4B")
const AGE_GROUPS: Array[String] = ["6-7", "8-10"]
const PUZZLE_NAMES := {"plan": "Plan", "electric": "Elektrik", "quake": "Deprem Masası"}

var progress_label: Label
var age_button: Button
var quake_button: Button
var music_button: Button
var reset_button: Button
var reset_armed := false
var going_to := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 28)
	add_child(box)

	box.add_child(_label("Ebeveyn Paneli", 68))
	progress_label = _label("", 38)
	box.add_child(progress_label)
	age_button = _button("", cycle_age)
	box.add_child(age_button)
	quake_button = _button("", toggle_quake)
	box.add_child(quake_button)
	music_button = _button("", toggle_music)
	box.add_child(music_button)
	reset_button = _button("", reset_progress)
	box.add_child(reset_button)
	box.add_child(_button("Mahalleye dön", go_town))
	refresh()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), CREAM)


func refresh() -> void:
	progress_label.text = "\n".join(progress_lines())
	age_button.text = "Yaş grubu: %s" % Save.data["age_group"]
	quake_button.text = "Deprem Masası: %s" % ("gizli" if Save.data["settings"].get("hide_quake", false) else "açık")
	music_button.text = "Müzik: %s" % ("kapalı" if Save.data["settings"].get("mute_bgm", false) else "açık")
	reset_button.text = "Emin misiniz? Sıfırlamak için tekrar basın" if reset_armed else "İlerlemeyi sıfırla"


## Her ev için bir satır: çözülen bulmacalar ve komşunun taşınıp taşınmadığı.
func progress_lines() -> Array[String]:
	var lines: Array[String] = []
	for id: String in HouseData.ids():
		var parts: Array[String] = []
		for puzzle in Flow.PUZZLE_ORDER:
			parts.append("%s %s" % [PUZZLE_NAMES[puzzle], "✓" if Save.is_puzzle_solved(id, puzzle) else "–"])
		parts.append("Taşındı %s" % ("✓" if Save.get_house_value(id, "moved_in", false) == true else "–"))
		lines.append("%s:  %s" % [HouseData.get_house(id).get("name", id), "   ".join(parts)])
	return lines


func cycle_age() -> void:
	var next := (AGE_GROUPS.find(Save.data["age_group"]) + 1) % AGE_GROUPS.size()
	Save.data["age_group"] = AGE_GROUPS[next]
	Save.save_game()
	_disarm_and_refresh()


func toggle_quake() -> void:
	Save.data["settings"]["hide_quake"] = not Save.data["settings"].get("hide_quake", false)
	Save.save_game()
	_disarm_and_refresh()


func toggle_music() -> void:
	Sfx.set_bgm_muted(not Save.data["settings"].get("mute_bgm", false))
	Save.save_game()
	_disarm_and_refresh()


func reset_progress() -> void:
	if not reset_armed:
		reset_armed = true
		refresh()
		return
	Save.reset_progress()
	_disarm_and_refresh()


func go_town() -> void:
	if going_to == "":
		going_to = Flow.TOWN
		get_tree().change_scene_to_file(going_to)


## Android geri tuşu da mahalleye döner.
func go_home() -> void:
	go_town()


func _disarm_and_refresh() -> void:
	reset_armed = false
	refresh()


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", INK)
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(900.0, 100.0)
	button.add_theme_font_size_override("font_size", 40)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_color_override("font_pressed_color", INK)

	var normal_box := StyleBoxFlat.new()
	normal_box.bg_color = Color("FFFBF2")
	normal_box.border_color = INK
	normal_box.set_border_width_all(5)
	normal_box.set_corner_radius_all(24)
	normal_box.content_margin_top = 10
	normal_box.content_margin_bottom = 10

	var pressed_box := normal_box.duplicate() as StyleBoxFlat
	pressed_box.bg_color = SIMIT.lightened(0.65)

	button.add_theme_stylebox_override("normal", normal_box)
	button.add_theme_stylebox_override("hover", normal_box)
	button.add_theme_stylebox_override("pressed", pressed_box)

	button.pressed.connect(action)
	return button
