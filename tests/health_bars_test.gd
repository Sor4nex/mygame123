extends SceneTree

const Game := preload("res://main.tscn")
const T := preload("res://scripts/tuning.gd")
const WaveRun := preload("res://scripts/wave_run.gd")
const Bars := preload("res://scripts/enemy_health_bars.gd")
const DT := 1.0 / 60.0

var failures := 0
var game
var bars


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.hud.set_process(false)
	game.audio.muted = true
	await process_frame
	bars = game.hud.health_bars
	_test_selection()
	_test_caps()
	_test_reset()
	_test_chip()
	_test_variant_max_health()
	game.free()
	quit(1 if failures else 0)


func _reset_crowd(count: int) -> void:
	bars.reset()
	game.run_enabled = true
	game.endless = false
	game.run.wave = 1
	game.run.phase = WaveRun.FIGHT
	game.hp = T.HP
	game.suspended = false
	game.ground = Vector3.ZERO
	game.height = 0.0
	game.horde.setup(count, T.ARENA, 0.0, 1234, 4, true)
	for i in count:
		game.horde.set_variant(i, game.horde.VARIANT_GRUNT)
		game.horde.alive[i] = 1
		game.horde.health[i] = T.GRUNT_HP
		game.horde.set_pose(i, Vector3(0.0, 0.0, 26.0))


func _set_enemy(index: int, position: Vector3, health: int, alive := true, heavy := false) -> void:
	game.horde.set_pose(index, position)
	game.horde.alive[index] = 1 if alive else 0
	game.horde.set_variant(index, game.horde.VARIANT_ARMORED if heavy else game.horde.VARIANT_GRUNT)
	game.horde.health[index] = health


func _step(delta := DT) -> void:
	bars.step(delta, game)


func _selected_indices() -> Array[int]:
	var result: Array[int] = []
	for item in bars.selected:
		result.append(int(item.index))
	return result


func _test_selection() -> void:
	_reset_crowd(8)
	_set_enemy(0, Vector3(-2.0, 0.0, 0.0), 50)
	_set_enemy(1, Vector3(3.0, 0.0, -1.0), 50)
	_set_enemy(2, Vector3(-1.0, 0.0, 1.0), T.GRUNT_HP)
	_set_enemy(3, Vector3(1.0, 0.0, 0.0), 50, false)
	_set_enemy(4, Vector3(6.0, 0.0, 0.0), T.GRUNT_HP)
	_step()
	_step()
	game.horde.health[4] = 50
	_step()
	var indices := _selected_indices()
	_check(bars.selected.size() == 3, "only live injured enemies get bars")
	_check(0 in indices and 1 in indices and 4 in indices, "full and dead enemies are skipped")
	_check(not (2 in indices) and not (3 in indices), "full-health and dead indices are absent")
	_check(int(bars.selected[0].index) == 4 and bool(bars.selected[0].recent),
		"recently wounded enemy outranks a nearer older wound")
	var rects_ok := true
	for a in bars.selected.size():
		for b in range(a + 1, bars.selected.size()):
			if Rect2(bars.selected[a].padded).intersects(Rect2(bars.selected[b].padded)):
				rects_ok = false
	_check(rects_ok, "selected bars do not overlap on screen")
	_step(Bars.RECENT_TIME + 1.0)
	_check(int(bars.selected[0].index) == 0, "without recent wounds the nearest enemy has priority")
	_check(is_equal_approx(float(bars.selected[0].ratio), 0.5), "bar fill matches current health ratio")


func _test_caps() -> void:
	_reset_crowd(48)
	var index := 0
	for row in 4:
		for col in 12:
			var pos := Vector3(-11.0 + col * 2.0, 0.0, -5.0 + row * 2.0)
			if index % 6 == 0:
				_set_enemy(index, pos, 60, true, true)
			else:
				_set_enemy(index, pos, 50)
			index += 1
	_step()
	_check(bars.entry_count() == 48, "history is kept for every injured enemy")
	_check(bars.selected.size() == Bars.MAX_BARS, "at most twelve bars are selected")
	var unique := {}
	var rects_ok := true
	var view_size: Vector2 = game.hud.size
	if view_size.x < 2.0 or view_size.y < 2.0:
		view_size = game.rig.get_viewport().get_visible_rect().size
	for item in bars.selected:
		unique[int(item.index)] = true
		var rect: Rect2 = item.rect
		if rect.position.x < 0.0 or rect.position.y < 0.0 or rect.end.x > view_size.x or rect.end.y > view_size.y:
			rects_ok = false
		for other in bars.selected:
			if other.index != item.index and Rect2(item.padded).intersects(Rect2(other.padded)):
				rects_ok = false
	_check(unique.size() == bars.selected.size(), "selected bars are unique enemies")
	_check(rects_ok, "capped bars stay on screen and never overlap")
	var has_armored := false
	for item in bars.selected:
		has_armored = has_armored or bool(item.heavy)
	_check(has_armored, "armored enemies keep their heavy bar flag")


