extends PanelContainer

signal confirmed(profile: Dictionary)
signal back_requested

const CharacterSprites = preload("res://art/character_sprites.gd")
const Preview3D = preload("res://scripts/character_preview_3d.gd")
const Profiles = preload("res://scripts/character_profiles.gd")
const GOLD := Color("#d4ae72")
const IVORY := Color("#f1e6d0")
const DIM := Color("#bfc0ab")
const LOCAL_LABELS := {
	"editor": ["Создание персонажа", "Character creation"],
	"name": ["Имя персонажа", "Character name"],
	"gender": ["Гендер", "Gender"],
	"build": ["Телосложение", "Body build"],
	"skin": ["Цвет кожи", "Skin tone"],
	"hair_style": ["Причёска", "Hairstyle"],
	"hair_color": ["Цвет волос", "Hair color"],
}
const CHOICES := {
	"gender": [["Мужской", "Masculine"], ["Женский", "Feminine"]],
	"skin": [["Светлый", "Fair"], ["Тёплый светлый", "Warm fair"], ["Песочный", "Sand"],
		["Оливковый", "Olive"], ["Бронзовый", "Bronze"], ["Тёмный", "Deep"]],
	"hair_style": [["Короткая", "Short"], ["Зачёсанные", "Swept"], ["Кудри", "Curly"],
		["Длинная", "Long"], ["Бритая голова", "Shaved"]],
	"hair_color": [["Чёрный", "Black"], ["Каштановый", "Chestnut"], ["Русый", "Dark blond"],
		["Рыжий", "Copper"], ["Светлый", "Blond"], ["Седой", "Silver"]],
}

var initial: Dictionary = {}
var language := "ru"
var labels := {}
var selectors := {}
var name_field: LineEdit
var build_slider: HSlider
var build_lean: Label
var build_heavy: Label
var preview: TextureRect
var preview_3d: SubViewportContainer
var back_button: Button
var create_button: Button
var error_label: Label
var current_error := ""

func setup(initial_language: String, defaults: Dictionary = {}) -> void:
	language = initial_language
	initial = CharacterSprites.normalized(defaults)
	add_theme_stylebox_override("panel", _box(Color("#1a1d18f8"), Color("#716348"), 9, 20))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	add_child(stack)
	var heading := _label(31, IVORY)
	var title_font := SystemFont.new()
	title_font.font_names = PackedStringArray(["Georgia", "Times New Roman"])
	heading.add_theme_font_override("font", title_font)
	labels.editor = heading
	stack.add_child(heading)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 18)
	stack.add_child(columns)
	var form := VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 8)
	columns.add_child(form)
	name_field = LineEdit.new()
	name_field.max_length = 28
	name_field.text = str(defaults.get("name", ""))
	_field(form, "name", name_field)
	name_field.text_changed.connect(func(_value: String) -> void: _error(""))
	name_field.text_submitted.connect(func(_value: String) -> void: _confirm())
	_option(form, "gender")

	var slider_box := VBoxContainer.new()
	slider_box.add_theme_constant_override("separation", 2)
	build_slider = HSlider.new()
	build_slider.min_value = 0
	build_slider.max_value = 100
	build_slider.step = 1
	build_slider.value = int(initial.build)
	build_slider.custom_minimum_size.y = 26
	var track := _box(Color("#141810"), Color("#847251"), 5)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	build_slider.add_theme_stylebox_override("slider", track)
	build_slider.add_theme_stylebox_override("grabber_area", _box(Color("#b8925e"), Color.TRANSPARENT, 4))
	build_slider.add_theme_stylebox_override("grabber_area_highlight", _box(GOLD, Color.TRANSPARENT, 4))
	build_slider.value_changed.connect(func(_amount: float) -> void: _refresh_preview())
	slider_box.add_child(build_slider)
	var ends := HBoxContainer.new()
	build_lean = _label(12, DIM)
	build_heavy = _label(12, DIM)
	build_lean.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ends.add_child(build_lean)
	ends.add_child(build_heavy)
	slider_box.add_child(ends)
	_field(form, "build", slider_box)
	_option(form, "skin")
	_option(form, "hair_style")
	_option(form, "hair_color")

	var preview_stage := PanelContainer.new()
	preview_stage.custom_minimum_size = Vector2(190, 0)
	preview_stage.add_theme_stylebox_override("panel", _box(Color("#272c23"), Color("#56503a"), 7, 12))
	columns.add_child(preview_stage)
	if DisplayServer.get_name() != "headless":
		preview_3d = Preview3D.new()
		preview_stage.add_child(preview_3d)
	else:
		preview = TextureRect.new()
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview_stage.add_child(preview)

	error_label = _label(14, Color("#f0ae8b"))
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error_label.custom_minimum_size.y = 19
	stack.add_child(error_label)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 9)
	stack.add_child(buttons)
	back_button = Button.new()
	back_button.custom_minimum_size = Vector2(116, 40)
	back_button.pressed.connect(func() -> void: back_requested.emit())
	buttons.add_child(back_button)
	create_button = Button.new()
	create_button.custom_minimum_size.y = 40
	create_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_button.add_theme_stylebox_override("normal", _box(Color("#765c36"), GOLD, 6, 7))
	create_button.add_theme_stylebox_override("hover", _box(Color("#8b6e41"), GOLD, 6, 7))
	create_button.pressed.connect(_confirm)
	buttons.add_child(create_button)
	set_language(language)
	_refresh_preview()

