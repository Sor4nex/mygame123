extends Node3D

const T := preload("res://scripts/tuning.gd")
const SLICE := "1H_Melee_Attack_Slice_Horizontal"
const CHOP := "2H_Melee_Attack_Chop"
const CLIPS := [SLICE, "1H_Melee_Attack_Slice_Diagonal", "2H_Melee_Attack_Slice"]
const TRAIL_LIFE := 0.14
const TRAIL_ANGLE_STEP := PI / 36.0
const SPIN_TIME := T.SPIN_TIME
const Motion := preload("res://scripts/katana_motion.gd")
const Baker := preload("res://lab/pose_baker.gd")
var style := 0
var _katana: MeshInstance3D
var _katana_scale := 1.0
var _bones: Array[int] = []
var _fingers := {}
var _clavicles := {}
var _guard_hand: Transform3D
var _base_model: Transform3D
var _overrides: Array[Transform3D] = []

class TrailPoint:
	var tip: Vector3
	var outer: Vector3
	var inward: Vector3
	var time: float
	var phase: float
	var stroke: int
	var accent: float
	var charged: float

var _knight: Node3D
var _skeleton: Skeleton3D
var _hand: int
var _player: AnimationPlayer
var _weapon: Node3D
var _hilt: Node3D
var _steel: Node3D
var _extension: MeshInstance3D
var _trail: MeshInstance3D
var _trail_mesh: ImmediateMesh
var _soul_pulse := 0.0
var _fabric: ShaderMaterial
var _blade_glow: StandardMaterial3D
var _trail_points: Array[TrailPoint] = []
var _trail_clock := 0.0
var _stroke := 0
var _trail_phase := -1.0
var _trail_spin := false
var _trail_combo := -1
var _trail_time := 0.0
var _trail_transform := Transform3D.IDENTITY
var _trail_grip := Vector3.ZERO
var _recovery := 0.0
var combo := 0
var reach_scale := 1.0
var dojo_radius: float = 0.0
const Ranger := preload("res://scripts/ranger.gd")
const Fighter := preload("res://scripts/fighter.gd")
var fighter: Fighter
var ranger: Ranger
var classic := "--classic-hero" in OS.get_cmdline_user_args()
var _was_swinging := false

