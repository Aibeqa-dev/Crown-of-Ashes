extends Control
## The window where a settlement joins a clan, and where its fighters are called later.

signal chosen(clan: String)
signal fighter_requested
signal close_requested

const Royal = preload("res://art/royal/royal.gd")
const Clans = preload("res://scripts/clans.gd")
const Items = preload("res://scripts/inventory_ui.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Rules = preload("res://scripts/raid_rules.gd")

var language := "ru"
var clan := ""
var frame_box: PanelContainer
var contents: VBoxContainer
var status: Label
var raid_line: Label
var fighters_line: Label
var hire_button: Button
var join_buttons: Dictionary[String, Button] = {}

func setup(selected_language: String) -> void:
	name = "ClanPanel"
	language = selected_language
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 11
	theme = Royal.theme()
	var shade := ColorRect.new()
	shade.color = Color("12130fc8")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame_box = PanelContainer.new()
	frame_box.add_theme_stylebox_override("panel", Royal.card(Vector4(24, 18, 24, 20)))
	center.add_child(frame_box)
	_rebuild()
	hide()

func refresh(frame: Dictionary) -> void:
	var state: Dictionary = frame.get("clan", {})
	var joined := str(state.get("id", ""))
	if joined != clan:
		clan = joined
		_rebuild()
	# Tutorial hints must not cover the join buttons, while answers to a fighter call stay on top.
	z_index = 11 if clan.is_empty() else 5
	if clan.is_empty():
		return
	var repelled := int(state.get("repelled", 0))
	var hired := int(state.get("fighters", 0))
	var limit := int(state.get("limit", 1))
	fighters_line.text = _t("Бойцов в строю: %d из %d. Отбито набегов: %d.", "Fighters: %d of %d. Raids repelled: %d.") % [hired, limit, repelled]
	var book: Dictionary = frame.get("resident_book", {})
	var materials: Dictionary = frame.get("available_materials", {})
	var affordable := true
	var price := PackedStringArray()
	for item: String in Clans.FIGHTER_COST:
		var have := int(materials.get(item, 0))
		affordable = affordable and have >= int(Clans.FIGHTER_COST[item])
		price.append("%s %d / %d" % [Items.item_name(item, language), have, Clans.FIGHTER_COST[item]])
	var full := hired >= limit
	hire_button.disabled = full or not affordable or not bool(book.get("available", false))
	hire_button.text = _t("Призвать бойца", "Call a fighter")
	if full:
		var next := Clans.FIGHTER_RENOWN.filter(func(needed: int) -> bool: return needed > repelled)
		status.text = _t("Все бойцы клана уже с вами.", "All fighters of the clan are with you.") if next.is_empty() \
			else _t("Следующий боец придёт после %d отбитых набегов.", "The next fighter joins after %d repelled raids.") % next[0]
	else:
		status.text = _t("Есть / нужно: ", "Have / need: ") + " · ".join(price)
		if not book.get("available", false):
			status.text += "\n" + _t("Бойца призывают у книги на вечевом дворе.", "Fighters are called at the ledger in the council yard.")
	raid_line.text = raid_text(frame.get("raid", {}), float(frame.get("calendar_time", 0.0)), language)

static func raid_text(raid: Dictionary, now: float, language: String) -> String:
	var english := language == "en"
	if raid.get("state") == "active":
		return ("Greycloaks are attacking!" if english else "Серые Плащи нападают!")
	if raid.get("state") != "scheduled":
		return ""
	var hours := ceili(maxf(0.0, float(raid.get("due_at", 0.0)) - now) * 24.0 / Calendar.DAY_SECONDS)
	var when := ("%d h" if english else "%d ч") % hours if hours < 24 \
		else (("%d d %d h" if english else "%d д %d ч") % [floori(hours / 24.0), hours % 24])
	if Rules.is_army(int(raid.get("day", 1))):
		return ("A Greycloak army arrives in %s of game time, %d warriors" if english else "Армия Серых Плащей через %s игрового времени, воинов: %d") % [when, int(raid.get("size", 0))]
	return ("Raid %d arrives in %s of game time, %d warriors" if english else "Набег №%d через %s игрового времени, воинов: %d") % [
		int(raid.get("wave", 1)), when, int(raid.get("size", 0))]

func _rebuild() -> void:
	for node in frame_box.get_children():
		frame_box.remove_child(node)
		node.queue_free()
	join_buttons.clear()
	contents = _column(12)
	frame_box.add_child(contents)
	var header := HBoxContainer.new()
	contents.add_child(header)
	var heading := _label(_t("Выберите клан", "Choose a clan") if clan.is_empty() else Clans.title(clan, language), 29, Royal.BONE)
	heading.add_theme_font_override("font", Royal.FACE)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	var close := Button.new()
	close.name = "Close"
	close.text = _t("Позже", "Later") if clan.is_empty() else "×"
	close.custom_minimum_size = Vector2(40, 36)
	Royal.button(close)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_requested.emit)
	if not clan.is_empty():
		Royal.close(close)
	header.add_child(close)
	if clan.is_empty():
		contents.add_child(_label(_t("Клан один на всё поселение, сменить его потом нельзя. Враг у всех кланов общий: Серые Плащи.",
			"The whole settlement shares one clan and cannot change it later. Every clan faces the same enemy: the Greycloaks."), 15, Royal.DIM))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		contents.add_child(row)
		for id: String in Clans.CLANS:
			row.add_child(_clan_card(id, true))
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	contents.add_child(row)
	row.add_child(_clan_card(clan, false))
	var side := _column(12)
	side.custom_minimum_size.x = 330
	row.add_child(side)
	raid_line = _wrapped("", 16, Color("ffd0b5"))
	side.add_child(raid_line)
	side.add_child(HSeparator.new())
	fighters_line = _wrapped("", 16, Royal.BONE)
	side.add_child(fighters_line)
	hire_button = Button.new()
	hire_button.name = "Hire"
	hire_button.custom_minimum_size.y = 42
	hire_button.focus_mode = Control.FOCUS_NONE
	Royal.button(hire_button, true)
	hire_button.pressed.connect(fighter_requested.emit)
	side.add_child(hire_button)
	status = _wrapped("", 14, Royal.DIM)
	side.add_child(status)
	side.add_child(_wrapped(_t("Боец сам защищает поселение. В режиме стратегии его можно отправить на место правой кнопкой мыши.",
		"Fighters defend the settlement on their own. In strategy mode, right-click to send one to a place."), 14, Royal.DIM))

