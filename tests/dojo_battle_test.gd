extends SceneTree

const Game := preload("res://main.tscn")
const T := preload("res://scripts/tuning.gd")
const Horde := preload("res://scripts/horde.gd")

const STEP: float = 1.0 / 60.0
const FAR: Vector3 = Vector3(0.0, 0.0, 22.0)
const FWD: Vector3 = Vector3.FORWARD
const RIGHT: Vector3 = Vector3.RIGHT
const STAGE_COUNTS: Array[int] = [7, 36, 180]
const STAGE_ELITES: Array[int] = [1, 2, 5]
const STAGE_REACH: Array[float] = [2.45, 2.95, 3.6]
const BASE_DAMAGE: Array[int] = [28, 32, 45]
const WAVE_LEVELS: Array[int] = [2, 4, 7, 10]
const WAVE_PCTS: Array[float] = [0.20, 0.40, 0.70, 1.00]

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
	print("Dojo battle tests: %d checks, %d failure(s)" % [checks, failures])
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
	if not _validate_environment():
		_finish()
		return
	_test_ui_offers_and_freeze()
	_test_lab_methods_only_mutate_data()
	_test_stages_and_actions()
	_test_spec_blade_wave()
	_test_spec_duelist()
	_test_spec_rush()
	_test_spec_shadow()
	_test_skill_split()
	_test_skill_wide()
	_test_skill_bleed()
	_test_skill_execute()
	_test_skill_fire()
	_test_skill_gravity()
	_test_skill_echo()
	_test_skill_delayed()
	_test_reset_clears_battle()
	_finish()


# ---------------------------------------------------------------------------
# Public state and input helpers.

func _validate_environment() -> bool:
	check(game.showcase != null, "dojo enables showcase")
	check(game.builds == null, "dojo disables showcase builds")
	check(not bool(game.endless), "dojo keeps endless disabled")
	check(bool(game.run_enabled), "dojo keeps run_enabled true")
	var lab_obj: Variant = game.lab
	var ui_obj: Variant = game.dojo_ui
	check(lab_obj != null, "lab exists")
	check(ui_obj != null, "dojo_ui exists")
	if lab_obj == null or ui_obj == null or game.showcase == null:
		return false
	lab = lab_obj
	var lab_script: Script = lab.get_script() as Script
	check(lab_script != null and lab_script.resource_path.ends_with("scripts/dojo.gd"),
		"lab is scripts/dojo.gd")
	var battle_obj: Variant = lab.battle
	check(battle_obj != null, "lab owns battle")
	if battle_obj == null:
		return false
	var battle_script: Script = battle_obj.get_script() as Script
	check(battle_script != null and battle_script.resource_path.ends_with("scripts/dojo_battle.gd"),
		"battle is scripts/dojo_battle.gd")
	if battle_script != null:
		check(String(battle_script.get_instance_base_type()) == "RefCounted",
			"battle extends RefCounted")
	check(battle_obj.has_method("reset") and battle_obj.has_method("step") and battle_obj.has_method("on_dash"),
		"battle exposes reset, step and on_dash")
	check(int(lab.spec) == -1 and int(lab.level) == 2 and int(lab.ranks.size()) == 8
		and bool(lab.invincible) and String(lab.menu) == "spec",
		"lab starts with contract defaults")
	var ranks: PackedInt32Array = lab.ranks
	var ranks_zero: bool = true
	for rank in ranks:
		if int(rank) != 0:
			ranks_zero = false
	check(ranks_zero, "lab starts with zero ranks")
	check(int(lab.used()) == 0, "lab starts with no learned skills")
	check(int(lab.offers.size()) == 3 and _unique_three(_offer_array()), "dojo opens with three real spec offers")
	check(int(game.showcase.stage) == 0, "dojo starts on arena 0")
	check(int(battle_obj.focus) == -1 and int(battle_obj.stacks) == 0 and not bool(battle_obj.impulse)
		and is_zero_approx(float(battle_obj.shadow_time)) and float(battle_obj.shadow_swing) < 0.0
		and _effect_count() == 0, "battle starts clean")
	var combat: Variant = game.combat
	check(combat != null and combat.dojo == lab, "combat.dojo points at lab")
	var stored_ref: bool = false
	var raw_properties: Variant = lab.get_property_list()
	for entry_value in raw_properties:
		var entry: Dictionary = entry_value as Dictionary
		var prop: String = String(entry.get("name", ""))
		if prop in ["game", "g", "combat", "_game", "_g", "_combat"]:
			stored_ref = true
	check(not stored_ref, "lab stores no game or combat reference")
	return true


func _press(key: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	event.echo = false
	game._input(event)


func _click(position: Vector2, button: MouseButton) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = button
	event.pressed = true
	game._input(event)


func _num_key(card: int) -> Key:
	match card:
		1:
			return KEY_1
		2:
			return KEY_2
		_:
			return KEY_3


func _step(count: int, move: Vector3 = Vector3.ZERO) -> void:
	for i in count:
		game.simulate(STEP, move)


func _attack() -> bool:
	var combat: Variant = game.combat
	var before: int = int(combat.serial)
	game.attack(false)
	return int(combat.serial) > before


func _dirty_combat() -> bool:
	var combat: Variant = game.combat
	var before: int = int(combat.serial)
	var accepted: bool = bool(combat.strike(game.ground, FWD, false))
	return accepted and int(combat.serial) > before


func _offer_array() -> Array[int]:
	var result: Array[int] = []
	var source: Variant = lab.offers
	for value in source:
		result.append(int(value))
	return result


func _ranks_copy() -> PackedInt32Array:
	var ranks: PackedInt32Array = lab.ranks
	return ranks.duplicate()


func _rank(id: int) -> int:
	var ranks: PackedInt32Array = lab.ranks
	return int(ranks[id])


func _unique_three(values: Array[int]) -> bool:
	return values.size() == 3 and values[0] != values[1] and values[0] != values[2] and values[1] != values[2]


func _offers_equal(a: Array[int], b: Array[int]) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i] != b[i]:
			return false
	return true


func _ranks_equal(expected: PackedInt32Array) -> bool:
	var ranks: PackedInt32Array = lab.ranks
	if ranks.size() != expected.size():
		return false
	for i in ranks.size():
		if int(ranks[i]) != int(expected[i]):
			return false
	return true


func _setup(spec: int, stage: int, level: int, ranks: Dictionary, invincible: bool = true, menu: String = "") -> void:
	lab.spec = spec
	lab.clear_skills()
	lab.level = level
	var values: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0])
	for key in ranks.keys():
		var id: int = int(key)
		if id >= 0 and id < values.size():
			values[id] = int(ranks[key])
	lab.ranks = values
	lab.invincible = invincible
	lab.menu = menu
	game.showcase.stage = stage
	game.reset()


func _reset_spec_menu() -> void:
	lab.spec = -1
	lab.clear_skills()
	lab.level = 2
	lab.invincible = true
	lab.menu = "spec"
	lab.roll_specs()
	game.showcase.stage = 0
	game.reset()


func _positions_copy() -> PackedVector3Array:
	var horde: Variant = game.horde
	var positions: PackedVector3Array = horde.positions
	return positions.duplicate()


func _same_positions(before: PackedVector3Array) -> bool:
	var now: PackedVector3Array = _positions_copy()
	if now.size() != before.size():
		return false
	for i in now.size():
		if before[i].distance_squared_to(now[i]) > 0.000001:
			return false
	return true


func _horde() -> Variant:
	return game.horde


func _positions() -> PackedVector3Array:
	var horde: Variant = game.horde
	var positions: PackedVector3Array = horde.positions
	return positions


func _count() -> int:
	var positions: PackedVector3Array = _positions()
	return positions.size()


func _living() -> int:
	var horde: Variant = game.horde
	return int(horde.living)


func _get_health(slot: int) -> int:
	var horde: Variant = game.horde
	var health: PackedInt32Array = horde.health
	return int(health[slot])


func _is_alive(slot: int) -> bool:
	var horde: Variant = game.horde
	var alive: PackedByteArray = horde.alive
	return int(alive[slot]) != 0


func _life_id(slot: int) -> int:
	var horde: Variant = game.horde
	var ids: PackedInt32Array = horde.life_ids
	return int(ids[slot])


func _set_health(slot: int, value: int) -> void:
	var horde: Variant = game.horde
	var health: PackedInt32Array = horde.health
	health[slot] = value
	horde.health = health


