extends SceneTree
## Başsız test. Çalıştırma:
##   godot --headless --path game -s res://tests/smoke.gd
## Test sırasında user:// altındaki gerçek kayıt yedeklenir, sonunda geri konur.

const SAVE_FILES: Array[String] = ["save.json", "save.bak"]
const HOUSE := "house_001_teyze"
const HOUSE2 := "house_002_aile"
const HOUSE3 := "house_003_mucit"

var failures := 0
var script_errors := ScriptErrors.new()
var house_data: Node
var save: Node


## Çalışma sırasında çıkan betik hataları (geçersiz çağrı, ayrıştırma hatası).
## Bir betik hatası test fonksiyonunu yarıda keser; arkasındaki check'ler hiç
## çalışmaz ve HATA da yazmaz. Bu yüzden her betik hatası ayrıca bir hata sayılır.
class ScriptErrors extends Logger:
	var lines: Array[String] = []
	var _mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT:
			return  # beklenen motor hataları (bozuk kayıt testi gibi) sayılmaz
		_mutex.lock()
		lines.append("%s (%s:%d %s)" % [rationale if rationale != "" else code, file, line, function])
		_mutex.unlock()


func _initialize() -> void:
	OS.add_logger(script_errors)
	_run.call_deferred()


func _run() -> void:
	house_data = root.get_node("HouseData")
	save = root.get_node("Save")
	var kept := _stash_saves()
	# Başsız çalışmada pencere 64x64 (kare) açılır; testler tasarım oranında (16:9) koşar.
	root.size = Vector2i(1280, 720)

	_test_house_data()
	_test_save()
	_test_helper()
	_test_plan_logic()
	_test_plan_scene()
	_test_plan_labels()
	_test_electric_logic()
	_test_electric_scene()
	_test_quake_logic()
	_test_quake_scene()
	_test_house_play()
	_test_town_and_request()
	_test_parent()
	_test_free_build()
	_test_family_house()
	_test_new_rewards()
	_test_going_home()
	_test_drafts()
	_test_screen_shapes()
	_test_scenes_load()

	_restore_saves(kept)
	Doodles.clear_cache()
	await _silence()
	OS.remove_logger(script_errors)
	for line in script_errors.lines:
		print("HATA  betik hatası: ", line)
	failures += script_errors.lines.size()
	print("SONUÇ: %s" % ("TAMAM" if failures == 0 else "%d HATA" % failures))
	quit(1 if failures > 0 else 0)


## Testlerden kalan sahneyi kapatır, çalan sesleri durdurur ve ses sunucusu
## bıraksın diye kısa bir süre bekler. Ses kendi iş parçacığında karışır ve
## başsız modda kareler anında geçer; hemen çıkılırsa AudioStreamPlayback
## çıkışta sızıntı uyarısı verir.
func _silence() -> void:
	if current_scene != null:
		current_scene.free()
	for player: AudioStreamPlayer in root.get_node("Sfx").get_children():
		player.stop()
		player.stream = null
	await create_timer(0.2).timeout


func _test_house_data() -> void:
	check(house_data.errors.is_empty(), "ev verisi hatasız: %s" % str(house_data.errors))
	check(house_data.ids() == [HOUSE, HOUSE2, HOUSE3], "evler dosya adı sırasıyla yüklendi")
	check(house_data.current_id == HOUSE, "varsayılan ev seçili")
	check(house_data.variant_for(HOUSE, "8-10").get("show_numbers") == true, "yaş varyantı")
	check(house_data.shape(HOUSE) == Vector2i(3, 1) and house_data.shape(HOUSE2) == Vector2i(3, 2), "ev biçimi: bir kattaki oda ve kat sayısı")
	check(house_data.residents(HOUSE) == ["komsu_teyze"] and house_data.residents(HOUSE2).size() == 3, "ev sakinleri: verilmezse komşunun kendisi")
	check(not house_data.validate({"id": "x"}).is_empty(), "eksik alanlı ev reddedilir")
	var broken: Dictionary = house_data.get_house(HOUSE).duplicate(true)
	broken["electric"]["bulbs"] = [[9.0, 9.0]]
	check(not house_data.validate(broken).is_empty(), "alan dışı lamba reddedilir")

	# Oynanamayan ev de reddedilir: çırak üç bulmacayı da çözebilmeli.
	var family: Dictionary = house_data.get_house(HOUSE2)
	check(house_data.validate(family).is_empty(), "aile evi geçerli")
	broken = family.duplicate(true)
	broken["electric"]["bulbs"].append([2.0, 1.0])  # halkanın ortasında kalan lamba
	check(_rejected(broken, "electric"), "çırağın kuramadığı devre reddedilir")
	broken = family.duplicate(true)
	broken["quake"]["brace_budget"] = 3.0
	check(_rejected(broken, "quake"), "hiçbir çatıyla ayakta kalamayan ev reddedilir")
	broken = family.duplicate(true)
	broken["plan"]["rooms"].pop_back()
	check(_rejected(broken, "plan"), "katlara bölünmeyen oda sayısı reddedilir")
	broken = family.duplicate(true)
	broken["plan"]["grid"] = [9.0, 6.0]
	check(_rejected(broken, "plan.grid"), "ekrana sığmayan arsa reddedilir")
	broken = family.duplicate(true)
	broken["plan"]["rooms"][0]["min_cells"] = 40.0
	check(_rejected(broken, "plan"), "arsaya sığmayan odalar reddedilir")
	broken = family.duplicate(true)
	broken["residents"] = ["yok_boyle_biri"]
	check(_rejected(broken, "görsel"), "görseli olmayan ev sakini reddedilir")


## Ev reddedildi mi ve sorunlardan biri `about` ile mi başlıyor?
func _rejected(house: Dictionary, about: String) -> bool:
	for problem in house_data.validate(house):
		if problem.begins_with(about):
			return true
	return false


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


## 8-10 yaş: sayı etiketi her oda boyutunda odanın içinde kalır (en büyük
## sayılarla: 8x6 arsada 8 x 6 = 48, istek ≥ 48).
func _test_plan_labels() -> void:
	var plan: Node2D = load("res://scenes/puzzles/plan.tscn").instantiate()
	root.add_child(plan)
	var font := ThemeDB.fallback_font
	var fits := true
	for w in range(1, 9):
		for h in range(1, 7):
			plan.rects[0] = Rect2i(0, 0, w, h)
			plan.mins[0] = 48
			var room: Rect2 = plan.room_px(plan.rects[0]).grow(-plan.LABEL_INSET)
			var fit: Dictionary = plan.label_lines(0, room.size.x - plan.LABEL_PAD * 2.0, room.size.y)
			var size: int = fit["size"]
			var width := 0.0
			for line: String in fit["lines"]:
				width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
			var box := Vector2(width + plan.LABEL_PAD * 2.0, font.get_height(size) * fit["lines"].size() + plan.LABEL_PAD)
			# 1 kare genişlikte en küçük yazı boyutu bile tam sığmayabilir; birkaç piksel tolerans.
			if box.x > room.size.x + 24.0 or box.y > room.size.y + 4.0:
				fits = false
				print("  etiket taşar: %dx%d oda, kutu %s, alan %s" % [w, h, box, room.size])
	check(fits, "plan sayıları: etiket her oda boyutunda odanın içinde")
	plan.free()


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


