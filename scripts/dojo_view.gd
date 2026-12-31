extends Node3D

# Transparent violet afterimages for the dojo "shadow" school. Four HeroView
# instances are pooled once for the whole dojo session and reused for every
# active clone in battle.shadows. Each clone owns a separate ShaderMaterial so
# its fade is independent, and material overrides stay local to these copies.

const HeroView := preload("res://scripts/hero_view.gd")
const Land := preload("res://scripts/terrain.gd")
const Rules := preload("res://scripts/dojo_rules.gd")
const Battle := preload("res://scripts/dojo_battle.gd")

const SHADOW_COUNT := Rules.SHADOW_SLOTS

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
var _heroes: Array[HeroView] = []
var _ghosts: Array[ShaderMaterial] = []
var _active: PackedByteArray = PackedByteArray()
var _hero_ready: bool = false


func _ready() -> void:
	visible = false
	set_process(true)


func bind(game: Node3D) -> void:
	if game == null:
		return
	if _game == game and _hero_ready:
		return
	_game = game
	_ensure_heroes()


func _ensure_heroes() -> void:
	if _hero_ready:
		return
	_hero_ready = true
	_active.resize(SHADOW_COUNT)
	var shader := Shader.new()
	shader.code = GHOST_SHADER
	for i in SHADOW_COUNT:
		var ghost := ShaderMaterial.new()
		ghost.shader = shader
		ghost.render_priority = 2
		ghost.set_shader_parameter("strength", 0.0)
		var hero := HeroView.new()
		hero.name = "ShadowHero%d" % (i + 1)
		add_child(hero)
		hero.setup()
		_apply_override(hero, ghost)
		hero.visible = false
		_ghosts.append(ghost)
		_heroes.append(hero)
	visible = false


func _apply_override(node: Node, material: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		var mesh: MeshInstance3D = node as MeshInstance3D
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_apply_override(child, material)


func _process(delta: float) -> void:
	if _game == null or not is_instance_valid(_game):
		_deactivate_all()
		return
	if not _hero_ready:
		_ensure_heroes()
	if not ("lab" in _game):
		_deactivate_all()
		return
	var lab: Variant = _game.get("lab")
	if lab == null:
		_deactivate_all()
		return
	var menu: String = String(lab.menu)
	if menu != "":
		_deactivate_all()
		return
	var battle: Variant = lab.battle
	if battle == null or not ("shadows" in battle):
		_deactivate_all()
		return
	if bool(_game.get("suspended")):
		return
	var shadows: Array = battle.shadows
	var level: int = int(lab.level)
	var radius: float = Rules.shadow_radius(level)
	var dt: float = clampf(delta, 0.0, 0.05)
	var any_active: bool = false
	for i in SHADOW_COUNT:
		var remaining: float = 0.0
		var pos: Vector3 = Vector3.ZERO
		var raw_dir: Vector3 = Vector3.FORWARD
		var swing: float = -1.0
		var combo: int = 0
		var spinning: bool = false
		if i < shadows.size():
			var slot: Battle.ShadowSlot = shadows[i]
			remaining = slot.remaining
			pos = slot.pos
			raw_dir = slot.dir
			swing = slot.swing
			combo = clampi(slot.combo, 0, 2)
			spinning = slot.spinning
		if remaining > 0.0:
			var flat_dir: Vector3 = Vector3(raw_dir.x, 0.0, raw_dir.z)
			if flat_dir.length_squared() < 0.0001:
				flat_dir = Vector3.FORWARD
			flat_dir = flat_dir.normalized()
			var hero: HeroView = _heroes[i]
			hero.global_position = Land.surface(pos) + Vector3.UP * 0.02
			hero.rotation = Vector3(0.0, atan2(-flat_dir.x, -flat_dir.z), 0.0)
			hero.style = 0
			hero.combo = combo
			hero.reach_scale = 1.0
			hero.dojo_radius = radius
			if spinning:
				var spin_phase: float = clampf(swing, 0.0, 1.0)
				hero.pose(dt, false, false, -1.0, false, false, spin_phase, false, Vector3.ZERO)
			else:
				hero.pose(dt, false, false, swing, false, false, -1.0, false, Vector3.ZERO)
			var strength: float = clampf(remaining / 0.35, 0.0, 1.0) * 0.64
			var ghost: ShaderMaterial = _ghosts[i]
			ghost.set_shader_parameter("strength", strength)
			if not hero.visible:
				hero.visible = true
			_active[i] = 1
			any_active = true
		elif _active[i] != 0:
			_active[i] = 0
			var idle_hero: HeroView = _heroes[i]
			idle_hero.pose(0.0, false, false, -1.0, false, false)
			idle_hero.visible = false
			var idle_ghost: ShaderMaterial = _ghosts[i]
			idle_ghost.set_shader_parameter("strength", 0.0)
	if visible != any_active:
		visible = any_active


func _deactivate_all() -> void:
	for i in SHADOW_COUNT:
		if _active[i] == 0:
			continue
		_active[i] = 0
		var hero: HeroView = _heroes[i]
		hero.pose(0.0, false, false, -1.0, false, false)
		hero.visible = false
		var ghost: ShaderMaterial = _ghosts[i]
		ghost.set_shader_parameter("strength", 0.0)
	if visible:
		visible = false
