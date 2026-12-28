extends SceneTree

const T := preload("res://scripts/tuning.gd")
const STEP := 1.0 / 60.0

var game
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	game._input(event)

func mouse(button: MouseButton, at: Vector2, down := true) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = at
	event.pressed = down
	game._input(event)

func frames(n: int) -> void:
	for i in n:
		game._physics_process(STEP)

func run() -> void:
	game = load("res://main.tscn").instantiate()
	game.run_enabled = false
	root.add_child(game)
	game.set_physics_process(false)
	if game.combat == null:
		check(false, "main scene initializes combat")
		quit(1)
		return
	_camera_and_buttons()
	_locomotion()
	_dash()
	_combo()
	_early_click()
	_pause()
	await create_timer(0.9).timeout
	quit(1 if failures else 0)

func _camera_and_buttons() -> void:
	frames(20)
	check(not game.started and game.combat.serial == 0, "idle")
	var forward := Vector3.FORWARD
	game.aim = forward
	mouse(MOUSE_BUTTON_MIDDLE,Vector2.ZERO)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(PI/0.01, 0)
	game._input(motion)
	frames(1)
	check(game.aim.is_equal_approx(forward), "orbit holds world aim")
	mouse(MOUSE_BUTTON_MIDDLE,Vector2.ZERO,false)
	var dir: Vector3 = game.rig.move_direction(Vector2.UP)
	check(absf(dir.x) > 0.99, "rotated movement")
	var cursor: Vector2 = game.rig.unproject_position(dir * 3)
	game.horde.set_pose(0,dir * 2.0)
	game.horde.set_pose(1,-dir * 2.0)
	mouse(MOUSE_BUTTON_LEFT, cursor)
	frames(3)
	mouse(MOUSE_BUTTON_LEFT, game.rig.unproject_position(-dir * 3))
	check(game.combat.facing.dot(dir) > 0.99, "cannot redirect swing")
	frames(25)
	check(game.horde.alive[0] == 0 and game.horde.alive[1] == 1, "hit follows camera-relative cursor")
	mouse(MOUSE_BUTTON_RIGHT, cursor)
	# The whirlwind is a real blade sweep over SPIN_TIME, so the target behind falls mid-spin.
	frames(14)
	check(game.spin > 0 and game.combat.ring_cd > 0 and game.horde.alive[1] == 0, "right button spin")
	press(KEY_F1)
	press(KEY_F2)
	check(game.empowered and game.horde.living == 500, "F1 and F2")

func _park_horde() -> void:
	press(KEY_R)
	for i in game.horde.living:
		game.horde.set_pose(i, Vector3.BACK * 21.0)

func _locomotion() -> void:
	_park_horde()
	game.simulate(STEP, Vector3.RIGHT)
	check(game.ground.x > 0.0 and game.ground.x < T.SPEED * STEP * 0.5,
		"first movement tick accelerates from rest")
	for i in 6:
		game.simulate(STEP, Vector3.RIGHT)
	var full_speed_from: Vector3 = game.ground
	game.simulate(STEP, Vector3.RIGHT)
	check(is_equal_approx(game.ground.x - full_speed_from.x, T.SPEED * STEP),
		"walking reaches full speed in about a tenth of a second")
	var coast_from: Vector3 = game.ground
	for i in 14:
		game.simulate(STEP, Vector3.ZERO)
	var coast: Vector3 = game.ground - coast_from
	check(coast.distance_to(Vector3.RIGHT * 0.5) < 0.02, "release coasts about half a meter")

	for i in 8:
		game.simulate(STEP, Vector3.RIGHT)
	var turn_from: Vector3 = game.ground
	game.simulate(STEP, Vector3.FORWARD)
	check(game.ground.x > turn_from.x and game.ground.z < turn_from.z,
		"turn responds immediately while retaining momentum")
	for i in 10:
		game.simulate(STEP, Vector3.FORWARD)
	turn_from = game.ground
	game.simulate(STEP, Vector3.FORWARD)
	check((game.ground - turn_from).distance_to(Vector3.FORWARD * T.SPEED * STEP) < 0.001,
		"turn settles into the new direction")

	press(KEY_R)
	game.simulate(STEP, Vector3.ZERO)
	check(game.ground.is_zero_approx(), "reset clears movement momentum")

	var edge := T.ARENA - 0.75
	game.ground = Vector3.RIGHT * (edge - 0.2)
	game.aim = Vector3.RIGHT
	press(KEY_SHIFT)
	for i in 18:
		game.simulate(STEP, Vector3.ZERO)
	check(game.ground.distance_to(Vector3.RIGHT * edge) < 0.001,
		"dash stops at the arena boundary")
	frames(ceili(T.DASH_TIME / STEP) - 18)
	game.simulate(STEP, Vector3.LEFT)
	game.simulate(STEP, Vector3.LEFT)
	check(game.ground.x < edge and game.ground.x > edge - T.SPEED * 3.0 * STEP,
		"inward steering responds after the dash ends")

