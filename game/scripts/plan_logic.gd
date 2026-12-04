class_name PlanLogic
extends RefCounted
## Plan bulmacasının kuralları (CLAUDE.md §8.2). Durum tutmaz, çizim yapmaz.
##
## Odalar arsa koordinatında Rect2i'dir: (0,0) arsanın sol üst karesi.
## Arsanın dışına taşan kareler komşunun bahçesindedir.


static func area(r: Rect2i) -> int:
	return r.size.x * r.size.y


## Odanın arsa dışında kalan kare sayısı.
static func overflow_cells(r: Rect2i, plot: Vector2i) -> int:
	return area(r) - area(r.intersection(Rect2i(Vector2i.ZERO, plot)))


static func overlaps_any(index: int, rects: Array[Rect2i]) -> bool:
	for i in rects.size():
		if i != index and rects[i].intersects(rects[index]):
			return true
	return false


## Oda arsanın içinde ve mobilyası sığacak kadar büyük mü?
static func room_ok(r: Rect2i, min_cells: int, plot: Vector2i) -> bool:
	return overflow_cells(r, plot) == 0 and area(r) >= min_cells


static func is_solved(rects: Array[Rect2i], mins: Array[int], plot: Vector2i) -> bool:
	for i in rects.size():
		if not room_ok(rects[i], mins[i], plot) or overlaps_any(i, rects):
			return false
	return true


## Köşeden çekerek boyutlandırma. `anchor` sabit kalan karşı köşe, `corner`
## parmağın altındaki köşe (ikisi de kare köşesi koordinatında), `dir` çekilen
## köşenin anchor'a göre yönü (her eksende -1 ya da +1). Oda en az 1x1 kalır.
static func resize(anchor: Vector2i, corner: Vector2i, dir: Vector2i) -> Rect2i:
	var size := Vector2i(
		maxi(1, (corner.x - anchor.x) * dir.x),
		maxi(1, (corner.y - anchor.y) * dir.y))
	var pos := Vector2i(
		anchor.x if dir.x > 0 else anchor.x - size.x,
		anchor.y if dir.y > 0 else anchor.y - size.y)
	return Rect2i(pos, size)


## Başlangıç: arsaya serpiştirilmiş 1x1 odalar (mobilyalar taşar).
static func start_layout(count: int, plot: Vector2i) -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	var x := 1
	var y := 1
	for i in count:
		if x >= plot.x:
			x = 1
			y += 2
		result.append(Rect2i(mini(x, plot.x - 1), mini(y, plot.y - 1), 1, 1))
		x += 3
	return result


## Yarım kalan yerleşimi kayda yazılacak biçime çevirir: [[x, y, en, boy], ...].
static func layout_to(rects: Array[Rect2i]) -> Array:
	var result: Array = []
	for r in rects:
		result.append([r.position.x, r.position.y, r.size.x, r.size.y])
	return result


## Kayıttaki yarım yerleşimi odalara çevirir. Bu eve uymuyorsa (oda sayısı
## farklı, bir oda `bounds` dışında ya da odalar üst üste) boş dizi döner ve
## bulmaca baştan başlar.
static func layout_from(value: Variant, count: int, bounds: Rect2i) -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	if typeof(value) != TYPE_ARRAY or value.size() != count:
		return result
	for item: Variant in value:
		if typeof(item) != TYPE_ARRAY or item.size() != 4:
			return []
		for n: Variant in item:
			if typeof(n) != TYPE_INT and typeof(n) != TYPE_FLOAT:
				return []
		var r := Rect2i(int(item[0]), int(item[1]), int(item[2]), int(item[3]))
		if r.size.x < 1 or r.size.y < 1 or not bounds.encloses(r):
			return []
		result.append(r)
	for i in result.size():
		if overlaps_any(i, result):
			return []
	return result


## Çırağın yerleşimi: odaları sol üstten başlayıp yan yana dizer.
## Sığdıramazsa boş dizi döner.
static func auto_layout(mins: Array[int], plot: Vector2i) -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	var x := 0
	var y := 0
	var row_height := 0
	for m in mins:
		var w := mini(ceili(sqrt(float(m))), plot.x)
		var h := ceili(float(m) / w)
		if x + w > plot.x:
			x = 0
			y += row_height
			row_height = 0
		if y + h > plot.y:
			return []
		result.append(Rect2i(x, y, w, h))
		x += w
		row_height = maxi(row_height, h)
	return result
