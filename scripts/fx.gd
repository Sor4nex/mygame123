extends Node3D

const Land := preload("res://scripts/terrain.gd")
## Pooled combat effects. Positions received from combat are in world space.

signal absorbed(target: Node3D)

const SOUL_LIMIT := 96
const TAIL := 11
const BLOOD_LIMIT := 1200
const GIB_LIMIT := 150
const STAIN_LIMIT := 640
const SHARD_LIMIT := 720
const SPARK_LIMIT := 576
const RING_LIMIT := 128
const WAVE_LIMIT := 16
const BLADE_LIMIT := 72
const ROCK_LIMIT := 48
const RIBBON_LIMIT := 12
const FRACTURE_LIMIT := 6
const CRESCENT_LIMIT := 32
const STREAK_LIMIT := 16
const GLINT_LIMIT := 24
const PETAL_LIMIT := 96
const CORE_LIMIT := 24
const SMOKE_LIMIT := 64
const T := preload("res://scripts/tuning.gd")
const WAVE_START_RADIUS := T.REACH
const WAVE_HALF_ANGLE := T.ANGLE * 0.5
const TURQUOISE := Color(0.13, 0.96, 0.83)
const ICE := Color(0.62, 1.0, 0.94)
const GOLD := Color(1.0, 0.79, 0.30)
const AMBER := Color(1.0, 0.36, 0.07)
const SLATE := Color(0.23, 0.27, 0.36)
const COOL_CUT := Color(0.24, 0.84, 1.0)
const PALE_ICE := Color(0.70, 0.98, 1.0)
const VIOLET := Color(0.52, 0.07, 0.96)
const PURPLE := Color(0.42, 0.025, 0.82)
const LILAC := Color(0.84, 0.42, 1.0)
const WHITE_HOT := Color(1.0, 0.94, 1.0)
const GLINT_TINT := Color(1.0, 0.88, 0.62)

const PARTICLE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
varying vec4 tint;

void vertex() {
	tint = INSTANCE_CUSTOM;
}

void fragment() {
	ALBEDO = tint.rgb;
	EMISSION = tint.rgb * 0.62;
	ALPHA = tint.a;
}
"""

# Conform ground rings and magic waves to the same deck and ramp dimensions.
const FLOOR_SHADER := """
uniform vec4 land;
float elevation(vec2 p) {
	p = abs(p);
	float along = max(p.x, p.y);
	if (min(p.x, p.y) <= land.y) {
		return land.w * clamp((land.z - along) / (land.z - land.x), 0.0, 1.0);
	}
	return p.x + p.y <= land.x + land.y ? land.w : 0.0;
}
"""

const RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
""" + FLOOR_SHADER + """
uniform bool arc = false;
uniform bool follow_floor = false;
uniform float brightness = 1.0;
varying vec4 tint;

void vertex() {
	tint = INSTANCE_CUSTOM;
	if (follow_floor) {
		vec3 pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX.y += elevation(pos.xz) - elevation(MODEL_MATRIX[3].xz);
	}
}

void fragment() {
	float edge = smoothstep(0.0, 0.2, UV.y) * (1.0 - smoothstep(0.91, 1.0, UV.y));
	float crest = 1.0 - smoothstep(0.018, 0.13, abs(UV.y - 0.84));
	float echo = 1.0 - smoothstep(0.01, 0.055, abs(UV.y - 0.32));
	float profile = edge * (0.25 + 0.68 * crest + 0.18 * echo);
	if (arc) {
		profile *= smoothstep(0.0, 0.1, UV.x) * (1.0 - smoothstep(0.9, 1.0, UV.x));
		profile *= 0.81 + 0.19 * cos(UV.x * 67.0 + UV.y * 8.0);
	}
	ALBEDO = mix(tint.rgb, vec3(1.0, 0.97, 0.81), crest * 0.45);
	EMISSION = ALBEDO * (0.9 + crest * 2.4);
	ALPHA = tint.a * profile * (arc ? 1.3 : 0.48) * brightness;
}
"""

const RIBBON_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform bool shimmer = false;
varying vec4 tint;

void vertex() {
	tint = INSTANCE_CUSTOM;
}

void fragment() {
	float across = 1.0 - smoothstep(0.0, 0.5, abs(UV.y - 0.5));
	float along = smoothstep(0.0, 0.21, UV.x) * (1.0 - smoothstep(0.79, 1.0, UV.x));
	float glint = shimmer ? 0.73 + 0.27 * sin(UV.x * 32.0 - TIME * 76.0) : 1.0;
	ALBEDO = tint.rgb;
	EMISSION = tint.rgb * 0.49;
	ALPHA = tint.a * across * along * glint;
}
"""

const SOUL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
varying vec4 tint;

void vertex() {
	tint = INSTANCE_CUSTOM;
	vec4 center = VIEW_MATRIX * MODEL_MATRIX[3];
	float width = length(MODEL_MATRIX[0].xyz);
	vec2 delta = (VIEW_MATRIX * MODEL_MATRIX[2]).xy;
	float span = length(delta);
	vec2 along = delta / max(0.0001, span);
	if (span < 0.0001) { along = vec2(1.0, 0.0); }
	center.xy += along * (VERTEX.x * (span * 1.85 + width));
	center.xy += vec2(-along.y, along.x) * VERTEX.y * width;
	POSITION = PROJECTION_MATRIX * center;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float core = 1.0 - smoothstep(0.06, 0.26, r);
	float halo = pow(max(0.0, 1.0 - r), 2.7);
	ALBEDO = tint.rgb * 1.8 + vec3(core * 0.85);
	ALPHA = (core + halo * 0.83) * tint.a;
}
"""

const STAIN_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
""" + FLOOR_SHADER + """
varying vec4 tint;
varying vec3 world_pos;
void vertex() {
	tint = INSTANCE_CUSTOM;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (abs(world_pos.y - elevation(world_pos.xz)) > 0.04) {
		discard;
	}
	vec2 p = UV * 2.0 - 1.0;
	float angle = atan(p.y, p.x);
	float edge = 0.46 + 0.055 * sin(5.0 * angle) + 0.034 * sin(9.0 * angle);
	float spot = length(p) - edge;
	spot = min(spot, length(p - vec2(0.52,0.29)) - 0.13);
	spot = min(spot, length(p - vec2(-0.31,0.72)) - 0.08);
	spot = min(spot, length(p - vec2(0.17,-0.64)) - 0.10);
	ALBEDO = tint.rgb * (0.72 + smoothstep(-0.22,0.0,spot) * 0.4);
	ROUGHNESS = 0.62;
	ALPHA = (1.0 - smoothstep(-0.038,0.025,spot)) * tint.a;
}
"""

const ROCK_SHADER := """
shader_type spatial;
render_mode cull_disabled;
varying vec3 tint;

