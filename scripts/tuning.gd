extends RefCounted

# Все расстояния в метрах, время в секундах.
const COUNTS := [200, 500]
const ARENA := 24.0
const ENEMY_SPEED := 3.65
const GRUNT_HP := 100
const HEAVY_HP := 220
const SWORD_DAMAGE := 115
const POWER_DAMAGE := 170
const BLAST_DAMAGE := 100
const RING_DAMAGE := 135
const SLAM_DAMAGE := 185
const SWORD_PUSH := 1.85
const POWER_PUSH := 2.5
const BLAST_PUSH := 1.8
const RING_PUSH := 3.6
const SLAM_PUSH := 4.2
const SPEED := 8.6
const MOVE_ACCEL := 86.0
const MOVE_BRAKE := 74.0
const HP := 100
const DASH_SPEED := 29.0
const DASH_TIME := 0.16
const DASH_CD := 0.60
const DASH_CARRY_SPEED := 11.0
const DASH_CARRY_BRAKE := 55.0
const JUMP_SPEED := 10.6
const GRAVITY := 27.0
const JUMP_CD := 1.05
const SLAM_SPEED := 21.0
const SLAM_RADIUS := 5.4
const RING_RADIUS := 7.0
const RING_CD := 3.3

const ANGLE := 170.0
const REACH := 4.9
const STRETCH := 1.4
const SWING_TIME := 0.20
const SWING_CD := 0.32
const INPUT_BUFFER := 0.085
const WAVE_RADIUS := 11.5
const WAVE_TIME := 0.38
const BLAST_RADIUS := 2.25
const BLAST_DELAY := 0.135
const GENERATIONS := 2
const SHAKE := 0.105
const START_EMPOWERED := false

static func reach_scale(angle: float) -> float:
	return 1.0 / Vector2(sin(angle), cos(angle) / STRETCH).length()

static func ellipse_distance(v: Vector3, forward: Vector3) -> float:
	return Vector2(v.dot(forward.cross(Vector3.UP)), v.dot(forward) / STRETCH).length()
