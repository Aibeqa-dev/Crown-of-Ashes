extends PanelContainer
## The hero editor: a large hero that the player turns with the mouse, and everything that can be chosen about them.

signal confirmed(profile: Dictionary)
signal back_requested

const CharacterSprites = preload("res://art/character_sprites.gd")
const Preview3D = preload("res://scripts/character_preview_3d.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const Library = preload("res://scripts/sound_library.gd")
const Voices = preload("res://scripts/world_voices.gd")
const Royal = preload("res://art/royal/royal.gd")
const GOLD := Royal.GOLD
const IVORY := Royal.BONE
const DIM := Royal.DIM
const VOICE_DB := 3.0
const FORM_WIDTH := 552.0
const LABELS := {
	"editor": ["Создание персонажа", "Character creation"],
	"name": ["Имя", "Name"],
	"gender": ["Пол", "Gender"],
	"build": ["Телосложение", "Body build"],
	"height": ["Рост", "Height"],
	"skin": ["Цвет кожи", "Skin tone"],
	"cloth": ["Цвет одежды", "Cloth color"],
	"hair_style": ["Причёска", "Hairstyle"],
	"hair_color": ["Цвет волос", "Hair color"],
	"beard": ["Борода", "Beard"],
	"eyes": ["Цвет глаз", "Eye color"],
	"paint": ["Шрамы и раскраска", "Scars and paint"],
	"voice": ["Голос", "Voice"],
	"pitch": ["Высота голоса", "Voice pitch"],
}
const TABS := {"body": ["Тело", "Body"], "face": ["Лицо и волосы", "Face and hair"], "voice": ["Голос", "Voice"]}
const TAB_ZOOM := {"body": 0.0, "face": 1.0, "voice": 0.4}
const ENDS := {
	"build": [["Худощавое", "Крупное"], ["Lean", "Heavy"]],
	"height": [["Ниже", "Выше"], ["Shorter", "Taller"]],
	"pitch": [["Ниже", "Выше"], ["Lower", "Higher"]],
}
const CHOICES := {
	"gender": [["Мужской", "Male"], ["Женский", "Female"]],
	"skin": [["Светлый", "Fair"], ["Тёплый светлый", "Warm fair"], ["Песочный", "Sand"],
		["Оливковый", "Olive"], ["Бронзовый", "Bronze"], ["Тёмный", "Deep"]],
	"cloth": [["Как есть", "As it is"], ["Красный", "Red"], ["Синий", "Blue"], ["Зелёный", "Green"],
		["Охра", "Ochre"], ["Сливовый", "Plum"], ["Небелёный лён", "Raw linen"], ["Чёрный", "Black"]],
	"hair_style": [["Короткая", "Short"], ["Зачёсанные", "Swept"], ["Кудри", "Curly"], ["Длинная", "Long"],
		["Бритая голова", "Shaved"], ["Бритые виски", "Undercut"], ["Гребень", "Crest"], ["Косы", "Braids"]],
	"hair_color": [["Чёрный", "Black"], ["Каштановый", "Chestnut"], ["Русый", "Dark blond"], ["Рыжий", "Copper"],
		["Светлый", "Blond"], ["Седой", "Silver"], ["Тёмно-рыжий", "Auburn"], ["Пепельный", "Ash"],
		["Белый", "White"], ["Вороной", "Raven"]],
	"beard": [["Щетина", "Stubble"], ["Усы", "Moustache"], ["Короткая", "Short"], ["Полная", "Full"],
		["Длинная", "Long"], ["Коса", "Braided"]],
	"eyes": [["Серые", "Grey"], ["Синие", "Blue"], ["Зелёные", "Green"], ["Карие", "Brown"],
		["Янтарные", "Amber"], ["Чёрные", "Black"]],
	"paint": [["Нет", "None"], ["Шрам", "Scar"], ["Кровавая полоса", "Blood stripe"], ["Синяя вайда", "Blue woad"], ["Сажа", "Soot"]],
	"voice": [["Низкий, спокойный", "Deep and calm"], ["Молодой, твёрдый", "Young and firm"], ["Дерзкий, с юга", "Bold southerner"],
		["Тёплый, уверенный", "Warm and sure"], ["Лёгкий, юный", "Light and young"], ["Холодный, властный", "Cold and commanding"]],
}
const SWATCHES := {
	"skin": CharacterSprites.SKIN_COLORS, "cloth": CharacterSprites.CLOTH_COLORS,
	"hair_color": CharacterSprites.HAIR_COLORS, "eyes": CharacterSprites.EYE_COLORS,
}
const NAMES := [
	[["Ярослав", "Yaroslav"], ["Ратибор", "Ratibor"], ["Велимир", "Velimir"], ["Мстислав", "Mstislav"], ["Радомир", "Radomir"],
		["Богдан", "Bogdan"], ["Тихомир", "Tikhomir"], ["Всеволод", "Vsevolod"], ["Добрыня", "Dobrynya"], ["Святогор", "Svyatogor"]],
	[["Ярина", "Yarina"], ["Веслава", "Veslava"], ["Рогнеда", "Rogneda"], ["Любава", "Lyubava"], ["Заряна", "Zaryana"],
		["Мирослава", "Miroslava"], ["Злата", "Zlata"], ["Дарина", "Darina"], ["Снежана", "Snezhana"], ["Милана", "Milana"]],
]

var language := "ru"
var name_field: LineEdit
var build_slider: HSlider
var sliders := {}
## Buttons of every choice, in the order of its numbers.
var options := {}
var preview: TextureRect
var preview_3d: SubViewportContainer
var back_button: Button
var create_button: Button
var random_button: Button
var listen_button: Button
var error_label: Label
var current_error := ""
var tab := "body"

var _picked := {}
var _labels := {}
var _ends := {}
var _tabs := {}
var _pages := {}
var _views: Array[Button] = []
var _beard_row: Control
var _hint: Label
var _voice_hint: Label
var _speaker: AudioStreamPlayer
var _random_name := ""
var _rng := RandomNumberGenerator.new()

func setup(initial_language: String, defaults: Dictionary = {}) -> void:
	language = initial_language
	_rng.randomize()
	var initial := CharacterSprites.normalized(defaults)
	for id: String in CHOICES:
		_picked[id] = int(initial[id])
	add_theme_stylebox_override("panel", Royal.card(Vector4(28, 20, 28, 22)))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	add_child(stack)
	var top := HBoxContainer.new()
	stack.add_child(top)
	var heading := _label(31, IVORY)
	heading.add_theme_font_override("font", Royal.FACE)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_labels.editor = heading
	top.add_child(heading)
	random_button = Button.new()
	random_button.custom_minimum_size.y = 40
	random_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Royal.button(random_button)
	Royal.symbol(random_button, "dice")
	random_button.pressed.connect(randomize_hero)
	top.add_child(random_button)
	stack.add_child(HSeparator.new())

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	stack.add_child(columns)
	columns.add_child(_stage())
	var form := VBoxContainer.new()
	form.custom_minimum_size.x = FORM_WIDTH
	form.add_theme_constant_override("separation", 14)
	columns.add_child(form)
	name_field = LineEdit.new()
	name_field.max_length = 28
	name_field.text = str(defaults.get("name", ""))
	name_field.custom_minimum_size.y = 40
	name_field.text_changed.connect(func(_value: String) -> void: _error(""))
	name_field.text_submitted.connect(func(_value: String) -> void: _confirm())
	_caption(form, "name")
	form.add_child(name_field)
	_build_tabs(form)

	var body := _page(form, "body")
	_choice(body, "gender", 2)
	build_slider = _slider(body, "build", int(initial.build))
	_slider(body, "height", int(initial.height))
	_choice(body, "skin")
	_choice(body, "cloth")
	var face := _page(form, "face")
	_choice(face, "hair_style", 4)
	_choice(face, "hair_color")
	_beard_row = _choice(face, "beard", 3)
	_choice(face, "eyes")
	_choice(face, "paint", 3)
	var speech := _page(form, "voice")
	_choice(speech, "voice", 3)
	_slider(speech, "pitch", int(initial.pitch))
	listen_button = Button.new()
	listen_button.custom_minimum_size.y = 42
	Royal.button(listen_button)
	Royal.symbol(listen_button, "sound")
	listen_button.pressed.connect(speak)
	speech.add_child(listen_button)
	_voice_hint = _label(14, DIM)
	_voice_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	speech.add_child(_voice_hint)

	error_label = _label(14, Color("#f0ae8b"))
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error_label.custom_minimum_size.y = 19
	stack.add_child(error_label)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 9)
	stack.add_child(buttons)
	back_button = Button.new()
	back_button.custom_minimum_size = Vector2(150, 44)
	back_button.pressed.connect(func() -> void: back_requested.emit())
	buttons.add_child(back_button)
	create_button = Button.new()
	create_button.custom_minimum_size.y = 44
	create_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Royal.button(create_button, true)
	create_button.pressed.connect(_confirm)
	buttons.add_child(create_button)
	show_tab("body")
	set_language(language)
	_refresh()

