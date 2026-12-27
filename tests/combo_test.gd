extends SceneTree

const Combat := preload("res://scripts/combat.gd")
const Horde := preload("res://scripts/horde.gd")
const T := preload("res://scripts/tuning.gd")
const STEP := 1.0 / 60.0
const HALF_GAP_FRAMES := 12

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var enemies := Horde.new()
	root.add_child(enemies)
	enemies.setup(6, T.ARENA, 0.0, 271)
	var combat := Combat.new()
	combat.crowd = enemies
	var origins: Array[Vector3] = [Vector3.LEFT * 12.0, Vector3.ZERO, Vector3.RIGHT * 12.0]
	for index in origins.size():
		enemies.set_pose(index * 2, origins[index] + (Vector3.FORWARD + Vector3.LEFT).normalized() * 2.0)
		enemies.set_pose(index * 2 + 1, origins[index] + (Vector3.FORWARD + Vector3.RIGHT).normalized() * 2.0)
	var starting_health := enemies.health.duplicate()

	for index in origins.size():
		var origin := origins[index]
		var left := index * 2
		var right := left + 1
		var first := right if index == 1 else left
		var second := left if index == 1 else right
		_check(combat.strike(origin, Vector3.FORWARD, false), "strike %d starts" % (index + 1))
		_check(combat.combo == index, "strike %d sets combo to %d" % [index + 1, index])
		_advance(combat, origin, HALF_GAP_FRAMES / 2)
		_check(enemies.health[first] == maxi(0, starting_health[first] - T.SWORD_DAMAGE)
			and enemies.health[second] == starting_health[second],
			"strike %d hits the %s target first" % [index + 1, "right" if index == 1 else "left"])
		_advance(combat, origin, HALF_GAP_FRAMES + HALF_GAP_FRAMES / 2)
		_check(enemies.health[first] == maxi(0, starting_health[first] - T.SWORD_DAMAGE)
			and enemies.health[second] == maxi(0, starting_health[second] - T.SWORD_DAMAGE),
			"strike %d hits each side exactly once" % (index + 1))

	var empty_origin := Vector3.BACK * 15.0
	# Begin a new pair before pausing so an accidental modulo wrap cannot pass the timeout check.
	_check(combat.strike(empty_origin, Vector3.BACK, false) and combat.combo == 0, "combo wraps after third strike")
	_advance(combat, empty_origin, 2 * HALF_GAP_FRAMES)
	_check(combat.strike(empty_origin, Vector3.BACK, false) and combat.combo == 1, "pair is active before timeout")
	_advance(combat, empty_origin, 54)
	_check(combat.strike(empty_origin, Vector3.BACK, false) and combat.combo == 0, "0.90 s pause resets combo")

	_advance(combat, empty_origin, 2 * HALF_GAP_FRAMES)
	_check(combat.strike(empty_origin, Vector3.BACK, false) and combat.combo == 1, "pair is active before vortex")
	_advance(combat, empty_origin, 21)
	_check(combat.circle(empty_origin, false), "vortex starts after sword cooldown")
	_advance(combat, empty_origin, 18)
	_check(combat.strike(empty_origin, Vector3.BACK, false) and combat.combo == 0,
		"vortex resets combo while its previous strike is only 0.65 s old")

	enemies.free()
	quit(0 if _failures == 0 else 1)


func _advance(combat: Combat, at: Vector3, frames: int) -> void:
	for frame in frames:
		combat.step(STEP, at)


func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		_failures += 1
