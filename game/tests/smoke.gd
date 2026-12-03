extends SceneTree
## İskelet testi. Çalıştırma:
##   godot --headless --path game -s res://tests/smoke.gd
## Kayıt testi user://save.json dosyasını yedekleyip geri koyar.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var house_data: Node = root.get_node("HouseData")
	var save: Node = root.get_node("Save")

	# Ev verisi
	check(house_data.errors.is_empty(), "ev verisi hatasız: %s" % str(house_data.errors))
	check(house_data.ids() == ["house_001_teyze"], "ilk ev yüklendi")
	check(house_data.variant_for("house_001_teyze", "8-10").get("show_numbers") == true, "yaş varyantı")
	check(not house_data.validate({"id": "x"}).is_empty(), "eksik alanlı ev reddedilir")
	var broken: Dictionary = house_data.get_house("house_001_teyze").duplicate(true)
	broken["electric"]["bulbs"] = [[9.0, 9.0]]
	check(not house_data.validate(broken).is_empty(), "alan dışı lamba reddedilir")

	# Kayıt: yaz, oku, yedek, bozuk dosyadan kurtarma
	var dir := DirAccess.open("user://")
	var kept := {}
	for f: String in ["save.json", "save.bak"]:
		if dir.file_exists(f):
			kept[f] = FileAccess.get_file_as_bytes("user://" + f)
			dir.remove(f)
	save.load_game()
	check(save.data["houses"].is_empty(), "boş kayıtla başlar")
	save.mark_puzzle_solved("house_001_teyze", "plan")
	save.mark_moved_in("house_001_teyze", ["slide"])
	check(dir.file_exists("save.json") and dir.file_exists("save.bak"), "kayıt ve yedek yazıldı")
	check(not dir.file_exists("save.json.tmp"), "geçici dosya kalmadı")
	save.data = {}
	save.load_game()
	check(save.is_puzzle_solved("house_001_teyze", "plan"), "ilerleme geri yüklendi")
	check(save.is_unlocked("slide"), "ödül geri yüklendi")
	var f := FileAccess.open("user://save.json", FileAccess.WRITE)
	f.store_string("{ bozuk")
	f.close()
	save.load_game()
	check(save.is_puzzle_solved("house_001_teyze", "plan"), "bozuk kayıtta yedekten kurtarır")
	check(not save.is_unlocked("slide"), "yedek bir önceki kayıttır")
	for name: String in ["save.json", "save.bak"]:
		dir.remove(name)
		if kept.has(name):
			var w := FileAccess.open("user://" + name, FileAccess.WRITE)
			w.store_buffer(kept[name])
			w.close()

	# Çırak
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

	# Sahneler yükleniyor mu
	for path: String in ["town", "request_card", "puzzles/plan", "puzzles/electric", "puzzles/quake",
			"house_play", "free_build", "parent_gate", "parent_panel"]:
		var scene: PackedScene = load("res://scenes/%s.tscn" % path)
		check(scene != null and scene.can_instantiate(), "sahne: %s" % path)

	print("SONUÇ: %s" % ("TAMAM" if failures == 0 else "%d HATA" % failures))
	quit(1 if failures > 0 else 0)


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s  %s" % ["ok  " if ok else "HATA", label])
