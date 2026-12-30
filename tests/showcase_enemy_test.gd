extends SceneTree

const Game := preload("res://main.tscn")
const T := preload("res://scripts/tuning.gd")
const Land := preload("res://scripts/terrain.gd")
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


func _prepare(stage: int) -> void:
	_press(_stage_key(stage))
	_press(KEY_R)


func _park() -> void:
	var horde: Variant = game.horde
	for i in int(horde.positions.size()):
		horde.set_pose(i, FAR)


func _count_variant(horde: Variant, value: int) -> int:
	var total := 0
	for i in int(horde.variant.size()):
		if int(horde.variant[i]) == value:
			total += 1
	return total


func _find_variant(horde: Variant, value: int) -> int:
	for i in int(horde.variant.size()):
		if int(horde.variant[i]) == value:
			return i
	return -1


func _expected_hp(horde: Variant, value: int) -> int:
	if value == int(horde.VARIANT_GRUNT):
		return int(T.GRUNT_HP)
	if value == int(horde.VARIANT_ARMORED):
		return int(T.HEAVY_HP)
	if value == int(horde.VARIANT_RUNNER):
		return 60
	if value == int(horde.VARIANT_ELITE):
		return 600
	return -1


func _scales(horde: Variant) -> Array[float]:
	var values: Array[float] = []
	for i in int(horde.positions.size()):
		values.append(float(horde.visual_scale_at(i)))
	return values


func _crowd_ok(horde: Variant) -> bool:
	var count := int(horde.positions.size())
	if count <= 0 or int(horde.variant.size()) != count or int(horde.health.size()) != count:
		return false
	if int(horde.alive.size()) != count or int(horde.living) != count:
		return false
	var grunt_scale_max := -1.0
	var runner_scale_max := -1.0
	var elite_scale_min := INF
	for i in count:
		if int(horde.alive[i]) != 1:
			return false
		var value := int(horde.variant[i])
		var expected := _expected_hp(horde, value)
		if expected <= 0:
			return false
		if int(horde.max_health_at(i)) != expected or int(horde.health[i]) != expected:
			return false
		var scale := float(horde.visual_scale_at(i))
		if not (scale > 0.05) or is_nan(scale) or is_inf(scale):
			return false
		if value == int(horde.VARIANT_GRUNT):
			grunt_scale_max = maxf(grunt_scale_max, scale)
		elif value == int(horde.VARIANT_RUNNER):
			runner_scale_max = maxf(runner_scale_max, scale)
		elif value == int(horde.VARIANT_ELITE):
			elite_scale_min = minf(elite_scale_min, scale)
	if elite_scale_min < INF:
		if grunt_scale_max >= 0.0 and not (elite_scale_min > grunt_scale_max):
			return false
		if runner_scale_max >= 0.0 and not (elite_scale_min > runner_scale_max):
			return false
	return true


func _isolate_elite() -> int:
	var horde: Variant = game.horde
	var elite := _find_variant(horde, int(horde.VARIANT_ELITE))
	if elite < 0:
		return -1
	for i in int(horde.positions.size()):
		if i != elite:
			horde.set_pose(i, FAR)
	horde.set_pose(elite, Vector3.FORWARD * 1.7)
	horde._slam_cd[elite] = 0.0
	return elite


func _begin_slam(elite: int) -> bool:
	game.simulate(STEP, Vector3.ZERO)
	return not is_zero_approx(float(game.horde._slam_timer[elite]))


func _slam_state_clear(horde: Variant) -> bool:
	var count := int(horde.positions.size())
	if int(horde._slam_timer.size()) != count or int(horde._slam_lock.size()) != count \
			or int(horde._slam_cd.size()) != count:
		return false
	for i in count:
		if not is_zero_approx(float(horde._slam_timer[i])):
			return false
		if horde._slam_lock[i].length_squared() > 0.000001:
			return false
		if not is_zero_approx(float(horde._slam_cd[i])):
			return false
	return true


func run() -> void:
	var node: Node = Game.instantiate()
	game = node
	root.add_child(node)
	game.set_physics_process(false)
	game.audio.muted = true
	var horde: Variant = game.horde
	check(game.showcase != null, "showcase is active when launched with --showcase")
	if game.showcase == null or horde == null \
			or not horde.has_method("max_health_at") or not horde.has_method("visual_scale_at"):
		check(false, "required showcase enemy APIs are present")
		quit(1)
		return
	_test_stages()
	_test_elite_resistance()
	_test_locked_slam()
	_test_slam_escape()
	_test_slam_kill()
	_test_reset_clears_slam()
	print("Showcase enemy tests: %d failure(s)" % failures)
	game.free()
	quit(1 if failures else 0)


