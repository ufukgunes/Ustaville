extends Node2D
## Bitmiş evde serbest oyun (CLAUDE.md §7). Hedef yok, puan yok; ev bir oyuncaktır.
##
##   Evdekiler, kedi, mobilyalar: sürükle = taşı (bırakınca altındaki döşemeye
##   iner), dokun = zıplar
##   Lambalar: dokun = o odanın ışığı açılır / kapanır
##   Disko topu (ödül): dokun = parti ışıkları
##   Kaydırak (ödül): dokun = evdekiler ve kedi sırayla kayar
##   Ağaç ev (ödül): dokun = kedi zıplayıp çıkar / iner; sahanlığa bırakılan orada kalır
##   Gizli geçit (ödül): ilk ve son odada birer kitaplık. Dokun = en yakındaki
##   (ev sakini ya da kedi) kitaplığa girer, öbüründen fırlar. Kitaplığın
##   üstüne sürükleyip bırakmak da aynısını yapar.
##   Sol üstteki ev düğmesi mahalleye döner.
##
## Odalar çocuğun Plan bulmacasında kurduğu yerleşime göre dizilir: arsanın
## üstündeki odalar üst kata çıkar, her katta sıra soldan sağadır. Çatı, Deprem
## Masası'nda seçtiği çatıdır.
##
## Bütün yerleşim "dünya" koordinatındadır (zemin GROUND, oda ROOM). Büyük
## evlerde görüntü, ev ekrana sığacak kadar uzaklaşır: dünya, ekrana
## `view_scale` ile çevrilir (zemin çizgisi ve ekranın ortası yerinde kalır).

const ROOM := Vector2(330.0, 300.0)
const GROUND := 900.0
const FLOOR_THICK := 14.0
const DRAG_THRESHOLD := 30.0
const GRAVITY := 1400.0
const HOP_SECONDS := 0.5
const SLIDE_SECONDS := 1.4
## Sıradaki kayan, öncekinden bu kadar sonra çıkar (kayış süresinin oranı).
const SLIDE_GAP := 0.25
const SLIDE_HEIGHT := 290.0
const LAND_GAP := 80.0  # kayanlar yere bu aralıkla dizilir
const RESIDENT_HEIGHT := 290.0  # en uzun ev sakininin boyu
const STAND_ASIDE := 80.0  # ev sakini odanın ortasındaki lambanın bu kadar solunda başlar
const MIN_TOUCH := 120.0  # ekrandaki en küçük dokunma alanı (§7)
const BULB_RADIUS := 75.0
const BALL_RADIUS := 120.0
const TREE_WIDTH := 300.0
const TREE_GAP := 120.0  # ağaç evle ev (ya da rampa) arası
const DOOR := Vector2(92.0, 180.0)  # gizli geçidin kitaplığı
const DOOR_INSET := 16.0  # kitaplık odanın duvarından bu kadar içeride
const PASSAGE_SECONDS := 1.2
const FLY_SECONDS := 0.45
## Çocuk bu kadar saniye hiçbir şeye dokunmazsa ödüllerden biri kıpırdar:
## yazısız bir "bana dokun" ipucu (CLAUDE.md §6.7). Her seferinde sıradaki ödül.
const HINT_IDLE := 6.0
const HINT_SECONDS := 0.9

const CREAM := Color("FFF6E9")
const OLIVE := Color("8DB36B")
const SKY := Color("8CC7E0")
const INK := Color("3D2E2A")
const BRICK := Color("B5553C")
const PARTY: Array[Color] = [Color("E5624B"), Color("8CC7E0"), Color("F4C95D"), Color("8DB36B"), Color("7A5C8E")]

enum Mode { IDLE, PRESSED, DRAG }

