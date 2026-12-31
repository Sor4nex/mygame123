extends SceneTree

const Game := preload("res://main.tscn")
const Horde := preload("res://scripts/horde.gd")
const Rules := preload("res://scripts/dojo_rules.gd")
const T := preload("res://scripts/tuning.gd")
const STEP: float = 1.0 / 60.0
const STAGE: int = 1
const ORIGIN: Vector3 = Vector3.ZERO
const FWD: Vector3 = Vector3.FORWARD
const RIGHT: Vector3 = Vector3.RIGHT
const LEFT: Vector3 = Vector3.LEFT
const FAR: Vector3 = Vector3(0.0, 0.0, 22.0)
const DASH_END: Vector3 = Vector3(6.0, 0.0, 0.0)
const BASE: int = 28

var _game: Variant
var _lab: Variant
var _checks: int = 0
var _failures: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_game = Game.instantiate()
	root.add_child(_game); _game.set_physics_process(false); _game.audio.muted = true
	var hud: Variant = _game.hud
	if hud != null: hud.set_process(false)
	await process_frame
	_check("--dojo" in args and _game.lab != null and _game.showcase != null and _game.builds == null,
		"runs standalone dojo with -- --dojo and real main scene")
	if _game.lab == null:
		_finish()
		return
	_lab = _game.lab
	_test_circle_cut(); _test_circle_area(); _test_duel(); _test_momentum(); _test_shackles()
	_finish()

func _finish() -> void:
	print("Dojo skills tests: %d checks, %d failure(s)" % [_checks, _failures])
	if _game != null: _game.free()
	quit(1 if _failures else 0)

func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1; print("FAIL ", label)

func _setup(spec: int, ranks: Dictionary) -> void:
	_lab.spec = spec; _lab.clear_skills(); _lab.level = 2
	var values: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	for key in ranks.keys():
		var id: int = int(key)
		values[id] = int(ranks[key])
	_lab.ranks = values; _lab.invincible = true; _lab.menu = ""
	_game.showcase.stage = STAGE; _game.reset(); _game.suspended = false
	_game.ground = ORIGIN; _game.aim = FWD; _park()

func _park() -> void:
	var h: Variant = _game.horde
	for i in int(h.positions.size()): h.place(i, FAR)

func _step() -> void:
	_game.simulate(STEP, Vector3.ZERO)

func _tick(frames: int) -> void:
	for _i in frames: _step()

func _finish_dash() -> int:
	var frames: int = 0
	while float(_game.dash) > 0.0 and frames < 120:
		_step(); frames += 1
	return frames

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _grunt_slot(skip: Array[int]) -> int:
	var variants: PackedByteArray = _game.horde.variant
	for i in variants.size():
		if int(variants[i]) == Horde.VARIANT_GRUNT and not (i in skip): return i
	return -1

func _elite_slots() -> Array[int]:
	var result: Array[int] = []; var variants: PackedByteArray = _game.horde.variant
	for i in variants.size():
		if int(variants[i]) == Horde.VARIANT_ELITE: result.append(i)
	return result

func _health(slot: int) -> int:
	var raw: Variant = _game.horde.get("health")
	var health: PackedInt32Array = raw
	return int(health[slot])

func _stage_slot(slot: int, variant_id: int, pos: Vector3) -> void:
	var h: Variant = _game.horde
	h.set_variant(slot, variant_id)
	var raw: Variant = h.get("health")
	var health: PackedInt32Array = raw
	health[slot] = 100000; h.set("health", health); h.place(slot, pos)

func _strike(direction: Vector3) -> bool:
	_game.aim = direction
	var combat: Variant = _game.combat
	var serial_before: int = int(combat.serial)
	var accepted: bool = bool(combat.strike(_game.ground, direction, false))
	return accepted and int(combat.serial) > serial_before

func _prime_circle_misses() -> void:
	_park(); _strike(FWD); _tick(24); _strike(FWD); _tick(24)

