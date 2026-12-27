extends Node

const T := preload("res://scripts/tuning.gd")
const View := preload("res://scripts/hero_view.gd")
const PROTOCOL := 301
const SNAPSHOT_INTERVAL := 1.0 / 20
const CHUNK := 80
const EFFECT_LIMIT := 160
signal status_changed(text: String)

var game
var mode := "offline"
var guest_id := 0
var dedicated := false
var first_id := 0
var _first_move := Vector3.ZERO
var _first_aim := Vector3.FORWARD
var _first_input := 0
var _restart_at := 0
var partner
var _remote_view: Node3D
var _move := Vector3.ZERO
var _aim := Vector3.FORWARD
var _last_input := 0
var _last_actions := {}
var _epoch := 0
var _sequence := 0
var _actor_sequence := -1
var _chunks := {}
var _snapshot_clock := 0.0
var _effects := PackedFloat32Array()
var _own_state := PackedFloat32Array()
var _host_state := PackedFloat32Array()
var _connect_until := 0
var _remote_position := Vector3.ZERO

func _ready() -> void:
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_failed)
	multiplayer.server_disconnected.connect(_server_left)
	multiplayer.peer_disconnected.connect(_peer_left)

func host(port: int, server_only := false) -> Error:
	if mode != "offline":
		return ERR_ALREADY_IN_USE
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_server(port, 2 if server_only else 1, 3)
	if result == OK:
		multiplayer.multiplayer_peer = peer
		mode = "hosting"
		dedicated = server_only
		game.suspended = false
		status_changed.emit("Комната открыта · UDP %d · ждём друга" % port)
	return result

func join(address: String, port: int) -> Error:
	if mode != "offline":
		return ERR_ALREADY_IN_USE
	var peer := ENetMultiplayerPeer.new()
	var result := peer.create_client(address, port, 3)
	if result == OK:
		multiplayer.multiplayer_peer = peer
		mode = "connecting"
		game.suspended = false
		_connect_until = Time.get_ticks_msec() + 12000
		status_changed.emit("Подключаемся к %s:%d…" % [address, port])
	return result

func _process(_dt: float) -> void:
	if mode == "connecting" and Time.get_ticks_msec() > _connect_until:
		_failed()

func leave() -> void:
	_close("Вне сети")

func _close(message: String) -> void:
	if mode == "offline":
		return
	mode = "offline"
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_drop_guest()
	game.reset()
	status_changed.emit(message)

func _failed() -> void:
	_close("Нет ответа. Проверьте адрес, UDP-порт и доступность хоста.")
	_show_connection_menu()

func _server_left() -> void:
	_close("Связь с хостом потеряна.")
	_show_connection_menu()

func _show_connection_menu() -> void:
	if game.online_menu and not game.online_menu.opened:
		game.online_menu.toggle()

func _connected() -> void:
	_hello.rpc_id(1, PROTOCOL)

func _peer_left(id: int) -> void:
	if mode != "hosting":
		return
	if dedicated and id == first_id:
		first_id = guest_id
		_drop_guest()
		restart()
		return
	if dedicated and id == guest_id:
		_drop_guest()
		restart()
		return
	if id == guest_id:
		_drop_guest()
		status_changed.emit("Друг вышел. Комната открыта для нового подключения.")

func _drop_guest() -> void:
	guest_id = 0
	if is_instance_valid(partner):
		partner.queue_free()
		partner = null
	if is_instance_valid(_remote_view):
		_remote_view.queue_free()
		_remote_view = null
	_move = Vector3.ZERO
	_last_input = 0
	_last_actions.clear()
	_effects.clear()
	_own_state.clear()
	_host_state.clear()

func has_guest() -> bool:
	return mode == "hosting" and guest_id != 0 and is_instance_valid(partner)

@rpc("any_peer", "call_remote", "reliable", 0)
func _hello(version: int) -> void:
	if mode != "hosting":
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == guest_id or sender == first_id or guest_id != 0:
		return
	if version != PROTOCOL:
		_rejected.rpc_id(sender)
		return
	if dedicated and first_id == 0:
		first_id = sender
		restart()
		print("RIFT: first player joined")
		return
	guest_id = sender
	partner = game.get_script().new()
	partner.name = "GuestActor"
	partner.is_guest_actor = true
	for unused in [partner.arena, partner.rig, partner.horde, partner.hud, partner.audio]:
		unused.free()
	partner.rig = game.rig
	partner.horde = game.horde
	partner.audio = game.audio
	partner.net = self
	add_child(partner)
	restart()
	status_changed.emit("Друг подключился · 2/2")
	if dedicated:
		print("RIFT: second player joined")

