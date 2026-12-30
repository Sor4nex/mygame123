extends RefCounted

## Three standalone offline demos, exposed as `game.showcase`. The instance
## survives resets; `stage` is set by the integrator before `configure` runs.
## `g` is duck-typed on purpose — there is no dependency on game.gd here.

const T := preload("res://scripts/tuning.gd")
const Horde := preload("res://scripts/horde.gd")
const Progress := preload("res://scripts/run_progress.gd")
const Land := preload("res://scripts/terrain.gd")

var stage := 0

# Stage composition. Reach is in metres; damage scales the campaign profile.
const STAGE_COUNT := [7, 36, 180]
const STAGE_SPEED := [2.0, 2.9, 4.1]
const STAGE_ARMOR := [1000, 5, 4]
const STAGE_SEED := [711, 1331, 2048]
const STAGE_ELITES := [0, 1, 3]
const STAGE_RUNNERS := [0, 6, 24]
const STAGE_REACH := [1.9, 3.1, 5.32]
const STAGE_DAMAGE := [1.0, 1.85, 3.8]
const STAGE_FINISHER := [0, 1, 3]
const STAGE_RESPAWN := [4.0, 4.0, 1.6]
const STAGE_RESPAWN_JITTER := [0.0, 0.15, 0.5]


func configure(g) -> void:
	var s := clampi(stage, 0, STAGE_COUNT.size() - 1)

	# Ranks drive the finisher wave; reach and damage are overridden directly below.
	g.progress.ranks[Progress.REACH] = 0
	g.progress.ranks[Progress.DAMAGE] = 0
	g.progress.ranks[Progress.JUMP] = 0
	g.progress.ranks[Progress.FINISHER] = STAGE_FINISHER[s]
	g._apply_perks()

	# Scale reach and damage from the active campaign profile.
	g.combat.reach_scale = float(STAGE_REACH[s]) / g.combat.profile.radius
	g.combat.damage_scale = float(STAGE_DAMAGE[s])
	# Late stage: the third swing detonates as an explosive wave.
	g.combat.wave_explodes = s == 2

	var h = g.horde
	h.respawn_time = STAGE_RESPAWN[s]
	h.respawn_jitter = STAGE_RESPAWN_JITTER[s]
	h.setup(STAGE_COUNT[s], T.ARENA, STAGE_SPEED[s], STAGE_SEED[s], STAGE_ARMOR[s], true)
	_compose(h)
	h.refresh()


func _compose(h) -> void:
	var s := clampi(stage, 0, 2)
	var count: int = h.positions.size()
	var elites: int = STAGE_ELITES[s]
	var runners: int = STAGE_RUNNERS[s]

	# Elites replace the first armored slots so they keep the armored batch and
	# its heavy behaviour; runners stay in the grunt batch.
	var elite_slots: Array[int] = []
	for i in count:
		if h.heavy[i] != 0 and elite_slots.size() < elites:
			h.set_variant(i, Horde.VARIANT_ELITE)
			elite_slots.append(i)

	# Runners are spread evenly over the remaining grunt slots.
	if runners > 0:
		var grunt_slots: Array[int] = []
		for i in count:
			if h.variant[i] == Horde.VARIANT_GRUNT:
				grunt_slots.append(i)
		for k in runners:
			var idx: int = grunt_slots.size() * (k + 1) / (runners + 1)
			if idx < grunt_slots.size():
				h.set_variant(grunt_slots[idx], Horde.VARIANT_RUNNER)

	# Immediate example near the hero (the origin); the rest stay spread out so
	# the arena does not crowd instantly.
	for k in mini(elites, 3):
		if k < elite_slots.size():
			h.place(elite_slots[k], _elite_spots()[k])
	var grunt_slots: Array[int] = []
	for i in count:
		if h.variant[i] == Horde.VARIANT_GRUNT:
			grunt_slots.append(i)
	var grunt_spots := [
		Vector3(0.0, 0.0, -3.6),
		Vector3(3.89, 0.0, -3.89),
		Vector3(-4.6, 0.0, -4.6),
		Vector3(0.0, 0.0, -8.0),
	]
	for k in mini(grunt_slots.size(), grunt_spots.size()):
		h.place(grunt_slots[k], grunt_spots[k])


func _elite_spots() -> Array:
	if stage == 2:
		return [
			Vector3(-2.05, 0.0, -1.05),
			Vector3(5.2, 0.0, -4.6),
			Vector3(-5.2, 0.0, -4.6),
		]
	return [
		Vector3(0.0, 0.0, -6.5),
		Vector3(5.2, 0.0, -4.6),
		Vector3(-5.2, 0.0, -4.6),
	]


# Called after horde.step: resolve the elite slam impact the horde flagged this
# frame. The ring is locked on the ground, so movement or a dash avoids it.
func step(g, _dt: float, vulnerable: bool) -> void:
	var h = g.horde
	for i in h.positions.size():
		if not h.slam_hit_at(i):
			continue
		if not vulnerable:
			continue
		if g.ground.distance_to(h.slam_position(i)) <= Horde.SLAM_RADIUS:
			g._apply_damage(Horde.SLAM_DAMAGE)


# Projected hazard indicators, drawn from the HUD before its bars.
func draw_hazards(g, canvas: Control) -> void:
	var h = g.horde
	var rig: Camera3D = g.rig
	for i in h.positions.size():
		if h.alive[i] == 0 or not h.is_elite(i):
			continue
		var t: float = h.slam_time(i)
		if t <= 0.0 or t >= Horde.SLAM_WINDUP + Horde.SLAM_RECOVERY:
			continue
		var lock: Vector3 = h.slam_position(i)
		if rig.is_position_behind(lock):
			continue
		var radius: float
		var alpha: float
		if t <= Horde.SLAM_WINDUP:
			var p: float = t / Horde.SLAM_WINDUP
			radius = lerpf(0.3, Horde.SLAM_RADIUS, p * p)
			alpha = 0.30 + 0.52 * p
			_draw_ring(canvas, rig, lock, Horde.SLAM_RADIUS, 0.55, Color(1.0, 0.58, 0.52))
		else:
			radius = Horde.SLAM_RADIUS
			var q: float = (t - Horde.SLAM_WINDUP) / Horde.SLAM_RECOVERY
			alpha = 0.82 * (1.0 - q)
		_draw_ring(canvas, rig, lock, radius, alpha)
		# A bright centre keeps the locked spot readable at a glance.
		canvas.draw_circle(rig.unproject_position(Land.surface(lock)), 4.0, Color(1.0, 0.20, 0.12, alpha * 0.7))


func _draw_ring(canvas: Control, rig: Camera3D, center: Vector3, radius: float, alpha: float, tint: Color = Color(1.0, 0.22, 0.12)) -> void:
	var segments := 44
	var ring := PackedVector2Array()
	for s in segments:
		var a := TAU * float(s) / float(segments)
		ring.append(rig.unproject_position(Land.surface(center + Vector3(cos(a), 0.0, sin(a)) * radius)))
	ring.append(ring[0])
	canvas.draw_polyline(ring, Color(tint.r, tint.g, tint.b, alpha), 2.4, true)
