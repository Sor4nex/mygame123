extends SceneTree

const Game := preload("res://main.tscn")
const STEP := 1.0 / 60.0
const TOTAL_FRAMES := 380
const WARMUP := 120
const CAPTURE_PATH := "res://.engine/late-impact.png"

var game: Variant
var kills: int = 0
var explosions: int = 0
var tick_now: int = 0
var last_explosion_tick: int = -1000

func _initialize() -> void:
	_run.call_deferred()

func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.echo = false
	game._input(event)

func _on_killed(_at: Vector3, _dir: Vector3, _charged: bool, _attack: int, _heavy: bool) -> void:
	kills += 1

func _on_exploded(_at: Vector3, _radius: float, _generation: int) -> void:
	explosions += 1
	last_explosion_tick = tick_now

func _nearest() -> int:
	var positions: PackedVector3Array = game.horde.positions
	var alive: PackedByteArray = game.horde.alive
	var origin: Vector3 = game.ground
	var best: int = -1
	var best_distance: float = INF
	for i in mini(positions.size(), alive.size()):
		if alive[i] == 0:
			continue
		var distance: float = Vector2(positions[i].x - origin.x, positions[i].z - origin.z).length_squared()
		if distance < best_distance:
			best_distance = distance; best = i
	return best

func _percentile(values: Array[float], fraction: float) -> float:
	if values.is_empty():
		return 0.0
	return values[clampi(int(ceil(fraction * float(values.size()))) - 1, 0, values.size() - 1)]

func _run() -> void:
	seed(34291)
	var resolution := Vector2i(1600, 900)
	root.size = resolution; root.content_scale_size = resolution
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.engine"))
	game = Game.instantiate()
	root.add_child(game)
	game.set_physics_process(false); game.suspended = false
	if game.audio != null:
		game.audio.muted = true
	if game.showcase == null or game.builds == null:
		print("BENCH ERROR showcase/builds unavailable; run with --showcase"); game.free(); quit(1)
		return
	_press(KEY_3)
	for i in 3: _press(KEY_Q)
	game.combat.killed.connect(_on_killed)
	game.combat.exploded.connect(_on_exploded)
	print("BENCH GPU=%s resolution=%dx%d stage=%d path=%d" % [RenderingServer.get_video_adapter_name(), resolution.x, resolution.y,
		int(game.showcase.stage), int(game.builds.path)])

	var samples: Array[float] = []
	var captured: bool = false
	for frame in TOTAL_FRAMES:
		var started: int = Time.get_ticks_usec()
		await process_frame
		game.suspended = false; tick_now = frame + 1
		var target: int = _nearest()
		if target >= 0:
			var offset: Vector3 = game.horde.positions[target] - game.ground
			offset.y = 0.0
			if offset.length_squared() > 0.0001: game.aim = offset.normalized()
		if frame % 22 == 0: game.attack(false)
		game.simulate(STEP, Vector3.ZERO)
		game.rig.follow(game.ground, STEP); game._show_hero(STEP, false)
		if frame >= WARMUP: samples.append(float(Time.get_ticks_usec() - started) / 1000.0)
		if not captured and tick_now >= 150:
			var effects: int = int(game.builds._bolts.size()) + int(game.fx._cuts.count)
			var substantial: bool = explosions >= 2 and tick_now - last_explosion_tick <= 10 and effects >= 5
			if substantial or tick_now == TOTAL_FRAMES:
				await RenderingServer.frame_post_draw
				var image: Image = root.get_texture().get_image()
				var result: Error = image.save_png(CAPTURE_PATH) if image != null else ERR_CANT_CREATE
				print("CAPTURE tick=%d explosions=%d recent=%s effects=%d living=%d size=%s result=%s path=%s" % [tick_now, explosions, str(tick_now - last_explosion_tick <= 10), effects, int(game.horde.living), str(image.get_size()) if image != null else "none", error_string(result), CAPTURE_PATH]); captured = true

	samples.sort()
	print("BENCH measured=%d p50=%.2fms p95=%.2fms p99=%.2fms max=%.2fms kills=%d explosions=%d" % [samples.size(), _percentile(samples, 0.50), _percentile(samples, 0.95), _percentile(samples, 0.99), samples[-1] if not samples.is_empty() else 0.0, kills, explosions])
	game.free()
	quit(0)
