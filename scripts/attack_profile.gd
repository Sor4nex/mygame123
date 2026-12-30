extends RefCounted

## Per-actor attack profile factory. One resolved attack defines the damage,
## reach, angle and knockback (and implicitly the availability) of the starter
## campaign swordsman versus the legacy training / endless / sandbox baseline.
## combat.gd exposes these through blade_radius() and blade_arc() so the cone,
## the finisher geometry and the slash FX all share the same effective values.

const T := preload("res://scripts/tuning.gd")

class Profile:
	var radius := 2.86
	var arc := 100.0
	var damage: Array[int] = [115, 115, 115]
	var push: Array[float] = [1.85, 1.85, 1.85]
	var power_damage := 170
	var power_push := 2.5


# Legacy: the exact baseline already shipped for training, endless and sandbox.
static func make_legacy() -> Profile:
	var profile := Profile.new()
	profile.radius = T.SWING_RADIUS
	profile.arc = T.SWING_ARC
	profile.damage = [T.SWORD_DAMAGE, T.SWORD_DAMAGE, T.SWORD_DAMAGE]
	profile.push = [T.SWORD_PUSH, T.SWORD_PUSH, T.SWORD_PUSH]
	profile.power_damage = T.POWER_DAMAGE
	profile.power_push = T.POWER_PUSH
	return profile


# Starter swordsman for the campaign: a shorter 1.9 m / 90 degree cone with a
# 28 / 32 / 45 combo and a light 0.10 / 0.12 / 1.30 knockback.
static func make_starter() -> Profile:
	var profile := Profile.new()
	profile.radius = 1.9
	profile.arc = 90.0
	profile.damage = [28, 32, 45]
	profile.push = [0.10, 0.12, 1.30]
	profile.power_damage = T.POWER_DAMAGE
	profile.power_push = T.POWER_PUSH
	return profile
