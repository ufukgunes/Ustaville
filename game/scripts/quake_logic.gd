class_name QuakeLogic
extends RefCounted
## Deprem Masası'nın kuralları (CLAUDE.md §8.4). Durum tutmaz, rastgelelik yok:
## aynı yerleşim her zaman aynı sonucu verir.
##
## Ev yan yana bölmelerden oluşur; her bölmeye bir çapraz destek konabilir.
##   dayanım = 2 x destek sayısı + 1 (destekler simetrik dizilmişse)
##   zorlanma = sarsıntı şiddeti x çatı ağırlığı (hafif 1, ağır 2)
## Dayanım zorlanmadan azsa ev o şiddette çöker.

const BRACE_STRENGTH := 2
const SYMMETRY_BONUS := 1
const LIGHT_WEIGHT := 1
const HEAVY_WEIGHT := 2


static func count(braces: Array[bool]) -> int:
	return braces.count(true)


## Destekler ortaya göre ayna gibi mi dizilmiş? Desteksiz ev simetrik sayılmaz.
static func is_symmetric(braces: Array[bool]) -> bool:
	if count(braces) == 0:
		return false
	for i in braces.size():
		if braces[i] != braces[braces.size() - 1 - i]:
			return false
	return true


static func strength(braces: Array[bool]) -> int:
	return BRACE_STRENGTH * count(braces) + (SYMMETRY_BONUS if is_symmetric(braces) else 0)


static func demand(level: int, heavy: bool) -> int:
	return level * (HEAVY_WEIGHT if heavy else LIGHT_WEIGHT)


## Evin çöktüğü şiddet (1..levels); 0 = bütün şiddetlerde ayakta kalır.
static func fail_level(braces: Array[bool], heavy: bool, levels: int) -> int:
	var s := strength(braces)
	for level in range(1, levels + 1):
		if s < demand(level, heavy):
			return level
	return 0


## En az destekle ayakta kalan yerleşim; önce hafif çatı denenir.
## {"braces": Array[bool], "heavy": bool} ya da çözüm yoksa {}.
static func auto_solution(bays: int, budget: int, levels: int) -> Dictionary:
	for heavy: bool in [false, true]:
		for wanted in range(0, mini(budget, bays) + 1):
			for mask in (1 << bays):
				var braces: Array[bool] = []
				for i in bays:
					braces.append(mask & (1 << i) != 0)
				if count(braces) == wanted and fail_level(braces, heavy, levels) == 0:
					return {"braces": braces, "heavy": heavy}
	return {}


## Çöken ev için ustanın ipucu: {"bay": i} = şu bölmeye destek koy,
## {"roof": "light"} = hafif çatıyı dene, {} = ev zaten sağlam ya da çare yok.
static func hint(braces: Array[bool], heavy: bool, levels: int, budget: int) -> Dictionary:
	if fail_level(braces, heavy, levels) == 0:
		return {}
	if count(braces) < budget:
		var best := -1
		var best_strength := -1
		for i in braces.size():
			if not braces[i]:
				var trial := braces.duplicate()
				trial[i] = true
				if strength(trial) > best_strength:
					best = i
					best_strength = strength(trial)
		if best >= 0:
			return {"bay": best}
	if heavy:
		return {"roof": "light"}
	var target: Dictionary = auto_solution(braces.size(), budget, levels)
	if not target.is_empty():
		for i in braces.size():
			if target["braces"][i] and not braces[i]:
				return {"bay": i}
	return {}
