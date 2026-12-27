extends Camera3D

var yaw := 0.0
var tilt := 51.0
var distance := 18.3
var rotating := false
var cursor := Vector2.ZERO
var shake := 0.0
var target := Vector3.ZERO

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

func follow(at: Vector3, dt: float) -> void:
	target = at + Vector3.UP * 0.8
	var a := deg_to_rad(tilt)
	position = target + Vector3(0, sin(a), cos(a)).rotated(Vector3.UP, yaw) * distance
	look_at(target)
	shake = maxf(0, shake - dt * 0.88)
	h_offset = randf_range(-shake, shake)
	v_offset = randf_range(-shake, shake) * 0.65

func direction(at: Vector3, pixel: Vector2, fallback: Vector3) -> Vector3:
	if rotating:
		return fallback
	var ray := project_ray_normal(pixel)
	var origin := project_ray_origin(pixel)
	var point := origin + ray * (origin.y / maxf(0.001, -ray.y))
	point.y = 0
	var diff := point - at
	return diff.normalized() if diff.length_squared() > 0.04 else fallback
