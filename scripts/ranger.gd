extends RefCounted

const T := preload("res://scripts/tuning.gd")
# Fractions of the Quaternius clips where the fist crosses the attack sector.
# The melee simulation drives the clock, including when a strike pauses on impact.
const CUTS := ["Sword_Combo_A", "Sword_Combo_C", "Sword_Combo_B"]
const START := [0.425, 0.015, 0.072]
const END := [0.675, 0.177, 0.218]
const GRIP := Vector3(-0.028, 0.077, 0.002)
const SCALE := 1.18
var rig: Skeleton3D
var player: AnimationPlayer
var model: Node3D
var cloth := ShaderMaterial.new()
var _cape := MeshInstance3D.new()
var _clock := 0.0
var _air := 0.0
var _land := 0.0
var _head: int
var _head_pose: Transform3D
var _bent := false
var _dash := 0.0
var _lean := 0.0
var _flow := 0.0
var _pelvis: int
var _spine: int
var _steered := false
var _hips_pose: Transform3D
var _spine_pose: Transform3D
var _neck: int
var _chest: int
var _feet: PackedInt32Array

func setup(body: Node3D) -> void:
	model = body
	model.scale = Vector3.ONE * SCALE
	rig = model.get_node("Armature/Skeleton3D")
	player = model.get_node("AnimationPlayer")
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in ["Sword_Idle", "Sprint_Loop", "Jog_Fwd_Loop"]:
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_pelvis = rig.find_bone("pelvis")
	_spine = rig.find_bone("spine_01")
	_chest = rig.find_bone("spine_03")
	_head = rig.find_bone("Head")
	_neck = rig.find_bone("neck_01")
	for key in ["foot_l", "foot_r", "ball_l", "ball_r"]:
		_feet.append(rig.find_bone(key))
	# Keep the baked leather, normal and roughness maps. Dye cloth separately.
	var dyes := {"Hood":"479da5", "Body":"6d9db3", "Arms":"5e8294", "Legs":"6c758b",
		"Bracers":"c5935b", "Pauldron":"ffce83", "Feet":"9e856c"}
	for piece in dyes:
		var mesh: MeshInstance3D = rig.get_node("Costume_Ranger_" + piece)
		var material: StandardMaterial3D = mesh.get_active_material(0).duplicate()
		material.albedo_color = Color(dyes[piece])
		mesh.set_surface_override_material(0, material)
	_build_cape()

func _sample(clip: String, phase: float) -> void:
	if player.current_animation != clip:
		player.play(clip, 0.0)
		player.advance(0.0)
	player.seek(player.current_animation_length * phase, true)

func _loop(clip: String, dt: float, speed: float) -> void:
	if player.current_animation != clip:
		player.play(clip, 0.09)
	player.advance(dt * speed)

