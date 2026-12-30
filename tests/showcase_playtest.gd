extends SceneTree

const Game := preload("res://main.tscn")
const STEP := 1.0 / 60.0
const MIN_TICKS := 480
const MAX_TICKS := 720
const CAPTURE_SIZE := Vector2i(1600, 900)
const STAGE_NAMES := ["Начало", "Середина", "Финал"]
const BUILD_NAMES := ["blade", "duelist", "dash", "lightning"]

var game: Variant
var failures: int = 0
var hits: int = 0
var explosions: int = 0
var last_explosion_generation: int = 0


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
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.echo = false
	game._input(event)


func _set_stage(stage: int) -> void:
	_press(_stage_key(stage))
	_check(int(game.showcase.stage) == stage,
		"key %d selects %s (stage %d)" % [stage + 1, STAGE_NAMES[stage], stage])


func _set_path(target: int) -> void:
	for attempt in 5:
		if int(game.builds.path) == target:
			break
		_press(KEY_Q)
	_check(int(game.builds.path) == target, "Q selects build %s (path %d)" % [BUILD_NAMES[target], target])


func _prepare(stage: int, path: int) -> void:
	_set_stage(stage)
	if stage > 0:
		_set_path(path)
	_press(KEY_R)
	game.suspended = false


func _on_wounded(_at: Vector3, _dir: Vector3, _attack: int) -> void:
	hits += 1


func _on_killed(_at: Vector3, _dir: Vector3, _charged: bool, _attack: int, _heavy: bool) -> void:
	hits += 1


func _on_exploded(_at: Vector3, _radius: float, generation: int) -> void:
	explosions += 1
	last_explosion_generation = generation


func _nearest_live() -> int:
	var horde: Variant = game.horde
	var positions: PackedVector3Array = horde.positions
	var alive: PackedByteArray = horde.alive
	var count: int = mini(positions.size(), alive.size())
	var origin: Vector3 = game.ground
	var best: int = -1
	var best_distance: float = INF
	for i in count:
		if alive[i] == 0:
			continue
		var dx: float = positions[i].x - origin.x
		var dz: float = positions[i].z - origin.z
		var distance: float = dx * dx + dz * dz
		if distance < best_distance:
			best_distance = distance
			best = i
	return best


func _prime_hud() -> void:
	game.suspended = false
	await process_frame
	await RenderingServer.frame_post_draw
	game.suspended = false


func _capture(name_hint: String, reason: String, ticks: int, attacks: int,
		max_bolts: int, max_cuts: int) -> void:
	for frame in 3:
		game.suspended = false
		await process_frame
		await RenderingServer.frame_post_draw
	game.suspended = false
	var image: Image = root.get_texture().get_image()
	if image == null:
		_check(false, "capture %s returned an image" % name_hint)
		return
	var image_size: Vector2i = image.get_size()
	var filename: String = "natural-%s.png" % name_hint
	var path: String = "res://.engine/" + filename
	var result: Error = image.save_png(path)
	var bars: int = int(game.hud.health_bars.selected.size())
	print("CAPTURE %s -> %s size=%s result=%s reason=%s ticks=%d elapsed=%.2fs attacks=%d hits=%d kills=%d hp=%d exploded=%d bolts=%d cuts=%d bars=%d bolts_max=%d cuts_max=%d" % [
		filename, path, str(image_size), error_string(result), reason, ticks,
		float(ticks) * STEP, attacks, hits, int(game.combat.total), int(game.hp),
		explosions, int(game.builds._bolts.size()), int(game.fx._cuts.count), bars,
		max_bolts, max_cuts])
	_check(result == OK, "save " + filename)


