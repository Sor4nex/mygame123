extends MultiMeshInstance3D

const Land := preload("res://scripts/terrain.gd")

const T = preload("res://scripts/tuning.gd")
const BUFFER_STRIDE := 16
const HIDDEN_Y := -8.0
const DEATH_VISIBLE_TIME := 0.48
# Keep in sync with horde.gd: variant ids and the non-tuning health pools.
const VARIANT_GRUNT := 0
const VARIANT_ARMORED := 1
const VARIANT_RUNNER := 2
const VARIANT_ELITE := 3
const RUNNER_HP := 60
const ELITE_HP := 600

var _armored := MultiMeshInstance3D.new()
var _grunt_buffer := PackedFloat32Array()
var _heavy_buffer := PackedFloat32Array()


var _armor_interval := 4

func setup(count: int, arena_radius: float, armor_interval := 4) -> void:
	_armor_interval = armor_interval
	var heavy_count := floori(count / float(_armor_interval))
	var grunt_count := count - heavy_count
	var material := _make_material()
	multimesh = _make_batch(grunt_count, arena_radius, _make_zombie(material, false))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(_armored)
	_armored.multimesh = _make_batch(heavy_count, arena_radius, _make_zombie(material, true))
	_grunt_buffer.resize(grunt_count * BUFFER_STRIDE)
	_heavy_buffer.resize(heavy_count * BUFFER_STRIDE)


func _make_batch(count: int, arena_radius: float, mesh: ArrayMesh) -> MultiMesh:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = mesh
	instances.instance_count = count
	var border := arena_radius + 3.0
	instances.custom_aabb = AABB(Vector3(-border, -0.5, -border), Vector3(border * 2.0, 5.5, border * 2.0))
	return instances


func render(
	positions: PackedVector3Array,
	alive: PackedByteArray,
	health: PackedInt32Array,
	headings: PackedFloat32Array,
	respawn: PackedFloat32Array,
	recoil: PackedVector3Array,
	stun: PackedFloat32Array,
	elapsed: float,
	respawn_time: float,
	death_animation: float,
	hit_stun: float,
	variant: PackedByteArray
) -> void:
	if multimesh.instance_count > 0:
		_grunt_buffer = _render_batch(_grunt_buffer, false, positions, alive, health, headings,
			respawn, recoil, stun, elapsed, respawn_time, death_animation, hit_stun, variant)
		multimesh.buffer = _grunt_buffer
	if _armored.multimesh.instance_count > 0:
		_heavy_buffer = _render_batch(_heavy_buffer, true, positions, alive, health, headings,
			respawn, recoil, stun, elapsed, respawn_time, death_animation, hit_stun, variant)
		_armored.multimesh.buffer = _heavy_buffer