func _test_electric_logic() -> void:
	var L := ElectricLogic
	var grid := Vector2i(6, 4)
	var battery := Vector2i(0, 1)
	var bulbs: Array[Vector2i] = [Vector2i(5, 0), Vector2i(5, 3)]
	var avail := {"wire_straight": 12, "wire_corner": 4, "switch": 1}
	check(L.opposite(L.UP) == L.DOWN and L.opposite(L.LEFT) == L.RIGHT, "elektrik: karşı yönler")

	# Tek kablo lambayı yakmaz: halka yok.
	var line := {Vector2i(0, 0): {"type": "battery"}, Vector2i(2, 0): {"type": "bulb"},
			Vector2i(1, 0): {"type": "wire_straight", "rot": 0}}
	check(L.live_cells(line, Vector2i(0, 0)).is_empty(), "elektrik: tek kablo lambayı yakmaz")

	var solution := L.auto_solution(battery, bulbs, avail)
	check(solution.size() == 13, "elektrik: çırağın halkası 13 parça")
	var board := {battery: {"type": "battery"}, bulbs[0]: {"type": "bulb"}, bulbs[1]: {"type": "bulb"}}
	for step in solution:
		board[step["cell"]] = step["piece"].duplicate()
	var live := L.live_cells(board, battery)
	check(live.has(bulbs[0]) and live.has(bulbs[1]) and live.size() == 16, "elektrik: kapalı halkada iki lamba yanar")
	check(L.dangling(board).is_empty(), "elektrik: kapalı halkada boşta uç yok")

	var gap: Dictionary = board[Vector2i(2, 0)]
	board.erase(Vector2i(2, 0))
	check(L.live_cells(board, battery).is_empty(), "elektrik: bir parça eksikse lamba yanmaz")
	check(L.dangling(board).size() == 2, "elektrik: boşluğun iki ucu kıvılcım yeri")
	check(L.best_rot(board, Vector2i(2, 0), "wire_straight", grid) == 0, "elektrik: parça boşluğa kendiliğinden döner")
	board[Vector2i(2, 0)] = {"type": "switch", "rot": 0, "closed": false}
	check(L.live_cells(board, battery).is_empty(), "elektrik: açık anahtar devreyi keser")
	board[Vector2i(2, 0)]["closed"] = true
	check(L.live_cells(board, battery).has(bulbs[1]), "elektrik: kapalı anahtar iletir")
	board[Vector2i(2, 0)] = gap

	board[Vector2i(4, 0)]["rot"] = 1  # yatay kablo dikeye döndü
	check(not L.live_cells(board, battery).has(bulbs[0]), "elektrik: yanlış dönmüş kablo halkayı bozar")

	var few := {"wire_straight": 6, "wire_corner": 4, "switch": 1}
	check(L.auto_solution(battery, bulbs, few).is_empty(), "elektrik: parça yetmezse çırak çözüm vermez")
	var empty := {battery: {"type": "battery"}}
	check(L.best_rot(empty, Vector2i(0, 0), "wire_corner", grid) == 1, "elektrik: köşe duvara değil içeri döner")
	check(L.best_rot(empty, Vector2i(0, 2), "wire_straight", grid) == 1, "elektrik: pilin altındaki kablo dikey döner")

	# Boşta kalmış komşu kablo, yanına konan yeni parçaya doğru döner.
	var loose := {Vector2i(4, 2): {"type": "bulb"}, Vector2i(2, 3): {"type": "bulb"},
			Vector2i(4, 3): {"type": "wire_corner", "rot": 0},  # yukarı + sağ: sağ ucu boşta
			Vector2i(3, 3): {"type": "wire_straight", "rot": 0}}
	check(L.connected_ends(loose, Vector2i(4, 3)) == 1, "elektrik: köşenin bir ucu boşta")
	check(L.settle_neighbors(loose, Vector2i(3, 3), grid) == [Vector2i(4, 3)] and loose[Vector2i(4, 3)]["rot"] == 3,
			"elektrik: boşta kalan köşe yeni kabloya döner")
	check(L.settle_neighbors(loose, Vector2i(3, 3), grid).is_empty(), "elektrik: iki ucu bağlı kablo yerinden oynamaz")


## Sahneyi dokunuşlarla oynatır: yerleştirme, dürtme, döndürme, anahtar, parti, kayıt.
func _test_electric_scene() -> void:
	var el: Node2D = load("res://scenes/puzzles/electric.tscn").instantiate()
	root.add_child(el)
	var solution: Array[Dictionary] = ElectricLogic.auto_solution(el.battery, el.bulbs, el.available)
	check(el.counts["wire_straight"] == 12 and not el.all_lit, "elektrik sahnesi: tepsi dolu, lambalar sönük")

	for i in solution.size() - 1:
		_place(el, solution[i]["piece"]["type"], solution[i]["cell"])
	check(not el.all_lit and el.counts["wire_straight"] == 2, "elektrik sahnesi: son parça eksikken yanmaz")
	el._press(el.cell_center(el.battery))
	check(el.sparks.size() == 1 and el.cat_puff > 0.0 and el.helper.fails == 1, "elektrik sahnesi: açık devrede kıvılcım ve kedi")
	var last: Dictionary = solution[-1]
	_place(el, last["piece"]["type"], last["cell"])
	check(el.all_lit and el.won, "elektrik sahnesi: halka kapanınca lambalar yanar")
	var right := true
	for step in solution:
		if el.board[step["cell"]]["rot"] % 2 != step["piece"]["rot"] % 2 and step["piece"]["type"] == "wire_straight":
			right = false
		if step["piece"]["type"] == "wire_corner" and el.board[step["cell"]]["rot"] != step["piece"]["rot"]:
			right = false
	check(right, "elektrik sahnesi: parçalar kendiliğinden doğru döndü")

	var cell := Vector2i(2, 0)
	_tap(el, cell)
	check(not el.all_lit, "elektrik sahnesi: kabloya dokununca döner, devre kopar")
	_tap(el, cell)
	check(el.all_lit, "elektrik sahnesi: tekrar dokununca düzelir")

	# Kabloyu tepsiye at, yerine anahtar koy, aç/kapat.
	el._press(el.cell_center(cell))
	el._drag(Vector2(40, 40))
	el._release()
	check(not el.board.has(cell) and el.counts["wire_straight"] == 2, "elektrik sahnesi: dışarı atılan parça tepsiye döner")
	_place(el, "switch", cell)
	check(el.all_lit and el.counts["switch"] == 0, "elektrik sahnesi: anahtar kapalı başlar")
	_tap(el, cell)
	check(not el.all_lit and el.won, "elektrik sahnesi: anahtar ışıkları söndürür")
	_tap(el, cell)
	check(el.all_lit, "elektrik sahnesi: anahtar ışıkları yakar")
	_place(el, "wire_straight", Vector2i(5, 0))
	check(el.counts["wire_straight"] == 2, "elektrik sahnesi: dolu kareye parça konmaz")

	el._process(2.0)
	el._press(el.ball_pos())
	check(save.is_puzzle_solved(HOUSE, "electric"), "elektrik sahnesi: disko topuna dokununca kaydedilir")
	check(save.get_house_value(HOUSE, "electric_layout", []).size() == 13, "elektrik sahnesi: devre kaydedildi")
	el.free()

	# Çırak: üç kez boşa dürt, yardımı kabul et.
	el = load("res://scenes/puzzles/electric.tscn").instantiate()
	root.add_child(el)
	_place(el, "wire_corner", Vector2i(3, 2))
	for i in 3:
		el._press(el.cell_center(el.battery))
		el._release()
	check(el.help_visible, "elektrik sahnesi: 3. dürtmede çırak teklif eder")
	el._press(el.help_pos())
	check(el.mode == el.Mode.BUSY and not el.board.has(Vector2i(3, 2)), "elektrik sahnesi: çırak tahtayı toplar")
	for step in solution:
		el._apprentice_place(step)
	check(el.won and el.counts["wire_straight"] == 1, "elektrik sahnesi: çırak devreyi kurar")
	el.free()


func _place(el: Node2D, type: String, cell: Vector2i) -> void:
	el._press(el.tray_pos(el.TRAY_TYPES.find(type)))
	el._drag(el.cell_center(cell))
	el._release()


func _tap(el: Node2D, cell: Vector2i) -> void:
	el._press(el.cell_center(cell))
	el._release()