func _verify_controls(stage: int) -> void:
	_set_stage(stage)
	_set_path(0)
	var seen: Dictionary = {}
	var current: int = 0
	seen[current] = true
	for step in 4:
		_press(KEY_Q)
		var expected: int = (current + 1) % 4
		_check(int(game.builds.path) == expected,
			"%s Q cycles %s -> %s" % [STAGE_NAMES[stage], BUILD_NAMES[current], BUILD_NAMES[expected]])
		_check(int(game.combat.total) == 0 and not bool(game.started),
			"%s Q restarts the encounter" % STAGE_NAMES[stage])
		current = int(game.builds.path)
		seen[current] = true
	_check(seen.size() == 4 and int(game.builds.path) == 0,
		"%s Q visits all four builds and returns to blade" % STAGE_NAMES[stage])
	var full_hp: int = int(game.hp)
	var crowd: int = int(game.horde.positions.size())
	game.suspended = false
	game.aim = Vector3.FORWARD
	game.attack(false)
	for i in 3:
		game.simulate(STEP, Vector3.ZERO)
		game.rig.follow(game.ground, STEP)
		game._show_hero(STEP, false)
	_check(int(game.combat.serial) > 0, "%s combat begins before R" % STAGE_NAMES[stage])
	_press(KEY_R)
	_check(int(game.showcase.stage) == stage and int(game.builds.path) == 0,
		"R keeps %s and blade build" % STAGE_NAMES[stage])
	_check(int(game.hp) == full_hp and int(game.horde.living) == crowd
		and int(game.horde.positions.size()) == crowd and int(game.combat.total) == 0
		and int(game.combat.serial) == 0 and not bool(game.started),
		"R restarts %s with clean combat and crowd" % STAGE_NAMES[stage])


func _run_case(case_name: String, stage: int, path: int, mode: String,
		capture_name: String) -> void:
	_prepare(stage, path)
	hits = 0
	explosions = 0
	last_explosion_generation = 0
	var combat: Variant = game.combat
	combat.wounded.connect(_on_wounded)
	combat.killed.connect(_on_killed)
	combat.exploded.connect(_on_exploded)
	await _prime_hud()
	var ticks: int = 0
	var attacks: int = 0
	var ticks_since_attack: int = 22
	var capture_tick: int = -1
	var captured: bool = false
	var capture_reason: String = "not captured"
	var max_bolts: int = 0
	var max_cuts: int = 0
	var max_selected: int = 0
	var dash_used: bool = false
	var dash_tick: int = -1
	var radius: float = float(combat.blade_radius())
	while ticks < MIN_TICKS or (ticks < MAX_TICKS and not captured and int(game.hp) > 0):
		game.suspended = false
		var target: int = _nearest_live()
		var distance: float = INF
		if target >= 0:
			var offset: Vector3 = game.horde.positions[target] - game.ground
			offset.y = 0.0
			distance = offset.length()
			if offset.length_squared() > 0.0001:
				game.aim = offset.normalized()
		if mode == "dash" and not dash_used and target >= 0 and distance <= radius * 1.25:
			dash_used = true
			game.evade(game.aim)
			if float(game.dash) > 0.0:
				dash_tick = ticks
				if capture_tick < 0:
					capture_tick = ticks + 14
					capture_reason = "evade toward group + 14 ticks"
		ticks_since_attack += 1
		if target >= 0 and distance <= radius and ticks_since_attack >= 22:
			var serial_before: int = int(game.combat.serial)
			var hits_before: int = hits
			game.attack(false)
			if int(game.combat.serial) > serial_before:
				attacks += 1
				ticks_since_attack = 0
				var combo_after: int = int(game.combat.combo)
				var real_strike: bool = hits > hits_before
				if real_strike and capture_tick < 0:
					if mode == "first-hit" or mode == "duelist":
						capture_tick = ticks + 3
						capture_reason = "first real strike + 3 ticks"
					elif mode == "storm-third" and combo_after == 2:
						capture_tick = ticks + 3
						capture_reason = "real third hit + 3 frames"
		game.simulate(STEP, Vector3.ZERO)
		game.rig.follow(game.ground, STEP)
		game._show_hero(STEP, false)
		ticks += 1
		var bolts: int = int(game.builds._bolts.size())
		var cuts: int = int(game.fx._cuts.count)
		max_bolts = maxi(max_bolts, bolts)
		max_cuts = maxi(max_cuts, cuts)
		if capture_tick < 0 and mode == "blast" and explosions > 0:
			capture_tick = ticks + 4
			capture_reason = "first blast + 4 frames (generation %d)" % last_explosion_generation
		if capture_tick < 0 and mode == "storm-slice" and bolts > 0 and cuts > 0:
			capture_tick = ticks
			capture_reason = "first active lightning slice"
		if not captured and capture_tick >= 0 and ticks >= capture_tick:
			await _capture(capture_name, capture_reason, ticks, attacks, max_bolts, max_cuts)
			captured = true
			max_selected = maxi(max_selected, int(game.hud.health_bars.selected.size()))
		if not captured and ticks >= MIN_TICKS:
			capture_reason = "fallback after 8 seconds"
			await _capture(capture_name, capture_reason, ticks, attacks, max_bolts, max_cuts)
			captured = true
			max_selected = maxi(max_selected, int(game.hud.health_bars.selected.size()))
		if int(game.hp) <= 0:
			break
		if ticks >= MIN_TICKS and captured:
			break
	if not captured:
		capture_reason = "fallback at end"
		await _capture(capture_name, capture_reason, ticks, attacks, max_bolts, max_cuts)
		max_selected = maxi(max_selected, int(game.hud.health_bars.selected.size()))
	if mode == "dash":
		_check(dash_used and dash_tick >= 0, "%s evades toward the group once" % case_name)
	_check(ticks >= MIN_TICKS, "%s ran at least 8 seconds (%.2fs, hp=%d)" % [
		case_name, float(ticks) * STEP, int(game.hp)])
	print("CASE %s stage=%d(%s) path=%d(%s) event=%s ticks=%d elapsed=%.2fs attacks=%d hits=%d kills=%d hp=%d explosions=%d bolts_max=%d cuts_max=%d bars_selected=%d dash=%s" % [
		case_name, stage, STAGE_NAMES[stage], path, BUILD_NAMES[path], capture_reason, ticks,
		float(ticks) * STEP, attacks, hits, int(game.combat.total), int(game.hp), explosions,
		max_bolts, max_cuts, max_selected, "yes" if dash_used else "no"])