func _render_batch(
	buffer: PackedFloat32Array, armored: bool, positions: PackedVector3Array, alive: PackedByteArray,
	health: PackedInt32Array, headings: PackedFloat32Array, respawn: PackedFloat32Array,
	recoil: PackedVector3Array, stun: PackedFloat32Array, elapsed: float, respawn_time: float,
	death_animation: float, hit_stun: float, variant: PackedByteArray
) -> PackedFloat32Array:
	var count := floori(buffer.size() / float(BUFFER_STRIDE))
	var gait := 6.8 if armored else 8.7
	var death_duration := minf(death_animation, DEATH_VISIBLE_TIME)
	for slot in count:
		var i := slot * _armor_interval + _armor_interval - 1 if armored else slot + floori(slot / float(maxi(1, _armor_interval - 1)))
		var offset := slot * BUFFER_STRIDE
		var point := Land.surface(positions[i])
		var phase := fposmod(elapsed * gait + float(i) * 1.77, TAU)
		var v := VARIANT_GRUNT
		if i < variant.size():
			v = variant[i]
		var base_scale := 0.88 + float(i % 13) * 0.019
		var scale_factor := base_scale
		match v:
			VARIANT_RUNNER: scale_factor = base_scale * 0.72
			VARIANT_ELITE: scale_factor = base_scale * 1.55
		var tilt := 0.0
		var impact_state := 0.0
		if alive[i] == 0:
			var progress := (respawn_time - respawn[i]) / death_duration
			# Negative values encode death progress, positive values the live hit pulse.
			impact_state = -1.0 - clampf(progress, 0.0, 1.0)
			if progress >= 1.0:
				scale_factor = 0.0
				point.y = HIDDEN_Y
			else:
				var flight := 1.0 - pow(1.0 - progress, 2.0)
				point += recoil[i] * flight * 0.78
				point.y += sin(progress * PI) * 0.14
				scale_factor *= 1.0 - smoothstep(0.58, 1.0, progress)
				tilt = -flight * 0.36
				phase = 0.0
		elif stun[i] > 0.0:
			var remaining := stun[i] / hit_stun
			var progress := 1.0 - remaining
			var hop := sin(progress * PI)
			point.y += hop * (0.25 if armored else 0.38)
			tilt = -remaining * (0.49 if armored else 0.66) - hop * 0.14
			impact_state = 1.0 - smoothstep(0.02, 0.48, progress)
			phase = 0.0

		var rotation := Basis(Vector3.UP, headings[i]) * Basis(Vector3.RIGHT, tilt)
		buffer[offset] = rotation.x.x * scale_factor
		buffer[offset + 1] = rotation.y.x * scale_factor
		buffer[offset + 2] = rotation.z.x * scale_factor
		buffer[offset + 3] = point.x
		buffer[offset + 4] = rotation.x.y * scale_factor
		buffer[offset + 5] = rotation.y.y * scale_factor
		buffer[offset + 6] = rotation.z.y * scale_factor
		buffer[offset + 7] = point.y
		buffer[offset + 8] = rotation.x.z * scale_factor
		buffer[offset + 9] = rotation.y.z * scale_factor
		buffer[offset + 10] = rotation.z.z * scale_factor
		buffer[offset + 11] = point.z
		buffer[offset + 12] = impact_state
		buffer[offset + 13] = phase
		# Pack the variant in the integer part of the variation channel; the shader
		# splits it back into `variant_id` and the 0..1 per-enemy pattern.
		buffer[offset + 14] = float(v) + float(i % 13) / 13.0
		var max_hp := 1
		match v:
			VARIANT_RUNNER: max_hp = RUNNER_HP
			VARIANT_ELITE: max_hp = ELITE_HP
			VARIANT_ARMORED: max_hp = T.HEAVY_HP
			_: max_hp = T.GRUNT_HP
		buffer[offset + 15] = 1.0 - float(health[i]) / float(max_hp) if armored else 0.0
	return buffer


# UV encodes the limb and material group for the shared instancing shader.
const TRUNK := 0
const PELVIS := 5
const ARM_LEFT := 1
const LEG_LEFT := 3
const CLOTH := 0
const SKIN := 1
const METAL := 2
const EYE := 3
const DETAIL := 4


