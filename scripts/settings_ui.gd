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
const GraphicsDetail = preload("res://scripts/graphics_detail.gd")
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
	"crouch": ["Присесть и красться", "Crouch and sneak"],
	"interact": ["Взаимодействие", "Interact"],
	"inventory": ["Инвентарь", "Inventory"],
	"build": ["Строительство", "Build"],
	"settlement": ["Поселение", "Settlement"],
	"map": ["Карта", "Map"],
	"mode": ["Сменить режим", "Switch mode"],
	"reset_camera": ["Сброс камеры", "Reset camera"],
	"rotate_build": ["Повернуть постройку", "Rotate building"],
	"demolish": ["Снос построек", "Demolish buildings"],
	"hero": ["Умения героя", "Hero skills"],
	"skill_dash": ["Шаг сквозь дым", "Smoke step"],
	"skill_whirl": ["Круг стали", "Steel arc"],
	"skill_rally": ["Зов очага", "Hearth call"],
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
var level_chooser: OptionButton
# The list, the slider and the number next to it.
var frame_limit: Array[Control] = []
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
	var close := _button("", false)
	Royal.close(close)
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
	scroll.add_theme_stylebox_override("panel", Royal.flat(Color.TRANSPARENT, Color.TRANSPARENT, 0, Vector4(0, 0, 9, 0)))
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
		Royal.faces(button, "ember" if selected else "quiet", Vector4(15, 5, 13, 5), 14.0)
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
	if draft.get("window_mode") == "windowed":
		_build_window_size()
	else:
		_build_world_resolution()
	_toggle("vsync", _t("Вертикальная синхронизация", "Vertical sync"), _t("Убирает разрывы изображения.", "Prevents screen tearing."))
	_toggle("show_fps", _t("Показывать FPS", "Show FPS"))

func _build_window_size() -> void:
	var modes := []
	for mode in RESOLUTIONS:
		modes.append([mode, str(mode).replace("x", " × ")])
	var chosen := str(draft.get("resolution", ""))
	if not chosen.is_empty() and chosen not in RESOLUTIONS:
		modes.append([chosen, chosen.replace("x", " × ")])
	_select("resolution", _t("Разрешение окна", "Window resolution"), modes, _t("Меняет размер окна. Окно не бывает больше экрана.", "Changes the size of the window, up to the size of the screen."))

func _build_world_resolution() -> void:
	var screen := DisplayServer.screen_get_size(get_window().current_screen) if is_inside_tree() else Vector2i.ZERO
	var native := _t("Как у монитора", "Native")
	var modes := [["native", "%s (%d × %d)" % [native, screen.x, screen.y] if screen.x > 0 else native]]
	var chosen := str(draft.get("world_resolution", "native"))
	for mode: String in RESOLUTIONS:
		if mode == chosen or SETTINGS.share_of(mode, screen) < 1.0:
			modes.append([mode, mode.replace("x", " × ")])
	_select("world_resolution", _t("Разрешение", "Resolution"), modes, _t("Чем меньше, тем быстрее игра и мягче картинка мира. Надписи и меню остаются чёткими.", "Lower is faster but makes the world softer. Text and menus stay sharp."))