void vertex() {
	tint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.91;
}
"""

# Campaign slash: a circular 90-degree crescent. The finisher uses a saturated
# deep-violet body, a hot magenta edge and a thin white core; cyan cuts keep
# their cool palette. Mix blending prevents stacked additive layers burning out.
const CRESCENT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 tint;

void vertex() {
	tint = INSTANCE_CUSTOM;
}

void fragment() {
	float u = clamp(UV.x, 0.0, 1.0);
	float v = clamp(UV.y, 0.0, 1.0);
	float tips = smoothstep(0.0, 0.085, u) * (1.0 - smoothstep(0.915, 1.0, u));
	tips = mix(1.0, tips, 0.58);

	// Separate the cyan cuts, the violet finisher and its white-hot streak.
	float is_cool = step(tint.r + 0.10, tint.g);
	float is_white = step(0.93, tint.r) * step(0.84, tint.g) * step(0.90, tint.b) * (1.0 - is_cool);

	float flow = 0.5 + 0.5 * sin(u * 84.0 + v * 15.0 + sin(u * 31.0 + v * 8.0) * 1.4);
	float vein = smoothstep(0.56, 0.88, flow) * smoothstep(0.20, 0.40, v);
	vein *= 1.0 - smoothstep(0.72, 0.88, v);
	float grain = 0.5 + 0.5 * sin(u * 173.0 + v * 23.0 + sin(u * 53.0) * 1.7);

	vec3 violet_inner = vec3(0.115, 0.006, 0.39);
	vec3 violet_body = mix(vec3(0.38, 0.025, 0.84), tint.rgb, 0.28);
	vec3 violet_edge = vec3(1.0, 0.07, 0.72);
	vec3 violet_core = vec3(0.99, 0.94, 1.0);

	vec3 cyan_inner = vec3(0.015, 0.11, 0.42);
	vec3 cyan_body = mix(vec3(0.03, 0.40, 0.82), tint.rgb, 0.52);
	vec3 cyan_edge = vec3(0.50, 0.98, 1.0);
	vec3 cyan_core = vec3(0.90, 0.995, 1.0);

	vec3 inner_col = mix(violet_inner, cyan_inner, is_cool);
	vec3 body_col = mix(violet_body, cyan_body, is_cool);
	vec3 edge_col = mix(violet_edge, cyan_edge, is_cool);
	vec3 core_col = mix(violet_core, cyan_core, is_cool);

	// The white streak pulse stays a slim white-hot line with a violet fringe.
	body_col = mix(body_col, vec3(0.74, 0.40, 1.0), is_white * 0.78);
	edge_col = mix(edge_col, vec3(1.0, 0.20, 0.84), is_white * 0.30);
	core_col = mix(core_col, vec3(1.0, 0.965, 1.0), is_white);

	float depth = smoothstep(0.0, 0.56, v);
	vec3 col = mix(inner_col, body_col, depth * 0.88 + 0.12);
	vec3 vein_col = mix(vec3(0.56, 0.08, 0.98), vec3(0.36, 0.90, 1.0), is_cool);
	vein_col = mix(vein_col, vec3(0.80, 0.50, 1.0), is_white * 0.55);
	col = mix(col, vein_col, vein * (0.30 - 0.10 * is_cool));
	col *= 0.93 + 0.07 * grain;

	float core_d = (v - 0.80) / 0.028;
	float core = exp(-core_d * core_d);
	float halo_d = (v - 0.80) / 0.075;
	float core_halo = exp(-halo_d * halo_d);
	float edge_band = smoothstep(0.875, 0.925, v);
	float outer_cut = 1.0 - smoothstep(0.972, 1.0, v);

	vec3 halo_col = mix(body_col, edge_col, 0.62);
	col = mix(col, halo_col, core_halo * (0.52 - 0.18 * is_white));
	col = mix(col, edge_col, edge_band);
	col = mix(col, core_col, clamp(core, 0.0, 1.0));

	float body_alpha = smoothstep(0.015, 0.15, v) * outer_cut;
	float edge_alpha = edge_band * outer_cut;
	float body_opacity = mix(0.93, 0.42, is_white);
	float edge_opacity = mix(0.99, 0.66, is_white);
	float profile = max(body_alpha * body_opacity, edge_alpha * edge_opacity);
	profile = max(profile, clamp(core, 0.0, 1.0) * 0.98);
	profile *= 0.93 + 0.07 * smoothstep(0.25, 0.75, flow);

	ALBEDO = col * 0.90;
	EMISSION = col * 0.18;
	ALPHA = clamp(profile * tips * tint.a, 0.0, 1.0);
}
"""

# Hit sparkle: four-pointed star with thin crossed rays on a camera-facing quad.
const GLINT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 tint;

void vertex() {
	tint = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float star = pow(abs(p.x), 0.58) + pow(abs(p.y), 0.58);
	float body = 1.0 - smoothstep(0.30, 1.0, star);
	body = pow(max(body, 0.0), 1.9);
	float core = 1.0 - smoothstep(0.0, 0.26, r);
	float rx = p.y / 0.038;
	float ry = p.x / 0.038;
	float ray_x = exp(-rx * rx) * (1.0 - smoothstep(0.42, 1.0, abs(p.x)));
	float ray_y = exp(-ry * ry) * (1.0 - smoothstep(0.42, 1.0, abs(p.y)));
	float rays = (ray_x + ray_y) * 0.86;
	float halo = pow(max(0.0, 1.0 - r), 3.0) * 0.34;
	vec3 col = mix(tint.rgb * 1.25, vec3(1.65, 1.62, 1.72), clamp(core + body * 0.55, 0.0, 1.0));
	ALBEDO = col;
	EMISSION = col * 0.55;
	ALPHA = clamp(body * 1.15 + rays + core + halo, 0.0, 1.0) * tint.a;
}
"""

# Explosion flame clump: UV.x runs from the inner base to the outer tip, UV.y
# spans the width. Noise-driven scalloped lobes merge with angular fire rays,
# cutouts break the silhouette apart and crisp color bands keep the fire
# saturated orange-red instead of additive near-white. Mix blending preserves
# the silhouette over the blue stone.
const PETAL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 tint;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float n00 = hash21(cell);
	float n10 = hash21(cell + vec2(1.0, 0.0));
	float n01 = hash21(cell + vec2(0.0, 1.0));
	float n11 = hash21(cell + vec2(1.0, 1.0));
	return mix(mix(n00, n10, u.x), mix(n01, n11, u.x), u.y);
}

float fbm(vec2 p) {
	float total = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 4; i++) {
		total += amp * value_noise(p);
		p = p * 2.03 + vec2(13.7, 7.1);
		amp *= 0.5;
	}
	return total;
}

void vertex() {
	tint = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 uv = UV;
	float x = clamp(uv.x, 0.0, 1.0);
	float y = uv.y - 0.5;
	float seed = fract(tint.g * 9.17 + tint.b * 23.41 + tint.r * 0.37);

	float n1 = fbm(vec2(x * 3.6 + seed * 11.0, uv.y * 4.2 + seed * 6.0));
	float n2 = fbm(vec2(x * 7.8 - seed * 5.0, uv.y * 8.6 + seed * 13.0));
	float n3 = value_noise(vec2(x * 17.0 + seed * 31.0, uv.y * 19.0 - seed * 9.0));

	vec2 p = vec2(x, y);

	// Three noisy scalloped lobes form an irregular, overlapping fire clump.
	float margin = -1.0;
	vec2 ca = vec2(0.29 + 0.05 * (n1 - 0.5), 0.05 * (n2 - 0.5));
	vec2 da = p - ca;
	float aa = atan(da.y, da.x);
	float ra = (0.305 + 0.07 * (n1 - 0.5) + 0.035 * (n2 - 0.5))
		* (0.86 + 0.14 * cos(aa * 6.0 + seed * 19.0 + 0.9 * sin(aa * 3.0 - seed * 7.0)));
	margin = max(margin, ra - length(da));

	vec2 cb = vec2(0.43 + 0.07 * (n1 - 0.5), (seed - 0.5) * 0.25 + 0.07 * (n2 - 0.5));
	vec2 db = p - cb;
	float ab = atan(db.y, db.x);
	float rb = (0.185 + 0.045 * (n2 - 0.5))
		* (0.82 + 0.18 * cos(ab * 5.0 - seed * 27.0 + 0.7 * sin(ab * 3.0)));
	margin = max(margin, rb - length(db * vec2(1.0, 0.92)));

	vec2 cc = vec2(0.20 + 0.05 * (n2 - 0.5), (0.5 - seed) * 0.22 + 0.06 * (n1 - 0.5));
	vec2 dc = p - cc;
	float ac = atan(dc.y, dc.x);
	float rc = (0.195 + 0.05 * (n1 - 0.5))
		* (0.84 + 0.16 * cos(ac * 7.0 + seed * 33.0));
	margin = max(margin, rc - length(dc));

	float lump_mask = smoothstep(-0.022, 0.022, margin);

	// Angular fan of flame rays launched from the clump.
	float depth_x = max(x - 0.16, 0.07);
	float slope = y / depth_x;
	float fan_coord = slope * (1.55 + seed * 0.55) + seed * 17.0
		+ (n1 - 0.5) * 1.15 + (n2 - 0.5) * 0.38;
	float fan_id = floor(fan_coord);
	float fan_frac = fract(fan_coord);
	float ray_rand_a = hash21(vec2(fan_id + 3.1, seed * 29.0 + 7.0));
	float ray_rand_b = hash21(vec2(fan_id - 8.7, seed * 17.0 + 1.0));
	float ray_cross = abs(fan_frac - 0.5) * 2.0;
	float ray_reach = mix(0.62, 0.95, ray_rand_b);
	ray_reach *= 0.91 + 0.16 * n2;
	ray_reach = min(ray_reach, 0.955);
	float ray_taper = mix(1.0, 0.34, smoothstep(0.36, ray_reach, x));
	float ray_half = mix(0.26, 0.60, ray_rand_a) * ray_taper;
	float ray_mask = 1.0 - smoothstep(ray_half - 0.10, ray_half + 0.025, ray_cross);
	ray_mask *= 1.0 - smoothstep(ray_reach - 0.11, ray_reach, x + 0.045 * (n2 - 0.5));
	ray_mask *= smoothstep(0.25, 0.40, x);
	// Ragged burn-away notches toward the tips of the rays.
	float ray_notch = smoothstep(0.57, 0.72, n3) * smoothstep(0.56, 0.86, x);
	ray_mask *= 1.0 - ray_notch * 0.9;

	float shape = max(lump_mask, ray_mask);
	// Jagged cutouts keep the silhouette irregular and non-floral.
	float cut_noise = fbm(vec2(x * 8.5 + seed * 17.0 + n1 * 0.7, uv.y * 10.5 - seed * 6.0 + n2 * 0.6));
	float cut_mask = smoothstep(0.61, 0.73, cut_noise) * smoothstep(0.32, 0.54, x);
	shape -= cut_mask * 0.94;
	// Keep a little margin from all four quad edges.
	float edge_margin = smoothstep(0.0, 0.035, x) * (1.0 - smoothstep(0.972, 1.0, x));
	edge_margin *= smoothstep(0.0, 0.055, uv.y) * (1.0 - smoothstep(0.945, 1.0, uv.y));
	shape *= edge_margin;

	if (shape < 0.42) {
		discard;
	}
	float cover = smoothstep(0.42, 0.58, shape);

	// Crisp layered fire colors: red-orange silhouette, saturated orange,
	// amber inner body, then a small pale-hot knot.
	float lump_heat = smoothstep(0.015, 0.235, margin);
	float ray_heat = (1.0 - smoothstep(0.32, 0.90, x)) * ray_mask;
	float heat = clamp(lump_heat * 0.96 + ray_heat * 0.48 + (n2 - 0.5) * 0.16, 0.0, 1.0);

	vec3 ember = vec3(0.82, 0.075, 0.012);
	vec3 orange = vec3(1.00, 0.21, 0.025);
	vec3 amber = vec3(1.00, 0.45, 0.075);
	vec3 hot_core = vec3(1.00, 0.76, 0.30);

	vec3 col = mix(ember, orange, smoothstep(0.14, 0.25, heat));
	col = mix(col, amber, smoothstep(0.44, 0.56, heat));
	col = mix(col, hot_core, smoothstep(0.76, 0.88, heat));

	float knot_d = length(vec2((x - 0.315) * 1.15, y + 0.05 * (seed - 0.5)));
	float knot = 1.0 - smoothstep(0.025, 0.115, knot_d);
	col = mix(col, hot_core, knot * 0.82);

	// Dark turbulent soot pockets break up the cooler parts with jagged contrast.
	float soot_noise = fbm(vec2(x * 6.4 - seed * 8.0 + n1 * 1.4, uv.y * 8.3 + seed * 12.0 + n1 * 0.9));
	float soot = smoothstep(0.565, 0.645, soot_noise) * smoothstep(0.32, 0.56, x);
	soot *= 1.0 - smoothstep(0.38, 0.62, heat);
	col = mix(col, vec3(0.075, 0.038, 0.040), soot * 0.86);

	float ember_line = smoothstep(0.66, 0.94, n2) * (1.0 - soot);
	col = mix(col, vec3(1.0, 0.52, 0.08), ember_line * 0.20);

	ALBEDO = col * 0.88;
	EMISSION = col * 0.20;
	ALPHA = clamp(cover * tint.a, 0.0, 1.0);
}
"""

