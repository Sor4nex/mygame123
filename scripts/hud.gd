extends Control

const Land := preload("res://scripts/terrain.gd")

const T := preload("res://scripts/tuning.gd")
const WaveRun := preload("res://scripts/wave_run.gd")
const Progress := preload("res://scripts/run_progress.gd")
const EnemyHealthBars := preload("res://scripts/enemy_health_bars.gd")
const Horde := preload("res://scripts/horde.gd")
const DojoView := preload("res://scripts/dojo_view.gd")
const DojoCards := preload("res://scripts/dojo_cards.gd")
const Rules := preload("res://scripts/dojo_rules.gd")
const INK := Color("0c1420ed")
const IVORY := Color("fff3dc")
const GOLD := Color("f6c67c")
const AQUA := Color("6cf7df")
const ORANGE := Color("ff9a58")
const VIOLET := Color("b58cff")
const CRIMSON := Color("ff6f7d")
const DUST := Color("b7c8d6")
const LINE := Color("6c858c")
const DOJO_SCHOOLS := DojoCards.SPEC_NAMES
const DOJO_SCHOOL_COLORS := [Color("f6c67c"), Color("6cf7df"), Color("ff9a58"), Color("b58cff")]
const DOJO_EFFECT_LIMIT := 96
const SK_MOMENTUM := 10
const SHOWCASE_TABS := ["1  НАЧАЛО", "2  СЕРЕДИНА", "3  ФИНАЛ"]
const SHOWCASE_BUILDS := ["Усиленный клинок", "Дуэлянт", "Натиск", "Гроза"]
const SHOWCASE_BENEFITS := [
	"+20% к дальности взмаха",
	"усиленный критический удар по одной цели",
	"рывок наносит урон врагам",
	"цепная молния перескакивает между врагами",
]
const SHOWCASE_MIX := [
	"Начало — обычные враги. Держите дистанцию и пробуйте серию из трёх взмахов.",
	"Середина — рядовые, бронированные, громилы и быстрые оранжевые бегуны. Красный круг — удар громилы, выйдите из зоны.",
	"Финал — плотная толпа, бронированные, громилы и быстрые оранжевые бегуны. Красный круг — удар громилы, не стойте в нём.",
]
var g
const Streak := preload("res://scripts/streak.gd")
var streak: Streak
var health_bars := EnemyHealthBars.new()
var font := SystemFont.new()
var heavy := SystemFont.new()
var _dojo_view: DojoView = null
var _dojo_menu_was_open: bool = false

func setup(game) -> void:
	g = game
	streak = Streak.new()
	add_child(streak)
	health_bars.reset()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font.font_names = PackedStringArray(["Segoe UI", "Arial"])
	heavy.font_names = font.font_names
	heavy.font_weight = 700

func _process(delta: float) -> void:
	if g and g.combat:
		var dojo: bool = _is_dojo()
		var menu_open: bool = dojo and String(g.lab.menu) != ""
		if dojo:
			_ensure_dojo_view()
		else:
			_release_dojo_view()
		if menu_open:
			if not _dojo_menu_was_open:
				_dojo_menu_was_open = true
				queue_redraw()
			return
		if _dojo_menu_was_open:
			_dojo_menu_was_open = false
			queue_redraw()
		streak.step(delta, g)
		health_bars.step(delta, g)
	queue_redraw()

func _is_dojo() -> bool:
	return g != null and "lab" in g and g.lab != null

func _release_dojo_view() -> void:
	if _dojo_view == null:
		return
	if is_instance_valid(_dojo_view):
		_dojo_view.queue_free()
	_dojo_view = null

func _exit_tree() -> void:
	_release_dojo_view()

func _ensure_dojo_view() -> void:
	var lab: Variant = g.lab
	if int(lab.spec) != 3:
		_release_dojo_view()
		return
	if _dojo_view != null and is_instance_valid(_dojo_view):
		return
	_dojo_view = null
	if g == null or not g.is_inside_tree():
		return
	var view: DojoView = DojoView.new()
	view.name = "DojoShadowView"
	g.add_child(view)
	view.bind(g as Node3D)
	_dojo_view = view

