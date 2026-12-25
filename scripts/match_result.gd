extends Control

signal menu_requested

const Royal := preload("res://art/royal/royal.gd")
const Teams := preload("res://scripts/teams.gd")

var title: Label
var winner_label: Label
var menu_button: Button

func _ready() -> void:
	name = "MatchResult"
	z_index = 31
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var shade := ColorRect.new()
	shade.color = Color("111814ed")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var plaque := PanelContainer.new()
	plaque.custom_minimum_size.x = 360
	plaque.add_theme_stylebox_override("panel", Royal.card(Vector4(36, 25, 36, 25)))
	center.add_child(plaque)
	var contents := VBoxContainer.new()
	contents.add_theme_constant_override("separation", 14)
	plaque.add_child(contents)

	var crest := Royal.image("crest", Vector2(50, 50))
	crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	contents.add_child(crest)

	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", Royal.FACE)
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Royal.GOLD)
	contents.add_child(title)

	winner_label = Label.new()
	winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	winner_label.add_theme_font_size_override("font_size", 21)
	contents.add_child(winner_label)

	menu_button = Button.new()
	menu_button.custom_minimum_size.y = 42
	menu_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	Royal.button(menu_button, true, true)
	menu_button.pressed.connect(menu_requested.emit)
	contents.add_child(menu_button)
	hide()

func present(winner: int, own_team: int, language: String) -> void:
	var russian := language == "ru"
	if own_team == winner:
		title.text = "ПОБЕДА" if russian else "VICTORY"
	elif own_team > 0:
		title.text = "ПОРАЖЕНИЕ" if russian else "DEFEAT"
	else:
		title.text = "МАТЧ ЗАВЕРШЁН" if russian else "MATCH OVER"
	winner_label.text = Teams.title(winner, language)
	winner_label.add_theme_color_override("font_color", Teams.tint(winner))
	menu_button.text = "В главное меню" if russian else "Main Menu"
	show()
	menu_button.grab_focus()
