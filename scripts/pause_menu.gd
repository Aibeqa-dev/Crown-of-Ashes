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
var friend_code := ""
var code_button: Button
var _russian := true

func setup(language: String) -> void:
	theme = Royal.theme()
	var center := Royal.cover(self, Color("0a0908c2"))
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 416.0
	card.add_theme_stylebox_override("panel", Royal.card(Vector4(34,26,34,32)))
	center.add_child(card)
	var content := Royal.column(10, Control.MOUSE_FILTER_PASS)
	card.add_child(content)

	title = Royal.label("", 34, IVORY)
	title.add_theme_font_override("font", Royal.FACE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(Royal.image("insignia",Vector2(320,56)))
	content.add_child(title)
	hint = Royal.label("", 15, DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(hint)
	code_button = Frame.button("", 42)
	code_button.add_theme_font_size_override("font_size", 16)
	code_button.pressed.connect(_copy_code)
	content.add_child(code_button)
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
	visibility_changed.connect(_show_code)
	hide()

## A friend can come at any moment, so the host finds the code here too.
func set_friend_code(code: String) -> void:
	friend_code = code
	_show_code()

func _show_code() -> void:
	code_button.visible = not friend_code.is_empty()
	code_button.text = ("Код для друга: %s" if _russian else "Friend code: %s") % friend_code
	code_button.tooltip_text = "Нажмите, чтобы скопировать" if _russian else "Click to copy"

func _copy_code() -> void:
	DisplayServer.clipboard_set(friend_code)
	code_button.text = "Код скопирован" if _russian else "Code copied"

func set_language(language: String) -> void:
	var ru := language == "ru"
	_russian = ru
	title.text = "Меню игры" if ru else "Game menu"
	hint.text = "Сетевой мир продолжает работать." if ru else "The world keeps running online."
	_show_code()
	controls.resume.text = "Продолжить" if ru else "Resume"
	controls.tutorial.text = "Обучение" if ru else "Training"
	controls.settings.text = "Настройки" if ru else "Settings"
	controls.menu.text = "В главное меню" if ru else "Main menu"
	controls.desktop.text = "Выйти из игры" if ru else "Quit game"
