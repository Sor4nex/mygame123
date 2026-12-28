extends SceneTree

const Game := preload("res://main.tscn")
const Land := preload("res://scripts/terrain.gd")
const Horde := preload("res://scripts/horde.gd")
const Combat := preload("res://scripts/combat.gd")
const T := preload("res://scripts/tuning.gd")
const DT := 1.0 / 60.0
const DIAGONAL := Vector3(1, 0, 1) / sqrt(2.0)

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.instantiate()
	game.run_enabled = false
	root.add_child(game)
	game.set_physics_process(false)
	game.audio.muted = true
	game.horde.setup(0, T.ARENA, T.ENEMY_SPEED, 42)
	_walk_ramps(game)
	_ramp_wall(game)
	_wall_and_jump(game)
	_combat(game.horde)
	_pursuit(game.horde)
	game.free()
	quit(1 if _failures else 0)


func _walk_ramps(game) -> void:
	for direction: Vector3 in [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]:
		game.ground = direction * (Land.FOOT + 0.6)
		game._move_velocity = Vector3.ZERO
		var grounded := true
		for i in 60:
			game.simulate(DT, -direction)
			grounded = grounded and not game.jumping and game.height == 0.0
		var reached_top := is_equal_approx(Land.elevation(game.ground), Land.TOP)
		for i in 68:
			game.simulate(DT, direction)
			grounded = grounded and not game.jumping and game.height == 0.0
		_check(grounded and reached_top and Land.elevation(game.ground) == 0.0,
			"Walk up and down the ramp facing %s" % direction)


func _wall_and_jump(game) -> void:
	var rim := (Land.RIM + Land.HALF) / sqrt(2.0)
	game.ground = DIAGONAL * (rim + 0.6)
	game._move_velocity = Vector3.ZERO
	for i in 24:
		game.simulate(DT, -DIAGONAL)
	var stopped: float = game.ground.length()
	_check(stopped > rim and stopped < rim + 0.2, "Walking stops at the bevel wall")
	game.evade(-DIAGONAL)
	for i in 32:
		game.simulate(DT, -DIAGONAL)
	_check(game.ground.length() > rim and not game.jumping, "Grounded dash stops at the bevel wall")
	game.jump()
	var entered_from_air := false
	for i in 64:
		game.simulate(DT, -DIAGONAL if i < 24 else Vector3.ZERO)
		entered_from_air = entered_from_air or (game.jumping and Land.elevation(game.ground) == Land.TOP)
	_check(entered_from_air and not game.jumping and Land.elevation(game.ground) == Land.TOP,
		"Jump clears the bevel wall and lands on the deck")
	game.ground = DIAGONAL * (rim - 0.2)
	game._move_velocity = Vector3.ZERO
	game.jump()
	var left_in_air := false
	for i in 30:
		game.simulate(DT, DIAGONAL)
		left_in_air = left_in_air or (game.jumping and Land.elevation(game.ground) == 0.0 and game.height > Land.TOP)
	game.horde.setup(1, T.ARENA, 0.0, 42)
	game.horde.set_pose(0, game.ground + DIAGONAL * 1.5)
	game.attack(false)
	for i in 30:
		game.simulate(DT, Vector3.ZERO)
	_check(left_in_air and not game.jumping and Land.elevation(game.ground) == 0.0 and game.horde.alive[0] == 0,
		"Jump down from the deck and slam the enemy on the lower floor")


func _ramp_wall(game) -> void:
	var along := Land.RIM + 0.8
	game.ground = Vector3(along, 0, Land.HALF + 0.6)
	game._move_velocity = Vector3.ZERO
	for i in 12:
		game.simulate(DT, Vector3.FORWARD)
	_check(Land.elevation(game.ground) == 0.0 and game.ground.z < Land.HALF + 0.15,
		"Walking stops at the side of a ramp")
	game.ground = Vector3(along, 0, Land.HALF - 0.20)
	game._move_velocity = Vector3.ZERO
	for i in 12:
		game.simulate(DT, Vector3.BACK)
	_check(game.jumping and game.height > 0.0 and Land.elevation(game.ground) == 0.0,
		"Walking off the retaining wall starts a fall")
	for i in 45:
		game.simulate(DT, Vector3.ZERO)
	_check(not game.jumping and game.height == 0.0, "Falling lands on the lower floor")
	var other_side := Vector3(along, 0, -Land.HALF - 0.6)
	_check(not Land.can_enter(game.ground, other_side, 0.0),
		"A movement step cannot cross a retaining wall even when both endpoints are below it")


func _combat(crowd: Horde) -> void:
	var rim := (Land.RIM + Land.HALF) / sqrt(2.0)
	var low := DIAGONAL * (rim + 0.38)
	var high := DIAGONAL * (rim - 0.38)
	crowd.setup(1, T.ARENA, 0.0, 42)
	crowd.set_pose(0, high)
	var combat := Combat.new()
	combat.crowd = crowd
	combat.strike(low, -DIAGONAL, false)
	for i in 30:
		combat.step(DT, low)
	var damage := crowd.step(DT, low, true)
	_check(crowd.health[0] == T.GRUNT_HP and damage == 0, "Sword and contact damage respect the deck wall")
	crowd.set_pose(0, low + DIAGONAL * 0.78)
	_check(crowd.step(DT, low, true) > 0, "Enemy contact deals damage on the same floor")


func _pursuit(crowd: Horde) -> void:
	crowd.setup(1, T.ARENA, T.ENEMY_SPEED, 42)
	var targets: Array[Vector3] = [
		Vector3.ZERO, Vector3(4, 0, 3), Vector3(9, 0, 1.7), Vector3(6, 0, 4),
		Vector3(7, 0, Land.HALF - 0.05), Vector3(7, 0, Land.HALF + 0.05),
	]
	var checked := 0
	for target in targets:
		for i in 32:
			var radius := 5.7 if i % 2 == 0 else 15.0
			var start := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 32.0) * radius
			crowd.set_pose(0, start)
			var reached := false
			for tick in 650:
				crowd.step(DT, target, false)
				var current := crowd.positions[0]
				if current.distance_to(target) <= Horde.CONTACT_RADIUS and absf(Land.elevation(current) - Land.elevation(target)) < 0.65:
					reached = true
					break
			if not reached:
				_check(false, "Pursuit from %s to %s stalled at %s" % [start, target, crowd.positions[0]])
			else:
				checked += 1
	_check(checked == targets.size() * 32, "Enemies reach the deck, ramp and lower floor from all directions")


func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		_failures += 1
