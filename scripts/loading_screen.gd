extends Control
## The picture that is seen while a world opens. The game cannot draw between the large steps of the opening,
## so the bar is a canvas item of its own that moves at once, without waiting for the next frame.

const Royal = preload("res://art/royal/royal.gd")
const PANORAMA = preload("res://art/royal/citadel.png")
const BAR := Vector2(420.0, 6.0)
const BOTTOM := 96.0
const FADE := 0.35

var _title: Label
var _groove: Control
var _fill: RID
var _tween: Tween

func setup() -> void:
	name = "LoadingScreen"
	theme = Royal.theme()
	mouse_filter = MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var picture := TextureRect.new()
	picture.texture = PANORAMA
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.modulate = Color(0.42, 0.42, 0.45)
	picture.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(picture)
	picture.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_title = Royal.label("", 27, Royal.BONE)
	_title.add_theme_font_override("font", Royal.FACE)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_title)
	_title.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_title.offset_top = -BOTTOM - 58.0
	_title.offset_bottom = -BOTTOM - 14.0
	_groove = ColorRect.new()
	_groove.color = Color(0.0, 0.0, 0.0, 0.55)
	_groove.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_groove)
	_groove.set_anchors_preset(PRESET_CENTER_BOTTOM)
	_groove.offset_left = -BAR.x * 0.5
	_groove.offset_right = BAR.x * 0.5
	_groove.offset_top = -BOTTOM
	_groove.offset_bottom = -BOTTOM + BAR.y
	_fill = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(_fill, _groove.get_canvas_item())
	RenderingServer.canvas_item_add_rect(_fill, Rect2(Vector2.ZERO, BAR), Royal.GOLD)
	hide()

func present(text: String) -> void:
	if _tween != null:
		_tween.kill()
	_title.text = text
	modulate.a = 1.0
	if not visible:
		set_progress(0.0)
	show()

## share: from 0 to 1.
func set_progress(share: float) -> void:
	RenderingServer.canvas_item_set_transform(_fill, Transform2D(0.0, Vector2(clampf(share, 0.0, 1.0), 1.0), 0.0, Vector2.ZERO))

## Moves the bar in the middle of a long step. The half-built world must not be drawn yet.
func advance(share: float) -> void:
	set_progress(share)
	if not visible or DisplayServer.get_name() == "headless" or not RenderingServer.render_loop_enabled:
		return
	var screen := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_disable_3d(screen, true)
	RenderingServer.force_draw()
	RenderingServer.viewport_set_disable_3d(screen, get_viewport().disable_3d)

func dismiss() -> void:
	if not visible or (_tween != null and _tween.is_running()):
		return
	set_progress(1.0)
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, FADE)
	_tween.tween_callback(hide)

## Nothing behind the screen hears the keys.
func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and (_tween == null or not _tween.is_running()):
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _fill.is_valid():
		RenderingServer.free_rid(_fill)
