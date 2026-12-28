extends SceneTree

const Game := preload("res://main.tscn")
const T := preload("res://scripts/tuning.gd")
const WaveRun := preload("res://scripts/wave_run.gd")
const STEP := 1.0 / 60.0

var failures := 0
var game

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func _park() -> void:
	for i in game.horde.positions.size():
		game.horde.set_pose(i, Vector3.BACK * 20.0)

func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	game._input(event)

func _step(n: int) -> void:
	for i in n:
		game.simulate(STEP, Vector3.ZERO)

func run() -> void:
	game = Game.instantiate()
	game.endless = true
	game.run_enabled = false
	root.add_child(game)
	game.set_physics_process(false)
	game.audio.muted = true
	check(game.endless and not game.run_enabled and game.in_fight(), "endless starts outside the campaign and is always in fight")
	check(game.horde.positions.size() == T.ENDLESS_CAP and game.horde.living == T.ENDLESS_CAP,
		"endless fills the 500 enemy cap")
	check(game.horde.heavy.count(1) == T.ENDLESS_CAP / T.ENDLESS_ARMOR_INTERVAL,
		"endless mixes armored enemies")
	check(game.horde.respawn_time == T.ENDLESS_RESPAWN_TIME and game.horde.respawn_inner == T.ENDLESS_RESPAWN_MIN,
		"endless uses quick perimeter respawns")
	check(is_equal_approx(game.combat.reach_scale, T.ENDLESS_REACH)
		and game.combat.finisher_rank == T.ENDLESS_FINISHER_RANK and game.combat.wave_explodes,
		"endless applies big reach and explosive third wave")

	# The same blade sweep reaches far beyond the base game.
	game.started = true
	game.horde.setup(8, T.ARENA, 0.0, 12)
	_park()
	# Armored slot 3 is the tall target: the base blade only reaches ~2.5 m forward.
	game.horde.set_pose(3, Vector3.FORWARD * 3.3)
	game.horde.set_pose(0, Vector3.FORWARD * 4.2)
	game.aim = Vector3.FORWARD
	game.attack(false)
	_step(25)
	check(game.horde.health[3] == T.HEAVY_HP - T.SWORD_DAMAGE and game.horde.health[0] == T.GRUNT_HP,
		"endless blade reaches past the base game range")
	game._reset_actor()

	# Third strike launches the big wave; its kills detonate in a chain.
	game.started = true
	game.horde.setup(8, T.ARENA, 0.0, 12)
	_park()
	for i in 4:
		game.horde.set_pose(i, Vector3.FORWARD * (5.6 + i * 0.35))
		game.horde.health[i] = T.HEAVY_HP if game.horde.heavy[i] != 0 else T.GRUNT_HP
	var waves: Array = []
	var explosions: Array = []
	game.combat.finisher_wave.connect(func(at: Vector3, dir: Vector3, inner: float, outer: float): waves.append([inner, outer]))
	game.combat.exploded.connect(func(at: Vector3, radius: float, gen: int): explosions.append(gen))
	game.aim = Vector3.FORWARD
	game.attack(false)
	_step(25)
	game.attack(false)
	_step(25)
	check(waves.is_empty() and explosions.is_empty(), "first two strikes launch no wave")
	game.attack(false)
	_step(25)
	check(waves.size() == 1 and waves[0][1] > T.REACH * T.ENDLESS_REACH * 1.5,
		"third strike launches a wide wave")
	_step(40)
	check(game.combat.total == 4 and explosions.size() >= 1 and explosions.has(1),
		"wave kills explode and chain through the group")
	check(game.progress.kills == 0, "endless keeps its own score instead of the campaign XP")

	# Dead enemies keep refilling the cap.
	game.reset()
	for i in 10:
		game.horde.kill(i, Vector3.FORWARD)
	check(game.horde.living == T.ENDLESS_CAP - 10, "kills lower the living count")
	for i in 100:
		game.horde.rest(STEP)
	check(game.horde.living == game.horde.positions.size(), "endless refills the capped horde")
	check(game.horde.positions[0].length() >= T.ARENA * (T.ENDLESS_RESPAWN_MIN - 0.01),
		"respawns arrive from the outer ring")

	# Survival clock lives in run.remaining; phase never leaves FIGHT.
	var clock: float = game.run.remaining
	game.hp = 100
	game.started = true
	game.advance_run(2.5)
	check(is_equal_approx(game.run.remaining, clock + 2.5) and game.run.phase == WaveRun.FIGHT and game.in_fight(),
		"endless counts survival time without a wave phase")
	game.started = false
	game.advance_run(2.5)
	check(is_equal_approx(game.run.remaining, clock + 2.5), "survival clock waits for the first action")

	# F4 switches between the campaign and endless; F1/F2 are sandbox-only.
	_press(KEY_F4)
	check(not game.endless and game.run_enabled and game.horde.living == WaveRun.ENEMIES[0],
		"F4 switches back to the five-wave campaign")
	_press(KEY_F4)
	check(game.endless and not game.run_enabled and game.horde.living == T.ENDLESS_CAP,
		"F4 switches to endless and refills the cap")
	_press(KEY_F1)
	_press(KEY_F2)
	check(not game.empowered and game.count_index == 0 and game.horde.living == T.ENDLESS_CAP,
		"F1 and F2 do nothing in endless")

	# Measured dash: about a second of travel, and attacks are allowed mid-dash.
	_park()
	game.started = true
	game.aim = Vector3.RIGHT
	game.horde.set_pose(0, Vector3.RIGHT * 5.5)
	var start: Vector3 = game.ground
	game.evade(Vector3.RIGHT)
	for i in 5:
		game.simulate(STEP, Vector3.ZERO)
	game.attack(false)
	check(game.dash > 0.0 and game.combat.swing >= 0.0 and game.combat.serial > 0,
		"attack starts during the dash")
	var frames := 5
	while game.dash > 0.0 and frames < 200:
		game.simulate(STEP, Vector3.ZERO)
		frames += 1
	check(absi(frames - roundi(T.DASH_TIME / STEP)) <= 1, "dash lasts about a second")
	check(is_equal_approx(game.ground.distance_to(start), game._dash_travel(T.DASH_TIME)),
		"dash covers its measured distance")
	# The victim may already respawn during the 0.95 s dash, so check the kill score.
	check(game.combat.total >= 1, "dash attack kills along the way")

	# Reset rebuilds the endless arena.
	game.reset()
	check(game.endless and game.horde.living == T.ENDLESS_CAP and game.run.remaining == 0.0
		and not game.started, "reset restores the endless arena and clock")
	game.free()
	quit(1 if failures else 0)