func _build_graphics() -> void:
	level_chooser = _select("effects", _t("Визуальные эффекты", "Visual effects"), [
		["high", _t("Высокие", "High")], ["medium", _t("Средние", "Medium")], ["low", _t("Низкие", "Low")],
	], _t("Задают сразу все параметры из списка «Подробно». На слабом компьютере выберите «Низкие».", "Sets everything in the Details list at once. Choose Low on a slower computer."))
	_toggle("reduce_motion", _t("Уменьшить движение", "Reduce motion"), _t("Уменьшает движение декоративных элементов.", "Reduces movement of decorative elements."))
	_show_custom_level()
	_build_frame_limit()
	form.add_child(_label(_t("Подробно", "Details"), 20, BONE, true))
	form.add_child(_note_line(_t("Выключите то, без чего можно обойтись, чтобы игра шла быстрее. Кадры в секунду показывает «Показывать FPS» в разделе «Экран».", "Turn off what you can do without to make the game faster. Show FPS in the Display section tells the frame rate.")))
	var steps := [["high", _t("Высокие", "High")], ["medium", _t("Средние", "Medium")], ["off", _t("Выкл.", "Off")]]
	var scales := []
	for percent: int in GraphicsDetail.CHOICES.render_scale:
		scales.append([percent, "%d%%" % percent])
	_select("render_scale", _t("Чёткость мира", "World sharpness"), scales, _t("Меньше процент — быстрее игра, но мягче картинка. Надписи и меню остаются чёткими.", "A lower share is faster but softer. Text and menus stay sharp."))
	_select("shadows", _t("Тени", "Shadows"), steps, _t("Тени от солнца, луны и костров.", "Shadows of the sun, the moon and the fires."))
	_select("corner_shading", _t("Затенение углов", "Corner shading"), steps, _t("Мягкая темнота под крышами, у стен и под деревьями.", "Soft darkness under roofs, along walls and beneath trees."))
	_toggle("water_reflections", _t("Отражения в воде", "Water reflections"), _t("Берега, дома и деревья отражаются в реках и озёрах.", "Banks, houses and trees are mirrored in rivers and lakes."))
	_toggle("haze", _t("Туман и лучи солнца", "Mist and sunbeams"), _t("Объёмная дымка утром, ночью и в бурю.", "Thick air in the morning, at night and in a storm."))
	_select("grass", _t("Трава", "Grass"), [["high", _t("Густая", "Thick")], ["medium", _t("Редкая", "Thin")], ["off", _t("Выкл.", "Off")]])
	_toggle("dense_weather", _t("Густые дождь и снег", "Dense rain and snow"), _t("Если выключить, капель и снежинок меньше, а брызг на земле нет.", "When off, there are fewer drops and flakes and no splashes."))
	_toggle("screen_drops", _t("Капли на экране", "Drops on the screen"), _t("Вода стекает по экрану во время дождя.", "Water runs down the screen while it rains."))
	_toggle("glow", _t("Свечение", "Glow"), _t("Сияние вокруг огня и ярких мест.", "A halo around fire and bright places."))
	_toggle("smooth_edges", _t("Сглаживание краёв", "Edge smoothing"), _t("Убирает лесенку на краях предметов.", "Removes jagged edges."))

## A list of common limits and a slider for any other number. Both edit the same value.
func _build_frame_limit() -> void:
	var limits := []
	for fps: int in SETTINGS.FPS_LIMITS:
		limits.append([fps, _t("Без ограничения", "Unlimited") if fps == 0 else "%d FPS" % fps])
	var chooser := _select("fps_limit", _t("Ограничение кадров", "Frame rate limit"), limits,
		_t("Меньше кадров — меньше шума и нагрева. С вертикальной синхронизацией кадров не больше, чем у монитора.", "Fewer frames mean less noise and heat. With vertical sync the display sets the upper limit."))
	var row := _field(_t("Своё число кадров", "Your own limit"))
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(192, 27)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = SETTINGS.FPS_RANGE.x
	slider.max_value = SETTINGS.FPS_RANGE.y
	slider.step = 1
	row.add_child(slider)
	var amount := _label("", 15, GOLD)
	amount.custom_minimum_size.x = 64
	amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(amount)
	var show_limit := func() -> void:
		var limit := int(draft.get("fps_limit", 0))
		slider.set_value_no_signal(limit if limit > 0 else SETTINGS.FPS_RANGE.y)
		amount.text = "%d FPS" % limit if limit > 0 else "—"
		var listed := SETTINGS.FPS_LIMITS.find(limit)
		if listed < 0 and chooser.item_count == SETTINGS.FPS_LIMITS.size():
			chooser.add_item(_t("Своё число", "Own number"))
		elif listed >= 0 and chooser.item_count > SETTINGS.FPS_LIMITS.size():
			chooser.remove_item(chooser.item_count - 1)
		if listed < 0:
			chooser.set_item_metadata(chooser.item_count - 1, limit)
		chooser.select(listed if listed >= 0 else chooser.item_count - 1)
	show_limit.call()
	chooser.item_selected.connect(func(_index: int) -> void: show_limit.call())
	slider.value_changed.connect(func(value: float) -> void:
		_edit("fps_limit", int(value))
		show_limit.call())
	frame_limit = [chooser, slider, amount]

