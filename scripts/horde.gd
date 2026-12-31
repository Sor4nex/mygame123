extends Node3D

const Land := preload("res://scripts/terrain.gd")

const EnemyView = preload("res://scripts/enemy_view.gd")
const T = preload("res://scripts/tuning.gd")
const CELL_SIZE := 1.15
const SEPARATION_RADIUS := 0.98
const HERO_CLEARANCE := 0.72
const CONTACT_RADIUS := 0.85
const CONTACT_HEIGHT := 0.65
const CONTACT_COOLDOWN := 0.6
const RESPAWN_TIME := 4.0
const DEATH_ANIMATION := 0.48
const HIT_STUN := 0.28
const MOVE_RESPONSE := 0.14
const TURN_RESPONSE := 0.14
const MAX_CELL_SCAN := 18
const ENEMY_BYTES := 9
# Enemy variants. Elites are armored-slot bruisers; runners are grunt-slot sprinters.
const VARIANT_GRUNT := 0
const VARIANT_ARMORED := 1
const VARIANT_RUNNER := 2
const VARIANT_ELITE := 3
const RUNNER_HP := 60
const ELITE_HP := 600
# Elite ground slam: a locked, telegraphed impact the hero can walk or dash out of.
const SLAM_WINDUP := 1.05
const SLAM_RECOVERY := 0.55
const SLAM_RADIUS := 2.7
const SLAM_RANGE := 2.6
const SLAM_COOLDOWN := 3.4
const SLAM_DAMAGE := 42
const DOJO_CONTACT_WINDUP := 0.25

var positions := PackedVector3Array()
var alive := PackedByteArray()
var health := PackedInt32Array()
var heavy := PackedByteArray()
var variant := PackedByteArray()
var life_ids := PackedInt32Array()
var elite_hp_override := 0
var living := 0
var second_damage := 0
var respawn_time := RESPAWN_TIME
var respawn_jitter := 0.0
var respawn_inner := 0.91
var respawn_outer := 0.99
var _armor_interval := 4
var _respawns_enabled := true
var dojo_contacts := false
var slow_centers := PackedVector3Array()
var slow_radius := 0.0
var slow_fraction := 0.0

var _next_positions := PackedVector3Array()
var _velocities := PackedVector3Array()
var _client_targets := PackedVector3Array()
var _client_headings := PackedFloat32Array()
var _headings := PackedFloat32Array()
var _respawn := PackedFloat32Array()
var _recoil := PackedVector3Array()
var _push := PackedFloat32Array()
var _stun := PackedFloat32Array()
var _force_only := PackedByteArray()
var _slam_timer := PackedFloat32Array()
var _slam_lock := PackedVector3Array()
var _slam_cd := PackedFloat32Array()
var _slam_hit := PackedByteArray()
var _contact_timer := PackedFloat32Array()
var _cell_heads := PackedInt32Array()
var _cell_links := PackedInt32Array()
var _grid_side := 0
var _arena_radius := 24.0
var _speed := 3.0
var _contact_wait := 0.0
var _second_contact_wait := 0.0
var _elapsed := 0.0
var _next_life_id := 0
var _rng := RandomNumberGenerator.new()
var _view: EnemyView


func setup(count: int, arena_radius: float, speed: float, fixed_seed: int = 0, armor_interval := 4, spread_spawn := false) -> void:
	_arena_radius = arena_radius
	_speed = speed
	_armor_interval = maxi(1, armor_interval)
	_respawns_enabled = true
	dojo_contacts = false
	slow_centers = PackedVector3Array()
	slow_radius = 0.0
	slow_fraction = 0.0
	show()
	_living_reset(count)
	_grid_side = ceili(_arena_radius * 2.0 / CELL_SIZE) + 1
	_cell_heads.resize(_grid_side * _grid_side)
	if fixed_seed > 0:
		_rng.seed = fixed_seed
	else:
		_rng.randomize()
	for i in count:
		var angle := _rng.randf_range(-PI, PI)
		var radius := _rng.randf_range(minf(7.5, _arena_radius), _arena_radius * 0.95)
		if spread_spawn:
			radius = _rng.randf_range(_arena_radius * 0.60, _arena_radius * 0.94)
		elif i < int(count * 0.55):
			angle = _rng.randf_range(-0.88, 0.88)
			radius = _rng.randf_range(minf(6.0, _arena_radius), minf(14.0, _arena_radius))
		positions[i] = Vector3(sin(angle), 0.0, -cos(angle)) * radius
		_headings[i] = atan2(-positions[i].x, -positions[i].z)
		_client_targets[i] = positions[i]
		_client_headings[i] = _headings[i]
	if _view != null:
		remove_child(_view)
		_view.queue_free()
	_view = EnemyView.new()
	add_child(_view)
	_view.setup(count, _arena_radius, _armor_interval)
	refresh()


