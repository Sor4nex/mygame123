extends SceneTree

const Game := preload("res://main.tscn")
const T := preload("res://scripts/tuning.gd")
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
	root.add_child(_game)
	_game.set_physics_process(false)
	_game.audio.muted = true
	_hero = _game.hero
	_rig = _hero._skeleton
	_player = _hero._player
	_weapon = _hero._weapon
	_right_grip = _rig.find_bone("handslot.r") if _rig else -1
	var loaded := _rig != null and _player != null and _weapon != null and _right_grip >= 0
	_check(loaded, "KayKit Knight GLB loads with a skeleton, animation player and right grip")
	if loaded:
		_check(_player.current_animation == "Idle", "starts in KayKit idle")
		_test_locomotion()
		_test_jump()
		_test_swing_and_turning()
		print("Worst grip offset: %.6f m; worst sword radius error: %.6f m" % [_worst_grip_error, _worst_radius_error])
	_game.free()
	quit(0 if _failures == 0 else 1)


func _test_locomotion() -> void:
	var left_foot := _rig.find_bone("foot.l")
	_check(left_foot >= 0, "KayKit left foot bone exists")
	var moves: Array[Vector3] = [Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK]
	var clips := ["Running_A", "Running_Strafe_Right", "Running_Strafe_Left", "Walking_Backwards"]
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
		reached_air = reached_air or (_game.height > 0.30 and _player.current_animation == "Jump_Idle")
		poses_changed = poses_changed or not _rig.get_bone_global_pose(_right_grip).is_equal_approx(initial)
		grip_ok = _grip_follows_hand() and grip_ok
	_check(reached_air and poses_changed, "jump lifts the hero and animates the KayKit jump pose")
	_check(grip_ok, "sword grip stays in hand throughout jump")
	for frame in 50:
		_game.simulate(STEP, Vector3.ZERO)
		_game._show_hero(STEP, false)
	_check(not _game.jumping and is_zero_approx(_game.height) and _player.current_animation == "Idle",
		"landing restores grounded idle pose")


func _test_swing_and_turning() -> void:
	var directional_ok := true
	var toe := _rig.find_bone("toes.r")
	var foot := _rig.find_bone("foot.r")
	_check(toe >= 0 and foot >= 0, "KayKit right foot and toe bones exist")
	for direction in [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]:
		_game.aim = direction
		_game._show_hero(STEP, false)
		var heading: Vector3 = -_hero.global_basis.z.normalized()
		var model_heading := Vector3.ZERO
		if toe >= 0 and foot >= 0:
			model_heading = _rig.global_basis * (_rig.get_bone_global_rest(toe).origin - _rig.get_bone_global_rest(foot).origin)
			model_heading.y = 0.0
		directional_ok = directional_ok and heading.dot(direction) > 0.999 and model_heading.normalized().dot(direction) > 0.98
	_check(directional_ok, "hero and KayKit model turn toward all four cardinal aim directions")

	_game.ground = Vector3(3.0, 0.0, -2.0)
	_game.aim = Vector3.RIGHT
	_game.attack(false)
	_game.aim = Vector3.LEFT
	var grip_ok := true
	var arc_ok := true
	var facing_ok := true
	var start_pose: Transform3D = _rig.get_bone_global_pose(_right_grip)
	var phases := [0.0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 1.0]
	for phase in phases:
		_game.combat.swing = phase
		_game._show_hero(STEP, false)
		grip_ok = _grip_follows_hand() and grip_ok
		facing_ok = facing_ok and -_hero.global_basis.z.dot(Vector3.RIGHT) > 0.999
		var tip := _weapon.to_global(Vector3.FORWARD * BLADE_LENGTH)
		var offset: Vector3 = _hero.to_local(tip)
		var radius := Vector2(offset.x, offset.z).length()
		var radius_error := absf(T.ellipse_distance(offset, Vector3.FORWARD) - T.REACH)
		_worst_radius_error = maxf(radius_error, _worst_radius_error)
		var angle := deg_to_rad((float(phase) - 0.5) * T.ANGLE)
		var reach := T.REACH * T.reach_scale(angle)
		var expected := Vector3(sin(angle) * reach, 1.04, -cos(angle) * reach)
		arc_ok = arc_ok and radius_error < TOLERANCE and offset.distance_to(expected) < TOLERANCE
	_check(_player.current_animation == "1H_Melee_Attack_Slice_Horizontal"
		and not _rig.get_bone_global_pose(_right_grip).is_equal_approx(start_pose), "swing samples KayKit slice poses")
	_check(facing_ok, "swing faces the locked attack aim after the cursor changes")
	_check(grip_ok, "sword grip stays in hand across the swing")
	_check(arc_ok, "sword tip follows gameplay arc and reach across the swing")
	_check(_contains_blade_tip(), "a real weapon mesh reaches the sampled local tip")


func _contains_blade_tip() -> bool:
	for child in _weapon.get_children():
		var mesh_view := child as MeshInstance3D
		if mesh_view == null or not mesh_view.mesh is ArrayMesh:
			continue
		var vertices: PackedVector3Array = mesh_view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			if (mesh_view.transform * vertex).distance_to(Vector3.FORWARD * BLADE_LENGTH) < TOLERANCE:
				return true
	return false


func _grip_follows_hand() -> bool:
	var grip_world := _rig.to_global(_rig.get_bone_global_pose(_right_grip).origin)
	var error := _weapon.global_position.distance_to(grip_world)
	_worst_grip_error = maxf(_worst_grip_error, error)
	return error < TOLERANCE


func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		_failures += 1
