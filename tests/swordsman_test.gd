extends SceneTree

# Headless check for S02/S03: the starter showcase swordsman profile and the
# showcase action gates, without touching the legacy training / campaign /
# endless / sandbox baseline.

const Combat := preload("res://scripts/combat.gd")
const Horde := preload("res://scripts/horde.gd")
const AttackProfile := preload("res://scripts/attack_profile.gd")
const T := preload("res://scripts/tuning.gd")
const STEP := 1.0 / 60.0

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_profiles()
	_starter_combo_over_time()
	_starter_geometry_and_push()
	_legacy_baseline()
	_gates()
	quit(0 if _failures == 0 else 1)


func _profiles() -> void:
	var starter = AttackProfile.make_starter()
	_check(starter.radius == 1.9 and starter.arc == 90.0
		and starter.damage[0] == 28 and starter.damage[1] == 32 and starter.damage[2] == 45
		and starter.push[0] == 0.10 and starter.push[1] == 0.12 and starter.push[2] == 1.30,
		"starter profile 1.9 m / 90 deg / 28-32-45 / 0.10-0.12-1.30")
	var legacy = AttackProfile.make_legacy()
	_check(legacy.radius == T.SWING_RADIUS and legacy.arc == T.SWING_ARC
		and legacy.damage[0] == T.SWORD_DAMAGE and legacy.damage[1] == T.SWORD_DAMAGE
		and legacy.damage[2] == T.SWORD_DAMAGE and legacy.push[0] == T.SWORD_PUSH
		and legacy.push[2] == T.SWORD_PUSH,
		"legacy profile keeps the training baseline constants")


func _starter_combo_over_time() -> void:
	var enemies := Horde.new()
	root.add_child(enemies)
	enemies.setup(4, T.ARENA, T.ENEMY_SPEED, 50)
	var combat := Combat.new()
	combat.crowd = enemies
	combat.profile = AttackProfile.make_starter()
	var origin := Vector3.ZERO
	enemies.set_pose(0, Vector3.FORWARD * 1.4)   # grunt in the cone
	enemies.set_pose(3, Vector3.FORWARD * 1.6)   # heavy in the cone
	enemies.set_pose(1, Vector3.LEFT * 10.0)     # parked chaser, proves the horde moves
	enemies.set_pose(2, Vector3.BACK * 10.0)

	_check(combat.strike(origin, Vector3.FORWARD, false), "starter strike 1 accepted")
	_check(enemies.health[0] == 100 - 28 and enemies.alive[0] == 1,
		"first starter hit takes the grunt 100 -> 72")
	_check(enemies.health[3] == T.HEAVY_HP - 28, "first starter hit damages the heavy")
	_advance_moving(combat, enemies, origin, 22)

	_check(combat.strike(origin, Vector3.FORWARD, false) and combat.combo == 1,
		"starter strike 2 accepted in the combo")
	_check(enemies.health[0] == 100 - 28 - 32 and enemies.alive[0] == 1,
		"second starter hit takes the grunt 72 -> 40")
	_advance_moving(combat, enemies, origin, 22)

	_check(combat.strike(origin, Vector3.FORWARD, false) and combat.combo == 2,
		"starter strike 3 accepted in the combo")
	_check(enemies.alive[0] == 0 and enemies.health[0] == 0,
		"third starter hit kills the grunt at 45")
	_check(enemies.health[3] == T.HEAVY_HP - 28 - 32 - 45,
		"heavy survives the full starter combo")
	enemies.free()


func _starter_geometry_and_push() -> void:
	var enemies := Horde.new()
	root.add_child(enemies)
	enemies.setup(6, T.ARENA, 0.0, 50, 1000)
	var combat := Combat.new()
	combat.crowd = enemies
	combat.profile = AttackProfile.make_starter()
	_check(is_equal_approx(combat.blade_radius(), 1.9) and is_equal_approx(combat.blade_arc(), 90.0),
		"starter exposes radius 1.9 and arc 90")
	combat.reach_scale = 2.0
	_check(is_equal_approx(combat.blade_radius(), 3.8), "reach_scale multiplies the blade radius once")
	combat.reach_scale = 1.0
	enemies.set_pose(0, Vector3.FORWARD * 2.0)                      # inside 1.9 + body
	enemies.set_pose(1, Vector3.FORWARD * 2.4)                      # outside the cone reach
	enemies.set_pose(2, _polar(Vector3.FORWARD, 40.0, 1.2))         # inside 45 degrees
	enemies.set_pose(3, _polar(Vector3.FORWARD, 50.0, 1.2))         # outside 45 degrees
	enemies.set_pose(4, Vector3.BACK * 10.0)
	enemies.set_pose(5, Vector3.LEFT * 10.0)
	combat.strike(Vector3.ZERO, Vector3.FORWARD, false)
	_check(enemies.health[0] == 100 - 28 and enemies.health[2] == 100 - 28,
		"cone radius 1.9 and arc 90 hit the front and the 40 degree target")
	_check(enemies.health[1] == 100 and enemies.health[3] == 100 and enemies.health[4] == 100,
		"cone misses beyond 2.23 m and beyond 45 degrees")
	enemies.free()

	_check(absf(_push_of(0) - 0.10) < 0.01, "first starter hit pushes 0.10 m")
	_check(absf(_push_of(1) - 0.12) < 0.01, "second starter hit pushes 0.12 m")
	_check(absf(_push_of(2) - 1.30) < 0.01, "third starter hit pushes survivors 1.30 m")