var house_id := ""
var columns := 1
var floors := 1
## Oda türleri: önce zemin kat (soldan sağa), sonra üst kat.
var rooms: Array[String] = []
var heavy := false
var lights: Array[bool] = []
var has_slide := false
var has_ball := false
var has_ramp := false
var has_treehouse := false
var has_passage := false
var party := false
var slide_t := -1.0  # < 0: kimse kaymıyor
## Havada süzülenler (ağaç eve zıplayan kedi, geçide giren ya da çıkan):
## {"i", "from", "to", "t" (0..1), "dur", "arc"}. Bu sırada yerçekimi işlemez.
var flights: Array[Dictionary] = []
## Gizli geçitteki yolculuk: {"i", "from" (kapı 0/1), "t" (0..1)}; boşsa kimse yok.
var passage: Dictionary = {}
var idle := 0.0  # dokunulmadan geçen süre
var hint := ""  # şu an kıpırdayan ödül: passage | treehouse | ball; boşsa yok
var hint_t := 0.0  # 0..1
var hint_turn := 0
var view_scale := 1.0
## Oynanabilir şeyler: {"kind": furniture|cat|neighbor, "type", "pos" (ayak
## noktası, dünya), "hop"}; ev sakinlerinde ayrıca "tex" ve "height".
var things: Array[Dictionary] = []

var bulb_on: Texture2D = preload("res://assets/bulb_on.png")
var bulb_off: Texture2D = preload("res://assets/bulb_off.png")
var ball_tex: Texture2D = preload("res://assets/disco_ball.png")
var ramp_tex: Texture2D = preload("res://assets/ramp.png")
var slide_tex: Texture2D = preload("res://assets/slide.png")

var mode := Mode.IDLE
var touch_index := -1
var active := -1
var press_pos := Vector2.ZERO  # ekran
var grab := Vector2.ZERO  # dünya
var time := 0.0
var going_to := ""


func _ready() -> void:
	house_id = HouseData.current_id
	var house := HouseData.get_house(house_id)
	if house.is_empty():
		push_error("Evde oyun: ev bulunamadı")
		set_process(false)
		return
	var shape := HouseData.shape(house_id)
	columns = shape.x
	floors = shape.y
	rooms = arrange(Save.get_house_value(house_id, "plan_layout", []), house["plan"]["rooms"], columns)
	for i in rooms.size():
		lights.append(true)
	heavy = bool(Save.get_house_value(house_id, "quake_layout", {}).get("heavy", false))
	has_slide = HouseData.is_unlocked("slide")
	has_ball = HouseData.is_unlocked("disco_ball")
	has_treehouse = HouseData.is_unlocked("treehouse")
	has_passage = HouseData.is_unlocked("secret_passage") and rooms.size() >= 2
	has_ramp = bool(house["request"].get("ramp", false))
	view_scale = fit_scale()

	for i in rooms.size():
		var r := room_rect(i)
		var spots := [0.3, 0.7]
		if has_passage and i == 0:
			spots = [0.5, 0.8]  # kitaplık sol duvarda
		elif has_passage and i == rooms.size() - 1:
			spots = [0.2, 0.5]  # kitaplık sağ duvarda
		for k in 2:
			_add_thing("furniture", rooms[i], Vector2(r.position.x + r.size.x * spots[k], r.end.y - FLOOR_THICK))
	_add_thing("cat", "", room_floor(0))
	var names := HouseData.residents(house_id)
	var textures: Array[Texture2D] = []
	var tallest := 1
	for resident in names:
		var path := "res://assets/%s.png" % resident
		textures.append(load(path) if ResourceLoader.exists(path) else Doodles.tex("usta"))
		tallest = maxi(tallest, textures[-1].get_height())
	for k in names.size():
		# Herkes ayrı bir odada başlar: son odadan geriye doğru. Lamba yüzlerini
		# kapatmasın diye odanın ortasında değil, biraz solunda dururlar.
		var spot := room_floor(posmod(rooms.size() - 1 - k, rooms.size())) - Vector2(STAND_ASIDE, 0.0)
		var thing := _add_thing("neighbor", names[k], spot)
		thing["tex"] = textures[k]
		thing["height"] = RESIDENT_HEIGHT * textures[k].get_height() / tallest
	_restore_layout()
	queue_redraw()


func _add_thing(kind: String, type: String, pos: Vector2) -> Dictionary:
	var thing := {"kind": kind, "type": type, "pos": pos, "hop": 0.0}
	things.append(thing)
	return thing


