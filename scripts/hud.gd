extends Control

const Land := preload("res://scripts/terrain.gd")

const T := preload("res://scripts/tuning.gd")
const WaveRun := preload("res://scripts/wave_run.gd")
const Progress := preload("res://scripts/run_progress.gd")
const EnemyHealthBars := preload("res://scripts/enemy_health_bars.gd")
const INK := Color("0c1420ed")
const IVORY := Color("fff3dc")
const GOLD := Color("f6c67c")
const AQUA := Color("6cf7df")
const DUST := Color("b7c8d6")
const LINE := Color("6c858c")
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
		streak.step(delta, g)
		health_bars.step(delta, g)
	queue_redraw()

func _label(at: Vector2, value: String, px: int, color: Color, bold := false, centered := false) -> void:
	var face := heavy if bold else font
	if centered:
		at.x -= roundf(face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5)
	draw_string_outline(face, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color(Color("07101bbd"), 0.74 * color.a))
	draw_string(face, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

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
	return bool(g.can_dash()) if g.has_method("can_dash") else true

func _can_slam() -> bool:
	return bool(g.can_slam()) if g.has_method("can_slam") else true

func _can_spin() -> bool:
	return bool(g.can_spin()) if g.has_method("can_spin") else true

func _blade_radius() -> float:
	if g.combat.has_method("blade_radius"):
		return float(g.combat.blade_radius())
	return T.SWING_RADIUS * g.combat.reach_scale

func _badge_width(key: String, title: String) -> float:
	var right := 43.0 + maxf(heavy.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x,
		font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x)
	return 34.0 + right

func _reticle() -> void:
	var origin: Vector3 = Land.surface(g.ground)
	var dir: Vector3 = g.combat.facing if g.combat.swing >= 0 else g.aim
	var side := dir.cross(Vector3.UP)
	var color := GOLD if g.empowered else AQUA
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
		for i in 48:
			var a := i * TAU / 48
			var b := a + 0.082
			var start: Vector3 = origin + Vector3(cos(a),0,sin(a)) * T.SLAM_RADIUS * g.combat.reach_scale
			var end: Vector3 = origin + Vector3(cos(b),0,sin(b)) * T.SLAM_RADIUS * g.combat.reach_scale
			draw_line(rig.unproject_position(Land.surface(start)), rig.unproject_position(Land.surface(end)), Color(GOLD,0.72), 2.0, true)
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