func _living_reset(count: int) -> void:
	positions.resize(count)
	_next_positions.resize(count)
	_velocities.resize(count)
	_velocities.fill(Vector3.ZERO)
	_client_targets.resize(count)
	_client_headings.resize(count)
	alive.resize(count)
	alive.fill(1)
	health.resize(count)
	heavy.resize(count)
	variant.resize(count)
	life_ids.resize(count)
	_next_life_id = 0
	for i in count:
		heavy[i] = int(i % _armor_interval == _armor_interval - 1)
		variant[i] = VARIANT_ARMORED if heavy[i] != 0 else VARIANT_GRUNT
		health[i] = variant_max_health(variant[i])
		life_ids[i] = _next_life_id
		_next_life_id += 1
	living = count
	_respawn.resize(count)
	_respawn.fill(0.0)
	_headings.resize(count)
	_recoil.resize(count)
	_push.resize(count)
	_stun.resize(count)
	_stun.fill(0.0)
	_force_only.resize(count)
	_force_only.fill(0)
	_slam_timer.resize(count)
	_slam_timer.fill(0.0)
	_slam_lock.resize(count)
	_slam_lock.fill(Vector3.ZERO)
	_slam_cd.resize(count)
	_slam_cd.fill(0.0)
	_slam_hit.resize(count)
	_slam_hit.fill(0)
	_contact_timer.resize(count)
	_contact_timer.fill(-1.0)
	_cell_links.resize(count)
	_contact_wait = 0.0
	_second_contact_wait = 0.0
	second_damage = 0
	_elapsed = 0.0


