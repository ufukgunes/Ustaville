extends SceneTree
## Başsız test. Çalıştırma:
##   godot --headless --path game -s res://tests/smoke.gd
## Test sırasında user:// altındaki gerçek kayıt yedeklenir, sonunda geri konur.

const SAVE_FILES: Array[String] = ["save.json", "save.bak"]
const HOUSE := "house_001_teyze"

var failures := 0
var house_data: Node
var save: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	house_data = root.get_node("HouseData")
	save = root.get_node("Save")
	var kept := _stash_saves()

	_test_house_data()
	_test_save()
	_test_helper()
	_test_plan_logic()
	_test_plan_scene()
	_test_scenes_load()

	_restore_saves(kept)
	print("SONUÇ: %s" % ("TAMAM" if failures == 0 else "%d HATA" % failures))
	quit(1 if failures > 0 else 0)


func _test_house_data() -> void:
	check(house_data.errors.is_empty(), "ev verisi hatasız: %s" % str(house_data.errors))
	check(house_data.ids() == [HOUSE], "ilk ev yüklendi")
	check(house_data.current_id == HOUSE, "varsayılan ev seçili")
	check(house_data.variant_for(HOUSE, "8-10").get("show_numbers") == true, "yaş varyantı")
	check(not house_data.validate({"id": "x"}).is_empty(), "eksik alanlı ev reddedilir")
	var broken: Dictionary = house_data.get_house(HOUSE).duplicate(true)
	broken["electric"]["bulbs"] = [[9.0, 9.0]]
	check(not house_data.validate(broken).is_empty(), "alan dışı lamba reddedilir")


func _test_save() -> void:
	var dir := DirAccess.open("user://")
	save.load_game()
	check(save.data["houses"].is_empty(), "boş kayıtla başlar")
	save.mark_puzzle_solved(HOUSE, "plan")
	save.mark_moved_in(HOUSE, ["slide"])
	check(dir.file_exists("save.json") and dir.file_exists("save.bak"), "kayıt ve yedek yazıldı")
	check(not dir.file_exists("save.json.tmp"), "geçici dosya kalmadı")
	save.data = {}
	save.load_game()
	check(save.is_puzzle_solved(HOUSE, "plan"), "ilerleme geri yüklendi")
	check(save.is_unlocked("slide"), "ödül geri yüklendi")
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	f.store_string("{ bozuk")
	f.close()
	print("(sıradaki JSON hatası beklenir: bozuk kayıt testi)")
	save.load_game()
	check(save.is_puzzle_solved(HOUSE, "plan"), "bozuk kayıtta yedekten kurtarır")
	check(not save.is_unlocked("slide"), "yedek bir önceki kayıttır")
	for file_name in SAVE_FILES:
		dir.remove(file_name)
	save.load_game()


func _test_helper() -> void:
	var helper := HelperApprentice.new()
	root.add_child(helper)
	var offers := [0]
	helper.help_offered.connect(func() -> void: offers[0] += 1)
	helper.note_fail()
	helper.note_fail()
	check(offers[0] == 0, "2 hatada çırak gelmez")
	helper.note_fail()
	check(offers[0] == 1, "3. hatada çırak gelir")
	helper.dismiss()
	helper._process(59.0)
	check(offers[0] == 1, "59 sn hareketsizlikte gelmez")
	helper._process(1.5)
	check(offers[0] == 2, "60 sn hareketsizlikte gelir")
	helper._process(100.0)
	check(offers[0] == 2, "teklif tekrarlanmaz")
	helper.free()


func _test_plan_logic() -> void:
	var plot := Vector2i(8, 6)
	check(PlanLogic.overflow_cells(Rect2i(6, 0, 3, 2), plot) == 2, "plan: taşan kareler sayılır")
	check(PlanLogic.overflow_cells(Rect2i(-2, -1, 1, 1), plot) == 1, "plan: tamamen dışarıdaki oda")
	check(PlanLogic.resize(Vector2i(2, 2), Vector2i(5, 4), Vector2i(1, 1)) == Rect2i(2, 2, 3, 2), "plan: sağ alt köşeden büyütme")
	check(PlanLogic.resize(Vector2i(5, 4), Vector2i(2, 3), Vector2i(-1, -1)) == Rect2i(2, 3, 3, 1), "plan: sol üst köşeden büyütme")
	check(PlanLogic.resize(Vector2i(2, 2), Vector2i(0, 0), Vector2i(1, 1)) == Rect2i(2, 2, 1, 1), "plan: oda 1x1'den küçülmez")
	var mins: Array[int] = [6, 4, 3]
	var start := PlanLogic.start_layout(3, plot)
	check(not PlanLogic.is_solved(start, mins, plot), "plan: başlangıç çözülmüş değil")
	check(not PlanLogic.overlaps_any(0, start) and not PlanLogic.overlaps_any(2, start), "plan: başlangıçta çakışma yok")
	var auto := PlanLogic.auto_layout(mins, plot)
	check(PlanLogic.is_solved(auto, mins, plot), "plan: çırağın yerleşimi geçerli")
	var big: Array[int] = [30, 30]
	check(PlanLogic.auto_layout(big, plot).is_empty(), "plan: sığmayan istek boş döner")
	var overlap: Array[Rect2i] = [Rect2i(0, 0, 3, 2), Rect2i(2, 0, 2, 2), Rect2i(5, 0, 2, 2)]
	check(not PlanLogic.is_solved(overlap, mins, plot), "plan: çakışan odalar çözüm değil")


