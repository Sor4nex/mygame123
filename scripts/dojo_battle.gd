extends RefCounted

## Stateful combat brain for the standalone dojo. It owns every temporary
## combat state, timer and cosmetic event, and never keeps a reference to the
## game or to combat.gd; everything needed is passed in by the hooks.

const T := preload("res://scripts/tuning.gd")
const Land := preload("res://scripts/terrain.gd")
const Rules := preload("res://scripts/dojo_rules.gd")

const UP := Vector3.UP
const MAX_EFFECTS := 256
const SIDE_ANGLE_RAD := 0.5585053606 # 32 degrees
const DASH_HIT_RADIUS := 0.45
const DASH_PUSH := 1.2
const SHADOW_SWING_TIME := 0.32
const DELAYED_ARC_DEG := 90.0
const PULL_DURATION := 0.30
const PULL_SPEED := 10.0
const PULL_MIN_DIST := 0.55
const NARROW_AIM_DOT := 0.8829475929 # cos(28 degrees)
const GRAVITY_IMPACT_MAX := 2.0

# Public read-only state for the UI layer.
var focus: int = -1
var stacks: int = 0
var impulse: bool = false
var shadow_time: float = 0.0
var shadow_pos: Vector3 = Vector3.ZERO
var shadow_dir: Vector3 = Vector3.FORWARD
var shadow_swing: float = -1.0
var shadow_combo: int = 0
var effects: Array[Dictionary] = []

var _time: float = 0.0
var _focus_hit_time: float = -1.0
var _focus_life: int = 0

var _bleed: Dictionary = {}
var _waves: Array[Dictionary] = []
var _fires: Array[Dictionary] = []
var _pulls: Array[Dictionary] = []
var _delayed: Array[Dictionary] = []
var _echoes: Array[Dictionary] = []
var _halve_dash: bool = false

var _rush_active: bool = false
var _rush_prev: Vector3 = Vector3.ZERO
var _rush_hits: Dictionary = {}
var _rush_hit_any: bool = false

var _fire_track_active: bool = false
var _fire_track_start: Vector3 = Vector3.ZERO
var _fire_track_prev: Vector3 = Vector3.ZERO
var _fire_track_segments: Array[Dictionary] = []

var _shadow_pending: Array[Dictionary] = []
var _shadow_attacks: int = 0
var _shadow_swing_start: float = 0.0
var _shadow_until: float = 0.0


# Full combat wipe on reset / stage configure. Public UI mirrors go home too.
func reset() -> void:
	focus = -1
	stacks = 0
	impulse = false
	shadow_time = 0.0
	shadow_pos = Vector3.ZERO
	shadow_dir = Vector3.FORWARD
	shadow_swing = -1.0
	shadow_combo = 0
	effects.clear()
	_time = 0.0
	_focus_hit_time = -1.0
	_focus_life = 0
	_bleed.clear()
	_waves.clear()
	_fires.clear()
	_pulls.clear()
	_delayed.clear()
	_echoes.clear()
	_halve_dash = false
	_rush_active = false
	_rush_prev = Vector3.ZERO
	_rush_hits.clear()
	_rush_hit_any = false
	_fire_track_active = false
	_fire_track_start = Vector3.ZERO
	_fire_track_prev = Vector3.ZERO
	_fire_track_segments.clear()
	_shadow_pending.clear()
	_shadow_attacks = 0
	_shadow_swing_start = 0.0
	_shadow_until = 0.0


# Gravity slams keep the initial impact tight so surrounding victims are pulled.
func slam_radius(lab, radius: float) -> float:
	if lab == null:
		return radius
	var ranks: PackedInt32Array = lab.ranks
	if int(ranks[Rules.SK_GRAVITY]) > 0:
		return minf(GRAVITY_IMPACT_MAX, radius)
	return radius


