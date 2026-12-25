extends Control

signal closed

const Royal = preload("res://art/royal/royal.gd")
const INK := Royal.INK
const SURFACE := Royal.SURFACE
const RIM := Royal.EDGE
const GOLD := Royal.GOLD
const BONE := Royal.BONE
const DIM := Royal.DIM
const ALERT := Color("e3a67c")
const SETTINGS = preload("res://scripts/settings_system.gd")
const TABS := {
	"screen": ["Экран", "Display"],
	"graphics": ["Графика", "Graphics"],
	"sound": ["Звук", "Audio"],
	"controls": ["Управление", "Controls"],
	"game": ["Игра", "Game"],
}
const ACTIONS := {
	"move_up": ["Движение вверх", "Move up"],
	"move_down": ["Движение вниз", "Move down"],
	"move_left": ["Движение влево", "Move left"],
	"move_right": ["Движение вправо", "Move right"],
	"sprint": ["Бег", "Sprint"],
	"interact": ["Взаимодействие", "Interact"],
	"inventory": ["Инвентарь", "Inventory"],
	"build": ["Строительство", "Build"],
	"settlement": ["Поселение", "Settlement"],
	"map": ["Карта", "Map"],
	"mode": ["Сменить режим", "Switch mode"],
	"reset_camera": ["Сброс камеры", "Reset camera"],
	"rotate_build": ["Повернуть постройку", "Rotate building"],
	"hero": ["Умения героя", "Hero skills"],
	"skill_dash": ["Рывок", "Dash"],
	"skill_whirl": ["Вихрь", "Whirlwind"],
	"skill_rally": ["Боевой клич", "Rallying cry"],
}
const RESOLUTIONS := [
	"960x600", "1152x720", "1280x720", "1280x800", "1440x900", "1600x900",
	"1600x1000", "1920x1080", "1920x1200", "2560x1440", "3840x2160",
]

var system: Node
var draft: Dictionary = {}
var language := "ru"
var tab := "screen"
var capturing := ""
var review_seconds := 0
var confirming := false
var confirmation_keep := false
var status := ""
var status_warning := false
var display_font := Royal.FACE
var root_frame: Control
var form: VBoxContainer
var scroll: ScrollContainer
var tab_buttons: Dictionary = {}
var key_buttons: Dictionary = {}
var status_label: Label
var apply_button: Button
var timeout_layer: Control
var countdown_label: Label

func setup(settings_system: Node) -> void:
	system = settings_system
	draft = _current()
	language = str(draft.get("language", "ru"))
	theme = Royal.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	system.display_review.connect(_display_review)
	system.changed.connect(_settings_changed)
	_build()
	hide()

func open() -> void:
	if visible:
		return
	draft = _current()
	language = str(draft.get("language", language))
	capturing = ""
	status = ""
	status_warning = false
	_build()
	show()

func dismiss() -> void:
	if not visible:
		return
	if review_seconds > 0:
		_resolve_review(false)
	capturing = ""
	hide()
	get_viewport().gui_release_focus()
	closed.emit()

func set_language(next_language: String) -> void:
	if next_language == language:
		return
	language = next_language
	_build()

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	if not capturing.is_empty():
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			_capture_key(event.physical_keycode)
		return
	if event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if review_seconds > 0:
			_resolve_review(false)
		else:
			dismiss()

func _unhandled_input(_event: InputEvent) -> void:
	if visible:
		get_viewport().set_input_as_handled()