## Sahneyi dokunuşlarla oynatır: çakışma, taşma, çözüm, çırak, inşaat, kayıt.
func _test_plan_scene() -> void:
	var plan: Node2D = load("res://scenes/puzzles/plan.tscn").instantiate()
	root.add_child(plan)
	check(plan.rects.size() == 3 and not plan.solved, "plan sahnesi: 3 oda, çözülmemiş")
	check(not plan.show_numbers, "plan sahnesi: 6-7 yaşta sayı yok")

	_stretch(plan, 0, Vector2i(4, 3))  # yatak odası 3x2
	check(plan.rects[0] == Rect2i(1, 1, 3, 2), "plan sahnesi: köşeden büyütme")
	var before: Rect2i = plan.rects[1]
	_move(plan, 1, Vector2i(2, 1))  # mutfağı yatak odasının üstüne bırak
	check(plan.rects[1] == before and plan.helper.fails == 1, "plan sahnesi: çakışan oda geri döner")
	_move(plan, 2, Vector2i(8, 1))  # banyoyu bahçeye taşır
	check(plan.overflowing and plan.cat_angry > 0.0 and plan.helper.fails == 2, "plan sahnesi: taşınca kedi kızar")
	_move(plan, 2, Vector2i(7, 1))
	_stretch(plan, 1, Vector2i(6, 3))  # mutfak 2x2
	check(not plan.solved, "plan sahnesi: banyo küçükken çözülmez")
	_stretch(plan, 2, Vector2i(8, 4))  # banyo 1x3
	check(plan.solved and not plan.overflowing, "plan sahnesi: istek tutunca çözülür")

	# Çırak: bozup üçüncü hatayı yap, yardımı kabul et.
	_stretch(plan, 2, Vector2i(8, 2))
	_move(plan, 2, Vector2i(9, 1))
	check(plan.help_visible, "plan sahnesi: 3. hatada çırak teklif eder")
	plan._press(plan.help_pos())
	check(plan.mode == plan.Mode.BUSY, "plan sahnesi: çırak çalışırken dokunma kapalı")
	for i in 3:
		plan._apprentice_place(i, PlanLogic.auto_layout(plan.mins, plan.plot)[i])
	plan.mode = plan.Mode.IDLE
	check(plan.solved and plan.sloppy, "plan sahnesi: çırak çözer, mobilyalar yamuk")

	plan._press(plan.door_pos())
	check(plan.mode == plan.Mode.BUILDING, "plan sahnesi: kapıya dokununca ev yükselir")
	plan._process(2.0)
	check(save.is_puzzle_solved(HOUSE, "plan"), "plan sahnesi: çözüm kaydedildi")
	var layout: Variant = save.get_house_value(HOUSE, "plan_layout")
	check(typeof(layout) == TYPE_ARRAY and layout.size() == 3, "plan sahnesi: yerleşim kaydedildi")
	plan.free()


func _test_scenes_load() -> void:
	for path: String in ["town", "request_card", "puzzles/plan", "puzzles/electric", "puzzles/quake",
			"house_play", "free_build", "parent_gate", "parent_panel"]:
		var scene: PackedScene = load("res://scenes/%s.tscn" % path)
		check(scene != null and scene.can_instantiate(), "sahne: %s" % path)


## Odanın sağ alt köşesini verilen kare köşesine çeker.
func _stretch(plan: Node2D, i: int, corner: Vector2i) -> void:
	plan._press(plan.room_px(plan.rects[i]).end)
	plan._drag(plan.plot_origin() + Vector2(corner) * plan.CELL)
	plan._release()


## Odayı ortasından tutup sol üst karesi `cell` olacak şekilde taşır.
func _move(plan: Node2D, i: int, cell: Vector2i) -> void:
	var r: Rect2i = plan.rects[i]
	var px: Rect2 = plan.room_px(r)
	plan._press(px.get_center())
	plan._drag(px.get_center() + Vector2(cell - r.position) * plan.CELL)
	plan._release()


func _stash_saves() -> Dictionary:
	var kept := {}
	var dir := DirAccess.open("user://")
	for file_name in SAVE_FILES:
		if dir.file_exists(file_name):
			kept[file_name] = FileAccess.get_file_as_bytes("user://" + file_name)
			dir.remove(file_name)
	return kept


func _restore_saves(kept: Dictionary) -> void:
	var dir := DirAccess.open("user://")
	for file_name in SAVE_FILES:
		dir.remove(file_name)
		if kept.has(file_name):
			var f := FileAccess.open("user://" + file_name, FileAccess.WRITE)
			f.store_buffer(kept[file_name])
			f.close()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s  %s" % ["ok  " if ok else "HATA", label])