# Called by combat.gd when a normal/power sword strike resolves in dojo mode.
# Primary target is selected before any damage, then blade_cut is emitted even
# on a miss so shadow copies and wave launches keep working.
func strike(combat, lab, at: Vector3, direction: Vector3, power: bool) -> void:
	if combat == null or lab == null:
		return
	var crowd = combat.crowd
	if crowd == null:
		return
	if focus >= 0 and (not _focus_valid(crowd) or _time - _focus_hit_time > Rules.DUELIST_FOCUS_TIMEOUT):
		_reset_focus()
	var spec: int = int(lab.spec)
	var level: int = int(lab.level)
	var ranks: PackedInt32Array = lab.ranks
	var profile = combat.profile
	var raw_combo = combat.get("combo")
	var combo_in: int = int(raw_combo) if raw_combo != null else 0
	var combo: int = 2 if power else clampi(combo_in, 0, 2)
	var third: bool = not power and combo == 2
	var facing: Vector3 = _flat_dir(direction, Vector3.FORWARD)
	var reach: float = float(combat.blade_radius())
	var arc_deg: float = float(combat.blade_arc()) if combat.has_method("blade_arc") else T.SWING_ARC
	var wide_rank: int = int(ranks[Rules.SK_WIDE])
	var base: float = float(profile.damage[0])
	var raw_melee: float = float(profile.power_damage) if power else float(profile.damage[combo])
	var push_melee: float = float(profile.power_push) if power else float(profile.push[combo])

	# Gather the cone and pick the precise pre-hit primary.
	var count: int = int(crowd.positions.size())
	var edge: float = cos(deg_to_rad(arc_deg * 0.5))
	var cand_slots: Array[int] = []
	var cand_align: Array[float] = []
	var cand_dir: Array[Vector3] = []
	for i in count:
		if int(crowd.alive[i]) == 0:
			continue
		var pos_i: Vector3 = crowd.positions[i]
		var offset: Vector3 = pos_i - at
		offset.y = 0.0
		var dist: float = offset.length()
		var body: float = 0.38 if int(crowd.heavy[i]) != 0 else 0.33
		if dist > reach + body:
			continue
		var alignment: float = 1.0
		var dir_i: Vector3 = facing
		if dist > 0.0001:
			dir_i = offset / dist
			alignment = facing.dot(dir_i)
			if alignment < edge - 0.0001:
				continue
		if not combat._clear_path(at, pos_i):
			continue
		cand_slots.append(i)
		cand_align.append(alignment)
		cand_dir.append(dir_i)

	var primary: int = -1
	var best_align: float = -2.0
	if spec == Rules.SPEC_DUELIST:
		# Keep the current elite focus while it stays under the narrow aim cone.
		for k in cand_slots.size():
			var slot_k: int = cand_slots[k]
			if slot_k == focus and _is_elite(crowd, slot_k) and cand_align[k] >= NARROW_AIM_DOT:
				primary = slot_k
				break
		if primary < 0:
			for k in cand_slots.size():
				var slot_k: int = cand_slots[k]
				if not _is_elite(crowd, slot_k):
					continue
				if cand_align[k] > best_align + 0.00001:
					best_align = cand_align[k]
					primary = slot_k
		if primary >= 0 and primary != focus:
			_reset_focus()
			focus = primary
			_focus_life = _life_at(crowd, primary)
			stacks = 0
			_focus_hit_time = -1.0
	else:
		for k in cand_slots.size():
			if cand_align[k] > best_align + 0.00001:
				best_align = cand_align[k]
				primary = cand_slots[k]

	# Pre-hit hooks: FX primary marker, shadow copy, then damage.
	var raw_serial = combat.get("serial")
	var serial: int = int(raw_serial) if raw_serial != null else 0
	if combat.has_signal("blade_cut"):
		combat.blade_cut.emit(serial, primary)
	if spec == Rules.SPEC_SHADOW and shadow_time > 0.0:
		_schedule_shadow(profile, at, facing, reach, combo, power, Vector3(lab.aim_point))

	var rank_split: int = int(ranks[Rules.SK_SPLIT])
	var rank_bleed: int = int(ranks[Rules.SK_BLEED])
	var rank_exec: int = int(ranks[Rules.SK_EXECUTE])
	var rank_echo: int = int(ranks[Rules.SK_ECHO])
	var hit_positions: Array[Vector3] = []
	for k in cand_slots.size():
		hit_positions.append(crowd.positions[cand_slots[k]])

	var sword_hits: Dictionary = {}
	for k in cand_slots.size():
		var slot: int = cand_slots[k]
		if int(crowd.alive[slot]) == 0:
			continue
		var hit_dir: Vector3 = cand_dir[k]
		var hit_pos: Vector3 = hit_positions[k]
		var raw: float = raw_melee
		var is_main: bool = spec == Rules.SPEC_DUELIST and slot == primary
		if is_main:
			if _focus_hit_time < 0.0:
				stacks = 0
			else:
				stacks = mini(Rules.DUELIST_FOCUS_CAP, stacks + 1)
			raw *= 1.0 + Rules.DUELIST_FOCUS_STEP * float(stacks)
		var slot_life: int = _life_at(crowd, slot)
		sword_hits[slot] = slot_life
		var killed: bool = _apply_hit(combat, slot, hit_dir, raw, push_melee, serial)
		if is_main:
			_focus_hit_time = _time
			if killed:
				_reset_focus()
			else:
				focus = slot
				_focus_life = _life_at(crowd, slot)
		if killed:
			if rank_split > 0:
				_split(combat, lab, hit_pos, hit_dir)
			continue
		if rank_bleed > 0:
			_apply_bleed(crowd, slot, rank_bleed)
		if third and rank_exec > 0:
			var exec_stacks: int = stacks if is_main else 0
			if _is_elite(crowd, slot):
				var extra: float = base * Rules.execute_elite_pct(rank_exec, exec_stacks)
				_emit("execute", hit_pos, hit_dir, 0.6, 0.3)
				var e_killed: bool = _apply_hit(combat, slot, hit_dir, extra, 0.4)
				if e_killed and rank_split > 0:
					_split(combat, lab, hit_pos, hit_dir)
			else:
				var threshold: float = Rules.execute_threshold(rank_exec, exec_stacks)
				var max_hp: float = _max_hp(crowd, slot)
				var hp_now: int = int(crowd.health[slot])
				if max_hp > 0.0 and float(hp_now) / max_hp <= threshold + 0.00001:
					_emit("execute", hit_pos, hit_dir, 0.6, 0.3)
					var raw_scale = combat.get("damage_scale")
					var scale: float = maxf(0.001, float(raw_scale) if raw_scale != null else 1.0)
					var kill_raw: float = ceilf(float(hp_now) / scale)
					var x_killed: bool = _apply_hit(combat, slot, hit_dir, kill_raw, 0.0)
					if x_killed and rank_split > 0:
						_split(combat, lab, hit_pos, hit_dir)
		if third and rank_echo > 0 and int(crowd.alive[slot]) != 0:
			_echoes.append({
				"due": _time + Rules.ECHO_DELAY,
				"slot": slot,
				"life": _life_at(crowd, slot),
				"dir": hit_dir,
				"raw": raw * Rules.echo_pct(rank_echo),
			})

	if spec == Rules.SPEC_BLADE and third:
		_launch_wave(combat, lab, at, facing, reach, base, level, wide_rank, sword_hits)