@rpc("authority", "call_remote", "reliable", 0)
func _rejected() -> void:
	_close("Версии игры различаются. Запустите одинаковые сборки.")
	_show_connection_menu()

func restart() -> void:
	if mode != "hosting":
		return
	if dedicated:
		game.empowered = T.START_EMPOWERED
	game.reset()
	if not dedicated and not has_guest():
		return
	_epoch += 1
	_effects.clear()
	_move = Vector3.ZERO
	_last_input = 0
	_last_actions.clear()
	_first_move = Vector3.ZERO
	_first_aim = Vector3.FORWARD
	_first_input = 0
	_restart_at = 0
	game.ground = (Vector3.RIGHT if dedicated else Vector3.LEFT) * 2.0
	if has_guest():
		partner.fx = game.fx
		partner.empowered = T.START_EMPOWERED
		partner._reset_actor()
		partner.ground = -game.ground
		partner._show_hero(0, false)
		_round.rpc_id(guest_id, _epoch, game.count_index)
	game._show_hero(0, false)
	if dedicated and first_id != 0:
		_round.rpc_id(first_id, _epoch, game.count_index)

@rpc("authority", "call_remote", "reliable", 0)
func _round(epoch: int, count: int) -> void:
	if mode != "connecting" and mode != "client":
		return
	_epoch = epoch
	_actor_sequence = -1
	_chunks.clear()
	_own_state.clear()
	_host_state.clear()
	guest_id = multiplayer.get_unique_id()
	game.count_index = clampi(count, 0, T.COUNTS.size() - 1)
	game.empowered = T.START_EMPOWERED
	game.reset()
	game.ground = Vector3.RIGHT * 2.0
	game._show_hero(0, false)
	mode = "client"
	if not is_instance_valid(_remote_view):
		_remote_view = View.new()
		add_child(_remote_view)
		_remote_view.setup()
	_remote_position = Vector3.LEFT * 2.0
	_remote_view.position = _remote_position
	status_changed.emit("Подключено · ожидание снимка")

func send_input(move: Vector3, direction: Vector3) -> void:
	if mode == "client":
		_input_state.rpc_id(1, _epoch, move, direction)

func local_actions(action: int, direction: Vector3, movement: Vector3) -> void:
	if mode == "client":
		_action.rpc_id(1, _epoch, action, direction, movement)

func _flat(value: Vector3) -> Vector3:
	return Vector3(clampf(value.x, -1.0, 1.0), 0, clampf(value.z, -1.0, 1.0)).limit_length()

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _input_state(epoch: int, move: Vector3, direction: Vector3) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not _authorized(sender, epoch) or not move.is_finite() or not direction.is_finite():
		return
	var heading := _flat(direction)
	var now := Time.get_ticks_msec()
	if sender == first_id:
		_first_move = _flat(move)
		if not heading.is_zero_approx():
			_first_aim = heading.normalized()
		_first_input = now
	else:
		_move = _flat(move)
		if not heading.is_zero_approx():
			_aim = heading.normalized()
		_last_input = now

func _authorized(sender: int, epoch: int) -> bool:
	return mode == "hosting" and sender != 0 and epoch == _epoch and (
		sender == guest_id or (dedicated and sender == first_id)
	)

@rpc("any_peer", "call_remote", "reliable", 0)
func _action(epoch: int, action: int, direction: Vector3, movement: Vector3) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not _authorized(sender, epoch) or action < 1 or action > 6:
		return
	if not direction.is_finite() or not movement.is_finite():
		return
	var key := Vector2i(sender, action)
	var now := Time.get_ticks_msec()
	if now - int(_last_actions.get(key, -1000)) < 45:
		return
	_last_actions[key] = now
	var actor = game if sender == first_id else partner
	if action == 6:
		if dedicated and actor.hp <= 0 and (not has_guest() or (game.hp <= 0 and partner.hp <= 0)):
			restart()
		return
	var heading := _flat(direction)
	if not heading.is_zero_approx():
		actor.aim = heading.normalized()
		if sender == first_id:
			_first_aim = actor.aim
		else:
			_aim = actor.aim
	match action:
		1, 2: actor.attack(action == 2)
		3: actor.jump()
		4: actor.evade(_flat(movement))
		5: actor.empowered = not actor.empowered

func _local_move() -> Vector3:
	if game._test or (game.online_menu and game.online_menu.opened) or not DisplayServer.window_is_focused():
		return Vector3.ZERO
	return game._movement()

