extends SceneTree

const Combat := preload("res://scripts/combat.gd")
const Horde := preload("res://scripts/horde.gd")
const Rig := preload("res://scripts/rig.gd")
const T := preload("res://scripts/tuning.gd")
const STEP := 1.0 / 60.0
const PARKED := Vector3(15, 0, 15)

var failures := 0
var enemies: Horde


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	_camera()
	enemies = Horde.new()
	root.add_child(enemies)
	_grid()
	_sector()
	_rotated_bounds()
	_second_swing_and_recoil()
	_wave()
	_circles()
	_chain()
	_explosion_recoil()
	_respawn_and_contact()
	quit(1 if failures else 0)


func _camera() -> void:
	var cam := Rig.new()
	root.add_child(cam)
	cam.setup()
	for angle in [0, 90, 180, 270]:
		cam.yaw = deg_to_rad(angle)
		cam.follow(Vector3.ZERO, 0.0)
		var heading := cam.move_direction(Vector2.UP)
		var pixel := cam.unproject_position(heading * 3)
		var middle := cam.unproject_position(Vector3.ZERO)
		var projected := cam.direction(Vector3.ZERO, pixel, Vector3.ZERO)
		check(pixel.y < middle.y and absf(pixel.x - middle.x) < 0.01
			and projected.dot(heading) > 0.999, "camera %d" % angle)
	cam.queue_free()


func _combat_at(poses: Array[Vector3]) -> Combat:
	enemies.setup(poses.size(), T.ARENA, T.ENEMY_SPEED, 50)
	for i in poses.size():
		enemies.set_pose(i, poses[i])
	var combat := Combat.new()
	combat.crowd = enemies
	return combat


func _advance(combat: Combat, ticks := 60) -> void:
	for tick in ticks:
		combat.step(STEP, Vector3.ZERO)


func _grid() -> void:
	var poses: Array[Vector3] = []
	for i in 200:
		var col := i % 10
		poses.append(Vector3((col - 4.5) * 0.82, 0, -1.6 - floorf(i / 10.0) * 0.9))
	var kills: Array[int] = []
	for charged in [false, true]:
		var combat := _combat_at(poses)
		_advance(combat)
		check(enemies.living == poses.size(), "no automatic attack")
		check(combat.strike(Vector3.ZERO, Vector3.FORWARD, charged), "strike accepted")
		check(not combat.strike(Vector3.ZERO, Vector3.BACK, false), "strike locked during swing")
		_advance(combat)
		kills.append(combat.last)
		check(combat.total == poses.size() - enemies.living and combat.last == combat.total,
			"one death counted per enemy")
	check(kills[0] > 1 and kills[1] > kills[0],
		"same grid, normal %d / enhanced %d" % [kills[0], kills[1]])


func _sector() -> void:
	# Instant cone: about +-50 degrees around the clicked direction, radius 2.86 m
	# (plus the target's body radius). The wave keeps the 170 degree ellipse.
	var close_left := _polar(Vector3.FORWARD, 50.0, 1.3)
	var close_right := _polar(Vector3.FORWARD, -30.0, 1.2)
	var outside_angle := _polar(Vector3.FORWARD, 100.0, 1.5)
	var outside_edge := _polar(Vector3.FORWARD, 55.0, 1.5)
	var outside_range := _polar(Vector3.FORWARD, 0.0, 3.4)
	var combat := _combat_at([close_left, close_right, outside_angle, Vector3.BACK * 2.0,
		outside_edge, _polar(Vector3.FORWARD, 0.0, 2.2), outside_range])
	combat.strike(Vector3.ZERO, Vector3.FORWARD, false)
	check(combat.total == 3 and enemies.alive[0] == 0 and enemies.alive[1] == 0 and enemies.alive[5] == 0,
		"instant cone hits both sides and reaches past the old ellipse")
	check(enemies.health[2] == T.GRUNT_HP and enemies.health[4] == T.GRUNT_HP and enemies.health[6] == T.GRUNT_HP,
		"instant cone misses outside 50 degrees or its reach")
	check(enemies.health[3] == T.HEAVY_HP, "target behind sword takes no damage")
	_advance(combat)
	check(combat.total == 3, "a completed swing adds no extra hits")


