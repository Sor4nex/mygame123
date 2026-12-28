extends SceneTree

var game
var slot := 1
var port := 24750

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.trim_prefix("--port="))
		if arg == "--second":
			slot = 2
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game._test = true
	game.audio.muted = true
	if game.net.join("127.0.0.1", port) != OK:
		fail("join returned an error")
		return
	if not await until(func(): return game.net.mode == "client" and not game.net.teammate().is_empty()):
		fail("two players did not receive each other's snapshots")
		return
	print("PASS slot ", slot, " received both players")
	var start: float = game.ground.x
	for sample in 12:
		var move := Vector3.RIGHT if slot == 1 else Vector3.LEFT
		game.net.send_input(move, Vector3.FORWARD)
		await create_timer(0.055).timeout
	if absf(game.ground.x - start) < 0.8:
		fail("server did not move local player: %.2f -> %.2f" % [start, game.ground.x])
		return
	print("PASS slot ", slot, " local movement is authoritative")
	game.net.local_actions(2, Vector3.FORWARD, Vector3.ZERO)
	if not await until(func(): return game.combat.ring_cd > 0):
		fail("circle did not reach server")
		return
	print("PASS slot ", slot, " server accepted battle input")
	if slot == 1:
		await create_timer(0.6).timeout
		game.net.leave()
	else:
		if not await until(func(): return game.net.mode == "client" and not game.net._own_state.is_empty() and game.net._host_state[9] < 0):
			fail("remaining player did not keep its session")
			return
		print("PASS remaining player kept the session")
		start = game.ground.x
		for sample in 9:
			game.net.send_input(Vector3.RIGHT, Vector3.FORWARD)
			await create_timer(0.055).timeout
		if game.ground.x < start + 0.65:
			fail("remaining player cannot control its new slot: %.2f -> %.2f" % [start, game.ground.x])
			return
		print("PASS remaining player can control new slot")
		game.net.leave()
	quit()

func until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 7000
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await create_timer(0.035).timeout
	return false

func fail(message: String) -> void:
	push_error(message)
	quit(1)
