extends Control

const Royal = preload("res://art/royal/royal.gd")

var contents: VBoxContainer
var title: Label
var destination: Label
var recovery: Label
var transition: Tween

func _ready() -> void:
	name = "DeathScreen"
	z_index = 30
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color("201a18eb")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	contents = VBoxContainer.new()
	contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contents.add_theme_constant_override("separation", 12)
	center.add_child(contents)
	var rule := ColorRect.new()
	rule.color = Royal.EDGE
	rule.custom_minimum_size = Vector2(110, 2)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contents.add_child(rule)
	title = make_label("DeathTitle", Color("e89776"), 64)
	title.add_theme_font_override("font", Royal.FACE)
	title.add_theme_color_override("font_outline_color", Royal.INK)
	title.add_theme_constant_override("outline_size", 4)
	destination = make_label("RespawnDestination", Royal.GOLD, 21)
	recovery = make_label("BackpackHint", Royal.DIM, 17)
	resized.connect(_resize_title)
	_resize_title()
	hide()

func present(language: String, has_village: bool, dropped_backpack: bool) -> void:
	dismiss()
	var english := language == "en"
	title.text = "WASTED" if english else "ПОТРАЧЕНО"
	if has_village:
		destination.text = "Returning to the village" if english else "Возвращение в деревню"
	else:
		destination.text = "Respawning" if english else "Возрождение"
	recovery.text = "Your backpack is where you fell" if english else "Рюкзак остался на месте гибели"
	recovery.visible = dropped_backpack
	modulate.a = 1.0
	contents.modulate.a = 0.0
	show()
	transition = create_tween()
	transition.tween_property(contents, "modulate:a", 1.0, 0.22)
	transition.tween_interval(1.95)
	transition.tween_property(self, "modulate:a", 0.0, 0.52)
	transition.tween_callback(hide)

func dismiss() -> void:
	if transition != null:
		transition.kill()
		transition = null
	hide()

func make_label(node_name: String, color: Color, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contents.add_child(label)
	return label

func _resize_title() -> void:
	title.add_theme_font_size_override("font_size", clampi(roundi(size.x * 0.062), 30, 72))
