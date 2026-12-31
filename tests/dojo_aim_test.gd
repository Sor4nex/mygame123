extends SceneTree

const Game := preload("res://main.tscn")
const Land := preload("res://scripts/terrain.gd")
const Rules := preload("res://scripts/dojo_rules.gd")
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
	_test_shadow_ignores_click_and_attacks_autonomously()
	_finish()


func _test_shadow_ignores_click_and_attacks_autonomously() -> void:
	var lab: Variant = _game.lab
	var battle: Variant = lab.battle
	lab.spec = Rules.SPEC_SHADOW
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
	_game.dash_cd = 0.0
	_game.evade(Vector3.RIGHT)
	var dash_frames: int = 0
	while float(_game.dash) > 0.0 and dash_frames < 120:
		_step()
		dash_frames += 1
	var hero_pos: Vector3 = _game.ground
	_check(hero_pos.distance_to(start) > 2.0, "hero dashes away from the clone origin")
	var raw_shadows: Variant = battle.shadows
	var shadows: Array = raw_shadows as Array
	_check(shadows.size() == 4, "battle exposes four reusable shadow slots")
	var clone: Variant = null
	for value in shadows:
		var remaining: float = float(value.get("remaining"))
		if remaining > 0.0:
			clone = value
			break
	_check(clone != null, "shadow dash leaves an active clone")
	if clone == null:
		return
	var clone_pos: Vector3 = clone.get("pos") as Vector3
	_check(clone_pos.distance_to(start) < 0.05, "shadow stays anchored at dash start")
	_check((clone.get("dir") as Vector3).dot(Vector3.RIGHT) > 0.99,
		"shadow records dash direction, not a click")

	# Preserve the dojo click contract: it records aim_point and starts a normal swing.
	var rig: Variant = _game.rig
	rig.rotating = false
	rig.follow(hero_pos, 0.0)
	var clicked_target: Vector3 = clone_pos + Vector3(0.54, 0.0, 2.0)
	var pixel: Vector2 = rig.unproject_position(Land.surface(clicked_target))
	var combat: Variant = _game.combat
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
	_check(Vector2(clicked.x - clicked_target.x, clicked.z - clicked_target.z).length() < 0.3,
		"recorded aim point matches the clicked world target")
	_check(int(combat.serial) == serial_before + 1, "left click starts a normal swing")
	var clicked_dir: Vector3 = clicked_target - clone_pos
	clicked_dir.y = 0.0
	clicked_dir = clicked_dir.normalized()
	_check(clicked_dir.dot(Vector3.RIGHT) < 0.9,
		"clicked target direction differs from the clone's dash direction")
	_check(int(clone.get("attacks")) == 0,
		"player click does not trigger an immediate clone attack")

	# The autonomous clone attacks its own target on its interval without new clicks.
	var slot: int = 0
	var target_pos: Vector3 = clone_pos + Vector3.RIGHT * 1.5
	horde.set_variant(slot, 0)
	var health: PackedInt32Array = horde.health
	health[slot] = 100000
	horde.health = health
	horde.set_pose(slot, target_pos)
	_game.aim = Vector3.LEFT
	var serial_after_click: int = int(combat.serial)
	var hit_frame: int = -1
	for frame in 90:
		horde.set_pose(slot, target_pos)
		_step()
		if int(horde.health[slot]) != 100000:
			hit_frame = frame + 1
			break
	_check(hit_frame > 0, "clone attacks its own target without extra input")
	var clone_delta: int = 100000 - int(horde.health[slot])
	var expected_clone: int = roundi(float(combat.profile.damage[0]) * Rules.shadow_pct(2))
	_check(clone_delta == expected_clone,
		"clone deals 25%% base on its own (expected %d, got %d)" % [expected_clone, clone_delta])
	_check(int(combat.serial) == serial_after_click,
		"autonomous clone attack does not start a player swing")
	var actual_dir: Vector3 = clone.get("dir") as Vector3
	_check(actual_dir.dot(Vector3.RIGHT) > 0.99,
		"clone keeps attacking along its own dash direction, not the clicked point")
	_check(actual_dir.dot(clicked_dir) < 0.9,
		"clone direction ignores the clicked target direction")
	_check((clone.get("pos") as Vector3).distance_to(clone_pos) < 0.05,
		"clone remains stationary while attacking")
	_check(int(clone.get("attacks")) >= 1, "clone records its autonomous attack")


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
