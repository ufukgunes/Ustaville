class_name Doodles
extends RefCounted
## Geçici, kodla çizilen ortak figürler (kedi, çırak düğmesi, kıvılcım).
## Onaylı görseller oyuna girince bunların yerini sprite'lar alır.

const CREAM := Color("FFF6E9")
const SIMIT := Color("C98A4B")
const TOMATO := Color("E5624B")
const SUNFLOWER := Color("F4C95D")
const INK := Color("3D2E2A")
const BRICK := Color("B5553C")
const CONCRETE := Color("A9A39A")
const HELPER_RADIUS := 90.0
const DESIGN_HEIGHT := 1080.0  # sahnelerin tasarlandığı ekran yüksekliği
## Mahalleye dönüş düğmesi her ekranda aynı yerdedir (ekran koordinatı).
const HOME_POS := Vector2(100.0, 100.0)
const HOME_RADIUS := 62.0
const ROOM_COLORS := {
	"bedroom": Color("7A5C8E"),
	"kitchen": Color("F4C95D"),
	"bath": Color("8CC7E0"),
	"living": Color("E5624B"),
}


static var _textures: Dictionary = {}


## Önbellekteki dokuları bırakır. Yalnızca test bitiminde çağrılır: oyunda
## önbellek bilerek tutulur (yukarıdaki açıklamaya bak).
static func clear_cache() -> void:
	_textures.clear()


## res://assets/<ad>.png dokusu. Dokular burada saklanır: çizim komutu yalnızca
## kimliği tuttuğu için, referansı bırakılan doku ekrana gelmeden silinir.
static func tex(name: String) -> Texture2D:
	if not _textures.has(name):
		_textures[name] = load("res://assets/%s.png" % name)
	return _textures[name]


## Onaylı görseli, alt-ortası `feet` noktasına gelecek ve `height` yüksekliğinde
## olacak şekilde çizer. Çizilen dikdörtgeni döndürür (dokunma alanı için).
static func sprite(canvas: CanvasItem, texture: Texture2D, feet: Vector2, height: float) -> Rect2:
	var size := Vector2(texture.get_width(), texture.get_height()) * (height / texture.get_height())
	var rect := Rect2(feet - Vector2(size.x / 2.0, size.y), size)
	canvas.draw_texture_rect(texture, rect, false)
	return rect


## `sprite` gibi, ama görseli `box` kutusuna sığan en büyük boyda çizer.
## Geniş grup görselleri (aile) tek kişilik görsellerle aynı yere sığsın diye.
static func sprite_fit(canvas: CanvasItem, texture: Texture2D, feet: Vector2, box: Vector2) -> Rect2:
	return sprite(canvas, texture, feet, minf(box.y, box.x * texture.get_height() / texture.get_width()))


## Oda türüne göre tek bir mobilya (yatak, ocak, küvet, koltuk); (0,0)'da ortalı.
static func furniture(canvas: CanvasItem, type: String, s: float) -> void:
	var body := Rect2(-s / 2.0, -s * 0.4, s, s * 0.8)
	canvas.draw_rect(body, ROOM_COLORS.get(type, SIMIT))
	canvas.draw_rect(body, INK, false, 4.0)
	match type:
		"bedroom":  # yatak: yastık
			canvas.draw_rect(Rect2(-s * 0.4, -s * 0.3, s * 0.3, s * 0.6), CREAM)
		"kitchen":  # ocak: iki göz
			canvas.draw_circle(Vector2(-s * 0.2, 0), s * 0.13, INK)
			canvas.draw_circle(Vector2(s * 0.2, 0), s * 0.13, INK)
		"bath":  # küvet: su
			canvas.draw_circle(Vector2.ZERO, s * 0.25, CREAM)
		_:  # koltuk: minder
			canvas.draw_rect(Rect2(-s * 0.3, -s * 0.1, s * 0.6, s * 0.35), CREAM)


## Ağaç ev (ödül): gövdenin dibi (0,0)'da, `s` genişliğinde. Yüksekliği ~1.55 s.
## Sahanlığın üstü TREE_FLOOR x s yukarıdadır; oraya bırakılan orada kalır.
const TREE_FLOOR := 0.9
const TREE_HEIGHT := 1.55

