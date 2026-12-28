extends RefCounted

const T := preload("res://scripts/tuning.gd")

const ENEMIES := [24, 34, 48, 62, 80]
const DURATIONS := [30.0, 40.0, 50.0, 60.0, 60.0]
const SPEEDS := [2.65, 3.10, 3.55, 4.05, 4.55]
const ARMOR_INTERVAL := [1000, 9, 5, 3, 2]
const TOTAL := 5
const BREAK_SECONDS := 30.0
const READY_SECONDS := 5.0
const FIGHT := 0
const BREAK := 1
const VICTORY := 2
const DEFEAT := 3

var wave := 1
var phase := FIGHT
var remaining := DURATIONS[0]
var countdown := false
var duo := false

func population() -> int:
	return roundi(ENEMIES[wave - 1] * (1.45 if duo else 1.0))

func seed_value() -> int:
	return 34291 + wave * 607

func spawn(crowd) -> void:
	crowd.setup(population(), T.ARENA, SPEEDS[wave - 1], seed_value(), ARMOR_INTERVAL[wave - 1], true)

func duration() -> float:
	return DURATIONS[wave - 1]

func step(dt: float, alive: int, all_ready: bool) -> bool:
	if phase == FIGHT:
		remaining = maxf(0, remaining - dt)
		if alive == 0:
			phase = DEFEAT
		elif remaining <= 0.00001:
			phase = VICTORY if wave == TOTAL else BREAK
			remaining = BREAK_SECONDS if phase == BREAK else 0.0
		return false
	if phase == BREAK:
		if all_ready and not countdown:
			countdown = true
			remaining = READY_SECONDS
			return false
		remaining = maxf(0, remaining - dt)
		if remaining <= 0.00001:
			wave += 1
			phase = FIGHT
			remaining = duration()
			countdown = false
			return true
	return false
