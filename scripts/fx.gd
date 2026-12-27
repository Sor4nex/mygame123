extends Node3D
## Pooled combat effects. Positions received from combat are in world space.

const SHARD_LIMIT := 720
const SPARK_LIMIT := 576
const RING_LIMIT := 128
const WAVE_LIMIT := 16
const BLADE_LIMIT := 72
const ROCK_LIMIT := 48
const RIBBON_LIMIT := 12
const FRACTURE_LIMIT := 6
const T := preload("res://scripts/tuning.gd")
const WAVE_START_RADIUS := T.REACH
const WAVE_HALF_ANGLE := T.ANGLE * 0.5
const TURQUOISE := Color(0.13, 0.96, 0.83)
const ICE := Color(0.62, 1.0, 0.94)
const GOLD := Color(1.0, 0.79, 0.30)
const AMBER := Color(1.0, 0.36, 0.07)
const SLATE := Color(0.23, 0.27, 0.36)

const PARTICLE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
varying vec4 tint;

void vertex() {
	tint = INSTANCE_CUSTOM;
}

void fragment() {
	ALBEDO = tint.rgb;
	EMISSION = tint.rgb * 0.62;
	ALPHA = tint.a;
}
"""

const RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform bool arc = false;
uniform float brightness = 1.0;
varying vec4 tint;

void vertex() {
	tint = INSTANCE_CUSTOM;
}

void fragment() {
	float edge = smoothstep(0.0, 0.2, UV.y) * (1.0 - smoothstep(0.91, 1.0, UV.y));
	float crest = 1.0 - smoothstep(0.018, 0.13, abs(UV.y - 0.84));
	float echo = 1.0 - smoothstep(0.01, 0.055, abs(UV.y - 0.32));
	float profile = edge * (0.25 + 0.68 * crest + 0.18 * echo);
	if (arc) {
		profile *= smoothstep(0.0, 0.1, UV.x) * (1.0 - smoothstep(0.9, 1.0, UV.x));
		profile *= 0.81 + 0.19 * cos(UV.x * 67.0 + UV.y * 8.0);
	}
	ALBEDO = mix(tint.rgb, vec3(1.0, 0.97, 0.81), crest * 0.45);
	EMISSION = ALBEDO * (0.9 + crest * 2.4);
	ALPHA = tint.a * profile * (arc ? 1.3 : 0.48) * brightness;
}
"""

const RIBBON_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform bool shimmer = false;
varying vec4 tint;

void vertex() {
	tint = INSTANCE_CUSTOM;
}

void fragment() {
	float across = 1.0 - smoothstep(0.0, 0.5, abs(UV.y - 0.5));
	float along = smoothstep(0.0, 0.21, UV.x) * (1.0 - smoothstep(0.79, 1.0, UV.x));
	float glint = shimmer ? 0.73 + 0.27 * sin(UV.x * 32.0 - TIME * 76.0) : 1.0;
	ALBEDO = tint.rgb;
	EMISSION = tint.rgb * 0.49;
	ALPHA = tint.a * across * along * glint;
}
"""

const ROCK_SHADER := """
shader_type spatial;
render_mode cull_disabled;
varying vec3 tint;

