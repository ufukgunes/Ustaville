extends Node
## Yumuşak ses çalıcı (autoload: Sfx).
##
## Sfx.play("pop") -> res://audio/pop.ogg (ya da .wav). Her sesin tek bir
## çalıcısı vardır: ses çalarken tekrar istenirse üst üste binmez.
## Dosyası olmayan ses sessizce atlanır.
##
## Fon müziği (res://audio/bgm.*) ayrı ayarlanır: daha kısıktır ve autoload'da
## durduğu için sahne değişince kesilmez. Ebeveyn panelinden kapatılabilir
## (settings.mute_bgm).

const VOLUME_DB := -8.0
## Müzik efektlerin altında kalsın: çocuk dokunuşlarının sesini duymalı.
const BGM_VOLUME_DB := -20.0
## Deprem Masası sallanırken müzik geri çekilir: gürültü sahneyi taşısın.
const BGM_DUCK_DB := -34.0
const DUCK_SECONDS := 0.4
const EXTENSIONS: Array[String] = ["ogg", "wav"]

var _players: Dictionary = {}
var bgm: AudioStreamPlayer = null
var bgm_ducked := false


func play(sound: String) -> void:
	var player := _player_for(sound)
	if player != null and not player.playing:
		player.play()


func stop(sound: String) -> void:
	if _players.get(sound) != null:
		_players[sound].stop()


## Müziği başlatır; zaten çalıyorsa ya da ebeveyn kapattıysa bir şey yapmaz.
func play_bgm() -> void:
	if Save.data["settings"].get("mute_bgm", false):
		return
	if bgm == null:
		bgm = _player_for("bgm")
		if bgm == null:
			return
		bgm.volume_db = BGM_VOLUME_DB
	if not bgm.playing:
		bgm.play()


## Ebeveyn paneli: kapatınca hemen susar, açınca hemen başlar.
func set_bgm_muted(muted: bool) -> void:
	Save.data["settings"]["mute_bgm"] = muted
	if muted:
		stop("bgm")
	else:
		play_bgm()


## Müziği yumuşakça kısar ya da eski sesine döndürür. Her karede çağrılabilir.
func duck_bgm(on: bool) -> void:
	if on == bgm_ducked:
		return
	bgm_ducked = on
	if bgm != null:
		create_tween().tween_property(bgm, "volume_db", BGM_DUCK_DB if on else BGM_VOLUME_DB, DUCK_SECONDS)


func is_bgm_playing() -> bool:
	return bgm != null and bgm.playing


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
