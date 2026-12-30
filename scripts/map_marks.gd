extends RefCounted
## The marks of the map. The map and its legend draw them with the same code, so both always look alike.

const Sites = preload("res://scripts/expedition_sites.gd")
const Places = preload("res://scripts/rare_places.gd")
const Village = preload("res://scripts/lost_village.gd")
const Elshibek = preload("res://scripts/elshibek.gd")
const MapEvents = preload("res://scripts/map_events.gd")
const InventoryUI = preload("res://scripts/inventory_ui.gd")
const TAKEN := Color("a3a79d")
const GUARDED := Color("e18d74")
const FREE := Color("f6d291")
const LAND := Color("6f7048")
const WATER_INK := Color("16222c")
const DAM_TINTS := {"ruin": TAKEN, "filling": Color("79c7ff"), "ready": Color("ffdc91"), "flood": Color("ff8a70")}

## One mark in the legend. The painter gets the canvas and the middle of the mark.
class Sample extends Control:
	var painter: Callable

	func _init(paint: Callable) -> void:
		painter = paint
		custom_minimum_size = Vector2(26, 24)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		# A piece of land under the mark: its dark rim would be lost on the dark window.
		draw_style_box(_land(), Rect2(Vector2.ZERO, size))
		painter.call(self, (size * 0.5).round())

	static func _land() -> StyleBoxFlat:
		var land := StyleBoxFlat.new()
		land.bg_color = LAND
		land.set_corner_radius_all(5)
		return land

static func hero(canvas: CanvasItem, at: Vector2) -> void:
	canvas.draw_arc(at, 7.0, 0.0, TAU, 16, Color("282a1d"), 2.4, true)
	canvas.draw_arc(at, 5.6, 0.0, TAU, 16, Color("faefc8"), 1.8, true)

static func friend_tint(fallen: bool) -> Color:
	return Color("ff8a70") if fallen else Color("79c7ff")

static func friend(canvas: CanvasItem, at: Vector2, fallen: bool) -> void:
	canvas.draw_circle(at, 6.5, WATER_INK, true, -1.0, true)
	canvas.draw_circle(at, 4.8, friend_tint(fallen), true, -1.0, true)
	canvas.draw_circle(at, 1.7, WATER_INK, true, -1.0, true)

static func resident(canvas: CanvasItem, at: Vector2) -> void:
	canvas.draw_rect(Rect2(at - Vector2(4, 4), Vector2(8, 8)), Color("252820"))
	canvas.draw_rect(Rect2(at - Vector2(2.5, 2.5), Vector2(5, 5)), Color("9de0dc"))

static func warning(canvas: CanvasItem, at: Vector2) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -7), at + Vector2(-6, 4), at + Vector2(6, 4)]), Color("ed9d72"))
	canvas.draw_line(at + Vector2(0, -3), at + Vector2(0, 1), Color("4a302a"), 1.4)

static func site(canvas: CanvasItem, at: Vector2, kind: String, opened: bool) -> void:
	canvas.draw_circle(at, 6.5, Color("262322"))
	canvas.draw_string(ThemeDB.fallback_font, at + Vector2(-5, 3.7), Sites.MARKERS[kind], HORIZONTAL_ALIGNMENT_CENTER, 10, 10,
		TAKEN if opened else Color("ffdc91"))

static func camp(canvas: CanvasItem, at: Vector2, guarded: bool, opened: bool) -> void:
	var tint := TAKEN if opened else (GUARDED if guarded else FREE)
	canvas.draw_circle(at, 6.5, Color("2c211c"))
	canvas.draw_line(at + Vector2(-3.5, -3.5), at + Vector2(3.5, 3.5), tint, 2.0, true)
	canvas.draw_line(at + Vector2(3.5, -3.5), at + Vector2(-3.5, 3.5), tint, 2.0, true)

static func captives(canvas: CanvasItem, at: Vector2, guarded: bool) -> void:
	var outline := PackedVector2Array([at + Vector2.UP * 7.0, at + Vector2.RIGHT * 7.0, at + Vector2.DOWN * 7.0, at + Vector2.LEFT * 7.0])
	var tint := GUARDED if guarded else FREE
	canvas.draw_colored_polygon(outline, Color("2c211c"))
	outline.append(outline[0])
	canvas.draw_polyline(outline, tint, 1.5, true)
	canvas.draw_line(at + Vector2(-1.5, -2.0), at + Vector2(-1.5, 2.0), tint)
	canvas.draw_line(at + Vector2(1.5, -2.0), at + Vector2(1.5, 2.0), tint)

