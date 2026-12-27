extends Control

const T := preload("res://scripts/tuning.gd")
const INK := Color("0c1420ed")
const IVORY := Color("fff3dc")
const GOLD := Color("f6c67c")
const AQUA := Color("6cf7df")
const DUST := Color("b7c8d6")
const LINE := Color("6c858c")
var g
var font := SystemFont.new()
var heavy := SystemFont.new()

func setup(game) -> void:
	g = game
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font.font_names = PackedStringArray(["Segoe UI", "Arial"])
	heavy.font_names = font.font_names
	heavy.font_weight = 700

func _process(_delta: float) -> void:
	queue_redraw()

func _label(at: Vector2, value: String, px: int, color: Color, bold := false, centered := false) -> void:
	var face := heavy if bold else font
	if centered:
		at.x -= roundf(face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5)
	draw_string_outline(face, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color("07101bbd"))
	draw_string(face, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _panel(x: float, y: float, w: float, h: float, accent: Color) -> void:
	var path := PackedVector2Array([Vector2(x+10,y), Vector2(x+w,y), Vector2(x+w,y+h-10), Vector2(x+w-10,y+h), Vector2(x,y+h), Vector2(x,y+10), Vector2(x+10,y)])
	draw_colored_polygon(path, INK)
	draw_polyline(path, Color(accent, 0.48), 1.2, true)
	draw_line(Vector2(x+10,y), Vector2(x+55,y), accent, 2)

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

func _reticle() -> void:
	var origin: Vector3 = g.ground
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
		# Project the actual landing radius onto the ground while in the air.
		for i in 48:
			var a := i * TAU / 48
			var b := a + 0.082
			var start := origin + Vector3(cos(a),0,sin(a)) * T.SLAM_RADIUS
			var end := origin + Vector3(cos(b),0,sin(b)) * T.SLAM_RADIUS
			draw_line(rig.unproject_position(start), rig.unproject_position(end), Color(GOLD,0.72), 2.0, true)
		return
	var tip := rig.unproject_position(origin + dir * 2.86)
	var left := rig.unproject_position(origin + dir * 2.32 - side * 0.27)
	var right := rig.unproject_position(origin + dir * 2.32 + side * 0.27)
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
	if g.pain > 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0,0.12,0.08,g.pain*0.36))
	if g.hp > 0:
		_reticle()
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
	_label(Vector2(111,55), "КЛИНОК" if not g.empowered else "РАЗЛОМ", 18, accent, true)
	_label(Vector2(252,55), "%d / %d" % [g.hp,T.HP], 17, IVORY, true)
	draw_rect(Rect2(112,67,224,13), Color("432b38"))
	draw_rect(Rect2(112,67,224*g.hp/float(T.HP),13), Color("e75754"))
	draw_rect(Rect2(112,67,224*g.hp/float(T.HP),3), Color("ff9380"))
	for i in range(1,10):
		draw_line(Vector2(112+i*22.4,67), Vector2(112+i*22.4,80), INK, 2)
	_label(Vector2(113,99), "F1   " + ("Усиление включено" if g.empowered else "Включить усиление"), 14, DUST)
	var rx := size.x - 372
	_panel(rx,26,344,82,GOLD)
	for i in 3:
		var x := rx + 58 + i*114
		if i > 0:
			draw_line(Vector2(x-57,44),Vector2(x-57,91),Color(LINE,0.5))
		_label(Vector2(x,55), ["ВРАГИ","ЗА УДАР","УБИТО"][i], 14, DUST, true, true)
		_label(Vector2(x,90), str([g.horde.living,g.combat.last,g.combat.total][i]), 28, GOLD if i == 1 else IVORY, true, true)
	_label(Vector2(size.x-117,132), "RIFT 0.3" if g.preview else "%d FPS" % Engine.get_frames_per_second(), 16, DUST, true)
	if "net" in g and g.net:
		var net_mode: String = g.net.mode
		var net_text: String = {"hosting": "Хост", "connecting": "Подключение…", "client": "Подключено"}.get(net_mode, "Офлайн")
		_label(Vector2(rx + 12, 132), "F3   Сеть  ·  " + net_text, 16, DUST if net_mode == "offline" else AQUA, true)
	if g.pop > 0 and g.combat.last >= 2:
		_label(Vector2(mid,105-g.pop*20), "× %d" % g.combat.last, 40, GOLD, true, true)
	var by := y - 68
	_panel(mid-365,by-45,730,90,accent)
	_badge(Vector2(mid-313,by),0,"ЛКМ","Обвал" if g.jumping else "Взмах",g.combat.cooldown if not g.jumping else 0.0,T.SWING_CD,accent)
	_badge(Vector2(mid-141,by),1,"ПКМ","Вихрь",g.combat.ring_cd,T.RING_CD,AQUA)
	_badge(Vector2(mid+34,by),2,"ПРОБЕЛ","Прыжок",g.jump_cd,T.JUMP_CD,GOLD)
	_badge(Vector2(mid+217,by),3,"SHIFT","Рывок",g.dash_cd,T.DASH_CD,IVORY)
	_label(Vector2(34,y-63),"WASD   Движение",17,IVORY,true)
	_label(Vector2(34,y-35),"СКМ   Камера    ·    Колесо   Зум",16,DUST)
	var guest: bool = g.net and g.net.mode == "client"
	var in_coop: bool = not teammate.is_empty() or guest
	var round_text := "Орда %d   ·   Раунд ведёт хост" if guest else "F2   Орда %d    ·    R   Заново"
	_label(Vector2(size.x-250,y-63),round_text % T.COUNTS[g.count_index],16,IVORY,true)
	_label(Vector2(size.x-250,y-35),("Esc   Сеть    ·    M   " if g.net and g.net.mode != "offline" else "Esc   Пауза    ·    M   ") + ("Без звука" if g.audio.muted else "Звук"),16,DUST)
	if not g.started or g.jumping:
		_label(Vector2(mid,y-142), "ЛКМ в воздухе   ·   Удар по земле" if g.jumping else "Двигайтесь или атакуйте, чтобы начать     ·     Пробел + ЛКМ   Удар по земле", 19, IVORY, true, true)
	if g.hp <= 0 and in_coop and int(teammate.get("hp",0)) > 0:
		_label(Vector2(mid,y-142), "Вы пали · Наблюдаете за напарником", 21, IVORY, true, true)
	elif g.suspended or g.hp <= 0:
		draw_rect(Rect2(Vector2.ZERO,size),Color("070f1cc2"))
		_label(Vector2(mid,y*0.5-72),"R   I   F   T",24,AQUA,true,true)
		_label(Vector2(mid,y*0.5), "Пауза" if g.hp > 0 else "Вы пали",54,IVORY,true,true)
		_label(Vector2(mid,y*0.5+49),"Убито  %d     ·     Лучший удар  %d" % [g.combat.total,g.combat.best],23,GOLD,true,true)
		_label(Vector2(mid,y*0.5+107),"Esc    Продолжить" if g.hp > 0 else ("Хост может начать новый раунд" if guest else "R    Начать заново"),21,IVORY,true,true)
