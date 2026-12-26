extends Control
## A small picture of a key or a mouse that presses itself, so the player sees what to push.

const Royal = preload("res://art/royal/royal.gd")
const MOUSE := ["left", "right", "wheel", "wheel_drag"]
const TALL := 27.0
const TEXT_SIZE := 14
const BEAT := 1.3

var glyph := ""
var _phase := 0.0

func _init(what: String, phase := 0.0) -> void:
	glyph = what
	_phase = phase
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_vertical = SIZE_SHRINK_CENTER
	custom_minimum_size = Vector2(26, 32) if glyph in MOUSE else Vector2(
		maxf(TALL, Royal.FACE.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x + 16.0), 32)

func _process(delta: float) -> void:
	_phase = fposmod(_phase + delta / BEAT, 1.0)
	queue_redraw()

func _draw() -> void:
	# Down and up again in the first third of the beat.
	var press := sin(PI * clampf(_phase / 0.32, 0.0, 1.0))
	var lit := Royal.GOLD.lerp(Color("fff1cf"), press)
	if glyph in MOUSE:
		_draw_mouse(press, lit)
		return
	var box := Rect2(Vector2(0, 1.0 + 3.0 * press), Vector2(size.x, TALL))
	draw_style_box(Royal.flat(Color("0d0a09"), Color("0d0a09"), 0, Vector4.ZERO, 7), Rect2(Vector2(0, 5), box.size))
	draw_style_box(Royal.flat(Color("453a31").lerp(Color("8a6531"), press), lit, 1, Vector4.ZERO, 7), box)
	draw_string(Royal.FACE, box.position + Vector2(0, 19), glyph, HORIZONTAL_ALIGNMENT_CENTER, size.x, TEXT_SIZE, Royal.BONE)

func _draw_mouse(press: float, lit: Color) -> void:
	var shift := Vector2(sin(TAU * _phase) * 3.0, 0.0) if glyph == "wheel_drag" else Vector2.ZERO
	var body := Rect2(Vector2(3, 1) + shift, Vector2(20, 29))
	draw_style_box(Royal.flat(Color("2b2420"), Royal.GOLD, 1, Vector4.ZERO, 10), body)
	var middle := body.position.x + 10.0
	var split := body.position.y + 12.0
	if glyph in ["left", "right"]:
		var half := Royal.flat(Color("8a6531").lerp(Color("ffd98f"), press), Color.TRANSPARENT, 0, Vector4.ZERO, 0)
		if glyph == "left":
			half.corner_radius_top_left = 9
		else:
			half.corner_radius_top_right = 9
		draw_style_box(half, Rect2(Vector2(middle - 9.0 if glyph == "left" else middle, body.position.y + 1.0), Vector2(9, 11)))
	draw_line(Vector2(body.position.x + 1.0, split), Vector2(body.end.x - 1.0, split), Royal.GOLD, 1.0)
	draw_line(Vector2(middle, body.position.y + 1.0), Vector2(middle, split), Royal.GOLD, 1.0)
	if glyph in ["wheel", "wheel_drag"]:
		var roll := sin(TAU * _phase) * 2.0 if glyph == "wheel" else 0.0
		draw_style_box(Royal.flat(lit, Color("1b1715"), 1, Vector4.ZERO, 3), Rect2(middle - 3.0, body.position.y + 3.5 + roll, 6, 9))
