extends RefCounted

const Motion := preload("res://scripts/katana_motion.gd")
const Land := preload("res://scripts/terrain.gd")

# Simulation has no dependency on the camera, audio, particles or input.
const MELEE_HEIGHT := 1.12
const T := preload("res://scripts/tuning.gd")
signal wounded(at: Vector3, direction: Vector3, attack: int)
signal killed(at: Vector3, direction: Vector3, charged: bool, attack: int, heavy: bool)
signal exploded(at: Vector3, radius: float, generation: int)
signal launched(at: Vector3, direction: Vector3)
signal radial(at: Vector3, radius: float, slam: bool)
signal swung(charged: bool)
signal defeated(heavy: bool)
signal finisher_wave(at: Vector3, direction: Vector3, inner: float, outer: float)

var crowd
var reach_scale := 1.0
var damage_scale := 1.0
var finisher_rank := 0
# Endless mode: the third swing launches an explosive wave even without the perk.
var wave_explodes := false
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

func switch_style() -> void:
	if swing < 0:
		style = 1-style
		_expires = -1.0
		combo = 0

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

func circle(at: Vector3, slam: bool, look := Vector3.FORWARD) -> bool:
	if swing >= 0.0 or (not slam and (ring_cd > 0.0 or cooldown > 0.0)):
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
	var radius := (T.SLAM_RADIUS if slam else T.RING_RADIUS) * reach_scale
	_expires = -1.0
	radial.emit(at, radius, slam)
	if slam:
		_area(at, radius, serial, -1, T.SLAM_DAMAGE, T.SLAM_PUSH, true)
	return true

func step(dt: float, attacker: Vector3 = _origin) -> void:
	_time += dt
	cooldown = maxf(0.0, cooldown - dt)
	ring_cd = maxf(0.0, ring_cd - dt)
	if swing >= 0.0:
		var start := _origin
		_origin = attacker
		var before := swing
		swing = minf(1.0, swing + dt / (T.SPIN_TIME if spinning else T.SWING_TIME))
		_blade(start, before, swing)
		var finisher := combo == 2 and (finisher_rank > 0 or wave_explodes)
		if not spinning and (charged or finisher) and not _sent and swing >= 0.5:
			_sent = true
			var inner := T.REACH * reach_scale
			var outer := T.WAVE_RADIUS
			if not charged:
				var rank := maxi(finisher_rank, 1)
				outer = inner * (1.55 + 0.16 * (rank - 1))
			_waves.append({"pos": _origin, "dir": facing, "t": _time, "id": serial,
				"inner": inner, "outer": outer, "charged": charged, "explode": charged or wave_explodes})
			if charged:
				launched.emit(_origin, facing)
			else:
				finisher_wave.emit(_origin, facing, inner, outer)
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
	if swing >= 0 or not _waves.is_empty():
		_previous = crowd.positions.duplicate()
	for j in range(_blasts.size() - 1, -1, -1):
		var blast := _blasts[j]
		if _time >= blast.due:
			_blasts.remove_at(j)
			exploded.emit(blast.pos, T.BLAST_RADIUS, blast.gen)
			_area(blast.pos, T.BLAST_RADIUS, blast.id, blast.gen, T.BLAST_DAMAGE, T.BLAST_PUSH)

# The renderer uses the same local transforms and phase. Sample intervening
# poses, including the actor's dash and each zombie's motion within this tick.
func _blade(start: Vector3, low: float, high: float) -> void:
	var move := Motion.SPIN if spinning else style*3+combo
	var first := maxi(Motion.FIRST[move],ceili(low*Motion.STEPS))
	var last_frame := mini(Motion.LAST[move],floori(high*Motion.STEPS))
	if first > last_frame:
		return
	var clip := Motion.frames(move)
	var rotation := Basis.looking_at(facing,Vector3.UP)
	var max_range := 3.0+Motion.Sword.LENGTH*reach_scale+start.distance_to(_origin)
	for i in crowd.positions.size():
		if crowd.alive[i]==0 or _hits[serial].has(i):
			continue
		var point: Vector3 = crowd.positions[i]
		var old := point if low==0 or i>=_previous.size() else _previous[i]
		if point.distance_squared_to(_origin)>max_range*max_range and old.distance_squared_to(start)>max_range*max_range:
			continue
		var armored: bool = crowd.heavy[i]!=0
		var height := (2.07 if armored else 1.74)*(0.88+float(i%13)*0.019)
		for frame in range(first,last_frame+1):
			var t := inverse_lerp(low,high,float(frame)/Motion.STEPS)
			var at := start.lerp(_origin,t)
			var enemy := old.lerp(point,t)
			var blade: Transform3D = Transform3D(rotation,Land.surface(at))*clip[frame][0]
			if not Motion.touches(blade,Land.surface(enemy),height,0.38 if armored else 0.33,reach_scale):
				continue
			if not _clear_path(at,enemy):
				continue
			var damage := T.RING_DAMAGE if spinning else (T.POWER_DAMAGE if charged else T.SWORD_DAMAGE)
			var push := T.RING_PUSH if spinning else (T.POWER_PUSH if charged else T.SWORD_PUSH)
			_hit(i,enemy-at,serial,0 if charged else -1,damage,push)
			break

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
		if crowd.alive[i] and at.distance_squared_to(crowd.positions[i]) <= radius * radius:
			if not slam and not _clear_path(at, crowd.positions[i]):
				continue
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
	if not crowd.hit(i, dir, roundi(damage * damage_scale), push):
		wounded.emit(at, dir, id)
		return
	total += 1
	_scores[id] = int(_scores.get(id, 0)) + 1
	best = maxi(best, _scores[id])
	if serial == id:
		last = _scores[id]
	defeated.emit(crowd.heavy[i] != 0)
	killed.emit(at, dir, gen >= 0, id, crowd.heavy[i] != 0)
	if gen >= 0 and gen < T.GENERATIONS:
		_blasts.append({"pos": at, "id": id, "gen": gen + 1, "due": _time + T.BLAST_DELAY})