func _effect_radius(kind: String) -> float:
	var raw: Variant = _lab.battle.get("effects")
	if not (raw is Array): return -1.0
	for value in (raw as Array):
		var ev: Dictionary = value as Dictionary
		if String(ev.get("kind", "")) == kind: return float(ev.get("radius", 0.0))
	return -1.0

func _dash_pinned(slots: Array[int], poses: Array[Vector3]) -> Vector3:
	_game.aim = RIGHT; _game.ground = ORIGIN; _game.evade(RIGHT)
	var frames: int = 0
	while float(_game.dash) > 0.0 and frames < 120:
		for k in slots.size(): _game.horde.place(slots[k], poses[k])
		_step(); frames += 1
	return _game.ground

func _test_circle_cut() -> void:
	_setup(Rules.SPEC_BLADE, {Rules.SK_CIRCLE: 1}); _prime_circle_misses()
	var h: Variant = _game.horde
	var near_slot: int = _grunt_slot([]); var far_slot: int = _grunt_slot([near_slot])
	_stage_slot(near_slot, Horde.VARIANT_GRUNT, Vector3(0.0, 0.0, 1.5))
	_stage_slot(far_slot, Horde.VARIANT_GRUNT, Vector3(0.0, 0.0, 3.9))
	var near_before: int = _health(near_slot); var far_before: int = _health(far_slot)
	var accepted: bool = _strike(FWD); var combat: Variant = _game.combat
	var expected: int = roundi(float(BASE) * Rules.circle_pct(1))
	_check(accepted and near_before - _health(near_slot) == expected and far_before == _health(far_slot),
		"circle rank 1 third miss swing hits behind for %d, not at 3.9m" % expected)
	_check(is_zero_approx(float(combat.ring_cd)), "free circle does not consume spin cooldown")
	_check(absf(_effect_radius("circle") - Rules.circle_radius(1, Rules.SPEC_BLADE)) < 0.001, "circle rank 1 Blade emits its 3.5m radius")
	_tick(24)
	var push_moved: float = (h.positions[near_slot] as Vector3).z - 1.5
	_check(push_moved > Rules.circle_push(Rules.SPEC_BLADE) * 0.65, "circle pushes the light target away (%.2fm)" % push_moved)
	var serial_before: int = int(combat.serial); _game.aim = FWD; _game.attack(true)
	_check(int(combat.serial) > serial_before and float(combat.ring_cd) > 0.0, "spin stays available right after the free circle")
	_setup(Rules.SPEC_BLADE, {Rules.SK_CIRCLE: 2}); _prime_circle_misses(); h = _game.horde
	var rank2_slot: int = _grunt_slot([])
	_stage_slot(rank2_slot, Horde.VARIANT_GRUNT, Vector3(0.0, 0.0, 3.9))
	var rank2_before: int = _health(rank2_slot); var rank2_hit: bool = _strike(FWD)
	var rank2_damage: int = rank2_before - _health(rank2_slot)
	var rank2_expected: int = roundi(float(BASE) * Rules.circle_pct(2))
	_check(rank2_hit and rank2_damage == rank2_expected, "circle rank 2 hits at 3.9m for %d (got %d)" % [rank2_expected, rank2_damage])
	_check(absf(_effect_radius("circle") - Rules.circle_radius(2, Rules.SPEC_BLADE)) < 0.001, "circle rank 2 Blade radius is 3.7m")

