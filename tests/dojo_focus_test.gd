extends SceneTree

const Game := preload("res://main.tscn")
const STEP := 1.0 / 60.0
const HERO := Vector3.ZERO
const AIM := Vector3(0.0, 0.0, -1.0)
const AIM_BACK := Vector3(0.0, 0.0, 1.0)
const PARK := Vector3(0.0, 0.0, 20.0)
const COMBO_DAMAGE: Array[int] = [28, 32, 45]
const FOCUS_MULT: Array[float] = [1.0, 1.2, 1.4, 1.6, 1.8, 2.0, 2.0]
const OTHER_SPECS: Array[int] = [0, 2, 3]
const FORM_GRUNT := 0
const FORM_ARMORED := 1
const FORM_ELITE := 3
const SPEC_DUELIST := 1
const SKILL_BLEED := 2
const SKILL_ECHO := 6

var _game: Variant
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
	hud.set_process(false)
	await process_frame
	_check("--dojo" in args and _game.lab != null and _game.builds == null and _game.showcase != null,
		"real main.tscn creates standalone --dojo mode")
	if _game.lab == null:
		_game.free()
		quit(1)
		return
	_test_stage_and_focus()
	_test_grunt_only()
	_test_switch_and_timeout()
	_test_respawn_clears_state()
	_test_other_specs()
	print("Dojo focus tests: %d failure(s)" % _failures)
	_game.free()
	quit(0 if _failures == 0 else 1)


func _test_stage_and_focus() -> void:
	_setup(SPEC_DUELIST, [])
	var h: Variant = _game.horde
	var elites: Array[int] = _elite_slots()
	var captains_ok: bool = int(h.positions.size()) == 36 and elites.size() == 2
	for slot in elites:
		captains_ok = captains_ok and bool(h.is_elite(slot)) \
			and int(h.max_health_at(slot)) == 1200 and int(h.health[slot]) == 1200
	_check(captains_ok, "stage 1 has 36 foes and two 1200 HP captains")
	var main: int = elites[0]
	var off: int = elites[1]
	var armored: int = _first_variant(FORM_ARMORED, [main, off])
	var grunt: int = _first_variant(FORM_GRUNT, [main, off, armored])
	_park_except([main, off, armored, grunt])
	h.place(main, Vector3(0.0, 0.0, -2.0))
	h.place(off, Vector3(1.5, 0.0, -1.7))
	h.place(armored, Vector3(-0.45, 0.0, -1.75))
	h.place(grunt, Vector3(0.5, 0.0, -1.75))
	var battle: Variant = _game.lab.battle
	var state_ok: bool = true
	for i in 7:
		_heal(off)
		_heal(armored)
		_heal(grunt)
		var before_main: int = int(h.health[main])
		var before_off: int = int(h.health[off])
		var before_armored: int = int(h.health[armored])
		var before_grunt: int = int(h.health[grunt])
		var accepted: bool = _strike(AIM)
		var base: int = COMBO_DAMAGE[i % 3]
		var mult: float = FOCUS_MULT[i]
		var expected_main: int = roundi(float(base) * mult)
		var main_damage: int = before_main - int(h.health[main])
		var off_damage: int = before_off - int(h.health[off])
		var armored_damage: int = before_armored - int(h.health[armored])
		var grunt_damage: int = before_grunt - int(h.health[grunt])
		var hit_ok: bool = accepted and main_damage == expected_main \
			and off_damage == base and armored_damage == base and grunt_damage == base
		_check(hit_ok, "duelist hit %d: focus %d (x%.1f), others %d" % [i + 1, expected_main, mult, base])
		state_ok = state_ok and int(battle.focus) == main and int(battle.stacks) == mini(i, 5)
		if i == 0:
			_check_badge(main, 1.0, "focus badge is x1.0 on the main captain, never ordinary foes")
		if i == 1:
			_check_badge(main, 1.2, "focus badge is x1.2 after the second hit")
		if i == 5:
			_check_badge(main, 2.0, "focus badge is x2.0 at five stacks")
		if i == 6:
			_check_badge(main, 2.0, "focus badge stays x2.0 at the cap")
		if i < 6:
			_advance(0.35)
	_check(state_ok, "focus stays on main captain and caps at five stacks")


