extends RefCounted

const Land := preload("res://scripts/terrain.gd")

# Simulation has no dependency on the camera, audio, particles or input.
const MELEE_HEIGHT := 1.12
const BONUS_MASK := 1 << 3
const ELITE_EXPLOSIVE_MULT := 0.14
const T := preload("res://scripts/tuning.gd")
const Rules := preload("res://scripts/dojo_rules.gd")
const AttackProfile := preload("res://scripts/attack_profile.gd")
signal wounded(at: Vector3, direction: Vector3, attack: int)
signal killed(at: Vector3, direction: Vector3, charged: bool, attack: int, heavy: bool)
signal exploded(at: Vector3, radius: float, generation: int)
signal launched(at: Vector3, direction: Vector3)
signal radial(at: Vector3, radius: float, slam: bool)
signal swung(charged: bool)
signal defeated(heavy: bool)
signal finisher_wave(at: Vector3, direction: Vector3, inner: float, outer: float)
signal blade_cut(attack: int, first_slot: int)

var crowd
# Per-actor attack profile. Legacy by default so the bare combat tests and
# every non-campaign mode keep the shipped baseline until a game actor resets.
var profile: AttackProfile.Profile = AttackProfile.make_legacy()
var reach_scale := 1.0
var damage_scale := 1.0
var finisher_rank := 0
# Endless mode: the third swing launches an explosive wave even without the perk.
var wave_explodes := false
var elite_resistance := false
# Optional standalone dojo lab; null keeps every legacy path untouched.
var dojo = null
var total := 0
var last := 0
var best := 0
var serial := 0
var cooldown := 0.0
var ring_cd := 0.0
var style := 0
var spinning := false
var swing := -1.0
var facing := Vector3.FORWARD
var charged := false
var last_wound_heavy := false
var _origin := Vector3.ZERO
var _waves: Array[Dictionary] = []
var _blasts: Array[Dictionary] = []
var _scores := {}
# One direct hit (blade and wave share it) plus at most one hit per blast generation.
var _hits := {}
var _time := 0.0
var combo := 0
var _expires := -1.0
var _previous := PackedVector3Array()

func _begin() -> void:
	serial += 1
	_scores[serial] = 0
	_hits[serial] = {}
	# All effects resolve in under a second, before eight new attacks are possible.
	_scores.erase(serial - 8)
	_hits.erase(serial - 8)
	last = 0

func switch_style() -> void:
	if swing < 0:
		style = 1-style
		_expires = -1.0
		combo = 0

# Effective blade geometry for the instant cone, the finisher wave and the
# slash FX. reach_scale and perk multipliers are folded in exactly once.
func blade_radius() -> float:
	return profile.radius * reach_scale

func blade_arc() -> float:
	return profile.arc

func strike(at: Vector3, direction: Vector3, power: bool) -> bool:
	if cooldown > 0.0 or swing >= 0.0:
		return false
	_begin()
	facing = direction.normalized()
	_origin = at
	combo = (combo + 1) % 3 if _time <= _expires else 0
	_expires = _time + 0.83
	charged = power
	swing = 0.0
	cooldown = T.SWING_CD
	# The swing lands immediately in a wide cone toward the clicked direction.
	if dojo != null:
		swung.emit(power)
		var dojo_battle = dojo.battle
		if dojo_battle != null:
			dojo_battle.strike(self, dojo, at, facing, power)
			return true
	_previous = crowd.positions.duplicate()
	swung.emit(power)
	var damage: int = profile.power_damage if power else profile.damage[combo]
	var push: float = profile.power_push if power else profile.push[combo]
	_cone(at, facing, serial, 0 if power else -1, damage, push, blade_radius())
	var finisher := combo == 2 and (finisher_rank > 0 or wave_explodes)
	if power or finisher:
		var inner := T.REACH * reach_scale
		var outer := T.WAVE_RADIUS
		if not power:
			# The wave leaves from the cone edge and carries further out.
			inner = blade_radius() / T.STRETCH
			var rank := maxi(finisher_rank, 1)
			outer = inner * (1.55 + 0.16 * (rank - 1))
		_waves.append({"pos": at, "dir": facing, "t": _time, "id": serial,
			"inner": inner, "outer": outer, "charged": power, "explode": power or wave_explodes})
		if power:
			launched.emit(at, facing)
		else:
			finisher_wave.emit(at, facing, inner, outer)
	return true

