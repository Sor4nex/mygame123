extends RefCounted

const Land := preload("res://scripts/terrain.gd")
const T := preload("res://scripts/tuning.gd")

const STAGE_BASE := 0
const STAGE_MID := 1
const STAGE_LATE := 2
const BLADE_REACH_MULT := 1.2
const BLADE_DAMAGE_MULT := 1.1
const CRIT_MULT := 1.5
const DASH_DAMAGE: Array[int] = [0, 48, 75]
const DASH_CD_MULT := 0.6
const DASH_HIT_RADIUS := 0.45
const DASH_PUSH := 1.2
const STORM_HOPS: Array[int] = [0, 3, 7]
const STORM_RANGE: Array[float] = [0.0, 4.0, 6.0]
const STORM_DAMAGE: Array[int] = [0, 32, 44]
const MAX_BOLTS := 16
const BOLT_LIFE := 0.24
const ARC_SEGMENTS := 7
const MAX_BRANCHES := 2
const BRANCH_SEGMENTS := 3
const RNG_SEED := 20261230
const GLOW := Color(0.22, 0.32, 1.0)
const VIOLET := Color(0.58, 0.40, 1.0)
const CORE := Color(0.95, 0.97, 1.0)

var path: int = 0
var _stage: int = 0
var _active: bool = false
var _time: float = 0.0
var _bolts: Array[Dictionary] = []
var _dash_active: bool = false
var _dash_prev: Vector3 = Vector3.ZERO
var _dash_hits: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

func configure(g, stage: int) -> void:
	_stage = clampi(stage, STAGE_BASE, STAGE_LATE)
	_active = _stage == STAGE_MID or _stage == STAGE_LATE
	_time = 0.0
	_bolts.clear()
	_dash_active = false
	_dash_prev = Vector3.ZERO
	_dash_hits.clear()
	_rng.seed = RNG_SEED
	if not _active:
		return
	if path == 0 and g.combat != null:
		g.combat.reach_scale = float(g.combat.reach_scale) * BLADE_REACH_MULT
		g.combat.damage_scale = float(g.combat.damage_scale) * BLADE_DAMAGE_MULT

func step(g, dt: float) -> void:
	var delta: float = maxf(0.0, dt)
	_time += delta
	for j in range(_bolts.size() - 1, -1, -1):
		var bolt: Dictionary = _bolts[j]
		var age: float = float(bolt.get("age", 0.0)) + delta
		bolt["age"] = age
		var life: float = float(bolt.get("life", BOLT_LIFE))
		if age >= life:
			_bolts.remove_at(j)
	if not _active or path != 2:
		_dash_active = false
		_dash_hits.clear()
		return
	if not _dash_active:
		return
	var current: Vector3 = _hero_position(g)
	_sweep_dash(g, _dash_prev, current)
	_dash_prev = current
	var cap: float = T.DASH_CD * DASH_CD_MULT
	var cd: float = float(g.dash_cd)
	if cd > cap:
		g.dash_cd = cap
	if float(g.dash) <= 0.0:
		_dash_active = false

func on_cut(g, attack: int, first_target: int) -> void:
	if not _active:
		return
	if path == 1:
		_duelist_cut(g, attack, first_target)
	elif path == 3:
		_storm_cut(g, attack, first_target)

func on_dash(g) -> void:
	if not _active or path != 2:
		return
	_dash_active = true
	_dash_prev = _hero_position(g)
	_dash_hits.clear()
	var cap: float = T.DASH_CD * DASH_CD_MULT
	var cd: float = float(g.dash_cd)
	if cd <= 0.0 or cd > cap:
		g.dash_cd = cap

func _duelist_cut(g, attack: int, first_target: int) -> void:
	var positions: PackedVector3Array = g.horde.positions
	var alive: PackedByteArray = g.horde.alive
	var count: int = mini(positions.size(), alive.size())
	if first_target < 0 or first_target >= count or alive[first_target] == 0:
		return
	var pos: Vector3 = positions[first_target]
	var combo: int = 2 if bool(g.combat.charged) else clampi(int(g.combat.combo), 0, 2)
	var damage: int = roundi(float(g.combat.profile.damage[combo]) * CRIT_MULT)
	var dir: Vector3 = _flat_direction(g.ground, pos, g.combat.facing)
	g.combat.bonus_hit(first_target, dir, damage, 0.0, attack)
	if g.fx != null and int(g.combat.combo) != 2:
		g.fx.glint(Land.surface(pos) + Vector3.UP * 1.1)