func tick(dt: float) -> void:
	_snapshot_clock += dt
	var send := _snapshot_clock >= SNAPSHOT_INTERVAL - 0.00001
	if send:
		_snapshot_clock = fmod(_snapshot_clock + 0.00001, SNAPSHOT_INTERVAL)
	if mode == "client":
		_client_tick(dt)
		if send and not game._test:
			send_input(_local_move(), game.aim)
		return
	if dedicated and first_id == 0:
		return
	var now := Time.get_ticks_msec()
	var local_move := _local_move()
	if dedicated:
		local_move = _first_move if now - _first_input <= 250 else Vector3.ZERO
		game.aim = _first_aim
	var paired := has_guest()
	var guest_move := _move if paired and now - _last_input <= 250 else Vector3.ZERO
	if paired:
		partner.aim = _aim
	game.started = game.started or (paired and partner.started) or not local_move.is_zero_approx() or not guest_move.is_zero_approx()
	if paired:
		partner.started = game.started
	if game.started:
		var first: bool = game.hp > 0 and game._step_actor(dt, local_move)
		var guest_alive: bool = paired and partner.hp > 0
		var second: bool = guest_alive and partner._step_actor(dt, guest_move)
		if game.hp > 0 or guest_alive:
			var second_pos: Vector3 = partner.ground if paired else Vector3.INF
			var damage: int = game.horde.step(dt, game.ground, first, second_pos, second, guest_alive, game.hp > 0)
			game._apply_damage(damage)
			if paired:
				partner._apply_damage(game.horde.second_damage)
		elif dedicated:
			if _restart_at == 0:
				_restart_at = now + 5000
			elif now >= _restart_at:
				restart()
	if not dedicated:
		game.fx.step(dt)
		_follow(dt)
		_show_actor(game, dt)
		if paired:
			_show_actor(partner, dt)
	if send:
		_send_snapshot()

func _follow(dt: float) -> void:
	var focus: Vector3 = game.ground
	var other := teammate()
	if game.hp <= 0 and not other.is_empty() and other.hp > 0:
		focus = other.position
	game.rig.follow(focus, dt)
	if game.hp > 0 and game.combat.swing < 0 and not game._test and not (game.online_menu and game.online_menu.opened):
		game.aim = game.rig.direction(game.ground, get_viewport().get_mouse_position(), game.aim)

func teammate() -> Dictionary:
	if mode == "client" and not _host_state.is_empty() and _host_state[9] >= 0:
		return {"position": _remote_position, "hp": int(_host_state[7])}
	if has_guest():
		return {"position": partner.ground + Vector3.UP * partner.height, "hp": partner.hp}
	return {}

func _travel(actor) -> Vector3:
	if actor.dash > 0.0:
		return actor.dash_dir
	return ((actor._move_velocity + actor._dash_carry) / T.SPEED).limit_length()

func _show_actor(actor, dt: float) -> void:
	var move := _travel(actor)
	actor.hero.visible = actor.hp > 0
	actor._show_hero(dt, move.length_squared() > 0.0001, move)

func _actor_state(actor) -> PackedFloat32Array:
	var look: Vector3 = actor.combat.facing if actor.combat.swing >= 0 else actor.aim
	var move := _travel(actor)
	return PackedFloat32Array([
		actor.ground.x, actor.ground.z, actor.height, look.x, look.z, move.x, move.z,
		actor.hp, actor.combat.swing, actor.combat.combo, actor.spin, actor.impact, float(actor.diving),
		float(actor.jumping), float(actor.dash > 0), float(actor.empowered), float(actor.combat.charged),
		actor.dash_cd, actor.jump_cd, actor.combat.ring_cd, actor.combat.cooldown,
		actor.combat.last, actor.combat.total, actor.combat.best
	])

func _send_snapshot() -> void:
	_sequence += 1
	var first := _actor_state(game)
	var second := PackedFloat32Array()
	second.resize(24)
	second[9] = -1.0
	if has_guest():
		second = _actor_state(partner)
		_send_to(guest_id, first, second)
	if dedicated and first_id != 0:
		_send_to(first_id, second, first)
	_effects.clear()

func _send_to(recipient: int, other: PackedFloat32Array, own: PackedFloat32Array) -> void:
	_actors.rpc_id(recipient, _epoch, _sequence, other, own, game.horde.living, game.started)
	for start in range(0, game.horde.positions.size(), CHUNK):
		_crowd.rpc_id(recipient, _epoch, _sequence, start, game.horde.pack_chunk(start, CHUNK))
	for start in range(0, _effects.size(), 7 * 30):
		_fx_packet.rpc_id(recipient, _epoch, _effects.slice(start, start + 7 * 30))

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _actors(epoch: int, sequence: int, first: PackedFloat32Array, second: PackedFloat32Array, living: int, started: bool) -> void:
	if mode != "client" or epoch != _epoch or sequence <= _actor_sequence or first.size() != 24 or second.size() != 24:
		return
	if _actor_sequence == -1:
		game.ground = Vector3(second[0], 0, second[1])
		_remote_position = Vector3(first[0], first[2], first[1])
		status_changed.emit("Подключено · 2/2" if first[9] >= 0 else "Подключено · 1/2 · ждём друга")
	_actor_sequence = sequence
	_host_state = first
	_own_state = second
	game.horde.living = living
	game.started = started

