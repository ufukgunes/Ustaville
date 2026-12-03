extends SceneTree
## Plan bulmacasının ekran görüntülerini alır (pencere açar, başsız çalışmaz).
##   godot --path game -s res://tests/shots.gd -- <çıktı klasörü>
## Kayda dokunmaz.

var out_dir := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else OS.get_user_data_dir()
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
	quit()


func _shot(name: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := out_dir.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("Yazıldı: ", path)
