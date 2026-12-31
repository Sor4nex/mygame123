extends Node3D

const Land := preload("res://scripts/terrain.gd")

const T := preload("res://scripts/tuning.gd")
const Rules := preload("res://scripts/dojo_rules.gd")
const Combat := preload("res://scripts/combat.gd")
const AttackProfile := preload("res://scripts/attack_profile.gd")
const Showcase := preload("res://scripts/showcase.gd")
const WaveRun := preload("res://scripts/wave_run.gd")
const Progress := preload("res://scripts/run_progress.gd")
const DASH_MAX_STEP := 0.20
const RUSH_GUARD_TIME := 0.5
var run_enabled := true
var showcase = null
var builds = null
var lab = null
var dojo_ui = null
var endless := false
var run := WaveRun.new()
var progress := Progress.new()
const Fx := preload("res://scripts/fx.gd")
var net
var online_menu
var is_guest_actor := false
var arena := preload("res://scripts/arena.gd").new()
var hero := preload("res://scripts/hero_view.gd").new()
var rig := preload("res://scripts/rig.gd").new()
var horde := preload("res://scripts/horde.gd").new()
var hud := preload("res://scripts/hud.gd").new()
var audio := preload("res://scripts/sound.gd").new()
var fx: Fx
var combat: Combat
var ground := Vector3.ZERO
var _move_velocity := Vector3.ZERO
var _dash_carry := Vector3.ZERO
var aim := Vector3.FORWARD
var hp := T.HP
var count_index := 0
var empowered := T.START_EMPOWERED
var started := false
var suspended := false
var height := 0.0
var vertical := 0.0
var diving := false
var jumping := false
var jump_cd := 0.0
var dash := 0.0
var dash_age := 0.0
var dash_cd := 0.0
var dash_dir := Vector3.ZERO
var pain := 0.0
var pop := 0.0
var crack_cd := 0.0
var blast_cd := 0.0
var impact := 0.0
var spin := 0.0
var hit_pause := 0.0
var _test := false
var preview := false
var _next_soul_sound := 0
var _last_shaken := -1
var _queued_aim := Vector3.ZERO
var _queued_power := false
var held_attack: bool = false
var rush_guard: float = 0.0

func _ready() -> void:
	if is_guest_actor:
		add_child(hero)
		hero.setup()
		return
	for part in [arena, hero, rig, horde, audio]:
		add_child(part)
	arena.setup(T.ARENA)
	hero.setup()
	rig.setup()
	audio.setup()
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.setup(self)
	var args := OS.get_cmdline_user_args()
	var dedicated := "--dedicated" in args
	preview = "--preview" in args
	_test = "--bench" in args or preview or "--smoke" in args
	endless = endless or "--endless" in args
	run_enabled = run_enabled and not _test and not ("--sandbox" in args) and not endless
	if "--dojo" in args and not dedicated and not ("--sandbox" in args) and not endless and not _test:
		showcase = Showcase.new()
		builds = null
		lab = preload("res://scripts/dojo.gd").new()
		lab.roll_specs()
		run_enabled = true
		dojo_ui = preload("res://scripts/dojo_ui.gd").new()
		layer.add_child(dojo_ui)
		dojo_ui.setup(self)
	elif "--showcase" in args and not dedicated and not ("--sandbox" in args) and not endless and not _test:
		showcase = Showcase.new()
		builds = preload("res://scripts/showcase_builds.gd").new()
		run_enabled = true
	if "--500" in args:
		count_index = 1
	audio.muted = _test or dedicated
	net = preload("res://scripts/coop.gd").new()
	net.name = "Coop"
	net.game = self
	add_child(net)
	reset()
	if dedicated:
		_start_dedicated(args)
		return
	if not _test:
		online_menu = preload("res://scripts/online_menu.gd").new()
		layer.add_child(online_menu)
		online_menu.setup(net)
	if _test:
		var runner := preload("res://tests/playtest.gd").new()
		add_child(runner)
		runner.start(self, args)