func circle(at: Vector3, slam: bool, look := Vector3.FORWARD) -> bool:
	if swing >= 0.0 or (not slam and (ring_cd > 0.0 or cooldown > 0.0)):
		return false
	var dojo_battle: Variant = null
	var has_dojo_battle: bool = false
	if dojo != null:
		dojo_battle = dojo.battle
		has_dojo_battle = dojo_battle != null
	if slam and has_dojo_battle and not bool(dojo_battle.can_slam(dojo)):
		return false
	_begin()
	if not slam:
		ring_cd = T.RING_CD
		spinning = true
		swing = 0.0
		_origin = at
		facing = look.normalized()
		charged = false
		cooldown = T.SPIN_TIME
	else:
		cooldown = 0.28
	var radius: float = T.SLAM_RADIUS if slam else T.RING_RADIUS
	if not has_dojo_battle:
		radius *= reach_scale
	elif slam:
		radius = float(dojo_battle.slam_radius(dojo, radius))
	else:
		radius += Rules.area_bonus(int(dojo.ranks[Rules.SK_CIRCLE]))
	_expires = -1.0
	radial.emit(at, radius, slam)
	if has_dojo_battle:
		dojo_battle.circle(self, dojo, at, slam, radius, serial)
		return true
	# Both slam and whirlwind resolve instantly; the spin is only the follow-up visual.
	_area(at, radius, serial, -1, T.SLAM_DAMAGE if slam else T.RING_DAMAGE,
		T.SLAM_PUSH if slam else T.RING_PUSH, slam)
	return true

func bonus_hit(slot: int, direction: Vector3, base_damage: int, push: float, source: int) -> void:
	if crowd == null or slot < 0 or slot >= crowd.positions.size() or crowd.alive[slot] == 0:
		return
	var hits = null
	if source < 0:
		hits = {}
	else:
		if not _hits.has(source):
			_hits[source] = {}
		hits = _hits[source]
	_hit(slot, direction, source, -1, base_damage, push, hits, true)

func step(dt: float, attacker: Vector3 = _origin) -> void:
	_time += dt
	cooldown = maxf(0.0, cooldown - dt)
	ring_cd = maxf(0.0, ring_cd - dt)
	if swing >= 0.0:
		_origin = attacker
		swing = minf(1.0, swing + dt / (T.SPIN_TIME if spinning else T.SWING_TIME))
		if swing >= 1.0:
			swing = -1.0
			spinning = false
	for j in range(_waves.size() - 1, -1, -1):
		var wave := _waves[j]
		var elapsed: float = _time - wave.t
		var distance := lerpf(wave.inner, wave.outer, clampf(elapsed / T.WAVE_TIME, 0, 1))
		var previous_radius := lerpf(wave.inner, wave.outer, clampf((elapsed - dt) / T.WAVE_TIME, 0, 1))
		_wave(wave.pos, wave.dir, previous_radius, distance, wave.id, wave.charged, wave.explode)
		if elapsed >= T.WAVE_TIME:
			_waves.remove_at(j)
	if not _waves.is_empty():
		_previous = crowd.positions.duplicate()
	for j in range(_blasts.size() - 1, -1, -1):
		var blast := _blasts[j]
		if _time >= blast.due:
			_blasts.remove_at(j)
			exploded.emit(blast.pos, T.BLAST_RADIUS, blast.gen)
			_area(blast.pos, T.BLAST_RADIUS, blast.id, blast.gen, T.BLAST_DAMAGE, T.BLAST_PUSH)