func _test_quake_logic() -> void:
	var L := QuakeLogic
	var none: Array[bool] = [false, false, false]
	var side: Array[bool] = [true, false, false]
	var center: Array[bool] = [false, true, false]
	var outer: Array[bool] = [true, false, true]
	var all: Array[bool] = [true, true, true]
	check(L.strength(none) == 0 and L.strength(side) == 2 and L.strength(center) == 3
			and L.strength(outer) == 5 and L.strength(all) == 7, "deprem: dayanım = destek + simetri")
	check(L.fail_level(none, false, 3) == 1, "deprem: desteksiz ev ilk sarsıntıda çöker")
	check(L.fail_level(side, false, 3) == 3, "deprem: yandaki tek destek son şiddete dayanmaz")
	check(L.fail_level(center, false, 3) == 0, "deprem: ortadaki tek destek hafif çatıyı taşır")
	check(L.fail_level(center, true, 3) == 2, "deprem: ağır çatı daha erken çökertir")
	check(L.fail_level(outer, true, 3) == 3 and L.fail_level(all, true, 3) == 0, "deprem: ağır çatı üç destek ister")
	check(L.fail_level(side, true, 3) == L.fail_level(side, true, 3), "deprem: aynı yerleşim aynı sonuç")
	check(L.hint(none, false, 3, 3) == {"bay": 1}, "deprem: ipucu en çok işe yarayan bölmeyi gösterir")
	check(L.hint(all, false, 3, 3).is_empty(), "deprem: sağlam eve ipucu yok")
	check(L.hint(outer, true, 3, 2) == {"roof": "light"}, "deprem: destek bitince ipucu hafif çatı")
	check(L.hint(side, false, 3, 1) == {"bay": 1}, "deprem: tek destek yanlış yerdeyse ortayı gösterir")
	var solution := L.auto_solution(3, 3, 3)
	check(solution["braces"] == center and solution["heavy"] == false, "deprem: çırak en az destekle çözer")
	check(L.auto_solution(3, 0, 3).is_empty(), "deprem: desteksiz çözüm yok")

	# İki katlı ev (her katta 3 bölme): zemin kat çatıyla birlikte üst katı da taşır.
	var bare: Array[bool] = [false, false, false, false, false, false]
	var ground_only: Array[bool] = [true, true, true, false, false, false]
	var sturdy: Array[bool] = [true, true, true, false, true, false]
	var weak_ground: Array[bool] = [true, false, true, true, true, true]
	check(L.floor_rows(sturdy, 3) == [[true, true, true], [false, true, false]], "deprem: bölmeler katlara ayrılır")
	check(L.load_on(0, 2, false) == 2 and L.load_on(1, 2, false) == 1 and L.load_on(0, 2, true) == 3, "deprem: zemin kat üst katı da taşır")
	check(L.fail_level(sturdy, false, 3, 3) == 0, "deprem: zemin tam, üstte orta destek iki katı taşır")
	check(L.fail_level(ground_only, false, 3, 3) == 1 and L.weak_floor(ground_only, false, 1, 3) == 1, "deprem: desteksiz üst kat ilk sarsıntıda çöker")
	check(L.fail_level(weak_ground, false, 3, 3) == 3 and L.weak_floor(weak_ground, false, 3, 3) == 0, "deprem: zemin katta eksik destek son şiddette çökertir")
	check(L.best_braces(6, 6, 3, true, 3).is_empty(), "deprem: iki katlı ev ağır çatıyı hiçbir destekle taşıyamaz")
	check(L.hint(bare, true, 3, 5, 3) == {"roof": "light"}, "deprem: taşınamayan ağır çatıda ipucu önce çatıdır")
	check(L.hint(bare, false, 3, 5, 3) == {"bay": 1}, "deprem: boş evde ipucu zemin katın ortası")
	check(L.hint(ground_only, false, 3, 5, 3) == {"bay": 4}, "deprem: zemin tamamsa ipucu üst katın ortası")
	var two_floor := L.auto_solution(6, 5, 3, 3)
	check(two_floor.get("braces") == sturdy and two_floor.get("heavy") == false, "deprem: çırak iki katlı evi dört destekle çözer")
	check(L.auto_solution(6, 3, 3, 3).is_empty(), "deprem: üç destek iki katlı eve yetmez")


## Sahneyi dokunuşlarla oynatır: çökme, ipucu, çırak, damga, taşınma, kayıt.
func _test_quake_scene() -> void:
	# Ebeveyn gizlediyse sahne atlanır ve komşu doğrudan taşınır.
	save.data["settings"]["hide_quake"] = true
	var hidden: Node2D = load("res://scenes/puzzles/quake.tscn").instantiate()
	root.add_child(hidden)
	check(save.get_house_value(HOUSE, "moved_in") == true and not save.is_puzzle_solved(HOUSE, "quake"),
			"deprem sahnesi: gizliyken atlanır, komşu taşınır")
	hidden.free()
	save.data["settings"]["hide_quake"] = false
	save.data["houses"][HOUSE].erase("moved_in")
	save.data["unlocked"].clear()

	var q: Node2D = load("res://scenes/puzzles/quake.tscn").instantiate()
	root.add_child(q)
	check(q.braces.size() == 3 and q.remaining() == 3 and not q.heavy, "deprem sahnesi: 3 bölme, 3 destek, hafif çatı")

	q._press(q.button_pos())
	check(q.mode == q.Mode.SHAKING and q.failing_at == 1, "deprem sahnesi: düğme masayı sallar")
	_advance(q, 1.2)
	check(q.mode == q.Mode.COLLAPSE, "deprem sahnesi: desteksiz ev ilk şiddette çöker")
	var sfx: Node = root.get_node("Sfx")
	check(sfx.bgm_ducked, "müzik: masa sallanırken kısılır")
	_advance(q, 3.0)
	check(q.mode == q.Mode.IDLE and q.hint == {"bay": 1} and q.helper.fails == 1, "deprem sahnesi: ev toplanır, usta ipucu verir")
	check(not sfx.bgm_ducked, "müzik: sallanma bitince eski sesine döner")
	q._press(q.button_pos())
	_advance(q, 0.2)
	var shaking_q := q
	root.remove_child(shaking_q)  # sallanırken sahneden çıkmak (ev düğmesi)
	check(not sfx.bgm_ducked, "müzik: sallanırken sahneden çıkılsa da kısık kalmaz")
	root.add_child(shaking_q)
	_advance(q, 4.0)
	check(q.mode == q.Mode.IDLE, "deprem sahnesi: ikinci çöküş de toplanır")

	q._press(q.tray_pos(0))
	q.drag_pos = q.bay_rect(0).get_center()
	q._release()
	check(q.braces[0] and q.remaining() == 2 and q.hint.is_empty(), "deprem sahnesi: destek bölmeye takılır")
	q._press(q.bay_rect(0).get_center())
	q.drag_pos = q.bay_rect(2).get_center()
	q._release()
	check(not q.braces[0] and q.braces[2] and q.remaining() == 2, "deprem sahnesi: destek başka bölmeye taşınır")
	q._press(q.roof_pos(true))
	check(q.heavy, "deprem sahnesi: ağır çatı seçilir")
	# İkinci çöküş yukarıdaki müzik testindeydi; bu üçüncüsü.
	q._press(q.button_pos())
	_advance(q, 9.0)
	check(q.mode == q.Mode.IDLE and q.helper.fails == 3 and q.help_visible, "deprem sahnesi: 3. çöküşte çırak teklif eder")

	q._press(q.help_pos())
	check(q.braces == [false, true, false] and not q.heavy and q.sloppy, "deprem sahnesi: çırak ortaya destek, hafif çatı")
	q._press(q.button_pos())
	_advance(q, 4.0)
	check(q.mode == q.Mode.SHAKING, "deprem sahnesi: sağlam ev üç şiddet boyunca sallanır")
	_advance(q, 1.0)
	check(q.mode == q.Mode.SAFE, "deprem sahnesi: ayakta kalınca damga vurulur")
	_advance(q, 1.0)
	q._press(q.stamp_pos())
	check(save.is_puzzle_solved(HOUSE, "quake") and save.get_house_value(HOUSE, "moved_in") == true,
			"deprem sahnesi: damgaya dokununca komşu taşınır")
	check(save.is_unlocked("slide") and save.is_unlocked("disco_ball"), "deprem sahnesi: ödüller açıldı")
	q.free()


## Deprem testinden sonra çalışır: komşu taşınmış, ödüller açılmış durumda.
func _test_house_play() -> void:
	var hp: Node2D = load("res://scenes/house_play.tscn").instantiate()
	root.add_child(hp)
	check(hp.rooms == ["bedroom", "kitchen", "bath"] and not hp.heavy, "evde oyun: odalar plan sırasıyla, çatı seçilen çatı")
	check(hp.has_slide and hp.has_ball and hp.has_ramp and hp.things.size() == 8, "evde oyun: ödüller ve eşyalar yerinde")

	hp._press(hp.bulb_pos(0))
	hp._release()
	check(not hp.lights[0] and hp.lights[1], "evde oyun: lamba yalnızca kendi odasını söndürür")
	hp._press(hp.ball_pos())
	hp._release()
	check(hp.party, "evde oyun: disko topu partiyi başlatır")

	var cat: Dictionary = hp.things[6]
	var neighbor: Dictionary = hp.things[7]
	hp._press(hp.thing_rect(cat).get_center())
	hp._release()
	check(cat["kind"] == "cat" and cat["hop"] > 0.0, "evde oyun: kediye dokununca zıplar")
	var grab_at: Vector2 = hp.thing_rect(neighbor).get_center()
	hp._press(grab_at)
	hp._drag(grab_at + Vector2(-200, -300))
	check(hp.mode == hp.Mode.DRAG and neighbor["pos"].y < hp.floor_line() - 200.0, "evde oyun: komşu sürüklenir")
	hp._release()
	_advance(hp, 1.0)
	check(is_equal_approx(neighbor["pos"].y, hp.floor_line()), "evde oyun: bırakılan komşu döşemeye iner")

	hp._press((hp.slide_top() + hp.slide_bottom()) / 2.0)
	hp._release()
	check(hp.slide_t >= 0.0, "evde oyun: kaydırağa dokununca kayma başlar")
	_advance(hp, 0.7)
	check(neighbor["pos"].x > hp.slide_top().x and neighbor["pos"].y < hp.GROUND, "evde oyun: komşu kaydırakta")
	_advance(hp, 2.0)
	check(hp.slide_t < 0.0 and neighbor["pos"].distance_to(hp.slide_bottom()) < 1.0
			and cat["pos"].distance_to(hp.slide_bottom() - Vector2(hp.LAND_GAP, 0)) < 1.0, "evde oyun: komşu iner, kedi arkasına dizilir")
	hp._press(hp.home_pos())
	check(hp.going_to == Flow.TOWN, "evde oyun: ev düğmesi mahalleye döner")
	hp.free()

	# Eve yeniden girince çocuğun bıraktığı düzen durur: komşu kaydırağın dibinde, kedi yanında.
	hp = load("res://scenes/house_play.tscn").instantiate()
	root.add_child(hp)
	check(not hp.lights[0] and hp.lights[1], "evde oyun: ışıkların durumu hatırlanır")
	check(hp.things[7]["pos"].distance_to(hp.slide_bottom()) < 1.0
			and hp.things[6]["pos"].distance_to(hp.slide_bottom() - Vector2(hp.LAND_GAP, 0)) < 1.0, "evde oyun: kaydıktan sonra durdukları yer hatırlanır")
	# Sürüklenip bırakılan da kaydedilir (bırakıldığı yerin altındaki döşeme).
	var from: Vector2 = hp.thing_rect(hp.things[7]).get_center()
	hp._press(from)
	hp._drag(Vector2(hp.room_rect(1).get_center().x, 500.0))
	hp._release()
	hp.free()
	hp = load("res://scenes/house_play.tscn").instantiate()
	root.add_child(hp)
	check(is_equal_approx(hp.things[7]["pos"].x, hp.room_rect(1).get_center().x) and is_equal_approx(hp.things[7]["pos"].y, hp.floor_line()),
			"evde oyun: taşınan komşunun yeri hatırlanır")
	# Eski kayıtlarda yalnızca x vardı; onlar da okunur.
	save.set_house_value(HOUSE, "play_layout", {"things": [0, 0, 0, 0, 0, 0, 0, 900.0], "lights": [true, true, true]})
	hp.free()
	hp = load("res://scenes/house_play.tscn").instantiate()
	root.add_child(hp)
	check(hp.lights[0] and is_equal_approx(hp.things[7]["pos"].x, hp.center_x() + 900.0)
			and is_equal_approx(hp.things[7]["pos"].y, hp.GROUND), "evde oyun: eski biçimli düzen kaydı okunur")
	hp.free()