func _start_dedicated(args: PackedStringArray) -> void:
	Engine.max_fps = 60
	var port := 7777
	for arg in args:
		if arg.begins_with("--port="):
			var value := arg.trim_prefix("--port=")
			if not value.is_valid_int() or value.to_int() < 1 or value.to_int() > 65535:
				push_error("Use --port=7777 or another UDP port between 1 and 65535.")
				get_tree().quit(2)
				return
			port = value.to_int()
	var result: Error = net.host(port, true)
	if result != OK:
		push_error("Cannot listen on UDP %d: %s" % [port, error_string(result)])
		get_tree().quit(1)
		return
	print("RIFT: dedicated server listening on UDP %d, 2 player slots (%s)" % [port, "endless" if endless else ("five waves" if run_enabled else "sandbox")])

func reset() -> void:
	run = WaveRun.new()
	progress = Progress.new()
	_reset_actor()
	if showcase != null:
		empowered = false
		showcase.configure(self)
		combat.elite_resistance = int(showcase.stage) == 2
		if lab != null:
			lab.configure(self)
		if builds != null:
			builds.configure(self, showcase.stage)
		_show_hero(0, false)
	elif run_enabled:
		empowered = false
		run.spawn(horde)
	elif endless:
		empowered = false
		# run.remaining doubles as the survival clock in endless mode.
		run.remaining = 0.0
		horde.respawn_time = T.ENDLESS_RESPAWN_TIME
		horde.respawn_jitter = T.ENDLESS_RESPAWN_JITTER
		horde.respawn_inner = T.ENDLESS_RESPAWN_MIN
		horde.respawn_outer = T.ENDLESS_RESPAWN_MAX
		horde.setup(T.ENDLESS_CAP, T.ARENA, T.ENDLESS_ENEMY_SPEED, 34291, T.ENDLESS_ARMOR_INTERVAL, true)
	else:
		horde.setup(T.COUNTS[count_index], T.ARENA, T.ENEMY_SPEED, 34291)

func _apply_perks() -> void:
	var reach := progress.reach_scale()
	if endless:
		reach *= T.ENDLESS_REACH
	combat.reach_scale = reach
	combat.damage_scale = progress.damage_scale()
	combat.finisher_rank = T.ENDLESS_FINISHER_RANK if endless else progress.ranks[Progress.FINISHER]
	combat.wave_explodes = endless

func choose_perk(index: int, offer: int) -> void:
	if showcase != null:
		return
	if run_enabled and run.phase == WaveRun.BREAK and progress.choose(index, offer):
		_apply_perks()

func _choose_local(index: int) -> void:
	if not run_enabled or run.phase != WaveRun.BREAK or index >= progress.choices.size():
		return
	if net.mode == "client":
		net.local_actions(7 + index, Vector3(progress.offer_id, 0, 0), Vector3.ZERO)
	else:
		choose_perk(index, progress.offer_id)

func advance_run(dt: float, other = null) -> bool:
	if showcase != null:
		return false
	if endless:
		var alive: int = int(hp > 0) + int(other != null and other.hp > 0)
		if started and alive > 0:
			run.remaining += dt
		return false
	if not run_enabled or not started:
		return false
	var before := run.phase
	var alive := int(hp > 0) + int(other != null and other.hp > 0)
	var all_ready: bool = progress.pending == 0 and (other == null or other.progress.pending == 0)
	if run.step(dt, alive, all_ready):
		# Keep earned ranks while resetting movement, cooldowns and pending combat.
		var old_hp := hp
		_reset_actor()
		hp = min(T.HP, old_hp + 35) if old_hp > 0 else 70
		started = true
		if other != null:
			var partner_hp: int = other.hp
			other.fx = fx
			other._reset_actor()
			other.hp = mini(T.HP, partner_hp + 35) if partner_hp > 0 else 70
			other.started = true
			ground = Vector3.LEFT * 2.0
			other.ground = Vector3.RIGHT * 2.0
		run.spawn(horde)
		return true
	if before == WaveRun.FIGHT and (run.phase == WaveRun.BREAK or run.phase == WaveRun.VICTORY):
		horde.clear_arena()
		if run.phase == WaveRun.BREAK:
			progress.offer()
			if other != null:
				other.progress.offer()
			if all_ready:
				run.step(0.0, alive, true)
	return false