# Called by combat.gd for whirlwind and air slam.
func circle(combat, lab, at: Vector3, slam: bool, radius: float, serial: int) -> void:
	if combat == null or lab == null:
		return
	var crowd = combat.crowd
	if crowd == null:
		return
	if not slam:
		combat._area(at, radius, serial, -1, T.RING_DAMAGE, T.RING_PUSH, false)
		return
	var spec: int = int(lab.spec)
	var ranks: PackedInt32Array = lab.ranks
	var used_impulse: bool = impulse
	if used_impulse:
		impulse = false
	var mult: float = Rules.IMPULSE_SLAM_MULT if used_impulse else 1.0
	var dmg: int = roundi(float(T.SLAM_DAMAGE) * mult)
	var impact_radius: float = slam_radius(lab, radius)
	var rank_g: int = int(ranks[Rules.SK_GRAVITY])
	var used_gravity: bool = rank_g > 0
	var hit_count: int = 0
	for i in crowd.positions.size():
		if int(crowd.alive[i]) == 0:
			continue
		var body: float = 0.38 if int(crowd.heavy[i]) != 0 else 0.33
		var reach_i: float = impact_radius + body
		if at.distance_squared_to(crowd.positions[i]) <= reach_i * reach_i:
			hit_count += 1
	var slam_push: float = 0.0 if used_gravity else T.SLAM_PUSH
	combat._area(at, impact_radius, serial, -1, dmg, slam_push, true)
	if spec == Rules.SPEC_RUSH and hit_count > 0:
		_halve_dash = true
	if used_gravity:
		var pull_r: float = Rules.gravity_radius(rank_g)
		var speed: float = PULL_SPEED
		if used_impulse:
			speed *= Rules.GRAVITY_IMPULSE_MULT
		_pulls.append({"center": at, "radius": pull_r, "time": PULL_DURATION, "speed": speed})
		_emit("gravity", at, Vector3.ZERO, pull_r, PULL_DURATION)


# Called once on dash start. Sets up rush sweep, fire trail, delayed cut and shadow.
func on_dash(g, lab) -> void:
	if g == null or lab == null:
		return
	var spec: int = int(lab.spec)
	var ranks: PackedInt32Array = lab.ranks
	var combat = g.get("combat")
	var origin: Vector3 = _hero_pos(g)
	var dd: Vector3 = Vector3.ZERO
	var raw_dir = g.get("dash_dir")
	if raw_dir is Vector3:
		dd = raw_dir
	if dd.length_squared() < 0.0001 and combat != null:
		var raw_facing = combat.get("facing")
		if raw_facing is Vector3:
			dd = raw_facing
	dd = _flat_dir(dd, Vector3.FORWARD)
	var base: float = 0.0
	if combat != null:
		base = float(combat.profile.damage[0])

	_rush_active = false
	_rush_hits.clear()
	_rush_hit_any = false
	if spec == Rules.SPEC_RUSH:
		_rush_active = true
		_rush_prev = origin

	_fire_track_active = false
	_fire_track_segments.clear()
	if int(ranks[Rules.SK_FIRE]) > 0:
		_fire_track_active = true
		_fire_track_start = origin
		_fire_track_prev = origin

	if int(ranks[Rules.SK_DELAYED]) > 0:
		_delayed.append({
			"due": _time + Rules.DELAYED_DELAY,
			"origin": origin,
			"dir": dd,
			"radius": Rules.DELAYED_RADIUS,
			"arc": DELAYED_ARC_DEG,
			"raw": base * Rules.delayed_pct(int(ranks[Rules.SK_DELAYED])),
		})

	if spec == Rules.SPEC_SHADOW:
		shadow_time = Rules.SHADOW_LIFE
		_shadow_until = _time + Rules.SHADOW_LIFE
		shadow_pos = origin
		shadow_dir = dd
		shadow_combo = 0
		_shadow_pending.clear()
		_shadow_attacks = 0
		_shadow_swing_start = _time
		shadow_swing = -1.0


# One simulation tick. Advances all timers, hazards, pending echoes/delayed
# cuts and shadow copies, and expires cosmetic events.
func step(g, lab, dt: float) -> void:
	var delta: float = maxf(0.0, dt)
	_time += delta
	for j in range(effects.size() - 1, -1, -1):
		var ev: Dictionary = effects[j]
		var ev_age: float = float(ev["age"]) + delta
		ev["age"] = ev_age
		if ev_age >= float(ev["life"]):
			effects.remove_at(j)
	if g == null or lab == null:
		return
	var crowd = g.get("horde")
	if crowd == null:
		return
	var combat = g.get("combat")
	if combat == null:
		return
	if focus >= 0 and (not _focus_valid(crowd) or _time - _focus_hit_time > Rules.DUELIST_FOCUS_TIMEOUT):
		_reset_focus()
	if _halve_dash:
		_halve_dash = false
		var raw_cd = g.get("dash_cd")
		if raw_cd != null:
			g.dash_cd = float(raw_cd) * 0.5

	var base: float = float(combat.profile.damage[0])
	var hero: Vector3 = _hero_pos(g)
	var raw_dash = g.get("dash")
	var dashing: bool = raw_dash != null and float(raw_dash) > 0.0

	if _rush_active:
		_rush_sweep(combat, lab, _rush_prev, hero, base)
		_rush_prev = hero
		if not dashing:
			_rush_active = false

	if _fire_track_active:
		var moved: float = _flat_dist(_fire_track_prev, hero)
		if moved > 0.01:
			_append_fire_segment(_fire_track_prev, hero)
			_fire_track_prev = hero
		if not dashing:
			_fire_track_active = false
			_finish_fire(combat, lab, base, hero)

	_step_waves(combat, lab, crowd, delta)
	_step_bleed(combat, crowd, lab, base, delta)
	_step_fires(combat, crowd, delta)
	_step_pulls(combat, crowd, delta)
	_step_delayed(combat, crowd)
	_step_echoes(combat, crowd)
	_step_shadow(combat, crowd, lab)


# ---------------------------------------------------------------------------
# Enemy identity tracking: life_ids increments on respawn. Tracked state keeps
# its life id and validates directly on demand, so no per-step full scan.

func _life_at(crowd, slot: int) -> int:
	if crowd == null or slot < 0:
		return 0
	var raw_ids: Variant = crowd.get("life_ids")
	if raw_ids is PackedInt32Array:
		var ids: PackedInt32Array = raw_ids
		if slot < ids.size():
			return ids[slot]
	elif raw_ids is Array:
		var arr: Array = raw_ids
		if slot < arr.size():
			return int(arr[slot])
	return 0


func _focus_valid(crowd) -> bool:
	if focus < 0 or crowd == null:
		return false
	var count: int = int(crowd.alive.size())
	if focus >= count or int(crowd.alive[focus]) == 0:
		return false
	if not _is_elite(crowd, focus):
		return false
	return _life_at(crowd, focus) == _focus_life


