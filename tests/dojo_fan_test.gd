extends SceneTree

const Game := preload("res://main.tscn")
const Horde := preload("res://scripts/horde.gd")
const STEP: float = 1.0 / 60.0
const FAR: Vector3 = Vector3(0.0, 0.0, 22.0)
const FWD: Vector3 = Vector3.FORWARD

var _game: Variant
var _failures: int = 0
var _wounds: int = 0
var _wound_at: Array[Vector3] = []
var _wound_dir: Array[Vector3] = []


func _initialize() -> void:
	_run.call_deferred()


func _on_wounded(at: Vector3, direction: Vector3, _attack: int) -> void:
	_wounds += 1
	_wound_at.append(at)
	_wound_dir.append(direction)


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		_failures += 1


func _run() -> void:
	_game = Game.instantiate()
	root.add_child(_game)
	_game.set_physics_process(false)
	if _game.audio != null:
		_game.audio.muted = true
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_check("--dojo" in args and _game.lab != null and _game.builds == null
		and _game.showcase != null,
		"real --dojo mode is active")
	if _game.lab != null:
		_test_overlap_center_once()
		_test_offaxis_side_only()
		_test_near_sword_direct_excluded()
	_game.free()
	quit(0 if _failures == 0 else 1)


func _step(count: int) -> void:
	for i in count:
		_game.simulate(STEP, Vector3.ZERO)


func _health(slot: int) -> int:
	var horde: Variant = _game.horde
	var health: PackedInt32Array = horde.health
	return int(health[slot])


func _wave_count() -> int:
	var battle_obj: Variant = _game.lab.battle
	var raw: Variant = battle_obj.get("_waves")
	if raw is Array:
		var waves: Array = raw
		return waves.size()
	return -1


func _wave_effects() -> int:
	var battle_obj: Variant = _game.lab.battle
	var raw: Variant = battle_obj.effects
	var count: int = 0
	if raw is Array:
		var effects: Array = raw
		for value in effects:
			if value is Dictionary:
				var ev: Dictionary = value
				if String(ev.get("kind", "")) == "wave":
					count += 1
	return count


func _trial(target_pos: Vector3) -> Dictionary:
	var lab: Variant = _game.lab
	lab.spec = 0
	lab.clear_skills()
	lab.level = 10
	lab.invincible = true
	lab.menu = ""
	_game.showcase.stage = 0
	_game.reset()
	var horde: Variant = _game.horde
	var positions: PackedVector3Array = horde.positions
	for i in positions.size():
		horde.set_pose(i, FAR)
	var variants: PackedByteArray = horde.variant
	var slot: int = -1
	for i in variants.size():
		if int(variants[i]) != Horde.VARIANT_ELITE:
			slot = i
			break
	if slot < 0:
		slot = 0
	horde.set_variant(slot, Horde.VARIANT_GRUNT)
	var health: PackedInt32Array = horde.health
	health[slot] = 100000
	horde.health = health
	_wounds = 0
	_wound_at.clear()
	_wound_dir.clear()
	var combat: Variant = _game.combat
	combat.wounded.connect(_on_wounded)
	_game.aim = FWD
	_game.attack(false)
	_step(24)
	_game.attack(false)
	_step(24)
	var primed: bool = int(combat.combo) == 1
	var before: int = _health(slot)
	horde.set_pose(slot, target_pos)
	_game.attack(false)
	for frame in 60:
		horde.set_pose(slot, target_pos)
		_step(1)
	var after: int = _health(slot)
	var dir: Vector3 = Vector3.ZERO
	if not _wound_dir.is_empty():
		dir = _wound_dir[0]
	var result: Dictionary = {
		"primed": primed,
		"damage": before - after,
		"wounds": _wounds,
		"dir": dir,
		"waves": _wave_count(),
		"wave_fx": _wave_effects(),
		"health": after,
	}
	return result


func _test_overlap_center_once() -> void:
	var result: Dictionary = _trial(Vector3(0.0, 0.0, -5.0))
	_check(bool(result["primed"]), "level 10 primes the third blade swing")
	_check(int(result["damage"]) == 28,
		"overlapping fans deal strongest once for 28 (got %d)" % int(result["damage"]))
	_check(int(result["wounds"]) == 1,
		"overlapping fans emit exactly one wounded event (got %d)" % int(result["wounds"]))
	var dir: Vector3 = result["dir"] as Vector3
	_check(dir.dot(FWD) > 0.99, "overlap hit uses the central fan direction")
	_check(int(result["waves"]) == 0 and int(result["wave_fx"]) == 0,
		"wave fans and effects expire after the wave")
	_check(int(result["health"]) == 100000 - 28,
		"target health stays at one-hit value after expiry")


func _test_offaxis_side_only() -> void:
	var result: Dictionary = _trial(Vector3(4.4, 0.0, -2.8))
	_check(int(result["damage"]) == 11,
		"off-axis side-only target takes 40%% fan damage (got %d)" % int(result["damage"]))
	_check(int(result["wounds"]) == 1,
		"off-axis side-only target gets one wounded event (got %d)" % int(result["wounds"]))
	var dir: Vector3 = result["dir"] as Vector3
	_check(absf(dir.x) > 0.4 and dir.dot(FWD) < 0.95,
		"off-axis hit uses the side fan direction")
	_check(int(result["waves"]) == 0 and int(result["wave_fx"]) == 0,
		"off-axis wave fans and effects expire")


func _test_near_sword_direct_excluded() -> void:
	var result: Dictionary = _trial(Vector3(0.0, 0.0, -1.0))
	_check(int(result["damage"]) == 45,
		"near sword target takes only direct third-swing damage (got %d)" % int(result["damage"]))
	_check(int(result["wounds"]) == 1,
		"near sword target gets one wounded event (got %d)" % int(result["wounds"]))
	_check(int(result["waves"]) == 0 and int(result["wave_fx"]) == 0,
		"near sword wave fans and effects expire")
	_check(int(result["health"]) == 100000 - 45,
		"near sword target health is unchanged after wave expiry")