func _build() -> void:
	if is_instance_valid(root_frame):
		remove_child(root_frame)
		root_frame.queue_free()
	root_frame = Control.new()
	root_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_frame)
	root_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var shade := ColorRect.new()
	shade.color = Color(0.035, 0.035, 0.032, 0.72)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	root_frame.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shell := _plate(INK, RIM, Vector4(25, 22, 25, 18), 7)
	root_frame.add_child(shell)
	_center(shell, Vector2(1056, 662))
	var content := _column(15)
	shell.add_child(content)
	var header := _row(13)
	content.add_child(header)
	header.add_child(Royal.image("standard", Vector2(33, 43)))
	var title := _label(_t("Настройки", "Settings"), 35, BONE, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := _button("×", false)
	close.custom_minimum_size = Vector2(42, 38)
	close.tooltip_text = _t("Закрыть (Esc)", "Close (Esc)")
	close.pressed.connect(dismiss)
	header.add_child(close)
	content.add_child(_line())

	var body := _row(18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)
	var navigation := _column(7)
	navigation.custom_minimum_size.x = 195
	body.add_child(navigation)
	tab_buttons.clear()
	for id in TABS:
		var button := _button(_pair(TABS[id]), false)
		Royal.symbol(button, "sound" if id == "audio" else id)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 46
		button.pressed.connect(_switch_tab.bind(id))
		navigation.add_child(button)
		tab_buttons[id] = button
	var boundary := VSeparator.new()
	boundary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(boundary)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_theme_stylebox_override("panel", _style(Color.TRANSPARENT, Color.TRANSPARENT, 0, Vector4(0, 0, 9, 0)))
	body.add_child(scroll)
	form = _column(10)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(form)

	content.add_child(_line())
	var footer := _row(9)
	content.add_child(footer)
	var restore := _button(_t("По умолчанию", "Restore defaults"), false)
	restore.pressed.connect(_restore_defaults)
	footer.add_child(restore)
	status_label = _label("", 14, DIM)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer.add_child(status_label)
	var back := _button(_t("Назад  Esc", "Back  Esc"), false)
	back.pressed.connect(dismiss)
	footer.add_child(back)
	apply_button = _button(_t("Применить", "Apply"), true)
	apply_button.custom_minimum_size.x = 124
	apply_button.pressed.connect(_apply)
	footer.add_child(apply_button)
	_build_review()
	_fill_tab()
	_update_footer()
	_refresh_review()

func _fill_tab() -> void:
	for old in form.get_children():
		form.remove_child(old)
		old.queue_free()
	key_buttons.clear()
	for id in TABS:
		var selected: bool = id == tab
		var button: Button = tab_buttons[id]
		button.add_theme_color_override("font_color", GOLD if selected else BONE)
		button.add_theme_stylebox_override("normal", _style(Royal.ACTIVE if selected else SURFACE, GOLD if selected else RIM, 1, Vector4(13, 5, 13, 5)))
	form.add_child(_label(_pair(TABS[tab]), 27, GOLD, true))
	match tab:
		"screen": _build_display()
		"graphics": _build_graphics()
		"sound": _build_audio()
		"controls": _build_controls()
		"game": _build_game()

func _build_display() -> void:
	_select("window_mode", _t("Режим окна", "Window mode"), [
		["windowed", _t("Оконный", "Windowed")],
		["borderless", _t("Без рамки", "Borderless")],
		["fullscreen", _t("Полноэкранный", "Fullscreen")],
	])
	var modes := []
	for mode in RESOLUTIONS:
		modes.append([mode, str(mode).replace("x", " × ")])
	var chosen := str(draft.get("resolution", ""))
	if not chosen.is_empty() and chosen not in RESOLUTIONS:
		modes.append([chosen, chosen.replace("x", " × ")])
	_select("resolution", _t("Разрешение окна", "Window resolution"), modes, _t("В полноэкранных режимах используется разрешение дисплея.", "Fullscreen modes use the display's resolution."))
	_toggle("vsync", _t("Вертикальная синхронизация", "Vertical sync"), _t("Убирает разрывы изображения.", "Prevents screen tearing."))
	var limits := []
	for fps in SETTINGS.FPS_LIMITS:
		limits.append([fps, _t("Без ограничения", "Unlimited") if fps == 0 else "%d FPS" % fps])
	_select("fps_limit", _t("Ограничение частоты кадров", "Frame rate limit"), limits)
	_toggle("show_fps", _t("Показывать FPS", "Show FPS"))

func _build_graphics() -> void:
	_select("effects", _t("Визуальные эффекты", "Visual effects"), [
		["high", _t("Высокие", "High")], ["medium", _t("Средние", "Medium")], ["low", _t("Низкие", "Low")],
	], _t("Сглаживание, тени, свечение и погода. На слабом компьютере выберите «Низкие».", "Edge smoothing, shadows, glow and weather. Choose Low on a slower computer."))
	_toggle("reduce_motion", _t("Уменьшить движение", "Reduce motion"), _t("Уменьшает движение декоративных элементов.", "Reduces movement of decorative elements."))

func _build_audio() -> void:
	_slider("master", _t("Общая громкость", "Master volume"), 0, 100)
	_slider("music", _t("Музыка", "Music"), 0, 100)
	_slider("sfx", _t("Звуки игры", "Sound effects"), 0, 100)

func _build_game() -> void:
	_select("language", _t("Язык интерфейса", "Interface language"), [["ru", "Русский"], ["en", "English"]])
	_slider("camera_speed", _t("Скорость камеры", "Camera speed"), 50, 150)

func _build_controls() -> void:
	var blocks := _row(11)
	form.add_child(blocks)
	_key_group(blocks, _t("Персонаж", "Character"), ["move_up", "move_down", "move_left", "move_right", "sprint", "interact", "skill_dash", "skill_whirl", "skill_rally"])
	_key_group(blocks, _t("Интерфейс", "Interface"), ["inventory", "hero", "build", "rotate_build", "settlement", "map", "mode", "reset_camera"])
	form.add_child(_label(_t("Панель быстрого доступа", "Hotbar"), 18, BONE, true))
	var quick := GridContainer.new()
	quick.columns = 4
	quick.add_theme_constant_override("h_separation", 8)
	quick.add_theme_constant_override("v_separation", 6)
	form.add_child(quick)
	for index in range(1, 9):
		_key_row(quick, "hotbar_%d" % index, str(index))
	form.add_child(_label(_t("Мышь", "Mouse"), 18, BONE, true))
	var pointer := _label(
		_t("ЛКМ · атака, выбор, постройка\nПКМ · блок, приказ, отмена\nКолесо · масштаб",
			"Left click · attack, select, build\nRight click · block, order, cancel\nWheel · zoom"),
		14, DIM
	)
	form.add_child(pointer)

func _key_group(parent: Control, caption: String, actions: Array) -> void:
	var group := _column(4)
	group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(group)
	group.add_child(_label(caption, 18, BONE, true))
	for action in actions:
		_key_row(group, action, _action_name(action))

func _key_row(parent: Control, action: String, label: String) -> void:
	var plate := _plate(SURFACE, RIM, Vector4(9, 2, 4, 2))
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(plate)
	var row := _row(7)
	plate.add_child(row)
	var name := _label(label, 14, BONE)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name)
	var button := _button("", false)
	button.custom_minimum_size = Vector2(77, 26)
	button.pressed.connect(_start_capture.bind(action))
	row.add_child(button)
	key_buttons[action] = button
	_update_key(action)