func _rotated_bounds() -> void:
	var heading := Vector3.RIGHT
	# Use the heavy slot so a successful direct hit cannot start a blast.
	for test_case in [
		[_at_angle(heading, 0.0, T.WAVE_RADIUS, -0.08), true, "inside forward edge after 90 degree turn"],
		[_at_angle(heading, 0.0, T.WAVE_RADIUS, 0.12), false, "outside forward edge"],
		[_at_angle(heading, -83.0, T.WAVE_RADIUS, -0.12), true, "inside lateral edge"],
		[_at_angle(heading, -83.0, T.WAVE_RADIUS, 0.12), false, "outside lateral edge"],
		[_at_angle(heading, -87.0, T.WAVE_RADIUS, -0.50), false, "outside actual polar angle"]
	]:
		var poses: Array[Vector3] = [PARKED, PARKED, PARKED, test_case[0]]
		var combat := _combat_at(poses)
		combat.strike(Vector3.ZERO, heading, true)
		_advance(combat)
		var expected := T.HEAVY_HP - T.POWER_DAMAGE if test_case[1] else T.HEAVY_HP
		check(enemies.health[3] == expected, "wave %s" % test_case[2])
	# Heavy body radius 0.38 extends the instant cone to 3.24 m.
	for test_case in [
		[_polar(heading, 0.0, 3.0), true, "inside forward reach after 90 degree turn"],
		[_polar(heading, 0.0, 3.4), false, "outside forward reach"],
		[_polar(heading, 50.0, 1.7), true, "inside left edge"],
		[_polar(heading, 50.0, 3.3), false, "outside left edge"],
		[_polar(heading, -50.0, 1.7), true, "inside right edge"],
		[_polar(heading, -55.0, 1.7), false, "outside right edge"],
		[_polar(heading, 100.0, 1.5), false, "outside the swept angle"]
	]:
		var poses: Array[Vector3] = [PARKED, PARKED, PARKED, test_case[0]]
		var combat := _combat_at(poses)
		combat.strike(Vector3.ZERO, heading, false)
		var immediate := enemies.health[3] == (T.HEAVY_HP - T.SWORD_DAMAGE if test_case[1] else T.HEAVY_HP)
		_advance(combat)
		var expected := T.HEAVY_HP - T.SWORD_DAMAGE if test_case[1] else T.HEAVY_HP
		check(immediate and enemies.health[3] == expected, "blade %s" % test_case[2])


func _at_angle(heading: Vector3, degrees: float, radius: float, offset: float) -> Vector3:
	var angle := deg_to_rad(degrees)
	var forward := cos(angle) / T.STRETCH
	var side := sin(angle)
	var reach := radius / sqrt(forward * forward + side * side)
	return heading.rotated(Vector3.UP, angle) * (reach + offset)


func _polar(heading: Vector3, degrees: float, distance: float) -> Vector3:
	return heading.rotated(Vector3.UP, deg_to_rad(degrees)) * distance


func _second_swing_and_recoil() -> void:
	var target := Vector3.FORWARD * 2.2
	var combat := _combat_at([PARKED, PARKED, PARKED, target])
	check(enemies.heavy[2] == 0 and enemies.heavy[3] == 1
		and enemies.health[2] == T.GRUNT_HP and enemies.health[3] == T.HEAVY_HP,
		"every fourth enemy starts armored")
	combat.strike(Vector3.ZERO, Vector3.FORWARD, false)
	_advance(combat)
	check(enemies.alive[3] == 1 and enemies.health[3] == T.HEAVY_HP - T.SWORD_DAMAGE
		and combat.total == 0, "armor survives the first sword swing")
	_check_recoil(3, target, Vector3.FORWARD, T.SWORD_PUSH, "sword")
	# The 1.85 m knockback carries the armored target past the ~2.5 m blade, so
	# the hero has to close in before the follow-up swing.
	enemies.set_pose(3, target)
	combat.strike(Vector3.ZERO, Vector3.FORWARD, false)
	_advance(combat)
	check(enemies.alive[3] == 0 and combat.last == 1 and combat.total == 1,
		"a second sword swing kills the armored enemy")


func _wave() -> void:
	# Rotate the entire fixture so the overlap target stands on the north ramp.
	var heading := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(-40))
	var overlap := _at_angle(heading, 40.0, T.REACH, -0.07)
	var combat := _combat_at([PARKED, PARKED, PARKED, overlap])
	var wounds: Array[Vector3] = []
	combat.wounded.connect(func(at: Vector3, _dir: Vector3, _id: int): wounds.append(at))
	combat.strike(Vector3.ZERO, heading, true)
	# The baked blade reaches the overlap target on tick 8; the wave launches on tick 10.
	_advance(combat, 9)
	check(wounds.size() == 1 and enemies.health[3] == T.HEAVY_HP - T.POWER_DAMAGE,
		"enhanced blade wounds the overlap target before wave launch")
	_advance(combat)
	check(wounds.size() == 1 and enemies.alive[3] == 1 and combat.total == 0
		and enemies.health[3] == T.HEAVY_HP - T.POWER_DAMAGE,
		"blade and wave deal one direct hit per target")
	_check_recoil(3, overlap, overlap.normalized(), T.POWER_PUSH, "enhanced attack")