func step(delta: float, first: Vector3, vulnerable: bool, second := Vector3.INF,
		second_vulnerable := false, second_active := true, first_active := true) -> int:
	_elapsed += delta
	_contact_wait = maxf(0.0, _contact_wait - delta)
	_second_contact_wait = maxf(0.0, _second_contact_wait - delta)
	second_damage = 0
	_slam_hit.fill(0)
	second_active = second_active and second.is_finite()
	first.y = 0.0
	second.y = 0.0
	_tick_respawns(delta)
	_build_grid()

	var damage := 0
	var move_weight := 1.0 - exp(-delta / MOVE_RESPONSE)
	var turn_weight := 1.0 - exp(-delta / TURN_RESPONSE)
	var first_floor := Land.elevation(first)
	var second_floor := Land.elevation(second)
	for i in positions.size():
		if alive[i] == 0:
			continue
		var position_i := positions[i]
		var hero := first
		var hero_floor := first_floor
		if second_active and (not first_active or position_i.distance_squared_to(second) < position_i.distance_squared_to(first)):
			hero = second
			hero_floor = second_floor
		var waypoint := Land.pursuit(position_i, hero)
		var to_hero := waypoint - position_i
		var distance := to_hero.length()
		var chase := to_hero / maxf(distance, 0.001)
		var staggered := _stun[i] > 0.000001
		# A hero directly below a ledge must leave room for the enemy to step off it.
		var same_level := absf(Land.elevation(position_i) - hero_floor) < CONTACT_HEIGHT
		var slamming := false
		if variant[i] == VARIANT_ELITE:
			slamming = _elite_slam(i, delta, hero, distance, same_level)
		var dojo_winding := false
		if dojo_contacts:
			if _contact_timer[i] >= 0.0:
				if staggered or slamming or not first_active or not _touches(position_i, first):
					_contact_timer[i] = -1.0
				else:
					dojo_winding = true
			elif not staggered and not slamming and first_active and _contact_wait <= DOJO_CONTACT_WINDUP and _touches(position_i, first):
				_contact_timer[i] = 0.0
				dojo_winding = true
		var immobile := staggered or slamming or dojo_winding
		var movement: Vector3
		if staggered and (not slamming or _force_only[i] != 0):
			var start := _stun[i] / HIT_STUN
			_stun[i] = maxf(0.0, _stun[i] - delta)
			var finish := _stun[i] / HIT_STUN
			movement = _recoil[i] * _push[i] * (start * start - finish * finish)
			if _stun[i] <= 0.0:
				_force_only[i] = 0
		elif slamming:
			_stun[i] = maxf(0.0, _stun[i] - delta)
			if _stun[i] <= 0.0:
				_force_only[i] = 0
			_velocities[i] = _velocities[i].lerp(Vector3.ZERO, move_weight)
			movement = Vector3.ZERO
		elif dojo_winding:
			_velocities[i] = _velocities[i].lerp(Vector3.ZERO, move_weight)
			movement = Vector3.ZERO
		else:
			var approach := clampf((distance - HERO_CLEARANCE) / 0.48, 0.0, 1.0) if waypoint == hero and same_level else 1.0
			var steering := (chase * approach + _separation(i, position_i) * 1.45).limit_length(1.0)
			var pace := 0.87 + float(i % 11) * 0.026
			match variant[i]:
				VARIANT_ARMORED: pace *= 0.86
				VARIANT_RUNNER: pace *= 1.45
				VARIANT_ELITE: pace *= 0.70
			var speed_scale: float = 1.0
			if slow_radius > 0.0 and slow_fraction > 0.0 and not slow_centers.is_empty():
				var slow_r2: float = slow_radius * slow_radius
				for c in slow_centers.size():
					var center: Vector3 = slow_centers[c]
					var dx: float = position_i.x - center.x
					var dz: float = position_i.z - center.z
					if dx * dx + dz * dz <= slow_r2:
						speed_scale = 1.0 - clampf(slow_fraction, 0.0, 1.0)
						break
			var intended := steering * (_speed * pace * speed_scale)
			var previous := _velocities[i]
			_velocities[i] = previous.lerp(intended, move_weight)
			# Integrate the same exponential transition regardless of physics step length.
			movement = intended * delta + (previous - intended) * (MOVE_RESPONSE * move_weight)
		var next := position_i + movement
		if next.length_squared() > _arena_radius * _arena_radius:
			var normal := next.normalized()
			next = normal * _arena_radius
			_velocities[i] -= normal * maxf(0.0, _velocities[i].dot(normal))
		var from_hero := next - hero
		if same_level and from_hero.length_squared() < HERO_CLEARANCE * HERO_CLEARANCE:
			var outward := from_hero.normalized()
			if outward.is_zero_approx():
				outward = -chase if distance > 0.001 else Vector3.RIGHT.rotated(Vector3.UP, float(i) * 2.4)
			next = hero + outward * HERO_CLEARANCE
			if next.length_squared() > _arena_radius * _arena_radius:
				var wall_slide := hero.normalized().cross(Vector3.UP)
				if outward.dot(wall_slide) < 0.0:
					wall_slide = -wall_slide
				next = (hero + wall_slide * (HERO_CLEARANCE + 0.002)).limit_length(_arena_radius)
			var normal := (next - hero).normalized()
			_velocities[i] -= normal * minf(0.0, _velocities[i].dot(normal))
		next = Land.slide(position_i, next)
		_next_positions[i] = next
		if not immobile and distance > 0.15:
			_headings[i] = lerp_angle(_headings[i], atan2(chase.x, chase.z), turn_weight)
		if dojo_contacts:
			if not staggered and not slamming:
				if not first_active or not _touches(next, first):
					_contact_timer[i] = -1.0
				elif _contact_timer[i] >= 0.0:
					var windup: float = minf(_contact_timer[i] + delta, DOJO_CONTACT_WINDUP)
					_contact_timer[i] = windup
					if windup >= DOJO_CONTACT_WINDUP - 0.000001:
						_contact_timer[i] = -1.0
						if vulnerable and _contact_wait <= 0.0:
							_contact_wait = CONTACT_COOLDOWN
							damage = 7
			else:
				_contact_timer[i] = -1.0
		elif not immobile:
			if first_active and vulnerable and _contact_wait <= 0.0 and _touches(next, first):
				damage = 7
				_contact_wait = CONTACT_COOLDOWN
			if second_active and second_vulnerable and _second_contact_wait <= 0.0 and _touches(next, second):
				second_damage = 7
				_second_contact_wait = CONTACT_COOLDOWN

	for i in positions.size():
		if alive[i] != 0:
			positions[i] = _next_positions[i]
	refresh()
	return damage