func _reset_focus() -> void:
	focus = -1
	stacks = 0
	_focus_hit_time = -1.0
	_focus_life = 0


# ---------------------------------------------------------------------------
# Shared hit/effect helpers.

# Direct melee passes the swing serial into the current hit set; secondary
# hits keep fresh independent sets with gen -1 so blasts never spawn.
func _apply_hit(combat, slot: int, direction: Vector3, raw: float, push: float, attack_id: int = -1) -> bool:
	if raw <= 0.0:
		return false
	var crowd = combat.crowd
	if crowd == null or slot < 0 or slot >= int(crowd.alive.size()) or int(crowd.alive[slot]) == 0:
		return false
	var dir: Vector3 = _flat_dir(direction, Vector3.FORWARD)
	var damage: int = maxi(1, roundi(raw))
	if attack_id >= 0:
		combat._hit(slot, dir, attack_id, -1, damage, push, null, false)
	else:
		var hits: Dictionary = {}
		combat._hit(slot, dir, -1, -1, damage, push, hits, false)
	var killed: bool = int(crowd.alive[slot]) == 0
	if killed:
		_bleed.erase(slot)
		if focus == slot:
			_reset_focus()
	return killed


func _emit(kind: String, at: Vector3, dir: Vector3, radius: float, life: float) -> Dictionary:
	if effects.size() >= MAX_EFFECTS:
		effects.remove_at(0)
	var ev: Dictionary = {
		"kind": kind,
		"at": at,
		"dir": dir,
		"radius": radius,
		"age": 0.0,
		"life": maxf(0.01, life),
	}
	effects.append(ev)
	return ev


func _end_effect(ev: Dictionary) -> void:
	ev["life"] = 0.0
	for j in range(effects.size() - 1, -1, -1):
		if is_same(effects[j], ev):
			effects.remove_at(j)
			return


func _flat_dir(value: Vector3, fallback: Vector3) -> Vector3:
	var flat: Vector3 = Vector3(value.x, 0.0, value.z)
	if flat.length_squared() > 0.000001:
		return flat.normalized()
	var fb: Vector3 = Vector3(fallback.x, 0.0, fallback.z)
	if fb.length_squared() > 0.000001:
		return fb.normalized()
	return Vector3.FORWARD


func _flat_dist(a: Vector3, b: Vector3) -> float:
	var dx: float = b.x - a.x
	var dz: float = b.z - a.z
	return sqrt(dx * dx + dz * dz)


func _hero_pos(g) -> Vector3:
	var raw_ground = g.get("ground")
	if raw_ground is Vector3:
		var p: Vector3 = raw_ground
		return Vector3(p.x, 0.0, p.z)
	return Vector3.ZERO


func _is_elite(crowd, slot: int) -> bool:
	if crowd == null:
		return false
	if crowd.has_method("is_elite"):
		return bool(crowd.is_elite(slot))
	var raw_variant = crowd.get("variant")
	if raw_variant is PackedByteArray and slot >= 0 and slot < raw_variant.size():
		return int(raw_variant[slot]) == 3
	return false


func _max_hp(crowd, slot: int) -> float:
	if crowd == null:
		return 0.0
	if crowd.has_method("max_health_at"):
		return float(crowd.max_health_at(slot))
	if crowd.has_method("variant_max_health"):
		var raw_variant = crowd.get("variant")
		if raw_variant is PackedByteArray and slot >= 0 and slot < raw_variant.size():
			return float(crowd.variant_max_health(int(raw_variant[slot])))
	return 0.0


# ---------------------------------------------------------------------------
# Blade wave: one traveling main fan, plus two 40% side fans at level 10.
# Each victim is hit once per fan and keeps only the strongest fan's damage.

func _launch_wave(combat, lab, at: Vector3, facing: Vector3, reach: float, base: float, level: int, wide_rank: int, sword_hits: Dictionary) -> void:
	var tier: int = Rules.wave_tier(level)
	if tier < 0:
		return
	var width: float = Rules.wave_width(tier)
	if wide_rank > 0:
		width *= Rules.wide_mult(wide_rank)
	var inner: float = reach
	var outer: float = reach + Rules.WAVE_TRAVEL
	var speed: float = Rules.WAVE_TRAVEL / Rules.WAVE_TIME
	var main_pct: float = Rules.wave_pct(tier)
	var main_cap: int = Rules.wave_cap(tier)
	var fans: Array[Dictionary] = []
	var main_fx: Dictionary = _emit("wave", at + facing * inner, facing, width, Rules.WAVE_TIME)
	fans.append({
		"dir": facing,
		"width": width,
		"inner": inner,
		"outer": outer,
		"damage": base * main_pct,
		"cap": main_cap,
		"hits": {},
		"count": 0,
		"dist": inner,
		"fx": main_fx,
		"done": false,
	})
	if tier >= 3:
		for sign_v in [-1.0, 1.0]:
			var ang: float = SIDE_ANGLE_RAD * float(sign_v)
			var sdir: Vector3 = facing.rotated(Vector3.UP, ang).normalized()
			var swidth: float = width * Rules.WAVE_SIDE_WIDTH_MULT
			var side_fx: Dictionary = _emit("wave", at + sdir * inner, sdir, swidth, Rules.WAVE_TIME)
			fans.append({
				"dir": sdir,
				"width": swidth,
				"inner": inner,
				"outer": outer,
				"damage": base * Rules.WAVE_SIDE_PCT,
				"cap": -1,
				"hits": {},
				"count": 0,
				"dist": inner,
				"fx": side_fx,
				"done": false,
			})
	_waves.append({"at": at, "time": 0.0, "speed": speed, "fans": fans, "applied": {}, "sword": sword_hits})


func _end_fan_fx(fan: Dictionary) -> void:
	var raw_fx: Variant = fan.get("fx")
	if raw_fx is Dictionary:
		var fx: Dictionary = raw_fx
		_end_effect(fx)


