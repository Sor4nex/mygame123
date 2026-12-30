extends RefCounted

# Enemy health bars. All state lives in flat dictionaries keyed by crowd index
# and every bar is drawn through the HUD canvas commands. Dojo captains are
# kept in the set even at full health and receive a gold crown; the live
# duelist focus gets a gold multiplier badge (never regular enemies).
const Land := preload("res://scripts/terrain.gd")
const T := preload("res://scripts/tuning.gd")
const WaveRun := preload("res://scripts/wave_run.gd")

const MAX_BARS := 12
const DOJO_MAX_BARS := 16
const CHIP_HOLD := 0.14
const CHIP_DRAIN := 0.38
const RECENT_TIME := 4.0
const RECENT_BONUS := 6.0
const HEAVY_BONUS := 2.5
const ELITE_BONUS := 60.0
const FOCUS_BONUS := 120.0
const GRUNT_WIDTH := 46.0
const HEAVY_WIDTH := 58.0
const ELITE_WIDTH := 66.0
const GRUNT_HEIGHT := 5.0
const HEAVY_HEIGHT := 6.0
const ELITE_HEIGHT := 7.0
const GRUNT_ANCHOR := 2.05
const HEAVY_ANCHOR := 2.24
const PAD := 4.0
const CROWN_HEADROOM := 18.0
const BADGE_WIDTH := 42.0
const BADGE_ROOM := 48.0

const BORDER := Color("070d16f2")
const TRACK := Color("21151ce6")
const FILL := Color("e24d54")
const FILL_TOP := Color("ff8a78")
const FILL_SHADE := Color("8f2630cc")
const CHIP := Color("ffe2bd")
const ARMOR := Color("f2bd76")
const CROWN_GOLD := Color("ffd24a")
const CROWN_LIGHT := Color("fff3b0")
const CROWN_DARK := Color("2a1604f2")
const BADGE_INK := Color("0c1420f5")

var selected: Array[Dictionary] = []
var _entries: Dictionary = {}
var _known: Dictionary = {}
var _recent: Dictionary = {}
var _dead := false
var _initialized := false
var _mode := -1
var _run_id := 0
var _combat_id := 0
var _progress_id := 0
var _horde_id := 0
var _crowd_size := -1
var _wave := -1
var _phase := -1
var _showcase_id := 0
var _showcase_stage := -1
var _dojo_id := 0
var _battle_id := 0


func _showcase(game):
	if game != null and "showcase" in game:
		return game.showcase
	return null


func _is_dojo(game) -> bool:
	return game != null and "lab" in game and game.lab != null


func _max_health(horde, index: int, heavy: bool) -> int:
	if horde is Object and horde.has_method("max_health_at"):
		return maxi(1, int(horde.max_health_at(index)))
	return T.HEAVY_HP if heavy else T.GRUNT_HP


func _visual_scale(horde, index: int) -> float:
	if horde is Object and horde.has_method("visual_scale_at"):
		return maxf(0.05, float(horde.visual_scale_at(index)))
	return 1.0


func reset() -> void:
	_clear_entries()
	_dead = false
	_initialized = false


func _clear_entries() -> void:
	_entries.clear()
	_known.clear()
	_recent.clear()
	selected.clear()


func _signature_changed(game) -> bool:
	var dojo: bool = _is_dojo(game)
	var mode := 3 if dojo else (2 if game.run_enabled else (1 if game.endless else 0))
	var phase := int(game.run.phase) if game.run_enabled and game.run != null else 0
	var wave := int(game.run.wave) if game.run != null else 0
	var run_id: int = game.run.get_instance_id() if game.run != null else 0
	var combat_id: int = game.combat.get_instance_id() if game.combat != null else 0
	var progress_id: int = game.progress.get_instance_id() if game.progress != null else 0
	var horde_id: int = game.horde.get_instance_id() if game.horde != null else 0
	var crowd_size: int = game.horde.positions.size() if game.horde != null else 0
	var showcase = _showcase(game)
	var showcase_id: int = showcase.get_instance_id() if showcase is Object else 0
	var showcase_stage: int = int(showcase.stage) if showcase != null else -1
	var dojo_id: int = 0
	var battle_id: int = 0
	if dojo:
		var lab: Variant = game.lab
		dojo_id = lab.get_instance_id()
		var battle: Variant = lab.battle
		if battle != null:
			battle_id = battle.get_instance_id()
	var changed := _initialized and (
		mode != _mode or phase != _phase or wave != _wave
		or run_id != _run_id or combat_id != _combat_id or progress_id != _progress_id
		or horde_id != _horde_id or crowd_size != _crowd_size
		or showcase_id != _showcase_id or showcase_stage != _showcase_stage
		or dojo_id != _dojo_id or battle_id != _battle_id)
	_mode = mode
	_phase = phase
	_wave = wave
	_run_id = run_id
	_combat_id = combat_id
	_progress_id = progress_id
	_horde_id = horde_id
	_crowd_size = crowd_size
	_showcase_id = showcase_id
	_showcase_stage = showcase_stage
	_dojo_id = dojo_id
	_battle_id = battle_id
	_initialized = true
	return changed


