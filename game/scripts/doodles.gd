class_name Doodles
extends RefCounted
## Geçici, kodla çizilen ortak figürler (kedi, çırak düğmesi, kıvılcım).
## Onaylı görseller oyuna girince bunların yerini sprite'lar alır.

const CREAM := Color("FFF6E9")
const SIMIT := Color("C98A4B")
const TOMATO := Color("E5624B")
const SUNFLOWER := Color("F4C95D")
const INK := Color("3D2E2A")
const HELPER_RADIUS := 90.0


## Komşunun kedisi. Kızınca tüyleri kabarır ve titrer.
static func cat(canvas: CanvasItem, c: Vector2, angry: bool, time: float) -> void:
	if angry:
		c.x += sin(time * 40.0) * 4.0
		for k in 10:
			var dir := Vector2.from_angle(k * TAU / 10.0)
			canvas.draw_line(c + dir * 38.0, c + dir * 54.0, SIMIT.darkened(0.2), 6.0)
	canvas.draw_colored_polygon([c + Vector2(-34, -18), c + Vector2(-26, -52), c + Vector2(-6, -30)], SIMIT)
	canvas.draw_colored_polygon([c + Vector2(34, -18), c + Vector2(26, -52), c + Vector2(6, -30)], SIMIT)
	canvas.draw_circle(c, 38.0, SIMIT)
	canvas.draw_arc(c, 38.0, 0.0, TAU, 32, INK, 5.0)
	canvas.draw_circle(c + Vector2(-13, -4), 5.0, INK)
	canvas.draw_circle(c + Vector2(13, -4), 5.0, INK)
	if angry:
		canvas.draw_line(c + Vector2(-24, -20), c + Vector2(-6, -12), INK, 5.0)
		canvas.draw_line(c + Vector2(24, -20), c + Vector2(6, -12), INK, 5.0)
		canvas.draw_arc(c + Vector2(0, 22), 9.0, PI, TAU, 12, INK, 4.0)
	else:
		canvas.draw_arc(c + Vector2(0, 8), 9.0, 0.0, PI, 12, INK, 4.0)


## Çırağın "Ben yapayım mı?" düğmesi: zıplayan yüz, yamuk kask.
static func helper(canvas: CanvasItem, pos: Vector2, time: float) -> void:
	var p := pos - Vector2(0, absf(sin(time * 4.0)) * 24.0)
	canvas.draw_circle(p, 72.0, CREAM)
	canvas.draw_arc(p, 72.0, 0.0, TAU, 40, INK, 6.0)
	canvas.draw_circle(p + Vector2(-22, 0), 7.0, INK)
	canvas.draw_circle(p + Vector2(22, 0), 7.0, INK)
	canvas.draw_arc(p + Vector2(0, 18), 22.0, 0.2, PI - 0.2, 16, INK, 5.0)
	canvas.draw_set_transform(p + Vector2(10, -58), 0.35, Vector2.ONE)
	canvas.draw_rect(Rect2(-62, -34, 124, 44), TOMATO)
	canvas.draw_rect(Rect2(-62, -34, 124, 44), INK, false, 6.0)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Zararsız kıvılcım: `t` 0'dan 1'e giderken büyüyüp söner.
static func spark(canvas: CanvasItem, pos: Vector2, t: float) -> void:
	var color := Color(SUNFLOWER, 1.0 - t)
	for k in 8:
		var dir := Vector2.from_angle(k * TAU / 8.0 + t * 2.0)
		canvas.draw_line(pos + dir * (10.0 + 30.0 * t), pos + dir * (28.0 + 50.0 * t), color, 7.0)
