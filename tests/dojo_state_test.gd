extends SceneTree

const Dojo := preload("res://scripts/dojo.gd")
const Rules := preload("res://scripts/dojo_rules.gd")


class FakeProfile:
	var radius: float = 1.9


class FakeCombat:
	var dojo = null
	var profile = FakeProfile.new()
	var finisher_rank: int = 1
	var wave_explodes: bool = true
	var elite_resistance: bool = true
	var reach_scale: float = 1.0
	var damage_scale: float = 1.0


class FakeHorde:
	var positions := PackedVector3Array()
	var variant := PackedByteArray()
	var heavy := PackedByteArray()
	var health := PackedInt32Array()
	var elite_hp_override: int = 0
	var dojo_contacts := false
	var slow_centers := PackedVector3Array()
	var slow_fraction := 0.0
	var slow_radius := 0.0
	var placed: Array[Vector3] = []
	var refreshed: bool = false

	func _init(count: int, armor_interval: int) -> void:
		positions.resize(count)
		variant.resize(count)
		heavy.resize(count)
		health.resize(count)
		for i in count:
			heavy[i] = int(i % armor_interval == armor_interval - 1)
			variant[i] = 1 if heavy[i] != 0 else 0
			health[i] = variant_max_health(variant[i])

	func variant_max_health(v: int) -> int:
		if v == 3:
			return elite_hp_override if elite_hp_override > 0 else 600
		if v == 1:
			return 220
		return 100

	func set_variant(i: int, v: int) -> void:
		variant[i] = v
		heavy[i] = int(v == 1 or v == 3)
		health[i] = variant_max_health(v)

	func place(i: int, pos: Vector3) -> void:
		positions[i] = pos
		placed.append(pos)

	func refresh() -> void:
		refreshed = true


class FakeShowcase:
	var stage: int = 0


class FakeGame:
	var showcase = FakeShowcase.new()
	var combat = FakeCombat.new()
	var horde

	func _init(stage: int, count: int, armor_interval: int) -> void:
		showcase.stage = stage
		horde = FakeHorde.new(count, armor_interval)


var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _unique_three(values: Array[int]) -> bool:
	return values.size() == 3 and values[0] != values[1] and values[0] != values[2] and values[1] != values[2]


func _missing_school(values: Array[int]) -> int:
	for school in 4:
		if not (school in values):
			return school
	return -1


func run() -> void:
	_test_initial_and_spec_rotation()
	_test_picks_and_skills()
	_test_open_skill_variety()
	_test_full_and_cap()
	_test_full_foreign()
	_test_reset_and_clear()
	_test_configure_and_ranks()
	print("Dojo state tests: %d failure(s)" % failures)
	quit(1 if failures else 0)


func _test_initial_and_spec_rotation() -> void:
	var lab = Dojo.new()
	check(int(lab.spec) == -1 and int(lab.level) == 2 and int(lab.ranks.size()) == Rules.SKILL_COUNT
		and bool(lab.invincible) and String(lab.menu) == "spec" and lab.offers.is_empty(),
		"initial dojo state")
	var previous_missing: int = -1
	var omitted: Dictionary = {}
	var seen: Dictionary = {}
	var no_repeat: bool = true
	for roll in 9:
		lab.roll_specs()
		var values: Array[int] = lab.offers
		if not _unique_three(values) or _missing_school(values) < 0:
			no_repeat = false
			break
		var missing: int = _missing_school(values)
		if missing == previous_missing:
			no_repeat = false
		omitted[missing] = true
		for id in values:
			seen[id] = true
		previous_missing = missing
	check(no_repeat, "roll_specs offers three schools and rotates the omitted school")
	check(omitted.size() == 4 and seen.size() == 4, "spec rotation visits all four schools")
	var first_omissions: Dictionary = {}
	for i in 32:
		var probe = Dojo.new()
		probe.roll_specs()
		var probe_offers: Array[int] = probe.offers
		var probe_missing: int = _missing_school(probe_offers)
		if probe_missing >= 0:
			first_omissions[probe_missing] = true
	check(first_omissions.size() > 1, "roll_specs randomizes the initial omitted school")