func in_fight() -> bool:
	return not run_enabled or run.phase == WaveRun.FIGHT

# Showcase stages gate moves; legacy, endless, sandbox and five-wave modes keep every move available.
func can_dash() -> bool:
	return lab != null or showcase == null or showcase.stage >= 1

func can_spin() -> bool:
	return lab != null or showcase == null or showcase.stage >= 1

func can_slam() -> bool:
	if lab != null:
		var battle: Variant = lab.battle
		return battle != null and bool(battle.can_slam(lab))
	return showcase == null or showcase.stage >= 2

func _dash_time() -> float:
	return Rules.DASH_TIME if lab != null else T.DASH_TIME

func _dash_speed_scale() -> float:
	return T.DASH_TIME / maxf(0.001, _dash_time())

func _dash_cooldown() -> float:
	if lab != null:
		return Rules.dash_cd(int(lab.spec))
	return T.DASH_CD

func _reset_actor() -> void:
	rig.orbit(false)
	rig.shake = 0.0
	ground = Vector3.ZERO
	_move_velocity = Vector3.ZERO
	_dash_carry = Vector3.ZERO
	aim = rig.move_direction(Vector2.UP)
	height = 0
	vertical = 0
	jumping = false
	diving = false
	dash = 0
	dash_age = 0
	dash_cd = 0
	jump_cd = 0
	pain = 0
	pop = 0
	impact = 0
	spin = 0
	hit_pause = 0
	crack_cd = 0
	blast_cd = 0
	_last_shaken = -1
	_queued_aim = Vector3.ZERO
	_queued_power = false
	held_attack = false
	rush_guard = 0.0
	hp = T.HP
	hero.show()
	suspended = false
	started = false
	if not is_guest_actor:
		if fx:
			fx.queue_free()
		fx = Fx.new()
		add_child(fx)
		fx.setup()
		fx.absorbed.connect(_absorbed)
	combat = Combat.new()
	combat.crowd = horde
	combat.profile = AttackProfile.make_starter() if showcase != null else AttackProfile.make_legacy()
	combat.swung.connect(_swung)
	combat.killed.connect(_killed)
	combat.defeated.connect(_reward)
	combat.finisher_wave.connect(_finisher_wave)
	_apply_perks()
	combat.wounded.connect(_wounded)
	combat.exploded.connect(_exploded)
	combat.launched.connect(_wave)
	combat.radial.connect(_radial)
	if showcase != null:
		combat.blade_cut.connect(_blade_cut)
	if not is_guest_actor:
		rig.follow(ground, 0)
	_show_hero(0, false)

func _reward(heavy: bool) -> void:
	if run_enabled and showcase == null:
		progress.reward(heavy)

func _finisher_wave(at: Vector3, dir: Vector3, inner: float, outer: float) -> void:
	fx.wave(at, dir, outer, T.WAVE_TIME, inner)
	if combat.wave_explodes:
		if not is_guest_actor:
			rig.shake = maxf(rig.shake, T.SHAKE * 1.5)
		audio.play("vortex", 0.72)
	_net_effect(8, Vector3(at.x, inner, at.z), dir, outer)

func _swung(power: bool) -> void:
	var pitch: float = 0.82 if power else [1.0, 1.13, 0.86][combat.combo]
	audio.play("wind", pitch)
	if fx:
		var at := Land.surface(ground) + Vector3.UP * height
		if showcase != null:
			fx.slash(at, combat.facing, combat.blade_radius(), power or combat.combo == 2, true)
		else:
			fx.slash(at, combat.facing, combat.blade_radius(), power or combat.combo == 2)
	_net_effect(10, ground, aim, pitch)

