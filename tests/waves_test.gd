extends SceneTree

const Run := preload("res://scripts/wave_run.gd")
const Progress := preload("res://scripts/run_progress.gd")
const T := preload("res://scripts/tuning.gd")
var failures := 0

func _initialize() -> void:
	exercise.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label)

func exercise() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.audio.muted = true
	check(game.run_enabled and game.horde.living == Run.ENEMIES[0], "campaign begins with wave one")
	check(game.horde.heavy.count(1) == 0, "first wave armor mix")
	game.started = true
	var horde = game.horde
	for i in horde.positions.size():
		if i not in [0,5]:
			horde.set_pose(i, Vector3.BACK * 20)
	horde.set_pose(0,Vector3.FORWARD * 2)
	# The blade reaches about 2.5 m forward; the armored slot must stand inside it.
	horde.set_pose(5,Vector3.FORWARD * 2.3)
	horde.heavy[5] = 1
	horde.health[5] = T.HEAVY_HP
	game.combat.strike(Vector3.ZERO,Vector3.FORWARD,false)
	for i in 22:
		game.combat.step(1.0/60)
	check(game.progress.xp == 1 and game.progress.kills == 1 and horde.health[5] == T.HEAVY_HP - T.SWORD_DAMAGE, "sword rewards a kill but not a wound")
	check(game.combat.circle(Vector3.ZERO,false), "vortex starts after the sword")
	# The whirlwind is a full blade turn over SPIN_TIME (0.43 s).
	for i in ceili(T.SPIN_TIME * 60):
		game.combat.step(1.0/60)
	check(game.progress.xp == 3, "armored kill awards two experience")
	for i in 45:
		game.progress.reward(false)
	check(game.progress.pending == 2, "earned two sequential picks")
	for i in horde.positions.size():
		horde.kill(i,Vector3.FORWARD)
	game.advance_run(0.1)
	check(game.run.phase == Run.FIGHT and horde.living == 0, "clearing all visible enemies does not end a timed wave")
	horde.step(4.1, Vector3.ZERO, false)
	check(horde.living == Run.ENEMIES[0], "killed enemies continuously respawn during wave")
	check(not game.advance_run(29.8) and game.run.phase == Run.FIGHT, "wave runs to its full duration")
	var kills: int = game.progress.kills
	game.advance_run(0.11)
	check(game.run.phase == Run.BREAK and game.run.remaining == 30.0 and game.progress.choices.size() == 3, "30-second break and three offers")
	horde.rest(8.0)
	check(horde.living == 0 and not horde.visible and game.progress.kills == kills, "timer clears the arena without experience or respawns")
	var offer: int = game.progress.offer_id
	game.choose_perk(game.progress.choices.find(Progress.REACH), offer)
	var unchanged: int = game.progress.pending
	game.choose_perk(0,offer)
	check(game.progress.pending == unchanged and game.progress.choices.size() == 3, "stale choice rejected and next three offered")
	game.choose_perk(game.progress.choices.find(Progress.FINISHER),game.progress.offer_id)
	check(game.combat.reach_scale == 1.1 and game.combat.finisher_rank == 1, "perks update active combat")
	check(not game.advance_run(0.01) and game.run.countdown and game.run.remaining == 5.0, "last selection starts a fresh five-second countdown")
	check(not game.advance_run(4.99), "countdown waits the full five seconds")
	game.hp = 46
	check(game.advance_run(0.02) and game.run.wave == 2 and game.hp == 81 and game.horde.living == Run.ENEMIES[1], "wave two refills the horde and heals the player")
	check(game.combat.finisher_rank == 1, "perks survive wave transition")
	check(game.run.remaining == 40.0 and horde.visible and horde.heavy.count(1) > 0, "next wave lasts longer and spawns armored enemies")
	var charged_state := [0]
	game.combat.finisher_wave.connect(func(_at: Vector3,_dir: Vector3,_inner: float,_outer: float): charged_state[0] += 1)
	for i in 3:
		game.combat.strike(Vector3.ZERO,Vector3.FORWARD,false)
		for j in 24:
			game.combat.step(1.0/60)
	check(charged_state[0] == 1, "only the third swing launches the extra wave")
	for wave in range(2, 6):
		check(is_equal_approx(game.run.remaining, Run.DURATIONS[wave-1]), "wave %d gets its configured duration" % wave)
		game.advance_run(game.run.remaining)
		if wave < 5:
			check(game.advance_run(game.run.remaining) and game.run.wave == wave + 1 and horde.living == Run.ENEMIES[wave], "advancing after wave %d" % wave)
	check(game.run.phase == Run.VICTORY and game.run.wave == 5 and not game.advance_run(50), "victory ends the run at five waves")
	game.reset()
	check(game.progress.kills == 0 and game.progress.ranks == PackedInt32Array([0,0,0,0]), "new run resets experience and perks")
	game.started = true
	game.hp = 0
	game.advance_run(0)
	check(game.run.phase == Run.DEFEAT, "all players dead ends the run")
	game.reset()
	for i in horde.positions.size():
		horde.set_pose(i,Vector3.BACK*20)
	# 3.35 m is past the base cone (2.86 + 0.33 body) and inside the +10% reach.
	horde.set_pose(0,Vector3.FORWARD*3.35)
	horde.set_pose(5,Vector3.FORWARD*2.3)
	horde.health[5] = T.HEAVY_HP
	game.progress.ranks[Progress.REACH] = 1
	game.progress.ranks[Progress.DAMAGE] = 1
	game.progress.ranks[Progress.JUMP] = 1
	game._apply_perks()
	game.combat.strike(Vector3.ZERO,Vector3.FORWARD,false)
	for i in 22:
		game.combat.step(1.0/60)
	check(horde.alive[0] == 0, "radius perk hits beyond the original ellipse")
	check(horde.health[5] == T.HEAVY_HP - roundi(T.SWORD_DAMAGE * 1.12), "damage perk increases actual damage")
	game.jump()
	var apex := 0.0
	for i in 45:
		game._step_actor(1.0/60,Vector3.ZERO)
		apex = maxf(apex,game.height)
	check(apex > 2.37, "jump perk raises actual apex")
	quit(1 if failures else 0)
