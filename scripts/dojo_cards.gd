extends RefCounted

## Content, rank math and vector drawing for the RIFT dojo menu.
## No scene nodes, no stored state: everything here is static data or a pure
## drawing helper shared by dojo_ui.gd.

const Rules := preload("res://scripts/dojo_rules.gd")

const SPEC_COUNT: int = 4
const SKILL_COUNT: int = Rules.SKILL_COUNT
const MAX_SLOTS: int = 5

const SPEC_NAMES := ["Мастер клинка", "Дуэлянт", "Натиск", "Теневой клинок"]
const SPEC_TAGLINES := [
	"Волна, что продолжает взмах",
	"Один удар — одна цель",
	"Рывок даёт импульс для Обвала",
	"Тени сами атакуют врагов",
]
const SPEC_MECHANICS := [
	"Каждый третий взмах выпускает волну. На уровне 10 появляются две боковые дуги по 40%. Рывок на 6 м, откат 3 с.",
	"Только по капитанам. Прямые удары по одной цели наращивают урон с ×1,0 до ×2,0. Смена цели или пауза дольше 5 с сбрасывают серию, рывок её сохраняет. Откат рывка 1 с.",
	"Рывок на 6 м: 0,5 с защиты после рывка и 0,5 с после «Обвала», даже без попадания; защита не суммируется. Откат рывка 1 с. Попадание наносит 70% урона и даёт импульс: «Обвал» сильнее на 50% и шире до 3 м.",
	"Рывок оставляет одну тень. Она сама атакует врагов. С уровнем растут число теней, урон и радиус. С уровня 7 тени бьют и по кругу.",
]
const SPEC_CAPTIONS := [
	"",
	"Рывок 6 м · откат 1 с · фокус 5 с",
	"Урон растёт с уровнем · радиус 2,5 м, с импульсом 3 м",
	"Жизнь 5–12 с · сила 25–55% · сектор 120° с ур. 4",
]
const WAVE_LEVELS := [2, 4, 7, 10]
const WAVE_PERCENTS := [20, 40, 70, 100]

const ARENA_COUNTS := [7, 36, 180]
const ARENA_ELITES := [1, 2, 5]
const ARENA_SUMMARIES := ["7 врагов · 1 капитан", "36 врагов · 2 капитана", "180 врагов · 5 капитанов"]

const SKILL_NAMES := [
	"Раскол",
	"Широкий взмах",
	"Кровотечение",
	"Казнь",
	"Огненный след",
	"Гравитационный удар",
	"Эхо удара",
	"Отложенный разрез",
	"Круговой разрез",
	"Право на дуэль",
	"Разгон",
	"Теневые оковы",
]
const SKILL_SHORT := [
	"Осколки по соседям",
	"Дальше и шире",
	"Рана со временем",
	"Добивание и урон капитану",
	"Огонь после рывка",
	"Обвал и притяжение",
	"Повтор третьего удара",
	"Разрез после рывка",
	"Круг и усиление Обвала с Вихрем",
	"Отброс волной после рывка",
	"Импульс за пройденный путь",
	"Зона замедления после рывка",
]
const SKILL_COMPACT := [
	"Осколки",
	"Дальность",
	"Рана",
	"Порог",
	"Огонь",
	"Притяжение",
	"Эхо",
	"Разрез",
	"Круг",
	"Дуэль",
	"Разгон",
	"Оковы",
]
const SKILL_GENERAL := [
	"Убийство прямым ударом меча ранит соседей осколками.",
	"Взмах клинка достаёт дальше и задевает врагов на большем расстоянии.",
	"Прямой удар меча оставляет кровоточащую рану с периодическим уроном.",
	"Третий удар добивает раненого рядового врага, а капитану наносит дополнительный урон.",
	"После рывка на земле остаётся огонь, который жжёт врагов.",
	"Открывает «Обвал» другим школам. У всех школ «Обвал» стягивает врагов к месту удара вместо отбрасывания.",
	"Третий удар через короткую задержку повторяет часть урона по задетым целям.",
	"После рывка в точке старта с задержкой проходит разрез.",
	"Третий обычный взмах, даже мимо, рубит по кругу и отбрасывает. «Обвал» и «Вихрь»: +0,2 м радиуса и +10% урона за ранг.",
	"В конце рывка волна раздвигает живых врагов в стороны, не нанося им урона.",
	"Пройденный по земле путь копит импульс: каждые 2 м дают +10% к следующему обычному взмаху; импульс тратится даже при промахе.",
	"В точке старта рывка остаётся неподвижная зона, которая замедляет находящихся в ней врагов.",
]
const SKILL_GROWTH_LABELS := [
	"Урон осколков",
	"Дальность взмаха",
	"Урон раны в секунду",
	"Порог добивания",
	"Урон огня в секунду",
	"Радиус притяжения",
	"Повторный урон",
	"Урон разреза",
	"Урон круга",
	"Радиус дуэли",
	"Потолок импульса",
	"Замедление оков",
]
const SKILL_BONUS_TEXT := [
	"Убийства волной тоже дают осколки.",
	"Ширина летящей волны растёт на +10% за каждый ранг.",
	"Каждый заряд концентрации усиливает кровотечение отмеченного капитана на 20%.",
	"Каждый заряд концентрации добавляет 4 п. п. к урону «Казни» по отмеченному капитану.",
	"Рывок Натиска сквозь врагов продлевает горение с 3 до 5 с.",
	"Импульс Натиска усиливает притяжение на +50%.",
	"Каждая тень на своём 3-м попадании тоже оставляет эхо.",
	"При исчезновении или замене тень бьёт по кругу.",
	"У Мастера клинка радиус круга +1 м, а отброс — 3 м вместо 2 м.",
	"Дуэлянт щадит только капитана в фокусе, а без него — ближайшего капитана в зоне. Фокус не меняется.",
	"Рывок Натиска даёт двойной импульс за пройденный путь.",
	"У Теневого клинка зона держится у каждой активной тени, пока она жива.",
]