func _test_town_and_request() -> void:
	check(Flow.next_step({}, false) == Flow.PUZZLE_SCENES["plan"], "akış: yeni evde ilk adım Plan")
	check(Flow.next_step({"plan": true}, false) == Flow.PUZZLE_SCENES["electric"], "akış: Plan'dan sonra Elektrik")
	check(Flow.next_step({"plan": true, "electric": true, "quake": true}, false) == Flow.HOUSE_PLAY
			and Flow.next_step({}, true) == Flow.HOUSE_PLAY, "akış: biten ev evde oyuna gider")

	var town: Node2D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	town._press(town.plot_pos(0) - Vector2(0, 130))
	check(town.going_to == Flow.HOUSE_PLAY, "mahalle: bitmiş eve dokununca evde oyun")
	town.free()

	save.data["houses"][HOUSE] = {"plan": true}
	town = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	town._press(town.bubble_pos(0))
	check(town.going_to == Flow.REQUEST_CARD and house_data.current_id == HOUSE, "mahalle: bekleyen komşuya dokununca istek kartı")
	town.free()
	town = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	town._press(town.parent_pos())
	check(town.going_to == Flow.PARENT_GATE, "mahalle: kilit düğmesi yetişkin kapısına gider")
	town.free()

	var card: Node2D = load("res://scenes/request_card.tscn").instantiate()
	root.add_child(card)
	check(card.icons == ["bed", "one_floor", "wheelchair"], "istek kartı: istek simgelere çevrilir")
	check(card.icons_visible() == 0, "istek kartı: simgeler sırayla belirir")
	_advance(card, 3.0)
	check(card.icons_visible() == 3, "istek kartı: bütün simgeler belirdi")
	card._press(card.go_pos())
	check(card.going_to == Flow.PUZZLE_SCENES["electric"], "istek kartı: yarım kalan evde sıradaki bulmacaya gider")
	card.free()


func _test_parent() -> void:
	var gate: Control = load("res://scenes/parent_gate.tscn").instantiate()
	root.add_child(gate)
	gate.touches = {0: true, 1: true}
	_advance(gate, 3.0)
	check(gate.going_to == "", "yetişkin kapısı: iki parmak açmaz")
	gate.touches[2] = true
	_advance(gate, 1.5)
	check(gate.going_to == "", "yetişkin kapısı: 2 saniyeden kısa basış açmaz")
	_advance(gate, 0.6)
	check(gate.going_to == gate.PANEL, "yetişkin kapısı: 3 parmak 2 saniye paneli açar")
	gate.free()

	save.data["houses"][HOUSE] = {"plan": true}
	var panel: Control = load("res://scenes/parent_panel.tscn").instantiate()
	root.add_child(panel)
	var lines: Array[String] = panel.progress_lines()
	check(lines.size() == 3 and lines[0].contains("Plan ✓") and lines[0].contains("Elektrik –")
			and lines[0].begins_with("Teyzenin evi:") and lines[1].contains("Ailenin evi") and lines[1].contains("Plan –") and lines[2].contains("Mucidin evi"), "ebeveyn paneli: her evin çözülen bulmacaları listelenir")
	panel.cycle_age()
	var plan: Node2D = load("res://scenes/puzzles/plan.tscn").instantiate()
	root.add_child(plan)
	check(save.data["age_group"] == "8-10" and plan.show_numbers, "ebeveyn paneli: 8-10 yaşta Plan sayıları gösterir")
	plan.free()
	panel.cycle_age()
	check(save.data["age_group"] == "6-7", "ebeveyn paneli: yaş grubu geri döner")
	panel.toggle_quake()
	check(save.data["settings"]["hide_quake"] == true, "ebeveyn paneli: Deprem Masası gizlenir")
	panel.reset_progress()
	check(save.is_puzzle_solved(HOUSE, "plan") and panel.reset_armed, "ebeveyn paneli: sıfırlama ilk basışta onay ister")
	panel.reset_progress()
	check(save.data["houses"].is_empty() and save.data["settings"]["hide_quake"] == true, "ebeveyn paneli: sıfırlama ilerlemeyi siler, ayarları korur")
	panel.toggle_quake()

	var sfx: Node = root.get_node("Sfx")
	var old: Dictionary = save._migrate({"settings": {"hide_quake": true}})
	check(old["settings"]["mute_bgm"] == false and old["settings"]["hide_quake"] == true, "müzik: eski kayıtta ayar varsayılanla (açık) dolar")
	var town: Node2D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	check(sfx.is_bgm_playing(), "müzik: mahallede başlar")
	check(sfx.bgm.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "müzik: döngüde çalar")
	check(sfx.bgm.volume_db < sfx.VOLUME_DB, "müzik: efektlerden kısık")
	town.free()
	check(sfx.is_bgm_playing(), "müzik: sahne değişince kesilmez")
	check(panel.music_button.text.ends_with("açık"), "ebeveyn paneli: müzik açık görünür")
	panel.toggle_music()
	check(not sfx.is_bgm_playing() and save.data["settings"]["mute_bgm"] == true, "ebeveyn paneli: müzik kapatılınca hemen susar")
	check(panel.music_button.text.ends_with("kapalı"), "ebeveyn paneli: müzik kapalı görünür")
	town = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	check(not sfx.is_bgm_playing(), "müzik: kapalıyken mahalle başlatmaz")
	town.free()
	panel.toggle_music()
	check(sfx.is_bgm_playing() and save.data["settings"]["mute_bgm"] == false, "ebeveyn paneli: müzik açılınca hemen başlar")
	sfx.stop("bgm")

	panel.go_town()
	check(panel.going_to == Flow.TOWN, "ebeveyn paneli: mahalleye döner")
	panel.free()


func _test_free_build() -> void:
	var fb: Node2D = load("res://scenes/free_build.tscn").instantiate()
	root.add_child(fb)
	check(fb.types.size() == 8 and fb.pieces.is_empty(), "serbest mod: ödül açılmadan 8 parça, boş arsa")
	fb._press(fb.slot_pos(0))
	fb._drag(Vector2(500, 700) - fb.grab)
	fb._release()
	check(fb.pieces.size() == 1 and fb.pieces[0]["pos"] == Vector2(480, 660), "serbest mod: parça ızgaraya oturur")
	fb._press(fb.slot_pos(0))
	fb._drag(Vector2(640, 800) - fb.grab)
	fb._release()
	check(fb.pieces.size() == 2 and save.data["free_build"].size() == 2, "serbest mod: parçalar sınırsız ve kaydedilir")
	fb.free()

	save.data["unlocked"] = ["disco_ball"]
	fb = load("res://scenes/free_build.tscn").instantiate()
	root.add_child(fb)
	check(fb.pieces.size() == 2 and fb.types.has("disco_ball"), "serbest mod: kayıt geri gelir, ödül parçası tepside")
	var center: Vector2 = fb.piece_rect(fb.pieces[1]).get_center()
	fb._press(center)
	fb._drag(Vector2(center.x, 1000))
	fb._release()
	check(fb.pieces.size() == 1 and save.data["free_build"].size() == 1, "serbest mod: tepsiye bırakılan parça silinir")
	fb._press(fb.home_pos())
	check(fb.going_to == Flow.TOWN, "serbest mod: ev düğmesi mahalleye döner")
	fb.free()


