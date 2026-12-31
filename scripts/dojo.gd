extends RefCounted

const Horde := preload("res://scripts/horde.gd")
const Rules := preload("res://scripts/dojo_rules.gd")

const SPEC_COUNT := 4
const SKILL_COUNT: int = Rules.SKILL_COUNT
const SKILL_OWNER: Array[int] = Rules.SKILL_OWNER
const SLOT_LIMIT := 5
const WIDE_RANK := 1
const DOJO_ELITE_HP := 1200
const STAGE_REACH: Array[float] = [2.45, 2.95, 3.6]
const STAGE_DAMAGE: Array[float] = [1.0, 1.0, 1.85]
const STAGE_ELITES: Array[int] = [1, 2, 5]
const CLOSE_ELITE := Vector3(-2.05, 0.0, -1.05)

var spec: int = -1
var level: int = 2
var ranks: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]):
	set(value):
		var padded: PackedInt32Array = value
		if padded.size() != SKILL_COUNT:
			padded.resize(SKILL_COUNT)
		ranks = padded
var invincible: bool = true
var menu: String = "spec"
var offers: Array[int] = []
var battle = preload("res://scripts/dojo_battle.gd").new()
var aim_point: Vector3 = Vector3.INF

var _omitted_school: int = -1
var _omit_cycle: Array[int] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


func roll_specs() -> void:
	var omitted: int = _next_omitted_school()
	var pool: Array[int] = []
	for school in SPEC_COUNT:
		if school != omitted:
			pool.append(school)
	_shuffle(pool)
	offers.clear()
	for school in pool:
		offers.append(school)


func roll_skills() -> void:
	offers.clear()
	if spec < 0 or spec >= SPEC_COUNT:
		var pool: Array[int] = []
		for skill in SKILL_COUNT:
			pool.append(skill)
		_shuffle(pool)
		for i in 3:
			offers.append(pool[i])
		return
	if used() >= SLOT_LIMIT:
		_roll_full_skills()
	else:
		_roll_open_skills()


func choose_spec(id: int) -> void:
	if id < 0 or id >= SPEC_COUNT:
		return
	spec = id
	clear_skills()
	roll_skills()
	menu = "skills"


func take(id: int) -> bool:
	if id < 0 or id >= SKILL_COUNT:
		return false
	if ranks[id] <= 0 and used() >= SLOT_LIMIT:
		return false
	var updated: PackedInt32Array = ranks
	updated[id] += 1
	ranks = updated
	level += 1
	roll_skills()
	return true


func clear_skills() -> void:
	var cleared: PackedInt32Array = ranks
	cleared.fill(0)
	ranks = cleared
	level = 2


func used() -> int:
	var count: int = 0
	for skill in ranks.size():
		if ranks[skill] > 0:
			count += 1
	return count


func configure(g) -> void:
	aim_point = Vector3.INF
	var stage: int = clampi(int(g.showcase.stage), 0, 2)
	g.combat.dojo = self
	g.combat.finisher_rank = 0
	g.combat.wave_explodes = false
	g.combat.elite_resistance = false
	var wide_rank: int = ranks[WIDE_RANK]
	var wide_mult: float = 1.0
	if wide_rank > 0:
		wide_mult = 1.15 + 0.10 * float(wide_rank - 1)
	var base_radius: float = float(g.combat.profile.radius)
	g.combat.reach_scale = float(STAGE_REACH[stage]) / base_radius * wide_mult
	g.combat.damage_scale = float(STAGE_DAMAGE[stage])
	_configure_horde(g.horde, stage)
	battle.reset()


func step(g, dt: float) -> void:
	battle.step(g, self, dt)


func on_dash(g) -> void:
	battle.on_dash(g, self)