# ---------------------------------------------------------------------------
# Text helpers

static func wrap_lines(font: Font, text: String, width: float, font_size: int) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	if text.is_empty():
		return lines
	var paragraphs: PackedStringArray = text.split("\n", false)
	for paragraph in paragraphs:
		var words: PackedStringArray = paragraph.split(" ", false)
		var current: String = ""
		for word in words:
			var candidate: String = word if current.is_empty() else current + " " + word
			var measured: float = font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			if current.is_empty() or measured <= width:
				current = candidate
			else:
				lines.append(current)
				current = word
		if not current.is_empty():
			lines.append(current)
	return lines


static func fit_size(font: Font, text: String, max_width: float, base_px: int, min_px: int) -> int:
	var px: int = maxi(base_px, min_px)
	while px > min_px:
		var measured: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if measured <= max_width:
			break
		px -= 1
	return px


static func tracked_width(font: Font, text: String, font_size: int, tracking: float) -> float:
	var total: float = 0.0
	var count: int = text.length()
	for i in count:
		var ch: String = text.substr(i, 1)
		total += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if count > 1:
		total += tracking * float(count - 1)
	return total


static func draw_tracked(canvas: CanvasItem, font: Font, pos: Vector2, text: String, font_size: int,
		color: Color, tracking: float, align: int = 0, box_width: float = -1.0) -> float:
	var total: float = tracked_width(font, text, font_size, tracking)
	var x: float = pos.x
	if box_width > 0.0:
		if align == HORIZONTAL_ALIGNMENT_CENTER:
			x = pos.x + (box_width - total) * 0.5
		elif align == HORIZONTAL_ALIGNMENT_RIGHT:
			x = pos.x + box_width - total
	for i in text.length():
		var ch: String = text.substr(i, 1)
		canvas.draw_string(font, Vector2(x, pos.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + tracking
	return total


static func draw_lines(canvas: CanvasItem, font: Font, lines: PackedStringArray, pos: Vector2,
		font_size: int, line_height: float, color: Color) -> float:
	var y: float = pos.y
	for line in lines:
		canvas.draw_string(font, Vector2(pos.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		y += line_height
	return y


# ---------------------------------------------------------------------------
# Data accessors

static func spec_name(spec: int) -> String:
	return String(SPEC_NAMES[clampi(spec, 0, SPEC_COUNT - 1)])


static func spec_tagline(spec: int) -> String:
	return String(SPEC_TAGLINES[clampi(spec, 0, SPEC_COUNT - 1)])


static func spec_mechanic(spec: int) -> String:
	return String(SPEC_MECHANICS[clampi(spec, 0, SPEC_COUNT - 1)])


static func spec_caption(spec: int) -> String:
	return String(SPEC_CAPTIONS[clampi(spec, 0, SPEC_COUNT - 1)])


static func spec_tile_titles(spec: int) -> PackedStringArray:
	match spec:
		1:
			return PackedStringArray(["ЦЕЛЬ", "ЗАРЯД", "ПОТОЛОК"])
		2:
			return PackedStringArray(["РЫВОК", "ИМПУЛЬС", "ОБВАЛ"])
		3:
			return PackedStringArray(["ТЕНИ", "РАДИУС", "УРОН"])
	return PackedStringArray()


static func rush_slam_mult(level: int) -> float:
	return Rules.slam_mult(Rules.SPEC_RUSH, level, false)


static func rush_slam_mult_text(level: int) -> String:
	return _mult(rush_slam_mult(level))


static func _mult(value: float) -> String:
	return ("×%.2f" % value).replace(".", ",")


static func shadow_cap(level: int) -> int:
	return Rules.shadow_cap(level)


static func shadow_pct(level: int) -> int:
	return roundi(Rules.shadow_pct(level) * 100.0)


static func shadow_radius(level: int) -> float:
	return Rules.shadow_radius(level)


static func spec_tile_values(spec: int, level: int = 2) -> PackedStringArray:
	match spec:
		1:
			return PackedStringArray(["1", "+20 п.п.", "×2,0"])
		2:
			return PackedStringArray(["70%", "+50%", rush_slam_mult_text(level)])
		3:
			return PackedStringArray([
				str(shadow_cap(level)),
				_metres(shadow_radius(level)),
				"%d%%" % shadow_pct(level),
			])
	return PackedStringArray()


static func wave_index(level: int) -> int:
	return maxi(0, Rules.wave_tier(level))


static func wave_percent(level: int) -> int:
	return roundi(Rules.wave_pct(Rules.wave_tier(level)) * 100.0)


static func wave_level(index: int) -> int:
	return int(WAVE_LEVELS[clampi(index, 0, 3)])


static func wave_percent_at(index: int) -> int:
	return roundi(Rules.wave_pct(clampi(index, 0, 3)) * 100.0)


static func arena_count(index: int) -> int:
	return int(ARENA_COUNTS[clampi(index, 0, 2)])


static func arena_elites(index: int) -> int:
	return int(ARENA_ELITES[clampi(index, 0, 2)])


static func arena_summary(index: int) -> String:
	return String(ARENA_SUMMARIES[clampi(index, 0, 2)])


static func skill_name(id: int) -> String:
	return String(SKILL_NAMES[clampi(id, 0, SKILL_COUNT - 1)])


static func skill_school(id: int) -> int:
	return int(Rules.SKILL_OWNER[clampi(id, 0, SKILL_COUNT - 1)])


static func skill_short(id: int) -> String:
	return String(SKILL_SHORT[clampi(id, 0, SKILL_COUNT - 1)])


static func skill_compact(id: int) -> String:
	return String(SKILL_COMPACT[clampi(id, 0, SKILL_COUNT - 1)])


static func skill_general(id: int) -> String:
	return String(SKILL_GENERAL[clampi(id, 0, SKILL_COUNT - 1)])


static func skill_growth_label(id: int) -> String:
	return String(SKILL_GROWTH_LABELS[clampi(id, 0, SKILL_COUNT - 1)])


static func skill_bonus_title(id: int) -> String:
	return "Бонус школы · " + spec_name(skill_school(id))


static func split_percent(rank: int) -> int:
	return roundi(Rules.split_pct(maxi(1, rank)) * 100.0)


static func wide_reach(rank: int) -> int:
	return 15 + 10 * (maxi(1, rank) - 1)


static func wide_wave_width(rank: int) -> int:
	return roundi((Rules.wide_mult(maxi(0, rank)) - 1.0) * 100.0)


static func bleed_percent(rank: int) -> int:
	return roundi(Rules.bleed_pct(maxi(1, rank)) * 100.0)


static func execute_threshold(rank: int) -> int:
	return roundi(Rules.execute_threshold(maxi(1, rank), 0) * 100.0)


static func fire_percent(rank: int) -> int:
	return roundi(Rules.fire_pct(maxi(1, rank)) * 100.0)


static func gravity_radius(rank: int) -> float:
	return Rules.gravity_radius(maxi(1, rank))


static func echo_percent(rank: int) -> int:
	return roundi(Rules.echo_pct(maxi(1, rank)) * 100.0)


static func delayed_percent(rank: int) -> int:
	return roundi(Rules.delayed_pct(maxi(1, rank)) * 100.0)


static func circle_percent(rank: int) -> int:
	return roundi(Rules.circle_pct(maxi(1, rank)) * 100.0)


static func circle_radius(rank: int, spec: int) -> float:
	return Rules.circle_radius(maxi(1, rank), spec)


static func circle_push(spec: int) -> float:
	return Rules.circle_push(spec)


static func circle_area_bonus(rank: int) -> float:
	return Rules.area_bonus(maxi(0, rank))


static func circle_area_percent(rank: int) -> int:
	return roundi((Rules.area_mult(maxi(0, rank)) - 1.0) * 100.0)


static func duel_radius(rank: int) -> float:
	return Rules.duel_radius(maxi(1, rank))


static func duel_push(rank: int) -> float:
	return Rules.duel_push(maxi(1, rank))


static func momentum_percent(rank: int) -> int:
	return roundi(Rules.momentum_cap(maxi(1, rank)) * 100.0)


static func shackle_percent(rank: int) -> int:
	return roundi(Rules.shackle_slow(maxi(1, rank)) * 100.0)


static func _metres(value: float) -> String:
	var rounded: float = roundf(value)
	if absf(value - rounded) < 0.001:
		return "%d м" % int(rounded)
	return ("%.1f м" % value).replace(".", ",")


static func _seconds(value: float) -> String:
	var rounded: float = roundf(value)
	if absf(value - rounded) < 0.001:
		return "%d с" % int(rounded)
	return ("%.1f с" % value).replace(".", ",")


static func skill_value_text(id: int, rank: int) -> String:
	if rank <= 0:
		return "—"
	match id:
		0:
			return "%d%%" % split_percent(rank)
		1:
			return "+%d%%" % wide_reach(rank)
		2:
			return "%d%%/с" % bleed_percent(rank)
		3:
			return "%d%%" % execute_threshold(rank)
		4:
			return "%d%%/с" % fire_percent(rank)
		5:
			return _metres(gravity_radius(rank))
		6:
			return "%d%%" % echo_percent(rank)
		7:
			return "%d%%" % delayed_percent(rank)
		8:
			return "%d%%" % circle_percent(rank)
		9:
			return _metres(duel_radius(rank))
		10:
			return "%d%%" % momentum_percent(rank)
		11:
			return "%d%%" % shackle_percent(rank)
	return "—"


static func skill_note(id: int, after_rank: int, spec: int = -1) -> String:
	var next_rank: int = maxi(1, after_rank)
	match id:
		0:
			var base_m: String = _metres(Rules.split_radius(next_rank))
			if next_rank >= Rules.SPLIT_BIG_RANK:
				return "Радиус осколков %s · с %d ранга." % [base_m, Rules.SPLIT_BIG_RANK]
			var big_m: String = _metres(Rules.split_radius(Rules.SPLIT_BIG_RANK))
			return "Радиус %s · на %d ранге %s." % [base_m, Rules.SPLIT_BIG_RANK, big_m]
		1:
			var first_pct: int = wide_reach(1)
			var step_pct: int = wide_reach(2) - wide_reach(1)
			return "Первый ранг +%d%%, каждый следующий +%d п.п." % [first_pct, step_pct]
		2:
			return "До %d стаков · длительность %s." % [Rules.BLEED_MAX_STACKS, _seconds(Rules.BLEED_TIME)]
		3:
			var elite_pct: int = roundi(Rules.execute_elite_pct(next_rank, 0) * 100.0)
			var cap_pct: int = roundi(Rules.EXECUTE_CAP * 100.0)
			return "Капитану +%d%% урона · порог до %d%%" % [elite_pct, cap_pct]
		4:
			return "Горит %s · рывок Натиска сквозь врагов — %s." % [_seconds(Rules.fire_life(false)), _seconds(Rules.fire_life(true))]
		5:
			return "Откат «Обвала» у Натиска 3 с, у остальных 6 с."
		6:
			return "Через %s после третьего попадания." % _seconds(Rules.ECHO_DELAY)
		7:
			return "Через %s после рывка · зона %s." % [_seconds(Rules.DELAYED_DELAY), _metres(Rules.DELAYED_RADIUS)]
		8:
			return "Радиус %s · отброс %s · тяжёлые сопротивляются." % [
				_metres(Rules.circle_radius(next_rank, spec)), _metres(Rules.circle_push(spec)),
			]
		9:
			return "Радиус %s · отброс %s · без урона." % [
				_metres(Rules.duel_radius(next_rank)), _metres(Rules.duel_push(next_rank)),
			]
		10:
			return "Каждые 2 м пути — +10%% к взмаху · потолок %d%%." % momentum_percent(next_rank)
		11:
			return "Радиус %s · длительность %s · не складывается." % [
				_metres(Rules.SHACKLE_RADIUS), _seconds(Rules.SHACKLE_LIFE),
			]
	return ""


static func skill_bonus_text(id: int, spec: int, rank: int) -> String:
	var base: String = String(SKILL_BONUS_TEXT[clampi(id, 0, SKILL_COUNT - 1)])
	if id == 1 and spec == skill_school(id):
		var step_pct: int = wide_wave_width(1)
		if rank <= 0:
			return "После выбора +%d%% ширины волны, затем ещё +%d%% за каждый ранг." % [step_pct, step_pct]
		return "Ширина волны +%d%% → +%d%%." % [wide_wave_width(rank), wide_wave_width(rank + 1)]
	return base


static func skill_grid_pair(id: int, rank: int) -> String:
	if rank <= 0:
		return skill_value_text(id, 1)
	if id == 5:
		var current_m: String = _metres(gravity_radius(rank)).replace(" м", "")
		var next_m: String = _metres(gravity_radius(rank + 1)).replace(" м", "")
		return "%s → %s м" % [current_m, next_m]
	return "%s → %s" % [skill_value_text(id, rank), skill_value_text(id, rank + 1)]


# ---------------------------------------------------------------------------
# Shape helpers

static func _diamond4(center: Vector2, radius: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius, 0.0),
	])


static func _diamond5(center: Vector2, radius: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius, 0.0),
		center + Vector2(0.0, -radius),
	])


