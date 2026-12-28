extends Node3D

const Land := preload("res://scripts/terrain.gd")


func setup(radius: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 60293
	_setup_lighting()
	var basalt := _material(Color("141c2b"), 0.94)
	var stone := _material(Color("2b3c53"), 0.88)
	var edge := _material(Color("345761"), 0.9)
	var bronze := _material(Color("987748"), 0.77)
	var turquoise := _material(Color("367878"), 0.83, Color("1d585b"), 0.16)
	var glow := _material(Color("70dccc"), 0.66, Color("40b6a3"), 1.15)
	_cylinder(Vector3(0, -0.51, 0), radius + 0.27, radius + 0.15, 0.96, basalt, 96)
	_cylinder(Vector3(0, -2.35, 0), radius + 0.04, radius * 0.76, 3.0, stone, 48)
	_build_paving(radius, rng)
	_build_dais(basalt, stone, edge, bronze, glow)
	_build_inlays(radius, bronze, turquoise)
	_build_perimeter(radius, rng, basalt, stone, edge, bronze, glow)
	_build_stars(radius, rng)
	_build_dust(radius, rng)


func _build_dais(basalt: Material, stone: Material, edge: Material, bronze: Material, glow: Material) -> void:
	var r := Land.RIM
	var w := Land.HALF
	var h := Land.TOP
	var body := _cylinder(Vector3.UP * (h * 0.5 - 0.035), r / cos(PI/8), r / cos(PI/8), h, basalt, 8)
	body.rotation.y = PI / 8
	var light_stone := _material(Color("3c5063"), 0.91)
	var shades := [stone, light_stone, _material(Color("314558"), 0.89), _material(Color("2b424e"), 0.94)]
	var tiles := [_surface(), _surface(), _surface(), _surface()]
	var rim := _surface()
	var trim := _surface()
	for i in 8:
		var angle := PI / 4 * i
		var forward := _point(angle, 1)
		var across := _point(angle + PI/2, 1)
		for band in 5:
			var n := band + 1
			var inside := (band + 0.014) / 5.0
			var outside := (n - 0.014) / 5.0
			for j in n:
				var a := forward * r + across * lerpf(-w, w, (j + 0.014) / n)
				var b := forward * r + across * lerpf(-w, w, (j + 0.986) / n)
				var surface: SurfaceTool = tiles[(i + j + band * 2) % 4]
				_floor_triangle(surface, a * inside, a * outside, b * outside, h - 0.021)
				_floor_triangle(surface, a * inside, b * inside, b * outside, h - 0.021)
		var mid := forward * (r - 0.17)
		_dash(trim, mid - across * (w - 0.07), mid + across * (w - 0.07), 0.055, h - 0.01)
		var wall := Node3D.new()
		add_child(wall)
		wall.rotation.y = -angle
		if i % 2:
			_dash(rim, mid - across * 1.48, mid + across * 1.48, 0.044, h - 0.006)
			_box(wall, Vector3(0, 0.12, -r), Vector3(w*2, 0.26, 0.28), edge)
			_box(wall, Vector3(0, h-0.18, -r), Vector3(w*2, 0.21, 0.19), stone)
			_box(wall, Vector3(0, h-0.34, -r), Vector3(w*2, 0.055, 0.08), bronze)
			for j in [-1, 0, 1]:
				_box(wall, Vector3(j*1.72, 0.7, -r), Vector3(0.39, 1.14, 0.34), edge)
				var jewel := _box(wall, Vector3(j*1.72, 0.79, -r-0.18), Vector3(0.21, 0.21, 0.05), glow)
				jewel.rotation.z = PI/4
			continue
		var slope := Node3D.new()
		wall.add_child(slope)
		slope.position = Vector3(0, h, -r)
		slope.rotation.x = -atan(Land.SLOPE)
		var length := Vector2(h, Land.FOOT - r).length()
		_box(slope, Vector3(0, -0.94, -length/2), Vector3(w*2, 1.78, length), basalt)
		for j in 8:
			var z := -(j + 0.5) * length / 8
			_box(slope, Vector3(0, -0.064, z), Vector3(w*2, 0.086, length/8-0.028), shades[1 + j % 2])
		for side in [-1, 1]:
			_box(slope, Vector3(side*(w-0.19), -0.015, -length/2), Vector3(0.085, 0.018, length), bronze)
			_box(slope, Vector3(side*(w-0.33), -0.015, -length/2), Vector3(0.032, 0.018, length), glow)
			for j in 3:
				var mark := _box(slope, Vector3(side*0.41, -0.009, -length+0.46+j*0.43), Vector3(0.91, 0.018, 0.072), glow if j == 2 else bronze)
				mark.rotation.y = side * 0.44
	for i in 4:
		_flat_mesh(tiles[i], shades[i])
	_flat_mesh(trim, bronze)
	_flat_mesh(rim, glow)


func _build_inlays(radius: float, bronze: Material, turquoise: Material) -> void:
	var gold := _surface()
	var jade := _surface()
	var seal := _surface()
	var inlay_y := Land.TOP - 0.012
	var seam_y := inlay_y + 0.003

	# A split shield marks the center. Its broad silhouette survives the normal battle zoom.
	_polygon(seal, PackedVector2Array([
		Vector2(0, -3.08), Vector2(2.61, 0), Vector2(0, 3.08), Vector2(-2.61, 0),
	]), inlay_y)
	var fissure := PackedVector2Array([
		Vector2(-0.15, -2.64), Vector2(-0.65, -1.02), Vector2(-0.14, -0.35),
		Vector2(-0.67, 0.48), Vector2(-0.17, 1.04), Vector2(-0.04, 2.46),
	])
	_trace(jade, fissure, 0.105, seam_y + 0.003)
	_trace(gold, PackedVector2Array([
		Vector2(0, -3.08), Vector2(2.61, 0), Vector2(0, 3.08),
		Vector2(-2.61, 0), Vector2(0, -3.08),
	]), 0.07, seam_y)
	_arc(jade, 3.68, 0.105, 0, TAU, 120, inlay_y)
	_arc(gold, 4.12, 0.047, 0, TAU, 120, inlay_y)
	inlay_y = -0.012
	_arc(jade, radius - 0.22, 0.22, 0, TAU, 192, inlay_y)
	_arc(gold, radius - 0.54, 0.065, 0, TAU, 192, inlay_y)
	_arc(jade, radius - 2.73, 0.045, 0, TAU, 192, inlay_y)
	for sector in range(12):
		var angle := TAU * float(sector) / 12.0
		_arc(jade, 7.30, 0.073, angle - 0.20, angle + 0.20, 12, inlay_y)
		_arc(gold, 7.54, 0.046, angle - 0.14, angle + 0.14, 8, inlay_y)
		_arc(jade, 12.92, 0.066, angle - 0.18, angle + 0.18, 12, inlay_y)
		_arc(gold, 13.16, 0.042, angle - 0.12, angle + 0.12, 8, inlay_y)
		_arc(gold, radius - 0.9, 0.055, angle - 0.22, angle + 0.22, 15, inlay_y)
		_rune(gold, jade, angle + PI / 12.0, 10.1, 1.10, sector + 1)
		_rune(gold, jade, angle, radius - 1.72, 0.92, sector)
		for index in range(1, 6):
			var offset := (float(index) / 6.0 - 0.5) * 0.4
			var tick_angle := angle + offset
			var mark := _point(tick_angle, radius - 1.09)
			_dash(gold, mark, _point(tick_angle, radius - 1.21), 0.04, inlay_y)
		var petal := _point(angle + PI / 12.0, 17.5)
		_trace(jade, PackedVector2Array([
			_point(angle + PI / 12.0, 15.6), _point(angle + 0.31, 16.9),
			petal, _point(angle + 0.21, 16.9), _point(angle + PI / 12.0, 15.6),
		]), 0.052, inlay_y)
		var sector_tip := _point(angle, 7.0)
		_dash(gold, _point(angle, 6.55), sector_tip, 0.05, inlay_y)

	var slate := _material(Color("253441"), 0.95)
	_flat_mesh(seal, slate)
	_flat_mesh(jade, turquoise)
	_flat_mesh(gold, bronze)


func _rune(gold: SurfaceTool, jade: SurfaceTool, angle: float, radius: float, size: float, variant: int) -> void:
	var origin := _point(angle, radius)
	var outline := PackedVector2Array([
		Vector2(0, -0.68), Vector2(0.34, -0.20), Vector2(0.34, 0.24),
		Vector2(0.0, 0.57), Vector2(-0.34, 0.24), Vector2(-0.34, -0.20),
		Vector2(0, -0.68),
	])
	var stroke: PackedVector2Array
	match variant % 3:
		0:
			stroke = PackedVector2Array([Vector2(-0.18, -0.15), Vector2(0, 0.10), Vector2(0.18, -0.15)])
		1:
			stroke = PackedVector2Array([Vector2(-0.18, 0.14), Vector2(0, -0.13), Vector2(0.18, 0.14)])
		_:
			stroke = PackedVector2Array([Vector2(-0.17, 0.02), Vector2(0, -0.15), Vector2(0.17, 0.02), Vector2(0, 0.19), Vector2(-0.17, 0.02)])
	for index in range(outline.size()):
		outline[index] = origin + (outline[index] * size).rotated(angle)
	for index in range(stroke.size()):
		stroke[index] = origin + (stroke[index] * size).rotated(angle)
	_trace(gold, outline, 0.05 * size, -0.012)
	_trace(jade, stroke, 0.078 * size, -0.011)


func _build_perimeter(radius: float, rng: RandomNumberGenerator, basalt: Material, stone: Material,
		edge: Material, bronze: Material, glow: Material) -> void:
	var cracks := _surface()
	var moss := _surface()
	for index in range(44):
		var angle := TAU * (float(index) + rng.randf_range(-0.22, 0.22)) / 44.0
		var root := _point(angle, radius - rng.randf_range(0.25, 0.48))
		var elbow := _point(angle + rng.randf_range(-0.03, 0.03), radius - rng.randf_range(0.72, 1.13))
		var tip := _point(angle + rng.randf_range(-0.08, 0.08), radius - rng.randf_range(1.35, 2.50))
		_dash(cracks, root, elbow, rng.randf_range(0.048, 0.13), -0.010)
		_dash(cracks, elbow, tip, 0.036, -0.010)
		_dash(cracks, elbow, tip.lerp(root, 0.7).rotated(0.028), 0.032, -0.010)
		for blade_index in range(4):
			var anchor := root.lerp(elbow, rng.randf())
			var tangent := Vector2.from_angle(angle + rng.randf_range(-0.85, 0.85))
			var leaf := tangent.orthogonal() * rng.randf_range(0.10, 0.28)
			var spread := tangent * rng.randf_range(0.022, 0.066)
			_polygon(moss, PackedVector2Array([anchor - spread, anchor + spread, anchor + leaf]), -0.006)
	_flat_mesh(cracks, basalt)
	_flat_mesh(moss, _material(Color("34584a"), 0.95))

	for index in range(12):
		var angle := TAU * float(index) / 12.0
		var monument := Node3D.new()
		add_child(monument)
		monument.position = _radial(angle, radius + 1.42, -0.10)
		monument.rotation.y = PI - angle
		_box(monument, Vector3(0, -0.25, 0), Vector3(2.56, 0.45, 2.05), basalt)
		_box(monument, Vector3(0, 0.05, 0), Vector3(2.34, 0.23, 1.89), stone)
		if index % 3 == 0:
			_build_gate(monument, stone, edge, bronze, glow)
		else:
			var stele := _box(monument, Vector3(0, 0.67, 0), Vector3(0.87, 1.05, 0.81), stone)
			stele.rotation.y = PI / 4.0
			_box(monument, Vector3(0, 1.24, 0), Vector3(0.93, 0.16, 0.93), edge)
			_box(monument, Vector3(0, 0.75, -0.61), Vector3(0.14, 0.58, 0.07), glow)
			var cap := _box(monument, Vector3(0, 1.35, 0), Vector3(0.34, 0.09, 0.34), bronze)
			cap.rotation.y = PI / 4.0

	var rock_mesh := CylinderMesh.new()
	rock_mesh.top_radius = 0.66
	rock_mesh.bottom_radius = 0.18
	rock_mesh.height = 1.0
	rock_mesh.radial_segments = 5
	rock_mesh.rings = 0
	rock_mesh.material = stone
	var shards := MultiMesh.new()
	shards.transform_format = MultiMesh.TRANSFORM_3D
	shards.mesh = rock_mesh
	shards.instance_count = 64
	for index in range(shards.instance_count):
		var angle := TAU * (float(index) + rng.randf_range(-0.45, 0.45)) / float(shards.instance_count)
		var distance := radius + rng.randf_range(2.7, 24.0)
		var height := rng.randf_range(0.52, 4.3)
		var width := rng.randf_range(0.28, 1.55)
		var rotation := Vector3(rng.randf_range(-0.9, 0.9), angle, rng.randf_range(-0.73, 0.73))
		var location := _radial(angle, distance, rng.randf_range(-12.0, 0.42))
		var basis := Basis.from_euler(rotation).scaled_local(Vector3(width, height, width))
		shards.set_instance_transform(index, Transform3D(basis, location))
	var shard_view := MultiMeshInstance3D.new()
	shard_view.multimesh = shards
	shard_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shard_view)