## Plan yerleşiminden oda sırası: önce zemin kat (soldan sağa), sonra üst kat.
## Arsanın altındaki (sokağa yakın) odalar zemin kata, üstündekiler üst kata
## gider. Plan kaydı yoksa veri sırası kullanılır (çırağın dizdiği gibi).
static func arrange(layout: Array, data_rooms: Array, per_floor: int) -> Array[String]:
	var placed: Array = []
	if layout.size() == data_rooms.size():
		for room: Dictionary in layout:
			placed.append({"type": room["type"], "x": room["x"] + room.get("w", 1) / 2.0, "y": room["y"] + room.get("h", 1) / 2.0})
	else:
		for i in data_rooms.size():
			@warning_ignore("integer_division")
			placed.append({"type": data_rooms[i]["type"], "x": i % per_floor, "y": i / per_floor})
	placed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["y"] < b["y"] or (a["y"] == b["y"] and a["x"] < b["x"]))
	var result: Array[String] = []
	var end := placed.size()
	while end > 0:
		var row := placed.slice(maxi(0, end - per_floor), end)
		row.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["x"] < b["x"])
		for room: Dictionary in row:
			result.append(str(room["type"]))
		end -= per_floor
	return result


## Çocuğun bıraktığı düzen: her şeyin durduğu yer (ekran ortasına ve zemine
## göre) ve ışıklar. Oda ya da eşya sayısı değiştiyse eski düzen yok sayılır.
func _restore_layout() -> void:
	var saved: Dictionary = Save.get_house_value(house_id, "play_layout", {})
	var spots: Array = saved.get("things", [])
	var saved_lights: Array = saved.get("lights", [])
	if spots.size() != things.size() or saved_lights.size() != lights.size():
		return
	var bounds := world_bounds()
	for i in things.size():
		var spot: Variant = spots[i]
		var offset := Vector2.ZERO  # eski kayıtlarda yalnızca x vardı
		if typeof(spot) == TYPE_ARRAY and spot.size() == 2:
			offset = Vector2(float(spot[0]), float(spot[1]))
		elif typeof(spot) == TYPE_FLOAT or typeof(spot) == TYPE_INT:
			offset.x = float(spot)
		var p := Vector2(clampf(center_x() + offset.x, bounds.position.x, bounds.end.x), GROUND + minf(offset.y, 0.0))
		things[i]["pos"] = Vector2(p.x, rest_y(p))
	for i in lights.size():
		lights[i] = bool(saved_lights[i])


func _store_layout() -> void:
	var spots: Array = []
	for thing in things:
		var p: Vector2 = thing["pos"]
		spots.append([roundf(p.x - center_x()), roundf(rest_y(p) - GROUND)])
	Save.set_house_value(house_id, "play_layout", {"things": spots, "lights": lights.duplicate()})
	Save.save_game()


func _process(delta: float) -> void:
	time += delta
	var active_anim := party
	var riding := {}  # şu an kaydırakta olanlar (things indeksi)
	if slide_t >= 0.0:
		active_anim = true
		var step := delta / SLIDE_SECONDS
		slide_t += step
		var order := riders()
		for k in order.size():
			var p := slide_t - k * SLIDE_GAP
			if p >= 0.0 and p - step < 1.0:
				riding[order[k]] = true
				if not (mode == Mode.DRAG and order[k] == active):
					things[order[k]]["pos"] = slide_point(k, order.size(), minf(p, 1.0))
		if slide_t >= 1.0 + (order.size() - 1) * SLIDE_GAP:
			slide_t = -1.0
			_store_layout()  # herkes indiği yerde kalır
	if not passage.is_empty():
		active_anim = true
		_advance_passage(delta)
	if not flights.is_empty():
		active_anim = true
		_advance_flights(delta)
	if _advance_hint(delta):
		active_anim = true
	for f in flights:
		riding[f["i"]] = true
	for i in things.size():
		var thing := things[i]
		if thing["hop"] > 0.0:
			active_anim = true
			thing["hop"] = maxf(0.0, thing["hop"] - delta)
		if (mode == Mode.DRAG and i == active) or riding.has(i) or thing.get("hidden", false):
			continue
		var rest := rest_y(thing["pos"])
		if thing["pos"].y < rest:
			active_anim = true
			thing["pos"].y = minf(rest, thing["pos"].y + GRAVITY * delta)
		else:
			thing["pos"].y = rest  # döşemenin altında kalmaz
	if active_anim or mode == Mode.DRAG:
		queue_redraw()


