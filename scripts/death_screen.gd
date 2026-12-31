extends Control
## The hero has died. The world stays in view behind the words until the player asks to return to the village.

signal return_requested

const Royal = preload("res://art/royal/royal.gd")
## Clicks of the fight that has just ended should not press the button.
const CALM_SECONDS := 1.2
## The host has not answered for this long, so the player may ask again.
const PATIENCE := 3.0
const LEAVE_SECONDS := 0.4
## Share of the height that is left free around the body in the middle.
const BODY_ROOM := 0.3

## False as soon as the hero is back, while the words still fade.
var is_open := false
var contents: VBoxContainer
var title: Label
var recovery: Label
var return_button: Button
var transition: Tween
var _room: Control
var _caption := ""
var _waiting := ""

func _ready() -> void:
	name = "DeathScreen"
	z_index = 30
	theme = Royal.theme()
	var center := Royal.cover(self, Color("201a188c"))
	contents = Royal.column(12)
	center.add_child(contents)
	title = make_label("DeathTitle", Color("e89776"), 64)
	title.add_theme_font_override("font", Royal.FACE)
	_room = Control.new()
	_room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contents.add_child(_room)
	recovery = make_label("BackpackHint", Royal.BONE, 18)
	for text: Label in [title, recovery]:
		text.add_theme_color_override("font_outline_color", Royal.INK)
		text.add_theme_constant_override("outline_size", 5)
	return_button = Button.new()
	return_button.name = "ReturnButton"
	return_button.focus_mode = Control.FOCUS_NONE
	return_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return_button.custom_minimum_size = Vector2(320, 52)
	Royal.button(return_button, true, true)
	return_button.pressed.connect(_ask)
	contents.add_child(return_button)
	resized.connect(_fit)
	_fit()
	hide()

func present(language: String, has_village: bool, leaves_backpack: bool) -> void:
	dismiss()
	is_open = true
	var english := language == "en"
	title.text = "WASTED" if english else "ПОТРАЧЕНО"
	if has_village:
		_caption = "Respawn in the village" if english else "Возродиться в деревне"
	else:
		_caption = "Respawn" if english else "Возродиться"
	_waiting = "Returning…" if english else "Возвращение…"
	recovery.text = "Your backpack will stay where you fell" if english else "Рюкзак останется на месте гибели"
	recovery.visible = leaves_backpack
	return_button.text = _caption
	return_button.disabled = true
	return_button.modulate.a = 0.0
	modulate.a = 0.0
	show()
	transition = create_tween()
	transition.tween_property(self, "modulate:a", 1.0, 0.5)
	transition.tween_interval(CALM_SECONDS - 0.5)
	transition.tween_callback(_offer)
	transition.tween_property(return_button, "modulate:a", 1.0, 0.25)

## Enter presses the button. Other keys may still be held from the fight.
func take_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
		if is_open and not return_button.disabled:
			_ask()

## The hero is back: the words fade over the village.
func leave() -> void:
	if not is_open:
		return
	is_open = false
	_stop()
	return_button.disabled = true
	transition = create_tween()
	transition.tween_property(self, "modulate:a", 0.0, LEAVE_SECONDS)
	transition.tween_callback(hide)

func dismiss() -> void:
	is_open = false
	_stop()
	hide()

func make_label(node_name: String, color: Color, font_size: int) -> Label:
	var label := Royal.label("", font_size, color)
	label.name = node_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	contents.add_child(label)
	return label

func _offer() -> void:
	return_button.text = _caption
	return_button.disabled = false

func _ask() -> void:
	_stop()
	modulate.a = 1.0
	return_button.modulate.a = 1.0
	return_button.disabled = true
	return_button.text = _waiting
	transition = create_tween()
	transition.tween_interval(PATIENCE)
	transition.tween_callback(_offer)
	return_requested.emit()

func _stop() -> void:
	if transition != null:
		transition.kill()
		transition = null

func _fit() -> void:
	title.add_theme_font_size_override("font_size", clampi(roundi(size.x * 0.062), 30, 72))
	_room.custom_minimum_size.y = size.y * BODY_ROOM