# Instant melee area: a ~100 degree cone toward the clicked direction. Enemies
# are hit once per attack regardless of their height; walls still block the path.
func _cone(at: Vector3, dir: Vector3, id: int, gen: int, damage: int, push: float, radius: float) -> void:
	var edge := cos(deg_to_rad(blade_arc() * 0.5))
	var first_slot := -1
	var center_dot := -2.0
	for i in crowd.positions.size():
		if crowd.alive[i] == 0:
			continue
		var offset: Vector3 = crowd.positions[i] - at
		offset.y = 0.0
		var dist := offset.length()
		var body := 0.38 if crowd.heavy[i] != 0 else 0.33
		if dist > radius + body:
			continue
		var alignment := 1.0
		if dist > 0.0001:
			alignment = dir.dot(offset / dist)
			if alignment < edge - 0.0001:
				continue
		if not _clear_path(at, crowd.positions[i]):
			continue
		if first_slot < 0 or alignment > center_dot:
			first_slot = i
			center_dot = alignment
		_hit(i, offset, id, gen, damage, push)
	if first_slot >= 0:
		blade_cut.emit(id, first_slot)

func _wave(at: Vector3, dir: Vector3, inner: float, outer: float, id: int, power: bool, explode := false) -> void:
	var edge := cos(deg_to_rad(T.ANGLE * 0.5))
	var damage := T.POWER_DAMAGE if power or explode else T.SWORD_DAMAGE
	for i in crowd.positions.size():
		if crowd.alive[i] == 0:
			continue
		var b: Vector3 = crowd.positions[i] - at
		var a := _previous[i] - at if inner < outer else b
		var d0 := T.ellipse_distance(a, dir) - inner
		var d1 := T.ellipse_distance(b, dir) - outer
		if d1 > 0.0 or d0 < -0.15:
			continue
		var t := clampf(d0 / maxf(0.00001, d0 - d1), 0.0, 1.0)
		var crossing := a.lerp(b, t)
		if dir.dot(crossing.normalized()) >= edge - 0.0001:
			_hit(i, crossing, id, 0 if power or explode else -1, damage, T.POWER_PUSH)

# The slam and travelling magic waves follow the terrain. Steel can't cross
# a high retaining wall, even when both fighters stand on the lower floor.
func _clear_path(at: Vector3, point: Vector3) -> bool:
	var a := Land.elevation(at)
	var b := Land.elevation(point)
	if absf(a - b) > MELEE_HEIGHT:
		return false
	return Land.can_enter(at, point, minf(a, b) + MELEE_HEIGHT - Land.STEP)

func _area(at: Vector3, radius: float, id: int, gen: int, damage: int, push: float, slam := false) -> void:
	for i in crowd.positions.size():
		if crowd.alive[i] == 0:
			continue
		var reach := radius + (0.38 if crowd.heavy[i] != 0 else 0.33)
		if at.distance_squared_to(crowd.positions[i]) > reach * reach:
			continue
		if not slam and not _clear_path(at, crowd.positions[i]):
			continue
		_hit(i, crowd.positions[i] - at, id, gen, damage, push)

func _hit(i: int, offset: Vector3, id: int, gen: int, damage: int, push: float,
		hits_override = null, bonus := false) -> void:
	var mask := BONUS_MASK if bonus else (1 << maxi(gen, 0))
	var hits: Dictionary
	if hits_override != null:
		hits = hits_override
	else:
		hits = _hits[id]
	var previous := int(hits.get(i, 0))
	if previous & mask:
		return
	hits[i] = previous | mask
	var at: Vector3 = crowd.positions[i]
	var dir := offset.normalized()
	var dealt := damage
	if elite_resistance and gen >= 0 and crowd.is_elite(i):
		dealt = roundi(float(damage) * ELITE_EXPLOSIVE_MULT)
	if not crowd.hit(i, dir, roundi(dealt * damage_scale), push):
		last_wound_heavy = crowd.heavy[i] != 0
		wounded.emit(at, dir, id)
		return
	total += 1
	if id >= 0:
		_scores[id] = int(_scores.get(id, 0)) + 1
		best = maxi(best, _scores[id])
		if serial == id:
			last = _scores[id]
	defeated.emit(crowd.heavy[i] != 0)
	killed.emit(at, dir, gen >= 0 and not bonus, id, crowd.heavy[i] != 0)
	if not bonus and gen >= 0 and gen < T.GENERATIONS:
		_blasts.append({"pos": at, "id": id, "gen": gen + 1, "due": _time + T.BLAST_DELAY})
