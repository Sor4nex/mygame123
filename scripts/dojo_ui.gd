extends Control

## Standalone dojo menu. setup(game) is called once by game.gd and handle(event)
## is called from game._input before gameplay input. The menu only draws itself
## while lab.menu is one of "spec", "skills" or "all"; combat HUD is not touched.

const Cards := preload("res://scripts/dojo_cards.gd")

const INK := Color("0a1524")
const GOLD := Color("f2c477")
const GOLD_LIGHT := Color("f8d99b")
const GOLD_BRIGHT := Color("ffe4ac")
const IVORY := Color("f7eedf")
const DUST := Color("aabdd0")
const MUTED := Color("7d93a8")
const LINE := Color("2c455c")
const AQUA := Color("63eedd")
const ORANGE := Color("ff9f5f")
const VIOLET := Color("b596ff")
const REF_W: float = 1600.0
const REF_H: float = 900.0
const LEVEL_TARGETS: Array[int] = [2, 4, 7, 10]

var _g = null
var _body: SystemFont
var _bold: SystemFont
var _semi: SystemFont
var _display: SystemFont
var _view_origin: Vector2 = Vector2.ZERO
var _view_scale: float = 1.0
var _shown: bool = false
var _hover_key: String = ""
var _hover_amt: Dictionary = {}
var _focus_skill: int = -1
var _state_sig: String = ""
var _force_redraw: bool = true
var _notice_text: String = ""
var _notice_left: float = 0.0
var _offer_kind: String = ""


# ---------------------------------------------------------------------------
# Lifecycle and safe game access

func setup(game) -> void:
	_g = game
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 50
	_make_fonts()
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	set_process(true)
	_update_view()
	var lab: Variant = _lab()
	if lab != null and String(lab.menu) != "":
		_show_menu(lab)
	else:
		_hide_menu()


func _make_fonts() -> void:
	_body = SystemFont.new()
	_body.font_names = PackedStringArray(["Segoe UI", "Arial", "Noto Sans"])
	_semi = SystemFont.new()
	_semi.font_names = _body.font_names
	_semi.font_weight = 600
	_bold = SystemFont.new()
	_bold.font_names = _body.font_names
	_bold.font_weight = 700
	_display = SystemFont.new()
	_display.font_names = PackedStringArray(["Palatino Linotype", "Book Antiqua", "Georgia", "Segoe UI", "Arial"])
	_display.font_weight = 700


func _lab() -> Variant:
	if _g == null or not (_g is Object) or not is_instance_valid(_g):
		return null
	if not ("lab" in _g):
		return null
	return _g.get("lab")


func _get_showcase() -> Variant:
	if _g == null or not (_g is Object) or not ("showcase" in _g):
		return null
	return _g.get("showcase")


func _is_suspended() -> bool:
	if _g == null or not (_g is Object) or not ("suspended" in _g):
		return false
	return bool(_g.get("suspended"))


func _set_suspended(value: bool) -> void:
	if _g != null and _g is Object and ("suspended" in _g):
		_g.set("suspended", value)


func _orbit_off() -> void:
	if _g == null or not (_g is Object) or not ("rig" in _g):
		return
	var rig: Variant = _g.get("rig")
	if rig != null and rig is Object and rig.has_method("orbit"):
		rig.orbit(false)


func _online_menu_open() -> bool:
	if _g == null or not (_g is Object) or not ("online_menu" in _g):
		return false
	var menu_node: Variant = _g.get("online_menu")
	if menu_node == null or not (menu_node is Object) or not ("opened" in menu_node):
		return false
	return bool(menu_node.get("opened"))


func _get_arena(lab: Variant) -> int:
	if lab == null:
		return 0
	if "arena" in lab:
		return clampi(int(lab.get("arena")), 0, 2)
	if "arena_index" in lab:
		return clampi(int(lab.get("arena_index")), 0, 2)
	if "stage" in lab:
		return clampi(int(lab.get("stage")), 0, 2)
	var showcase: Variant = _get_showcase()
	if showcase != null and showcase is Object and ("stage" in showcase):
		return clampi(int(showcase.get("stage")), 0, 2)
	return 0


func _set_arena_fields(lab: Variant, index: int) -> void:
	var value: int = clampi(index, 0, 2)
	if "arena" in lab:
		lab.set("arena", value)
	if "arena_index" in lab:
		lab.set("arena_index", value)
	if "stage" in lab:
		lab.set("stage", value)
	var showcase: Variant = _get_showcase()
	if showcase != null and showcase is Object and ("stage" in showcase):
		showcase.set("stage", value)


func _used(lab: Variant) -> int:
	if lab == null:
		return 0
	return int(lab.used())


func _accent(school: int) -> Color:
	match clampi(school, 0, 3):
		1:
			return Color("63eedd")
		2:
			return Color("ff9f5f")
		3:
			return Color("b596ff")
	return Color("f2c477")


func _school_short_caps(school: int) -> String:
	match clampi(school, 0, 3):
		1:
			return "ДУЭЛЯНТ"
		2:
			return "НАТИСК"
		3:
			return "ТЕНЬ"
	return "КЛИНОК"


func _update_view() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 0.0 or h <= 0.0:
		if is_inside_tree():
			var vp: Vector2 = get_viewport_rect().size
			w = vp.x
			h = vp.y
		else:
			w = REF_W
			h = REF_H
	_view_scale = minf(w / REF_W, h / REF_H)
	if _view_scale <= 0.0001:
		_view_scale = 1.0
	_view_origin = Vector2((w - REF_W * _view_scale) * 0.5, (h - REF_H * _view_scale) * 0.5)


func _to_virtual(screen_pos: Vector2) -> Vector2:
	_update_view()
	return (screen_pos - _view_origin) / _view_scale


func _on_resized() -> void:
	_update_view()
	if _shown:
		_refresh_hover_from_mouse()
		queue_redraw()


func _ensure_offers(lab: Variant) -> void:
	if lab == null:
		return
	var menu: String = String(lab.menu)
	if menu == "spec":
		var spec_offers: Array = lab.offers
		var invalid_spec_offer: bool = spec_offers.size() != 3
		if not invalid_spec_offer:
			for offer in spec_offers:
				var offer_id: int = int(offer)
				if offer_id < 0 or offer_id >= Cards.SPEC_COUNT:
					invalid_spec_offer = true
					break
		if invalid_spec_offer:
			lab.roll_specs()
		_offer_kind = "spec"
	elif menu == "skills" or menu == "all":
		var skill_offers: Array = lab.offers
		var invalid_skill_offer: bool = skill_offers.size() != 3
		if not invalid_skill_offer:
			for offer in skill_offers:
				var skill_id: int = int(offer)
				if skill_id < 0 or skill_id >= Cards.SKILL_COUNT:
					invalid_skill_offer = true
					break
		if invalid_skill_offer:
			lab.roll_skills()
		_offer_kind = "skills"


func _show_menu(lab: Variant) -> void:
	_ensure_offers(lab)
	_update_view()
	_shown = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_set_suspended(true)
	_orbit_off()
	_hover_key = ""
	_hover_amt.clear()
	_focus_skill = -1
	_notice_text = ""
	_notice_left = 0.0
	_state_sig = ""
	_force_redraw = true
	_refresh_hover_from_mouse()
	queue_redraw()


func _hide_menu() -> void:
	_shown = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	_hover_key = ""
	_hover_amt.clear()
	_state_sig = ""
	_force_redraw = true


func _process(delta: float) -> void:
	if _g == null:
		return
	var lab: Variant = _lab()
	if lab == null:
		return
	var menu: String = String(lab.menu)
	if menu == "":
		if _shown:
			_hide_menu()
			if _is_suspended():
				_set_suspended(false)
		return
	if not _shown:
		_show_menu(lab)
	elif not _is_suspended():
		_set_suspended(true)
	_ensure_offers(lab)
	if _notice_left > 0.0:
		_notice_left = maxf(0.0, _notice_left - delta)
		if _notice_left <= 0.0:
			_force_redraw = true
	var moving: bool = false
	var keys: Array = _hover_amt.keys()
	for key_value in keys:
		var key: String = String(key_value)
		var current: float = float(_hover_amt[key])
		var target: float = 1.0 if key == _hover_key else 0.0
		var speed: float = 9.0 if target > current else 13.0
		var next: float = move_toward(current, target, delta * speed)
		if not is_equal_approx(current, next):
			moving = true
		if next <= 0.0001 and target <= 0.0:
			_hover_amt.erase(key)
		else:
			_hover_amt[key] = next
	var signature: String = _state_signature(lab)
	if moving or signature != _state_sig or _force_redraw:
		_state_sig = signature
		_force_redraw = false
		queue_redraw()


func _state_signature(lab: Variant) -> String:
	var parts: PackedStringArray = PackedStringArray()
	parts.append(String(lab.menu))
	parts.append(str(int(lab.spec)))
	parts.append(str(int(lab.level)))
	parts.append("1" if bool(lab.invincible) else "0")
	parts.append(str(_get_arena(lab)))
	var ranks: PackedInt32Array = lab.ranks
	for value in ranks:
		parts.append(str(int(value)))
	var offers: Array = lab.offers
	for offer in offers:
		parts.append(str(int(offer)))
	parts.append(str(_resolve_focus(lab)))
	return "|".join(parts)


func _set_notice(text: String) -> void:
	_notice_text = text
	_notice_left = 2.8
	_force_redraw = true
	queue_redraw()


func _active_notice() -> String:
	if _notice_left > 0.0:
		return _notice_text
	return ""


# ---------------------------------------------------------------------------
# Input

func handle(event: InputEvent) -> bool:
	var lab: Variant = _lab()
	if lab == null or _g == null:
		return false
	var menu: String = String(lab.menu)
	if menu == "":
		return _handle_combat(event, lab)
	if not _shown:
		_show_menu(lab)
	else:
		if not _is_suspended():
			_set_suspended(true)
		if not visible:
			visible = true
			mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_offers(lab)
	menu = String(lab.menu)
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		_refresh_hover_at(motion.position, lab)
		return true
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			_refresh_hover_at(button.position, lab)
			if not _hover_key.is_empty():
				_activate(_hover_key, lab)
			else:
				queue_redraw()
		return true
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			_handle_key(key_event, lab, menu)
		return true
	return true


func _handle_combat(event: InputEvent, lab: Variant) -> bool:
	if not (event is InputEventKey):
		return false
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return false
	var key: int = _event_key(key_event)
	if key != KEY_TAB and key != KEY_Q:
		return false
	if _online_menu_open():
		return false
	if not _can_open_combat():
		return false
	if key == KEY_TAB:
		lab.menu = "skills"
		if _offer_kind != "skills":
			lab.roll_skills()
	else:
		lab.menu = "spec"
		if _offer_kind != "spec":
			lab.roll_specs()
	_show_menu(lab)
	return true


func _can_open_combat() -> bool:
	if _g == null or not (_g is Object):
		return false
	if "hp" in _g:
		var hp_value: Variant = _g.get("hp")
		if hp_value != null and int(hp_value) <= 0:
			return false
	return true


func _event_key(event: InputEventKey) -> int:
	var key: int = int(event.physical_keycode)
	if key == 0:
		key = int(event.keycode)
	return key


func _handle_key(event: InputEventKey, lab: Variant, menu: String) -> void:
	var key: int = _event_key(event)
	var confirm: bool = key == KEY_ENTER or key == KEY_KP_ENTER
	if menu == "spec":
		if key == KEY_1 or key == KEY_2 or key == KEY_3:
			_choose_spec(key - KEY_1, lab)
		elif confirm:
			if int(lab.spec) >= 0:
				_resume(lab)
		elif key == KEY_ESCAPE:
			_escape(lab)
		return
	if menu == "skills":
		if key == KEY_1 or key == KEY_2 or key == KEY_3:
			_take_offer(key - KEY_1, lab)
		elif confirm or key == KEY_TAB:
			_request_resume(lab)
		elif key == KEY_ESCAPE:
			_escape(lab)
		return
	if menu == "all":
		var skill_index: int = _skill_key_index(key)
		if skill_index >= 0:
			_take_skill(skill_index, lab)
		elif confirm or key == KEY_TAB:
			_request_resume(lab)
		elif key == KEY_ESCAPE:
			_escape(lab)


func _skill_key_index(key: int) -> int:
	if key >= KEY_1 and key <= KEY_9:
		return key - KEY_1
	if key == KEY_0:
		return 9
	if key == KEY_MINUS:
		return 10
	if key == KEY_EQUAL:
		return 11
	return -1


func _escape(lab: Variant) -> void:
	if int(lab.spec) >= 0:
		_resume(lab)
	else:
		_force_spec_menu(lab)


func _request_resume(lab: Variant) -> void:
	if int(lab.spec) >= 0:
		_resume(lab)
	else:
		_force_spec_menu(lab)


func _force_spec_menu(lab: Variant) -> void:
	if String(lab.menu) != "spec":
		lab.menu = "spec"
		lab.roll_specs()
		_focus_skill = -1
		_after_offer_change(lab)
	_set_suspended(true)


func _resume(lab: Variant) -> void:
	if int(lab.spec) < 0:
		return
	lab.menu = ""
	_hide_menu()
	if _g != null and (_g is Object) and ("suspended" in _g):
		var was_suspended: bool = bool(_g.get("suspended"))
		if was_suspended:
			_g.set("suspended", false)
	_orbit_off()