func _set_variant_health(slot: int, variant_id: int, value: int) -> void:
	var horde: Variant = game.horde
	horde.set_variant(slot, variant_id)
	_set_health(slot, value)


func _pose(slot: int, pos: Vector3) -> void:
	var horde: Variant = game.horde
	horde.set_pose(slot, pos)


func _park() -> void:
	var horde: Variant = game.horde
	var positions: PackedVector3Array = horde.positions
	for i in positions.size():
		horde.set_pose(i, FAR)


func _elite_slots() -> Array[int]:
	var result: Array[int] = []
	var horde: Variant = game.horde
	var variants: PackedByteArray = horde.variant
	for i in variants.size():
		if int(variants[i]) == Horde.VARIANT_ELITE:
			result.append(i)
	return result


func _grunt_slot() -> int:
	var horde: Variant = game.horde
	var variants: PackedByteArray = horde.variant
	for i in variants.size():
		if int(variants[i]) == Horde.VARIANT_GRUNT:
			return i
	for i in variants.size():
		if int(variants[i]) != Horde.VARIANT_ELITE:
			return i
	return 0


func _one_hit(slot: int, variant_id: int, health_value: int, pos: Vector3, spacing: int) -> int:
	_park()
	_set_variant_health(slot, variant_id, health_value)
	_pose(slot, pos)
	game.aim = FWD
	var before: int = _get_health(slot)
	_attack()
	_step(spacing)
	return before - _get_health(slot)


func _effects() -> Array[Dictionary]:
	var battle_obj: Variant = lab.battle
	var raw: Variant = battle_obj.effects
	var result: Array[Dictionary] = []
	for value in raw:
		var ev: Dictionary = value as Dictionary
		result.append(ev)
	return result


func _effect_count(kind: String = "") -> int:
	var effects: Array[Dictionary] = _effects()
	if kind.is_empty():
		return effects.size()
	var count: int = 0
	for ev in effects:
		if String(ev.get("kind", "")) == kind:
			count += 1
	return count


func _find_effect(kind: String) -> Dictionary:
	var effects: Array[Dictionary] = _effects()
	for ev in effects:
		if String(ev.get("kind", "")) == kind:
			return ev
	return {}


func _effect_valid(ev: Dictionary) -> bool:
	if ev.is_empty():
		return false
	if not (ev.has("kind") and ev.has("at") and ev.has("dir") and ev.has("radius")
			and ev.has("age") and ev.has("life")):
		return false
	var kind_ok: bool = ev["kind"] is String
	var at_ok: bool = ev["at"] is Vector3
	var dir_ok: bool = ev["dir"] is Vector3
	var radius_ok: bool = ev["radius"] is float or ev["radius"] is int
	var age_ok: bool = ev["age"] is float or ev["age"] is int
	var life_ok: bool = ev["life"] is float or ev["life"] is int
	if not (kind_ok and at_ok and dir_ok and radius_ok and age_ok and life_ok):
		return false
	return float(ev["life"]) > 0.0 and float(ev["age"]) >= 0.0


func _all_effects_valid() -> bool:
	var effects: Array[Dictionary] = _effects()
	for ev in effects:
		if not _effect_valid(ev):
			return false
	return true


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ---------------------------------------------------------------------------
# Menu, offers, freeze and restart.

func _test_ui_offers_and_freeze() -> void:
	_reset_spec_menu()
	check(String(lab.menu) == "spec" and _unique_three(_offer_array()),
		"menu opens with real spec offers")
	var serial_before: int = int(game.combat.serial)
	var hp_before: int = int(game.hp)
	var positions_before: PackedVector3Array = _positions_copy()
	var effects_before: int = _effect_count()
	_click(Vector2(2.0, 2.0), MOUSE_BUTTON_LEFT)
	_press(KEY_SPACE)
	_press(KEY_SHIFT)
	for i in 20:
		game._physics_process(STEP)
	check(int(game.combat.serial) == serial_before and float(game.combat.swing) < 0.0
		and int(game.hp) == hp_before and _effect_count() == effects_before,
		"open menu freezes combat input and simulation")
	check(_same_positions(positions_before), "open menu freezes the horde")
	check(int(lab.spec) == -1 and String(lab.menu) == "spec" and _offer_array().size() == 3,
		"freeze leaves the pending choice untouched")

	for card in 3:
		_reset_spec_menu()
		var offers: Array[int] = _offer_array()
		var expected: int = offers[card]
		check(_dirty_combat(), "spec menu card %d test starts dirty" % (card + 1))
		_press(_num_key(card + 1))
		check(int(lab.spec) == expected, "number %d selects spec offer %d" % [card + 1, expected])
		check(String(lab.menu) == "skills", "spec card %d opens skills" % (card + 1))
		check(int(lab.used()) == 0 and int(lab.level) == 2, "new spec starts with empty skills")
		check(int(lab.offers.size()) == 3 and _unique_three(_offer_array()),
			"new spec rolls three real skill offers")
		check(int(game.combat.serial) == 0 and float(game.combat.swing) < 0.0,
			"choosing spec card %d resets combat" % (card + 1))

	# The loop above ended in skills for the real spec chosen with card 3.
	var chosen_spec: int = int(lab.spec)
	for card in 3:
		var offers: Array[int] = _offer_array()
		check(offers.size() == 3 and _unique_three(offers), "skill card %d has three offers" % (card + 1))
		if offers.size() < 3:
			break
		var pick: int = offers[card]
		var before_rank: int = _rank(pick)
		var before_used: int = int(lab.used())
		var before_level: int = int(lab.level)
		check(_dirty_combat(), "skill card %d test starts dirty" % (card + 1))
		_press(_num_key(card + 1))
		check(_rank(pick) == before_rank + 1, "number %d takes skill offer %d" % [card + 1, pick])
		check(int(lab.level) == before_level + 1, "skill card %d raises level" % (card + 1))
		var expected_used: int = before_used + (1 if before_rank == 0 else 0)
		check(int(lab.used()) == expected_used, "skill card %d updates used slots" % (card + 1))
		check(String(lab.menu) == "skills", "skill card %d keeps the skill menu open" % (card + 1))
		check(int(game.combat.serial) == 0 and float(game.combat.swing) < 0.0,
			"skill card %d resets combat" % (card + 1))
		check(int(lab.offers.size()) == 3 and _unique_three(_offer_array()),
			"skill card %d rerolls three unique offers" % (card + 1))

	var keep_spec: int = int(lab.spec)
	var keep_ranks: PackedInt32Array = _ranks_copy()
	var keep_level: int = int(lab.level)
	var keep_used: int = int(lab.used())
	check(keep_spec == chosen_spec and keep_used >= 1, "skills were learned on the chosen spec")
	_press(KEY_ENTER)
	check(String(lab.menu) == "", "enter starts the battle")
	check(int(game.combat.serial) == 0 and int(game.combat.total) == 0 and int(game.horde.living) == 7,
		"enter resets fresh stage 0 combat")
	check(int(lab.spec) == keep_spec and _ranks_equal(keep_ranks) and int(lab.level) == keep_level
		and int(lab.used()) == keep_used, "enter keeps spec and skills")

	check(_dirty_combat(), "combat can be dirtied before tab")
	var dirty_serial: int = int(game.combat.serial)
	var dirty_total: int = int(game.combat.total)
	var dirty_swing: float = float(game.combat.swing)
	var dirty_cooldown: float = float(game.combat.cooldown)
	_press(KEY_TAB)
	check(String(lab.menu) == "skills", "tab opens skills from combat")
	check(int(lab.offers.size()) == 3 and _unique_three(_offer_array()),
		"tab exposes real skill cards")
	check(int(lab.spec) == keep_spec and _ranks_equal(keep_ranks),
		"tab keeps spec and ranks")
	_press(KEY_ENTER)
	check(String(lab.menu) == "" and not bool(game.suspended),
		"enter returns from skills to combat")
	check(int(game.combat.serial) == dirty_serial and int(game.combat.total) == dirty_total
		and absf(float(game.combat.swing) - dirty_swing) < 0.0001
		and absf(float(game.combat.cooldown) - dirty_cooldown) < 0.0001,
		"enter with no picks resumes the same combat")
	check(int(lab.spec) == keep_spec and _ranks_equal(keep_ranks),
		"returning from skills keeps build")

	_press(KEY_Q)
	check(String(lab.menu) == "spec", "Q opens the spec menu")
	check(int(lab.offers.size()) == 3 and _unique_three(_offer_array()),
		"Q rolls three real spec offers")
	var q_offer: int = _offer_array()[0]
	_press(KEY_1)
	check(int(lab.spec) == q_offer and String(lab.menu) == "skills" and int(lab.used()) == 0,
		"Q menu card picks a real spec and clears skills")
	_press(KEY_ENTER)
	check(String(lab.menu) == "" and int(lab.spec) == q_offer and int(game.combat.serial) == 0,
		"enter after Q starts clean combat")

	_press(KEY_TAB)
	check(String(lab.menu) == "skills" and _offer_array().size() == 3,
		"tab opens skills for the new spec")
	var first_skill: int = _offer_array()[0]
	_press(KEY_1)
	check(_rank(first_skill) == 1 and int(lab.used()) == 1,
		"skills can be taken again after Q")
	_press(KEY_ENTER)
	check(String(lab.menu) == "" and int(lab.used()) == 1,
		"enter returns to battle with the new skill")
	keep_spec = int(lab.spec)
	keep_ranks = _ranks_copy()
	keep_level = int(lab.level)
	keep_used = int(lab.used())

	for stage in 3:
		_press(_num_key(stage + 1))
		check(int(game.showcase.stage) == stage, "arena key %d selects arena %d" % [stage + 1, stage])
		check(_count() == STAGE_COUNTS[stage] and _living() == STAGE_COUNTS[stage],
			"arena key %d rebuilds its crowd" % (stage + 1))
		check(_elite_slots().size() == STAGE_ELITES[stage],
			"arena key %d keeps its captains" % (stage + 1))
		check(bool(game.can_dash()) and bool(game.can_spin()) and bool(game.can_slam()),
			"arena key %d leaves all moves unlocked" % (stage + 1))
		check(int(lab.spec) == keep_spec and _ranks_equal(keep_ranks) and int(lab.used()) == keep_used
			and int(lab.level) == keep_level and String(lab.menu) == "",
			"arena key %d keeps build and combat focus" % (stage + 1))
		check(int(game.combat.serial) == 0, "arena key %d resets combat" % (stage + 1))

	# R restart on arena 2 (index 1) with dirty hero and timers.
	_press(KEY_2)
	check(int(game.showcase.stage) == 1, "arena 1 prepared for restart")
	game.hp = 37
	_step(8, RIGHT)
	game.evade(RIGHT)
	_step(4, RIGHT)
	check(float(game.dash) > 0.0 and game.ground.length() > 0.1 and int(game.hp) <= 37,
		"restart test has dirty hero state")
	_press(KEY_R)
	check(int(game.showcase.stage) == 1, "R keeps the current arena")
	check(int(game.hp) == T.HP and game.ground.is_zero_approx() and not bool(game.started)
		and not bool(game.jumping) and not bool(game.diving) and is_zero_approx(float(game.height)),
		"R wipes hero movement and health")
	check(is_zero_approx(float(game.dash)) and is_zero_approx(float(game.dash_cd))
		and is_zero_approx(float(game.jump_cd)) and is_zero_approx(float(game.hit_pause)),
		"R clears hero timers and cooldowns")
	var combat: Variant = game.combat
	check(int(combat.serial) == 0 and int(combat.total) == 0 and int(combat.combo) == 0
		and float(combat.cooldown) == 0.0 and float(combat.swing) < 0.0,
		"R creates clean combat state")
	check(int(lab.spec) == keep_spec and _ranks_equal(keep_ranks) and int(lab.level) == keep_level
		and int(lab.used()) == keep_used and String(lab.menu) == "",
		"R retains spec and skills")
	var battle_obj: Variant = lab.battle
	check(int(battle_obj.focus) == -1 and int(battle_obj.stacks) == 0 and not bool(battle_obj.impulse)
		and is_zero_approx(float(battle_obj.shadow_time)) and float(battle_obj.shadow_swing) < 0.0
		and _effect_count() == 0, "R clears battle state and effects")
	check(_count() == 36 and _living() == 36 and _elite_slots().size() == 2,
		"R rebuilds the arena crowd")


