extends SceneTree

const Game := preload("res://main.tscn")
const Land := preload("res://scripts/terrain.gd")
const STEP: float = 1.0 / 60.0
const FAR: Vector3 = Vector3(0.0, 0.0, 22.0)

var _game: Variant
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_game = Game.instantiate()
	root.add_child(_game)
	_game.set_physics_process(false)
	_game.audio.muted = true
	await process_frame
	var hud: Variant = _game.hud
	hud.set_process(false)
	_check("--dojo" in args, "runs with --dojo")
	_check(_game.lab != null and _game.builds == null and _game.showcase != null,
		"real game creates standalone dojo mode")
	if _game.lab == null:
		_finish()
		return
	_test_clicked_point_sets_shadow_direction()
	_finish()


func _test_clicked_point_sets_shadow_direction() -> void:
	var lab: Variant = _game.lab
	var battle: Variant = lab.battle
	lab.spec = 3
	lab.clear_skills()
	lab.level = 2
	lab.invincible = true
	lab.menu = ""
	_game.showcase.stage = 0
	_game.reset()
	var reset_point: Vector3 = lab.aim_point
	_check(reset_point == Vector3.INF, "configure resets aim_point")

	var horde: Variant = _game.horde
	var positions: PackedVector3Array = horde.positions
	for i in positions.size():
		horde.set_pose(i, FAR)

	var start: Vector3 = _game.ground
	_game.aim = Vector3.RIGHT
	_game.evade(Vector3.RIGHT)
	var dash_frames: int = 0
	while float(_game.dash) > 0.0 and dash_frames < 120:
		_step()
		dash_frames += 1
	for i in 16:
		_step()
	var shadow_pos: Vector3 = battle.shadow_pos
	var hero_pos: Vector3 = _game.ground
	_check(float(battle.shadow_time) > 2.0, "shadow is still alive after the dash")
	_check(hero_pos.distance_to(shadow_pos) > 4.5, "hero is distant from shadow")
	_check(shadow_pos.distance_to(start) < 0.05, "shadow stays anchored at dash start")

	var rig: Variant = _game.rig
	rig.rotating = false
	rig.follow(hero_pos, 0.0)
	var span: Vector3 = hero_pos - shadow_pos
	var target: Vector3 = shadow_pos + Vector3(span.x * 0.18, 0.0, 2.0)
	var pixel: Vector2 = rig.unproject_position(Land.surface(target))
	var combat: Variant = _game.combat
	var hero_at_click: Vector3 = _game.ground
	var serial_before: int = int(combat.serial)
	_game.aim = Vector3.LEFT
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = pixel
	click.global_position = pixel
	_game._input(click)

	var clicked: Vector3 = lab.aim_point
	_check(clicked.is_finite(), "left click records a finite aim point")
	_check(Vector2(clicked.x - target.x, clicked.z - target.z).length() < 0.3,
		"recorded aim point matches the clicked world target")
	_check(int(combat.serial) == serial_before + 1, "left click starts a normal swing")

	var facing: Vector3 = combat.facing
	var reach: float = float(combat.blade_radius())
	var expected_offset: Vector3 = target - shadow_pos
	expected_offset.y = 0.0
	var expected_dir: Vector3 = expected_offset.normalized()
	var old_target: Vector3 = hero_at_click + facing * reach
	var old_offset: Vector3 = old_target - shadow_pos
	old_offset.y = 0.0
	var old_dir: Vector3 = old_offset.normalized()
	_check(expected_dir.dot(old_dir) < 0.9,
		"clicked target direction differs from the old heuristic")

	for i in 32:
		_step()
	var actual_dir: Vector3 = battle.shadow_dir
	_check(float(battle.shadow_swing) >= 0.0, "shadow copy triggers after about 0.5s")
	_check(actual_dir.dot(expected_dir) > 0.99,
		"shadow copies the swing toward the actual clicked point")
	_check(actual_dir.dot(old_dir) < 0.9,
		"shadow direction does not follow the old reach heuristic")


func _step() -> void:
	_game.simulate(STEP, Vector3.ZERO)


func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		_failures += 1


func _finish() -> void:
	print("Dojo aim tests: %d failure(s)" % _failures)
	if _game != null:
		_game.free()
	quit(0 if _failures == 0 else 1)
