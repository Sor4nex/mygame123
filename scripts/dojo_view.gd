extends Node3D

# Transparent violet afterimage for the dojo "shadow" school. A second
# hero_view instance is reused for the whole dojo session; it is only posed
# while battle.shadow_time is alive. Material overrides are local to this copy,
# so the real hero and the shared GLB assets are never modified.

const HeroView := preload("res://scripts/hero_view.gd")
const Land := preload("res://scripts/terrain.gd")

const GHOST_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.61, 0.34, 1.0, 1.0);
uniform float strength = 0.6;

void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float rim = pow(1.0 - facing, 1.55);
	vec3 col = mix(tint.rgb * 0.66, vec3(0.88, 0.74, 1.0), rim * 0.84);
	col += vec3(0.10, 0.03, 0.22) * rim;
	ALBEDO = col;
	ALPHA = clamp(strength * (0.30 + rim * 0.78), 0.0, 0.92);
}
"""

var _game: Node3D = null
var _hero: HeroView = null
var _ghost: ShaderMaterial = null
var _hero_ready: bool = false
var _was_active: bool = false


func _ready() -> void:
	visible = false
	set_process(true)


func bind(game: Node3D) -> void:
	if game == null:
		return
	if _game == game and _hero_ready:
		return
	_game = game
	_ensure_hero()


func _ensure_hero() -> void:
	if _hero_ready:
		return
	_hero_ready = true
	_ghost = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = GHOST_SHADER
	_ghost.shader = shader
	_ghost.render_priority = 2
	_hero = HeroView.new()
	_hero.name = "ShadowHero"
	add_child(_hero)
	_hero.setup()
	_apply_override(_hero)
	visible = false


func _apply_override(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh: MeshInstance3D = node as MeshInstance3D
		mesh.material_override = _ghost
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_apply_override(child)


func _process(delta: float) -> void:
	if _game == null or not is_instance_valid(_game):
		_deactivate()
		return
	if _hero == null or not _hero_ready:
		_ensure_hero()
	if not ("lab" in _game):
		_deactivate()
		return
	var lab: Variant = _game.get("lab")
	if lab == null:
		_deactivate()
		return
	var menu: String = String(lab.menu)
	if menu != "":
		_deactivate()
		return
	var battle: Variant = lab.battle
	if battle == null:
		_deactivate()
		return
	if bool(_game.get("suspended")):
		return
	var remaining: float = float(battle.shadow_time)
	if remaining <= 0.0:
		_deactivate()
		return
	var shadow_pos: Vector3 = battle.shadow_pos
	var shadow_dir: Vector3 = battle.shadow_dir
	var flat_dir := Vector3(shadow_dir.x, 0.0, shadow_dir.z)
	if flat_dir.length_squared() < 0.0001:
		flat_dir = Vector3.FORWARD
	flat_dir = flat_dir.normalized()
	global_position = Land.surface(shadow_pos) + Vector3.UP * 0.02
	rotation = Vector3(0.0, atan2(-flat_dir.x, -flat_dir.z), 0.0)
	var swing: float = float(battle.shadow_swing)
	var combo: int = clampi(int(battle.shadow_combo), 0, 2)
	_hero.style = 0
	_hero.combo = combo
	_hero.reach_scale = 1.0
	_hero.dojo_radius = 0.0
	var effects: Array = battle.effects
	for index in range(effects.size() - 1, -1, -1):
		var raw: Variant = effects[index]
		if not (raw is Dictionary):
			continue
		var event: Dictionary = raw
		if String(event.get("kind", "")) != "shadow":
			continue
		var event_at: Vector3 = event.get("at", Vector3.ZERO)
		var dx: float = event_at.x - shadow_pos.x
		var dz: float = event_at.z - shadow_pos.z
		if dx * dx + dz * dz < 0.36:
			_hero.dojo_radius = float(event.get("radius", 0.0))
		break
	var dt: float = clampf(delta, 0.0, 0.05)
	_hero.pose(dt, false, false, swing, false, false, -1.0, false, Vector3.ZERO)
	var strength: float = clampf(remaining / 0.35, 0.0, 1.0) * 0.64
	_ghost.set_shader_parameter("strength", strength)
	visible = true
	_was_active = true


func _deactivate() -> void:
	if _was_active and _hero != null and _hero_ready:
		_hero.pose(0.0, false, false, -1.0, false, false)
	_was_active = false
	if visible:
		visible = false
