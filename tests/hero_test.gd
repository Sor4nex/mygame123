extends SceneTree

const Game := preload("res://main.tscn")
const T := preload("res://scripts/tuning.gd")
const Motion := preload("res://scripts/katana_motion.gd")
const Sword := preload("res://lab/katana.gd")
const Baker := preload("res://lab/pose_baker.gd")
const STEP := 1.0 / 60.0
const BLADE_LENGTH := 2.92
const TOLERANCE := 0.002

var _failures := 0
var _game
var _hero
var _rig: Skeleton3D
var _player: AnimationPlayer
var _weapon: Node3D
var _right_grip := -1
var _worst_grip_error := 0.0
var _worst_radius_error := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.instantiate()
	_game.run_enabled = false
	root.add_child(_game)
	_game.set_physics_process(false)
	_game.audio.muted = true
	_hero = _game.hero
	_rig = _hero._skeleton
	_player = _hero._player
	_weapon = _hero._weapon
	_right_grip = _rig.find_bone("handslot.r" if _hero.classic else "hand_r") if _rig else -1
	var loaded := _rig != null and _player != null and _weapon != null and _right_grip >= 0
	_check(loaded, "Hero GLB loads with a skeleton, animation player and right grip")
	if loaded:
		_check(_player.current_animation == ("Idle" if _hero.classic else "Sword_Idle"), "starts in idle")
		_test_locomotion()
		_test_jump()
		_test_swing_and_turning()
		if not _hero.classic:
			_test_ranger()
			_test_running_heading()
		print("Worst grip offset: %.6f m; worst blade tip error: %.6f m" % [_worst_grip_error, _worst_radius_error])
	_game.free()
	quit(0 if _failures == 0 else 1)


func _test_locomotion() -> void:
	var left_foot := _rig.find_bone("foot.l" if _hero.classic else "foot_l")
	_check(left_foot >= 0, "left foot bone exists")
	var moves: Array[Vector3] = [Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK]
	var clips := ["Running_A", "Running_Strafe_Right", "Running_Strafe_Left", "Walking_Backwards"]
	if not _hero.classic:
		clips = ["Sprint_Loop", "Jog_Fwd_Loop", "Jog_Fwd_Loop", "Jog_Fwd_Loop"]
	for index in moves.size():
		var clip: String = clips[index]
		var grip_ok := true
		for frame in 7:
			_hero.pose(STEP, true, false, -1.0, false, false, -1.0, false, moves[index])
			grip_ok = _grip_follows_hand() and grip_ok
		var clock := _player.current_animation_position
		var foot := _rig.get_bone_global_pose(left_foot)
		for frame in 6:
			_hero.pose(STEP, true, false, -1.0, false, false, -1.0, false, moves[index])
			grip_ok = _grip_follows_hand() and grip_ok
		_check(_player.current_animation == clip and not is_equal_approx(_player.current_animation_position, clock)
			and not _rig.get_bone_global_pose(left_foot).is_equal_approx(foot), "%s advances and moves a leg" % clip)
		_check(grip_ok, "sword grip stays in hand throughout %s" % clip)


func _test_jump() -> void:
	_game.jump()
	var grip_ok := true
	var reached_air := false
	var poses_changed := false
	var initial := _rig.get_bone_global_pose(_right_grip)
	for frame in 16:
		_game.simulate(STEP, Vector3.ZERO)
		_game._show_hero(STEP, false)
		reached_air = reached_air or (_game.height > 0.30 and _player.current_animation == ("Jump_Idle" if _hero.classic else "Leap"))
		poses_changed = poses_changed or not _rig.get_bone_global_pose(_right_grip).is_equal_approx(initial)
		grip_ok = _grip_follows_hand() and grip_ok
	_check(reached_air and poses_changed, "jump lifts the hero and animates the jump pose")
	_check(grip_ok, "sword grip stays in hand throughout jump")
	for frame in 50:
		_game.simulate(STEP, Vector3.ZERO)
		_game._show_hero(STEP, false)
	_check(not _game.jumping and is_zero_approx(_game.height) and _player.current_animation == ("Idle" if _hero.classic else "Sword_Idle"),
		"landing restores grounded idle pose")