func draft() -> Dictionary:
	var look := _picked.duplicate()
	for id: String in sliders:
		look[id] = int(sliders[id].value)
	look = CharacterSprites.normalized(look)
	look.name = Profiles.clean_name(name_field.text)
	return look

## Picks a variant by its number, like a click on its button.
func choose(id: String, index: int) -> void:
	if id == "gender" and index != _picked.gender:
		# The voice follows the gender until the player gives the hero a voice of the other one.
		if floori(float(_picked.voice) / CharacterSprites.VOICES_OF_ONE) == _picked.gender:
			_picked.voice = posmod(_picked.voice + CharacterSprites.VOICES_OF_ONE, CharacterSprites.VOICES)
		if name_field.text == _random_name and not _random_name.is_empty():
			_picked.gender = index
			_name_at_random()
	_picked[id] = index
	_refresh()

func show_tab(id: String) -> void:
	tab = id
	for other: String in _pages:
		_pages[other].visible = other == id
		_tabs[other].set_pressed_no_signal(other == id)
	if is_instance_valid(preview_3d):
		_look(TAB_ZOOM[id])

## Everything at random, but nothing that looks like a mistake: usual heights and a voice of the same gender.
func randomize_hero() -> void:
	for id: String in CHOICES:
		_picked[id] = _rng.randi_range(0, CHOICES[id].size() - 1)
	_picked.voice = _picked.gender * CharacterSprites.VOICES_OF_ONE + _rng.randi_range(0, CharacterSprites.VOICES_OF_ONE - 1)
	if _rng.randf() < 0.5:
		_picked.paint = 0
	sliders.build.set_value_no_signal(_rng.randi_range(5, 95))
	sliders.height.set_value_no_signal(_rng.randi_range(15, 85))
	sliders.pitch.set_value_no_signal(_rng.randi_range(30, 70))
	if Profiles.clean_name(name_field.text).is_empty() or name_field.text == _random_name:
		_name_at_random()
	_error("")
	_refresh()