static func diamond(canvas: CanvasItem, center: Vector2, radius: float, color: Color, filled: bool) -> void:
	if filled:
		canvas.draw_colored_polygon(_diamond4(center, radius), color)
	else:
		canvas.draw_polyline(_diamond5(center, radius), color, 1.4, true)


static func ring_diamond(canvas: CanvasItem, center: Vector2, outer: float, inner: float, color: Color) -> void:
	canvas.draw_colored_polygon(_diamond4(center, outer), color)
	canvas.draw_colored_polygon(_diamond4(center, inner), Color(color.r, color.g, color.b, color.a * 0.35))


static func gradient_rect(canvas: CanvasItem, rect: Rect2, top: Color, bottom: Color) -> void:
	var x0: float = rect.position.x
	var y0: float = rect.position.y
	var x1: float = x0 + rect.size.x
	var y1: float = y0 + rect.size.y
	var points: PackedVector2Array = PackedVector2Array([
		Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1),
	])
	var colors: PackedColorArray = PackedColorArray([top, top, bottom, bottom])
	canvas.draw_polygon(points, colors)


static func gradient_rect_h(canvas: CanvasItem, rect: Rect2, left: Color, right: Color) -> void:
	var x0: float = rect.position.x
	var y0: float = rect.position.y
	var x1: float = x0 + rect.size.x
	var y1: float = y0 + rect.size.y
	var points: PackedVector2Array = PackedVector2Array([
		Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1),
	])
	var colors: PackedColorArray = PackedColorArray([left, right, right, left])
	canvas.draw_polygon(points, colors)


