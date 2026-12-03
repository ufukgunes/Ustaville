extends Node
## Yumuşak ses çalıcı (autoload: Sfx).
##
## Sfx.play("pop") -> res://audio/pop.ogg (ya da .wav). Her sesin tek bir
## çalıcısı vardır: ses çalarken tekrar istenirse üst üste binmez.
## Dosyası olmayan ses sessizce atlanır.

const VOLUME_DB := -8.0
const EXTENSIONS: Array[String] = ["ogg", "wav"]

var _players: Dictionary = {}


func play(sound: String) -> void:
	var player := _player_for(sound)
	if player != null and not player.playing:
		player.play()


func stop(sound: String) -> void:
	if _players.get(sound) != null:
		_players[sound].stop()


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