func step(delta: float, game) -> void:
	if game == null or game.combat == null or game.horde == null or game.run == null or game.progress == null:
		reset()
		return
	var dojo: bool = _is_dojo(game)
	if _signature_changed(game):
		_clear_entries()
	if game.hp <= 0:
		if not _dead:
			_clear_entries()
			_dead = true
		selected.clear()
		return
	if _dead:
		_clear_entries()
		_dead = false
	if dojo:
		if game.suspended:
			selected.clear()
			return
		_update(delta, game, true)
		_select(game, true)
		return
	if not game.run_enabled:
		selected.clear()
		return
	if _showcase(game) == null and game.run.phase != WaveRun.FIGHT:
		selected.clear()
		return
	if game.suspended:
		selected.clear()
		return
	_update(delta, game, false)
	_select(game, false)


func _focus_info(game, dojo: bool) -> Dictionary:
	if not dojo:
		return {"slot": -1, "stacks": 0, "active": false}
	var lab: Variant = game.lab
	var battle: Variant = lab.battle
	if battle == null:
		return {"slot": -1, "stacks": 0, "active": false}
	var slot: int = int(battle.focus)
	var stacks: int = clampi(int(battle.stacks), 0, 5)
	var rival: bool = int(lab.spec) == 1
	var horde = game.horde
	var active: bool = rival and slot >= 0 and slot < horde.alive.size() and horde.alive[slot] != 0 and horde.has_method("is_elite") and bool(horde.is_elite(slot))
	return {"slot": slot, "stacks": stacks, "active": active}


func _update(delta: float, game, dojo: bool) -> void:
	var horde = game.horde
	var count: int = horde.positions.size()
	for key in _recent.keys():
		var age: float = float(_recent[key]) + delta
		if age > RECENT_TIME:
			_recent.erase(key)
		else:
			_recent[key] = age
	var focus_slot: int = -1
	if dojo:
		var lab: Variant = game.lab
		var battle: Variant = lab.battle
		if battle != null:
			focus_slot = int(battle.focus)
	for i in count:
		var alive: bool = horde.alive[i] != 0
		var hp: int = int(horde.health[i])
		if not alive or hp <= 0:
			_known.erase(i)
			_entries.erase(i)
			_recent.erase(i)
			continue
		var heavy: bool = horde.heavy[i] != 0
		var elite: bool = horde is Object and horde.has_method("is_elite") and bool(horde.is_elite(i))
		var max_hp: int = _max_health(horde, i, heavy)
		hp = clampi(hp, 0, max_hp)
		var ratio: float = clampf(float(hp) / float(max_hp), 0.0, 1.0)
		var prev_hp: int = int(_known.get(i, -1))
		_known[i] = hp
		var keep_full: bool = dojo and (elite or i == focus_slot)
		if hp >= max_hp and not keep_full:
			_entries.erase(i)
			_recent.erase(i)
			continue
		var entry: Dictionary = _entries.get(i, {})
		if entry.is_empty() or int(entry.max_hp) != max_hp or bool(entry.heavy) != heavy or bool(entry.get("elite", false)) != elite:
			entry = {"ratio": ratio, "chip": ratio, "hold": 0.0, "gap": 0.0001,
				"fade": 0.0, "heavy": heavy, "elite": elite, "max_hp": max_hp}
			_entries[i] = entry
		if prev_hp >= 0 and hp < prev_hp:
			var prev_ratio: float = clampf(float(prev_hp) / float(max_hp), 0.0, 1.0)
			var next_chip: float = maxf(float(entry.chip), prev_ratio)
			entry.chip = next_chip
			entry.ratio = ratio
			entry.gap = maxf(0.0001, next_chip - ratio)
			entry.hold = CHIP_HOLD
			entry.fade = 1.0
			_recent[i] = 0.0
		elif prev_hp >= 0 and hp > prev_hp:
			entry.chip = ratio
			entry.ratio = ratio
			entry.hold = 0.0
			entry.fade = 0.0
		entry.ratio = ratio
		if float(entry.chip) < ratio:
			entry.chip = ratio
		var chip: float = float(entry.chip)
		if chip > ratio + 0.0001:
			if float(entry.hold) > 0.0:
				entry.hold = maxf(0.0, float(entry.hold) - delta)
			else:
				chip = maxf(ratio, chip - delta / CHIP_DRAIN)
				entry.chip = chip
			if chip > ratio + 0.0001:
				entry.fade = clampf((chip - ratio) / maxf(0.0001, float(entry.gap)), 0.0, 1.0)
			else:
				entry.chip = ratio
				entry.fade = 0.0
		else:
			entry.chip = ratio
			entry.fade = 0.0