func _test_swing_and_turning() -> void:
	var directional_ok := true
	var toe := _rig.find_bone("toes.r" if _hero.classic else "ball_r")
	var foot := _rig.find_bone("foot.r" if _hero.classic else "foot_r")
	_check(toe >= 0 and foot >= 0, "right foot and toe bones exist")
	for direction in [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]:
		_game.aim = direction
		_game._show_hero(STEP, false)
		var heading: Vector3 = -_hero.global_basis.z.normalized()
		var model_heading := Vector3.ZERO
		if toe >= 0 and foot >= 0:
			model_heading = _rig.global_basis * (_rig.get_bone_global_rest(toe).origin - _rig.get_bone_global_rest(foot).origin)
			model_heading.y = 0.0
		directional_ok = directional_ok and heading.dot(direction) > 0.999 and model_heading.normalized().dot(direction) > 0.98
	_check(directional_ok, "hero and model turn toward all four cardinal aim directions")

	_game.ground = Vector3(3.0, 0.0, -2.0)
	_game.aim = Vector3.RIGHT
	_game.attack(false)
	_game.aim = Vector3.LEFT
	var grip_ok := true
	var arc_ok := true
	var facing_ok := true
	var moved := false
	var sweep_reach := 0.0
	var left := false
	var right := false
	var start_pose: Transform3D = _rig.get_bone_global_pose(_right_grip)
	var phases := [0.0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 1.0]
	for phase in phases:
		_game.combat.swing = phase
		_game._show_hero(STEP, false)
		grip_ok = _grip_follows_hand() and grip_ok
		moved = moved or not _rig.get_bone_global_pose(_right_grip).is_equal_approx(start_pose)
		facing_ok = facing_ok and -_hero.global_basis.z.dot(Vector3.RIGHT) > 0.999
		# The visible katana tip follows the baked clip after the skipped wind-up.
		var visual: float = phase if _hero.classic else _hero.swing_phase(phase)
		var tip := _weapon.to_global(Sword.point(1.0, _hero.reach_scale))
		var offset: Vector3 = _hero.to_local(tip)
		var expected: Vector3 = Motion.sample(0, visual) * Sword.point(1.0, _hero.reach_scale)
		var error := offset.distance_to(expected)
		_worst_radius_error = maxf(error, _worst_radius_error)
		arc_ok = arc_ok and error < TOLERANCE
		if visual >= Motion.FIRST[0] / float(Motion.STEPS) and visual <= Motion.LAST[0] / float(Motion.STEPS):
			sweep_reach = maxf(sweep_reach, Vector2(offset.x, offset.z).length())
			left = left or offset.x < -T.REACH * 0.5
			right = right or offset.x > T.REACH * 0.5
	if _hero.classic:
		_check(_player.current_animation == "1H_Melee_Attack_Slice_Horizontal" and moved, "swing samples slice poses")
	else:
		_check(moved and _weapon.transform.is_equal_approx(Motion.sample(0, 1.0)), "swing samples baked slice poses")
	_check(arc_ok and sweep_reach >= T.REACH and left and right, "sword tip follows baked blade and reach across the swing")
	_check(facing_ok, "swing faces the locked attack aim after the cursor changes")
	_check(grip_ok, "sword grip stays in hand across the swing")
	_check(_contains_blade_tip(), "a real weapon mesh reaches the sampled local tip")


