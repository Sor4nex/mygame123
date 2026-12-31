extends SceneTree

const Game := preload("res://main.tscn")
const T := preload("res://scripts/tuning.gd")
const Rules := preload("res://scripts/dojo_rules.gd")
const STEP: float = 1.0 / 60.0
const EXPECTED_DASH_TRAVEL: float = 6.0
const FAR: Vector3 = Vector3(0.0, 0.0, 22.0)

var game: Variant
var lab: Variant
var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func _finish() -> void:
	print("Dojo motion tests: %d checks, %d failure(s)" % [checks, failures])
	if game != null:
		game.free()
	quit(1 if failures else 0)


func run() -> void:
	var node: Node = Game.instantiate()
	game = node
	root.add_child(node)
	game.set_physics_process(false)
	if game.audio != null:
		game.audio.muted = true
	lab = game.lab
	if lab == null or game.showcase == null or game.builds != null:
		check(false, "dojo mode is available for motion tests")
		_finish()
		return
	_test_dash_contract()
	_test_dash_timesteps()
	_finish()


func _setup(spec: int, stage: int, level: int, ranks: Dictionary) -> void:
	lab.spec = spec
	lab.clear_skills()
	lab.level = level
	var values: PackedInt32Array = PackedInt32Array()
	values.resize(Rules.SKILL_COUNT)
	for key in ranks.keys():
		var id: int = int(key)
		if id >= 0 and id < values.size():
			values[id] = int(ranks[key])
	lab.ranks = values
	lab.invincible = true
	lab.menu = ""
	game.showcase.stage = stage
	game.reset()
	_park()


func _park() -> void:
	var horde: Variant = game.horde
	var positions: PackedVector3Array = horde.positions
	for i in positions.size():
		horde.set_pose(i, FAR)


func _test_dash_contract() -> void:
	var specs: Array[int] = [
		Rules.SPEC_BLADE, Rules.SPEC_DUELIST, Rules.SPEC_RUSH, Rules.SPEC_SHADOW,
	]
	var expected_travel: float = EXPECTED_DASH_TRAVEL
	for spec in specs:
		_setup(spec, 1, 2, {})
		var start: Vector3 = game.ground
		game.aim = Vector3.RIGHT
		game.dash_cd = 0.0
		game.evade(Vector3.RIGHT)
		var dash_cd: float = Rules.dash_cd(spec)
		check(absf(float(game.dash) - Rules.DASH_TIME) < 0.001,
			"spec %d dojo dash starts with Rules.DASH_TIME" % spec)
		check(absf(float(game.dash_cd) - dash_cd) < 0.001,
			"spec %d dojo dash starts with Rules.dash_cd %.1f" % [spec, dash_cd])
		check(float(game.ground.x) < 0.01, "spec %d dash starts at rest" % spec)
		var all_guarded: bool = true
		var moved_before_final: float = 0.0
		for tick in 15:
			if tick == 14:
				moved_before_final = float(game.ground.x)
			var vulnerable: bool = bool(game._step_actor(STEP, Vector3.ZERO))
			if vulnerable:
				all_guarded = false
		var final_tick_move: float = float(game.ground.x) - moved_before_final
		var travelled: float = Vector2(game.ground.x - start.x, game.ground.z - start.z).length()
		check(all_guarded, "spec %d dash guards every tick including the final tick" % spec)
		check(final_tick_move > 0.01, "spec %d final dash tick still travels" % spec)
		check(absf(travelled - expected_travel) < 0.03,
			"spec %d dojo dash travel %.3fm (expected %.3fm)" % [spec, travelled, expected_travel])
		check(is_zero_approx(float(game.dash)), "spec %d dash ends after 15 ticks" % spec)
		var cd_after_dash: float = maxf(0.0, dash_cd - 15.0 * STEP)
		check(absf(float(game.dash_cd) - cd_after_dash) < 0.02,
			"spec %d dash cooldown ticks during dash (expected %.3f, got %.3f)"
			% [spec, cd_after_dash, float(game.dash_cd)])
		if spec == Rules.SPEC_RUSH:
			var guard_elapsed: float = 0.0
			var rush_vulnerable: bool = false
			for i in 90:
				var vulnerable: bool = bool(game._step_actor(STEP, Vector3.ZERO))
				guard_elapsed += STEP
				if vulnerable:
					rush_vulnerable = true
					break
			check(rush_vulnerable and absf(guard_elapsed - 0.5) < 0.04,
				"rush post-dash guard lasts about 0.5s before vulnerability (%.3fs)"
				% guard_elapsed)
		else:
			var vulnerable_after: bool = bool(game._step_actor(STEP, Vector3.ZERO))
			check(vulnerable_after, "spec %d hero is vulnerable right after the dash" % spec)
		var ground_after: Vector3 = game.ground
		var cd_before_retry: float = float(game.dash_cd)
		game.evade(Vector3.RIGHT)
		check(is_zero_approx(float(game.dash)) and game.ground.distance_to(ground_after) < 0.001
			and absf(float(game.dash_cd) - cd_before_retry) < 0.001,
			"spec %d repeat dash is rejected during cooldown" % spec)
		var waited: int = 0
		while float(game.dash_cd) > 0.0 and waited < 300:
			game._step_actor(STEP, Vector3.ZERO)
			waited += 1
		var expected_wait: int = int(ceil(cd_before_retry / STEP))
		check(waited >= expected_wait - 1 and waited <= expected_wait + 1,
			"spec %d cooldown lasts %.2fs (%d frames, expected about %d)"
			% [spec, cd_before_retry, waited, expected_wait])
		check(is_zero_approx(float(game.dash_cd)), "spec %d cooldown reaches zero" % spec)
		game.evade(Vector3.RIGHT)
		check(absf(float(game.dash) - Rules.DASH_TIME) < 0.001
			and absf(float(game.dash_cd) - Rules.dash_cd(spec)) < 0.001,
			"spec %d dash is accepted again after cooldown" % spec)