static func treehouse(canvas: CanvasItem, s: float) -> void:
	var olive := Color("8DB36B")
	var bark := SIMIT.darkened(0.3)
	for leaf: Vector3 in [Vector3(-0.3, -1.12, 0.26), Vector3(0.3, -1.1, 0.26), Vector3(0.0, -1.27, 0.3), Vector3(-0.1, -0.98, 0.2)]:
		canvas.draw_circle(Vector2(leaf.x, leaf.y) * s, leaf.z * s + 5.0, INK)
		canvas.draw_circle(Vector2(leaf.x, leaf.y) * s, leaf.z * s, olive)
	var trunk := Rect2(-0.08 * s, -TREE_FLOOR * s, 0.16 * s, TREE_FLOOR * s)
	canvas.draw_rect(trunk, bark)
	canvas.draw_rect(trunk, INK, false, 4.0)
	canvas.draw_line(Vector2(0.06, -0.55) * s, Vector2(0.24, -0.72) * s, INK, 0.05 * s + 6.0)
	canvas.draw_line(Vector2(0.06, -0.55) * s, Vector2(0.24, -0.72) * s, bark, 0.05 * s)
	# Sahanlık ve ip merdiven
	var deck := Rect2(-0.45 * s, -TREE_FLOOR * s, 0.9 * s, 0.06 * s)
	for x: float in [0.3, 0.4]:
		canvas.draw_line(Vector2(x, -TREE_FLOOR + 0.06) * s, Vector2(x, 0.0) * s, SIMIT, 5.0)
	for k in 6:
		var y := (-TREE_FLOOR + 0.18 + k * 0.13) * s
		canvas.draw_line(Vector2(0.3 * s, y), Vector2(0.4 * s, y), SIMIT, 5.0)
	# Kulübe: tahta duvar, yuvarlak pencere, sarı çatı
	var hut := Rect2(-0.3 * s, -(TREE_FLOOR + 0.34) * s, 0.6 * s, 0.34 * s)
	canvas.draw_rect(hut, SIMIT.lightened(0.15))
	for k in range(1, 4):
		var y := hut.position.y + hut.size.y * k / 4.0
		canvas.draw_line(Vector2(hut.position.x, y), Vector2(hut.end.x, y), SIMIT.darkened(0.15), 3.0)
	canvas.draw_rect(hut, INK, false, 4.0)
	canvas.draw_circle(hut.get_center() + Vector2(0.1 * s, 0.0), 0.07 * s + 4.0, INK)
	canvas.draw_circle(hut.get_center() + Vector2(0.1 * s, 0.0), 0.07 * s, Color("8CC7E0"))
	var roof_pts := PackedVector2Array([Vector2(-0.38 * s, hut.position.y), Vector2(0.38 * s, hut.position.y), Vector2(0.0, hut.position.y - 0.22 * s)])
	canvas.draw_colored_polygon(roof_pts, SUNFLOWER)
	roof_pts.append(roof_pts[0])
	canvas.draw_polyline(roof_pts, INK, 4.0)
	canvas.draw_rect(deck, SIMIT)
	canvas.draw_rect(deck, INK, false, 4.0)


## Gizli geçidin kitaplığı (ödül). `rect` kapalı kitaplığın yeri; `open` 0..1
## arasında menteşesi üstünde döner ve arkasındaki karanlık geçit görünür.
static func bookcase(canvas: CanvasItem, rect: Rect2, open: float, hinge_left: bool) -> void:
	if open > 0.0:
		canvas.draw_rect(rect, INK)
		canvas.draw_circle(rect.get_center() + Vector2(0, -rect.size.y * 0.15), rect.size.x * 0.12, SUNFLOWER)  # içeride bir göz kırpan ışık
	var w := rect.size.x * (1.0 - 0.8 * clampf(open, 0.0, 1.0))
	var panel := Rect2(rect.position.x if hinge_left else rect.end.x - w, rect.position.y, w, rect.size.y)
	canvas.draw_rect(panel, SIMIT)
	var books: Array[Color] = [TOMATO, Color("8CC7E0"), SUNFLOWER, Color("7A5C8E"), Color("8DB36B")]
	var shelf_h := panel.size.y / 4.0
	for row in 4:
		var y := panel.position.y + row * shelf_h
		for b in 4:
			var bw := panel.size.x * 0.8 / 4.0
			var bh := shelf_h * (0.6 + 0.12 * ((row + b) % 3))
			canvas.draw_rect(Rect2(panel.position.x + panel.size.x * 0.1 + b * bw, y + shelf_h - bh, bw - 2.0, bh - 4.0), books[(row * 2 + b) % books.size()])
		canvas.draw_line(Vector2(panel.position.x, y + shelf_h), Vector2(panel.end.x, y + shelf_h), INK, 4.0)
	canvas.draw_rect(panel, INK, false, 5.0)


## Tabanı (0,0)'da ortalanmış çatı; yüksekliği görselin oranından gelir.
static func roof(canvas: CanvasItem, heavy: bool, width: float) -> void:
	canvas.draw_texture_rect(tex("roof_heavy" if heavy else "roof_light"),
			Rect2(-width / 2.0, -roof_height(heavy, width), width, roof_height(heavy, width)), false)


static func roof_height(heavy: bool, width: float) -> float:
	var texture := tex("roof_heavy" if heavy else "roof_light")
	return width * texture.get_height() / texture.get_width()

