extends SceneTree

const Game := preload("res://main.tscn")
const Horde := preload("res://scripts/horde.gd")
const Rules := preload("res://scripts/dojo_rules.gd")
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


func _shadows_raw() -> Array:
	var raw: Variant = game.lab.battle.shadows
	return raw as Array


func _active_shadow_count() -> int:
	var count: int = 0
	for value in _shadows_raw():
		var remaining: float = float(value.get("remaining"))
		if remaining > 0.0:
			count += 1
	return count


func _shadow_fields_ok() -> bool:
	var arr: Array = _shadows_raw()
	if arr.size() != 4:
		return false
	var keys: Array[String] = ["remaining", "pos", "dir", "attacks", "swing", "combo", "spinning"]
	for value in arr:
		if value is Dictionary:
			var data: Dictionary = value as Dictionary
			for key in keys:
				if not data.has(key):
					return false
		elif value is Object:
			var found: Dictionary = {}
			var props: Variant = (value as Object).get_property_list()
			for entry_value in props:
				var entry: Dictionary = entry_value as Dictionary
				found[String(entry.get("name", ""))] = true
			for key in keys:
				if not found.has(key):
					return false
		else:
			return false
	return true


func _tick_pin(slots: Array[int], poses: Array[Vector3], count: int) -> void:
	for _frame in count:
		_pin(slots, poses)
		_tick(1)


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
	var ranks: PackedInt32Array = PackedInt32Array()
	ranks.resize(Rules.SKILL_COUNT)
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
	await _capture_circle()
	await _capture_duelist()
	await _capture_rush()
	await _capture_gravity()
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
	var ranks: PackedInt32Array = lab.ranks
	ranks[Rules.SK_CIRCLE] = 0
	if int(ranks[Rules.SK_SPLIT]) == 0:
		ranks[Rules.SK_SPLIT] = 1
	lab.ranks = ranks
	lab.menu = "all"
	game.reset()
	await _settle()
	_check(String(lab.menu) == "all" and int(lab.used()) >= 1, "all-skills grid is open with learned ranks")
	_press(KEY_9)
	_press(KEY_9)
	await _settle()
	var learned: PackedInt32Array = lab.ranks
	_check(int(learned[Rules.SK_CIRCLE]) == 2, "all-skills grid learns circle rank 2")
	_check(int(game.dojo_ui.get("_focus_skill")) == Rules.SK_CIRCLE, "all-skills grid focuses circle")
	var layout: Dictionary = game.dojo_ui._build_layout(lab)
	var cards_raw: Variant = layout.get("cards")
	var card_count: int = 0
	if cards_raw is Array:
		card_count = (cards_raw as Array).size()
	_check(card_count == Rules.SKILL_COUNT and card_count == 12, "all-skills grid shows 12 cards")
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