## The level list says so when single parts of the picture differ from the level.
func _show_custom_level() -> void:
	if not is_instance_valid(level_chooser):
		return
	var last := level_chooser.item_count - 1
	var custom: bool = level_chooser.get_item_metadata(last) == "custom"
	if GraphicsDetail.matches(draft, str(draft.get("effects", "high"))):
		if custom:
			level_chooser.remove_item(last)
		for index in level_chooser.item_count:
			if level_chooser.get_item_metadata(index) == draft.get("effects"):
				level_chooser.select(index)
	else:
		if not custom:
			level_chooser.add_item(_t("Свои", "Custom"))
			last += 1
			level_chooser.set_item_metadata(last, "custom")
		level_chooser.select(last)

func _choose_level(quality: String) -> void:
	draft.merge(GraphicsDetail.level(quality), true)
	# The list that sent the signal is replaced too, so wait until it is done.
	_refill.call_deferred()

func _refill() -> void:
	var place := scroll.scroll_vertical
	_fill_tab()
	scroll.set_deferred(&"scroll_vertical", place)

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
	_key_group(blocks, _t("Персонаж", "Character"), ["move_up", "move_down", "move_left", "move_right", "sprint", "crouch", "interact", "skill_dash", "skill_whirl", "skill_rally"])
	_key_group(blocks, _t("Интерфейс", "Interface"), ["inventory", "hero", "build", "rotate_build", "demolish", "settlement", "map", "mode", "reset_camera"])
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
		_t("ЛКМ · атака, выбор, постройка\nПКМ · блок, приказ, отмена\nКолесо · масштаб\nЗажатое колесо · поворот камеры",
			"Left click · attack, select, build\nRight click · block, order, cancel\nWheel · zoom\nHold the wheel · turn the camera"),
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
	var plate := _plate(SURFACE, RIM, Vector4(13, 3, 4, 3))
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
	button.add_theme_stylebox_override("normal", Royal.tone("gold" if active else "plain_down", Vector4(8, 3, 8, 3), 9.0))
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

func _select(key: String, caption: String, choices: Array, hint := "") -> OptionButton:
	var row := _field(caption, hint)
	var chooser := OptionButton.new()
	chooser.custom_minimum_size = Vector2(202, 37)
	chooser.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skin_button(chooser, false)
	for choice in choices:
		chooser.add_item(choice[1])
		chooser.set_item_metadata(chooser.item_count - 1, choice[0])
		if draft.get(key) == choice[0]:
			chooser.select(chooser.item_count - 1)
	chooser.item_selected.connect(func(index: int) -> void: _edit(key, chooser.get_item_metadata(index)))
	row.add_child(chooser)
	return chooser

func _toggle(key: String, caption: String, hint := "") -> void:
	var row := _field(caption, hint)
	var toggle := CheckButton.new()
	toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	toggle.custom_minimum_size = Vector2(112, 35)
	toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		toggle.add_theme_stylebox_override(state, StyleBoxEmpty.new())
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
	var plate := _plate(SURFACE, RIM, Vector4(16, 10, 13, 10))
	form.add_child(plate)
	var row := _row(12)
	plate.add_child(row)
	var words := _column(3)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	words.add_child(_label(caption, 16, BONE))
	if not hint.is_empty():
		words.add_child(_note_line(hint))
	return row

func _note_line(words: String) -> Label:
	var note := _label(words, 13, DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return note

func _edit(key: String, value: Variant) -> void:
	draft[key] = value
	if key == "effects":
		_choose_level(value)
	elif key == "window_mode":
		# A window has a size, a full screen has a resolution.
		_refill.call_deferred()
	elif GraphicsDetail.LEVELS.high.has(key):
		_show_custom_level()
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
	return line

func _plate(fill: Color, stroke: Color, margins: Vector4, shadow_size := 0) -> PanelContainer:
	var plate := PanelContainer.new()
	var box: StyleBox = Royal.card(margins) if shadow_size > 0 else Royal.inset(margins)
	plate.add_theme_stylebox_override("panel", box)
	return plate

func _button(label: String, accented: bool) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size.y = 39
	_skin_button(button, accented)
	return button

func _skin_button(button: Button, accented: bool) -> void:
	Royal.button(button, accented)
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