## Dokunulabilen ödüller, ipucu sırasıyla: en zor bulunan önce.
func hint_targets() -> Array[String]:
	var result: Array[String] = []
	if has_passage:
		result.append("passage")
	if has_treehouse:
		result.append("treehouse")
	if has_ball:
		result.append("ball")
	return result


## İpucu sayacı. Çizim gerekiyorsa true (bitiş karesi dahil: ödül yerine oturur).
func _advance_hint(delta: float) -> bool:
	if hint != "":
		pass  # iki kıpırtı arasında 6 saniye sessizlik olsun
	elif mode == Mode.IDLE and not busy() and not party:
		idle += delta
	else:
		idle = 0.0
	if hint == "" and idle >= HINT_IDLE and not hint_targets().is_empty():
		var targets := hint_targets()
		hint = targets[hint_turn % targets.size()]
		hint_turn += 1
		hint_t = 0.0
		idle = 0.0
	if hint == "":
		return false
	hint_t += delta / HINT_SECONDS
	if hint_t >= 1.0:
		hint = ""
	return true


## İpucundaki kıpırtı: "name" kıpırdıyorsa -1..1 arası salınım, değilse 0.
func wiggle(name: String) -> float:
	if hint != name:
		return 0.0
	return sin(hint_t * TAU * 2.0) * sin(hint_t * PI)


## Kaydırak, geçit ya da süzülme sürerken yenisi başlamaz: aynı kişiyi iki
## hareket birden çekiştirmesin.
func busy() -> bool:
	return slide_t >= 0.0 or not passage.is_empty() or not flights.is_empty()


## `i`. şeyi `to` noktasına bir yay çizerek götürür.
func fly(i: int, to: Vector2, seconds := FLY_SECONDS, arc := 120.0) -> void:
	flights.append({"i": i, "from": things[i]["pos"], "to": to, "t": 0.0, "dur": seconds, "arc": arc})
	queue_redraw()


func _advance_flights(delta: float) -> void:
	var landed := false
	for f in flights.duplicate():
		f["t"] = minf(1.0, f["t"] + delta / f["dur"])
		var p: float = f["t"]
		things[f["i"]]["pos"] = f["from"].lerp(f["to"], p) - Vector2(0.0, sin(p * PI) * f["arc"])
		if p >= 1.0:
			flights.erase(f)
			landed = true
	if landed and passage.is_empty():
		_store_layout()


## Geçit yolculuğu: kitaplığa süzülür (0..0.35), içeride kaybolur, 0.6'da
## öbür kitaplıktan fırlar. Kitaplıklar sırayla açılıp kapanır (door_open).
func _advance_passage(delta: float) -> void:
	var before: float = passage["t"]
	passage["t"] = before + delta / PASSAGE_SECONDS
	var i: int = passage["i"]
	var to: int = 1 - int(passage["from"])
	if before < 0.35 and passage["t"] >= 0.35:
		flights = flights.filter(func(f: Dictionary) -> bool: return f["i"] != i)
		things[i]["hidden"] = true
	if before < 0.6 and passage["t"] >= 0.6:
		things[i]["hidden"] = false
		things[i]["pos"] = door_feet(to)
		fly(i, door_feet(to) + Vector2(140.0 if to == 0 else -140.0, 0.0), FLY_SECONDS, 90.0)
		Sfx.play({"cat": "meow", "neighbor": "giggle"}.get(things[i]["kind"], "boing"))
	if passage["t"] >= 1.0:
		passage = {}
		if flights.is_empty():
			_store_layout()


## `i`. şeyi `k`. kitaplıktan geçide sokar.
func start_passage(i: int, k: int) -> void:
	passage = {"i": i, "from": k, "t": 0.0}
	fly(i, door_feet(k), FLY_SECONDS * 0.8, 60.0)
	Sfx.play("whoosh")


