extends SceneTree

const Game := preload("res://main.tscn")
const Horde := preload("res://scripts/horde.gd")
const STEP: float = 1.0 / 60.0
const FAR: Vector3 = Vector3(0.0, 0.0, 21.0)
const FWD: Vector3 = Vector3.FORWARD
const RIGHT: Vector3 = Vector3.RIGHT
const CAPTURE_SIZE: Vector2i = Vector2i(1600, 900)
const TOTAL_FRAMES: int = 360
const WARMUP_FRAMES: int = 120

var game: Variant
var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "--bench-dojo" in args:
		_run_bench.call_deferred()
	else:
		_run_preview.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func _save(name_hint: String) -> void:
	var image: Image = root.get_texture().get_image()
	if image == null:
		_check(false, "capture %s has an image" % name_hint)
		return
	var image_size: Vector2i = image.get_size()
	_check(image_size == CAPTURE_SIZE,
		"capture %s is 1600x900 (got %s)" % [name_hint, str(image_size)])
	var path: String = "res://.engine/" + name_hint + ".png"
	var result: Error = image.save_png(path)
	_check(result == OK, "save " + name_hint)
	if result == OK:
		print("SAVE ", name_hint, " ", image_size)


func _press(key: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	event.echo = false
	game._input(event)


func _settle() -> void:
	for i in 4:
		await process_frame
		await RenderingServer.frame_post_draw


func _tick(count: int, move: Vector3 = Vector3.ZERO) -> void:
	for _i in count:
		game.simulate(STEP, move)
		game._show_hero(STEP, not move.is_zero_approx())
		game.rig.follow(game.ground, STEP)


func _park() -> void:
	var horde: Variant = game.horde
	var positions: PackedVector3Array = horde.positions
	for i in positions.size():
		horde.set_pose(i, FAR)


func _set_health(slot: int, value: int) -> void:
	var horde: Variant = game.horde
	var health: PackedInt32Array = horde.health
	health[slot] = value
	horde.health = health


func _pose(slot: int, pos: Vector3) -> void:
	var horde: Variant = game.horde
	horde.set_pose(slot, pos)


func _stage(poses: Array[Vector3], variant_id: int, health_value: int) -> Array[int]:
	var result: Array[int] = []
	var horde: Variant = game.horde
	var positions: PackedVector3Array = horde.positions
	var count: int = positions.size()
	for i in poses.size():
		var slot: int = i
		if slot >= count:
			break
		horde.set_variant(slot, variant_id)
		_set_health(slot, health_value)
		horde.set_pose(slot, poses[i])
		result.append(slot)
	return result


func _pin(slots: Array[int], poses: Array[Vector3]) -> void:
	for i in slots.size():
		if i < poses.size():
			_pose(slots[i], poses[i])


func _effects() -> Array[Dictionary]:
	var raw: Variant = game.lab.battle.effects
	var result: Array[Dictionary] = []
	for value in raw:
		result.append(value as Dictionary)
	return result


func _find_effect(kind: String) -> Dictionary:
	var effects: Array[Dictionary] = _effects()
	for ev in effects:
		if String(ev.get("kind", "")) == kind:
			return ev
	return {}


func _has_effect(kind: String) -> bool:
	return not _find_effect(kind).is_empty()


func _elite_slots() -> Array[int]:
	var result: Array[int] = []
	var horde: Variant = game.horde
	var variants: PackedByteArray = horde.variant
	for i in variants.size():
		if int(variants[i]) == Horde.VARIANT_ELITE:
			result.append(i)
	return result


func _offer_count() -> int:
	var lab: Variant = game.lab
	var offers: Array = lab.offers
	return offers.size()


func _make_ranks(values: Dictionary) -> PackedInt32Array:
	var ranks: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0])
	for key in values.keys():
		var id: int = int(key)
		if id >= 0 and id < ranks.size():
			ranks[id] = int(values[key])
	return ranks


func _begin_combat(spec: int, stage: int, level: int, ranks: Dictionary) -> void:
	var lab: Variant = game.lab
	lab.spec = spec
	lab.clear_skills()
	lab.level = level
	lab.ranks = _make_ranks(ranks)
	lab.invincible = true
	lab.menu = ""
	game.showcase.stage = stage
	game.reset()
	await process_frame
	game.rig.yaw = 0.0
	game.rig.tilt = 47.0
	game.rig.distance = 14.5
	game.rig.follow(game.ground, 0.0)


