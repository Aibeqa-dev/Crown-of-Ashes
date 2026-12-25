extends PanelContainer
## The season under the clock, and the winter stores of the settlement from autumn to spring.

const Royal = preload("res://art/royal/royal.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const WIDTH := 279.0
const SHORT := Color("f0a184")
const ENOUGH := Color("b9cf9c")
const NAMES := {
	"spring": ["Весна", "Spring"], "summer": ["Лето", "Summer"], "autumn": ["Осень", "Autumn"], "winter": ["Зима", "Winter"],
}

var language := "ru"
var season_icon: TextureRect
var title: Label
var countdown: Label
var stores: HBoxContainer
var firewood: Label
var food: Label
var trouble: Label
var shown_season := ""

func setup(selected_language: String) -> void:
	language = selected_language
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = WIDTH
	add_theme_stylebox_override("panel", Royal.flat(Royal.INK, Royal.EDGE, 1, Vector4(11, 7, 11, 7)))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	add_child(stack)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	stack.add_child(row)
	season_icon = Royal.image("season_spring", Vector2(26, 26))
	row.add_child(season_icon)
	title = _label(16, Royal.BONE)
	title.add_theme_font_override("font", Royal.FACE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	countdown = _label(14, Royal.DIM)
	row.add_child(countdown)
	stores = HBoxContainer.new()
	stores.add_theme_constant_override("separation", 7)
	stack.add_child(stores)
	stores.add_child(Royal.image("firewood", Vector2(22, 22)))
	firewood = _label(14, Royal.BONE)
	firewood.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stores.add_child(firewood)
	food = _label(14, Royal.BONE)
	stores.add_child(food)
	trouble = _label(14, SHORT)
	stack.add_child(trouble)
	for control: Control in find_children("*", "Control", true, false):
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE

func refresh(frame: Dictionary) -> void:
	var elapsed := float(frame.get("calendar_time", 0.0))
	var season := Calendar.season(elapsed)
	var winter: Dictionary = frame.get("winter", {})
	if season != shown_season:
		shown_season = season
		season_icon.texture = Royal.icon("season_" + season)
		title.text = _t(NAMES[season][0], NAMES[season][1])
	var left := Calendar.season_left(elapsed) if season == "winter" else Calendar.until_winter(elapsed)
	countdown.text = (_t("ещё %s", "%s left") if season == "winter" else _t("до зимы %s", "winter in %s")) % duration(left, language)
	stores.visible = prepares(season, winter)
	if stores.visible:
		_show_stock(firewood, _t("Дрова", "Firewood"), int(winter.firewood), int(winter.firewood_need))
		_show_stock(food, _t("Еда", "Food"), int(winter.food), int(winter.food_need))
	var complaints := PackedStringArray()
	if winter.get("cold", false):
		complaints.append(_t("Жители мёрзнут: нет дров", "Residents are freezing: no firewood"))
	if winter.get("hungry", false):
		complaints.append(_t("Жители голодают: нет еды", "Residents are starving: no food"))
	trouble.text = "\n".join(complaints)
	trouble.visible = not complaints.is_empty()
	reset_size()

## The stores matter from autumn on, and only to those who have someone to feed.
static func prepares(season: String, winter: Dictionary) -> bool:
	if season not in ["autumn", "winter"] or (season == "winter" and winter.get("mild", false)):
		return false
	return int(winter.get("firewood_need", 0)) + int(winter.get("food_need", 0)) > 0

static func duration(seconds: float, language: String) -> String:
	var hours := ceili(seconds * 24.0 / Calendar.DAY_SECONDS)
	var parts := PackedStringArray()
	if hours >= 24:
		parts.append(("%d дн." if language == "ru" else "%d d") % (hours / 24))
	if hours % 24 > 0 or parts.is_empty():
		parts.append(("%d ч." if language == "ru" else "%d h") % (hours % 24))
	return " ".join(parts)

func _show_stock(label: Label, caption: String, have: int, need: int) -> void:
	label.text = "%s %d / %d" % [caption, have, need]
	label.add_theme_color_override("font_color", ENOUGH if have >= need else SHORT)

func _label(size: int, tint: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	return label

func _t(russian: String, english: String) -> String:
	return russian if language == "ru" else english
