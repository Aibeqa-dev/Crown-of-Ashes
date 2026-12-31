extends Control
## The last screen of a world, after a defeat or a victory: how long the village held out, what every hero did and whom it lost.
## After a victory it also offers to play on.

signal menu_requested
signal play_on_requested

const Royal = preload("res://art/royal/royal.gd")
const Frame = preload("res://scripts/launch_menu.gd")
const COLUMNS := [["kills", "Убито", "Slain"], ["built", "Построек", "Buildings"], ["walls", "Стен", "Walls"],
	["saved", "Спасено", "Saved"], ["fell", "Гибелей", "Deaths"]]
const WIDTH := 760.0
const ROWS_IN_VIEW := 5
const ROW_HEIGHT := 29.0
const NAMES_IN_VIEW := 12
## Clicks of the fight that has just ended should not choose anything.
const CALM_SECONDS := 1.5
const VICTORY_TINT := Color("f2cf7a")
const DEFEAT_TINT := Color("e89776")

var title: Label
var reason: Label
var results: GridContainer
var table: GridContainer
var lost: Label
var hint: Label
var play_on_button: Button
var menu_button: Button
var _scroll: ScrollContainer
var _content: VBoxContainer
var _shown := []

func _ready() -> void:
	name = "GameOverScreen"
	z_index = 40
	theme = Royal.theme()
	var center := Royal.cover(self, Color("140f0eee"))
	_content = VBoxContainer.new()
	_content.custom_minimum_size.x = WIDTH
	_content.add_theme_constant_override("separation", 10)
	center.add_child(_content)
	title = _line(64, DEFEAT_TINT)
	title.add_theme_font_override("font", Royal.FACE)
	title.add_theme_color_override("font_outline_color", Royal.INK)
	title.add_theme_constant_override("outline_size", 4)
	reason = _line(20, Royal.GOLD)
	_content.add_child(HSeparator.new())
	results = _grid(4, 26)
	results.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_content.add_child(results)
	_content.add_child(HSeparator.new())
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.add_child(_scroll)
	table = _grid(COLUMNS.size() + 1, 18)
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(table)
	lost = _line(17, Royal.BONE)
	_content.add_child(HSeparator.new())
	hint = _line(16, Royal.DIM)
	for text: Label in [lost, hint]:
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	play_on_button = _button(true)
	play_on_button.pressed.connect(func() -> void: play_on_requested.emit())
	menu_button = _button(false)
	menu_button.pressed.connect(func() -> void: menu_requested.emit())
	resized.connect(_resize_title)
	_resize_title()
	hide()

## `own_id` is the hero whose row stands out.
func present(language: String, record: Dictionary, own_id := "", victory := false) -> void:
	var shown := [language, record, own_id, victory]
	if visible and _shown == shown:
		return
	_shown = shown.duplicate(true)
	var english := language == "en"
	title.add_theme_color_override("font_color", VICTORY_TINT if victory else DEFEAT_TINT)
	menu_button.text = "Main menu" if english else "В главное меню"
	play_on_button.visible = victory
	if victory:
		title.text = "VICTORY" if english else "ПОБЕДА"
		reason.text = "The village stood through the great assault" if english else "Деревня выстояла в большом штурме"
		hint.text = "You may play on without an end: the raids will keep growing stronger." if english \
			else "Можно играть дальше без конца: набеги будут становиться всё сильнее."
		play_on_button.text = "Play on without an end" if english else "Играть дальше без конца"
	else:
		title.text = "GAME OVER" if english else "ИГРА ОКОНЧЕНА"
		reason.text = "Enemies destroyed the council yard" if english else "Враги разрушили вечевой двор"
		if record.get("won", false):
			reason.text += ", but the great assault was beaten" if english else ", но большой штурм деревня отбила"
		hint.text = "To play again, start a new world." if english else "Чтобы сыграть ещё раз, начните новый мир."
	_clear(results)
	_result("Day" if english else "День", int(record.get("day", 1)))
	if int(record.get("wave", 0)) > 0:
		_result(("Wave" if english else "Волна") if victory else ("The village fell in wave" if english else "Деревня пала на волне"), int(record.wave))
	_result("Raids repelled" if english else "Отбито набегов", int(record.get("repelled", 0)))
	_result("Raiders slain" if english else "Убито в набегах", int(record.get("kills", 0)))
	_show_deeds(record.get("results", {}), own_id, english)
	if not visible:
		show()
		if victory:
			_wait_for_calm()
		else:
			menu_button.grab_focus.call_deferred()