# Small jagged fire ember: dense orange-red body with a tiny warm center.
const FLARE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 tint;

void vertex() {
	tint = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float angle = atan(p.y + 0.0001, p.x + 0.0001);
	float lobes = 0.78 + 0.22 * cos(angle * 5.0 + 0.8 * sin(angle * 2.0 + 0.4));
	float edge = 0.43 * lobes + 0.14 * pow(abs(cos(angle * 3.0 + 0.3)), 10.0);
	float cover = 1.0 - smoothstep(edge * 0.80, edge, r);
	if (cover < 0.035) {
		discard;
	}
	float rn = r / max(edge, 0.05);
	vec3 outer = mix(vec3(0.88, 0.10, 0.015), tint.rgb, 0.35);
	vec3 middle = vec3(1.0, 0.40, 0.055);
	vec3 inner = vec3(1.0, 0.72, 0.27);
	vec3 col = mix(middle, outer, smoothstep(0.42, 0.95, rn));
	col = mix(col, inner, 1.0 - smoothstep(0.16, 0.55, rn));
	col = mix(col, vec3(1.0, 0.90, 0.60), 1.0 - smoothstep(0.0, 0.22, rn));
	ALBEDO = col * 0.88;
	EMISSION = col * 0.20;
	ALPHA = clamp(cover * tint.a, 0.0, 1.0);
}
"""

# Delayed dark smoke puffs: lumpy fbm silhouette so the bloom is backed by
# brief, turbulent soot rather than a clean geometric circle.
const SMOKE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying vec4 tint;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float n00 = hash21(cell);
	float n10 = hash21(cell + vec2(1.0, 0.0));
	float n01 = hash21(cell + vec2(0.0, 1.0));
	float n11 = hash21(cell + vec2(1.0, 1.0));
	return mix(mix(n00, n10, u.x), mix(n01, n11, u.x), u.y);
}

float fbm(vec2 p) {
	float total = 0.0;
	float amp = 0.55;
	for (int i = 0; i < 3; i++) {
		total += amp * value_noise(p);
		p = p * 2.07 + vec2(9.1, 4.7);
		amp *= 0.5;
	}
	return total;
}

void vertex() {
	tint = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float seed = fract(tint.r * 5.3 + tint.g * 17.1 + tint.b * 31.7 + 0.13);
	float cloud = fbm(vec2(p.x * 2.7 + seed * 8.0, p.y * 2.4 - seed * 5.0));
	float curl = fbm(vec2(p.x * 5.4 - p.y * 2.1 + seed * 4.0, p.y * 6.1 + p.x * 1.7));
	float lump = 0.74 + 0.34 * (cloud - 0.5) + 0.20 * (curl - 0.5);
	float r = length(p);
	float body = 1.0 - smoothstep(lump * 0.62, lump * 0.98 + 0.015, r);
	if (body < 0.04) {
		discard;
	}
	float cover = smoothstep(0.04, 0.22, body);
	float threads = 0.72 + 0.28 * smoothstep(0.34, 0.68, curl);
	vec3 col = tint.rgb * (0.72 + 0.58 * cloud) * mix(1.0, 1.18, smoothstep(0.30, 0.70, curl));
	ALBEDO = col;
	EMISSION = vec3(0.0);
	ALPHA = clamp(cover * body * tint.a * threads, 0.0, 1.0);
}
"""


class Particle:
	var origin: Vector3
	var velocity: Vector3
	var axis: Vector3
	var tint: Color
	var life: float
	var age: float
	var size: float
	var delay := 0.0


class Soul:
	var target: Node3D
	var origin: Vector3
	var phase: float
	var life: float
	var age: float
	var tint: Color
	var trail := PackedVector3Array()

class Pulse:
	var origin: Vector3
	var tint: Color
	var life: float
	var age: float
	var start_radius: float
	var end_radius: float
	var yaw: float
	var spin: float
	var width: float
	var delay := 0.0


class Petal:
	var origin: Vector3
	var angle: float
	var spin: float
	var tint: Color
	var life: float
	var age: float
	var size: float
	var width: float
	var travel: float
	var lift: float


class ParticlePool:
	var slots: Array[Particle] = []
	var mesh: MultiMesh
	var count := 0
	var replace_at := 0

	func _init(capacity: int, batch: MultiMesh) -> void:
		mesh = batch
		for i in range(capacity):
			slots.append(Particle.new())

	func acquire() -> Particle:
		if count < slots.size():
			var slot := slots[count]
			count += 1
			return slot
		var slot := slots[replace_at]
		replace_at = (replace_at + 1) % slots.size()
		return slot

	func discard(index: int) -> void:
		count -= 1
		var expired := slots[index]
		slots[index] = slots[count]
		slots[count] = expired


class PulsePool:
	var slots: Array[Pulse] = []
	var mesh: MultiMesh
	var count := 0
	var replace_at := 0

	func _init(capacity: int, batch: MultiMesh) -> void:
		mesh = batch
		for i in range(capacity):
			slots.append(Pulse.new())

	func acquire() -> Pulse:
		if count < slots.size():
			var slot := slots[count]
			count += 1
			return slot
		var slot := slots[replace_at]
		replace_at = (replace_at + 1) % slots.size()
		return slot

	func discard(index: int) -> void:
		count -= 1
		var expired := slots[index]
		slots[index] = slots[count]
		slots[count] = expired


class PetalPool:
	var slots: Array[Petal] = []
	var mesh: MultiMesh
	var count := 0
	var replace_at := 0

	func _init(capacity: int, batch: MultiMesh) -> void:
		mesh = batch
		for i in range(capacity):
			slots.append(Petal.new())

	func acquire() -> Petal:
		if count < slots.size():
			var slot := slots[count]
			count += 1
			return slot
		var slot := slots[replace_at]
		replace_at = (replace_at + 1) % slots.size()
		return slot

	func discard(index: int) -> void:
		count -= 1
		var expired := slots[index]
		slots[index] = slots[count]
		slots[count] = expired


var _souls: Array[Soul] = []
var _wisps: MultiMesh
var _blood: ParticlePool
var _gibs: ParticlePool
var _stains: ParticlePool
var _shards: ParticlePool
var _sparks: ParticlePool
var _rings: PulsePool
var _waves: PulsePool
var _blades: PulsePool
var _ribbons: PulsePool
var _fractures: PulsePool
var _cuts: PulsePool
var _streaks: PulsePool
var _glints: ParticlePool
var _petals: PetalPool
var _cores: ParticlePool
var _smoke: ParticlePool
var _rocks: ParticlePool
var _recent := {}
var _time := 0.0