func _test_picks_and_skills() -> void:
	var lab = Dojo.new()
	lab.roll_specs()
	var chosen: int = lab.offers[0]
	lab.choose_spec(chosen)
	check(int(lab.spec) == chosen and int(lab.level) == 2 and int(lab.used()) == 0
		and String(lab.menu) == "skills", "first spec pick initializes build and opens skills")
	var values: Array[int] = lab.offers
	check(_unique_three(values), "roll_skills offers three unique skills")
	var own: int = 0
	var foreign_schools: Dictionary = {}
	var all_own_or_foreign: bool = true
	for id in values:
		var school: int = int(Rules.SKILL_OWNER[id])
		if school == chosen:
			own += 1
		else:
			foreign_schools[school] = true
	check(own == 1 and foreign_schools.size() == 2, "skill offer is one own and two different foreign schools")
	var picked: int = values[0]
	check(lab.take(picked), "take accepts an offered skill")
	check(int(lab.ranks[picked]) == 1 and int(lab.level) == 3 and int(lab.used()) == 1,
		"take adds slot, level and rank")
	var kept: bool = true
	for i in 20:
		lab.roll_skills()
		var roll_values: Array[int] = lab.offers
		var roll_own: int = 0
		var roll_foreign: Dictionary = {}
		var has_upgrade: bool = false
		for id in roll_values:
			if int(lab.ranks[id]) > 0:
				has_upgrade = true
			var school: int = int(Rules.SKILL_OWNER[id])
			if school == chosen:
				roll_own += 1
			else:
				roll_foreign[school] = true
		if not _unique_three(roll_values) or roll_own != 1 or roll_foreign.size() != 2 or not has_upgrade:
			kept = false
			break
	check(kept, "rolls below five slots keep shape and include an upgrade when possible")
	var free_id: int = -1
	for id in Rules.SKILL_COUNT:
		if int(lab.ranks[id]) <= 0 and not (id in lab.offers):
			free_id = id
			break
	check(free_id >= 0 and lab.take(free_id), "take allows a free pick outside offers")
	check(int(lab.used()) == 2 and int(lab.level) == 4 and int(lab.ranks[free_id]) == 1,
		"free pick reserves a single slot")
	check(lab.take(free_id) and int(lab.ranks[free_id]) == 2 and int(lab.used()) == 2 and int(lab.level) == 5,
		"upgrade increments rank without adding a slot")


func _test_open_skill_variety() -> void:
	var lab = Dojo.new()
	lab.choose_spec(0)
	check(lab.take(0), "open variety: learns first own skill")
	check(lab.take(2), "open variety: learns a foreign skill")
	var unique_every_roll: bool = true
	var shape_ok: bool = true
	var upgrade_every_roll: bool = true
	var second_own_seen: bool = false
	var foreign_upgrade_seen: bool = false
	var seen: Dictionary = {}
	for i in 200:
		lab.roll_skills()
		var values: Array[int] = lab.offers
		if not _unique_three(values):
			unique_every_roll = false
		var own_count: int = 0
		var foreign_schools: Dictionary = {}
		var has_upgrade: bool = false
		for id in values:
			seen[id] = true
			if int(lab.ranks[id]) > 0:
				has_upgrade = true
			var school: int = int(Rules.SKILL_OWNER[id])
			if school == 0:
				own_count += 1
			else:
				foreign_schools[school] = true
			if id == 1:
				second_own_seen = true
			if id == 2:
				foreign_upgrade_seen = true
		if own_count != 1 or foreign_schools.size() != 2:
			shape_ok = false
		if not has_upgrade:
			upgrade_every_roll = false
	check(unique_every_roll, "open rolls never duplicate a skill")
	check(shape_ok, "open rolls keep one own and two foreign schools")
	check(second_own_seen, "second own skill appears with a learned own skill")
	check(foreign_upgrade_seen, "learned foreign upgrades are offered")
	check(upgrade_every_roll, "open rolls include an upgrade when possible")
	check(seen.size() == Rules.SKILL_COUNT, "open rolls allow all twelve skills")


func _test_full_and_cap() -> void:
	var lab = Dojo.new()
	lab.choose_spec(0)
	check(lab.take(0), "own skill learned")
	for id in [2, 4, 6, 7]:
		check(lab.take(id), "learn skill %d" % id)
	check(int(lab.used()) == 5, "five learned skills fill the build")
	var values: Array[int] = lab.offers
	var all_learned: bool = true
	var own_count: int = 0
	var foreign_count: int = 0
	for id in values:
		if int(lab.ranks[id]) <= 0:
			all_learned = false
		if int(Rules.SKILL_OWNER[id]) == 0:
			own_count += 1
		else:
			foreign_count += 1
	check(_unique_three(values) and all_learned, "full build offers only learned upgrades")
	check(own_count == 1 and foreign_count == 2, "full build offers one own and two foreign upgrades")
	var before_level: int = int(lab.level)
	var before_rank: int = int(lab.ranks[1])
	check(not lab.take(1), "full build rejects an unlearned skill")
	check(int(lab.level) == before_level and int(lab.ranks[1]) == before_rank,
		"rejected pick leaves build untouched")
	check(lab.take(0), "full build accepts an upgrade")
	check(int(lab.ranks[0]) == 2 and int(lab.level) == before_level + 1,
		"upgrade raises rank and level")
	var level_before: int = int(lab.level)
	var can_continue: bool = true
	for i in 12:
		lab.roll_skills()
		var full_values: Array[int] = lab.offers
		for id in full_values:
			if int(lab.ranks[id]) <= 0:
				can_continue = false
		if not _unique_three(full_values):
			can_continue = false
		if not lab.take(full_values[0]):
			can_continue = false
	check(can_continue and int(lab.level) == level_before + 12, "upgrades have no hard level cap")