func _test_circle_area() -> void:
	_setup(Rules.SPEC_RUSH, {Rules.SK_CIRCLE: 2, Rules.SK_WIDE: 1}); var h: Variant = _game.horde
	var spin_slot: int = _grunt_slot([]); var spin_far: int = _grunt_slot([spin_slot])
	_stage_slot(spin_slot, Horde.VARIANT_GRUNT, FWD * 2.8); _stage_slot(spin_far, Horde.VARIANT_GRUNT, FWD * 3.0)
	var spin_before: int = _health(spin_slot); var spin_far_before: int = _health(spin_far)
	_game.aim = FWD; _game.attack(true)
	var spin_expected: int = roundi(float(T.RING_DAMAGE) * Rules.area_mult(2))
	_check(spin_before - _health(spin_slot) == spin_expected and spin_far_before == _health(spin_far),
		"rank 2 whirlwind with wide deals %d at 2.8m, not 3.0m" % spin_expected)
	var battle: Variant = _lab.battle
	var slam_radius: float = float(battle.slam_radius(_lab, T.SLAM_RADIUS))
	var expected_radius: float = Rules.slam_radius(Rules.SPEC_RUSH, false) + Rules.area_bonus(2)
	_check(absf(slam_radius - expected_radius) < 0.001, "rank 2 slam reticle radius is %.2fm with wide" % expected_radius)
	_setup(Rules.SPEC_RUSH, {Rules.SK_CIRCLE: 2, Rules.SK_WIDE: 1, Rules.SK_GRAVITY: 1}); h = _game.horde
	var slam_slot: int = _grunt_slot([]); var slam_far: int = _grunt_slot([slam_slot])
	_stage_slot(slam_slot, Horde.VARIANT_GRUNT, FWD * 3.1); _stage_slot(slam_far, Horde.VARIANT_GRUNT, FWD * 3.4)
	var slam_before: int = _health(slam_slot); var slam_far_before: int = _health(slam_far)
	_game.aim = FWD; _game.jump(); _game.attack(false); _step()
	var slam_expected: int = roundi(float(BASE) * Rules.slam_mult(Rules.SPEC_RUSH, 2, false) * Rules.area_mult(2))
	_check(slam_before - _health(slam_slot) == slam_expected and slam_far_before == _health(slam_far),
		"rank 2 slam with wide deals %d at 3.1m, not 3.4m" % slam_expected)
	_check(absf(_effect_radius("gravity") - Rules.gravity_radius(1)) < 0.001, "area bonus leaves gravity pull radius unchanged")