func _padded(rect: Rect2, elite: bool, focus_badge: bool, badge_left: bool) -> Rect2:
	var pad_left: float = PAD
	var pad_right: float = PAD
	var pad_top: float = PAD
	var pad_bottom: float = PAD
	if elite:
		pad_top += CROWN_HEADROOM
	if focus_badge:
		pad_top += 4.0
		pad_bottom += 8.0
		if badge_left:
			pad_left += BADGE_ROOM
		else:
			pad_right += BADGE_ROOM
	return Rect2(rect.position.x - pad_left, rect.position.y - pad_top,
		rect.size.x + pad_left + pad_right, rect.size.y + pad_top + pad_bottom)


func _overlaps_selected(padded: Rect2) -> bool:
	for other in selected:
		var other_padded: Rect2 = other.padded
		if padded.intersects(other_padded):
			return true
	return false


func _select(game, dojo: bool) -> void:
	selected.clear()
	if _entries.is_empty():
		return
	var camera: Camera3D = game.rig
	if camera == null or not camera.is_inside_tree():
		return
	var view_size := _view_size(game)
	var hero: Vector3 = game.ground
	var focus: Dictionary = _focus_info(game, dojo)
	var focus_slot: int = int(focus.slot)
	var focus_active: bool = bool(focus.active)
	var stacks: int = int(focus.stacks)
	var candidates: Array[Dictionary] = []
	for key in _entries.keys():
		var i: int = int(key)
		if not _known.has(i):
			continue
		var position: Vector3 = game.horde.positions[i]
		var dx: float = position.x - hero.x
		var dz: float = position.z - hero.z
		var priority: float = sqrt(dx * dx + dz * dz)
		if _recent.has(i):
			priority -= RECENT_BONUS
		var entry: Dictionary = _entries[i]
		if bool(entry.heavy):
			priority -= HEAVY_BONUS
		if dojo:
			if bool(entry.get("elite", false)):
				priority -= ELITE_BONUS
			if focus_active and i == focus_slot:
				priority -= FOCUS_BONUS
		candidates.append({"index": i, "priority": priority})
	for a in range(1, candidates.size()):
		var current: Dictionary = candidates[a]
		var j: int = a - 1
		while j >= 0 and _before(current, candidates[j]):
			candidates[j + 1] = candidates[j]
			j -= 1
		candidates[j + 1] = current
	var hero_rect := Rect2()
	var hero_world: Vector3 = Land.surface(hero) + Vector3.UP * (1.0 + float(game.height))
	if not camera.is_position_behind(hero_world):
		var hero_point: Vector2 = camera.unproject_position(hero_world)
		hero_rect = Rect2(hero_point.x - 22.0, hero_point.y - 46.0, 44.0, 78.0)
	var limit: int = DOJO_MAX_BARS if dojo else MAX_BARS
	for candidate in candidates:
		if selected.size() >= limit:
			break
		var index: int = int(candidate.index)
		var entry: Dictionary = _entries[index]
		var heavy: bool = bool(entry.heavy)
		var elite: bool = bool(entry.get("elite", false))
		var anchor: float = (HEAVY_ANCHOR if heavy or elite else GRUNT_ANCHOR) * _visual_scale(game.horde, index)
		var world: Vector3 = Land.surface(game.horde.positions[index]) + Vector3.UP * anchor
		if camera.is_position_behind(world):
			continue
		var point: Vector2 = camera.unproject_position(world)
		if not is_finite(point.x) or not is_finite(point.y):
			continue
		var width: float = ELITE_WIDTH if elite else (HEAVY_WIDTH if heavy else GRUNT_WIDTH)
		var height: float = ELITE_HEIGHT if elite else (HEAVY_HEIGHT if heavy else GRUNT_HEIGHT)
		if point.x - width * 0.5 < 0.0 or point.x + width * 0.5 > view_size.x:
			continue
		if point.y < 22.0 or point.y + height > view_size.y:
			continue
		var focus_badge: bool = dojo and focus_active and index == focus_slot and elite
		var badge_left: bool = focus_badge and point.x + width * 0.5 + BADGE_ROOM + 2.0 > view_size.x
		var rect := Rect2(point.x - width * 0.5, point.y, width, height)
		var padded: Rect2 = _padded(rect, elite, focus_badge, badge_left)
		if not (dojo and (elite or focus_badge)) and hero_rect.size.x > 0.0 and padded.intersects(hero_rect):
			continue
		var overlaps: bool = _overlaps_selected(padded)
		if overlaps and dojo and elite:
			for attempt in 8:
				point.y -= 24.0
				if point.y - CROWN_HEADROOM - PAD < 0.0:
					break
				rect = Rect2(point.x - width * 0.5, point.y, width, height)
				padded = _padded(rect, elite, focus_badge, badge_left)
				if not _overlaps_selected(padded):
					overlaps = false
					break
		if overlaps:
			continue
		var multiplier: float = clampf(1.0 + 0.2 * float(stacks), 1.0, 2.0)
		selected.append({"index": index, "point": point, "rect": rect, "padded": padded,
			"width": width, "height": height, "ratio": float(entry.ratio),
			"chip": float(entry.chip), "fade": float(entry.fade), "heavy": heavy,
			"elite": elite, "focus_badge": focus_badge, "badge_left": badge_left,
			"stacks": stacks, "multiplier": multiplier, "recent": _recent.has(index)})