func _activate(key: String, lab: Variant) -> void:
	if key.is_empty():
		return
	var menu: String = String(lab.menu)
	if key.begins_with("spec_card_"):
		var spec_index: int = key.trim_prefix("spec_card_").to_int()
		_choose_spec(spec_index, lab)
	elif key.begins_with("skill_card_"):
		var card_index: int = key.trim_prefix("skill_card_").to_int()
		if menu == "skills":
			_take_offer(card_index, lab)
		elif menu == "all":
			if not _is_actionable(key, lab):
				_set_notice("Все пять слотов заняты — улучшайте изученные навыки")
			else:
				_take_skill(card_index, lab)
	elif key == "reroll_specs":
		_reroll_specs(lab)
	elif key == "reroll_skills":
		_reroll_skills(lab)
	elif key == "go":
		_request_resume(lab)
	elif key == "change_spec":
		_change_spec(lab)
	elif key == "reset_skills":
		_reset_skills(lab)
	elif key == "immortal":
		_toggle_immortal(lab)
	elif key == "tab_skills":
		_switch_tab(lab, "skills")
	elif key == "tab_all":
		_switch_tab(lab, "all")
	elif key.begins_with("level_"):
		_set_level(lab, key.trim_prefix("level_").to_int())
	elif key.begins_with("arena_"):
		_set_arena(lab, key.trim_prefix("arena_").to_int())
	if _shown:
		_refresh_hover_from_mouse()


# ---------------------------------------------------------------------------
# State-changing actions

func _post_build_reset(lab: Variant) -> void:
	if _g != null and _g is Object and _g.has_method("reset"):
		_g.reset()
	if String(lab.menu) != "":
		_set_suspended(true)
		_orbit_off()
	else:
		_hide_menu()
	_ensure_offers(lab)
	_hover_key = ""
	_hover_amt.clear()
	_state_sig = ""
	_force_redraw = true
	_update_view()
	if _shown:
		_refresh_hover_from_mouse()
	queue_redraw()


func _after_offer_change(lab: Variant) -> void:
	_ensure_offers(lab)
	_hover_key = ""
	_hover_amt.clear()
	_state_sig = ""
	_force_redraw = true
	if _shown:
		_set_suspended(true)
		_refresh_hover_from_mouse()
	queue_redraw()


func _choose_spec(index: int, lab: Variant) -> void:
	var offers: Array = lab.offers
	if index < 0 or index >= offers.size():
		return
	var id: int = int(offers[index])
	lab.choose_spec(id)
	_focus_skill = -1
	_post_build_reset(lab)
	_set_notice("Специализация выбрана: %s" % Cards.spec_name(id))


func _take_offer(index: int, lab: Variant) -> void:
	var offers: Array = lab.offers
	if index < 0 or index >= offers.size():
		return
	_take_skill(int(offers[index]), lab)


func _take_skill(id: int, lab: Variant) -> void:
	if id < 0 or id >= Cards.SKILL_COUNT:
		return
	var before_ranks: PackedInt32Array = lab.ranks
	var before: int = 0
	if id < before_ranks.size():
		before = int(before_ranks[id])
	var ok: bool = bool(lab.take(id))
	if not ok:
		if before == 0:
			_set_notice("Нет свободного слота — сначала сбросьте навыки")
		else:
			_set_notice("Не удалось повысить ранг")
		return
	_focus_skill = id
	_post_build_reset(lab)
	var after_ranks: PackedInt32Array = lab.ranks
	var after: int = before + 1
	if id < after_ranks.size():
		after = int(after_ranks[id])
	if before > 0:
		_set_notice("%s — теперь ранг %d" % [Cards.skill_name(id), after])
	else:
		_set_notice("%s изучен · ранг %d · занято слотов: %d из 5" % [Cards.skill_name(id), after, _used(lab)])


func _reroll_skills(lab: Variant) -> void:
	lab.roll_skills()
	_after_offer_change(lab)
	_set_notice("Предложение обновлено")


func _reroll_specs(lab: Variant) -> void:
	lab.roll_specs()
	_after_offer_change(lab)


func _change_spec(lab: Variant) -> void:
	if String(lab.menu) == "spec":
		return
	lab.menu = "spec"
	lab.roll_specs()
	_focus_skill = -1
	_after_offer_change(lab)


func _switch_tab(lab: Variant, target: String) -> void:
	if String(lab.menu) == target:
		return
	lab.menu = target
	if target == "skills":
		var offers: Array = lab.offers
		if offers.size() != 3:
			lab.roll_skills()
	_after_offer_change(lab)


func _set_level(lab: Variant, target: int) -> void:
	if int(lab.level) == target:
		return
	lab.level = target
	_post_build_reset(lab)
	var spec: int = int(lab.spec)
	if spec == 0:
		_set_notice("Уровень героя: %d · сила волны %d%%" % [target, Cards.wave_percent(target)])
	elif spec == 2:
		_set_notice("Уровень героя: %d · урон Обвала %s" % [target, Cards.rush_slam_mult_text(target)])
	elif spec == 3:
		_set_notice("Уровень героя: %d · теней %d" % [target, Cards.shadow_cap(target)])
	else:
		_set_notice("Уровень героя: %d" % target)


func _set_arena(lab: Variant, index: int) -> void:
	var value: int = clampi(index, 0, 2)
	if _get_arena(lab) == value:
		return
	_set_arena_fields(lab, value)
	_post_build_reset(lab)
	_set_notice("Арена: %s" % Cards.arena_summary(value))


func _toggle_immortal(lab: Variant) -> void:
	lab.invincible = not bool(lab.invincible)
	if bool(lab.invincible):
		_set_notice("Бессмертие включено")
	else:
		_set_notice("Бессмертие выключено")
	_state_sig = ""
	_force_redraw = true
	queue_redraw()


func _reset_skills(lab: Variant) -> void:
	lab.clear_skills()
	lab.roll_skills()
	_focus_skill = -1
	_post_build_reset(lab)
	_set_notice("Навыки сброшены · слоты свободны")


# ---------------------------------------------------------------------------
# Layout and hover

func _build_controls_layout() -> Dictionary:
	var panel: Rect2 = Rect2(80.0, 614.0, 1440.0, 250.0)
	var y0: float = panel.position.y
	var out: Dictionary = {}
	out["panel"] = panel
	var levels: Array[Rect2] = []
	for i in 4:
		levels.append(Rect2(104.0 + float(i) * 90.0, y0 + 66.0, 82.0, 38.0))
	out["level"] = levels
	var arenas: Array[Rect2] = []
	for i in 3:
		arenas.append(Rect2(104.0 + float(i) * 122.0, y0 + 135.0, 112.0, 38.0))
	out["arena"] = arenas
	out["immortal"] = Rect2(104.0, y0 + 185.0, 450.0, 38.0)
	var slots: Array[Rect2] = []
	for i in 5:
		slots.append(Rect2(592.0, y0 + 44.0 + float(i) * 36.0, 390.0, 32.0))
	out["slots"] = slots
	out["tab_skills"] = Rect2(1020.0, y0 + 16.0, 233.0, 40.0)
	out["tab_all"] = Rect2(1263.0, y0 + 16.0, 233.0, 40.0)
	out["change_spec"] = Rect2(1020.0, y0 + 66.0, 233.0, 40.0)
	out["reset_skills"] = Rect2(1263.0, y0 + 66.0, 233.0, 40.0)
	return out


func _build_layout(lab: Variant) -> Dictionary:
	var menu: String = String(lab.menu)
	var out: Dictionary = {}
	if menu == "spec":
		var card_w: float = (1440.0 - 56.0) / 3.0
		var spec_cards: Array[Rect2] = []
		for i in 3:
			spec_cards.append(Rect2(80.0 + float(i) * (card_w + 28.0), 172.0, card_w, 510.0))
		out["cards"] = spec_cards
		out["footer"] = Rect2(80.0, 700.0, 1440.0, 154.0)
		var has_go: bool = int(lab.spec) >= 0
		out["has_go"] = has_go
		if has_go:
			out["reroll"] = Rect2(984.0, 753.0, 300.0, 48.0)
			out["go"] = Rect2(1296.0, 753.0, 200.0, 48.0)
		else:
			out["reroll"] = Rect2(1196.0, 753.0, 300.0, 48.0)
			out["go"] = Rect2()
	elif menu == "skills":
		var skill_w: float = (1440.0 - 56.0) / 3.0
		var skill_cards: Array[Rect2] = []
		for i in 3:
			skill_cards.append(Rect2(80.0 + float(i) * (skill_w + 28.0), 160.0, skill_w, 440.0))
		out["cards"] = skill_cards
		var controls: Dictionary = _build_controls_layout()
		controls["reroll_skills"] = Rect2(1020.0, 614.0 + 116.0, 233.0, 48.0)
		controls["go"] = Rect2(1263.0, 614.0 + 116.0, 233.0, 48.0)
		out["controls"] = controls
	elif menu == "all":
		var grid: Rect2 = Rect2(80.0, 160.0, 1024.0, 444.0)
		var gap: float = 14.0
		var grid_w: float = (grid.size.x - gap * 3.0) / 4.0
		var grid_h: float = (grid.size.y - gap * 2.0) / 3.0
		var grid_cards: Array[Rect2] = []
		for i in Cards.SKILL_COUNT:
			var col: int = i % 4
			var row: int = i >> 2
			grid_cards.append(Rect2(grid.position.x + float(col) * (grid_w + gap),
				grid.position.y + float(row) * (grid_h + gap), grid_w, grid_h))
		out["cards"] = grid_cards
		out["panel"] = Rect2(1120.0, 160.0, 400.0, 444.0)
		var all_controls: Dictionary = _build_controls_layout()
		all_controls["reroll_skills"] = Rect2()
		all_controls["go"] = Rect2(1020.0, 614.0 + 116.0, 476.0, 48.0)
		out["controls"] = all_controls
	return out


func _hover_at(point: Vector2, lab: Variant, layout: Dictionary) -> String:
	var menu: String = String(lab.menu)
	if menu == "spec":
		var spec_cards: Array = layout["cards"]
		for i in spec_cards.size():
			var card_rect: Rect2 = spec_cards[i]
			if card_rect.grow(6.0).has_point(point):
				return "spec_card_%d" % i
		var reroll_rect: Rect2 = layout["reroll"]
		if reroll_rect.has_point(point):
			return "reroll_specs"
		var go_rect: Rect2 = layout["go"]
		if go_rect.size.x > 0.0 and go_rect.has_point(point):
			return "go"
		return ""
	if menu != "skills" and menu != "all":
		return ""
	var controls: Dictionary = layout["controls"]
	var level_rects: Array = controls["level"]
	for i in 4:
		var lr: Rect2 = level_rects[i]
		if lr.grow(2.0).has_point(point):
			return "level_%d" % LEVEL_TARGETS[i]
	var arena_rects: Array = controls["arena"]
	for i in 3:
		var ar: Rect2 = arena_rects[i]
		if ar.grow(2.0).has_point(point):
			return "arena_%d" % i
	var immortal_rect: Rect2 = controls["immortal"]
	if immortal_rect.has_point(point):
		return "immortal"
	var tab_skills_rect: Rect2 = controls["tab_skills"]
	if tab_skills_rect.grow(2.0).has_point(point):
		return "tab_skills"
	var tab_all_rect: Rect2 = controls["tab_all"]
	if tab_all_rect.grow(2.0).has_point(point):
		return "tab_all"
	var change_rect: Rect2 = controls["change_spec"]
	if change_rect.grow(2.0).has_point(point):
		return "change_spec"
	var reset_rect: Rect2 = controls["reset_skills"]
	if reset_rect.grow(2.0).has_point(point):
		return "reset_skills"
	var reroll_skills_rect: Rect2 = controls["reroll_skills"]
	if reroll_skills_rect.size.x > 0.0 and reroll_skills_rect.grow(2.0).has_point(point):
		return "reroll_skills"
	var go_rect2: Rect2 = controls["go"]
	if go_rect2.grow(2.0).has_point(point):
		return "go"
	var cards: Array = layout["cards"]
	for i in cards.size():
		var card_rect2: Rect2 = cards[i]
		if card_rect2.grow(5.0).has_point(point):
			return "skill_card_%d" % i
	return ""


func _is_actionable(key: String, lab: Variant) -> bool:
	if key.is_empty():
		return false
	if String(lab.menu) == "all" and key.begins_with("skill_card_"):
		var id: int = key.trim_prefix("skill_card_").to_int()
		var ranks: PackedInt32Array = lab.ranks
		if id >= 0 and id < ranks.size() and int(ranks[id]) == 0 and _used(lab) >= Cards.MAX_SLOTS:
			return false
	return true


func _set_hover_key(key: String, lab: Variant) -> void:
	if key != _hover_key:
		if not key.is_empty() and not _hover_amt.has(key):
			_hover_amt[key] = 0.0
		_hover_key = key
		queue_redraw()
	if key.is_empty():
		mouse_default_cursor_shape = Control.CURSOR_ARROW
	elif _is_actionable(key, lab):
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		mouse_default_cursor_shape = Control.CURSOR_ARROW


