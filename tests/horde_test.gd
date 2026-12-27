extends SceneTree

const Horde = preload("res://scripts/horde.gd")
const T = preload("res://scripts/tuning.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var horde := Horde.new()
	root.add_child(horde)
	horde.setup(500, 24.0, 0.0, 42)
	_check(horde.living == 500, "500 live enemies")
	var armored := 0
	for i in 500:
		if horde.heavy[i] != 0:
			armored += 1
		var expect_heavy := i % 4 == 3
		_check((horde.heavy[i] != 0) == expect_heavy, "heavy slot %s" % i)
		_check(horde.health[i] == (T.HEAVY_HP if expect_heavy else T.GRUNT_HP), "initial health %s" % i)
	_check(armored == 125, "one in four is armored")
	horde.step(1.0 / 60.0, Vector3.ZERO, false)

	horde.setup(4, 24.0, 0.0, 42)
	for i in 4:
		horde.set_pose(i, Vector3(-9 + i * 5, 0, -6))
	horde.set_pose(3, Vector3(4, 0, 0))
	_check(not horde.hit(3, Vector3.RIGHT, 100, 4.0), "heavy survives a 100-point hit")
	_check(horde.health[3] == T.HEAVY_HP - 100, "heavy loses health")
	for step_index in 2:
		var before := horde.positions[3].x
		horde.step(0.07, Vector3.ZERO, false)
		var travel := horde.positions[3].x - before
		var expected := 1.75 if step_index == 0 else 1.25
		_check(is_equal_approx(travel, expected), "push moves away and decelerates")
	horde.step(0.14, Vector3.ZERO, false)
	_check(is_equal_approx(horde.positions[3].x, 8.0), "4 m push completes in 0.28 s")

	horde.set_pose(3, Vector3(23.8, 0, 0))
	_check(not horde.hit(3, Vector3.RIGHT, 1, 4.0), "heavy survives a repeated hit")
	horde.step(0.30, Vector3.ZERO, false)
	_check(horde.positions[3].length() <= 24.001, "push remains inside arena")

	horde.set_pose(3, Vector3(0.78, 0, 0))
	_check(not horde.hit(3, Vector3.RIGHT, 1, 0.0), "zero push still applies stun")
	_check(horde.step(0.10, Vector3.ZERO, true) == 0, "stunned heavy deals no contact damage")
	_check(horde.step(0.19, Vector3.ZERO, true) == 0, "stun prevents contact until the next step")
	_check(horde.step(0.01, Vector3.ZERO, true) == 7, "contact damage returns after stun")
	_check(horde.step(0.01, Vector3.ZERO, true) == 0, "contact cooldown still applies")

	_check(horde.hit(0, Vector3.BACK, T.GRUNT_HP, 1.8), "grunt dies at exact full health damage")
	_check(horde.hit(3, Vector3.RIGHT, horde.health[3], 1.8), "heavy dies at exact remaining health damage")
	_check(not horde.hit(3, Vector3.RIGHT, 999, 4.0), "hitting a corpse reports no kill")
	_check(not horde.hit(-1, Vector3.RIGHT, 999, 4.0), "invalid index reports no kill")
	_check(horde.living == 2 and horde.health[0] == 0 and horde.health[3] == 0, "deaths update state once")
	horde.step(3.9, Vector3.ZERO, false)
	_check(horde.living == 2, "enemies stay dead for four seconds")
	horde.step(0.2, Vector3.ZERO, false)
	_check(horde.living == 4 and horde.health[0] == T.GRUNT_HP and horde.health[3] == T.HEAVY_HP,
		"both types respawn with full health")
	_check(horde.positions[3].length() > 21.0, "respawn returns heavy near arena edge")
	_test_inertia(horde)
	_test_moving_crowd(horde)
	_test_two_targets(horde)
	_test_chunks(horde)
	horde.free()
	if _failures == 0:
		print("Horde tests passed")
	quit(0 if _failures == 0 else 1)


func _test_inertia(horde: Horde) -> void:
	horde.setup(1, 24.0, 4.0, 42)
	horde.set_pose(0, Vector3.ZERO)
	var right_target := Vector3.RIGHT * 18.0
	var left_target := Vector3.LEFT * 18.0
	horde.step(STEP, right_target, false)
	var initial_step := horde.positions[0].x
	for frame in 30:
		horde.step(STEP, right_target, false)
	var previous_x := horde.positions[0].x
	var previous_heading := horde._headings[0]
	_check(initial_step > 0.0 and initial_step < 0.01 and previous_x > 1.0,
		"chase starts gently and accelerates")
	horde.step(STEP, left_target, false)
	var turn_step := absf(angle_difference(previous_heading, horde._headings[0]))
	_check(horde.positions[0].x > previous_x and turn_step > 0.15 and turn_step < 0.45,
		"reversing target preserves momentum and smoothly turns heading")
	for frame in 30:
		horde.step(STEP, left_target, false)
	_check(horde.positions[0].x < previous_x, "enemy completes reversal")

	var recoil_start := horde.positions[0].x
	horde.hit(0, Vector3.RIGHT, 1, 2.0)
	horde.step(0.28, left_target, false)
	var recoil_end := horde.positions[0].x
	_check(is_equal_approx(recoil_end - recoil_start, 2.0), "recoil overrides opposing chase momentum")
	horde.step(STEP, left_target, false)
	_check(absf(horde.positions[0].x - recoil_end + initial_step) < 0.0001,
		"chase restarts from rest after recoil")
	for frame in 30:
		horde.step(STEP, left_target, false)
	horde.kill(0, Vector3.RIGHT)
	horde.step(3.99, Vector3.ZERO, false)
	horde.step(STEP, Vector3.ZERO, false)
	var respawn_at := horde.positions[0]
	horde.step(STEP, Vector3.ZERO, false)
	var respawn_step := horde.positions[0].distance_to(respawn_at)
	_check(horde.alive[0] == 1 and respawn_step > initial_step and respawn_step < initial_step * 3.2,
		"respawn restarts chase with no momentum from the previous life")


func _test_moving_crowd(horde: Horde) -> void:
	horde.setup(500, T.ARENA, T.ENEMY_SPEED, 42)
	var in_bounds := true
	for frame in 120:
		var hero := Vector3(3.5 * sin(frame * 0.035), 0.0, 3.5 * cos(frame * 0.035))
		horde.step(STEP, hero, false)
		for position in horde.positions:
			if not position.is_finite() or position.length() > T.ARENA + 0.001 or position.distance_to(hero) < 0.719:
				in_bounds = false
	_check(in_bounds, "moving crowd stays in the arena and outside hero clearance")


func _test_two_targets(horde: Horde) -> void:
	horde.setup(2, 24.0, 3.0, 42)
	var left := Vector3.LEFT * 6.0
	var right := Vector3.RIGHT * 6.0
	horde.set_pose(0, left + Vector3.FORWARD * 0.78)
	horde.set_pose(1, right + Vector3.FORWARD * 0.78)
	_check(horde.step(STEP, left, true, right, true) == 7 and horde.second_damage == 7,
		"both players take contact damage on the same tick")
	_check(horde.step(STEP, left, true, right, true) == 0 and horde.second_damage == 0,
		"both contact cooldowns apply independently")
	horde.set_pose(1, Vector3.RIGHT * 4.0)
	horde.step(0.14, left, false, right)
	_check(horde.positions[1].x > 4.0, "enemy chases the nearer second player")
	horde.set_pose(1, Vector3.RIGHT * 4.0)
	horde.step(0.14, left, false, right, false, false)
	_check(horde.positions[1].x < 4.0, "enemy ignores an inactive second player")
	horde.set_pose(0, Vector3.LEFT * 4.0)
	horde.step(0.14, left, false, right, false, true, false)
	_check(horde.positions[0].x > -4.0, "enemy ignores an inactive first player")


func _test_chunks(server: Horde) -> void:
	server.setup(81, 24.0, 3.0, 42)
	var client := Horde.new()
	root.add_child(client)
	client.setup(81, 24.0, 3.0, 42)
	var initial := client.positions[0]
	var target := Vector3(3.12, 0.0, -4.71)
	server.set_pose(0, target)
	server.hit(3, Vector3.RIGHT, 100, 4.0)
	server.kill(80, Vector3.LEFT)
	var chunk := server.pack_chunk(0, 80)
	_check(chunk.size() == 720 and server.pack_chunk(80, 80).size() == 9, "snapshots use nine bytes per enemy")
	client.apply_chunk(0, chunk)
	client.apply_chunk(80, server.pack_chunk(80, 80))
	_check(client.health[3] == T.HEAVY_HP - 100 and client._stun[3] > 0.27
		and client.alive[80] == 0 and client._recoil[80].dot(Vector3.LEFT) > 0.99,
		"round trip carries wounds, stun, death and recoil direction")
	client.client_step(STEP)
	var gap := client.positions[0].distance_to(target)
	_check(gap > 0.01 and gap < initial.distance_to(target), "client moves smoothly toward snapshot")
	client.client_step(1.0)
	_check(client.positions[0].distance_to(target) < 0.001 and client._stun[3] == 0,
		"client converges within quantization error and expires the local stun")
	client.client_step(4.0)
	_check(client.alive[80] == 0, "client waits for authoritative respawn")
	server.step(4.1, Vector3.ZERO, false)
	client.apply_chunk(80, server.pack_chunk(80, 80))
	_check(client.alive[80] == 1 and client.positions[80].distance_to(server.positions[80]) < 0.001,
		"authoritative respawn snaps to spawn position")
	client.free()


func _check(passed: bool, description: String) -> void:
	if not passed:
		_failures += 1
		push_error(description)