func _test_stages() -> void:
	_prepare(0)
	var horde: Variant = game.horde
	var n0 := int(horde.positions.size())
	check(n0 > 0 and int(horde.variant.size()) == n0
		and _count_variant(horde, int(horde.VARIANT_GRUNT)) == n0,
		"stage 0 spawns only grunts (%d)" % n0)
	check(_crowd_ok(horde), "stage 0 starts with variant max HP and scales")

	_prepare(1)
	horde = game.horde
	var n1 := int(horde.positions.size())
	var runners1 := _count_variant(horde, int(horde.VARIANT_RUNNER))
	var elites1 := _count_variant(horde, int(horde.VARIANT_ELITE))
	check(n1 > 0 and runners1 > 0 and elites1 == 1,
		"stage 1 has runners and one elite (runners=%d elites=%d of %d)" % [runners1, elites1, n1])
	check(_crowd_ok(horde), "stage 1 starts with variant max HP and scales")

	_prepare(2)
	horde = game.horde
	var n2 := int(horde.positions.size())
	var runners2 := _count_variant(horde, int(horde.VARIANT_RUNNER))
	var elites2 := _count_variant(horde, int(horde.VARIANT_ELITE))
	check(n2 > 0 and runners2 > 0 and elites2 == 3,
		"stage 2 has runners and three elites (runners=%d elites=%d of %d)" % [runners2, elites2, n2])
	check(_crowd_ok(horde), "stage 2 starts with variant max HP and scales")
	var scales_before := _scales(horde)
	var elite := _find_variant(horde, int(horde.VARIANT_ELITE))
	var runner := _find_variant(horde, int(horde.VARIANT_RUNNER))
	var killed: bool = horde.hit(elite, Vector3.FORWARD, 10000, 0.0)
	var wounded: bool = not horde.hit(runner, Vector3.FORWARD, 15, 0.0)
	check(killed and int(horde.alive[elite]) == 0 and wounded and int(horde.health[runner]) == 45,
		"stage 2 elite and runner change state before reset")
	_press(KEY_R)
	check(_crowd_ok(horde), "KEY_R restores stage 2 variant max HP and scales")
	var scales_after := _scales(horde)
	var scales_same := scales_after.size() == scales_before.size()
	if scales_same:
		for i in scales_before.size():
			if absf(scales_after[i] - scales_before[i]) > 0.0001:
				scales_same = false
				break
	check(scales_same, "KEY_R restores per-enemy visual scales")
	check(_count_variant(horde, int(horde.VARIANT_ELITE)) == 3
		and _count_variant(horde, int(horde.VARIANT_RUNNER)) == runners2,
		"KEY_R rebuilds stage 2 variant counts")