func _blade_cut(attack: int, first_slot: int) -> void:
	if showcase == null:
		return
	if builds != null:
		builds.on_cut(self, attack, first_slot)
	if fx != null and combat.combo == 2 and first_slot >= 0 and first_slot < horde.positions.size():
		fx.glint(Land.surface(horde.positions[first_slot]) + Vector3.UP * 1.1)

func _absorbed(target: Node3D) -> void:
	target.absorb()
	var now := Time.get_ticks_msec()
	if target == hero and now >= _next_soul_sound:
		audio.play("soul")
		_next_soul_sound = now + 205

func _reverse_cut() -> bool:
	return not combat.spinning and (combat.combo == 1 if combat.style == 0 else combat.combo != 1)

func _contact(id: int, lethal: bool) -> void:
	if id <= _last_shaken:
		return
	_last_shaken = id
	if combat.swing < 0:
		return
	var tangent := combat.facing.cross(Vector3.UP) * (-1.0 if _reverse_cut() else 1.0)
	var strength := 0.095 if lethal else 0.072
	if combat.combo == 2 or combat.charged:
		strength *= 1.35
	if not is_guest_actor and not net.dedicated:
		rig.kick(tangent, strength)
		if lethal:
			rig.shake = maxf(rig.shake, 0.035)
	if net.mode == "offline":
		hit_pause = (0.036 if lethal else 0.020) * (1.25 if combat.combo == 2 or combat.charged else 1.0)
	_net_effect(9, ground, tangent, strength)

func _wave(at: Vector3, dir: Vector3) -> void:
	fx.wave(at, dir, T.WAVE_RADIUS, T.WAVE_TIME)
	_net_effect(1, at, dir)

func _wounded(at: Vector3, dir: Vector3, id: int) -> void:
	var reverse := _reverse_cut()
	_contact(id, false)
	if not net.dedicated:
		fx.wound(at, dir, reverse)
	_net_effect(2, at, dir, float(reverse))
	if crack_cd <= 0.0:
		if showcase != null:
			audio.play("armor" if combat.last_wound_heavy else "flesh", 1.0 if combat.last_wound_heavy else 1.18)
		else:
			audio.play("armor")
		crack_cd = 0.06

func _killed(at: Vector3, dir: Vector3, power: bool, id: int, heavy: bool) -> void:
	var reverse := _reverse_cut()
	_contact(id, true)
	if not net.dedicated:
		fx.burst(at, dir, power, hero, heavy, reverse)
	_net_effect(3, at, dir, float(int(power) | (int(heavy) << 1) | (int(reverse) << 2)))
	pop = 0.55
	if crack_cd <= 0:
		crack_cd = 0.094
		audio.play("crack", 0.9 if combat.combo == 2 or combat.charged else 1.0)

func _exploded(at: Vector3, radius: float, generation: int) -> void:
	fx.explosion(at, radius, generation)
	_net_effect(4, at, Vector3.ZERO, float(generation))
	if blast_cd <= 0:
		audio.play("blast", 1.1 if generation == 1 else 0.86)
		blast_cd = 0.115

