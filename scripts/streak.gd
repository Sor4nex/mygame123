extends ColorRect

# Local cosmetic feedback. A client can miss individual FX packets, so use the
# kill total from the same authoritative combat state as the scoreboard.
const WINDOW := 2.5
const THRESHOLDS := [3, 8, 15, 25]
const TITLES := ["СЕРИЯ", "НАТИСК", "БОЙНЯ", "НЕУДЕРЖИМ"]
const COLORS := [Color("64ffe4"), Color("ffd27b"), Color("ff9856"), Color("ff654c")]

var count := 0
var remaining := 0.0
var tier := -1
var pulse := 0.0
var fade := 0.0
var _time := 0.0
var _round_id := 0
var _total := 0
var _edge := ShaderMaterial.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	hide()
	_edge.shader = Shader.new()
	_edge.shader.code = """
shader_type canvas_item;
render_mode unshaded;
uniform vec4 accent : source_color;
uniform float time;
uniform float intensity;
uniform float pulse;

float hash(float n) {
	return fract(sin(n * 23.173 + 11.31) * 4375.77);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float rim = max(abs(p.x), abs(p.y));
	float radius = length(p);
	float mask = smoothstep(0.61, 1.02, rim);
	float corner = smoothstep(0.79, 1.43, radius);
	float angle = atan(p.y, p.x) / TAU + 0.5;
	// Thin, staggered cuts radiate towards the edge on each pulse.
	float lane = angle * 216.0;
	float seed = hash(floor(lane));
	float phase = fract(time * (0.63 + seed * 0.86) + seed * 11.7);
	float width = mix(0.035, 0.16, seed);
	float ray = 1.0 - smoothstep(0.0, width, abs(fract(lane) - 0.5));
	float tip = 0.65 + phase * 0.37 - pulse * 0.09;
	ray *= smoothstep(tip, tip + 0.27, rim) * sin(phase * PI);
	ray *= smoothstep(0.24, 0.76, seed);
	float veil = (mask * 0.32 + corner * 0.50) * (0.86 + pulse * 0.14);
	vec3 dye = mix(vec3(0.015, 0.022, 0.055), accent.rgb, 0.30 + rim * 0.22);
	float light = ray * (0.75 + pulse * 0.55);
	vec3 ink = mix(dye, mix(accent.rgb, vec3(1.0, 0.94, 0.73), 0.44), light);
	COLOR = vec4(ink, intensity * min(0.85, veil + light * 0.63));
}
"""
	material = _edge

func step(dt: float, game) -> void:
	var round_id: int = game.combat.get_instance_id()
	var total: int = game.combat.total
	var active: bool = game.hp > 0 and game.in_fight()
	if round_id != _round_id or not active:
		_round_id = round_id
		_total = 0 if active else total
		count = 0
		remaining = 0.0
		tier = -1
		pulse = 0.0
		hide()
	if not active:
		return
	if game.suspended or (game.net.mode == "offline" and game.online_menu and game.online_menu.opened):
		hide()
		return
	remaining = maxf(0.0, remaining - dt)
	pulse = maxf(0.0, pulse - dt * 3.8)
	if remaining == 0:
		count = 0
		tier = -1
	if total > _total:
		count += total - _total
		remaining = WINDOW
		var previous := tier
		while tier + 1 < THRESHOLDS.size() and count >= THRESHOLDS[tier + 1]:
			tier += 1
		pulse = 1.0 if tier > previous else maxf(pulse, 0.54)
	_total = total
	visible = tier >= 0
	if not visible:
		return
	_time += dt
	fade = smoothstep(0.0, 0.42, remaining)
	var energy := (0.44 + tier * 0.12 + pulse * 0.19) * fade
	_edge.set_shader_parameter("time", _time)
	_edge.set_shader_parameter("accent", COLORS[tier])
	_edge.set_shader_parameter("intensity", energy)
	_edge.set_shader_parameter("pulse", pulse)
