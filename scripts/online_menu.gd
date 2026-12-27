extends Control

const IVORY := Color("fff3dc")
const GOLD := Color("f6c67c")
const AQUA := Color("6cf7df")
const DUST := Color("b7c8d6")

var opened := false
var _net
var _address: LineEdit
var _port: LineEdit
var _status: Label
var _create: Button
var _connect: Button
var _leave: Button


func setup(net: Node) -> void:
	_net = net
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var backdrop := ColorRect.new()
	backdrop.color = Color("070f1cbd")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 520.0
	panel.add_theme_stylebox_override("panel", _style(Color("101d2bf9"), Color("4a7277"), 4, 1, 26))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	var title := _label("Сетевая игра", 32, IVORY)
	column.add_child(title)
	var rule := HSeparator.new()
	column.add_child(rule)

	var fields := HBoxContainer.new()
	fields.add_theme_constant_override("separation", 14)
	column.add_child(fields)
	_address = _field(fields, "Адрес хоста", "192.168.1.10", "", true, 253)
	_port = _field(fields, "UDP-порт", "7777", "7777", false, 130)
	_port.max_length = 5

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	column.add_child(actions)
	_create = _button(actions, "Создать", GOLD, _host)
	_connect = _button(actions, "Подключиться", AQUA, _join)

	var hint := _label("Для игры по локальной сети создайте комнату на одном компьютере. На другом введите локальный IP хоста и тот же UDP‑порт.", 15, DUST)
	hint.custom_minimum_size.x = 468.0
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)

	_status = _label("Офлайн", 17, AQUA)
	_status.custom_minimum_size = Vector2(468, 46)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	column.add_child(_status)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	column.add_child(footer)
	_leave = _button(footer, "Отключиться", DUST, _disconnect)
	_button(footer, "Назад", IVORY, toggle)
	_address.text_submitted.connect(_join_from_field)
	_port.text_submitted.connect(_join_from_field)
	_net.status_changed.connect(_status_changed)
	_sync_controls()
	hide()


func toggle() -> void:
	opened = not opened
	visible = opened
	if opened:
		_net.game.rig.orbit(false)
		_sync_controls()
	else:
		var focus := get_viewport().gui_get_focus_owner()
		if focus and is_ancestor_of(focus):
			focus.release_focus()


func _host() -> void:
	var port := _checked_port()
	if port == 0:
		return
	var result: Error = _net.host(port)
	if result != OK:
		_status.text = "Не удалось создать комнату на порту %d (%s)." % [port, error_string(result)]
	_sync_controls()


func _join() -> void:
	var address := _address.text.strip_edges()
	if address.is_empty():
		_status.text = "Введите IP или имя компьютера, на котором создана комната."
		_address.grab_focus()
		return
	var port := _checked_port()
	if port == 0:
		return
	var result: Error = _net.join(address, port)
	if result != OK:
		_status.text = "Не удалось начать подключение (%s)." % error_string(result)
	_sync_controls()


func _join_from_field(_text: String) -> void:
	if not _connect.disabled:
		_join()


func _disconnect() -> void:
	_net.leave()
	_sync_controls()


func _checked_port() -> int:
	var value := _port.text.strip_edges()
	if value.is_valid_int() and value.to_int() >= 1 and value.to_int() <= 65535:
		return value.to_int()
	_status.text = "Введите UDP-порт от 1 до 65535."
	_port.grab_focus()
	return 0


func _status_changed(message: String) -> void:
	_status.text = message
	_sync_controls()


func _sync_controls() -> void:
	var online: bool = _net.mode != "offline"
	_create.disabled = online
	_connect.disabled = online
	_leave.disabled = not online
	_leave.text = "Отменить" if _net.mode == "connecting" else "Отключиться"
	_address.editable = not online
	_port.editable = not online


func _field(parent: HBoxContainer, caption: String, placeholder: String, value: String,
		expand: bool, width: float) -> LineEdit:
	var field := VBoxContainer.new()
	field.add_theme_constant_override("separation", 5)
	if expand:
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(field)
	field.add_child(_label(caption, 15, DUST))
	var input := LineEdit.new()
	input.custom_minimum_size = Vector2(width, 42)
	input.placeholder_text = placeholder
	input.text = value
	input.add_theme_font_size_override("font_size", 17)
	input.add_theme_color_override("font_color", IVORY)
	input.add_theme_color_override("font_placeholder_color", Color("7794a1"))
	input.add_theme_stylebox_override("normal", _style(Color("0b1621"), Color("395867"), 3, 1, 11))
	input.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, AQUA, 3, 1, 11))
	field.add_child(input)
	return input


func _label(text: String, size_px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	return label


func _button(parent: Control, text: String, tint: Color, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 42
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", tint)
	button.add_theme_color_override("font_hover_color", IVORY)
	button.add_theme_stylebox_override("normal", _style(Color("142635"), tint.darkened(0.52), 3, 1, 11))
	button.add_theme_stylebox_override("hover", _style(Color("243b46"), tint, 3, 1, 11))
	button.add_theme_stylebox_override("pressed", _style(Color("213240"), tint.darkened(0.18), 3, 1, 11))
	button.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, tint, 3, 1, 11))
	button.add_theme_stylebox_override("disabled", _style(Color("101b26"), Color("233544"), 3, 1, 11))
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _style(background: Color, border: Color, corner: int, width: int, padding: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(corner)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style
