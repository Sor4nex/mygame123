extends Node

const PREVIEW_STEP := 1.0 / 60.0
const PREVIEW_FRAMES := {
	1: "start",
	100: "approach",
	112: "blade",
	123: "wave",
	192: "after",
	296: "spin",
	360: "dash",
	460: "jump",
	476: "slam",
	494: "beauty",
}


# Runs only on explicit CLI test flags. Report frame times from a monotonic clock.
var game
var mode := ""
var since := 0
var frame_at := 0
var phase := 0
var samples: Array[float] = []
var failures := 0

func start(target, args: PackedStringArray) -> void:
	game = target
	mode = "bench" if "--bench" in args else ("preview" if "--preview" in args else "smoke")
	if mode == "smoke":
		call_deferred("_smoke")
		return
	if mode == "bench":
		get_window().size = Vector2i(1920, 1080)
		get_window().content_scale_size = Vector2i(1920,1080)
	print("DISPLAY ",get_viewport().get_texture().get_size()," GPU ",RenderingServer.get_video_adapter_name()," / ",RenderingServer.get_current_rendering_method())
	since = Time.get_ticks_usec()
	frame_at = since
	if mode == "preview":
		game.set_physics_process(false)
		call_deferred("_preview")

func _check(test: bool, label: String) -> void:
	print("PASS " if test else "FAIL ", label)
	if not test:
		failures += 1

func _smoke() -> void:
	game.set_physics_process(false)
	game.jump()
	for i in 20:
		game.simulate(1.0/60,Vector3.ZERO)
	_check(game.height > 1.5, "jump")
	game.horde.set_pose(0,Vector3.BACK*2)
	game.attack(false)
	for i in 10:
		game.simulate(1.0/60,Vector3.ZERO)
	_check(game.height == 0 and not game.diving and game.combat.last > 0, "jump slam")
	game.reset()
	game.evade(Vector3.RIGHT)
	for i in 40:
		game.simulate(1.0/60,Vector3.ZERO)
	var dash_travel: float = game._dash_travel(40.0 / 60.0)
	_check(game.ground.x > dash_travel - 0.01 and game.dash_cd > 0, "dash")
	game.reset()
	for i in 950:
		game.simulate(1.0/60,Vector3.ZERO)
		if game.hp == 0:
			break
	_check(game.hp == 0, "death")
	game.reset()
	_check(game.hp == 100 and not game.started and game.combat.total == 0 and game.horde.living == 200,"restart")
	get_tree().quit(1 if failures else 0)

func _preview() -> void:
	seed(34291)
	for tick in range(1, 495):
		_preview_action(tick)
		game._physics_process(PREVIEW_STEP)

		if PREVIEW_FRAMES.has(tick):
			# Wait for HUD redraw and a completed render while the simulation is frozen.
			for settled in 4:
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
			_capture(PREVIEW_FRAMES[tick], tick)
	get_tree().quit(1 if failures else 0)

func _preview_action(tick: int) -> void:
	match tick:
		2:
			game.started = true
			game.empowered = true
		101:
			game.attack(false)
		193, 297, 361:
			# Reset each ability vignette to the same seeded formation.
			game.reset()
			game.started = true
		290:
			game.attack(true)
		356:
			game.evade(Vector3.RIGHT)
		441:
			game.jump()
		461:
			game.attack(false)
		477:
			game.reset()
			game.horde.hide()
			game.rig.yaw = deg_to_rad(163.0)
			game.rig.tilt = 27.0
			game.rig.distance = 9.5
			game.aim = game.rig.move_direction(Vector2(-0.74, 0.67))

func _capture(name_hint: String, tick: int) -> void:
	var image := get_viewport().get_texture().get_image()
	var result := image.save_png("res://.engine/" + name_hint + ".png")
	print("SAVE ", name_hint, " tick=", tick, " ", result)
	if result != OK:
		failures += 1

func _report(label: String) -> void:
	var elapsed := 0.0
	for d in samples:
		elapsed += d
	samples.sort()
	if not samples.is_empty():
		print("BENCH ",get_window().size," render=",get_viewport().get_texture().get_size()," drawn=",Engine.get_frames_drawn()," ",game.T.COUNTS[game.count_index]," ",label," frames=",samples.size()," avg_fps=%.1f p99_ms=%.2f worst_ms=%.2f kills=%d" % [1000*samples.size()/elapsed,samples[floori((samples.size()-1)*0.99)],samples.back(),game.combat.total])
	samples.clear()

func _advance(now: int) -> void:
	phase += 1
	since = now

func _process(_dt: float) -> void:
	if mode != "bench" or not game:
		return
	var now := Time.get_ticks_usec()
	var t := (now - since) * 0.000001
	var ms := (now - frame_at) * 0.001
	frame_at = now
	match phase:
		0:
			if t > 0.65:
				game.empowered = true
				game.attack(false)
				_advance(now)
		1:
			if t > 1.4:
				print("FRAMEBUFFER ",get_viewport().get_texture().get_image().get_size())
				game.reset()
				_advance(Time.get_ticks_usec())
		2:
			if t > 0.5:
				game.started = true
				_advance(now)
		3:
			if t > 0.15:
				samples.append(ms)
			if t >= 1.85:
				_report("approach")
				game.attack(false)
				_advance(now)
		4:
			samples.append(ms)
			if t >= 0.95:
				_report("explosion")
				if game.count_index == 0:
					game.count_index = 1
					game.reset()
					_advance(now)
					phase = 0
				else:
					get_tree().quit()