func _test_duel() -> void:
	_setup(Rules.SPEC_DUELIST, {Rules.SK_DUEL: 1}); var h: Variant = _game.horde
	var elites: Array[int] = _elite_slots(); var focus_slot: int = elites[0]; var other_slot: int = elites[1]
	_stage_slot(focus_slot, Horde.VARIANT_ELITE, FWD * 1.5); _strike(FWD)
	var battle: Variant = _lab.battle
	_check(int(battle.focus) == focus_slot, "duel setup focuses the aimed captain")
	var grunt: int = _grunt_slot([focus_slot, other_slot])
	var pf: Vector3 = DASH_END + RIGHT; var po: Vector3 = DASH_END + FWD; var pg: Vector3 = DASH_END - RIGHT
	_park(); _stage_slot(focus_slot, Horde.VARIANT_ELITE, pf); _stage_slot(other_slot, Horde.VARIANT_ELITE, po)
	_stage_slot(grunt, Horde.VARIANT_GRUNT, pg)
	var hp_f: int = _health(focus_slot); var hp_o: int = _health(other_slot); var hp_g: int = _health(grunt)
	var center: Vector3 = _dash_pinned([focus_slot, other_slot, grunt], [pf, po, pg])
	_check(_flat(center, DASH_END) < 0.25 and absf(_effect_radius("duel") - Rules.duel_radius(1)) < 0.001,
		"duel triggers at dash end with rank 1 radius %.2f" % Rules.duel_radius(1))
	_tick(18)
	var out_f: float = _flat(h.positions[focus_slot], center) - _flat(pf, center)
	var out_o: float = _flat(h.positions[other_slot], center) - _flat(po, center)
	var out_g: float = _flat(h.positions[grunt], center) - _flat(pg, center)
	_check(out_f < 0.15 and out_o > 0.3 and out_g > Rules.duel_push(1) * 0.75, "duel spares only the focused captain and pushes all other living enemies")
	_check(_health(focus_slot) == hp_f and _health(other_slot) == hp_o and _health(grunt) == hp_g
		and int(battle.focus) == focus_slot and int(battle.stacks) == 0, "duel push deals no damage and changes no focus")
	_setup(Rules.SPEC_DUELIST, {Rules.SK_DUEL: 1}); h = _game.horde; elites = _elite_slots()
	var near_slot: int = elites[0]; var far_slot: int = elites[1]
	var pn: Vector3 = DASH_END + FWD; var pfar: Vector3 = DASH_END + RIGHT * 2.0
	_stage_slot(near_slot, Horde.VARIANT_ELITE, pn); _stage_slot(far_slot, Horde.VARIANT_ELITE, pfar)
	battle = _lab.battle; hp_f = _health(near_slot); hp_o = _health(far_slot)
	center = _dash_pinned([near_slot, far_slot], [pn, pfar]); _tick(18)
	out_f = _flat(h.positions[near_slot], center) - _flat(pn, center)
	out_o = _flat(h.positions[far_slot], center) - _flat(pfar, center)
	_check(out_f < 0.15 and out_o > 0.3, "no-focus duel spares the nearest elite in area and pushes the farther one")
	_check(_health(near_slot) == hp_f and _health(far_slot) == hp_o
		and int(battle.focus) == -1 and int(battle.stacks) == 0, "nearest-elite fallback deals no damage and creates no focus")
	_setup(Rules.SPEC_DUELIST, {Rules.SK_DUEL: 1}); h = _game.horde
	grunt = _grunt_slot([])
	var below: Vector3 = DASH_END + FWD * 2.7
	_stage_slot(grunt, Horde.VARIANT_GRUNT, below)
	battle = _lab.battle
	center = _dash_pinned([grunt], [below])
	_tick(10)
	_check(not _game.combat._clear_path(center, below) and absf(h.positions[grunt].z - below.z) < 0.1,
		"duel push leaves a grunt below the ramp unmoved")

func _walk_until(distance: float) -> float:
	var moved: float = 0.0; var frames: int = 0
	while moved < distance and frames < 180:
		var before: Vector3 = _game.ground
		_game.simulate(STEP, RIGHT); moved += _flat(before, _game.ground); frames += 1
	return moved

func _test_momentum() -> void:
	_setup(Rules.SPEC_BLADE, {Rules.SK_MOMENTUM: 1}); var battle: Variant = _lab.battle
	var moved: float = _walk_until(4.2)
	_check(moved >= 4.2 and absf(float(battle.momentum_bonus) - 0.2) < 0.001,
		"normal movement charges 10%% per 2m (%.2fm, bonus %.2f)" % [moved, float(battle.momentum_bonus)])
	_check(_strike(FWD) and is_zero_approx(float(battle.momentum_bonus)), "momentum bonus is consumed even by a miss")
	_setup(Rules.SPEC_BLADE, {Rules.SK_MOMENTUM: 1}); battle = _lab.battle; _walk_until(4.2)
	var h: Variant = _game.horde; var slot: int = _grunt_slot([]); var target_pos: Vector3 = _game.ground + FWD
	_stage_slot(slot, Horde.VARIANT_GRUNT, target_pos); var before: int = _health(slot); _strike(FWD)
	var expected: int = roundi(float(BASE) * 1.2); var damage: int = before - _health(slot)
	_check(damage == expected and is_zero_approx(float(battle.momentum_bonus)),
		"charged next swing deals %d once and clears bonus (got %d)" % [expected, damage])
	for _i in 24:
		target_pos = _game.ground + FWD; h.place(slot, target_pos); _step()
	var before_next: int = _health(slot); _strike(FWD); var next_damage: int = before_next - _health(slot)
	_check(next_damage == int(_game.combat.profile.damage[1]), "following swing uses normal combo damage without momentum (got %d)" % next_damage)
	_setup(Rules.SPEC_RUSH, {Rules.SK_MOMENTUM: 1}); battle = _lab.battle
	var start: Vector3 = _game.ground; _game.aim = RIGHT; _game.evade(RIGHT); _finish_dash()
	var dash_distance: float = _flat(start, _game.ground); var cap: float = Rules.momentum_cap(1)
	_check(dash_distance > 5.0 and absf(float(battle.momentum_bonus) - cap) < 0.001,
		"rush dash doubles actual distance into cap %.2f (%.2fm, bonus %.2f)" % [cap, dash_distance, float(battle.momentum_bonus)])