@rpc("authority", "call_remote", "unreliable", 2)
func _crowd(epoch: int, sequence: int, start: int, data: PackedByteArray) -> void:
	if mode != "client" or epoch != _epoch or sequence <= int(_chunks.get(start, -1)):
		return
	_chunks[start] = sequence
	game.horde.apply_chunk(start, data)

func _client_tick(dt: float) -> void:
	game.fx.step(dt)
	game.horde.client_step(dt)
	if _own_state.is_empty():
		return
	var state := _own_state
	var blend := 1.0 - exp(-dt * 25.0)
	game.ground = game.ground.lerp(Vector3(state[0], 0, state[1]), blend)
	if game.hp > int(state[7]):
		game.audio.play("pain")
		game.pain = 0.24
	game.pain = maxf(0, game.pain - dt)
	game.hp = int(state[7])
	game.height = state[2]
	game.combat.swing = state[8]
	game.combat.facing = Vector3(state[3], 0, state[4])
	game.jumping = bool(state[13])
	game.empowered = bool(state[15])
	game.dash_cd = state[17]
	game.jump_cd = state[18]
	game.combat.ring_cd = state[19]
	game.combat.cooldown = state[20]
	if game.combat.last < int(state[21]):
		game.pop = 0.5
	game.pop = maxf(0, game.pop - dt)
	game.combat.last = int(state[21])
	game.combat.total = int(state[22])
	game.combat.best = int(state[23])
	_follow(dt)
	var facing: Vector3 = game.combat.facing if state[8] >= 0 else game.aim
	_draw_view(game.hero, state, game.ground + Vector3.UP * game.height, facing, dt)
	var other := _host_state
	_remote_position = _remote_position.lerp(Vector3(other[0], other[2], other[1]), blend)
	_draw_view(_remote_view, other, _remote_position, Vector3(other[3], 0, other[4]), dt)

func _draw_view(view, state: PackedFloat32Array, at: Vector3, facing: Vector3, dt: float) -> void:
	view.visible = state[7] > 0
	view.position = at
	view.rotation.y = atan2(-facing.x, -facing.z)
	view.combo = int(state[9])
	var move := Vector3(state[5], 0, state[6])
	var swing := 1.0 if state[11] > 0 else state[8]
	view.pose(dt, move.length_squared() > 0.0001, bool(state[13]), swing,
		bool(state[16] if state[8] >= 0 else state[15]), state[11] > 0 or bool(state[12]),
		1.0 - state[10] / 0.27 if state[10] > 0 else -1.0, bool(state[14]), move.rotated(Vector3.UP, -view.rotation.y))

func queue_effect(kind: int, at: Vector3, dir: Vector3, value: float) -> void:
	if _effects.size() >= EFFECT_LIMIT * 7:
		if kind != 2 and kind != 3 and kind != 4:
			_effects = _effects.slice(7)
		else:
			return
	_effects.append_array(PackedFloat32Array([kind, at.x, at.y, at.z, dir.x, dir.z, value]))

@rpc("authority", "call_remote", "unreliable", 2)
func _fx_packet(epoch: int, data: PackedFloat32Array) -> void:
	if mode != "client" or epoch != _epoch:
		return
	var impact_sound := ""
	for i in range(0, data.size() - 6, 7):
		var at := Vector3(data[i+1], data[i+2], data[i+3])
		var dir := Vector3(data[i+4], 0, data[i+5])
		var value := data[i+6]
		match int(data[i]):
			1: game.fx.wave(at, dir, T.WAVE_RADIUS, T.WAVE_TIME)
			2:
				game.fx.wound(at, dir)
				impact_sound = "armor"
			3:
				game.fx.burst(at, dir, bool(value))
				impact_sound = "crack"
			4:
				game.fx.explosion(at, T.BLAST_RADIUS, int(value))
				impact_sound = "blast"
			5:
				game.fx.ring(at, T.SLAM_RADIUS if value else T.RING_RADIUS, bool(value))
				impact_sound = "land" if value else "vortex"
			6: game.fx.jump(at)
			7:
				game.fx.dash(at, dir, value)
				impact_sound = "dash"
	if not impact_sound.is_empty() and Time.get_ticks_msec() >= _next_sound:
		game.audio.play(impact_sound)
		_next_sound = Time.get_ticks_msec() + 85

var _next_sound := 0