static func soft_glow(canvas: CanvasItem, center: Vector2, radius: float, color: Color, strength: float, layers: int = 8) -> void:
	for i in range(layers, 0, -1):
		var t: float = float(i) / float(layers)
		var alpha: float = strength * (1.0 - t * 0.72) / float(layers) * 2.2
		canvas.draw_circle(center, radius * t, Color(color.r, color.g, color.b, alpha))


static func refresh_icon(canvas: CanvasItem, center: Vector2, radius: float, color: Color, width: float) -> void:
	var start_angle: float = -PI * 0.78
	var end_angle: float = PI * 0.62
	var points: PackedVector2Array = PackedVector2Array()
	var steps: int = 20
	for i in steps + 1:
		var a: float = lerpf(start_angle, end_angle, float(i) / float(steps))
		points.append(center + Vector2(cos(a), sin(a)) * radius)
	canvas.draw_polyline(points, color, width, true)
	var radial: Vector2 = Vector2(cos(end_angle), sin(end_angle))
	var tangent: Vector2 = Vector2(-sin(end_angle), cos(end_angle))
	var tip: Vector2 = center + radial * radius + tangent * radius * 0.62
	var base: Vector2 = center + radial * radius + tangent * radius * 0.06
	canvas.draw_colored_polygon(PackedVector2Array([
		tip, base + radial * radius * 0.46, base - radial * radius * 0.46,
	]), color)


