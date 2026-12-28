extends RefCounted

const REACH := 0
const DAMAGE := 1
const JUMP := 2
const FINISHER := 3
const TITLES := ["Длинный клинок", "Тяжёлая рука", "Высокий прыжок", "Дальний третий"]
const NOTES := ["+10% к радиусу атак", "+12% к урону атак", "+22% к высоте прыжка", "Третий взмах выпускает волну"]
const FINISHER_CAP := 3

var xp := 0
var kills := 0
var level := 0
var pending := 0
var offer_id := 0
var ranks := PackedInt32Array([0, 0, 0, 0])
var choices := PackedInt32Array()

func next_cost() -> int:
	return 15 + level * 10

func reward(heavy: bool) -> void:
	kills += 1
	xp += 2 if heavy else 1
	while xp >= next_cost() and level < 16:
		xp -= next_cost()
		level += 1
		pending += 1

func offer() -> void:
	if pending <= 0 or not choices.is_empty():
		return
	var pool: Array[int] = []
	# Rotate the excluded option, with the finisher appearing by the second pick.
	for offset in 4:
		var id := (offer_id + offset) % 4
		if id != FINISHER or ranks[id] < FINISHER_CAP:
			pool.append(id)
	choices = PackedInt32Array(pool.slice(0, 3))
	if not choices.is_empty():
		offer_id += 1

func choose(index: int, expected_offer: int) -> bool:
	if expected_offer != offer_id or index < 0 or index >= choices.size():
		return false
	ranks[choices[index]] += 1
	pending -= 1
	choices.clear()
	offer()
	return true

func reach_scale() -> float:
	return 1.0 + 0.10 * ranks[REACH]

func damage_scale() -> float:
	return 1.0 + 0.12 * ranks[DAMAGE]

func jump_scale() -> float:
	return sqrt(1.0 + 0.22 * ranks[JUMP])
