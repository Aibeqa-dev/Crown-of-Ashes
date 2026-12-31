extends VBoxContainer
## The inventory owns this page. No game state or recipe lists are copied to the client.
signal closed

const Items = preload("res://scripts/inventory_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Resources = preload("res://scripts/resource_rules.gd")
const Wildlife = preload("res://scripts/wildlife_catalog.gd")
const Places = preload("res://scripts/rare_places.gd")
const Sites = preload("res://scripts/expedition_sites.gd")
const Raids = preload("res://scripts/raid_rules.gd")
const Camps = preload("res://scripts/rescue_system.gd")
const Events = preload("res://scripts/map_events.gd")
const Work = preload("res://scripts/station_work.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Clans = preload("res://scripts/clans.gd")
const Icons = preload("res://art/item_icons.gd")
const Royal = preload("res://art/royal/royal.gd")

const TERRAIN := {
	"forest": ["лес", "forest"], "plain": ["равнина", "plains"],
	"hill": ["холмы", "hills"], "swamp": ["болото", "marsh"],
}
const ANIMALS := {
	"pig": ["Дикая свинья", "Wild pig"], "chicken": ["Дикая курица", "Wild chicken"],
	"deer": ["Олень", "Deer"], "wolf": ["Волк", "Wolf"], "bear": ["Медведь", "Bear"],
}

var language: String
var clan: String
var name_for: Callable
var search := LineEdit.new()
var index := ItemList.new()
var title := Label.new()
var detail := RichTextLabel.new()
var previous := Button.new()
var history: Array[String] = []
var current := ""
var sorted_items := Items.STORABLE.duplicate()
var search_terms := {}
var _listed_query := ""
var _rows: Dictionary[String, int] = {}

func setup(locale: String, lookup: Callable) -> void:
	language = locale
	name_for = lookup
	sorted_items.sort_custom(func(a: String, b: String) -> bool: return _item(a).naturalnocasecmp_to(_item(b)) < 0)
	for item: String in sorted_items:
		var terms := PackedStringArray([_item(item)])
		for station in Pack.recipe_stations(item):
			terms.append(_building(station))
		if item.begins_with("iron_"):
			terms.append(_t("железо железный железная железные", "iron"))
		elif item.begins_with("leather_"):
			terms.append(_t("кожа кожаный кожаная кожаные", "leather"))
		elif item.begins_with("stone_") or Items.base_item(item) in ["axe", "pickaxe"]:
			terms.append(_t("камень каменный каменная", "stone"))
		if item == "seeds":
			terms.append(_t("семена", "seed"))
		search_terms[item] = " ".join(terms).to_lower().replace("ё", "е")
	add_theme_constant_override("separation", 12)
	var header := HBoxContainer.new()
	add_child(header)
	var heading := Royal.label(_t("Книга ремёсел", "Crafting handbook"), 29, Royal.GOLD)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(heading)
	previous.text = _t("Назад", "Back")
	Royal.button(previous)
	previous.pressed.connect(_back)
	header.add_child(previous)
	var leave := Button.new()
	leave.text = _t("В инвентарь  ·  Esc", "Inventory  ·  Esc")
	Royal.button(leave, true)
	leave.pressed.connect(func() -> void: closed.emit())
	header.add_child(leave)
	add_child(HSeparator.new())
	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 22)
	add_child(body)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 327
	body.add_child(list)
	search.placeholder_text = _t("Предмет или мастерская", "Item or workshop")
	search.clear_button_enabled = true
	search.text_changed.connect(_filter)
	list.add_child(search)
	index.size_flags_vertical = SIZE_EXPAND_FILL
	index.fixed_icon_size = Vector2i(32, 32)
	index.add_theme_stylebox_override("panel", Royal.inset(Vector4(6, 6, 6, 6)))
	index.add_theme_color_override("font_color", Royal.BONE)
	index.add_theme_constant_override("v_separation", 6)
	index.item_selected.connect(func(i: int) -> void: _show_item(index.get_item_metadata(i)))
	list.add_child(index)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 12)
	body.add_child(page)
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Royal.BONE)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(title)
	detail.size_flags_vertical = SIZE_EXPAND_FILL
	detail.bbcode_enabled = true
	detail.add_theme_font_size_override("normal_font_size", 17)
	detail.add_theme_constant_override("line_separation", 6)
	detail.add_theme_color_override("default_color", Royal.BONE)
	detail.meta_clicked.connect(_follow)
	page.add_child(detail)
	var hint := Label.new()
	hint.text = _t("Нажмите на подчёркнутый предмет, чтобы узнать, где его взять.", "Select an underlined item to see how to obtain it.")
	hint.add_theme_color_override("font_color", Royal.DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(hint)

func open(item: String, village_clan: String) -> void:
	clan = village_clan
	current = item if item in Items.STORABLE else "axe"
	history.clear()
	search.text = ""
	show()
	_filter("")
	# On first opening, the list has no scroll range until the panel is laid out.
	if is_inside_tree():
		await get_tree().process_frame
		index.ensure_current_is_visible()

func _filter(query: String) -> void:
	var needle := query.strip_edges().to_lower().replace("ё", "е")
	# The index only depends on language and search. Opening, following a link
	# and going back usually only change the selected recipe and its clan cost.
	if _listed_query != needle or index.item_count == 0:
		_listed_query = needle
		index.clear()
		_rows.clear()
		var words := needle.split(" ", false)
		for item: String in sorted_items:
			var matches := true
			for word in words:
				if not search_terms[item].contains(word):
					matches = false
					break
			if not matches:
				continue
			var i := index.add_item(_item(item), Icons.texture(item))
			index.set_item_metadata(i, item)
			_rows[item] = i
	if index.item_count == 0:
		title.text = _t("Ничего не найдено", "No matches")
		detail.text = ""
		return
	var selected := int(_rows.get(current, 0))
	index.select(selected)
	index.ensure_current_is_visible()
	_show_item(index.get_item_metadata(selected), false)

func _follow(item: String) -> void:
	if not item in Items.STORABLE or item == current:
		return
	history.append(current)
	current = item
	search.text = ""
	_filter("")

func _back() -> void:
	if not history.is_empty():
		current = history.pop_back()
		search.text = ""
		_filter("")

func _show_item(item: String, remember := true) -> void:
	if remember and current != item:
		history.append(current)
	current = item
	previous.disabled = history.is_empty()
	title.text = _item(item)
	var description := describe(item)
	if detail.text != description:
		detail.text = description
	detail.scroll_to_line(0)

func describe(item: String) -> String:
	var sections := PackedStringArray()
	var sources := _sources(item)
	if Pack.RECIPES.has(item):
		var stations := PackedStringArray()
		for kind in Pack.recipe_stations(item):
			stations.append(_building(kind))
		var where := _t("Инвентарь → Создать вручную", "Inventory → Craft by hand") if stations.is_empty() else "  ·  ".join(stations)
		var recipes := PackedStringArray([_cost(Pack.RECIPES[item])])
		if Pack.ALTERNATE_RECIPES.has(item):
			recipes.append(_t("или  ", "or  ") + _cost(Pack.ALTERNATE_RECIPES[item]))
		sections.append(_section(_t("Где изготовить", "Where to craft"), [where]))
		sections.append(_section(_t("Материалы на %d шт.", "Ingredients for %d") % Pack.output_amount(item), recipes))
	elif item in Items.WEAPON_VARIANTS:
		var base := Items.base_item(item)
		var prior := base if Items.weapon_level(item) == 2 else base + "_2"
		var cost := ceili(Items.weapon_upgrade_cost(prior) * Clans.bonus(clan, "upgrade_stone"))
		sections.append(_section(_t("Инвентарь → Улучшить оружие", "Inventory → Upgrade weapon"), [_link(prior) + "  +  " + _cost({"stone": cost})]))
	if not sources.is_empty():
		sections.append(_section(_t("Где добыть", "Where to find it"), sources))
		if not Pack.RECIPES.has(item):
			sections.append(_t("Рецепта изготовления нет.", "No crafting recipe."))
	var maximum := Items.weapon_max_uses(item)
	if item == Items.TORCH:
		sections.append(_t("Горит %d мин, пока он в руке. Убранный в сумку не тратится.", "Burns for %d min while in the hand. Put away, it does not burn down.") % (maximum / 60))
	elif maximum > 0:
		sections.append(_t("Прочность нового предмета — %d. Когда полоска под значком опустеет, предмет сломается.",
			"Durability when new — %d. The item breaks when the bar beneath its icon runs out.") % maximum)
	var products := PackedStringArray()
	for product in Pack.RECIPES:
		if Pack.RECIPES[product].has(item) or Pack.ALTERNATE_RECIPES.get(product, {}).has(item):
			products.append(_link(product))
	if not products.is_empty():
		sections.append(_section(_t("Входит в рецепты", "Used to make"), ["  ·  ".join(products)]))
	return "\n\n".join(sections)

func _sources(item: String) -> PackedStringArray:
	var lines := PackedStringArray()
	for kind in Resources.RULES:
		var rule: Dictionary = Resources.RULES[kind]
		if rule.item != item:
			continue
		var place := _terrain(rule.tiles)
		if rule.has("shore") or rule.has("wet"):
			place = _t("у воды", "near water")
		if rule.has("min_distance"):
			place += _t(", вдали от старта", ", beyond the starting area")
		var action := _t("Собрать вручную", "Gather by hand")
		if not rule.tool.is_empty():
			action = _link(rule.tool)
			for better in Resources.TOOL_BASES:
				if Resources.TOOL_BASES[better] == rule.tool:
					action += _t(" или ", " or ") + _link(better)
			place = (_t("деревья", "trees") if kind == "wood" else _t("залежи", "deposits")) + " · " + place
		lines.append(action + "  —  " + place)
	for animal in Wildlife.SPECIES:
		var species: Dictionary = Wildlife.SPECIES[animal]
		if not species.loot.has(item):
			continue
		var area := Places.text("den", "title", language) if animal == "bear" else _terrain(species.terrain.keys())
		var chance := _t(" (иногда)", " (chance)") if species.loot[item].chance < 1.0 else ""
		lines.append(_pair(ANIMALS[animal]) + chance + "  —  " + area)
	for place in Places.KINDS:
		if Places.KINDS[place].goods.has(item) or (place == "mine" and item == Places.BLADE) or (place == "den" and item == "bear_hide"):
			lines.append(_t("Сундук · ", "Chest · ") + Places.text(place, "title", language))
	if Work.CROPS.has(item):
		var crop: Dictionary = Work.CROPS[item]
		var amount := int(crop.amount) + int(Clans.bonus(clan, "crop", 0.0))
		lines.append(_building("garden") + "  —  " + _cost(crop.inputs) + _t(" · дней до сбора %d · урожай ×%d", " · days to harvest %d · yield ×%d") % [crop.days, amount])
	match item:
		"water": lines.append(_building("well") + _t("  —  наберите воду.", "  —  draw water."))
		"eggs": lines.append(_building("pen") + _t("  —  дайте корм (%s ×1), затем дождитесь кладки и соберите яйца.", "  —  feed the flock (%s ×1), wait, then collect the eggs.") % _link("seeds"))
		"seeds": lines.append(_building("garden") + _t("  —  при сборе урожая возвращается одно семя.", "  —  harvesting returns one seed."))
		"shorts": lines.append(_t("В прологе подберите у места пробуждения.", "Pick these up near where you wake up in the prologue."))
	for site in Sites.LOOT:
		if item in Sites.LOOT[site]:
			lines.append(_t("На карте · ", "On the map · ") + Sites.MARKERS[site] + " · " + _pair(Sites.TITLES[site]))
	if item in Camps.CHEST_COMMON or item in Camps.CHEST_VALUABLE:
		lines.append(_t("Иногда в сундуках лагерей и обозов Серых Плащей.", "Sometimes in Greycloak camps and convoy chests."))
	if item in Camps.CARAVAN_ARMOR:
		lines.append(_t("Случайная часть доспеха · ", "Random armour piece · ") + _pair(Events.TITLES.caravan))
	if item in Events.GIFTS or item in Events.TRINKETS:
		lines.append(_t("Возможная награда за помощь · ", "Possible rescue reward · ") + _pair(Events.TITLES.trader))
	if item in Events.DEN_GOODS:
		lines.append(_t("Зачистите логово · ", "Clear the den · ") + _pair(Events.TITLES.wolves))
	var foes := PackedStringArray()
	if item in Raids.LOOT:
		foes.append(_t("Серый Плащ", "Greycloak"))
	for group in [Raids.Warriors.KINDS, Raids.Bosses.BOSSES, Raids.Engines.KINDS]:
		for foe in group.values():
			if item in foe.loot:
				foes.append(foe[language])
	if not foes.is_empty():
		lines.append(_t("Трофеи набега · ", "Raid loot · ") + ", ".join(foes))
	return lines

func _terrain(tiles: Array) -> String:
	var names := PackedStringArray()
	for tile in tiles:
		names.append(_pair(TERRAIN[tile]))
	return ", ".join(names)

func _building(kind: String) -> String:
	var building: Resource = Economy.BUILDINGS[kind]
	return _t(building.name_ru, building.name_en)

func _item(item: String) -> String:
	return name_for.call(item)

func _link(item: String) -> String:
	return "[url=%s][color=#a8d8c1]%s[/color][/url]" % [item, _item(item)]

func _cost(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for ingredient in cost:
		parts.append("%s ×%d" % [_link(ingredient), cost[ingredient]])
	return "  +  ".join(parts)

func _section(caption: String, lines: PackedStringArray) -> String:
	return "[color=#ecc88c][font_size=20]%s[/font_size][/color]\n%s" % [caption, "\n".join(lines)]

func _pair(pair: Array) -> String:
	return _t(pair[0], pair[1])

func _t(ru: String, en: String) -> String:
	return ru if language == "ru" else en