func _label(at: Vector2, value: String, px: int, color: Color, bold := false, centered := false) -> void:
	var face := heavy if bold else font
	if centered:
		at.x -= roundf(face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5)
	draw_string_outline(face, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color(Color("07101bbd"), 0.74 * color.a))
	draw_string(face, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _label_right(right: float, baseline: float, value: String, px: int, color: Color, bold := false) -> void:
	var face := heavy if bold else font
	var width: float = face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	_label(Vector2(right - width, baseline), value, px, color, bold)

func _chunks(x: float, baseline: float, parts: Array, px: int) -> float:
	var cursor: float = x
	for part_value in parts:
		var part: Array = part_value
		var text: String = String(part[0])
		var color: Color = part[1]
		var bold: bool = bool(part[2]) if part.size() > 2 else false
		_label(Vector2(cursor, baseline), text, px, color, bold)
		var face: Font = heavy if bold else font
		cursor += face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return cursor

func _panel(x: float, y: float, w: float, h: float, accent: Color) -> void:
	var path := PackedVector2Array([Vector2(x+10,y), Vector2(x+w,y), Vector2(x+w,y+h-10), Vector2(x+w-10,y+h), Vector2(x,y+h), Vector2(x,y+10), Vector2(x+10,y)])
	draw_colored_polygon(path, INK)
	draw_polyline(path, Color(accent, 0.48), 1.2, true)
	draw_line(Vector2(x+10,y), Vector2(x+55,y), accent, 2)

func _showcase():
	if g != null and "showcase" in g:
		return g.showcase
	return null

func _showcase_path() -> int:
	if "builds" in g and g.builds != null and "path" in g.builds:
		return clampi(int(g.builds.path), 0, SHOWCASE_BUILDS.size() - 1)
	return 0

func _diamond(p: Vector2, r: float, color: Color, fill: bool) -> void:
	var points := PackedVector2Array([p+Vector2.UP*r, p+Vector2.RIGHT*r, p+Vector2.DOWN*r, p+Vector2.LEFT*r, p+Vector2.UP*r])
	if fill:
		draw_colored_polygon(points, color)
	else:
		draw_polyline(points, color, 1.6, true)

func _badge(center: Vector2, idx: int, key: String, title: String, remaining: float, cd: float, accent: Color) -> void:
	var tint := accent if remaining <= 0 else LINE
	_diamond(center, 32, INK, true)
	_diamond(center, 32, tint, false)
	_diamond(center, 27, Color(tint, 0.19), false)
	draw_set_transform(center)
	if remaining > 0:
		draw_arc(Vector2.ZERO, 19, -PI/2, TAU*(1-remaining/cd)-PI/2, 36, accent, 2, true)
		_label(Vector2(0,6), "%.1f" % remaining, 16, IVORY, true, true)
	else:
		match idx:
			0:
				draw_colored_polygon(PackedVector2Array([Vector2(-10,6),Vector2(7,-12),Vector2(15,-15),Vector2(12,-7),Vector2(-6,10)]), tint)
				draw_line(Vector2(-14,3), Vector2(-3,14), tint, 2.5, true)
				draw_line(Vector2(-7,7), Vector2(-14,14), tint, 3.5, true)
			1:
				draw_arc(Vector2.ZERO, 13, -2.6, 2.1, 32, tint, 2.6, true)
				draw_arc(Vector2.ZERO, 8, 0.3, 5.2, 32, tint, 2.0, true)
				_diamond(Vector2.ZERO, 4, tint, true)
			2,3:
				var vec := Vector2.RIGHT if idx == 3 else Vector2.UP
				for d in [-5, 4]:
					var p: Vector2 = vec * (9+d)
					draw_polyline(PackedVector2Array([p-vec*9+vec.orthogonal()*10, p, p-vec*9-vec.orthogonal()*10]), tint, 3.0, true)
	draw_set_transform(Vector2.ZERO)
	_label(center + Vector2(43,-2), key, 15, tint, true)
	_label(center + Vector2(43,19), title, 17, IVORY)

func _can_dash() -> bool:
	if _is_dojo():
		return true
	return bool(g.can_dash()) if g.has_method("can_dash") else true

func _can_slam() -> bool:
	if _is_dojo():
		var lab: Variant = g.lab
		var battle: Variant = lab.battle
		return battle != null and bool(battle.can_slam(lab))
	return bool(g.can_slam()) if g.has_method("can_slam") else true

func _can_spin() -> bool:
	if _is_dojo():
		return true
	return bool(g.can_spin()) if g.has_method("can_spin") else true

func _blade_radius() -> float:
	if g.combat.has_method("blade_radius"):
		return float(g.combat.blade_radius())
	return T.SWING_RADIUS * g.combat.reach_scale

func _badge_width(key: String, title: String) -> float:
	var right := 43.0 + maxf(heavy.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x,
		font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x)
	return 34.0 + right

func _ground_circle(rig: Camera3D, origin: Vector3, radius: float, color: Color, width: float) -> void:
	if rig == null or radius <= 0.0:
		return
	if _is_dojo():
		var path := PackedVector2Array()
		for i in 49:
			var a: float = TAU * i / 48.0
			var world: Vector3 = origin + Vector3(cos(a), 0.0, sin(a)) * radius
			path.append(rig.unproject_position(Land.surface(world)))
		draw_polyline(path, Color(0.025, 0.04, 0.08, 0.82), width + 2.5, true)
		draw_polyline(path, Color(color, 0.95), width, true)
		return
	for i in 48:
		var a: float = i * TAU / 48.0
		var b: float = a + 0.082
		var start: Vector3 = origin + Vector3(cos(a), 0.0, sin(a)) * radius
		var end: Vector3 = origin + Vector3(cos(b), 0.0, sin(b)) * radius
		draw_line(rig.unproject_position(Land.surface(start)), rig.unproject_position(Land.surface(end)), color, width, true)

func _reticle() -> void:
	var origin: Vector3 = Land.surface(g.ground)
	var dir: Vector3 = g.combat.facing if g.combat.swing >= 0 else g.aim
	var side := dir.cross(Vector3.UP)
	var color := GOLD if g.empowered else AQUA
	if _is_dojo():
		var lab: Variant = g.lab
		var spec: int = clampi(int(lab.spec), 0, 3)
		color = DOJO_SCHOOL_COLORS[spec]
	var rig: Camera3D = g.rig
	var path := PackedVector2Array()
	for i in 49:
		var a := TAU * i / 48.0
		path.append(rig.unproject_position(origin + Vector3(cos(a),0,sin(a)) * 0.70))
	draw_polyline(path, Color(color, 0.56), 1.6, true)
	if g.jumping:
		if not _can_slam():
			return
		# Project the actual landing radius onto the ground while in the air.
		if _is_dojo():
			var lab: Variant = g.lab
			var battle: Variant = lab.battle
			var slam_radius: float = T.SLAM_RADIUS
			if battle != null:
				slam_radius = float(battle.slam_radius(lab, slam_radius))
			_ground_circle(rig, origin, slam_radius, Color(GOLD, 0.72), 2.0)
			var gravity_rank: int = 0
			var ranks: PackedInt32Array = lab.ranks
			if ranks.size() > Rules.SK_GRAVITY:
				gravity_rank = int(ranks[Rules.SK_GRAVITY])
			if gravity_rank > 0:
				var pull_radius: float = Rules.gravity_radius(gravity_rank)
				_ground_circle(rig, origin, pull_radius, Color(VIOLET, 0.78), 2.0)
		else:
			_ground_circle(rig, origin, T.SLAM_RADIUS * g.combat.reach_scale, Color(GOLD, 0.72), 2.0)
		return
	var radius: float = _blade_radius()
	var reach: float = radius / maxf(0.001, T.SWING_RADIUS)
	var tip := rig.unproject_position(origin + dir * radius)
	var left := rig.unproject_position(origin + dir * radius * 0.81 - side * 0.27 * reach)
	var right := rig.unproject_position(origin + dir * radius * 0.81 + side * 0.27 * reach)
	var arrow := PackedVector2Array([left, tip, right])
	draw_polyline(arrow, INK, 8, true)
	draw_polyline(arrow, color, 4, true)
	if not g.rig.rotating and not g.preview:
		_diamond(get_local_mouse_position(), 11, Color(color, 0.95), false)

func _draw() -> void:
	if not g or not g.combat:
		return
	if _is_dojo():
		_draw_dojo()
		return
	var mid := size.x * 0.5
	var y := size.y
	var accent := GOLD if g.empowered else AQUA
	var showcase = _showcase()
	var stage: int = clampi(int(showcase.stage), 0, SHOWCASE_TABS.size() - 1) if showcase != null else 0
	var build_path := _showcase_path()
	if g.pain > 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0,0.12,0.08,g.pain*0.36))
	if g.hp > 0:
		_reticle()
	if showcase != null:
		if showcase.has_method("draw_hazards"):
			showcase.draw_hazards(g, self)
		if "builds" in g and g.builds != null and g.builds.has_method("draw"):
			g.builds.draw(g, self)
	if g.run_enabled:
		health_bars.draw(self)
	var teammate: Dictionary = g.net.teammate() if g.net else {}
	if not teammate.is_empty() and teammate.hp > 0:
		var point: Vector3 = teammate.position + Vector3.UP * 2.45
		if not g.rig.is_position_behind(point):
			var marker: Vector2 = g.rig.unproject_position(point)
			_diamond(marker, 7, AQUA, true)
			draw_rect(Rect2(marker + Vector2(-21,-18), Vector2(42,5)), INK)
			draw_rect(Rect2(marker + Vector2(-20,-17), Vector2(40.0 * teammate.hp / T.HP,3)), AQUA)
	_panel(28,26,330,82,accent)
	_diamond(Vector2(70,67),27,accent,false)
	_diamond(Vector2(70,67),21,Color(accent,0.16),true)
	draw_colored_polygon(PackedVector2Array([Vector2(56,60),Vector2(64,62),Vector2(70,50),Vector2(76,62),Vector2(84,60),Vector2(70,85)]), accent)
	_diamond(Vector2(70,67),5,INK,true)
	_label(Vector2(111,55), "МЯСОРУБКА" if g.endless else ("ВОИН" if g.run_enabled else ("КЛИНОК" if not g.empowered else "РАЗЛОМ")), 18, accent, true)
	_label(Vector2(252,55), "%d / %d" % [g.hp,T.HP], 17, IVORY, true)
	draw_rect(Rect2(112,67,224,13), Color("432b38"))
	draw_rect(Rect2(112,67,224*g.hp/float(T.HP),13), Color("e75754"))
	draw_rect(Rect2(112,67,224*g.hp/float(T.HP),3), Color("ff9380"))
	for i in range(1,10):
		draw_line(Vector2(112+i*22.4,67), Vector2(112+i*22.4,80), INK, 2)
	if showcase != null:
		_label(Vector2(113,99), "Показ   ·   этап %d / 3" % (stage + 1), 14, DUST)
	elif g.run_enabled:
		_label(Vector2(113,99), "Ур. %d    ·    Опыт %d / %d" % [g.progress.level + 1, g.progress.xp, g.progress.next_cost()], 14, DUST)
	elif g.endless:
		_label(Vector2(113,99), "3-й удар — взрывная волна", 14, DUST)
	else:
		_label(Vector2(113,99), "F1   " + ("Усиление включено" if g.empowered else "Включить усиление"), 14, DUST)
	var rx := size.x - 372
	_panel(rx,26,344,82,GOLD)
	var kills: int = g.progress.kills if g.run_enabled else g.combat.total
	if showcase != null:
		kills = g.combat.total
	for i in 3:
		var x := rx + 58 + i*114
		if i > 0:
			draw_line(Vector2(x-57,44),Vector2(x-57,91),Color(LINE,0.5))
		_label(Vector2(x,55), ["ВРАГИ","ЗА УДАР","УБИТО"][i], 14, DUST, true, true)
		_label(Vector2(x,90), str([g.horde.living,g.combat.last,kills][i]), 28, GOLD if i == 1 else IVORY, true, true)
	_label(Vector2(size.x-117,132), "RIFT " + str(ProjectSettings.get_setting("application/config/version")) if g.preview else "%d FPS" % Engine.get_frames_per_second(), 16, DUST, true)
	if showcase == null and "net" in g and g.net:
		var net_mode: String = g.net.mode
		var net_text: String = {"hosting": "Хост", "connecting": "Подключение…", "client": "Подключено"}.get(net_mode, "Офлайн")
		var mode_hint := ""
		if net_mode != "client" and net_mode != "connecting" and not g._test:
			mode_hint = "  ·  F4 " + ("Мясорубка" if g.endless else "Поход")
		_label(Vector2(rx + 12, 132), "F3   Сеть  ·  " + net_text + mode_hint, 16, DUST if net_mode == "offline" else AQUA, true)
	if streak.visible:
		_draw_streak(mid)
	elif g.pop > 0 and g.combat.last == 2 and g.hp > 0 and g.in_fight():
		_label(Vector2(mid,(160 if showcase != null else 135)-g.pop*20), "× 2", 34, GOLD, true, true)
	if showcase == null and g.run_enabled and g.run.phase == WaveRun.FIGHT:
		_draw_wave_clock(mid)
	elif showcase == null and g.endless:
		_draw_endless_clock(mid)
	if showcase != null:
		_draw_showcase_selector(mid, stage, build_path)
	var by := y - 68
	_panel(mid-365,by-45,730,90,accent)
	var actions: Array = []
	if not g.jumping or _can_slam():
		actions.append([0, "ЛКМ", "Обвал" if g.jumping else "Взмах",
			g.combat.cooldown if not g.jumping else 0.0, T.SWING_CD, accent])
	if _can_spin():
		actions.append([1, "ПКМ", "Вихрь", g.combat.ring_cd, T.RING_CD, AQUA])
	actions.append([2, "ПРОБЕЛ", "Прыжок", g.jump_cd, T.JUMP_CD, GOLD])
	if _can_dash():
		actions.append([3, "SHIFT", "Рывок", g.dash_cd, T.DASH_CD, IVORY])
	var action_gap := 34.0
	var widths: Array[float] = []
	var total_width := action_gap * maxf(0.0, actions.size() - 1.0)
	for action in actions:
		var width: float = _badge_width(String(action[1]), String(action[2]))
		widths.append(width)
		total_width += width
	var cursor: float = mid - total_width * 0.5
	for i in actions.size():
		var action: Array = actions[i]
		var tint: Color = action[5]
		_badge(Vector2(cursor + 34.0, by), int(action[0]), String(action[1]), String(action[2]),
			float(action[3]), float(action[4]), tint)
		cursor += widths[i] + action_gap
	_label(Vector2(34,y-91),"V   " + ("Полумесяц" if g.combat.style==0 else "Ласточка"),17,AQUA,true)
	_label(Vector2(34,y-63),"WASD   Движение",17,IVORY,true)
	_label(Vector2(34,y-35),"СКМ   Камера    ·    Колесо   Зум",16,DUST)
	var guest: bool = g.net and g.net.mode == "client"
	var in_coop: bool = not teammate.is_empty() or guest
	var right_x: float = size.x - 390.0
	if showcase != null:
		_label(Vector2(right_x,y-63), "R   Заново", 16, GOLD, true)
	elif g.run_enabled:
		_label(Vector2(right_x,y-63), "Волна %d / %d" % [g.run.wave, WaveRun.TOTAL], 16, IVORY, true)
	elif g.endless:
		var endless_text := "Мясорубка   ·   Раунд ведёт хост" if guest else "Мясорубка   ·   кэп %d   ·   R  Заново"
		_label(Vector2(right_x,y-63), endless_text if guest else endless_text % T.ENDLESS_CAP, 16, IVORY, true)
	else:
		var round_text := "Орда %d   ·   Раунд ведёт хост" if guest else "F2   Орда %d    ·    R   Заново"
		_label(Vector2(right_x,y-63),round_text % T.COUNTS[g.count_index],16,IVORY,true)
	_label(Vector2(right_x,y-35),("Esc   Сеть    ·    M   " if g.net and g.net.mode != "offline" else "Esc   Пауза    ·    M   ") + ("Без звука" if g.audio.muted else "Звук"),16,DUST)
	if g.jumping:
		if _can_slam():
			_label(Vector2(mid,y-142), "ЛКМ в воздухе   ·   Удар по земле", 19, IVORY, true, true)
	elif not g.started:
		if showcase != null:
			_draw_showcase_tip(mid, y, stage, build_path)
		else:
			var start_hint := "Двигайтесь или атакуйте, чтобы начать"
			if _can_slam():
				start_hint += "     ·     Пробел + ЛКМ   Удар по земле"
			_label(Vector2(mid,y-142), start_hint, 19, IVORY, true, true)
	if showcase == null and g.run_enabled and g.run.phase != WaveRun.FIGHT:
		_draw_run_overlay(guest)
		return
	if g.hp <= 0 and in_coop and int(teammate.get("hp",0)) > 0:
		_label(Vector2(mid,y-142), "Вы пали · Наблюдаете за напарником", 21, IVORY, true, true)
	elif g.suspended or g.hp <= 0:
		draw_rect(Rect2(Vector2.ZERO,size),Color("070f1cc2"))
		_label(Vector2(mid,y*0.5-72),"R   I   F   T",24,AQUA,true,true)
		_label(Vector2(mid,y*0.5), "Пауза" if g.hp > 0 else "Вы пали",54,IVORY,true,true)
		_label(Vector2(mid,y*0.5+49),"Убито  %d     ·     Лучший удар  %d" % [g.combat.total,g.combat.best],23,GOLD,true,true)
		if g.endless and g.hp <= 0:
			var survived := ceili(g.run.remaining)
			_label(Vector2(mid,y*0.5+82),"Продержались  %d:%02d" % [floori(survived / 60.0), survived % 60],20,AQUA,true,true)
		_label(Vector2(mid,y*0.5+112),"Esc    Продолжить" if g.hp > 0 else ("Хост может начать новый раунд" if guest else "R    Начать заново"),21,IVORY,true,true)

