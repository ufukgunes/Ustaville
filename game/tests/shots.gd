extends SceneTree
## Plan bulmacasının ekran görüntülerini alır (pencere açar, başsız çalışmaz).
##   godot --path game -s res://tests/shots.gd -- <çıktı klasörü>
## Kayda dokunmaz.

var out_dir := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else OS.get_user_data_dir()
	# Oyun low_processor_mode ile çalışır: çizilecek yeni şey yoksa kare
	# üretilmez ve frame_post_draw hiç gelmez. Görüntü almak için kapatılır.
	OS.low_processor_usage_mode = false
	_run.call_deferred()


func _run() -> void:
	var plan: Node2D = load("res://scenes/puzzles/plan.tscn").instantiate()
	root.add_child(plan)
	await _shot("plan_1_baslangic")

	plan.rects[0] = Rect2i(1, 1, 3, 2)
	plan.rects[1] = Rect2i(4, 1, 2, 1)
	plan.rects[2] = Rect2i(7, 3, 2, 2)
	plan.show_numbers = true
	plan.help_visible = true
	plan._refresh()
	await _shot("plan_2_tasma_sayilar_cirak")

	plan.rects[1] = Rect2i(4, 1, 2, 2)
	plan.rects[2] = Rect2i(5, 4, 3, 1)
	plan.show_numbers = false
	plan.help_visible = false
	plan._refresh()
	await _shot("plan_3_cozuldu")
	plan.free()

	var el: Node2D = load("res://scenes/puzzles/electric.tscn").instantiate()
	root.add_child(el)
	var solution := ElectricLogic.auto_solution(el.battery, el.bulbs, el.available)
	for i in 8:
		el._apprentice_place(solution[i])
	el.board[Vector2i(2, 2)] = {"type": "switch", "rot": 0, "closed": false}
	el.counts["switch"] = 0
	el.help_visible = true
	el._poke()
	await _shot("elektrik_1_acik_devre")

	el.board.erase(Vector2i(2, 2))
	for i in range(8, solution.size()):
		el._apprentice_place(solution[i])
	el.board[Vector2i(2, 3)] = {"type": "switch", "rot": 0, "closed": true}
	el.help_visible = false
	el._refresh()
	el._process(2.0)
	await _shot("elektrik_2_parti")
	el.free()

	var q: Node2D = load("res://scenes/puzzles/quake.tscn").instantiate()
	root.add_child(q)
	q.set_process(false)  # zamanı test ilerletir
	q.braces[0] = true
	q.heavy = true
	q.hint = {"bay": 1}
	q.help_visible = true
	q.queue_redraw()
	await _shot("deprem_1_hazirlik_ipucu")

	q.hint = {}
	q.help_visible = false
	q._start_shake()
	q._process(3.75)
	q._process(1.0)
	await _shot("deprem_2_cokme")

	q.braces.assign([true, true, true])
	q.mode = q.Mode.SAFE
	q.t = 1.0
	q.queue_redraw()
	await _shot("deprem_3_damga")
	q.free()

	# Kayıt yalnızca bellekte değiştirilir; diske yazılmaz.
	var save: Node = root.get_node("Save")
	var id: String = root.get_node("HouseData").current_id
	save.data["houses"][id] = {}
	var town: Node2D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	await _shot("mahalle_1_istek")
	town.free()

	var card: Node2D = load("res://scenes/request_card.tscn").instantiate()
	root.add_child(card)
	card.time = 3.0
	await _shot("istek_karti")
	card.free()

	save.data["houses"][id] = {"moved_in": true, "quake_layout": {"heavy": true}}
	save.data["unlocked"] = ["slide", "disco_ball"]
	town = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	await _shot("mahalle_2_bitmis_ev")
	town.free()

	var hp: Node2D = load("res://scenes/house_play.tscn").instantiate()
	root.add_child(hp)
	hp.lights[1] = false
	hp.party = true
	hp.slide_t = 0.55
	await _shot("evde_oyun")
	hp.free()

	var gate: Control = load("res://scenes/parent_gate.tscn").instantiate()
	root.add_child(gate)
	gate.set_process(false)
	gate.held = 1.3
	gate.queue_redraw()
	await _shot("yetiskin_kapisi")
	gate.free()

	var panel: Control = load("res://scenes/parent_panel.tscn").instantiate()
	root.add_child(panel)
	await _shot("ebeveyn_paneli")
	panel.free()

	save.data["free_build"] = [
		{"type": "wall_brick", "x": 800, "y": 820}, {"type": "wall_window", "x": 960, "y": 820},
		{"type": "wall_brick", "x": 1120, "y": 820}, {"type": "door", "x": 800, "y": 820},
		{"type": "wall_window", "x": 880, "y": 660}, {"type": "wall_window", "x": 1040, "y": 660},
		{"type": "roof_heavy", "x": 960, "y": 500}, {"type": "ramp", "x": 560, "y": 820},
		{"type": "disco_ball", "x": 1360, "y": 500},
	]
	var fb: Node2D = load("res://scenes/free_build.tscn").instantiate()
	root.add_child(fb)
	await _shot("serbest_mod")
	fb.free()

	await _family_house(save)
	quit()