# Advance one elite's ground-slam state. Returns true while the elite is
# immobile (winding up or recovering) so it neither moves nor deals contact
# damage during the cast.
func _elite_slam(i: int, delta: float, hero: Vector3, distance: float, same_level: bool) -> bool:
	_slam_cd[i] = maxf(0.0, _slam_cd[i] - delta)
	var t := _slam_timer[i]
	if t > 0.0:
		var before := t
		_slam_timer[i] = t + delta
		if before <= SLAM_WINDUP and _slam_timer[i] > SLAM_WINDUP:
			_slam_hit[i] = 1
		if _slam_timer[i] >= SLAM_WINDUP + SLAM_RECOVERY:
			_slam_timer[i] = 0.0
			_slam_lock[i] = Vector3.ZERO
		return true
	if same_level and distance <= SLAM_RANGE and _slam_cd[i] <= 0.0:
		_slam_timer[i] = delta
		_slam_lock[i] = Vector3(hero.x, 0.0, hero.z)
		_slam_cd[i] = SLAM_COOLDOWN
		if i < _contact_timer.size():
			_contact_timer[i] = -1.0
		return true
	return false


func _touches(p: Vector3, hero: Vector3) -> bool:
	return p.distance_squared_to(hero) <= CONTACT_RADIUS * CONTACT_RADIUS and absf(Land.elevation(p) - Land.elevation(hero)) < CONTACT_HEIGHT


func contact_progress(i: int) -> float:
	if i < 0 or i >= _contact_timer.size():
		return 0.0
	var timer: float = _contact_timer[i]
	if timer < 0.0:
		return 0.0
	return clampf(timer / DOJO_CONTACT_WINDUP, 0.0, 1.0)


func knockback(i: int, direction: Vector3, distance: float) -> void:
	if i < 0 or i >= alive.size() or alive[i] == 0 or distance <= 0.0:
		return
	_apply_recoil(i, direction, distance, true)


func _apply_recoil(i: int, direction: Vector3, distance: float, force_only: bool = false) -> void:
	_recoil[i] = _hit_direction(i, direction)
	_velocities[i] = Vector3.ZERO
	_headings[i] = atan2(-_recoil[i].x, -_recoil[i].z)
	_push[i] = maxf(0.0, distance) * _push_scale(i)
	_stun[i] = HIT_STUN
	_force_only[i] = 1 if force_only else 0
	if i < _contact_timer.size():
		_contact_timer[i] = -1.0


func hit(i: int, direction: Vector3, damage: int, push: float) -> bool:
	if i < 0 or i >= alive.size() or alive[i] == 0 or damage <= 0:
		return false
	health[i] = maxi(0, health[i] - damage)
	if health[i] == 0:
		kill(i, direction)
		return true
	_apply_recoil(i, direction, push, false)
	return false


func kill(i: int, direction: Vector3) -> void:
	if i < 0 or i >= alive.size() or alive[i] == 0:
		return
	alive[i] = 0
	health[i] = 0
	living -= 1
	_respawn[i] = respawn_time * (1.0 - respawn_jitter * _rng.randf())
	_stun[i] = 0.0
	_force_only[i] = 0
	_slam_timer[i] = 0.0
	_slam_cd[i] = 0.0
	_slam_lock[i] = Vector3.ZERO
	if i < _contact_timer.size():
		_contact_timer[i] = -1.0
	_recoil[i] = _hit_direction(i, direction)
	_headings[i] = atan2(-_recoil[i].x, -_recoil[i].z)


func _hit_direction(i: int, direction: Vector3) -> Vector3:
	direction.y = 0.0
	return direction.normalized() if direction.length_squared() > 0.00001 else Vector3(-sin(_headings[i]), 0.0, -cos(_headings[i]))


func set_pose(i: int, pos: Vector3) -> void:
	if i >= 0 and i < positions.size():
		positions[i] = Vector3(pos.x, 0.0, pos.z)
		_velocities[i] = Vector3.ZERO


# Position an enemy and face it toward the arena centre (used for staged demos).
func place(i: int, pos: Vector3) -> void:
	if i < 0 or i >= positions.size():
		return
	set_pose(i, pos)
	_headings[i] = atan2(-pos.x, -pos.z)
	_client_headings[i] = _headings[i]
	_client_targets[i] = positions[i]


