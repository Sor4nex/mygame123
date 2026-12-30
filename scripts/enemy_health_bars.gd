extends RefCounted

# Enemy health bars for campaign runs. All state lives in flat dictionaries
# keyed by crowd index and every bar is drawn through the HUD canvas commands.
const Land := preload("res://scripts/terrain.gd")
const T := preload("res://scripts/tuning.gd")
const WaveRun := preload("res://scripts/wave_run.gd")

const MAX_BARS := 12
const CHIP_HOLD := 0.14
const CHIP_DRAIN := 0.38
const RECENT_TIME := 4.0
const RECENT_BONUS := 6.0
const HEAVY_BONUS := 2.5
const GRUNT_WIDTH := 46.0
const HEAVY_WIDTH := 58.0
const GRUNT_HEIGHT := 5.0
const HEAVY_HEIGHT := 6.0
const GRUNT_ANCHOR := 2.05
const HEAVY_ANCHOR := 2.24
const PAD := 4.0

const BORDER := Color("070d16f2")
const TRACK := Color("21151ce6")
const FILL := Color("e24d54")
const FILL_TOP := Color("ff8a78")
const FILL_SHADE := Color("8f2630cc")
const CHIP := Color("ffe2bd")
const ARMOR := Color("f2bd76")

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


func _showcase(game):
	if game != null and "showcase" in game:
		return game.showcase
	return null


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
	var mode := 2 if game.run_enabled else (1 if game.endless else 0)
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
	var changed := _initialized and (
		mode != _mode or phase != _phase or wave != _wave
		or run_id != _run_id or combat_id != _combat_id or progress_id != _progress_id
		or horde_id != _horde_id or crowd_size != _crowd_size
		or showcase_id != _showcase_id or showcase_stage != _showcase_stage)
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
	_initialized = true
	return changed


func step(delta: float, game) -> void:
	if game == null or game.combat == null or game.horde == null or game.run == null or game.progress == null:
		reset()
		return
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
	if not game.run_enabled:
		selected.clear()
		return
	if _showcase(game) == null and game.run.phase != WaveRun.FIGHT:
		selected.clear()
		return
	if game.suspended:
		selected.clear()
		return
	_update(delta, game)
	_select(game)


func _update(delta: float, game) -> void:
	var horde = game.horde
	var count: int = horde.positions.size()
	for key in _recent.keys():
		var age: float = float(_recent[key]) + delta
		if age > RECENT_TIME:
			_recent.erase(key)
		else:
			_recent[key] = age
	for i in count:
		var alive: bool = horde.alive[i] != 0
		var hp: int = int(horde.health[i])
		if not alive or hp <= 0:
			_known.erase(i)
			_entries.erase(i)
			_recent.erase(i)
			continue
		var heavy: bool = horde.heavy[i] != 0
		var max_hp: int = _max_health(horde, i, heavy)
		hp = clampi(hp, 0, max_hp)
		var ratio: float = clampf(float(hp) / float(max_hp), 0.0, 1.0)
		var prev_hp: int = int(_known.get(i, -1))
		_known[i] = hp
		if hp >= max_hp:
			_entries.erase(i)
			_recent.erase(i)
			continue
		var entry: Dictionary = _entries.get(i, {})
		if entry.is_empty() or int(entry.max_hp) != max_hp or bool(entry.heavy) != heavy:
			entry = {"ratio": ratio, "chip": ratio, "hold": 0.0, "gap": 0.0001,
				"fade": 0.0, "heavy": heavy, "max_hp": max_hp}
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


func _select(game) -> void:
	selected.clear()
	if _entries.is_empty():
		return
	var camera: Camera3D = game.rig
	if camera == null or not camera.is_inside_tree():
		return
	var view_size := _view_size(game)
	var hero: Vector3 = game.ground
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
		if bool(_entries[i].heavy):
			priority -= HEAVY_BONUS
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
	for candidate in candidates:
		if selected.size() >= MAX_BARS:
			break
		var index: int = int(candidate.index)
		var entry: Dictionary = _entries[index]
		var heavy: bool = bool(entry.heavy)
		var anchor: float = (HEAVY_ANCHOR if heavy else GRUNT_ANCHOR) * _visual_scale(game.horde, index)
		var world: Vector3 = Land.surface(game.horde.positions[index]) + Vector3.UP * anchor
		if camera.is_position_behind(world):
			continue
		var point: Vector2 = camera.unproject_position(world)
		if not is_finite(point.x) or not is_finite(point.y):
			continue
		var width: float = HEAVY_WIDTH if heavy else GRUNT_WIDTH
		var height: float = HEAVY_HEIGHT if heavy else GRUNT_HEIGHT
		if point.x - width * 0.5 < 0.0 or point.x + width * 0.5 > view_size.x:
			continue
		if point.y < 0.0 or point.y + height > view_size.y:
			continue
		var rect := Rect2(point.x - width * 0.5, point.y, width, height)
		var padded: Rect2 = rect.grow(PAD)
		if hero_rect.size.x > 0.0 and padded.intersects(hero_rect):
			continue
		var overlaps := false
		for other in selected:
			if padded.intersects(other.padded):
				overlaps = true
				break
		if overlaps:
			continue
		selected.append({"index": index, "point": point, "rect": rect, "padded": padded,
			"width": width, "height": height, "ratio": float(entry.ratio),
			"chip": float(entry.chip), "fade": float(entry.fade), "heavy": heavy,
			"recent": _recent.has(index)})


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
	var x: float = rect.position.x
	var y: float = rect.position.y
	var w: float = rect.size.x
	var h: float = rect.size.y
	var border_pad: float = 2.5 if heavy else 2.0
	hud.draw_rect(Rect2(x - border_pad, y - border_pad, w + border_pad * 2.0, h + border_pad * 2.0), BORDER)
	var center_x: float = x + w * 0.5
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
	if heavy:
		hud.draw_rect(Rect2(x - 2.0, y - 1.0, 2.0, h + 2.0), ARMOR)
		hud.draw_rect(Rect2(x + w, y - 1.0, 2.0, h + 2.0), ARMOR)
		var notch_y: float = y - border_pad - 2.0
		hud.draw_colored_polygon(PackedVector2Array([
			Vector2(center_x, notch_y - 3.0), Vector2(center_x + 3.0, notch_y),
			Vector2(center_x, notch_y + 3.0), Vector2(center_x - 3.0, notch_y)]), ARMOR)


func ratio_for(index: int) -> float:
	return float(_entries[index].ratio) if _entries.has(index) else 0.0


func chip_for(index: int) -> float:
	return float(_entries[index].chip) if _entries.has(index) else 0.0


func has_entry(index: int) -> bool:
	return _entries.has(index)


func entry_count() -> int:
	return _entries.size()