func _storm_cut(g, attack: int, first_target: int) -> void:
	var positions: PackedVector3Array = g.horde.positions
	var alive: PackedByteArray = g.horde.alive
	var count: int = mini(positions.size(), alive.size())
	if first_target < 0 or first_target >= count:
		return
	var hops: int = STORM_HOPS[_stage]
	var jump_range: float = STORM_RANGE[_stage]
	var range2: float = jump_range * jump_range
	var damage: int = STORM_DAMAGE[_stage]
	var visited: Dictionary = {}
	visited[first_target] = true
	var current_pos: Vector3 = positions[first_target]
	for _hop in hops:
		var next_slot: int = -1
		var next_dist: float = INF
		for i in count:
			if alive[i] == 0 or visited.has(i):
				continue
			var offset: Vector3 = (positions[i] - current_pos).slide(Vector3.UP)
			var d2: float = offset.length_squared()
			if d2 > range2 or d2 >= next_dist:
				continue
			next_dist = d2
			next_slot = i
		if next_slot < 0:
			break
		visited[next_slot] = true
		var next_pos: Vector3 = positions[next_slot]
		var dir: Vector3 = _flat_direction(current_pos, next_pos, g.combat.facing)
		_add_bolt(current_pos, next_pos)
		g.combat.bonus_hit(next_slot, dir, damage, 0.0, attack)
		current_pos = next_pos

func _hero_position(g) -> Vector3:
	return Land.surface(g.ground) + Vector3.UP * g.height

func _sweep_dash(g, from: Vector3, to: Vector3) -> void:
	var positions: PackedVector3Array = g.horde.positions
	var alive: PackedByteArray = g.horde.alive
	var heavy: PackedByteArray = g.horde.heavy
	var count: int = mini(positions.size(), alive.size())
	var damage: int = DASH_DAMAGE[_stage]
	var fallback: Vector3 = g.dash_dir if not g.dash_dir.is_zero_approx() else g.combat.facing
	for i in count:
		if alive[i] == 0 or _dash_hits.has(i):
			continue
		var point: Vector3 = Land.surface(positions[i])
		var closest: Vector3 = Geometry3D.get_closest_point_to_segment(point, from, to)
		var body: float = 0.38 if (i < heavy.size() and heavy[i] != 0) else 0.33
		var reach: float = DASH_HIT_RADIUS + body
		if closest.distance_squared_to(point) > reach * reach:
			continue
		if not g.combat._clear_path(closest, point):
			continue
		_dash_hits[i] = true
		var dir: Vector3 = _flat_direction(closest, point, fallback)
		g.combat.bonus_hit(i, dir, damage, DASH_PUSH, -1)

func _flat_direction(from: Vector3, to: Vector3, fallback: Vector3) -> Vector3:
	var direction: Vector3 = (to - from).slide(Vector3.UP)
	if not direction.is_zero_approx():
		return direction.normalized()
	var backup: Vector3 = fallback.slide(Vector3.UP)
	return backup.normalized() if not backup.is_zero_approx() else Vector3.FORWARD

func _add_bolt(from: Vector3, to: Vector3) -> void:
	if _bolts.size() >= MAX_BOLTS:
		_bolts.remove_at(0)
	var flat: Vector3 = _flat_direction(from, to, Vector3.FORWARD)
	var side: Vector3 = flat.cross(Vector3.UP)
	if side.length_squared() > 0.0001:
		side = side.normalized()
	else:
		side = Vector3.RIGHT
	var length: float = (to - from).slide(Vector3.UP).length()
	var amplitude: float = clampf(length * 0.12, 0.12, 0.5)
	var seed: float = _rng.randf_range(0.0, TAU)
	var main: PackedVector3Array = PackedVector3Array()
	for i in ARC_SEGMENTS + 1:
		var t: float = float(i) / float(ARC_SEGMENTS)
		var envelope: float = sin(PI * t)
		var lateral: float = 0.0
		var vertical: float = 0.0
		if i > 0 and i < ARC_SEGMENTS:
			lateral = _rng.randf_range(-amplitude, amplitude) * envelope
			vertical = _rng.randf_range(-amplitude, amplitude) * 0.55 * envelope
		var point: Vector3 = from.slide(Vector3.UP).lerp(to.slide(Vector3.UP), t) + side * lateral
		point.y = lerpf(0.92, 0.82, t) + 0.45 * envelope + vertical
		main.append(point)
	var branches: Array = []
	for b in MAX_BRANCHES:
		var start_index: int = 2 + b * 2
		if start_index >= ARC_SEGMENTS:
			break
		var origin: Vector3 = main[start_index]
		var side_sign: float = 1.0 if (b == 0 or _rng.randf() > 0.5) else -1.0
		var branch_flat: Vector3 = (side * side_sign * _rng.randf_range(0.65, 1.0) + flat * _rng.randf_range(-0.25, 0.55)).normalized()
		var branch_length: float = clampf(length * _rng.randf_range(0.28, 0.42), 0.35, 1.15)
		var branch: PackedVector3Array = PackedVector3Array()
		for i in BRANCH_SEGMENTS + 1:
			var t: float = float(i) / float(BRANCH_SEGMENTS)
			var taper: float = 1.0 - t
			var lateral: float = 0.0
			var vertical: float = 0.0
			if i > 0 and i < BRANCH_SEGMENTS:
				lateral = _rng.randf_range(-1.0, 1.0) * amplitude * 0.45 * taper
				vertical = _rng.randf_range(-1.0, 1.0) * amplitude * 0.25 * taper
			var point: Vector3 = origin + branch_flat * branch_length * t + side * lateral
			point.y = maxf(0.14, origin.y - 0.32 * t + vertical)
			branch.append(point)
		branches.append(branch)
	_bolts.append({
		"main": main,
		"branches": branches,
		"age": 0.0,
		"life": BOLT_LIFE,
		"seed": seed,
	})