func setup(lab := false) -> void:
	# The GLB contains the texture and all animation clips, including for the portable PCK.
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var path := "res://assets/Knight.glb" if classic else "res://assets/Swordsman.glb"
	var status := doc.append_from_buffer(FileAccess.get_file_as_bytes(path), "", state)
	if status != OK:
		push_error(path + ": " + error_string(status))
		return
	_knight = doc.generate_scene(state)
	add_child(_knight)
	_knight.rotation.y = PI
	if classic:
		_skeleton = _knight.get_node("Rig/Skeleton3D")
		_hand = _skeleton.find_bone("handslot.r")
		_dress_knight()
		_knight.position.y = 0.50
		fighter = Fighter.new()
		add_child(fighter)
		fighter.setup(_skeleton)
		_skeleton.get_node("handslot_l").hide()
		_skeleton.get_node("handslot_r").hide()
		_player = _knight.get_node("AnimationPlayer")
		_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for clip in ["Idle", "Running_A", "Running_Strafe_Left", "Running_Strafe_Right", "Walking_Backwards", "Jump_Idle"]:
			_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	else:
		ranger = Ranger.new()
		ranger.setup(_knight)
		_skeleton = ranger.rig
		_hand = _skeleton.find_bone("hand_r")
		_player = ranger.player
		_fabric = ranger.cloth
	var dark := _material(Color("223248"), 0.8)
	var gold := _material(Color("e6ad58"), 0.4)
	var blade := _material(Color("edffff"), 0.42, 0.65)
	_blade_glow = _material(Color("5cd6cb"), 0.56, 1.15)
	_weapon = _pivot(self, Vector3(0.58, 1.04, 0))
	_hilt = _pivot(_weapon, Vector3.ZERO)
	var grip := _faceted(_hilt, Vector3(0, 0, 0.03), 0.066, 0.066, 0.35, 7, dark)
	grip.rotation.x = PI / 2.0
	_box(_hilt, Vector3(0, 0, -0.20), Vector3(0.73, 0.12, 0.14), gold)
	for side in [-1, 1]:
		var wing := _box(_hilt, Vector3(side * 0.35, 0, -0.29), Vector3(0.11, 0.13, 0.31), gold)
		wing.rotation.y = -0.54 * side
	if classic:
		_box(_hilt, Vector3(0, 0, 0.23), Vector3(0.15, 0.15, 0.13), gold)
	else:
		gold.metallic = 0.56
		_faceted(_hilt, Vector3(0, 0, 0.24), 0.055, 0.103, 0.135, 8, gold).rotation.x = PI / 2.0
		for z in [-0.125, 0.145]:
			_faceted(_hilt, Vector3(0, 0, z), 0.077, 0.077, 0.028, 8, gold).rotation.x = PI / 2.0
		_faceted(_hilt, Vector3(0, 0, -0.21), 0.156, 0.156, 0.165, 4, gold)
		_faceted(_hilt, Vector3(0, 0, -0.21), 0.087, 0.087, 0.188, 4, _blade_glow)
	_steel = _pivot(_weapon, Vector3.ZERO)
	if classic:
		_build_blade(_blade_glow, blade)
	else:
		var steel := _material(Color("bfcedc"), 0.26, 0.11)
		steel.metallic = 0.68
		_build_blade(steel, _blade_glow)
		# A translucent edge connects the rigid sword to the gameplay reach.
		var arc := _material(Color("63efec"), 0.4, 1.1)
		arc.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		arc.albedo_color.a = 0.24
		_extension = _steel.get_child(0).duplicate() as MeshInstance3D
		_extension.material_override = arc
		_extension.scale = Vector3(0.52, 0.32, 1.0)
		_extension.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_weapon.add_child(_extension)
	_trail_mesh = ImmediateMesh.new()
	_trail = _mesh(self, _trail_mesh, Vector3.ZERO, _trail_material())
	_trail.top_level = true
	_trail.global_transform = Transform3D.IDENTITY
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pose(0.0, false, false, -1.0, false, false)
	if lab:
		return
	_hilt.hide()
	_steel.hide()
	if _extension:
		_extension.hide()
	for child in _weapon.get_children():
		child.hide()
	_katana = Motion.Sword.new().build()
	_weapon.add_child(_katana)
	if ranger:
		var baker := Baker.new(self)
		_bones = baker.ids
		_base_model = _knight.transform
		# The bake does not key clavicles, so baked moves pin them to their rest pose.
		for id in [_skeleton.find_bone("clavicle_l"), _skeleton.find_bone("clavicle_r")]:
			_clavicles[id] = _skeleton.get_bone_pose(id)
		for i in _skeleton.get_bone_count():
			if _skeleton.get_bone_name(i).get_slice("_",0) in ["index","thumb","ring","pinky","middle"]:
				_fingers[i] = _skeleton.get_bone_pose_rotation(i)
		_apply_move(0,0.0)
		_guard_hand = _hand_frame().affine_inverse()*_weapon.transform
	pose(0.0,false,false,-1.0,false,false)

func _hand_frame() -> Transform3D:
	return _knight.transform*_skeleton.get_bone_global_pose(_hand)

func _apply_move(move: int, phase: float) -> void:
	var clip := Motion.frames(move)
	var x := phase*Motion.STEPS
	var i := mini(floori(x),Motion.STEPS-1)
	var a: Array = clip[i]
	var b: Array = clip[i+1]
	_knight.transform = Motion.sample(move,phase,1)*_base_model
	for j in _bones.size():
		var bone: Transform3D = a[2][j]
		_skeleton.set_bone_pose(_bones[j],bone.interpolate_with(b[2][j],x-i))
	ranger._cape.transform = Motion.sample(move,phase,3)
	_fabric.set_shader_parameter("wind",lerpf(a[4],b[4],x-i))
	_weapon.transform = Motion.sample(move,phase)
	for id in _clavicles:
		_skeleton.set_bone_pose(id,_clavicles[id])