## İkinci ev (aile, iki kat): her sahneden bir görüntü.
func _family_house(save: Node) -> void:
	var house_data: Node = root.get_node("HouseData")
	var first: String = house_data.ids()[0]
	var id: String = house_data.ids()[1]
	save.data["houses"] = {first: {"moved_in": true, "quake_layout": {"heavy": true}}}
	save.data["unlocked"] = ["slide", "disco_ball"]
	var town: Node2D = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	await _shot("aile_1_mahalle_istek")
	town.free()

	house_data.current_id = id
	var card: Node2D = load("res://scenes/request_card.tscn").instantiate()
	root.add_child(card)
	card.time = 3.0
	await _shot("aile_2_istek_karti")
	card.free()

	var plan: Node2D = load("res://scenes/puzzles/plan.tscn").instantiate()
	root.add_child(plan)
	await _shot("aile_3_plan_baslangic")
	var rooms := PlanLogic.auto_layout(plan.mins, plan.plot)
	for i in rooms.size():
		plan.rects[i] = rooms[i]
	plan._refresh()
	await _shot("aile_4_plan_cozuldu")
	var layout: Array = []
	for i in rooms.size():
		layout.append({"type": plan.types[i], "x": rooms[i].position.x, "y": rooms[i].position.y, "w": rooms[i].size.x, "h": rooms[i].size.y})
	plan.free()

	var el: Node2D = load("res://scenes/puzzles/electric.tscn").instantiate()
	root.add_child(el)
	var solution := ElectricLogic.auto_solution(el.battery, el.bulbs, el.available)
	for i in 5:
		el._apprentice_place(solution[i])
	await _shot("aile_5_elektrik_yarim")
	for i in range(5, solution.size()):
		el._apprentice_place(solution[i])
	el._process(2.0)
	await _shot("aile_6_elektrik_parti")
	el.free()

	var q: Node2D = load("res://scenes/puzzles/quake.tscn").instantiate()
	root.add_child(q)
	q.set_process(false)
	q.braces.assign([true, true, true, false, false, false])
	q.hint = {"bay": 4}
	q.help_visible = true
	q.queue_redraw()
	await _shot("aile_7_deprem_ipucu")
	q.hint = {}
	q.help_visible = false
	q.heavy = true
	q._start_shake()
	q._process(2.2)
	q._process(1.0)
	await _shot("aile_8_deprem_cokme")
	q.heavy = false
	q.braces.assign([true, true, true, false, true, false])
	q.mode = q.Mode.SAFE
	q.t = 1.0
	q.queue_redraw()
	await _shot("aile_9_deprem_damga")
	q.free()

	save.data["houses"][id] = {"moved_in": true, "plan_layout": layout, "quake_layout": {"heavy": false}}
	town = load("res://scenes/town.tscn").instantiate()
	root.add_child(town)
	await _shot("aile_10_mahalle_iki_ev")
	town.free()

	var hp: Node2D = load("res://scenes/house_play.tscn").instantiate()
	root.add_child(hp)
	hp.lights[1] = false
	await _shot("aile_11_evde_oyun")
	hp.heavy = true
	hp.party = true
	hp.slide_t = 0.9
	hp._process(0.0)
	await _shot("aile_12_evde_oyun_kaydirak")
	hp.free()


func _shot(name: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := out_dir.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("Yazıldı: ", path)