func _test_lab_methods_only_mutate_data() -> void:
	_setup(0, 0, 2, {}, true, "")
	var combat: Variant = game.combat
	var base_reach: float = float(combat.blade_radius())
	var ok: bool = bool(lab.take(1))
	check(ok and _rank(1) == 1 and int(lab.used()) == 1 and int(lab.level) == 3,
		"take mutates ranks, level and used")
	check(absf(float(combat.blade_radius()) - base_reach) < 0.001,
		"take does not reset combat by itself")
	var offers_after_take: Array[int] = _offer_array()
	game.reset()
	check(absf(float(game.combat.blade_radius()) - base_reach * 1.15) < 0.002,
		"reset applies the newly taken wide rank")
	check(_rank(1) == 1 and int(lab.used()) == 1 and int(lab.level) == 3
		and String(lab.menu) == "", "configure keeps build, level and combat menu")
	check(_offers_equal(_offer_array(), offers_after_take), "configure keeps offers")
	lab.clear_skills()
	check(_rank(1) == 0 and int(lab.used()) == 0 and int(lab.level) == 2 and int(lab.spec) == 0,
		"clear_skills resets ranks and level but keeps spec")
	check(absf(float(game.combat.blade_radius()) - base_reach * 1.15) < 0.002,
		"clear_skills does not reset combat by itself")
	game.reset()
	check(absf(float(game.combat.blade_radius()) - base_reach) < 0.002,
		"reset removes cleared reach bonus")


# ---------------------------------------------------------------------------
# Arenas, profiles and baseline damage.

func _test_stages_and_actions() -> void:
	for stage in 3:
		_setup(1, stage, 2, {}, true, "")
		var horde: Variant = game.horde
		var variants: PackedByteArray = horde.variant
		check(_count() == STAGE_COUNTS[stage] and _living() == STAGE_COUNTS[stage],
			"stage %d has %d living foes" % [stage, STAGE_COUNTS[stage]])
		var elites: Array[int] = _elite_slots()
		check(elites.size() == STAGE_ELITES[stage],
			"stage %d has %d elite captains" % [stage, STAGE_ELITES[stage]])
		var elite_hp_ok: bool = true
		for slot in elites:
			if int(variants[slot]) != Horde.VARIANT_ELITE or _get_health(slot) != 1200:
				elite_hp_ok = false
		check(elite_hp_ok, "stage %d captains have 1200 HP" % stage)
		check(bool(game.can_dash()) and bool(game.can_spin()) and bool(game.can_slam()),
			"stage %d unlocks dash, spin and slam" % stage)
		var combat: Variant = game.combat
		check(absf(float(combat.blade_radius()) - STAGE_REACH[stage]) < 0.002,
			"stage %d base reach is %.2f" % [stage, STAGE_REACH[stage]])
		check(not bool(combat.wave_explodes) and int(combat.finisher_rank) == 0
			and not bool(combat.elite_resistance),
			"stage %d keeps old wave, finisher and resistance disabled" % stage)
		var slot_g: int = _grunt_slot()
		var mult: float = 1.85 if stage == 2 else 1.0
		var deltas: Array[int] = []
		for hit in 3:
			deltas.append(_one_hit(slot_g, Horde.VARIANT_GRUNT, 100000, FWD * 0.9, 24))
		var expected: Array[int] = [
			roundi(float(BASE_DAMAGE[0]) * mult),
			roundi(float(BASE_DAMAGE[1]) * mult),
			roundi(float(BASE_DAMAGE[2]) * mult),
		]
		var damage_ok: bool = deltas.size() == 3
		for i in 3:
			if deltas[i] != expected[i]:
				damage_ok = false
		check(damage_ok, "stage %d combo deals %s (got %s)" % [stage, str(expected), str(deltas)])


# ---------------------------------------------------------------------------
# Specs.