func _test_running_heading() -> void:
	var spine := _rig.find_bone("spine_01")
	var rest := _rig.get_bone_global_rest(spine).basis.inverse()
	_hero.pose(0, false, false, -1, false, false)
	for move in [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD, Vector3.ZERO]:
		var aligned := true
		for i in 150:
			_hero.pose(STEP, move != Vector3.ZERO, false, -1, false, false, -1, false, move)
			var facing := _rig.get_bone_global_pose(spine).basis * rest
			aligned = aligned and facing.z.normalized().dot(Vector3.BACK) > 0.60
		_check(aligned, "torso keeps aim through repeated strides and stops %s" % move)


func _test_ranger() -> void:
	var r = _hero.ranger
	for direction in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		_hero.pose(STEP, true, false, -1.0, false, false, -1.0, true, direction)
		var lean := _rig.get_bone_global_pose(r._neck).origin - _rig.get_bone_global_pose(r._pelvis).origin
		var gaze := _rig.get_bone_global_pose(r._head).basis * _rig.get_bone_global_rest(r._head).basis.inverse()
		_check(lean.normalized().dot(-direction) > 0.32 and gaze.z.dot(Vector3.BACK) > 0.99, "dash lean and gaze %s" % direction)
	for index in 3:
		_hero.combo = index
		var ok := true
		for i in 13:
			var phase := i / 12.0
			_hero.pose(STEP, false, false, phase, false, false)
			var visual: float = _hero.swing_phase(phase)
			var baked: Transform3D = Motion.sample(index, visual)
			var tip: Vector3 = _hero._katana.to_global(Sword.point(1.0, _hero.reach_scale))
			var expected: Vector3 = _hero.to_global(baked * Sword.point(1.0, _hero.reach_scale))
			ok = ok and tip.distance_to(expected) < TOLERANCE
			ok = ok and _weapon.transform.is_equal_approx(baked) and _grip_follows_hand()
		_check(ok, "grip and baked pose for cut %d" % (index + 1))
	_hero.pose(STEP, true, false, -1.0, false, false, -1.0, true)
	_check(_player.current_animation == "Sword_Dash" and _grip_follows_hand(), "dash")
	_hero.pose(STEP, false, false, -1.0, false, false, 0.5)
	_check(_weapon.transform.is_equal_approx(Motion.sample(Motion.SPIN, 0.5)) and _grip_follows_hand(), "whirlwind")
	_hero.pose(STEP, false, true, -1.0, false, true)
	var raised := _weapon.to_global(Sword.point(1.0, _hero.reach_scale))
	_hero.pose(STEP, false, false, 0.5, false, true)
	_check(_player.current_animation == "Sword_Slam" and _grip_follows_hand()
		and raised.y - _weapon.to_global(Sword.point(1.0, _hero.reach_scale)).y > 1.0, "slam lands")
	_hero.absorb()
	_hero.fade_pulse(STEP)
	_check(_hero._fabric.get_shader_parameter("pulse") > 0.8, "cloak reacts to soul pickup")


func _contains_blade_tip() -> bool:
	if _hero._katana == null or not _hero._katana.visible:
		return false
	var target := Sword.point(1.0, _hero.reach_scale)
	for child in _weapon.get_children():
		var mesh_view := child as MeshInstance3D
		if mesh_view == null or not mesh_view.visible or not mesh_view.mesh is ArrayMesh:
			continue
		var vertices: PackedVector3Array = mesh_view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			if (mesh_view.transform * vertex).distance_to(target) < TOLERANCE:
				return true
	return false


func _grip_follows_hand() -> bool:
	# The katana origin sits midway between both palms, one interval from the right palm.
	var anchor: Vector3 = Vector3.ZERO if _hero.classic else Baker.PALMS[1] - Vector3(0, 0, Sword.INTERVAL / Baker.SIZE)
	var grip_world := _rig.to_global(_rig.get_bone_global_pose(_right_grip) * anchor)
	var error := _weapon.global_position.distance_to(grip_world)
	_worst_grip_error = maxf(_worst_grip_error, error)
	return error < TOLERANCE


func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		_failures += 1