func _radial(at: Vector3, radius: float, slam: bool) -> void:
	fx.ring(at, radius, slam)
	_net_effect(5, at, Vector3.ZERO, radius if slam else -radius)
	if not is_guest_actor:
		rig.shake = T.SHAKE
	impact = 0.14 if slam else 0.0
	spin = 0.0 if slam else T.SPIN_TIME
	audio.play("land" if slam else "vortex", 0.86 if slam else 1.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		held_attack = false
		if is_node_ready() and not _test:
			rig.orbit(false)
			suspended = started and hp > 0 and net.mode == "offline"

func _net_effect(kind: int, at: Vector3, dir := Vector3.ZERO, value := 0.0) -> void:
	if net and (net.has_guest() or (net.dedicated and net.first_id != 0)):
		net.queue_effect(-kind if is_guest_actor else kind, at, dir, value)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var release: InputEventMouseButton = event as InputEventMouseButton
		if release.button_index == MOUSE_BUTTON_LEFT and not release.pressed:
			held_attack = false
	if lab != null and dojo_ui != null:
		var handled: bool = bool(dojo_ui.handle(event))
		if handled:
			if lab != null and String(lab.menu) != "":
				held_attack = false
			return
	if lab != null and String(lab.menu) != "":
		held_attack = false
		_queued_aim = Vector3.ZERO
		_queued_power = false
		return
	if _test or is_guest_actor or not online_menu:
		return
	if event is InputEventKey and event.pressed and not event.echo and (
			(event.physical_keycode == KEY_F3 and showcase == null)
			or (online_menu.opened and event.physical_keycode == KEY_ESCAPE)):
		online_menu.toggle()
		if online_menu.opened:
			held_attack = false
		return
	if online_menu and online_menu.opened:
		held_attack = false
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_R:
				if net.mode == "hosting":
					net.restart()
				elif net.mode == "offline":
					reset()
				elif net.mode == "client" and (hp <= 0 or run.phase >= WaveRun.VICTORY):
					net.local_actions(6, aim, Vector3.ZERO)
			KEY_1, KEY_2, KEY_3:
				if showcase != null:
					showcase.stage = event.physical_keycode - KEY_1
					reset()
				else:
					_choose_local(event.physical_keycode - KEY_1)
			KEY_Q:
				if showcase != null and builds != null and int(showcase.stage) >= 1:
					builds.path = (int(builds.path) + 1) % 4
					reset()
			KEY_F1:
				if run_enabled or endless:
					return
				if net.mode == "client":
					net.local_actions(5, aim, Vector3.ZERO)
				elif net.mode != "connecting":
					empowered = not empowered
			KEY_F2:
				if run_enabled or endless:
					return
				if net.mode == "hosting" or net.mode == "offline":
					count_index = (count_index + 1) % T.COUNTS.size()
					if net.mode == "hosting":
						net.restart()
					else:
						reset()
			KEY_F4:
				if showcase != null or net.mode == "client" or net.mode == "connecting":
					return
				endless = not endless
				run_enabled = not endless
				if net.mode == "hosting":
					net.restart()
				else:
					reset()
			KEY_F11:
				var win := get_window()
				win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			KEY_V:
				if not suspended and hp > 0 and in_fight():
					_dispatch_action(10)
			KEY_M:
				audio.muted = not audio.muted
			KEY_ESCAPE:
				held_attack = false
				rig.orbit(false)
				if net.mode != "offline":
					online_menu.toggle()
				elif hp > 0:
					suspended = not suspended
			KEY_SPACE:
				_dispatch_action(3)
			KEY_SHIFT:
				_dispatch_action(4)
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT and run_enabled and run.phase == WaveRun.BREAK:
			var index: int = hud.perk_at(event.position)
			if index >= 0:
				_choose_local(index)
			return
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			rig.orbit(event.pressed and not suspended and hp > 0)
		elif event.pressed and hp > 0 and not suspended:
			match event.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					rig.distance = maxf(7.5, rig.distance - 1.3)
				MOUSE_BUTTON_WHEEL_DOWN:
					rig.distance = minf(31, rig.distance + 1.3)
				MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
					# Aim at the clicked point even during a swing so buffered clicks keep their direction.
					aim = rig.direction(ground, event.position, aim)
					if lab != null and event.button_index == MOUSE_BUTTON_LEFT and int(lab.spec) == 3 and not rig.rotating:
						var point: Vector3 = Land.cursor(rig.global_position, rig.project_ray_normal(event.position))
						point.y = 0.0
						lab.aim_point = point
					if lab != null and event.button_index == MOUSE_BUTTON_LEFT:
						held_attack = true
					_dispatch_action(2 if event.button_index == MOUSE_BUTTON_RIGHT else 1)
	if event is InputEventMouseMotion and rig.rotating:
		rig.drag(event.relative)

func _dispatch_action(action: int) -> void:
	if net.mode == "connecting":
		return
	if net.mode == "client":
		net.local_actions(action, aim, _movement())
		return
	match action:
		1, 2: attack(action == 2)
		3: jump()
		4: evade(_movement())
		10: combat.switch_style()

func _movement() -> Vector3:
	var x := int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A))
	var z := int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
	return rig.move_direction(Vector2(x, z))