func setup() -> void:
	if _shards != null:
		return
	var wisp := QuadMesh.new()
	wisp.material = _material(SOUL_SHADER)
	_wisps = _batch(wisp, SOUL_LIMIT * TAIL, "Souls")
	var drop := SphereMesh.new()
	drop.radius = 0.5
	drop.height = 1.0
	drop.radial_segments = 5
	drop.rings = 2
	drop.material = _material(ROCK_SHADER)
	_blood = ParticlePool.new(BLOOD_LIMIT, _batch(drop, BLOOD_LIMIT, "Blood"))
	var splat := PlaneMesh.new()
	splat.size = Vector2.ONE
	var stain_material := _material(STAIN_SHADER)
	stain_material.set_shader_parameter("land", Vector4(Land.RIM, Land.HALF, Land.FOOT, Land.TOP))
	splat.material = stain_material
	_stains = ParticlePool.new(STAIN_LIMIT, _batch(splat, STAIN_LIMIT, "Spatter"))
	var chunk := PrismMesh.new()
	chunk.size = Vector3(0.84, 1.0, 0.58)
	chunk.material = drop.material
	_gibs = ParticlePool.new(GIB_LIMIT, _batch(chunk, GIB_LIMIT, "Fragments"))
	var shard_mesh := PrismMesh.new()
	shard_mesh.size = Vector3(0.57, 1.0, 0.43)
	shard_mesh.material = _material(PARTICLE_SHADER)
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(1.0, 1.0, 1.0)
	spark_mesh.material = shard_mesh.material
	_shards = ParticlePool.new(SHARD_LIMIT, _batch(shard_mesh, SHARD_LIMIT, "Shards"))
	_sparks = ParticlePool.new(SPARK_LIMIT, _batch(spark_mesh, SPARK_LIMIT, "Sparks"))
	_rings = PulsePool.new(RING_LIMIT, _batch(_band(360.0, 56, 0.81, false), RING_LIMIT, "Rings"))
	_waves = PulsePool.new(WAVE_LIMIT, _batch(
		_band(WAVE_HALF_ANGLE * 2.0, 48, 0.87, true, true), WAVE_LIMIT, "Crescents"))
	var blades := _band(105.0, 28, 0.77, true)
	(blades.surface_get_material(0) as ShaderMaterial).set_shader_parameter("brightness", 0.72)
	_blades = PulsePool.new(BLADE_LIMIT, _batch(blades, BLADE_LIMIT, "Blades"))
	_cuts = PulsePool.new(CRESCENT_LIMIT, _batch(_crescent(56, 0.36, 0.72), CRESCENT_LIMIT, "Campaign crescents"))
	_streaks = PulsePool.new(STREAK_LIMIT, _batch(_crescent(40, 0.065, 0.55), STREAK_LIMIT, "Crescent streaks"))
	_ribbons = PulsePool.new(RIBBON_LIMIT, _batch(_ribbon(), RIBBON_LIMIT, "Dash ribbons"))
	_fractures = PulsePool.new(FRACTURE_LIMIT, _batch(_fracture(), FRACTURE_LIMIT, "Fractures"))
	var glint_mesh := QuadMesh.new()
	glint_mesh.size = Vector2.ONE
	glint_mesh.material = _material(GLINT_SHADER)
	_glints = ParticlePool.new(GLINT_LIMIT, _batch(glint_mesh, GLINT_LIMIT, "Glints"))
	var petal_mesh := _petal()
	_petals = PetalPool.new(PETAL_LIMIT, _batch(petal_mesh, PETAL_LIMIT, "Fire petals"))
	var core_mesh := QuadMesh.new()
	core_mesh.size = Vector2.ONE
	var core_material := _material(FLARE_SHADER)
	core_material.render_priority = 1
	core_mesh.material = core_material
	_cores = ParticlePool.new(CORE_LIMIT, _batch(core_mesh, CORE_LIMIT, "Fire cores"))
	var smoke_mesh := QuadMesh.new()
	smoke_mesh.size = Vector2.ONE
	var smoke_material := _material(SMOKE_SHADER)
	smoke_material.render_priority = -1
	smoke_mesh.material = smoke_material
	_smoke = ParticlePool.new(SMOKE_LIMIT, _batch(smoke_mesh, SMOKE_LIMIT, "Smoke"))
	var rock_mesh := PrismMesh.new()
	rock_mesh.size = Vector3(1.0, 0.72, 0.86)
	rock_mesh.material = _material(ROCK_SHADER)
	_rocks = ParticlePool.new(ROCK_LIMIT, _batch(rock_mesh, ROCK_LIMIT, "Stone debris"))


func step(delta: float) -> void:
	if _shards == null:
		return
	_time += delta
	_step_souls(delta)
	_step_blood(_blood, delta, false)
	_step_blood(_gibs, delta, true)
	_step_stains(delta)
	_step_particles(_shards, delta, false)
	_step_particles(_sparks, delta, true)
	_step_particles(_rocks, delta, false, true)
	_step_pulses(_rings, delta, false)
	_step_pulses(_waves, delta, true)
	_step_pulses(_blades, delta, false)
	_step_pulses(_cuts, delta, false)
	_step_pulses(_streaks, delta, false)
	_step_pulses(_ribbons, delta, true)
	_step_pulses(_fractures, delta, false)
	_step_glints(delta)
	_step_petals(delta)
	_step_cores(delta)
	_step_smoke(delta)


func burst(pos: Vector3, dir: Vector3, empowered: bool, target: Node3D, heavy: bool, reverse: bool) -> void:
	var origin := to_local(Land.surface(pos))
	_spray_blood(origin, dir, reverse, true, heavy)
	for i in (3 if heavy else 2):
		_release_soul(origin, target, i)
	var forward := _flat_direction(dir)
	var accent := GOLD if empowered else TURQUOISE
	var hot := AMBER if empowered else ICE
	if not empowered:
		_add_pulse(_rings, origin + Vector3.UP * 0.034, 0.28, 1.28, 0.22, accent, 0.0, 0.62)
	for i in range(3 if empowered else 4):
		var velocity := _spray(2.2, 5.3, 1.8, 4.8) + forward * 2.1
		_add_particle(_shards, origin + Vector3.UP * randf_range(0.40, 0.95),
			velocity, accent if i % 3 != 0 else hot,
			randf_range(0.26, 0.55), randf_range(0.08, 0.22))
	for i in range(5):
		_add_particle(_sparks, origin + Vector3.UP * 0.67,
			_spray(3.0, 8.4, 0.9, 3.0) + forward * 2.7,
			hot, randf_range(0.13, 0.30), randf_range(0.017, 0.031))


func explosion(pos: Vector3, radius: float, generation: int) -> void:
	# Many overlapping blasts still deal damage. Only the first in a small
	# patch gets a full bloom and secondary spray within each 120 ms window.
	var cell := Vector2i(floori(pos.x / 2.4), floori(pos.z / 2.4))
	if radius <= 0.0 or _time < float(_recent.get(cell, -1.0)):
		return
	_recent[cell] = _time + 0.12
	var origin := to_local(Land.surface(pos))
	var center := origin + Vector3.UP * 0.46
	var heat := clampf(float(generation) * 0.24, 0.0, 0.72)
	_spawn_core(center, radius, heat)
	_spawn_petals(center, radius, heat)
	_spawn_smoke(center, radius)
	for i in range(14):
		var angle := float(i) * TAU / 14.0 + randf_range(-0.17, 0.17)
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		var velocity := radial * randf_range(4.8, 11.8) + Vector3.UP * randf_range(1.1, 5.4)
		_add_particle(_sparks, center + radial * radius * randf_range(0.04, 0.2), velocity,
			GOLD if i % 3 != 0 else AMBER, randf_range(0.18, 0.38), randf_range(0.018, 0.040))
	# A brief flash ring, then the real shockwave arrives just after the bloom peak.
	_add_pulse(_rings, origin + Vector3.UP * 0.06, radius * 0.08, radius * 0.46,
		0.14, Color(1.0, 0.80, 0.44), 0.0, 0.74)
	_add_pulse(_rings, origin + Vector3.UP * 0.07, radius * 0.16, radius * 1.04,
		0.32, Color(1.0, 0.40, 0.10), 0.0, 1.05, 0.0, 1.0, 0.062)
	_add_pulse(_rings, origin + Vector3.UP * 0.052, radius * 0.10, radius * 0.80,
		0.27, GOLD, 0.0, 0.68, 0.0, 1.0, 0.082)


