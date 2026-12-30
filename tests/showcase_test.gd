extends SceneTree

const Game := preload("res://main.tscn")
const T := preload("res://scripts/tuning.gd")
const WaveRun := preload("res://scripts/wave_run.gd")
const STEP := 1.0 / 60.0
const FAR := Vector3(0.0, 0.0, 20.0)

var game: Variant
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _stage_key(stage: int) -> Key:
	match stage:
		0:
			return KEY_1
		1:
			return KEY_2
		_:
			return KEY_3


func _press(key: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.echo = false
	game._input(event)


func _step(count: int, move: Vector3 = Vector3.ZERO) -> void:
	for i in count:
		game.simulate(STEP, move)


func _park() -> void:
	var horde: Variant = game.horde
	for i in int(horde.positions.size()):
		horde.set_pose(i, FAR)


func _set_path(target: int) -> bool:
	for i in 5:
		if int(game.builds.path) == target:
			return true
		_press(KEY_Q)
	return int(game.builds.path) == target


func _prepare(stage: int, path: int = -1) -> void:
	_press(_stage_key(stage))
	if stage > 0 and path >= 0:
		_set_path(path)
	_press(KEY_R)


func _ability(method_name: String) -> bool:
	if not game.has_method(method_name):
		return false
	return bool(game.call(method_name))


func _blade_radius() -> float:
	if game.combat == null or not game.combat.has_method("blade_radius"):
		return -1.0
	return float(game.combat.call("blade_radius"))


func run() -> void:
	var node: Node = Game.instantiate()
	game = node
	root.add_child(node)
	game.set_physics_process(false)
	game.audio.muted = true
	check(game.showcase != null, "showcase is active when launched with --showcase")
	if game.showcase == null:
		quit(1)
		return
	if game.builds == null or not game.has_method("can_dash") or not game.has_method("can_spin") \
			or not game.has_method("can_slam") or not game.combat.has_method("blade_radius"):
		check(false, "required showcase APIs are present")
		quit(1)
		return
	check(int(game.showcase.stage) == 0, "showcase starts on stage 0")
	check(int(game.builds.path) == 0, "showcase starts on the blade build")
	check(game.run_enabled, "showcase keeps run_enabled true")
	_test_start_stage()
	_test_stage_and_build_switches()
	_test_timers_and_xp()
	_test_reset()
	_test_duelist_heavy()
	_test_dash_once()
	_test_lightning_jump()
	_test_late_finisher()
	print("Showcase tests: %d failure(s)" % failures)
	game.free()
	quit(1 if failures else 0)


func _test_start_stage() -> void:
	_prepare(0)
	check(int(game.showcase.stage) == 0, "KEY_1 selects stage 0")
	check(int(game.run.phase) == WaveRun.FIGHT and game.in_fight(), "stage 0 stays in the fight phase")
	var horde: Variant = game.horde
	check(int(horde.positions.size()) == 7 and int(horde.living) == 7, "stage 0 starts with 7 living enemies")
	check(absf(_blade_radius() - 1.9) < 0.06, "stage 0 blade range is 1.9 m (got %.3f)" % _blade_radius())
	check(game.has_method("can_dash") and game.has_method("can_spin") and game.has_method("can_slam"),
		"ability gate methods exist")
	check(not _ability("can_dash") and not _ability("can_spin") and not _ability("can_slam"),
		"stage 0 closes dash, spin and slam")

	_park()
	horde.heavy[0] = 0
	horde.alive[0] = 1
	horde.health[0] = 1000
	game.aim = Vector3.FORWARD
	var deltas: Array[int] = []
	for hit in 3:
		horde.set_pose(0, Vector3.FORWARD * 0.9)
		var before: int = int(horde.health[0])
		game.attack(false)
		_step(24)
		deltas.append(before - int(horde.health[0]))
	check(deltas.size() == 3 and deltas[0] == 28 and deltas[1] == 32 and deltas[2] == 45,
		"stage 0 combo deals 28/32/45 damage (got %s)" % str(deltas))


func _test_stage_and_build_switches() -> void:
	var sequence: Array[int] = [1, 2, 2, 1, 0, 2, 1, 0, 1, 2, 2, 0, 1]
	for stage in sequence:
		_press(_stage_key(stage))
		var count: int = int(game.horde.positions.size())
		var living: int = int(game.horde.living)
		var radius: float = _blade_radius()
		var scale: float = float(game.combat.damage_scale)
		var waves: bool = bool(game.combat.wave_explodes)
		var profile_ok: bool = false
		match stage:
			0:
				profile_ok = count == 7 and living == 7 and absf(radius - 1.9) < 0.06
			1:
				profile_ok = count == 36 and living == 36 and radius >= 3.0 - 0.001 and scale >= 1.8 - 0.001
			2:
				profile_ok = count == 180 and living == 180 and radius >= 5.0 - 0.001 \
					and scale >= 3.8 - 0.001 and waves
		check(int(game.showcase.stage) == stage, "key selects stage %d" % stage)
		check(profile_ok, "stage %d profile: count=%d living=%d radius=%.2f scale=%.2f waves=%s"
			% [stage, count, living, radius, scale, str(waves)])
		check(int(game.run.phase) == WaveRun.FIGHT and int(game.progress.xp) == 0
			and int(game.progress.kills) == 0, "stage %d keeps fight phase and zero XP" % stage)

	_press(KEY_2)
	check(_set_path(0), "Q returns to the blade build on stage 1")
	var seen: Dictionary = {}
	for i in 4:
		var current: int = int(game.builds.path)
		seen[current] = true
		_press(KEY_Q)
		var expected: int = (current + 1) % 4
		check(int(game.builds.path) == expected, "Q cycles build %d -> %d" % [current, expected])
	check(seen.size() == 4 and seen.has(0) and seen.has(1) and seen.has(2) and seen.has(3),
		"Q visits all four builds")

	_press(KEY_3)
	check(_set_path(2), "Q selects the dash build on stage 2")
	check(_ability("can_dash") and _ability("can_spin") and _ability("can_slam"),
		"late stage unlocks dash, spin and slam")
	_press(KEY_1)
	var stage0_path: int = int(game.builds.path)
	_press(KEY_Q)
	check(int(game.showcase.stage) == 0 and int(game.builds.path) == stage0_path
		and int(game.horde.positions.size()) == 7
		and absf(_blade_radius() - 1.9) < 0.06 and not _ability("can_dash")
		and not _ability("can_spin") and not _ability("can_slam"),
		"Q on stage 0 is ignored and does not apply a build or unlock abilities")


func _test_timers_and_xp() -> void:
	_prepare(2, 0)
	check(int(game.showcase.stage) == 2 and int(game.builds.path) == 0, "prepared late blade stage")
	var count: int = int(game.horde.positions.size())
	game.started = true
	var stayed_in_fight: bool = true
	for i in 4:
		var advanced: bool = bool(game.advance_run(500.0))
		if advanced:
			stayed_in_fight = false
	check(stayed_in_fight, "advance_run never advances the showcase run")
	check(int(game.run.phase) == WaveRun.FIGHT and game.in_fight() and int(game.horde.living) == count
		and bool(game.horde.visible) and game.progress.choices.is_empty(),
		"showcase run does not time out or clear the arena")

	_prepare(2, 0)
	_park()
	var horde: Variant = game.horde
	horde.heavy[0] = 0
	horde.alive[0] = 1
	horde.health[0] = 1
	horde.set_pose(0, Vector3.FORWARD * 0.9)
	game.aim = Vector3.FORWARD
	game.attack(false)
	_step(8)
	check(int(horde.alive[0]) == 0 or int(horde.health[0]) == 0, "showcase hit kills the staged target")
	check(int(game.progress.xp) == 0 and int(game.progress.kills) == 0 and int(game.progress.level) == 0
		and int(game.progress.pending) == 0, "showcase kills grant no XP or progress")
	check(int(game.combat.total) >= 1, "showcase still counts combat kills")

	# Leave a late finisher wave and queued blasts mid-flight, then switch stage.
	_prepare(2, 0)
	_park()
	game.aim = Vector3.FORWARD
	for i in 2:
		game.attack(false)
		_step(24)
	check(int(game.combat.combo) == 1, "two swings prime the third hit")
	var radius: float = _blade_radius()
	for i in 10:
		var lateral: float = (float(i % 3) - 1.0) * 0.55
		var depth: float = radius + 0.9 + (0.2 if i >= 5 else 0.0)
		horde.heavy[i] = 0
		horde.alive[i] = 1
		horde.health[i] = 1
		horde.set_pose(i, Vector3.FORWARD * depth + Vector3.RIGHT * lateral)
	game.attack(false)
	check(int(game.combat.combo) == 2, "third swing launches the late finisher")
	_step(10)
	_press(KEY_2)
	check(int(game.showcase.stage) == 1 and int(game.horde.positions.size()) == 36,
		"stage switch rebuilds the mid stage")
	var events: Array[int] = []
	var explosions: Array[int] = []
	var next_combat: Variant = game.combat
	next_combat.wounded.connect(func(_at: Vector3, _dir: Vector3, _id: int): events.append(1))
	next_combat.killed.connect(func(_at: Vector3, _dir: Vector3, _power: bool, _id: int, _heavy: bool): events.append(1))
	next_combat.exploded.connect(func(_at: Vector3, _radius: float, gen: int): explosions.append(gen))
	_step(70)
	check(explosions.is_empty() and events.is_empty() and int(game.combat.total) == 0
		and int(game.horde.living) == 36,
		"old wave and blast timers never fire into the next stage")


func _test_reset() -> void:
	_prepare(2, 3)
	check(int(game.showcase.stage) == 2 and int(game.builds.path) == 3, "prepared late storm stage")
	_park()
	game.aim = Vector3.RIGHT
	_step(4, Vector3.RIGHT)
	var horde: Variant = game.horde
	horde.heavy[0] = 0
	horde.alive[0] = 1
	horde.health[0] = 1
	var moved_ground: Vector3 = game.ground
	horde.set_pose(0, moved_ground + Vector3.FORWARD * 0.9)
	game.aim = Vector3.FORWARD
	game.attack(false)
	_step(4)
	game.hp = 37
	check(int(game.combat.total) >= 1 and moved_ground.length() > 0.0,
		"dirty gameplay state before restart")
	_press(KEY_R)
	var ground: Vector3 = game.ground
	check(int(game.showcase.stage) == 2 and int(game.builds.path) == 3,
		"KEY_R preserves stage and build selection")
	check(int(game.hp) == T.HP and not bool(game.started) and ground.is_zero_approx()
		and is_zero_approx(float(game.height)) and not bool(game.jumping) and not bool(game.diving),
		"KEY_R wipes hero movement, health and action flags")
	check(is_zero_approx(float(game.dash)) and is_zero_approx(float(game.dash_cd))
		and is_zero_approx(float(game.jump_cd)) and is_zero_approx(float(game.hit_pause)),
		"KEY_R clears actor timers and cooldowns")
	check(int(game.combat.total) == 0 and int(game.combat.serial) == 0 and int(game.combat.combo) == 0
		and float(game.combat.cooldown) == 0.0 and float(game.combat.swing) < 0.0,
		"KEY_R creates clean combat state")
	check(int(game.progress.xp) == 0 and int(game.progress.kills) == 0 and int(game.progress.level) == 0
		and int(game.progress.pending) == 0, "KEY_R clears progress")
	check(bool(game.combat.wave_explodes) and _blade_radius() >= 5.0
		and int(game.horde.positions.size()) == 180 and int(game.horde.living) == 180
		and int(game.run.phase) == WaveRun.FIGHT, "KEY_R reapplies late stage settings and resets the crowd")

	# Pending finisher timers are wiped by KEY_R as well.
	_press(KEY_R)
	_park()
	game.aim = Vector3.FORWARD
	for i in 2:
		game.attack(false)
		_step(24)
	var radius: float = _blade_radius()
	for i in 10:
		var lateral: float = (float(i % 3) - 1.0) * 0.55
		var depth: float = radius + 0.9 + (0.2 if i >= 5 else 0.0)
		horde.heavy[i] = 0
		horde.alive[i] = 1
		horde.health[i] = 1
		horde.set_pose(i, Vector3.FORWARD * depth + Vector3.RIGHT * lateral)
	game.attack(false)
	_step(10)
	_press(KEY_R)
	var reset_events: Array[int] = []
	var reset_explosions: Array[int] = []
	var fresh_combat: Variant = game.combat
	fresh_combat.wounded.connect(func(_at: Vector3, _dir: Vector3, _id: int): reset_events.append(1))
	fresh_combat.killed.connect(func(_at: Vector3, _dir: Vector3, _power: bool, _id: int, _heavy: bool): reset_events.append(1))
	fresh_combat.exploded.connect(func(_at: Vector3, _radius: float, gen: int): reset_explosions.append(gen))
	_step(70)
	check(reset_explosions.is_empty() and reset_events.is_empty() and int(game.combat.total) == 0
		and int(game.horde.living) == 180, "KEY_R wipes queued waves and blasts")

	# Direct reset also clears transient state.
	game.hp = 12
	game.started = true
	game.ground = Vector3.LEFT * 3.0
	game.dash_cd = 0.4
	game.combat.cooldown = 0.2
	game.reset()
	var reset_ground: Vector3 = game.ground
	var crowd_size: int = int(game.horde.positions.size())
	check(int(game.hp) == T.HP and not bool(game.started) and reset_ground.is_zero_approx()
		and is_zero_approx(float(game.dash_cd)) and float(game.combat.cooldown) == 0.0
		and int(game.combat.total) == 0 and int(game.combat.serial) == 0,
		"reset() wipes hero, cooldown and combat state")
	check(int(game.progress.xp) == 0 and int(game.progress.kills) == 0 and int(game.progress.level) == 0
		and int(game.progress.pending) == 0, "reset() wipes progress")
	check((crowd_size == 7 or crowd_size == 36 or crowd_size == 180)
		and int(game.horde.living) == crowd_size and int(game.run.phase) == WaveRun.FIGHT,
		"reset() rebuilds a valid showcase stage crowd")


func _heavy_damage(path: int) -> int:
	_prepare(1, path)
	if int(game.builds.path) != path:
		return -1
	_park()
	var horde: Variant = game.horde
	var spot: Vector3 = Vector3.FORWARD * minf(0.9, _blade_radius() * 0.5)
	horde.heavy[0] = 1
	horde.alive[0] = 1
	horde.health[0] = 10000
	horde.set_pose(0, spot)
	game.aim = Vector3.FORWARD
	game.attack(false)
	_step(6)
	if int(horde.alive[0]) == 0:
		return -2
	return 10000 - int(horde.health[0])


func _test_duelist_heavy() -> void:
	var standard: int = _heavy_damage(0)
	var duelist: int = _heavy_damage(1)
	check(standard > 0 and duelist > 0, "standard and duelist both wound a heavy target (%d / %d)"
		% [standard, duelist])
	check(duelist > standard, "duelist deals additional damage to a heavy target (%d > %d)"
		% [duelist, standard])


func _test_dash_once() -> void:
	_prepare(2, 2)
	check(int(game.showcase.stage) == 2 and int(game.builds.path) == 2, "dash build selected on stage 2")
	check(_ability("can_dash"), "dash build enables dash")
	_park()
	var horde: Variant = game.horde
	var target_pos: Vector3 = Vector3.RIGHT * 2.5
	horde.heavy[0] = 0
	horde.alive[0] = 1
	horde.health[0] = 10000
	horde.set_pose(0, target_pos)
	var events: Array[int] = []
	var combat: Variant = game.combat
	combat.wounded.connect(func(_at: Vector3, _dir: Vector3, _id: int): events.append(1))
	combat.killed.connect(func(_at: Vector3, _dir: Vector3, _power: bool, _id: int, _heavy: bool): events.append(1))
	game.aim = Vector3.RIGHT
	game.ground = Vector3.ZERO
	game.evade(Vector3.RIGHT)
	check(float(game.dash) > 0.0, "dash starts")
	var frames: int = 0
	while float(game.dash) > 0.0 and frames < 90:
		game.simulate(STEP, Vector3.ZERO)
		frames += 1
	_step(2)
	var end_ground: Vector3 = game.ground
	check(end_ground.x > target_pos.x + 1.0, "dash travels through and past the target")
	check(int(horde.health[0]) < 10000, "dash through enemy inflicts damage")
	check(int(horde.alive[0]) == 1, "dash target stays alive for damage accounting")
	check(events.size() == 1, "dash through enemy inflicts damage exactly once (events=%d)" % events.size())


func _test_lightning_jump() -> void:
	_prepare(1, 3)
	check(int(game.showcase.stage) == 1 and int(game.builds.path) == 3, "storm build selected on stage 1")
	_park()
	var horde: Variant = game.horde
	var radius: float = _blade_radius()
	var inside: Vector3 = Vector3.FORWARD * maxf(0.8, radius * 0.6)
	var outside: Vector3 = Vector3.FORWARD * (radius + 0.9)
	check(outside.length() > radius + 0.5, "lightning target starts outside blade reach")
	horde.heavy[0] = 0
	horde.heavy[1] = 0
	game.aim = Vector3.FORWARD
	var jumped: bool = false
	var outside_damage: int = 0
	for attempt in 3:
		horde.alive[0] = 1
		horde.alive[1] = 1
		horde.health[0] = 10000
		horde.health[1] = 10000
		horde.set_pose(0, inside)
		horde.set_pose(1, outside)
		game.attack(false)
		check(int(horde.health[0]) < 10000, "blade hits the first enemy on attempt %d" % (attempt + 1))
		for tick in 22:
			game.simulate(STEP, Vector3.ZERO)
			if int(horde.health[1]) < 10000:
				jumped = true
				outside_damage = 10000 - int(horde.health[1])
				break
		if jumped:
			break
	check(jumped and outside_damage > 0,
		"lightning jumps from the struck enemy to a target outside the blade (damage=%d)" % outside_damage)


func _test_late_finisher() -> void:
	_prepare(2, 0)
	check(int(game.showcase.stage) == 2 and int(game.builds.path) == 0
		and bool(game.combat.wave_explodes), "prepared late blade stage with explosive finisher")
	var horde: Variant = game.horde
	horde.respawn_time = 4.0
	horde.respawn_jitter = 0.0
	_park()
	game.aim = Vector3.FORWARD
	for i in 2:
		game.attack(false)
		_step(24)
	check(int(game.combat.combo) == 1, "two empty swings prime the finisher")
	var radius: float = _blade_radius()
	var indices: Array[int] = []
	for i in 8:
		var lateral: float = (float(i % 3) - 1.0) * 0.55
		var depth: float = radius + 0.9 + (0.2 if i >= 4 else 0.0)
		horde.heavy[i] = 0
		horde.alive[i] = 1
		horde.health[i] = 1
		horde.set_pose(i, Vector3.FORWARD * depth + Vector3.RIGHT * lateral)
		indices.append(i)
	var explosions: Array[int] = []
	var combat: Variant = game.combat
	combat.exploded.connect(func(_at: Vector3, _radius: float, gen: int): explosions.append(gen))
	game.attack(false)
	check(int(game.combat.combo) == 2, "third late swing is the finisher")
	_step(90)
	var all_dead: bool = true
	for i in indices:
		if int(horde.alive[i]) != 0 or int(horde.health[i]) != 0:
			all_dead = false
	check(all_dead, "late finisher wave kills the staged group")
	check(not explosions.is_empty() and explosions.has(1), "late finisher group kills trigger chain blasts")
	check(int(game.progress.xp) == 0 and int(game.progress.kills) == 0, "late finisher kills grant no XP")