func _step_waves(combat, lab, crowd, dt: float) -> void:
	if _waves.is_empty():
		return
	var spec: int = int(lab.spec)
	var rank_split: int = int(lab.ranks[Rules.SK_SPLIT])
	var push_wave: float = T.POWER_PUSH
	var count: int = int(crowd.positions.size())
	var life_ids: PackedInt32Array = PackedInt32Array()
	var raw_ids: Variant = crowd.get("life_ids")
	if raw_ids is PackedInt32Array:
		var ids: PackedInt32Array = raw_ids
		life_ids = ids
	elif raw_ids is Array:
		var id_array: Array = raw_ids
		life_ids.resize(id_array.size())
		for li in id_array.size():
			life_ids[li] = int(id_array[li])
	var id_count: int = life_ids.size()
	for wi in range(_waves.size() - 1, -1, -1):
		var w: Dictionary = _waves[wi]
		var elapsed: float = float(w["time"]) + dt
		w["time"] = elapsed
		var origin: Vector3 = w["at"]
		var speed: float = float(w["speed"])
		var fans: Array = w["fans"] as Array
		var applied: Dictionary = w["applied"]
		var sword_hits: Dictionary = w["sword"]
		var all_done: bool = true
		var multi_lane: bool = fans.size() > 1
		for fi in fans.size():
			var fan: Dictionary = fans[fi]
			if bool(fan.get("done", false)):
				continue
			var outer: float = float(fan["outer"])
			var prev_d: float = float(fan["dist"])
			if prev_d >= outer - 0.0001:
				fan["done"] = true
				_end_fan_fx(fan)
				continue
			var cap: int = int(fan["cap"])
			var fan_count: int = int(fan["count"])
			if cap >= 0 and fan_count >= cap:
				fan["done"] = true
				_end_fan_fx(fan)
				continue
			var new_d: float = minf(outer, float(fan["inner"]) + speed * elapsed)
			fan["dist"] = new_d
			var dir: Vector3 = fan["dir"]
			var width: float = float(fan["width"])
			var dmg: float = float(fan["damage"])
			var hits: Dictionary = fan["hits"]
			var raw_fx: Variant = fan.get("fx")
			if raw_fx is Dictionary:
				var fx: Dictionary = raw_fx
				fx["at"] = origin + dir * new_d

			# Collect victims crossing the front this tick.
			var cross: Array[Dictionary] = []
			for i in count:
				if int(crowd.alive[i]) == 0:
					continue
				var offset: Vector3 = crowd.positions[i] - origin
				offset.y = 0.0
				var along: float = offset.dot(dir)
				var body: float = 0.38 if int(crowd.heavy[i]) != 0 else 0.33
				if along + body < prev_d:
					continue
				if along - body > new_d:
					continue
				var lateral_sq: float = maxf(0.0, offset.length_squared() - along * along)
				var lat_limit: float = width + body
				if lateral_sq > lat_limit * lat_limit:
					continue
				var slot_life: int = int(life_ids[i]) if i < id_count else 0
				if hits.has(i) and int(hits[i]) == slot_life:
					continue
				if sword_hits.has(i) and int(sword_hits[i]) == slot_life:
					continue
				if applied.has(i):
					var ap: Dictionary = applied[i]
					if int(ap["life"]) == slot_life:
						continue
				if not combat._clear_path(origin, crowd.positions[i]):
					continue
				cross.append({"slot": i, "along": along, "lateral_sq": lateral_sq})
			if cap >= 0 and cross.size() > 1:
				for a in range(1, cross.size()):
					var item: Dictionary = cross[a]
					var b: int = a - 1
					while b >= 0:
						var other: Dictionary = cross[b]
						var before: bool = float(other["along"]) < float(item["along"]) - 0.00001
						var tie: bool = absf(float(other["along"]) - float(item["along"])) <= 0.00001 and float(other["lateral_sq"]) <= float(item["lateral_sq"])
						if before or tie:
							break
						cross[b + 1] = other
						b -= 1
					cross[b + 1] = item
			for item in cross:
				if cap >= 0 and fan_count >= cap:
					break
				var slot: int = int(item["slot"])
				if int(crowd.alive[slot]) == 0:
					continue
				var slot_life: int = int(life_ids[slot]) if slot < id_count else 0
				if applied.has(slot):
					var ap: Dictionary = applied[slot]
					if int(ap["life"]) == slot_life:
						continue
					applied.erase(slot)
				var hit_pos: Vector3 = crowd.positions[slot]
				var chosen_idx: int = fi
				var chosen_dmg: float = dmg
				var chosen_dir: Vector3 = dir
				if multi_lane:
					var live_off: Vector3 = hit_pos - origin
					live_off.y = 0.0
					var live_body: float = 0.38 if int(crowd.heavy[slot]) != 0 else 0.33
					var live_sq: float = live_off.length_squared()
					var best_dmg: float = dmg
					for lf in fans.size():
						var lane: Dictionary = fans[lf]
						var lane_dmg: float = float(lane["damage"])
						if lane_dmg <= best_dmg + 0.0001:
							continue
						var lane_dir: Vector3 = lane["dir"]
						var lane_along: float = live_off.dot(lane_dir)
						if lane_along + live_body < float(lane["inner"]):
							continue
						if lane_along - live_body > float(lane["outer"]):
							continue
						var lane_lat: float = maxf(0.0, live_sq - lane_along * lane_along)
						var lane_limit: float = float(lane["width"]) + live_body
						if lane_lat > lane_limit * lane_limit:
							continue
						best_dmg = lane_dmg
						chosen_idx = lf
						chosen_dmg = lane_dmg
						chosen_dir = lane_dir
				var chosen_fan: Dictionary = fans[chosen_idx]
				var killed: bool = _apply_hit(combat, slot, chosen_dir, chosen_dmg, push_wave)
				applied[slot] = {"damage": chosen_dmg, "life": slot_life}
				var chosen_hits: Dictionary = chosen_fan["hits"]
				chosen_hits[slot] = slot_life
				if chosen_idx == fi:
					hits[slot] = slot_life
					fan_count += 1
				else:
					chosen_fan["count"] = int(chosen_fan["count"]) + 1
				if killed and spec == Rules.SPEC_BLADE and rank_split > 0:
					_split(combat, lab, hit_pos, chosen_dir)
			fan["count"] = fan_count
			if new_d >= outer - 0.0001 or (cap >= 0 and fan_count >= cap):
				fan["done"] = true
				_end_fan_fx(fan)
			else:
				all_done = false
		if all_done:
			_waves.remove_at(wi)