func _before(a: Dictionary, b: Dictionary) -> bool:
	var ap: float = float(a.priority)
	var bp: float = float(b.priority)
	if not is_equal_approx(ap, bp):
		return ap < bp
	return int(a.index) < int(b.index)


func _view_size(game) -> Vector2:
	var result := Vector2.ZERO
	if game.hud != null:
		result = game.hud.size
	if result.x < 2.0 or result.y < 2.0:
		var viewport: Viewport = game.rig.get_viewport()
		if viewport != null:
			result = viewport.get_visible_rect().size
	if result.x < 2.0 or result.y < 2.0:
		result = Vector2(1600, 900)
	return result


func draw(hud) -> void:
	for item in selected:
		_draw_bar(hud, item)


func _draw_bar(hud, item: Dictionary) -> void:
	var rect: Rect2 = item.rect
	var heavy: bool = bool(item.heavy)
	var elite: bool = bool(item.get("elite", false))
	var x: float = rect.position.x
	var y: float = rect.position.y
	var w: float = rect.size.x
	var h: float = rect.size.y
	var border_pad: float = 3.0 if elite else (2.5 if heavy else 2.0)
	hud.draw_rect(Rect2(x - border_pad, y - border_pad, w + border_pad * 2.0, h + border_pad * 2.0), BORDER)
	var center_x: float = x + w * 0.5
	if not elite:
		var tip_y: float = y + h + border_pad
		hud.draw_colored_polygon(PackedVector2Array([
			Vector2(center_x - 3.0, tip_y), Vector2(center_x + 3.0, tip_y),
			Vector2(center_x, tip_y + 4.0)]), BORDER)
	hud.draw_rect(rect, TRACK)
	var ratio: float = clampf(float(item.ratio), 0.0, 1.0)
	var chip: float = clampf(float(item.chip), 0.0, 1.0)
	if chip > ratio + 0.0005:
		var fade: float = clampf(float(item.fade), 0.0, 1.0)
		hud.draw_rect(Rect2(x, y, w * chip, h), Color(CHIP, lerpf(0.22, 0.92, fade)))
	if ratio > 0.0:
		hud.draw_rect(Rect2(x, y, w * ratio, h), FILL)
		hud.draw_rect(Rect2(x, y, w * ratio, minf(1.6, h)), FILL_TOP)
		if h > 4.0:
			hud.draw_rect(Rect2(x, y + h - 1.0, w * ratio, 1.0), FILL_SHADE)
	if elite:
		hud.draw_rect(Rect2(x - 2.0, y - 1.0, 2.0, h + 2.0), CROWN_GOLD)
		hud.draw_rect(Rect2(x + w, y - 1.0, 2.0, h + 2.0), CROWN_GOLD)
		hud.draw_line(Vector2(x, y), Vector2(x + w, y), Color(CROWN_LIGHT, 0.72), 1.0)
	elif heavy:
		hud.draw_rect(Rect2(x - 2.0, y - 1.0, 2.0, h + 2.0), ARMOR)
		hud.draw_rect(Rect2(x + w, y - 1.0, 2.0, h + 2.0), ARMOR)
		var notch_y: float = y - border_pad - 2.0
		hud.draw_colored_polygon(PackedVector2Array([
			Vector2(center_x, notch_y - 3.0), Vector2(center_x + 3.0, notch_y),
			Vector2(center_x, notch_y + 3.0), Vector2(center_x - 3.0, notch_y)]), ARMOR)
	if elite:
		_draw_crown(hud, Vector2(center_x, y - 9.0))
	if bool(item.get("focus_badge", false)):
		_draw_focus_badge(hud, item, x, y, w, h)


