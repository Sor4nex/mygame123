extends SceneTree

const Game := preload("res://main.tscn")
const T := preload("res://scripts/tuning.gd")
const Rules := preload("res://scripts/dojo_rules.gd")
const Horde := preload("res://scripts/horde.gd")

const STEP: float = 1.0 / 60.0
const FAR: Vector3 = Vector3(0.0, 0.0, 22.0)
const FWD: Vector3 = Vector3.FORWARD
const RIGHT: Vector3 = Vector3.RIGHT
const LEFT: Vector3 = Vector3.LEFT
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
	_test_rules_contract()
	_test_ui_offers_and_freeze()
	_test_lab_methods_only_mutate_data()
	_test_stages_and_actions()
	_test_spec_blade_wave()
	_test_spec_duelist()
	_test_spec_rush()
	_test_slam_unlock_and_cd()
	_test_spec_shadow()
	_test_shadow_progression()
	_test_shadow_echo()
	_test_skill_split()
	_test_skill_wide()
	_test_skill_bleed()
	_test_skill_execute()
	_test_skill_fire()
	_test_skill_gravity()
	_test_skill_echo()
	_test_skill_delayed()
	_test_shadow_delayed_exit()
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
	check(battle_obj.has_method("reset") and battle_obj.has_method("step") and battle_obj.has_method("on_dash")
		and battle_obj.has_method("can_slam") and battle_obj.has_method("slam_radius"),
		"battle exposes reset, step, on_dash, can_slam and slam_radius")
	check(int(lab.spec) == -1 and int(lab.level) == 2 and int(lab.ranks.size()) == Rules.SKILL_COUNT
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
		and is_zero_approx(float(battle_obj.slam_cd)) and _shadows_size_ok()
		and _battle_shadows_clean() and _shadow_fields_valid() and not _old_shadow_fields_present()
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
	var values: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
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
# Dojo rules, shadow clones and pinning helpers.

func _test_rules_contract() -> void:
	check(absf(Rules.DASH_TIME - 0.25) < 0.0001, "rules dash time is 0.25s")
	for spec in 4:
		var expected_dash: float = 1.0 if (spec == Rules.SPEC_RUSH or spec == Rules.SPEC_DUELIST) else 3.0
		var expected_slam: float = 3.0 if spec == Rules.SPEC_RUSH else 6.0
		check(absf(Rules.dash_cd(spec) - expected_dash) < 0.001,
			"spec %d dash cooldown is %.1fs" % [spec, expected_dash])
		check(absf(Rules.slam_cd(spec) - expected_slam) < 0.001,
			"spec %d slam cooldown is %.1fs" % [spec, expected_slam])
		var unlocked_zero: bool = Rules.slam_unlocked(spec, 0)
		var unlocked_gravity: bool = Rules.slam_unlocked(spec, 2)
		check(unlocked_zero == (spec == Rules.SPEC_RUSH),
			"spec %d slam unlock without gravity matches rush-only" % spec)
		check(unlocked_gravity, "spec %d slam unlocks with gravity" % spec)
		check(absf(Rules.slam_radius(spec, false) - (2.5 if spec == Rules.SPEC_RUSH else 2.0)) < 0.001,
			"spec %d base slam radius" % spec)
		check(absf(Rules.slam_radius(spec, true) - (3.0 if spec == Rules.SPEC_RUSH else 2.0)) < 0.001,
			"spec %d impulse slam radius" % spec)
		var rule_levels: Array[int] = [2, 4, 7, 10]
		for level in rule_levels:
			var plain_mult: float = Rules.slam_mult(spec, level, false)
			var impulse_mult: float = Rules.slam_mult(spec, level, true)
			if spec == Rules.SPEC_RUSH:
				var expected_mult: float = 1.0
				if level >= 10:
					expected_mult = 1.50
				elif level >= 7:
					expected_mult = 1.30
				elif level >= 4:
					expected_mult = 1.15
				check(absf(plain_mult - expected_mult) < 0.001,
					"rush slam level %d mult %.2f" % [level, expected_mult])
				check(absf(impulse_mult - expected_mult * 1.5) < 0.001,
					"rush impulse slam level %d mult %.3f" % [level, expected_mult * 1.5])
			else:
				check(absf(plain_mult - 1.0) < 0.001 and absf(impulse_mult - 1.0) < 0.001,
					"spec %d slam mult stays 1.0 at level %d" % [spec, level])
	check(absf(Rules.slam_mult(Rules.SPEC_RUSH, 3, false) - 1.0) < 0.001
		and absf(Rules.slam_mult(Rules.SPEC_RUSH, 6, false) - 1.15) < 0.001
		and absf(Rules.slam_mult(Rules.SPEC_RUSH, 9, false) - 1.30) < 0.001,
		"rush slam mult holds between level breakpoints")
	var levels: Array[int] = [2, 4, 7, 10]
	var caps: Array[int] = [1, 2, 3, 4]
	var lives: Array[float] = [5.0, 7.0, 10.0, 12.0]
	var radii: Array[float] = [2.5, 3.0, 3.5, 4.0]
	var pcts: Array[float] = [0.25, 0.35, 0.45, 0.55]
	var intervals: Array[float] = [1.0, 0.9, 0.8, 0.7]
	var spins: Array[int] = [0, 0, 3, 2]
	for i in levels.size():
		var level: int = levels[i]
		check(int(Rules.shadow_cap(level)) == caps[i], "shadow cap level %d" % level)
		check(absf(Rules.shadow_life(level) - lives[i]) < 0.001, "shadow life level %d" % level)
		check(absf(Rules.shadow_radius(level) - radii[i]) < 0.001, "shadow radius level %d" % level)
		check(absf(Rules.shadow_pct(level) - pcts[i]) < 0.001, "shadow pct level %d" % level)
		check(absf(Rules.shadow_interval(level) - intervals[i]) < 0.001, "shadow interval level %d" % level)
		check(int(Rules.shadow_spin_every(level)) == spins[i], "shadow spin cadence level %d" % level)
	check(int(Rules.shadow_spin_every(6)) == 0 and absf(Rules.shadow_life(9) - 10.0) < 0.001,
		"shadow thresholds hold below level 10")


func _shadow_array() -> Array:
	var raw: Variant = lab.battle.shadows
	return raw as Array


func _shadows_size_ok() -> bool:
	return _shadow_array().size() == 4


func _s_get(sh: Variant, key: String) -> Variant:
	if sh is Dictionary:
		return (sh as Dictionary).get(key)
	if sh is Object:
		return (sh as Object).get(key)
	return null


func _s_remaining(sh: Variant) -> float:
	return float(_s_get(sh, "remaining"))


func _s_pos(sh: Variant) -> Vector3:
	return _s_get(sh, "pos") as Vector3


func _s_dir(sh: Variant) -> Vector3:
	return _s_get(sh, "dir") as Vector3


func _s_attacks(sh: Variant) -> int:
	return int(_s_get(sh, "attacks"))


func _s_swing(sh: Variant) -> float:
	return float(_s_get(sh, "swing"))


func _s_combo(sh: Variant) -> int:
	return int(_s_get(sh, "combo"))


func _s_spinning(sh: Variant) -> bool:
	return bool(_s_get(sh, "spinning"))


func _shadow_fields_ok(sh: Variant) -> bool:
	var keys: Array[String] = ["remaining", "pos", "dir", "attacks", "swing", "combo", "spinning"]
	if sh is Dictionary:
		var data: Dictionary = sh as Dictionary
		for key in keys:
			if not data.has(key):
				return false
		return true
	if not (sh is Object):
		return false
	var found: Dictionary = {}
	var props: Variant = (sh as Object).get_property_list()
	for entry_value in props:
		var entry: Dictionary = entry_value as Dictionary
		found[String(entry.get("name", ""))] = true
	for key in keys:
		if not found.has(key):
			return false
	return true


func _shadow_fields_valid() -> bool:
	var arr: Array = _shadow_array()
	if arr.size() != 4:
		return false
	for value in arr:
		if not _shadow_fields_ok(value):
			return false
	return true


func _battle_shadows_clean() -> bool:
	var arr: Array = _shadow_array()
	if arr.size() != 4:
		return false
	for value in arr:
		if _s_remaining(value) > 0.0001:
			return false
	return true


func _active_shadow_slots() -> Array[int]:
	var result: Array[int] = []
	var arr: Array = _shadow_array()
	for i in arr.size():
		if _s_remaining(arr[i]) > 0.0:
			result.append(i)
	return result


func _active_shadow_count() -> int:
	return _active_shadow_slots().size()


func _shadow_index_at(point: Vector3) -> int:
	var arr: Array = _shadow_array()
	for i in arr.size():
		if _s_remaining(arr[i]) > 0.0 and _flat_distance(_s_pos(arr[i]), point) < 0.25:
			return i
	return -1


func _old_shadow_fields_present() -> bool:
	var raw_props: Variant = lab.battle.get_property_list()
	for entry_value in raw_props:
		var entry: Dictionary = entry_value as Dictionary
		var prop: String = String(entry.get("name", ""))
		if prop.begins_with("shadow_"):
			return true
	return false


func _distinct_grunt_slots(needed: int) -> Array[int]:
	var result: Array[int] = []
	var horde: Variant = game.horde
	var variants: PackedByteArray = horde.variant
	for i in variants.size():
		if result.size() >= needed:
			break
		if int(variants[i]) == Horde.VARIANT_GRUNT:
			result.append(i)
	if result.size() < needed:
		for i in variants.size():
			if result.size() >= needed:
				break
			if not (i in result):
				result.append(i)
	return result


func _pin_frames(slots: Array[int], poses: Array[Vector3], frames: int) -> void:
	for _frame in frames:
		for i in slots.size():
			_pose(slots[i], poses[i])
		_step(1)


func _pin_one(slot: int, pos: Vector3, frames: int) -> void:
	for _frame in frames:
		_pose(slot, pos)
		_step(1)


func _shadow_dash(level: int, ranks: Dictionary, origin: Vector3 = Vector3.ZERO,
		direction: Vector3 = RIGHT, stage: int = 0) -> void:
	_setup(Rules.SPEC_SHADOW, stage, level, ranks, true, "")
	_park()
	game.ground = origin
	game.dash_cd = 0.0
	game.aim = direction
	game.evade(direction)


func _finish_dash() -> int:
	var frames: int = 0
	while float(game.dash) > 0.0 and frames < 120:
		_step(1)
		frames += 1
	return frames


func _earn_rush_impulse(level: int = 2, ranks: Dictionary = {}) -> bool:
	_setup(Rules.SPEC_RUSH, 1, level, ranks, true, "")
	_park()
	var slot: int = _grunt_slot()
	_set_variant_health(slot, Horde.VARIANT_GRUNT, 100000)
	var pos: Vector3 = Vector3(1.0, 0.0, 0.0)
	_pose(slot, pos)
	game.aim = RIGHT
	game.ground = Vector3.ZERO
	game.evade(RIGHT)
	var frames: int = 0
	while float(game.dash) > 0.0 and frames < 120:
		_pose(slot, pos)
		_step(1)
		frames += 1
	return bool(lab.battle.impulse)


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
		var slam_open: bool = bool(Rules.slam_unlocked(int(lab.spec), int(keep_ranks[Rules.SK_GRAVITY])))
		check(bool(game.can_dash()) and bool(game.can_spin()) and bool(game.can_slam()) == slam_open
			and bool(lab.battle.can_slam(lab)) == slam_open,
			"arena key %d keeps dojo move unlocks in contract state" % (stage + 1))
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
		and is_zero_approx(float(battle_obj.slam_cd)) and _battle_shadows_clean()
		and _shadow_fields_valid() and not _old_shadow_fields_present()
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
		check(bool(game.can_dash()) and bool(game.can_spin()) and not bool(game.can_slam())
			and not bool(lab.battle.can_slam(lab)),
			"stage %d keeps dash and spin open but duelist slam locked without gravity" % stage)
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

	# Target change resets the series even inside the five-second window.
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
		"duelist target change resets multiplier inside 5s (got %d, %d, %d)"
		% [first_a, first_b, back_a])
	check(int(battle_obj2.focus) == e0, "duelist focus returns to the new target")

	# Timeout after five seconds resets the series.
	_setup(1, 1, 2, {}, true, "")
	elites = _elite_slots()
	e0 = elites[0]
	var first_hit: int = _one_hit(e0, Horde.VARIANT_ELITE, 100000, FWD * 0.9, 52)
	_park()
	_step(242)
	var battle_obj3: Variant = lab.battle
	check(int(battle_obj3.focus) == e0 and int(battle_obj3.stacks) == 0,
		"duelist focus survives at 4.9s")
	_step(12)
	check(int(battle_obj3.focus) == -1 and int(battle_obj3.stacks) == 0,
		"duelist focus resets after 5s")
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
		"duelist death/respawn reset multiplier inside 5s (got %d)" % after_respawn_hit)


