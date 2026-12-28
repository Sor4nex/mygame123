extends SceneTree

const Combat := preload("res://scripts/combat.gd")
const Horde := preload("res://scripts/horde.gd")
const T := preload("res://scripts/tuning.gd")
const DT := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_instant_cone()
	_crossing_wave()
	quit(0 if _failures == 0 else 1)


func _cone_at(pos: Vector3, reach: float, direction := Vector3.FORWARD) -> bool:
	var enemy := _enemy()
	var combat := Combat.new()
	combat.crowd = enemy
	combat.reach_scale = reach
	enemy.set_pose(0, pos)
	combat.strike(Vector3.ZERO, direction, false)
	var hit := enemy.alive[0] == 0
	enemy.free()
	return hit

func _instant_cone() -> void:
	# The click resolves immediately in a 100 degree cone even without any physics step.
	_check(_cone_at(Vector3.FORWARD * 2.5, 1.0), "cone hits the same tick as the click")
	_check(not _cone_at(Vector3.BACK * 2.5, 2.0), "target behind the hero stays unhurt")
	_check(_cone_at(Vector3.FORWARD * 5.0, 2.0), "cone radius scales with reach")
	_check(not _cone_at(Vector3.FORWARD * 5.0, 1.0), "base cone does not reach 5 m")


func _crossing_wave() -> void:
	var enemy := _enemy()
	var combat := Combat.new()
	combat.crowd = enemy
	var expansion_frames := 6
	var heading := Vector3.RIGHT
	var previous_front := lerpf(T.REACH, T.WAVE_RADIUS, DT * expansion_frames / T.WAVE_TIME) * T.STRETCH
	enemy.set_pose(0, heading * (previous_front + 0.06))
	var launches: Array[Vector3] = []
	combat.launched.connect(func(origin: Vector3, _dir: Vector3) -> void: launches.append(origin))
	combat.strike(Vector3.ZERO, heading, true)
	_check(launches.size() == 1, "charged strike launches its single wave immediately")
	for frame in expansion_frames:
		combat.step(DT, Vector3.ZERO)
	_check(enemy.alive[0] == 1, "wave target untouched just outside the front")
	# The 0.25 m inward move crosses the expanding front in one physics frame.
	enemy.set_pose(0, heading * (previous_front - 0.25))
	combat.step(DT, Vector3.ZERO)
	_check(enemy.alive[0] == 0, "wave hits a target crossing its front between frames")
	enemy.free()


func _enemy() -> Horde:
	var enemy := Horde.new()
	root.add_child(enemy)
	enemy.setup(1, T.ARENA, 0.0, 42)
	return enemy


func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		_failures += 1