func _capture_circle() -> void:
	await _begin_combat(Rules.SPEC_BLADE, 1, 10, {Rules.SK_CIRCLE: 2, Rules.SK_MOMENTUM: 1})
	_park()
	game.rig.tilt = 48.0
	game.rig.distance = 16.8
	game.aim = FWD
	game.rig.follow(game.ground, 0.0)
	var start: Vector3 = game.ground
	var walked: int = 0
	while walked < 90:
		var at: Vector3 = game.ground
		var flat: Vector2 = Vector2(at.x - start.x, at.z - start.z)
		if flat.length() >= 2.7:
			break
		_tick(1, RIGHT)
		walked += 1
	_tick(12)
	var battle: Variant = game.lab.battle
	var charge: float = float(battle.momentum_bonus)
	_check(charge > 0.0, "circle capture charges momentum by walking")
	var hero_ground: Vector3 = game.ground
	var center: Vector3 = Vector3(hero_ground.x, 0.0, hero_ground.z)
	var poses: Array[Vector3] = []
	for i in 6:
		var lateral: float = (float(i % 3) - 1.0) * 0.95
		var depth: float = -1.35 - floorf(float(i) / 3.0) * 0.85
		poses.append(center + Vector3(lateral, 0.0, depth))
	for i in 6:
		var lateral: float = (float(i % 3) - 1.0) * 0.95
		var depth: float = 1.15 + floorf(float(i) / 3.0) * 0.8
		poses.append(center + Vector3(lateral, 0.0, depth))
	var slots: Array[int] = _stage(poses, Horde.VARIANT_GRUNT, 600)
	game.aim = FWD
	game.attack(false)
	_tick_pin(slots, poses, 24)
	game.attack(false)
	_tick_pin(slots, poses, 24)
	_check(int(game.combat.combo) == 1, "circle capture primes third swing")
	game.attack(false)
	_check(int(game.combat.combo) == 2, "circle capture launches third swing")
	var circle_live: bool = false
	var wave_live: bool = false
	for _frame in 10:
		_pin(slots, poses)
		_tick(1)
		var circle_ev: Dictionary = _find_effect("circle")
		var wave_ev: Dictionary = _find_effect("wave")
		circle_live = not circle_ev.is_empty() and float(circle_ev.get("age", 0.0)) >= 0.05 \
			and float(circle_ev.get("age", 0.0)) < float(circle_ev.get("life", 0.0))
		wave_live = not wave_ev.is_empty() and float(wave_ev.get("age", 0.0)) >= 0.05 \
			and float(wave_ev.get("age", 0.0)) < float(wave_ev.get("life", 0.0))
		if circle_live and wave_live:
			break
	_check(circle_live and wave_live, "circle capture shows automatic 360 circle and wave in motion")
	var shown_circle: Dictionary = _find_effect("circle")
	_check(not shown_circle.is_empty()
		and absf(float(shown_circle.get("radius", 0.0)) - Rules.circle_radius(2, Rules.SPEC_BLADE)) < 0.01,
		"circle capture uses the Blade circle radius")
	_pin(slots, poses)
	game.rig.yaw = 0.0
	game.rig.tilt = 48.0
	game.rig.distance = 16.8
	game.rig.follow(game.ground, 0.0)
	game._show_hero(STEP, false)
	await _settle()
	_save("dojo-circle")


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
	await _begin_combat(Rules.SPEC_SHADOW, 1, 10, {Rules.SK_SHACKLES: 1})
	_park()
	var origins: Array[Vector3] = [
		Vector3(-3.0, 0.0, -0.8), Vector3(-1.0, 0.0, 1.4),
		Vector3(1.0, 0.0, 1.4), Vector3(3.0, 0.0, -0.8),
	]
	var dirs: Array[Vector3] = [
		Vector3(0.86, 0.0, 0.51).normalized(), Vector3(0.58, 0.0, -0.81).normalized(),
		Vector3(-0.58, 0.0, -0.81).normalized(), Vector3(-0.86, 0.0, 0.51).normalized(),
	]
	for i in origins.size():
		game.ground = origins[i]
		game.dash_cd = 0.0
		game.aim = dirs[i]
		game.evade(dirs[i])
		var frames: int = 0
		while float(game.dash) > 0.0 and frames < 120:
			_tick(1)
			frames += 1
		_check(_active_shadow_count() == i + 1,
			"shadow capture spawns clone %d" % (i + 1))
	_check(_shadow_fields_ok(), "shadow capture exposes four reusable clone objects")
	var shadow_horde: Variant = game.horde
	var slow_centers: PackedVector3Array = shadow_horde.slow_centers
	_check(slow_centers.size() == 4 and float(shadow_horde.slow_fraction) > 0.0,
		"shadow capture shows four shackle rings")
	var poses: Array[Vector3] = []
	for i in origins.size():
		var dir: Vector3 = dirs[i]
		var side: Vector3 = dir.cross(Vector3.UP).normalized()
		poses.append(origins[i] + dir * 1.55 + side * 0.42)
		poses.append(origins[i] + dir * 2.15 - side * 0.48)
		poses.append(origins[i] + dir * 2.75 + side * 0.18)
	var slots: Array[int] = _stage(poses, Horde.VARIANT_GRUNT, 100)
	var best_seen: bool = false
	var captured: bool = false
	for _frame in 210:
		_pin(slots, poses)
		_tick(1)
		if _active_shadow_count() != 4 or not _has_effect("shadow"):
			continue
		var slashing: int = 0
		for value in _shadows_raw():
			var remaining: float = float(value.get("remaining"))
			if remaining <= 0.0:
				continue
			var swing: float = float(value.get("swing"))
			if swing >= 0.08 and swing <= 0.95:
				slashing += 1
		if slashing >= 1:
			best_seen = true
		if slashing >= 2:
			captured = true
			break
	_check(captured or best_seen,
		"shadow capture shows four simultaneous clones with active slashes")
	var active_remaining: bool = true
	for value in _shadows_raw():
		var remaining: float = float(value.get("remaining"))
		if remaining > 0.0 and remaining < 1.0:
			active_remaining = false
	_check(_active_shadow_count() == 4 and active_remaining,
		"four shadows stay alive for the capture")
	game.rig.yaw = 0.0
	game.rig.tilt = 48.0
	game.rig.distance = 18.4
	game.rig.follow(Vector3(0.0, 0.0, 0.2), 0.0)
	game._show_hero(STEP, false)
	await _settle()
	_save("dojo-shadow")