func _refresh_hover_at(screen_pos: Vector2, lab: Variant) -> void:
	if lab == null:
		return
	if String(lab.menu) == "":
		_set_hover_key("", lab)
		return
	var layout: Dictionary = _build_layout(lab)
	var point: Vector2 = _to_virtual(screen_pos)
	var key: String = _hover_at(point, lab, layout)
	_set_hover_key(key, lab)


func _refresh_hover_from_mouse() -> void:
	if not _shown or not is_inside_tree():
		return
	var lab: Variant = _lab()
	if lab == null:
		return
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	_refresh_hover_at(mouse_pos, lab)


func _h(key: String) -> float:
	return clampf(float(_hover_amt.get(key, 0.0)), 0.0, 1.0)


func _ease(value: float) -> float:
	var v: float = clampf(value, 0.0, 1.0)
	return v * v * (3.0 - 2.0 * v)


func _resolve_focus(lab: Variant) -> int:
	if _focus_skill >= 0 and _focus_skill < Cards.SKILL_COUNT:
		return _focus_skill
	var ranks: PackedInt32Array = lab.ranks
	for i in mini(ranks.size(), Cards.SKILL_COUNT):
		if int(ranks[i]) > 0:
			return i
	var offers: Array = lab.offers
	if offers.size() > 0:
		var offered: int = int(offers[0])
		if offered >= 0 and offered < Cards.SKILL_COUNT:
			return offered
	return 0


# ---------------------------------------------------------------------------
# Drawing entry point and backdrop

func _draw() -> void:
	if _g == null:
		return
	var lab: Variant = _lab()
	if lab == null:
		return
	var menu: String = String(lab.menu)
	if menu == "":
		return
	_update_view()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.022, 0.042, 0.074, 0.88))
	draw_set_transform(_view_origin, 0.0, Vector2(_view_scale, _view_scale))
	var visible_rect: Rect2 = Rect2(-_view_origin / _view_scale, size / _view_scale)
	_draw_backdrop(visible_rect)
	var layout: Dictionary = _build_layout(lab)
	_draw_header(lab, menu)
	if menu == "spec":
		_draw_spec_menu(lab, layout)
	elif menu == "skills":
		_draw_skills_menu(lab, layout)
	elif menu == "all":
		_draw_all_menu(lab, layout)


func _draw_backdrop(visible_rect: Rect2) -> void:
	var top: Color = Color(0.050, 0.105, 0.158, 0.44)
	var mid: Color = Color(0.026, 0.060, 0.098, 0.34)
	var bottom: Color = Color(0.010, 0.022, 0.044, 0.68)
	var third: float = visible_rect.size.y / 3.0
	Cards.gradient_rect(self, Rect2(visible_rect.position.x, visible_rect.position.y, visible_rect.size.x, third), top, mid)
	Cards.gradient_rect(self, Rect2(visible_rect.position.x, visible_rect.position.y + third, visible_rect.size.x, third), mid, mid)
	Cards.gradient_rect(self, Rect2(visible_rect.position.x, visible_rect.position.y + third * 2.0, visible_rect.size.x, visible_rect.size.y - third * 2.0), mid, bottom)
	Cards.soft_glow(self, Vector2(310.0, 190.0), 470.0, Color(0.14, 0.48, 0.52, 1.0), 0.065)
	Cards.soft_glow(self, Vector2(1340.0, 700.0), 470.0, Color(0.82, 0.56, 0.25, 1.0), 0.050)
	Cards.soft_glow(self, Vector2(520.0, 760.0), 380.0, Color(0.36, 0.27, 0.74, 1.0), 0.045)
	var oc: Vector2 = Vector2(800.0, 452.0)
	draw_arc(oc, 372.0, -2.72, -0.42, 72, Color(GOLD, 0.075), 1.2, true)
	draw_arc(oc, 520.0, 0.35, 2.55, 96, Color(AQUA, 0.060), 1.2, true)
	draw_arc(oc, 700.0, -2.85, -1.15, 96, Color(GOLD, 0.050), 1.2, true)
	draw_arc(oc, 700.0, 0.25, 1.25, 64, Color(GOLD, 0.040), 1.0, true)
	draw_arc(oc, 880.0, 2.50, 4.35, 110, Color(AQUA, 0.045), 1.2, true)
	Cards.diamond(self, oc, 7.0, Color(GOLD, 0.20), false)
	for k in 12:
		var angle: float = float(k) * TAU / 12.0
		var direction: Vector2 = Vector2(cos(angle), sin(angle))
		draw_line(oc + direction * 640.0, oc + direction * 650.0, Color(GOLD, 0.10), 1.0, true)
	for i in 28:
		var fx: float = fmod(float(i * 317 + 53), 1500.0) + 50.0
		var fy: float = fmod(float(i * 173 + 91), 820.0) + 40.0
		var radius: float = 1.0 + float(i % 4) * 0.65
		var alpha: float = 0.055 + 0.035 * float((i * 7) % 5)
		draw_circle(Vector2(fx, fy), radius, Color(0.90, 0.80, 0.60, alpha))
	for i in 6:
		var bx: float = fmod(float(i * 487 + 211), 1360.0) + 120.0
		var by: float = fmod(float(i * 251 + 137), 720.0) + 90.0
		draw_arc(Vector2(bx, by), 7.0 + float(i % 3) * 3.0, 0.0, TAU, 24, Color(AQUA, 0.035), 1.0, true)
	_draw_frame_corners()
	var edge_x: float = minf(190.0, visible_rect.size.x * 0.18)
	var edge_y: float = minf(170.0, visible_rect.size.y * 0.18)
	var clear: Color = Color(0.004, 0.012, 0.028, 0.0)
	Cards.gradient_rect(self, Rect2(visible_rect.position.x, visible_rect.position.y, visible_rect.size.x, edge_y), Color(0.004, 0.012, 0.028, 0.46), clear)
	Cards.gradient_rect(self, Rect2(visible_rect.position.x, visible_rect.position.y + visible_rect.size.y - edge_y, visible_rect.size.x, edge_y), clear, Color(0.002, 0.008, 0.020, 0.56))
	Cards.gradient_rect_h(self, Rect2(visible_rect.position.x, visible_rect.position.y, edge_x, visible_rect.size.y), Color(0.004, 0.012, 0.028, 0.46), clear)
	Cards.gradient_rect_h(self, Rect2(visible_rect.position.x + visible_rect.size.x - edge_x, visible_rect.position.y, edge_x, visible_rect.size.y), clear, Color(0.004, 0.012, 0.028, 0.46))


func _draw_frame_corners() -> void:
	var strong: Color = Color(GOLD, 0.24)
	var faint: Color = Color(GOLD, 0.12)
	draw_polyline(PackedVector2Array([Vector2(36.0, 78.0), Vector2(36.0, 34.0), Vector2(80.0, 34.0)]), strong, 1.5, true)
	draw_polyline(PackedVector2Array([Vector2(1520.0, 34.0), Vector2(1564.0, 34.0), Vector2(1564.0, 78.0)]), strong, 1.5, true)
	draw_polyline(PackedVector2Array([Vector2(36.0, 822.0), Vector2(36.0, 866.0), Vector2(80.0, 866.0)]), strong, 1.5, true)
	draw_polyline(PackedVector2Array([Vector2(1520.0, 866.0), Vector2(1564.0, 866.0), Vector2(1564.0, 822.0)]), strong, 1.5, true)
	Cards.diamond(self, Vector2(47.0, 45.0), 3.0, strong, true)
	Cards.diamond(self, Vector2(1553.0, 45.0), 3.0, strong, true)
	Cards.diamond(self, Vector2(47.0, 855.0), 3.0, strong, true)
	Cards.diamond(self, Vector2(1553.0, 855.0), 3.0, strong, true)
	draw_line(Vector2(92.0, 34.0), Vector2(196.0, 34.0), faint, 1.0, true)
	draw_line(Vector2(1404.0, 34.0), Vector2(1508.0, 34.0), faint, 1.0, true)
	draw_line(Vector2(92.0, 866.0), Vector2(196.0, 866.0), faint, 1.0, true)
	draw_line(Vector2(1404.0, 866.0), Vector2(1508.0, 866.0), faint, 1.0, true)


# ---------------------------------------------------------------------------
# Shared primitives

func _box(rect: Rect2, bg: Color, border: Color = Color.TRANSPARENT, border_width: int = 0,
		radius: int = 12, shadow: Color = Color.TRANSPARENT, shadow_size: int = 0) -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.anti_aliasing = true
	if shadow_size > 0:
		style.shadow_color = shadow
		style.shadow_size = shadow_size
	draw_style_box(style, rect)


func _draw_card_surface(rect: Rect2, accent: Color, hover: float, strong: bool = true) -> Rect2:
	var e: float = _ease(clampf(hover, 0.0, 1.0))
	var lift: float = -5.0 * e if strong else -1.5 * e
	var r: Rect2 = Rect2(rect.position.x, rect.position.y + lift, rect.size.x, rect.size.y)
	var bg: Color = Color(0.042, 0.094, 0.148, 0.955)
	bg = bg.lerp(accent.darkened(0.70), 0.10 + 0.12 * e)
	var border: Color
	if strong:
		border = Color(accent.r, accent.g, accent.b, 0.24 + 0.66 * e)
	else:
		border = Color(0.36, 0.46, 0.55, 0.34 + 0.30 * e)
	var border_width: int = 2 if e > 0.35 else 1
	var shadow: Color = Color(accent.r, accent.g, accent.b, 0.10 + 0.26 * e) if strong else Color(0.0, 0.0, 0.0, 0.28)
	var shadow_size: int = 10 + int(12.0 * e)
	_box(r, bg, border, border_width, 16, shadow, shadow_size)
	if e > 0.01 and strong:
		var wash_w: float = r.size.x - 36.0
		Cards.gradient_rect(self, Rect2(r.position.x + 18.0, r.position.y + 3.0, wash_w, 70.0),
			Color(accent.r, accent.g, accent.b, 0.13 * e), Color(accent.r, accent.g, accent.b, 0.0))
	draw_line(Vector2(r.position.x + 22.0, r.position.y + 1.0), Vector2(r.position.x + 74.0 + 26.0 * e, r.position.y + 1.0),
		Color(accent.r, accent.g, accent.b, 0.75 + 0.25 * e), 2.0, true)
	var corner: Color = Color(accent.r, accent.g, accent.b, 0.22 + 0.38 * e) if strong else Color(0.55, 0.65, 0.75, 0.18 + 0.20 * e)
	var pad: float = 9.0
	var arm: float = 12.0
	draw_polyline(PackedVector2Array([
		Vector2(r.position.x + pad, r.position.y + pad + arm), Vector2(r.position.x + pad, r.position.y + pad),
		Vector2(r.position.x + pad + arm, r.position.y + pad),
	]), corner, 1.2, true)
	draw_polyline(PackedVector2Array([
		Vector2(r.position.x + r.size.x - pad - arm, r.position.y + r.size.y - pad),
		Vector2(r.position.x + r.size.x - pad, r.position.y + r.size.y - pad),
		Vector2(r.position.x + r.size.x - pad, r.position.y + r.size.y - pad - arm),
	]), corner, 1.2, true)
	return r