func _make_zombie(material: ShaderMaterial, armored: bool) -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := BoxMesh.new()
	var skull := SphereMesh.new()
	skull.radius = 1.0
	skull.height = 2.0
	skull.radial_segments = 8
	skull.rings = 3

	var shirt := Color("55564e")
	var dark_cloth := Color("332e31")
	var leather := Color("39332c")
	var skin := Color("738476")
	var shadow_skin := Color("556752")
	var hair := Color("2a2a27")
	var iron := Color("5e4940")
	var rust := Color("805235")
	var brass := Color("b18c4f")
	var trim := Color("655044")

	# The body is pitched forward over the knees, with a lowered head and square jaw.
	# Separate capped solids at the belt so no triangle stretches across a cut.
	_segment(mesh, Vector3(0, 0.81, -0.035), Vector3(0, 0.98, -0.006),
		0.19, 0.21, shirt, PELVIS, CLOTH, armored)
	_segment(mesh, Vector3(0, 0.98, -0.006), Vector3(0, 1.40, 0.065),
		0.21, 0.258, shirt, TRUNK, CLOTH, armored)
	_part(mesh, box, Vector3(0, 0.855, -0.08), Vector3(0.35, 0.23, 0.255), dark_cloth, PELVIS, CLOTH, armored)
	_part(mesh, box, Vector3(0, 0.945, -0.07), Vector3(0.362, 0.07, 0.29), leather, PELVIS, DETAIL, armored)
	_segment(mesh, Vector3(0, 1.37, 0.073), Vector3(0.02, 1.54, 0.15),
		0.073, 0.077, shadow_skin, TRUNK, SKIN, armored)
	_part(mesh, skull, Vector3(0.02, 1.575, 0.165), Vector3(0.123, 0.166, 0.111), skin, TRUNK, SKIN, armored)
	_part(mesh, box, Vector3(0.025, 1.47, 0.199), Vector3(0.167, 0.091, 0.148), shadow_skin, TRUNK, SKIN, armored)
	_part(mesh, box, Vector3(0.021, 1.556, 0.275), Vector3(0.041, 0.069, 0.056), skin, TRUNK, SKIN, armored)
	_part(mesh, box, Vector3(0.025, 1.505, 0.279), Vector3(0.095, 0.024, 0.018), Color("252f28"), TRUNK, DETAIL, armored)

	if armored:
		_part(mesh, box, Vector3(0, 1.245, 0.219), Vector3(0.353, 0.342, 0.107), iron, TRUNK, METAL, armored)
		_part(mesh, box, Vector3(0, 1.25, 0.282), Vector3(0.062, 0.285, 0.057), rust, TRUNK, METAL, armored)
		_part(mesh, box, Vector3(0, 1.11, 0.282), Vector3(0.264, 0.04, 0.042), brass, TRUNK, METAL, armored)
		_part(mesh, box, Vector3(0, 1.315, 0.313), Vector3(0.075, 0.068, 0.024), brass, TRUNK, METAL, armored)
		_segment(mesh, Vector3(0.019, 1.607, 0.145), Vector3(0.022, 1.75, 0.145),
			0.149, 0.113, iron, TRUNK, METAL, armored)
		_part(mesh, box, Vector3(0.02, 1.621, 0.281), Vector3(0.242, 0.046, 0.054), brass, TRUNK, METAL, armored)
		_part(mesh, box, Vector3(0.023, 1.553, 0.29), Vector3(0.025, 0.106, 0.052), rust, TRUNK, METAL, armored)
	else:
		_part(mesh, skull, Vector3(0.005, 1.676, 0.14), Vector3(0.119, 0.077, 0.112), hair, TRUNK, DETAIL, armored)
		_segment(mesh, Vector3(-0.09, 1.58, 0.078), Vector3(-0.082, 1.707, 0.155),
			0.019, 0.04, hair, TRUNK, DETAIL, armored)
		_segment(mesh, Vector3(0.075, 1.609, 0.069), Vector3(0.071, 1.704, 0.115),
			0.021, 0.04, hair, TRUNK, DETAIL, armored)
		# A split shirt front exposes skin, flanked by triangular torn hems.
		_patch(mesh, Vector3(-0.11, 1.34, 0.272), Vector3(0.035, 1.40, 0.283),
			Vector3(0.045, 1.13, 0.237), shadow_skin, TRUNK, SKIN, armored)
		for index in range(3):
			var x := -0.17 + float(index) * 0.12
			_patch(mesh, Vector3(x, 0.923, 0.075), Vector3(x + 0.12, 0.94, 0.085),
				Vector3(x + 0.023, 0.80 - 0.032 * (index % 2), 0.094), shirt, PELVIS, CLOTH, armored)

	for index in range(2):
		var s := float(index * 2 - 1)
		var arm := ARM_LEFT + index
		var leg := LEG_LEFT + index
		var eye_x := 0.022 + s * 0.058
		_part(mesh, box, Vector3(eye_x, 1.589, 0.262), Vector3(0.058, 0.042, 0.027),
			Color("38483f"), TRUNK, DETAIL, armored)
		_part(mesh, box, Vector3(eye_x, 1.588 + s * 0.005, 0.278), Vector3(0.032, 0.016, 0.012),
			Color("b6cba3"), TRUNK, EYE, armored)

		var shoulder := Vector3(s * 0.220, 1.32, 0.09)
		var elbow := Vector3(s * 0.29, 1.095 + 0.06 * index, 0.32 - 0.04 * index)
		var wrist := Vector3(s * 0.265, 1.11 + 0.08 * index, 0.58 - 0.055 * index)
		var reach := Vector3(s * 0.268, 1.066 + 0.08 * index, 0.687 - 0.055 * index)
		_segment(mesh, shoulder, elbow, 0.107, 0.075, shirt, arm, CLOTH, armored)
		_segment(mesh, elbow, wrist, 0.075, 0.044, skin, arm, SKIN, armored)
		_segment(mesh, wrist, reach, 0.052, 0.018, shadow_skin, arm, SKIN, armored)
		_patch(mesh, elbow + Vector3(-0.078, 0.02, 0), elbow + Vector3(0.078, 0.02, 0),
			elbow + Vector3(0.009, -0.073, 0.087), shirt, arm, CLOTH, armored)

		var hip := Vector3(s * 0.112, 0.86, -0.078)
		var knee := Vector3(s * 0.145, 0.47, 0.032 * s)
		var ankle := Vector3(s * 0.155, 0.14, -0.068)
		_segment(mesh, hip, knee, 0.103, 0.078, dark_cloth, leg, CLOTH, armored)
		_segment(mesh, knee, ankle, 0.076, 0.05, shadow_skin, leg, SKIN, armored)
		_segment(mesh, knee + Vector3.UP * 0.009, knee.lerp(ankle, 0.52),
			0.087, 0.059, dark_cloth, leg, CLOTH, armored)
		_part(mesh, box, ankle + Vector3(0, -0.086, 0.045), Vector3(0.143, 0.111, 0.255), leather, leg, DETAIL, armored)
		if armored:
			_segment(mesh, shoulder + Vector3(0, 0.098, -0.015), shoulder.lerp(elbow, 0.43),
				0.166, 0.143, rust, arm, METAL, armored)
			_part(mesh, box, shoulder + Vector3(0, 0.027, 0.13), Vector3(0.191, 0.057, 0.085), brass, arm, METAL, armored)
			_segment(mesh, elbow.lerp(wrist, 0.20), elbow.lerp(wrist, 0.80),
				0.09, 0.068, iron, arm, METAL, armored)
			_part(mesh, box, knee + Vector3(0, -0.044, 0.072), Vector3(0.147, 0.232, 0.067), iron, leg, METAL, armored)
			_part(mesh, box, knee + Vector3(0, 0.015, 0.111), Vector3(0.154, 0.049, 0.05), trim, leg, METAL, armored)

	mesh.set_material(material)
	return mesh.commit()


