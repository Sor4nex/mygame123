extends Node3D

const T := preload("res://scripts/tuning.gd")
const SLICE := "1H_Melee_Attack_Slice_Horizontal"
const CHOP := "2H_Melee_Attack_Chop"
var _knight: Node3D
var _skeleton: Skeleton3D
var _hand: int
var _player: AnimationPlayer
var _weapon: Node3D
var _trail: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _blade_glow: StandardMaterial3D
var _trail_color := Color("77f3e5")
var _recovery := 0.0
var combo := 0
const CLIPS := [SLICE, "1H_Melee_Attack_Slice_Diagonal", "2H_Melee_Attack_Slice"]
var fighter := preload("res://scripts/fighter.gd").new()
var _was_swinging := false

func setup() -> void:
	# The GLB contains the texture and all animation clips, including for the portable PCK.
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var status := doc.append_from_buffer(FileAccess.get_file_as_bytes("res://assets/Knight.glb"), "", state)
	if status != OK:
		push_error("Knight.glb: " + error_string(status))
		return
	_knight = doc.generate_scene(state)
	add_child(_knight)
	_knight.rotation.y = PI
	_skeleton = _knight.get_node("Rig/Skeleton3D")
	_hand = _skeleton.find_bone("handslot.r")
	_dress_knight()
	_knight.position.y = 0.50
	add_child(fighter)
	fighter.setup(_skeleton)
	_skeleton.get_node("handslot_l").hide()
	_skeleton.get_node("handslot_r").hide()
	_player = _knight.get_node("AnimationPlayer")
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in ["Idle", "Running_A", "Running_Strafe_Left", "Running_Strafe_Right", "Walking_Backwards", "Jump_Idle"]:
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var dark := _material(Color("223248"), 0.8)
	var gold := _material(Color("e6ad58"), 0.4)
	var blade := _material(Color("edffff"), 0.42, 0.65)
	_blade_glow = _material(Color("5cd6cb"), 0.56, 1.15)
	_weapon = _pivot(self, Vector3(0.58, 1.04, 0))
	var grip := _faceted(_weapon, Vector3(0, 0, 0.03), 0.066, 0.066, 0.35, 7, dark)
	grip.rotation.x = PI / 2.0
	_box(_weapon, Vector3(0, 0, -0.20), Vector3(0.73, 0.12, 0.14), gold)
	for side in [-1, 1]:
		var wing := _box(_weapon, Vector3(side * 0.35, 0, -0.29), Vector3(0.11, 0.13, 0.31), gold)
		wing.rotation.y = -0.54 * side
	_box(_weapon, Vector3(0, 0, 0.23), Vector3(0.15, 0.15, 0.13), gold)
	_build_blade(_blade_glow, blade)
	_trail_mesh = ImmediateMesh.new()
	var trail_material := StandardMaterial3D.new()
	trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_material.vertex_color_use_as_albedo = true
	trail_material.no_depth_test = true
	trail_material.render_priority = 3
	trail_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_trail = _mesh(self, _trail_mesh, Vector3.ZERO, trail_material)
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pose(0.0, false, false, -1.0, false, false)


func _dress_knight() -> void:
	# Colors and the split diamond on the cloak match the seal on the arena floor.
	var fabric := ShaderMaterial.new()
	fabric.shader = Shader.new()
	fabric.shader.code = """
shader_type spatial;
render_mode cull_disabled;
varying vec2 cloth;
void vertex() {
	cloth = vec2(VERTEX.x, -VERTEX.y);
}
void fragment() {
	vec2 p = vec2(cloth.x, cloth.y - 0.62);
	float edge = abs(abs(p.x) + 0.70 * abs(p.y) - 0.207);
	float mark = 1.0 - smoothstep(0.018, 0.028, edge);
	float slit = abs(p.x + sign(p.y)*0.036 - p.y*0.41);
	mark = max(mark, (1.0-smoothstep(0.018,0.038,slit))*(1.0-smoothstep(0.16,0.22,abs(p.y))));
	mark = max(mark, 1.0-smoothstep(0.018,0.027,abs(cloth.y-1.02)));
	vec3 base = mix(vec3(0.002,0.034,0.089),vec3(0.006,0.41,0.41),smoothstep(0.15,1.15,cloth.y));
	ALBEDO = mix(base,vec3(1.,0.65,0.24),mark);
	EMISSION = vec3(0.07,0.8,0.68)*0.09 + vec3(0.75,0.34,0.08)*mark;
	ROUGHNESS = 0.87;
}
"""
	var cape: MeshInstance3D = _skeleton.get_node("chest/Knight_Cape")
	cape.material_override = fabric