## The hero says a line with the chosen voice. The lines are Russian, so in English there is only a shout.
func speak() -> void:
	var look := draft()
	if is_instance_valid(preview_3d):
		preview_3d.gesture(&"Cast")
	if _speaker == null:
		if DisplayServer.get_name() == "headless":
			return
		_speaker = AudioStreamPlayer.new()
		_speaker.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
		_speaker.volume_db = VOICE_DB
		add_child(_speaker)
	_speaker.stream = Library.cue(voice_cue(look))
	_speaker.pitch_scale = Voices.pitch_of(look)
	_speaker.play()

func voice_cue(look: Dictionary) -> String:
	return "voice/%s-%s" % [Voices.HEROES[look.voice], "ready" if language == "ru" else "hurt"]

func focus_name() -> void:
	if not is_visible_in_tree():
		return
	name_field.grab_focus()
	name_field.caret_column = name_field.text.length()

func set_language(value: String) -> void:
	language = value
	for id: String in _tabs:
		_tabs[id].text = _t(TABS[id][0], TABS[id][1])
	for id: String in options:
		for index in options[id].size():
			var names: Array = CHOICES[id][index]
			var button: Button = options[id][index]
			if SWATCHES.has(id):
				button.tooltip_text = _t(names[0], names[1])
			else:
				button.text = _t(names[0], names[1])
	for id: String in _ends:
		for side in 2:
			_ends[id][side].text = ENDS[id][0 if language == "ru" else 1][side]
	name_field.placeholder_text = _t("Например, Ярина", "For example, Yarina")
	random_button.text = _t("Случайный герой", "Random hero")
	listen_button.text = _t("Послушать", "Listen")
	_views[0].text = _t("Во весь рост", "Full height")
	_views[1].text = _t("Лицо", "Face")
	_hint.text = _t("Тяните мышью, чтобы повернуть. Колесо приближает.", "Drag to turn. The wheel zooms.")
	_voice_hint.text = _t("Этим голосом герой кричит в бою, когда ранен и когда начинается набег. Его слышат и друзья.",
		"The hero cries out with this voice in battle. Friends hear it too.")
	back_button.text = _t("Назад", "Back")
	create_button.text = _t("Создать персонажа", "Create character")
	_error(current_error)
	_refresh_texts()