## İkinci ev yalnızca veriyle gelir (kod değişmeden): iki katlı, altı odalı,
## üç kişilik aile. Mahalleden evde oyuna kadar baştan sona oynatılır.
func _test_family_house() -> void:
	save.data["houses"] = {}
	save.data["unlocked"] = []

	# Mahalle: aile, ilk eve taşınılmadan arsasına gelmez.
	var town: Node2D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	town._press(town.bubble_pos(1))
	check(not town.is_open(1) and town.going_to == "", "mahalle: ikinci komşu ilk ev bitmeden gelmez")
	town.free()
	save.data["houses"][HOUSE] = {"moved_in": true}
	save.data["unlocked"] = ["slide", "disco_ball"]
	town = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	town._press(town.bubble_pos(1))
	check(town.is_open(1) and town.going_to == Flow.REQUEST_CARD and house_data.current_id == HOUSE2,
			"mahalle: ilk ev bitince aile istek balonuyla gelir")
	town.free()

	var card: Node2D = load("res://scenes/request_card.tscn").instantiate()
	root.add_child(card)
	check(card.icons == ["bed", "bed", "bed", "cat"], "aile evi: istek kartında üç yatak ve kedi")
	card._press(card.go_pos())
	check(card.going_to == Flow.PUZZLE_SCENES["plan"], "aile evi: istek kartı Plan'a götürür")
	card.free()

	# Plan: altı oda. Çırağın yerleşiminde yatak odaları arsanın üst sırasındadır.
	var plan: Node2D = load("res://scenes/puzzles/plan.tscn").instantiate()
	root.add_child(plan)
	check(plan.rects.size() == 6 and not plan.solved and not PlanLogic.overlaps_any(5, plan.rects), "aile evi: plan altı ayrı odayla başlar")
	var rooms := PlanLogic.auto_layout(plan.mins, plan.plot)
	for i in rooms.size():
		plan._apprentice_place(i, rooms[i])
	check(plan.solved, "aile evi: çırağın altı odalı yerleşimi geçerli")
	plan._press(plan.door_pos())
	plan._process(2.0)
	check(save.get_house_value(HOUSE2, "plan_layout", []).size() == 6, "aile evi: plan kaydedildi")
	plan.free()

	# Elektrik: üç lamba; köşeler duvar dibinde olmadığı için parçalar birbirine göre döner.
	var el: Node2D = load("res://scenes/puzzles/electric.tscn").instantiate()
	root.add_child(el)
	var solution: Array[Dictionary] = ElectricLogic.auto_solution(el.battery, el.bulbs, el.available)
	check(el.bulbs.size() == 3 and solution.size() == 8, "aile evi: üç lambalı devre sekiz parçayla kurulur")
	for step in solution:
		_place(el, step["piece"]["type"], step["cell"])
	check(el.all_lit and el.won, "aile evi: bırakılan parçalar kendiliğinden döner, üç lamba yanar")
	el._process(2.0)
	el._press(el.ball_pos())
	check(save.is_puzzle_solved(HOUSE2, "electric"), "aile evi: elektrik kaydedildi")
	el.free()

	# Deprem Masası: iki kat. Ağır çatı taşınamaz; zemin kat tam, üst kat ortadan desteklenir.
	var q: Node2D = load("res://scenes/puzzles/quake.tscn").instantiate()
	root.add_child(q)
	check(q.columns == 3 and q.floors == 2 and q.braces.size() == 6 and q.remaining() == 5, "aile evi: masada iki kat, altı bölme, beş destek")
	var roof_top: float = q.bay_rect(5).position.y - 11.0 * q.unit() - Doodles.roof_height(true, q.house_size().x + 80.0 * q.unit())
	check(q.bay < q.BAY_MAX and q.bay >= 120.0 and roof_top >= 0.0, "aile evi: bölmeler küçülür ama dokunulacak kadar büyük, çatı ekrana sığar")
	var tray_ok := true
	for k in 5:
		if q.tray_pos(k).distance_to(q.help_pos()) < q.TRAY_RADIUS + Doodles.HELPER_RADIUS or q.tray_pos(k).x - q.TRAY_RADIUS < 0.0:
			tray_ok = false
	check(tray_ok, "aile evi: beş destekli tepsi çırağın düğmesiyle çakışmaz")
	q._press(q.roof_pos(true))
	q._press(q.button_pos())
	_advance(q, 9.0)
	check(q.mode == q.Mode.IDLE and q.hint == {"roof": "light"}, "aile evi: ağır çatı çöker, usta hafif çatıyı gösterir")
	q._press(q.roof_pos(false))
	for i in 3:
		q._press(q.tray_pos(0))
		q.drag_pos = q.bay_rect(i).get_center()
		q._release()
	q._press(q.button_pos())
	_advance(q, 9.0)
	check(q.hint == {"bay": 4} and q.helper.fails == 2, "aile evi: üst kat desteksizse usta üst katın ortasını gösterir")
	q._press(q.tray_pos(0))
	q.drag_pos = q.bay_rect(4).get_center()
	q._release()
	check(q.braces == [true, true, true, false, true, false] and q.remaining() == 1, "aile evi: destek üst kata takılır")
	q._press(q.button_pos())
	_advance(q, 5.0)
	check(q.mode == q.Mode.SAFE, "aile evi: dört destekle üç şiddete dayanır")
	_advance(q, 1.0)
	q._press(q.stamp_pos())
	check(save.get_house_value(HOUSE2, "moved_in") == true, "aile evi: aile taşınır")
	q.free()

	# Evde oyun: iki kat, üç ayrı kişi; görüş evin tamamı sığacak kadar uzaklaşır.
	var hp: Node2D = load("res://scenes/house_play.tscn").instantiate()
	root.add_child(hp)
	check(hp.columns == 3 and hp.floors == 2 and hp.rooms == ["kitchen", "living", "bath", "bedroom", "bedroom", "bedroom"],
			"aile evi: planın üst sırasındaki yatak odaları üst kata çıkar")
	check(hp.things.size() == 16 and hp.riders().size() == 4, "aile evi: on iki mobilya, kedi ve üç kişi")
	var top: Vector2 = hp.to_screen(hp.house_rect().position - Vector2(0, 11.0 + Doodles.roof_height(true, hp.house_rect().size.x + 80.0)))
	var screen: Vector2 = hp.get_viewport_rect().size
	check(hp.view_scale < 1.0 and top.y >= 0.0 and hp.to_screen(hp.slide_rect().end).x <= screen.x
			and is_equal_approx(hp.to_screen(Vector2(0, hp.GROUND)).y, hp.GROUND), "aile evi: görüş uzaklaşır; çatı ve kaydırak ekrana sığar, zemin yerinde kalır")
	var mom: Dictionary = hp.things[13]
	var dad: Dictionary = hp.things[14]
	var kid: Dictionary = hp.things[15]
	check(is_equal_approx(kid["pos"].y, hp.floor_line(1)) and kid["height"] < mom["height"], "aile evi: herkes üst katta başlar, çocuk daha kısa")
	var touch: Rect2 = hp.hit_rect(hp.things[0])
	check(minf(touch.size.x, touch.size.y) * hp.view_scale >= hp.MIN_TOUCH - 0.01, "aile evi: küçülen eşyanın dokunma alanı 120 pikselin altına inmez")

	hp._press(hp.to_screen(hp.thing_rect(kid).get_center()))
	hp._drag(hp.to_screen(hp.room_rect(1).get_center()))
	hp._release()
	_advance(hp, 1.0)
	check(is_equal_approx(kid["pos"].y, hp.floor_line(0)) and hp.room_rect(1).has_point(kid["pos"]), "aile evi: alt kata bırakılan çocuk zemin katın döşemesine iner")
	hp._press(hp.to_screen(hp.thing_rect(mom).get_center()))
	hp._drag(hp.to_screen(hp.room_rect(3).get_center() - Vector2(0, 40)))
	hp._release()
	_advance(hp, 1.0)
	check(is_equal_approx(mom["pos"].y, hp.floor_line(1)) and hp.room_rect(3).has_point(mom["pos"]), "aile evi: üst kata bırakılan anne üst katın döşemesinde kalır")
	hp._press(hp.to_screen(hp.bulb_pos(4)))  # lambanın önünde baba duruyor
	hp._release()
	check(not hp.lights[4] and hp.lights[1] and dad["hop"] == 0.0, "aile evi: lambaya dokunmak, önünde biri dursa da ışığı söndürür")
	hp.free()

	hp = load("res://scenes/house_play.tscn").instantiate()
	root.add_child(hp)
	check(not hp.lights[4] and is_equal_approx(hp.things[13]["pos"].y, hp.floor_line(1)) and hp.room_rect(3).has_point(hp.things[13]["pos"])
			and is_equal_approx(hp.things[15]["pos"].y, hp.floor_line(0)), "aile evi: kimin hangi katta kaldığı hatırlanır")
	hp._press(hp.to_screen((hp.slide_top() + hp.slide_bottom()) / 2.0))
	hp._release()
	_advance(hp, 0.5)
	check(hp.things[13]["pos"].y < hp.GROUND and is_equal_approx(hp.things[15]["pos"].y, hp.floor_line(0)), "aile evi: önce anne kayar, çocuk sırasını bekler")
	_advance(hp, 4.0)
	var order: Array[int] = hp.riders()
	var lined_up := true
	for k in order.size():
		if hp.things[order[k]]["pos"].distance_to(hp.landing(k, order.size())) > 1.0:
			lined_up = false
	check(hp.slide_t < 0.0 and lined_up and hp.landing(0, 4).x > hp.landing(3, 4).x + 200.0
			and hp.to_screen(hp.landing(0, 4)).x < screen.x - 40.0, "aile evi: dört kişi sırayla kayar, çimene yan yana dizilir")
	hp.free()
	hp = load("res://scenes/house_play.tscn").instantiate()
	root.add_child(hp)
	check(is_equal_approx(hp.things[13]["pos"].y, hp.GROUND) and hp.things[13]["pos"].x > hp.house_rect().end.x, "aile evi: kaydıktan sonra herkes indiği yerde kalır")
	hp.free()
	house_data.current_id = HOUSE


