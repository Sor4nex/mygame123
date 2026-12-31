extends SceneTree

const Game := preload("res://main.tscn")
const Horde := preload("res://scripts/horde.gd")
const Rules := preload("res://scripts/dojo_rules.gd")
const T := preload("res://scripts/tuning.gd")

const STEP: float = 1.0 / 60.0
const FAR: Vector3 = Vector3(0.0, 0.0, 22.0)
const ORIGIN: Vector3 = Vector3.ZERO
const RIGHT: Vector3 = Vector3.RIGHT
const CONTACT_DAMAGE: int = 7

var _game: Variant
var _lab: Variant
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_game = Game.instantiate()
	root.add_child(_game)
	_game.set_physics_process(false)
	_game.audio.muted = true
	var hud: Variant = _game.hud
	if hud != null:
		hud.set_process(false)
	await process_frame
	_check("--dojo" in args and _game.lab != null and _game.showcase != null and _game.builds == null,
		"runs standalone dojo with -- --dojo and real main scene")
	if _game.lab == null:
		_finish()
		return
	_lab = _game.lab
	_test_captain_slam_guard()
	_test_contact_guard()
	_test_contact_windup()
	_test_contact_misses_moving_away()
	_test_contact_stun_interrupts()
	_test_rush_post_guard()
	_test_edge_blocked_guard()
	_test_shadow_idle_level10()
	_finish()


func _finish() -> void:
	print("Dojo guard tests: %d checks, %d failure(s)" % [_checks, _failures])
	if _game != null:
		_game.free()
	quit(1 if _failures else 0)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL ", label)


func _horde() -> Variant:
	return _game.horde


func _ground() -> Vector3:
	var point: Vector3 = _game.ground
	return point


func _setup(spec: int, level: int, ranks: Dictionary = {}) -> bool:
	if _game == null or _lab == null:
		return false
	_lab.spec = spec
	_lab.clear_skills()
	_lab.level = level
	var values: PackedInt32Array = PackedInt32Array()
	values.resize(Rules.SKILL_COUNT)
	for key in ranks.keys():
		var id: int = int(key)
		if id >= 0 and id < values.size():
			values[id] = int(ranks[key])
	_lab.ranks = values
	_lab.invincible = false
	_lab.menu = ""
	_game.showcase.stage = 0
	_game.reset()
	_game.suspended = false
	_game.ground = ORIGIN
	_game.aim = RIGHT
	_game.dash = 0.0
	_game.dash_age = 0.0
	_game.dash_cd = 0.0
	_game.hit_pause = 0.0
	_game.height = 0.0
	_game.jumping = false
	_game.diving = false
	_game._move_velocity = Vector3.ZERO
	_game._dash_carry = Vector3.ZERO
	_park_all()
	_game._show_hero(0.0, false)
	return true


func _park_all() -> void:
	var h: Variant = _horde()
	if h == null:
		return
	var count: int = int(h.positions.size())
	for i in count:
		h.place(i, FAR)


func _park_except(keep: Array[int]) -> void:
	var h: Variant = _horde()
	if h == null:
		return
	var count: int = int(h.positions.size())
	for i in count:
		if not (i in keep):
			h.place(i, FAR)


func _elite_slot() -> int:
	var h: Variant = _horde()
	if h == null:
		return -1
	var variants: PackedByteArray = h.variant
	for i in variants.size():
		if int(variants[i]) == Horde.VARIANT_ELITE:
			return i
	return -1


func _grunt_slot() -> int:
	var h: Variant = _horde()
	if h == null:
		return -1
	var variants: PackedByteArray = h.variant
	for i in variants.size():
		if int(variants[i]) == Horde.VARIANT_GRUNT:
			return i
	for i in variants.size():
		if int(variants[i]) != Horde.VARIANT_ELITE:
			return i
	return 0 if variants.size() > 0 else -1