func attack(radial: bool) -> void:
	if suspended or hp <= 0 or not in_fight():
		return
	if jumping:
		if not can_slam():
			return
	elif radial:
		if not can_spin():
			return
	started = true
	if jumping:
		if not diving and combat.swing < 0:
			diving = true
			vertical = -T.SLAM_SPEED
			audio.play("wind", 1.4)
	elif radial:
		combat.circle(ground, false, aim)
	else:
		# A single early click near the end of recovery still produces one swing.
		if combat.cooldown > 0 and combat.cooldown <= T.INPUT_BUFFER:
			_queued_aim = aim
			_queued_power = empowered
		else:
			combat.strike(ground, aim, empowered)

func jump() -> void:
	if suspended or hp <= 0 or not in_fight() or jumping or jump_cd > 0 or spin > 0:
		return
	# Jumping during the last INPUT_BUFFER of a swing cancels it along with a buffered click.
	if combat.swing >= 0 and combat.cooldown > T.INPUT_BUFFER:
		return
	started = true
	_queued_aim = Vector3.ZERO
	jumping = true
	jump_cd = T.JUMP_CD
	vertical = T.JUMP_SPEED * progress.jump_scale()
	fx.jump(Land.surface(ground))
	_net_effect(6, Land.surface(ground))
	audio.play("wind", 1.65)

func _dash_speed_at(elapsed: float) -> float:
	var total: float = _dash_time()
	var p: float = clampf(elapsed / total, 0.0, 1.0)
	return lerpf(T.DASH_SPEED, T.DASH_END_SPEED, p) * _dash_speed_scale()

func _dash_travel(t: float) -> float:
	var total: float = _dash_time()
	var p: float = clampf(t / total, 0.0, 1.0)
	return T.DASH_TIME * p * (T.DASH_SPEED + (T.DASH_END_SPEED - T.DASH_SPEED) * 0.5 * p)

func evade(move: Vector3) -> void:
	if suspended or hp <= 0 or not in_fight() or dash_cd > 0 or dash > 0 or diving:
		return
	if not can_dash():
		return
	started = true
	var dash_total: float = _dash_time()
	dash = dash_total
	dash_age = 0.0
	dash_cd = _dash_cooldown()
	dash_dir = aim if move.is_zero_approx() else move
	_move_velocity = Vector3.ZERO
	_dash_carry = Vector3.ZERO
	if builds != null:
		builds.on_dash(self)
	if lab != null:
		lab.on_dash(self)
	var end := ground
	for i in 10:
		end = Land.slide(end, end + dash_dir * _dash_travel(dash_total) / 10.0, height).limit_length(T.ARENA - 0.75)
	fx.dash(Land.surface(ground) + Vector3.UP * height, dash_dir, ground.distance_to(end), dash_total)
	_net_effect(7, Land.surface(ground) + Vector3.UP * height, dash_dir, ground.distance_to(end))
	audio.play("dash")

func _physics_process(dt: float) -> void:
	if is_guest_actor:
		return
	if net.mode == "connecting":
		return
	if net.mode == "client" or net.dedicated or net.has_guest():
		net.tick(dt)
		return
	if online_menu and online_menu.opened:
		held_attack = false
		return
	if lab != null and String(lab.menu) != "":
		held_attack = false
		_queued_aim = Vector3.ZERO
		_queued_power = false
		return
	if suspended or not combat:
		held_attack = false
		return
	if not in_fight() or hp <= 0:
		held_attack = false
		advance_run(dt)
		fx.step(dt)
		hero.fade_trail(dt)
		hero.fade_pulse(dt)
		if not in_fight():
			horde.rest(dt)
		return
	var move := Vector3.ZERO if _test else _movement()
	if not move.is_zero_approx():
		started = true
	if hit_pause > 0.0:
		hit_pause -= dt
		return
	if started:
		simulate(dt, move)
		advance_run(dt)
	rig.follow(ground, dt)
	if combat.swing < 0 and not _test:
		aim = rig.direction(ground, get_viewport().get_mouse_position(), aim)
	if lab != null:
		_hold_attack()
	var travel := _move_velocity + _dash_carry
	if dash > 0.0:
		travel = dash_dir * _dash_speed_at(dash_age)
	_show_hero(dt, travel.length_squared() > 0.01, (travel / T.SPEED).limit_length())

