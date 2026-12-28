extends SceneTree

const Combat := preload("res://scripts/combat.gd")
const Horde := preload("res://scripts/horde.gd")
const T := preload("res://scripts/tuning.gd")
const DT := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_moving_blade()
	_crossing_wave()
	quit(0 if _failures == 0 else 1)


func _moving_blade() -> void:
	var enemy := _enemy()
	var combat := Combat.new()
	combat.crowd = enemy
	var dash_step := T.DASH_SPEED * DT
	# Halfway through the sweep the blade still passes left of the target and the
	# hero's dash step carries the origin right across it. The baked blade reaches
	# this spot (frames 51-55) only because the origin moves within the tick; with a
	# stationary origin it stays 0.2 m clear. The target is on the unswept side at frame start.
	enemy.set_pose(0, Vector3(1.0, 0.0, -0.9))
	combat.strike(Vector3.ZERO, Vector3.FORWARD, false)
	for frame in roundi(T.SWING_TIME * 0.5 / DT):
		combat.step(DT, Vector3.ZERO)
	_check(enemy.alive[0] == 1, "blade target untouched before the dash step")
	combat.step(DT, Vector3.RIGHT * dash_step)
	_check(enemy.alive[0] == 0, "moving blade hits a target crossed between frames")
	enemy.free()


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
	for frame in 20:
		combat.step(DT, Vector3.ZERO)
		if not launches.is_empty():
			break
	_check(launches.size() == 1, "charged strike launched a single wave")
	for frame in expansion_frames:
		combat.step(DT, Vector3.ZERO)
	_check(enemy.alive[0] == 1, "wave target untouched just outside the front")
	# The 0.31 m inward move crosses the expanding front in one physics frame.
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