func _spawn_core(center: Vector3, radius: float, heat: float) -> void:
	var p := _cores.acquire()
	p.origin = center + Vector3.UP * 0.08
	p.velocity = Vector3.UP * 0.32
	p.axis = Vector3.ZERO
	p.tint = Color(1.0, 0.60, 0.18, 1.0).lerp(Color(1.0, 0.74, 0.30, 1.0), heat * 0.5)
	p.life = 0.17
	p.age = 0.0
	p.size = radius * 0.50
	p.delay = 0.0


func _spawn_petals(center: Vector3, radius: float, heat: float) -> void:
	var count := 7
	var phase := randf() * TAU
	for i in count:
		var petal := _petals.acquire()
		petal.origin = center + Vector3.UP * randf_range(-0.05, 0.16)
		# Jittered spacing still leaves a blast in every quadrant, but the
		# seven clumps no longer line up like flower petals.
		petal.angle = phase + TAU * float(i) / float(count) + randf_range(-0.27, 0.27)
		petal.spin = randf_range(-0.9, 0.9)
		var warm := randf_range(0.0, 1.0)
		var fire := Color(1.0, lerpf(0.36, 0.16, warm), lerpf(0.085, 0.025, warm), randf_range(0.94, 1.06))
		petal.tint = fire.lerp(Color(1.0, 0.55, 0.16, fire.a), heat * 0.25)
		petal.life = randf_range(0.32, 0.46)
		petal.age = 0.0
		petal.size = radius * randf_range(0.76, 1.06)
		petal.width = petal.size * randf_range(0.80, 0.97)
		petal.travel = radius * randf_range(0.24, 0.40)
		petal.lift = radius * randf_range(0.08, 0.24)


func _spawn_smoke(center: Vector3, radius: float) -> void:
	for _i in 3:
		var angle := randf() * TAU
		var radial := Vector3(sin(angle), 0.0, cos(angle))
		var origin := center + radial * radius * randf_range(0.03, 0.16) + Vector3.UP * randf_range(0.04, 0.20)
		var shade := randf_range(0.055, 0.105)
		_add_particle(_smoke, origin, radial * radius * randf_range(0.10, 0.28) + Vector3.UP * 0.2,
			Color(shade, shade * 0.88, shade * 0.84, randf_range(0.66, 0.82)), randf_range(0.38, 0.52),
			radius * randf_range(0.50, 0.74), randf_range(0.035, 0.085))


func wound(pos: Vector3, dir: Vector3, reverse := false) -> void:
	_spray_blood(to_local(Land.surface(pos)), dir, reverse, false, true)
	var forward := _flat_direction(dir)
	var origin := to_local(Land.surface(pos)) - forward * 0.19 + Vector3.UP * 0.77
	var yaw := atan2(-forward.x, -forward.z)
	_add_pulse(_blades, origin, 0.23, 0.78, 0.13, ICE, yaw, 0.67, 3.8)
	for i in range(4):
		var spray := _spray(1.0, 3.8, 0.6, 2.7) + forward * 2.1
		_add_particle(_sparks, origin, spray, GOLD if i == 0 else ICE,
			randf_range(0.09, 0.16), randf_range(0.022, 0.035))


func slash(pos: Vector3, dir: Vector3, radius: float, hot := false, campaign := false) -> void:
	if radius <= 0.0:
		return
	var origin := to_local(Land.surface(pos)) + Vector3.UP * 0.98
	var forward := _flat_direction(dir)
	var yaw := atan2(-forward.x, -forward.z)
	if not campaign:
		var accent := GOLD if hot else TURQUOISE
		_add_pulse(_blades, origin, radius * 0.52, radius * 1.02, 0.16, accent, yaw, 1.0, 4.0)
		_add_pulse(_blades, origin + Vector3.UP * 0.08, radius * 0.42, radius * 0.92, 0.13, ICE, yaw, 0.72, 5.6)
		return
	var right := forward.cross(Vector3.UP)
	if hot:
		# Violet-purple finisher: heavier bloom, fast echo and a white-hot inner streak.
		_add_pulse(_cuts, origin, radius, radius * 1.08, 0.24, VIOLET, yaw, 1.35, 1.1, 1.0)
		_add_pulse(_cuts, origin + Vector3.UP * 0.035, radius * 0.76, radius * 0.99, 0.19,
			PURPLE, yaw, 0.95, -1.8, 1.0, 0.028)
		_add_pulse(_streaks, origin + Vector3.UP * 0.012, radius * 0.985, radius * 1.0, 0.15,
			WHITE_HOT, yaw, 1.25, 1.1, 1.0, 0.008)
		_add_pulse(_streaks, origin + Vector3.UP * 0.024, radius * 0.68, radius * 0.89, 0.13,
			LILAC, yaw, 0.78, -2.2, 1.0, 0.036)
		_slash_trails(origin, forward, right, radius, true)
	else:
		# Cool campaign cut: thin cyan crescent with a quiet icy echo.
		_add_pulse(_cuts, origin, radius, radius * 1.04, 0.19, COOL_CUT, yaw, 0.98, 1.0, 1.0)
		_add_pulse(_cuts, origin + Vector3.UP * 0.03, radius * 0.72, radius * 0.96, 0.14,
			PALE_ICE, yaw, 0.62, -1.6, 1.0, 0.03)
		_add_pulse(_streaks, origin + Vector3.UP * 0.01, radius * 0.94, radius * 0.985, 0.11,
			ICE, yaw, 0.60, 1.0, 1.0, 0.016)
		_slash_trails(origin, forward, right, radius, false)


func _slash_trails(origin: Vector3, forward: Vector3, right: Vector3, radius: float, hot: bool) -> void:
	var shard_count := 6 if hot else 3
	var spark_count := 5 if hot else 2
	for i in shard_count:
		var sector := randf_range(0.12, 0.88)
		var angle := (sector - 0.5) * deg_to_rad(90.0)
		var radial := forward * cos(angle) + right * sin(angle)
		var tangent := right * cos(angle) - forward * sin(angle)
		var at := origin + radial * radius * randf_range(0.58, 0.98) + Vector3.UP * randf_range(-0.18, 0.22)
		var velocity := tangent * randf_range(2.6, 5.6) + radial * randf_range(1.2, 3.2) + Vector3.UP * randf_range(-0.2, 1.8)
		var tint := LILAC if i % 3 != 0 else WHITE_HOT
		if not hot:
			tint = ICE if i % 2 == 0 else PALE_ICE
		_add_particle(_shards, at, velocity, tint, randf_range(0.18, 0.34), randf_range(0.038, 0.075))
	for i in spark_count:
		var sector := randf_range(0.18, 0.82)
		var angle := (sector - 0.5) * deg_to_rad(90.0)
		var radial := forward * cos(angle) + right * sin(angle)
		var tangent := right * cos(angle) - forward * sin(angle)
		var at := origin + radial * radius * randf_range(0.72, 1.0)
		var velocity := tangent * randf_range(5.0, 8.6) - radial * randf_range(0.4, 1.8)
		var tint := WHITE_HOT if i % 2 == 0 else (LILAC if hot else ICE)
		_add_particle(_sparks, at, velocity, tint, randf_range(0.10, 0.17), randf_range(0.018, 0.031))


func glint(pos: Vector3) -> void:
	if _glints == null:
		return
	var p := _glints.acquire()
	p.origin = to_local(pos)
	p.velocity = Vector3.ZERO
	p.axis = Vector3.ZERO
	p.tint = Color(GLINT_TINT, 1.0)
	p.life = 0.25
	p.age = 0.0
	p.size = 1.6
	p.delay = 0.0


func dash(pos: Vector3, dir: Vector3, distance: float, duration: float = T.DASH_TIME) -> void:
	if distance <= 0.0:
		return
	var origin := to_local(pos)
	var forward := _flat_direction(dir)
	var right := forward.cross(Vector3.UP)
	var yaw := atan2(-forward.x, -forward.z)
	var safe_duration: float = maxf(0.001, duration)
	var speed_scale: float = T.DASH_TIME / safe_duration
	for i in range(5):
		var lateral := float(i - 2) * 0.18
		var height := 0.18 + (1.0 - absf(float(i - 2)) * 0.34) * 0.75
		var start := origin + right * lateral + Vector3.UP * height - forward * 0.30
		var tint := GOLD if i == 2 else TURQUOISE
		var strength := 0.76 if i == 2 else 0.61
		_add_pulse(_ribbons, start, 0.08, distance + 0.30, safe_duration, tint,
			yaw, strength, 0.0, 0.9 / distance)
	for i in range(14):
		var offset := forward * (distance * 0.78 * randf()) + right * randf_range(-0.49, 0.49)
		var at := origin + offset + Vector3.UP * randf_range(0.15, 0.78)
		_add_particle(_sparks, at, (-forward * randf_range(3.0, 7.0) + Vector3.UP) * speed_scale,
			ICE, randf_range(0.11, 0.21) / speed_scale, randf_range(0.017, 0.030))