# ---------------------------------------------------------------------------
# Split: small instant blast on direct melee kills (and Blade wave kills).

func _split(combat, lab, center: Vector3, direction: Vector3) -> void:
	var rank: int = int(lab.ranks[Rules.SK_SPLIT])
	if rank <= 0:
		return
	var crowd = combat.crowd
	if crowd == null:
		return
	var radius: float = Rules.split_radius(rank)
	var base: float = float(combat.profile.damage[0])
	var raw: float = base * Rules.split_pct(rank)
	var dir: Vector3 = _flat_dir(direction, Vector3.FORWARD)
	_emit("split", center, dir, radius, 0.28)
	for i in crowd.positions.size():
		if int(crowd.alive[i]) == 0:
			continue
		var point: Vector3 = crowd.positions[i]
		var offset: Vector3 = point - center
		offset.y = 0.0
		var body: float = 0.38 if int(crowd.heavy[i]) != 0 else 0.33
		if offset.length() > radius + body:
			continue
		if not combat._clear_path(center, point):
			continue
		var hit_dir: Vector3 = _flat_dir(offset, dir)
		_apply_hit(combat, i, hit_dir, raw, 0.6)


# ---------------------------------------------------------------------------
# Bleed: direct sword wounds stack up to 3, refresh 3s, tick once per second.

func _apply_bleed(crowd, slot: int, rank: int) -> void:
	var life: int = _life_at(crowd, slot)
	var entry: Variant = _bleed.get(slot)
	if not (entry is Dictionary):
		_bleed[slot] = {"stacks": 1, "time": Rules.BLEED_TIME, "tick": 0.0, "rank": rank, "life": life}
		return
	var b: Dictionary = entry
	if int(b.get("life", 0)) != life:
		_bleed[slot] = {"stacks": 1, "time": Rules.BLEED_TIME, "tick": 0.0, "rank": rank, "life": life}
		return
	b["stacks"] = mini(Rules.BLEED_MAX_STACKS, int(b["stacks"]) + 1)
	b["time"] = Rules.BLEED_TIME
	b["rank"] = rank
	b["life"] = life


func _step_bleed(combat, crowd, lab, base: float, dt: float) -> void:
	if _bleed.is_empty():
		return
	var spec: int = int(lab.spec)
	var keys: Array = _bleed.keys()
	for key in keys:
		var slot: int = int(key)
		if slot < 0 or slot >= int(crowd.alive.size()) or int(crowd.alive[slot]) == 0:
			_bleed.erase(slot)
			continue
		var b: Dictionary = _bleed[slot]
		if int(b.get("life", 0)) != _life_at(crowd, slot):
			_bleed.erase(slot)
			continue
		b["time"] = float(b["time"]) - dt
		b["tick"] = float(b["tick"]) + dt
		while float(b["tick"]) + 0.00001 >= Rules.BLEED_TICK:
			b["tick"] = float(b["tick"]) - Rules.BLEED_TICK
			if float(b["time"]) < -0.0001:
				continue
			if int(crowd.alive[slot]) == 0:
				break
			var raw: float = base * Rules.bleed_pct(int(b["rank"])) * float(int(b["stacks"]))
			if spec == Rules.SPEC_DUELIST and focus == slot:
				raw *= 1.0 + Rules.DUELIST_BLEED_STEP * float(stacks)
			_emit("bleed", crowd.positions[slot], Vector3.ZERO, 0.3, 0.25)
			_apply_hit(combat, slot, Vector3.FORWARD, raw, 0.0)
		if float(b["time"]) <= 0.0 or slot >= int(crowd.alive.size()) or int(crowd.alive[slot]) == 0:
			_bleed.erase(slot)


# ---------------------------------------------------------------------------
# Rush dash sweep and floating impulse.

func _rush_sweep(combat, lab, from: Vector3, to: Vector3, base: float) -> void:
	var crowd = combat.crowd
	if crowd == null:
		return
	var f: Vector3 = Vector3(from.x, 0.0, from.z)
	var t: Vector3 = Vector3(to.x, 0.0, to.z)
	for i in crowd.positions.size():
		if int(crowd.alive[i]) == 0:
			continue
		if _rush_hits.has(i) and int(_rush_hits[i]) == _life_at(crowd, i):
			continue
		_rush_hits.erase(i)
		var point: Vector3 = crowd.positions[i]
		var point_flat: Vector3 = Vector3(point.x, 0.0, point.z)
		var closest: Vector3 = Geometry3D.get_closest_point_to_segment(point_flat, f, t)
		var body: float = 0.38 if int(crowd.heavy[i]) != 0 else 0.33
		var reach: float = DASH_HIT_RADIUS + body
		if closest.distance_squared_to(point_flat) > reach * reach:
			continue
		if not combat._clear_path(closest, point):
			continue
		_rush_hits[i] = _life_at(crowd, i)
		var dir: Vector3 = _flat_dir(point - closest, t - f)
		_apply_hit(combat, i, dir, base * Rules.DASH_PCT, DASH_PUSH)
		_rush_hit_any = true
		if not impulse:
			impulse = true


# ---------------------------------------------------------------------------
# Fire trail along the actual dash path.