func _test_dash_timesteps() -> void:
	var specs: Array[int] = [
		Rules.SPEC_BLADE, Rules.SPEC_DUELIST, Rules.SPEC_RUSH, Rules.SPEC_SHADOW,
	]
	var timesteps: Array[float] = [1.0 / 30.0, 1.0 / 120.0, 1.0 / 20.0]
	for spec in specs:
		for dt in timesteps:
			_setup(spec, 1, 2, {})
			var start: Vector3 = game.ground
			game.aim = Vector3.RIGHT
			game.dash_cd = 0.0
			game.evade(Vector3.RIGHT)
			var all_guarded: bool = true
			var elapsed: float = 0.0
			var ticks: int = 0
			while float(game.dash) > 0.0 and ticks < 1000:
				var step_dt: float = minf(float(game.dash), dt)
				var vulnerable: bool = bool(game._step_actor(step_dt, Vector3.ZERO))
				if vulnerable:
					all_guarded = false
				elapsed += step_dt
				ticks += 1
			var travelled: float = Vector2(game.ground.x - start.x, game.ground.z - start.z).length()
			check(all_guarded,
				"spec %d dt %.4f dash guards every tick" % [spec, dt])
			check(absf(travelled - EXPECTED_DASH_TRAVEL) < 0.03,
				"spec %d dt %.4f dash travel %.3fm (expected %.3fm)"
				% [spec, dt, travelled, EXPECTED_DASH_TRAVEL])
			check(absf(elapsed - Rules.DASH_TIME) < 0.001 and is_zero_approx(float(game.dash)),
				"spec %d dt %.4f dash lasts %.4fs (expected %.4fs)"
				% [spec, dt, elapsed, Rules.DASH_TIME])
			if spec == Rules.SPEC_RUSH:
				var guard_elapsed: float = 0.0
				var rush_vulnerable: bool = false
				for i in 240:
					var vulnerable: bool = bool(game._step_actor(dt, Vector3.ZERO))
					guard_elapsed += dt
					if vulnerable:
						rush_vulnerable = true
						break
				check(rush_vulnerable and absf(guard_elapsed - 0.5) <= 0.04,
					"spec %d dt %.4f rush post-dash guard lasts about 0.5s (%.4fs)"
					% [spec, dt, guard_elapsed])
			else:
				var vulnerable_after: bool = bool(game._step_actor(dt, Vector3.ZERO))
				check(vulnerable_after,
					"spec %d dt %.4f hero is vulnerable right after the dash" % [spec, dt])