func jump(pos: Vector3) -> void:
	var origin := to_local(pos)
	_add_pulse(_rings, origin + Vector3.UP * 0.055, 0.28, 1.85, 0.29, TURQUOISE, 0.0, 0.86)
	_add_pulse(_rings, origin + Vector3.UP * 0.19, 0.42, 1.20, 0.18, GOLD, 0.0, 0.60)
	for i in range(12):
		var angle := float(i) * TAU / 12.0
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		_add_particle(_sparks, origin + radial * 0.43 + Vector3.UP * 0.12,
			radial * randf_range(1.0, 3.0) + Vector3.UP * randf_range(4.0, 7.5),
			GOLD if i % 4 == 0 else ICE, randf_range(0.14, 0.28), randf_range(0.018, 0.031))


func ring(pos: Vector3, radius: float, slam: bool) -> void:
	if radius <= 0.0:
		return
	var origin := to_local(Land.surface(pos))
	var accent := GOLD if slam else TURQUOISE
	var duration := 0.36 if slam else 0.25
	_add_pulse(_rings, origin + Vector3.UP * 0.065, radius * 0.31, radius,
		duration, accent, 0.0, 0.92)
	_add_pulse(_rings, origin + Vector3.UP * 0.049, radius * 0.13, radius * 0.83,
		duration * 0.95, AMBER if slam else ICE, 0.0, 0.57)
	if slam:
		_add_pulse(_fractures, origin + Vector3.UP * 0.035, radius * 0.60, radius * 0.94,
			0.53, AMBER, randf() * TAU, 0.80)
		_add_pulse(_rings, origin + Vector3.UP * 0.38, 0.52, radius * 0.38,
			0.18, GOLD, 0.0, 0.78)
		for i in range(19):
			var angle := float(i) * TAU / 19.0
			var radial := Vector3(cos(angle), 0.0, sin(angle))
			var debris_at := origin + radial * radius * randf_range(0.10, 0.50) + Vector3.UP * 0.15
			var velocity := radial * randf_range(2.2, 6.3) + Vector3.UP * randf_range(3.2, 6.1)
			_add_particle(_rocks, debris_at, velocity, SLATE.lerp(GOLD, randf_range(0.0, 0.16)),
				randf_range(0.40, 0.67), randf_range(0.24, 0.52))
	else:
		for i in range(4):
			var yaw := float(i) * TAU / 4.0
			_add_pulse(_blades, origin + Vector3.UP * 0.57, radius * 0.55, radius,
				0.25, TURQUOISE, yaw, 0.94, 8.0)
			_add_pulse(_blades, origin + Vector3.UP * 0.69, radius * 0.46, radius * 0.88,
				0.21, GOLD, yaw - 0.38, 0.65, 8.0)
	for i in range(20 if slam else 13):
		var angle := randf() * TAU
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		_add_particle(_sparks, origin + outward * randf_range(0.12, 0.43) * radius + Vector3.UP * 0.11,
			outward * randf_range(radius, radius * 2.6) + Vector3.UP * randf_range(0.9, 4.6),
			accent, randf_range(0.16, 0.36), randf_range(0.018, 0.032))


func wave(pos: Vector3, dir: Vector3, radius: float, progress: float, from_radius := WAVE_START_RADIUS) -> void:
	if progress <= 0.0 or radius <= 0.0:
		return
	var origin := to_local(Land.surface(pos)) + Vector3.UP * 0.58
	var forward := _flat_direction(dir)
	var yaw := atan2(-forward.x, -forward.z)
	var start_radius := minf(radius, from_radius)
	_add_pulse(_waves, origin, start_radius, radius, progress, TURQUOISE, yaw, 1.0)
	_add_pulse(_waves, origin + Vector3.UP * 0.017, start_radius * 0.91, radius * 0.91,
		progress, GOLD, yaw, 0.58)


func _step_particles(pool: ParticlePool, delta: float, streak: bool, rock := false) -> void:
	var index := 0
	var gravity := 9.0 if streak else 13.0
	while index < pool.count:
		var particle := pool.slots[index]
		particle.age += delta
		if particle.age >= particle.life:
			pool.discard(index)
			continue
		var age := particle.age
		var remaining := 1.0 - age / particle.life
		var location := particle.origin + particle.velocity * age
		location.y -= 0.5 * gravity * age * age
		var cutoff := particle.origin.y - (0.25 if rock else 1.0)
		if location.y < cutoff:
			pool.discard(index)
			continue
		var size := particle.size * (0.44 + 0.56 * remaining)
		if rock:
			size *= smoothstep(0.0, 0.34, remaining)
		var orientation: Basis
		if streak:
			var heading := (particle.velocity - Vector3.UP * gravity * age).normalized()
			if heading.length_squared() < 0.01:
				heading = Vector3.UP
			var reference := Vector3.UP if absf(heading.y) < 0.96 else Vector3.RIGHT
			var right := heading.cross(reference).normalized()
			orientation = Basis(right * size, heading * size * (4.0 + 5.0 * remaining),
				right.cross(heading) * size)
		else:
			orientation = Basis(particle.axis, age * 10.0).scaled(Vector3.ONE * size)
		var tint := particle.tint
		tint.a = smoothstep(0.0, 0.68, remaining) * (0.82 if streak else 0.87)
		pool.mesh.set_instance_transform(index, Transform3D(orientation, location))
		pool.mesh.set_instance_custom_data(index, tint)
		index += 1
	_set_visible(pool.mesh, pool.count)


func _step_pulses(pool: PulsePool, delta: float, is_wave: bool) -> void:
	var index := 0
	var visible := 0
	while index < pool.count:
		var pulse := pool.slots[index]
		pulse.age += delta
		if pulse.age >= pulse.delay + pulse.life:
			pool.discard(index)
			continue
		if pulse.age < pulse.delay:
			index += 1
			continue
		var progress := (pulse.age - pulse.delay) / pulse.life
		var expansion := progress if is_wave else (1.0 - pow(1.0 - progress, 2.0))
		var radius := lerpf(pulse.start_radius, pulse.end_radius, expansion)
		var orientation := Basis(Vector3.UP, pulse.yaw + pulse.spin * (pulse.age - pulse.delay))
		orientation = orientation.scaled_local(Vector3(radius * pulse.width, 1.0, radius))
		var tint := pulse.tint
		tint.a *= 1.0 - smoothstep(0.82 if is_wave else 0.13, 1.0, progress)
		pool.mesh.set_instance_transform(visible, Transform3D(orientation, pulse.origin))
		pool.mesh.set_instance_custom_data(visible, tint)
		visible += 1
		index += 1
	_set_visible(pool.mesh, visible)


func _step_glints(delta: float) -> void:
	if _glints.count == 0:
		return
	var cam := _camera_basis()
	var visible := 0
	var index := 0
	while index < _glints.count:
		var p := _glints.slots[index]
		p.age += delta
		if p.age >= p.life:
			_glints.discard(index)
			continue
		var t := p.age / p.life
		var grow := 1.0 - pow(1.0 - minf(t * 3.6, 1.0), 3.0)
		var settle := 1.0 - 0.14 * smoothstep(0.22, 0.70, t)
		var size := p.size * (0.34 + 0.80 * grow) * settle
		var alpha := smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.34, 1.0, t))
		var basis := cam.scaled_local(Vector3.ONE * size)
		_glints.mesh.set_instance_transform(visible, Transform3D(basis, p.origin))
		_glints.mesh.set_instance_custom_data(visible, Color(p.tint, p.tint.a * alpha))
		visible += 1
		index += 1
	_set_visible(_glints.mesh, visible)


func _step_petals(delta: float) -> void:
	if _petals.count == 0:
		return
	var cam := _camera_basis()
	var up := cam * Vector3(0.0, 1.0, 0.0)
	var visible := 0
	var index := 0
	while index < _petals.count:
		var p := _petals.slots[index]
		p.age += delta
		if p.age >= p.life:
			_petals.discard(index)
			continue
		var t := p.age / p.life
		var expansion := 1.0 - pow(1.0 - t, 2.4)
		var angle := p.angle + p.spin * p.age
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		var basis := cam * Basis(Vector3(0, 0, 1), angle)
		var length := p.size * (0.38 + 0.92 * expansion) * (1.0 - 0.14 * t)
		var width := p.width * (0.42 + 0.86 * expansion) * (1.0 - 0.18 * t)
		basis = basis.scaled_local(Vector3(length, width, 1.0))
		# Shift the quad inward so the wide fiery clump at its base overlaps
		# the blast center, and lift it with camera-up for buoyant fire.
		var at := p.origin + (cam * radial) * (p.travel * expansion - length * 0.28)
		at += up * p.lift * expansion
		var alpha := smoothstep(0.0, 0.075, t) * (1.0 - smoothstep(0.58, 1.0, t))
		_petals.mesh.set_instance_transform(visible, Transform3D(basis, at))
		_petals.mesh.set_instance_custom_data(visible, Color(p.tint, p.tint.a * alpha))
		visible += 1
		index += 1
	_set_visible(_petals.mesh, visible)


