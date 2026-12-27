extends Node3D

const T := preload("res://scripts/tuning.gd")
const Combat := preload("res://scripts/combat.gd")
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
var _last_shaken := -1
var _queued_aim := Vector3.ZERO
var _queued_power := false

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
	print("RIFT: dedicated server listening on UDP %d, %d enemies, 2 player slots" % [port, T.COUNTS[count_index]])

func reset() -> void:
	_reset_actor()
	horde.setup(T.COUNTS[count_index], T.ARENA, T.ENEMY_SPEED, 34291)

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
	combat = Combat.new()
	combat.crowd = horde
	combat.swung.connect(_swung)
	combat.killed.connect(_killed)
	combat.wounded.connect(_wounded)
	combat.exploded.connect(_exploded)
	combat.launched.connect(_wave)
	combat.radial.connect(_radial)
	if not is_guest_actor:
		rig.follow(ground, 0)
	_show_hero(0, false)

func _swung(power: bool) -> void:
	audio.play("wind", 0.82 if power else 1.0)

func _wave(at: Vector3, dir: Vector3) -> void:
	fx.wave(at, dir, T.WAVE_RADIUS, T.WAVE_TIME)
	_net_effect(1, at, dir)

func _wounded(at: Vector3, dir: Vector3, id: int) -> void:
	fx.wound(at, dir)
	_net_effect(2, at, dir)
	if id > _last_shaken:
		_last_shaken = id
		rig.shake = maxf(rig.shake, T.SHAKE * 0.6)
		hit_pause = 0.016
	if crack_cd <= 0.0:
		audio.play("armor")
		crack_cd = 0.06

func _killed(at: Vector3, dir: Vector3, power: bool, id: int) -> void:
	fx.burst(at, dir, power)
	_net_effect(3, at, dir, float(power))
	pop = 0.55
	if id > _last_shaken:
		_last_shaken = id
		hit_pause = 0.033 if combat.swing >= 0 or impact > 0 else 0.0
		rig.shake = maxf(rig.shake, T.SHAKE * (0.95 if power else 0.65))
	if crack_cd <= 0:
		crack_cd = 0.094
		audio.play("crack")

func _exploded(at: Vector3, radius: float, generation: int) -> void:
	fx.explosion(at, radius, generation)
	_net_effect(4, at, Vector3.ZERO, float(generation))
	if blast_cd <= 0:
		audio.play("blast", 1.1 if generation == 1 else 0.86)
		blast_cd = 0.115

func _radial(at: Vector3, radius: float, slam: bool) -> void:
	fx.ring(at, radius, slam)
	_net_effect(5, at, Vector3.ZERO, float(slam))
	rig.shake = T.SHAKE
	impact = 0.14 if slam else 0.0
	spin = 0.0 if slam else 0.27
	audio.play("land" if slam else "vortex", 0.86 if slam else 1.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not _test:
		rig.orbit(false)
		suspended = started and hp > 0 and net.mode == "offline"

func _net_effect(kind: int, at: Vector3, dir := Vector3.ZERO, value := 0.0) -> void:
	if net and (net.has_guest() or (net.dedicated and net.first_id != 0)):
		net.queue_effect(kind, at, dir, value)

func _input(event: InputEvent) -> void:
	if _test or is_guest_actor or not online_menu:
		return
	if event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_F3 or (online_menu.opened and event.physical_keycode == KEY_ESCAPE)):
		online_menu.toggle()
		return
	if online_menu and online_menu.opened:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_R:
				if net.mode == "hosting":
					net.restart()
				elif net.mode == "offline":
					reset()
				elif net.mode == "client" and hp <= 0:
					net.local_actions(6, aim, Vector3.ZERO)
			KEY_F1:
				if net.mode == "client":
					net.local_actions(5, aim, Vector3.ZERO)
				elif net.mode != "connecting":
					empowered = not empowered
			KEY_F2:
				if net.mode == "hosting" or net.mode == "offline":
					count_index = (count_index + 1) % T.COUNTS.size()
					if net.mode == "hosting":
						net.restart()
					else:
						reset()
			KEY_F11:
				var win := get_window()
				win.mode = Window.MODE_WINDOWED if win.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			KEY_M:
				audio.muted = not audio.muted
			KEY_ESCAPE:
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
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			rig.orbit(event.pressed and not suspended and hp > 0)
		elif event.pressed and hp > 0 and not suspended:
			match event.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					rig.distance = maxf(7.5, rig.distance - 1.3)
				MOUSE_BUTTON_WHEEL_DOWN:
					rig.distance = minf(31, rig.distance + 1.3)
				MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
					if combat.swing < 0:
						aim = rig.direction(ground, event.position, aim)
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

func _movement() -> Vector3:
	var x := int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A))
	var z := int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W))
	return rig.move_direction(Vector2(x, z))

