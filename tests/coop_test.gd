extends SceneTree

const STEP_TIMEOUT := 8.0
const FORWARD := Vector3.FORWARD
var game
var net
var sync_dir := ""
var port := 24630
var is_host := false
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	is_host = "--host" in args
	for argument in args:
		if argument.begins_with("--port="):
			port = int(argument.trim_prefix("--port="))
		if argument.begins_with("--sync="):
			sync_dir = argument.trim_prefix("--sync=")
	if is_host == ("--client" in args) or sync_dir.is_empty() or port < 1 or port > 65535:
		push_error("Specify --host or --client, --port=N and --sync=DIRECTORY")
		quit(2)
		return
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game._test = true
	game.audio.muted = true
	net = game.get("net")
	if not _check(net != null, "co-op controller initialized"):
		quit(1)
		return
	if is_host:
		await _host()
	else:
		await _client()
	quit(1 if failures else 0)


func _host() -> void:
	net.host(port)
	if not await _until(func(): return _mode() == "hosting", "host listening"):
		return
	_mark("host_ready")
	if not await _until(func(): return net.guest_id > 0 and is_instance_valid(net.partner),
			"host sees the guest and its authoritative player"):
		return
	var partner = net.partner
	var guest_id: int = net.guest_id
	_check(absf(game.ground.x + 2.0) < 0.1 and absf(partner.ground.x - 2.0) < 0.1,
		"host spawns left, guest spawns right")
	_mark("spawn", str(net.guest_id))
	var start: Vector3 = partner.ground
	if not await _until(func(): return net.partner.ground.x > start.x + 0.45,
			"guest input moves the authoritative partner right"):
		return
	_check(absf(net.partner.ground.z - start.z) < 0.25, "guest motion follows the input axis")
	_mark("moved")
	if not await _until(func(): return net.partner.height > 0.65, "guest jumps on host"):
		return
	_place_target(net.partner.ground + FORWARD * 2.0)
	var living: int = game.horde.living
	_mark("airborne")
	if not await _until(func(): return net.partner.impact > 0 and game.horde.living < living,
			"guest click produces an authoritative slam kill"):
		return
	await create_timer(0.55).timeout
	_place_target(net.partner.ground + FORWARD * 2.0)
	living = game.horde.living
	_mark("sword_ready")
	if not await _until(func(): return game.horde.living < living, "guest sword kills on host"):
		return
	await create_timer(0.55).timeout
	_place_target(net.partner.ground - FORWARD * 3.0)
	living = game.horde.living
	_mark("circle_ready")
	if not await _until(func(): return game.horde.living < living, "guest circle hits behind on host"):
		return
	_mark("host_living", str(game.horde.living))
	if not await _until(func(): return _has("client_living"), "client reports living count"):
		return
	_check(_read("client_living") == _read("host_living"), "host and client living counts agree")
	game.count_index = 1
	net.restart()
	_check(game.horde.living == 500, "host switches the round to 500 enemies")
	_mark("host_reset", str(game.horde.living))
	if not await _until(func(): return _has("client_reset"), "client receives host reset"):
		return
	_check(_read("client_reset") == _read("host_reset"), "living counts agree after reset")
	_check(net.guest_id == guest_id and is_instance_valid(net.partner), "reset preserves the connection")
	if not await _until(func(): return net.guest_id == 0 and net.partner == null and _mode() == "hosting",
			"host detects guest disconnect and removes its player"):
		return
	_mark("rejoin_ready")
	if not await _until(func(): return net.guest_id > 0 and is_instance_valid(net.partner) and _has("rejoined"),
			"host accepts the returning guest"):
		return
	_check(net.guest_id == int(_read("rejoined")), "returning peers agree on guest ID")
	net.leave()
	_check(_mode() == "offline", "host returns offline after closing the room")
	await _until(func(): return _has("client_offline"), "guest confirms host closure")


func _client() -> void:
	if not await _until(func(): return _has("host_ready"), "host ready marker"):
		return
	net.join("127.0.0.1", port)
	if not await _until(func(): return _mode() == "client" and net.guest_id > 0 and _has("spawn"),
			"client connected and received guest ID"):
		return
	_check(net.guest_id == int(_read("spawn")), "host and client agree on guest ID")
	var deadline := Time.get_ticks_msec() + int(STEP_TIMEOUT * 1000)
	while not _has("moved") and Time.get_ticks_msec() < deadline:
		net.send_input(Vector3.RIGHT, FORWARD)
		await create_timer(0.03).timeout
	net.send_input(Vector3.ZERO, FORWARD)
	if not _check(_has("moved"), "host acknowledged guest movement"):
		return
	_action(3)
	if not await _until(func(): return _has("airborne"), "host acknowledged guest jump"):
		return
	_action(1)
	if not await _until(func(): return _has("sword_ready"), "host ready for guest sword"):
		return
	_action(1)
	if not await _until(func(): return _has("circle_ready"), "host ready for guest circle"):
		return
	_action(2)
	if not await _until(func(): return _living_matches("host_living"), "client receives authoritative kills"):
		return
	_mark("client_living", str(game.horde.living))
	if not await _until(func(): return _living_matches("host_reset"), "client receives replenished horde"):
		return
	_check(game.horde.positions.size() == 500 and game.count_index == 1, "client receives 500 enemy slots in the new round")
	_mark("client_reset", str(game.horde.living))
	await create_timer(0.15).timeout
	net.leave()
	if not await _until(func(): return _mode() == "offline", "client returns offline after leaving"):
		return
	if not await _until(func(): return _has("rejoin_ready"), "host ready for the guest to return"):
		return
	net.join("127.0.0.1", port)
	if not await _until(func(): return _mode() == "client" and net.guest_id > 0,
			"guest reconnects to the same room"):
		return
	_mark("rejoined", str(net.guest_id))
	if await _until(func(): return _mode() == "offline" and net.guest_id == 0,
			"guest returns offline when the host closes the room"):
		_mark("client_offline")


func _place_target(at: Vector3) -> void:
	# Keep unrelated grunts far from the three staged damage checks.
	var target := -1
	for index in game.horde.positions.size():
		if game.horde.alive[index] != 0:
			game.horde.set_pose(index, Vector3.BACK * 20.0)
			if target < 0:
				target = index
	if target >= 0:
		game.horde.set_pose(target, at)


func _action(action: int) -> void:
	net.local_actions(action, FORWARD, Vector3.ZERO)


func _mode() -> String:
	return str(net.mode).to_lower()


func _living_matches(key: String) -> bool:
	return _has(key) and game.horde.living == int(_read(key))


func _until(condition: Callable, label: String) -> bool:
	var deadline := Time.get_ticks_msec() + int(STEP_TIMEOUT * 1000)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await create_timer(0.02).timeout
	return _check(condition.call(), label)


func _check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1
	return ok


func _mark(key: String, value := "ok") -> void:
	var path := sync_dir.path_join(key)
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		push_error("Cannot write marker " + path)
		failures += 1
		return
	file.store_string(value)
	file.close()
	if DirAccess.rename_absolute(path + ".tmp", path) != OK:
		push_error("Cannot publish marker " + path)
		failures += 1


func _has(key: String) -> bool:
	return FileAccess.file_exists(sync_dir.path_join(key))


func _read(key: String) -> String:
	return FileAccess.get_file_as_string(sync_dir.path_join(key))