func _clan_card(id: String, joinable: bool) -> Control:
	var record: Dictionary = Clans.CLANS[id]
	var fighter: Dictionary = Clans.FIGHTERS[id]
	var plate := PanelContainer.new()
	plate.custom_minimum_size = Vector2(276, 0)
	plate.add_theme_stylebox_override("panel", Royal.inset(Vector4(17, 16, 17, 16), Color(record.color.lightened(0.2), 0.8), 16.0))
	var stack := _column(8)
	plate.add_child(stack)
	stack.add_child(Royal.image("clan_" + str(record.crest), Vector2(84, 112)))
	if joinable:
		var title := _label(Clans.title(id, language), 22, record.color.lightened(0.45))
		title.add_theme_font_override("font", Royal.FACE)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stack.add_child(title)
	var motto := _wrapped(str(Clans.text(record, "motto", language)), 14, Royal.DIM)
	motto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(motto)
	stack.add_child(HSeparator.new())
	for perk: String in Clans.text(record, "perks", language):
		stack.add_child(_wrapped("• " + perk, 15, Royal.BONE))
	stack.add_child(HSeparator.new())
	stack.add_child(_wrapped(_t("Боец: ", "Fighter: ") + Clans.fighter_title(id, language), 15, Royal.GOLD))
	stack.add_child(_wrapped(str(Clans.text(fighter, "about", language)), 14, Royal.DIM))
	if joinable:
		var gap := Control.new()
		gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		stack.add_child(gap)
		var join := Button.new()
		join.text = _t("Вступить", "Join")
		join.custom_minimum_size.y = 40
		join.focus_mode = Control.FOCUS_NONE
		Royal.button(join, true)
		join.pressed.connect(func() -> void: chosen.emit(id))
		stack.add_child(join)
		join_buttons[id] = join
	return plate

func _wrapped(value: String, font_size: int, tint: Color) -> Label:
	var label := _label(value, font_size, tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _label(value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label

func _column(gap: int) -> VBoxContainer:
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", gap)
	return stack

func _t(ru: String, en: String) -> String:
	return ru if language == "ru" else en