# The hit already happened at click time; skip the baked wind-up frames so the
# visible slash starts at the active part of the arc.
func swing_phase(swing: float) -> float:
	var move := style * 3 + combo
	var start := float(maxi(Motion.FIRST[move] - 4, 0)) / Motion.STEPS
	return lerpf(start, 1.0, clampf(swing, 0.0, 1.0))

func _katana_pose(dt: float, moving: bool, airborne: bool, swing: float, slam: bool, spin: float, dashing: bool, stride: Vector3, dash_time: float) -> void:
	if not _overrides.is_empty():
		for j in _bones.size():
			_skeleton.set_bone_pose(_bones[j],_overrides[j])
		_overrides.clear()
	_knight.transform = _base_model
	ranger.pose(dt,moving,airborne,-1,slam,-1,dashing,stride,combo,0.0,dash_time)
	for id in _bones:
		_overrides.append(_skeleton.get_bone_pose(id))
	for id in _fingers:
		_skeleton.set_bone_pose_rotation(id,_fingers[id])
	if slam:
		# Baked air and landing slam frames; the katana keeps the exact authored pose.
		_apply_move(4 if airborne else 5, 62.0 / Motion.STEPS)
	elif spin >= 0 or swing >= 0:
		_apply_move(Motion.SPIN if spin >= 0 else style * 3 + combo, spin if spin >= 0 else swing_phase(swing))
		if dashing and not stride.is_zero_approx():
			# Keep the surge readable on top of the baked attack pose (visuals only).
			ranger._lean_dash(stride.normalized(), true, clampf(ranger._dash / maxf(0.001, dash_time), 0.0, 1.0))
			ranger.cloth.set_shader_parameter("wind", ranger._flow)
	elif not (moving or airborne or dashing or ranger._land>0):
		_apply_move(0,0)
	else:
		# Carry the same two-handed grip in chest space during locomotion.
		var guard: Array = Motion.frames(0)[0][2]
		for j in range(6,12):
			_skeleton.set_bone_pose(_bones[j],guard[j])
		_weapon.transform = _hand_frame()*_guard_hand


func _dress_knight() -> void:
	# Colors and the split diamond on the cloak match the seal on the arena floor.
	var fabric := ShaderMaterial.new()
	fabric.shader = Shader.new()
	fabric.shader.code = """
shader_type spatial;
render_mode cull_disabled;
uniform float pulse = 0.0;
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
	float wave = 1.0 - smoothstep(0.0, 0.21, abs(length(p) - (1.0 - pulse) * 0.65));
	EMISSION += vec3(0.16, 1.30, 1.08) * (mark + 0.46 * wave) * pulse;
	ROUGHNESS = 0.87;
}
"""
	var cape: MeshInstance3D = _skeleton.get_node("chest/Knight_Cape")
	cape.material_override = fabric
	_fabric = fabric

func absorb() -> void:
	_soul_pulse = 1.0

func fade_pulse(dt: float) -> void:
	if _soul_pulse > 0.0:
		_soul_pulse = maxf(0.0, _soul_pulse - dt * 4.3) if dt > 0.0 else 0.0
		_fabric.set_shader_parameter("pulse", _soul_pulse)