## Her ekrandan mahalleye dönülür (ev düğmesi ya da Android geri tuşu);
## çözülmüş ama henüz onaylanmamış bulmaca kaybolmaz.
func _test_going_home() -> void:
	save.data["houses"] = {}
	save.data["unlocked"] = []
	var nav: Node = root.get_node("Nav")

	var card: Node2D = load("res://scenes/request_card.tscn").instantiate()
	root.add_child(card)
	card._press(Doodles.HOME_POS)
	check(card.going_to == Flow.TOWN, "eve dönüş: istek kartından mahalleye")
	card.free()

	var plan: Node2D = load("res://scenes/puzzles/plan.tscn").instantiate()
	root.add_child(plan)
	plan._press(Doodles.HOME_POS)
	check(plan.going_to == Flow.TOWN and not save.is_puzzle_solved(HOUSE, "plan"), "eve dönüş: plandan mahalleye; plan bitmiş sayılmaz")
	plan._press(plan.room_px(plan.rects[0]).get_center())
	check(plan.mode == plan.Mode.IDLE, "eve dönüş: çıkarken dokunuşlar yok sayılır")
	plan.free()

	var el: Node2D = load("res://scenes/puzzles/electric.tscn").instantiate()
	root.add_child(el)
	for step in ElectricLogic.auto_solution(el.battery, el.bulbs, el.available):
		el._apprentice_place(step)
	el._press(Doodles.HOME_POS)
	check(el.won and el.going_to == Flow.TOWN and save.is_puzzle_solved(HOUSE, "electric"), "eve dönüş: lambalar yandıysa elektrik çözülmüş sayılır")
	el.free()

	var q: Node2D = load("res://scenes/puzzles/quake.tscn").instantiate()
	root.add_child(q)
	q._press(Doodles.HOME_POS)
	q._press(q.button_pos())
	check(q.going_to == Flow.TOWN and q.mode == q.Mode.IDLE and save.get_house_value(HOUSE, "moved_in") != true,
			"eve dönüş: yarım kalan Deprem Masası'nda komşu taşınmaz")
	q.free()
	q = load("res://scenes/puzzles/quake.tscn").instantiate()
	root.add_child(q)
	q._press(q.tray_pos(0))
	q.drag_pos = q.bay_rect(1).get_center()
	q._release()
	q._press(q.button_pos())
	_advance(q, 5.0)
	q._press(Doodles.HOME_POS)
	check(q.going_to == Flow.TOWN and save.get_house_value(HOUSE, "moved_in") == true and save.is_unlocked("slide"),
			"eve dönüş: damga vurulduysa komşu taşınmış sayılır")
	q.free()

	var town: Node2D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	nav.go_back()
	check(town.going_to == "", "eve dönüş: mahallede geri tuşu bir şey yapmaz (oyun kapanmaz)")
	current_scene = null
	town.free()
	check(ProjectSettings.get_setting("application/config/quit_on_go_back") == false, "eve dönüş: geri tuşu uygulamayı kapatmaz")