## Kitaplık ne kadar açık (0..1): giriş kapısı yolculuğun ilk yarısında,
## çıkış kapısı ikinci yarısında açılıp kapanır.
func door_open(k: int) -> float:
	if passage.is_empty():
		return 0.0
	var t: float = passage["t"]
	var a := 0.0 if k == passage["from"] else 0.45
	var u := (t - a) / 0.55
	if u < 0.0 or u > 1.0:
		return 0.0
	return clampf(minf(u, 1.0 - u) * 4.0, 0.0, 1.0)


## Geçide girebilecek, `world` noktasına en yakın ev sakini ya da kedi; yoksa -1.
func nearest_rider(world: Vector2) -> int:
	var best := -1
	for i in riders():
		if things[i].get("hidden", false):
			continue
		if best < 0 or world.distance_to(things[i]["pos"]) < world.distance_to(things[best]["pos"]):
			best = i
	return best


## Ağaç eve dokununca kedi sahanlığa zıplar; zaten oradaysa iner.
func _tree_tap() -> void:
	var cat := -1
	for i in things.size():
		if things[i]["kind"] == "cat":
			cat = i
	if cat < 0:
		return
	if on_tree(things[cat]["pos"]):
		fly(cat, Vector2(treehouse_x() + TREE_WIDTH * 0.65, GROUND), FLY_SECONDS * 1.3, 140.0)
	else:
		fly(cat, Vector2(treehouse_x() - TREE_WIDTH * 0.15, tree_floor()), FLY_SECONDS * 1.6, 220.0)
	Sfx.play("meow")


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


## `pos` ekran koordinatıdır.
func _press(pos: Vector2) -> void:
	idle = 0.0
	hint = ""
	if going_to != "" or rooms.is_empty():
		return
	if Doodles.home_hit(pos):
		go_home()
		return
	var w := to_world(pos)
	for i in range(things.size() - 1, -1, -1):
		if things[i].get("hidden", false) or flights.any(func(f: Dictionary) -> bool: return f["i"] == i):
			continue
		if hit_rect(things[i]).has_point(w):
			mode = Mode.PRESSED
			active = i
			press_pos = pos
			grab = things[i]["pos"] - w
			return
	if bulb_at(w) >= 0:
		_toggle_light(bulb_at(w))
		return
	if has_ball and w.distance_to(ball_pos()) <= BALL_RADIUS:
		party = not party
		Sfx.play("party" if party else "click")
		queue_redraw()
		return
	if busy():
		return
	if has_passage:
		for k in 2:
			if door_rect(k).grow(12.0).has_point(w):
				var rider := nearest_rider(door_feet(k))
				if rider >= 0:
					start_passage(rider, k)
				return
	if has_treehouse and treehouse_rect().has_point(w):
		_tree_tap()
		return
	if has_slide and _near_slide(w):
		slide_t = 0.0
		Sfx.play("wheee")
		queue_redraw()


## Mahalleye döner (ev düğmesi ya da Android geri tuşu). Düzen zaten kayıtlıdır.
func go_home() -> void:
	if going_to == "":
		going_to = Flow.TOWN
		Sfx.play("tap")
		get_tree().change_scene_to_file(going_to)


func _drag(pos: Vector2) -> void:
	if mode == Mode.PRESSED and pos.distance_to(press_pos) > DRAG_THRESHOLD:
		mode = Mode.DRAG
	if mode == Mode.DRAG:
		var bounds := world_bounds()
		things[active]["pos"] = (to_world(pos) + grab).clamp(bounds.position, bounds.end)
		queue_redraw()


func _release() -> void:
	if mode == Mode.PRESSED:
		# Lambanın önünde biri dursa da lambaya dokunmak ışığı açıp kapatır;
		# o kişiyi taşımak için sürüklemek yeter.
		var bulb := bulb_at(to_world(press_pos))
		if bulb >= 0:
			_toggle_light(bulb)
		else:
			things[active]["hop"] = HOP_SECONDS
			Sfx.play({"cat": "meow", "neighbor": "giggle"}.get(things[active]["kind"], "boing"))
			queue_redraw()
	elif mode == Mode.DRAG:
		var door := door_under(things[active]["pos"])
		if door >= 0 and things[active]["kind"] != "furniture" and not busy():
			start_passage(active, door)
		else:
			Sfx.play("pop")
			_store_layout()
		queue_redraw()
	mode = Mode.IDLE
	active = -1