func _walk_during_zone(rank: int) -> float:
	_setup(Rules.SPEC_RUSH, {Rules.SK_SHACKLES: rank}); var h: Variant = _game.horde
	var slot: int = _grunt_slot([]); var start_pos: Vector3 = Vector3(-2.0, 0.0, 0.0)
	_stage_slot(slot, Horde.VARIANT_GRUNT, start_pos); _game.aim = RIGHT; _game.evade(RIGHT)
	var frames: int = 0
	while float(_game.dash) > 0.0 and frames < 120:
		h.place(slot, start_pos); _step(); frames += 1
	_tick(24)
	return _flat(start_pos, h.positions[slot])

func _test_shackles() -> void:
	var control: float = _walk_during_zone(0); var slowed: float = _walk_during_zone(1)
	var ratio: float = slowed / maxf(control, 0.001); var expected_ratio: float = 1.0 - Rules.shackle_slow(1)
	_check(ratio < 0.85 and absf(ratio - expected_ratio) < 0.05,
		"rank 1 shackles slow actual travel to %.2f of control (expected %.2f)" % [ratio, expected_ratio])
	var h: Variant = _game.horde; var centers: PackedVector3Array = h.slow_centers
	_check(centers.size() == 1 and _flat(centers[0], ORIGIN) < 0.05
		and absf(float(h.slow_radius) - Rules.SHACKLE_RADIUS) < 0.001
		and absf(float(h.slow_fraction) - Rules.shackle_slow(1)) < 0.001,
		"shackle zone sits at dash origin with radius 3 and rank 1 slow")
	_park(); _tick(185); centers = h.slow_centers
	_check(centers.size() == 1, "shackle zone persists before its 4s lifetime ends")
	_tick(45); centers = h.slow_centers
	_check(centers.is_empty(), "shackle zone expires after its 4s lifetime")
	_setup(Rules.SPEC_RUSH, {Rules.SK_SHACKLES: 1})
	_game.aim = RIGHT; _game.evade(RIGHT); _finish_dash(); _tick(50)
	_game.aim = LEFT; _game.evade(LEFT); _finish_dash(); h = _game.horde; centers = h.slow_centers
	_check(centers.size() == 2 and absf(float(h.slow_fraction) - Rules.shackle_slow(1)) < 0.001, "overlapping shackle zones keep one slow fraction without stacking")
	_setup(Rules.SPEC_SHADOW, {Rules.SK_SHACKLES: 1})
	_game.aim = RIGHT; _game.evade(RIGHT); _finish_dash(); h = _game.horde
	var shadows: Array = _lab.battle.get("shadows") as Array; var clone_pos: Vector3 = ORIGIN
	for value in shadows:
		var sh: Variant = value
		if float(sh.get("remaining")) > 0.0:
			clone_pos = sh.get("pos") as Vector3; break
	centers = h.slow_centers
	_check(centers.size() == 1 and _flat(centers[0], clone_pos) < 0.05, "shadow shackle zone follows the active clone")
	_park(); _tick(240); centers = h.slow_centers
	_check(centers.size() == 1 and _flat(centers[0], clone_pos) < 0.05, "shadow shackle zone outlives 4s while its 5s clone lives")
	_tick(60); centers = h.slow_centers
	_check(centers.is_empty(), "shadow shackle zone disappears with its clone")