func _dash() -> void:
	_park_horde()
	game.aim = Vector3.RIGHT
	press(KEY_SHIFT)
	check(game.started and is_equal_approx(game.dash_cd, T.DASH_CD)
		and is_equal_approx(game.dash, T.DASH_TIME), "Shift starts a %.2f s dash cooldown" % T.DASH_CD)
	frames(9)
	var expected: Vector3 = Vector3.RIGHT * game._dash_travel(9.0 * STEP)
	check(game.ground.distance_to(expected) < 0.001
		and game.ground.length() > 2.0 * T.SPEED * 9.0 * STEP, "dash accelerates travel along locked aim")
	game.simulate(STEP, Vector3.FORWARD)
	check(is_zero_approx(game.ground.z) and game.dash > 0.0, "steering is locked during the measured dash")
	frames(ceili(T.DASH_TIME / STEP) - 10)
	var full: float = game._dash_travel(T.DASH_TIME)
	check(game.ground.distance_to(Vector3.RIGHT * full) < 0.001
		and is_zero_approx(game.dash), "dash travels its full distance for about a second")
	game.simulate(STEP, Vector3.FORWARD)
	check(game.ground.x > full and game.ground.z < 0.0,
		"steering and carry begin in the frame that ends the dash")
	frames(20)
	var coast := T.DASH_CARRY_SPEED * T.DASH_CARRY_SPEED / (2.0 * T.DASH_CARRY_BRAKE)
	check(absf(game.ground.x - full - coast) < 0.001,
		"dash coasts about %.2f m after its active window" % coast)

	_park_horde()
	game.aim = Vector3.RIGHT
	press(KEY_SHIFT)
	frames(ceili(T.DASH_TIME / STEP))
	press(KEY_SHIFT)
	check(is_zero_approx(game.dash) and game.dash_cd > 0.0, "repeat dash rejected while cooling down")
	frames(ceili((T.DASH_CD - T.DASH_TIME) / STEP) + 1)
	press(KEY_SHIFT)
	check(is_equal_approx(game.dash, T.DASH_TIME) and is_equal_approx(game.dash_cd, T.DASH_CD),
		"repeat dash accepted at %.2f s" % T.DASH_CD)

	_park_horde()
	game.aim = Vector3.RIGHT
	press(KEY_SHIFT)
	game.simulate(T.DASH_TIME, Vector3.ZERO)
	for i in 12:
		game.simulate(STEP, Vector3.LEFT)
	check(game.ground.x < game._dash_travel(T.DASH_TIME),
		"reversing input brakes the dash carry")

func _combo() -> void:
	_park_horde()
	if game.empowered:
		press(KEY_F1)
	var facing: Vector3 = game.rig.move_direction(Vector2.UP)
	var cursor: Vector2 = game.rig.unproject_position(facing * 3.0)
	mouse(MOUSE_BUTTON_LEFT, cursor)
	var serial: int = game.combat.serial
	press(KEY_F1)
	check(game.empowered and not game.combat.charged and game.combat.serial == serial,
		"F1 does not change the active swing's power")
	press(KEY_SHIFT)
	frames(2)
	check(game.dash > 0.0 and game.combat.swing > 0.0 and game.combat.serial == serial
		and game.combat.facing.dot(facing) > 0.99 and game.ground.dot(facing) > 2.0 * T.SPEED * STEP,
		"dash and swing advance together")
	press(KEY_SPACE)
	mouse(MOUSE_BUTTON_LEFT, cursor)
	check(not game.jumping and not game.diving and is_zero_approx(game.jump_cd)
		and game.combat.serial == serial, "jump and slam unavailable during swing")
	for i in ceili(T.SWING_TIME / STEP) + 1:
		if game.combat.swing < 0.0:
			break
		frames(1)
	press(KEY_SPACE)
	check(game.jumping and game.jump_cd > 0.0, "jump accepted immediately after swing")
	frames(20)
	check(game.height > 1.5, "Space raises hero")
	mouse(MOUSE_BUTTON_LEFT, cursor)
	frames(9)
	check(game.impact > 0 and not game.jumping, "slam on click")
	frames(30)
	mouse(MOUSE_BUTTON_LEFT, cursor)
	check(game.combat.swing >= 0.0 and game.combat.charged, "F1 applies to the next swing")

func _early_click() -> void:
	_park_horde()
	var dir: Vector3 = game.rig.move_direction(Vector2.UP)
	var pixel: Vector2 = game.rig.unproject_position(dir * 3)
	mouse(MOUSE_BUTTON_LEFT, pixel)
	frames(16)
	mouse(MOUSE_BUTTON_LEFT, pixel)
	check(game.combat.serial == 1, "early click does not skip cooldown")
	frames(5)
	check(game.combat.serial == 2 and game.combat.facing.dot(dir) > 0.99, "buffered attack keeps click direction")
	frames(42)
	check(game.combat.serial == 2, "one click produces only one extra attack")
	_park_horde()
	mouse(MOUSE_BUTTON_LEFT, pixel)
	frames(16)
	mouse(MOUSE_BUTTON_LEFT, pixel)
	press(KEY_SPACE)
	frames(7)
	check(game.jumping and game.combat.serial == 1, "jump cancels buffered swing")

func _pause() -> void:
	_park_horde()
	press(KEY_SPACE)
	press(KEY_SHIFT)
	frames(11)
	press(KEY_ESCAPE)
	var ground: Vector3 = game.ground
	var height: float = game.height
	var dash_cd: float = game.dash_cd
	var jump_cd: float = game.jump_cd
	var serial: int = game.combat.serial
	mouse(MOUSE_BUTTON_LEFT, Vector2.ZERO)
	press(KEY_SHIFT)
	press(KEY_SPACE)
	frames(8)
	check(game.suspended and game.ground == ground and game.height == height
		and game.dash_cd == dash_cd and game.jump_cd == jump_cd and game.combat.serial == serial
		and not game.diving, "pause freezes movement and cooldowns and suppresses attacks")
	press(KEY_ESCAPE)
	frames(1)
	check(not game.suspended and game.dash_cd < dash_cd and game.ground != ground,
		"Escape resumes dash carry and cooldowns")
	press(KEY_ESCAPE)
	press(KEY_R)
	check(not game.suspended and not game.started and game.hp == 100, "reset")
