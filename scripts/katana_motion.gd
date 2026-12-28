extends RefCounted

const Sword := preload("res://lab/katana.gd")
const SPIN := 6
const STEPS := 96
const FIRST := [29,29,21,24,20,23,14]
const LAST := [72,74,78,78,76,78,80]
static var moves: Array = []

static func frames(move: int) -> Array:
	if moves.is_empty():
		var file := FileAccess.open("res://assets/KatanaMoves.bin", FileAccess.READ)
		moves = file.get_var()
	return moves[move]

static func sample(move: int, phase: float, column := 0) -> Transform3D:
	var clip := frames(move)
	var x := clampf(phase,0.0,1.0)*STEPS
	var i := mini(floori(x),STEPS-1)
	var a: Transform3D = clip[i][column]
	return a.interpolate_with(clip[i+1][column],x-i)

# Intersect the actual cutting edge with an upright enemy capsule. Follow the
# blade curvature with two chords. A single whole sweep shares one attack id.
static func touches(blade: Transform3D, enemy: Vector3, height: float, radius: float, reach: float) -> bool:
	var bottom := enemy+Vector3.UP*radius
	var top := enemy+Vector3.UP*(height-radius)
	var a := blade*Sword.point(0,reach)
	var b := blade*Sword.point(0.5,reach)
	var c := blade*Sword.point(1,reach)
	var tolerance := (radius+0.035)*(radius+0.035)
	var pair := Geometry3D.get_closest_points_between_segments(a,b,bottom,top)
	if pair[0].distance_squared_to(pair[1]) <= tolerance:
		return true
	pair = Geometry3D.get_closest_points_between_segments(b,c,bottom,top)
	return pair[0].distance_squared_to(pair[1]) <= tolerance