func _part(mesh: SurfaceTool, source: PrimitiveMesh, center: Vector3, size: Vector3,
		color: Color, limb: int, kind: int, armored: bool) -> void:
	_append_part(mesh, source, Transform3D(Basis.from_scale(size), center), color, limb, kind, armored)


func _append_part(mesh: SurfaceTool, source: PrimitiveMesh, pose: Transform3D,
		color: Color, limb: int, kind: int, armored: bool) -> void:
	var arrays := source.get_mesh_arrays()
	var colors := PackedColorArray()
	var channels := PackedVector2Array()
	var vertices: int = arrays[Mesh.ARRAY_VERTEX].size()
	colors.resize(vertices)
	channels.resize(vertices)
	colors.fill(color)
	channels.fill(Vector2(limb + (8 if armored else 0), kind))
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = channels
	var colored := ArrayMesh.new()
	colored.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Scale the complete armored figure without changing the limb pivot coordinates.
	var body_scale := Vector3(1.25, 1.19, 1.15) if armored else Vector3.ONE
	mesh.append_from(colored, 0, pose.scaled(body_scale))


func _segment(mesh: SurfaceTool, first: Vector3, last: Vector3, base: float, top: float,
		color: Color, limb: int, kind: int, armored: bool) -> void:
	var length := last - first
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = top
	cylinder.bottom_radius = base
	cylinder.height = length.length() + 0.017
	cylinder.radial_segments = 6
	cylinder.rings = 0
	var orientation := Basis(Quaternion(Vector3.UP, length.normalized()))
	_append_part(mesh, cylinder, Transform3D(orientation, (first + last) * 0.5), color, limb, kind, armored)