func _health(slot: int) -> int:
	var h: Variant = _horde()
	if h == null:
		return -1
	var raw: Variant = h.get("health")
	if not (raw is PackedInt32Array):
		return -1
	var health: PackedInt32Array = raw
	if slot < 0 or slot >= health.size():
		return -1
	return int(health[slot])


func _set_health(slot: int, value: int) -> void:
	var h: Variant = _horde()
	if h == null:
		return
	var raw: Variant = h.get("health")
	if not (raw is PackedInt32Array):
		return
	var health: PackedInt32Array = raw
	if slot < 0 or slot >= health.size():
		return
	health[slot] = value
	h.set("health", health)


func _arm_slam(slot: int, lock_pos: Vector3) -> bool:
	var h: Variant = _horde()
	if h == null or slot < 0:
		return false
	var raw_timer: Variant = h.get("_slam_timer")
	var raw_lock: Variant = h.get("_slam_lock")
	if not (raw_timer is PackedFloat32Array) or not (raw_lock is PackedVector3Array):
		return false
	var timer: PackedFloat32Array = raw_timer
	var lock: PackedVector3Array = raw_lock
	if slot >= timer.size() or slot >= lock.size():
		return false
	timer[slot] = Horde.SLAM_WINDUP - STEP * 0.5
	lock[slot] = Vector3(lock_pos.x, 0.0, lock_pos.z)
	h.set("_slam_timer", timer)
	h.set("_slam_lock", lock)
	return true


func _shadow_stats() -> Dictionary:
	var result: Dictionary = {
		"count": 0, "active": 0, "attacks": 0, "combo": 0,
		"min_remaining": INF, "max_attacks": 0,
	}
	if _lab == null:
		return result
	var battle: Variant = _lab.battle
	if battle == null:
		return result
	var raw: Variant = battle.shadows
	if not (raw is Array):
		return result
	var slots: Array = raw as Array
	result["count"] = slots.size()
	for value in slots:
		var slot: Variant = value
		if slot == null:
			continue
		var remaining: float = float(slot.remaining)
		if remaining <= 0.0:
			continue
		var attacks: int = int(slot.attacks)
		result["active"] = int(result["active"]) + 1
		result["attacks"] = int(result["attacks"]) + attacks
		result["combo"] = int(result["combo"]) + int(slot.combo)
		result["min_remaining"] = minf(float(result["min_remaining"]), remaining)
		result["max_attacks"] = maxi(int(result["max_attacks"]), attacks)
	return result


func _all_active_attacks(needed: int) -> bool:
	var raw: Variant = _lab.battle.shadows
	if not (raw is Array):
		return false
	var slots: Array = raw as Array
	var active: int = 0
	for value in slots:
		var slot: Variant = value
		if slot == null:
			continue
		if float(slot.remaining) <= 0.0:
			continue
		active += 1
		if int(slot.attacks) < needed:
			return false
	return active == 4


func _test_captain_slam_guard() -> void:
	if not _setup(Rules.SPEC_BLADE, 2, {}):
		_check(false, "captain slam guard setup")
		return
	var h: Variant = _horde()
	var elite: int = _elite_slot()
	_check(elite >= 0 and not bool(_lab.invincible),
		"captain slam guard uses real horde and non-invincible hero")
	if elite < 0:
		return
	_game.aim = RIGHT
	_game.evade(RIGHT)
	_check(float(_game.dash) > 0.0 and absf(float(_game.dash) - Rules.DASH_TIME) < 0.001,
		"dojo dash starts at 0.25s with real HP")
	for tick in range(1, 17):
		var arm: bool = tick == 1 or tick == 8 or tick == 15 or tick == 16
		if arm:
			_arm_slam(elite, _ground())
		_game.simulate(STEP, Vector3.ZERO)
		if tick == 1 or tick == 8 or tick == 15:
			_check(int(_game.hp) == T.HP and bool(h.slam_hit_at(elite)),
				"captain impact on guarded dash tick %d keeps real HP %d" % [tick, int(_game.hp)])
		elif tick == 16:
			_check(int(_game.hp) == T.HP - Horde.SLAM_DAMAGE and bool(h.slam_hit_at(elite)),
				"captain impact on tick 16 of dojo dash deals real HP damage (HP %d)" % int(_game.hp))