# Drive clips from the same clock as the combat sector, even during hit stop.
func _sample(clip: String, phase: float) -> void:
	if _player.current_animation != clip:
		_player.play(clip, 0.0)
		_player.advance(0.0)
	_player.seek(_player.current_animation_length * phase, true)

func _loop(clip: String, dt: float, speed: float) -> void:
	if _player.current_animation != clip:
		_player.play(clip, 0.07)
	_player.advance(dt * speed)

func pose(dt: float, moving: bool, airborne: bool, swing: float, empowered: bool, slam: bool,
		spin := -1.0, dashing := false, stride := Vector3.ZERO) -> void:
	if not _player:
		return
	if dt == 0:
		_was_swinging = false
		_recovery = 0.0
		_player.play("Idle", 0.0)
		_player.advance(0.0)
	if _was_swinging and swing < 0:
		_recovery = 0.095
	_was_swinging = swing >= 0 and not slam
	var angle := 0.0
	_knight.rotation = Vector3(0, PI, 0)
	if spin >= 0.0:
		angle = TAU * spin
		_knight.rotation.y -= angle
		_sample(SLICE, 0.23)
	elif slam:
		_sample(CHOP, 0.47 if swing >= 0 else 0.21)
	elif swing >= 0:
		angle = _swing_angle(swing)
		_sample(CLIPS[combo], lerpf([0.14, 0.53, 0.23][combo], [0.38, 0.30, 0.58][combo], swing))
	elif airborne:
		_loop("Jump_Idle", dt, 1.25)
	elif dashing:
		_sample("Running_A", 0.26)
		_knight.rotation.x = -0.28
	elif _recovery > 0.0:
		_sample(CLIPS[combo], lerpf([0.94, 0.0, 0.98][combo], [0.38, 0.30, 0.58][combo], _recovery / 0.095))
	elif moving:
		var clip := "Running_A"
		if absf(stride.x) > 0.6:
			clip = "Running_Strafe_Right" if stride.x > 0 else "Running_Strafe_Left"
		elif stride.z > 0.4:
			clip = "Walking_Backwards"
		_loop(clip, dt, 2.45 if clip == "Walking_Backwards" else 1.55)
	else:
		_loop("Idle", dt, 1.0)
	_recovery = maxf(0, _recovery - dt)

	# Follow the animated grip, while keeping the sword tip on the exact gameplay arc.
	fighter.update_pose()
	var grip := global_transform.affine_inverse() * _skeleton.global_transform * _skeleton.get_bone_global_pose(_hand)
	var from := grip.origin
	var tip := from + Vector3(0.90, 0.69, -1.51)
	_trail.visible = (swing >= 0 and not slam) or spin >= 0
	if _trail.visible:
		tip = _radial(angle, T.REACH, 1.04 if spin >= 0 else _blade_height(swing), spin >= 0)
		_draw_trail(spin if spin >= 0 else swing, empowered, spin >= 0)
	elif slam:
		tip = Vector3(0.05, 0.04, -2.35) if swing >= 0 else from + Vector3(0.4, 2.1, 0.55)
	elif dashing:
		tip = from + Vector3(1.05, 0.15, 2.25)
	elif _recovery > 0.0 and not airborne:
		tip = tip.lerp(_radial(_swing_angle(1.0), T.REACH, _blade_height(1.0)), _recovery / 0.095)
	_weapon.position = from
	_weapon.basis = Basis.looking_at(tip - from, Vector3.UP).scaled_local(Vector3(1, 1, from.distance_to(tip) / 2.92))
	_blade_glow.emission_energy_multiplier = 1.20 if empowered else 0.86
	_blade_glow.albedo_color = Color("ffc779") if empowered else Color("58eadb")
	_blade_glow.emission = Color("ffa635") if empowered else Color("42efda")