func _start_capture(action: String) -> void:
	if not capturing.is_empty():
		var previous := capturing
		capturing = ""
		_update_key(previous)
	capturing = action
	_note(_t("Новая клавиша для «%s». Esc — отмена.", "Press a key for %s. Esc cancels.") % _action_name(action))
	_update_key(action)

func _capture_key(physical_key: Key) -> void:
	var action := capturing
	if physical_key == KEY_ESCAPE:
		_cancel_capture()
		return
	if physical_key < KEY_SPACE or physical_key >= (1 << 23) or _key_name(physical_key) == "Unknown":
		return
	var bindings: Dictionary = draft.get("keys", {})
	for other in bindings:
		if other != action and int(bindings[other]) == int(physical_key):
			_note(_t("Клавиша %s уже назначена для «%s». Выберите другую.", "%s is already assigned to %s. Choose another key.") % [_key_name(physical_key), _action_name(other)], true)
			return
	bindings[action] = int(physical_key)
	draft["keys"] = bindings
	capturing = ""
	_update_key(action)
	_update_footer()

func _cancel_capture() -> void:
	var action := capturing
	capturing = ""
	_update_key(action)
	_update_footer()

func _update_key(action: String) -> void:
	if not key_buttons.has(action):
		return
	var button: Button = key_buttons[action]
	var binding: Dictionary = draft.get("keys", {})
	var active := capturing == action
	button.text = _t("Нажмите…", "Press…") if active else _key_name(int(binding.get(action, 0)))
	button.add_theme_color_override("font_color", GOLD if active else BONE)
	button.add_theme_stylebox_override("normal", _style(Color("4a3e28") if active else INK, GOLD if active else RIM, 1, Vector4(8, 3, 8, 3)))
	button.tooltip_text = _t("Нажмите, чтобы назначить клавишу", "Click to change the binding")

func _action_name(action: String) -> String:
	if ACTIONS.has(action):
		return _pair(ACTIONS[action])
	if action.begins_with("hotbar_"):
		return _t("Ячейка %s", "Slot %s") % action.trim_prefix("hotbar_")
	return action

