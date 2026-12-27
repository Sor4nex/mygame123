extends RefCounted

# Simulation has no dependency on the camera, audio, particles or input.
const T := preload("res://scripts/tuning.gd")
signal wounded(at: Vector3, direction: Vector3, attack: int)
signal killed(at: Vector3, direction: Vector3, charged: bool, attack: int)
signal exploded(at: Vector3, radius: float, generation: int)
signal launched(at: Vector3, direction: Vector3)
signal radial(at: Vector3, radius: float, slam: bool)
signal swung(charged: bool)

var crowd
var total := 0
var last := 0
var best := 0
var serial := 0
var cooldown := 0.0
var ring_cd := 0.0
var swing := -1.0
var facing := Vector3.FORWARD
var charged := false
var _origin := Vector3.ZERO
var _waves: Array[Dictionary] = []
var _blasts: Array[Dictionary] = []
var _scores := {}
# One direct hit (blade and wave share it) plus at most one hit per blast generation.
var _hits := {}
var _time := 0.0
var _sent := false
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
	_sent = false
	swung.emit(power)
	return true

func circle(at: Vector3, slam: bool) -> bool:
	if swing >= 0.0 or (not slam and (ring_cd > 0.0 or cooldown > 0.0)):
		return false
	_begin()
	if not slam:
		ring_cd = T.RING_CD
	cooldown = 0.28
	var radius := T.SLAM_RADIUS if slam else T.RING_RADIUS
	_expires = -1.0
	radial.emit(at, radius, slam)
	_area(at, radius, serial, -1, T.SLAM_DAMAGE if slam else T.RING_DAMAGE, T.SLAM_PUSH if slam else T.RING_PUSH)
	return true

func step(dt: float, attacker: Vector3 = _origin) -> void:
	_time += dt
	cooldown = maxf(0.0, cooldown - dt)
	ring_cd = maxf(0.0, ring_cd - dt)
	if swing >= 0.0:
		var start := _origin
		_origin = attacker
		var before := swing
		swing = minf(1.0, swing + dt / T.SWING_TIME)
		_blade(start, before, swing)
		if charged and not _sent and swing >= 0.5:
			_sent = true
			_waves.append({"pos": _origin, "dir": facing, "t": _time, "id": serial})
			launched.emit(_origin, facing)
		if swing >= 1.0:
			swing = -1.0
	for j in range(_waves.size() - 1, -1, -1):
		var wave := _waves[j]
		var elapsed: float = _time - wave.t
		var distance := lerpf(T.REACH, T.WAVE_RADIUS, clampf(elapsed / T.WAVE_TIME, 0, 1))
		var previous_radius := lerpf(T.REACH, T.WAVE_RADIUS, clampf((elapsed - dt) / T.WAVE_TIME, 0, 1))
		_wave(wave.pos, wave.dir, previous_radius, distance, wave.id)
		if elapsed >= T.WAVE_TIME:
			_waves.remove_at(j)
	if swing >= 0 or not _waves.is_empty():
		_previous = crowd.positions.duplicate()
	for j in range(_blasts.size() - 1, -1, -1):
		var blast := _blasts[j]
		if _time >= blast.due:
			_blasts.remove_at(j)
			exploded.emit(blast.pos, T.BLAST_RADIUS, blast.gen)
			_area(blast.pos, T.BLAST_RADIUS, blast.id, blast.gen, T.BLAST_DAMAGE, T.BLAST_PUSH)

# Check for a side change relative to the moving blade within one physics tick.
# Project along the blade at the crossing to exclude its backward extension.
func _blade(start: Vector3, low: float, high: float) -> void:
	var arc := deg_to_rad(T.ANGLE)
	if combo == 1:
		arc = -arc
	var v0 := facing.rotated(Vector3.UP, (0.5 - low) * arc)
	var v1 := facing.rotated(Vector3.UP, (0.5 - high) * arc)
	var n0 := v0.cross(Vector3.UP)
	var n1 := v1.cross(Vector3.UP)
	for i in crowd.positions.size():
		if crowd.alive[i] == 0:
			continue
		var point: Vector3 = crowd.positions[i]
		var a := (point if low == 0 else _previous[i]) - start
		var b := point - _origin
		var side_a := n0.dot(a)
		var side_b := n1.dot(b)
		if side_a * side_b > 0.0 and minf(absf(side_a), absf(side_b)) > 0.001:
			continue
		var t := absf(side_a) / maxf(0.00001, absf(side_a) + absf(side_b))
		var crossing := a.lerp(b, t)
		if crossing.dot(v0.lerp(v1, t)) < 0 or T.ellipse_distance(crossing, facing) > T.REACH + 0.00001:
			continue
		_hit(i, crossing, serial, 0 if charged else -1, T.POWER_DAMAGE if charged else T.SWORD_DAMAGE, T.POWER_PUSH if charged else T.SWORD_PUSH)

func _wave(at: Vector3, dir: Vector3, inner: float, outer: float, id: int) -> void:
	var edge := cos(deg_to_rad(T.ANGLE * 0.5))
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
			_hit(i, crossing, id, 0, T.POWER_DAMAGE, T.POWER_PUSH)

func _area(at: Vector3, radius: float, id: int, gen: int, damage: int, push: float) -> void:
	for i in crowd.positions.size():
		if crowd.alive[i] and at.distance_squared_to(crowd.positions[i]) <= radius * radius:
			_hit(i, crowd.positions[i] - at, id, gen, damage, push)

func _hit(i: int, offset: Vector3, id: int, gen: int, damage: int, push: float) -> void:
	var mask := 1 << maxi(gen, 0)
	var hits: Dictionary = _hits[id]
	var previous := int(hits.get(i, 0))
	if previous & mask:
		return
	hits[i] = previous | mask
	var at: Vector3 = crowd.positions[i]
	var dir := offset.normalized()
	if not crowd.hit(i, dir, damage, push):
		wounded.emit(at, dir, id)
		return
	total += 1
	_scores[id] = int(_scores.get(id, 0)) + 1
	best = maxi(best, _scores[id])
	if serial == id:
		last = _scores[id]
	killed.emit(at, dir, gen >= 0, id)
	if gen >= 0 and gen < T.GENERATIONS:
		_blasts.append({"pos": at, "id": id, "gen": gen + 1, "due": _time + T.BLAST_DELAY})