void vertex() {
	tint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.91;
}
"""


class Particle:
	var origin: Vector3
	var velocity: Vector3
	var axis: Vector3
	var tint: Color
	var life: float
	var age: float
	var size: float


class Pulse:
	var origin: Vector3
	var tint: Color
	var life: float
	var age: float
	var start_radius: float
	var end_radius: float
	var yaw: float
	var spin: float
	var width: float


class ParticlePool:
	var slots: Array[Particle] = []
	var mesh: MultiMesh
	var count := 0
	var replace_at := 0

	func _init(capacity: int, batch: MultiMesh) -> void:
		mesh = batch
		for i in range(capacity):
			slots.append(Particle.new())

	func acquire() -> Particle:
		if count < slots.size():
			var slot := slots[count]
			count += 1
			return slot
		var slot := slots[replace_at]
		replace_at = (replace_at + 1) % slots.size()
		return slot

	func discard(index: int) -> void:
		count -= 1
		var expired := slots[index]
		slots[index] = slots[count]
		slots[count] = expired


class PulsePool:
	var slots: Array[Pulse] = []
	var mesh: MultiMesh
	var count := 0
	var replace_at := 0

	func _init(capacity: int, batch: MultiMesh) -> void:
		mesh = batch
		for i in range(capacity):
			slots.append(Pulse.new())

	func acquire() -> Pulse:
		if count < slots.size():
			var slot := slots[count]
			count += 1
			return slot
		var slot := slots[replace_at]
		replace_at = (replace_at + 1) % slots.size()
		return slot

	func discard(index: int) -> void:
		count -= 1
		var expired := slots[index]
		slots[index] = slots[count]
		slots[count] = expired


var _shards: ParticlePool
var _sparks: ParticlePool
var _rings: PulsePool
var _waves: PulsePool
var _blades: PulsePool
var _ribbons: PulsePool
var _fractures: PulsePool
var _rocks: ParticlePool
var _recent := {}
var _time := 0.0


func setup() -> void:
	if _shards != null:
		return
	var shard_mesh := PrismMesh.new()
	shard_mesh.size = Vector3(0.57, 1.0, 0.43)
	shard_mesh.material = _material(PARTICLE_SHADER)
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(1.0, 1.0, 1.0)
	spark_mesh.material = shard_mesh.material
	_shards = ParticlePool.new(SHARD_LIMIT, _batch(shard_mesh, SHARD_LIMIT, "Shards"))
	_sparks = ParticlePool.new(SPARK_LIMIT, _batch(spark_mesh, SPARK_LIMIT, "Sparks"))
	_rings = PulsePool.new(RING_LIMIT, _batch(_band(360.0, 56, 0.81, false), RING_LIMIT, "Rings"))
	_waves = PulsePool.new(WAVE_LIMIT, _batch(
		_band(WAVE_HALF_ANGLE * 2.0, 48, 0.87, true, true), WAVE_LIMIT, "Crescents"))
	var blades := _band(105.0, 28, 0.77, true)
	(blades.surface_get_material(0) as ShaderMaterial).set_shader_parameter("brightness", 0.72)
	_blades = PulsePool.new(BLADE_LIMIT, _batch(blades, BLADE_LIMIT, "Blades"))
	_ribbons = PulsePool.new(RIBBON_LIMIT, _batch(_ribbon(), RIBBON_LIMIT, "Dash ribbons"))
	_fractures = PulsePool.new(FRACTURE_LIMIT, _batch(_fracture(), FRACTURE_LIMIT, "Fractures"))
	var rock_mesh := PrismMesh.new()
	rock_mesh.size = Vector3(1.0, 0.72, 0.86)
	rock_mesh.material = _material(ROCK_SHADER)
	_rocks = ParticlePool.new(ROCK_LIMIT, _batch(rock_mesh, ROCK_LIMIT, "Stone debris"))


func step(delta: float) -> void:
	if _shards == null:
		return
	_time += delta
	_step_particles(_shards, delta, false)
	_step_particles(_sparks, delta, true)
	_step_particles(_rocks, delta, false, true)
	_step_pulses(_rings, delta, false)
	_step_pulses(_waves, delta, true)
	_step_pulses(_blades, delta, false)
	_step_pulses(_ribbons, delta, true)
	_step_pulses(_fractures, delta, false)


func burst(pos: Vector3, dir: Vector3, empowered: bool) -> void:
	var origin := to_local(pos)
	var forward := _flat_direction(dir)
	var accent := GOLD if empowered else TURQUOISE
	var hot := AMBER if empowered else ICE
	if not empowered:
		_add_pulse(_rings, origin + Vector3.UP * 0.034, 0.28, 1.28, 0.22, accent, 0.0, 0.62)
	for i in range(3 if empowered else 7):
		var velocity := _spray(2.2, 5.3, 1.8, 4.8) + forward * 2.1
		_add_particle(_shards, origin + Vector3.UP * randf_range(0.40, 0.95),
			velocity, accent if i % 3 != 0 else hot,
			randf_range(0.26, 0.55), randf_range(0.08, 0.22))
	for i in range(5):
		_add_particle(_sparks, origin + Vector3.UP * 0.67,
			_spray(3.0, 8.4, 0.9, 3.0) + forward * 2.7,
			hot, randf_range(0.13, 0.30), randf_range(0.017, 0.031))


func explosion(pos: Vector3, radius: float, generation: int) -> void:
	# Many overlapping blasts still deal damage. Only the first in a small
	# patch gets a full ring and secondary spray within each 120 ms window.
	var cell := Vector2i(floori(pos.x / 2.4), floori(pos.z / 2.4))
	if radius <= 0.0 or _time < float(_recent.get(cell, -1.0)):
		return
	_recent[cell] = _time + 0.12
	var origin := to_local(pos)
	var accent := GOLD.lerp(AMBER, clampf(float(generation) * 0.16, 0.0, 0.65))
	_add_pulse(_rings, origin + Vector3.UP * 0.064, radius * 0.17, radius, 0.37, accent, 0.0, 0.98)
	_add_pulse(_rings, origin + Vector3.UP * 0.054, radius * 0.08, radius * 0.69,
		0.26, TURQUOISE, 0.0, 0.68)
	for i in range(9):
		_add_particle(_shards, origin + Vector3.UP * 0.19, _spray(2.1, 6.8, 2.6, 6.6),
			accent if i % 3 != 0 else TURQUOISE, randf_range(0.29, 0.55),
			randf_range(0.11, 0.27))
	for i in range(9):
		_add_particle(_sparks, origin + Vector3.UP * 0.27, _spray(4.0, 11.0, 1.0, 5.0),
			GOLD, randf_range(0.17, 0.36), randf_range(0.015, 0.039))


func wound(pos: Vector3, dir: Vector3) -> void:
	var forward := _flat_direction(dir)
	var origin := to_local(pos) - forward * 0.19 + Vector3.UP * 0.77
	var yaw := atan2(-forward.x, -forward.z)
	_add_pulse(_blades, origin, 0.23, 0.78, 0.13, ICE, yaw, 0.67, 3.8)
	for i in range(4):
		var spray := _spray(1.0, 3.8, 0.6, 2.7) + forward * 2.1
		_add_particle(_sparks, origin, spray, GOLD if i == 0 else ICE,
			randf_range(0.09, 0.16), randf_range(0.022, 0.035))


func dash(pos: Vector3, dir: Vector3, distance: float) -> void:
	if distance <= 0.0:
		return
	var origin := to_local(pos)
	var forward := _flat_direction(dir)
	var right := forward.cross(Vector3.UP)
	var yaw := atan2(-forward.x, -forward.z)
	for i in range(5):
		var lateral := float(i - 2) * 0.18
		var height := 0.18 + (1.0 - absf(float(i - 2)) * 0.34) * 0.75
		var start := origin + right * lateral + Vector3.UP * height - forward * 0.30
		var tint := GOLD if i == 2 else TURQUOISE
		var strength := 0.76 if i == 2 else 0.61
		_add_pulse(_ribbons, start, 0.08, distance + 0.30, T.DASH_TIME, tint,
			yaw, strength, 0.0, 0.34 / distance)
	for i in range(9):
		var offset := forward * (distance * 0.56 * randf()) + right * randf_range(-0.49, 0.49)
		var at := origin + offset + Vector3.UP * randf_range(0.15, 0.78)
		_add_particle(_sparks, at, -forward * randf_range(3.0, 7.0) + Vector3.UP,
			ICE, randf_range(0.11, 0.21), randf_range(0.017, 0.030))


func jump(pos: Vector3) -> void:
	var origin := to_local(pos)
	_add_pulse(_rings, origin + Vector3.UP * 0.055, 0.28, 1.85, 0.29, TURQUOISE, 0.0, 0.86)
	_add_pulse(_rings, origin + Vector3.UP * 0.19, 0.42, 1.20, 0.18, GOLD, 0.0, 0.60)
	for i in range(12):
		var angle := float(i) * TAU / 12.0
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		_add_particle(_sparks, origin + radial * 0.43 + Vector3.UP * 0.12,
			radial * randf_range(1.0, 3.0) + Vector3.UP * randf_range(4.0, 7.5),
			GOLD if i % 4 == 0 else ICE, randf_range(0.14, 0.28), randf_range(0.018, 0.031))


func ring(pos: Vector3, radius: float, slam: bool) -> void:
	if radius <= 0.0:
		return
	var origin := to_local(pos)
	var accent := GOLD if slam else TURQUOISE
	var duration := 0.36 if slam else 0.25
	_add_pulse(_rings, origin + Vector3.UP * 0.065, radius * 0.31, radius,
		duration, accent, 0.0, 0.92)
	_add_pulse(_rings, origin + Vector3.UP * 0.049, radius * 0.13, radius * 0.83,
		duration * 0.95, AMBER if slam else ICE, 0.0, 0.57)
	if slam:
		_add_pulse(_fractures, origin + Vector3.UP * 0.035, radius * 0.60, radius * 0.94,
			0.53, AMBER, randf() * TAU, 0.80)
		_add_pulse(_rings, origin + Vector3.UP * 0.38, 0.52, radius * 0.38,
			0.18, GOLD, 0.0, 0.78)
		for i in range(19):
			var angle := float(i) * TAU / 19.0
			var radial := Vector3(cos(angle), 0.0, sin(angle))
			var debris_at := origin + radial * radius * randf_range(0.10, 0.50) + Vector3.UP * 0.15
			var velocity := radial * randf_range(2.2, 6.3) + Vector3.UP * randf_range(3.2, 6.1)
			_add_particle(_rocks, debris_at, velocity, SLATE.lerp(GOLD, randf_range(0.0, 0.16)),
				randf_range(0.40, 0.67), randf_range(0.24, 0.52))
	else:
		for i in range(4):
			var yaw := float(i) * TAU / 4.0
			_add_pulse(_blades, origin + Vector3.UP * 0.57, radius * 0.55, radius,
				0.25, TURQUOISE, yaw, 0.94, 8.0)
			_add_pulse(_blades, origin + Vector3.UP * 0.69, radius * 0.46, radius * 0.88,
				0.21, GOLD, yaw - 0.38, 0.65, 8.0)
	for i in range(20 if slam else 13):
		var angle := randf() * TAU
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		_add_particle(_sparks, origin + outward * randf_range(0.12, 0.43) * radius + Vector3.UP * 0.11,
			outward * randf_range(radius, radius * 2.6) + Vector3.UP * randf_range(0.9, 4.6),
			accent, randf_range(0.16, 0.36), randf_range(0.018, 0.032))


func wave(pos: Vector3, dir: Vector3, radius: float, progress: float) -> void:
	if progress <= 0.0 or radius <= 0.0:
		return
	var origin := to_local(pos) + Vector3.UP * 0.58
	var forward := _flat_direction(dir)
	var yaw := atan2(-forward.x, -forward.z)
	var start_radius := minf(radius, WAVE_START_RADIUS)
	_add_pulse(_waves, origin, start_radius, radius, progress, TURQUOISE, yaw, 1.0)
	_add_pulse(_waves, origin + Vector3.UP * 0.017, start_radius * 0.91, radius * 0.91,
		progress, GOLD, yaw, 0.58)


func _step_particles(pool: ParticlePool, delta: float, streak: bool, rock := false) -> void:
	var index := 0
	var gravity := 9.0 if streak else 13.0
	while index < pool.count:
		var particle := pool.slots[index]
		particle.age += delta
		if particle.age >= particle.life:
			pool.discard(index)
			continue
		var age := particle.age
		var remaining := 1.0 - age / particle.life
		var location := particle.origin + particle.velocity * age
		location.y -= 0.5 * gravity * age * age
		var cutoff := particle.origin.y - (0.25 if rock else 1.0)
		if location.y < cutoff:
			pool.discard(index)
			continue
		var size := particle.size * (0.44 + 0.56 * remaining)
		if rock:
			size *= smoothstep(0.0, 0.34, remaining)
		var orientation: Basis
		if streak:
			var heading := (particle.velocity - Vector3.UP * gravity * age).normalized()
			if heading.length_squared() < 0.01:
				heading = Vector3.UP
			var reference := Vector3.UP if absf(heading.y) < 0.96 else Vector3.RIGHT
			var right := heading.cross(reference).normalized()
			orientation = Basis(right * size, heading * size * (4.0 + 5.0 * remaining),
				right.cross(heading) * size)
		else:
			orientation = Basis(particle.axis, age * 10.0).scaled(Vector3.ONE * size)
		var tint := particle.tint
		tint.a = smoothstep(0.0, 0.68, remaining) * (0.82 if streak else 0.87)
		pool.mesh.set_instance_transform(index, Transform3D(orientation, location))
		pool.mesh.set_instance_custom_data(index, tint)
		index += 1
	_set_visible(pool.mesh, pool.count)


func _step_pulses(pool: PulsePool, delta: float, is_wave: bool) -> void:
	var index := 0
	while index < pool.count:
		var pulse := pool.slots[index]
		pulse.age += delta
		if pulse.age >= pulse.life:
			pool.discard(index)
			continue
		var progress := pulse.age / pulse.life
		var expansion := progress if is_wave else (1.0 - pow(1.0 - progress, 2.0))
		var radius := lerpf(pulse.start_radius, pulse.end_radius, expansion)
		var orientation := Basis(Vector3.UP, pulse.yaw + pulse.spin * pulse.age)
		orientation = orientation.scaled_local(Vector3(radius * pulse.width, 1.0, radius))
		var tint := pulse.tint
		tint.a *= 1.0 - smoothstep(0.82 if is_wave else 0.13, 1.0, progress)
		pool.mesh.set_instance_transform(index, Transform3D(orientation, pulse.origin))
		pool.mesh.set_instance_custom_data(index, tint)
		index += 1
	_set_visible(pool.mesh, pool.count)


func _add_particle(pool: ParticlePool, origin: Vector3, velocity: Vector3, tint: Color,
		life: float, size: float) -> void:
	var particle := pool.acquire()
	particle.origin = origin
	particle.velocity = velocity
	particle.axis = Vector3(randf_range(-1.0, 1.0), randf_range(0.4, 1.0),
		randf_range(-1.0, 1.0)).normalized()
	particle.tint = tint
	particle.life = life
	particle.age = 0.0
	particle.size = size


func _add_pulse(pool: PulsePool, origin: Vector3, start_radius: float, end_radius: float,
		life: float, tint: Color, yaw: float, strength: float, spin := 0.0, width := 1.0) -> void:
	var pulse := pool.acquire()
	pulse.origin = origin
	pulse.start_radius = start_radius
	pulse.end_radius = end_radius
	pulse.life = life
	pulse.age = 0.0
	pulse.tint = Color(tint, strength)
	pulse.yaw = yaw
	pulse.spin = spin
	pulse.width = width


func _set_visible(batch: MultiMesh, instance_count: int) -> void:
	if batch.visible_instance_count != instance_count:
		batch.visible_instance_count = instance_count


func _spray(speed_min: float, speed_max: float, lift_min: float, lift_max: float) -> Vector3:
	var angle := randf() * TAU
	var speed := randf_range(speed_min, speed_max)
	return Vector3(cos(angle) * speed, randf_range(lift_min, lift_max), sin(angle) * speed)


func _flat_direction(dir: Vector3) -> Vector3:
	var local_dir := global_basis.inverse() * dir
	local_dir.y = 0.0
	if local_dir.length_squared() < 0.001:
		return Vector3.FORWARD
	return local_dir.normalized()


func _batch(mesh: Mesh, capacity: int, batch_name: String) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = capacity
	multimesh.visible_instance_count = 0
	var instance := MultiMeshInstance3D.new()
	instance.name = batch_name
	# Pooled instances spawn anywhere on the same small arena. Avoid stale
	# bounds during the first visible frame of an otherwise empty batch.
	var border := T.ARENA + T.WAVE_RADIUS * T.STRETCH + 4.0
	multimesh.custom_aabb = AABB(Vector3(-border, -3, -border), Vector3(border * 2, 14, border * 2))
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return multimesh


func _band(angle_degrees: float, segments: int, inner: float, arc: bool, wave_shape := false) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in range(segments + 1):
		var sector := float(i) / float(segments)
		var angle := deg_to_rad((sector - 0.5) * angle_degrees)
		var direction := Vector3(sin(angle), 0.0, -cos(angle))
		if wave_shape:
			direction *= T.reach_scale(angle)
		var tip_width := smoothstep(0.0, 0.17, minf(sector, 1.0 - sector)) if arc else 1.0
		vertices.append(direction * lerpf(1.0, inner, 0.25 + 0.75 * tip_width))
		vertices.append(direction)
		uvs.append(Vector2(sector, 0.0))
		uvs.append(Vector2(sector, 1.0))
		if i < segments:
			var index := i * 2
			indices.append_array(PackedInt32Array([index, index + 1, index + 2,
				index + 1, index + 3, index + 2]))
	var surface: Array = []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = vertices
	surface[Mesh.ARRAY_TEX_UV] = uvs
	surface[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	var material := _material(RING_SHADER)
	material.set_shader_parameter("arc", arc)
	mesh.surface_set_material(0, material)
	return mesh


func _ribbon() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_strip_segment(surface, Vector3.ZERO, Vector3.FORWARD, 0.19, 0.12, 0.0, 1.0)
	var material := _material(RIBBON_SHADER)
	material.set_shader_parameter("shimmer", true)
	surface.set_material(material)
	return surface.commit()


func _fracture() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(8):
		var angle := TAU * float(i) / 8.0
		var start := Vector3(sin(angle), 0.0, cos(angle)) * 0.06
		for segment in range(5):
			var progress := float(segment + 1) / 5.0
			var heading := angle + sin(float(i) * 2.71 + float(segment) * 2.28) * 0.24
			var extent := progress * (0.84 + 0.14 * cos(float(i) * 2.6))
			var end := Vector3(sin(heading), 0.0, cos(heading)) * extent
			var width := lerpf(0.026, 0.007, progress)
			_strip_segment(surface, start, end, width + 0.004, width,
				float(segment) / 5.0, progress)
			if segment == 1 or segment == 2:
				var branch_yaw := heading + (0.46 if segment == 1 else -0.37)
				var branch := Vector3(sin(branch_yaw), 0.0, cos(branch_yaw)) * (extent + 0.27)
				_strip_segment(surface, end, branch, 0.015, 0.003, 0.25, 1.0)
			start = end
	surface.set_material(_material(RIBBON_SHADER))
	return surface.commit()


func _strip_segment(surface: SurfaceTool, start: Vector3, end: Vector3,
		start_width: float, end_width: float, u_start: float, u_end: float) -> void:
	var across := (end - start).cross(Vector3.UP).normalized() * 0.5
	var head_left := start - across * start_width
	var head_right := start + across * start_width
	var tail_left := end - across * end_width
	var tail_right := end + across * end_width
	surface.set_uv(Vector2(u_start, 0.0))
	surface.add_vertex(head_left)
	surface.set_uv(Vector2(u_start, 1.0))
	surface.add_vertex(head_right)
	surface.set_uv(Vector2(u_end, 0.0))
	surface.add_vertex(tail_left)
	surface.set_uv(Vector2(u_start, 1.0))
	surface.add_vertex(head_right)
	surface.set_uv(Vector2(u_end, 1.0))
	surface.add_vertex(tail_right)
	surface.set_uv(Vector2(u_end, 0.0))
	surface.add_vertex(tail_left)


func _material(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var material := ShaderMaterial.new()
	material.shader = shader
	return material