func _test_contact_guard() -> void:
	if not _setup(Rules.SPEC_BLADE, 2, {}):
		_check(false, "contact guard setup")
		return
	var h: Variant = _horde()
	var slot: int = _grunt_slot()
	_check(slot >= 0, "contact guard finds a real grunt")
	if slot < 0:
		return
	_set_health(slot, 100000)
	_game.aim = RIGHT
	_game.evade(RIGHT)
	for tick in range(1, 16):
		_park_except([slot])
		h.place(slot, _ground())
		_game.simulate(STEP, Vector3.ZERO)
		if tick == 1:
			_check(int(_game.hp) == T.HP and float(h.contact_progress(slot)) > 0.0,
				"contact windup starts during dash guard without instant damage (HP %d)" % int(_game.hp))
		elif tick == 8:
			_check(int(_game.hp) == T.HP and float(h.contact_progress(slot)) > 0.0,
				"contact windup continues under guard on tick 8 (HP %d)" % int(_game.hp))
		elif tick == 15:
			_check(int(_game.hp) == T.HP,
				"contact completion under guard on tick 15 deals no damage (HP %d)" % int(_game.hp))
	_check(is_zero_approx(float(_game.dash)), "contact guard dash ends after 15 ticks")
	var delayed_hit: bool = false
	for frame in 90:
		_park_except([slot])
		h.place(slot, _ground())
		_game.simulate(STEP, Vector3.ZERO)
		if int(_game.hp) != T.HP:
			delayed_hit = true
			break
	_check(delayed_hit and int(_game.hp) == T.HP - CONTACT_DAMAGE,
		"contact lands after guard and cooldown with delayed real HP damage (HP %d)" % int(_game.hp))


func _test_contact_windup() -> void:
	if not _setup(Rules.SPEC_BLADE, 2, {}):
		_check(false, "contact windup setup")
		return
	var h: Variant = _horde()
	var slot: int = _grunt_slot()
	_check(slot >= 0, "contact windup finds a real grunt")
	if slot < 0:
		return
	_set_health(slot, 100000)
	var first_tick_ok: bool = false
	var hit_tick: int = -1
	for tick in range(1, 25):
		_park_except([slot])
		h.place(slot, _ground())
		_game.simulate(STEP, Vector3.ZERO)
		if tick == 1:
			var progress: float = float(h.contact_progress(slot))
			first_tick_ok = int(_game.hp) == T.HP and progress > 0.0 and progress < 1.0
		if int(_game.hp) < T.HP:
			hit_tick = tick
			break
	_check(first_tick_ok, "contact windup starts without instant damage")
	_check(hit_tick >= 14 and hit_tick <= 17 and int(_game.hp) == T.HP - CONTACT_DAMAGE,
		"contact strike lands after the 0.25s windup on tick %d (HP %d)" % [hit_tick, int(_game.hp)])
	if hit_tick < 0:
		return
	var hp_after: int = int(_game.hp)
	for frame in 30:
		_park_except([slot])
		h.place(slot, _ground())
		_game.simulate(STEP, Vector3.ZERO)
	_check(int(_game.hp) == hp_after, "0.6s global contact cooldown blocks an immediate second hit")


func _test_contact_misses_moving_away() -> void:
	if not _setup(Rules.SPEC_BLADE, 2, {}):
		_check(false, "contact moving away setup")
		return
	var h: Variant = _horde()
	var slot: int = _grunt_slot()
	_check(slot >= 0, "contact moving away finds a real grunt")
	if slot < 0:
		return
	_set_health(slot, 100000)
	_park_except([slot])
	h.place(slot, ORIGIN + RIGHT * 0.5)
	_game.simulate(STEP, Vector3.ZERO)
	var winding: bool = float(h.contact_progress(slot)) > 0.0
	for frame in 24:
		_game.simulate(STEP, -RIGHT)
	_check(winding, "moving-away contact test starts a windup")
	_check(int(_game.hp) == T.HP and float(h.contact_progress(slot)) <= 0.001,
		"contact windup cancels when the hero moves away (HP %d, progress %.2f)"
		% [int(_game.hp), float(h.contact_progress(slot))])