func _append_fire_segment(a: Vector3, b: Vector3) -> void:
	if _flat_dist(a, b) <= 0.01:
		return
	if not _fire_track_segments.is_empty():
		var last: Dictionary = _fire_track_segments[_fire_track_segments.size() - 1]
		var la: Vector3 = last["a"]
		var lb: Vector3 = last["b"]
		var d1: Vector3 = Vector3(lb.x - la.x, 0.0, lb.z - la.z)
		var d2: Vector3 = Vector3(b.x - a.x, 0.0, b.z - a.z)
		var l1: float = d1.length()
		var l2: float = d2.length()
		if l1 > 0.0001 and l2 > 0.0001 and _flat_dist(lb, a) <= 0.05:
			var cross: float = absf(d1.x * d2.z - d1.z * d2.x)
			if cross <= 0.001 * l1 * l2 and d1.dot(d2) > 0.0:
				last["b"] = b
				return
	_fire_track_segments.append({"a": a, "b": b})


func _finish_fire(combat, lab, base: float, hero: Vector3) -> void:
	var rank: int = int(lab.ranks[Rules.SK_FIRE])
	if rank <= 0:
		return
	var end: Vector3 = hero
	if _fire_track_segments.is_empty():
		_fire_track_segments.append({"a": _fire_track_start, "b": end})
	var rush_hit: bool = int(lab.spec) == Rules.SPEC_RUSH and _rush_hit_any
	var life: float = Rules.fire_life(rush_hit)
	var dir_full: Vector3 = end - _fire_track_start
	_emit("fire", _fire_track_start, dir_full, Rules.FIRE_RADIUS, life)
	var segments: Array[Dictionary] = []
	for seg in _fire_track_segments:
		segments.append({"a": seg["a"], "b": seg["b"]})
	_fires.append({
		"segments": segments,
		"time": life,
		"life": life,
		"tick": 0.0,
		"raw": base * Rules.fire_pct(rank),
	})
	_fire_track_segments.clear()


func _step_fires(combat, crowd, dt: float) -> void:
	for zi in range(_fires.size() - 1, -1, -1):
		var zone: Dictionary = _fires[zi]
		zone["time"] = float(zone["time"]) - dt
		zone["tick"] = float(zone["tick"]) + dt
		while float(zone["tick"]) + 0.00001 >= 1.0:
			zone["tick"] = float(zone["tick"]) - 1.0
			if float(zone["time"]) >= -0.0001:
				_fire_tick(combat, crowd, zone["segments"], float(zone["raw"]))
		if float(zone["time"]) <= 0.0:
			_fires.remove_at(zi)


func _fire_tick(combat, crowd, segments: Array, raw: float) -> void:
	var half: float = Rules.FIRE_RADIUS
	for i in crowd.positions.size():
		if int(crowd.alive[i]) == 0:
			continue
		var point: Vector3 = crowd.positions[i]
		var point_flat: Vector3 = Vector3(point.x, 0.0, point.z)
		var body: float = 0.38 if int(crowd.heavy[i]) != 0 else 0.33
		var reach: float = half + body
		var closest_best: Vector3 = point_flat
		var found: bool = false
		for seg in segments:
			var a: Vector3 = seg["a"]
			var b: Vector3 = seg["b"]
			var a_flat: Vector3 = Vector3(a.x, 0.0, a.z)
			var b_flat: Vector3 = Vector3(b.x, 0.0, b.z)
			var closest: Vector3 = Geometry3D.get_closest_point_to_segment(point_flat, a_flat, b_flat)
			if closest.distance_squared_to(point_flat) > reach * reach:
				continue
			if not combat._clear_path(closest, point):
				continue
			closest_best = closest
			found = true
			break
		if not found:
			continue
		var dir: Vector3 = _flat_dir(point_flat - closest_best, Vector3.FORWARD)
		_apply_hit(combat, i, dir, raw, 0.2)


# ---------------------------------------------------------------------------
# Gravity pull on slam. Heavy bodies resist; consuming impulse boosts pull.

func _step_pulls(combat, crowd, dt: float) -> void:
	for pi in range(_pulls.size() - 1, -1, -1):
		var pull: Dictionary = _pulls[pi]
		pull["time"] = float(pull["time"]) - dt
		_pull_tick(combat, crowd, pull, dt)
		if float(pull["time"]) <= 0.0:
			_pulls.remove_at(pi)


func _pull_tick(combat, crowd, pull: Dictionary, dt: float) -> void:
	var center: Vector3 = pull["center"]
	var radius: float = float(pull["radius"])
	var speed: float = float(pull["speed"])
	for i in crowd.positions.size():
		if int(crowd.alive[i]) == 0:
			continue
		var pos: Vector3 = crowd.positions[i]
		var offset: Vector3 = center - pos
		offset.y = 0.0
		var dist: float = offset.length()
		var body: float = 0.38 if int(crowd.heavy[i]) != 0 else 0.33
		if dist > radius + body or dist <= PULL_MIN_DIST:
			continue
		var rate: float = speed
		if int(crowd.heavy[i]) != 0:
			rate *= Rules.GRAVITY_HEAVY_MULT
		var move: float = minf(rate * dt, dist - PULL_MIN_DIST)
		if move <= 0.0:
			continue
		var next: Vector3 = pos + offset / dist * move
		var slid: Vector3 = Land.slide(pos, next)
		if not combat._clear_path(pos, slid):
			continue
		if not combat._clear_path(slid, center):
			continue
		if crowd.has_method("set_pose"):
			crowd.set_pose(i, slid)
		else:
			crowd.positions[i] = Vector3(slid.x, 0.0, slid.z)


# ---------------------------------------------------------------------------
# Delayed cut: forward cone from the dash origin, and from a shadow's opener.

func _step_delayed(combat, crowd) -> void:
	for di in range(_delayed.size() - 1, -1, -1):
		var d: Dictionary = _delayed[di]
		if _time + 0.00001 < float(d["due"]):
			continue
		_delayed.remove_at(di)
		_do_delayed(combat, crowd, d)