func _test_elite_resistance() -> void:
	_prepare(0)
	check(not bool(game.combat.elite_resistance), "stage 0 keeps elite explosive resistance off")
	_prepare(1)
	check(not bool(game.combat.elite_resistance), "stage 1 keeps elite explosive resistance off")
	_prepare(2)
	var horde: Variant = game.horde
	check(bool(game.combat.elite_resistance), "stage 2 enables elite explosive resistance")
	var elite := _isolate_elite()
	if elite < 0:
		check(false, "stage 2 contains an elite for resistance check")
		return
	var scale := float(game.combat.damage_scale)
	var direct_base := int(game.combat.profile.damage[0])
	var direct_expected := roundi(float(direct_base) * scale)
	var direct_hp := int(horde.health[elite])
	check(direct_hp == 600, "late elite starts at 600 HP")
	var struck: bool = game.combat.strike(game.ground, Vector3.FORWARD, false)
	var direct_loss := direct_hp - int(horde.health[elite])
	check(struck and direct_loss == direct_expected and direct_loss > 0,
		"late elite takes full direct sword damage (%d)" % direct_loss)

	_prepare(2)
	horde = game.horde
	elite = _isolate_elite()
	if elite < 0:
		check(false, "stage 2 contains an elite for wave resistance check")
		return
	horde.set_pose(elite, FAR)
	check(game.combat.strike(game.ground, Vector3.FORWARD, false), "late wave setup strike 1")
	for tick in 22:
		game.combat.step(STEP, game.ground)
	check(game.combat.strike(game.ground, Vector3.FORWARD, false), "late wave setup strike 2")
	for tick in 22:
		game.combat.step(STEP, game.ground)
	scale = float(game.combat.damage_scale)
	var blade := float(game.combat.blade_radius())
	var inner := blade / float(T.STRETCH)
	var rank := maxi(int(game.combat.finisher_rank), 1)
	var outer := inner * (1.55 + 0.16 * float(rank - 1))
	check(outer > blade + 0.7, "late finisher wave reaches beyond the direct blade")
	var spot := clampf((blade + outer) * 0.5, blade + 0.55, outer - 0.15)
	horde.set_pose(elite, Vector3.FORWARD * spot)
	var wave_hp := int(horde.health[elite])
	var wave_struck: bool = game.combat.strike(game.ground, Vector3.FORWARD, false)
	check(wave_struck and int(horde.health[elite]) == wave_hp,
		"late wave setup does not hit the elite with the direct blade")
	for tick in ceili(float(T.WAVE_TIME) / STEP) + 2:
		game.combat.step(STEP, game.ground)
	var wave_full := roundi(float(int(T.POWER_DAMAGE)) * scale)
	var wave_reduced := roundi(float(roundi(float(int(T.POWER_DAMAGE)) * 0.14)) * scale)
	var wave_loss := wave_hp - int(horde.health[elite])
	check(wave_loss == wave_reduced and wave_loss > 0 and wave_loss < wave_full,
		"late 600-HP elite resists explosive wave (%d vs %d full)" % [wave_loss, wave_full])

	_prepare(2)
	horde = game.horde
	elite = _isolate_elite()
	if elite < 0:
		check(false, "stage 2 contains an elite for blast resistance check")
		return
	scale = float(game.combat.damage_scale)
	game.combat._begin()
	var blast_hp := int(horde.health[elite])
	game.combat._area(horde.positions[elite], float(T.BLAST_RADIUS), game.combat.serial, 1,
		int(T.BLAST_DAMAGE), 0.0)
	var blast_full := roundi(float(int(T.BLAST_DAMAGE)) * scale)
	var blast_reduced := roundi(float(roundi(float(int(T.BLAST_DAMAGE)) * 0.14)) * scale)
	var blast_loss := blast_hp - int(horde.health[elite])
	check(blast_loss == blast_reduced and blast_loss > 0 and blast_loss < blast_full,
		"late 600-HP elite resists blast damage (%d vs %d full)" % [blast_loss, blast_full])


func _test_locked_slam() -> void:
	_prepare(2)
	var horde: Variant = game.horde
	var windup := float(horde.SLAM_WINDUP)
	var recovery := float(horde.SLAM_RECOVERY)
	var slam_damage := int(horde.SLAM_DAMAGE)
	check(absf(windup - 1.05) < 0.001 and absf(recovery - 0.55) < 0.001
		and absf(float(horde.SLAM_RANGE) - 2.6) < 0.001 and slam_damage == 42,
		"elite slam tuning matches windup/recovery/range/damage")
	var elite := _isolate_elite()
	if elite < 0:
		check(false, "stage 2 contains an elite to slam")
		return
	var hp0 := int(game.hp)
	check(_begin_slam(elite), "isolated elite starts a slam telegraph in range")
	var lock: Vector3 = horde._slam_lock[elite]
	check(lock.distance_to(Vector3.ZERO) < 0.05, "slam lock stores the hero deck position at cast start")
	check(int(game.hp) == hp0, "slam telegraph start deals no damage")
	var lock_fixed := true
	var hit_at := -1.0
	var elapsed := 0.0
	for tick in 180:
		var before := int(game.hp)
		game.simulate(STEP, Vector3.ZERO)
		elapsed += STEP
		if int(game.hp) != before:
			hit_at = elapsed
			break
		if lock.distance_to(horde._slam_lock[elite]) > 0.02:
			lock_fixed = false
	check(hit_at > 0.0 and hit_at >= windup - 0.05 and hit_at <= windup + 0.10,
		"slam lands after the %.2fs windup (hit at %.3fs)" % [windup, hit_at])
	check(lock_fixed, "slam lock stays fixed while the telegraph ticks")
	var lost := hp0 - int(game.hp)
	check(lost == slam_damage, "slam deals exactly %d damage on its single hit (got %d)" % [slam_damage, lost])
	var recovery_loss := 0
	var recovery_ticks := ceili(recovery / STEP) + 2
	for tick in recovery_ticks:
		var before := int(game.hp)
		game.simulate(STEP, Vector3.ZERO)
		if int(game.hp) < before:
			recovery_loss += before - int(game.hp)
	check(recovery_loss == 0 and hp0 - int(game.hp) == slam_damage,
		"no contact or second hit during slam recovery")


