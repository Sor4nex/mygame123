extends Camera3D

const Land := preload("res://scripts/terrain.gd")

var yaw := 0.0
var tilt := 51.0
var distance := 18.3
var rotating := false
var cursor := Vector2.ZERO
var shake: float:
	get:
		return _shake
	set(value):
		_shake = maxf(0.0, value)
		if _shake == 0.0:
			_kick = Vector3.ZERO
			_kick_age = 0.0
			h_offset = 0.0
			v_offset = 0.0
var target := Vector3.ZERO
var _shake := 0.0
var _kick := Vector3.ZERO
var _kick_age := 0.0

func setup() -> void:
	fov = 52.0
	current = true
	near = 0.12
	far = 180.0
	follow(Vector3.ZERO, 0.0)

func orbit(active: bool) -> void:
	if active == rotating:
		return
	rotating = active
	if active:
		cursor = get_viewport().get_mouse_position()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().warp_mouse(cursor)

func drag(motion: Vector2) -> void:
	yaw -= motion.x * 0.005
	tilt = clampf(tilt + motion.y * 0.19, 20.0, 79.0)

func move_direction(axes: Vector2) -> Vector3:
	return Vector3(axes.x, 0, axes.y).limit_length(1.0).rotated(Vector3.UP, yaw)

func kick(direction: Vector3, strength: float) -> void:
	var recoil := direction.normalized() * strength
	_kick = (_kick * _kick_envelope() + recoil).limit_length(0.14)
	_kick_age = 0.0

func _kick_envelope() -> float:
	return exp(-32.0 * _kick_age) * cos(36.0 * _kick_age)

func follow(at: Vector3, dt: float) -> void:
	var y := maxf(at.y, Land.elevation(at)) + 0.8
	target = Vector3(at.x, lerpf(target.y, y, 1.0 - exp(-dt * 14)) if dt > 0 else y, at.z)
	var a := deg_to_rad(tilt)
	position = target + Vector3(0, sin(a), cos(a)).rotated(Vector3.UP, yaw) * distance
	look_at(target)
	_shake = maxf(0.0, _shake - dt * 0.88)
	var recoil := global_basis.inverse() * _kick * _kick_envelope()
	h_offset = recoil.x + randf_range(-_shake, _shake)
	v_offset = recoil.y + randf_range(-_shake, _shake) * 0.65
	_kick_age += dt
	if _kick_age >= 0.18:
		_kick = Vector3.ZERO

func direction(at: Vector3, pixel: Vector2, fallback: Vector3) -> Vector3:
	if rotating:
		return fallback
	var ray := project_ray_normal(pixel)
	# Perspective aim uses the unshaken camera position.
	var origin := global_position
	var point := Land.cursor(origin, ray)
	point.y = 0
	var diff := point - at
	return diff.normalized() if diff.length_squared() > 0.04 else fallback
