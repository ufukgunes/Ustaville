class_name QuakeLogic
extends RefCounted
## Deprem Masası'nın kuralları (CLAUDE.md §8.4). Durum tutmaz, rastgelelik yok:
## aynı yerleşim her zaman aynı sonucu verir.
##
## Ev, katlar halinde dizilmiş bölmelerden oluşur; her bölmeye bir çapraz destek
## konabilir. `braces` düz bir dizidir: önce zemin kat (soldan sağa), sonra üst
## katlar. `columns` bir kattaki bölme sayısıdır; 0 verilirse ev tek katlıdır.
##   katın dayanımı = 2 x o kattaki destek + 1 (destekler simetrik dizilmişse)
##   katın yükü     = çatı ağırlığı (hafif 1, ağır 2) + üstündeki kat sayısı
##   zorlanma       = sarsıntı şiddeti x katın yükü
## Herhangi bir katın dayanımı zorlanmadan azsa ev o şiddette çöker.

const BRACE_STRENGTH := 2
const SYMMETRY_BONUS := 1
const LIGHT_WEIGHT := 1
const HEAVY_WEIGHT := 2


static func count(braces: Array[bool]) -> int:
	return braces.count(true)


## Kayıttaki yarım yerleşimin ({"braces": [...], "heavy": bool}) destekleri.
## Bu eve uymuyorsa (bölme sayısı farklı ya da eldekinden çok destek) boş dizi.
static func braces_from(saved: Variant, bays: int, budget: int) -> Array[bool]:
	var result: Array[bool] = []
	if typeof(saved) != TYPE_DICTIONARY or typeof(saved.get("braces")) != TYPE_ARRAY \
			or saved["braces"].size() != bays:
		return result
	for brace: Variant in saved["braces"]:
		result.append(typeof(brace) == TYPE_BOOL and brace)
	if count(result) > budget:
		result.clear()
	return result


## Bölmeleri katlara ayırır; ilk satır zemin kattır.
static func floor_rows(braces: Array[bool], columns := 0) -> Array[Array]:
	var rows: Array[Array] = []
	var per_floor := columns if columns > 0 else braces.size()
	if per_floor == 0:
		return rows
	for start in range(0, braces.size(), per_floor):
		var row: Array[bool] = []
		row.assign(braces.slice(start, start + per_floor))
		rows.append(row)
	return rows


## Bir kattaki destekler ortaya göre ayna gibi mi dizilmiş? Desteksiz kat simetrik sayılmaz.
static func is_symmetric(row: Array[bool]) -> bool:
	if count(row) == 0:
		return false
	for i in row.size():
		if row[i] != row[row.size() - 1 - i]:
			return false
	return true


## Tek bir katın dayanımı.
static func strength(row: Array[bool]) -> int:
	return BRACE_STRENGTH * count(row) + (SYMMETRY_BONUS if is_symmetric(row) else 0)


## Katın taşıdığı yük: çatı ve üstündeki katlar. `floor` 0 = zemin kat.
static func load_on(floor: int, floors: int, heavy: bool) -> int:
	return (HEAVY_WEIGHT if heavy else LIGHT_WEIGHT) + (floors - 1 - floor)


## Tek katlı evde verilen şiddetin zorlaması (çatı ağırlığı x şiddet).
static func demand(level: int, heavy: bool) -> int:
	return level * load_on(0, 1, heavy)


## Verilen şiddette dayanamayan kat (açığı en büyük olan); hepsi dayanıyorsa -1.
static func weak_floor(braces: Array[bool], heavy: bool, level: int, columns := 0) -> int:
	var rows := floor_rows(braces, columns)
	var worst := -1
	var worst_gap := 0
	for f in rows.size():
		var row: Array[bool] = []
		row.assign(rows[f])
		var gap := level * load_on(f, rows.size(), heavy) - strength(row)
		if gap > worst_gap:
			worst = f
			worst_gap = gap
	return worst


## Evin çöktüğü şiddet (1..levels); 0 = bütün şiddetlerde ayakta kalır.
static func fail_level(braces: Array[bool], heavy: bool, levels: int, columns := 0) -> int:
	for level in range(1, levels + 1):
		if weak_floor(braces, heavy, level, columns) >= 0:
			return level
	return 0


## Verilen çatıyla, en az destekle ayakta kalan yerleşim; yoksa boş dizi.
static func best_braces(bays: int, budget: int, levels: int, heavy: bool, columns := 0) -> Array[bool]:
	for wanted in range(0, mini(budget, bays) + 1):
		for mask in (1 << bays):
			var braces: Array[bool] = []
			for i in bays:
				braces.append(mask & (1 << i) != 0)
			if count(braces) == wanted and fail_level(braces, heavy, levels, columns) == 0:
				return braces
	return []


## Çırağın çözümü: önce hafif çatı denenir.
## {"braces": Array[bool], "heavy": bool} ya da çözüm yoksa {}.
static func auto_solution(bays: int, budget: int, levels: int, columns := 0) -> Dictionary:
	for heavy: bool in [false, true]:
		var braces := best_braces(bays, budget, levels, heavy, columns)
		if not braces.is_empty():
			return {"braces": braces, "heavy": heavy}
	return {}


## Katların ihtiyacının ne kadarı karşılanmış? Bir katın fazlası başka katın
## eksiğini kapatmaz; ipucu bu yüzden en çok işe yarayan bölmeyi bulabilir.
static func coverage(braces: Array[bool], heavy: bool, levels: int, columns := 0) -> int:
	var rows := floor_rows(braces, columns)
	var total := 0
	for f in rows.size():
		var row: Array[bool] = []
		row.assign(rows[f])
		total += mini(strength(row), levels * load_on(f, rows.size(), heavy))
	return total


## Çöken ev için ustanın ipucu: {"bay": i} = şu bölmeye destek koy,
## {"roof": "light"} = hafif çatıyı dene, {} = ev zaten sağlam ya da çare yok.
static func hint(braces: Array[bool], heavy: bool, levels: int, budget: int, columns := 0) -> Dictionary:
	if fail_level(braces, heavy, levels, columns) == 0:
		return {}
	# Ağır çatı bu evde eldeki desteklerle hiç taşınamıyorsa önce çatı değişmeli.
	if heavy and best_braces(braces.size(), budget, levels, true, columns).is_empty():
		return {"roof": "light"}
	if count(braces) < budget:
		var best := -1
		var best_cover := -1
		for i in braces.size():
			if not braces[i]:
				var trial := braces.duplicate()
				trial[i] = true
				var cover := coverage(trial, heavy, levels, columns)
				if cover > best_cover:
					best = i
					best_cover = cover
		if best >= 0:
			return {"bay": best}
	if heavy:
		return {"roof": "light"}
	var target := best_braces(braces.size(), budget, levels, false, columns)
	for i in target.size():
		if target[i] and not braces[i]:
			return {"bay": i}
	return {}