func _confirm() -> void:
	var profile := draft()
	if profile.name.is_empty():
		var blank := true
		for index in range(name_field.text.length()):
			if not Profiles.is_name_space(name_field.text.unicode_at(index)):
				blank = false
				break
		_error("empty" if blank else "characters")
		focus_name()
		return
	_error("")
	confirmed.emit(profile)

func _error(code: String) -> void:
	current_error = code
	match code:
		"empty": error_label.text = _t("Введите имя персонажа.", "Enter a character name.")
		"characters": error_label.text = _t("Удалите служебные символы из имени.", "Remove control characters from the name.")
		_: error_label.text = ""

func _name_at_random() -> void:
	var names: Array = NAMES[_picked.gender].filter(func(entry: Array) -> bool: return _random_name not in entry)
	var entry: Array = names[_rng.randi_range(0, names.size() - 1)]
	_random_name = _t(entry[0], entry[1])
	name_field.text = _random_name

func _refresh() -> void:
	for id: String in options:
		for index in options[id].size():
			options[id][index].set_pressed_no_signal(index == _picked[id])
	_beard_row.visible = _picked.gender == 0
	_refresh_texts()
	var look := draft()
	if is_instance_valid(preview_3d):
		preview_3d.set_appearance(look)
	elif is_instance_valid(preview):
		preview.texture = CharacterSprites.texture(look)

# A row of colours has no words on it, so its title names the chosen one.
func _refresh_texts() -> void:
	for id: String in _labels:
		var title := _t(LABELS[id][0], LABELS[id][1])
		if SWATCHES.has(id):
			var names: Array = CHOICES[id][_picked[id]]
			title += ": " + _t(names[0], names[1]).to_lower()
		_labels[id].text = title

func _stage() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(430, 540)
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	frame.add_theme_stylebox_override("panel", Royal.flat(Color("17120f"), Color.TRANSPARENT, 0, Vector4.ZERO, 16))
	column.add_child(frame)
	var glow := TextureRect.new()
	glow.texture = _evening()
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(glow)
	if DisplayServer.get_name() != "headless":
		preview_3d = Preview3D.new()
		preview_3d.studio = true
		preview_3d.mouse_default_cursor_shape = Control.CURSOR_DRAG
		frame.add_child(preview_3d)
	else:
		preview = TextureRect.new()
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(preview)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	for close in 2:
		var button := _chip()
		button.toggle_mode = false
		button.pressed.connect(_look.bind(float(close)))
		row.add_child(button)
		_views.append(button)
	_hint = _label(13, DIM)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_hint)
	return column