func _patch(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		color: Color, limb: int, kind: int, armored: bool) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var facing := [a, b, c] if normal.z > 0 else [a, c, b]
	if normal.z < 0:
		normal = -normal
	var mark := Vector2(limb + (8 if armored else 0), kind)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(facing)
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([normal, normal, normal])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([color, color, color])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([mark, mark, mark])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var seam := ArrayMesh.new()
	seam.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var body_scale := Vector3(1.25, 1.19, 1.15) if armored else Vector3.ONE
	mesh.append_from(seam, 0, Transform3D(Basis.from_scale(body_scale), Vector3.ZERO))

func _make_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying float impact_state;
varying float variation;
varying float variant_id;
varying float armor_damage;
varying vec3 model_position;

vec2 turn(vec2 p, float radians) {
	float s = sin(radians);
	float c = cos(radians);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void vertex() {
	impact_state = INSTANCE_CUSTOM.x;
	variation = INSTANCE_CUSTOM.z;
	variant_id = floor(variation);
	variation = fract(variation);
	armor_damage = INSTANCE_CUSTOM.w;
	model_position = VERTEX;
	float phase = INSTANCE_CUSTOM.y;
	float heavy = step(8.0, UV.x);
	float limb = mod(UV.x, 8.0);
	float side = mod(limb, 2.0) * 2.0 - 1.0;
	float move = 1.0 - step(0.001, abs(impact_state));
	float cycle = sin(phase) * side;
	float h = mix(1.0, 1.19, heavy);
	if (impact_state < 0.0) {
		float t = clamp(-1.0-impact_state, 0.0, 1.0);
		float flight = 1.0 - (1.0-t)*(1.0-t);
		float twist = mix(-1.0, 1.0, step(0.5, variation));
		if (limb < 3.0) {
			float pitch = -flight * (1.6 + variation);
			vec2 hinge = vec2(1.23*h, 0.0);
			VERTEX.yz = turn(VERTEX.yz - hinge, pitch) + hinge;
			NORMAL.yz = turn(NORMAL.yz, pitch);
			VERTEX.x += twist * flight * 0.64;
			VERTEX.y += t*(3.25-4.1*t);
			VERTEX.z -= flight * (0.9 + variation * 0.6);
		} else {
			VERTEX.x -= twist * flight * 0.25;
			VERTEX.y *= 1.0 - 0.67 * t;
		}
	} else if (limb >= 3.0 && limb < 5.0) {
		vec2 hip = vec2(0.82 * h, -0.07);
		float stride = cycle * mix(0.29, 0.20, heavy) * move;
		VERTEX.yz = turn(VERTEX.yz - hip, stride) + hip;
		NORMAL.yz = turn(NORMAL.yz, stride);
		VERTEX.y += max(cycle, 0.0) * (1.0 - smoothstep(0.1, 0.81 * h, VERTEX.y)) * 0.064 * move;
	} else if (limb > 0.5 && limb < 3.0) {
		vec2 shoulder = vec2(1.32 * h, 0.09);
		float arm_swing = (cycle * 0.16 + sin(phase * 2.0 + side) * 0.045) * move;
		VERTEX.yz = turn(VERTEX.yz - shoulder, arm_swing) + shoulder;
		NORMAL.yz = turn(NORMAL.yz, arm_swing);
	}
	float sway = sin(phase) * 0.08 + sin(phase * 0.5 + variation * TAU) * 0.04;
	float upper_body = smoothstep(0.55, 1.15, VERTEX.y / h) * move;
	VERTEX.x += sway * upper_body;
	VERTEX.y += abs(sin(phase)) * 0.038 * upper_body;
	VERTEX.z += cos(phase + 0.22) * 0.034 * upper_body;
}

void fragment() {
	float cloth = 1.0 - step(0.5, UV.y);
	float flesh = step(0.5, UV.y) * (1.0 - step(1.5, UV.y));
	float metal = step(1.5, UV.y) * (1.0 - step(2.5, UV.y));
	float eye = step(2.5, UV.y) * (1.0 - step(3.5, UV.y));
	vec3 skin = pow(COLOR.rgb, vec3(1.66));
	float palette = floor(variation * 12.0 + 0.25);
	vec3 cloth_tint = vec3(1.0);
	if (mod(palette, 4.0) == 1.0) {
		cloth_tint = vec3(0.76, 0.94, 1.24);
	} else if (mod(palette, 4.0) == 2.0) {
		cloth_tint = vec3(1.35, 0.80, 0.62);
	} else if (mod(palette, 4.0) == 3.0) {
		cloth_tint = vec3(0.84, 1.12, 0.74);
	}
	skin *= mix(vec3(1.0), cloth_tint, cloth);
	skin = mix(skin, skin * mix(vec3(0.90, 1.13, 0.88), vec3(1.21, 0.96, 1.15), variation), flesh);
	skin *= mix(0.79, 1.16, variation);
	vec3 p = model_position;
	float grime = sin(p.y * 19.0 + p.x * 26.0 + variation * 9.0) *
		cos(p.z * 31.0 - p.y * 34.0) + 0.38 * sin(p.x * 65.0 + p.z * 81.0);
	skin *= 1.0 - smoothstep(0.08, 0.94, grime) * (0.32 + metal * 0.15);
	skin = mix(skin, skin * vec3(1.41, 0.69, 0.46), smoothstep(-0.15, 0.81, grime) * metal * 0.65);
	float seam = sin(p.y * 11.0) * 0.075 + sin(p.y * 29.0) * 0.021;
	float crack_a = abs(p.x + p.y * 0.62 - 0.95 + seam);
	float crack_b = abs(p.x - p.y * 0.38 + 0.82 - seam * 0.6);
	float fracture = (1.0 - smoothstep(0.025, 0.065, min(crack_a, crack_b))) *
		smoothstep(0.05, 0.42, armor_damage) * metal;
	float scuff = step(0.45, sin(p.x * 31.0 - p.y * 49.0)) *
		step(0.51, sin(p.x * 46.0 + p.y * 23.0)) * armor_damage * metal;
	skin *= 1.0 - max(fracture * 0.83, scuff * 0.8);
	skin += vec3(0.36, 0.066, 0.016) * fracture * armor_damage;
	vec3 base = skin;
	float runner = step(1.5, variant_id) * (1.0 - step(2.5, variant_id));
	float elite = step(2.5, variant_id);
	base = mix(base, base * vec3(1.34, 0.50, 0.15), runner * 0.85);
	base = mix(base, base * vec3(1.24, 0.62, 0.36), elite * 0.58);
	vec3 glow = skin * 0.025 + vec3(0.15, 0.22, 0.12) * eye;
	if (impact_state < 0.0) {
		float death = clamp(-1.0 - impact_state, 0.0, 1.0);
		vec3 shard = floor(model_position * 7.0 + vec3(0.0, variation, variation * 2.0));
		float chip = fract(sin(dot(shard, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
		float collapse = smoothstep(0.51, 0.99, death);
		if (chip < collapse) {
			discard;
		}
		float spark = 1.0 - smoothstep(0.035, 0.24, death);
		float ash = smoothstep(0.44, 0.92, death);
		vec3 ember = vec3(0.53, 0.047, 0.031);
		base = mix(base, ember, spark * 0.64) * mix(0.78, 0.14, ash);
		float cut = 1.0 - smoothstep(0.02, 0.11, abs(p.y - mix(0.98, 1.166, step(8.0, UV.x))));
		glow = vec3(1.0, 0.74, 0.55) * spark * 0.69 + ember * cut * (1.0-ash);
	} else if (impact_state > 0.0) {
		float edge = 1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float rim = smoothstep(0.34, 0.87, edge) * impact_state * (1.0 - eye);
		vec3 teal = vec3(0.035, 0.58, 0.49);
		base = mix(base, teal, rim * 0.39);
		glow += teal * rim * 0.36;
	}
	ALBEDO = base;
	EMISSION = glow;
	ROUGHNESS = mix(0.86, 0.54 + armor_damage * 0.26, metal);
	METALLIC = metal * 0.21;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material