## Yuvarlak düğme zemini; `icon` çizimi çağıran tarafa kalır.
static func button(canvas: CanvasItem, pos: Vector2, radius: float, color: Color) -> void:
	canvas.draw_circle(pos + Vector2(0, 6), radius, INK)
	canvas.draw_circle(pos, radius, color)
	canvas.draw_arc(pos, radius, 0.0, TAU, 40, INK, 6.0)


## Uzun ekranlarda (tablet) görüntü alanı 1080'den yüksektir. Sabit yükseklikle
## tasarlanmış sahne yukarı yapışmasın diye dikeyde ortalanır. Bunu kullanan
## sahne dokunuşları `to_local` ile kendi koordinatına çevirir.
static func center_tall(scene: Node2D) -> void:
	scene.position.y = maxf(0.0, (scene.get_viewport_rect().size.y - DESIGN_HEIGHT) / 2.0)


## Çentik / kamera deliği payları, sahne biriminde: x sol, y üst, z sağ, w alt.
## Güvenli alan fiziksel ekran pikseliyle gelir; pencere konumu çıkarılıp
## görüntü alanı ölçeğine çevrilir. Yalnızca mobilde: masaüstünde güvenli alan
## pencereye değil ekrana (görev çubuğu, ikinci monitör) göredir, sıfır döner.
static func safe_margins() -> Vector4:
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var tree := Engine.get_main_loop() as SceneTree
	var win := Vector2(DisplayServer.window_get_size())
	if tree == null or win.x <= 0.0 or win.y <= 0.0:
		return Vector4.ZERO
	var safe := Rect2(DisplayServer.get_display_safe_area())
	safe.position -= Vector2(DisplayServer.window_get_position())
	var k := tree.root.get_visible_rect().size.x / win.x
	return Vector4(
		maxf(0.0, safe.position.x), maxf(0.0, safe.position.y),
		maxf(0.0, win.x - safe.end.x), maxf(0.0, win.y - safe.end.y)) * k


## Ev düğmesinin ekran konumu: sol üst köşe, çentik varsa onun yanında.
static func home_pos() -> Vector2:
	var m := safe_margins()
	return HOME_POS + Vector2(m.x, m.y)


## Mahalleye dönüş düğmesi: krem zeminde küçük bir ev. Sahne kaydırılmış olsa da
## (center_tall) ekranın sol üst köşesinde durur. Çizimden sonra transform sıfırdır.
static func home_button(canvas: CanvasItem) -> void:
	var screen := canvas.get_global_transform().affine_inverse()
	canvas.draw_set_transform_matrix(screen)
	var pos := home_pos()
	button(canvas, pos, HOME_RADIUS, CREAM)
	canvas.draw_rect(Rect2(pos + Vector2(-22, -4), Vector2(44, 30)), BRICK)
	canvas.draw_set_transform_matrix(screen.translated_local(pos + Vector2(0, -4)))
	roof(canvas, false, 70.0)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## `pos` ekran koordinatıdır (kaydırılmış sahnede `to_global` ile çevrilir).
static func home_hit(pos: Vector2) -> bool:
	return pos.distance_to(home_pos()) <= HOME_RADIUS


## Komşunun kedisi; `c` gövdesinin ortasıdır. Kızınca tüyleri kabarır ve titrer.
static func cat(canvas: CanvasItem, c: Vector2, angry: bool, time: float) -> void:
	if angry:
		c.x += sin(time * 40.0) * 5.0
		for k in 14:
			var dir := Vector2.from_angle(k * TAU / 14.0)
			canvas.draw_line(c + dir * 48.0, c + dir * (72.0 + 8.0 * sin(time * 30.0 + k)), SIMIT.darkened(0.2), 7.0)
	sprite(canvas, tex("cat"), c + Vector2(0, 52), 116.0 if angry else 104.0)

## Çırağın "Ben yapayım mı?" düğmesi: parlayan zeminde zıplayan çırak.
static func helper(canvas: CanvasItem, pos: Vector2, time: float) -> void:
	canvas.draw_circle(pos, HELPER_RADIUS, Color(SUNFLOWER, 0.45 + 0.2 * sin(time * 5.0)))
	sprite(canvas, tex("cirak"), pos + Vector2(0, 120.0 - absf(sin(time * 4.0)) * 24.0), 240.0)

## Zararsız kıvılcım: `t` 0'dan 1'e giderken büyüyüp söner.
static func spark(canvas: CanvasItem, pos: Vector2, t: float) -> void:
	var color := Color(SUNFLOWER, 1.0 - t)
	for k in 8:
		var dir := Vector2.from_angle(k * TAU / 8.0 + t * 2.0)
		canvas.draw_line(pos + dir * (10.0 + 30.0 * t), pos + dir * (28.0 + 50.0 * t), color, 7.0)