func _draw_dojo() -> void:
	var lab: Variant = g.lab
	var mid: float = size.x * 0.5
	var spec: int = clampi(int(lab.spec), 0, 3)
	var accent: Color = DOJO_SCHOOL_COLORS[spec]
	var menu: String = String(lab.menu)
	if menu != "":
		return
	if g.pain > 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.12, 0.08, g.pain * 0.36))
	if g.hp > 0:
		_reticle()
	_draw_dojo_hazards()
	if g.hp > 0:
		_draw_dojo_rush_guard()
		_draw_dojo_effects()
	health_bars.draw(self)
	_dojo_top_left(lab, spec, accent)
	_dojo_top_right()
	_dojo_arena_badge(mid, lab, accent)
	_dojo_slots_panel(lab, accent)
	if streak.visible:
		_draw_streak(mid)
	_dojo_bottom(mid, accent)
	if g.suspended or g.hp <= 0:
		var center_y: float = size.y * 0.5
		draw_rect(Rect2(Vector2.ZERO, size), Color("070f1cc2"))
		_label(Vector2(mid, center_y - 72.0), "R   I   F   T", 24, AQUA, true, true)
		_label(Vector2(mid, center_y), "Пауза" if g.hp > 0 else "Вы пали", 54, IVORY, true, true)
		_label(Vector2(mid, center_y + 49.0), "Убито  %d     ·     Лучший удар  %d" % [g.combat.total, g.combat.best], 23, GOLD, true, true)
		_label(Vector2(mid, center_y + 80.0), "%s   ·   Ур. %d" % [String(DOJO_SCHOOLS[spec]), int(lab.level)], 18, accent, true, true)
		_label(Vector2(mid, center_y + 114.0), "Esc    Продолжить" if g.hp > 0 else "R    Начать заново", 21, IVORY, true, true)


func _dojo_stage(lab: Variant) -> int:
	var stage: int = -1
	if "stage" in lab:
		stage = int(lab.stage)
	elif _showcase() != null and "stage" in _showcase():
		stage = int(_showcase().stage)
	if stage < 0:
		var count: int = g.horde.positions.size()
		stage = 0 if count <= 12 else (1 if count <= 80 else 2)
	return clampi(stage, 0, 2)


func _dojo_school_glyph(center: Vector2, spec: int, accent: Color) -> void:
	match spec:
		0:
			draw_colored_polygon(PackedVector2Array([
				center + Vector2(-5.5, 8.0), center + Vector2(4.5, -6.0), center + Vector2(9.5, -10.5),
				center + Vector2(7.0, -4.5), center + Vector2(-4.5, 11.0)]), accent)
			draw_line(center + Vector2(-12.0, 2.0), center + Vector2(-3.5, 10.5), accent, 2.6, true)
			draw_line(center + Vector2(-6.0, 6.0), center + Vector2(-12.0, 12.0), accent, 3.6, true)
		1:
			draw_arc(center, 12.0, -2.6, 2.0, 28, accent, 2.6, true)
			draw_arc(center, 7.0, 0.3, 5.0, 24, accent, 2.0, true)
			_diamond(center, 4.0, accent, true)
		2:
			for k in 2:
				var offset: Vector2 = Vector2(-3.0 + float(k) * 7.0, 0.0)
				draw_polyline(PackedVector2Array([
					center + offset + Vector2(-5.0, -11.0), center + offset + Vector2(5.0, 0.0),
					center + offset + Vector2(-5.0, 11.0)]), accent, 3.0, true)
		_:
			_diamond(center + Vector2(-4.0, 3.0), 11.0, Color(accent, 0.42), false)
			_diamond(center + Vector2(3.5, -2.0), 11.0, accent, false)
			_diamond(center + Vector2(3.5, -2.0), 4.0, accent, true)


