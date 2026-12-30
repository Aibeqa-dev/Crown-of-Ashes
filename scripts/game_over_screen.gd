extends Control
## The last screen of a world: what was lost, how long the village held out, and the way back to the menu.

signal menu_requested

const Royal = preload("res://art/royal/royal.gd")
const Frame = preload("res://scripts/launch_menu.gd")

var title: Label
var reason: Label
var results: GridContainer
var hint: Label
var menu_button: Button
var _content: VBoxContainer

func _ready() -> void:
	name = "GameOverScreen"
	z_index = 40
	theme = Royal.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color("140f0eee")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content = VBoxContainer.new()
	_content.custom_minimum_size.x = 460.0
	_content.add_theme_constant_override("separation", 16)
	center.add_child(_content)
	title = _line(64, Color("e89776"))
	title.add_theme_font_override("font", Royal.FACE)
	title.add_theme_color_override("font_outline_color", Royal.INK)
	title.add_theme_constant_override("outline_size", 4)
	reason = _line(20, Royal.GOLD)
	_content.add_child(HSeparator.new())
	results = GridContainer.new()
	results.columns = 2
	results.add_theme_constant_override("h_separation", 36)
	results.add_theme_constant_override("v_separation", 8)
	results.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_content.add_child(results)
	_content.add_child(HSeparator.new())
	hint = _line(16, Royal.DIM)
	menu_button = Frame.primary_button(51)
	Royal.button(menu_button, true, true)
	menu_button.add_theme_font_size_override("font_size", 17)
	menu_button.pressed.connect(func() -> void: menu_requested.emit())
	_content.add_child(menu_button)
	resized.connect(_resize_title)
	_resize_title()
	hide()

func present(language: String, record: Dictionary) -> void:
	var english := language == "en"
	title.text = "GAME OVER" if english else "ИГРА ОКОНЧЕНА"
	reason.text = "Enemies destroyed the council yard" if english else "Враги разрушили вечевой двор"
	hint.text = "To play again, start a new world." if english else "Чтобы сыграть ещё раз, начните новый мир."
	menu_button.text = "Main menu" if english else "В главное меню"
	for cell: Node in results.get_children():
		results.remove_child(cell)
		cell.queue_free()
	_result("Day" if english else "День", int(record.get("day", 1)))
	if int(record.get("wave", 0)) > 0:
		_result("The village fell in wave" if english else "Деревня пала на волне", int(record.wave))
	_result("Raids repelled" if english else "Отбито набегов", int(record.get("repelled", 0)))
	_result("Raiders slain" if english else "Убито врагов", int(record.get("kills", 0)))
	if not visible:
		show()
		menu_button.grab_focus.call_deferred()

func dismiss() -> void:
	hide()

func _result(caption: String, value: int) -> void:
	for text: String in [caption, str(value)]:
		var cell := Frame.label(text, 20, Royal.BONE)
		if results.get_child_count() % 2 == 1:
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			cell.add_theme_color_override("font_color", Royal.GOLD)
		results.add_child(cell)

func _line(font_size: int, color: Color) -> Label:
	var label := Frame.label("", font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(label)
	return label

func _resize_title() -> void:
	title.add_theme_font_size_override("font_size", clampi(roundi(size.x * 0.05), 30, 64))