static func play_icon(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([
		center + Vector2(-radius * 0.42, -radius * 0.62),
		center + Vector2(radius * 0.62, 0.0),
		center + Vector2(-radius * 0.42, radius * 0.62),
	]), color)


# ---------------------------------------------------------------------------
# Emblems and skill glyphs

static func draw_spec_emblem(canvas: CanvasItem, spec: int, c: Vector2, r: float, color: Color, secondary: Color) -> void:
	match spec:
		0:
			# Crescent waves behind a raised blade.
			canvas.draw_arc(c + Vector2(-0.22 * r, 0.02 * r), 0.80 * r, -0.95, 0.55, 22,
				Color(color.r, color.g, color.b, 0.52), maxf(1.1, r * 0.075), true)
			canvas.draw_arc(c + Vector2(-0.22 * r, 0.02 * r), 0.56 * r, -0.90, 0.50, 18,
				Color(color.r, color.g, color.b, 0.92), maxf(1.3, r * 0.085), true)
			canvas.draw_colored_polygon(PackedVector2Array([
				c + Vector2(-0.11 * r, 0.20 * r), c + Vector2(0.0, -0.82 * r), c + Vector2(0.11 * r, 0.20 * r),
			]), color)
			canvas.draw_line(c + Vector2(0.0, -0.68 * r), c + Vector2(0.0, 0.10 * r),
				Color(1.0, 1.0, 1.0, 0.36), maxf(1.0, r * 0.035), true)
			canvas.draw_line(c + Vector2(-0.32 * r, 0.22 * r), c + Vector2(0.32 * r, 0.22 * r),
				secondary, maxf(1.4, r * 0.09), true)
			canvas.draw_line(c + Vector2(0.0, 0.22 * r), c + Vector2(0.0, 0.62 * r),
				color, maxf(1.6, r * 0.10), true)
			canvas.draw_circle(c + Vector2(0.0, 0.72 * r), 0.09 * r, secondary)
		1:
			# Focus reticle with a diamond lock and a single marked centre.
			canvas.draw_arc(c, 0.64 * r, 0.0, TAU, 36,
				Color(color.r, color.g, color.b, 0.92), maxf(1.4, r * 0.085), true)
			canvas.draw_arc(c, 0.50 * r, -2.55, -1.75, 10,
				Color(color.r, color.g, color.b, 0.28), maxf(1.0, r * 0.045), true)
			canvas.draw_arc(c, 0.50 * r, 0.59, 1.39, 10,
				Color(color.r, color.g, color.b, 0.28), maxf(1.0, r * 0.045), true)
			canvas.draw_polyline(_diamond5(c, 0.27 * r), color.lightened(0.12), maxf(1.3, r * 0.075), true)
			canvas.draw_circle(c, 0.10 * r, secondary)
			for k in 4:
				var ang: float = float(k) * PI * 0.5
				var dir: Vector2 = Vector2(cos(ang), sin(ang))
				canvas.draw_line(c + dir * 0.48 * r, c + dir * 0.98 * r, color,
					maxf(1.4, r * 0.09), true)
		2:
			# Triple speed chevron followed by a sharp impact diamond.
			var alphas: Array[float] = [0.43, 0.70, 1.0]
			for k in 3:
				var ox: float = (-0.34 + float(k) * 0.36) * r
				canvas.draw_polyline(PackedVector2Array([
					c + Vector2(ox - 0.30 * r, -0.56 * r),
					c + Vector2(ox + 0.12 * r, 0.0),
					c + Vector2(ox - 0.30 * r, 0.56 * r),
				]), Color(color.r, color.g, color.b, alphas[k]), maxf(1.6, r * 0.14), true)
			canvas.draw_colored_polygon(_diamond4(c + Vector2(0.74 * r, 0.0), 0.13 * r), secondary)
			canvas.draw_line(c + Vector2(-0.58 * r, 0.72 * r), c + Vector2(-0.16 * r, 0.72 * r),
				Color(color.r, color.g, color.b, 0.35), maxf(1.0, r * 0.05), true)
		3:
			# Two cloaked silhouettes: the stationary copy and the striking owner.
			var rear: Vector2 = c + Vector2(-0.30 * r, 0.04 * r)
			var rear_tint: Color = Color(color.r, color.g, color.b, 0.50)
			canvas.draw_arc(rear + Vector2(0.0, -0.25 * r), 0.16 * r, 0.0, TAU, 18,
				rear_tint, maxf(1.1, r * 0.065), true)
			canvas.draw_polyline(PackedVector2Array([
				rear + Vector2(0.0, -0.04 * r), rear + Vector2(0.23 * r, 0.27 * r),
				rear + Vector2(0.0, 0.72 * r), rear + Vector2(-0.23 * r, 0.27 * r),
				rear + Vector2(0.0, -0.04 * r),
			]), rear_tint, maxf(1.1, r * 0.065), true)
			canvas.draw_circle(c + Vector2(-0.04 * r, -0.41 * r), 0.038 * r, Color(color.r, color.g, color.b, 0.68))
			canvas.draw_circle(c + Vector2(0.06 * r, -0.47 * r), 0.032 * r, Color(color.r, color.g, color.b, 0.42))
			var main: Vector2 = c + Vector2(0.26 * r, 0.0)
			canvas.draw_circle(main + Vector2(0.0, -0.30 * r), 0.19 * r, color)
			canvas.draw_line(main + Vector2(-0.085 * r, -0.30 * r), main + Vector2(0.085 * r, -0.30 * r),
				Color(secondary.r, secondary.g, secondary.b, 0.80), maxf(1.0, r * 0.042), true)
			canvas.draw_colored_polygon(PackedVector2Array([
				main + Vector2(0.0, -0.06 * r), main + Vector2(0.26 * r, 0.28 * r),
				main + Vector2(0.0, 0.78 * r), main + Vector2(-0.26 * r, 0.28 * r),
			]), Color(color.r, color.g, color.b, 0.94))
			canvas.draw_polyline(PackedVector2Array([
				main + Vector2(0.0, -0.06 * r), main + Vector2(0.26 * r, 0.28 * r), main + Vector2(0.0, 0.78 * r),
			]), Color(secondary.r, secondary.g, secondary.b, 0.50), maxf(1.0, r * 0.04), true)


