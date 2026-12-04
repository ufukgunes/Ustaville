extends Node
## Android'in geri tuşu / geri hareketi (autoload: Nav).
##
## Çocuk yanlışlıkla oyundan çıkmasın diye geri tuşu uygulamayı kapatmaz
## (project.godot: quit_on_go_back=false). Mahalle dışındaki her ekrandan
## mahalleye döner; mahallede hiçbir şey yapmaz. Sahnenin `go_home()` yöntemi
## varsa o çağrılır: sahne, çıkmadan önce kaydedeceğini kaydeder.


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


func go_back() -> void:
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path == Flow.TOWN:
		return
	if scene.has_method("go_home"):
		scene.go_home()
	else:
		get_tree().change_scene_to_file(Flow.TOWN)