func _draw_chip(rect: Rect2, text: String, accent: Color, emphasized: bool) -> void:
	var bg: Color = Color(0.040, 0.085, 0.132, 0.88)
	var border: Color = Color(LINE.r, LINE.g, LINE.b, 0.65)
	if emphasized:
		bg = Color(accent.r, accent.g, accent.b, 0.10)
		border = Color(accent.r, accent.g, accent.b, 0.45)
	_box(rect, bg, border, 1, 19, Color(0.0, 0.0, 0.0, 0.18), 6)
	draw_string(_semi, Vector2(rect.position.x + 14.0, rect.position.y + 24.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, IVORY if emphasized else DUST)


func _draw_spec_chip(rect: Rect2, spec: int, text: String) -> void:
	var accent: Color = _accent(spec)
	_box(rect, Color(accent.r, accent.g, accent.b, 0.10), Color(accent.r, accent.g, accent.b, 0.48), 1, 19, Color(0.0, 0.0, 0.0, 0.18), 6)
	Cards.draw_emblem_badge(self, spec, Vector2(rect.position.x + 26.0, rect.position.y + rect.size.y * 0.5), 12.0, accent, GOLD_BRIGHT, 0.0)
	draw_string(_semi, Vector2(rect.position.x + 46.0, rect.position.y + 24.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, IVORY)


# ---------------------------------------------------------------------------
# Header

func _draw_header(lab: Variant, menu: String) -> void:
	var spec: int = int(lab.spec)
	var level: int = int(lab.level)
	var used: int = _used(lab)
	Cards.diamond(self, Vector2(85.0, 39.0), 4.0, Color(GOLD.r, GOLD.g, GOLD.b, 0.90), true)
	Cards.draw_tracked(self, _bold, Vector2(99.0, 44.0), "RIFT  ·  ПОЛИГОН", 12, Color(GOLD.r, GOLD.g, GOLD.b, 0.82), 1.9)
	draw_line(Vector2(292.0, 39.0), Vector2(560.0, 39.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.18), 1.0, true)
	Cards.diamond(self, Vector2(560.0, 39.0), 2.5, Color(GOLD.r, GOLD.g, GOLD.b, 0.35), true)
	var title: String = ""
	var subtitle: String = ""
	if menu == "spec":
		title = "ВЫБОР СПЕЦИАЛИЗАЦИИ"
		if spec < 0:
			subtitle = "Одна специализация на забег. Выберите карту или нажмите 1–3."
		else:
			subtitle = "Текущая специализация: %s. Новый выбор начнёт сборку заново." % Cards.spec_name(spec)
	elif menu == "skills":
		title = "ВЫБОР НАВЫКА"
		if used >= Cards.MAX_SLOTS:
			subtitle = "Все пять слотов заняты — доступны только повышения рангов."
		else:
			subtitle = "Каждое повышение — выбор из трёх карт. Новая карта занимает слот, повторная повышает ранг."
	else:
		title = "ВСЕ НАВЫКИ"
		subtitle = "Свободный выбор из %d навыков для проверки сборки. Пять слотов, повторы повышают ранг." % Cards.SKILL_COUNT
	draw_string_outline(_display, Vector2(80.0, 105.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 45, 6, Color(0.02, 0.04, 0.07, 0.65))
	draw_string(_display, Vector2(80.0, 105.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 45, GOLD_LIGHT)
	draw_string(_body, Vector2(82.0, 132.0), subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(DUST.r, DUST.g, DUST.b, 0.92))
	draw_line(Vector2(80.0, 145.0), Vector2(1520.0, 145.0), Color(LINE.r, LINE.g, LINE.b, 0.55), 1.0, true)
	draw_line(Vector2(80.0, 145.0), Vector2(248.0, 145.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.62), 1.6, true)
	Cards.diamond(self, Vector2(252.0, 145.0), 2.8, Color(GOLD.r, GOLD.g, GOLD.b, 0.75), true)

	var cx: float = 1520.0
	var chip_y: float = 70.0
	var chip_h: float = 38.0
	var slots_text: String = "Слоты %d / 5" % used
	var slots_w: float = 28.0 + _semi.get_string_size(slots_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var slots_rect: Rect2 = Rect2(cx - slots_w, chip_y, slots_w, chip_h)
	_draw_chip(slots_rect, slots_text, GOLD, used >= Cards.MAX_SLOTS)
	cx -= slots_w + 10.0
	var level_text: String = "Ур. %d" % level
	var level_w: float = 28.0 + _semi.get_string_size(level_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var level_rect: Rect2 = Rect2(cx - level_w, chip_y, level_w, chip_h)
	_draw_chip(level_rect, level_text, GOLD, false)
	cx -= level_w + 10.0
	if spec >= 0:
		var name_text: String = Cards.spec_name(spec)
		var name_w: float = _semi.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var spec_w: float = 62.0 + name_w
		var spec_rect: Rect2 = Rect2(cx - spec_w, chip_y, spec_w, chip_h)
		_draw_spec_chip(spec_rect, spec, name_text)
	else:
		var none_text: String = "Специализация не выбрана"
		var none_w: float = 28.0 + _semi.get_string_size(none_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var none_rect: Rect2 = Rect2(cx - none_w, chip_y, none_w, chip_h)
		_draw_chip(none_rect, none_text, DUST, false)


# ---------------------------------------------------------------------------
# Spec menu

func _draw_spec_menu(lab: Variant, layout: Dictionary) -> void:
	var offers: Array = lab.offers
	var cards: Array = layout["cards"]
	var current_spec: int = int(lab.spec)
	var level: int = int(lab.level)
	for i in cards.size():
		var id: int = 0
		if i < offers.size():
			id = int(offers[i])
		var card_rect: Rect2 = cards[i]
		_draw_spec_card(card_rect, id, current_spec, level, _h("spec_card_%d" % i), i)
	_draw_spec_footer(lab, layout)


func _draw_spec_card(rect: Rect2, id: int, current_spec: int, level: int, hover: float, offer_index: int) -> void:
	var accent: Color = _accent(id)
	var e: float = _ease(hover)
	var r: Rect2 = _draw_card_surface(rect, accent, hover, true)
	var x: float = r.position.x
	var y: float = r.position.y
	var w: float = r.size.x
	var cx: float = x + w * 0.5
	Cards.draw_tracked(self, _bold, Vector2(x + 26.0, y + 30.0), "СПЕЦИАЛИЗАЦИЯ · %02d" % (offer_index + 1), 10, Color(accent.r, accent.g, accent.b, 0.82), 1.5)
	if current_spec == id:
		var badge_text: String = "ТЕКУЩАЯ"
		var badge_w: float = Cards.tracked_width(_bold, badge_text, 10, 1.4) + 20.0
		var badge_rect: Rect2 = Rect2(x + w - 26.0 - badge_w, y + 16.0, badge_w, 24.0)
		_box(badge_rect, Color(accent.r, accent.g, accent.b, 0.16), Color(accent.r, accent.g, accent.b, 0.62), 1, 12)
		Cards.draw_tracked(self, _bold, Vector2(badge_rect.position.x, badge_rect.position.y + 16.0), badge_text, 10, accent.lerp(IVORY, 0.15), 1.4, HORIZONTAL_ALIGNMENT_CENTER, badge_w)
	var badge_radius: float = 45.0 * (1.0 + 0.045 * e)
	if e > 0.01:
		Cards.soft_glow(self, Vector2(cx, y + 88.0), 82.0, Color(accent.r, accent.g, accent.b, 1.0), 0.11 * e)
	Cards.draw_emblem_badge(self, id, Vector2(cx, y + 88.0), badge_radius, accent, GOLD_BRIGHT, e)
	var title_px: int = Cards.fit_size(_display, Cards.spec_name(id), w - 48.0, 33, 25)
	draw_string(_display, Vector2(x + 24.0, y + 171.0), Cards.spec_name(id), HORIZONTAL_ALIGNMENT_CENTER, w - 48.0, title_px, IVORY)
	var tag_color: Color = accent.lerp(IVORY, 0.35)
	var tag_px: int = Cards.fit_size(_body, Cards.spec_tagline(id), w - 52.0, 15, 12)
	draw_string(_body, Vector2(x + 26.0, y + 196.0), Cards.spec_tagline(id), HORIZONTAL_ALIGNMENT_CENTER, w - 52.0, tag_px, Color(tag_color.r, tag_color.g, tag_color.b, 0.94))
	draw_line(Vector2(cx - 138.0, y + 212.0), Vector2(cx - 12.0, y + 212.0), Color(accent.r, accent.g, accent.b, 0.28), 1.0, true)
	draw_line(Vector2(cx + 12.0, y + 212.0), Vector2(cx + 138.0, y + 212.0), Color(accent.r, accent.g, accent.b, 0.28), 1.0, true)
	Cards.diamond(self, Vector2(cx, y + 212.0), 3.6, accent, true)
	Cards.draw_tracked(self, _bold, Vector2(x + 26.0, y + 238.0), "ИСКЛЮЧИТЕЛЬНАЯ МЕХАНИКА", 10, Color(accent.r, accent.g, accent.b, 0.85), 1.35)
	var body_px: int = 16
	var body_lines: PackedStringArray = Cards.wrap_lines(_body, Cards.spec_mechanic(id), w - 52.0, body_px)
	while body_lines.size() > 5 and body_px > 13:
		body_px -= 1
		body_lines = Cards.wrap_lines(_body, Cards.spec_mechanic(id), w - 52.0, body_px)
	var line_height: float = float(body_px) * 1.38
	Cards.draw_lines(self, _body, body_lines, Vector2(x + 26.0, y + 262.0), body_px, line_height, Color(0.87, 0.90, 0.93, 0.95))
	_draw_spec_feature_panel(Rect2(x + 24.0, y + 362.0, w - 48.0, 88.0), id, accent, level, e)
	var cta_rect: Rect2 = Rect2(x + w - 26.0 - 172.0, y + 458.0, 172.0, 38.0)
	var hint: String = "Нажмите, чтобы начать заново" if current_spec == id else "Одна школа на забег"
	var hint_room: float = cta_rect.position.x - (x + 26.0) - 10.0
	var hint_px: int = Cards.fit_size(_body, hint, hint_room, 13, 11)
	draw_string(_body, Vector2(x + 26.0, y + 482.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_px, Color(MUTED.r, MUTED.g, MUTED.b, 0.98))
	_draw_spec_cta(cta_rect, accent, e, offer_index + 1, current_spec == id)


func _draw_spec_feature_panel(rect: Rect2, id: int, accent: Color, level: int, hover_ease: float) -> void:
	_box(rect, Color(accent.r, accent.g, accent.b, 0.055 + 0.025 * hover_ease), Color(accent.r, accent.g, accent.b, 0.18 + 0.10 * hover_ease), 1, 10)
	var inner_w: float = rect.size.x - 28.0
	if id == 0:
		Cards.draw_tracked(self, _bold, Vector2(rect.position.x + 14.0, rect.position.y + 18.0), "СИЛА ВОЛНЫ ОТ УРОВНЯ ГЕРОЯ", 10, Color(accent.r, accent.g, accent.b, 0.78), 1.25)
		var gap: float = 8.0
		var cell_w: float = (inner_w - gap * 3.0) / 4.0
		var active_index: int = Cards.wave_index(level)
		for i in 4:
			var cell: Rect2 = Rect2(rect.position.x + 14.0 + float(i) * (cell_w + gap), rect.position.y + 27.0, cell_w, 50.0)
			var active: bool = i == active_index
			if active:
				_box(cell, Color(accent.r, accent.g, accent.b, 0.20), Color(accent.r, accent.g, accent.b, 0.72), 1, 8, Color(accent.r, accent.g, accent.b, 0.16), 6)
			else:
				_box(cell, Color(accent.r, accent.g, accent.b, 0.045), Color(accent.r, accent.g, accent.b, 0.16), 1, 8)
			var level_color: Color = accent.lerp(IVORY, 0.25) if active else Color(MUTED.r, MUTED.g, MUTED.b, 0.95)
			var value_color: Color = accent.lerp(IVORY, 0.20 + 0.50 * hover_ease) if active else Color(IVORY.r, IVORY.g, IVORY.b, 0.70)
			draw_string(_semi, Vector2(cell.position.x, cell.position.y + 17.0), "Ур. %d" % Cards.wave_level(i), HORIZONTAL_ALIGNMENT_CENTER, cell_w, 11, level_color)
			draw_string(_bold, Vector2(cell.position.x, cell.position.y + 41.0), "%d%%" % Cards.wave_percent_at(i), HORIZONTAL_ALIGNMENT_CENTER, cell_w, 19 if active else 18, value_color)
	else:
		var titles: PackedStringArray = Cards.spec_tile_titles(id)
		var values: PackedStringArray = Cards.spec_tile_values(id, level)
		var gap2: float = 8.0
		var tile_w: float = (inner_w - gap2 * 2.0) / 3.0
		for i in 3:
			var tile: Rect2 = Rect2(rect.position.x + 14.0 + float(i) * (tile_w + gap2), rect.position.y + 9.0, tile_w, 43.0)
			_box(tile, Color(0.025, 0.055, 0.090, 0.55), Color(accent.r, accent.g, accent.b, 0.14), 1, 8)
			Cards.draw_tracked(self, _bold, Vector2(tile.position.x, tile.position.y + 15.0), titles[i], 9, Color(MUTED.r, MUTED.g, MUTED.b, 0.95), 1.1, HORIZONTAL_ALIGNMENT_CENTER, tile_w)
			draw_string(_bold, Vector2(tile.position.x, tile.position.y + 36.0), values[i], HORIZONTAL_ALIGNMENT_CENTER, tile_w, 17, accent.lerp(IVORY, 0.20 + 0.20 * hover_ease))
		var caption: String = Cards.spec_caption(id)
		var cap_px: int = Cards.fit_size(_semi, caption, inner_w, 12, 10)
		draw_string(_semi, Vector2(rect.position.x + 14.0, rect.position.y + 75.0), caption, HORIZONTAL_ALIGNMENT_CENTER, inner_w, cap_px, Color(DUST.r, DUST.g, DUST.b, 0.90))


func _draw_spec_cta(rect: Rect2, accent: Color, hover_ease: float, key_number: int, reconstruct: bool) -> void:
	var bg: Color = Color(accent.r, accent.g, accent.b, 0.10 + 0.20 * hover_ease)
	var border: Color = Color(accent.r, accent.g, accent.b, 0.32 + 0.52 * hover_ease)
	var shadow: Color = Color(accent.r, accent.g, accent.b, 0.08 + 0.20 * hover_ease)
	_box(rect, bg, border, 2 if hover_ease > 0.35 else 1, 12, shadow, 8 + int(8.0 * hover_ease))
	var label: String = "Заново" if reconstruct else "Выбрать"
	var text_color: Color = accent.lerp(IVORY, 0.25 + 0.50 * hover_ease)
	draw_string(_bold, Vector2(rect.position.x + 16.0, rect.position.y + 25.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, text_color)
	var key_w: float = 26.0
	var key_rect: Rect2 = Rect2(rect.position.x + rect.size.x - 14.0 - key_w, rect.position.y + 7.0, key_w, 24.0)
	_box(key_rect, Color(0.035, 0.065, 0.100, 0.82), Color(accent.r, accent.g, accent.b, 0.55 + 0.30 * hover_ease), 1, 7)
	draw_string(_bold, Vector2(key_rect.position.x, key_rect.position.y + 17.0), str(key_number), HORIZONTAL_ALIGNMENT_CENTER, key_w, 13, accent.lerp(IVORY, 0.45))


func _draw_spec_footer(lab: Variant, layout: Dictionary) -> void:
	var panel: Rect2 = layout["footer"]
	_box(panel, Color(0.032, 0.070, 0.110, 0.86), Color(LINE.r, LINE.g, LINE.b, 0.55), 1, 16, Color(0.0, 0.0, 0.0, 0.22), 10)
	draw_line(Vector2(panel.position.x + 22.0, panel.position.y + 1.0), Vector2(panel.position.x + 96.0, panel.position.y + 1.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.85), 2.0, true)
	var x: float = panel.position.x + 32.0
	var y: float = panel.position.y
	Cards.draw_tracked(self, _bold, Vector2(x, y + 30.0), "ПУТЬ ЗАБЕГА", 10, Color(GOLD.r, GOLD.g, GOLD.b, 0.82), 1.6)
	var cy: float = y + 62.0
	var step_labels: PackedStringArray = PackedStringArray(["Специализация", "Навыки", "Бой"])
	var cursor: float = x
	for i in 3:
		var active: bool = i == 0
		var col: Color = GOLD if active else Color(MUTED.r, MUTED.g, MUTED.b, 0.85)
		var step_center: Vector2 = Vector2(cursor + 11.0, cy)
		if active:
			draw_circle(step_center, 11.0, Color(GOLD.r, GOLD.g, GOLD.b, 0.16))
		draw_arc(step_center, 11.0, 0.0, TAU, 24, Color(col.r, col.g, col.b, 0.85 if active else 0.55), 1.4 if active else 1.1, true)
		draw_string(_bold, Vector2(cursor, cy + 4.5), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 22.0, 12, col)
		var label_font: Font = _semi if active else _body
		var label_px: int = 15 if active else 14
		var label_color: Color = IVORY if active else DUST
		draw_string(label_font, Vector2(cursor + 30.0, cy + 5.0), step_labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, label_px, label_color)
		var label_w: float = label_font.get_string_size(step_labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, label_px).x
		cursor += 30.0 + label_w
		if i < 2:
			draw_line(Vector2(cursor + 16.0, cy), Vector2(cursor + 54.0, cy), Color(LINE.r, LINE.g, LINE.b, 0.75), 1.2, true)
			Cards.diamond(self, Vector2(cursor + 60.0, cy), 2.4, Color(GOLD.r if i == 0 else MUTED.r, GOLD.g if i == 0 else MUTED.g, GOLD.b if i == 0 else MUTED.b, 0.62), true)
			cursor += 80.0
	var tip: String = ""
	if int(lab.spec) < 0:
		tip = "После выбора откроются навыки. Их можно не брать и сразу начать бой."
	else:
		tip = "Текущая школа: %s. Новый выбор сбросит уровень до 2 и очистит слоты." % Cards.spec_name(int(lab.spec))
	var tip_px: int = Cards.fit_size(_body, tip, 840.0, 14, 12)
	draw_string(_body, Vector2(x, y + 113.0), tip, HORIZONTAL_ALIGNMENT_LEFT, -1, tip_px, Color(DUST.r, DUST.g, DUST.b, 0.88))
	var reroll_rect: Rect2 = layout["reroll"]
	_btn_secondary(reroll_rect, "Другие специализации", GOLD, _h("reroll_specs"), 1, 14)
	if bool(layout["has_go"]):
		var go_rect: Rect2 = layout["go"]
		_btn_primary(go_rect, "В бой", _h("go"), true)


# ---------------------------------------------------------------------------
# Skill offer cards

func _draw_skills_menu(lab: Variant, layout: Dictionary) -> void:
	var offers: Array = lab.offers
	var ranks: PackedInt32Array = lab.ranks
	var spec: int = int(lab.spec)
	var used: int = _used(lab)
	var cards: Array = layout["cards"]
	for i in cards.size():
		var id: int = 0
		if i < offers.size():
			id = int(offers[i])
		var rank: int = 0
		if id >= 0 and id < ranks.size():
			rank = int(ranks[id])
		var card_rect: Rect2 = cards[i]
		_draw_offer_card(card_rect, id, rank, spec, used, i, _h("skill_card_%d" % i))
	_draw_controls(lab, layout, "skills", ranks, used)


func _draw_offer_card(rect: Rect2, id: int, rank: int, spec: int, used: int, offer_index: int, hover: float) -> void:
	var school: int = Cards.skill_school(id)
	var accent: Color = _accent(school)
	var e: float = _ease(hover)
	var r: Rect2 = _draw_card_surface(rect, accent, hover, true)
	var x: float = r.position.x
	var y: float = r.position.y
	var w: float = r.size.x
	var inner_x: float = x + 24.0
	var inner_w: float = w - 48.0
	Cards.draw_emblem_badge(self, school, Vector2(x + 43.0, y + 38.0), 14.0, accent, GOLD_BRIGHT, e)
	var school_label: String = Cards.spec_name(school).to_upper()
	var school_px: int = 11
	var school_tracking: float = 1.5
	while school_px > 9 and Cards.tracked_width(_bold, school_label, school_px, school_tracking) > w - 24.0 - 64.0 - 132.0:
		school_px -= 1
	if Cards.tracked_width(_bold, school_label, school_px, school_tracking) > w - 24.0 - 64.0 - 132.0:
		school_tracking = 0.8
	Cards.draw_tracked(self, _bold, Vector2(inner_x + 40.0, y + 42.5), school_label, school_px, Color(accent.r, accent.g, accent.b, 0.92), school_tracking)
	var badge_text: String = "НОВЫЙ НАВЫК" if rank <= 0 else "РАНГ %d → %d" % [rank, rank + 1]
	var badge_w: float = Cards.tracked_width(_bold, badge_text, 10, 1.2) + 22.0
	var badge_rect: Rect2 = Rect2(x + w - 24.0 - badge_w, y + 23.0, badge_w, 27.0)
	if rank > 0:
		_box(badge_rect, Color(accent.r, accent.g, accent.b, 0.12), Color(accent.r, accent.g, accent.b, 0.52), 1, 13)
		Cards.draw_tracked(self, _bold, Vector2(badge_rect.position.x, badge_rect.position.y + 17.5), badge_text, 10, accent.lerp(IVORY, 0.25), 1.2, HORIZONTAL_ALIGNMENT_CENTER, badge_w)
	else:
		_box(badge_rect, Color(accent.r, accent.g, accent.b, 0.07), Color(accent.r, accent.g, accent.b, 0.24), 1, 13)
		Cards.draw_tracked(self, _bold, Vector2(badge_rect.position.x, badge_rect.position.y + 17.5), badge_text, 10, Color(accent.r, accent.g, accent.b, 0.88), 1.2, HORIZONTAL_ALIGNMENT_CENTER, badge_w)
	var title_px: int = Cards.fit_size(_display, Cards.skill_name(id), inner_w, 28, 22)
	draw_string(_display, Vector2(inner_x, y + 88.0), Cards.skill_name(id), HORIZONTAL_ALIGNMENT_LEFT, inner_w, title_px, IVORY)
	draw_line(Vector2(inner_x, y + 102.0), Vector2(inner_x + inner_w, y + 102.0), Color(LINE.r, LINE.g, LINE.b, 0.55), 1.0, true)
	draw_line(Vector2(inner_x, y + 102.0), Vector2(inner_x + 46.0 + 24.0 * e, y + 102.0), Color(accent.r, accent.g, accent.b, 0.78), 1.6, true)
	Cards.draw_tracked(self, _bold, Vector2(inner_x, y + 124.0), "ОБЩИЙ ЭФФЕКТ", 10, Color(accent.r, accent.g, accent.b, 0.84), 1.35)
	var general_px: int = 15
	var general_lines: PackedStringArray = Cards.wrap_lines(_body, Cards.skill_general(id), inner_w, general_px)
	while general_lines.size() > 2 and general_px > 11:
		general_px -= 1
		general_lines = Cards.wrap_lines(_body, Cards.skill_general(id), inner_w, general_px)
	var general_lh: float = maxf(16.0, float(general_px) * 1.30)
	Cards.draw_lines(self, _body, general_lines, Vector2(inner_x, y + 145.0), general_px, general_lh, Color(0.88, 0.91, 0.94, 0.93))

	# Growth panel.
	var grow_rect: Rect2 = Rect2(inner_x, y + 177.0, inner_w, 85.0)
	_box(grow_rect, Color(accent.r, accent.g, accent.b, 0.075), Color(accent.r, accent.g, accent.b, 0.24), 1, 10)
	var gx: float = grow_rect.position.x + 16.0
	var gy: float = grow_rect.position.y
	var label_text: String = "РОСТ ЗА РАНГ" if rank > 0 else "ПЕРВЫЙ РАНГ"
	Cards.draw_tracked(self, _bold, Vector2(gx, gy + 20.0), label_text, 10, Color(accent.r, accent.g, accent.b, 0.86), 1.35)
	if rank <= 0:
		var next_value: String = Cards.skill_value_text(id, 1)
		draw_string(_bold, Vector2(gx, gy + 53.0), next_value, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, accent.lerp(IVORY, 0.18))
		var next_x: float = gx + _bold.get_string_size(next_value, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x + 12.0
		var tag: String = "новый навык · займёт слот"
		var tag_room: float = grow_rect.position.x + grow_rect.size.x - 14.0 - next_x
		var tag_px: int = Cards.fit_size(_body, tag, tag_room, 13, 10)
		draw_string(_body, Vector2(next_x, gy + 51.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tag_px, Color(DUST.r, DUST.g, DUST.b, 0.90))
	else:
		var current_text: String = Cards.skill_value_text(id, rank)
		var next_text: String = Cards.skill_value_text(id, rank + 1)
		var big_px: int = 26
		var needed: float = _bold.get_string_size(current_text, HORIZONTAL_ALIGNMENT_LEFT, -1, big_px).x + _bold.get_string_size(next_text, HORIZONTAL_ALIGNMENT_LEFT, -1, big_px).x + 46.0
		while needed > grow_rect.size.x - 32.0 and big_px > 18:
			big_px -= 1
			needed = _bold.get_string_size(current_text, HORIZONTAL_ALIGNMENT_LEFT, -1, big_px).x + _bold.get_string_size(next_text, HORIZONTAL_ALIGNMENT_LEFT, -1, big_px).x + 46.0
		var cursor: float = gx
		var baseline: float = gy + 53.0
		draw_string(_bold, Vector2(cursor, baseline), current_text, HORIZONTAL_ALIGNMENT_LEFT, -1, big_px, Color(IVORY.r, IVORY.g, IVORY.b, 0.88))
		cursor += _bold.get_string_size(current_text, HORIZONTAL_ALIGNMENT_LEFT, -1, big_px).x + 10.0
		var arrow_y: float = baseline - float(big_px) * 0.33
		draw_line(Vector2(cursor, arrow_y), Vector2(cursor + 22.0, arrow_y), Color(DUST.r, DUST.g, DUST.b, 0.75), 1.8, true)
		draw_polyline(PackedVector2Array([Vector2(cursor + 16.0, arrow_y - 5.0), Vector2(cursor + 22.0, arrow_y), Vector2(cursor + 16.0, arrow_y + 5.0)]), Color(DUST.r, DUST.g, DUST.b, 0.85), 1.8, true)
		cursor += 34.0
		draw_string(_bold, Vector2(cursor, baseline), next_text, HORIZONTAL_ALIGNMENT_LEFT, -1, big_px, accent.lerp(IVORY, 0.12 + 0.18 * e))
	var after_rank: int = rank + 1 if rank > 0 else 1
	var note_text: String = Cards.skill_note(id, after_rank, spec)
	var note_px: int = Cards.fit_size(_body, note_text, grow_rect.size.x - 32.0, 13, 11)
	draw_string(_body, Vector2(gx, gy + 73.0), note_text, HORIZONTAL_ALIGNMENT_LEFT, -1, note_px, Color(MUTED.r, MUTED.g, MUTED.b, 0.98))

	# School bonus panel.
	var bonus_rect: Rect2 = Rect2(inner_x, y + 270.0, inner_w, 118.0)
	var active: bool = spec == school
	if active:
		_box(bonus_rect, Color(accent.r, accent.g, accent.b, 0.070), Color(accent.r, accent.g, accent.b, 0.28), 1, 10)
	else:
		_box(bonus_rect, Color(0.025, 0.055, 0.088, 0.65), Color(LINE.r, LINE.g, LINE.b, 0.50), 1, 10)
	var bx: float = bonus_rect.position.x + 16.0
	var by: float = bonus_rect.position.y
	var bonus_title: String = Cards.skill_bonus_title(id).to_upper()
	var bonus_title_px: int = 10
	var max_bonus_title_w: float = bonus_rect.size.x - 32.0 - 104.0
	while bonus_title_px > 8 and Cards.tracked_width(_bold, bonus_title, bonus_title_px, 1.25) > max_bonus_title_w:
		bonus_title_px -= 1
	var title_color: Color = accent.lerp(IVORY, 0.05) if active else Color(DUST.r, DUST.g, DUST.b, 0.80)
	Cards.draw_tracked(self, _bold, Vector2(bx, by + 22.0), bonus_title, bonus_title_px, Color(title_color.r, title_color.g, title_color.b, 0.90), 1.25)
	var status_text: String = "АКТИВЕН" if active else "НЕАКТИВЕН"
	var status_w: float = Cards.tracked_width(_bold, status_text, 9, 1.1) + 20.0
	var status_rect: Rect2 = Rect2(bonus_rect.position.x + bonus_rect.size.x - 12.0 - status_w, by + 10.0, status_w, 21.0)
	if active:
		_box(status_rect, Color(accent.r, accent.g, accent.b, 0.20), Color(accent.r, accent.g, accent.b, 0.72), 1, 10, Color(accent.r, accent.g, accent.b, 0.12), 5)
		Cards.draw_tracked(self, _bold, Vector2(status_rect.position.x, status_rect.position.y + 14.0), status_text, 9, accent.lerp(IVORY, 0.25), 1.1, HORIZONTAL_ALIGNMENT_CENTER, status_w)
	else:
		_box(status_rect, Color(0.04, 0.06, 0.085, 0.60), Color(LINE.r, LINE.g, LINE.b, 0.70), 1, 10)
		Cards.draw_tracked(self, _bold, Vector2(status_rect.position.x, status_rect.position.y + 14.0), status_text, 9, Color(MUTED.r, MUTED.g, MUTED.b, 0.92), 1.1, HORIZONTAL_ALIGNMENT_CENTER, status_w)
	var bonus_text: String = Cards.skill_bonus_text(id, spec, rank)
	var bonus_px: int = 14
	var bonus_lines: PackedStringArray = Cards.wrap_lines(_body, bonus_text, bonus_rect.size.x - 32.0, bonus_px)
	while bonus_lines.size() > 4 and bonus_px > 11:
		bonus_px -= 1
		bonus_lines = Cards.wrap_lines(_body, bonus_text, bonus_rect.size.x - 32.0, bonus_px)
	var bonus_color: Color = Color(0.88, 0.91, 0.94, 0.94) if active else Color(0.62, 0.69, 0.76, 0.88)
	Cards.draw_lines(self, _body, bonus_lines, Vector2(bx, by + 46.0), bonus_px, 18.0, bonus_color)
	if not active and bonus_lines.size() <= 3:
		var school_note: String = "Только для школы «%s»" % Cards.spec_name(school)
		var school_note_y: float = by + 46.0 + 18.0 * float(bonus_lines.size()) + 3.0
		draw_string(_semi, Vector2(bx, school_note_y), school_note, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(MUTED.r, MUTED.g, MUTED.b, 0.82))

	# Footer: slot note, action label and key badge.
	var free_after: int = Cards.MAX_SLOTS - used - (1 if rank <= 0 else 0)
	var foot_left: String = ""
	if rank <= 0:
		if free_after <= 0:
			foot_left = "Займёт последний слот"
		else:
			foot_left = "Займёт слот · останется ещё %d" % free_after
	else:
		foot_left = "Слот сохранится · ранг %d" % rank
	var foot_px: int = Cards.fit_size(_body, foot_left, inner_w - 110.0, 13, 11)
	draw_string(_body, Vector2(inner_x, y + 414.0), foot_left, HORIZONTAL_ALIGNMENT_LEFT, -1, foot_px, Color(DUST.r, DUST.g, DUST.b, 0.88))
	var cta_label: String = "Взять" if rank <= 0 else "Повысить"
	var cta_px: int = 15
	var cta_w: float = _bold.get_string_size(cta_label, HORIZONTAL_ALIGNMENT_LEFT, -1, cta_px).x
	var key_w: float = 28.0
	var key_rect: Rect2 = Rect2(x + w - 26.0 - key_w, y + 398.0, key_w, 28.0)
	var cta_x: float = key_rect.position.x - 10.0 - cta_w
	var pill_rect: Rect2 = Rect2(cta_x - 12.0, y + 396.0, cta_w + 12.0 + 10.0 + key_w + 10.0, 32.0)
	if e > 0.01:
		_box(pill_rect, Color(accent.r, accent.g, accent.b, 0.14 * e), Color(accent.r, accent.g, accent.b, 0.50 * e), 1, 10, Color(accent.r, accent.g, accent.b, 0.12 * e), 6)
	draw_string(_bold, Vector2(cta_x, y + 418.0), cta_label, HORIZONTAL_ALIGNMENT_LEFT, -1, cta_px, accent.lerp(IVORY, 0.28 + 0.50 * e))
	_box(key_rect, Color(accent.r, accent.g, accent.b, 0.14 + 0.12 * e), Color(accent.r, accent.g, accent.b, 0.48 + 0.25 * e), 1, 7)
	draw_string(_bold, Vector2(key_rect.position.x, key_rect.position.y + 19.0), str(offer_index + 1), HORIZONTAL_ALIGNMENT_CENTER, key_w, 14, accent.lerp(IVORY, 0.35 + 0.30 * e))


# ---------------------------------------------------------------------------
# All-skills grid and details

func _draw_all_menu(lab: Variant, layout: Dictionary) -> void:
	var ranks: PackedInt32Array = lab.ranks
	var spec: int = int(lab.spec)
	var used: int = _used(lab)
	var cards: Array = layout["cards"]
	for id in Cards.SKILL_COUNT:
		var card_rect: Rect2 = cards[id]
		var rank: int = 0
		if id < ranks.size():
			rank = int(ranks[id])
		_draw_grid_card(id, card_rect, rank, used, _h("skill_card_%d" % id))
	var detail_id: int = _resolve_focus(lab)
	if _hover_key.begins_with("skill_card_"):
		var hovered: int = _hover_key.trim_prefix("skill_card_").to_int()
		if hovered >= 0 and hovered < Cards.SKILL_COUNT:
			detail_id = hovered
	var panel: Rect2 = layout["panel"]
	_draw_detail_panel(panel, detail_id, ranks, used, spec)
	_draw_controls(lab, layout, "all", ranks, used)


func _draw_grid_card(id: int, rect: Rect2, rank: int, used: int, hover: float) -> void:
	var school: int = Cards.skill_school(id)
	var accent: Color = _accent(school)
	var disabled: bool = rank <= 0 and used >= Cards.MAX_SLOTS
	var learned: bool = rank > 0
	var e: float = _ease(hover)
	var r: Rect2 = _draw_card_surface(rect, accent, hover, not disabled)
	var x: float = r.position.x
	var y: float = r.position.y
	var w: float = r.size.x
	var h: float = r.size.y
	var dim: float = 0.58 if disabled else 1.0
	var glyph_accent: Color = accent.lerp(Color(0.45, 0.52, 0.60), 0.55) if disabled else accent
	var glyph_radius: float = 14.5 * (1.0 + 0.05 * e) if not disabled else 14.5
	Cards.draw_glyph_badge(self, id, Vector2(x + 29.0, y + 28.0), glyph_radius, glyph_accent, e if not disabled else 0.0)
	var school_label: String = _school_short_caps(school)
	var badge_text: String = ""
	if learned:
		badge_text = "РАНГ %d" % rank
	elif disabled:
		badge_text = "НЕТ СЛОТА"
	else:
		badge_text = "НОВЫЙ"
	var badge_w: float = Cards.tracked_width(_bold, badge_text, 9, 1.1) + 16.0
	var badge_rect: Rect2 = Rect2(x + w - 10.0 - badge_w, y + 13.0, badge_w, 22.0)
	var label_left: float = x + 48.0
	var label_max: float = maxf(20.0, badge_rect.position.x - label_left - 6.0)
	var label_px: int = 9
	var label_tracking: float = 1.15
	while label_px > 7 and Cards.tracked_width(_bold, school_label, label_px, label_tracking) > label_max:
		label_px -= 1
	if Cards.tracked_width(_bold, school_label, label_px, label_tracking) > label_max:
		label_tracking = 0.4
	Cards.draw_tracked(self, _bold, Vector2(label_left, y + 32.0), school_label, label_px, Color(accent.r, accent.g, accent.b, 0.86 * dim), label_tracking)
	if learned:
		_box(badge_rect, Color(accent.r, accent.g, accent.b, 0.16), Color(accent.r, accent.g, accent.b, 0.58), 1, 11)
		Cards.draw_tracked(self, _bold, Vector2(badge_rect.position.x, badge_rect.position.y + 15.0), badge_text, 9, accent.lerp(IVORY, 0.25), 1.1, HORIZONTAL_ALIGNMENT_CENTER, badge_w)
	elif disabled:
		_box(badge_rect, Color(0.04, 0.06, 0.085, 0.60), Color(LINE.r, LINE.g, LINE.b, 0.65), 1, 11)
		Cards.draw_tracked(self, _bold, Vector2(badge_rect.position.x, badge_rect.position.y + 15.0), badge_text, 9, Color(MUTED.r, MUTED.g, MUTED.b, 0.90), 1.1, HORIZONTAL_ALIGNMENT_CENTER, badge_w)
	else:
		_box(badge_rect, Color(accent.r, accent.g, accent.b, 0.07), Color(accent.r, accent.g, accent.b, 0.26), 1, 11)
		Cards.draw_tracked(self, _bold, Vector2(badge_rect.position.x, badge_rect.position.y + 15.0), badge_text, 9, Color(accent.r, accent.g, accent.b, 0.85), 1.1, HORIZONTAL_ALIGNMENT_CENTER, badge_w)
	var title_px: int = Cards.fit_size(_display, Cards.skill_name(id), w - 20.0, 20, 15)
	draw_string(_display, Vector2(x + 10.0, y + 65.0), Cards.skill_name(id), HORIZONTAL_ALIGNMENT_CENTER, w - 20.0, title_px, Color(IVORY.r, IVORY.g, IVORY.b, dim))
	var short_text: String = Cards.skill_short(id)
	var short_px: int = Cards.fit_size(_body, short_text, w - 20.0, 12, 10)
	draw_string(_body, Vector2(x + 10.0, y + 84.0), short_text, HORIZONTAL_ALIGNMENT_CENTER, w - 20.0, short_px, Color(DUST.r, DUST.g, DUST.b, 0.84 * dim))
	var strip: Rect2 = Rect2(x + 10.0, y + h - 39.0, w - 20.0, 30.0)
	if learned:
		_box(strip, Color(accent.r, accent.g, accent.b, 0.085 + 0.04 * e), Color(accent.r, accent.g, accent.b, 0.22 + 0.18 * e), 1, 8)
	elif disabled:
		_box(strip, Color(0.025, 0.045, 0.070, 0.55), Color(LINE.r, LINE.g, LINE.b, 0.35), 1, 8)
	else:
		_box(strip, Color(accent.r, accent.g, accent.b, 0.045 + 0.03 * e), Color(accent.r, accent.g, accent.b, 0.16 + 0.15 * e), 1, 8)
	var stat_text: String = "Свободных слотов нет" if disabled else "%s  %s" % [Cards.skill_compact(id), Cards.skill_grid_pair(id, rank)]
	var stat_px: int = Cards.fit_size(_semi, stat_text, strip.size.x - 14.0, 12, 9)
	var stat_color: Color
	if disabled:
		stat_color = Color(MUTED.r, MUTED.g, MUTED.b, 0.82)
	elif learned:
		stat_color = accent.lerp(IVORY, 0.22 + 0.12 * e)
	else:
		stat_color = Color(DUST.r, DUST.g, DUST.b, 0.88)
	draw_string(_semi, Vector2(strip.position.x, strip.position.y + 20.0), stat_text, HORIZONTAL_ALIGNMENT_CENTER, strip.size.x, stat_px, stat_color)


func _draw_detail_panel(rect: Rect2, id: int, ranks: PackedInt32Array, used: int, spec: int) -> void:
	var school: int = Cards.skill_school(id)
	var accent: Color = _accent(school)
	var rank: int = 0
	if id >= 0 and id < ranks.size():
		rank = int(ranks[id])
	var learned: bool = rank > 0
	var disabled: bool = rank <= 0 and used >= Cards.MAX_SLOTS
	var r: Rect2 = rect
	_box(r, Color(0.034, 0.078, 0.122, 0.945), Color(LINE.r, LINE.g, LINE.b, 0.62), 1, 16, Color(0.0, 0.0, 0.0, 0.26), 10)
	draw_line(Vector2(r.position.x + 20.0, r.position.y + 1.0), Vector2(r.position.x + 82.0, r.position.y + 1.0), Color(accent.r, accent.g, accent.b, 0.85), 2.0, true)
	draw_polyline(PackedVector2Array([Vector2(r.position.x + 9.0, r.position.y + 21.0), Vector2(r.position.x + 9.0, r.position.y + 9.0), Vector2(r.position.x + 21.0, r.position.y + 9.0)]), Color(accent.r, accent.g, accent.b, 0.35), 1.2, true)
	draw_polyline(PackedVector2Array([Vector2(r.position.x + r.size.x - 21.0, r.position.y + r.size.y - 9.0), Vector2(r.position.x + r.size.x - 9.0, r.position.y + r.size.y - 9.0), Vector2(r.position.x + r.size.x - 9.0, r.position.y + r.size.y - 21.0)]), Color(accent.r, accent.g, accent.b, 0.35), 1.2, true)
	var glyph_accent: Color = accent.lerp(Color(0.45, 0.52, 0.60), 0.55) if disabled else accent
	Cards.draw_glyph_badge(self, id, Vector2(r.position.x + 48.0, r.position.y + 50.0), 27.0, glyph_accent, 0.0)
	var hx: float = r.position.x + 88.0
	var hw: float = r.position.x + r.size.x - 18.0 - hx
	Cards.draw_tracked(self, _bold, Vector2(hx, r.position.y + 34.0), Cards.spec_name(school).to_upper(), 10, Color(accent.r, accent.g, accent.b, 0.86), 1.3)
	var title_px: int = Cards.fit_size(_display, Cards.skill_name(id), hw, 25, 18)
	draw_string(_display, Vector2(hx, r.position.y + 63.0), Cards.skill_name(id), HORIZONTAL_ALIGNMENT_LEFT, -1, title_px, IVORY if not disabled else Color(IVORY.r, IVORY.g, IVORY.b, 0.72))
	var status_text: String = ""
	var status_color: Color
	if disabled:
		status_text = "Слоты заняты · 5 из 5"
		status_color = Color(ORANGE.r, ORANGE.g, ORANGE.b, 0.88)
	elif learned:
		status_text = "Изучен · ранг %d" % rank
		status_color = accent.lerp(IVORY, 0.20)
	else:
		status_text = "Не изучен · займёт свободный слот"
		status_color = Color(DUST.r, DUST.g, DUST.b, 0.90)
	draw_string(_semi, Vector2(hx, r.position.y + 84.0), status_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, status_color)
	draw_line(Vector2(r.position.x + 20.0, r.position.y + 101.0), Vector2(r.position.x + r.size.x - 20.0, r.position.y + 101.0), Color(LINE.r, LINE.g, LINE.b, 0.52), 1.0, true)
	var ix: float = r.position.x + 20.0
	var iw: float = r.size.x - 40.0
	var ycur: float = r.position.y + 123.0
	var bottom_limit: float = r.position.y + r.size.y - 52.0
	var general_px: int = 15
	var general_lines: PackedStringArray = Cards.wrap_lines(_body, Cards.skill_general(id), iw, general_px)
	while general_lines.size() > 3 and general_px > 12:
		general_px -= 1
		general_lines = Cards.wrap_lines(_body, Cards.skill_general(id), iw, general_px)
	var general_lh: float = float(general_px) * 1.32
	var after_rank: int = rank + 1 if rank > 0 else 1
	var note_text: String = Cards.skill_note(id, after_rank, spec)
	var note_px: int = 13
	var note_lines: PackedStringArray = Cards.wrap_lines(_body, note_text, iw, note_px)
	while note_lines.size() > 2 and note_px > 11:
		note_px -= 1
		note_lines = Cards.wrap_lines(_body, note_text, iw, note_px)
	var note_lh: float = float(note_px) * 1.30
	var bonus_text: String = Cards.skill_bonus_text(id, spec, rank)
	var bonus_px: int = 14
	var bonus_lines: PackedStringArray = Cards.wrap_lines(_body, bonus_text, iw, bonus_px)
	while bonus_lines.size() > 4 and bonus_px > 11:
		bonus_px -= 1
		bonus_lines = Cards.wrap_lines(_body, bonus_text, iw, bonus_px)
	var bonus_lh: float = float(bonus_px) * 1.32
	var general_end_est: float = ycur + 18.0 + general_lh * float(general_lines.size())
	var growth_y_est: float = general_end_est + 7.0
	var note_end_est: float = growth_y_est + 45.0 + note_lh * float(note_lines.size())
	var bonus_y_est: float = note_end_est + 8.0
	var bonus_end_est: float = bonus_y_est + 39.0 + bonus_lh * float(bonus_lines.size())
	while bonus_end_est > bottom_limit and bonus_px > 10:
		bonus_px -= 1
		bonus_lines = Cards.wrap_lines(_body, bonus_text, iw, bonus_px)
		bonus_lh = float(bonus_px) * 1.32
		bonus_end_est = bonus_y_est + 39.0 + bonus_lh * float(bonus_lines.size())
	Cards.draw_tracked(self, _bold, Vector2(ix, ycur), "ОБЩИЙ ЭФФЕКТ", 10, Color(accent.r, accent.g, accent.b, 0.84), 1.35)
	var general_end: float = Cards.draw_lines(self, _body, general_lines, Vector2(ix, ycur + 18.0), general_px, general_lh, Color(0.88, 0.91, 0.94, 0.93))
	ycur = general_end + 7.0
	Cards.draw_tracked(self, _bold, Vector2(ix, ycur), "РОСТ ЗА РАНГ" if rank > 0 else "ПЕРВЫЙ РАНГ", 10, Color(accent.r, accent.g, accent.b, 0.84), 1.35)
	var big_text: String = ""
	if rank <= 0:
		big_text = Cards.skill_value_text(id, 1)
	else:
		big_text = "%s → %s" % [Cards.skill_value_text(id, rank), Cards.skill_value_text(id, rank + 1)]
	var big_px: int = Cards.fit_size(_bold, big_text, iw, 24, 16)
	draw_string(_bold, Vector2(ix, ycur + 27.0), big_text, HORIZONTAL_ALIGNMENT_LEFT, -1, big_px, accent.lerp(IVORY, 0.16))
	var note_end: float = Cards.draw_lines(self, _body, note_lines, Vector2(ix, ycur + 45.0), note_px, note_lh, Color(DUST.r, DUST.g, DUST.b, 0.86))
	ycur = note_end + 8.0
	var active: bool = spec == school
	Cards.draw_tracked(self, _bold, Vector2(ix, ycur), "БОНУС ШКОЛЫ", 10, Color(accent.r, accent.g, accent.b, 0.84), 1.35)
	var status_bonus: String = "АКТИВЕН" if active else "НЕАКТИВЕН"
	var status_bonus_w: float = Cards.tracked_width(_bold, status_bonus, 9, 1.1) + 18.0
	var status_bonus_rect: Rect2 = Rect2(ix + iw - status_bonus_w, ycur - 12.0, status_bonus_w, 20.0)
	if active:
		_box(status_bonus_rect, Color(accent.r, accent.g, accent.b, 0.18), Color(accent.r, accent.g, accent.b, 0.68), 1, 10)
		Cards.draw_tracked(self, _bold, Vector2(status_bonus_rect.position.x, status_bonus_rect.position.y + 13.5), status_bonus, 9, accent.lerp(IVORY, 0.25), 1.1, HORIZONTAL_ALIGNMENT_CENTER, status_bonus_w)
	else:
		_box(status_bonus_rect, Color(0.04, 0.06, 0.085, 0.60), Color(LINE.r, LINE.g, LINE.b, 0.70), 1, 10)
		Cards.draw_tracked(self, _bold, Vector2(status_bonus_rect.position.x, status_bonus_rect.position.y + 13.5), status_bonus, 9, Color(MUTED.r, MUTED.g, MUTED.b, 0.92), 1.1, HORIZONTAL_ALIGNMENT_CENTER, status_bonus_w)
	var school_color: Color = accent.lerp(IVORY, 0.15) if active else Color(DUST.r, DUST.g, DUST.b, 0.85)
	draw_string(_semi, Vector2(ix, ycur + 19.0), Cards.spec_name(school), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, school_color)
	var bonus_color: Color = Color(0.88, 0.91, 0.94, 0.92) if active else Color(0.64, 0.71, 0.78, 0.86)
	Cards.draw_lines(self, _body, bonus_lines, Vector2(ix, ycur + 39.0), bonus_px, bonus_lh, bonus_color)
	draw_line(Vector2(ix, r.position.y + r.size.y - 46.0), Vector2(ix + iw, r.position.y + r.size.y - 46.0), Color(LINE.r, LINE.g, LINE.b, 0.42), 1.0, true)
	var hint_text: String = ""
	if disabled:
		hint_text = "Слоты заняты — улучшайте изученные навыки"
	elif learned:
		hint_text = "Клик — повысить ранг · слот сохранится"
	else:
		hint_text = "Клик — изучить навык · займёт слот"
	var hint_px: int = Cards.fit_size(_semi, hint_text, iw, 13, 11)
	var hint_color: Color = Color(accent.r, accent.g, accent.b, 0.86) if not disabled else Color(MUTED.r, MUTED.g, MUTED.b, 0.90)
	draw_string(_semi, Vector2(ix, r.position.y + r.size.y - 18.0), hint_text, HORIZONTAL_ALIGNMENT_CENTER, iw, hint_px, hint_color)


# ---------------------------------------------------------------------------
# Controls panel (shared by "skills" and "all")

func _draw_controls(lab: Variant, layout: Dictionary, menu: String, ranks: PackedInt32Array, used: int) -> void:
	var controls: Dictionary = layout["controls"]
	var panel: Rect2 = controls["panel"]
	var y0: float = panel.position.y
	_box(panel, Color(0.032, 0.072, 0.112, 0.90), Color(LINE.r, LINE.g, LINE.b, 0.58), 1, 16, Color(0.0, 0.0, 0.0, 0.24), 10)
	draw_line(Vector2(panel.position.x + 22.0, panel.position.y + 1.0), Vector2(panel.position.x + 96.0, panel.position.y + 1.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.85), 2.0, true)
	draw_line(Vector2(574.0, y0 + 22.0), Vector2(574.0, y0 + 228.0), Color(LINE.r, LINE.g, LINE.b, 0.45), 1.0, true)
	draw_line(Vector2(1000.0, y0 + 22.0), Vector2(1000.0, y0 + 228.0), Color(LINE.r, LINE.g, LINE.b, 0.45), 1.0, true)

	# Column A: arena parameters.
	Cards.draw_tracked(self, _bold, Vector2(104.0, y0 + 31.0), "ПОЛИГОН", 10, Color(GOLD.r, GOLD.g, GOLD.b, 0.86), 1.7)
	var level: int = int(lab.level)
	var level_spec: int = int(lab.spec)
	var level_readout: String = "Ур. %d" % level
	if level_spec == 0:
		level_readout = "Ур. %d · волна %d%%" % [level, Cards.wave_percent(level)]
	elif level_spec == 2:
		level_readout = "Ур. %d · Обвал %s" % [level, Cards.rush_slam_mult_text(level)]
	elif level_spec == 3:
		level_readout = "Ур. %d · теней %d" % [level, Cards.shadow_cap(level)]
	draw_string(_body, Vector2(104.0, y0 + 57.0), "Уровень героя", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, IVORY)
	draw_string(_semi, Vector2(104.0, y0 + 57.0), level_readout, HORIZONTAL_ALIGNMENT_RIGHT, 450.0, 13, Color(DUST.r, DUST.g, DUST.b, 0.92))
	var level_rects: Array = controls["level"]
	for i in 4:
		var lr: Rect2 = level_rects[i]
		var target: int = LEVEL_TARGETS[i]
		_btn_toggle(lr, "Ур. %d" % target, target == level, _h("level_%d" % target), 14)
	var arena: int = _get_arena(lab)
	draw_string(_body, Vector2(104.0, y0 + 126.0), "Арена", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, IVORY)
	draw_string(_semi, Vector2(104.0, y0 + 126.0), Cards.arena_summary(arena), HORIZONTAL_ALIGNMENT_RIGHT, 450.0, 13, Color(DUST.r, DUST.g, DUST.b, 0.92))
	var arena_rects: Array = controls["arena"]
	var arena_labels: Array[String] = ["7 врагов", "36 врагов", "180 врагов"]
	for i in 3:
		var ar: Rect2 = arena_rects[i]
		_btn_toggle(ar, arena_labels[i], i == arena, _h("arena_%d" % i), 14)
	var immortal_rect: Rect2 = controls["immortal"]
	_draw_immortal_row(immortal_rect, bool(lab.invincible), _h("immortal"))

	# Column B: five slots.
	Cards.draw_tracked(self, _bold, Vector2(592.0, y0 + 31.0), "ПЯТЬ СЛОТОВ", 10, Color(GOLD.r, GOLD.g, GOLD.b, 0.86), 1.7)
	draw_string(_semi, Vector2(592.0, y0 + 31.0), "занято %d / 5" % used, HORIZONTAL_ALIGNMENT_RIGHT, 390.0, 12, Color(DUST.r, DUST.g, DUST.b, 0.88))
	var slot_rects: Array = controls["slots"]
	var scan: int = 0
	for i in 5:
		var slot_rect: Rect2 = slot_rects[i]
		var skill_id: int = -1
		var skill_rank: int = 0
		while scan < ranks.size():
			var current_rank: int = int(ranks[scan])
			if current_rank > 0:
				skill_id = scan
				skill_rank = current_rank
				scan += 1
				break
			scan += 1
		_draw_slot_row(slot_rect, skill_id, skill_rank)

	# Column C: menu tabs and actions.
	var tab_skills_rect: Rect2 = controls["tab_skills"]
	_btn_segment(tab_skills_rect, "Карты навыков", menu == "skills", _h("tab_skills"), 14)
	var tab_all_rect: Rect2 = controls["tab_all"]
	_btn_segment(tab_all_rect, "Все навыки", menu == "all", _h("tab_all"), 14)
	var change_rect: Rect2 = controls["change_spec"]
	_btn_secondary(change_rect, "Сменить специализацию", GOLD, _h("change_spec"), 0, 14)
	var reset_rect: Rect2 = controls["reset_skills"]
	_btn_secondary(reset_rect, "Сбросить навыки", GOLD, _h("reset_skills"), 0, 14)
	if menu == "skills":
		var reroll_rect: Rect2 = controls["reroll_skills"]
		_btn_secondary(reroll_rect, "Другие карты", GOLD, _h("reroll_skills"), 1, 14)
	var go_rect: Rect2 = controls["go"]
	_btn_primary(go_rect, "В бой", _h("go"), true)
	var notice: String = _active_notice()
	var line1: String = "Enter / TAB — в бой  ·  Esc — вернуться в бой"
	var line2: String = ""
	if menu == "skills":
		line2 = "1–3 — выбрать карту  ·  изменения сразу применяются к бою"
	else:
		line2 = "1–9, 0, −, = — взять или улучшить  ·  клик по карте работает повторно"
	var line1_color: Color = Color(DUST.r, DUST.g, DUST.b, 0.80)
	var line2_color: Color = Color(MUTED.r, MUTED.g, MUTED.b, 0.92)
	var line2_font: Font = _body
	if not notice.is_empty():
		line2 = notice
		line2_color = Color(GOLD.lerp(IVORY, 0.25), 0.96)
		line2_font = _semi
	var line1_px: int = Cards.fit_size(_body, line1, 476.0, 13, 11)
	var line2_px: int = Cards.fit_size(line2_font, line2, 476.0, 13, 11)
	draw_string(_body, Vector2(1020.0, y0 + 196.0), line1, HORIZONTAL_ALIGNMENT_CENTER, 476.0, line1_px, line1_color)
	draw_string(line2_font, Vector2(1020.0, y0 + 220.0), line2, HORIZONTAL_ALIGNMENT_CENTER, 476.0, line2_px, line2_color)


func _draw_immortal_row(rect: Rect2, on: bool, hover: float) -> void:
	var e: float = _ease(hover)
	var border: Color = Color(LINE.r, LINE.g, LINE.b, 0.55).lerp(Color(GOLD.r, GOLD.g, GOLD.b, 0.65), e)
	var bg: Color = Color(0.030, 0.062, 0.095, 0.62).lerp(Color(0.045, 0.090, 0.130, 0.86), e)
	_box(rect, bg, border, 1, 9, Color(GOLD.r, GOLD.g, GOLD.b, 0.12 * e), 6 if e > 0.02 else 0)
	var cy: float = rect.position.y + rect.size.y * 0.5
	var track: Rect2 = Rect2(rect.position.x + 14.0, cy - 10.0, 42.0, 20.0)
	if on:
		_box(track, Color(GOLD.r, GOLD.g, GOLD.b, 0.42), Color(GOLD.r, GOLD.g, GOLD.b, 0.90), 1, 10, Color(GOLD.r, GOLD.g, GOLD.b, 0.20), 6)
	else:
		_box(track, Color(0.070, 0.110, 0.155, 0.95), Color(LINE.r, LINE.g, LINE.b, 0.85), 1, 10)
	var knob_x: float = track.position.x + (30.0 if on else 12.0)
	draw_circle(Vector2(knob_x, cy), 7.0, GOLD_BRIGHT if on else Color(0.68, 0.76, 0.84))
	draw_circle(Vector2(knob_x - 1.5, cy - 1.5), 2.2, Color(1.0, 1.0, 1.0, 0.35))
	draw_string(_semi, Vector2(rect.position.x + 70.0, cy + 5.0), "Бессмертие", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, IVORY)
	var state_text: String = "Вкл" if on else "Выкл"
	var state_color: Color = GOLD_BRIGHT if on else Color(MUTED.r, MUTED.g, MUTED.b, 0.96)
	draw_string(_bold, Vector2(rect.position.x + rect.size.x - 92.0, cy + 5.0), state_text, HORIZONTAL_ALIGNMENT_RIGHT, 78.0, 13, state_color)


func _draw_slot_row(rect: Rect2, id: int, rank: int) -> void:
	var learned: bool = id >= 0 and rank > 0
	if learned:
		var accent: Color = _accent(Cards.skill_school(id))
		_box(rect, Color(accent.r, accent.g, accent.b, 0.080), Color(accent.r, accent.g, accent.b, 0.30), 1, 8)
		_box(Rect2(rect.position.x + 2.0, rect.position.y + 6.0, 3.0, rect.size.y - 12.0), Color(accent.r, accent.g, accent.b, 0.92), Color.TRANSPARENT, 0, 2)
		Cards.diamond(self, Vector2(rect.position.x + 18.0, rect.position.y + rect.size.y * 0.5), 4.5, accent, true)
		var name_px: int = Cards.fit_size(_body, Cards.skill_name(id), rect.size.x - 32.0 - 78.0, 15, 12)
		draw_string(_body, Vector2(rect.position.x + 32.0, rect.position.y + 21.0), Cards.skill_name(id), HORIZONTAL_ALIGNMENT_LEFT, -1, name_px, IVORY)
		var pill: Rect2 = Rect2(rect.position.x + rect.size.x - 72.0, rect.position.y + 4.0, 64.0, 24.0)
		_box(pill, Color(accent.r, accent.g, accent.b, 0.15), Color(accent.r, accent.g, accent.b, 0.50), 1, 12)
		draw_string(_bold, Vector2(pill.position.x, pill.position.y + 16.5), "Ранг %d" % rank, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 12, accent.lerp(IVORY, 0.22))
	else:
		_box(rect, Color(0.024, 0.050, 0.080, 0.55), Color(LINE.r, LINE.g, LINE.b, 0.30), 1, 8)
		Cards.diamond(self, Vector2(rect.position.x + 18.0, rect.position.y + rect.size.y * 0.5), 4.0, Color(MUTED.r, MUTED.g, MUTED.b, 0.55), false)
		draw_string(_body, Vector2(rect.position.x + 32.0, rect.position.y + 21.0), "Пустой слот", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(MUTED.r, MUTED.g, MUTED.b, 0.72))


# ---------------------------------------------------------------------------
# Buttons

func _btn_toggle(rect: Rect2, label: String, active: bool, hover: float, font_px: int = 14) -> void:
	var e: float = _ease(hover)
	if active:
		_box(rect, Color(GOLD.r, GOLD.g, GOLD.b, 0.16 + 0.08 * e), Color(GOLD.r, GOLD.g, GOLD.b, 0.78), 2, 9, Color(GOLD.r, GOLD.g, GOLD.b, 0.12 + 0.10 * e), 7 + int(5.0 * e))
		draw_line(Vector2(rect.position.x + 16.0, rect.position.y + rect.size.y - 1.5), Vector2(rect.position.x + rect.size.x - 16.0, rect.position.y + rect.size.y - 1.5), Color(GOLD.r, GOLD.g, GOLD.b, 0.75), 1.6, true)
	else:
		var shadow: Color = Color(GOLD.r, GOLD.g, GOLD.b, 0.08 * e)
		_box(rect, Color(0.035, 0.072, 0.108, 0.88).lerp(Color(0.060, 0.105, 0.145, 0.94), e), Color(LINE.r, LINE.g, LINE.b, 0.62).lerp(Color(GOLD.r, GOLD.g, GOLD.b, 0.75), e), 1, 9, shadow, 6 if e > 0.02 else 0)
	var text_color: Color = GOLD_BRIGHT.lerp(IVORY, 0.25) if active else Color(DUST.r, DUST.g, DUST.b, 0.94).lerp(IVORY, e)
	var px: int = Cards.fit_size(_semi, label, rect.size.x - 12.0, font_px, 11)
	draw_string(_semi, Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + float(px) * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, px, text_color)


func _btn_segment(rect: Rect2, label: String, active: bool, hover: float, font_px: int = 14) -> void:
	var e: float = _ease(hover)
	if active:
		_box(rect, Color(GOLD.r, GOLD.g, GOLD.b, 0.17 + 0.06 * e), Color(GOLD.r, GOLD.g, GOLD.b, 0.74 + 0.16 * e), 2, 10, Color(GOLD.r, GOLD.g, GOLD.b, 0.10 + 0.08 * e), 6 + int(4.0 * e))
	else:
		var shadow: Color = Color(GOLD.r, GOLD.g, GOLD.b, 0.08 * e)
		_box(rect, Color(0.035, 0.072, 0.108, 0.88).lerp(Color(0.060, 0.105, 0.145, 0.94), e), Color(LINE.r, LINE.g, LINE.b, 0.62).lerp(Color(GOLD.r, GOLD.g, GOLD.b, 0.75), e), 1, 10, shadow, 6 if e > 0.02 else 0)
	var text_color: Color = GOLD_BRIGHT.lerp(IVORY, 0.20) if active else Color(DUST.r, DUST.g, DUST.b, 0.94).lerp(IVORY, e)
	var px: int = Cards.fit_size(_semi, label, rect.size.x - 16.0, font_px, 11)
	draw_string(_semi, Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5 + float(px) * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, px, text_color)


func _btn_secondary(rect: Rect2, label: String, accent: Color, hover: float, icon_kind: int = 0, font_px: int = 14) -> void:
	var e: float = _ease(hover)
	var bg: Color = Color(0.034, 0.070, 0.106, 0.90).lerp(Color(accent.r, accent.g, accent.b, 0.13), e * 0.75)
	var border: Color = Color(LINE.r, LINE.g, LINE.b, 0.64).lerp(Color(accent.r, accent.g, accent.b, 0.82), e)
	var shadow: Color = Color(accent.r, accent.g, accent.b, 0.14 * e)
	_box(rect, bg, border, 1, 10, shadow, 8 if e > 0.02 else 0)
	var icon_reserve: float = 22.0 if icon_kind == 1 else 0.0
	var px: int = Cards.fit_size(_semi, label, rect.size.x - 28.0 - icon_reserve, font_px, 11)
	var text_w: float = _semi.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var icon_w: float = 18.0 if icon_kind == 1 else 0.0
	var gap: float = 8.0 if icon_kind == 1 else 0.0
	var total: float = icon_w + gap + text_w
	var start_x: float = rect.position.x + (rect.size.x - total) * 0.5
	var cy: float = rect.position.y + rect.size.y * 0.5
	var text_color: Color = Color(DUST.r, DUST.g, DUST.b, 0.96).lerp(IVORY, e)
	if icon_kind == 1:
		Cards.refresh_icon(self, Vector2(start_x + 8.0, cy), 7.0, accent.lerp(IVORY, 0.15 + 0.35 * e), 1.7)
		start_x += icon_w + gap
	draw_string(_semi, Vector2(start_x, cy + float(px) * 0.37), label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, text_color)


func _btn_primary(rect: Rect2, label: String, hover: float, show_key: bool) -> void:
	var e: float = _ease(hover)
	var low: Color = Color(0.800, 0.592, 0.278)
	var high: Color = Color(0.957, 0.776, 0.455)
	var bg: Color = low.lerp(high, 0.55 + 0.35 * e)
	_box(rect, bg, Color(1.0, 0.91, 0.72, 0.65 + 0.25 * e), 1, 12, Color(GOLD.r, GOLD.g, GOLD.b, 0.20 + 0.22 * e), 12 + int(8.0 * e))
	if rect.size.y >= 44.0:
		Cards.gradient_rect(self, Rect2(rect.position.x + 10.0, rect.position.y + rect.size.y - 18.0, rect.size.x - 20.0, 15.0), Color(0.35, 0.20, 0.05, 0.0), Color(0.35, 0.20, 0.05, 0.18))
	draw_line(Vector2(rect.position.x + 16.0, rect.position.y + 2.5), Vector2(rect.position.x + rect.size.x - 16.0, rect.position.y + 2.5), Color(1.0, 0.96, 0.84, 0.54), 1.3, true)
	var label_px: int = 17
	var label_w: float = _bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_px).x
	var play_w: float = 14.0
	var gap: float = 9.0
	var key_text: String = "Enter"
	var key_w: float = 46.0 if show_key else 0.0
	var key_gap: float = 12.0 if show_key else 0.0
	var total: float = play_w + gap + label_w + key_gap + key_w
	var start_x: float = rect.position.x + (rect.size.x - total) * 0.5
	var cy: float = rect.position.y + rect.size.y * 0.5
	var ink: Color = Color("102030")
	Cards.play_icon(self, Vector2(start_x + 6.0, cy), 8.0, ink)
	draw_string(_bold, Vector2(start_x + play_w + gap, cy + float(label_px) * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_px, ink)
	if show_key:
		var chip: Rect2 = Rect2(start_x + total - key_w, cy - 12.0, key_w, 24.0)
		_box(chip, Color(0.050, 0.100, 0.150, 0.94), Color(0.050, 0.100, 0.150, 0.95), 0, 7)
		draw_string(_bold, Vector2(chip.position.x, chip.position.y + 16.0), key_text, HORIZONTAL_ALIGNMENT_CENTER, key_w, 11, Color("ffe2a8"))