func _key_name(code: Key) -> String:
	if code == KEY_NONE:
		return "—"
	return OS.get_keycode_string(code)

func _select(key: String, caption: String, choices: Array, hint := "") -> void:
	var row := _field(caption, hint)
	var chooser := OptionButton.new()
	chooser.custom_minimum_size = Vector2(202, 37)
	_skin_button(chooser, false)
	for choice in choices:
		chooser.add_item(choice[1])
		chooser.set_item_metadata(chooser.item_count - 1, choice[0])
		if draft.get(key) == choice[0]:
			chooser.select(chooser.item_count - 1)
	chooser.item_selected.connect(func(index: int) -> void: _edit(key, chooser.get_item_metadata(index)))
	var popup := chooser.get_popup()
	popup.add_theme_stylebox_override("panel", _style(INK, RIM, 1, Vector4(5, 5, 5, 5)))
	popup.add_theme_stylebox_override("hover", _style(Color("4a3e28"), GOLD, 1))
	popup.add_theme_color_override("font_color", BONE)
	popup.add_theme_color_override("font_hover_color", GOLD)
	row.add_child(chooser)

func _toggle(key: String, caption: String, hint := "") -> void:
	var row := _field(caption, hint)
	var toggle := _button("", false)
	toggle.toggle_mode = true
	toggle.custom_minimum_size = Vector2(103, 35)
	toggle.button_pressed = bool(draft.get(key, false))
	_set_switch_text(toggle)
	toggle.toggled.connect(func(on: bool) -> void:
		_set_switch_text(toggle)
		_edit(key, on))
	row.add_child(toggle)

func _set_switch_text(button: Button) -> void:
	button.text = _t("Вкл.", "On") if button.button_pressed else _t("Выкл.", "Off")
	button.add_theme_color_override("font_color", GOLD if button.button_pressed else DIM)

func _slider(key: String, caption: String, low: int, high: int) -> void:
	var row := _field(caption)
	var controls := _row(10)
	row.add_child(controls)
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(192, 27)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = low
	slider.max_value = high
	slider.step = 1
	slider.value = int(draft.get(key, high))
	# Godot uses the track style's minimum height to draw both parts of the slider.
	var track_padding := Vector4(0, 4, 0, 4)
	slider.add_theme_stylebox_override("slider", _style(Color("101510"), Color("8a7958"), 1, track_padding))
	slider.add_theme_stylebox_override("grabber_area", _style(Color("b8925e"), Color.TRANSPARENT, 0))
	slider.add_theme_stylebox_override("grabber_area_highlight", _style(GOLD, Color.TRANSPARENT, 0))
	controls.add_child(slider)
	var amount := _label("%d%%" % int(slider.value), 15, GOLD)
	amount.custom_minimum_size.x = 49
	amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	controls.add_child(amount)
	slider.value_changed.connect(func(value: float) -> void:
		amount.text = "%d%%" % int(value)
		_edit(key, int(value)))

func _field(caption: String, hint := "") -> HBoxContainer:
	var plate := _plate(SURFACE, RIM, Vector4(13, 9, 10, 9))
	form.add_child(plate)
	var row := _row(12)
	plate.add_child(row)
	var words := _column(3)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	words.add_child(_label(caption, 16, BONE))
	if not hint.is_empty():
		var note := _label(hint, 13, DIM)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(note)
	return row

func _edit(key: String, value: Variant) -> void:
	draft[key] = value
	_update_footer()

func _switch_tab(next_tab: String) -> void:
	_cancel_capture()
	tab = next_tab
	_fill_tab()
	scroll.scroll_vertical = 0

func _restore_defaults() -> void:
	_cancel_capture()
	draft = system.defaults().duplicate(true)
	_fill_tab()
	_note(_t("Значения сброшены. Нажмите «Применить».", "Defaults are ready. Select Apply to save."))

func _apply() -> void:
	_cancel_capture()
	if not bool(system.apply(draft.duplicate(true), true)):
		draft = _current()
		_fill_tab()
		_note(_t("Настройки сохранены.", "Settings saved."))

func _settings_changed(values: Dictionary) -> void:
	set_language(str(values.get("language", language)))
	if visible:
		_update_footer(false)

func _current() -> Dictionary:
	var saved: Dictionary = system.values
	return saved.duplicate(true)