func _test_grunt_only() -> void:
	_setup(SPEC_DUELIST, [])
	var h: Variant = _game.horde
	var elites: Array[int] = _elite_slots()
	var main: int = elites[0]
	var grunt: int = _first_variant(FORM_GRUNT, elites)
	_park_except([main, grunt])
	h.place(main, Vector3(0.0, 0.0, -2.0))
	h.place(grunt, Vector3(0.0, 0.0, 2.0))
	var battle: Variant = _game.lab.battle
	var before_grunt: int = int(h.health[grunt])
	var first_ok: bool = _strike(AIM_BACK) \
		and before_grunt - int(h.health[grunt]) == COMBO_DAMAGE[0]
	_check(first_ok and int(battle.focus) == -1 and int(battle.stacks) == 0,
		"grunt-only hit marks no ordinary focus and deals normal damage")
	_check_badge(-1, 1.0, "no focus badge appears for an ordinary target")
	_advance(0.35)
	var before_main: int = int(h.health[main])
	var focus_ok: bool = _strike(AIM) and before_main - int(h.health[main]) == COMBO_DAMAGE[1]
	_check(focus_ok and int(battle.focus) == main and int(battle.stacks) == 0,
		"first hit on captain starts at x1.0")
	_advance(0.35)
	var before: int = int(h.health[grunt])
	var grunt_ok: bool = _strike(AIM_BACK) and before - int(h.health[grunt]) == COMBO_DAMAGE[2]
	_check(grunt_ok and int(battle.focus) == main and int(battle.stacks) == 0,
		"grunt-only hit keeps existing focus and deals normal damage")
	_check_badge(main, 1.0, "grunt-only hit keeps x1.0 badge on the main captain and none on the ordinary target")
	_advance(0.35)
	_advance(4.2)
	_check(int(battle.focus) == main and int(battle.stacks) == 0,
		"grunt-only hits keep focus just before five seconds")
	_advance(0.2)
	_check(int(battle.focus) == -1 and int(battle.stacks) == 0,
		"grunt-only hits do not refresh the existing focus timeout")


func _test_switch_and_timeout() -> void:
	_setup(SPEC_DUELIST, [])
	var h: Variant = _game.horde
	var elites: Array[int] = _elite_slots()
	var a: int = elites[0]
	var b: int = elites[1]
	_park_except([a, b])
	h.place(a, Vector3(-1.2, 0.0, -1.6))
	h.place(b, Vector3(1.2, 0.0, -1.6))
	var dir_a: Vector3 = Vector3(-0.6, 0.0, -0.8)
	var dir_b: Vector3 = Vector3(0.6, 0.0, -0.8)
	var battle: Variant = _game.lab.battle
	_strike(dir_a)
	_advance(0.35)
	var before_a: int = int(h.health[a])
	var second_ok: bool = _strike(dir_a) \
		and before_a - int(h.health[a]) == roundi(float(COMBO_DAMAGE[1]) * 1.2)
	_check(second_ok and int(battle.focus) == a and int(battle.stacks) == 1,
		"second hit on same captain builds x1.2 focus")
	_check_badge(a, 1.2, "second hit shows x1.2 badge on the current captain")
	_advance(0.35)
	var before_b: int = int(h.health[b])
	var before_a2: int = int(h.health[a])
	var switch_ok: bool = _strike(dir_b) and before_b - int(h.health[b]) == COMBO_DAMAGE[2] \
		and int(h.health[a]) == before_a2
	_check(switch_ok and int(battle.focus) == b and int(battle.stacks) == 0,
		"switching captains clears bonus and lands x1.0")
	_check_badge(b, 1.0, "focus badge moves to the new captain only")
	_advance(0.35)
	_advance(4.55)
	_check(int(battle.focus) == b and int(battle.stacks) == 0,
		"focus persists just before five seconds")
	_advance(0.2)
	_check(int(battle.focus) == -1 and int(battle.stacks) == 0,
		"focus expires after five seconds")
	var before_b2: int = int(h.health[b])
	var reset_ok: bool = _strike(dir_b) and before_b2 - int(h.health[b]) == COMBO_DAMAGE[0]
	_check(reset_ok and int(battle.focus) == b and int(battle.stacks) == 0,
		"post-timeout hit on same captain starts again at x1.0")
	_check_badge(b, 1.0, "post-timeout badge restarts at x1.0")


func _test_respawn_clears_state() -> void:
	_setup(SPEC_DUELIST, [SKILL_BLEED, SKILL_ECHO])
	var h: Variant = _game.horde
	h.respawn_time = 0.5
	h.respawn_jitter = 0.0
	var elites: Array[int] = _elite_slots()
	var slot: int = elites[0]
	_park_except([slot])
	h.place(slot, Vector3(0.0, 0.0, -2.0))
	h.health[slot] = 170
	var battle: Variant = _game.lab.battle
	_strike(AIM)
	_advance(0.35)
	_strike(AIM)
	_advance(0.35)
	_strike(AIM)
	var after_third: int = int(h.health[slot])
	_advance(0.35)
	var bleed_ticked: bool = int(h.health[slot]) < after_third
	_check(bleed_ticked and int(battle.focus) == slot and int(battle.stacks) == 2,
		"bleed and focus are active before the kill")
	var old_life: int = int(h.life_ids[slot])
	var killed: bool = _strike(AIM)
	_check(killed and int(h.alive[slot]) == 0 and int(battle.focus) == -1 and int(battle.stacks) == 0,
		"killing the focused captain clears its focus")
	h.rest(0.6)
	var respawned: bool = int(h.alive[slot]) == 1 and int(h.health[slot]) == 1200 \
		and int(h.life_ids[slot]) != old_life
	_check(respawned, "same slot actually respawns as a fresh 1200 HP captain")
	_advance(1.5)
	_check(int(h.health[slot]) == 1200 and int(battle.focus) == -1 and int(battle.stacks) == 0,
		"respawned captain inherits no bleed, echo or focus")
	h.place(slot, Vector3(0.0, 0.0, -2.0))
	var before: int = int(h.health[slot])
	var fresh_ok: bool = _strike(AIM) and before - int(h.health[slot]) == COMBO_DAMAGE[0]
	_check(fresh_ok and int(battle.focus) == slot and int(battle.stacks) == 0,
		"respawned captain takes a fresh x1.0 focus hit")
	_check_badge(slot, 1.0, "respawned captain shows a fresh x1.0 focus badge")