func _test_spec_rush() -> void:
	# Rush dash sweep and impulse earning with the shorter dojo dash.
	_setup(2, 1, 2, {}, true, "")
	_park()
	var trio: Array[int] = _distinct_grunt_slots(3)
	var s0: int = trio[0]
	var s1: int = trio[1]
	var s2: int = trio[2]
	var pos0: Vector3 = Vector3(1.0, 0.0, 0.0)
	var pos1: Vector3 = Vector3(2.6, 0.0, 0.0)
	var pos2: Vector3 = Vector3(1.0, 0.0, 2.5)
	_set_variant_health(s0, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(s1, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(s2, Horde.VARIANT_GRUNT, 100000)
	_pose(s0, pos0)
	_pose(s1, pos1)
	_pose(s2, pos2)
	var before0: int = _get_health(s0)
	var before1: int = _get_health(s1)
	var before2: int = _get_health(s2)
	var battle_obj: Variant = lab.battle
	game.aim = RIGHT
	game.ground = Vector3.ZERO
	game.evade(RIGHT)
	check(float(game.dash) > 0.0 and absf(float(game.dash) - Rules.DASH_TIME) < 0.001,
		"rush dash starts with dojo dash time")
	check(not bool(battle_obj.impulse), "rush dash starts without impulse")
	check(absf(float(battle_obj.slam_radius(lab, T.SLAM_RADIUS)) - 2.5) < 0.001,
		"rush slam radius without impulse is 2.5m")
	var frames: int = 0
	while float(game.dash) > 0.0 and frames < 120:
		_pose(s0, pos0)
		_pose(s1, pos1)
		_pose(s2, pos2)
		_step(1)
		frames += 1
	var delta0: int = before0 - _get_health(s0)
	var delta1: int = before1 - _get_health(s1)
	var delta2: int = before2 - _get_health(s2)
	var dash_damage: int = roundi(float(BASE_DAMAGE[0]) * 0.70)
	check(absf(float(delta0) - float(dash_damage)) <= 1 and absf(float(delta1) - float(dash_damage)) <= 1,
		"rush swept dash deals 70%% base once per enemy (expected %d, got %d and %d)"
		% [dash_damage, delta0, delta1])
	check(delta2 == 0, "rush dash misses off-path enemy (got %d)" % delta2)
	check(bool(battle_obj.impulse), "rush dash hit earns impulse")
	check(absf(float(battle_obj.slam_radius(lab, T.SLAM_RADIUS)) - 3.0) < 0.001,
		"rush impulse slam radius is 3m")
	check(bool(battle_obj.can_slam(lab)) and is_zero_approx(float(battle_obj.slam_cd)),
		"rush slam is ready after the dash")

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
	check(absf(float(lab.battle.slam_radius(lab, T.SLAM_RADIUS)) - 2.5) < 0.001,
		"empty rush dash keeps the 2.5m slam radius")

	# Baseline rush slam at level 2 uses profile.damage[0] and starts a 3s cd.
	_setup(2, 1, 2, {}, true, "")
	_park()
	battle_obj = lab.battle
	var slam_slot: int = _grunt_slot()
	_set_variant_health(slam_slot, Horde.VARIANT_GRUNT, 100000)
	_pose(slam_slot, FWD * 1.5)
	game.aim = FWD
	var before_plain_slam: int = _get_health(slam_slot)
	game.jump()
	game.attack(false)
	_step(1)
	var plain_slam: int = before_plain_slam - _get_health(slam_slot)
	var expected_plain: int = roundi(float(BASE_DAMAGE[0]) * Rules.slam_mult(Rules.SPEC_RUSH, 2, false))
	check(plain_slam == expected_plain,
		"rush plain slam uses base damage (expected %d, got %d)" % [expected_plain, plain_slam])
	check(absf(float(battle_obj.slam_cd) - (Rules.slam_cd(Rules.SPEC_RUSH) - STEP)) < 0.02,
		"rush slam starts its 3s cooldown")
	check(not bool(battle_obj.can_slam(lab)) and not bool(game.can_slam()),
		"slam cooldown blocks rush slam")

	# Plain slam radius boundary: inside 2.5m is hit, 3.1m is missed.
	_setup(2, 1, 2, {}, true, "")
	_park()
	var pair: Array[int] = _distinct_grunt_slots(2)
	var near_slot: int = pair[0]
	var far_slot: int = pair[1]
	_set_variant_health(near_slot, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(far_slot, Horde.VARIANT_GRUNT, 100000)
	_pose(near_slot, Vector3(1.5, 0.0, 0.0))
	_pose(far_slot, Vector3(3.1, 0.0, 0.0))
	game.aim = RIGHT
	var before_near: int = _get_health(near_slot)
	var before_far: int = _get_health(far_slot)
	game.jump()
	game.attack(false)
	_step(1)
	check(before_near - _get_health(near_slot) == expected_plain
		and before_far - _get_health(far_slot) == 0,
		"plain rush slam uses the 2.5m radius boundary")

	# Stage 2 scaling applies profile.damage[0] exactly once for slam damage.
	_setup(2, 2, 2, {}, true, "")
	_park()
	var scaled_slot: int = _grunt_slot()
	_set_variant_health(scaled_slot, Horde.VARIANT_GRUNT, 100000)
	_pose(scaled_slot, FWD * 1.5)
	game.aim = FWD
	var before_scaled: int = _get_health(scaled_slot)
	game.jump()
	game.attack(false)
	_step(1)
	var scaled_slam: int = before_scaled - _get_health(scaled_slot)
	var expected_scaled: int = roundi(float(BASE_DAMAGE[0]) * 1.85)
	check(scaled_slam == expected_scaled,
		"stage 2 rush slam scales base damage once (expected %d, got %d)" % [expected_scaled, scaled_slam])

	# Impulse slam: x1.5 damage, x1.5 radius, consumes impulse, no dash refund.
	_setup(2, 1, 2, {}, true, "")
	_park()
	battle_obj = lab.battle
	var dash_slot: int = _grunt_slot()
	_set_variant_health(dash_slot, Horde.VARIANT_GRUNT, 100000)
	_pose(dash_slot, Vector3(1.0, 0.0, 0.0))
	game.aim = RIGHT
	game.ground = Vector3.ZERO
	game.evade(RIGHT)
	frames = 0
	while float(game.dash) > 0.0 and frames < 120:
		_pose(dash_slot, Vector3(1.0, 0.0, 0.0))
		_step(1)
		frames += 1
	check(bool(battle_obj.impulse), "rush impulse earned before slam")
	var hero_pos: Vector3 = game.ground
	var center: Vector3 = Vector3(hero_pos.x, 0.0, hero_pos.z)
	_park()
	pair = _distinct_grunt_slots(2)
	var target_a: int = pair[0]
	var target_b: int = pair[1]
	var spot_a: Vector3 = center + FWD * 1.2
	var spot_b: Vector3 = center + LEFT * 3.0
	_set_variant_health(target_a, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(target_b, Horde.VARIANT_GRUNT, 100000)
	_pose(target_a, spot_a)
	_pose(target_b, spot_b)
	var before_a: int = _get_health(target_a)
	var before_b: int = _get_health(target_b)
	var cd_before: float = float(game.dash_cd)
	game.jump()
	check(bool(battle_obj.impulse), "impulse persists while jumping")
	game.attack(false)
	check(bool(battle_obj.impulse), "impulse persists until slam impact")
	_step(1)
	var impulse_delta_a: int = before_a - _get_health(target_a)
	var impulse_delta_b: int = before_b - _get_health(target_b)
	var expected_impulse: int = roundi(float(BASE_DAMAGE[0]) * Rules.slam_mult(Rules.SPEC_RUSH, 2, true))
	check(impulse_delta_a == expected_impulse and impulse_delta_b == expected_impulse,
		"impulse slam deals x1.5 damage inside its 3m radius (expected %d, got %d and %d)"
		% [expected_impulse, impulse_delta_a, impulse_delta_b])
	check(not bool(battle_obj.impulse), "impulse is consumed by the slam")
	var expected_cd: float = maxf(0.0, cd_before - STEP)
	check(absf(float(game.dash_cd) - expected_cd) < 0.02,
		"slam hit does not refund or halve dash cooldown (expected %.3f, got %.3f)"
		% [expected_cd, float(game.dash_cd)])
	var waited: int = 0
	while float(battle_obj.slam_cd) > 0.0 and waited < 240:
		_step(1)
		waited += 1
	check(waited >= 176 and waited <= 182, "rush slam cooldown counts down about 3s (frames %d)" % waited)
	check(bool(battle_obj.can_slam(lab)) and bool(game.can_slam()),
		"rush slam becomes available after its cooldown")

	# Level 10 impulse slam uses the leveled rush multiplier.
	check(_earn_rush_impulse(10), "level 10 rush dash earns impulse")
	battle_obj = lab.battle
	hero_pos = game.ground
	center = Vector3(hero_pos.x, 0.0, hero_pos.z)
	_park()
	var top_slot: int = _grunt_slot()
	_set_variant_health(top_slot, Horde.VARIANT_GRUNT, 100000)
	_pose(top_slot, center + FWD * 1.2)
	game.aim = FWD
	var before_top: int = _get_health(top_slot)
	game.jump()
	game.attack(false)
	_step(1)
	var top_delta: int = before_top - _get_health(top_slot)
	var expected_top: int = roundi(float(BASE_DAMAGE[0]) * Rules.slam_mult(Rules.SPEC_RUSH, 10, true))
	check(top_delta == expected_top,
		"level 10 impulse slam uses leveled multiplier (expected %d, got %d)" % [expected_top, top_delta])


func _test_slam_unlock_and_cd() -> void:
	var locked_specs: Array[int] = [Rules.SPEC_BLADE, Rules.SPEC_DUELIST, Rules.SPEC_SHADOW]
	for spec in locked_specs:
		_setup(spec, 1, 2, {}, true, "")
		_park()
		var battle_obj: Variant = lab.battle
		check(not bool(battle_obj.can_slam(lab)) and not bool(game.can_slam())
			and absf(float(battle_obj.slam_radius(lab, T.SLAM_RADIUS)) - 2.0) < 0.001,
			"spec %d slam starts locked and uses 2m radius" % spec)
		var slot: int = _grunt_slot()
		_set_variant_health(slot, Horde.VARIANT_GRUNT, 100000)
		_pose(slot, FWD * 1.5)
		game.aim = FWD
		var before: int = _get_health(slot)
		game.jump()
		game.attack(false)
		_step(1)
		check(_get_health(slot) == before and is_zero_approx(float(battle_obj.slam_cd))
			and bool(game.jumping),
			"spec %d locked slam is rejected without gravity" % spec)

		_setup(spec, 1, 2, {Rules.SK_GRAVITY: 1}, true, "")
		_park()
		battle_obj = lab.battle
		check(bool(battle_obj.can_slam(lab)) and bool(game.can_slam()),
			"spec %d gravity card unlocks slam" % spec)
		check(absf(float(battle_obj.slam_radius(lab, T.SLAM_RADIUS)) - 2.0) < 0.001,
			"spec %d gravity slam keeps the 2m impact radius" % spec)
		slot = _grunt_slot()
		_set_variant_health(slot, Horde.VARIANT_GRUNT, 100000)
		_pose(slot, FWD * 1.5)
		game.aim = FWD
		before = _get_health(slot)
		game.jump()
		game.attack(false)
		_step(1)
		var delta: int = before - _get_health(slot)
		var expected: int = roundi(float(BASE_DAMAGE[0]) * Rules.slam_mult(spec, 2, false))
		check(delta == expected,
			"spec %d gravity slam deals base damage (expected %d, got %d)" % [spec, expected, delta])
		check(absf(float(battle_obj.slam_cd) - (Rules.slam_cd(spec) - STEP)) < 0.02,
			"spec %d gravity slam starts its %.0fs cooldown" % [spec, Rules.slam_cd(spec)])
		check(not bool(battle_obj.can_slam(lab)) and not bool(game.can_slam()),
			"spec %d slam cooldown blocks a second slam" % spec)
		if spec == Rules.SPEC_BLADE:
			var waited: int = 0
			while float(battle_obj.slam_cd) > 0.0 and waited < 500:
				_step(1)
				waited += 1
			check(waited >= 356 and waited <= 362,
				"non-rush slam cooldown lasts about 6s (frames %d)" % waited)
			check(bool(battle_obj.can_slam(lab)) and bool(game.can_slam()),
				"non-rush slam becomes available after its cooldown")


func _test_spec_shadow() -> void:
	_shadow_dash(2, {})
	var battle_obj: Variant = lab.battle
	var arr: Array = _shadow_array()
	var active: Array[int] = _active_shadow_slots()
	var start: Vector3 = Vector3.ZERO
	check(arr.size() == 4 and active.size() == 1, "shadow dash leaves one active clone in four slots")
	check(_shadow_fields_valid(), "all four shadow slots expose the clone fields")
	check(lab.aim_point == Vector3.INF, "shadow clone needs no player click")
	check(not _old_shadow_fields_present(), "legacy shadow fields are removed")
	if active.is_empty():
		return
	var sh: Variant = arr[active[0]]
	check(absf(_s_remaining(sh) - Rules.shadow_life(2)) < 0.001,
		"level 2 shadow starts with 5s lifetime")
	check(_flat_distance(_s_pos(sh), start) < 0.05, "shadow anchors at dash start")
	check(_s_dir(sh).dot(RIGHT) > 0.99, "shadow copies dash direction")
	check(_s_attacks(sh) == 0 and not _s_spinning(sh), "shadow starts idle")
	var dash_frames: int = _finish_dash()
	check(_flat_distance(game.ground, start) > 2.0, "hero leaves the shadow behind")
	check(_flat_distance(_s_pos(sh), start) < 0.05, "shadow stays stationary while hero dashes")
	check(_s_remaining(sh) > 4.5 and _s_remaining(sh) <= Rules.shadow_life(2),
		"shadow lifetime drains while active")

	# Level 2: narrow single-target attack on its own one-second interval.
	var pair: Array[int] = _distinct_grunt_slots(2)
	var a: int = pair[0]
	var b: int = pair[1]
	var pos_a: Vector3 = start + RIGHT * 1.0
	var pos_b: Vector3 = start + RIGHT * 1.8
	_set_variant_health(a, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(b, Horde.VARIANT_GRUNT, 100000)
	_pose(a, pos_a)
	_pose(b, pos_b)
	var ha: int = _get_health(a)
	var hb: int = _get_health(b)
	var hit_frame: int = -1
	var total_frames: int = dash_frames
	for _f in 90:
		_pose(a, pos_a)
		_pose(b, pos_b)
		_step(1)
		total_frames += 1
		if _get_health(a) != ha or _get_health(b) != hb:
			hit_frame = total_frames
			break
	var delta_a: int = ha - _get_health(a)
	var delta_b: int = hb - _get_health(b)
	var expected_shadow: int = roundi(float(BASE_DAMAGE[0]) * Rules.shadow_pct(2))
	check(hit_frame >= 18 and hit_frame <= 22,
		"level 2 clone first attacks after the short target retry (frame %d)" % hit_frame)
	var first_total: int = total_frames
	var second_frame: int = -1
	for _f in 90:
		_pose(a, pos_a)
		_pose(b, pos_b)
		_step(1)
		total_frames += 1
		if _s_attacks(sh) >= 2:
			second_frame = total_frames
			break
	var expected_gap2: int = roundi(Rules.shadow_interval(2) * 60.0)
	check(second_frame > first_total
		and absf(float(second_frame - first_total) - float(expected_gap2)) <= 2.0,
		"level 2 clone repeats its %.1fs interval (gap %d)"
		% [Rules.shadow_interval(2), second_frame - first_total])
	check((delta_a > 0 and delta_b == 0) or (delta_b > 0 and delta_a == 0),
		"level 2 clone narrows to a single target")
	check(delta_a + delta_b == expected_shadow,
		"level 2 clone deals 25%% base (expected %d, got %d)" % [expected_shadow, delta_a + delta_b])
	check(_s_attacks(sh) == 2, "clone increments its own attack count")
	var hit_pos: Vector3 = pos_a if delta_a > 0 else pos_b
	var to_hit: Vector3 = hit_pos - _s_pos(sh)
	to_hit.y = 0.0
	to_hit = to_hit.normalized()
	check(_s_dir(sh).dot(to_hit) > 0.95, "clone turns toward its chosen target")
	check(_flat_distance(_s_pos(sh), start) < 0.05, "shadow remains stationary while attacking")

	# Player swings never trigger an immediate clone copy.
	var attacks_before: int = _s_attacks(sh)
	var hp_a_now: int = _get_health(a)
	var hp_b_now: int = _get_health(b)
	game.aim = Vector3.LEFT
	check(_attack(), "player swing during active shadow lands")
	check(_s_attacks(sh) == attacks_before and _get_health(a) == hp_a_now
		and _get_health(b) == hp_b_now, "player attack does not trigger an instant clone swing")
	_pose(a, pos_a)
	_pose(b, pos_b)
	_step(1)
	total_frames += 1
	check(_s_attacks(sh) == attacks_before and _get_health(a) == hp_a_now
		and _get_health(b) == hp_b_now, "player swing is not cloned between clone intervals")

	# Expiry after 5s stops attacks and clears the slot.
	var expire_frames: int = 0
	while _active_shadow_count() > 0 and expire_frames < 420:
		_pose(a, pos_a)
		_pose(b, pos_b)
		_step(1)
		expire_frames += 1
		total_frames += 1
	check(_active_shadow_count() == 0 and _battle_shadows_clean(),
		"level 2 shadow expires after 5s")
	check(total_frames >= 298 and total_frames <= 304,
		"expiry timing matches the 5s lifetime (total frames %d)" % total_frames)
	var expired_attacks: int = _s_attacks(sh)
	var expired_a: int = _get_health(a)
	var expired_b: int = _get_health(b)
	var expire_slots: Array[int] = [a, b]
	var expire_poses: Array[Vector3] = [pos_a, pos_b]
	_pin_frames(expire_slots, expire_poses, 90)
	check(_get_health(a) == expired_a and _get_health(b) == expired_b
		and _s_attacks(sh) == expired_attacks, "expired shadow stops attacking")
	check(_effect_count("shadow") == 0, "shadow slash effects expire with the clone")

	# Level 2 radius misses a target beyond 2.5m.
	_shadow_dash(2, {})
	_finish_dash()
	var radius_slot: int = _grunt_slot()
	_set_variant_health(radius_slot, Horde.VARIANT_GRUNT, 100000)
	var far_pos: Vector3 = RIGHT * 3.2
	_pose(radius_slot, far_pos)
	_pin_one(radius_slot, far_pos, 75)
	check(_get_health(radius_slot) == 100000, "level 2 shadow radius misses at 3.2m")

	# Retarget: after the first target leaves, the clone turns to a new one behind it.
	_shadow_dash(2, {})
	_finish_dash()
	arr = _shadow_array()
	active = _active_shadow_slots()
	if active.is_empty():
		return
	sh = arr[active[0]]
	pair = _distinct_grunt_slots(2)
	a = pair[0]
	b = pair[1]
	pos_a = RIGHT * 1.5
	pos_b = LEFT * 1.8
	_set_variant_health(a, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(b, Horde.VARIANT_GRUNT, 100000)
	_pose(a, pos_a)
	_pose(b, FAR)
	ha = _get_health(a)
	var retarget_frames: int = 0
	while retarget_frames < 100 and _get_health(a) == ha:
		_pose(a, pos_a)
		_pose(b, FAR)
		_step(1)
		retarget_frames += 1
	check(_get_health(a) < ha and _s_attacks(sh) == 1, "retarget setup hits the first target")
	var ha_after: int = _get_health(a)
	hb = _get_health(b)
	_pose(a, FAR)
	_pose(b, pos_b)
	retarget_frames = 0
	while retarget_frames < 100 and _get_health(b) == hb:
		_pose(a, FAR)
		_pose(b, pos_b)
		_step(1)
		retarget_frames += 1
	var retarget_delta: int = hb - _get_health(b)
	check(retarget_delta == expected_shadow,
		"clone retargets and damages a new enemy (got %d)" % retarget_delta)
	check(_get_health(a) == ha_after, "parked old target is not hit again")
	var to_new: Vector3 = pos_b - _s_pos(sh)
	to_new.y = 0.0
	to_new = to_new.normalized()
	check(_s_dir(sh).dot(to_new) > 0.9, "clone direction follows its retargeted enemy")


func _test_shadow_progression() -> void:
	# Level 4: 7s life, 3m radius, 35% power, 0.9s interval, wide 120 degrees.
	_shadow_dash(4, {})
	var arr: Array = _shadow_array()
	var active: Array[int] = _active_shadow_slots()
	if active.is_empty():
		check(false, "level 4 shadow spawns")
		return
	var sh: Variant = arr[active[0]]
	check(absf(_s_remaining(sh) - Rules.shadow_life(4)) < 0.001,
		"level 4 shadow starts with 7s lifetime")
	var dash_frames: int = _finish_dash()
	var slots: Array[int] = _distinct_grunt_slots(3)
	var front: int = slots[0]
	var side: int = slots[1]
	var outside: int = slots[2]
	var pos_front: Vector3 = RIGHT * 1.0
	var dir_side: Vector3 = Vector3(cos(deg_to_rad(50.0)), 0.0, sin(deg_to_rad(50.0)))
	var dir_out: Vector3 = Vector3(cos(deg_to_rad(150.0)), 0.0, sin(deg_to_rad(150.0)))
	var pos_side: Vector3 = dir_side * 2.5
	var pos_out: Vector3 = dir_out * 2.5
	var pin_slots: Array[int] = [front, side, outside]
	var pin_poses: Array[Vector3] = [pos_front, pos_side, pos_out]
	for slot in pin_slots:
		_set_variant_health(slot, Horde.VARIANT_GRUNT, 100000)
	_pose(front, pos_front)
	_pose(side, pos_side)
	_pose(outside, pos_out)
	var total_frames: int = dash_frames
	var hit_frame: int = -1
	for _f in 85:
		for i in pin_slots.size():
			_pose(pin_slots[i], pin_poses[i])
		_step(1)
		total_frames += 1
		if _get_health(front) != 100000 or _get_health(side) != 100000:
			hit_frame = total_frames
			break
	var expected4: int = roundi(float(BASE_DAMAGE[0]) * Rules.shadow_pct(4))
	check(hit_frame >= 18 and hit_frame <= 22,
		"level 4 clone first attacks after the short target retry (frame %d)" % hit_frame)
	check(100000 - _get_health(front) == expected4 and 100000 - _get_health(side) == expected4,
		"level 4 wide 120-degree cone hits front and 50-degree flank at 35%% power")
	check(_get_health(outside) == 100000, "level 4 wide cone misses a 150-degree target")
	var second_frame4: int = -1
	for _f in 80:
		for i in pin_slots.size():
			_pose(pin_slots[i], pin_poses[i])
		_step(1)
		total_frames += 1
		if _s_attacks(sh) >= 2:
			second_frame4 = total_frames
			break
	var expected_gap4: int = roundi(Rules.shadow_interval(4) * 60.0)
	check(second_frame4 > hit_frame
		and absf(float(second_frame4 - hit_frame) - float(expected_gap4)) <= 2.0,
		"level 4 clone repeats its %.1fs interval (gap %d)"
		% [Rules.shadow_interval(4), second_frame4 - hit_frame])

	# Level 7: 10s life, 45% power, 0.8s interval, every third attack circular.
	_shadow_dash(7, {})
	arr = _shadow_array()
	active = _active_shadow_slots()
	if active.is_empty():
		check(false, "level 7 shadow spawns")
		return
	sh = arr[active[0]]
	check(absf(_s_remaining(sh) - Rules.shadow_life(7)) < 0.001,
		"level 7 shadow starts with 10s lifetime")
	_finish_dash()
	var pair: Array[int] = _distinct_grunt_slots(2)
	front = pair[0]
	var behind: int = pair[1]
	pos_front = RIGHT * 1.0
	var pos_behind: Vector3 = LEFT * 2.0
	pin_slots = [front, behind]
	pin_poses = [pos_front, pos_behind]
	_set_variant_health(front, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(behind, Horde.VARIANT_GRUNT, 100000)
	_pose(front, pos_front)
	_pose(behind, pos_behind)
	var early_spin: bool = false
	var early_behind: bool = false
	var spin_at_third: bool = false
	var poll: int = 0
	while _s_attacks(sh) < 3 and poll < 220:
		for i in pin_slots.size():
			_pose(pin_slots[i], pin_poses[i])
		_step(1)
		poll += 1
		var attacks_now: int = _s_attacks(sh)
		if attacks_now < 3 and _s_spinning(sh):
			early_spin = true
		if attacks_now < 3 and _get_health(behind) != 100000:
			early_behind = true
		if attacks_now >= 3 and _s_spinning(sh):
			spin_at_third = true
	for _f in 24:
		if spin_at_third:
			break
		for i in pin_slots.size():
			_pose(pin_slots[i], pin_poses[i])
		_step(1)
		if _s_spinning(sh):
			spin_at_third = true
	var expected7: int = roundi(float(BASE_DAMAGE[0]) * Rules.shadow_pct(7))
	check(_s_attacks(sh) == 3, "level 7 clone reaches its third attack")
	check(not early_behind and not early_spin, "level 7 clone does not spin or hit behind before attack 3")
	check(100000 - _get_health(behind) == expected7,
		"level 7 every third attack is circular and hits behind (got %d)"
		% (100000 - _get_health(behind)))
	check(100000 - _get_health(front) == expected7 * 3,
		"level 7 front target takes all three attacks")
	check(spin_at_third, "level 7 clone marks its third circular attack as spinning")
	check(_effect_count("shadow") > 0, "level 7 clone emits shadow slash effects")

	# Level 10: 12s life, 4m radius, 55% power, 0.7s interval, every second circular.
	_shadow_dash(10, {})
	arr = _shadow_array()
	active = _active_shadow_slots()
	if active.is_empty():
		check(false, "level 10 shadow spawns")
		return
	sh = arr[active[0]]
	check(absf(_s_remaining(sh) - Rules.shadow_life(10)) < 0.001,
		"level 10 shadow starts with 12s lifetime")
	dash_frames = _finish_dash()
	slots = _distinct_grunt_slots(3)
	front = slots[0]
	behind = slots[1]
	var far_behind: int = slots[2]
	pos_front = RIGHT * 1.0
	pos_behind = LEFT * 2.0
	var pos_far: Vector3 = LEFT * 4.6
	pin_slots = [front, behind, far_behind]
	pin_poses = [pos_front, pos_behind, pos_far]
	for slot in pin_slots:
		_set_variant_health(slot, Horde.VARIANT_GRUNT, 100000)
	_pose(front, pos_front)
	_pose(behind, pos_behind)
	_pose(far_behind, pos_far)
	total_frames = dash_frames
	var first_frame: int = -1
	var second_frame: int = -1
	var front_first: int = 0
	var behind_first: int = 0
	var spin_second: bool = false
	var poll_frames: int = 0
	while _s_attacks(sh) < 2 and poll_frames < 130:
		for i in pin_slots.size():
			_pose(pin_slots[i], pin_poses[i])
		_step(1)
		poll_frames += 1
		total_frames += 1
		var attacks_now: int = _s_attacks(sh)
		if attacks_now == 1 and first_frame < 0:
			first_frame = total_frames
			front_first = 100000 - _get_health(front)
			behind_first = 100000 - _get_health(behind)
		if attacks_now >= 2 and second_frame < 0:
			second_frame = total_frames
			if _s_spinning(sh):
				spin_second = true
	for _f in 20:
		if spin_second:
			break
		for i in pin_slots.size():
			_pose(pin_slots[i], pin_poses[i])
		_step(1)
		if _s_spinning(sh):
			spin_second = true
	var expected10: int = roundi(float(BASE_DAMAGE[0]) * Rules.shadow_pct(10))
	var expected_gap10: int = roundi(Rules.shadow_interval(10) * 60.0)
	check(first_frame >= 18 and first_frame <= 22,
		"level 10 clone first attacks after the short target retry (frame %d)" % first_frame)
	check(second_frame > first_frame
		and absf(float(second_frame - first_frame) - float(expected_gap10)) <= 2.0,
		"level 10 clone repeats its %.1fs interval (gap %d)"
		% [Rules.shadow_interval(10), second_frame - first_frame])
	check(front_first == expected10 and behind_first == 0,
		"level 10 first attack hits the front for 55%% and misses behind")
	check(100000 - _get_health(behind) == expected10,
		"level 10 every second attack is circular and hits behind (got %d)"
		% (100000 - _get_health(behind)))
	check(_get_health(far_behind) == 100000,
		"level 10 circular attack uses the 4m radius")
	check(spin_second, "level 10 second attack is marked spinning")
	check(100000 - _get_health(front) >= expected10 * 2,
		"level 10 front target takes repeated hits")

	# Four concurrent clones at level 10, oldest replacement on the fifth dash.
	_setup(Rules.SPEC_SHADOW, 0, 10, {}, true, "")
	_park()
	var refs: Array = _shadow_array().duplicate()
	var origins: Array[Vector3] = [
		Vector3(-4.0, 0.0, -3.0), Vector3(-2.0, 0.0, -1.0), Vector3(0.0, 0.0, 1.0),
		Vector3(2.0, 0.0, -1.0), Vector3(4.0, 0.0, -3.0),
	]
	var dirs: Array[Vector3] = [RIGHT, FWD, LEFT, RIGHT, FWD]
	for i in 5:
		game.ground = origins[i]
		game.dash_cd = 0.0
		game.aim = dirs[i]
		game.evade(dirs[i])
		var expected_active: int = mini(i + 1, 4)
		check(_active_shadow_count() == expected_active,
			"shadow dash %d yields %d concurrent clone(s)" % [i + 1, expected_active])
		var frames: int = 0
		while float(game.dash) > 0.0 and frames < 120:
			_step(1)
			frames += 1
	arr = _shadow_array()
	for i in 4:
		check(is_same(arr[i], refs[i]), "shadow slot %d reuses its object" % i)
	active = _active_shadow_slots()
	check(active.size() == 4 and _battle_shadows_clean() == false,
		"four shadows are active together at level 10")
	var positions_ok: bool = true
	for i in range(1, 5):
		var found: bool = false
		for slot in active:
			if _flat_distance(_s_pos(arr[slot]), origins[i]) < 0.15:
				found = true
		if not found:
			positions_ok = false
	check(positions_ok, "four concurrent clones sit at the latest four dash origins")
	var oldest_present: bool = false
	for slot in active:
		if _flat_distance(_s_pos(arr[slot]), origins[0]) < 0.15:
			oldest_present = true
	check(not oldest_present, "fifth dash replaces the oldest clone")
	var newest_idx: int = _shadow_index_at(origins[4])
	check(newest_idx >= 0, "newest clone occupies the fifth dash origin")
	if newest_idx >= 0:
		var newest: Variant = arr[newest_idx]
		check(_s_dir(newest).dot(dirs[4]) > 0.99 and _s_attacks(newest) == 0
			and _s_remaining(newest) > 11.5,
			"replacement clone starts fresh with full life and direction")

	game.reset()
	check(_active_shadow_count() == 0 and _battle_shadows_clean()
		and _shadow_fields_valid() and not _old_shadow_fields_present()
		and _effect_count() == 0, "game reset clears all four shadow slots and effects")
	check(_shadows_size_ok(), "shadow array keeps four reusable slots after reset")
	game.ground = Vector3.ZERO
	game.dash_cd = 0.0
	game.aim = RIGHT
	game.evade(RIGHT)
	check(_active_shadow_count() == 1 and _shadow_index_at(Vector3.ZERO) >= 0,
		"shadow dash works again after reset")


func _effect_exists_at(kind: String, pos: Vector3, tolerance: float = 0.25) -> bool:
	var effects: Array[Dictionary] = _effects()
	for ev in effects:
		if String(ev.get("kind", "")) != kind:
			continue
		var at: Vector3 = ev.get("at", Vector3.ZERO) as Vector3
		if _flat_distance(at, pos) < tolerance:
			return true
	return false


func _test_shadow_echo() -> void:
	# One clone echoes after its own third hit, never earlier.
	_shadow_dash(2, {Rules.SK_ECHO: 1})
	var arr: Array = _shadow_array()
	var active: Array[int] = _active_shadow_slots()
	if active.is_empty():
		check(false, "echo shadow spawns")
		return
	var sh: Variant = arr[active[0]]
	var dash_frames: int = _finish_dash()
	var slot: int = _grunt_slot()
	var target_pos: Vector3 = RIGHT * 1.5
	_set_variant_health(slot, Horde.VARIANT_GRUNT, 100000)
	_pose(slot, target_pos)
	var before: int = _get_health(slot)
	var third_frame: int = -1
	var echo_frame: int = -1
	var early_echo: bool = false
	var direct_at_third: int = 0
	var total_frames: int = dash_frames
	for _f in 230:
		_pose(slot, target_pos)
		_step(1)
		total_frames += 1
		var attacks_now: int = _s_attacks(sh)
		if attacks_now >= 3 and third_frame < 0:
			third_frame = total_frames
			direct_at_third = before - _get_health(slot)
		if _effect_count("echo") > 0 and echo_frame < 0:
			echo_frame = total_frames
			if attacks_now < 3:
				early_echo = true
			break
	var clone_hit: int = roundi(float(BASE_DAMAGE[0]) * Rules.shadow_pct(2))
	var direct_total: int = clone_hit * 3
	check(third_frame >= 138 and third_frame <= 142,
		"echo clone reaches its third hit on the 1s cadence (frame %d)" % third_frame)
	check(not early_echo and echo_frame > third_frame,
		"clone echo waits for that clone's own third hit")
	check(echo_frame - third_frame >= 34 and echo_frame - third_frame <= 38,
		"clone echo fires after about 0.6s")
	check(direct_at_third == direct_total,
		"clone third hit deals three shadow hits total (got %d)" % direct_at_third)
	var expected_echo: int = roundi(float(clone_hit) * Rules.echo_pct(1))
	var echo_delta: int = (before - _get_health(slot)) - direct_total
	check(echo_delta == expected_echo,
		"clone echo repeats 30%% of one clone hit (expected %d, got %d)" % [expected_echo, echo_delta])
	check(_effect_exists_at("echo", target_pos), "clone echo emits a valid echo event at its target")
	_pin_one(slot, target_pos, 10)
	check(before - _get_health(slot) == direct_total + expected_echo, "clone echo hits once")

	# Two clones keep independent third-hit counters and each echoes.
	_setup(Rules.SPEC_SHADOW, 0, 4, {Rules.SK_ECHO: 1}, true, "")
	_park()
	var origin_a: Vector3 = Vector3.ZERO
	var origin_b: Vector3 = Vector3(0.0, 0.0, -6.0)
	game.ground = origin_a
	game.dash_cd = 0.0
	game.aim = RIGHT
	game.evade(RIGHT)
	_finish_dash()
	arr = _shadow_array()
	var idx1: int = _shadow_index_at(origin_a)
	if idx1 < 0:
		check(false, "first echo clone is active")
		return
	var sh1: Variant = arr[idx1]
	var pair: Array[int] = _distinct_grunt_slots(2)
	var target_a: int = pair[0]
	var target_b: int = pair[1]
	var pos_a: Vector3 = origin_a + RIGHT * 1.5
	var pos_b: Vector3 = origin_b + FWD * 1.5
	_set_variant_health(target_a, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(target_b, Horde.VARIANT_GRUNT, 100000)
	_pose(target_a, pos_a)
	_pose(target_b, FAR)
	_pin_one(target_a, pos_a, 60)
	check(_s_attacks(sh1) >= 1, "first clone attacks before the second spawns")
	game.ground = origin_b
	game.dash_cd = 0.0
	game.aim = FWD
	game.evade(FWD)
	var idx2: int = _shadow_index_at(origin_b)
	check(_active_shadow_count() == 2 and idx2 >= 0 and idx2 != idx1,
		"second shadow dash adds a concurrent clone")
	if idx2 < 0:
		return
	var sh2: Variant = arr[idx2]
	var seen_a: bool = false
	var seen_b: bool = false
	var frames: int = 0
	while frames < 360 and not (seen_a and seen_b):
		_pose(target_a, pos_a)
		_pose(target_b, pos_b)
		_step(1)
		frames += 1
		var effects: Array[Dictionary] = _effects()
		for ev in effects:
			if String(ev.get("kind", "")) != "echo":
				continue
			var at: Vector3 = ev.get("at", Vector3.ZERO) as Vector3
			if _flat_distance(at, pos_a) < 0.25:
				seen_a = true
			if _flat_distance(at, pos_b) < 0.25:
				seen_b = true
	check(seen_a and seen_b, "each clone echoes on its own third hit")
	var clone_hit4: int = roundi(float(BASE_DAMAGE[0]) * Rules.shadow_pct(4))
	var echo4: int = roundi(float(clone_hit4) * Rules.echo_pct(1))
	check(_s_attacks(sh1) >= 3 and _s_attacks(sh2) >= 3,
		"both clones reach their own third attack")
	var total_a: int = 100000 - _get_health(target_a)
	var total_b: int = 100000 - _get_health(target_b)
	check(total_a == _s_attacks(sh1) * clone_hit4 + echo4,
		"first clone total matches its own hits plus one echo (expected %d, got %d)"
		% [_s_attacks(sh1) * clone_hit4 + echo4, total_a])
	check(total_b == _s_attacks(sh2) * clone_hit4 + echo4,
		"second clone total matches its own hits plus one echo (expected %d, got %d)"
		% [_s_attacks(sh2) * clone_hit4 + echo4, total_b])


# ---------------------------------------------------------------------------
# Skills.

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
		check(flat_dir.length() > 2.5 and flat_dir.dot(flat_end) > 0.0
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


func _gravity_trial(with_skill: bool, spec: int = Rules.SPEC_RUSH, rank: int = 1,
		center: Vector3 = Vector3(2.0, 0.0, 1.0)) -> Dictionary:
	var ranks: Dictionary = {Rules.SK_GRAVITY: rank} if with_skill else {}
	_setup(spec, 1, 2, ranks, true, "")
	_park()
	var pair: Array[int] = _distinct_grunt_slots(2)
	var far_slot: int = pair[0]
	var near_slot: int = pair[1]
	_set_variant_health(far_slot, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(near_slot, Horde.VARIANT_GRUNT, 100000)
	var start_pos: Vector3 = center + RIGHT * 3.7
	var near_pos: Vector3 = center + RIGHT * 1.2
	_pose(far_slot, start_pos)
	_pose(near_slot, near_pos)
	game.ground = center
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
		"distance": _flat_distance(pos, center),
		"damage": before - _get_health(far_slot),
		"event": gravity_ev,
		"alive": _is_alive(far_slot),
		"near_damage": before_near - _get_health(near_slot),
		"near_distance": _flat_distance(near, center),
		"near_alive": _is_alive(near_slot),
		"center_error": _flat_distance(game.ground, center),
	}
	return result


func _gravity_impulse_distance() -> float:
	if not _earn_rush_impulse(2, {Rules.SK_GRAVITY: 1}):
		check(false, "gravity impulse trial earns impulse")
		return 0.0
	var ranks: PackedInt32Array = lab.ranks.duplicate()
	ranks[Rules.SK_GRAVITY] = 1
	lab.ranks = ranks
	game.ground = Vector3.ZERO
	game._move_velocity = Vector3.ZERO
	game._dash_carry = Vector3.ZERO
	var center: Vector3 = Vector3.ZERO
	_park()
	var slot: int = _grunt_slot()
	_set_variant_health(slot, Horde.VARIANT_GRUNT, 100000)
	_pose(slot, center + RIGHT * 3.7)
	game.aim = FWD
	game.jump()
	game.attack(false)
	_step(1)
	_step(11)
	var pos: Vector3 = _positions()[slot]
	return _flat_distance(pos, center)


func _test_skill_gravity() -> void:
	var center: Vector3 = Vector3(2.0, 0.0, 1.0)
	var control: Dictionary = _gravity_trial(false, Rules.SPEC_RUSH, 1, center)
	var pulled: Dictionary = _gravity_trial(true, Rules.SPEC_RUSH, 1, center)
	var control_dist: float = float(control["distance"])
	var pulled_dist: float = float(pulled["distance"])
	var expected_pull_dist: float = 3.7 - 12.0 * 10.0 * STEP
	check(control_dist > 2.0 and pulled_dist >= expected_pull_dist - 0.25
		and pulled_dist <= expected_pull_dist + 0.25 and control_dist - pulled_dist > 1.5,
		"gravity pull moves enemies closer than control (%.2f vs %.2f, expected ~%.2f)"
		% [pulled_dist, control_dist, expected_pull_dist])
	check(int(control["event"].size()) == 0, "gravity event only appears with the skill")
	var ev: Dictionary = pulled["event"] as Dictionary
	check(not ev.is_empty() and _effect_valid(ev)
		and absf(float(ev["radius"]) - Rules.gravity_radius(1)) < 0.01
		and (ev["dir"] as Vector3).length() < 0.001
		and _flat_distance(ev["at"] as Vector3, center) < 0.05,
		"gravity emits a valid pull event centered at the slam")
	check(not ev.is_empty() and _flat_distance((ev["at"] as Vector3), center) < 0.05,
		"gravity center tracks the moved hero position")
	check(absf(Rules.gravity_radius(1) - 4.0) < 0.001 and absf(Rules.gravity_radius(2) - 4.5) < 0.001,
		"gravity pull radius is unchanged by the slam rules")
	check(float(pulled["center_error"]) < 0.2 and float(control["center_error"]) < 0.2,
		"gravity slam stays centered on the hero ground position")
	var expected_plain: int = roundi(float(BASE_DAMAGE[0]) * Rules.slam_mult(Rules.SPEC_RUSH, 2, false))
	check(int(control["damage"]) == 0 and bool(control["alive"]),
		"plain rush slam leaves the 3.7m enemy outside its 2.5m impact (got %d)" % int(control["damage"]))
	check(int(pulled["damage"]) == 0 and bool(pulled["alive"]),
		"gravity slam impact core leaves the 3.7m enemy undamaged (got %d)" % int(pulled["damage"]))
	check(int(control["near_damage"]) == expected_plain and int(pulled["near_damage"]) == expected_plain
		and bool(control["near_alive"]) and bool(pulled["near_alive"]),
		"near target takes the same plain slam damage with and without gravity (got %d and %d)"
		% [int(control["near_damage"]), int(pulled["near_damage"])])
	check(float(pulled["near_distance"]) < 1.2 and float(control["near_distance"]) > 1.2,
		"gravity pull never pushes the near target (%.2f vs %.2f)"
		% [float(pulled["near_distance"]), float(control["near_distance"])])
	_step(35)
	check(_effect_count("gravity") == 0, "gravity event expires")

	# Non-rush gravity card slam: 2m impact, base damage, pull around the slamming hero.
	var nonrush: Dictionary = _gravity_trial(true, Rules.SPEC_BLADE, 1, Vector3.ZERO)
	var nonrush_ev: Dictionary = nonrush["event"] as Dictionary
	check(not nonrush_ev.is_empty() and _effect_valid(nonrush_ev)
		and absf(float(nonrush_ev["radius"]) - Rules.gravity_radius(1)) < 0.01,
		"non-rush gravity slam emits the unchanged pull ring")
	check(float(nonrush["distance"]) < 2.5,
		"non-rush gravity pull drags the 3.7m enemy inward (%.2f)" % float(nonrush["distance"]))
	check(int(nonrush["near_damage"]) == int(BASE_DAMAGE[0]) and int(nonrush["damage"]) == 0
		and float(nonrush["near_distance"]) < 1.2,
		"non-rush gravity slam damages only the 2m core without pushing")

	# Rush impulse boosts the pull speed as before.
	var pull_control: float = float(_gravity_trial(true, Rules.SPEC_RUSH, 1, Vector3.ZERO)["distance"])
	var pull_impulse: float = _gravity_impulse_distance()
	check(pull_impulse < pull_control - 0.15 and pull_impulse > 0.0,
		"rush impulse boosts gravity pull (%.2f vs %.2f)" % [pull_impulse, pull_control])
	check(not bool(lab.battle.impulse), "impulse was consumed by the gravity slam")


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
	_setup(Rules.SPEC_BLADE, 1, 2, {Rules.SK_DELAYED: 1}, true, "")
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


func _test_shadow_delayed_exit() -> void:
	var expected_delayed: int = roundi(float(BASE_DAMAGE[0]) * Rules.delayed_pct(1))
	# Replacement: a new dash replaces the clone and emits a circular cut at its old post.
	_setup(Rules.SPEC_SHADOW, 0, 2, {Rules.SK_DELAYED: 1}, true, "")
	_park()
	var origin_a: Vector3 = Vector3.ZERO
	game.ground = origin_a
	game.dash_cd = 0.0
	game.aim = RIGHT
	game.evade(RIGHT)
	_step(90)
	check(_active_shadow_count() == 1 and _effect_count("delayed") == 0,
		"first dash delayed cone resolves before the replacement")
	var pair: Array[int] = _distinct_grunt_slots(2)
	var near_slot: int = pair[0]
	var far_slot: int = pair[1]
	var near_pos: Vector3 = origin_a + LEFT * 3.0
	var far_pos: Vector3 = origin_a + LEFT * 3.8
	_set_variant_health(near_slot, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(far_slot, Horde.VARIANT_GRUNT, 100000)
	_pose(near_slot, near_pos)
	_pose(far_slot, far_pos)
	var near_before: int = _get_health(near_slot)
	var far_before: int = _get_health(far_slot)
	var origin_b: Vector3 = Vector3(6.0, 0.0, 0.0)
	game.ground = origin_b
	game.dash_cd = 0.0
	game.aim = RIGHT
	game.evade(RIGHT)
	check(_active_shadow_count() == 1 and _shadow_index_at(origin_b) >= 0
		and _shadow_index_at(origin_a) < 0, "replacement removes the oldest clone")
	var hit_seen: bool = _get_health(near_slot) != near_before
	var event_seen: bool = _effect_exists_at("delayed", origin_a, 0.2)
	var poll: int = 0
	while poll < 100 and not (hit_seen and event_seen):
		_pose(near_slot, near_pos)
		_pose(far_slot, far_pos)
		_step(1)
		poll += 1
		if _get_health(near_slot) != near_before:
			hit_seen = true
		if _effect_exists_at("delayed", origin_a, 0.2):
			event_seen = true
	check(hit_seen and event_seen, "replacement triggers a circular delayed cut at the old clone")
	var near_delta: int = near_before - _get_health(near_slot)
	var far_delta: int = far_before - _get_health(far_slot)
	check(near_delta == expected_delayed,
		"replacement circular delayed cut deals 80%% base (expected %d, got %d)"
		% [expected_delayed, near_delta])
	check(far_delta == 0, "replacement circular delayed cut misses beyond 3m (got %d)" % far_delta)
	var ev: Dictionary = _find_delayed_at(origin_a)
	check(not ev.is_empty() and _effect_valid(ev)
		and absf(float(ev["radius"]) - Rules.DELAYED_RADIUS) < 0.01,
		"replacement delayed cut event is a valid 3m circle at the old clone")

	# Expiration: when the clone's life runs out, its exit also emits the circle.
	_setup(Rules.SPEC_SHADOW, 0, 2, {Rules.SK_DELAYED: 1}, true, "")
	_park()
	origin_a = Vector3.ZERO
	game.ground = origin_a
	game.dash_cd = 0.0
	game.aim = RIGHT
	game.evade(RIGHT)
	_step(90)
	check(_active_shadow_count() == 1, "expiry test has an active clone")
	pair = _distinct_grunt_slots(2)
	near_slot = pair[0]
	far_slot = pair[1]
	near_pos = origin_a + LEFT * 3.0
	far_pos = origin_a + LEFT * 3.8
	_set_variant_health(near_slot, Horde.VARIANT_GRUNT, 100000)
	_set_variant_health(far_slot, Horde.VARIANT_GRUNT, 100000)
	_pose(near_slot, near_pos)
	_pose(far_slot, far_pos)
	near_before = _get_health(near_slot)
	far_before = _get_health(far_slot)
	var early_damage: bool = false
	hit_seen = false
	event_seen = false
	var expire_frames: int = 0
	while _active_shadow_count() > 0 and expire_frames < 420:
		_pose(near_slot, near_pos)
		_pose(far_slot, far_pos)
		_step(1)
		expire_frames += 1
		if _active_shadow_count() > 0 and (_get_health(near_slot) != near_before
				or _get_health(far_slot) != far_before):
			early_damage = true
		if _get_health(near_slot) != near_before:
			hit_seen = true
		if _effect_exists_at("delayed", origin_a, 0.2):
			event_seen = true
	check(not early_damage, "clone never reaches the 3m exit target before expiring")
	check(_active_shadow_count() == 0, "shadow expires on its own for the exit cut")
	poll = 0
	while poll < 100 and not (hit_seen and event_seen):
		_pose(near_slot, near_pos)
		_pose(far_slot, far_pos)
		_step(1)
		poll += 1
		if _get_health(near_slot) != near_before:
			hit_seen = true
		if _effect_exists_at("delayed", origin_a, 0.2):
			event_seen = true
	check(hit_seen and event_seen, "expiring clone triggers its circular delayed exit cut")
	near_delta = near_before - _get_health(near_slot)
	far_delta = far_before - _get_health(far_slot)
	check(near_delta == expected_delayed,
		"expiry circular delayed cut deals 80%% base (expected %d, got %d)"
		% [expected_delayed, near_delta])
	check(far_delta == 0, "expiry circular delayed cut misses beyond 3m (got %d)" % far_delta)
	ev = _find_delayed_at(origin_a)
	check(not ev.is_empty() and _effect_valid(ev)
		and absf(float(ev["radius"]) - Rules.DELAYED_RADIUS) < 0.01,
		"expiry delayed cut event is a valid 3m circle at the expired clone")


func _find_delayed_at(pos: Vector3) -> Dictionary:
	var effects: Array[Dictionary] = _effects()
	for ev in effects:
		if String(ev.get("kind", "")) != "delayed":
			continue
		var at: Vector3 = ev.get("at", Vector3.ZERO) as Vector3
		if _flat_distance(at, pos) < 0.25:
			return ev
	return {}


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
	check(_active_shadow_count() > 0 and _effect_count("fire") > 0,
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
	check(_active_shadow_count() > 0 and _effect_count() > 0,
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
		and is_zero_approx(float(battle_obj.slam_cd)) and _battle_shadows_clean()
		and _shadow_fields_valid() and not _old_shadow_fields_present()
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
		and is_zero_approx(float(battle_obj.slam_cd)) and _battle_shadows_clean()
		and _shadow_fields_valid() and not _old_shadow_fields_present()
		and _effect_count() == 0, "battle.reset clears public state and effects")
	_step(120)
	check(_effect_count() == 0, "no wave events resume after battle.reset")