func _do_delayed(combat, crowd, d: Dictionary) -> void:
	var origin: Vector3 = d["origin"]
	var dir: Vector3 = _flat_dir(d["dir"], Vector3.FORWARD)
	var radius: float = float(d["radius"])
	var raw: float = float(d["raw"])
	var arc_deg: float = float(d["arc"])
	_emit("delayed", origin, dir, radius, 0.35)
	var edge: float = cos(deg_to_rad(arc_deg * 0.5))
	for i in crowd.positions.size():
		if int(crowd.alive[i]) == 0:
			continue
		var pos: Vector3 = crowd.positions[i]
		var offset: Vector3 = pos - origin
		offset.y = 0.0
		var dist: float = offset.length()
		var body: float = 0.38 if int(crowd.heavy[i]) != 0 else 0.33
		if dist > radius + body:
			continue
		var hit_dir: Vector3 = dir
		if dist > 0.0001:
			hit_dir = offset / dist
			if dir.dot(hit_dir) < edge - 0.0001:
				continue
		if not combat._clear_path(origin, pos):
			continue
		_apply_hit(combat, i, hit_dir, raw, 0.8)


# ---------------------------------------------------------------------------
# Echo: repeats a percentage of the third sword hit after a short delay.

func _step_echoes(combat, crowd) -> void:
	for ei in range(_echoes.size() - 1, -1, -1):
		var e: Dictionary = _echoes[ei]
		if _time + 0.00001 < float(e["due"]):
			continue
		_echoes.remove_at(ei)
		var slot: int = int(e["slot"])
		if slot < 0 or slot >= int(crowd.alive.size()) or int(crowd.alive[slot]) == 0:
			continue
		if int(e["life"]) != _life_at(crowd, slot):
			continue
		var edir: Vector3 = e["dir"]
		_emit("echo", crowd.positions[slot], edir, 0.4, 0.25)
		_apply_hit(combat, slot, edir, float(e["raw"]), 0.2)


# ---------------------------------------------------------------------------
# Shadow: stationary for 3s, repeats swings after 0.5s at 25% damage.

func _schedule_shadow(profile, at: Vector3, facing: Vector3, reach: float, combo: int, power: bool, aim_point: Vector3) -> void:
	if shadow_time <= 0.0:
		return
	var target: Vector3 = at + facing * reach
	if aim_point.is_finite():
		var click_offset: Vector3 = aim_point - at
		click_offset.y = 0.0
		if click_offset.dot(facing) > 0.0:
			target = aim_point
	var offset: Vector3 = target - shadow_pos
	offset.y = 0.0
	var sdir: Vector3 = facing
	if offset.length_squared() > 0.0025:
		sdir = offset.normalized()
	var base_dmg: float = float(profile.power_damage) if power else float(profile.damage[clampi(combo, 0, 2)])
	_shadow_pending.append({
		"due": _time + Rules.SHADOW_DELAY,
		"dir": sdir,
		"combo": combo,
		"power": power,
		"raw": base_dmg * Rules.SHADOW_PCT,
	})


func _step_shadow(combat, crowd, lab) -> void:
	if _shadow_until > 0.0 or shadow_time > 0.0:
		var cutoff: float = minf(_time, _shadow_until)
		var idx: int = 0
		while idx < _shadow_pending.size():
			var pending: Dictionary = _shadow_pending[idx]
			if float(pending["due"]) > cutoff + 0.00001:
				idx += 1
				continue
			_shadow_pending.remove_at(idx)
			_shadow_attack(combat, crowd, lab, pending)
		shadow_time = maxf(0.0, _shadow_until - _time)
		if shadow_time <= 0.0:
			_shadow_pending.clear()
			shadow_swing = -1.0
	if shadow_swing >= 0.0:
		if shadow_time <= 0.0:
			shadow_swing = -1.0
		else:
			shadow_swing = (_time - _shadow_swing_start) / SHADOW_SWING_TIME
			if shadow_swing >= 1.0:
				shadow_swing = -1.0


func _shadow_attack(combat, crowd, lab, pending: Dictionary) -> void:
	var origin: Vector3 = shadow_pos
	var dir: Vector3 = _flat_dir(pending["dir"], shadow_dir)
	var raw: float = float(pending["raw"])
	var combo: int = int(pending["combo"])
	var power: bool = bool(pending["power"])
	var arc_deg: float = float(combat.blade_arc())
	var reach: float = float(combat.blade_radius())
	var profile = combat.profile
	var push: float = float(profile.power_push) if power else float(profile.push[clampi(combo, 0, 2)])
	shadow_dir = dir
	shadow_combo = combo
	shadow_swing = 0.0
	_shadow_swing_start = _time
	_emit("shadow", origin, dir, reach, 0.30)

	var was_first: bool = _shadow_attacks == 0
	_shadow_attacks += 1
	var ranks: PackedInt32Array = lab.ranks
	if was_first and int(ranks[Rules.SK_DELAYED]) > 0:
		var base: float = float(profile.damage[0])
		_delayed.append({
			"due": _time + Rules.DELAYED_DELAY,
			"origin": origin,
			"dir": dir,
			"radius": Rules.DELAYED_RADIUS,
			"arc": DELAYED_ARC_DEG,
			"raw": base * Rules.delayed_pct(int(ranks[Rules.SK_DELAYED])),
		})

	var edge: float = cos(deg_to_rad(arc_deg * 0.5))
	var rank_echo: int = int(ranks[Rules.SK_ECHO])
	for i in crowd.positions.size():
		if int(crowd.alive[i]) == 0:
			continue
		var pos: Vector3 = crowd.positions[i]
		var offset: Vector3 = pos - origin
		offset.y = 0.0
		var dist: float = offset.length()
		var body: float = 0.38 if int(crowd.heavy[i]) != 0 else 0.33
		if dist > reach + body:
			continue
		var hit_dir: Vector3 = dir
		if dist > 0.0001:
			hit_dir = offset / dist
			if dir.dot(hit_dir) < edge - 0.0001:
				continue
		if not combat._clear_path(origin, pos):
			continue
		_apply_hit(combat, i, hit_dir, raw, push)
		if combo == 2 and not power and rank_echo > 0 and int(crowd.alive[i]) != 0:
			_echoes.append({
				"due": _time + Rules.ECHO_DELAY,
				"slot": i,
				"life": _life_at(crowd, i),
				"dir": hit_dir,
				"raw": raw * Rules.echo_pct(rank_echo),
			})