## A rare place is a question mark until somebody has seen it, then a letter, and grey when its treasure is taken.
static func place(canvas: CanvasItem, at: Vector2, kind: String, taken: bool, language: String, font: Font) -> void:
	_seal(canvas, at, "?" if kind.is_empty() else Places.text(kind, "letter", language), TAKEN if taken else Color("ffd35c"), font)

## The abandoned village is red while barbarians hold it and green when it is a post of the heroes.
static func village(canvas: CanvasItem, at: Vector2, seen: bool, held: bool, language: String, font: Font) -> void:
	var tint := Color("ffd35c") if not seen else Color("a5e08a") if held else Color("f08a70")
	_seal(canvas, at, Village.text(Village.LETTER, language) if seen else "?", tint, font)

## The camp of Elshibek is red like his coat, and grey while he sits and rests.
static func loner(canvas: CanvasItem, at: Vector2, on_feet: bool, language: String, font: Font) -> void:
	_seal(canvas, at, Elshibek.text(Elshibek.LETTER, language), Color("ff5a4a") if on_feet else TAKEN, font)

static func _seal(canvas: CanvasItem, at: Vector2, letter: String, tint: Color, font: Font) -> void:
	var rim := PackedVector2Array()
	for corner in 7:
		rim.append(at + Vector2.UP.rotated(TAU * corner / 6.0) * 10.0)
	canvas.draw_colored_polygon(rim.slice(0, 6), Color("2a1d12"))
	canvas.draw_polyline(rim, tint, 1.8, true)
	var width := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	canvas.draw_string(font, at + Vector2(-width * 0.5, 4.6), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, tint)

static func event(canvas: CanvasItem, at: Vector2, kind: String) -> void:
	var tint := Color("ffcf5c")
	canvas.draw_circle(at, 10.5, Color("2a1712"), true, -1.0, true)
	canvas.draw_arc(at, 9.0, 0.0, TAU, 24, tint, 1.8, true)
	match kind:
		"caravan":
			canvas.draw_arc(at, 4.6, 0.0, TAU, 16, tint, 1.6, true)
			for turn in 3:
				var spoke := Vector2.from_angle(PI * turn / 3.0) * 4.6
				canvas.draw_line(at - spoke, at + spoke, tint, 1.2, true)
		"trader":
			canvas.draw_line(at + Vector2(-5, 0), at + Vector2(5, 0), tint, 3.4)
			canvas.draw_line(at + Vector2(0, -5), at + Vector2(0, 5), tint, 3.4)
		"refugees":
			for side: float in [-3.2, 3.2]:
				canvas.draw_circle(at + Vector2(side, -2.6), 2.0, tint, true, -1.0, true)
				canvas.draw_line(at + Vector2(side, 0.6), at + Vector2(side, 5.0), tint, 3.4)
		"wolves":
			canvas.draw_circle(at + Vector2(0, 2.4), 2.9, tint, true, -1.0, true)
			for toe: Vector2 in [Vector2(-4.2, -0.8), Vector2(-1.6, -3.9), Vector2(1.6, -3.9), Vector2(4.2, -0.8)]:
				canvas.draw_circle(at + toe, 1.5, tint, true, -1.0, true)

static func bridge(canvas: CanvasItem, at: Vector2, along: Vector2, whole: bool) -> void:
	for side: float in [-1.0, 1.0]:
		var offset := along.orthogonal() * side * 2.6
		canvas.draw_line(at - along * 7.0 + offset, at + along * 7.0 + offset, WATER_INK, 4.0)
		if whole:
			canvas.draw_line(at - along * 6.0 + offset, at + along * 6.0 + offset, Color("e2c08c"), 2.0)
		else:
			for end: float in [-1.0, 1.0]:
				canvas.draw_line(at + along * 6.0 * end + offset, at + along * 3.0 * end + offset, Color("ff8a70"), 2.0)

static func ford(canvas: CanvasItem, at: Vector2, along: Vector2) -> void:
	for step: float in [-1.0, 0.0, 1.0]:
		canvas.draw_circle(at + along * step * 5.0, 2.6, WATER_INK)
		canvas.draw_circle(at + along * step * 5.0, 1.6, Color("d9ecf2"))

static func dam(canvas: CanvasItem, at: Vector2, along: Vector2, state: String) -> void:
	canvas.draw_line(at - along * 7.0, at + along * 7.0, WATER_INK, 7.0)
	canvas.draw_line(at - along * 5.5, at + along * 5.5, DAM_TINTS.get(state, TAKEN), 3.6)