func simulate(dt: float, move: Vector3) -> void:
	var vulnerable := _step_actor(dt, move)
	fx.step(dt)
	var hurt: int = horde.step(dt, ground, vulnerable)
	if showcase != null:
		showcase.step(self, dt, vulnerable)
	if builds != null:
		builds.step(self, dt)
	if lab != null:
		lab.step(self, dt)
	_apply_damage(hurt)

func _step_actor(dt: float, move: Vector3) -> bool:
	crack_cd -= dt
	blast_cd -= dt
	pain = maxf(0, pain - dt)
	pop = maxf(0, pop - dt)
	impact = maxf(0, impact - dt)
	spin = maxf(0, spin - dt)
	dash_cd = maxf(0, dash_cd - dt)
	if lab != null and dash_cd < 0.000001:
		dash_cd = 0.0
	rush_guard = maxf(0.0, rush_guard - dt)
	if rush_guard < 0.000001:
		rush_guard = 0.0
	jump_cd = maxf(0, jump_cd - dt)
	var dash_step := minf(dash, dt)
	var dash_elapsed := dash_age
	var guarded: bool = false
	if dash_step > 0.0:
		guarded = true if lab != null else dash_elapsed < T.DASH_GUARD
	if rush_guard > 0.0:
		guarded = true
	dash_age += dash_step
	dash -= dash_step
	if dash < 0.00001:
		dash = 0.0
	if dash_step > 0.0:
		var before := ground
		if lab == null:
			_move_hero(dash_dir * dash_step * _dash_speed_at(dash_elapsed + dash_step * 0.5))
		else:
			var displacement: Vector3 = dash_dir * dash_step * _dash_speed_at(dash_elapsed + dash_step * 0.5)
			var steps: int = maxi(1, ceili(displacement.length() / DASH_MAX_STEP))
			var part: Vector3 = displacement / float(steps)
			for i in steps:
				_move_hero(part)
		_track_dojo_move(before, ground, true)
		# Stop hugging a wall instead of spending the rest of the dash pinned to it.
		if dash > 0.0 and ground.distance_to(before) < 0.3 * dash_step * _dash_speed_at(dash_elapsed):
			dash = 0.0
		if dash <= 0.0:
			_dash_carry = dash_dir * T.DASH_CARRY_SPEED
			if _is_rush():
				rush_guard = RUSH_GUARD_TIME
	if dt > dash_step:
		var walk_from := ground
		_walk(dt - dash_step, move)
		_track_dojo_move(walk_from, ground, false)
	if jumping:
		vertical -= T.GRAVITY * dt
		height = maxf(0.0, height + vertical * dt)
		if height <= 0:
			jumping = false
			if diving:
				combat.circle(ground, true)
				diving = false
				if _is_rush():
					rush_guard = RUSH_GUARD_TIME
	combat.step(dt, ground)
	if not _queued_aim.is_zero_approx() and combat.cooldown <= 0.0 and not jumping:
		combat.strike(ground, _queued_aim, _queued_power)
		_queued_aim = Vector3.ZERO
	return height < 0.55 and not guarded and rush_guard <= 0.0 and not diving and impact <= 0

func _is_rush() -> bool:
	return lab != null and int(lab.spec) == Rules.SPEC_RUSH

