extends SceneTree
const Game := preload("res://main.tscn")
const Rules := preload("res://scripts/dojo_rules.gd")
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
	await _click_rect(_spec_control_rect("reroll"))
	var after_specs: Array[int] = _offers()
	_check(int(lab.spec) == -1 and String(lab.menu) == "spec" and _unique(after_specs) and not _same_set(before_specs, after_specs), "reroll keeps spec and changes offers")
	await _shot("spec")
	var picked_spec: int = int(after_specs[0])
	await _click_rect(_card_rect(0))
	_check(int(lab.spec) == picked_spec and String(lab.menu) == "skills", "spec card 0 picks offer 0")
	_check(int(lab.used()) == 0 and int(lab.level) == 2 and _offers().size() == 3, "spec pick opens skills with empty build")
	await _shot("skills")
	var first_skill: int = int(_offers()[0])
	await _click_rect(_card_rect(0))
	_check(_rank(first_skill) == 1 and int(lab.used()) == 1 and int(lab.level) == 3, "skill card 0 takes offer 0")
	_check(String(lab.menu) == "skills" and _unique(_offers()), "skills reroll after pick")
	await _click_rect(_control_rect("tab_all"))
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
	for id in Rules.SKILL_COUNT:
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
	await _click_rect(_control_rect("immortal"))
	_check(not bool(lab.invincible), "immortal click toggles invincible off")
	await _click_rect(_control_item_rect("arena", 2))
	_check(int(game.showcase.stage) == 2 and int(game.horde.positions.size()) == 180, "arena 3 click selects stage 2")
	await _click_rect(_control_item_rect("level", 3))
	_check(int(lab.level) == 10, "level 10 click sets level")
	await _click_rect(_control_rect("go"))
	_check(String(lab.menu) == "" and not bool(game.suspended), "go click resumes combat")
	_check(int(lab.spec) == picked_spec and lab.ranks == kept_ranks and int(lab.used()) == 5 and int(lab.level) == 10 and not bool(lab.invincible) and int(game.showcase.stage) == 2, "go retains spec, ranks, level, immortal and arena")
	await _shot("play")
	_key(KEY_ESCAPE)
	await process_frame
	_check(bool(game.suspended) and String(lab.menu) == "", "escape pauses combat")
	_key(KEY_Q)
	await process_frame
	_check(String(lab.menu) == "spec" and bool(game.suspended) and _unique(_offers()) and int(lab.spec) == picked_spec and lab.ranks == kept_ranks, "Q from pause opens spec menu and retains build")
	await _click_rect(_card_rect(0))
	_check(String(lab.menu) == "skills", "spec card reopens skills for grid verification")
	await _click_rect(_control_rect("tab_all"))
	_check(String(lab.menu) == "all", "all tab reopens grid for verification")
	var all_layout: Dictionary = _layout()
	var cards: Array = all_layout["cards"] as Array
	var layout_ok: bool = cards.size() == Rules.SKILL_COUNT
	if layout_ok:
		var first: Rect2 = cards[0] as Rect2
		var step_x: float = (cards[1] as Rect2).position.x - first.position.x
		var step_y: float = (cards[4] as Rect2).position.y - first.position.y
		if step_x <= 0.0 or step_y <= 0.0:
			layout_ok = false
		for id in Rules.SKILL_COUNT:
			var rect: Rect2 = cards[id] as Rect2
			var col: int = id % 4
			var row: int = id / 4
			var expected_pos: Vector2 = Vector2(first.position.x + step_x * float(col),
				first.position.y + step_y * float(row))
			if rect.position.distance_to(expected_pos) > 0.01:
				layout_ok = false
	_check(layout_ok, "all skills layout is four columns by three rows row-major")
	var clickable: bool = true
	for id in Rules.SKILL_COUNT:
		await _click_rect(_control_rect("reset_skills"))
		await _grid_click(id)
		if _rank(id) != 1 or int(lab.used()) != 1:
			clickable = false
	_check(clickable, "all twelve skills are selectable via grid clicks")
	var keys_ok: bool = true
	for id in Rules.SKILL_COUNT:
		await _click_rect(_control_rect("reset_skills"))
		_key(_grid_key(id))
		await process_frame
		if _rank(id) != 1 or int(lab.used()) != 1:
			keys_ok = false
	_check(keys_ok, "all twelve skills are selectable via keys 1..9,0,-,=")
	_finish()

func _layout() -> Dictionary:
	var ui: Variant = game.dojo_ui
	var result: Dictionary = ui._build_layout(lab)
	return result

func _card_rect(id: int) -> Rect2:
	var layout: Dictionary = _layout()
	var cards: Array = layout["cards"] as Array
	return cards[id] as Rect2

func _control_rect(key: String) -> Rect2:
	var layout: Dictionary = _layout()
	var controls: Dictionary = layout["controls"] as Dictionary
	return controls[key] as Rect2

func _control_item_rect(key: String, index: int) -> Rect2:
	var layout: Dictionary = _layout()
	var controls: Dictionary = layout["controls"] as Dictionary
	var items: Array = controls[key] as Array
	return items[index] as Rect2

func _spec_control_rect(key: String) -> Rect2:
	var layout: Dictionary = _layout()
	return layout[key] as Rect2

func _click_rect(rect: Rect2) -> void:
	var ui: Variant = game.dojo_ui
	ui._update_view()
	var view_scale: float = float(ui._view_scale)
	var origin: Vector2 = ui._view_origin
	var point: Vector2 = origin + rect.get_center() * view_scale
	await _click(point.x, point.y)

func _grid_key(index: int) -> Key:
	match index:
		0:
			return KEY_1
		1:
			return KEY_2
		2:
			return KEY_3
		3:
			return KEY_4
		4:
			return KEY_5
		5:
			return KEY_6
		6:
			return KEY_7
		7:
			return KEY_8
		8:
			return KEY_9
		9:
			return KEY_0
		10:
			return KEY_MINUS
		_:
			return KEY_EQUAL

func _click(x: float, y: float) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = Vector2(x, y)
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	game._input(event)
	await process_frame

func _grid_click(id: int) -> void:
	await _click_rect(_card_rect(id))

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