func _run_preview() -> void:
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
	if game.showcase == null or game.builds != null or game.lab == null or game.dojo_ui == null:
		print("FAIL dojo preview requires -- --dojo and the dojo scripts")
		quit(1)
		return
	await _capture_menu()
	await _capture_skills()
	await _capture_all()
	await _capture_blade_wave()
	await _capture_duelist()
	await _capture_rush()
	await _capture_shadow()
	print("Dojo preview: %d checks, %d failure(s)" % [checks, failures])
	game.free()
	quit(1 if failures else 0)


func _capture_menu() -> void:
	var lab: Variant = game.lab
	lab.spec = -1
	lab.clear_skills()
	lab.level = 2
	lab.invincible = true
	lab.menu = "spec"
	lab.roll_specs()
	game.showcase.stage = 0
	game.reset()
	await _settle()
	_check(String(lab.menu) == "spec" and _offer_count() == 3,
		"spec menu has three real offers")
	_save("dojo-menu")


func _capture_skills() -> void:
	_press(KEY_1)
	await _settle()
	var lab: Variant = game.lab
	_check(String(lab.menu) == "skills" and int(lab.spec) >= 0,
		"number key chooses a real spec and shows skill cards")
	_check(_offer_count() == 3, "skill menu shows three real cards")
	_save("dojo-skills")


func _capture_all() -> void:
	_press(KEY_1)
	_press(KEY_2)
	await process_frame
	var lab: Variant = game.lab
	lab.menu = "all"
	game.reset()
	await _settle()
	_check(String(lab.menu) == "all" and int(lab.used()) >= 1, "all-skills grid is open with learned ranks")
	_save("dojo-all")


func _capture_blade_wave() -> void:
	await _begin_combat(0, 1, 7, {})
	_park()
	game.aim = FWD
	game.rig.tilt = 47.0
	game.rig.distance = 14.8
	game.rig.follow(game.ground, 0.0)
	game.attack(false)
	_tick(24)
	game.attack(false)
	_tick(24)
	_check(int(game.combat.combo) == 1, "blade capture primes third swing")
	var poses: Array[Vector3] = []
	for i in 8:
		var lateral: float = (float(i % 4) - 1.5) * 0.8
		var depth: float = -1.05 - floorf(float(i) / 4.0) * 0.85
		poses.append(Vector3(lateral, 0.0, depth))
	for i in 8:
		var lateral: float = (float(i % 4) - 1.5) * 0.95
		var depth: float = -3.25 - floorf(float(i) / 4.0) * 0.75
		poses.append(Vector3(lateral, 0.0, depth))
	var slots: Array[int] = _stage(poses, Horde.VARIANT_GRUNT, 100)
	game.aim = FWD
	game.attack(false)
	_check(int(game.combat.combo) == 2, "blade capture launches the third swing")
	var wave_in_motion: bool = false
	for _frame in 14:
		_pin(slots, poses)
		_tick(1)
		var wave: Dictionary = _find_effect("wave")
		if not wave.is_empty() and float(wave.get("age", 0.0)) >= 0.06 \
				and float(wave.get("age", 0.0)) < float(wave.get("life", 0.0)):
			wave_in_motion = true
			break
	_check(wave_in_motion, "blade wave is captured in motion")
	await _settle()
	_save("dojo-blade-wave")


func _capture_duelist() -> void:
	await _begin_combat(1, 1, 2, {})
	_park()
	game.rig.tilt = 46.0
	game.rig.distance = 13.8
	var elites: Array[int] = _elite_slots()
	_check(elites.size() >= 1, "duelist capture has an elite")
	if elites.is_empty():
		return
	var elite_slot: int = elites[0]
	var elite_pos: Vector3 = FWD * 0.95
	var horde: Variant = game.horde
	horde.set_variant(elite_slot, Horde.VARIANT_ELITE)
	game.aim = FWD
	for hit in 4:
		_pose(elite_slot, elite_pos)
		game.attack(false)
		if hit < 3:
			_tick(52)
	var battle: Variant = game.lab.battle
	_check(int(battle.focus) == elite_slot and int(battle.stacks) == 3,
		"duelist capture reaches x1.6 concentration")
	var extra_poses: Array[Vector3] = [
		Vector3(-0.95, 0.0, -1.7), Vector3(0.95, 0.0, -1.75),
		Vector3(-1.65, 0.0, -2.2), Vector3(-0.7, 0.0, -2.4),
		Vector3(0.7, 0.0, -2.4), Vector3(1.7, 0.0, -2.1),
		Vector3(-2.25, 0.0, -3.1), Vector3(-1.0, 0.0, -3.3),
		Vector3(0.5, 0.0, -3.4), Vector3(2.1, 0.0, -3.2),
	]
	var extra_slots: Array[int] = []
	var positions: PackedVector3Array = horde.positions
	for candidate in positions.size():
		if candidate == elite_slot:
			continue
		if extra_slots.size() >= extra_poses.size():
			break
		var extra_index: int = extra_slots.size()
		horde.set_variant(candidate, Horde.VARIANT_GRUNT)
		_set_health(candidate, 100)
		_pose(candidate, extra_poses[extra_index])
		extra_slots.append(candidate)
	var near_poses: Array[Vector3] = [elite_pos, extra_poses[0], extra_poses[1]]
	var near_slots: Array[int] = [elite_slot, extra_slots[0], extra_slots[1]]
	for _frame in 3:
		_pin(near_slots, near_poses)
		for i in range(2, extra_slots.size()):
			_pose(extra_slots[i], extra_poses[i])
		_tick(1)
	_check(int(battle.focus) == elite_slot and int(battle.stacks) == 3,
		"duelist focus stays at x1.6 for the capture")
	await _settle()
	_save("dojo-duelist")