## Somebody else has let the world go on. This player reads as long as they like.
func let_go_on(language: String) -> void:
	hint.text = "The game goes on." if language == "en" else "Игра уже продолжается."
	play_on_button.text = "Back to the village" if language == "en" else "Вернуться в деревню"

func dismiss() -> void:
	hide()

func _wait_for_calm() -> void:
	for button: Button in [play_on_button, menu_button]:
		button.disabled = true
	await get_tree().create_timer(CALM_SECONDS).timeout
	for button: Button in [play_on_button, menu_button]:
		button.disabled = false

func _show_deeds(deeds: Dictionary, own_id: String, english: bool) -> void:
	_clear(table)
	# Worlds that ended before the deeds were counted have none.
	_scroll.visible = not deeds.is_empty()
	lost.visible = _scroll.visible
	if deeds.is_empty():
		return
	_cell("", Royal.DIM, 0)
	for column: Array in COLUMNS:
		_cell(column[2 if english else 1], Royal.DIM, 1, 16)
	var best := {}
	for hero: Dictionary in deeds.heroes:
		for column: Array in COLUMNS:
			best[column[0]] = maxi(int(best.get(column[0], 0)), int(hero[column[0]]))
	for hero: Dictionary in deeds.heroes:
		_cell(str(hero.name), Royal.GOLD if hero.id == own_id else Royal.BONE, 0)
		for column: Array in COLUMNS:
			var count := int(hero[column[0]])
			var leads: bool = deeds.heroes.size() > 1 and column[0] != "fell" and count > 0 and count == int(best[column[0]])
			_cell(str(count), VICTORY_TINT if leads else Royal.BONE, 1)
	_cell("Residents and traps" if english else "Жители и ловушки", Royal.DIM, 0)
	for column: Array in COLUMNS:
		_cell(str(int(deeds.village[column[0]])) if column[0] in ["kills", "built", "walls"] else "", Royal.DIM, 1)
	_scroll.custom_minimum_size.y = ROW_HEIGHT * minf(deeds.heroes.size() + 2, ROWS_IN_VIEW + 1)
	var names: Array = deeds.lost.slice(-NAMES_IN_VIEW)
	if int(deeds.lost_count) == 0:
		lost.text = "Nobody of the residents was lost" if english else "Все жители уцелели"
	else:
		lost.text = ("Lost: " if english else "Потеряли: ") + ", ".join(names)
		if int(deeds.lost_count) > names.size():
			lost.text += (" and %d more" if english else " и ещё %d") % (int(deeds.lost_count) - names.size())
	if int(deeds.since) > 1:
		lost.text += "\n" + ("The deeds of heroes are counted from day %d" if english else "Дела героев считаются с %d-го дня") % int(deeds.since)

func _result(caption: String, value: int) -> void:
	for text: String in [caption, str(value)]:
		var cell := Royal.label(text, 19, Royal.BONE)
		if results.get_child_count() % 2 == 1:
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			cell.add_theme_color_override("font_color", Royal.GOLD)
		results.add_child(cell)

func _cell(text: String, tint: Color, column: int, font_size := 18) -> void:
	var cell := Royal.label(text, font_size, tint)
	if column == 0:
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	else:
		cell.custom_minimum_size.x = 84.0
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	table.add_child(cell)

func _clear(grid: GridContainer) -> void:
	for cell: Node in grid.get_children():
		grid.remove_child(cell)
		cell.queue_free()

func _grid(columns: int, gap: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", gap)
	grid.add_theme_constant_override("v_separation", 4)
	return grid

func _button(primary: bool) -> Button:
	var button := Frame.primary_button(48)
	Royal.button(button, primary, true)
	button.add_theme_font_size_override("font_size", 17)
	_content.add_child(button)
	return button

func _line(font_size: int, color: Color) -> Label:
	var label := Royal.label("", font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(label)
	return label

func _resize_title() -> void:
	title.add_theme_font_size_override("font_size", clampi(roundi(size.x * 0.045), 30, 64))
