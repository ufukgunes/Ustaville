class_name HelperApprentice
extends Node
## Çırağın ne zaman yardıma geleceğini yönetir (CLAUDE.md §6.5).
##
## Bulmaca sahnesi bu düğümü çocuk olarak ekler ve şunları bildirir:
##   note_activity()  her dokunuşta
##   note_fail()      her başarısız denemede
##   note_success()   bulmaca çözülünce
## Üst üste 3 başarısızlık ya da 60 saniye hareketsizlikte `help_offered`
## sinyali bir kez yayılır. Çocuk kabul ederse sahne işi çırağa yaptırır;
## reddederse dismiss() sayaçları sıfırlar.

signal help_offered

const MAX_FAILS := 3
const IDLE_SECONDS := 60.0

var fails := 0
var idle := 0.0
var offered := false


func _process(delta: float) -> void:
	if offered:
		return
	idle += delta
	if idle >= IDLE_SECONDS:
		_offer()


func note_activity() -> void:
	idle = 0.0


func note_fail() -> void:
	idle = 0.0
	fails += 1
	if fails >= MAX_FAILS and not offered:
		_offer()


func note_success() -> void:
	dismiss()
	set_process(false)


func dismiss() -> void:
	fails = 0
	idle = 0.0
	offered = false


func _offer() -> void:
	offered = true
	help_offered.emit()
