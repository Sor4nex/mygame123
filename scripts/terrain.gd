extends RefCounted

# XZ stays planar in the simulation and on the wire. Heights are shared by both peers.
const TOP := 1.5
const RIM := 5.4
const HALF := RIM * (sqrt(2.0) - 1.0)
const FOOT := RIM + 5.0
const SLOPE := TOP / (FOOT - RIM)
const STEP := 0.075
const _RAMP_APPROACH := FOOT + 0.8
const _SIGNS := [-1.0, 1.0]

static func elevation(p: Vector3) -> float:
	var x := absf(p.x)
	var z := absf(p.z)
	var along := maxf(x, z)
	if along >= FOOT:
		return 0.0
	if minf(x, z) <= HALF:
		return minf(TOP, (FOOT - along) * SLOPE)
	return TOP if x + z <= RIM + HALF else 0.0

static func surface(p: Vector3) -> Vector3:
	return Vector3(p.x, elevation(p), p.z)

static func can_enter(p: Vector3, dest: Vector3, lift: float) -> bool:
	var allowed := lift + STEP
	if allowed >= TOP or maxf(absf(p.x), absf(dest.x)) <= HALF or maxf(absf(p.z), absf(dest.z)) <= HALF:
		return true
	# Check the actual upward crossings. A step can enter and leave a ramp
	# between its endpoints, and each retaining wall gets lower at the foot.
	var corner := RIM + HALF
	for sx: float in _SIGNS:
		var from_x := p.x * sx
		var to_x := dest.x * sx
		if from_x > HALF and to_x <= HALF:
			var z := absf(lerpf(p.z, dest.z, (from_x - HALF) / (from_x - to_x)))
			if z >= RIM and (FOOT - z) * SLOPE > allowed:
				return false
		for sz: float in _SIGNS:
			var from_plane := from_x + p.z * sz
			var to_plane := to_x + dest.z * sz
			if from_plane > corner and to_plane <= corner:
				var x := lerpf(from_x, to_x, (from_plane - corner) / (from_plane - to_plane))
				if x > HALF and x < RIM:
					return false
	for sz: float in _SIGNS:
		var from_z := p.z * sz
		var to_z := dest.z * sz
		if from_z > HALF and to_z <= HALF:
			var x := absf(lerpf(p.x, dest.x, (from_z - HALF) / (from_z - to_z)))
			if x >= RIM and (FOOT - x) * SLOPE > allowed:
				return false
	return true

static func slide(p: Vector3, dest: Vector3, lift := 0.0) -> Vector3:
	if can_enter(p, dest, lift):
		return dest
	# Clip the inward component but keep movement along the wall.
	var n := Vector3(signf(p.x), 0, signf(p.z)).normalized()
	if absf(p.x) > RIM:
		n = Vector3.BACK
	elif absf(p.z) > RIM:
		n = Vector3.RIGHT
	var tangent := p + (dest - p).slide(n)
	return tangent if can_enter(p, tangent, lift) else p

static func pursuit(p: Vector3, hero: Vector3) -> Vector3:
	if can_enter(p, hero, 0.0):
		return hero
	if elevation(p) > 0.0:
		return Vector3.ZERO
	var along_x := absf(p.x) >= absf(p.z)
	var axis := Vector3(signf(p.x), 0, 0) if along_x else Vector3(0, 0, signf(p.z))
	var side := p - axis * p.dot(axis)
	if side.length_squared() <= (HALF - 0.6) * (HALF - 0.6):
		return Vector3.ZERO
	# Head outside the retaining wall before turning into the ramp.
	var approach := axis * _RAMP_APPROACH
	if can_enter(p, approach, 0.0):
		return approach
	return approach + side

# Intersect the actual upper surface, including the vertical lips at grazing angles.
static func cursor(origin: Vector3, ray: Vector3) -> Vector3:
	var down := maxf(0.001, -ray.y)
	var floor_point := origin + ray * (origin.y / down)
	if ray.y >= 0:
		return floor_point
	var start := origin + ray * (maxf(0, origin.y - TOP) / down)
	var prev := start
	for i in 33:
		var point := start.lerp(floor_point, i / 32.0)
		if point.y <= elevation(point) + 0.0001:
			for j in 9:
				var mid := prev.lerp(point, 0.5)
				if mid.y > elevation(mid):
					prev = mid
				else:
					point = mid
			return point
		prev = point
	return floor_point