func fade_trail(dt: float) -> void:
	_trail_clock += dt
	_draw_trail()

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
		spin := -1.0, dashing := false, stride := Vector3.ZERO, dash_time: float = T.DASH_TIME) -> void:
	if not _player:
		return
	if dt == 0:
		_was_swinging = false
		_recovery = 0.0
		_trail_points.clear()
		_trail_phase = -1.0
		_trail_clock = 0.0
		_player.play("Idle" if classic else "Sword_Idle", 0.0)
		_player.advance(0.0)
	if _was_swinging and swing < 0:
		_recovery = 0.095
	_was_swinging = swing >= 0 and not slam
	_knight.rotation = Vector3(0, PI, 0)
	if ranger and _katana:
		_katana_pose(dt,moving,airborne,swing,slam,spin,dashing,stride,dash_time)
	elif ranger:
		ranger.pose(dt,moving,airborne,swing,slam,spin,dashing,stride,combo,_recovery,dash_time)
	elif spin >= 0.0:
		_knight.rotation.y -= TAU * spin
		_sample(SLICE, 0.23)
	elif slam:
		_sample(CHOP, 0.47 if swing >= 0 else 0.21)
	elif swing >= 0:
		_sample(CLIPS[combo], lerpf([0.14, 0.53, 0.23][combo], [0.38, 0.30, 0.58][combo], swing))
	elif airborne:
		_loop("Jump_Idle", dt, 1.25)
	elif dashing:
		_loop("Running_A", dt, 1.5 * T.DASH_TIME / maxf(0.001, dash_time))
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
	if fighter:
		fighter.update_pose()
	var grip := global_transform.affine_inverse() * _skeleton.global_transform * _skeleton.get_bone_global_pose(_hand)
	var from := grip.origin if classic else grip * Ranger.GRIP
	var tip := from + (Vector3(0.90, 0.69, -1.51) if classic else Vector3(0.97, 0.35, -1.50))
	var spinning := spin >= 0.0
	var cutting := spinning or (swing >= 0.0 and not slam)
	var phase := spin if spinning else (swing if classic or swing < 0.0 else swing_phase(swing))
	if cutting:
		tip = _trail_tip(phase, spinning)
	elif slam:
		tip = Vector3(0.05, 0.04, -2.35) if swing >= 0 else from + Vector3(0.4, 2.1, 0.55)
	elif dashing:
		tip = from + Vector3(1.05, 0.15, 2.25)
	elif _recovery > 0.0 and not airborne:
		var finish := _trail_tip(1.0, false)
		tip = from + (tip - from).slerp(finish - from, smoothstep(0.0, 0.095, _recovery))
	if _katana:
		if reach_scale != _katana_scale:
			_katana_scale = reach_scale
			_katana.free()
			_katana = Motion.Sword.new().build(reach_scale)
			_weapon.add_child(_katana)
		if classic:
			# The KayKit body has no baked sword frames: keep the hilt in its hand and
			# aim the katana at the same baked tip the gameplay sweep uses.
			if cutting:
				var offset: Vector3 = _trail_tip(phase, spinning) - from
				if offset.length_squared() > 0.000001:
					var local_tip: Vector3 = Motion.Sword.point(1, reach_scale)
					var align := Basis(Quaternion(local_tip.normalized(), offset.normalized()))
					_weapon.transform = Transform3D(align.scaled_local(Vector3.ONE * (offset.length() / local_tip.length())), from)
				else:
					_weapon.transform = Transform3D(Basis.IDENTITY, from)
			else:
				_weapon.transform = Transform3D(Basis.looking_at(tip - from), from)
		var move := Motion.SPIN if spinning else style*3+combo
		_trail_clock += dt
		if cutting and dt > 0 and phase*Motion.STEPS >= Motion.FIRST[move] and phase*Motion.STEPS <= Motion.LAST[move]:
			_record_trail(phase,_trail_tip(phase,spinning),_weapon.position,empowered,spinning)
		else:
			_trail_phase = -1
		_draw_trail()
		fade_pulse(dt)
		return
	_weapon.position = from
	var width := 1.0 if classic else 0.54
	var length_scale := from.distance_to(tip) / 2.92
	var orientation := Basis.looking_at(tip - from, Vector3.UP)
	if cutting and not spinning and not classic:
		# Align the cutting edge with the tangent, including the rising finisher.
		var tangent := _trail_tip(minf(phase + 0.02, 1.0), false) - _trail_tip(maxf(phase - 0.02, 0.0), false)
		var normal := orientation.z.cross(tangent).normalized()
		if normal.y < 0:
			normal = -normal
		orientation = Basis.looking_at(tip - from, normal)
	_weapon.basis = orientation.scaled_local(Vector3(width, width, length_scale))
	if not classic:
		# Only the spectral blade extends to the hit radius. Keep the guard in the hand.
		_extension.visible = cutting or _recovery > 0.0 or slam
		_hilt.scale.z = 0.68 / length_scale
		_steel.scale = Vector3(0.60, 0.51, 0.59 / length_scale)
	_blade_glow.emission_energy_multiplier = 1.20 if empowered else (0.86 if classic or cutting else 0.28)
	_blade_glow.albedo_color = Color("ffc779") if empowered else Color("58eadb")
	_blade_glow.emission = Color("ffa635") if empowered else Color("42efda")
	_trail_clock += dt
	if cutting and dt > 0.0:
		_record_trail(phase, tip, from, empowered, spinning)
	else:
		_trail_phase = -1.0
	_draw_trail()
	fade_pulse(dt)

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
	_mesh(_weapon if classic else _steel, surface.commit(), Vector3.ZERO, edge)
	if not classic:
		# A narrow diamond follows both sloping faces of the blade.
		var inlay := SurfaceTool.new()
		inlay.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side in [-1.0, 1.0]:
			var ridge := Vector3(0, side * 0.141, -1.43)
			var near := ridge.lerp(Vector3(0, 0.006 * side, -0.20), 0.82)
			var far := ridge.lerp(Vector3(0, 0.006 * side, -2.92), 0.88)
			for lateral in [-1.0, 1.0]:
				var flank := ridge.lerp(Vector3(lateral * 0.25, 0.006 * side, -1.43), 0.20)
				if side * lateral > 0.0:
					_triangle(inlay, ridge, flank, near)
					_triangle(inlay, ridge, far, flank)
				else:
					_triangle(inlay, ridge, near, flank)
					_triangle(inlay, ridge, flank, far)
		inlay.generate_normals()
		_mesh(_steel, inlay.commit(), Vector3.ZERO, inner).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	for side in [-1, 1]:
		var inset := _box(_weapon, Vector3(0, 0.12 * side, -1.48), Vector3(0.055, 0.035, 0.96), inner)
		inset.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _trail_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