func _capture_rush() -> void:
	await _begin_combat(2, 1, 2, {4: 1, 5: 1})
	_park()
	game.rig.tilt = 48.0
	game.rig.distance = 15.8
	game.rig.follow(game.ground, 0.0)
	var poses: Array[Vector3] = []
	for i in 12:
		var col: int = i % 4
		var row: int = int(floorf(float(i) / 4.0))
		poses.append(Vector3(1.25 + float(col) * 1.05, 0.0, (float(row) - 1.0) * 0.75))
	var slots: Array[int] = _stage(poses, Horde.VARIANT_GRUNT, 100)
	game.aim = RIGHT
	game.ground = Vector3.ZERO
	game.evade(RIGHT)
	var captured_ready: bool = false
	for _frame in 70:
		_pin(slots, poses)
		_tick(1)
		if float(game.dash) <= 0.0 and _has_effect("fire"):
			captured_ready = true
			break
	var battle: Variant = game.lab.battle
	_check(captured_ready and bool(battle.impulse) and _has_effect("fire"),
		"rush capture shows earned impulse and fire trail")
	var midpoint: Vector3 = Vector3(3.0, 0.0, 0.0)
	game.rig.follow(midpoint, 0.0)
	game._show_hero(STEP, false)
	await _settle()
	_save("dojo-rush")


func _capture_shadow() -> void:
	await _begin_combat(3, 1, 2, {})
	_park()
	game.rig.tilt = 50.0
	game.rig.distance = 17.2
	game.rig.follow(game.ground, 0.0)
	game.aim = RIGHT
	game.ground = Vector3.ZERO
	var start: Vector3 = game.ground
	game.evade(RIGHT)
	var frames: int = 0
	while float(game.dash) > 0.0 and frames < 120:
		_tick(1)
		frames += 1
	var battle: Variant = game.lab.battle
	_check(float(battle.shadow_time) > 2.0, "shadow capture has active shadow")
	var shadow_poses: Array[Vector3] = [
		start + Vector3(1.45, 0.0, -0.65), start + Vector3(1.7, 0.0, 0.0),
		start + Vector3(1.45, 0.0, 0.65), start + Vector3(2.35, 0.0, -0.5),
		start + Vector3(2.55, 0.0, 0.25), start + Vector3(2.3, 0.0, 0.72),
	]
	var shadow_slots: Array[int] = _stage(shadow_poses, Horde.VARIANT_GRUNT, 100)
	var crowd_poses: Array[Vector3] = [
		Vector3(7.4, 0.0, -1.6), Vector3(8.2, 0.0, -0.5), Vector3(7.7, 0.0, 1.0),
		Vector3(6.9, 0.0, -3.0), Vector3(8.5, 0.0, -2.6),
	]
	var crowd_slots: Array[int] = []
	var horde: Variant = game.horde
	var horde_positions: PackedVector3Array = horde.positions
	for i in crowd_poses.size():
		var slot: int = shadow_slots.size() + i
		if slot < horde_positions.size():
			horde.set_variant(slot, Horde.VARIANT_GRUNT)
			_set_health(slot, 100)
			_pose(slot, crowd_poses[i])
			crowd_slots.append(slot)
	game.aim = Vector3.LEFT
	game.attack(false)
	var active_slash: bool = false
	for _frame in 60:
		_pin(shadow_slots, shadow_poses)
		_pin(crowd_slots, crowd_poses)
		_tick(1)
		var swing: float = float(battle.shadow_swing)
		if swing >= 0.15 and swing <= 0.9 and _has_effect("shadow"):
			active_slash = true
			break
	_check(active_slash and float(battle.shadow_time) > 1.0,
		"shadow capture shows the stationary copy mid-slash")
	game.rig.follow(Vector3(3.1, 0.0, 0.0), 0.0)
	game._show_hero(STEP, false)
	await _settle()
	_save("dojo-shadow")