func _build_gate(parent: Node3D, stone: Material, edge: Material, bronze: Material, glow: Material) -> void:
	for side in [-1, 1]:
		var pier := _box(parent, Vector3(0.90 * side, 0.66, 0), Vector3(0.74, 1.25, 1.10), stone)
		pier.rotation.z = 0.20 * side
		_box(parent, Vector3(0.98 * side, 0.25, 0), Vector3(0.86, 0.32, 1.25), edge)
		var stripe := _box(parent, Vector3(0.89 * side, 0.72, -0.56), Vector3(0.082, 0.63, 0.055), bronze)
		stripe.rotation.z = 0.20 * side
		var shoulder := _box(parent, Vector3(0.56 * side, 1.30, 0), Vector3(1.12, 0.49, 1.08), edge)
		shoulder.rotation.z = -0.35 * side
		var inset := _box(parent, Vector3(0.56 * side, 1.30, -0.55), Vector3(0.68, 0.072, 0.07), glow)
		inset.rotation.z = -0.35 * side
		var cap := _box(parent, Vector3(0.49 * side, 1.57, 0), Vector3(0.97, 0.12, 1.12), stone)
		cap.rotation.z = -0.35 * side
	var keystone := _box(parent, Vector3(0, 2.00, 0), Vector3(0.29, 0.29, 0.29), glow)
	keystone.rotation = Vector3(0.22, PI / 4.0, PI / 4.0)