func _test_contact_stun_interrupts() -> void:
	if not _setup(Rules.SPEC_BLADE, 2, {}):
		_check(false, "contact stun setup")
		return
	var h: Variant = _horde()
	var slot: int = _grunt_slot()
	_check(slot >= 0, "contact stun finds a real grunt")
	if slot < 0:
		return
	_set_health(slot, 100000)
	for frame in 6:
		_park_except([slot])
		h.place(slot, _ground())
		_game.simulate(STEP, Vector3.ZERO)
	var winding: bool = float(h.contact_progress(slot)) > 0.2 and int(_game.hp) == T.HP
	h.hit(slot, RIGHT, 1, 0.0)
	var reset_ok: bool = is_zero_approx(float(h.contact_progress(slot)))
	for frame in 10:
		_park_except([slot])
		h.place(slot, _ground())
		_game.simulate(STEP, Vector3.ZERO)
	_check(winding and reset_ok and int(_game.hp) == T.HP and float(h.contact_progress(slot)) <= 0.001,
		"stun interrupts contact windup and prevents the strike (HP %d, progress %.2f)"
		% [int(_game.hp), float(h.contact_progress(slot))])


func _test_rush_post_guard() -> void:
	if not _setup(Rules.SPEC_RUSH, 2, {}):
		_check(false, "rush dash post-guard setup")
		return
	var h: Variant = _horde()
	var elite: int = _elite_slot()
	_check(elite >= 0, "rush post-guard finds a real captain")
	if elite < 0:
		return
	_game.aim = RIGHT
	_game.evade(RIGHT)
	for tick in 15:
		_game.simulate(STEP, Vector3.ZERO)
	_check(is_zero_approx(float(_game.dash)), "rush dash ends")
	_arm_slam(elite, _ground())
	_game.simulate(STEP, Vector3.ZERO)
	_check(bool(h.slam_hit_at(elite)) and int(_game.hp) == T.HP,
		"rush 0.5s post-dash guard blocks captain slam (HP %d)" % int(_game.hp))
	for tick in 34:
		_game.simulate(STEP, Vector3.ZERO)
	_arm_slam(elite, _ground())
	_game.simulate(STEP, Vector3.ZERO)
	_check(bool(h.slam_hit_at(elite)) and int(_game.hp) == T.HP - Horde.SLAM_DAMAGE,
		"rush post-dash guard expires after about 0.5s (HP %d)" % int(_game.hp))

	if not _setup(Rules.SPEC_RUSH, 2, {}):
		_check(false, "rush slam post-guard setup")
		return
	h = _horde()
	elite = _elite_slot()
	_check(elite >= 0, "rush slam post-guard finds a real captain")
	if elite < 0:
		return
	_game.jump()
	for tick in 5:
		_game.simulate(STEP, Vector3.ZERO)
	_game.attack(true)
	var landed: bool = false
	var hp_on_landing: int = int(_game.hp)
	for tick in 90:
		_game.simulate(STEP, Vector3.ZERO)
		if not bool(_game.jumping):
			landed = true
			break
	var battle: Variant = _game.lab.battle
	_check(landed and float(battle.slam_cd) > 0.0 and int(_game.hp) == hp_on_landing,
		"rush slam lands without hitting anything and keeps real HP %d" % int(_game.hp))
	_arm_slam(elite, _ground())
	_game.simulate(STEP, Vector3.ZERO)
	_check(bool(h.slam_hit_at(elite)) and int(_game.hp) == T.HP,
		"rush 0.5s post-slam guard blocks captain slam (HP %d)" % int(_game.hp))
	for tick in 34:
		_game.simulate(STEP, Vector3.ZERO)
	_arm_slam(elite, _ground())
	_game.simulate(STEP, Vector3.ZERO)
	_check(bool(h.slam_hit_at(elite)) and int(_game.hp) == T.HP - Horde.SLAM_DAMAGE,
		"rush post-slam guard expires after about 0.5s (HP %d)" % int(_game.hp))