func _test_spec_blade_wave() -> void:
	for index in WAVE_LEVELS.size():
		var level: int = WAVE_LEVELS[index]
		var pct: float = WAVE_PCTS[index]
		_setup(0, 0, level, {}, true, "")
		_park()
		game.aim = FWD
		_attack()
		_step(24)
		_attack()
		_step(24)
		check(int(game.combat.combo) == 1, "blade level %d primes third swing" % level)
		var slot_a: int = _grunt_slot()
		var slot_b: int = (slot_a + 1) % _count()
		if slot_b == slot_a:
			slot_b = 0
		_set_variant_health(slot_a, Horde.VARIANT_GRUNT, 100000)
		_set_variant_health(slot_b, Horde.VARIANT_GRUNT, 100000)
		_pose(slot_a, FWD * 1.0)
		_pose(slot_b, FWD * 5.0)
		var before_a: int = _get_health(slot_a)
		var before_b: int = _get_health(slot_b)
		var accepted: bool = _attack()
		check(accepted and int(game.combat.combo) == 2, "blade level %d third swing launches" % level)
		check(_effect_count("wave") > 0 and _all_effects_valid(),
			"blade level %d emits a schema-valid wave event" % level)
		var initial_wave: Dictionary = _find_effect("wave")
		check(not initial_wave.is_empty() and _effect_valid(initial_wave)
			and (initial_wave["dir"] as Vector3).dot(FWD) > 0.99
			and float(initial_wave["radius"]) > 0.0,
			"blade level %d wave event carries dir and half-width" % level)
		var start_along: float = (initial_wave.get("at", Vector3.ZERO) as Vector3).dot(FWD)
		_step(3)
		check(_effect_count("wave") > 0, "blade level %d wave stays alive after three steps" % level)
		var moved: bool = false
		var effects: Array[Dictionary] = _effects()
		for ev in effects:
			if String(ev.get("kind", "")) == "wave":
				var at: Vector3 = ev["at"] as Vector3
				if at.dot(FWD) > start_along + 0.4:
					moved = true
		check(moved, "blade level %d wave front advances" % level)
		_step(60)
		var delta_a: int = before_a - _get_health(slot_a)
		var delta_b: int = before_b - _get_health(slot_b)
		check(delta_a == 45, "blade level %d inside target takes only direct 45 (got %d)" % [level, delta_a])
		var expected_wave: float = float(BASE_DAMAGE[0]) * pct
		check(absf(float(delta_b) - expected_wave) <= 1.0 and delta_b > 0,
			"blade level %d wave deals %.0f%% of base (expected %.1f, got %d)"
			% [level, pct * 100.0, expected_wave, delta_b])
		check(_effect_count() == 0, "blade level %d wave events expire" % level)


func _test_spec_duelist() -> void:
	_setup(1, 1, 2, {}, true, "")
	var elites: Array[int] = _elite_slots()
	check(elites.size() >= 2, "duelist arena has two captains")
	if elites.size() < 2:
		return
	var e0: int = elites[0]
	var e1: int = elites[1]
	var multipliers: Array[float] = [1.0, 1.2, 1.4, 1.6, 1.8, 2.0, 2.0]
	var deltas: Array[int] = []
	for hit in multipliers.size():
		var delta: int = _one_hit(e0, Horde.VARIANT_ELITE, 100000, FWD * 0.9, 52)
		deltas.append(delta)
		var battle_obj: Variant = lab.battle
		check(int(battle_obj.focus) == e0, "duelist hit %d focuses the main elite" % (hit + 1))
		var expected_stacks: int = mini(5, hit)
		check(int(battle_obj.stacks) == expected_stacks,
			"duelist hit %d has %d stacks (got %d)" % [hit + 1, expected_stacks, int(battle_obj.stacks)])
		var expected: float = float(BASE_DAMAGE[0]) * multipliers[hit]
		check(absf(float(delta) - expected) <= 1.0,
			"duelist hit %d multiplier x%.1f (expected %.1f, got %d)"
			% [hit + 1, multipliers[hit], expected, delta])
	check(deltas.size() == 7 and absf(float(deltas[6]) - float(deltas[5])) <= 1.0,
		"duelist caps at x2")

	# Grunts never get the focus bonus and never become the focus.
	_setup(1, 1, 2, {}, true, "")
	var grunt: int = _grunt_slot()
	var grunt_one: int = _one_hit(grunt, Horde.VARIANT_GRUNT, 100000, FWD * 0.9, 52)
	var grunt_two: int = _one_hit(grunt, Horde.VARIANT_GRUNT, 100000, FWD * 0.9, 52)
	check(grunt_one == 28 and grunt_two == 28,
		"duelist gives no grunt bonus (got %d then %d)" % [grunt_one, grunt_two])
	var battle_after_grunt: Variant = lab.battle
	check(int(battle_after_grunt.focus) == -1 and int(battle_after_grunt.stacks) == 0,
		"duelist grunt hits do not create focus")

	# Target change resets the series even inside the two-second window.
	_setup(1, 1, 2, {}, true, "")
	elites = _elite_slots()
	e0 = elites[0]
	e1 = elites[1]
	var first_a: int = _one_hit(e0, Horde.VARIANT_ELITE, 100000, FWD * 0.9, 52)
	var battle_obj2: Variant = lab.battle
	check(int(battle_obj2.focus) == e0 and int(battle_obj2.stacks) == 0,
		"duelist starts focus on first elite at x1")
	var first_b: int = _one_hit(e1, Horde.VARIANT_ELITE, 100000, FWD * 0.9, 52)
	check(int(battle_obj2.focus) == e1 and int(battle_obj2.stacks) == 0,
		"duelist switches focus to second elite at x1")
	var back_a: int = _one_hit(e0, Horde.VARIANT_ELITE, 100000, FWD * 0.9, 52)
	check(first_a == 28 and first_b == 28 and back_a == 28,
		"duelist target change resets multiplier inside 2s (got %d, %d, %d)"
		% [first_a, first_b, back_a])
	check(int(battle_obj2.focus) == e0, "duelist focus returns to the new target")

	# Timeout after more than two seconds resets the series.
	_setup(1, 1, 2, {}, true, "")
	elites = _elite_slots()
	e0 = elites[0]
	var first_hit: int = _one_hit(e0, Horde.VARIANT_ELITE, 100000, FWD * 0.9, 52)
	_park()
	_step(130)
	var battle_obj3: Variant = lab.battle
	check(int(battle_obj3.focus) == -1 and int(battle_obj3.stacks) == 0,
		"duelist focus resets after 2s")
	var after_timeout: int = _one_hit(e0, Horde.VARIANT_ELITE, 100000, FWD * 0.9, 4)
	check(first_hit == 28 and after_timeout == 28,
		"duelist timeout resets multiplier (got %d then %d)" % [first_hit, after_timeout])

	# Death and respawn reset the series and use a fresh life id.
	_setup(1, 1, 2, {}, true, "")
	var horde: Variant = game.horde
	horde.respawn_time = 0.1
	horde.respawn_jitter = 0.0
	elites = _elite_slots()
	e0 = elites[0]
	_park()
	_set_variant_health(e0, Horde.VARIANT_ELITE, 1)
	_pose(e0, FWD * 0.9)
	game.aim = FWD
	var old_id: int = _life_id(e0)
	_attack()
	_step(52)
	check(not _is_alive(e0) or _get_health(e0) == 0 or _life_id(e0) != old_id,
		"duelist kill staged")
	var respawned: bool = _is_alive(e0) and _life_id(e0) != old_id and _get_health(e0) == 1200
	check(respawned, "duelist target respawns with a new life id and 1200 HP")
	_park()
	_pose(e0, FWD * 0.9)
	var before_respawn_hit: int = _get_health(e0)
	_attack()
	var after_respawn_hit: int = before_respawn_hit - _get_health(e0)
	check(after_respawn_hit == 28,
		"duelist death/respawn reset multiplier inside 2s (got %d)" % after_respawn_hit)