func _step_cores(delta: float) -> void:
	if _cores.count == 0:
		return
	var cam := _camera_basis()
	var visible := 0
	var index := 0
	while index < _cores.count:
		var p := _cores.slots[index]
		p.age += delta
		if p.age >= p.life:
			_cores.discard(index)
			continue
		var t := p.age / p.life
		var grow := 1.0 - pow(1.0 - t, 2.2)
		var size := p.size * (0.52 + 0.62 * grow)
		var alpha := 1.0 - smoothstep(0.28, 1.0, t)
		var basis := cam.scaled_local(Vector3.ONE * size)
		_cores.mesh.set_instance_transform(visible, Transform3D(basis, p.origin + p.velocity * p.age))
		_cores.mesh.set_instance_custom_data(visible, Color(p.tint, p.tint.a * alpha))
		visible += 1
		index += 1
	_set_visible(_cores.mesh, visible)


func _step_smoke(delta: float) -> void:
	if _smoke.count == 0:
		return
	var cam := _camera_basis()
	var visible := 0
	var index := 0
	while index < _smoke.count:
		var p := _smoke.slots[index]
		p.age += delta
		if p.age >= p.delay + p.life:
			_smoke.discard(index)
			continue
		if p.age < p.delay:
			index += 1
			continue
		var elapsed := p.age - p.delay
		var t := elapsed / p.life
		var expansion := 1.0 - pow(1.0 - t, 2.0)
		var at := p.origin + p.velocity * elapsed + Vector3.UP * (0.42 * elapsed)
		var size := p.size * (0.45 + 0.85 * expansion)
		var alpha := smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.42, 1.0, t))
		var basis := cam * Basis(Vector3(0, 0, 1), p.axis.x * (0.5 + 0.8 * t))
		basis = basis.scaled_local(Vector3.ONE * size)
		_smoke.mesh.set_instance_transform(visible, Transform3D(basis, at))
		_smoke.mesh.set_instance_custom_data(visible, Color(p.tint, p.tint.a * alpha))
		visible += 1
		index += 1
	_set_visible(_smoke.mesh, visible)


func _camera_basis() -> Basis:
	var world := global_basis.orthonormalized()
	if is_inside_tree():
		var viewport := get_viewport()
		if viewport != null:
			var camera := viewport.get_camera_3d()
			if camera != null:
				world = camera.global_basis.orthonormalized()
	return (global_basis.orthonormalized().inverse() * world).orthonormalized()


func _add_particle(pool: ParticlePool, origin: Vector3, velocity: Vector3, tint: Color,
		life: float, size: float, delay := 0.0) -> void:
	var particle := pool.acquire()
	particle.origin = origin
	particle.velocity = velocity
	particle.axis = Vector3(randf_range(-1.0, 1.0), randf_range(0.4, 1.0),
		randf_range(-1.0, 1.0)).normalized()
	particle.tint = tint
	particle.life = life
	particle.age = 0.0
	particle.size = size
	particle.delay = delay


func _add_pulse(pool: PulsePool, origin: Vector3, start_radius: float, end_radius: float,
		life: float, tint: Color, yaw: float, strength: float, spin := 0.0, width := 1.0,
		delay := 0.0) -> void:
	var pulse := pool.acquire()
	pulse.origin = origin
	pulse.start_radius = start_radius
	pulse.end_radius = end_radius
	pulse.life = life
	pulse.age = 0.0
	pulse.tint = Color(tint, strength)
	pulse.yaw = yaw
	pulse.spin = spin
	pulse.width = width
	pulse.delay = delay


func _set_visible(batch: MultiMesh, instance_count: int) -> void:
	if batch.visible_instance_count != instance_count:
		batch.visible_instance_count = instance_count


func _spray(speed_min: float, speed_max: float, lift_min: float, lift_max: float) -> Vector3:
	var angle := randf() * TAU
	var speed := randf_range(speed_min, speed_max)
	return Vector3(cos(angle) * speed, randf_range(lift_min, lift_max), sin(angle) * speed)


func _flat_direction(dir: Vector3) -> Vector3:
	var local_dir := global_basis.inverse() * dir
	local_dir.y = 0.0
	if local_dir.length_squared() < 0.001:
		return Vector3.FORWARD
	return local_dir.normalized()


func _batch(mesh: Mesh, capacity: int, batch_name: String) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = capacity
	multimesh.visible_instance_count = 0
	var instance := MultiMeshInstance3D.new()
	instance.name = batch_name
	# Pooled instances spawn anywhere on the same small arena. Avoid stale
	# bounds during the first visible frame of an otherwise empty batch.
	var border := T.ARENA + T.WAVE_RADIUS * T.STRETCH + 4.0
	multimesh.custom_aabb = AABB(Vector3(-border, -3, -border), Vector3(border * 2, 14, border * 2))
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return multimesh


