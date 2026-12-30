extends SceneTree

const Game := preload("res://main.tscn")
const T := preload("res://scripts/tuning.gd")
const STEP := 1.0 / 60.0
const FAR := Vector3(0.0, 0.0, 21.0)
const CAPTURE_SIZE := Vector2i(1600, 900)

var game: Variant
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _stage_key(stage: int) -> Key:
	match stage:
		0:
			return KEY_1
		1:
			return KEY_2
		_:
			return KEY_3


func _press(key: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.echo = false
	game._input(event)


func _set_stage(stage: int) -> void:
	_press(_stage_key(stage))
	_check(int(game.showcase.stage) == stage, "stage %d selected" % stage)


func _set_path(target: int) -> void:
	for i in 5:
		if int(game.builds.path) == target:
			break
		_press(KEY_Q)
	_check(int(game.builds.path) == target, "build path %d selected" % target)


func _prepare(stage: int, path: int = -1) -> void:
	_set_stage(stage)
	if stage > 0 and path >= 0:
		_set_path(path)
	_press(KEY_R)


func _park() -> void:
	var horde: Variant = game.horde
	for i in int(horde.positions.size()):
		horde.set_pose(i, FAR)


func _pin_staged(horde: Variant, poses: Array[Vector3]) -> void:
	for i in poses.size():
		if int(horde.alive[i]) != 0:
			horde.set_pose(i, poses[i])


func _tick(count: int, move: Vector3 = Vector3.ZERO) -> void:
	for i in count:
		game.simulate(STEP, move)
		game._show_hero(STEP, not move.is_zero_approx())
		game.rig.follow(game.ground, STEP)


func _settle() -> void:
	game.rig.follow(game.ground, 0.0)
	for i in 4:
		await process_frame
		await RenderingServer.frame_post_draw


func _save(name_hint: String) -> void:
	var image: Image = root.get_texture().get_image()
	var image_size: Vector2i = image.get_size()
	_check(image_size == CAPTURE_SIZE,
		"capture %s is 1600x900 (got %s)" % [name_hint, str(image_size)])
	var path: String = "res://.engine/" + name_hint + ".png"
	var result: Error = image.save_png(path)
	_check(result == OK, "save " + name_hint)
	if result == OK:
		print("SAVE ", name_hint, " ", image_size)


func _run() -> void:
	seed(34291)
	root.size = CAPTURE_SIZE
	root.content_scale_size = CAPTURE_SIZE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.engine"))
	var node: Node = Game.instantiate()
	game = node
	root.add_child(node)
	game.set_physics_process(false)
	game.audio.muted = true
	if game.showcase == null:
		print("FAIL showcase preview requires -- --showcase")
		quit(1)
		return
	if game.builds == null or not game.combat.has_method("blade_radius"):
		print("FAIL showcase build preview APIs are unavailable")
		quit(1)
		return
	await _stage_start()
	await _stage_mid()
	await _stage_late()
	print("Showcase preview: %d failure(s)" % failures)
	game.free()
	quit(1 if failures else 0)


func _stage_start() -> void:
	_prepare(0)
	_check(int(game.showcase.stage) == 0, "start stage prepared")
	var rig: Variant = game.rig
	rig.yaw = 0.0
	rig.tilt = 44.0
	rig.distance = 10.2
	_park()
	var horde: Variant = game.horde
	var placements: Array[Vector3] = [
		Vector3(-0.62, 0.0, -1.28),
		Vector3(0.0, 0.0, -1.48),
		Vector3(0.62, 0.0, -1.26),
		Vector3(-0.34, 0.0, -1.76),
		Vector3(0.36, 0.0, -1.74),
		Vector3(0.0, 0.0, -1.05),
		Vector3(1.15, 0.0, -1.62),
	]
	for i in placements.size():
		horde.heavy[i] = 0
		horde.alive[i] = 1
		horde.health[i] = T.GRUNT_HP
		horde.set_pose(i, placements[i])
	game.aim = Vector3.FORWARD
	game.rig.follow(game.ground, 0.0)
	game._show_hero(0.0, false)
	var bars: Variant = game.hud.health_bars
	# Register full health first so the first wound also starts the chip trail.
	bars.step(1.0 / 60.0, game)
	game.attack(false)
	_tick(3)
	await _settle()
	_check(int(bars.entry_count()) > 0, "injured enemy health bars are tracked after the first hit")
	_check(bars.selected.size() > 0, "injured enemy health bars are visible in frame")
	_save("review-stage-0")


func _stage_mid() -> void:
	_prepare(1, 3)
	_check(int(game.showcase.stage) == 1 and int(game.builds.path) == 3,
		"mid stage storm build prepared")
	var rig: Variant = game.rig
	rig.yaw = 0.0
	rig.tilt = 46.0
	rig.distance = 12.8
	_park()
	game.aim = Vector3.FORWARD
	for i in 2:
		game.attack(false)
		_tick(24)
	var horde: Variant = game.horde
	var radius: float = float(game.combat.blade_radius())
	var inside_layout: Array[Vector3] = [
		Vector3(-0.9, 0.0, -1.25),
		Vector3(0.85, 0.0, -1.2),
		Vector3(-1.45, 0.0, -1.95),
		Vector3(0.05, 0.0, -2.05),
		Vector3(1.45, 0.0, -1.95),
		Vector3(-0.55, 0.0, -2.75),
		Vector3(0.75, 0.0, -2.7),
	]
	var index: int = 0
	for point in inside_layout:
		horde.heavy[index] = 0
		horde.alive[index] = 1
		horde.health[index] = 700
		horde.set_pose(index, point)
		index += 1
	var outside_depth: float = radius + 0.95
	var outside_x: Array[float] = [-1.6, -0.55, 0.5, 1.55]
	for x in outside_x:
		horde.heavy[index] = 0
		horde.alive[index] = 1
		horde.health[index] = 700
		horde.set_pose(index, Vector3(x, 0.0, -outside_depth))
		index += 1
	var far_x: Array[float] = [-0.95, 0.85]
	for x in far_x:
		horde.heavy[index] = 0
		horde.alive[index] = 1
		horde.health[index] = 700
		horde.set_pose(index, Vector3(x, 0.0, -(outside_depth + 0.55)))
		index += 1
	var flank_points: Array[Vector3] = [
		Vector3(-2.35, 0.0, -0.9),
		Vector3(2.35, 0.0, -0.85),
		Vector3(-2.0, 0.0, 0.35),
		Vector3(2.1, 0.0, 0.45),
	]
	for point in flank_points:
		horde.heavy[index] = 0
		horde.alive[index] = 1
		horde.health[index] = 700
		horde.set_pose(index, point)
		index += 1
	game.attack(false)
	_check(int(game.combat.combo) == 2, "mid capture is the violet third combo hit")
	_tick(4)
	await _settle()
	_save("review-stage-1")


func _stage_late() -> void:
	_prepare(2, 0)
	_check(int(game.showcase.stage) == 2 and int(game.builds.path) == 0
		and bool(game.combat.wave_explodes), "late stage blade build with explosive finisher prepared")
	var horde: Variant = game.horde
	horde.respawn_time = 4.0
	horde.respawn_jitter = 0.0
	var rig: Variant = game.rig
	rig.yaw = 0.0
	rig.tilt = 47.0
	rig.distance = 15.4
	_park()
	game.aim = Vector3.FORWARD
	for i in 2:
		game.attack(false)
		_tick(24)
	var radius: float = float(game.combat.blade_radius())
	var staged_poses: Array[Vector3] = []
	var survivor_positions: Array[Vector3] = []
	var last_depth: float = minf(radius + 1.9, 8.6)
	var rows: int = 6
	var cols: int = 5
	for row in rows:
		var depth: float = 1.25 + (last_depth - 1.25) * float(row) / float(rows - 1)
		for col in cols:
			var lateral: float = (float(col) - 2.0) * 0.95
			survivor_positions.append(Vector3(lateral, 0.0, -depth))
	var flank_points: Array[Vector3] = [
		Vector3(-3.25, 0.0, -1.4),
		Vector3(3.25, 0.0, -1.4),
		Vector3(-3.35, 0.0, -2.9),
		Vector3(3.35, 0.0, -2.9),
		Vector3(-2.75, 0.0, 0.75),
		Vector3(2.75, 0.0, 0.75),
	]
	for point in flank_points:
		survivor_positions.append(point)
	var index: int = 0
	for point in survivor_positions:
		horde.heavy[index] = 0
		horde.alive[index] = 1
		horde.health[index] = 20000
		horde.set_pose(index, point)
		staged_poses.append(point)
		index += 1
	var rank: int = maxi(int(game.combat.finisher_rank), 1)
	var wave_outer: float = (radius / float(T.STRETCH)) * (1.55 + 0.16 * float(rank - 1))
	var wave_depth: float = wave_outer * float(T.STRETCH)
	var inner_depth: float = wave_depth - 0.9
	var outer_depth: float = wave_depth + 0.8
	_check(inner_depth > radius + 0.33 and outer_depth > wave_depth
		and outer_depth - inner_depth < float(T.BLAST_RADIUS),
		"late chain layers span a safe wave gap (%.2f -> %.2f, wave %.2f)" % [inner_depth, outer_depth, wave_depth])
	var layer_x: Array[float] = [-1.55, -0.95, -0.35, 0.35, 0.95, 1.55]
	for x in layer_x:
		var inner_point: Vector3 = Vector3(x, 0.0, -inner_depth)
		horde.heavy[index] = 0
		horde.alive[index] = 1
		horde.health[index] = 1
		horde.set_pose(index, inner_point)
		staged_poses.append(inner_point)
		index += 1
	for x in layer_x:
		var outer_point: Vector3 = Vector3(x, 0.0, -outer_depth)
		horde.heavy[index] = 0
		horde.alive[index] = 1
		horde.health[index] = 1
		horde.set_pose(index, outer_point)
		staged_poses.append(outer_point)
		index += 1
	var explosions: Array[int] = []
	var combat: Variant = game.combat
	combat.exploded.connect(func(_at: Vector3, _radius: float, gen: int): explosions.append(gen))
	game.attack(false)
	_check(int(game.combat.combo) == 2, "late capture is the third combo finisher")
	var frames: int = 0
	while frames < 90:
		_tick(1)
		_pin_staged(horde, staged_poses)
		frames += 1
		if explosions.has(2):
			for i in 2:
				_tick(1)
				_pin_staged(horde, staged_poses)
			break
	_check(explosions.size() >= 2, "late crowd triggered chain blasts (%d)" % explosions.size())
	_check(explosions.has(2), "late chain reached the second blast generation")
	await _settle()
	_save("review-stage-2")