func _build_blade(edge: Material, inner: Material) -> void:
	var shape := PackedVector2Array([
		Vector2(0, -2.92), Vector2(0.235, -2.43), Vector2(0.255, -0.58),
		Vector2(0.33, -0.29), Vector2(0.20, -0.20), Vector2(-0.20, -0.20),
		Vector2(-0.33, -0.29), Vector2(-0.255, -0.58), Vector2(-0.235, -2.43),
	])
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var ridge := Vector3(0, side * 0.135, -1.43)
		for index in range(shape.size()):
			var first := shape[index]
			var next := shape[(index + 1) % shape.size()]
			var a := Vector3(first.x, 0, first.y)
			var b := Vector3(next.x, 0, next.y)
			if side > 0.0:
				_triangle(surface, ridge, a, b)
			else:
				_triangle(surface, ridge, b, a)
	surface.generate_normals()
	_mesh(_weapon, surface.commit(), Vector3.ZERO, edge)
	for side in [-1, 1]:
		var inset := _box(_weapon, Vector3(0, 0.12 * side, -1.48), Vector3(0.055, 0.035, 0.96), inner)
		inset.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _draw_trail(swing: float, empowered: bool, spin := false) -> void:
	_trail_mesh.clear_surfaces()
	if swing <= 0.001:
		return
	var start := maxf(0.0, swing - 0.48)
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for index in range(21):
		var fraction := float(index) / 20.0
		var phase := lerpf(start, swing, fraction)
		var angle := phase * TAU if spin else _swing_angle(phase)
		var opacity := pow(fraction, 1.5) * (0.86 if empowered else 0.69)
		_trail_mesh.surface_set_color(Color(Color("ffc26a") if empowered else _trail_color, opacity))
		_trail_mesh.surface_add_vertex(_radial(angle, T.REACH - 0.02, 1.09 if spin else _blade_height(phase), spin))
		_trail_mesh.surface_set_color(Color(_trail_color, 0.0))
		_trail_mesh.surface_add_vertex(_radial(angle, T.REACH - 0.02 - 1.28 * fraction, 0.97 if spin else _blade_height(phase) - 0.08, spin))
	_trail_mesh.surface_end()
	# Narrow edge remains visible when many enemies overlap the end of the blade.
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for index in 25:
		var fraction := float(index) / 24.0
		var phase := lerpf(start, swing, fraction)
		var angle := phase * TAU if spin else _swing_angle(phase)
		_trail_mesh.surface_set_color(Color(1.0, 0.96, 0.78, fraction * 0.75))
		_trail_mesh.surface_add_vertex(_radial(angle, T.REACH, 1.04 if spin else _blade_height(phase), spin))
		_trail_mesh.surface_add_vertex(_radial(angle, T.REACH - 0.055, 1.04 if spin else _blade_height(phase), spin))
	_trail_mesh.surface_end()


func _blade_height(phase: float) -> float:
	if combo == 1:
		return lerpf(0.38, 2.45, phase)
	if combo == 2:
		return lerpf(2.85, 0.32, phase)
	return 1.04

func _swing_angle(swing: float) -> float:
	if combo == 1:
		swing = 1.0 - swing
	return deg_to_rad(lerpf(-T.ANGLE * 0.5, T.ANGLE * 0.5, clampf(swing, 0.0, 1.0)))


func _radial(angle: float, radius: float, y: float, spin := false) -> Vector3:
	if not spin:
		radius *= T.reach_scale(angle)
	return Vector3(sin(angle) * radius, y, -cos(angle) * radius)


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)


func _material(color: Color, roughness: float, emission := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission
	return material


func _pivot(parent: Node3D, position: Vector3) -> Node3D:
	var pivot := Node3D.new()
	parent.add_child(pivot)
	pivot.position = position
	return pivot


func _mesh(parent: Node3D, mesh: Mesh, position: Vector3, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	parent.add_child(view)
	view.position = position
	return view


func _box(parent: Node3D, position: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(parent, box, position, material)


func _faceted(parent: Node3D, position: Vector3, top: float, bottom: float, height: float, segments: int, material: Material, squash := Vector3.ONE) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = top
	cylinder.bottom_radius = bottom
	cylinder.height = height
	cylinder.radial_segments = segments
	cylinder.rings = 0
	var view := _mesh(parent, cylinder, position, material)
	view.scale = squash
	return view