func _setup_lighting() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = _abyss_sky()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("a4bfd7")
	environment.ambient_light_energy = 0.54
	environment.fog_enabled = true
	environment.fog_light_color = Color("101c30")
	environment.fog_density = 0.0045
	environment.ssao_enabled = true
	environment.ssao_radius = 1.15
	environment.ssao_intensity = 2.4
	environment.ssao_light_affect = 0.75
	environment.glow_enabled = true
	environment.glow_intensity = 0.52
	environment.glow_bloom = 0.06
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-51, -38, 0)
	light.light_color = Color("fff0df")
	light.light_energy = 1.3
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 74.0
	add_child(light)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-32, 147, 0)
	rim.light_color = Color("77c7d8")
	rim.light_energy = 0.34
	add_child(rim)


func _abyss_sky() -> Sky:
	var shader := Shader.new()
	shader.code = """
shader_type sky;

float sky_hash(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float cloud_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = fract(p);
	blend = blend * blend * (3.0 - 2.0 * blend);
	float low = mix(sky_hash(cell), sky_hash(cell + vec2(1.0, 0.0)), blend.x);
	float high = mix(sky_hash(cell + vec2(0.0, 1.0)), sky_hash(cell + vec2(1.0)), blend.x);
	return mix(low, high, blend.y);
}

void sky() {
	vec3 ray = EYEDIR;
	vec2 wind = ray.xz * 4.3 + vec2(ray.y * 8.0, -ray.y * 5.0);
	float turbulence = cloud_noise(wind) * 0.64 + cloud_noise(wind * 2.6) * 0.26;
	float cloud = smoothstep(0.28, 0.76, turbulence);
	float veil = exp(-abs(ray.y + sin(ray.x * 4.0) * 0.09) * 2.6);
	float blue = 0.5 + 0.5 * sin(ray.z * 4.0 + ray.x * 3.0);
	vec3 mist = mix(vec3(0.020, 0.043, 0.076), vec3(0.010, 0.070, 0.084), blue);
	COLOR = vec3(0.006, 0.011, 0.026) + mist * veil * (0.32 + cloud * 0.92);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.sky_material = material
	return sky

func _build_paving(radius: float, rng: RandomNumberGenerator) -> void:
	var surface := _surface()
	var bands := maxi(1, roundi(radius / 1.15))
	for band in range(bands + 1):
		var inside := 0.30 + float(band) * (radius - 0.51) / float(bands + 1)
		var outside := 0.30 + float(band + 1) * (radius - 0.51) / float(bands + 1)
		var middle := (inside + outside) * 0.5
		var tiles := maxi(8, roundi(TAU * middle / 1.57 / 4.0) * 4)
		var step := TAU / float(tiles)
		var shift := step * 0.5 if band % 2 == 1 else 0.0
		for tile in range(tiles):
			var angle := step * float(tile) + shift
			var angular_gap := minf(0.026 / middle, step * 0.05)
			var color := Color("202e45").lerp(Color("33465c"), rng.randf_range(0.07, 0.73))
			if band % 5 == 3:
				color = color.lerp(Color("182337"), 0.48)
			if floori(wrapf(angle + PI / 24.0, 0, TAU) / (PI / 12.0)) % 4 == 0:
				color = color.lerp(Color("285358"), 0.22)
			if rng.randf() < 0.06:
				color = color.lerp(Color("4a4b52"), 0.22)
			var start := angle + angular_gap
			var finish := angle + step - angular_gap
			var bevel := 0.045
			var tile_inside := inside + 0.025
			var tile_outside := outside - 0.025
			var points := PackedVector2Array([
				_point(start + bevel / middle, tile_inside),
				_point(start, tile_inside + bevel),
				_point(start, tile_outside - bevel),
				_point(start + bevel / middle, tile_outside),
				_point((start + finish) * 0.5, tile_outside),
				_point(finish - bevel / middle, tile_outside),
				_point(finish, tile_outside - bevel),
				_point(finish, tile_inside + bevel),
				_point(finish - bevel / middle, tile_inside),
			])
			var hub := _point((start + finish) * 0.5, middle)
			for index in range(points.size()):
				# Darkened chamfers suggest dressed stone without per-tile lighting or geometry.
				var shade := color.darkened(0.12) if index == 0 or index == 7 else color
				surface.set_color(shade.srgb_to_linear())
				_floor_triangle(surface, hub, points[index], points[(index + 1) % points.size()], -0.021)
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """
shader_type spatial;