func attack(radial: bool) -> void:
	if suspended or hp <= 0:
		return
	started = true
	if jumping:
		if not diving:
			diving = true
			vertical = -T.SLAM_SPEED
			audio.play("wind", 1.4)
	elif radial:
		combat.circle(ground, false)
	else:
		# A single early click near the end of recovery still produces one swing.
		if combat.cooldown > 0 and combat.cooldown <= T.INPUT_BUFFER:
			_queued_aim = aim
			_queued_power = empowered
		else:
			combat.strike(ground, aim, empowered)

func jump() -> void:
	if suspended or hp <= 0 or jumping or jump_cd > 0 or combat.swing >= 0 or spin > 0:
		return
	started = true
	_queued_aim = Vector3.ZERO
	jumping = true
	jump_cd = T.JUMP_CD
	vertical = T.JUMP_SPEED
	fx.jump(ground)
	_net_effect(6, ground)
	audio.play("wind", 1.65)

func evade(move: Vector3) -> void:
	if suspended or hp <= 0 or dash_cd > 0 or diving:
		return
	started = true
	dash = T.DASH_TIME
	dash_cd = T.DASH_CD
	dash_dir = aim if move.is_zero_approx() else move
	_move_velocity = Vector3.ZERO
	_dash_carry = Vector3.ZERO
	var end := (ground + dash_dir * T.DASH_SPEED * T.DASH_TIME).limit_length(T.ARENA - 0.75)
	fx.dash(ground + Vector3.UP * height, dash_dir, ground.distance_to(end))
	_net_effect(7, ground + Vector3.UP * height, dash_dir, ground.distance_to(end))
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
		return
	if suspended or hp <= 0 or not combat:
		return
	var move := Vector3.ZERO if _test else _movement()
	if not move.is_zero_approx():
		started = true
	if hit_pause > 0.0:
		hit_pause -= dt
		return
	if started:
		simulate(dt, move)
	rig.follow(ground, dt)
	if combat.swing < 0 and not _test:
		aim = rig.direction(ground, get_viewport().get_mouse_position(), aim)
	var travel := _move_velocity + _dash_carry
	if dash > 0.0:
		travel = dash_dir * T.DASH_SPEED
	_show_hero(dt, travel.length_squared() > 0.01, (travel / T.SPEED).limit_length())

func simulate(dt: float, move: Vector3) -> void:
	var vulnerable := _step_actor(dt, move)
	fx.step(dt)
	_apply_damage(horde.step(dt, ground, vulnerable))

func _step_actor(dt: float, move: Vector3) -> bool:
	crack_cd -= dt
	blast_cd -= dt
	pain = maxf(0, pain - dt)
	pop = maxf(0, pop - dt)
	impact = maxf(0, impact - dt)
	spin = maxf(0, spin - dt)
	dash_cd = maxf(0, dash_cd - dt)
	jump_cd = maxf(0, jump_cd - dt)
	var dash_step := minf(dash, dt)
	dash -= dash_step
	if dash_step > 0.0:
		if dash <= 0.0:
			_dash_carry = dash_dir * T.DASH_CARRY_SPEED
		_move_hero(dash_dir * dash_step * T.DASH_SPEED)
	if dt > dash_step:
		_walk(dt - dash_step, move)
	if jumping:
		vertical -= T.GRAVITY * dt
		height = maxf(0.0, height + vertical * dt)
		if height <= 0:
			jumping = false
			if diving:
				combat.circle(ground, true)
				diving = false
	combat.step(dt, ground)
	if not _queued_aim.is_zero_approx() and combat.cooldown <= 0.0:
		combat.strike(ground, _queued_aim, _queued_power)
		_queued_aim = Vector3.ZERO
	return height < 0.55 and dash_step <= 0 and impact <= 0

func _apply_damage(damage: int) -> void:
	if damage > 0:
		hp = maxi(0, hp - damage)
		pain = 0.28
		audio.play("pain")
		if hp == 0 and not is_guest_actor:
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
	ground += offset
	if ground.length_squared() >= edge * edge:
		ground = ground.limit_length(edge)
		var normal := ground.normalized()
		_move_velocity -= normal * maxf(0.0, _move_velocity.dot(normal))
		_dash_carry -= normal * maxf(0.0, _dash_carry.dot(normal))

func _show_hero(dt: float, moving: bool, move := Vector3.ZERO) -> void:
	var facing := combat.facing if combat.swing >= 0 else aim
	hero.position = ground + Vector3.UP * height
	hero.rotation.y = atan2(-facing.x, -facing.z)
	hero.combo = combat.combo
	hero.pose(dt, moving, jumping, 1.0 if impact > 0 else combat.swing, combat.charged if combat.swing >= 0 else empowered, diving or impact > 0, 1.0 - spin / 0.27 if spin > 0 else -1.0, dash > 0, move.rotated(Vector3.UP, -hero.rotation.y))
