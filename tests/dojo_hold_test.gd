extends SceneTree

const Game := preload("res://main.tscn")
const T := preload("res://scripts/tuning.gd")
const Rules := preload("res://scripts/dojo_rules.gd")
const STEP: float = 1.0 / 60.0
const FAR: Vector3 = Vector3(0.0, 0.0, 22.0)

var _game: Variant
var _lab: Variant
var _checks: int = 0
var _failures: int = 0
var _click_pos: Vector2 = Vector2.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1600, 900)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_game = Game.instantiate()
	root.add_child(_game)
	_game.set_physics_process(false)
	if _game.audio != null:
		_game.audio.muted = true
	var hud: Variant = _game.hud
	if hud != null:
		hud.set_process(false)
	await process_frame
	_check("--dojo" in args and _game.lab != null and _game.builds == null and _game.showcase != null,
		"runs standalone dojo with -- --dojo and real main scene")
	_lab = _game.lab
	if _lab == null:
		_finish()
		return
	_test_held_combo_and_release()
	_test_pause_cancel()
	_test_menu_cancel()
	_test_reset_cancel()
	_test_jump_with_held_never_dives()
	_finish()


func _finish() -> void:
	print("Dojo hold tests: %d checks, %d failure(s)" % [_checks, _failures])
	if _game != null:
		_game.free()
	quit(1 if _failures else 0)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL ", label)


func _setup() -> bool:
	if _game == null or _lab == null:
		return false
	_lab.spec = Rules.SPEC_BLADE
	_lab.clear_skills()
	_lab.level = 2
	var values: PackedInt32Array = PackedInt32Array()
	values.resize(Rules.SKILL_COUNT)
	_lab.ranks = values
	_lab.invincible = true
	_lab.menu = ""
	_game.showcase.stage = 0
	_game.reset()
	_game.suspended = false
	_game.ground = Vector3.ZERO
	_game.aim = Vector3.RIGHT
	_game.height = 0.0
	_game.jumping = false
	_game.diving = false
	_game.dash = 0.0
	_game.dash_age = 0.0
	_game.dash_cd = 0.0
	_game.jump_cd = 0.0
	_game.hit_pause = 0.0
	_game._move_velocity = Vector3.ZERO
	_game._dash_carry = Vector3.ZERO
	_park_all()
	_game._show_hero(0.0, false)
	_game.rig.follow(_game.ground, 0.0)
	var forward: Vector3 = _game.rig.move_direction(Vector2.UP)
	_click_pos = _game.rig.unproject_position(_game.ground + forward * 3.0)
	return true


func _park_all() -> void:
	var h: Variant = _game.horde
	if h == null:
		return
	for i in int(h.positions.size()):
		h.place(i, FAR)


func _mouse(down: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = _click_pos
	event.global_position = _click_pos
	_game._input(event)


func _key(key: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	event.echo = false
	_game._input(event)


func _tick(count: int = 1) -> void:
	for i in count:
		_game._physics_process(STEP)


func _test_held_combo_and_release() -> void:
	if not _setup():
		_check(false, "held combo setup")
		return
	_mouse(true)
	var combat: Variant = _game.combat
	var first_serial: int = int(combat.serial)
	_check(bool(_game.held_attack) and first_serial == 1, "held click starts the first swing")
	var combos: Array[int] = []
	if first_serial > 0:
		combos.append(int(combat.combo))
	var last_serial: int = first_serial
	for frame in 180:
		_tick()
		var current: int = int(combat.serial)
		if current != last_serial:
			combos.append(int(combat.combo))
			last_serial = current
		if combos.size() >= 4:
			break
	var combo_ok: bool = combos.size() >= 4 and int(combos[0]) == 0 and int(combos[1]) == 1 \
		and int(combos[2]) == 2 and int(combos[3]) == 0
	_check(combo_ok and last_serial == 4,
		"held mouse produces normal 1-2-3-1 combo without extra press (combos %s)" % str(combos))
	_mouse(false)
	_check(not bool(_game.held_attack), "left mouse release clears held attack")
	var released_serial: int = int(combat.serial)
	_tick(90)
	_check(int(combat.serial) == released_serial,
		"released mouse stops further automatic swings (serial %d -> %d)"
		% [released_serial, int(combat.serial)])


func _test_pause_cancel() -> void:
	if not _setup():
		_check(false, "pause hold setup")
		return
	_mouse(true)
	_tick(2)
	var combat: Variant = _game.combat
	_key(KEY_ESCAPE)
	_check(bool(_game.suspended) and not bool(_game.held_attack), "pause cancels held mouse")
	var paused_serial: int = int(combat.serial)
	_tick(30)
	_check(int(combat.serial) == paused_serial and bool(_game.suspended),
		"pause freezes held auto attacks")
	_key(KEY_ESCAPE)
	_check(not bool(_game.suspended), "escape resumes from pause")
	_tick(90)
	_check(int(combat.serial) == paused_serial, "resuming after pause does not restore cancelled hold")


func _test_menu_cancel() -> void:
	if not _setup():
		_check(false, "menu hold setup")
		return
	_mouse(true)
	_tick(2)
	var combat: Variant = _game.combat
	_key(KEY_Q)
	_check(String(_lab.menu) != "" and not bool(_game.held_attack), "dojo menu cancels held mouse")
	var menu_serial: int = int(combat.serial)
	_tick(30)
	_check(int(combat.serial) == menu_serial, "open menu suppresses held auto attacks")
	_key(KEY_ESCAPE)
	_check(String(_lab.menu) == "" and not bool(_game.suspended), "escape closes menu back to combat")
	_tick(90)
	_check(int(combat.serial) == menu_serial, "closing menu does not restore cancelled hold")


func _test_reset_cancel() -> void:
	if not _setup():
		_check(false, "reset hold setup")
		return
	_mouse(true)
	_tick(2)
	_key(KEY_R)
	var fresh: Variant = _game.combat
	_check(not bool(_game.held_attack) and int(fresh.serial) == 0,
		"reset cancels held mouse and clears combat")
	_park_all()
	_tick(90)
	_check(int(fresh.serial) == 0, "reset does not resume held auto attacks")


func _test_jump_with_held_never_dives() -> void:
	if not _setup():
		_check(false, "jump hold setup")
		return
	_mouse(true)
	var combat: Variant = _game.combat
	for frame in 30:
		_tick()
		if not bool(_game.jumping) and float(combat.cooldown) <= T.INPUT_BUFFER:
			break
	_key(KEY_SPACE)
	_check(bool(_game.jumping) and bool(_game.held_attack),
		"jump starts while left mouse stays held")
	var air_seen: bool = false
	var auto_dive: bool = false
	var landed_serial: int = -1
	var landed_ok: bool = false
	for frame in 120:
		_tick()
		if bool(_game.jumping):
			air_seen = true
			if bool(_game.diving) or float(_game.lab.battle.slam_cd) > 0.0 or float(_game.impact) > 0.0:
				auto_dive = true
		elif air_seen:
			landed_serial = int(combat.serial)
			landed_ok = not bool(_game.diving) and is_zero_approx(float(_game.lab.battle.slam_cd)) \
				and float(_game.impact) <= 0.0
			break
	_tick(45)
	_check(air_seen and not auto_dive, "held mouse never auto-dives while airborne")
	_check(landed_ok and int(combat.serial) > landed_serial
		and is_zero_approx(float(_game.lab.battle.slam_cd)),
		"held mouse resumes normal swings after landing without auto slam")
	_mouse(false)
