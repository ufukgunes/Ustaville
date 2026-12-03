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
	_test_electric_logic()
	_test_electric_scene()
	_test_quake_logic()
	_test_quake_scene()
	_test_house_play()
	_test_town_and_request()
	_test_parent()
	_test_free_build()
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
	_advance(q, 3.0)
	check(q.mode == q.Mode.IDLE and q.hint == {"bay": 1} and q.helper.fails == 1, "deprem sahnesi: ev toplanır, usta ipucu verir")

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
	for i in 2:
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
	check(hp.mode == hp.Mode.DRAG and neighbor["pos"].y < hp.floor_y() - 200.0, "evde oyun: komşu sürüklenir")
	hp._release()
	_advance(hp, 1.0)
	check(is_equal_approx(neighbor["pos"].y, hp.floor_y()), "evde oyun: bırakılan komşu döşemeye iner")

	hp._press((hp.slide_top() + hp.slide_bottom()) / 2.0)
	hp._release()
	check(hp.slide_t >= 0.0, "evde oyun: kaydırağa dokununca kayma başlar")
	_advance(hp, 0.7)
	check(neighbor["pos"].x > hp.slide_top().x and neighbor["pos"].y < hp.GROUND, "evde oyun: komşu kaydırakta")
	_advance(hp, 2.0)
	check(hp.slide_t < 0.0 and neighbor["pos"].distance_to(hp.slide_bottom()) < 20.0
			and cat["pos"].distance_to(hp.slide_bottom()) < 20.0, "evde oyun: komşu ve kedi aşağıya iner")
	hp._press(hp.home_pos())
	check(hp.going_to == Flow.TOWN, "evde oyun: ev düğmesi mahalleye döner")
	var left_at: float = hp.center_x() + float(save.get_house_value(HOUSE, "play_layout", {}).get("things", [0, 0, 0, 0, 0, 0, 0, 0])[7])
	hp.free()

	# Eve yeniden girince çocuğun bıraktığı düzen durur.
	hp = load("res://scenes/house_play.tscn").instantiate()
	root.add_child(hp)
	check(not hp.lights[0] and hp.lights[1], "evde oyun: ışıkların durumu hatırlanır")
	check(is_equal_approx(hp.things[7]["pos"].x, grab_at.x - 200.0) and is_equal_approx(left_at, grab_at.x - 200.0)
			and is_equal_approx(hp.things[7]["pos"].y, hp.rest_y(hp.things[7]["pos"].x)), "evde oyun: taşınan komşunun yeri hatırlanır")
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
	check(lines.size() == 1 and lines[0].contains("Plan ✓") and lines[0].contains("Elektrik –"), "ebeveyn paneli: çözülen bulmacalar listelenir")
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
