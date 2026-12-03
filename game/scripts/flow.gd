class_name Flow
extends RefCounted
## Sahneler arası akış: bir evin sıradaki adımı hangi sahne?

const TOWN := "res://scenes/town.tscn"
const REQUEST_CARD := "res://scenes/request_card.tscn"
const HOUSE_PLAY := "res://scenes/house_play.tscn"
const FREE_BUILD := "res://scenes/free_build.tscn"
const PARENT_GATE := "res://scenes/parent_gate.tscn"
const PUZZLE_ORDER: Array[String] = ["plan", "electric", "quake"]
const PUZZLE_SCENES := {
	"plan": "res://scenes/puzzles/plan.tscn",
	"electric": "res://scenes/puzzles/electric.tscn",
	"quake": "res://scenes/puzzles/quake.tscn",
}


## Evin çözülmemiş ilk bulmacası; komşu taşındıysa evde oyun sahnesi.
## `solved` bulmaca adı -> bool, `moved_in` komşunun taşınıp taşınmadığı.
static func next_step(solved: Dictionary, moved_in: bool) -> String:
	if moved_in:
		return HOUSE_PLAY
	for puzzle in PUZZLE_ORDER:
		if not solved.get(puzzle, false):
			return PUZZLE_SCENES[puzzle]
	return HOUSE_PLAY