static func draw_emblem_badge(canvas: CanvasItem, spec: int, c: Vector2, r: float, accent: Color,
		secondary: Color, hover: float = 0.0) -> void:
	var h: float = clampf(hover, 0.0, 1.0)
	canvas.draw_circle(c, r, Color(accent.r, accent.g, accent.b, 0.09 + 0.08 * h))
	canvas.draw_arc(c, r - 0.5, 0.0, TAU, 44, Color(accent.r, accent.g, accent.b, 0.46 + 0.42 * h),
		maxf(1.2, r * 0.040), true)
	canvas.draw_arc(c, r * 0.87, 0.0, TAU, 36, Color(accent.r, accent.g, accent.b, 0.16 + 0.10 * h),
		maxf(1.0, r * 0.022), true)
	for k in 4:
		var ang: float = PI * 0.25 + float(k) * PI * 0.5
		var p: Vector2 = c + Vector2(cos(ang), sin(ang)) * r * 0.93
		canvas.draw_colored_polygon(_diamond4(p, maxf(1.4, r * 0.040)),
			Color(accent.r, accent.g, accent.b, 0.72 + 0.25 * h))
	draw_spec_emblem(canvas, spec, c, r * 0.70, accent, secondary)


static func draw_skill_glyph(canvas: CanvasItem, id: int, c: Vector2, r: float, color: Color) -> void:
	match id:
		0:
			# Split: a cracked core sending four shards outward.
			canvas.draw_colored_polygon(_diamond4(c, 0.25 * r), color)
			canvas.draw_colored_polygon(_diamond4(c, 0.12 * r), Color(color.lightened(0.5), 0.85))
			for k in 4:
				var ang: float = PI * 0.25 + float(k) * PI * 0.5
				var dir: Vector2 = Vector2(cos(ang), sin(ang))
				canvas.draw_line(c + dir * 0.42 * r, c + dir * 0.86 * r,
					Color(color.r, color.g, color.b, 0.90), maxf(1.2, r * 0.075), true)
				canvas.draw_colored_polygon(_diamond4(c + dir * 0.92 * r, 0.11 * r), color.lightened(0.25))
			canvas.draw_arc(c, 0.58 * r, -0.42, 0.38, 10, Color(color.lightened(0.45), 0.45),
				maxf(1.0, r * 0.04), true)
		1:
			# Wide swing: three widening arcs launched from the blade origin.
			var origin: Vector2 = c + Vector2(-0.42 * r, 0.0)
			canvas.draw_circle(origin, 0.13 * r, color.lightened(0.32))
			canvas.draw_arc(origin, 0.56 * r, -1.05, 1.05, 18, color, maxf(1.4, r * 0.11), true)
			canvas.draw_arc(origin, 0.90 * r, -0.95, 0.95, 24,
				Color(color.r, color.g, color.b, 0.78), maxf(1.3, r * 0.10), true)
			canvas.draw_arc(origin, 1.20 * r, -0.82, 0.82, 26,
				Color(color.r, color.g, color.b, 0.46), maxf(1.1, r * 0.08), true)
		2:
			# Bleed: a drop and two falling beads.
			var drop: PackedVector2Array = PackedVector2Array([
				c + Vector2(0.0, -0.95 * r), c + Vector2(0.24 * r, -0.42 * r),
				c + Vector2(0.50 * r, 0.04 * r), c + Vector2(0.48 * r, 0.44 * r),
				c + Vector2(0.24 * r, 0.74 * r), c + Vector2(0.0, 0.82 * r),
				c + Vector2(-0.28 * r, 0.72 * r), c + Vector2(-0.50 * r, 0.40 * r),
				c + Vector2(-0.46 * r, 0.0), c + Vector2(-0.22 * r, -0.44 * r),
			])
			canvas.draw_colored_polygon(drop, color)
			canvas.draw_arc(c + Vector2(-0.06 * r, 0.25 * r), 0.25 * r, 0.35, 2.05, 10,
				Color(color.lightened(0.52), 0.85), maxf(1.1, r * 0.07), true)
			canvas.draw_circle(c + Vector2(0.52 * r, 0.76 * r), 0.10 * r, Color(color.r, color.g, color.b, 0.76))
			canvas.draw_circle(c + Vector2(-0.54 * r, 0.62 * r), 0.08 * r, Color(color.r, color.g, color.b, 0.58))
		3:
			# Execute: a downward sword crossing the threshold line.
			var bar_y: float = c.y + 0.58 * r
			canvas.draw_line(Vector2(c.x - 0.72 * r, bar_y), Vector2(c.x + 0.72 * r, bar_y),
				Color(color.r, color.g, color.b, 0.40), maxf(1.2, r * 0.07), true)
			canvas.draw_line(c + Vector2(0.0, -0.92 * r), c + Vector2(0.0, -0.50 * r),
				color, maxf(1.4, r * 0.10), true)
			canvas.draw_circle(c + Vector2(0.0, -0.94 * r), 0.09 * r, color)
			canvas.draw_line(c + Vector2(-0.42 * r, -0.48 * r), c + Vector2(0.42 * r, -0.48 * r),
				color, maxf(1.4, r * 0.10), true)
			canvas.draw_colored_polygon(PackedVector2Array([
				c + Vector2(-0.18 * r, -0.40 * r), c + Vector2(0.18 * r, -0.40 * r),
				c + Vector2(0.16 * r, 0.28 * r), c + Vector2(0.0, 0.86 * r),
				c + Vector2(-0.16 * r, 0.28 * r),
			]), color.lightened(0.06))
			canvas.draw_line(c + Vector2(0.0, -0.32 * r), c + Vector2(0.0, 0.62 * r),
				Color(1.0, 1.0, 1.0, 0.32), maxf(1.0, r * 0.035), true)
		4:
			# Fire: an outer flame with a bright inner tongue.
			var flame: PackedVector2Array = PackedVector2Array([
				c + Vector2(0.04 * r, -0.94 * r), c + Vector2(0.34 * r, -0.46 * r),
				c + Vector2(0.58 * r, -0.02 * r), c + Vector2(0.52 * r, 0.42 * r),
				c + Vector2(0.26 * r, 0.74 * r), c + Vector2(0.0, 0.86 * r),
				c + Vector2(-0.28 * r, 0.74 * r), c + Vector2(-0.54 * r, 0.42 * r),
				c + Vector2(-0.56 * r, -0.02 * r), c + Vector2(-0.38 * r, -0.42 * r),
			])
			canvas.draw_colored_polygon(flame, color)
			canvas.draw_colored_polygon(PackedVector2Array([
				c + Vector2(0.02 * r, -0.28 * r), c + Vector2(0.23 * r, 0.10 * r),
				c + Vector2(0.26 * r, 0.38 * r), c + Vector2(0.10 * r, 0.62 * r),
				c + Vector2(0.0, 0.68 * r), c + Vector2(-0.14 * r, 0.62 * r),
				c + Vector2(-0.28 * r, 0.38 * r), c + Vector2(-0.22 * r, 0.08 * r),
			]), Color(color.lightened(0.45), 0.92))
		5:
			# Gravity: a heavy core pulling fragments inward along broken arcs.
			canvas.draw_circle(c, 0.14 * r, color.lightened(0.30))
			canvas.draw_arc(c, 0.42 * r, 0.35, 2.70, 16, color, maxf(1.3, r * 0.09), true)
			canvas.draw_arc(c, 0.72 * r, -2.75, -0.55, 20, Color(color.r, color.g, color.b, 0.76),
				maxf(1.3, r * 0.085), true)
			canvas.draw_arc(c, 0.98 * r, -0.15, 2.10, 24, Color(color.r, color.g, color.b, 0.48),
				maxf(1.2, r * 0.075), true)
			for k in 4:
				var ang: float = float(k) * PI * 0.5
				var dir: Vector2 = Vector2(cos(ang), sin(ang))
				var side: Vector2 = Vector2(-dir.y, dir.x) * r * 0.11
				var tip: Vector2 = c + dir * 0.68 * r
				var base: Vector2 = c + dir * 0.92 * r
				canvas.draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), color.lightened(0.18))
		6:
			# Echo: three delayed ripples leaving the strike point.
			var origin: Vector2 = c + Vector2(-0.48 * r, 0.0)
			canvas.draw_circle(origin, 0.15 * r, color.lightened(0.32))
			canvas.draw_arc(origin, 0.50 * r, -0.82, 0.82, 16, color, maxf(1.4, r * 0.105), true)
			canvas.draw_arc(origin, 0.84 * r, -0.78, 0.78, 20, Color(color.r, color.g, color.b, 0.74),
				maxf(1.3, r * 0.09), true)
			canvas.draw_arc(origin, 1.18 * r, -0.70, 0.70, 24, Color(color.r, color.g, color.b, 0.46),
				maxf(1.2, r * 0.08), true)
			canvas.draw_colored_polygon(_diamond4(c + Vector2(0.78 * r, -0.56 * r), 0.07 * r),
				Color(color.r, color.g, color.b, 0.7))
		7:
			# Delayed cut: a clock face crossed by the arriving slash.
			canvas.draw_arc(c, 0.68 * r, 0.0, TAU, 28, Color(color.r, color.g, color.b, 0.86),
				maxf(1.4, r * 0.085), true)
			canvas.draw_circle(c, 0.09 * r, color.lightened(0.32))
			canvas.draw_line(c, c + Vector2(0.0, -0.42 * r), color, maxf(1.4, r * 0.085), true)
			canvas.draw_line(c, c + Vector2(0.30 * r, 0.10 * r), color, maxf(1.4, r * 0.085), true)
			canvas.draw_line(c + Vector2(-0.88 * r, -0.76 * r), c + Vector2(0.86 * r, 0.82 * r),
				Color(color.lightened(0.45), 0.95), maxf(1.5, r * 0.10), true)
		8:
			# Circle cut: a three-part spinning ring with outward shove blades.
			for k in 3:
				var arc_start: float = float(k) * TAU / 3.0 - 0.44
				canvas.draw_arc(c, 0.72 * r, arc_start, arc_start + 0.88, 12,
					Color(color.r, color.g, color.b, 0.95), maxf(1.5, r * 0.125), true)
			for k in 3:
				var shove_angle: float = float(k) * TAU / 3.0 + 0.48
				var shove_dir: Vector2 = Vector2(cos(shove_angle), sin(shove_angle))
				var shove_side: Vector2 = Vector2(-shove_dir.y, shove_dir.x) * r * 0.13
				var shove_base: Vector2 = c + shove_dir * 0.50 * r
				var shove_tip: Vector2 = c + shove_dir * 1.02 * r
				canvas.draw_colored_polygon(PackedVector2Array([shove_tip, shove_base + shove_side, shove_base - shove_side]),
					color.lightened(0.20))
			canvas.draw_colored_polygon(_diamond4(c, 0.20 * r), color.lightened(0.35))
		9:
			# Duel: a spared focus diamond pushing two sides outward.
			canvas.draw_polyline(_diamond5(c, 0.29 * r), color.lightened(0.15), maxf(1.4, r * 0.095), true)
			canvas.draw_circle(c, 0.09 * r, color.lightened(0.32))
			for k in 2:
				var side_sign: float = -1.0 if k == 0 else 1.0
				var shaft_start: Vector2 = c + Vector2(side_sign * 0.44 * r, 0.0)
				var shaft_end: Vector2 = c + Vector2(side_sign * 0.94 * r, 0.0)
				canvas.draw_line(shaft_start, shaft_end, color, maxf(1.5, r * 0.115), true)
				canvas.draw_colored_polygon(PackedVector2Array([
					c + Vector2(side_sign * 1.06 * r, 0.0),
					shaft_end + Vector2(0.0, -0.22 * r),
					shaft_end + Vector2(0.0, 0.22 * r),
				]), color.lightened(0.18))
		10:
			# Momentum: a grounded trail arcing into a fast rising arrow.
			var trail: PackedVector2Array = PackedVector2Array([
				c + Vector2(-0.94 * r, 0.68 * r), c + Vector2(-0.42 * r, 0.68 * r),
				c + Vector2(0.06 * r, 0.46 * r), c + Vector2(0.48 * r, 0.08 * r),
			])
			canvas.draw_polyline(trail, Color(color.r, color.g, color.b, 0.56), maxf(1.2, r * 0.075), true)
			canvas.draw_circle(c + Vector2(-0.72 * r, 0.68 * r), 0.08 * r, Color(color.r, color.g, color.b, 0.65))
			canvas.draw_circle(c + Vector2(-0.34 * r, 0.62 * r), 0.08 * r, Color(color.r, color.g, color.b, 0.82))
			canvas.draw_circle(c + Vector2(0.06 * r, 0.42 * r), 0.08 * r, color.lightened(0.25))
			canvas.draw_line(c + Vector2(-0.34 * r, 0.20 * r), c + Vector2(0.50 * r, -0.62 * r),
				color, maxf(1.6, r * 0.12), true)
			canvas.draw_colored_polygon(PackedVector2Array([
				c + Vector2(0.66 * r, -0.78 * r), c + Vector2(0.12 * r, -0.62 * r),
				c + Vector2(0.50 * r, -0.18 * r),
			]), color.lightened(0.18))
			canvas.draw_polyline(PackedVector2Array([
				c + Vector2(-0.74 * r, -0.48 * r), c + Vector2(-0.30 * r, -0.34 * r),
				c + Vector2(-0.46 * r, 0.06 * r),
			]), Color(color.r, color.g, color.b, 0.62), maxf(1.3, r * 0.085), true)
		11:
			# Shadow shackles: a lock held inside a slowing zone ring.
			canvas.draw_arc(c, 0.86 * r, 0.0, TAU, 32, Color(color.r, color.g, color.b, 0.90),
				maxf(1.4, r * 0.095), true)
			for k in 4:
				var link_angle: float = float(k) * PI * 0.5 + PI * 0.25
				var link_pos: Vector2 = c + Vector2(cos(link_angle), sin(link_angle)) * 0.86 * r
				canvas.draw_circle(link_pos, 0.10 * r, color.lightened(0.25))
			canvas.draw_arc(c + Vector2(0.0, -0.08 * r), 0.30 * r, PI, TAU, 16,
				color.lightened(0.18), maxf(1.5, r * 0.105), true)
			canvas.draw_colored_polygon(PackedVector2Array([
				c + Vector2(-0.34 * r, -0.06 * r), c + Vector2(0.34 * r, -0.06 * r),
				c + Vector2(0.34 * r, 0.48 * r), c + Vector2(-0.34 * r, 0.48 * r),
			]), color)
			canvas.draw_circle(c + Vector2(0.0, 0.20 * r), 0.09 * r, Color(0.03, 0.06, 0.10, 0.88))
			canvas.draw_line(c + Vector2(0.0, 0.22 * r), c + Vector2(0.0, 0.36 * r),
				Color(0.03, 0.06, 0.10, 0.88), maxf(1.2, r * 0.07), true)


static func draw_glyph_badge(canvas: CanvasItem, id: int, c: Vector2, r: float, accent: Color, hover: float = 0.0) -> void:
	var h: float = clampf(hover, 0.0, 1.0)
	canvas.draw_circle(c, r, Color(accent.r, accent.g, accent.b, 0.075 + 0.075 * h))
	canvas.draw_arc(c, r - 0.5, 0.0, TAU, 40, Color(accent.r, accent.g, accent.b, 0.40 + 0.40 * h),
		maxf(1.2, r * 0.05), true)
	canvas.draw_arc(c, r * 0.85, 0.0, TAU, 32, Color(accent.r, accent.g, accent.b, 0.14 + 0.10 * h),
		maxf(1.0, r * 0.028), true)
	draw_skill_glyph(canvas, id, c, r * 0.68, accent.lightened(0.05 + 0.08 * h))
