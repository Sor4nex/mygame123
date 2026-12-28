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
	var waves := "--waves" in args
	var endless := "--endless" in args
	game.run_enabled = waves
	game.endless = endless
	root.add_child(game)
	game._test = true
	game.audio.muted = true
	net = game.get("net")
	if not _check(net != null, "co-op controller initialized"):
		quit(1)
		return
	if waves:
		if is_host:
			await _waves_host()
		else:
			await _waves_client()
	elif endless:
		if is_host:
			await _endless_host()
		else:
			await _endless_client()
	elif is_host:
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
	# The whirlwind is a blade sweep of about 2.3 m, so the target stands within it.
	_place_target(net.partner.ground - FORWARD * 2.0)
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


func _waves_host() -> void:
	if not _check(net.host(port) == OK, "campaign host started"):
		return
	_mark("host_ready")
	if not await _until(func(): return net.has_guest(), "campaign guest joined"):
		return
	_check(game.horde.living == 35, "first wave scales for two")
	net.partner.ground = Vector3.RIGHT * 9.0
	game.ground = Vector3.LEFT * 9.0
	for i in game.horde.positions.size():
		var at: Vector3 = net.partner.ground if i < 18 else game.ground
		game.horde.set_pose(i, at + Vector3.FORWARD * 2.0)
		game.horde.health[i] = 100
	game.horde.set_pose(34, Vector3.BACK * 20.0)
	_mark("fighters_ready")
	if not await _until(func(): return net.partner.progress.kills == 18, "guest earns experience for their own kills"):
		return
	net.partner.hp = 0
	# The whirlwind is now a real 0.43 s blade sweep with about 2.3 m reach. Restage the
	# host's targets inside that circle right before the spin, since they have walked in.
	for i in range(18, 34):
		game.horde.set_pose(i, game.ground + Vector3.FORWARD * 2.0)
	game.attack(true)
	if not await _until(func(): return game.horde.living == 1, "host whirlwind clears the staged enemies"):
		return
	_check(game.horde.living == 1, "one enemy still stands at wave deadline")
	game.run.remaining = 0.07
	if not await _until(func(): return game.run.phase == 1, "wave clock clears the arena and starts the break"):
		return
	_check(game.horde.living == 0 and game.progress.kills == 16 and game.progress.pending == 1, "arena cleanup grants no kill XP")
	if not await _until(func(): return net.partner.progress.pending == 0, "server accepted guest selection"):
		return
	_check(not game.run.countdown and game.run.remaining > 24.0, "guest cannot skip the break while host has a pick")
	_check(net.partner.progress.ranks[0] == 1, "guest gained selected radius perk")
	game._choose_local(game.progress.choices.find(1))
	if not await _until(func(): return game.run.countdown and game.run.remaining <= 5.0,
			"all selections start a five-second countdown"):
		return
	if not await _until(func(): return _has("next_wave"), "guest receives second wave and revival"):
		return
	_check(net.partner.hp > 0 and net.partner.progress.kills == 18, "revival preserves experience")
	net.leave()

func _waves_client() -> void:
	if not await _until(func(): return _has("host_ready"), "campaign host ready"):
		return
	net.join("127.0.0.1", port)
	if not await _until(func(): return _mode() == "client" and _has("fighters_ready"), "campaign client ready"):
		return
	_action(2)
	if not await _until(func(): return game.run.phase == 1 and game.progress.choices.size() == 3 and game.hp == 0, "dead guest sees three perks during synchronized break"):
		return
	_check(game.progress.pending == 1 and game.run.remaining > 25.0 and not game.horde.visible, "client sees original break and a cleared arena")
	game._choose_local(game.progress.choices.find(0))
	if not await _until(func(): return game.run.countdown and game.run.remaining <= 5.0, "client receives shortened countdown"):
		return
	if not await _until(func(): return game.run.wave == 2 and game.hp == 70 and game.horde.living == 49 and game.progress.ranks[0] == 1,
			"client sees second wave, seventy health and persistent perks"):
		return
	_mark("next_wave")
	await _until(func(): return _mode() == "offline", "campaign server closed cleanly")

func _endless_host() -> void:
	if not _check(net.host(port) == OK, "endless host started"):
		return
	_mark("host_ready")
	if not await _until(func(): return net.has_guest(), "endless guest joined"):
		return
	_check(game.endless and not game.run_enabled and game.horde.positions.size() == 500 and game.horde.living == 500,
		"endless host fills the 500 cap")
	_check(net.partner.endless and is_equal_approx(net.partner.combat.reach_scale, game.combat.reach_scale)
		and game.combat.reach_scale > 1.5, "guest actor shares the endless reach")
	net.partner.ground = Vector3.RIGHT * 9.0
	game.ground = Vector3.LEFT * 9.0
	_place_target(net.partner.ground + FORWARD * 2.0)
	var living: int = game.horde.living
	_mark("fighters_ready")
	if not await _until(func(): return game.horde.living < living, "guest kills in endless on the host"):
		return
	var clock: float = game.run.remaining
	if not await _until(func(): return game.run.remaining > clock + 0.05, "endless clock advances on the host"):
		return
	if not await _until(func(): return _has("client_done"), "endless client saw the kill and the clock"):
		return
	net.leave()

func _endless_client() -> void:
	if not await _until(func(): return _has("host_ready"), "endless host ready"):
		return
	net.join("127.0.0.1", port)
	if not await _until(func(): return _mode() == "client" and _has("fighters_ready"), "endless client ready"):
		return
	_check(game.endless and not game.run_enabled and game.horde.positions.size() == 500,
		"client mirrors the endless mode")
	_action(1)
	if not await _until(func(): return game.combat.total > 0, "client sees its own endless kill"):
		return
	if not await _until(func(): return game.run.remaining > 0.05, "client sees the survival clock"):
		return
	_mark("client_done")
	await _until(func(): return _mode() == "offline", "endless server closed cleanly")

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
