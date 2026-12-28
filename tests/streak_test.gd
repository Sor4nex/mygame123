extends SceneTree

const Game := preload("res://main.tscn")
const DT := 1.0 / 60.0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := Game.instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.hud.set_process(false)
	game.audio.muted = true
	seed(941)
	var streak = game.hud.streak
	game.horde.setup(3, 24.0, 0.0, 12)
	# Three grunts inside the baked combo-0 blade sweep.
	for i in 3:
		game.horde.set_pose(i, Vector3.FORWARD * (1.0 + i * 0.35))
	game.attack(false)
	for i in 11:
		game.simulate(DT, Vector3.ZERO)
		streak.step(DT, game)
	_check(streak.visible and streak.count == 3 and streak.tier == 0, "One multi-kill starts a personal streak")
	_check(game.fx._blood.count == 84, "Three kills release 84 droplets")
	var back := false
	var far := false
	for i in game.fx._blood.count:
		var v: Vector3 = game.fx._blood.slots[i].velocity
		back = back or v.z > 0.0
		far = far or v.length() > 7.0
	_check(back and far, "The spray reaches around the target and beyond the original fan")
	var before: float = streak.remaining
	game.suspended = true
	streak.step(5.0, game)
	_check(streak.remaining == before and not streak.visible, "Offline pause freezes streak time")
	game.suspended = false
	streak.step(2.0, game)
	_check(streak.visible and streak.remaining < 0.5, "Timer resumes with the previous streak")
	for tier in range(1, 4):
		game.combat.total = streak.THRESHOLDS[tier]
		streak.step(DT, game)
		_check(streak.tier == tier and streak.remaining == streak.WINDOW, "Tier %d refreshes the timer" % tier)
	streak.step(2.35, game)
	_check(streak.fade > 0 and streak.fade < 1, "The vignette fades before expiry")
	streak.step(0.2, game)
	_check(not streak.visible and streak.count == 0, "Streak expires without a new kill")
	game.combat.total += 2
	streak.step(DT, game)
	_check(not streak.visible and streak.count == 2, "Two kills are below the threshold")
	game.combat.total += 1
	streak.step(DT, game)
	_check(streak.tier == 0, "Separated attacks extend the same streak")
	game.hp = 0
	streak.step(DT, game)
	_check(not streak.visible and streak.count == 0, "Spectating clears the local streak")
	game.hp = 70
	game.combat.total += 7
	streak.step(DT, game)
	game.run.phase = game.WaveRun.BREAK
	streak.step(DT, game)
	_check(not streak.visible and streak.count == 0, "No vignette on the perk screen")
	game.reset()
	streak.step(DT, game)
	_check(streak.count == 0 and not streak.visible, "Round reset discards previous totals")
	game.fx.burst(Vector3.ZERO, Vector3.FORWARD, false, game.hero, false, false)
	for i in 60:
		game.fx.step(DT)
	_check(game.fx._stains.count > 0, "Falling blood leaves temporary marks")
	for i in 185:
		game.fx.step(DT)
	_check(game.fx._blood.count == 0 and game.fx._stains.mesh.visible_instance_count == 0, "Blood disappears automatically")
	game.free()
	quit(1 if failures else 0)

func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		failures += 1