func _push_of(combo_index: int) -> float:
	var enemies := Horde.new()
	root.add_child(enemies)
	enemies.setup(4, T.ARENA, 0.0, 50)
	var combat := Combat.new()
	combat.crowd = enemies
	combat.profile = AttackProfile.make_starter()
	for i in 3:
		enemies.set_pose(i, Vector3.LEFT * 12.0)
	enemies.set_pose(3, Vector3.FORWARD * 1.5)
	var origin := Vector3.ZERO
	for k in combo_index:
		combat.strike(origin, Vector3.BACK, false)
		_advance(combat, enemies, origin, 20)
	var before: Vector3 = enemies.positions[3]
	_check(combat.strike(origin, Vector3.FORWARD, false), "measured strike at combo %d" % combo_index)
	enemies.step(Horde.HIT_STUN, Vector3.ZERO, false)
	var moved: float = enemies.positions[3].distance_to(before)
	enemies.free()
	return moved


func _legacy_baseline() -> void:
	var enemies := Horde.new()
	root.add_child(enemies)
	enemies.setup(4, T.ARENA, 0.0, 50)
	var combat := Combat.new()
	combat.crowd = enemies
	_check(is_equal_approx(combat.blade_radius(), T.SWING_RADIUS)
		and is_equal_approx(combat.blade_arc(), T.SWING_ARC),
		"default profile keeps legacy radius 2.86 and arc 100")
	enemies.set_pose(0, Vector3.FORWARD * 2.0)
	enemies.set_pose(1, Vector3.FORWARD * 3.4)
	enemies.set_pose(2, Vector3.BACK * 2.0)
	enemies.set_pose(3, Vector3.LEFT * 10.0)
	combat.strike(Vector3.ZERO, Vector3.FORWARD, false)
	_check(enemies.alive[0] == 0, "legacy kills a grunt in one 115 damage hit")
	_check(enemies.health[1] == T.GRUNT_HP and enemies.health[2] == T.GRUNT_HP,
		"legacy cone keeps its 2.86 m reach and 100 degree front")
	enemies.free()


func _gates() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.audio.muted = true

	game.showcase = null
	game.builds = null
	game.run_enabled = true
	game.endless = false
	game.reset()
	_check(game.can_dash() and game.can_spin() and game.can_slam(),
		"outside showcase unlocks dash, whirlwind and slam")
	game.evade(Vector3.RIGHT)
	_check(game.dash > 0.0, "outside showcase dash executes")

	var showcase_script = load("res://scripts/showcase.gd")
	game.showcase = showcase_script.new()
	game.builds = load("res://scripts/showcase_builds.gd").new()
	game.endless = false
	game.run_enabled = true
	game.showcase.stage = 0
	game.reset()
	_check(not game.can_dash() and not game.can_spin() and not game.can_slam(),
		"showcase stage 0 locks dash, whirlwind and slam")
	game.evade(Vector3.RIGHT)
	_check(is_zero_approx(game.dash) and not game.started,
		"showcase stage 0 locked dash is ignored")
	game.attack(true)
	_check(game.combat.ring_cd <= 0.0 and not game.started,
		"showcase stage 0 locked whirlwind is ignored")
	game.jump()
	for i in 8:
		game.simulate(STEP, Vector3.ZERO)
	_check(game.jumping, "showcase jump stays available")
	game.attack(false)
	_check(not game.diving, "showcase stage 0 locked jump slam is ignored")

	game.showcase.stage = 1
	game.reset()
	_check(game.can_dash() and game.can_spin() and not game.can_slam(),
		"showcase stage 1 unlocks dash and whirlwind")
	game.evade(Vector3.RIGHT)
	_check(game.dash > 0.0, "showcase stage 1 dash executes")
	game.reset()
	game.attack(true)
	_check(game.combat.ring_cd > 0.0, "showcase stage 1 whirlwind executes")
	game.jump()
	for i in 8:
		game.simulate(STEP, Vector3.ZERO)
	game.attack(false)
	_check(not game.diving, "showcase stage 1 locked jump slam is ignored")

	game.showcase.stage = 2
	game.reset()
	_check(game.can_dash() and game.can_spin() and game.can_slam(),
		"showcase stage 2 unlocks dash, whirlwind and jump slam")
	game.jump()
	for i in 8:
		game.simulate(STEP, Vector3.ZERO)
	game.attack(false)
	_check(game.diving, "showcase stage 2 jump slam executes")
	game.free()


func _advance(combat, enemies, origin: Vector3, frames: int) -> void:
	for frame in frames:
		enemies.step(STEP, origin, false)
		combat.step(STEP, origin)


func _advance_moving(combat, enemies, origin: Vector3, frames: int) -> void:
	var before: Vector3 = enemies.positions[1]
	_advance(combat, enemies, origin, frames)
	_check((enemies.positions[1] - before).length() > 0.05,
		"horde keeps chasing the hero between strikes")


func _polar(heading: Vector3, degrees: float, distance: float) -> Vector3:
	return heading.rotated(Vector3.UP, deg_to_rad(degrees)) * distance


func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		_failures += 1