# --- Görüş: dünya <-> ekran ---

func center_x() -> float:
	return get_viewport_rect().size.x / 2.0


## Ev, çatısı (en yüksek olan ağır çatı) ve kaydırağıyla ekrana sığacak ölçek.
func fit_scale() -> float:
	var vp := get_viewport_rect().size
	var house := house_rect()
	var half_width := slide_rect().end.x - center_x()  # sağda en uzağa kaydırak uzanır
	if has_treehouse:
		half_width = maxf(half_width, center_x() - treehouse_rect().position.x)  # solda ağaç ev
	var height := house.size.y + 11.0 + Doodles.roof_height(true, house.size.x + 80.0)
	return minf(1.0, minf((vp.x / 2.0 - 20.0) / half_width, (GROUND - 20.0) / height))


## Ekran = view_origin + dünya x view_scale.
func view_origin() -> Vector2:
	return Vector2(center_x(), GROUND) * (1.0 - view_scale)


func to_world(screen: Vector2) -> Vector2:
	return (screen - view_origin()) / view_scale


func to_screen(world: Vector2) -> Vector2:
	return view_origin() + world * view_scale


## Sürüklenen şeyin gidebileceği alan (dünya): ekranın içi, zeminin üstü.
func world_bounds() -> Rect2:
	var a := to_world(Vector2(40.0, 120.0))
	var b := to_world(Vector2(get_viewport_rect().size.x - 40.0, GROUND))
	return Rect2(a, b - a)


# --- Yerleşim (dünya) ---

func house_rect() -> Rect2:
	var size := Vector2(columns * ROOM.x, floors * ROOM.y)
	return Rect2(center_x() - size.x / 2.0, GROUND - size.y, size.x, size.y)


func room_rect(i: int) -> Rect2:
	var h := house_rect()
	@warning_ignore("integer_division")
	var row := i / columns
	return Rect2(h.position.x + (i % columns) * ROOM.x, h.end.y - (row + 1) * ROOM.y, ROOM.x, ROOM.y)


## Katın döşemesinin üst çizgisi; 0 = zemin kat.
func floor_line(row := 0) -> float:
	return GROUND - row * ROOM.y - FLOOR_THICK


## Odanın döşemesinin ortası.
func room_floor(i: int) -> Vector2:
	var r := room_rect(i)
	return Vector2(r.get_center().x, r.end.y - FLOOR_THICK)


## Bırakılan şeyin ineceği yükseklik: evin içinde ayağının altındaki ilk
## döşeme, ağaç evin sahanlığı, evin dışında çimen.
func rest_y(pos: Vector2) -> float:
	if has_treehouse and on_tree(pos):
		return tree_floor()
	var h := house_rect()
	if pos.x <= h.position.x or pos.x >= h.end.x:
		return GROUND
	var best := floor_line(0)
	for row in range(1, floors):
		if pos.y <= floor_line(row) + 1.0:
			best = floor_line(row)
	return best


func bulb_pos(i: int) -> Vector2:
	return Vector2(room_rect(i).get_center().x, room_rect(i).position.y + 70.0)


## Dünya noktasındaki lambanın odası; lamba yoksa -1.
func bulb_at(world: Vector2) -> int:
	for i in rooms.size():
		if world.distance_to(bulb_pos(i)) <= BULB_RADIUS / view_scale:
			return i
	return -1


func _toggle_light(i: int) -> void:
	lights[i] = not lights[i]
	Sfx.play("click")
	_store_layout()
	queue_redraw()


## Disko topu evin sağ üstünde, kaydırağın üstünde asılıdır (sol ağaç evindir).
func ball_pos() -> Vector2:
	var h := house_rect()
	return Vector2(h.end.x + 180.0, h.position.y - 270.0)


## Ağaç evin gövdesinin x'i: evin solunda, rampa varsa rampanın da solunda.
func treehouse_x() -> float:
	return house_rect().position.x - (300.0 if has_ramp else 0.0) - TREE_GAP - TREE_WIDTH / 2.0


## Ağaç evin bütün resmi (dokunma alanı).
func treehouse_rect() -> Rect2:
	var height := TREE_WIDTH * Doodles.TREE_HEIGHT
	return Rect2(treehouse_x() - TREE_WIDTH / 2.0, GROUND - height, TREE_WIDTH, height)