func pose(dt: float, moving: bool, airborne: bool, swing: float, slam: bool,
		spin: float, dashing: bool, stride: Vector3, combo: int, recovery: float,
		dash_time: float = T.DASH_TIME) -> void:
	# Some clips have no spine track. Undo the previous procedural turn before
	# sampling so it cannot accumulate or carry over into idle and attacks.
	if _bent:
		rig.set_bone_pose(_head, _head_pose)
		_bent = false
	if _steered:
		rig.set_bone_pose(_pelvis, _hips_pose)
		rig.set_bone_pose(_spine, _spine_pose)
		_steered = false
	if dt == 0:
		_air = 0.0
		_land = 0.0
		_dash = 0.0
		_flow = 0.0
		_lean = 0.0
		_clock = 0.0
		_sample("Sword_Idle", 0.0)
	_clock += dt
	if _air > 0.0 and not airborne and not slam:
		_land = 0.12
	_air = _air + dt if airborne else 0.0
	_dash = _dash + dt if dashing else 0.0
	_land = maxf(0, _land - dt)
	var steering := 0.0
	var steer_legs := false
	if spin >= 0.0:
		model.rotation.y -= spin * TAU
		_sample("Sword_Sweep", 0.47 + 0.10 * spin)
	elif slam:
		_sample("Sword_Slam", 0.32 if swing >= 0 else 0.204)
	elif swing >= 0.0:
		_sample(CUTS[combo], lerpf(START[combo], END[combo], swing))
	elif airborne:
		_sample("Leap", 0.08 + 0.28 * clampf(_air / 0.78, 0.0, 1.0))
	elif dashing:
		# Blend into the lunge clip and play it smoothly across the whole dash.
		if player.current_animation != "Sword_Dash":
			player.play("Sword_Dash", 0.06)
			player.advance(0.0)
		player.seek(player.current_animation_length * dash_clip_phase(_dash, maxf(0.001, dash_time)), true)
	elif recovery > 0.0:
		_sample(CUTS[combo], END[combo] + (1.0 - recovery / 0.095) * 0.045)
	elif _land > 0.0 and not moving:
		_sample("Jump_Land", lerpf(0.14, 0.65, 1.0 - _land / 0.12))
	elif moving:
		var reverse := stride.z > 0.18
		var forward := -stride if reverse else stride
		steering = clampf(atan2(-forward.x, -forward.z), -PI/2, PI/2)
		steer_legs = true
		var sprint := not reverse and absf(stride.x) < 0.62
		var rate := lerpf(0.65, 1.58 if sprint else 2.0, stride.length())
		_loop("Sprint_Loop" if sprint else "Jog_Fwd_Loop", dt, -rate if reverse else rate)
	else:
		_loop("Sword_Idle", dt, 1.0)
	_lean = lerpf(_lean, steering, 1.0 - exp(-dt * 22.0))
	if steer_legs:
		# Turn the leg cycle into the travel direction while the upper body keeps aiming.
		_hips_pose = rig.get_bone_pose(_pelvis)
		_spine_pose = rig.get_bone_pose(_spine)
		_steered = true
		var chest := rig.get_bone_global_pose(_spine)
		var hips := rig.get_bone_global_pose(_pelvis)
		hips.basis = Basis(Vector3.UP, _lean) * hips.basis
		rig.set_bone_global_pose(_pelvis, hips)
		chest.origin = rig.get_bone_global_pose(_spine).origin
		chest.basis = Basis(Vector3.UP, _lean * 0.20) * chest.basis
		rig.set_bone_global_pose(_spine, chest)
	if dashing and not stride.is_zero_approx():
		_lean_dash(stride.normalized(), swing >= 0.0, clampf(_dash / maxf(0.001, dash_time), 0.0, 1.0))
	# Root motion belongs to the game. Match the boots to the floor without
	# cancelling the airborne part of the running cycle.
	var sole := INF
	for i in _feet.size():
		var bone := rig.get_bone_global_pose(_feet[i])
		sole = minf(sole, bone.origin.y - (0.082 if i < 2 else 0.016))
	model.position.y = -clampf(sole, -0.22, 0.045) * SCALE if not airborne else 0.0
	var wind := 1.0 if dashing or airborne or spin >= 0 else (0.63 if moving else 0.0)
	_flow = lerpf(_flow, wind, 1.0 - exp(-dt * 12.0))
	_move_cape()

