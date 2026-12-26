extends Control

signal action_requested(action: String)

const Royal = preload("res://art/royal/royal.gd")
const Frame = preload("res://scripts/launch_menu.gd")
const GOLD := Royal.GOLD
const IVORY := Royal.BONE
const DIM := Royal.DIM

var title: Label
var hint: Label
var controls := {}

func setup(language: String) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	theme = Royal.theme()
	var shade := ColorRect.new()
	shade.color = Color("0a0908c2")
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 416.0
	card.add_theme_stylebox_override("panel", Royal.card(Vector4(34,26,34,32)))
	center.add_child(card)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	card.add_child(content)

	title = Frame.label("", 34, IVORY)
	title.add_theme_font_override("font", Royal.FACE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(Royal.image("insignia",Vector2(320,56)))
	content.add_child(title)
	hint = Frame.label("", 15, DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(hint)
	content.add_child(HSeparator.new())

	for action in ["resume", "tutorial", "settings", "menu", "desktop"]:
		var control := Frame.primary_button(42) if action == "resume" else Frame.button("", 42)
		control.add_theme_font_size_override("font_size", 16)
		Royal.symbol(control, {"resume":"play","tutorial":"standard","settings":"settings","menu":"game","desktop":"exit"}[action])
		Royal.button(control,action == "resume",true)
		control.custom_minimum_size.y = 51
		control.add_theme_font_size_override("font_size",17)
		control.pressed.connect(func() -> void: action_requested.emit(action))
		content.add_child(control)
		controls[action] = control
	set_language(language)
	hide()

func set_language(language: String) -> void:
	var ru := language == "ru"
	title.text = "Меню игры" if ru else "Game menu"
	hint.text = "Сетевой мир продолжает работать." if ru else "The world keeps running online."
	controls.resume.text = "Продолжить" if ru else "Resume"
	controls.tutorial.text = "Обучение" if ru else "Training"
	controls.settings.text = "Настройки" if ru else "Settings"
	controls.menu.text = "В главное меню" if ru else "Main menu"
	controls.desktop.text = "Выйти из игры" if ru else "Quit game"