func _dojo_top_left(lab: Variant, spec: int, accent: Color) -> void:
	var px: float = 28.0
	var py: float = 22.0
	var pw: float = 392.0
	var ph: float = 120.0
	_panel(px, py, pw, ph, accent)
	var icon: Vector2 = Vector2(px + 40.0, py + 42.0)
	_diamond(icon, 27.0, Color(accent, 0.17), true)
	_diamond(icon, 27.0, accent, false)
	_dojo_school_glyph(icon, spec, accent)
	var title_x: float = px + 80.0
	var school: String = String(DOJO_SCHOOLS[spec])
	var level: int = int(lab.level)
	var level_text: String = "Ур. %d" % level
	var hp_text: String = "%d / %d" % [int(g.hp), T.HP]
	var hp_w: float = heavy.get_string_size(hp_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var level_w: float = heavy.get_string_size(level_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var cluster_w: float = pw - 80.0 - 16.0
	var name_max: float = maxf(40.0, cluster_w - hp_w - level_w - 20.0)
	var title_px: int = DojoCards.fit_size(heavy, school, name_max, 21, 14)
	var name_w: float = heavy.get_string_size(school, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px).x
	_label(Vector2(title_x, py + 30.0), school, title_px, accent, true)
	_label(Vector2(title_x + name_w + 10.0, py + 30.0), level_text, 16, IVORY, true)
	_label_right(px + pw - 16.0, py + 30.0, hp_text, 16, IVORY, true)
	var bar_x: float = px + 80.0
	var bar_w: float = pw - 80.0 - 16.0
	var bar_y: float = py + 39.0
	draw_rect(Rect2(bar_x, bar_y, bar_w, 13.0), Color("432b38"))
	var ratio: float = clampf(float(g.hp) / float(T.HP), 0.0, 1.0)
	draw_rect(Rect2(bar_x, bar_y, bar_w * ratio, 13.0), Color("e75754"))
	draw_rect(Rect2(bar_x, bar_y, bar_w * ratio, 3.0), Color("ff9380"))
	for i in range(1, 10):
		draw_line(Vector2(bar_x + i * bar_w / 10.0, bar_y), Vector2(bar_x + i * bar_w / 10.0, bar_y + 13.0), INK, 2)
	var invincible: bool = bool(lab.invincible)
	var foes: int = g.horde.positions.size()
	var status_parts: Array = []
	status_parts.append(["Неуязвим" if invincible else "Уязвим", AQUA if invincible else ORANGE, true])
	status_parts.append(["  ·  Арена %d м  ·  %d врагов" % [roundi(T.ARENA), foes], DUST, false])
	_chunks(bar_x, py + 70.0, status_parts, 14)
	var mechanic: Array = []
	var combat_damage: Array = g.combat.profile.damage
	var damage_scale: float = float(g.combat.damage_scale)
	var finisher_damage: int = roundi(float(combat_damage[2]) * damage_scale)
	mechanic.append(["3-й удар %d" % finisher_damage, GOLD, true])
	if spec == 0:
		var tier: int = Rules.wave_tier(level)
		if tier >= 0:
			var wave_percent: int = roundi(Rules.wave_pct(tier) * 100.0)
			mechanic.append(["  ·  Волна %d%%" % wave_percent, GOLD, true])
	var battle: Variant = lab.battle
	if battle != null:
		var impulse: bool = bool(battle.impulse)
		if impulse or spec == 2:
			mechanic.append(["  ·  Импульс " + ("готов" if impulse else "—"), ORANGE if impulse else LINE, impulse])
		var active_shadows: int = 0
		var shadow_cap: int = Rules.shadow_cap(level)
		var shadows: Array = battle.shadows
		for shadow_slot in shadows:
			if shadow_slot == null:
				continue
			var remaining_time: float = float(shadow_slot.remaining)
			if remaining_time > 0.0:
				active_shadows += 1
		if active_shadows > 0 or spec == 3:
			mechanic.append(["  ·  Тени %d/%d" % [active_shadows, shadow_cap], VIOLET if active_shadows > 0 else LINE, active_shadows > 0])
		if spec == 1:
			if int(battle.focus) >= 0:
				var focus_stacks: int = clampi(int(battle.stacks), 0, 5)
				mechanic.append(["  ·  Концентрация • %d/5" % focus_stacks, AQUA, true])
			else:
				mechanic.append(["  ·  Цель — капитан с короной", DUST, false])
	_chunks(bar_x, py + 98.0, mechanic, 14)


func _dojo_top_right() -> void:
	var rx: float = size.x - 372.0
	_panel(rx, 26.0, 344.0, 82.0, GOLD)
	var kills: int = int(g.combat.total)
	for i in 3:
		var x: float = rx + 58.0 + float(i) * 114.0
		if i > 0:
			draw_line(Vector2(x - 57.0, 44.0), Vector2(x - 57.0, 91.0), Color(LINE, 0.5))
		var heading: String = ["ВРАГИ", "ЗА УДАР", "УБИТО"][i]
		_label(Vector2(x, 55.0), heading, 14, DUST, true, true)
		var value_text: String = str([int(g.horde.living), int(g.combat.last), kills][i])
		_label(Vector2(x, 90.0), value_text, 28, GOLD if i == 1 else IVORY, true, true)
	var fps_text: String = ("RIFT " + str(ProjectSettings.get_setting("application/config/version"))) if g.preview else ("%d FPS" % Engine.get_frames_per_second())
	_label(Vector2(size.x - 117.0, 132.0), fps_text, 16, DUST, true)


func _dojo_arena_badge(mid: float, lab: Variant, accent: Color) -> void:
	var w: float = 224.0
	var x: float = mid - w * 0.5
	if x < 432.0 or x + w > size.x - 384.0:
		return
	_panel(x, 22.0, w, 64.0, accent)
	var stage: int = _dojo_stage(lab)
	_label(Vector2(mid, 47.0), "АРЕНА %d / 3" % (stage + 1), 17, accent, true, true)
	_label(Vector2(mid, 68.0), DojoCards.arena_summary(stage), 13, DUST, false, true)


func _dojo_slots_panel(lab: Variant, accent: Color) -> void:
	var ranks: PackedInt32Array = lab.ranks
	var learned: Array[int] = []
	for i in mini(ranks.size(), DojoCards.SKILL_COUNT):
		if int(ranks[i]) > 0:
			learned.append(i)
	if learned.size() > DojoCards.MAX_SLOTS:
		learned.resize(DojoCards.MAX_SLOTS)
	var count: int = learned.size()
	var header_left: String = "НАВЫКИ  %d / %d" % [int(lab.used()), DojoCards.MAX_SLOTS]
	var header_right: String = "TAB"
	var pad_x: float = 16.0
	var row_h: float = 24.0
	var header_h: float = 34.0
	var header_w: float = heavy.get_string_size(header_left, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var tab_w: float = heavy.get_string_size(header_right, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var w: float = maxf(header_w + tab_w + 46.0, 210.0)
	for skill in learned:
		var name_text: String = DojoCards.skill_name(skill)
		var rank_text: String = "ранг %d" % int(ranks[skill])
		var name_w: float = heavy.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var rank_w: float = font.get_string_size(rank_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		w = maxf(w, pad_x * 2.0 + 36.0 + name_w + rank_w)
	w = minf(w, 320.0)
	var h: float = header_h + float(count) * row_h + (6.0 if count > 0 else 4.0)
	var x: float = 28.0
	var y: float = 158.0
	_panel(x, y, w, h, accent)
	_label(Vector2(x + pad_x, y + 23.0), header_left, 13, DUST, true)
	_label_right(x + w - pad_x, y + 23.0, header_right, 13, accent, true)
	if count == 0:
		return
	draw_line(Vector2(x + pad_x, y + header_h - 2.0), Vector2(x + w - pad_x, y + header_h - 2.0), Color(LINE, 0.28), 1.0)
	for row in count:
		var skill: int = learned[row]
		var cy: float = y + header_h + float(row) * row_h + row_h * 0.5
		var school: int = clampi(DojoCards.skill_school(skill), 0, DOJO_SCHOOL_COLORS.size() - 1)
		var dot: Color = DOJO_SCHOOL_COLORS[school]
		_diamond(Vector2(x + pad_x + 4.0, cy), 4.5, dot, true)
		_label(Vector2(x + pad_x + 18.0, cy + 4.5), DojoCards.skill_name(skill), 13, IVORY, true)
		_label_right(x + w - pad_x, cy + 4.5, "ранг %d" % int(ranks[skill]), 12, accent, false)
	_dojo_momentum_panel(lab, y + h + 8.0)


func _dojo_momentum_panel(lab: Variant, y: float) -> void:
	var battle: Variant = lab.battle
	if battle == null:
		return
	var ranks: PackedInt32Array = lab.ranks
	if ranks.size() <= SK_MOMENTUM or int(ranks[SK_MOMENTUM]) <= 0:
		return
	var rank: int = int(ranks[SK_MOMENTUM])
	var raw_bonus: Variant = battle.get("momentum_bonus")
	var bonus: float = maxf(0.0, float(raw_bonus)) if raw_bonus != null else 0.0
	var cap: float = maxf(0.01, float(Rules.momentum_cap(rank)))
	var pct: int = roundi(clampf(bonus, 0.0, 1.0) * 100.0)
	var w: float = 190.0
	var h: float = 40.0
	var x: float = 28.0
	var active: bool = bonus > 0.001
	var tint: Color = ORANGE if active else Color(LINE, 0.85)
	_panel(x, y, w, h, tint)
	_label(Vector2(x + 14.0, y + 20.0), "РАЗГОН", 12, DUST, true)
	_label_right(x + w - 14.0, y + 20.0, "+%d%%" % pct, 14, ORANGE if active else IVORY, true)
	draw_rect(Rect2(x + 14.0, y + 26.0, w - 28.0, 4.0), Color("1a2430"))
	var ratio: float = clampf(bonus / cap, 0.0, 1.0)
	if ratio > 0.0:
		draw_rect(Rect2(x + 14.0, y + 26.0, (w - 28.0) * ratio, 4.0), ORANGE)


func _dojo_bottom(mid: float, accent: Color) -> void:
	var y: float = size.y
	var by: float = y - 68.0
	var lab: Variant = g.lab
	var battle: Variant = lab.battle
	var spec: int = clampi(int(lab.spec), 0, 3)
	var gravity_rank: int = 0
	var ranks: PackedInt32Array = lab.ranks
	if ranks.size() > Rules.SK_GRAVITY:
		gravity_rank = int(ranks[Rules.SK_GRAVITY])
	var slam_unlocked: bool = Rules.slam_unlocked(spec, gravity_rank)
	var slam_max: float = Rules.slam_cd(spec)
	var slam_remaining: float = 0.0
	if battle != null:
		slam_remaining = maxf(0.0, float(battle.slam_cd))
	var dash_max: float = Rules.dash_cd(spec)
	var actions: Array = []
	if not g.jumping:
		actions.append([0, "ЛКМ", "Взмах", float(g.combat.cooldown), T.SWING_CD, accent])
		if slam_unlocked:
			actions.append([0, "ЛКМ↑", "Обвал", slam_remaining, slam_max, GOLD])
	elif slam_unlocked:
		actions.append([0, "ЛКМ", "Обвал", slam_remaining, slam_max, GOLD])
	actions.append([1, "ПКМ", "Вихрь", float(g.combat.ring_cd), T.RING_CD, AQUA])
	actions.append([2, "ПРОБЕЛ", "Прыжок", float(g.jump_cd), T.JUMP_CD, GOLD])
	actions.append([3, "SHIFT", "Рывок", float(g.dash_cd), dash_max, IVORY])
	var action_gap: float = 34.0
	var widths: Array[float] = []
	var total_width: float = action_gap * maxf(0.0, float(actions.size() - 1))
	for action_value in actions:
		var action: Array = action_value
		var width: float = _badge_width(String(action[1]), String(action[2]))
		widths.append(width)
		total_width += width
	var panel_w: float = maxf(730.0, total_width + 70.0)
	_panel(mid - panel_w * 0.5, by - 45.0, panel_w, 90.0, accent)
	var cursor: float = mid - total_width * 0.5
	for i in actions.size():
		var action: Array = actions[i]
		var tint: Color = action[5]
		_badge(Vector2(cursor + 34.0, by), int(action[0]), String(action[1]), String(action[2]),
			float(action[3]), float(action[4]), tint)
		cursor += widths[i] + action_gap
	var hint: String = "Удерживать ЛКМ — взмах   ·   Q школа   ·   TAB навыки   ·   R заново   ·   1–3 арены"
	if slam_unlocked:
		hint += "   ·   Пробел + ЛКМ обвал"
	_label(Vector2(mid, y - 130.0), hint, 16, IVORY, true, true)


func _draw_dojo_hazards() -> void:
	var h: Variant = g.horde
	var camera: Camera3D = g.rig
	if camera == null:
		return
	_draw_dojo_slow_zones(camera, h)
	var has_contact: bool = h.has_method("contact_progress")
	for i in h.positions.size():
		if h.alive[i] == 0:
			continue
		if has_contact:
			var progress: float = clampf(float(h.contact_progress(i)), 0.0, 1.0)
			if progress > 0.001:
				_draw_contact_warning(camera, h.positions[i], progress)
		if not bool(h.is_elite(i)):
			continue
		var t: float = float(h.slam_time(i))
		if t <= 0.0 or t >= Horde.SLAM_WINDUP + Horde.SLAM_RECOVERY:
			continue
		var lock: Vector3 = h.slam_position(i)
		var radius: float = Horde.SLAM_RADIUS
		var alpha: float = 0.0
		if t <= Horde.SLAM_WINDUP:
			var p: float = t / Horde.SLAM_WINDUP
			radius = lerpf(0.3, Horde.SLAM_RADIUS, p * p)
			alpha = 0.30 + 0.52 * p
			var outer: PackedVector2Array = _ground_loop(camera, lock, Horde.SLAM_RADIUS, 40)
			if outer.size() >= 3:
				draw_polyline(_closed_copy(outer), Color(1.0, 0.58, 0.52, 0.55), 1.8, true)
		else:
			var q: float = (t - Horde.SLAM_WINDUP) / Horde.SLAM_RECOVERY
			alpha = 0.82 * (1.0 - q)
		var loop: PackedVector2Array = _ground_loop(camera, lock, radius, 40)
		if loop.size() >= 3:
			draw_polyline(_closed_copy(loop), Color(1.0, 0.22, 0.12, alpha), 2.4, true)
		var center_world: Vector3 = Land.surface(lock) + Vector3.UP * 0.07
		var center: Vector2 = _project_point(camera, center_world)
		if _valid_point(center):
			draw_circle(center, 4.0, Color(1.0, 0.20, 0.12, alpha * 0.7))


func _draw_dojo_slow_zones(camera: Camera3D, h: Variant) -> void:
	var raw_fraction: Variant = h.get("slow_fraction")
	var fraction: float = float(raw_fraction) if raw_fraction != null else 0.0
	if fraction <= 0.0001:
		return
	var raw_radius: Variant = h.get("slow_radius")
	var radius: float = float(raw_radius) if raw_radius != null else 0.0
	if radius <= 0.05:
		return
	var raw_centers: Variant = h.get("slow_centers")
	if not (raw_centers is PackedVector3Array):
		return
	var centers: PackedVector3Array = raw_centers
	var strength: float = clampf(fraction / 0.5, 0.25, 1.0)
	for idx in mini(centers.size(), 16):
		var center: Vector3 = centers[idx]
		var outer: PackedVector2Array = _ground_loop(camera, center, radius, 30)
		if outer.size() < 3:
			continue
		_safe_fill(outer, Color(VIOLET, 0.055 + 0.025 * strength))
		draw_polyline(_closed_copy(outer), Color(VIOLET, 0.42 + 0.26 * strength), 1.9, true)
		var inner: PackedVector2Array = _ground_loop(camera, center, radius * 0.60, 18)
		if inner.size() >= 3:
			draw_polyline(_closed_copy(inner), Color(0.80, 0.68, 1.0, 0.18 + 0.14 * strength), 1.1, true)


func _draw_contact_warning(camera: Camera3D, at: Vector3, progress: float) -> void:
	var p: float = clampf(progress, 0.0, 1.0)
	var radius: float = 0.46 + 0.18 * p
	var outline: PackedVector2Array = _ground_loop(camera, at, radius, 12)
	if outline.size() >= 3:
		draw_polyline(_closed_copy(outline), Color(1.0, 0.58, 0.36, 0.20 + 0.24 * p), 1.3, true)
	var start: float = -PI * 0.5
	var arc_segments: int = maxi(3, ceili(12.0 * p))
	var arc: PackedVector2Array = _ground_loop(camera, at, radius + 0.07, arc_segments, start, start + TAU * p)
	if arc.size() >= 2:
		var tint: Color = Color(1.0, lerpf(0.66, 0.24, p), 0.16, 0.55 + 0.40 * p)
		draw_polyline(arc, tint, 2.4 + 0.8 * p, true)


func _draw_dojo_rush_guard() -> void:
	var raw_guard: Variant = g.get("rush_guard")
	if raw_guard == null:
		return
	var guard: float = float(raw_guard)
	if guard <= 0.0:
		return
	var camera: Camera3D = g.rig
	if camera == null:
		return
	var center: Vector3 = g.ground
	var fade: float = clampf(guard / 0.5, 0.0, 1.0)
	var radius: float = 0.96 + 0.10 * fade
	var loop: PackedVector2Array = _ground_loop(camera, center, radius, 28)
	if loop.size() >= 3:
		draw_polyline(_closed_copy(loop), Color(AQUA, 0.42 + 0.38 * fade), 2.3, true)
	var front: PackedVector2Array = _ground_loop(camera, center, radius + 0.13, 12, -PI * 0.85, -PI * 0.15)
	if front.size() >= 2:
		draw_polyline(front, Color(0.86, 1.0, 0.98, 0.48 + 0.38 * fade), 1.6, true)
	var back: PackedVector2Array = _ground_loop(camera, center, radius + 0.13, 12, PI * 0.15, PI * 0.85)
	if back.size() >= 2:
		draw_polyline(back, Color(0.86, 1.0, 0.98, 0.48 + 0.38 * fade), 1.6, true)


func _clamp_screen(point: Vector2) -> Vector2:
	return Vector2(clampf(point.x, -220.0, size.x + 220.0), clampf(point.y, -180.0, size.y + 180.0))


func _valid_point(point: Vector2) -> bool:
	return is_finite(point.x) and is_finite(point.y)


func _project_point(camera: Camera3D, world: Vector3) -> Vector2:
	if camera == null or camera.is_position_behind(world):
		return Vector2(INF, INF)
	var point: Vector2 = camera.unproject_position(world)
	if not _valid_point(point):
		return Vector2(INF, INF)
	return _clamp_screen(point)


func _ground_loop(camera: Camera3D, center: Vector3, radius: float, segments: int, a0: float = 0.0, a1: float = TAU) -> PackedVector2Array:
	var points := PackedVector2Array()
	if camera == null or radius <= 0.0001 or segments < 3:
		return points
	var base: Vector3 = Land.surface(center)
	for i in segments:
		var angle: float = lerpf(a0, a1, float(i) / float(segments))
		var world: Vector3 = Land.surface(base + Vector3(cos(angle), 0.0, sin(angle)) * radius) + Vector3.UP * 0.045
		if camera.is_position_behind(world):
			return PackedVector2Array()
		var point: Vector2 = camera.unproject_position(world)
		if not _valid_point(point):
			return PackedVector2Array()
		points.append(_clamp_screen(point))
	return points


func _closed_copy(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	if points.is_empty():
		return result
	result.resize(points.size() + 1)
	for i in points.size():
		result[i] = points[i]
	result[points.size()] = points[0]
	return result


func _safe_fill(points: PackedVector2Array, color: Color) -> void:
	if points.size() < 3:
		return
	for i in points.size():
		var point: Vector2 = points[i]
		if not is_finite(point.x) or not is_finite(point.y):
			return
	var triangles: PackedInt32Array = Geometry2D.triangulate_polygon(points)
	if triangles.size() < 3 or triangles.size() % 3 != 0:
		return
	var count: int = points.size()
	for i in triangles.size():
		var index: int = triangles[i]
		if index < 0 or index >= count:
			return
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), triangles, points, PackedColorArray([color]))


func _flat_dir(dir: Vector3) -> Vector3:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return Vector3.FORWARD
	return flat.normalized()


func _draw_dojo_effects() -> void:
	var lab: Variant = g.lab
	var battle: Variant = lab.battle
	if battle == null:
		return
	var effects: Array = battle.effects
	if effects.is_empty():
		return
	var camera: Camera3D = g.rig
	if camera == null:
		return
	var total: int = effects.size()
	var first: int = maxi(0, total - DOJO_EFFECT_LIMIT)
	for idx in range(first, total):
		var raw: Variant = effects[idx]
		if not (raw is Dictionary):
			continue
		var effect: Dictionary = raw
		var kind: String = String(effect.get("kind", ""))
		var age: float = float(effect.get("age", 0.0))
		var life: float = float(effect.get("life", 0.0))
		if life <= 0.0 or age < 0.0:
			continue
		var u: float = clampf(age / life, 0.0, 1.0)
		var at: Vector3 = effect.get("at", Vector3.ZERO)
		var dir: Vector3 = effect.get("dir", Vector3.ZERO)
		var radius: float = float(effect.get("radius", 0.0))
		match kind:
			"wave":
				_fx_wave(camera, at, dir, radius, u)
			"split":
				_fx_split(camera, at, radius, u)
			"circle":
				_fx_circle(camera, at, radius, u)
			"duel":
				_fx_duel(camera, at, radius, u)
			"fire":
				_fx_fire(camera, at, dir, radius, u, age)
			"gravity":
				_fx_gravity(camera, at, radius, u)
			"bleed":
				_fx_bleed(camera, at, radius, u)
			"echo":
				_fx_echo(camera, at, dir, radius, u)
			"delayed":
				_fx_delayed(camera, at, dir, radius, u)
			"execute":
				_fx_execute(camera, at, dir, radius, u)
			"shadow":
				_fx_shadow(camera, at, dir, radius, u)


func _fx_wave(camera: Camera3D, at: Vector3, dir: Vector3, radius: float, u: float) -> void:
	var r: float = clampf(radius, 0.4, 18.0)
	var flat: Vector3 = _flat_dir(dir)
	var side: Vector3 = flat.cross(Vector3.UP).normalized()
	var fade: float = pow(clampf(1.0 - u, 0.0, 1.0), 0.85)
	if fade <= 0.001:
		return
	var base: Vector3 = Land.surface(at)
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var bright := PackedVector2Array()
	var valid: bool = true
	var segments: int = 22
	for i in range(segments + 1):
		var s: float = clampf((float(i) / float(segments)) * 2.0 - 1.0, -1.0, 1.0)
		var curve: float = maxf(0.0, 1.0 - s * s)
		var forward_out: float = r * 0.34 * curve
		var forward_in: float = forward_out - r * (0.03 + 0.14 * pow(curve, 0.7))
		var p_out: Vector3 = Land.surface(base + side * (s * r) + flat * forward_out) + Vector3.UP * 0.055
		var p_in: Vector3 = Land.surface(base + side * (s * r) + flat * forward_in) + Vector3.UP * 0.05
		var p_hot: Vector3 = Land.surface(base + side * (s * r * 0.98) + flat * (r * 0.28 * curve)) + Vector3.UP * 0.065
		var po: Vector2 = _project_point(camera, p_out)
		var pi: Vector2 = _project_point(camera, p_in)
		var ph: Vector2 = _project_point(camera, p_hot)
		if not _valid_point(po) or not _valid_point(pi) or not _valid_point(ph):
			valid = false
			break
		outer.append(po)
		inner.append(pi)
		bright.append(ph)
	if not valid or outer.size() < 3:
		return
	var polygon := PackedVector2Array()
	polygon.append_array(outer)
	for i in range(inner.size() - 1, -1, -1):
		polygon.append(inner[i])
	_safe_fill(polygon, Color(GOLD, 0.12 * fade))
	draw_polyline(outer, Color(GOLD, 0.88 * fade), 2.4, true)
	draw_polyline(inner, Color(ORANGE, 0.55 * fade), 1.2, true)
	draw_polyline(bright, Color(1.0, 0.95, 0.78, 0.84 * fade), 1.4, true)
	_diamond(outer[0], 2.6, Color(1.0, 0.96, 0.82, 0.85 * fade), true)
	_diamond(outer[outer.size() - 1], 2.6, Color(1.0, 0.96, 0.82, 0.85 * fade), true)


func _fx_split(camera: Camera3D, at: Vector3, radius: float, u: float) -> void:
	var r: float = clampf(radius, 0.3, 6.0)
	var fade: float = pow(clampf(1.0 - u, 0.0, 1.0), 1.3) * smoothstep(0.0, 0.08, u)
	if fade <= 0.001:
		return
	var grow: float = 0.35 + 0.65 * (1.0 - pow(1.0 - u, 2.0))
	var rr: float = r * grow
	var loop: PackedVector2Array = _ground_loop(camera, at, rr, 24)
	if loop.size() >= 3:
		_safe_fill(loop, Color(ORANGE, 0.10 * fade))
		draw_polyline(_closed_copy(loop), Color(GOLD, 0.86 * fade), 2.0, true)
	var inner: PackedVector2Array = _ground_loop(camera, at, rr * 0.62, 18)
	if inner.size() >= 3:
		draw_polyline(_closed_copy(inner), Color(1.0, 0.94, 0.76, 0.45 * fade), 1.2, true)
	var base: Vector3 = Land.surface(at)
	for i in 6:
		var angle: float = TAU * float(i) / 6.0 + 0.35
		var radial: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var p0: Vector2 = _project_point(camera, Land.surface(base + radial * rr * 0.45) + Vector3.UP * 0.055)
		var p1: Vector2 = _project_point(camera, Land.surface(base + radial * rr * 0.92) + Vector3.UP * 0.055)
		if _valid_point(p0) and _valid_point(p1):
			draw_line(p0, p1, Color(GOLD, 0.55 * fade), 1.5, true)


func _fx_circle(camera: Camera3D, at: Vector3, radius: float, u: float) -> void:
	var r: float = maxf(0.08, radius)
	var fade: float = pow(clampf(1.0 - u, 0.0, 1.0), 0.72) * smoothstep(0.0, 0.07, u)
	if fade <= 0.001:
		return
	var outer: PackedVector2Array = _ground_loop(camera, at, r, 32)
	if outer.size() < 3:
		return
	_safe_fill(outer, Color(GOLD, 0.10 * fade))
	draw_polyline(_closed_copy(outer), Color(GOLD, 0.88 * fade), 2.3, true)
	var inner: PackedVector2Array = _ground_loop(camera, at, r * 0.68, 22)
	if inner.size() >= 3:
		draw_polyline(_closed_copy(inner), Color(ORANGE, 0.42 * fade), 1.3, true)
	var sweep: float = -PI * 0.5 + u * TAU * 0.85
	var slash: PackedVector2Array = _ground_loop(camera, at, r, 14, sweep, sweep + TAU * 0.30)
	if slash.size() >= 2:
		draw_polyline(slash, Color(ORANGE, 0.55 * fade), 6.5, true)
		draw_polyline(slash, Color(1.0, 0.94, 0.78, 0.92 * fade), 3.8, true)
	var inner_slash: PackedVector2Array = _ground_loop(camera, at, r * 0.86, 10, sweep - 0.35, sweep - 0.05)
	if inner_slash.size() >= 2:
		draw_polyline(inner_slash, Color(1.0, 0.96, 0.82, 0.55 * fade), 1.8, true)
	var center: Vector2 = _project_point(camera, Land.surface(at) + Vector3.UP * 0.06)
	if _valid_point(center):
		_diamond(center, 3.0 + 2.0 * (1.0 - u), Color(1.0, 0.94, 0.78, 0.72 * fade), true)


func _fx_duel(camera: Camera3D, at: Vector3, radius: float, u: float) -> void:
	var r: float = maxf(0.08, radius)
	var fade: float = pow(clampf(1.0 - u, 0.0, 1.0), 0.80) * smoothstep(0.0, 0.07, u)
	if fade <= 0.001:
		return
	var boundary: PackedVector2Array = _ground_loop(camera, at, r, 28)
	if boundary.size() < 3:
		return
	_safe_fill(boundary, Color(AQUA, 0.055 * fade))
	draw_polyline(_closed_copy(boundary), Color(AQUA, 0.60 * fade), 1.8, true)
	var expand: float = 0.30 + 0.70 * (1.0 - pow(1.0 - u, 2.0))
	var pulse: PackedVector2Array = _ground_loop(camera, at, r * expand, 24)
	if pulse.size() >= 3:
		draw_polyline(_closed_copy(pulse), Color(0.84, 1.0, 0.98, 0.88 * fade), 2.8, true)
	var base: Vector3 = Land.surface(at)
	for k in 8:
		var angle: float = TAU * float(k) / 8.0 + 0.20
		var radial: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var p0: Vector2 = _project_point(camera, Land.surface(base + radial * r * 0.74) + Vector3.UP * 0.055)
		var p1: Vector2 = _project_point(camera, Land.surface(base + radial * r * 0.98) + Vector3.UP * 0.055)
		if not _valid_point(p0) or not _valid_point(p1):
			continue
		draw_line(p0, p1, Color(AQUA, 0.62 * fade), 1.8, true)
		var tangent: Vector3 = radial.cross(Vector3.UP)
		for side_idx in 2:
			var side_v: float = -1.0 if side_idx == 0 else 1.0
			var wing_world: Vector3 = Land.surface(base + radial * r * 0.88 + tangent * 0.16 * side_v) + Vector3.UP * 0.055
			var wing: Vector2 = _project_point(camera, wing_world)
			if _valid_point(wing):
				draw_line(p1, wing, Color(AQUA, 0.50 * fade), 1.4, true)


func _fx_fire(camera: Camera3D, at: Vector3, dir: Vector3, radius: float, u: float, age: float) -> void:
	var r: float = clampf(radius, 0.2, 2.2)
	var flat := Vector3(dir.x, 0.0, dir.z)
	var length: float = flat.length()
	var fade: float = 1.0 - smoothstep(0.55, 1.0, u)
	if fade <= 0.001:
		return
	var base: Vector3 = Land.surface(at)
	if length <= 0.15:
		var glow: PackedVector2Array = _ground_loop(camera, at, r * (0.55 + 0.35 * u), 14)
		if glow.size() >= 3:
			_safe_fill(glow, Color(ORANGE, 0.12 * fade))
			draw_polyline(_closed_copy(glow), Color(ORANGE, 0.62 * fade), 1.5, true)
		return
	var forward: Vector3 = flat / length
	var side: Vector3 = forward.cross(Vector3.UP).normalized()
	var segments: int = 10
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var valid: bool = true
	for i in range(segments + 1):
		var t: float = float(i) / float(segments)
		var taper: float = pow(maxf(sin(PI * clampf(t, 0.02, 0.98)), 0.0), 0.55)
		var half_w: float = r * 0.90 * taper * (0.86 + 0.14 * sin(t * 9.0 + age * 12.0))
		var center: Vector3 = base + forward * (length * t)
		var wl: Vector3 = Land.surface(center - side * half_w) + Vector3.UP * 0.05
		var wr: Vector3 = Land.surface(center + side * half_w) + Vector3.UP * 0.05
		var pl: Vector2 = _project_point(camera, wl)
		var pr: Vector2 = _project_point(camera, wr)
		if not _valid_point(pl) or not _valid_point(pr):
			valid = false
			break
		left.append(pl)
		right.append(pr)
	if valid and left.size() >= 2:
		var polygon := PackedVector2Array()
		polygon.append_array(left)
		for i in range(right.size() - 1, -1, -1):
			polygon.append(right[i])
		_safe_fill(polygon, Color(ORANGE, 0.15 * fade))
		draw_polyline(left, Color(ORANGE, 0.72 * fade), 1.6, true)
		draw_polyline(right, Color(ORANGE, 0.72 * fade), 1.6, true)
		var c0: Vector2 = _project_point(camera, Land.surface(base + forward * length * 0.08) + Vector3.UP * 0.065)
		var c1: Vector2 = _project_point(camera, Land.surface(base + forward * length * 0.92) + Vector3.UP * 0.065)
		if _valid_point(c0) and _valid_point(c1):
			draw_line(c0, c1, Color(1.0, 0.89, 0.62, 0.55 * fade), 1.4, true)
	for i in 12:
		var salt: float = float(i) * 12.9898 + 4.1
		var t: float = fposmod(salt * 0.618 + age * 0.35, 1.0)
		var lateral: float = (sin(salt * 3.7 + age * 6.0) * 0.6 + sin(salt * 1.3) * 0.4) * r * (0.55 + 0.35 * (1.0 - t))
		var lift: float = 0.12 + 0.38 * (1.0 - t) * (0.6 + 0.4 * sin(salt * 2.1 + age * 9.0))
		var world: Vector3 = base + forward * (length * t) + side * lateral + Vector3.UP * lift
		var point: Vector2 = _project_point(camera, world)
		if not _valid_point(point):
			continue
		var flicker: float = 0.55 + 0.45 * sin(salt * 9.0 + age * 22.0)
		var tint: Color = ORANGE if (i & 1) != 0 else GOLD
		draw_circle(point, 1.5 + 1.4 * (1.0 - t), Color(tint, fade * flicker * 0.8))


func _fx_gravity(camera: Camera3D, at: Vector3, radius: float, u: float) -> void:
	var r: float = clampf(radius, 0.5, 10.0)
	var fade: float = pow(clampf(1.0 - u, 0.0, 1.0), 0.8) * smoothstep(0.0, 0.12, u)
	if fade <= 0.001:
		return
	var disc: PackedVector2Array = _ground_loop(camera, at, r * 0.92, 26)
	if disc.size() >= 3:
		_safe_fill(disc, Color(VIOLET, 0.07 * fade))
	for k in 3:
		var phase: float = fposmod(u * 1.15 + float(k) / 3.0, 1.0)
		var rr: float = r * (1.0 - 0.82 * phase)
		var loop: PackedVector2Array = _ground_loop(camera, at, rr, 22)
		if loop.size() >= 3:
			var ring_alpha: float = (1.0 - phase) * (0.35 + 0.45 * fade)
			draw_polyline(_closed_copy(loop), Color(VIOLET, ring_alpha), 1.8, true)
	var base: Vector3 = Land.surface(at)
	for i in 8:
		var angle: float = TAU * float(i) / 8.0 + u * 1.4
		var r0: float = r * (0.82 - 0.25 * fposmod(u + float(i) * 0.13, 1.0))
		var radial: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var radial2: Vector3 = Vector3(cos(angle + 0.08), 0.0, sin(angle + 0.08))
		var p0: Vector2 = _project_point(camera, Land.surface(base + radial * r0) + Vector3.UP * 0.055)
		var p1: Vector2 = _project_point(camera, Land.surface(base + radial2 * r0 * 0.62) + Vector3.UP * 0.055)
		if _valid_point(p0) and _valid_point(p1):
			draw_line(p0, p1, Color(VIOLET, 0.48 * fade), 1.6, true)
	var center: Vector2 = _project_point(camera, base + Vector3.UP * 0.06)
	if _valid_point(center):
		draw_circle(center, 3.0 + 2.0 * sin(u * PI), Color(0.84, 0.77, 1.0, 0.55 * fade))


func _fx_bleed(camera: Camera3D, at: Vector3, radius: float, u: float) -> void:
	var r: float = clampf(radius, 0.25, 1.8)
	var fade: float = pow(clampf(1.0 - u, 0.0, 1.0), 1.1)
	if fade <= 0.001:
		return
	var rr: float = r * (0.55 + 0.45 * (1.0 - pow(1.0 - u, 2.0)))
	var loop: PackedVector2Array = _ground_loop(camera, at, rr, 12)
	if loop.size() >= 3:
		draw_polyline(_closed_copy(loop), Color(CRIMSON, 0.78 * fade), 1.7, true)
	var base: Vector3 = Land.surface(at)
	var center: Vector2 = _project_point(camera, base + Vector3.UP * 0.06)
	if not _valid_point(center):
		return
	var spread: float = 6.0 + 14.0 * u
	for i in 3:
		var angle: float = TAU * float(i) / 3.0 + at.x * 0.7 + at.z * 0.3 + u * 0.6
		var drop: Vector2 = center + Vector2(cos(angle), sin(angle) * 0.55 + 0.35) * spread * (0.7 + 0.3 * float(i))
		var drop_alpha: float = 0.82 * fade
		draw_circle(drop, 2.3 + 0.5 * (1.0 - u), Color(CRIMSON, drop_alpha))
		draw_circle(drop + Vector2(-0.7, -0.8), 0.7, Color(1.0, 0.82, 0.84, drop_alpha * 0.85))


func _fx_echo(camera: Camera3D, at: Vector3, dir: Vector3, radius: float, u: float) -> void:
	var r: float = clampf(radius * 1.8, 0.8, 6.0)
	var fade: float = pow(clampf(1.0 - u, 0.0, 1.0), 1.0) * smoothstep(0.0, 0.08, u)
	if fade <= 0.001:
		return
	var expand: float = 0.55 + 0.6 * (1.0 - pow(1.0 - u, 2.0))
	var loop1: PackedVector2Array = _ground_loop(camera, at, r * expand, 24)
	if loop1.size() >= 3:
		draw_polyline(_closed_copy(loop1), Color(AQUA, 0.85 * fade), 2.0, true)
	if u > 0.1:
		var r2: float = maxf(0.18, r * (expand - 0.22))
		var loop2: PackedVector2Array = _ground_loop(camera, at, r2, 20)
		if loop2.size() >= 3:
			var alpha2: float = 0.60 * fade * clampf((u - 0.1) / 0.15, 0.0, 1.0)
			draw_polyline(_closed_copy(loop2), Color(0.84, 1.0, 0.98, alpha2), 1.5, true)
	var flat: Vector3 = _flat_dir(dir)
	var side: Vector3 = flat.cross(Vector3.UP).normalized()
	var base: Vector3 = Land.surface(at)
	var half_len: float = r * 0.55
	var p0: Vector2 = _project_point(camera, Land.surface(base - side * half_len * 0.85) + Vector3.UP * 0.065)
	var p1: Vector2 = _project_point(camera, Land.surface(base + side * half_len * 0.85) + Vector3.UP * 0.065)
	if _valid_point(p0) and _valid_point(p1):
		draw_line(p0, p1, Color(0.92, 1.0, 0.99, 0.75 * fade), 2.2, true)
	var center: Vector2 = _project_point(camera, base + Vector3.UP * 0.06)
	if _valid_point(center):
		_diamond(center, 4.0 + 3.0 * sin(u * PI), Color(0.75, 0.99, 0.95, 0.8 * fade), true)


func _fx_delayed(camera: Camera3D, at: Vector3, dir: Vector3, radius: float, u: float) -> void:
	var r: float = clampf(radius, 0.5, 9.0)
	var flat: Vector3 = _flat_dir(dir)
	var side: Vector3 = flat.cross(Vector3.UP).normalized()
	var half_angle: float = PI * 0.25
	var fade: float = pow(clampf(1.0 - u, 0.0, 1.0), 0.9) * smoothstep(0.0, 0.10, u)
	if fade <= 0.001:
		return
	var base: Vector3 = Land.surface(at)
	var apex: Vector2 = _project_point(camera, base + Vector3.UP * 0.045)
	if not _valid_point(apex):
		return
	var segments: int = 14
	var outer_arc := PackedVector2Array()
	var inner_arc := PackedVector2Array()
	var valid: bool = true
	for i in range(segments + 1):
		var t: float = float(i) / float(segments)
		var angle: float = lerpf(-half_angle, half_angle, t)
		var radial: Vector3 = flat * cos(angle) + side * sin(angle)
		var wo: Vector3 = Land.surface(base + radial * r) + Vector3.UP * 0.05
		var wi: Vector3 = Land.surface(base + radial * (r * 0.58)) + Vector3.UP * 0.05
		var po: Vector2 = _project_point(camera, wo)
		var pi: Vector2 = _project_point(camera, wi)
		if not _valid_point(po) or not _valid_point(pi):
			valid = false
			break
		outer_arc.append(po)
		inner_arc.append(pi)
	if not valid or outer_arc.size() < 3:
		return
	var pulse: float = 0.72 + 0.28 * sin(u * PI)
	var polygon := PackedVector2Array()
	polygon.append(apex)
	polygon.append_array(outer_arc)
	_safe_fill(polygon, Color(ORANGE, 0.11 * fade * pulse))
	var inner_polygon := PackedVector2Array()
	inner_polygon.append(apex)
	inner_polygon.append_array(inner_arc)
	_safe_fill(inner_polygon, Color(GOLD, 0.09 * fade * pulse))
	var edge: Color = Color(ORANGE, 0.86 * fade)
	draw_polyline(outer_arc, edge, 2.0, true)
	draw_line(apex, outer_arc[0], edge, 1.8, true)
	draw_line(apex, outer_arc[outer_arc.size() - 1], edge, 1.8, true)
	var tip: Vector2 = _project_point(camera, Land.surface(base + flat * r) + Vector3.UP * 0.06)
	if _valid_point(tip):
		draw_line(apex, tip, Color(1.0, 0.88, 0.66, 0.55 * fade), 1.3, true)


func _fx_execute(camera: Camera3D, at: Vector3, dir: Vector3, radius: float, u: float) -> void:
	var r: float = clampf(radius * 1.7, 0.9, 6.0)
	var fade: float = pow(clampf(1.0 - u, 0.0, 1.0), 1.15) * smoothstep(0.0, 0.07, u)
	if fade <= 0.001:
		return
	var flat: Vector3 = _flat_dir(dir)
	var side: Vector3 = flat.cross(Vector3.UP).normalized()
	var base: Vector3 = Land.surface(at)
	var ring_radius: float = r * (0.45 + 0.55 * (1.0 - pow(1.0 - u, 2.0)))
	var loop: PackedVector2Array = _ground_loop(camera, at, ring_radius, 20)
	if loop.size() >= 3:
		draw_polyline(_closed_copy(loop), Color(GOLD, 0.55 * fade), 1.5, true)
	for k in 2:
		var direction: Vector3 = (flat * (1.0 if k == 0 else -1.0) + side * (0.55 if k == 0 else -0.55)).normalized()
		var p0: Vector2 = _project_point(camera, Land.surface(base - direction * r * 0.86) + Vector3.UP * 0.06)
		var p1: Vector2 = _project_point(camera, Land.surface(base + direction * r * 0.86) + Vector3.UP * 0.06)
		if _valid_point(p0) and _valid_point(p1):
			draw_line(p0, p1, Color(0.23, 0.09, 0.03, 0.55 * fade), 4.5, true)
			draw_line(p0, p1, Color(1.0, 0.90, 0.66, 0.90 * fade), 2.0, true)
	var center: Vector2 = _project_point(camera, base + Vector3.UP * 0.07)
	if _valid_point(center):
		_diamond(center, 5.0 + 4.0 * (1.0 - u), Color(1.0, 0.95, 0.78, 0.85 * fade), true)
		_diamond(center, 9.0 + 5.0 * (1.0 - u), Color(GOLD, 0.65 * fade), false)


func _fx_shadow(camera: Camera3D, at: Vector3, dir: Vector3, radius: float, u: float) -> void:
	var r: float = clampf(radius, 0.6, 8.0)
	var flat: Vector3 = _flat_dir(dir)
	var side: Vector3 = flat.cross(Vector3.UP).normalized()
	var fade: float = pow(clampf(1.0 - u, 0.0, 1.0), 0.95) * smoothstep(0.0, 0.08, u)
	if fade <= 0.001:
		return
	var base: Vector3 = Land.surface(at)
	var half: float = 1.18
	var segments: int = 22
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var valid: bool = true
	for i in range(segments + 1):
		var t: float = float(i) / float(segments)
		var angle: float = lerpf(-half, half, t)
		var taper: float = pow(maxf(sin(PI * t), 0.0), 0.6)
		var ro: float = r
		var ri: float = r - r * (0.03 + 0.21 * taper)
		var radial: Vector3 = flat * cos(angle) + side * sin(angle)
		var wo: Vector3 = Land.surface(base + radial * ro) + Vector3.UP * 0.055
		var wi: Vector3 = Land.surface(base + radial * ri) + Vector3.UP * 0.05
		var po: Vector2 = _project_point(camera, wo)
		var pi: Vector2 = _project_point(camera, wi)
		if not _valid_point(po) or not _valid_point(pi):
			valid = false
			break
		outer.append(po)
		inner.append(pi)
	if not valid or outer.size() < 3:
		return
	var polygon := PackedVector2Array()
	polygon.append_array(outer)
	for i in range(inner.size() - 1, -1, -1):
		polygon.append(inner[i])
	_safe_fill(polygon, Color(VIOLET, 0.16 * fade))
	draw_polyline(outer, Color(0.88, 0.80, 1.0, 0.88 * fade), 2.3, true)
	draw_polyline(inner, Color(VIOLET, 0.60 * fade), 1.2, true)
	var secondary: PackedVector2Array = _ground_loop(camera, at, r * 0.72, 18, -half * 0.85, half * 0.85)
	if secondary.size() >= 3:
		draw_polyline(secondary, Color(0.62, 0.48, 1.0, 0.50 * fade), 1.3, true)


func _draw_streak(mid: float) -> void:
	var alpha := streak.fade
	var tier := streak.tier
	var flash := streak.pulse * streak.pulse
	var accent := Color(streak.COLORS[tier], alpha)
	var title: String = streak.TITLES[tier]
	var extent := 98.0 + tier * 9.0
	var number := "×%d" % streak.count
	var number_px := 38 + roundi(7.0 * flash)
	var digits := heavy.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, number_px).x
	var letters := heavy.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var left := -(digits + letters + 12.0) * 0.5
	var streak_y := 123.0 if (g.run_enabled or g.endless) else 62.0
	if _showcase() != null:
		streak_y = 150.0
	if _is_dojo():
		streak_y = 132.0
	draw_set_transform(Vector2(mid, streak_y))
	# Faceted backplate and a timer that drains towards the centre.
	var plate := PackedVector2Array([Vector2(-extent-15, -20), Vector2(extent+15,-20),
		Vector2(extent-6,23), Vector2(-extent+6,23)])
	draw_colored_polygon(plate, Color(INK, 0.79 * alpha))
	draw_line(Vector2(-extent-15,-20), Vector2(extent+15,-20), Color(accent, alpha*0.36), 1.0)
	var bar := (extent-6) * streak.remaining / streak.WINDOW
	draw_line(Vector2(-bar,23), Vector2(bar,23), accent, 2.5)
	for side in [-1, 1]:
		var start := Vector2(side * (extent+7), 3)
		var finish := start + Vector2(side * (56 + flash * 19), -9)
		draw_colored_polygon(PackedVector2Array([start, finish, start + Vector2(-side * 3, 5)]), accent)
		for j in tier + 1:
			var p := start + Vector2(side * (6 + j * 9), 10)
			draw_line(p, p + Vector2(side * 5, -9), accent, 3.0, true)
		_diamond(Vector2(side*bar,23), 3.5, Color(IVORY,alpha), true)
	_label(Vector2(left, 14 + flash * 2), number, number_px, accent, true)
	_label(Vector2(left + digits + 12, 8), title, 18, Color(IVORY,alpha), true)
	draw_set_transform(Vector2.ZERO)

func _draw_wave_clock(mid: float) -> void:
	var seconds := ceili(g.run.remaining)
	var time := "%d:%02d" % [floori(seconds / 60.0), seconds % 60]
	var tint := GOLD if seconds > 5 else Color("ff9c78")
	_panel(mid - 109, 24, 218, 60, tint)
	_label(Vector2(mid - 52, 59), "ВОЛНА %d / %d" % [g.run.wave, WaveRun.TOTAL], 16, DUST, true, true)
	_label(Vector2(mid + 59, 62), time, 30, tint, true, true)
	var ratio := clampf(g.run.remaining / g.run.duration(), 0.0, 1.0)
	draw_line(Vector2(mid - 98, 75), Vector2(mid - 98 + 196 * ratio, 75), tint, 2)

func _draw_endless_clock(mid: float) -> void:
	var seconds := floori(g.run.remaining)
	var time := "%d:%02d" % [floori(seconds / 60.0), seconds % 60]
	_panel(mid - 109, 24, 218, 60, GOLD)
	_label(Vector2(mid - 52, 59), "МЯСОРУБКА", 16, DUST, true, true)
	_label(Vector2(mid + 59, 62), time, 30, GOLD, true, true)
	var ratio := clampf(g.horde.living / float(maxi(1, g.horde.positions.size())), 0.0, 1.0)
	draw_line(Vector2(mid - 98, 75), Vector2(mid - 98 + 196 * ratio, 75), GOLD, 2)

func _draw_showcase_selector(mid: float, stage: int, build_path: int) -> void:
	var w := 470.0
	var x := mid - w * 0.5
	var y := 20.0
	var h := 84.0
	_panel(x, y, w, h, GOLD)
	var tab_w := 140.0
	var gap := 10.0
	var tab_x := x + (w - (tab_w * 3.0 + gap * 2.0)) * 0.5
	var tab_y := y + 11.0
	var tab_h := 31.0
	for i in 3:
		var tx := tab_x + i * (tab_w + gap)
		var active := i == stage
		var outline := PackedVector2Array([
			Vector2(tx + 6, tab_y), Vector2(tx + tab_w, tab_y),
			Vector2(tx + tab_w, tab_y + tab_h - 6), Vector2(tx + tab_w - 6, tab_y + tab_h),
			Vector2(tx, tab_y + tab_h), Vector2(tx, tab_y + 6), Vector2(tx + 6, tab_y)])
		var fill := outline.slice(0, outline.size() - 1)
		if active:
			draw_colored_polygon(fill, Color(GOLD, 0.18))
			draw_polyline(outline, Color(GOLD, 0.9), 1.4, true)
			draw_line(Vector2(tx + 9, tab_y + tab_h), Vector2(tx + tab_w - 9, tab_y + tab_h), GOLD, 2.0)
			_diamond(Vector2(tx + 18, tab_y + tab_h * 0.5), 4.0, GOLD, true)
		else:
			draw_colored_polygon(fill, Color(INK, 0.55))
			draw_polyline(outline, Color(LINE, 0.42), 1.0, true)
		_label(Vector2(tx + tab_w * 0.5 + (6.0 if active else 0.0), tab_y + 21.0),
			SHOWCASE_TABS[i], 15, GOLD if active else DUST, true, true)
	draw_line(Vector2(x + 16, y + 52.0), Vector2(x + w - 16, y + 52.0), Color(LINE, 0.35), 1.0)
	if stage == 0:
		_label(Vector2(mid, y + 76.0), "ЛКМ ×3 — третий удар сильнее", 15, IVORY, false, true)
	else:
		var build_name: String = SHOWCASE_BUILDS[build_path]
		var hint := "  ·  Q сменить билд"
		var name_w := heavy.get_string_size(build_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var hint_w := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var start := mid - (name_w + hint_w) * 0.5
		_label(Vector2(start, y + 76.0), build_name, 15, GOLD, true)
		_label(Vector2(start + name_w, y + 76.0), hint, 15, DUST)

func _draw_showcase_tip(mid: float, y: float, stage: int, build_path: int) -> void:
	var mix: String = SHOWCASE_MIX[stage]
	var tip := "Двигайтесь или кликайте — третий взмах серии сильнее."
	if stage > 0:
		tip = "Билд «%s»: %s." % [SHOWCASE_BUILDS[build_path], SHOWCASE_BENEFITS[build_path]]
	var width := maxf(font.get_string_size(mix, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x,
		heavy.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x) + 52.0
	width = maxf(width, 360.0)
	var h := 62.0
	var x := mid - width * 0.5
	var py := y - 132.0 - h
	_panel(x, py, width, h, AQUA)
	_label(Vector2(mid, py + 25.0), mix, 16, IVORY, false, true)
	_label(Vector2(mid, py + 49.0), tip, 16, GOLD, true, true)

func _perk_rect(index: int) -> Rect2:
	return Rect2(size * 0.5 + Vector2(-437 + index * 294, -39), Vector2(286, 151))

func perk_at(point: Vector2) -> int:
	for i in g.progress.choices.size():
		if _perk_rect(i).has_point(point):
			return i
	return -1

func _draw_run_overlay(guest: bool) -> void:
	var center := size * 0.5
	draw_rect(Rect2(Vector2.ZERO, size), Color("070f1ccf"))
	if g.run.phase == WaveRun.BREAK:
		_label(center + Vector2(0, -180), "Волна %d отбита" % g.run.wave, 43, IVORY, true, true)
		_label(center + Vector2(0, -128), "Следующая волна через %d с" % ceili(g.run.remaining), 24, GOLD, true, true)
		var choices: PackedInt32Array = g.progress.choices
		if choices.is_empty():
			_label(center + Vector2(0, -64), ("Все готовы" if g.run.countdown else "Ждём выбора напарника"), 20, DUST, false, true)
		else:
			_label(center + Vector2(0,-65), "Выберите перк · доступно выборов %d" % g.progress.pending, 21, IVORY, false, true)
		for index in choices.size():
			var id := choices[index]
			var box := _perk_rect(index)
			var color := AQUA if box.has_point(get_local_mouse_position()) else GOLD
			_panel(box.position.x, box.position.y, box.size.x, box.size.y, color)
			_label(box.position + Vector2(20,31), str(index+1), 18, color, true)
			_label(box.position + Vector2(20,69), Progress.TITLES[id], 23, IVORY, true)
			var note: String = Progress.NOTES[id]
			if id == Progress.FINISHER and g.progress.ranks[id] > 0:
				note = "Волна третьего взмаха летит дальше"
			_label(box.position + Vector2(20,100), note, 15, DUST)
			_label(box.position + Vector2(20,130), "Ранг %d" % (g.progress.ranks[id]+1), 14, color, true)
		if g.hp <= 0:
			_label(center + Vector2(0, 164), "Вы вернётесь в начале следующей волны", 19, AQUA, true, true)
		return
	var won: bool = g.run.phase == WaveRun.VICTORY
	_label(center + Vector2(0, -84), "Пять волн отбиты" if won else "Забег окончен", 50, IVORY, true, true)
	_label(center + Vector2(0, -32), "Волна %d / %d     ·     Убито %d" % [g.run.wave, WaveRun.TOTAL, g.progress.kills], 23, GOLD, true, true)
	_label(center + Vector2(0, 38), "R   Запросить новый забег" if guest else "R   Начать новый забег", 21, IVORY, true, true)
