extends Node
## Yumuşak ses ve müzik çalıcı (autoload: Sfx).
##
## Sfx.play("pop") -> res://audio/pop.ogg (ya da .wav). Her sesin tek bir
## çalıcısı vardır: ses çalarken tekrar istenirse üst üste binmez.
## Dosyası olmayan ses sessizce atlanır.

const VOLUME_DB := -8.0
const BGM_VOLUME_DB := -14.0
const EXTENSIONS: Array[String] = ["ogg", "wav"]

var _players: Dictionary = {}
var _bgm_player: AudioStreamPlayer = null
var _current_bgm: String = ""


func play(sound: String) -> void:
	var player := _player_for(sound)
	if player != null and not player.playing:
		player.play()


func stop(sound: String) -> void:
	if _players.get(sound) != null:
		_players[sound].stop()


func play_bgm(track: String = "bgm") -> void:
	_current_bgm = track
	if is_bgm_muted():
		stop_bgm()
		return
	if _bgm_player == null:
		_bgm_player = AudioStreamPlayer.new()
		_bgm_player.volume_db = BGM_VOLUME_DB
		add_child(_bgm_player)
	for ext in EXTENSIONS:
		var path := "res://audio/%s.%s" % [track, ext]
		if ResourceLoader.exists(path):
			if _bgm_player.stream == null or _bgm_player.stream.resource_path != path:
				_bgm_player.stream = load(path)
			if not _bgm_player.playing:
				_bgm_player.play()
			break


func stop_bgm() -> void:
	if _bgm_player != null and _bgm_player.playing:
		_bgm_player.stop()


func is_bgm_muted() -> bool:
	var save_node := get_node_or_null("/root/Save")
	if save_node != null and save_node.data.has("settings"):
		return bool(save_node.data["settings"].get("mute_bgm", false))
	return false


func update_bgm_state() -> void:
	if is_bgm_muted():
		stop_bgm()
	elif _current_bgm != "":
		play_bgm(_current_bgm)


func _player_for(sound: String) -> AudioStreamPlayer:
	if _players.has(sound):
		return _players[sound]
	var player: AudioStreamPlayer = null
	for ext in EXTENSIONS:
		var path := "res://audio/%s.%s" % [sound, ext]
		if ResourceLoader.exists(path):
			player = AudioStreamPlayer.new()
			player.stream = load(path)
			player.volume_db = VOLUME_DB
			add_child(player)
			break
	_players[sound] = player
	return player