func _configure_horde(h, stage: int) -> void:
	h.elite_hp_override = DOJO_ELITE_HP
	h.dojo_contacts = true
	h.slow_centers = PackedVector3Array()
	h.slow_fraction = 0.0
	var count: int = int(h.positions.size())
	var required: int = STAGE_ELITES[stage]
	var elite_slots: Array[int] = []
	for i in count:
		if int(h.variant[i]) == Horde.VARIANT_ELITE:
			h.set_variant(i, Horde.VARIANT_ELITE)
			elite_slots.append(i)
	while elite_slots.size() < required:
		var pick: int = -1
		for i in count:
			if int(h.variant[i]) != Horde.VARIANT_ELITE and int(h.heavy[i]) != 0:
				pick = i
				break
		if pick < 0:
			for i in count:
				if int(h.variant[i]) != Horde.VARIANT_ELITE:
					pick = i
					break
		if pick < 0:
			break
		h.set_variant(pick, Horde.VARIANT_ELITE)
		elite_slots.append(pick)
	if stage == 0 and not elite_slots.is_empty():
		h.place(elite_slots[0], CLOSE_ELITE)
	h.refresh()


func _next_omitted_school() -> int:
	if _omit_cycle.is_empty():
		for school in SPEC_COUNT:
			_omit_cycle.append(school)
		_shuffle(_omit_cycle)
		if _omitted_school >= 0 and _omit_cycle[0] == _omitted_school:
			var first: int = _omit_cycle[0]
			_omit_cycle[0] = _omit_cycle[1]
			_omit_cycle[1] = first
	var omitted: int = _omit_cycle[0]
	_omit_cycle.remove_at(0)
	_omitted_school = omitted
	return omitted


func _roll_open_skills() -> void:
	var learned: int = -1
	var learned_count: int = 0
	for skill in SKILL_COUNT:
		if ranks[skill] > 0:
			learned_count += 1
			if _rng.randi_range(0, learned_count - 1) == 0:
				learned = skill
	var own_skill: int = -1
	var foreign_a: int = -1
	var foreign_b: int = -1
	if learned >= 0:
		var learned_owner: int = int(SKILL_OWNER[learned])
		if learned_owner == spec:
			own_skill = learned
			var schools: Array[int] = []
			for school in SPEC_COUNT:
				if school != spec:
					schools.append(school)
			_shuffle(schools)
			foreign_a = _pick_school_skill(schools[0])
			foreign_b = _pick_school_skill(schools[1])
		else:
			foreign_a = learned
			var others: Array[int] = []
			for school in SPEC_COUNT:
				if school != spec and school != learned_owner:
					others.append(school)
			foreign_b = _pick_school_skill(others[_rng.randi_range(0, others.size() - 1)])
			own_skill = _pick_school_skill(spec)
	else:
		own_skill = _pick_school_skill(spec)
		var schools: Array[int] = []
		for school in SPEC_COUNT:
			if school != spec:
				schools.append(school)
		_shuffle(schools)
		foreign_a = _pick_school_skill(schools[0])
		foreign_b = _pick_school_skill(schools[1])
	offers.append(own_skill)
	offers.append(foreign_a)
	offers.append(foreign_b)
	_shuffle(offers)


func _pick_school_skill(school: int) -> int:
	var total: int = 0
	for skill in SKILL_COUNT:
		if int(SKILL_OWNER[skill]) == school:
			total += 1
	if total <= 0:
		return -1
	var pick: int = _rng.randi_range(0, total - 1)
	for skill in SKILL_COUNT:
		if int(SKILL_OWNER[skill]) == school:
			if pick == 0:
				return skill
			pick -= 1
	return -1


func _roll_full_skills() -> void:
	var own: Array[int] = []
	var foreign: Array[int] = []
	for skill in SKILL_COUNT:
		if ranks[skill] <= 0:
			continue
		if int(SKILL_OWNER[skill]) == spec:
			own.append(skill)
		else:
			foreign.append(skill)
	_shuffle(own)
	_shuffle(foreign)
	var chosen: Array[int] = []
	if not own.is_empty():
		chosen.append(own[0])
	for skill in foreign:
		if chosen.size() >= 3:
			break
		chosen.append(skill)
	_shuffle(chosen)
	for skill in chosen:
		offers.append(skill)


func _shuffle(values: Array[int]) -> void:
	for i in range(values.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var swapped: int = values[i]
		values[i] = values[j]
		values[j] = swapped