func _draw_crown(hud, base: Vector2) -> void:
	var points := PackedVector2Array([
		base + Vector2(-9.5, 0.0), base + Vector2(-12.0, -8.0),
		base + Vector2(-6.0, -4.6), base + Vector2(0.0, -12.5),
		base + Vector2(6.0, -4.6), base + Vector2(12.0, -8.0),
		base + Vector2(9.5, 0.0)])
	var outline := PackedVector2Array()
	outline.append_array(points)
	outline.append(points[0])
	hud.draw_polyline(outline, CROWN_DARK, 4.8, true)
	hud.draw_colored_polygon(points, CROWN_GOLD)
	hud.draw_polyline(outline, Color(CROWN_LIGHT, 0.92), 1.0, true)
	hud.draw_rect(Rect2(base.x - 9.5, base.y - 1.0, 19.0, 4.2), CROWN_DARK)
	hud.draw_rect(Rect2(base.x - 8.5, base.y - 0.2, 17.0, 2.6), CROWN_GOLD)
	hud.draw_rect(Rect2(base.x - 8.5, base.y - 0.2, 17.0, 1.0), CROWN_LIGHT)
	hud.draw_circle(base + Vector2(0.0, -5.4), 1.9, CROWN_DARK)
	hud.draw_circle(base + Vector2(0.0, -5.7), 1.15, CROWN_LIGHT)
	for gx in [-7.5, 7.5]:
		hud.draw_circle(base + Vector2(gx, -2.1), 1.1, Color("ff9a4d"))


func _draw_focus_badge(hud, item: Dictionary, x: float, y: float, w: float, h: float) -> void:
	var multiplier: float = clampf(float(item.get("multiplier", 1.0)), 1.0, 2.0)
	var text: String = "×%.1f" % multiplier
	var badge_left: bool = bool(item.get("badge_left", false))
	var bx: float = (x - 6.0 - BADGE_WIDTH) if badge_left else (x + w + 6.0)
	var bh: float = 19.0
	var by: float = y + h * 0.5 - bh * 0.5
	var cut: float = 4.0
	var points := PackedVector2Array([
		Vector2(bx + cut, by), Vector2(bx + BADGE_WIDTH - cut, by),
		Vector2(bx + BADGE_WIDTH, by + cut), Vector2(bx + BADGE_WIDTH, by + bh - cut),
		Vector2(bx + BADGE_WIDTH - cut, by + bh), Vector2(bx + cut, by + bh),
		Vector2(bx, by + bh - cut), Vector2(bx, by + cut)])
	hud.draw_colored_polygon(points, BADGE_INK)
	var outline := PackedVector2Array()
	outline.append_array(points)
	outline.append(points[0])
	hud.draw_polyline(outline, CROWN_GOLD, 1.5, true)
	hud.draw_line(Vector2(bx + cut + 2.0, by + 1.6), Vector2(bx + BADGE_WIDTH - cut - 2.0, by + 1.6),
		Color(CROWN_LIGHT, 0.55), 1.0)
	var face: Font = hud.heavy
	var tx: float = bx + BADGE_WIDTH * 0.5 - face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x * 0.5
	var baseline := Vector2(tx, by + 13.7)
	hud.draw_string_outline(face, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color("2a1604cc"))
	hud.draw_string(face, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, CROWN_GOLD)


func ratio_for(index: int) -> float:
	return float(_entries[index].ratio) if _entries.has(index) else 0.0


func chip_for(index: int) -> float:
	return float(_entries[index].chip) if _entries.has(index) else 0.0


func has_entry(index: int) -> bool:
	return _entries.has(index)


func entry_count() -> int:
	return _entries.size()