func _crescent(segments: int, thickness: float, taper_power: float) -> ArrayMesh:
	# Exact circular 90-degree sector centered on -Z; the inner edge tapers to both tips.
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in range(segments + 1):
		var sector := float(i) / float(segments)
		var angle := deg_to_rad((sector - 0.5) * 90.0)
		var direction := Vector3(sin(angle), 0.0, -cos(angle))
		var taper := pow(maxf(sin(PI * sector), 0.0), taper_power)
		vertices.append(direction * (1.0 - thickness * taper))
		vertices.append(direction)
		uvs.append(Vector2(sector, 0.0))
		uvs.append(Vector2(sector, 1.0))
		if i < segments:
			var index := i * 2
			indices.append_array(PackedInt32Array([index, index + 1, index + 2,
				index + 1, index + 3, index + 2]))
	var surface: Array = []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = vertices
	surface[Mesh.ARRAY_TEX_UV] = uvs
	surface[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	mesh.surface_set_material(0, _material(CRESCENT_SHADER))
	return mesh


func _petal() -> ArrayMesh:
	var vertices := PackedVector3Array([
		Vector3(0.0, -0.5, 0.0), Vector3(0.0, 0.5, 0.0),
		Vector3(1.0, -0.5, 0.0), Vector3(1.0, 0.5, 0.0)])
	var uvs := PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0)])
	var indices := PackedInt32Array([0, 1, 2, 1, 3, 2])
	var surface: Array = []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = vertices
	surface[Mesh.ARRAY_TEX_UV] = uvs
	surface[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	mesh.surface_set_material(0, _material(PETAL_SHADER))
	return mesh


func _band(angle_degrees: float, segments: int, inner: float, arc: bool, wave_shape := false) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in range(segments + 1):
		var sector := float(i) / float(segments)
		var angle := deg_to_rad((sector - 0.5) * angle_degrees)
		var direction := Vector3(sin(angle), 0.0, -cos(angle))
		if wave_shape:
			direction *= T.reach_scale(angle)
		var tip_width := smoothstep(0.0, 0.17, minf(sector, 1.0 - sector)) if arc else 1.0
		vertices.append(direction * lerpf(1.0, inner, 0.25 + 0.75 * tip_width))
		vertices.append(direction)
		uvs.append(Vector2(sector, 0.0))
		uvs.append(Vector2(sector, 1.0))
		if i < segments:
			var index := i * 2
			indices.append_array(PackedInt32Array([index, index + 1, index + 2,
				index + 1, index + 3, index + 2]))
	var surface: Array = []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = vertices
	surface[Mesh.ARRAY_TEX_UV] = uvs
	surface[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	var material := _material(RING_SHADER)
	material.set_shader_parameter("arc", arc)
	material.set_shader_parameter("land", Vector4(Land.RIM, Land.HALF, Land.FOOT, Land.TOP))
	material.set_shader_parameter("follow_floor", not arc or wave_shape)
	mesh.surface_set_material(0, material)
	return mesh


func _ribbon() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_strip_segment(surface, Vector3.ZERO, Vector3.FORWARD, 0.19, 0.12, 0.0, 1.0)
	var material := _material(RIBBON_SHADER)
	material.set_shader_parameter("shimmer", true)
	surface.set_material(material)
	return surface.commit()


func _fracture() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(8):
		var angle := TAU * float(i) / 8.0
		var start := Vector3(sin(angle), 0.0, cos(angle)) * 0.06
		for segment in range(5):
			var progress := float(segment + 1) / 5.0
			var heading := angle + sin(float(i) * 2.71 + float(segment) * 2.28) * 0.24
			var extent := progress * (0.84 + 0.14 * cos(float(i) * 2.6))
			var end := Vector3(sin(heading), 0.0, cos(heading)) * extent
			var width := lerpf(0.026, 0.007, progress)
			_strip_segment(surface, start, end, width + 0.004, width,
				float(segment) / 5.0, progress)
			if segment == 1 or segment == 2:
				var branch_yaw := heading + (0.46 if segment == 1 else -0.37)
				var branch := Vector3(sin(branch_yaw), 0.0, cos(branch_yaw)) * (extent + 0.27)
				_strip_segment(surface, end, branch, 0.015, 0.003, 0.25, 1.0)
			start = end
	surface.set_material(_material(RIBBON_SHADER))
	return surface.commit()


func _strip_segment(surface: SurfaceTool, start: Vector3, end: Vector3,
		start_width: float, end_width: float, u_start: float, u_end: float) -> void:
	var across := (end - start).cross(Vector3.UP).normalized() * 0.5
	var head_left := start - across * start_width
	var head_right := start + across * start_width
	var tail_left := end - across * end_width
	var tail_right := end + across * end_width
	surface.set_uv(Vector2(u_start, 0.0))
	surface.add_vertex(head_left)
	surface.set_uv(Vector2(u_start, 1.0))
	surface.add_vertex(head_right)
	surface.set_uv(Vector2(u_end, 0.0))
	surface.add_vertex(tail_left)
	surface.set_uv(Vector2(u_start, 1.0))
	surface.add_vertex(head_right)
	surface.set_uv(Vector2(u_end, 1.0))
	surface.add_vertex(tail_right)
	surface.set_uv(Vector2(u_end, 0.0))
	surface.add_vertex(tail_left)


func _material(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


func _release_soul(origin: Vector3, target: Node3D, index: int) -> void:
	if _souls.size() >= SOUL_LIMIT or not is_instance_valid(target):
		return
	var soul := Soul.new()
	soul.origin = origin + Vector3.UP * 1.0
	soul.target = target
	soul.phase = index * 2.4 + randf_range(-0.48, 0.48)
	soul.life = 0.62 + index * 0.09 + randf_range(0.0, 0.11)
	soul.age = 0.0
	soul.tint = [Color(0.04, 0.95, 0.71), Color(0.08, 0.51, 1.0), GOLD][index]
	soul.trail.resize(TAIL)
	soul.trail.fill(soul.origin)
	_souls.append(soul)


func _step_souls(dt: float) -> void:
	var visible_count := 0
	for i in range(_souls.size() - 1, -1, -1):
		var soul := _souls[i]
		if not is_instance_valid(soul.target) or not soul.target.visible:
			_souls.remove_at(i)
			continue
		soul.age += dt
		var t := minf(1.0, soul.age / soul.life)
		var dest := to_local(soul.target.global_position) + Vector3.UP * 1.16
		# First rise out of the cut, then curl in around the moving chest.
		var path := soul.origin.lerp(dest, smoothstep(0.09, 1.0, t * t * 0.47 + t * 0.53))
		var angle := soul.phase + t * (3.4 + 5.2 * t)
		var span := sin(t * PI)
		var curl := Vector3(cos(angle), sin(angle * 1.37) * 0.33, sin(angle))
		path += curl * (span * 0.93) + Vector3.UP * (span * 1.55)
		path.y = maxf(path.y, Land.elevation(path) + 0.22)
		for j in range(TAIL - 1, 0, -1):
			soul.trail[j] = soul.trail[j - 1]
		soul.trail[0] = path
		if t == 1.0 and soul.age - dt < soul.life:
			absorbed.emit(soul.target)
			_add_particle(_sparks, dest, _spray(0.6, 1.6, 1.4, 3.0), soul.tint, 0.15, 0.024)
		var fade := 1.0 - smoothstep(soul.life, soul.life + 0.12, soul.age)
		if fade <= 0.0:
			_souls.remove_at(i)
			continue
		for j in TAIL:
			var taper := 1.0 - float(j) / TAIL
			var width := (0.50 if j == 0 else 0.23 * taper) * fade
			var alpha := (0.95 if j == 0 else 0.35 * taper) * fade
			var delta := soul.trail[maxi(j-1, 0)] - soul.trail[j]
			var basis := Basis(Vector3.RIGHT * width, Vector3.UP, delta + Vector3.BACK * 0.00001)
			var pose := Transform3D(basis, soul.trail[j] + delta * 0.5)
			_wisps.set_instance_transform(visible_count, pose)
			_wisps.set_instance_custom_data(visible_count, Color(soul.tint, alpha))
			visible_count += 1
	_set_visible(_wisps, visible_count)


func _spray_blood(at: Vector3, dir: Vector3, reverse: bool, lethal: bool, heavy: bool) -> void:
	var out := _flat_direction(dir)
	var cut := out.cross(Vector3.UP) * (-1.0 if reverse else 1.0)
	var center := at + Vector3.UP * (1.16 if heavy else 0.96)
	var red := Color(0.55, 0.008, 0.019)
	# A dense fan follows the blade. Smaller droplets scatter all around the cut.
	var count := 28 if lethal else 10
	var phase := randf() * TAU
	for i in count:
		var spray: Vector3
		var size: float
		if i % 2 == 0:
			spray = out * randf_range(0.8, 5.3) + cut * randf_range(-2.4, 8.7)
			spray.y = randf_range(-2.1, 4.2)
			size = randf_range(0.072, 0.143)
		else:
			var angle := phase + TAU * float(i) / count + randf_range(-0.13, 0.13)
			spray = Vector3(cos(angle), 0, sin(angle)) * randf_range(3.0, 10.1)
			spray.y = randf_range(0.3, 5.7)
			size = randf_range(0.036, 0.084)
		if not lethal:
			spray *= 0.72
			size *= 0.82
		var source := center + cut * randf_range(-0.16, 0.16) + Vector3.UP * randf_range(-0.14, 0.14)
		_add_particle(_blood, source, spray, red * randf_range(0.32, 1.3),
			randf_range(0.78, 1.02), size)
	# A razor-thin flash across the point of contact.
	for side in [-1, 1]:
		_add_particle(_sparks, center, (cut + Vector3.UP * 0.24) * side * 6.8,
			GOLD if heavy else ICE, 0.115, 0.062)
	if lethal:
		for i in 4:
			var chunk := red.darkened(0.56) if i < 2 else Color(0.13, 0.19, 0.14)
			if heavy and i >= 2:
				chunk = Color(0.53, 0.31, 0.11)
			var velocity := _spray(1.2, 4.4, 1.3, 5.0) + out * 1.8 + cut
			_add_particle(_gibs, center, velocity, chunk, randf_range(0.52, 0.87), randf_range(0.15, 0.32))


func _step_blood(pool: ParticlePool, dt: float, chunks: bool) -> void:
	var i := 0
	while i < pool.count:
		var p := pool.slots[i]
		p.age += dt
		var a := p.age
		var point := p.origin + p.velocity * a - Vector3.UP * (10.5 * a * a)
		var floor_y := Land.elevation(point)
		if a >= p.life or point.y <= floor_y:
			if not chunks and a < p.life and a > 0.12 and point.y >= floor_y - 0.32 and point.length() < T.ARENA - 0.22:
				point.y = floor_y + 0.012
				_add_particle(_stains, point, p.velocity, p.tint.darkened(0.59), randf_range(1.7, 2.9), p.size * 5.1)
			pool.discard(i)
			continue
		var size := p.size * (1.0 - smoothstep(0.63, 1.0, a / p.life))
		var basis := Basis(p.axis, 13.0 * a).scaled(Vector3.ONE * size)
		if not chunks:
			var v := p.velocity - Vector3.UP * (21.0 * a)
			basis = Basis(Quaternion(Vector3.UP, v.normalized())).scaled_local(Vector3(size, size * (1.2 + 0.26 * v.length()), size))
		pool.mesh.set_instance_transform(i, Transform3D(basis, point))
		pool.mesh.set_instance_custom_data(i, p.tint)
		i += 1
	_set_visible(pool.mesh, pool.count)


func _step_stains(dt: float) -> void:
	var i := 0
	while i < _stains.count:
		var p := _stains.slots[i]
		p.age += dt
		if p.age >= p.life:
			_stains.discard(i)
			continue
		var normal := Vector3.UP
		var h := Land.elevation(p.origin)
		if h > 0.0 and h < Land.TOP:
			normal += (Vector3.RIGHT * signf(p.origin.x) if absf(p.origin.x) > Land.RIM else Vector3.BACK * signf(p.origin.z)) * Land.SLOPE
		var fade := 1.0 - smoothstep(0.48, 1.0, p.age / p.life)
		var size := p.size * (0.78 + 0.22 * fade)
		var yaw := atan2(p.velocity.x, p.velocity.z)
		var basis := Basis(Quaternion(Vector3.UP, normal.normalized())) * Basis(Vector3.UP, yaw)
		basis = basis.scaled_local(Vector3(size, 1.0, size * 1.57))
		_stains.mesh.set_instance_transform(i, Transform3D(basis, p.origin))
		_stains.mesh.set_instance_custom_data(i, Color(p.tint, fade * 0.94))
		i += 1
	_set_visible(_stains.mesh, _stains.count)