func _look(zoom: float) -> void:
	if is_instance_valid(preview_3d):
		preview_3d.set_zoom(zoom)
		preview_3d.face_forward()

# A warm light behind the hero that fades into the dark of the window.
func _evening() -> Texture2D:
	var colors := Gradient.new()
	colors.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	colors.colors = PackedColorArray([Color("6b5441"), Color("33281f"), Color("17120f")])
	var light := GradientTexture2D.new()
	light.gradient = colors
	light.fill = GradientTexture2D.FILL_RADIAL
	light.fill_from = Vector2(0.5, 0.42)
	light.fill_to = Vector2(0.5, 1.08)
	return light

func _build_tabs(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	for id: String in TABS:
		var button := _chip()
		button.custom_minimum_size.y = 42
		button.add_theme_font_override("font", Royal.FACE)
		button.pressed.connect(show_tab.bind(id))
		row.add_child(button)
		_tabs[id] = button

func _page(parent: Control, id: String) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	# The window keeps its size when the player goes from one tab to another.
	page.custom_minimum_size.y = 452
	parent.add_child(page)
	_pages[id] = page
	return page

func _caption(parent: Control, id: String) -> void:
	var caption := _label(14, DIM)
	parent.add_child(caption)
	_labels[id] = caption

## A row of swatches, or words in the given number of columns.
func _choice(parent: Control, id: String, columns := 0) -> Control:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 5)
	parent.add_child(block)
	_caption(block, id)
	var grid: Container
	if columns > 0:
		grid = GridContainer.new()
		grid.columns = columns
		grid.add_theme_constant_override("h_separation", 7)
		grid.add_theme_constant_override("v_separation", 7)
	else:
		grid = HBoxContainer.new()
		grid.add_theme_constant_override("separation", 10)
	block.add_child(grid)
	var buttons: Array[Button] = []
	for index in CHOICES[id].size():
		var button := _chip() if columns > 0 else _swatch(Color(SWATCHES[id][index]))
		button.pressed.connect(func() -> void:
			choose(id, index)
			if id == "voice":
				speak())
		grid.add_child(button)
		buttons.append(button)
	options[id] = buttons
	return block

func _slider(parent: Control, id: String, value: int) -> HSlider:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 0)
	parent.add_child(block)
	_caption(block, id)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.value = value
	slider.custom_minimum_size.y = 26
	slider.value_changed.connect(func(_amount: float) -> void: _refresh())
	block.add_child(slider)
	var row := HBoxContainer.new()
	block.add_child(row)
	var ends: Array[Label] = [_label(12, DIM), _label(12, DIM)]
	ends[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(ends[0])
	row.add_child(ends[1])
	_ends[id] = ends
	sliders[id] = slider
	return slider

static func _chip() -> Button:
	var button := Button.new()
	button.toggle_mode = true
	button.custom_minimum_size.y = 34
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Royal.button(button)
	var held := Royal.flat(Royal.ACTIVE, GOLD, 2, Vector4(13, 4, 13, 4), roundi(Royal.BUTTON_RADIUS))
	button.add_theme_stylebox_override("pressed", held)
	button.add_theme_stylebox_override("hover_pressed", held)
	return button

static func _swatch(color: Color) -> Button:
	var button := Button.new()
	button.toggle_mode = true
	button.custom_minimum_size = Vector2(38, 38)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var rims := {"normal": [Color("8c734f8c"), 1], "hover": [IVORY, 2], "pressed": [GOLD, 4], "hover_pressed": [GOLD, 4]}
	for state: String in rims:
		button.add_theme_stylebox_override(state, Royal.flat(color, rims[state][0], rims[state][1], Vector4.ZERO, 19))
	button.add_theme_stylebox_override("focus", Royal.flat(Color.TRANSPARENT, IVORY, 1, Vector4.ZERO, 19))
	return button

func _t(ru: String, en: String) -> String:
	return ru if language == "ru" else en

static func _label(size: int, color: Color) -> Label:
	var result := Label.new()
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result