func variant_max_health(v: int) -> int:
	match v:
		VARIANT_RUNNER: return RUNNER_HP
		VARIANT_ELITE: return elite_hp_override if elite_hp_override > 0 else ELITE_HP
		VARIANT_ARMORED: return T.HEAVY_HP
		_: return T.GRUNT_HP


# Correct maximum HP for a slot, including elites and runners.
func max_health_at(i: int) -> int:
	if i < 0 or i >= variant.size():
		return T.GRUNT_HP
	return variant_max_health(variant[i])


# Representative on-screen scale for a slot; used by HP bars later.
func visual_scale_at(i: int) -> float:
	if i < 0 or i >= variant.size():
		return 1.0
	match variant[i]:
		VARIANT_RUNNER: return 0.72
		VARIANT_ELITE: return 1.9
		VARIANT_ARMORED: return 1.25
		_: return 1.0


func is_elite(i: int) -> bool:
	return i >= 0 and i < variant.size() and variant[i] == VARIANT_ELITE


func slam_time(i: int) -> float:
	return _slam_timer[i] if i >= 0 and i < _slam_timer.size() else 0.0


func slam_position(i: int) -> Vector3:
	return _slam_lock[i] if i >= 0 and i < _slam_lock.size() else Vector3.ZERO


func slam_hit_at(i: int) -> bool:
	return i >= 0 and i < _slam_hit.size() and _slam_hit[i] != 0


# Reassign a slot's variant, keeping heavy/health and slam state consistent.
func set_variant(i: int, v: int) -> void:
	if i < 0 or i >= variant.size():
		return
	variant[i] = v
	heavy[i] = int(v == VARIANT_ARMORED or v == VARIANT_ELITE)
	health[i] = variant_max_health(v)
	_slam_timer[i] = 0.0
	_slam_cd[i] = 0.0
	_slam_lock[i] = Vector3.ZERO
	_slam_hit[i] = 0
	_force_only[i] = 0
	if i < _contact_timer.size():
		_contact_timer[i] = -1.0


func _push_scale(i: int) -> float:
	return 0.35 if variant[i] == VARIANT_ELITE else 1.0


func refresh() -> void:
	if _view != null:
		_view.render(positions, alive, health, _headings, _respawn, _recoil, _stun,
			_elapsed, maxf(respawn_time, DEATH_ANIMATION), DEATH_ANIMATION, HIT_STUN, variant)


func clear_arena() -> void:
	_respawns_enabled = false
	living = 0
	alive.fill(0)
	health.fill(0)
	_respawn.fill(0.0)
	_stun.fill(0.0)
	_force_only.fill(0)
	_contact_timer.fill(-1.0)
	hide()

func rest(dt: float) -> void:
	_elapsed += dt
	_tick_respawns(dt)
	refresh()

func pack_chunk(start: int, limit: int) -> PackedByteArray:
	var data := PackedByteArray()
	if start < 0 or start >= positions.size() or limit <= 0:
		return data
	var count := mini(limit, positions.size() - start)
	data.resize(count * ENEMY_BYTES)
	for slot in count:
		var i := start + slot
		var offset := slot * ENEMY_BYTES
		var point := positions[i]
		data.encode_s16(offset, roundi(clampf(point.x / _arena_radius, -1.0, 1.0) * 32767.0))
		data.encode_s16(offset + 2, roundi(clampf(point.z / _arena_radius, -1.0, 1.0) * 32767.0))
		data[offset + 4] = _encode_angle(_headings[i])
		data.encode_u16(offset + 5, (mini(health[i], 32767) << 1) | int(alive[i] != 0))
		var timer := _stun[i] / HIT_STUN if alive[i] else _respawn[i] / maxf(respawn_time, 0.001)
		data[offset + 7] = roundi(clampf(timer, 0.0, 1.0) * 255.0)
		data[offset + 8] = _encode_angle(atan2(_recoil[i].x, _recoil[i].z))
	return data