func _track_dojo_move(origin: Vector3, destination: Vector3, is_dash: bool) -> void:
	if lab == null:
		return
	var battle: Variant = lab.battle
	if battle != null and battle.has_method("track_move"):
		battle.track_move(lab, origin, destination, is_dash)

func _hold_attack() -> void:
	if not held_attack or lab == null:
		return
	if suspended or hp <= 0 or not in_fight():
		held_attack = false
		return
	if jumping or combat == null:
		return
	if combat.cooldown > 0.0 or combat.swing >= 0.0:
		return
	var cursor: Vector2 = get_viewport().get_mouse_position()
	aim = rig.direction(ground, cursor, aim)
	if int(lab.spec) == 3 and not rig.rotating:
		var point: Vector3 = Land.cursor(rig.global_position, rig.project_ray_normal(cursor))
		point.y = 0.0
		lab.aim_point = point
	attack(false)

func _apply_damage(damage: int) -> void:
	if damage > 0 and lab != null and bool(lab.invincible):
		return
	if damage > 0:
		hp = maxi(0, hp - damage)
		pain = 0.28
		audio.play("pain")
		if hp == 0:
			held_attack = false
			if not is_guest_actor:
				rig.orbit(false)

func _walk(dt: float, move: Vector3) -> void:
	var target := move * T.SPEED
	var rate := T.MOVE_BRAKE if move.is_zero_approx() else T.MOVE_ACCEL
	var ramp := minf(dt, _move_velocity.distance_to(target) / rate)
	var next := _move_velocity.move_toward(target, rate * ramp)
	# Integrate the ramp and any time left at its target speed separately.
	var offset := (_move_velocity + next) * 0.5 * ramp + target * (dt - ramp)
	_move_velocity = next

	var opposition := maxf(0.0, -move.dot(_dash_carry.normalized()))
	var carry_brake := T.DASH_CARRY_BRAKE * (1.0 + opposition)
	var coast := minf(dt, _dash_carry.length() / carry_brake)
	var carry_next := _dash_carry.move_toward(Vector3.ZERO, carry_brake * coast)
	offset += (_dash_carry + carry_next) * 0.5 * coast
	_dash_carry = carry_next
	_move_hero(offset)

func _move_hero(offset: Vector3) -> void:
	var edge := T.ARENA - 0.75
	var old_floor := Land.elevation(ground)
	var next := Land.slide(ground, ground + offset, height)
	var drop := old_floor - Land.elevation(next)
	if jumping or drop > Land.STEP + offset.length() * Land.SLOPE:
		if not jumping:
			vertical = 0.0
			jumping = true
			_queued_aim = Vector3.ZERO
		height = maxf(0, height + drop)
	ground = next
	if ground.length_squared() >= edge * edge:
		ground = ground.limit_length(edge)
		var normal := ground.normalized()
		_move_velocity -= normal * maxf(0.0, _move_velocity.dot(normal))
		_dash_carry -= normal * maxf(0.0, _dash_carry.dot(normal))

func _show_hero(dt: float, moving: bool, move := Vector3.ZERO) -> void:
	var facing := combat.facing if combat.swing >= 0 else (dash_dir if dash > 0.0 and not dash_dir.is_zero_approx() else aim)
	hero.position = Land.surface(ground) + Vector3.UP * height
	hero.rotation.y = atan2(-facing.x, -facing.z)
	hero.style = combat.style
	hero.combo = combat.combo
	if lab != null:
		hero.reach_scale = 1.0
		hero.dojo_radius = float(combat.blade_radius())
	else:
		hero.dojo_radius = 0.0
		if showcase != null and combat.has_method("blade_radius"):
			hero.reach_scale = float(combat.blade_radius()) / T.SWING_RADIUS
		else:
			hero.reach_scale = combat.reach_scale
	hero.pose(dt, moving, jumping, 1.0 if impact > 0 else combat.swing, combat.charged if combat.swing >= 0 else empowered, diving or impact > 0, combat.swing if combat.spinning else -1.0, dash > 0, move.rotated(Vector3.UP, -hero.rotation.y), _dash_time())
