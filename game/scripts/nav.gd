extends Node
## Ekranlar arası ortak davranış (autoload: Nav): Android'in geri tuşu ve
## uygulamanın arka plana atılması.
##
## Çocuk yanlışlıkla oyundan çıkmasın diye geri tuşu uygulamayı kapatmaz
## (project.godot: quit_on_go_back=false). Mahalle dışındaki her ekrandan
## mahalleye döner; mahallede hiçbir şey yapmaz. Sahnenin `go_home()` yöntemi
## varsa o çağrılır: sahne, çıkmadan önce kaydedeceğini kaydeder.
##
## Uygulama arka plana atılırken ya da kapatılırken sahnenin `checkpoint()`
## yöntemi çağrılır: telefon uygulamayı arkada kapatsa bile yarım kalan bulmaca
## kaybolmaz.
##
## Sahneler durgun ekranda kendini yeniden çizmez; pencere boyutu değişince
## (dönme, bölünmüş ekran, katlanabilir telefon) köşe düğmeleri yeni kenara
## gitsin diye sahne yeniden çizdirilir.


func _ready() -> void:
	get_tree().root.size_changed.connect(_on_size_changed)


func _on_size_changed() -> void:
	var scene := get_tree().current_scene
	if scene is CanvasItem:
		scene.queue_redraw()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			go_back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			checkpoint()


func go_back() -> void:
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path == Flow.TOWN:
		return
	if scene.has_method("go_home"):
		scene.go_home()
	else:
		get_tree().change_scene_to_file(Flow.TOWN)


func checkpoint() -> void:
	if not is_inside_tree():
		return
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("checkpoint"):
		scene.checkpoint()