## Yarım bırakılan bulmaca kaybolmaz: mahalleye dönülse de, uygulama kapanıp
## açılsa da çocuk kaldığı yerden sürer.
func _test_drafts() -> void:
	save.data["houses"] = {}
	save.data["unlocked"] = []
	var nav: Node = root.get_node("Nav")

	# Kurallar: eve uymayan kayıt yok sayılır.
	var bounds := Rect2i(-2, -1, 12, 8)
	var two: Array[Rect2i] = [Rect2i(0, 0, 3, 2), Rect2i(4, 1, 2, 2)]
	var written: Variant = JSON.parse_string(JSON.stringify(PlanLogic.layout_to(two)))
	check(PlanLogic.layout_from(written, 2, bounds) == two, "taslak: plan kayıt dosyasına yazılıp okunur")
	check(PlanLogic.layout_from(written, 3, bounds).is_empty(), "taslak: oda sayısı tutmayan plan yok sayılır")
	check(PlanLogic.layout_from([[0, 0, 3, 2], [2, 1, 2, 2]], 2, bounds).is_empty(), "taslak: üst üste binen odalar yok sayılır")
	check(PlanLogic.layout_from([[0, 0, 3, 2], [9, 1, 2, 2]], 2, bounds).is_empty(), "taslak: bahçenin dışına çıkan oda yok sayılır")
	check(PlanLogic.layout_from([[0, 0, 0, 2], [4, 1, 2, 2]], 2, bounds).is_empty()
			and PlanLogic.layout_from([[0, 0, "a", 2], [4, 1, 2, 2]], 2, bounds).is_empty()
			and PlanLogic.layout_from("x", 2, bounds).is_empty(), "taslak: bozuk plan yok sayılır")

	var board := {Vector2i(0, 1): {"type": "battery"}, Vector2i(5, 0): {"type": "bulb"}}
	var left := ElectricLogic.restore(board, [
		{"type": "wire_straight", "x": 1.0, "y": 1.0, "rot": 0.0, "closed": true},
		{"type": "switch", "x": 2.0, "y": 1.0, "rot": 1.0, "closed": false},
		{"type": "wire_straight", "x": 5.0, "y": 0.0, "rot": 0.0},  # lambanın karesi dolu
		{"type": "wire_corner", "x": 6.0, "y": 0.0, "rot": 0.0},  # alan dışı
		{"type": "wire_straight", "x": 3.0, "y": 1.0, "rot": 5.0},
		{"type": "wire_straight", "x": 4.0, "y": 1.0, "rot": 0.0},  # tepside kalmadı
		{"type": "bulb", "x": 4.0, "y": 2.0},  # kablo değil
		{"type": "wire_corner", "x": "a", "y": 2.0},
		"çöp",
	], Vector2i(6, 4), {"wire_straight": 2, "wire_corner": 1, "switch": 1})
	check(board.size() == 5 and left == {"wire_straight": 0, "wire_corner": 1, "switch": 0},
			"taslak: devreden yalnızca eve uyan parçalar geri gelir")
	check(board[Vector2i(2, 1)] == {"type": "switch", "rot": 1, "closed": false} and board[Vector2i(3, 1)]["rot"] == 1,
			"taslak: anahtarın açık olduğu ve parçaların yönü hatırlanır")
	check(ElectricLogic.pieces(board).size() == 3 and ElectricLogic.restore({}, null, Vector2i(6, 4), {"switch": 1}) == {"switch": 1},
			"taslak: pil ve lamba kayda yazılmaz; kayıt yoksa tepsi dolu")

	check(QuakeLogic.braces_from({"braces": [true, false, true], "heavy": true}, 3, 3) == [true, false, true], "taslak: destekler okunur")
	check(QuakeLogic.braces_from({"braces": [true, true, true]}, 3, 2).is_empty(), "taslak: eldekinden çok destek yok sayılır")
	check(QuakeLogic.braces_from({"braces": [true]}, 3, 3).is_empty() and QuakeLogic.braces_from({"braces": "x"}, 3, 3).is_empty()
			and QuakeLogic.braces_from(null, 3, 3).is_empty(), "taslak: bölme sayısı tutmayan ya da bozuk destek kaydı yok sayılır")

	# Plan: odayı başka odanın üstünde tutarken uygulama arka plana atılır.
	var plan: Node2D = load("res://scenes/puzzles/plan.tscn").instantiate()
	root.add_child(plan)
	current_scene = plan
	_stretch(plan, 0, Vector2i(4, 3))  # yatak odası 3x2
	var kitchen: Rect2i = plan.rects[1]
	var px: Rect2 = plan.room_px(kitchen)
	plan._press(px.get_center())
	plan._drag(px.get_center() + Vector2(Vector2i(2, 1) - kitchen.position) * plan.CELL)
	nav.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var draft: Variant = save.get_house_value(HOUSE, "plan_draft")
	check(plan.going_to == "" and PlanLogic.overlaps_any(1, plan.rects) and typeof(draft) == TYPE_ARRAY
			and draft[0] == [1, 1, 3, 2] and draft[1] == [kitchen.position.x, kitchen.position.y, 1, 1],
			"taslak: uygulama arka plana atılınca plan saklanır; elde tutulan oda eski yerinde")
	plan._release()
	current_scene = null
	plan.free()
	save.load_game()  # uygulama kapanıp açıldı
	plan = load("res://scenes/puzzles/plan.tscn").instantiate()
	root.add_child(plan)
	check(plan.rects[0] == Rect2i(1, 1, 3, 2) and plan.rects[1] == kitchen and not plan.solved,
			"taslak: uygulama kapanıp açılınca plan kaldığı yerden sürer")

	# Geçerli planla çıkılırsa plan bitmiş sayılmaz: çocuk dönünce kapı parlar.
	var rooms := PlanLogic.auto_layout(plan.mins, plan.plot)
	for i in rooms.size():
		plan._apprentice_place(i, rooms[i])
	current_scene = plan
	nav.go_back()  # Android geri tuşu
	current_scene = null
	check(plan.going_to == Flow.TOWN and not save.is_puzzle_solved(HOUSE, "plan"), "taslak: geçerli plan kapıya dokunulmadan bitmiş sayılmaz")
	plan.free()
	plan = load("res://scenes/puzzles/plan.tscn").instantiate()
	root.add_child(plan)
	check(plan.solved and plan.rects == rooms, "taslak: dönünce plan hazır, kapı parlıyor")
	plan._press(plan.door_pos())
	plan._process(2.0)
	check(save.is_puzzle_solved(HOUSE, "plan") and save.get_house_value(HOUSE, "plan_draft") == null
			and save.get_house_value(HOUSE, "plan_layout", []).size() == 3, "taslak: ev yükselince plan biter, taslak silinir")
	plan.free()

	# Elektrik: parçalar, yönleri ve anahtarın durumu bırakıldığı gibi açılır.
	var el: Node2D = load("res://scenes/puzzles/electric.tscn").instantiate()
	root.add_child(el)
	var solution: Array[Dictionary] = ElectricLogic.auto_solution(el.battery, el.bulbs, el.available)
	for i in 4:
		_place(el, solution[i]["piece"]["type"], solution[i]["cell"])
	_place(el, "switch", Vector2i(3, 2))
	_tap(el, Vector2i(3, 2))  # anahtarı aç
	var board_before: Dictionary = el.board.duplicate(true)
	var counts_before: Dictionary = el.counts.duplicate()
	el._press(el.tray_pos(0))  # elinde bir kablo varken geri tuşuna basılır
	current_scene = el
	nav.go_back()
	current_scene = null
	check(el.going_to == Flow.TOWN and not save.is_puzzle_solved(HOUSE, "electric")
			and save.get_house_value(HOUSE, "electric_draft", []).size() == 5, "taslak: yarım devre saklanır")
	el.free()
	save.load_game()
	el = load("res://scenes/puzzles/electric.tscn").instantiate()
	root.add_child(el)
	check(el.board == board_before and el.counts == counts_before and not el.won,
			"taslak: devre kaldığı yerden sürer; elde tutulan kablo tepsiye döner")
	for i in range(4, solution.size()):
		el._apprentice_place(solution[i])
	el._press(Doodles.HOME_POS)
	check(el.won and save.is_puzzle_solved(HOUSE, "electric") and save.get_house_value(HOUSE, "electric_draft") == null,
			"taslak: lambalar yanınca elektrik biter, taslak silinir")
	el.free()

	# Deprem Masası: destekler ve çatı bırakıldığı gibi açılır.
	var q: Node2D = load("res://scenes/puzzles/quake.tscn").instantiate()
	root.add_child(q)
	q._press(q.tray_pos(0))
	q.drag_pos = q.bay_rect(2).get_center()
	q._release()
	q._press(q.roof_pos(true))
	q._press(q.tray_pos(0))  # elinde bir destek varken geri tuşuna basılır
	current_scene = q
	nav.go_back()
	current_scene = null
	check(q.going_to == Flow.TOWN and save.get_house_value(HOUSE, "moved_in") != true, "taslak: yarım Deprem Masası'nda komşu taşınmaz")
	q.free()
	save.load_game()
	q = load("res://scenes/puzzles/quake.tscn").instantiate()
	root.add_child(q)
	check(q.braces == [false, false, true] and q.heavy and q.remaining() == 2,
			"taslak: destekler ve çatı kaldığı gibi; elde tutulan destek tepsiye döner")
	q._press(q.roof_pos(false))
	q._press(q.bay_rect(2).get_center())
	q.drag_pos = q.bay_rect(1).get_center()
	q._release()
	q._press(q.button_pos())
	_advance(q, 5.0)
	current_scene = q
	nav.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)  # damga ekrandayken uygulama kapatılır
	current_scene = null
	check(q.mode == q.Mode.SAFE and q.going_to == "" and save.get_house_value(HOUSE, "moved_in") == true
			and save.get_house_value(HOUSE, "quake_draft") == null, "taslak: damga vurulduysa uygulama kapansa da komşu taşınır")
	q.free()

	# Bozuk kayıt bulmacayı bozmaz: baştan başlar.
	save.data["houses"] = {HOUSE: {"plan_draft": "bozuk", "electric_draft": 5, "quake_draft": [true]}}
	plan = load("res://scenes/puzzles/plan.tscn").instantiate()
	root.add_child(plan)
	el = load("res://scenes/puzzles/electric.tscn").instantiate()
	root.add_child(el)
	q = load("res://scenes/puzzles/quake.tscn").instantiate()
	root.add_child(q)
	check(plan.rects == PlanLogic.start_layout(3, plan.plot) and el.counts == el.available and q.braces == [false, false, false],
			"taslak: bozuk kayıtla bulmacalar baştan başlar")
	plan.free()
	el.free()
	q.free()
	save.data["houses"] = {}


## Telefon (20:9) ve tablet (4:3) ekran oranları: tasarım 16:9'dur; görüntü alanı
## geniş ekranda yana, uzun ekranda aşağı doğru büyür.
func _test_screen_shapes() -> void:
	var old_size: Vector2i = root.size
	save.data["houses"] = {}

	root.size = Vector2i(1600, 720)  # 20:9 telefon
	var town: Node2D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	var vp: Vector2 = town.get_viewport_rect().size
	check(is_equal_approx(vp.x, 2400.0) and is_equal_approx(vp.y, 1080.0), "ekran: 20:9'da görüntü alanı yana büyür")
	check(town.usta_pos().y <= vp.y - 20.0 and town.plot_pos(0).y <= vp.y - 60.0 and town.bubble_pos(0).y >= 150.0,
			"ekran: geniş ekranda usta, arsalar ve istek balonu ekranın içinde")
	check(town.plot_pos(0).x - town.usta_pos().x >= 250.0, "ekran: geniş ekranda usta ilk komşunun üstüne binmez")
	town.free()

	root.size = Vector2i(960, 720)  # 4:3 tablet
	town = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	check(town.usta_pos().x >= 130.0 and town.plot_pos(2).x <= town.get_viewport_rect().size.x - 150.0,
			"ekran: 4:3'te usta ve üçüncü arsa ekranın içinde")
	town.free()
	var q: Node2D = load("res://scenes/puzzles/quake.tscn").instantiate()
	root.add_child(q)
	vp = q.get_viewport_rect().size
	check(is_equal_approx(vp.x, 1920.0) and is_equal_approx(vp.y, 1440.0) and is_equal_approx(q.position.y, 180.0),
			"ekran: 4:3'te görüntü alanı aşağı büyür, sahne dikeyde ortalanır")
	# Dokunuş ekran koordinatında gelir; sahne onu kendi koordinatına çevirir.
	q._unhandled_input(_touch(q.to_global(q.roof_pos(true)), true))
	q._unhandled_input(_touch(q.to_global(q.roof_pos(true)), false))
	check(q.heavy, "ekran: ortalanmış sahnede dokunuş doğru yere gider")
	q._unhandled_input(_touch(Doodles.HOME_POS, true))
	check(q.going_to == Flow.TOWN, "ekran: ev düğmesi ortalanmış sahnede de köşededir")
	q.free()
	var el: Node2D = load("res://scenes/puzzles/electric.tscn").instantiate()
	root.add_child(el)
	check(is_equal_approx(el.to_global(el.ball_pos()).y, -140.0), "ekran: disko topu ekranın üstünden iner")
	el.free()
	root.size = old_size


