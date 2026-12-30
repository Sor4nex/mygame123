extends RefCounted

## Pure tuning helpers for the standalone dojo. No state, no engine references.

const SPEC_BLADE := 0
const SPEC_DUELIST := 1
const SPEC_RUSH := 2
const SPEC_SHADOW := 3

const SK_SPLIT := 0
const SK_WIDE := 1
const SK_BLEED := 2
const SK_EXECUTE := 3
const SK_FIRE := 4
const SK_GRAVITY := 5
const SK_ECHO := 6
const SK_DELAYED := 7

const WAVE_PCT: Array[float] = [0.20, 0.40, 0.70, 1.00]
const WAVE_CAP: Array[int] = [1, 3, -1, -1]
const WAVE_WIDTH: Array[float] = [1.10, 1.70, 2.50, 3.40]
const WAVE_TRAVEL := 9.0
const WAVE_TIME := 0.38
const WAVE_SIDE_PCT := 0.40
const WAVE_SIDE_ANGLE_DEG := 32.0
const WAVE_SIDE_WIDTH_MULT := 0.90

const SPLIT_PCT_BASE := 0.20
const SPLIT_PCT_STEP := 0.10
const SPLIT_RADIUS := 2.0
const SPLIT_RADIUS_BIG := 3.0
const SPLIT_BIG_RANK := 5

const BLEED_PCT_BASE := 0.10
const BLEED_PCT_STEP := 0.05
const BLEED_MAX_STACKS := 3
const BLEED_TIME := 3.0
const BLEED_TICK := 1.0

const EXECUTE_BASE := 0.15
const EXECUTE_STEP := 0.05
const EXECUTE_CAP := 0.40
const EXECUTE_STACK_BONUS := 0.04
const EXECUTE_ELITE_BASE := 0.25
const EXECUTE_ELITE_STEP := 0.10

const FIRE_PCT_BASE := 0.25
const FIRE_PCT_STEP := 0.10
const FIRE_LIFE := 3.0
const FIRE_LIFE_RUSH := 5.0
const FIRE_RADIUS := 0.75

const GRAVITY_RADIUS_BASE := 4.0
const GRAVITY_RADIUS_STEP := 0.5
const GRAVITY_IMPULSE_MULT := 1.5
const GRAVITY_HEAVY_MULT := 0.35

const ECHO_PCT_BASE := 0.30
const ECHO_PCT_STEP := 0.10
const ECHO_DELAY := 0.6

const DELAYED_PCT_BASE := 0.80
const DELAYED_PCT_STEP := 0.20
const DELAYED_RADIUS := 3.0
const DELAYED_DELAY := 1.0

const DASH_PCT := 0.70
const IMPULSE_SLAM_MULT := 1.5

const SHADOW_PCT := 0.25
const SHADOW_DELAY := 0.5
const SHADOW_LIFE := 3.0

const DUELIST_FOCUS_STEP := 0.20
const DUELIST_FOCUS_CAP := 5
const DUELIST_FOCUS_TIMEOUT := 2.0
const DUELIST_BLEED_STEP := 0.20


static func wave_tier(level: int) -> int:
	if level >= 10:
		return 3
	if level >= 7:
		return 2
	if level >= 4:
		return 1
	if level >= 2:
		return 0
	return -1


static func wave_pct(tier: int) -> float:
	return float(WAVE_PCT[clampi(tier, 0, WAVE_PCT.size() - 1)])


static func wave_cap(tier: int) -> int:
	return int(WAVE_CAP[clampi(tier, 0, WAVE_CAP.size() - 1)])


static func wave_width(tier: int) -> float:
	return float(WAVE_WIDTH[clampi(tier, 0, WAVE_WIDTH.size() - 1)])


static func wide_mult(rank: int) -> float:
	return 1.0 + 0.10 * float(maxi(0, rank))


static func split_pct(rank: int) -> float:
	if rank <= 0:
		return 0.0
	return SPLIT_PCT_BASE + SPLIT_PCT_STEP * float(rank - 1)


static func split_radius(rank: int) -> float:
	return SPLIT_RADIUS_BIG if rank >= SPLIT_BIG_RANK else SPLIT_RADIUS


static func bleed_pct(rank: int) -> float:
	if rank <= 0:
		return 0.0
	return BLEED_PCT_BASE + BLEED_PCT_STEP * float(rank - 1)


static func execute_threshold(rank: int, focus_stacks: int) -> float:
	if rank <= 0:
		return 0.0
	var threshold: float = minf(EXECUTE_CAP, EXECUTE_BASE + EXECUTE_STEP * float(rank - 1))
	return threshold + EXECUTE_STACK_BONUS * float(maxi(0, focus_stacks))


static func execute_elite_pct(rank: int, focus_stacks: int) -> float:
	if rank <= 0:
		return 0.0
	return EXECUTE_ELITE_BASE + EXECUTE_ELITE_STEP * float(rank - 1) + EXECUTE_STACK_BONUS * float(maxi(0, focus_stacks))


static func fire_pct(rank: int) -> float:
	if rank <= 0:
		return 0.0
	return FIRE_PCT_BASE + FIRE_PCT_STEP * float(rank - 1)


static func fire_life(rush_hit: bool) -> float:
	return FIRE_LIFE_RUSH if rush_hit else FIRE_LIFE


static func gravity_radius(rank: int) -> float:
	if rank <= 0:
		return 0.0
	return GRAVITY_RADIUS_BASE + GRAVITY_RADIUS_STEP * float(rank - 1)


static func echo_pct(rank: int) -> float:
	if rank <= 0:
		return 0.0
	return ECHO_PCT_BASE + ECHO_PCT_STEP * float(rank - 1)


static func delayed_pct(rank: int) -> float:
	if rank <= 0:
		return 0.0
	return DELAYED_PCT_BASE + DELAYED_PCT_STEP * float(rank - 1)