func draw(g, canvas: Control) -> void:
	if canvas == null or _bolts.is_empty():
		return
	var rig: Camera3D = g.rig
	if rig == null:
		return
	for bolt_index in _bolts.size():
		var bolt: Dictionary = _bolts[bolt_index]
		var age: float = float(bolt.get("age", 0.0))
		var life: float = maxf(0.001, float(bolt.get("life", BOLT_LIFE)))
		var t: float = clampf(age / life, 0.0, 1.0)
		var fade: float = pow(1.0 - t, 1.35)
		var seed: float = float(bolt.get("seed", 0.0))
		var flicker: float = 0.76 + 0.24 * sin(_time * 96.0 + seed * 7.0 + age * 60.0)
		var alpha: float = clampf(fade * flicker, 0.0, 1.0)
		if alpha <= 0.01:
			continue
		var main: PackedVector3Array = bolt["main"]
		_draw_arc(canvas, rig, main, alpha, seed, age, 1.0, true)
		var branches: Array = bolt["branches"]
		for b in branches.size():
			var branch: PackedVector3Array = branches[b]
			var branch_flicker: float = 0.55 + 0.45 * sin(_time * 74.0 + seed * 11.0 + float(b) * 2.3)
			_draw_arc(canvas, rig, branch, alpha * maxf(0.25, branch_flicker), seed + float(b) * 1.7, age, 0.72, false)

func _draw_arc(canvas: Control, rig: Camera3D, points: PackedVector3Array, alpha: float, seed: float, age: float, width_scale: float, endpoints: bool) -> void:
	if points.size() < 2:
		return
	var projected: PackedVector2Array = PackedVector2Array()
	var count: int = points.size()
	for i in count:
		var point: Vector3 = points[i]
		if i > 0 and i < count - 1:
			var phase: float = seed * 3.7 + age * 58.0 + float(i) * 2.15
			point.x += sin(phase) * 0.055
			point.z += cos(phase * 1.27) * 0.055
			point.y += sin(phase * 0.81) * 0.04
		var world: Vector3 = Land.surface(point) + Vector3.UP * point.y
		if rig.is_position_behind(world):
			return
		projected.append(rig.unproject_position(world))
	var a: float = clampf(alpha, 0.0, 1.0)
	canvas.draw_polyline(projected, Color(GLOW, 0.26 * a), 8.0 * width_scale, true)
	canvas.draw_polyline(projected, Color(VIOLET, 0.62 * a), 3.8 * width_scale, true)
	canvas.draw_polyline(projected, Color(CORE, 0.96 * a), 1.5 * width_scale, true)
	if endpoints:
		var glow_radius: float = 5.0 * a
		if glow_radius > 0.2:
			canvas.draw_circle(projected[0], glow_radius, Color(GLOW, 0.35 * a))
			canvas.draw_circle(projected[count - 1], glow_radius, Color(GLOW, 0.35 * a))
		var core_radius: float = 2.0 * a
		if core_radius > 0.2:
			canvas.draw_circle(projected[0], core_radius, Color(CORE, 0.9 * a))
			canvas.draw_circle(projected[count - 1], core_radius, Color(CORE, 0.9 * a))