func apply_chunk(start: int, data: PackedByteArray) -> void:
	if start < 0 or start >= positions.size() or data.size() % ENEMY_BYTES != 0:
		return
	var count := mini(floori(data.size() / float(ENEMY_BYTES)), positions.size() - start)
	for slot in count:
		var i := start + slot
		var offset := slot * ENEMY_BYTES
		var target := Vector3(data.decode_s16(offset), 0.0, data.decode_s16(offset + 2)) * (_arena_radius / 32767.0)
		var heading := _decode_angle(data[offset + 4])
		var state := data.decode_u16(offset + 5)
		var next_alive := state & 1
		var next_health := state >> 1
		var timer := float(data[offset + 7]) / 255.0
		var recoil_angle := _decode_angle(data[offset + 8])
		_client_targets[i] = target
		_client_headings[i] = heading
		if next_alive:
			if not alive[i]:
				positions[i] = target
				_headings[i] = heading
			_stun[i] = timer * HIT_STUN if not alive[i] or next_health < health[i] else minf(_stun[i], timer * HIT_STUN)
			_respawn[i] = 0.0
		else:
			if alive[i]:
				positions[i] = target
				_headings[i] = heading
				_respawn[i] = timer * respawn_time
			else:
				_respawn[i] = minf(_respawn[i], timer * respawn_time)
			_stun[i] = 0.0
		_recoil[i] = Vector3(sin(recoil_angle), 0.0, cos(recoil_angle))
		alive[i] = next_alive
		health[i] = next_health


func client_step(dt: float) -> void:
	_elapsed += dt
	var weight := 1.0 - exp(-dt / 0.075)
	for i in positions.size():
		if alive[i]:
			positions[i] = positions[i].lerp(_client_targets[i], weight)
			_headings[i] = lerp_angle(_headings[i], _client_headings[i], weight)
			_stun[i] = maxf(0.0, _stun[i] - dt)
		else:
			_respawn[i] = maxf(0.0, _respawn[i] - dt)
	refresh()


func _encode_angle(angle: float) -> int:
	return roundi(fposmod(angle, TAU) * (256.0 / TAU)) & 255


func _decode_angle(value: int) -> float:
	return float(value) * (TAU / 256.0)


func _tick_respawns(delta: float) -> void:
	for i in positions.size():
		if alive[i] != 0:
			continue
		_respawn[i] = maxf(0.0, _respawn[i] - delta)
		if _respawn[i] > 0.0 or not _respawns_enabled:
			continue
		var angle := _rng.randf_range(-PI, PI)
		var radius := _arena_radius * _rng.randf_range(respawn_inner, respawn_outer)
		positions[i] = Vector3(sin(angle), 0.0, -cos(angle)) * radius
		_velocities[i] = Vector3.ZERO
		_headings[i] = atan2(-positions[i].x, -positions[i].z)
		health[i] = max_health_at(i)
		life_ids[i] = _next_life_id
		_next_life_id += 1
		_slam_timer[i] = 0.0
		_slam_cd[i] = 0.0
		_slam_lock[i] = Vector3.ZERO
		_force_only[i] = 0
		if i < _contact_timer.size():
			_contact_timer[i] = -1.0
		alive[i] = 1
		living += 1


func _cell_coord(value: float) -> int:
	return clampi(floori((value + _arena_radius) / CELL_SIZE), 0, _grid_side - 1)


func _build_grid() -> void:
	_cell_heads.fill(-1)
	for i in positions.size():
		if alive[i] == 0:
			continue
		var point := positions[i]
		var cell := _cell_coord(point.z) * _grid_side + _cell_coord(point.x)
		_cell_links[i] = _cell_heads[cell]
		_cell_heads[cell] = i


func _separation(i: int, point: Vector3) -> Vector3:
	var gx := _cell_coord(point.x)
	var gz := _cell_coord(point.z)
	var force := Vector3.ZERO
	for z in range(maxi(0, gz - 1), mini(_grid_side, gz + 2)):
		for x in range(maxi(0, gx - 1), mini(_grid_side, gx + 2)):
			var other := _cell_heads[z * _grid_side + x]
			var scanned := 0
			while other != -1 and scanned < MAX_CELL_SCAN:
				if other != i:
					var offset := point - positions[other]
					var distance_squared := offset.length_squared()
					if distance_squared < 0.00001:
						var side := 1.0 if i > other else -1.0
						force += Vector3(side, 0.0, 0.3 * side)
					elif distance_squared < SEPARATION_RADIUS * SEPARATION_RADIUS:
						var distance := sqrt(distance_squared)
						force += offset * ((1.0 - distance / SEPARATION_RADIUS) / distance)
				other = _cell_links[other]
				scanned += 1
	return force.limit_length(1.35)