func _build_cape() -> void:
	# A folded, tapered back panel, anchored to the shoulder line.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 15:
		for col in 17:
			var u := col / 16.0
			var v := row / 14.0
			var x := u * 2.0 - 1.0
			surface.set_uv(Vector2(u,v))
			surface.add_vertex(Vector3(x * (0.17 + v * 0.145),
				-v * (0.82 - 0.12 * absf(x)), -0.05 - 0.15 * v - 0.045 * sin(v * PI)))
			if col < 16 and row < 14:
				var k := row * 17 + col
				for idx in [k, k+1, k+17, k+1, k+18, k+17]:
					surface.add_index(idx)
	surface.generate_normals()
	_cape.mesh = surface.commit()
	cloth.shader = Shader.new()
	cloth.shader.code = """
shader_type spatial;
render_mode cull_disabled;
uniform float wind;
uniform float clock;
uniform float pulse;
void vertex() {
	float t = UV.y;
	float ripples = sin(UV.x * 26.0 + t * 1.8 + sin(clock * 3.7));
	VERTEX.z -= (0.42 * wind + 0.055 * sin(clock * 5.0 + t * 4.0)) * t * t;
	VERTEX.z += ripples * (0.011 + 0.022 * t);
	VERTEX.y += t*t * wind * (0.32 + 0.04 * ripples);
	VERTEX.x += sin(clock * 4.0 - t * 3.2) * t * (0.022 + 0.065 * wind);
}
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.53)) * vec2(1.0,1.20);
	float outline = abs(abs(p.x) + abs(p.y)*0.84 - 0.246);
	float split = abs(p.x + sign(p.y)*0.039 - p.y*0.43);
	float mark = max(1.0-smoothstep(0.019,0.030,outline),
		(1.0-smoothstep(0.018,0.032,split))*(1.0-smoothstep(0.15,0.22,abs(p.y))));
	float hem = min(0.5-abs(p.x),1.0-UV.y);
	mark = max(mark, 1.0-smoothstep(0.005,0.012,abs(hem-0.037)));
	float fold = 0.88 + 0.12*cos(UV.x*26.0+UV.y*1.8+sin(clock*3.7));
	vec3 base = mix(vec3(0.006,0.05,0.082),vec3(0.009,0.34,0.36),UV.y);
	ALBEDO = mix(base,vec3(1.0,0.64,0.22),mark)*fold;
	EMISSION = base*0.27 + vec3(0.86,0.42,0.09)*mark + vec3(0.15,1.4,1.08)*pulse*(mark+0.27);
	ROUGHNESS = 0.86;
}
"""
	_cape.material_override = cloth
	model.add_child(_cape)

func _move_cape() -> void:
	var pose := rig.get_bone_global_pose(_chest)
	var rest := rig.get_bone_global_rest(_chest)
	var frame := (pose.basis * rest.basis.inverse()).orthonormalized()
	var neck := rig.get_bone_global_pose(_neck).origin
	var back := -frame.z
	var up := Vector3.UP.lerp(frame.y, 0.46).normalized()
	var right := back.cross(up).normalized()
	_cape.transform = Transform3D(Basis(right, up, right.cross(up)), neck + back * 0.123 - frame.y * 0.042)
	cloth.set_shader_parameter("clock", _clock)
	cloth.set_shader_parameter("wind", _flow)


static func dash_clip_phase(elapsed: float, total: float) -> float:
	var p := clampf(elapsed / maxf(total, 0.001), 0.0, 1.0)
	return lerpf(0.10, 0.42, p * p * (3.0 - 2.0 * p))

func _lean_dash(direction: Vector3, attacking: bool, progress := -1.0) -> void:
	# The imported mesh faces +Z, while the actor looks down -Z.
	var travel := Vector3(-direction.x, 0, -direction.z)
	var hips := rig.get_bone_global_pose(_pelvis).origin
	var upright := (rig.get_bone_global_pose(_neck).origin - hips).normalized()
	var angle_deg := 24.0 if attacking else 38.0
	if progress >= 0.0:
		angle_deg = lerpf(42.0, 6.0, smoothstep(0.0, 1.0, progress)) * (0.72 if attacking else 1.0)
	var angle := deg_to_rad(angle_deg)
	var desired := Vector3.UP * cos(angle) + travel * sin(angle)
	var bend := Basis(Quaternion(upright, desired))
	_spine_pose = rig.get_bone_pose(_spine)
	_hips_pose = rig.get_bone_pose(_pelvis)
	_head_pose = rig.get_bone_pose(_head)
	_steered = true
	_bent = true
	var spine := rig.get_bone_global_pose(_spine)
	spine.basis = bend * spine.basis
	rig.set_bone_global_pose(_spine, spine)
	var head := rig.get_bone_global_pose(_head)
	head.basis = rig.get_bone_global_rest(_head).basis
	rig.set_bone_global_pose(_head, head)
