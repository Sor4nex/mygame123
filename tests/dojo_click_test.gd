extends SceneTree
const Game := preload("res://main.tscn")
var game: Variant
var lab: Variant
var fails: int = 0
func _initialize() -> void:
	_run.call_deferred()
func _check(ok: bool, label: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", label)

func _finish() -> void:
	print("Dojo click tests: %d failure(s)" % fails)
	game.free()
	quit(1 if fails > 0 else 0)

func _run() -> void:
	root.size = Vector2i(1600, 900)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	game = Game.instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	if game.audio != null:
		game.audio.muted = true
	await process_frame
	lab = game.lab
	_check("--dojo" in args and lab != null and game.builds == null and game.showcase != null, "real game enters --dojo mode")
	if lab == null or game.dojo_ui == null:
		_finish()
		return
	_check(int(lab.spec) == -1 and String(lab.menu) == "spec" and _offers().size() == 3, "starts in spec menu with offers")
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.engine"))
	var before_specs: Array[int] = _offers()
	await _click(1350.0, 775.0)
	var after_specs: Array[int] = _offers()
	_check(int(lab.spec) == -1 and String(lab.menu) == "spec" and _unique(after_specs) and not _same_set(before_specs, after_specs), "reroll keeps spec and changes offers")
	await _shot("spec")
	var picked_spec: int = int(after_specs[0])
	await _click(300.0, 400.0)
	_check(int(lab.spec) == picked_spec and String(lab.menu) == "skills", "spec card 0 picks offer 0")
	_check(int(lab.used()) == 0 and int(lab.level) == 2 and _offers().size() == 3, "spec pick opens skills with empty build")
	await _shot("skills")
	var first_skill: int = int(_offers()[0])
	await _click(300.0, 400.0)
	_check(_rank(first_skill) == 1 and int(lab.used()) == 1 and int(lab.level) == 3, "skill card 0 takes offer 0")
	_check(String(lab.menu) == "skills" and _unique(_offers()), "skills reroll after pick")
	await _click(1360.0, 650.0)
	_check(String(lab.menu) == "all", "all tab opens grid")
	await _shot("all")
	var level_before: int = int(lab.level)
	var upgrades_ok: bool = true
	for i in 2:
		await _grid_click(first_skill)
		upgrades_ok = upgrades_ok and _rank(first_skill) == 2 + i and int(lab.used()) == 1 and int(lab.level) == level_before + i + 1
	_check(upgrades_ok, "grid repeated clicks upgrade learned skill")
	var fill_ids: Array[int] = []
	var blocked_id: int = -1
	for id in 8:
		if id == first_skill:
			continue
		if fill_ids.size() < 4:
			fill_ids.append(id)
		elif blocked_id < 0:
			blocked_id = id
	var fill_ok: bool = true
	var expect_used: int = 1
	for id in fill_ids:
		await _grid_click(id)
		expect_used += 1
		fill_ok = fill_ok and _rank(id) == 1 and int(lab.used()) == expect_used
	_check(fill_ok and int(lab.used()) == 5, "grid clicks fill five skill slots")
	var kept_ranks: PackedInt32Array = lab.ranks.duplicate()
	var kept_level: int = int(lab.level)
	await _grid_click(blocked_id)
	_check(_rank(blocked_id) == 0 and int(lab.used()) == 5 and int(lab.level) == kept_level and lab.ranks == kept_ranks, "sixth new grid skill is blocked")
	await _click(200.0, 818.0)
	_check(not bool(lab.invincible), "immortal click toggles invincible off")
	await _click(404.0, 768.0)
	_check(int(game.showcase.stage) == 2 and int(game.horde.positions.size()) == 180, "arena 3 click selects stage 2")
	await _click(415.0, 699.0)
	_check(int(lab.level) == 10, "level 10 click sets level")
	await _click(1258.0, 754.0)
	_check(String(lab.menu) == "" and not bool(game.suspended), "go click resumes combat")
	_check(int(lab.spec) == picked_spec and lab.ranks == kept_ranks and int(lab.used()) == 5 and int(lab.level) == 10 and not bool(lab.invincible) and int(game.showcase.stage) == 2, "go retains spec, ranks, level, immortal and arena")
	await _shot("play")
	_key(KEY_ESCAPE)
	await process_frame
	_check(bool(game.suspended) and String(lab.menu) == "", "escape pauses combat")
	_key(KEY_Q)
	await process_frame
	_check(String(lab.menu) == "spec" and bool(game.suspended) and _unique(_offers()) and int(lab.spec) == picked_spec and lab.ranks == kept_ranks, "Q from pause opens spec menu and retains build")
	_finish()

func _click(x: float, y: float) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = Vector2(x, y)
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	game._input(event)
	await process_frame

func _grid_click(id: int) -> void:
	await _click(200.0 + 260.0 * float(id % 4), 260.0 + 220.0 * float(id >> 2))

func _key(key: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	game._input(event)

func _shot(tag: String) -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	if image != null:
		_check(image.save_png("res://.engine/dojo-mouse-%s.png" % tag) == OK, "capture " + tag)
func _offers() -> Array[int]:
	var out: Array[int] = []
	var raw: Array = lab.offers
	for value in raw:
		out.append(int(value))
	return out
func _rank(id: int) -> int:
	var ranks: PackedInt32Array = lab.ranks
	return int(ranks[id])
func _unique(values: Array[int]) -> bool:
	return values.size() == 3 and values[0] != values[1] and values[0] != values[2] and values[1] != values[2]
func _same_set(a: Array[int], b: Array[int]) -> bool:
	var aa: Array[int] = a.duplicate()
	var bb: Array[int] = b.duplicate()
	aa.sort()
	bb.sort()
	return aa == bb