## Sahanlığın üst çizgisi.
func tree_floor() -> float:
	return GROUND - TREE_WIDTH * Doodles.TREE_FLOOR


## Nokta sahanlığın üstünde mi (bırakılınca oraya iner mi)?
func on_tree(pos: Vector2) -> bool:
	return absf(pos.x - treehouse_x()) <= TREE_WIDTH * 0.45 and pos.y <= tree_floor() + 1.0


## Gizli geçidin `k`. kitaplığı: 0 = ilk odanın sol duvarı, 1 = son odanın sağ duvarı.
func door_rect(k: int) -> Rect2:
	var r := room_rect(0 if k == 0 else rooms.size() - 1)
	var x := r.position.x + DOOR_INSET if k == 0 else r.end.x - DOOR_INSET - DOOR.x
	return Rect2(x, r.end.y - FLOOR_THICK - DOOR.y, DOOR.x, DOOR.y)


func door_feet(k: int) -> Vector2:
	var r := door_rect(k)
	return Vector2(r.get_center().x, r.end.y)


## Ayak noktası bir kitaplığın önündeyse o kitaplık; değilse -1.
func door_under(feet: Vector2) -> int:
	if not has_passage:
		return -1
	for k in 2:
		var r := door_rect(k).grow(30.0)
		if r.has_point(feet) or r.has_point(feet - Vector2(0.0, 60.0)):
			return k
	return -1


## Ekran koordinatı: düğme görüşle birlikte küçülmez.
func home_pos() -> Vector2:
	return Doodles.home_pos()


## Kaydırak görselinin yeri: direği evin sağ duvarına yaslanır. Çok katlı evde
## zemin katın tavanından, yani üst katın döşemesinden başlar.
func slide_rect() -> Rect2:
	var size := Vector2(SLIDE_HEIGHT * slide_tex.get_width() / slide_tex.get_height(), SLIDE_HEIGHT)
	return Rect2(house_rect().end.x - 6.0, GROUND - size.y + 6.0, size.x, size.y)


## Kayışın başı ve sonu: görseldeki oluğun üst ucu ve yerdeki dudağı.
func slide_top() -> Vector2:
	var r := slide_rect()
	return r.position + r.size * Vector2(0.27, 0.13)


func slide_bottom() -> Vector2:
	var r := slide_rect()
	return Vector2(r.position.x + r.size.x * 0.8, GROUND)


func _near_slide(world: Vector2) -> bool:
	var closest := Geometry2D.get_closest_point_to_segment(world, slide_top(), slide_bottom())
	return world.distance_to(closest) <= 80.0


## Kayma sırası (things indeksleri): önce ev sakinleri, en sonda kedi.
func riders() -> Array[int]:
	var result: Array[int] = []
	for kind: String in ["neighbor", "cat"]:
		for i in things.size():
			if things[i]["kind"] == kind:
				result.append(i)
	return result


## `k`. kayanın yere indikten sonra duracağı yer. Sağda yer varsa ilk inen en
## uzağa yürür; yoksa sonrakiler kaydırağın önüne, sola dizilir.
func landing(k: int, count: int) -> Vector2:
	var bottom := slide_bottom()
	if bottom.x + (count - 1) * LAND_GAP <= world_bounds().end.x - 40.0:
		return bottom + Vector2((count - 1 - k) * LAND_GAP, 0.0)
	return bottom - Vector2(k * LAND_GAP, 0.0)


## Kayışın `p` (0..1) anındaki yer: önce oluk boyunca, sonra duracağı yere.
func slide_point(k: int, count: int, p: float) -> Vector2:
	if p < 0.8:
		return slide_top().lerp(slide_bottom(), ease(p / 0.8, 1.6))
	return slide_bottom().lerp(landing(k, count), (p - 0.8) / 0.2)


func thing_rect(thing: Dictionary) -> Rect2:
	var p: Vector2 = thing["pos"]
	match thing["kind"]:
		"neighbor":
			var texture: Texture2D = thing["tex"]
			var height: float = thing["height"]
			var width := height * texture.get_width() / texture.get_height()
			return Rect2(p + Vector2(-width / 2.0, -height), Vector2(width, height))
		"cat":
			return Rect2(p + Vector2(-65, -110), Vector2(130, 120))
	return Rect2(p + Vector2(-70, -110), Vector2(140, 120))


