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
# Рывок: короткий, но читаемый; скорость плавно затухает, в начале короткая защита.
const DASH_SPEED := 18.0
const DASH_END_SPEED := 6.0
const DASH_TIME := 0.50
const DASH_CD := 0.80
const DASH_CARRY_SPEED := 6.0
const DASH_CARRY_BRAKE := 70.0
const DASH_GUARD := 0.26
const JUMP_SPEED := 10.6
const GRAVITY := 27.0
const JUMP_CD := 1.05
const SLAM_SPEED := 21.0
const SLAM_RADIUS := 5.4
# Вихрь: кольцо эффекта и длительность оборота; попадания считает клинок в combat.gd.
const RING_RADIUS := 2.2
const SPIN_TIME := 0.43
const RING_CD := 3.3

# Полуэллипс волны и следа: боковой радиус и растяжение вперёд. Сам клинок
# бьёт по запечённым позам из assets/KatanaMoves.bin и в этих метрах не нуждается.
const ANGLE := 170.0
const REACH := 1.42
const STRETCH := 1.4
# Мгновенный взмах: широкий конус перед героем по направлению курсора.
const SWING_RADIUS := 2.86
const SWING_ARC := 100.0
const SWING_TIME := 0.32
const SWING_CD := 0.32
const INPUT_BUFFER := 0.085
const WAVE_RADIUS := 11.5
const WAVE_TIME := 0.38
const BLAST_RADIUS := 2.25
const BLAST_DELAY := 0.135
const GENERATIONS := 2
const SHAKE := 0.105
const START_EMPOWERED := false

# Бесконечный режим «Мясорубка»: орда всегда на кэпе, третий взмах — взрывная волна.
const ENDLESS_CAP := 500
const ENDLESS_ENEMY_SPEED := 4.4
const ENDLESS_ARMOR_INTERVAL := 4
const ENDLESS_REACH := 2.0
const ENDLESS_FINISHER_RANK := 3
const ENDLESS_RESPAWN_TIME := 0.8
const ENDLESS_RESPAWN_JITTER := 0.5
const ENDLESS_RESPAWN_MIN := 0.70
const ENDLESS_RESPAWN_MAX := 0.95

static func reach_scale(angle: float) -> float:
	return 1.0 / Vector2(sin(angle), cos(angle) / STRETCH).length()

static func ellipse_distance(v: Vector3, forward: Vector3) -> float:
	return Vector2(v.dot(forward.cross(Vector3.UP)), v.dot(forward) / STRETCH).length()


# Trajectory of the katana trail relative to the hit sweep. Shared by the client
# renderer and the baked frames in assets/KatanaMoves.bin. Keep the centre at half time.
static func cut_phase(index: int, t: float) -> float:
	const WEIGHTS := [0.52, 0.68, 0.80]
	return lerpf(t, smoothstep(0.0, 1.0, t), WEIGHTS[index])

static func cut_height(index: int, p: float) -> float:
	match index:
		0: return 0.48 + 1.69 * p + 0.28 * sin(PI * p)
		1: return 2.46 - 2.13 * p - 0.17 * sin(PI * p)
		_: return 0.20 + 1.19 * smoothstep(0.0, 0.52, p)