func _test_other_specs() -> void:
	for spec_id in OTHER_SPECS:
		_setup(spec_id, [])
		var h: Variant = _game.horde
		var elites: Array[int] = _elite_slots()
		var captain: int = elites[0]
		var armored: int = _first_variant(FORM_ARMORED, elites)
		var grunt: int = _first_variant(FORM_GRUNT, [captain, elites[1], armored])
		_park_except([captain, armored, grunt])
		h.place(captain, Vector3(0.0, 0.0, -2.0))
		h.place(armored, Vector3(-0.45, 0.0, -1.75))
		h.place(grunt, Vector3(0.5, 0.0, -1.75))
		var battle: Variant = _game.lab.battle
		var damage_ok: bool = true
		var no_focus: bool = true
		for i in 3:
			_heal(armored)
			_heal(grunt)
			var before_captain: int = int(h.health[captain])
			var before_armored: int = int(h.health[armored])
			var before_grunt: int = int(h.health[grunt])
			var accepted: bool = _strike(AIM)
			var base: int = COMBO_DAMAGE[i]
			damage_ok = damage_ok and accepted \
				and before_captain - int(h.health[captain]) == base \
				and before_armored - int(h.health[armored]) == base \
				and before_grunt - int(h.health[grunt]) == base
			no_focus = no_focus and int(battle.focus) == -1 and int(battle.stacks) == 0
			if i < 2:
				_advance(0.35)
		_check(damage_ok and no_focus, "spec %d deals normal damage without focus multipliers" % spec_id)
		_check_badge(-1, 1.0, "spec %d shows no focus badge" % spec_id)


func _setup(spec_id: int, skills: Array[int]) -> void:
	var lab: Variant = _game.lab
	var showcase: Variant = _game.showcase
	var ranks: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	for skill in skills:
		ranks[skill] = 1
	lab.ranks = ranks
	lab.spec = spec_id
	lab.level = 2
	lab.menu = ""
	var empty_offers: Array[int] = []
	lab.offers = empty_offers
	lab.invincible = true
	showcase.stage = 1
	_game.reset()
	_game.suspended = false
	_game.ground = HERO
	_game.height = 0.0
	_game.dash = 0.0
	_game.hit_pause = 0.0
	_game.aim = AIM
	var combat: Variant = _game.combat
	combat.combo = 0
	var rig: Variant = _game.rig
	rig.follow(HERO, 0.0)


func _elite_slots() -> Array[int]:
	var result: Array[int] = []
	var h: Variant = _game.horde
	for i in int(h.variant.size()):
		if int(h.variant[i]) == FORM_ELITE:
			result.append(i)
	return result


func _first_variant(form: int, skip: Array[int]) -> int:
	var h: Variant = _game.horde
	for i in int(h.variant.size()):
		if int(h.variant[i]) == form and not (i in skip):
			return i
	return -1


func _park_except(keep: Array[int]) -> void:
	var h: Variant = _game.horde
	for i in int(h.positions.size()):
		if not (i in keep):
			h.place(i, PARK)


func _heal(slot: int) -> void:
	var h: Variant = _game.horde
	h.health[slot] = int(h.max_health_at(slot))


func _strike(direction: Vector3) -> bool:
	var combat: Variant = _game.combat
	var ground: Vector3 = _game.ground
	var accepted: bool = bool(combat.strike(ground, direction, false))
	return accepted


func _advance(seconds: float) -> void:
	var remaining: float = seconds
	while remaining > 0.000001:
		var dt: float = minf(STEP, remaining)
		var combat: Variant = _game.combat
		var lab: Variant = _game.lab
		var ground: Vector3 = _game.ground
		combat.step(dt, ground)
		lab.step(_game, dt)
		remaining -= dt


func _check_badge(expected_slot: int, expected_mult: float, label: String) -> void:
	var ground: Vector3 = _game.ground
	var rig: Variant = _game.rig
	rig.follow(ground, 0.0)
	var bars: Variant = _game.hud.health_bars
	bars.step(STEP, _game)
	var selected: Array[Dictionary] = bars.selected
	var badges: Array[int] = []
	var mult_ok: bool = false
	for k in selected.size():
		var item: Dictionary = selected[k]
		if not bool(item.get("focus_badge", false)):
			continue
		var slot: int = int(item.get("index", -1))
		badges.append(slot)
		var item_mult: float = float(item.get("multiplier", 0.0))
		if slot == expected_slot and absf(item_mult - expected_mult) < 0.001:
			mult_ok = true
	var ok: bool = false
	if expected_slot < 0:
		ok = badges.is_empty()
	else:
		ok = badges.size() == 1 and badges[0] == expected_slot and mult_ok
	_check(ok, label)


func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		_failures += 1