varying vec2 floor_pos;
void vertex() {
	floor_pos = VERTEX.xz;
}

float hash(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float stone_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = fract(p);
	blend = blend * blend * (3.0 - 2.0 * blend);
	float top = mix(hash(cell), hash(cell + vec2(1.0, 0.0)), blend.x);
	float bottom = mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), blend.x);
	return mix(top, bottom, blend.y);
}

void fragment() {
	float grain = stone_noise(floor_pos * 0.64) * 0.40 + stone_noise(floor_pos * 4.4) * 0.16;
	float radius = length(floor_pos);
	float falloff = mix(1.0, 0.43, smoothstep(4.0, 24.0, radius));
	float focal_light = exp(-dot(floor_pos, floor_pos) * 0.020);
	float stone_veins = smoothstep(0.64, 0.83, stone_noise(floor_pos * 0.3 + vec2(7.0, 0.0)));
	ALBEDO = COLOR.rgb * (0.76 + grain) * falloff;
	EMISSION = vec3(0.005, 0.015, 0.018) * focal_light
		+ vec3(0.002, 0.009, 0.010) * stone_veins * falloff;
	ROUGHNESS = 0.89;
	SPECULAR = 0.15;
}
"""
	material.shader = shader
	_flat_mesh(surface, material)

func _build_stars(radius: float, rng: RandomNumberGenerator) -> void:
	var stars := MultiMesh.new()
	stars.transform_format = MultiMesh.TRANSFORM_3D
	stars.use_colors = true
	var spark := BoxMesh.new()
	spark.size = Vector3.ONE
	var material := _material(Color.WHITE, 0.9)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	spark.material = material
	stars.mesh = spark
	stars.instance_count = 250
	for index in range(stars.instance_count):
		var position := _radial(rng.randf_range(0.0, TAU), rng.randf_range(radius + 2.0, radius + 85.0), rng.randf_range(-22.0, 11.0))
		var size := rng.randf_range(0.025, 0.11)
		stars.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3(size, size * 1.5, size)), position))
		stars.set_instance_color(index, Color("374965").lerp(Color("8aa2ad"), rng.randf() * 0.8))
	var view := MultiMeshInstance3D.new()
	view.multimesh = stars
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


func _build_dust(radius: float, rng: RandomNumberGenerator) -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, shadows_disabled;

varying float phase;
void vertex() {
	phase = INSTANCE_CUSTOM.x * TAU;
	float time = TIME * 0.38 + phase;
	VERTEX += vec3(cos(time) * 3.7, sin(time * 0.74) * 3.0, sin(time) * 3.7);
}

void fragment() {
	float shimmer = 0.7 + 0.3 * sin(TIME * 0.83 + phase);
	ALBEDO = vec3(0.10, 0.25, 0.30) * shimmer;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	var particle := BoxMesh.new()
	particle.size = Vector3(0.7, 1.0, 0.7)
	particle.material = material

	var dust := MultiMesh.new()
	dust.transform_format = MultiMesh.TRANSFORM_3D
	dust.use_custom_data = true
	dust.mesh = particle
	dust.instance_count = 132
	for index in range(dust.instance_count):
		var distance := rng.randf_range(radius * 0.63, radius * 2.2)
		var altitude := rng.randf_range(0.3, 5.6) if distance < radius else rng.randf_range(-6.0, 9.0)
		var location := _radial(rng.randf_range(0.0, TAU), distance, altitude)
		var size := rng.randf_range(0.018, 0.052)
		dust.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * size), location))
		dust.set_instance_custom_data(index, Color(rng.randf(), 0, 0))
	var view := MultiMeshInstance3D.new()
	view.multimesh = dust
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)

func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func _flat_mesh(surface: SurfaceTool, material: Material) -> void:
	var view := _mesh(surface.commit(), Vector3.ZERO, material)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _polygon(surface: SurfaceTool, points: PackedVector2Array, y: float) -> void:
	var indices := Geometry2D.triangulate_polygon(points)
	for index in range(0, indices.size(), 3):
		_floor_triangle(surface, points[indices[index]], points[indices[index + 1]], points[indices[index + 2]], y)


func _floor_triangle(surface: SurfaceTool, u: Vector2, v: Vector2, w: Vector2, y: float) -> void:
	if (v - u).cross(w - u) < 0.0:
		var temp := v
		v = w
		w = temp
	surface.set_normal(Vector3.UP)
	surface.add_vertex(Vector3(u.x, y, u.y))
	surface.add_vertex(Vector3(v.x, y, v.y))
	surface.add_vertex(Vector3(w.x, y, w.y))


func _dash(surface: SurfaceTool, first: Vector2, last: Vector2, width: float, y: float) -> void:
	var normal := (last - first).normalized().orthogonal() * width * 0.5
	_floor_triangle(surface, first - normal, first + normal, last + normal, y)
	_floor_triangle(surface, first - normal, last + normal, last - normal, y)


func _trace(surface: SurfaceTool, points: PackedVector2Array, width: float, y: float) -> void:
	for index in range(points.size() - 1):
		_dash(surface, points[index], points[index + 1], width, y)


func _arc(surface: SurfaceTool, radius: float, width: float, first: float, last: float,
		steps: int, y: float) -> void:
	for index in range(steps):
		var angle := lerpf(first, last, float(index) / float(steps))
		var next := lerpf(first, last, float(index + 1) / float(steps))
		var a := _point(angle, radius - width * 0.5)
		var b := _point(angle, radius + width * 0.5)
		var c := _point(next, radius + width * 0.5)
		var d := _point(next, radius - width * 0.5)
		_floor_triangle(surface, a, b, c, y)
		_floor_triangle(surface, a, c, d, y)


func _point(angle: float, radius: float) -> Vector2:
	return Vector2(sin(angle), -cos(angle)) * radius

func _radial(angle: float, radius: float, y: float) -> Vector3:
	return Vector3(sin(angle) * radius, y, -cos(angle) * radius)


func _material(color: Color, roughness: float, emission := Color.BLACK, energy := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	if energy > 0.0:
		material.emission_enabled = true
		material.emission = emission
		material.emission_energy_multiplier = energy
	return material


func _mesh(mesh: Mesh, position: Vector3, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	view.position = position
	if parent == null:
		add_child(view)
	else:
		parent.add_child(view)
	return view


func _box(parent: Node3D, position: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(box, position, material, parent)


func _cylinder(position: Vector3, top: float, bottom: float, height: float, material: Material, segments: int) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = top
	cylinder.bottom_radius = bottom
	cylinder.height = height
	cylinder.radial_segments = segments
	cylinder.rings = 0
	return _mesh(cylinder, position, material)