func _test_reset() -> void:
	_reset_crowd(4)
	_set_enemy(0, Vector3(-2.0, 0.0, 0.0), T.GRUNT_HP)
	_step()
	game.horde.health[0] = 40
	_step()
	_check(bars.selected.size() == 1 and bars.chip_for(0) > bars.ratio_for(0) + 0.2,
		"damage creates a trailing chip before resets")
	game.run.wave = 2
	_step()
	_check(bars.selected.size() == 1 and is_equal_approx(bars.chip_for(0), bars.ratio_for(0)),
		"wave change discards old chip history")
	game.horde.health[0] = T.GRUNT_HP
	_step()
	_check(bars.entry_count() == 0 and bars.selected.is_empty(), "full health removes the bar")
	game.horde.health[0] = 40
	_step()
	game.endless = true
	game.run_enabled = false
	_step()
	_check(bars.selected.is_empty(), "leaving campaign mode hides all bars")
	game.endless = false
	game.run_enabled = true
	_step()
	_check(bars.selected.size() == 1 and is_equal_approx(bars.chip_for(0), bars.ratio_for(0)),
		"mode change discards old chip history")
	game.horde.health[0] = T.GRUNT_HP
	_step()
	game.horde.health[0] = 40
	_step()
	game.hp = 0
	_step()
	_check(bars.selected.is_empty() and bars.entry_count() == 0, "player death clears bars and history")
	game.hp = 70
	_step()
	_check(bars.selected.size() == 1 and is_equal_approx(bars.chip_for(0), bars.ratio_for(0)),
		"respawn discards old chip history")
	game.horde.health[0] = T.GRUNT_HP
	_step()
	game.horde.health[0] = 40
	_step()
	game.reset()
	_step()
	_check(bars.selected.is_empty() and bars.entry_count() == 0, "run reset clears all bar state")


func _test_chip() -> void:
	_reset_crowd(2)
	_set_enemy(0, Vector3(-2.0, 0.0, 0.0), T.GRUNT_HP)
	_step()
	game.horde.health[0] = 60
	_step()
	_check(is_equal_approx(bars.ratio_for(0), 0.6), "health fill drops immediately")
	_check(is_equal_approx(bars.chip_for(0), 1.0), "chip starts from the previous health")
	_check(bars.selected.size() == 1 and is_equal_approx(float(bars.selected[0].chip), bars.chip_for(0)),
		"selected bar carries the chip value")
	_step(Bars.CHIP_HOLD)
	_check(bars.chip_for(0) > 0.8, "chip holds briefly before draining")
	_step(Bars.CHIP_DRAIN * 0.25)
	_check(absf(bars.chip_for(0) - 0.75) < 0.05, "chip drains smoothly toward current health")
	_step(Bars.CHIP_DRAIN)
	_check(is_equal_approx(bars.chip_for(0), 0.6), "chip settles on current health")
	game.horde.health[0] = 30
	_step()
	_check(is_equal_approx(bars.ratio_for(0), 0.3) and is_equal_approx(bars.chip_for(0), 0.6),
		"a second hit trails from the prior health value")
	_step(Bars.CHIP_HOLD)
	_step(Bars.CHIP_DRAIN)
	_check(is_equal_approx(bars.chip_for(0), 0.3), "chip catches up after the second hit")
	game.horde.health[0] = T.GRUNT_HP
	_step()
	_check(not bars.has_entry(0) and bars.selected.is_empty(), "healing to full clears the bar")
	game.horde.health[0] = 40
	_step()
	game.horde.alive[0] = 0
	game.horde.health[0] = 0
	_step()
	_check(not bars.has_entry(0) and bars.selected.is_empty(), "enemy death clears its bar")


func _test_variant_max_health() -> void:
	_reset_crowd(2)
	game.horde.set_variant(0, game.horde.VARIANT_ELITE)
	game.horde.set_variant(1, game.horde.VARIANT_RUNNER)
	game.horde.set_pose(0, Vector3(-2.0, 0.0, 0.0))
	game.horde.set_pose(1, Vector3(2.0, 0.0, 0.0))
	game.horde.health[0] = 300
	game.horde.health[1] = 30
	_step()
	_check(game.horde.max_health_at(0) == 600 and game.horde.max_health_at(1) == 60,
		"variant max health reports elite and runner pools")
	_check(is_equal_approx(bars.ratio_for(0), 0.5), "elite at half health shows half bar")
	_check(is_equal_approx(bars.ratio_for(1), 0.5), "runner at half health shows half bar")


func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		failures += 1