func _touch(pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = pos
	event.pressed = pressed
	return event


## Ağaç ev (2. ev) ve gizli geçit (3. ev): mucit evinde, bütün evlere taşınılmış.
func _test_new_rewards() -> void:
	var bad: Dictionary = house_data.get_house(HOUSE3).duplicate(true)
	bad["rewards"] = ["roket"]
	check(house_data.validate(bad).has("bilinmeyen ödül: roket"), "ödüller: bilinmeyen ödül adı reddedilir")

	save.data["unlocked"] = ["slide", "disco_ball"]  # eski kayıt: ağaç ev ve geçit yazılmamış
	save.data["houses"] = {HOUSE: {"moved_in": true}, HOUSE2: {"moved_in": true}}
	check(house_data.is_unlocked("treehouse") and not house_data.is_unlocked("secret_passage"),
			"ödüller: taşınılmış evin sonradan eklenen ödülü eski kayıtta da açık")
	save.data["houses"][HOUSE3] = {"moved_in": true}
	house_data.current_id = HOUSE3
	var hp: Node2D = load("res://scenes/house_play.tscn").instantiate()
	root.add_child(hp)
	check(hp.has_treehouse and hp.has_passage and hp.has_slide and hp.has_ball, "evde oyun: dört ödül de evde")
	_advance(hp, 5.8)
	check(hp.hint == "", "ipucu: 6 saniyeden önce hiçbir şey kıpırdamaz")
	_advance(hp, 0.6)
	check(hp.hint == "passage" and hp.wiggle("passage") != 0.0 and hp.wiggle("ball") == 0.0, "ipucu: dokunulmayınca önce kitaplık kıpırdar")
	_advance(hp, 1.0)
	check(hp.hint == "", "ipucu: kıpırtı kısa sürer")
	_advance(hp, 6.2)
	check(hp.hint == "treehouse", "ipucu: sonra sıradaki ödül (ağaç ev)")
	hp._press(Vector2(hp.center_x(), 60.0))  # gökyüzüne dokunmak
	hp._release()
	check(hp.hint == "" and hp.idle == 0.0, "ipucu: dokununca durur, sayaç sıfırlanır")
	var vp: Vector2 = hp.get_viewport_rect().size
	var tree_left: Vector2 = hp.to_screen(hp.treehouse_rect().position)
	var ball_right: Vector2 = hp.to_screen(hp.ball_pos() + Vector2(hp.BALL_RADIUS, 0))
	var slide_right: Vector2 = hp.to_screen(hp.slide_rect().end)
	check(tree_left.x >= 0.0 and ball_right.x <= vp.x and slide_right.x <= vp.x, "evde oyun: ağaç ev, kaydırak ve disko topu ekranda")
	var ball_box := Rect2(hp.ball_pos() - Vector2(130, 130), Vector2(260, 260))
	check(not ball_box.intersects(hp.treehouse_rect()) and not ball_box.intersects(hp.house_rect()), "evde oyun: disko topu ağaç eve ve eve binmez")

	var cat_i := -1
	for i in hp.things.size():
		if hp.things[i]["kind"] == "cat":
			cat_i = i
	var cat: Dictionary = hp.things[cat_i]
	hp._press(hp.to_screen(Vector2(hp.treehouse_x(), hp.GROUND - 100.0)))  # gövde
	hp._release()
	check(hp.flights.size() == 1, "ağaç ev: dokununca kedi zıplar")
	_advance(hp, 1.5)
	check(hp.flights.is_empty() and hp.on_tree(cat["pos"]) and is_equal_approx(cat["pos"].y, hp.tree_floor()), "ağaç ev: kedi sahanlıkta kalır")
	hp._press(hp.to_screen(Vector2(hp.treehouse_x(), hp.GROUND - 100.0)))  # gövde
	hp._release()
	_advance(hp, 1.5)
	check(is_equal_approx(cat["pos"].y, hp.GROUND) and not hp.on_tree(cat["pos"]), "ağaç ev: ikinci dokunuşta kedi iner")
	var neighbor_i: int = hp.riders()[0]
	var neighbor: Dictionary = hp.things[neighbor_i]
	var held_at: Vector2 = hp.thing_rect(neighbor).get_center()  # gövdesinden tutulur, ayağı aşağıda
	hp._press(hp.to_screen(held_at))
	hp._drag(hp.to_screen(Vector2(hp.treehouse_x(), hp.tree_floor() - 80.0) - (neighbor["pos"] - held_at)))
	hp._release()
	_advance(hp, 1.0)
	check(is_equal_approx(neighbor["pos"].y, hp.tree_floor()), "ağaç ev: sahanlığa bırakılan komşu orada kalır")

	# Gizli geçit: kitaplığa dokununca en yakındaki girer, öbür kitaplıktan çıkar.
	var near0: int = hp.nearest_rider(hp.door_feet(0))
	hp._press(hp.to_screen(hp.door_rect(0).get_center() + Vector2(0, -60)))
	hp._release()
	check(not hp.passage.is_empty() and hp.passage["i"] == near0, "gizli geçit: dokununca en yakındaki girer")
	_advance(hp, 0.5)
	check(hp.things[near0].get("hidden", false) and hp.door_open(0) > 0.0, "gizli geçit: içerideyken görünmez, kitaplık açık")
	_advance(hp, 1.2)
	var out: Vector2 = hp.things[near0]["pos"]
	check(hp.passage.is_empty() and not hp.things[near0].get("hidden", false)
			and out.distance_to(hp.door_feet(1) + Vector2(-140, 0)) < 1.0, "gizli geçit: son odadaki kitaplıktan çıkar")
	check(hp.door_open(0) == 0.0 and hp.door_open(1) == 0.0, "gizli geçit: kitaplıklar kapanır")
	# Kitaplığa sürükleyip bırakmak da geçide sokar.
	hp._press(hp.to_screen(hp.thing_rect(neighbor).get_center()))
	hp._drag(hp.to_screen(hp.door_rect(1).get_center()))
	hp._release()
	check(not hp.passage.is_empty() and hp.passage["from"] == 1, "gizli geçit: kitaplığa bırakılan girer")
	_advance(hp, 2.0)
	check(neighbor["pos"].distance_to(hp.door_feet(0) + Vector2(140, 0)) < 1.0, "gizli geçit: ilk odadan çıkar")
	hp.free()
	hp = load("res://scenes/house_play.tscn").instantiate()
	root.add_child(hp)
	check(hp.things[neighbor_i]["pos"].distance_to(hp.door_feet(0) + Vector2(140, 0)) < 1.0
			and hp.things[near0]["pos"].distance_to(hp.door_feet(1) + Vector2(-140, 0)) < 1.0, "gizli geçit: çıktıkları yer hatırlanır")
	hp.free()
	house_data.current_id = HOUSE

	# Serbest mod: dört ödül de tepside; 12 yuva ekrana sığar, dokunma alanı küçülmez.
	var saved_build: Variant = save.data.get("free_build", [])
	save.data["free_build"] = []
	var fb: Node2D = load("res://scenes/free_build.tscn").instantiate()
	root.add_child(fb)
	var vp_w: float = fb.get_viewport_rect().size.x
	check(fb.types.size() == 12 and fb.types.has("treehouse") and fb.types.has("secret_passage"), "serbest mod: yeni ödüller tepside")
	check(fb.slot_pos(0).x - fb.slot_radius() >= 0.0 and fb.slot_pos(11).x + fb.slot_radius() <= vp_w
			and fb.slot_radius() * 2.0 >= fb.MIN_TOUCH and fb.slot_pos(1).x - fb.slot_pos(0).x >= fb.slot_radius() * 2.0,
			"serbest mod: 12 yuva ekrana sığar, üst üste binmez, dokunma alanı yeterli")
	for type: String in ["treehouse", "secret_passage"]:
		fb._press(fb.slot_pos(fb.types.find(type)))
		fb._drag(Vector2(400 + fb.pieces.size() * 600, 700) - fb.grab)
		fb._release()
	check(fb.pieces.size() == 2 and fb.pieces[0]["type"] == "treehouse" and fb.pieces[1]["type"] == "secret_passage", "serbest mod: ağaç ev ve kitaplık kurulur")
	fb.free()
	fb = load("res://scenes/free_build.tscn").instantiate()
	root.add_child(fb)
	check(fb.pieces.size() == 2 and fb.pieces[0]["type"] == "treehouse", "serbest mod: çizimle gelen parçalar da kaydedilir")
	fb.free()
	save.data["free_build"] = saved_build


func _advance(node: Node, seconds: float) -> void:
	for i in int(round(seconds / 0.1)):
		node._process(0.1)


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
