extends SceneTree

const Game := preload("res://main.tscn")
const Sword := preload("res://lab/katana.gd")
const STEP := 1.0 / 60.0
const PHASE := 0.5
const EPS := 0.001

var _failures: int = 0
var _game: Variant


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.instantiate()
	root.add_child(_game)
	_game.set_physics_process(false)
	_game.audio.muted = true
	_test_wide()
	_game.free()
	quit(0 if _failures == 0 else 1)


func _test_wide() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_check("--dojo" in args, "runs with --dojo")
	_check(_game.lab != null and _game.builds == null and _game.showcase != null,
		"real game creates standalone dojo mode")
	var lab: Variant = _game.lab
	if lab == null:
		return
	lab.choose_spec(0)
	lab.menu = ""
	lab.ranks[1] = 0
	var narrow: Dictionary = _sample_fixed()
	lab.ranks[1] = 1
	var wide: Dictionary = _sample_fixed()
	lab.ranks[1] = 2
	var wider: Dictionary = _sample_fixed()

	_check(bool(narrow["ok"]) and bool(wide["ok"]) and bool(wider["ok"]),
		"fixed phase records a trail for every wide rank")
	if not (bool(narrow["ok"]) and bool(wide["ok"]) and bool(wider["ok"])):
		return
	_check(bool(narrow["visible"]) and bool(wide["visible"]) and bool(wider["visible"]),
		"wide trail mesh stays visible")
	_same_physical(narrow, wide, "rank 1")
	_same_physical(narrow, wider, "rank 2")

	var narrow_reach: float = float(narrow["reach"])
	var wide_reach: float = float(wide["reach"])
	var wider_reach: float = float(wider["reach"])
	_check(is_equal_approx(narrow_reach, 1.0) and is_equal_approx(wide_reach, 1.0)
		and is_equal_approx(wider_reach, 1.0),
		"dojo keeps physical sword reach_scale at 1.0 for every wide rank")
	_check(float(narrow["tip_error"]) < EPS and float(wide["tip_error"]) < EPS
		and float(wider["tip_error"]) < EPS,
		"trail head still ends at the actual sword tip")

	var narrow_radius: float = float(narrow["dojo_radius"])
	var wide_radius: float = float(wide["dojo_radius"])
	var wider_radius: float = float(wider["dojo_radius"])
	_check(is_equal_approx(narrow_radius, float(narrow["blade_radius"]))
		and is_equal_approx(wide_radius, float(wide["blade_radius"]))
		and is_equal_approx(wider_radius, float(wider["blade_radius"])),
		"game hands the dojo blade radius to the hero")
	_check(_near(narrow_radius, 2.45) and _near(wide_radius, 2.45 * 1.15)
		and _near(wider_radius, 2.45 * 1.25),
		"stage 0 wide ranks set 2.45, 2.8175 and 3.0625 trail reach")

	var narrow_extent: float = float(narrow["outer_radius"])
	var wide_extent: float = float(wide["outer_radius"])
	var wider_extent: float = float(wider["outer_radius"])
	_check(_near(narrow_extent, narrow_radius) and _near(wide_extent, wide_radius)
		and _near(wider_extent, wider_radius),
		"trail geometry extends to the dojo hit distance at every rank")
	_check(wide_extent > narrow_extent + 0.3 and wider_extent > wide_extent + 0.2,
		"wide ranks visibly extend the trail without changing the sword")
	_check(wide_extent > float(wide["tip_radius"]) + 0.5
		and wider_extent > float(wider["tip_radius"]) + 0.5,
		"energy trail reaches well beyond the physical blade")
	_check(bool(narrow["monotonic"]) and bool(wide["monotonic"]) and bool(wider["monotonic"]),
		"extended trail samples never invert inside the actual tip")


func _same_physical(reference: Dictionary, changed: Dictionary, label: String) -> void:
	var ref_size: Vector3 = reference["mesh_aabb_size"]
	var changed_size: Vector3 = changed["mesh_aabb_size"]
	var ref_mesh: Transform3D = reference["katana_transform"]
	var changed_mesh: Transform3D = changed["katana_transform"]
	var ref_weapon: Transform3D = reference["weapon_transform"]
	var changed_weapon: Transform3D = changed["weapon_transform"]
	var ref_grip: Vector3 = reference["grip"]
	var changed_grip: Vector3 = changed["grip"]
	var ref_tip: Vector3 = reference["tip"]
	var changed_tip: Vector3 = changed["tip"]
	_check(ref_size.is_equal_approx(changed_size) and ref_mesh.is_equal_approx(changed_mesh)
		and ref_weapon.is_equal_approx(changed_weapon),
		"%s leaves sword mesh size and pose unchanged" % label)
	_check(ref_grip.is_equal_approx(changed_grip)
		and ref_tip.distance_to(changed_tip) < EPS,
		"%s keeps the fixed-phase grip and physical tip unchanged" % label)


func _sample_fixed() -> Dictionary:
	_game.reset()
	_game.ground = Vector3(0.7, 0.0, -0.4)
	_game.aim = Vector3.RIGHT
	var combat: Variant = _game.combat
	combat.combo = 0
	combat.style = 0
	combat.spinning = false
	combat.charged = false
	combat.facing = Vector3.RIGHT
	_game._show_hero(0.0, false)
	combat.swing = PHASE
	_game._show_hero(STEP, false)
	var hero: Node3D = _game.hero
	var points: Array = hero._trail_points
	var visible: bool = hero._trail.visible
	if points.is_empty():
		return {"ok": false}
	var last: Variant = points[points.size() - 1]
	var tip: Vector3 = last.tip
	var outer: Vector3 = last.outer
	var origin: Vector3 = hero.global_position
	var max_outer: float = 0.0
	var max_tip: float = 0.0
	var monotonic: bool = true
	for i in points.size():
		var point: Variant = points[i]
		var sample_tip: Vector3 = point.tip
		var sample_outer: Vector3 = point.outer
		var tip_radius: float = Vector2(sample_tip.x - origin.x, sample_tip.z - origin.z).length()
		var outer_radius: float = Vector2(sample_outer.x - origin.x, sample_outer.z - origin.z).length()
		max_tip = maxf(max_tip, tip_radius)
		max_outer = maxf(max_outer, outer_radius)
		if outer_radius + 0.0001 < tip_radius:
			monotonic = false
	var katana: MeshInstance3D = hero._katana
	var mesh: Mesh = katana.mesh
	var bounds: AABB = mesh.get_aabb()
	var weapon: Node3D = hero._weapon
	var reach: float = hero.reach_scale
	var weapon_tip: Vector3 = weapon.to_global(Sword.point(1.0, reach))
	return {
		"ok": true,
		"visible": visible,
		"points": points.size(),
		"tip": tip,
		"outer": outer,
		"tip_error": weapon_tip.distance_to(tip),
		"tip_radius": max_tip,
		"outer_radius": max_outer,
		"monotonic": monotonic,
		"mesh_aabb_size": bounds.size,
		"katana_transform": katana.transform,
		"weapon_transform": weapon.transform,
		"grip": weapon.position,
		"reach": reach,
		"dojo_radius": hero.dojo_radius,
		"blade_radius": float(combat.blade_radius()),
	}


func _near(value: float, expected: float) -> bool:
	return absf(value - expected) < EPS


func _check(passed: bool, label: String) -> void:
	print("PASS " if passed else "FAIL ", label)
	if not passed:
		_failures += 1
