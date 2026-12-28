extends PanelContainer
## Where the wind blows on the screen and how strong it is. A felled tree falls the way the arrow points.

const Royal = preload("res://art/royal/royal.gd")
const Wind = preload("res://scripts/wind.gd")
const FRESH := 0.3
const GALE := 0.55
const LEVELS := {
	"calm": ["Штиль", "Calm"], "light": ["Слабый ветер", "Light wind"],
	"fresh": ["Сильный ветер", "Strong wind"], "gale": ["Буря", "Gale"],
}
const TINTS := {"calm": Royal.DIM, "light": Royal.BONE, "fresh": Royal.GOLD, "gale": Color("f0a184")}

class Dial extends Control:
	var way := Vector2.ZERO
	var tint := Royal.BONE

	func _draw() -> void:
		var middle := size * 0.5
		draw_circle(middle, 17.0, Color("0d0a09c4"), true, -1.0, true)
		draw_circle(middle, 17.0, Color("c39f6985"), false, 1.0, true)
		if way == Vector2.ZERO:
			draw_circle(middle, 3.0, tint, true, -1.0, true)
			return
		var side := way.orthogonal()
		draw_line(middle - way * 12.0, middle + way * 3.0, tint, 3.5, true)
		draw_colored_polygon(PackedVector2Array([middle + way * 14.0, middle + way * 1.0 + side * 8.0, middle + way * 1.0 - side * 8.0]), tint)

var language := "ru"
var level := ""
var dial: Dial
var caption: Label

func setup(selected_language: String) -> void:
	language = selected_language
	name = "Wind"
	add_theme_stylebox_override("panel", Royal.card(Vector4(10, 8, 14, 8)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	add_child(row)
	dial = Dial.new()
	dial.custom_minimum_size = Vector2(36, 36)
	row.add_child(dial)
	caption = Label.new()
	caption.add_theme_font_size_override("font_size", 16)
	row.add_child(caption)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for control: Control in find_children("*", "Control", true, false):
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_wind(Vector2.ZERO, Vector2.ZERO)

## The steady wind over the map, and the same direction as the camera sees it, with y pointing down.
func show_wind(wind: Vector2, on_screen: Vector2) -> void:
	var now := level_of(wind)
	if now != level:
		level = now
		caption.text = LEVELS[now][0 if language == "ru" else 1]
		caption.add_theme_color_override("font_color", TINTS[now])
		dial.tint = TINTS[now]
		dial.queue_redraw()
	var way := Vector2.ZERO if now == "calm" else on_screen.normalized()
	if not way.is_equal_approx(dial.way):
		dial.way = way
		dial.queue_redraw()

static func level_of(wind: Vector2) -> String:
	if not Wind.leans(wind):
		return "calm"
	var power := wind.length()
	return "light" if power < FRESH else "fresh" if power < GALE else "gale"