func _test_spec_rush() -> void:
	_setup(2, 1, 2, {}, true, "")
	_park()
	var s0: int = _grunt_slot()
	var s1: int = (s0 + 1) % _count()
	var s2: int = (s0 + 2) % _count()
	if s1 == s0:
		s1 = 1
	if s2 == s0 or s2 == s1:
		s2 = 2
	_set_variant_health(s0, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(s1, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(s2, Horde.VARIANT_GRUNT, 100000)
	_pose(s0, Vector3(2.0, 0.0, 0.0))
	_pose(s1, Vector3(4.0, 0.0, 0.0))
	_pose(s2, Vector3(2.0, 0.0, 2.5))
	var before0: int = _get_health(s0)
	var before1: int = _get_health(s1)
	var before2: int = _get_health(s2)
	var battle_obj: Variant = lab.battle
	game.aim = RIGHT
	game.ground = Vector3.ZERO
	game.evade(RIGHT)
	check(float(game.dash) > 0.0, "rush dash starts")
	check(not bool(battle_obj.impulse), "rush dash starts without impulse")
	var frames: int = 0
	while float(game.dash) > 0.0 and frames < 120:
		_step(1)
		frames += 1
	_step(3)
	var delta0: int = before0 - _get_health(s0)
	var delta1: int = before1 - _get_health(s1)
	var delta2: int = before2 - _get_health(s2)
	var dash_damage: int = roundi(float(BASE_DAMAGE[0]) * 0.70)
	check(absf(float(delta0) - float(dash_damage)) <= 1 and absf(float(delta1) - float(dash_damage)) <= 1,
		"rush swept dash deals 70%% base once per enemy (expected %d, got %d and %d)"
		% [dash_damage, delta0, delta1])
	check(delta2 == 0, "rush dash misses off-path enemy (got %d)" % delta2)
	check(bool(battle_obj.impulse), "rush dash hit earns impulse")

	# A dash that hits nobody does not earn impulse.
	_setup(2, 1, 2, {}, true, "")
	_park()
	game.aim = FWD
	game.ground = Vector3.ZERO
	game.evade(FWD)
	frames = 0
	while float(game.dash) > 0.0 and frames < 120:
		_step(1)
		frames += 1
	check(not bool(lab.battle.impulse), "empty rush dash earns no impulse")

	# Baseline slam without impulse.
	_setup(2, 1, 2, {}, true, "")
	_park()
	var slam_slot: int = _grunt_slot()
	_set_variant_health(slam_slot, Horde.VARIANT_GRUNT, 100000)
	_pose(slam_slot, FWD * 1.5)
	game.aim = FWD
	var before_plain_slam: int = _get_health(slam_slot)
	game.jump()
	game.attack(false)
	_step(1)
	var plain_slam: int = before_plain_slam - _get_health(slam_slot)
	check(absf(float(plain_slam) - float(T.SLAM_DAMAGE)) <= 1.0,
		"rush plain slam uses base damage (expected %d, got %d)" % [T.SLAM_DAMAGE, plain_slam])

	# Impulse slam: +50% damage on hit and halves remaining dash cooldown.
	_setup(2, 1, 2, {}, true, "")
	_park()
	var dash_slot: int = _grunt_slot()
	var slam_target: int = (dash_slot + 1) % _count()
	if slam_target == dash_slot:
		slam_target = 1
	_set_variant_health(dash_slot, Horde.VARIANT_GRUNT, 100000)
	_pose(dash_slot, Vector3(2.0, 0.0, 0.0))
	game.aim = RIGHT
	game.ground = Vector3.ZERO
	game.evade(RIGHT)
	frames = 0
	while float(game.dash) > 0.0 and frames < 120:
		_step(1)
		frames += 1
	battle_obj = lab.battle
	check(bool(battle_obj.impulse), "rush impulse earned before slam")
	var hero_pos: Vector3 = game.ground
	var slam_spot: Vector3 = Vector3(hero_pos.x, 0.0, hero_pos.z) + FWD * 1.2
	_park()
	_set_variant_health(slam_target, Horde.VARIANT_GRUNT, 100000)
	_pose(slam_target, slam_spot)
	var before_impulse_slam: int = _get_health(slam_target)
	var cd_before: float = float(game.dash_cd)
	game.jump()
	game.attack(false)
	_step(1)
	var impulse_slam: int = before_impulse_slam - _get_health(slam_target)
	var expected_slam: float = float(T.SLAM_DAMAGE) * 1.5
	check(absf(float(impulse_slam) - expected_slam) <= 1.0,
		"impulse slam adds 50%% damage (expected %.1f, got %d)" % [expected_slam, impulse_slam])
	check(not bool(battle_obj.impulse), "impulse is consumed by the slam")
	var expected_cd: float = maxf(0.0, cd_before - STEP) * 0.5
	check(absf(float(game.dash_cd) - expected_cd) < 0.01,
		"impulse slam hit halves remaining dash cooldown (expected %.3f, got %.3f)"
		% [expected_cd, float(game.dash_cd)])


func _test_spec_shadow() -> void:
	_setup(3, 1, 2, {}, true, "")
	_park()
	var start: Vector3 = game.ground
	var battle_obj: Variant = lab.battle
	game.aim = RIGHT
	game.evade(RIGHT)
	check(absf(float(battle_obj.shadow_time) - 3.0) < 0.001,
		"shadow starts with 3s lifetime")
	check(_flat_distance(battle_obj.shadow_pos, start) < 0.01, "shadow anchors at dash start")
	check((battle_obj.shadow_dir as Vector3).dot(RIGHT) > 0.99, "shadow records dash direction")
	check(float(battle_obj.shadow_swing) < 0.0, "shadow is idle before copies")
	var frames: int = 0
	while float(game.dash) > 0.0 and frames < 120:
		_step(1)
		frames += 1
	check(_flat_distance(battle_obj.shadow_pos, start) < 0.01, "shadow stays stationary while hero dashes")
	check(float(game.ground.x) > 4.0, "hero leaves the shadow behind")
	check(float(battle_obj.shadow_time) > 2.3 and float(battle_obj.shadow_time) <= 3.0,
		"shadow lifetime drains while active")

	var slot: int = _grunt_slot()
	var shadow_target_pos: Vector3 = start + RIGHT * 1.2
	_park()
	_set_variant_health(slot, Horde.VARIANT_GRUNT, 100000)
	_pose(slot, shadow_target_pos)
	game.aim = Vector3.LEFT
	var before: int = _get_health(slot)
	check(_attack(), "hero swing scheduled with active shadow")
	_pose(slot, shadow_target_pos)
	check(_get_health(slot) == before, "shadow copy is delayed, not instant")
	var hit_frame: int = -1
	var seen_swing: bool = false
	var seen_swing_done: bool = false
	var effect_seen: bool = false
	var early_damage: bool = false
	for frame in 60:
		_pose(slot, shadow_target_pos)
		_step(1)
		var swing: float = float(battle_obj.shadow_swing)
		if swing >= 0.0 and swing <= 1.0:
			seen_swing = true
		if seen_swing and swing < 0.0:
			seen_swing_done = true
		if hit_frame < 0 and _get_health(slot) != before:
			hit_frame = frame + 1
			if hit_frame < 28:
				early_damage = true
		if not effect_seen and _effect_count("shadow") > 0:
			effect_seen = true
			var ev: Dictionary = _find_effect("shadow")
			check(_effect_valid(ev) and _flat_distance(ev["at"], start) < 0.05
				and (ev["dir"] as Vector3).dot(RIGHT) > 0.99 and float(ev["radius"]) > 2.0,
				"shadow slash event is valid at the shadow")
	check(not early_damage, "shadow copy never lands before 0.5s")
	var delta: int = before - _get_health(slot)
	var expected_shadow: int = roundi(float(BASE_DAMAGE[0]) * 0.25)
	check(hit_frame >= 28 and hit_frame <= 32,
		"shadow copies swing after about 0.5s (frame %d)" % hit_frame)
	check(absf(float(delta) - float(expected_shadow)) <= 1,
		"shadow copy deals 25%% base (expected %d, got %d)" % [expected_shadow, delta])
	check(seen_swing and seen_swing_done, "shadow swing phase runs 0..1 then stops")
	check(effect_seen and int(battle_obj.shadow_combo) == 0, "shadow records copied combo")
	_pose(slot, shadow_target_pos)
	_step(30)
	check(_get_health(slot) == before - delta, "shadow copies one swing once")

	# Expiry after 3s stops copies entirely.
	_setup(3, 1, 2, {}, true, "")
	_park()
	game.aim = RIGHT
	game.ground = Vector3.ZERO
	game.evade(RIGHT)
	frames = 0
	while float(game.dash) > 0.0 and frames < 120:
		_step(1)
		frames += 1
	var expire_frames: int = 0
	while float(battle_obj.shadow_time) > 0.0 and expire_frames < 240:
		_step(1)
		expire_frames += 1
	check(is_zero_approx(float(battle_obj.shadow_time)) and absf(float(battle_obj.shadow_swing) + 1.0) < 0.001,
		"shadow expires after 3s of combat time")
	var expired_slot: int = _grunt_slot()
	_park()
	_set_variant_health(expired_slot, Horde.VARIANT_GRUNT, 100000)
	_pose(expired_slot, start + RIGHT * 1.2)
	game.aim = Vector3.LEFT
	var expired_before: int = _get_health(expired_slot)
	_attack()
	for frame in 45:
		_pose(expired_slot, start + RIGHT * 1.2)
		_step(1)
	check(_get_health(expired_slot) == expired_before and _effect_count("shadow") == 0,
		"expired shadow does not copy swings")


# ---------------------------------------------------------------------------
# Eight skills.

func _test_skill_split() -> void:
	_setup(2, 0, 2, {0: 1}, true, "")
	_park()
	var a: int = _grunt_slot()
	var b: int = (a + 1) % _count()
	var c: int = (a + 2) % _count()
	if b == a:
		b = 1
	if c == a or c == b:
		c = 2
	var pos_a: Vector3 = Vector3(0.0, 0.0, -1.3)
	var pos_b: Vector3 = Vector3(1.1, 0.0, 0.2)
	var pos_c: Vector3 = Vector3(2.6, 0.0, 0.2)
	_set_variant_health(a, Horde.VARIANT_GRUNT, 1)
	_set_variant_health(b, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(c, Horde.VARIANT_GRUNT, 100000)
	_pose(a, pos_a)
	_pose(b, pos_b)
	_pose(c, pos_c)
	game.aim = FWD
	var before_b: int = _get_health(b)
	var before_c: int = _get_health(c)
	check(_attack(), "split direct kill swing lands")
	check(not _is_alive(a), "split source dies to direct hit")
	var delta_b: int = before_b - _get_health(b)
	var delta_c: int = before_c - _get_health(c)
	var expected_split: int = roundi(float(BASE_DAMAGE[0]) * 0.20)
	check(absf(float(delta_b) - float(expected_split)) <= 1 and delta_b > 0,
		"split deals 20%% base within 2m (expected %d, got %d)" % [expected_split, delta_b])
	check(delta_c == 0, "split misses beyond 2m (got %d)" % delta_c)
	var split_count: int = _effect_count("split")
	var split_ev: Dictionary = _find_effect("split")
	check(split_count == 1 and _effect_valid(split_ev)
		and absf(float(split_ev["radius"]) - 2.0) < 0.01
		and _flat_distance(split_ev["at"], pos_a) < 0.05,
		"split emits one valid 2m blast event at the victim")
	_step(30)
	check(_effect_count() == 0, "split event expires")

	# Split damage killing a neighbour must not chain into another split.
	_setup(2, 0, 2, {0: 1}, true, "")
	_park()
	a = _grunt_slot()
	b = (a + 1) % _count()
	c = (a + 2) % _count()
	if b == a:
		b = 1
	if c == a or c == b:
		c = 2
	_set_variant_health(a, Horde.VARIANT_GRUNT, 1)
	_set_variant_health(b, Horde.VARIANT_GRUNT, 1)
	_set_variant_health(c, Horde.VARIANT_GRUNT, 100000)
	_pose(a, pos_a)
	_pose(b, pos_b)
	_pose(c, pos_c)
	game.aim = FWD
	var chain_before_c: int = _get_health(c)
	check(_attack(), "split chain test swing lands")
	check(not _is_alive(a) and not _is_alive(b), "split kills its neighbour")
	check(_get_health(c) == chain_before_c and _is_alive(c),
		"split does not recurse (neighbour took %d)" % (chain_before_c - _get_health(c)))
	check(_effect_count("split") == 1, "split chain emits only the original blast")


func _test_skill_wide() -> void:
	for stage in 3:
		_setup(1, stage, 2, {1: 1}, true, "")
		var combat: Variant = game.combat
		var expected: float = STAGE_REACH[stage] * 1.15
		check(absf(float(combat.blade_radius()) - expected) < 0.003,
			"wide rank 1 adds 15%% reach on stage %d (expected %.3f, got %.3f)"
			% [stage, expected, float(combat.blade_radius())])
	# Real cone: stage 0 base reach 2.45 misses at 2.95; wide 2.8175 reaches it.
	_setup(1, 0, 2, {}, true, "")
	var slot: int = _grunt_slot()
	var no_wide: int = _one_hit(slot, Horde.VARIANT_GRUNT, 100000, FWD * 2.95, 24)
	check(no_wide == 0, "base reach misses target at 2.95m (got %d)" % no_wide)
	_setup(1, 0, 2, {1: 1}, true, "")
	slot = _grunt_slot()
	var with_wide: int = _one_hit(slot, Horde.VARIANT_GRUNT, 100000, FWD * 2.95, 24)
	check(with_wide == 28, "wide reach hits target at 2.95m (got %d)" % with_wide)


func _test_skill_bleed() -> void:
	_setup(2, 0, 2, {2: 1}, true, "")
	_park()
	var slot: int = _grunt_slot()
	_set_variant_health(slot, Horde.VARIANT_GRUNT, 100000)
	_pose(slot, FWD * 1.0)
	game.aim = FWD
	check(_attack(), "bleed direct hit lands")
	check(100000 - _get_health(slot) == 28, "bleed source hit deals base 28")
	var after_hit: int = _get_health(slot)
	_step(59)
	check(_get_health(slot) == after_hit, "bleed does not tick before one second")
	_step(1)
	var bleed_tick: int = after_hit - _get_health(slot)
	var expected_tick: int = roundi(float(BASE_DAMAGE[0]) * 0.10)
	check(absf(float(bleed_tick) - float(expected_tick)) <= 1 and bleed_tick > 0,
		"bleed rank 1 ticks 10%% base per second (expected %d, got %d)" % [expected_tick, bleed_tick])
	var bleed_ev: Dictionary = _find_effect("bleed")
	check(_effect_valid(bleed_ev) and absf(float(bleed_ev["radius"]) - 0.3) < 0.05,
		"bleed tick emits a valid bleed event")
	var h1: int = _get_health(slot)
	_step(59)
	check(_get_health(slot) == h1, "bleed waits a full second before second tick")
	_step(1)
	var total2: int = after_hit - _get_health(slot)
	check(absf(float(total2) - float(expected_tick * 2)) <= 2,
		"bleed second tick raises total to about %d (got %d)" % [expected_tick * 2, total2])
	var after_tick2: int = _get_health(slot)
	_step(59)
	check(_get_health(slot) == after_tick2, "bleed waits before its third tick")
	_step(1)
	var total3: int = after_hit - _get_health(slot)
	var third_tick: int = after_tick2 - _get_health(slot)
	check(absf(float(third_tick) - float(expected_tick)) <= 1 and third_tick > 0,
		"bleed third tick matches per-second damage (got %d)" % third_tick)
	check(absf(float(total3) - float(expected_tick * 3)) <= 2,
		"bleed lasts 3s with three ticks (got %d total)" % total3)
	_step(45)
	check(after_hit - _get_health(slot) == total3, "bleed ends after 3s")
	check(_effect_count() == 0, "bleed events expire")

	# Stacks cap at three: a fourth hit must not add a fourth stack's tick.
	_setup(2, 0, 2, {2: 1}, true, "")
	_park()
	slot = _grunt_slot()
	_set_variant_health(slot, Horde.VARIANT_GRUNT, 100000)
	game.aim = FWD
	for hit in 4:
		_pose(slot, FWD * 1.0)
		_attack()
		if hit < 3:
			_step(20)
	_pose(slot, FWD * 1.0)
	var before_stack_tick: int = _get_health(slot)
	var tick_delta: int = 0
	for frame in 90:
		_pose(slot, FWD * 1.0)
		_step(1)
		if _get_health(slot) != before_stack_tick:
			tick_delta = before_stack_tick - _get_health(slot)
			break
	var expected_stacked: int = roundi(float(BASE_DAMAGE[0]) * 0.10 * 3.0)
	check(absf(float(tick_delta) - float(expected_stacked)) <= 1 and tick_delta < 10,
		"bleed stacks cap at 3 (expected %d, got %d; 4 stacks would be 11)"
		% [expected_stacked, tick_delta])


func _test_skill_execute() -> void:
	_setup(2, 0, 2, {3: 1}, true, "")
	_park()
	game.aim = FWD
	_attack()
	_step(24)
	_attack()
	_step(24)
	check(int(game.combat.combo) == 1, "execute primes third swing")
	var elites: Array[int] = _elite_slots()
	check(elites.size() >= 1, "execute arena has an elite")
	if elites.is_empty():
		return
	var elite_slot: int = elites[0]
	var r1: int = -1
	var r2: int = -1
	for i in _count():
		if i == elite_slot:
			continue
		if r1 < 0:
			r1 = i
		elif r2 < 0:
			r2 = i
	if r1 < 0 or r2 < 0:
		check(false, "execute needs two regular slots")
		return
	_park()
	_set_variant_health(r1, Horde.VARIANT_GRUNT, 60)
	_set_variant_health(r2, Horde.VARIANT_GRUNT, 61)
	_set_variant_health(elite_slot, Horde.VARIANT_ELITE, 145)
	_pose(r1, Vector3(0.0, 0.0, -0.9))
	_pose(r2, Vector3(0.65, 0.0, -1.0))
	_pose(elite_slot, Vector3(-0.65, 0.0, -1.0))
	check(_attack(), "execute third swing lands")
	check(int(game.combat.combo) == 2, "execute third swing is combo 2")
	check(not _is_alive(r1) and _get_health(r1) == 0,
		"execute kills regular at exactly 15% remaining")
	check(_is_alive(r2) and _get_health(r2) == 16,
		"execute leaves regular above 15%% alive (health %d)" % _get_health(r2))
	var elite_delta: int = 145 - _get_health(elite_slot)
	var expected_elite_delta: int = 45 + roundi(float(BASE_DAMAGE[0]) * 0.25)
	check(_is_alive(elite_slot) and elite_delta == expected_elite_delta,
		"execute gives elite extra damage only (expected %d, got %d, health %d)"
		% [expected_elite_delta, elite_delta, _get_health(elite_slot)])
	check(_effect_count("execute") == 2 and _all_effects_valid(),
		"execute emits valid events for executed regular and elite bonus")
	_step(30)
	check(_effect_count() == 0, "execute events expire")


func _test_skill_fire() -> void:
	_setup(1, 1, 2, {4: 1}, true, "")
	_park()
	var a: int = _grunt_slot()
	var b: int = (a + 1) % _count()
	var c: int = (a + 2) % _count()
	if b == a:
		b = 1
	if c == a or c == b:
		c = 2
	var pos_a: Vector3 = Vector3(2.5, 0.0, 0.0)
	var pos_b: Vector3 = Vector3(2.5, 0.0, 0.95)
	var pos_c: Vector3 = Vector3(2.5, 0.0, 2.4)
	_set_variant_health(a, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(b, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(c, Horde.VARIANT_GRUNT, 100000)
	_pose(a, pos_a)
	_pose(b, pos_b)
	_pose(c, pos_c)
	var start: Vector3 = game.ground
	game.aim = RIGHT
	game.evade(RIGHT)
	var frames: int = 0
	while float(game.dash) > 0.0 and frames < 120:
		_pose(a, pos_a)
		_pose(b, pos_b)
		_pose(c, pos_c)
		_step(1)
		frames += 1
	check(_get_health(a) == 100000 and _get_health(b) == 100000 and _get_health(c) == 100000,
		"fire trail does not damage during the dash")
	var end: Vector3 = game.ground
	var fire_ev: Dictionary = _find_effect("fire")
	check(not fire_ev.is_empty() and _effect_valid(fire_ev),
		"fire emits a valid trail event after dash")
	if not fire_ev.is_empty():
		var fire_dir: Vector3 = fire_ev["dir"] as Vector3
		var flat_end: Vector3 = Vector3(end.x - start.x, 0.0, end.z - start.z)
		var flat_dir: Vector3 = Vector3(fire_dir.x, 0.0, fire_dir.z)
		check(flat_dir.length() > 4.0 and flat_dir.dot(flat_end) > 0.0
			and absf(flat_dir.length() - flat_end.length()) < 0.15,
			"fire dir is the full vector from dash start to current end")
		check(_flat_distance(fire_ev["at"], start) < 0.05 and absf(float(fire_ev["radius"]) - 0.75) < 0.01,
			"fire event starts at dash origin with 0.75 radius")
		check(absf(float(fire_ev["life"]) - 3.0) < 0.01, "fire lasts 3s on non-rush spec")
	var before_b: int = _get_health(b)
	for frame in 50:
		_pose(a, pos_a)
		_pose(b, pos_b)
		_pose(c, pos_c)
		_step(1)
	check(_get_health(b) == before_b, "fire does not tick before one second")
	for frame in 15:
		_pose(a, pos_a)
		_pose(b, pos_b)
		_pose(c, pos_c)
		_step(1)
	var tick_one: int = before_b - _get_health(b)
	var expected_tick: int = roundi(float(BASE_DAMAGE[0]) * 0.25)
	check(absf(float(tick_one) - float(expected_tick)) <= 1 and tick_one > 0,
		"fire rank 1 ticks 25%% base per second (expected %d, got %d)" % [expected_tick, tick_one])
	for frame in 60:
		_pose(a, pos_a)
		_pose(b, pos_b)
		_pose(c, pos_c)
		_step(1)
	for frame in 60:
		_pose(a, pos_a)
		_pose(b, pos_b)
		_pose(c, pos_c)
		_step(1)
	var total_fire: int = before_b - _get_health(b)
	check(absf(float(total_fire) - float(expected_tick * 3)) <= 2,
		"fire deals 3 ticks over 3s to enemy within radius (expected %d, got %d)"
		% [expected_tick * 3, total_fire])
	check(_get_health(c) == 100000, "fire zone misses enemy outside 0.75 radius")
	check(_get_health(a) == 100000 - total_fire, "fire damages enemy on the dash path")
	for frame in 30:
		_pose(a, pos_a)
		_pose(b, pos_b)
		_pose(c, pos_c)
		_step(1)
	check(before_b - _get_health(b) == total_fire, "fire stops after 3s")
	check(_effect_count("fire") == 0, "fire event expires")


func _gravity_trial(with_skill: bool) -> Dictionary:
	var ranks: Dictionary = {5: 1} if with_skill else {}
	_setup(2, 1, 2, ranks, true, "")
	_park()
	var far_slot: int = _grunt_slot()
	var near_slot: int = (far_slot + 1) % _count()
	if near_slot == far_slot:
		near_slot = 1
	_set_variant_health(far_slot, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(near_slot, Horde.VARIANT_GRUNT, 100000)
	var start_pos: Vector3 = Vector3(3.5, 0.0, 0.0)
	var near_pos: Vector3 = Vector3(1.2, 0.0, 0.0)
	_pose(far_slot, start_pos)
	_pose(near_slot, near_pos)
	game.aim = FWD
	var before: int = _get_health(far_slot)
	var before_near: int = _get_health(near_slot)
	game.jump()
	game.attack(false)
	_step(1)
	var gravity_ev: Dictionary = _find_effect("gravity")
	_step(11)
	var pos: Vector3 = _positions()[far_slot]
	var near: Vector3 = _positions()[near_slot]
	var result: Dictionary = {
		"distance": Vector2(pos.x, pos.z).length(),
		"damage": before - _get_health(far_slot),
		"event": gravity_ev,
		"alive": _is_alive(far_slot),
		"near_damage": before_near - _get_health(near_slot),
		"near_distance": Vector2(near.x, near.z).length(),
		"near_alive": _is_alive(near_slot),
	}
	return result


func _test_skill_gravity() -> void:
	var control: Dictionary = _gravity_trial(false)
	var pulled: Dictionary = _gravity_trial(true)
	var control_dist: float = float(control["distance"])
	var pulled_dist: float = float(pulled["distance"])
	check(control_dist > 6.0 and pulled_dist < control_dist - 1.5,
		"gravity pull moves enemies closer than control (%.2f vs %.2f)" % [pulled_dist, control_dist])
	check(int(control["event"].size()) == 0, "gravity event only appears with the skill")
	var ev: Dictionary = pulled["event"] as Dictionary
	check(not ev.is_empty() and _effect_valid(ev)
		and absf(float(ev["radius"]) - 4.0) < 0.01
		and (ev["dir"] as Vector3).length() < 0.001,
		"gravity emits a valid pull event at the slam")
	check(int(control["damage"]) == T.SLAM_DAMAGE and bool(control["alive"]),
		"plain slam deals full damage to the 3.5m enemy (got %d)" % int(control["damage"]))
	check(int(pulled["damage"]) == 0 and bool(pulled["alive"]),
		"gravity slam impact core leaves the 3.5m enemy undamaged (got %d)" % int(pulled["damage"]))
	check(int(control["near_damage"]) == T.SLAM_DAMAGE and int(pulled["near_damage"]) == T.SLAM_DAMAGE
		and bool(control["near_alive"]) and bool(pulled["near_alive"]),
		"near target takes the same plain slam damage with and without gravity (got %d and %d)"
		% [int(control["near_damage"]), int(pulled["near_damage"])])
	check(float(pulled["near_distance"]) < 1.2 and float(control["near_distance"]) > 1.2,
		"gravity slam impact core does not push the near target (%.2f vs %.2f)"
		% [float(pulled["near_distance"]), float(control["near_distance"])])
	_step(35)
	check(_effect_count("gravity") == 0, "gravity event expires")


func _test_skill_echo() -> void:
	_setup(3, 1, 2, {6: 1}, true, "")
	_park()
	game.aim = FWD
	_attack()
	_step(24)
	_attack()
	_step(24)
	check(int(game.combat.combo) == 1, "echo primes third swing")
	var slot: int = _grunt_slot()
	var pos: Vector3 = FWD * 1.0
	_set_variant_health(slot, Horde.VARIANT_GRUNT, 100000)
	_pose(slot, pos)
	var before: int = _get_health(slot)
	check(_attack(), "echo third swing lands")
	var after_direct: int = _get_health(slot)
	check(before - after_direct == 45, "echo source third hit deals 45")
	check(_effect_count("echo") == 0, "echo is not immediate")
	var hit_frame: int = -1
	var echo_ev: Dictionary = {}
	for frame in 55:
		_pose(slot, pos)
		_step(1)
		if hit_frame < 0 and _get_health(slot) != after_direct:
			hit_frame = frame + 1
			echo_ev = _find_effect("echo")
	check(hit_frame >= 35 and hit_frame <= 37,
		"echo lands 0.6s after third hit (frame %d)" % hit_frame)
	var echo_delta: int = after_direct - _get_health(slot)
	var expected_echo: float = 45.0 * 0.30
	check(absf(float(echo_delta) - expected_echo) <= 1.0 and echo_delta > 0,
		"echo deals 30%% of third hit (expected %.1f, got %d)" % [expected_echo, echo_delta])
	check(not echo_ev.is_empty() and _effect_valid(echo_ev)
		and absf(float(echo_ev["radius"]) - 0.4) < 0.01
		and _flat_distance(echo_ev["at"], pos) < 0.2,
		"echo emits a valid hit event at the target")
	_pose(slot, pos)
	_step(30)
	check(_get_health(slot) == after_direct - echo_delta, "echo hits once")
	check(_effect_count("echo") == 0, "echo event expires")


func _test_skill_delayed() -> void:
	_setup(3, 1, 2, {7: 1}, true, "")
	_park()
	var a: int = _grunt_slot()
	var b: int = (a + 1) % _count()
	var c: int = (a + 2) % _count()
	if b == a:
		b = 1
	if c == a or c == b:
		c = 2
	var pos_a: Vector3 = Vector3(2.0, 0.0, 0.0)
	var pos_b: Vector3 = Vector3(3.8, 0.0, 0.0)
	var pos_c: Vector3 = Vector3(-2.0, 0.0, 0.0)
	_set_variant_health(a, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(b, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(c, Horde.VARIANT_GRUNT, 100000)
	_pose(a, pos_a)
	_pose(b, pos_b)
	_pose(c, pos_c)
	var start: Vector3 = game.ground
	game.aim = RIGHT
	game.evade(RIGHT)
	var hit_frame: int = -1
	var delayed_seen: bool = false
	for frame in 65:
		_pose(a, pos_a)
		_pose(b, pos_b)
		_pose(c, pos_c)
		_step(1)
		if _effect_count("delayed") > 0:
			delayed_seen = true
		if hit_frame < 0 and _get_health(a) != 100000:
			hit_frame = frame + 1
		if frame + 1 == 55:
			check(_get_health(a) == 100000 and _get_health(b) == 100000 and _get_health(c) == 100000,
				"delayed cut does not hit before 1s")
			check(_effect_count("delayed") == 0, "delayed cone is not emitted early")
	check(hit_frame >= 59 and hit_frame <= 61,
		"delayed cut lands 1s after dash start (frame %d)" % hit_frame)
	check(delayed_seen, "delayed cut emits its cone event")
	var delta_a: int = 100000 - _get_health(a)
	var expected_delayed: int = roundi(float(BASE_DAMAGE[0]) * 0.80)
	check(absf(float(delta_a) - float(expected_delayed)) <= 1,
		"delayed cut deals 80%% base (expected %d, got %d)" % [expected_delayed, delta_a])
	check(_get_health(b) == 100000 and _get_health(c) == 100000,
		"delayed 3m cone misses outside targets")
	var ev: Dictionary = _find_effect("delayed")
	check(not ev.is_empty() and _effect_valid(ev)
		and _flat_distance(ev["at"], start) < 0.05
		and (ev["dir"] as Vector3).dot(RIGHT) > 0.99
		and absf(float(ev["radius"]) - 3.0) < 0.01,
		"delayed event is a valid 3m cone from dash origin")
	_step(30)
	check(_effect_count("delayed") == 0, "delayed cone event expires")


# ---------------------------------------------------------------------------
# Reset wipes battle state and pending timers.

func _test_reset_clears_battle() -> void:
	_setup(3, 1, 2, {2: 1, 4: 1, 6: 1, 7: 1}, true, "")
	_park()
	var a: int = _grunt_slot()
	var b: int = (a + 1) % _count()
	if b == a:
		b = 1
	_set_variant_health(a, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(b, Horde.VARIANT_GRUNT, 100000)
	_pose(a, Vector3(2.0, 0.0, 0.0))
	_pose(b, Vector3(2.5, 0.0, 0.5))
	game.aim = RIGHT
	game.evade(RIGHT)
	var frames: int = 0
	while float(game.dash) > 0.0 and frames < 120:
		_pose(a, Vector3(2.0, 0.0, 0.0))
		_pose(b, Vector3(2.5, 0.0, 0.5))
		_step(1)
		frames += 1
	var battle_obj: Variant = lab.battle
	check(float(battle_obj.shadow_time) > 0.0 and _effect_count("fire") > 0,
		"reset test has active shadow, fire and pending timers")
	# Third swing schedules echo and applies bleed while fire/shadow/delayed are hot.
	var hero_pos: Vector3 = game.ground
	var target_slot: int = _grunt_slot()
	var target_pos: Vector3 = Vector3(hero_pos.x, 0.0, hero_pos.z) + RIGHT * 1.0
	_park()
	_set_variant_health(target_slot, Horde.VARIANT_GRUNT, 100000)
	_pose(target_slot, target_pos)
	game.aim = RIGHT
	_attack()
	_step(24)
	_pose(target_slot, target_pos)
	_attack()
	_step(24)
	_pose(target_slot, target_pos)
	_attack()
	check(int(game.combat.combo) == 2, "reset test third swing staged")
	check(float(battle_obj.shadow_time) > 0.0 and _effect_count() > 0,
		"reset test has transient battle state before R")
	var keep_spec: int = int(lab.spec)
	var keep_ranks: PackedInt32Array = _ranks_copy()
	var keep_level: int = int(lab.level)
	var keep_used: int = int(lab.used())
	_press(KEY_R)
	check(int(lab.spec) == keep_spec and _ranks_equal(keep_ranks)
		and int(lab.level) == keep_level and int(lab.used()) == keep_used and String(lab.menu) == "",
		"R reset keeps spec, ranks, level and combat menu")
	check(int(battle_obj.focus) == -1 and int(battle_obj.stacks) == 0 and not bool(battle_obj.impulse)
		and is_zero_approx(float(battle_obj.shadow_time)) and float(battle_obj.shadow_swing) < 0.0
		and _effect_count() == 0, "R reset wipes all transient battle state and effects")
	check(int(game.combat.serial) == 0 and int(game.combat.total) == 0 and int(game.horde.living) == 36
		and _elite_slots().size() == 2, "R reset rebuilds clean arena and combat")
	var after_reset_a: int = _grunt_slot()
	_park()
	_set_variant_health(after_reset_a, Horde.VARIANT_GRUNT, 100000)
	_pose(after_reset_a, Vector3(2.0, 0.0, 0.0))
	for frame in 210:
		_pose(after_reset_a, Vector3(2.0, 0.0, 0.0))
		_step(1)
	check(_get_health(after_reset_a) == 100000 and _effect_count() == 0,
		"old fire, bleed, echo, delayed and shadow timers never fire after R")

	# Direct battle.reset() also wipes state and effects.
	_setup(0, 0, 7, {}, true, "")
	_park()
	game.aim = FWD
	_attack()
	_step(24)
	_attack()
	_step(24)
	_attack()
	battle_obj = lab.battle
	check(_effect_count("wave") > 0, "direct battle reset test has live wave effects")
	battle_obj.reset()
	check(int(battle_obj.focus) == -1 and int(battle_obj.stacks) == 0 and not bool(battle_obj.impulse)
		and is_zero_approx(float(battle_obj.shadow_time)) and float(battle_obj.shadow_swing) < 0.0
		and _effect_count() == 0, "battle.reset clears public state and effects")
	_step(120)
	check(_effect_count() == 0, "no wave events resume after battle.reset")