func draft() -> Dictionary:
	return {
		"name": Profiles.clean_name(name_field.text), "gender": selectors.gender.selected,
		"build": int(build_slider.value), "skin": selectors.skin.selected,
		"hair_style": selectors.hair_style.selected, "hair_color": selectors.hair_color.selected,
	}

func focus_name() -> void:
	if not is_visible_in_tree():
		return
	name_field.grab_focus()
	name_field.caret_column = name_field.text.length()

func set_language(value: String) -> void:
	language = value
	for field_id in labels:
		var names: Array = LOCAL_LABELS[field_id]
		labels[field_id].text = _t(names[0], names[1])
	for field_id in selectors:
		var input: OptionButton = selectors[field_id]
		var selected := input.selected
		input.clear()
		for index in range(CHOICES[field_id].size()):
			var names: Array = CHOICES[field_id][index]
			input.add_item(_t(names[0], names[1]))
			if field_id in ["skin", "hair_color"]:
				var colors: Array = CharacterSprites.SKIN_COLORS if field_id == "skin" else CharacterSprites.HAIR_COLORS
				input.set_item_icon(index, _swatch(Color(colors[index])))
		input.select(selected if selected >= 0 else int(initial[field_id]))
	name_field.placeholder_text = _t("Например, Ярина", "For example, Yarina")
	build_lean.text = _t("Худощавое", "Lean")
	build_heavy.text = _t("Крупное", "Heavy")
	back_button.text = _t("Назад", "Back")
	create_button.text = _t("Создать персонажа", "Create character")
	_error(current_error)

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

func _refresh_preview() -> void:
	if is_instance_valid(preview_3d):
		preview_3d.set_appearance(draft())
	elif is_instance_valid(preview):
		preview.texture = CharacterSprites.texture(draft())

func _option(parent: Control, id: String) -> void:
	var input := OptionButton.new()
	input.item_selected.connect(func(_index: int) -> void: _refresh_preview())
	selectors[id] = input
	_field(parent, id, input)

func _field(parent: Control, id: String, input: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	parent.add_child(row)
	var caption := _label(14, DIM)
	caption.custom_minimum_size.x = 133
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(caption)
	labels[id] = caption
	input.custom_minimum_size.y = 34
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(input)

func _t(ru: String, en: String) -> String:
	return ru if language == "ru" else en

static func _label(size: int, color: Color) -> Label:
	var result := Label.new()
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

static func _swatch(color: Color) -> Texture2D:
	var fill := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	fill.fill(Color("#e2d1a9"))
	fill.fill_rect(Rect2i(1, 1, 12, 12), color)
	return ImageTexture.create_from_image(fill)

static func _box(fill: Color, border: Color, radius: int, margin := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, margin)
	return style