static func raid_way(canvas: CanvasItem, tip: Vector2, ahead: Vector2) -> void:
	var side := ahead.orthogonal()
	var arrow := PackedVector2Array([tip, tip - ahead * 9.0 + side * 8.0, tip - ahead * 9.0 + side * 3.0, tip - ahead * 20.0 + side * 3.0,
		tip - ahead * 20.0 - side * 3.0, tip - ahead * 9.0 - side * 3.0, tip - ahead * 9.0 - side * 8.0])
	canvas.draw_colored_polygon(arrow, Color("ff6a45"))
	arrow.append(arrow[0])
	canvas.draw_polyline(arrow, Color("2c100a"), 1.6, true)

## Only for the legend: on the map the shader map_land.gdshader paints the ore, with the same colour.
static func iron(canvas: CanvasItem, at: Vector2) -> void:
	for stone: Vector3 in [Vector3(-4, 2, 4.6), Vector3(4, 3, 3.8), Vector3(1, -4, 4.2)]:
		var middle := at + Vector2(stone.x, stone.y)
		canvas.draw_circle(middle, stone.z, Color("241c14"), true, -1.0, true)
		canvas.draw_circle(middle, stone.z - 1.1, Color(0.74, 0.34, 0.16), true, -1.0, true)

## The rows of the legend: the painters of the marks and the name that stands after them.
static func legend(language: String, font: Font) -> Array[Array]:
	var ru := language == "ru"
	var place_mark := func(kind: String, taken := false) -> Callable:
		return func(canvas: CanvasItem, at: Vector2) -> void: place(canvas, at, kind, taken, language, font)
	var village_mark := func(held: bool) -> Callable:
		return func(canvas: CanvasItem, at: Vector2) -> void: village(canvas, at, true, held, language, font)
	var across := Vector2.RIGHT
	var people: Array = [
		[[hero], "Вы" if ru else "You"],
		[[friend.bind(false)], "Друг" if ru else "Friend"],
		[[friend.bind(true)], "Друг упал" if ru else "Fallen friend"],
		[[resident], "Житель" if ru else "Resident"],
		[[captives.bind(true)], "Пленный" if ru else "Captive"],
		[[camp.bind(true, false)], "Лагерь Серых Плащей с сундуком" if ru else "Greycloak camp with a chest"],
		[[func(canvas: CanvasItem, at: Vector2) -> void: loner(canvas, at, true, language, font)], Elshibek.text(Elshibek.CAMP_TITLE, language)],
		[[func(canvas: CanvasItem, at: Vector2) -> void: raid_way(canvas, at + across * 10.0, across)], "Путь Серых Плащей" if ru else "Greycloak raid route"],
		[[warning], "Опасность" if ru else "Danger"],
		[[event.bind("caravan")], MapEvents.title("caravan", language)],
		[[event.bind("trader")], MapEvents.title("trader", language)],
		[[event.bind("refugees")], "Беженцы" if ru else "Refugees"],
		[[event.bind("wolves")], MapEvents.title("wolves", language)],
		[[iron], InventoryUI.item_name("iron_ore", language)],
		[[site.bind("ruins", false)], Sites.TITLES.ruins[0 if ru else 1]],
		[[site.bind("old_camp", false)], Sites.TITLES.old_camp[0 if ru else 1]],
	]
	var land: Array = [
		[[place_mark.call("smithy")], Places.text("smithy", "title", language)],
		[[place_mark.call("mine")], Places.text("mine", "title", language)],
		[[place_mark.call("shrine")], Places.text("shrine", "title", language)],
		[[place_mark.call("den")], Places.text("den", "title", language)],
		[[village_mark.call(false)], Village.text(Village.TITLE, language)],
		[[village_mark.call(true)], Village.text(Village.POST_TITLE, language)],
		[[place_mark.call("")], "Ещё не найдено" if ru else "Not found yet"],
		[[place_mark.call("smithy", true), camp.bind(false, true)], "Добыча взята" if ru else "Treasure taken"],
		[[bridge.bind(across, true)], "Мост" if ru else "Bridge"],
		[[bridge.bind(across, false)], "Мост сломан" if ru else "Broken bridge"],
		[[ford.bind(across)], "Брод" if ru else "Ford"],
		[[dam.bind(across, "ruin")], "Плотина" if ru else "Dam"],
		[[dam.bind(across, "ready")], "Плотина полна" if ru else "Full dam"],
	]
	return [people, land]