# ---------------------------------------------------------------------------
# Optional rendered benchmark: 180 enemies, 5 learned skills, warmup split.

func _nearest() -> int:
	var horde: Variant = game.horde
	var positions: PackedVector3Array = horde.positions
	var alive: PackedByteArray = horde.alive
	var origin: Vector3 = game.ground
	var best: int = -1
	var best_distance: float = INF
	for i in mini(positions.size(), alive.size()):
		if alive[i] == 0:
			continue
		var dx: float = positions[i].x - origin.x
		var dz: float = positions[i].z - origin.z
		var distance: float = dx * dx + dz * dz
		if distance < best_distance:
			best_distance = distance
			best = i
	return best


func _percentile(sorted_values: Array[float], fraction: float) -> float:
	if sorted_values.is_empty():
		return 0.0
	var index: int = clampi(int(ceil(fraction * float(sorted_values.size()))) - 1, 0, sorted_values.size() - 1)
	return sorted_values[index]


func _run_bench() -> void:
	seed(34291)
	root.size = CAPTURE_SIZE
	root.content_scale_size = CAPTURE_SIZE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.engine"))
	var node: Node = Game.instantiate()
	game = node
	root.add_child(node)
	game.set_physics_process(false)
	game.suspended = false
	if game.audio != null:
		game.audio.muted = true
	if game.showcase == null or game.lab == null or game.builds != null:
		print("DOJO BENCH ERROR dojo mode unavailable; run with -- --dojo")
		game.free()
		quit(1)
		return
	var lab: Variant = game.lab
	lab.spec = 2
	lab.clear_skills()
	lab.level = 7
	lab.ranks = _make_ranks({0: 1, 1: 1, 2: 1, 4: 1, 5: 1})
	lab.invincible = true
	lab.menu = ""
	game.showcase.stage = 2
	game.reset()
	var horde: Variant = game.horde
	var horde_positions: PackedVector3Array = horde.positions
	var enemy_count: int = horde_positions.size()
	var learned: int = int(lab.used())
	if enemy_count != 180 or learned != 5:
		print("DOJO BENCH ERROR setup enemies=%d skills=%d" % [enemy_count, learned])
		game.free()
		quit(1)
		return
	print("DOJO BENCH GPU=%s resolution=%dx%d stage=2 enemies=%d skills=%d"
		% [RenderingServer.get_video_adapter_name(), CAPTURE_SIZE.x, CAPTURE_SIZE.y, enemy_count, learned])
	var before_samples: Array[float] = []
	var after_samples: Array[float] = []
	for frame in TOTAL_FRAMES:
		var started: int = Time.get_ticks_usec()
		await process_frame
		game.suspended = false
		var target: int = _nearest()
		if target >= 0:
			var positions: PackedVector3Array = horde.positions
			var offset: Vector3 = positions[target] - game.ground
			offset.y = 0.0
			if offset.length_squared() > 0.0001:
				game.aim = offset.normalized()
		if frame % 22 == 0:
			game.attack(false)
		if float(game.dash_cd) <= 0.0 and float(game.dash) <= 0.0 and frame % 100 == 20:
			var dash_dir: Vector3 = game.aim
			if dash_dir.length_squared() > 0.0001:
				game.evade(dash_dir)
		if not bool(game.jumping) and float(game.jump_cd) <= 0.0 and not bool(game.diving) and frame % 100 == 55:
			game.jump()
		if bool(game.jumping) and not bool(game.diving) and float(game.combat.swing) < 0.0:
			game.attack(false)
		game.simulate(STEP, Vector3.ZERO)
		game.rig.follow(game.ground, STEP)
		game._show_hero(STEP, false)
		var elapsed_ms: float = float(Time.get_ticks_usec() - started) / 1000.0
		if frame < WARMUP_FRAMES:
			before_samples.append(elapsed_ms)
		else:
			after_samples.append(elapsed_ms)
	before_samples.sort()
	after_samples.sort()
	var total_hits: int = int(game.combat.total)
	print("DOJO BENCH frames=%d warmup=%d before_n=%d before_p50=%.2fms before_p95=%.2fms after_n=%d after_p50=%.2fms after_p95=%.2fms after_max=%.2fms hits=%d"
		% [TOTAL_FRAMES, WARMUP_FRAMES, before_samples.size(),
			_percentile(before_samples, 0.50), _percentile(before_samples, 0.95),
			after_samples.size(), _percentile(after_samples, 0.50),
			_percentile(after_samples, 0.95),
			after_samples[after_samples.size() - 1] if not after_samples.is_empty() else 0.0,
			total_hits])
	game.free()
	quit(0)