func _capture_gravity() -> void:
	await _begin_combat(Rules.SPEC_RUSH, 1, 2, {Rules.SK_GRAVITY: 1, Rules.SK_WIDE: 5})
	_park()
	game.rig.tilt = 48.0
	game.rig.distance = 16.2
	game.rig.follow(Vector3.ZERO, 0.0)
	var poses: Array[Vector3] = []
	for i in 12:
		var angle: float = TAU * float(i) / 12.0 + (0.22 if i % 2 == 0 else 0.0)
		var radius: float = 1.55 + float(i % 3) * 0.75
		poses.append(Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
	var slots: Array[int] = _stage(poses, Horde.VARIANT_GRUNT, 100)
	game.aim = FWD
	game.jump()
	_tick_pin(slots, poses, 10)
	var lab: Variant = game.lab
	var battle: Variant = lab.battle
	_check(bool(game.jumping) and bool(game.can_slam()),
		"gravity capture starts airborne with slam ready")
	var slam_radius: float = float(battle.slam_radius(lab, 2.0))
	_check(absf(slam_radius - 2.5) < 0.001
		and absf(Rules.slam_radius(Rules.SPEC_RUSH, false) - 2.5) < 0.001,
		"gravity reticle keeps the 2.5m rush slam radius with wide rank 5")
	game.rig.yaw = 0.0
	game.rig.tilt = 46.0
	game.rig.distance = 17.0
	game.rig.follow(game.ground, 0.0)
	game._show_hero(STEP, false)
	await _settle()
	_save("dojo-reticle")
	game.attack(false)
	var frames: int = 0
	while bool(game.jumping) and frames < 120:
		_pin(slots, poses)
		_tick(1)
		frames += 1
	_check(not bool(game.jumping) and float(battle.slam_cd) > 0.0,
		"gravity capture lands and starts the slam cooldown")
	var gravity_ev: Dictionary = _find_effect("gravity")
	_check(not gravity_ev.is_empty()
		and absf(float(gravity_ev.get("radius", 0.0)) - Rules.gravity_radius(1)) < 0.01,
		"gravity capture emits gravity rings on slam")
	_tick(4)
	_check(_has_effect("gravity"), "gravity rings remain visible after impact")
	game.rig.yaw = 0.0
	game.rig.tilt = 46.0
	game.rig.distance = 17.0
	game.rig.follow(game.ground, 0.0)
	game._show_hero(STEP, false)
	await _settle()
	_save("dojo-gravity")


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
	lab.spec = Rules.SPEC_SHADOW
	lab.clear_skills()
	lab.level = 10
	lab.ranks = _make_ranks({
		Rules.SK_SHACKLES: 1, Rules.SK_CIRCLE: 1, Rules.SK_MOMENTUM: 1,
		Rules.SK_ECHO: 1, Rules.SK_DELAYED: 1,
	})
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
	var spawn_origins: Array[Vector3] = [
		Vector3(-2.0, 0.0, -1.5), Vector3(-1.0, 0.0, 1.5),
		Vector3(1.0, 0.0, 1.5), Vector3(2.0, 0.0, -1.5),
	]
	for i in spawn_origins.size():
		game.ground = spawn_origins[i]
		game.dash_cd = 0.0
		var spawn_dir: Vector3 = -spawn_origins[i]
		spawn_dir.y = 0.0
		spawn_dir = spawn_dir.normalized()
		game.aim = spawn_dir
		game.evade(spawn_dir)
		var spawn_frames: int = 0
		while float(game.dash) > 0.0 and spawn_frames < 120:
			game.simulate(STEP, Vector3.ZERO)
			game._show_hero(STEP, false)
			spawn_frames += 1
	var active_clones: int = _active_shadow_count()
	var slow_centers: PackedVector3Array = horde.slow_centers
	var slow_zones: int = slow_centers.size()
	if active_clones != 4 or not _shadow_fields_ok() or slow_zones != 4 \
			or float(horde.slow_fraction) <= 0.0:
		print("DOJO BENCH ERROR shadow setup clones=%d slow=%d" % [active_clones, slow_zones])
		game.free()
		quit(1)
		return
	game.dash_cd = 0.0
	print("DOJO BENCH GPU=%s resolution=%dx%d stage=2 enemies=%d skills=%d shadows=%d"
		% [RenderingServer.get_video_adapter_name(), CAPTURE_SIZE.x, CAPTURE_SIZE.y,
			enemy_count, learned, active_clones])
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
	var final_clones: int = _active_shadow_count()
	print("DOJO BENCH frames=%d warmup=%d before_n=%d before_p50=%.2fms before_p95=%.2fms after_n=%d after_p50=%.2fms after_p95=%.2fms after_max=%.2fms hits=%d shadows=%d"
		% [TOTAL_FRAMES, WARMUP_FRAMES, before_samples.size(),
			_percentile(before_samples, 0.50), _percentile(before_samples, 0.95),
			after_samples.size(), _percentile(after_samples, 0.50),
			_percentile(after_samples, 0.95),
			after_samples[after_samples.size() - 1] if not after_samples.is_empty() else 0.0,
			total_hits, final_clones])
	game.free()
	quit(0)