func _test_full_foreign() -> void:
	var lab = Dojo.new()
	lab.choose_spec(0)
	var foreign_ids: Array[int] = [2, 3, 4, 5, 6]
	for id in foreign_ids:
		check(lab.take(id), "full foreign: learns skill %d" % id)
	check(int(lab.used()) == 5, "full foreign: fills all five slots")
	var ok: bool = true
	for i in 60:
		lab.roll_skills()
		var values: Array[int] = lab.offers
		if not _unique_three(values):
			ok = false
		for id in values:
			if int(lab.ranks[id]) <= 0 or int(Rules.SKILL_OWNER[id]) == 0:
				ok = false
	check(ok, "full foreign build offers three unique learned foreign skills")


func _test_reset_and_clear() -> void:
	var lab = Dojo.new()
	lab.choose_spec(2)
	lab.take(4)
	lab.take(4)
	var offers_before: Array[int] = lab.offers.duplicate()
	lab.menu = "all"
	var g = FakeGame.new(0, 7, 1000)
	lab.configure(g)
	check(int(lab.spec) == 2 and int(lab.level) == 4 and int(lab.ranks[4]) == 2
		and String(lab.menu) == "all" and lab.offers == offers_before,
		"configure preserves spec, ranks, level, menu and offers")
	lab.clear_skills()
	var empty: bool = true
	for rank in lab.ranks:
		if int(rank) != 0:
			empty = false
	check(empty and int(lab.level) == 2 and int(lab.used()) == 0 and int(lab.spec) == 2,
		"clear_skills resets ranks and level while keeping spec")


func _test_configure_and_ranks() -> void:
	var lab = Dojo.new()
	lab.choose_spec(0)
	lab.take(1)
	lab.ranks[1] = 1
	var g0 = FakeGame.new(0, 7, 1000)
	lab.configure(g0)
	var base: float = 2.45 / 1.9
	check(absf(float(g0.combat.reach_scale) - base * 1.15) < 0.0001,
		"wide rank 1 adds 15 percent reach")
	check(absf(float(g0.combat.damage_scale) - 1.0) < 0.0001, "stage 0 keeps base damage")
	check(not bool(g0.combat.wave_explodes) and not bool(g0.combat.elite_resistance)
		and int(g0.combat.finisher_rank) == 0, "dojo disables old finisher, wave and resistance")
	check(g0.combat.dojo == lab, "configure attaches lab to combat")
	var elites0: int = 0
	for i in int(g0.horde.variant.size()):
		if int(g0.horde.variant[i]) == 3:
			elites0 += 1
			check(int(g0.horde.health[i]) == 1200, "stage 0 elite has 1200 HP")
	check(elites0 == 1, "stage 0 gets its missing elite captain")
	check(not g0.horde.placed.is_empty() and g0.horde.placed[0].length() < 3.0,
		"stage 0 places an elite close to the hero")

	g0.showcase.stage = 1
	lab.ranks[1] = 2
	g0.horde = FakeHorde.new(36, 5)
	lab.configure(g0)
	check(absf(float(g0.combat.reach_scale) - 2.95 / 1.9 * 1.25) < 0.0001,
		"wide rank 2 adds another 10 percent reach")
	check(absf(float(g0.combat.damage_scale) - 1.0) < 0.0001, "stage 1 keeps base damage")
	var elites1: int = 0
	for i in int(g0.horde.variant.size()):
		if int(g0.horde.variant[i]) == 3:
			elites1 += 1
			check(int(g0.horde.health[i]) == 1200, "stage 1 elite has 1200 HP")
	check(elites1 == 2, "stage 1 gets two elite captains")

	g0.showcase.stage = 2
	lab.ranks[1] = 0
	g0.horde = FakeHorde.new(180, 4)
	lab.configure(g0)
	check(absf(float(g0.combat.reach_scale) - 3.6 / 1.9) < 0.0001, "stage 2 base reach")
	check(absf(float(g0.combat.damage_scale) - 1.85) < 0.0001, "stage 2 multiplies damage by 1.85")
	var elites2: int = 0
	for i in int(g0.horde.variant.size()):
		if int(g0.horde.variant[i]) == 3:
			elites2 += 1
			check(int(g0.horde.health[i]) == 1200, "stage 2 elite has 1200 HP")
	check(elites2 == 5, "stage 2 gets five elite captains")