func _run() -> void:
	seed(34291)
	root.size = CAPTURE_SIZE
	root.content_scale_size = CAPTURE_SIZE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.engine"))
	var node: Node = Game.instantiate()
	game = node
	root.add_child(node)
	game.set_physics_process(false)
	if game.audio != null:
		game.audio.muted = true
	_check(game.showcase != null, "showcase is active with --showcase")
	if game.showcase == null:
		game.free()
		quit(1)
		return
	_check(game.builds != null, "showcase builds are available")
	if game.builds == null:
		game.free()
		quit(1)
		return
	_check(int(game.showcase.stage) == 0 and int(game.builds.path) == 0,
		"starts in Начало with blade build")
	_check(not bool(game.started), "starts idle before input")
	game.suspended = false
	await _capture("idle", "true idle at default camera", 0, 0, 0, 0)
	_verify_controls(1)
	_verify_controls(2)
	_press(KEY_1)
	await _run_case("start-blade", 0, 0, "first-hit", "start-blade")
	await _run_case("mid-storm", 1, 3, "storm-third", "mid-storm")
	await _run_case("late-blade", 2, 0, "blast", "late-blade")
	await _run_case("late-storm", 2, 3, "storm-slice", "late-storm")
	await _run_case("mid-dash", 1, 2, "dash", "mid-dash")
	await _run_case("mid-duelist", 1, 1, "duelist", "mid-duelist")
	print("Showcase natural playtest: %d failure(s)" % failures)
	game.free()
	quit(1 if failures else 0)
