extends SceneTree

const Hero := preload("res://scripts/hero_view.gd")
const STEP := 1.0 / 60.0
const Motion := preload("res://scripts/katana_motion.gd")

var _hero: Node3D
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_hero = Hero.new()
	root.add_child(_hero)
	_hero.setup()
	_test_combo_arcs()
	_test_network_phases()
	_test_turn_and_dash()
	_test_spin_and_reset()
	_hero.free()
	quit(0 if _failures == 0 else 1)


func _test_combo_arcs() -> void:
	for index in 3:
		_hero.pose(0.0, false, false, -1.0, false, false)
		_hero.combo = index
		_hero.reach_scale = 1.3
		# The trail is recorded during the active blade frames FIRST..LAST of each baked move.
		for phase in [0.36, 0.52, 0.7]:
			_hero.pose(STEP, false, false, phase, false, false)
			_check(_head().distance_to(_hero._weapon.to_global(Motion.Sword.point(1.0, _hero.reach_scale))) < 0.001,
				"combo %d trail reaches visible blade tip at phase %.2f" % [index, phase])
		var points: Array = _hero._trail_points
		var first: Vector3 = points[0].tip
		var last: Vector3 = points[-1].tip
		_check(last.x < first.x if index == 1 else last.x > first.x, "combo direction %d" % index)
		_check((points[-1].accent > 0.0) == (index == 2), "finisher color is stored with the stroke")


func _test_network_phases() -> void:
	_hero.pose(0.0, false, false, -1.0, false, false)
	_hero.combo = 0
	_hero.pose(STEP, false, false, 0.32, false, false)
	for repeat in 2:
		_hero.pose(STEP, false, false, 0.32, false, false)
	_hero.pose(STEP, false, false, 0.57, false, false)
	var count: int = _hero._trail_points.size()
	var timestamp: float = _hero._trail_points[-1].time
	_check(count >= 8, "20 Hz snapshot fills the intervening arc")
	var first_tip: Vector3 = _hero._trail_points[0].tip
	for repeat in 2:
		_hero.position.x += 0.06
		_hero.pose(STEP, false, false, 0.57, false, false)
	_check(count == _hero._trail_points.size() and timestamp == _hero._trail_points[-1].time,
		"repeated snapshot phases neither add triangles nor refresh their timestamp")
	_check(first_tip.is_equal_approx(_hero._trail_points[0].tip)
		and _head().distance_to(_hero._weapon.to_global(Motion.Sword.point(1.0, _hero.reach_scale))) < 0.001,
		"network movement leaves the arc in world space while the head follows the tip")


func _test_turn_and_dash() -> void:
	var head := _head()
	_hero.position += Vector3(3.0, 0.0, 1.0)
	_hero.rotation.y += PI / 2.0
	_hero.pose(STEP, true, false, -1.0, true, false, -1.0, true)
	_check(_hero._trail.visible and _hero._trail.global_transform.is_equal_approx(Transform3D.IDENTITY)
		and _head().is_equal_approx(head), "dashing and turning leave a visible world-space stroke")
	for frame in 9:
		_hero.pose(STEP, false, false, -1.0, false, false)
	_check(not _hero._trail.visible and _hero._trail_points.is_empty(), "slash expires after 0.14 s")


func _test_spin_and_reset() -> void:
	_hero.pose(STEP, false, false, -1.0, false, false, 0.0)
	_hero.pose(STEP, false, false, -1.0, false, false, 0.28)
	_check(_hero._trail.visible and _head().distance_to(_hero._weapon.to_global(Motion.Sword.point(1.0, _hero.reach_scale))) < 0.001,
		"spin produces a ribbon that ends at the blade")
	var stroke: int = _hero._trail_points[-1].stroke
	_hero.pose(STEP, false, false, 0.36, false, false)
	_check(_hero._trail_points[-1].stroke != stroke, "a swing after a spin starts a separate ribbon")
	_hero.pose(0.0, false, false, -1.0, false, false)
	_check(not _hero._trail.visible and _hero._trail_points.is_empty(), "pose reset clears the trail")


func _head() -> Vector3:
	return _hero._trail_points[-1].tip


func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		_failures += 1
