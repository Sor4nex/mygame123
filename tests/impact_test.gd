extends SceneTree

const Game := preload("res://main.tscn")
const View := preload("res://scripts/hero_view.gd")
const Land := preload("res://scripts/terrain.gd")
const DT := 1.0 / 60.0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := Game.instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.audio.muted = true
	var fx = game.fx
	var absorbed: Array[Node3D] = []
	fx.absorbed.connect(func(view): absorbed.append(view))
	game.horde.setup(4, 24.0, 0.0, 12)
	# Within the baked combo-0 sweep (~2.2 m forward); the heavy at index 3 is the farthest.
	for i in 4:
		game.horde.set_pose(i, Vector3(0, 0, -1.0 - i * 0.3))
	game.aim = Vector3.FORWARD
	game.attack(false)
	for tick in 10:
		game.simulate(DT, Vector3.ZERO)
		game._show_hero(DT, false)
	_check(game.combat.total == 3 and game.progress.xp == 3 and game.horde.health[3] == 105,
		"Solo XP is immediate and excludes damaged armor")
	_check(fx._souls.size() == 6 and fx._blood.count > 0 and fx._gibs.count > 0, "One pair of souls per kill and physical debris")
	_check(is_equal_approx(game.rig._kick.length(), 0.076), "A crowd hit triggers just one directional kick")
	for tick in 58:
		game.hero.position += Vector3.RIGHT * 0.09
		fx.step(DT)
	_check(absorbed.size() == 6 and absorbed.all(func(view): return view == game.hero), "Moving hero absorbs each soul once")
	_check(game.progress.xp == 3 and fx._stains.count > 0, "Spatter lingers without awarding XP again")
	for tick in 180:
		fx.step(DT)
	_check(fx._souls.is_empty() and fx._wisps.visible_instance_count == 0 and fx._blood.count == 0 and fx._stains.count == 0 and fx._gibs.count == 0, "All transient effects expire")
	var net = game.net
	net.mode = "client"
	net._remote_view = View.new()
	net.add_child(net._remote_view)
	net._remote_view.setup()
	for guest_slot in [false, true]:
		game.rig.shake = 0.0
		absorbed.clear()
		# Two kills in one snapshot, one from each player. Guest killed an armored enemy.
		net._fx_packet(net._epoch, guest_slot, PackedFloat32Array([
			3, 0, 0, -2, 0, -1, 0, -3, 2, 0, -2, 0, -1, 2,
			9, 0, 0, 0, 1, 0, 0.08, -9, 0, 0, 0, -1, 0, 0.08,
		]))
		_check(signf(game.rig._kick.x) == (-1 if guest_slot else 1), "Only local contacts shake this camera")
		for tick in 75:
			fx.step(DT)
		_check(absorbed.count(game.hero) == (3 if guest_slot else 2) and absorbed.size() == 5,
			"Both network slots receive their own souls")
	_check(not game.combat._clear_path(Vector3(-2.5, 0, 6), Vector3(2.5, 0, 6)), "No sword hit through both sides of a ramp")
	for p: Vector3 in [Vector3(1,0,2), Vector3(0,0,8), Vector3(7,0,7)]:
		var target := Land.surface(p)
		var origin := target + Vector3(0.5, 9.0, 2.0)
		_check(Land.cursor(origin, (target-origin).normalized()).distance_to(target) < 0.005, "Mouse ray meets terrain at %s" % target)
	game.free()
	quit(1 if failed else 0)

func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		failed += 1