func _test_slam_escape() -> void:
	_prepare(2)
	var horde: Variant = game.horde
	var elite := _isolate_elite()
	if elite < 0:
		check(false, "stage 2 contains an elite for escape test")
		return
	check(_begin_slam(elite), "slam telegraph starts for escape check")
	var lock: Vector3 = horde._slam_lock[elite]
	var slam_range := float(horde.SLAM_RANGE)
	var spot := lock + Vector3.RIGHT * (slam_range + 0.25)
	check(absf(Land.elevation(spot) - Land.elevation(lock)) < 0.05
		and spot.distance_to(lock) > slam_range,
		"escape spot is on the same deck just outside the locked circle")
	game.ground = spot
	game.height = 0.0
	var hp_before := int(game.hp)
	var ticks := ceili((float(horde.SLAM_WINDUP) + float(horde.SLAM_RECOVERY)) / STEP) + 4
	var hurt := 0
	for tick in ticks:
		var before := int(game.hp)
		game.simulate(STEP, Vector3.ZERO)
		hurt += maxi(0, before - int(game.hp))
	check(hurt == 0 and int(game.hp) == hp_before,
		"stepping just outside the locked circle avoids all slam damage")


func _test_slam_kill() -> void:
	_prepare(2)
	var horde: Variant = game.horde
	var elite := _isolate_elite()
	if elite < 0:
		check(false, "stage 2 contains an elite for interrupt test")
		return
	check(_begin_slam(elite), "slam telegraph starts for interrupt check")
	var killed: bool = horde.hit(elite, Vector3.FORWARD, 10000, 0.0)
	check(killed and int(horde.alive[elite]) == 0, "elite is killed during the windup")
	var hp_before := int(game.hp)
	var ticks := ceili((float(horde.SLAM_WINDUP) + float(horde.SLAM_RECOVERY)) / STEP) + 4
	var hurt := 0
	for tick in ticks:
		var before := int(game.hp)
		game.simulate(STEP, Vector3.ZERO)
		hurt += maxi(0, before - int(game.hp))
	check(hurt == 0 and int(game.hp) == hp_before,
		"elite killed during windup never deals slam damage")


func _test_reset_clears_slam() -> void:
	_prepare(2)
	var horde: Variant = game.horde
	var elite := _isolate_elite()
	if elite < 0:
		check(false, "stage 2 contains an elite for reset test")
		return
	check(_begin_slam(elite), "slam telegraph starts before KEY_R")
	for tick in 8:
		game.simulate(STEP, Vector3.ZERO)
	_press(KEY_R)
	horde = game.horde
	check(_slam_state_clear(horde), "KEY_R clears slam timers, locks and cooldowns")
	check(_crowd_ok(horde), "KEY_R rebuilds a full-health stage 2 crowd after a slam")
	_park()
	var hp_before := int(game.hp)
	var hurt := 0
	for tick in 100:
		var before := int(game.hp)
		game.simulate(STEP, Vector3.ZERO)
		hurt += maxi(0, before - int(game.hp))
	check(hurt == 0 and int(game.hp) == hp_before and _slam_state_clear(horde),
		"no delayed slam fires after KEY_R")

	_prepare(2)
	horde = game.horde
	elite = _isolate_elite()
	if elite < 0:
		check(false, "stage 2 contains an elite for stage-switch reset")
		return
	check(_begin_slam(elite), "slam telegraph starts before stage switch")
	_press(KEY_1)
	horde = game.horde
	var n := int(horde.positions.size())
	check(_slam_state_clear(horde) and _crowd_ok(horde)
		and _count_variant(horde, int(horde.VARIANT_GRUNT)) == n,
		"stage switch clears special state and rebuilds a clean stage 0 crowd")