func _test_edge_blocked_guard() -> void:
	if not _setup(Rules.SPEC_BLADE, 2, {}):
		_check(false, "edge guard setup")
		return
	var h: Variant = _horde()
	var elite: int = _elite_slot()
	_check(elite >= 0, "edge guard finds a real captain")
	if elite < 0:
		return
	var edge_pos: Vector3 = Vector3(T.ARENA - 0.76, 0.0, 0.0)
	_game.ground = edge_pos
	_game.aim = RIGHT
	_game.evade(RIGHT)
	_check(float(_game.dash) > 0.0, "edge dash starts")
	_arm_slam(elite, edge_pos)
	_game.simulate(STEP, Vector3.ZERO)
	_check(is_zero_approx(float(_game.dash)) and bool(h.slam_hit_at(elite)) and int(_game.hp) == T.HP,
		"dash blocked at arena edge ends on tick 1 and keeps only that tick guarded (HP %d)" % int(_game.hp))
	_arm_slam(elite, _ground())
	_game.simulate(STEP, Vector3.ZERO)
	_check(bool(h.slam_hit_at(elite)) and int(_game.hp) == T.HP - Horde.SLAM_DAMAGE,
		"no extra protected ticks after edge-blocked dash ends (HP %d)" % int(_game.hp))


func _test_shadow_idle_level10() -> void:
	if not _setup(Rules.SPEC_SHADOW, 10, {}):
		_check(false, "shadow level 10 setup")
		return
	var h: Variant = _horde()
	for n in 4:
		_game.ground = ORIGIN
		_game.aim = RIGHT
		_game.dash = 0.0
		_game.dash_age = 0.0
		_game.dash_cd = 0.0
		_game.hit_pause = 0.0
		_game.height = 0.0
		_game._move_velocity = Vector3.ZERO
		_game._dash_carry = Vector3.ZERO
		_game.evade(RIGHT)
		var frames: int = 0
		while float(_game.dash) > 0.0 and frames < 60:
			_park_all()
			_game.simulate(STEP, Vector3.ZERO)
			frames += 1
		_check(is_zero_approx(float(_game.dash)), "shadow level 10 dash %d ends" % (n + 1))
	var spawned: Dictionary = _shadow_stats()
	_check(int(spawned["count"]) == 4 and int(spawned["active"]) == 4,
		"level 10 spawns four reusable shadow clones")
	_check(int(spawned["attacks"]) == 0 and int(spawned["combo"]) == 0,
		"level 10 clones start idle")
	for frame in 120:
		_park_all()
		_game.simulate(STEP, Vector3.ZERO)
	var idle: Dictionary = _shadow_stats()
	_check(int(idle["active"]) == 4 and int(idle["attacks"]) == 0 and int(idle["combo"]) == 0,
		"level 10 clones do not attack or advance combo for 2s while enemies stay far")
	var slot: int = _grunt_slot()
	_check(slot >= 0, "shadow idle test finds a real target")
	if slot < 0:
		return
	_set_health(slot, 100000)
	var entry: Vector3 = ORIGIN + RIGHT * 1.5
	var before_health: int = _health(slot)
	for frame in 90:
		_park_except([slot])
		h.place(slot, entry)
		_game.simulate(STEP, Vector3.ZERO)
		if _all_active_attacks(2):
			break
	var after: Dictionary = _shadow_stats()
	var after_health: int = _health(slot)
	_check(int(after["active"]) == 4 and int(after["max_attacks"]) >= 2
		and int(after["combo"]) > 0 and after_health < before_health,
		"level 10 clones attack and advance combo once an enemy enters (health %d -> %d)"
		% [before_health, after_health])