func _circles() -> void:
	for slam in [false, true]:
		var radius := T.SLAM_RADIUS if slam else T.RING_RADIUS
		var damage := T.SLAM_DAMAGE if slam else T.RING_DAMAGE
		var push := T.SLAM_PUSH if slam else T.RING_PUSH
		var label := "slam" if slam else "whirlwind"
		var target := Vector3.BACK * (radius - 0.15)
		# The far grunt stands outside radius + its 0.33 body.
		var combat := _combat_at([Vector3.FORWARD * 2.0, Vector3.LEFT * (radius + 0.55),
			PARKED, target])
		var started := combat.circle(Vector3.ZERO, slam)
		check(started and enemies.alive[0] == 0 and enemies.health[1] == T.GRUNT_HP
			and enemies.health[3] == T.HEAVY_HP - damage and combat.last == 1,
			"%s hits in all directions immediately" % label)
		if not slam:
			_advance(combat)
			check(not combat.circle(Vector3.ZERO, false), "whirlwind has a separate cooldown")
		_check_recoil(3, target, Vector3.BACK, push, label)


func _chain() -> void:
	var end := T.WAVE_RADIUS * T.STRETCH
	var start := end - 0.70
	var combat := _combat_at([Vector3.FORWARD * start, Vector3.FORWARD * (start + 2.0),
		Vector3.FORWARD * (start + 4.0), PARKED, Vector3.FORWARD * (start + 6.0)])
	var generations: Array[int] = []
	combat.exploded.connect(func(_at: Vector3, _radius: float, gen: int): generations.append(gen))
	combat.strike(Vector3.ZERO, Vector3.FORWARD, true)
	_advance(combat, 90)
	check(generations == [1, 2] and generations.size() == T.GENERATIONS
		and combat.total == 3 and enemies.alive[4] == 1 and enemies.health[4] == T.GRUNT_HP,
		"chain stops after two explosion generations")


func _explosion_recoil() -> void:
	var end := T.WAVE_RADIUS * T.STRETCH
	var target := Vector3.FORWARD * (end + 0.90)
	var combat := _combat_at([Vector3.FORWARD * (end - 0.70), PARKED, PARKED, target])
	combat.strike(Vector3.ZERO, Vector3.FORWARD, true)
	_advance(combat, 90)
	check(combat.total == 1 and enemies.health[3] == T.HEAVY_HP - T.BLAST_DAMAGE,
		"explosion damages armor outside the direct wave")
	_check_recoil(3, target, Vector3.FORWARD, T.BLAST_PUSH, "explosion")


func _check_recoil(index: int, from: Vector3, direction: Vector3, distance: float,
		label: String) -> void:
	# Consume the recoil before the target can resume its ordinary movement.
	enemies.step(Horde.HIT_STUN, Vector3.ZERO, false)
	var expected := from + direction * distance
	check(enemies.positions[index].distance_to(expected) < 0.01, "%s knockback" % label)
	enemies.step(STEP, Vector3.ZERO, false)
	var restart := enemies.positions[index].distance_to(expected)
	check(restart > 0.0 and restart < 0.012, "%s recoil returns to chase without residual momentum" % label)


func _respawn_and_contact() -> void:
	_combat_at([PARKED, PARKED, PARKED, Vector3.FORWARD * 3.0])
	check(enemies.hit(3, Vector3.FORWARD, T.HEAVY_HP, 0.0)
		and not enemies.hit(3, Vector3.FORWARD, T.HEAVY_HP, 0.0)
		and enemies.living == 3, "hit reports death once")
	for tick in 250:
		enemies.step(STEP, Vector3.ZERO, false)
	check(enemies.living == 4 and enemies.heavy[3] == 1 and enemies.health[3] == T.HEAVY_HP,
		"armored enemy respawns with full health")
	enemies.set_pose(3, Vector3.BACK * 0.78)
	check(enemies.step(STEP, Vector3.ZERO, true) > 0
		and enemies.step(STEP, Vector3.ZERO, true) == 0, "contact cooldown")