## Dokunma alanı: görüş küçülse de ekranda MIN_TOUCH'tan küçük olmaz.
func hit_rect(thing: Dictionary) -> Rect2:
	var r := thing_rect(thing)
	var need := MIN_TOUCH / view_scale
	var pad := Vector2(maxf(0.0, need - r.size.x), maxf(0.0, need - r.size.y)) / 2.0
	return r.grow_individual(pad.x, pad.y, pad.x, pad.y)


# --- Çizim ---

## Çizimi dünya koordinatına geçirir; `at` ve `rot` verilirse o noktaya taşır.
func _world(at := Vector2.ZERO, rot := 0.0) -> void:
	draw_set_transform(view_origin() + at * view_scale, rot, Vector2(view_scale, view_scale))


func _draw() -> void:
	if rooms.is_empty():
		return
	var vp := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, vp), SKY.lightened(0.35))
	draw_rect(Rect2(0, GROUND, vp.x, vp.y - GROUND), OLIVE)
	var h := house_rect()

	_world()
	if has_ramp:
		var ramp_size := Vector2(ramp_tex.get_width(), ramp_tex.get_height()) * (300.0 / ramp_tex.get_width())
		draw_texture_rect(ramp_tex, Rect2(h.position.x - 300.0, GROUND - ramp_size.y + 8.0, 300.0, ramp_size.y), false)
	if has_slide:
		draw_texture_rect(slide_tex, slide_rect(), false)
	if has_treehouse:
		_world(Vector2(treehouse_x(), GROUND), wiggle("treehouse") * 0.05)
		Doodles.treehouse(self, TREE_WIDTH)
		_world()

	for i in rooms.size():
		var r := room_rect(i)
		draw_rect(r, CREAM)
		draw_rect(Rect2(r.position.x, r.end.y - FLOOR_THICK, r.size.x, FLOOR_THICK), Doodles.SIMIT)
	if has_passage:
		for k in 2:
			Doodles.bookcase(self, door_rect(k), maxf(door_open(k), absf(wiggle("passage")) * 0.35), k == 0)
	for thing in things:
		_draw_thing(thing)
	for i in rooms.size():
		var r := room_rect(i)
		# Lamba en önde asılıdır: altında biri dursa da görünür ve dokunulur.
		Doodles.sprite(self, bulb_on if lights[i] else bulb_off, bulb_pos(i) + Vector2(0, 50), 100.0)
		if not lights[i]:
			draw_rect(r, Color(INK, 0.5))  # karanlık oda
		elif party:
			draw_rect(r, Color(PARTY[(i + int(time * 4.0)) % PARTY.size()], 0.3))
		draw_rect(r, BRICK, false, 22.0)
		draw_rect(r.grow(11.0), INK, false, 6.0)
	_world(Vector2(center_x(), h.position.y - 11.0))
	Doodles.roof(self, heavy, h.size.x + 80.0)
	_world()

	if has_ball:
		var b := ball_pos()
		draw_line(Vector2(b.x, to_world(Vector2.ZERO).y - 20.0), b - Vector2(0, 110), Doodles.CONCRETE, 8.0)
		_world(b, sin(time * 3.0) * 0.15 if party else wiggle("ball") * 0.3)
		Doodles.sprite(self, ball_tex, Vector2(0, 130), 260.0)

	Doodles.home_button(self)  # ekran koordinatında; görüşle küçülmez


func _draw_thing(thing: Dictionary) -> void:
	if thing.get("hidden", false):
		return
	var p: Vector2 = thing["pos"] - Vector2(0, sin(thing["hop"] / HOP_SECONDS * PI) * 50.0)
	match thing["kind"]:
		"neighbor":
			Doodles.sprite(self, thing["tex"], p, thing["height"])
		"cat":
			Doodles.cat(self, p - Vector2(0, 52), false, time)
		_:
			_world(p - Vector2(0, 48))
			Doodles.furniture(self, thing["type"], 120.0)
			_world()