func _build_review() -> void:
	timeout_layer = Control.new()
	timeout_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	root_frame.add_child(timeout_layer)
	timeout_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.025, 0.02, 0.79)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	timeout_layer.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := _plate(INK, GOLD, Vector4(20, 19, 20, 18), 6)
	timeout_layer.add_child(card)
	_center(card, Vector2(494, 172))
	var rows := _column(13)
	card.add_child(rows)
	rows.add_child(_label(_t("Сохранить режим экрана?", "Keep this display mode?"), 25, BONE, true))
	countdown_label = _label("", 16, GOLD)
	rows.add_child(countdown_label)
	var buttons := _row(8)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	rows.add_child(buttons)
	var revert := _button(_t("Вернуть прежний", "Revert"), false)
	revert.pressed.connect(_resolve_review.bind(false))
	buttons.add_child(revert)
	var keep := _button(_t("Сохранить", "Keep changes"), true)
	keep.pressed.connect(_resolve_review.bind(true))
	buttons.add_child(keep)

func _display_review(seconds: int) -> void:
	var had_review := review_seconds > 0
	review_seconds = maxi(0, seconds)
	if not had_review and review_seconds > 0:
		get_viewport().gui_release_focus()
	elif had_review and review_seconds == 0:
		_finish_review(confirming and confirmation_keep)
	_refresh_review()

func _resolve_review(keep: bool) -> void:
	confirming = true
	confirmation_keep = keep
	system.confirm_display(keep)
	if review_seconds > 0:
		review_seconds = 0
		_finish_review(keep)
		_refresh_review()
	confirming = false

func _finish_review(kept: bool) -> void:
	draft = _current()
	_fill_tab()
	_note(_t("Настройки сохранены.", "Settings saved.") if kept else _t("Прежний режим экрана восстановлен.", "Previous display mode restored."))

func _refresh_review() -> void:
	timeout_layer.visible = review_seconds > 0
	countdown_label.text = _t("Возврат через %d с", "Reverting in %d s") % review_seconds
	_update_footer(false)

func _note(message: String, warning := false) -> void:
	status = message
	status_warning = warning
	_update_footer(false)

func _update_footer(clear_note := true) -> void:
	if not is_instance_valid(status_label):
		return
	if clear_note:
		status = ""
		status_warning = false
	var dirty := draft != _current()
	status_label.text = status if not status.is_empty() else (_t("Есть несохранённые изменения", "Unsaved changes") if dirty else "")
	status_label.add_theme_color_override("font_color", ALERT if status_warning else DIM)
	apply_button.disabled = not dirty or review_seconds > 0

func _center(control: Control, area: Vector2) -> void:
	control.anchor_left = 0.5
	control.anchor_top = 0.5
	control.anchor_right = 0.5
	control.anchor_bottom = 0.5
	control.offset_left = -area.x * 0.5
	control.offset_top = -area.y * 0.5
	control.offset_right = area.x * 0.5
	control.offset_bottom = area.y * 0.5

func _line() -> HSeparator:
	var line := HSeparator.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_stylebox_override("separator", _style(RIM, RIM, 0))
	return line

func _plate(fill: Color, stroke: Color, margins: Vector4, shadow_size := 0) -> PanelContainer:
	var plate := PanelContainer.new()
	var box: StyleBox = Royal.card(margins) if shadow_size > 0 else Royal.flat(fill, stroke, 1, margins)
	plate.add_theme_stylebox_override("panel", box)
	return plate

func _style(fill: Color, stroke: Color, border: int, margins := Vector4.ZERO) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = stroke
	style.set_border_width_all(border)
	style.set_corner_radius_all(1)
	style.content_margin_left = margins.x
	style.content_margin_top = margins.y
	style.content_margin_right = margins.z
	style.content_margin_bottom = margins.w
	return style

func _button(label: String, accented: bool) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size.y = 39
	_skin_button(button, accented)
	return button

func _skin_button(button: Button, accented: bool) -> void:
	Royal.button(button, accented)
	button.add_theme_color_override("font_disabled_color", Color("a7a399"))
	button.add_theme_font_size_override("font_size", 15)

func _row(gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", gap)
	return row

func _column(gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", gap)
	return column

func _label(text: String, font_size: int, tint: Color, heading := false) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_size_override("font_size", font_size)
	if heading:
		label.add_theme_font_override("font", display_font)
	return label

func _pair(words: Array) -> String:
	return words[0 if language == "ru" else 1]

func _t(ru: String, en: String) -> String:
	return ru if language == "ru" else en