void fragment() {
	float across = UV.x;
	float body = smoothstep(0.0, 0.055, across) * pow(1.0 - across, 1.65);
	float edge = smoothstep(0.0, 0.022, across) * (1.0 - smoothstep(0.035, 0.104, across));
	float filament = (across - 0.26 - 0.025 * sin(UV.y * 19.0)) / 0.037;
	float inner = exp(-filament * filament);
	vec3 cyan = mix(vec3(0.02, 0.65, 1.10), vec3(0.02, 0.95, 0.65), across);
	vec3 wash = mix(cyan, vec3(1.20, 0.42, 0.07), COLOR.g * 0.52);
	vec3 ice = vec3(0.62, 1.55, 1.90);
	vec3 gold = vec3(2.15, 1.33, 0.43);
	ALBEDO = mix(wash, mix(ice, gold, COLOR.r), edge) + mix(ice, gold, COLOR.r) * inner * 0.12;
	ALPHA = COLOR.a * (body * 0.41 + edge * 0.54 + inner * 0.08);
}
"""
	return material


func _record_trail(phase: float, tip: Vector3, grip: Vector3, charged: bool, spinning: bool) -> void:
	var tip_world := to_global(tip)
	var grip_world := to_global(grip)
	var new_stroke := _trail_phase < 0.0 or phase < _trail_phase or spinning != _trail_spin or combo != _trail_combo
	if new_stroke:
		_stroke += 1
		_trail_phase = Motion.FIRST[Motion.SPIN if spinning else style*3+combo]/float(Motion.STEPS)
		_trail_time = _trail_clock - (phase-_trail_phase) * (SPIN_TIME if spinning else T.SWING_TIME)
		_trail_transform = global_transform
		_trail_grip = grip_world
		_append_trail_point(_trail_transform * _trail_tip(_trail_phase, spinning), grip_world, _trail_time, 0.0, charged, spinning)

	var sweep := TAU if spinning else deg_to_rad(T.ANGLE)
	var span := phase - _trail_phase if spinning else T.cut_phase(combo, phase) - T.cut_phase(combo, _trail_phase)
	var sections := ceili(maxf(span, phase - _trail_phase) * sweep / TRAIL_ANGLE_STEP)
	for index in range(1, sections + 1):
		var fraction := float(index) / sections
		var intermediate := lerpf(_trail_phase, phase, fraction)
		var frame := _trail_transform.interpolate_with(global_transform, fraction)
		_append_trail_point(
			frame * _trail_tip(intermediate, spinning), _trail_grip.lerp(grip_world, fraction),
			lerpf(_trail_time, _trail_clock, fraction), intermediate, charged, spinning)
	if sections > 0:
		_trail_time = _trail_clock

	# A repeated network phase moves the head with the visible blade without adding another segment.
	if not _trail_points.is_empty() and _trail_points[-1].stroke == _stroke:
		_trail_points[-1].tip = tip_world
		_trail_points[-1].outer = _trail_outer(tip_world, spinning)
		_trail_points[-1].inward = (grip_world - tip_world).normalized()
	_trail_phase = phase
	_trail_transform = global_transform
	_trail_grip = grip_world
	_trail_combo = combo
	_trail_spin = spinning


func _trail_tip(phase: float, spinning: bool) -> Vector3:
	if _katana:
		return Motion.sample(Motion.SPIN if spinning else style*3+combo,phase)*Motion.Sword.point(1,reach_scale)
	if not spinning:
		phase = T.cut_phase(combo, phase)
	var angle := phase * TAU if spinning else _swing_angle(phase)
	return _radial(angle, T.REACH, 1.04 if spinning else _blade_height(phase), spinning)


func _trail_outer(tip: Vector3, spinning: bool) -> Vector3:
	if spinning or dojo_radius <= 0.0:
		return tip
	var offset := Vector3(tip.x - global_position.x, 0.0, tip.z - global_position.z)
	var distance := offset.length()
	if distance <= 0.0001 or dojo_radius <= distance:
		return tip
	return Vector3(global_position.x, tip.y, global_position.z) + offset * (dojo_radius / distance)


func _append_trail_point(tip: Vector3, grip: Vector3, time: float, phase: float, charged: bool, spinning: bool) -> void:
	var point := TrailPoint.new()
	point.tip = tip
	point.outer = _trail_outer(tip, spinning)
	point.inward = (grip - tip).normalized()
	point.time = time
	point.phase = phase
	point.stroke = _stroke
	point.charged = 1.0 if charged else 0.0
	point.accent = 0.9 if charged or (combo == 2 and not spinning) else 0.0
	_trail_points.append(point)


func _draw_trail() -> void:
	while not _trail_points.is_empty() and _trail_clock - _trail_points[0].time >= TRAIL_LIFE:
		_trail_points.pop_front()
	_trail_mesh.clear_surfaces()
	_trail.visible = false
	for index in range(1, _trail_points.size()):
		var older := _trail_points[index - 1]
		var newer := _trail_points[index]
		if older.stroke != newer.stroke:
			continue
		if not _trail.visible:
			_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			_trail.visible = true
		_trail_vertex(older, 0.0)
		_trail_vertex(older, 1.0)
		_trail_vertex(newer, 0.0)
		_trail_vertex(newer, 0.0)
		_trail_vertex(older, 1.0)
		_trail_vertex(newer, 1.0)
	if _trail.visible:
		_trail_mesh.surface_end()


func _trail_vertex(point: TrailPoint, across: float) -> void:
	var life := 1.0 - (_trail_clock - point.time) / TRAIL_LIFE
	var taper := pow(life, 0.7) * lerpf(0.24, 1.0, smoothstep(0.0, 0.18, point.phase))
	var width := lerpf(1.32, 1.58, point.accent) * taper
	_trail_mesh.surface_set_uv(Vector2(across, point.phase))
	_trail_mesh.surface_set_color(Color(point.accent, point.charged, 0.0, pow(life, 1.45)))
	var vertex: Vector3 = point.outer.lerp(point.tip + point.inward * width, across)
	_trail_mesh.surface_add_vertex(vertex)


func _blade_height(phase: float) -> float:
	return T.cut_height(combo, phase)

func _swing_angle(swing: float) -> float:
	if combo == 1:
		swing = 1.0 - swing
	return deg_to_rad(lerpf(-T.ANGLE * 0.5, T.ANGLE * 0.5, clampf(swing, 0.0, 1.0)))


func _radial(angle: float, radius: float, y: float, spin := false) -> Vector3:
	if not spin:
		radius *= reach_scale * T.reach_scale(angle)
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
