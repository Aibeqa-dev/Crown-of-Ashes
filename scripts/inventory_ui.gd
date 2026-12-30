extends Control

signal action_requested(action: String, args: Array)
signal inventory_closed

const ICONS = preload("res://art/item_icons.gd")
const PACK = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Clans = preload("res://scripts/clans.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Food = preload("res://scripts/station_work.gd")
const Heroes = preload("res://scripts/heroes.gd")
const Gear = preload("res://scripts/hero_gear.gd")
const Services = preload("res://scripts/settlement_services.gd")
const CharacterPreview = preload("res://scripts/character_preview_3d.gd")
const Guide = preload("res://scripts/item_guide.gd")
const SLOT_COUNT := PACK.SLOT_COUNT
const QUICK_COUNT := PACK.HOTBAR_COUNT
const BAG_SLOT_COUNT := PACK.BACKPACK_COUNT
const Royal = preload("res://art/royal/royal.gd")
const INK := Royal.INK
const CELL := Royal.SURFACE
const EDGE := Royal.EDGE
const SHADE := Color("120f0ee0")
const GOLD := Royal.GOLD
const BONE := Royal.BONE
const DIM := Royal.DIM
const BETTER := Color("9cc97c")
const WORSE := Color("e0795f")
const LEFT_SLOTS := ["head", "shoulders", "chest", "hands", "legs", "feet"]
const RIGHT_SLOTS := ["amulet", "ring_left", "ring_right"]
# What an empty slot shows as a shadow.
const SLOT_SHADOWS := {
	"head": "leather_helmet", "shoulders": "iron_pauldrons", "chest": "leather_armor", "hands": "leather_gloves",
	"legs": "leather_greaves", "feet": "leather_boots", "amulet": "herb_amulet", "ring_left": "might_ring", "ring_right": "might_ring",
}
const STAT_ROWS := {
	"level": ["Уровень", "Level"], "attack": ["Урон", "Damage"], "armor": ["Защита", "Protection"],
	"health": ["Здоровье", "Health"], "stamina": ["Выносливость", "Stamina"], "speed": ["Скорость", "Speed"],
	"breath": ["Расход сил", "Stamina use"], "warmth": ["Потеря тепла", "Warmth loss"],
}
## In these rows a smaller number is the better one.
const LESS_IS_BETTER := ["breath", "warmth"]
const PANE_WIDTH := 1230.0
const ITEM_NAMES := {
	"branch": ["Сухая ветка", "Dry branch"],
	"wood": ["Тёсаная древесина", "Hewn timber"],
	"stone": ["Серый камень", "Grey stone"],
	"log": ["Смолистое бревно", "Resinous log"],
	"firewood": ["Колотые дрова", "Split firewood"],
	"axe": ["Топор первопроходца", "Trail axe"],
	"pickaxe": ["Кирка старателя", "Prospector’s pickaxe"],
	"shovel": ["Земляная лопата", "Earth shovel"],
	"stone_knife": ["Кремнёвый нож", "Flint knife"],
	"stone_sword": ["Меч из сланца", "Slate sword"],
	"bow": ["Охотничий лук", "Hunter’s bow"], "arrow": ["Кремнёвая стрела", "Flint arrow"],
	"fiber": ["Луговое волокно", "Meadow fibre"], "reed": ["Речной тростник", "River reeds"],
	"clay": ["Сырая глина", "Wet clay"], "iron_ore": ["Бурая железная руда", "Brown iron ore"],
	"cotton": ["Дикий хлопок", "Wild cotton"], "seeds": ["Горсть семян", "Handful of seeds"],
	"herbs": ["Целебные травы", "Healing herbs"], "animal_fat": ["Звериный жир", "Beast fat"],
	"rope": ["Плетёная верёвка", "Braided rope"], "plank": ["Строганая доска", "Planed plank"],
	"iron_ingot": ["Слиток кричного железа", "Bloom iron ingot"], "nails": ["Кованые гвозди", "Forged nails"],
	"remedy": ["Снадобье травника", "Herbalist’s remedy"], "bandage": ["Травяной бинт", "Herbal bandage"],
	"water": ["Ключевая вода", "Spring water"], "eggs": ["Птичьи яйца", "Fowl eggs"],
	"camp_meal": ["Каша путника", "Wayfarer’s porridge"], "meal": ["Похлёбка артели", "Crew stew"],
	"cloth": ["Хлопковая ткань", "Cotton cloth"], "clothing": ["Рубаха поселенца", "Settler’s tunic"], "shorts": ["Походные шорты", "Trail shorts"],
	"metal_parts": ["Железные скобы", "Iron fittings"], "iron_pickaxe": ["Кованая кирка", "Forged pickaxe"],
	"iron_shovel": ["Кованая лопата", "Forged shovel"],
	"iron_sword": ["Меч дозорного", "Watch sword"],
	"dawn_blade": ["Клинок «Угасший венец»", "Blade of the Fallen Crown"],
	"iron_knife": ["Нож разведчика", "Scout’s knife"],
	"iron_shield": ["Щит заставы", "Outpost shield"],
	"raw_meat": ["Парная свинина", "Fresh pork"], "pig_hide": ["Шкура кабана", "Boar hide"],
	"raw_chicken": ["Тушка курицы", "Dressed chicken"], "roast_chicken": ["Курица на углях", "Ember chicken"],
	"fried_eggs": ["Яичница в золе", "Ash-pan eggs"],
	"raw_venison": ["Свежая оленина", "Fresh venison"], "roast_venison": ["Оленина на вертеле", "Spit-roast venison"],
	"deer_hide": ["Шкура оленя", "Stag hide"], "wolf_hide": ["Шкура волка", "Wolf hide"],
	"bear_hide": ["Шкура медведя", "Bear hide"], "bear_cloak": ["Плащ медвежатника", "Bear hunter’s cloak"],
	"chicken_skin": ["Кожа дикой курицы", "Wildfowl skin"], "feather": ["Маховые перья", "Flight feathers"],
	"roast_meat": ["Свинина с травами", "Herb-roast pork"], "leather": ["Дублёная кожа", "Tanned leather"],
	"leather_clothing": ["Охотничья куртка", "Hunter’s jacket"], "padded_clothing": ["Стёганый кафтан", "Quilted coat"],
	"leather_helmet": ["Шлем ловчего", "Trapper’s helm"], "leather_armor": ["Доспех ловчего", "Trapper’s vest"],
	"leather_gloves": ["Перчатки ловчего", "Trapper’s gloves"], "leather_greaves": ["Поножи ловчего", "Trapper’s greaves"],
	"leather_boots": ["Сапоги ловчего", "Trapper’s boots"], "wolf_mantle": ["Накидка серой стаи", "Grey pack mantle"],
	"iron_helmet": ["Шлем венценосца", "Crown helm"], "iron_pauldrons": ["Наплечники венценосца", "Crown pauldrons"],
	"iron_armor": ["Латы венценосца", "Crown plate"], "iron_gloves": ["Рукавицы венценосца", "Crown gauntlets"],
	"iron_greaves": ["Поножи венценосца", "Crown greaves"], "iron_boots": ["Сапоги венценосца", "Crown boots"],
	"fang_amulet": ["Клык вожака", "Packlord’s fang"], "herb_amulet": ["Оберег лугов", "Meadow charm"],
	"might_ring": ["Перстень горна", "Forge ring"], "swift_ring": ["Кольцо ласточки", "Swallow ring"],
}

class ItemSlot extends Button:
	signal chosen(index: int)
	signal moved(source: int, destination: int)
	## A worn piece was dragged here.
	signal gear_returned(slot: String)
	signal used(index: int)

	var index := -1
	var key_label := ""
	var kind := ""
	var quantity := 0
	var durability := 0
	var highlighted := false
	var held := false
	var can_drag := false
	## An empty slot can show faintly what belongs there.
	var shadow := ""

	func refresh(item: String, amount: int, selected: bool, equipped: bool, remaining := 0) -> void:
		if kind == item and quantity == amount and highlighted == selected and held == equipped and durability == remaining:
			return
		kind = item
		quantity = amount
		durability = remaining
		highlighted = selected
		held = equipped
		queue_redraw()

	# The bar belongs to the first copy in a stack. A last use must still be visible.
	static func draw_durability(slot: Control, item: String, remaining: int) -> void:
		var maximum := Items.weapon_max_uses(item)
		if maximum <= 0:
			return
		var ratio := clampf(float(remaining) / maximum, 0.0, 1.0)
		var tint := WORSE if ratio <= 0.2 else (GOLD if ratio <= 0.5 else BETTER)
		var line := Rect2(6, slot.size.y - 8, slot.size.x - 12, 3)
		slot.draw_rect(line.grow(1.0), SHADE)
		slot.draw_rect(line, Color("4b4034"))
		line.size.x = maxf(1.0, roundf(line.size.x * ratio))
		slot.draw_rect(line, tint)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			chosen.emit(index)
			accept_event()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.double_click and event.pressed:
			used.emit(index)

	func _get_drag_data(_point: Vector2) -> Variant:
		if not can_drag or kind.is_empty():
			return null
		_show_drag()
		return {"crown_bag_slot": index, "crown_bag_item": kind}

	func _show_drag() -> void:
		var preview := TextureRect.new()
		preview.texture = ICONS.texture(kind)
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.size = Vector2(43, 43)
		preview.modulate.a = 0.87
		set_drag_preview(preview)

	func _can_drop_data(_point: Vector2, data: Variant) -> bool:
		return can_drag and data is Dictionary and (data.has("crown_gear_slot") or data.has("crown_bag_slot") and data.crown_bag_slot != index)

	func _drop_data(_point: Vector2, data: Variant) -> void:
		if data.has("crown_gear_slot"):
			gear_returned.emit(str(data.crown_gear_slot))
			return
		moved.emit(int(data.crown_bag_slot), index)

	func _draw() -> void:
		if highlighted or held:
			draw_style_box(Royal.cell("held" if held else "picked"), Rect2(Vector2.ZERO, size))
		if highlighted and held:
			draw_style_box(Royal.flat(Color.TRANSPARENT, GOLD, 2, Vector4.ZERO, Royal.SLOT_RADIUS), Rect2(Vector2.ZERO, size))
		var hint := ICONS.texture(shadow) if kind.is_empty() and not shadow.is_empty() else null
		if hint:
			var extent := minf(size.x, size.y) * .66
			draw_texture_rect(hint, Rect2(((size - Vector2.ONE * extent) / 2.0).floor(), Vector2.ONE * extent), false, Color(0.62, 0.57, 0.50, 0.42))
		if not kind.is_empty():
			var icon := ICONS.texture(kind)
			if icon:
				var icon_size := minf(size.x, size.y) * .77
				var position := ((size - Vector2.ONE * icon_size) / 2.0).floor()
				if durability > 0:
					position.y -= 2.0
				draw_texture_rect(icon, Rect2(position + Vector2(0,2), Vector2.ONE * icon_size), false, Color("000000a8"))
				draw_texture_rect(icon, Rect2(position, Vector2.ONE * icon_size), false,Color(1.12,1.12,1.12))
		var font := get_theme_default_font()
		if not key_label.is_empty():
			draw_string_outline(font, Vector2(7, 16), key_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 5, SHADE)
			draw_string(font, Vector2(7, 16), key_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GOLD if held else DIM)
		var baseline := size.y - (13 if durability > 0 else 7)
		var level := Items.weapon_level(kind)
		if level > 1:
			draw_string_outline(font, Vector2(8, baseline), "II" if level == 2 else "III", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 5, SHADE)
			draw_string(font, Vector2(8, baseline), "II" if level == 2 else "III", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GOLD)
		if quantity > 1:
			var count := str(quantity)
			var width := font.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			draw_string_outline(font, Vector2(size.x - width - 7, baseline), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 6, SHADE)
			draw_string(font, Vector2(size.x - width - 7, baseline), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, BONE)
		if durability > 0:
			draw_durability(self, kind, durability)

class GarmentSlot extends ItemSlot:
	signal dress_requested(source: int)

	func _can_drop_data(_point: Vector2, data: Variant) -> bool:
		return data is Dictionary and PACK.valid_slot(data.get("crown_bag_slot")) \
			and data.get("crown_bag_item", "") in PACK.GARMENTS

	func _drop_data(_point: Vector2, data: Variant) -> void:
		dress_requested.emit(int(data.crown_bag_slot))

## A place for armour or a jewel. Empty, it shows what belongs there.
class GearSlot extends ItemSlot:
	signal dress_requested(source: int, slot: String)
	signal undress_requested(slot: String)

	var gear_slot := ""

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and not kind.is_empty() \
				and (event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_LEFT and event.double_click):
			undress_requested.emit(gear_slot)
			accept_event()

	func _get_drag_data(_point: Vector2) -> Variant:
		if kind.is_empty():
			return null
		_show_drag()
		return {"crown_gear_slot": gear_slot}

	func _can_drop_data(_point: Vector2, data: Variant) -> bool:
		return data is Dictionary and PACK.valid_slot(data.get("crown_bag_slot")) and Gear.fits(str(data.get("crown_bag_item", "")), gear_slot)

	func _drop_data(_point: Vector2, data: Variant) -> void:
		dress_requested.emit(int(data.crown_bag_slot), gear_slot)


var language := "ru"
var display_font := Royal.FACE
var scrim: TextureRect
var pane: PanelContainer
var inventory_page: VBoxContainer
var guide: Guide
var guide_button: Button
var world_hotbar: PanelContainer
var quick_slots: Array[ItemSlot] = []
var inventory_quick_slots: Array[ItemSlot] = []
var bag_slots: Array[ItemSlot] = []
var capacity_label: Label
var quick_hint: Label
var selected_title: Label
var selected_note: Label
var amount_box: SpinBox
var split_button: Button
var drop_button: Button
var all_button: Button
var recipe_buttons: Dictionary = {}
var recipe_cards: Dictionary = {}
var _preparing_pages := false
var _slots_ready := false
var _recipe_station := ""
var _recipe_materials := {}
var recipe_scroll: ScrollContainer
var equipment_page: VBoxContainer
var recipe_page: VBoxContainer
var mode_tabs: HBoxContainer
var equipment_tab: Button
var crafting_tab: Button
var recipe_title: Label
var avatar_preview: SubViewportContainer
var character_name: Label
var garment_slot: GarmentSlot
var held_slot: ItemSlot
var gear_slots: Dictionary[String, GearSlot] = {}
var stat_values: Dictionary[String, Label] = {}
var stat_changes: Dictionary[String, Label] = {}
var stats_hint: Label
var station_id := ""
var garden_panel: PanelContainer
var garden_status: Label
var plant_herbs: Button
var plant_cotton: Button
var gather_crop: Button
var use_consumable: Button
var upgrade_button: Button
var upgrade_stone := 0
var clan := ""
var bag: Array = []
var equipped := 0
var worn_clothing := ""
var worn_gear: Dictionary = {}
var selected_gear := ""
var hero: Dictionary = {}
var clothing_button: Button
var selected := -1
var selected_signature := ""
var bindings := {}
var close_button: Button
var use_hint: Label

func setup(selected_language: String) -> void:
	language = selected_language
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Royal.theme()
	scrim = TextureRect.new()
	var shadow := GradientTexture2D.new()
	shadow.gradient = Gradient.new()
	shadow.gradient.offsets = PackedFloat32Array([0.,.65,.84,1.])
	shadow.gradient.colors = PackedColorArray([Color("09090897"), Color("090908aa"), Color("0909084f"),Color("09090800")])
	shadow.fill_to = Vector2.DOWN
	scrim.texture = shadow
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_hotbar()
	_build_inventory()
	resized.connect(_layout_inventory)
	_layout_inventory()
	show_inventory(false)
	refresh({})

func _layout_inventory() -> void:
	var middle := size.y * 0.5
	pane.offset_top = maxf(76.0 - middle, -364.0)
	pane.offset_bottom = minf(middle - 24.0, 300.0)
	var width := minf(size.x - 40.0, PANE_WIDTH)
	pane.offset_left = -width * 0.5
	pane.offset_right = width * 0.5
	# Six slots have to fit between the tabs and the hotbar of a low window.
	var slot := clampf((pane.offset_bottom - pane.offset_top - 290.0) / 6.0, 46.0, 62.0)
	for cell: Control in gear_slots.values() + [garment_slot, held_slot]:
		cell.custom_minimum_size = Vector2(slot + 6.0, slot)

## Submit the actual portrait viewport, both pages and their fonts once behind
## the client's opaque loading cover. The closed inventory never renders them.
func prepare_pages() -> void:
	if DisplayServer.get_name() == "headless" or not RenderingServer.render_loop_enabled or pane.visible:
		return
	_preparing_pages = true
	pane.show()
	scrim.show()
	guide.open("", clan)
	await RenderingServer.frame_post_draw
	if _preparing_pages:
		_preparing_pages = false
		guide.hide()
		pane.hide()
		scrim.hide()

func show_inventory(open: bool) -> void:
	if not is_instance_valid(pane):
		return
	if _preparing_pages:
		# A snapshot may open the clan picker before the covered frame finishes.
		if not open:
			return
		_preparing_pages = false
		close_guide()
	pane.visible = open
	scrim.visible = open
	world_hotbar.visible = not open
	if open:
		_refresh_preview()
	else:
		close_guide()
		station_id = ""
		_show_recipes(false)
		selected_gear = ""
		select_slot(-1)

func open_guide() -> void:
	var item := str(_entry(selected).get("item", worn_gear.get(selected_gear, "")))
	inventory_page.hide()
	guide.open(item, clan)

func close_guide() -> void:
	if guide.visible:
		guide.hide()
		inventory_page.show()
		_refresh_preview()

func set_bindings(labels: Dictionary) -> void:
	bindings = labels
	for index in range(QUICK_COUNT):
		var key := _slot_key(index)
		var short := key.left(4)
		var tooltip := _quick_tooltip(index, _slot_description(_entry(index)))
		for slot: ItemSlot in [quick_slots[index], inventory_quick_slots[index]]:
			slot.key_label = short
			slot.tooltip_text = tooltip
			slot.queue_redraw()
	_refresh_quick_hint()
	close_button.tooltip_text = _t("Закрыть инвентарь (%s)", "Close inventory (%s)") % str(bindings.get("inventory", "I"))
	_update_use_hint()
	_refresh_selected()

func _slot_key(index: int) -> String:
	return str(bindings.get("hotbar_%d" % (index + 1), index + 1))

func _update_use_hint() -> void:
	use_hint.text = _t("У готовой мастерской нажмите %s и выберите «Открыть рецепты».", "Press %s at a completed workstation, then choose Open recipes.") % str(bindings.get("interact", "E"))

func refresh(frame: Dictionary, own_id := "") -> void:
	# Keep our own copy so an in-place change to a stack or tool wear is visible.
	var next_bag: Array = frame.get("bag", [])
	var bag_changed := not _slots_ready or bag != next_bag
	if bag_changed:
		bag = next_bag.duplicate(true)
	clan = str(frame.get("clan", {}).get("id", ""))
	upgrade_stone = int(frame.get("inventory", {}).get("stone", 0))
	var next_slot := clampi(int(frame.get("equipped", 0)), 0, QUICK_COUNT - 1)
	if bag_changed or equipped != next_slot:
		equipped = next_slot
		_refresh_slots()
		_slots_ready = true
	worn_clothing = str(frame.get("clothing", ""))
	var player: Dictionary = frame.get("players", {}).get(own_id, {})
	hero = player
	worn_gear = player.get("gear", {})
	if not worn_gear.has(selected_gear):
		selected_gear = ""
	_refresh_equipment(player)
	var station: Dictionary = frame.get("craft_stations", {}).get(station_id, {})
	if not station_id.is_empty() and station.is_empty():
		station_id = ""
		_show_recipes(false)
	var station_kind := str(station.get("type", ""))
	var materials: Dictionary = frame.get("available_materials", frame.get("inventory", {}))
	if bag_changed or _recipe_station != station_kind or _recipe_materials != materials:
		_recipe_station = station_kind
		_recipe_materials = materials.duplicate(true)
		_refresh_recipes(station_kind, materials)
	var elapsed := float(frame.get("calendar_time", 0.0))
	_refresh_garden(station, float(frame.get("game_time", 0.0)), Calendar.is_winter(elapsed) and not frame.get("winter", {}).get("mild", false))
	_refresh_selected()

func _refresh_slots() -> void:
	var filled := 0
	for index in range(SLOT_COUNT):
		var entry := _entry(index)
		var item := str(entry.get("item", ""))
		var qty := int(entry.get("qty", 0))
		var label := _slot_description(entry)
		var current := index == equipped
		var slot := _inventory_slot(index)
		var remaining := PACK.remaining_durability(entry)
		slot.refresh(item, qty, index == selected, current, remaining)
		if index < QUICK_COUNT:
			quick_slots[index].refresh(item, qty, false, current, remaining)
			label = _quick_tooltip(index, label)
			quick_slots[index].tooltip_text = label
		elif not item.is_empty():
			filled += 1
		slot.tooltip_text = label
	capacity_label.text = _t("Занято  %d / %d", "Used  %d / %d") % [filled, BAG_SLOT_COUNT]
	_refresh_quick_hint()

func _refresh_recipes(station_kind: String, materials: Dictionary) -> void:
	var definition: Resource = Economy.BUILDINGS.get(station_kind)
	recipe_title.text = _t("Создать вручную", "Craft by hand") if definition == null else _t(definition.name_ru, definition.name_en)
	for item in PACK.RECIPES:
		var button: Button = recipe_buttons[item]
		var choices := PACK.recipe_stations(item)
		var visible_here := choices.is_empty() if station_kind.is_empty() else station_kind in choices
		recipe_cards[item].visible = visible_here
		if not visible_here:
			button.disabled = true
			continue
		var ingredients := PACK.ingredients_for(item, materials)
		var output := PACK.output_amount(item)
		var unavailable := ""
		if ingredients.is_empty():
			unavailable = _t("Недостаточно материалов", "Not enough materials")
		elif PACK.capacity(bag, item) < output:
			# Ingredients are paid from the bag before the craft draws on stored materials.
			var paid_bag := bag.duplicate(true)
			for ingredient: String in ingredients:
				PACK.remove(paid_bag, ingredient, int(ingredients[ingredient]))
			if PACK.capacity(paid_bag, item) < output:
				unavailable = _t("После списания материалов не хватит места в ячейках для результата.", "There won't be enough room in the slots after the ingredients are spent.")
		button.disabled = not unavailable.is_empty()
		button.tooltip_text = unavailable

func _slot_description(entry: Dictionary) -> String:
	var item := str(entry.get("item", ""))
	var label := _item_name(item)
	if item == "bow":
		label += "\n" + _t("Урон %d · дальность %d кл.", "Damage %d · range %d tiles") % [Items.BOW_DAMAGE, Items.BOW_REACH]
	elif Items.weapon_level(item) > 0:
		label += "\n" + _t("Урон %s", "Damage %s") % String.num(Items.melee_damage(item), 1).trim_suffix(".0")
	for line in Gear.lines(item, language):
		label += "\n" + line
	var durability := _weapon_durability(entry)
	if not durability.is_empty():
		label += "\n" + durability
	return label

func _quick_tooltip(index: int, label: String) -> String:
	return "%s · %s" % [_slot_key(index), label if not label.is_empty() else _t("Пусто", "Empty")]

func _refresh_quick_hint() -> void:
	var held_name := _item_name(str(_entry(equipped).get("item", "")))
	quick_hint.text = "%s  ·  %s" % [_slot_key(equipped), held_name if not held_name.is_empty() else _t("Пустые руки", "Empty hands")]

func _refresh_garden(station: Dictionary, clock: float, frozen: bool) -> void:
	garden_panel.visible = station.get("type") == "garden"
	if not garden_panel.visible:
		return
	var crop: Dictionary = station.get("crop", {})
	var open := crop.is_empty()
	var ready := not open and clock >= float(crop.get("ready_at", INF))
	var materials := PACK.summary(bag)
	plant_herbs.visible = open
	plant_cotton.visible = open
	gather_crop.visible = not open
	plant_herbs.disabled = int(materials.get("seeds", 0)) < 1
	plant_cotton.disabled = plant_herbs.disabled or int(materials.get("cotton", 0)) < 1
	gather_crop.disabled = not ready
	if open:
		garden_status.text = _t("Грядка свободна", "Garden plot is empty")
		if frozen:
			garden_status.text += _t(" · зимой ничего не растёт", " · nothing grows in winter")
	else:
		var condition := _t("готово к сбору", "ready to harvest") if ready else (_t("ждёт весны", "waiting for spring") if frozen else _t("растёт", "growing"))
		garden_status.text = "%s · %s" % [_item_name(str(crop.get("item", ""))), condition]

func select_slot(index: int) -> void:
	if index >= 0:
		_mark_gear("")
	var old := _inventory_slot(selected)
	if old != null:
		old.refresh(old.kind, old.quantity, false, selected == equipped, old.durability)
	var slot := _inventory_slot(index)
	selected = index if slot != null else -1
	if slot != null:
		slot.refresh(slot.kind, slot.quantity, true, selected == equipped, slot.durability)
	_refresh_selected()

func _inventory_slot(index: int) -> ItemSlot:
	if index < 0 or index >= SLOT_COUNT:
		return null
	return inventory_quick_slots[index] if index < QUICK_COUNT else bag_slots[index - QUICK_COUNT]

func select_gear(slot: String) -> void:
	select_slot(-1)
	_mark_gear(slot if worn_gear.has(slot) else "")
	_refresh_selected()

func _mark_gear(slot: String) -> void:
	selected_gear = slot
	for id in gear_slots:
		gear_slots[id].refresh(gear_slots[id].kind, gear_slots[id].quantity, id == slot, false)

func _refresh_selected() -> void:
	var entry := _entry(selected)
	var item := str(entry.get("item", ""))
	var qty := int(entry.get("qty", 0))
	var has_item := qty > 0 and not item.is_empty()
	var worn := str(worn_gear.get(selected_gear, ""))
	var weapon_level := Items.weapon_level(item)
	var upgrade_cost := ceili(Items.weapon_upgrade_cost(item) * Clans.bonus(clan, "upgrade_stone"))
	var identity := "%d:%s" % [selected, item]
	selected_title.text = "%s  ×  %d" % [_item_name(item), qty] if has_item else (_item_name(worn) if not worn.is_empty() else _t("Выберите предмет", "Select an item"))
	amount_box.editable = has_item
	amount_box.max_value = maxi(qty, 1)
	if selected_signature != identity:
		amount_box.set_value_no_signal(maxi(1, floori(qty * 0.5)))
		selected_signature = identity
	var room := false
	for index in range(SLOT_COUNT):
		if _entry(index).is_empty():
			room = true
			break
	split_button.disabled = not has_item or qty < 2 or not room or amount_box.value >= qty
	drop_button.disabled = not has_item
	all_button.disabled = not has_item or amount_box.value == qty
	use_consumable.visible = has_item and (item in ["remedy", "bandage"] or Food.FOOD_RECOVERY.has(item))
	match item:
		"remedy": use_consumable.text = _t("Использовать снадобье", "Use remedy")
		"bandage": use_consumable.text = _t("Наложить бинт", "Apply bandage")
		_: use_consumable.text = _t("Съесть", "Eat")
	upgrade_button.visible = upgrade_cost > 0
	upgrade_button.disabled = upgrade_stone < upgrade_cost
	if upgrade_cost > 0:
		upgrade_button.text = _t("Улучшить · камень ×%d", "Upgrade · stone ×%d") % upgrade_cost
		var next_item := "%s_%d" % [Items.base_item(item), weapon_level + 1]
		var next_damage := String.num(Items.melee_damage(next_item) * Clans.bonus(clan, "damage"), 1).trim_suffix(".0")
		upgrade_button.tooltip_text = _t("Урон после улучшения %s. Камень в сумке %d.", "Upgraded damage %s. Stone in bag %d.") % [next_damage, upgrade_stone]
	clothing_button.visible = item in PACK.GARMENTS or Gear.ITEMS.has(item) or not worn.is_empty() or not worn_clothing.is_empty()
	clothing_button.disabled = Gear.ITEMS.has(item) and item in worn_gear.values()
	if clothing_button.disabled:
		clothing_button.text = _t("Уже надето", "Already worn")
	elif Gear.ITEMS.has(item):
		clothing_button.text = _t("Надеть", "Equip")
	elif not worn.is_empty():
		clothing_button.text = _t("Снять", "Take off")
	elif item in PACK.GARMENTS and item != worn_clothing:
		clothing_button.text = _t("Надеть", "Equip") if worn_clothing.is_empty() else _t("Заменить одежду", "Change outfit")
	else:
		clothing_button.text = _t("Снять одежду", "Take off clothing")
	if item in ["bow", "arrow"]:
		selected_note.text = _item_use(item)
	elif weapon_level > 0:
		var damage := String.num(Items.melee_damage(item), 1).trim_suffix(".0")
		selected_note.text = _t("Уровень %d из 3 · урон %s", "Level %d of 3 · damage %s") % [weapon_level, damage]
	elif Gear.ITEMS.has(item) or not worn.is_empty():
		selected_note.text = _gear_note(item if has_item else worn)
	elif item == "log":
		selected_note.text = _t("Распилите бревно на древесину вручную или на доски на плотницком дворе. Можно также расколоть его на дрова.", "Saw the log into timber by hand or planks at the timber yard. You can also split it into firewood.")
	elif has_item:
		if qty > 1 and not room:
			selected_note.text = _t("Для разделения нужна свободная ячейка.", "Splitting needs an empty slot.")
		else:
			selected_note.text = _t("Выброшенное можно поднять рядом клавишей %s.", "Press %s nearby to pick dropped items back up.") % str(bindings.get("interact", "E"))
	else:
		selected_note.text = _t("Щёлкните по ячейке, чтобы разделить или выбросить предмет.", "Click a slot to split or drop the item.")
	var durability := _weapon_durability(entry)
	if not durability.is_empty():
		selected_note.text += "\n" + durability
	_refresh_stats(item)

func _gear_note(item: String) -> String:
	var slot := Gear.slot_name(Gear.slot_for(item, {}), language)
	return "%s · %s" % [slot, ", ".join(Gear.lines(item, language))]

func _weapon_durability(entry: Dictionary) -> String:
	var maximum := Items.weapon_max_uses(str(entry.get("item", "")))
	if maximum <= 0:
		return ""
	return _t("Прочность %d / %d", "Durability %d / %d") % [PACK.remaining_durability(entry), maximum]

func _build_hotbar() -> void:
	world_hotbar = _plate(INK, EDGE, Vector4(14, 10, 14, 7))
	_pin(world_hotbar, Vector2(0.5, 1), Rect2(-262, -112, 524, 88))
	var stack := _column(2)
	world_hotbar.add_child(stack)
	var row := _row(6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_child(row)
	for index in range(QUICK_COUNT):
		var slot := _slot(index, Vector2(55, 50), str(index + 1))
		slot.chosen.connect(func(chosen: int) -> void: action_requested.emit("equip", [chosen]))
		row.add_child(slot)
		quick_slots.append(slot)
	quick_hint = _label("", 13, DIM)
	quick_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(quick_hint)

func _build_inventory_hotbar(parent: VBoxContainer) -> void:
	parent.add_child(HSeparator.new())
	var row := _row(6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(row)
	var caption := _label(_t("Быстрый доступ", "Hotbar"), 17, GOLD, true)
	caption.name = "InventoryQuickLabel"
	row.add_child(caption)
	for index in range(QUICK_COUNT):
		var slot := _slot(index, Vector2(55, 46), str(index + 1))
		slot.can_drag = true
		slot.chosen.connect(select_slot)
		slot.used.connect(_wear_from)
		slot.gear_returned.connect(func(gear_slot: String) -> void: action_requested.emit("unwear", [gear_slot]))
		row.add_child(slot)
		inventory_quick_slots.append(slot)

func _build_inventory() -> void:
	pane = _plate(INK, EDGE, Vector4(23, 18, 23, 19))
	pane.mouse_filter = Control.MOUSE_FILTER_STOP
	_pin(pane, Vector2(0.5, 0.5), Rect2(-484, -364, 968, 664))
	var stack := _column(12)
	inventory_page = stack
	pane.add_child(stack)
	guide = Guide.new()
	pane.add_child(guide)
	guide.setup(language, _item_name)
	guide.closed.connect(close_guide)
	guide.hide()
	var heading := _row(18)
	stack.add_child(heading)
	var title := _label(_t("Инвентарь", "Inventory"), 33, BONE, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(Royal.image("inventory", Vector2(25, 25)))
	heading.add_child(title)
	guide_button = _button(_t("Книга ремёсел", "Crafting handbook"), true)
	guide_button.tooltip_text = _t("Где добывать и как изготавливать предметы", "Where to find items and how to make them")
	guide_button.pressed.connect(open_guide)
	heading.add_child(guide_button)
	heading.add_child(_label(_t("До %d в стопке", "Up to %d per stack") % PACK.STACK_LIMIT, 15, GOLD))
	close_button = _button("", false)
	Royal.close(close_button)
	close_button.tooltip_text = _t("Закрыть инвентарь (I)", "Close inventory (I)")
	close_button.pressed.connect(func() -> void: inventory_closed.emit())
	heading.add_child(close_button)
	stack.add_child(HSeparator.new())
	var columns := _row(22)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(columns)
	var left := _column(9)
	columns.add_child(left)
	var pack_row := _row(9)
	left.add_child(pack_row)
	var pack_title := _label(_t("Сумка", "Backpack"), 22, GOLD, true)
	pack_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pack_row.add_child(pack_title)
	capacity_label = _label("", 14, DIM)
	pack_row.add_child(capacity_label)
	left.add_child(_label(_t("Перетащите предмет в ячейку или на нижнюю панель.", "Drag items between slots or onto the hotbar."), 14, DIM))
	var bag_scroll := ScrollContainer.new()
	bag_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bag_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bag_scroll.custom_minimum_size.y = 75.0
	bag_scroll.follow_focus = true
	left.add_child(bag_scroll)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 7)
	bag_scroll.add_child(grid)
	for index in range(QUICK_COUNT, SLOT_COUNT):
		var slot := _slot(index, Vector2(65, 59), "")
		slot.can_drag = true
		slot.chosen.connect(select_slot)
		slot.used.connect(_wear_from)
		slot.gear_returned.connect(func(gear_slot: String) -> void: action_requested.emit("unwear", [gear_slot]))
		grid.add_child(slot)
		bag_slots.append(slot)
	left.add_child(HSeparator.new())
	selected_title = _label("", 18, BONE, true)
	left.add_child(selected_title)
	var actions := _row(7)
	left.add_child(actions)
	actions.add_child(_label(_t("Кол-во", "Qty"), 13, DIM))
	amount_box = SpinBox.new()
	amount_box.custom_minimum_size = Vector2(67, 36)
	amount_box.min_value = 1
	amount_box.max_value = 1
	amount_box.step = 1
	amount_box.tooltip_text = _t("Количество", "Quantity")
	amount_box.get_line_edit().add_theme_color_override("font_color", BONE)
	amount_box.value_changed.connect(func(_value: float) -> void: _refresh_selected())
	actions.add_child(amount_box)
	all_button = _button(_t("Всё", "All"), false)
	all_button.tooltip_text = _t("Указать всю стопку", "Select the entire stack")
	all_button.pressed.connect(func() -> void: amount_box.value = amount_box.max_value)
	actions.add_child(all_button)
	split_button = _button(_t("Разделить", "Split"), false)
	split_button.tooltip_text = _t("Переместить указанное количество в свободную ячейку", "Move the chosen number into an empty slot")
	split_button.pressed.connect(func() -> void: _emit_amount_action("slot_split"))
	actions.add_child(split_button)
	drop_button = _button(_t("Выбросить", "Drop"), true)
	drop_button.pressed.connect(func() -> void: _emit_amount_action("slot_drop"))
	actions.add_child(drop_button)
	selected_note = _label("", 13, DIM)
	selected_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(selected_note)
	use_consumable = _button(_t("Использовать снадобье", "Use remedy"), true)
	use_consumable.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	use_consumable.pressed.connect(func() -> void: action_requested.emit("use_item", [str(_entry(selected).get("item", ""))]))
	var personal_actions := _row(7)
	left.add_child(personal_actions)
	personal_actions.add_child(use_consumable)
	upgrade_button = _button(_t("Улучшить оружие", "Upgrade weapon"), true)
	upgrade_button.pressed.connect(func() -> void: action_requested.emit("upgrade_weapon", [selected, str(_entry(selected).get("item", ""))]))
	personal_actions.add_child(upgrade_button)
	columns.add_child(VSeparator.new())
	var right := _column(8)
	right.custom_minimum_size.x = 560
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	mode_tabs = _row(8)
	right.add_child(mode_tabs)
	var pages := ButtonGroup.new()
	equipment_tab = _button(_t("Персонаж", "Character"), false)
	crafting_tab = _button(_t("Создать вручную", "Craft by hand"), false)
	for tab: Button in [equipment_tab, crafting_tab]:
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.add_theme_stylebox_override("pressed",Royal.tone("ember", Vector4(13, 4, 13, 4)))
		tab.button_group = pages
		mode_tabs.add_child(tab)
	equipment_tab.pressed.connect(_show_recipes.bind(false))
	crafting_tab.pressed.connect(_show_recipes.bind(true))
	_build_equipment(right)
	recipe_page = _column(8)
	recipe_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(recipe_page)
	recipe_title = _label("", 23, GOLD, true)
	recipe_page.add_child(recipe_title)
	var scroll := ScrollContainer.new()
	recipe_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	recipe_page.add_child(scroll)
	var recipes := _column(8)
	recipes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(recipes)
	_build_garden(recipes)
	for item in PACK.RECIPES:
		_build_recipe(recipes, item, PACK.RECIPES[item])
	use_hint = _label("", 14, DIM)
	use_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	recipe_page.add_child(use_hint)
	_update_use_hint()
	_build_inventory_hotbar(stack)

func _build_equipment(parent: VBoxContainer) -> void:
	equipment_page = _column(8)
	equipment_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(equipment_page)
	var stage := _row(10)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	equipment_page.add_child(stage)
	var left := _column(5)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	stage.add_child(left)
	for id: String in LEFT_SLOTS:
		left.add_child(_gear_slot(id))
	avatar_preview = CharacterPreview.new()
	avatar_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	avatar_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.add_child(avatar_preview)
	avatar_preview.come_closer()
	var right := _column(5)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	stage.add_child(right)
	garment_slot = GarmentSlot.new()
	garment_slot.shadow = "clothing"
	garment_slot.focus_mode = Control.FOCUS_NONE
	skin_slot(garment_slot)
	garment_slot.pressed.connect(_change_clothing)
	garment_slot.dress_requested.connect(func(source: int) -> void: action_requested.emit("wear", [source]))
	right.add_child(garment_slot)
	for id: String in RIGHT_SLOTS:
		right.add_child(_gear_slot(id))
	held_slot = _slot(0, Vector2(62, 56), "")
	held_slot.can_drag = true
	held_slot.chosen.connect(select_slot)
	right.add_child(held_slot)
	_build_stats(stage)

func _gear_slot(id: String) -> GearSlot:
	var slot := GearSlot.new()
	slot.name = "Gear_" + id
	slot.gear_slot = id
	slot.shadow = SLOT_SHADOWS[id]
	slot.focus_mode = Control.FOCUS_NONE
	slot.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	skin_slot(slot)
	slot.pressed.connect(select_gear.bind(id))
	slot.dress_requested.connect(func(source: int, target: String) -> void: action_requested.emit("wear", [source, target]))
	slot.undress_requested.connect(func(target: String) -> void: action_requested.emit("unwear", [target]))
	gear_slots[id] = slot
	return slot

func _build_stats(parent: Control) -> void:
	var plate := _plate(CELL, EDGE, Vector4(13, 10, 13, 11))
	plate.custom_minimum_size.x = 218
	parent.add_child(plate)
	var column := _column(5)
	plate.add_child(column)
	character_name = _label("", 20, BONE, true)
	character_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(character_name)
	column.add_child(HSeparator.new())
	for id: String in STAT_ROWS:
		var row := _row(6)
		column.add_child(row)
		var title := _label(_t(STAT_ROWS[id][0], STAT_ROWS[id][1]), 14, DIM)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		stat_values[id] = _label("", 15, BONE)
		row.add_child(stat_values[id])
		stat_changes[id] = _label("", 14, BETTER)
		row.add_child(stat_changes[id])
	stats_hint = _label("", 12, DIM)
	stats_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats_hint.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	column.add_child(stats_hint)
	clothing_button = _button(_t("Надеть одежду", "Equip clothing"), true)
	clothing_button.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	clothing_button.pressed.connect(_change_clothing)
	column.add_child(clothing_button)

func _refresh_equipment(player: Dictionary) -> void:
	var held_entry := _entry(equipped)
	var held := str(held_entry.get("item", ""))
	character_name.text = str(player.get("name", _t("Выживший", "Survivor")))
	garment_slot.refresh(worn_clothing, 1 if not worn_clothing.is_empty() else 0, false, false)
	garment_slot.tooltip_text = _slot_caption(_t("Одежда", "Outfit"), _item_name(worn_clothing))
	for id in gear_slots:
		var item := str(worn_gear.get(id, ""))
		gear_slots[id].refresh(item, 0 if item.is_empty() else 1, id == selected_gear, false)
		gear_slots[id].tooltip_text = _slot_caption(Gear.slot_name(id, language), _slot_description({"item": item}) if not item.is_empty() else "")
	held_slot.index = equipped
	held_slot.refresh(held, int(held_entry.get("qty", 0)), false, not held.is_empty(), PACK.remaining_durability(held_entry))
	held_slot.tooltip_text = _slot_caption(_t("В руках", "In hand"), _slot_description(held_entry))
	_refresh_preview()

func _refresh_preview() -> void:
	if pane.visible and equipment_page.visible and inventory_page.visible:
		var held := str(_entry(equipped).get("item", ""))
		avatar_preview.set_equipment(hero.get("appearance", {}), worn_clothing, Items.base_item(held),
			CharacterPreview.Avatar.is_undressed(hero), worn_gear)

func _slot_caption(title: String, content: String) -> String:
	return "%s · %s" % [title, content if not content.is_empty() else _t("пусто", "empty")]

## The numbers of the hero with the given outfit, in the units of the panel.
func _stats(wearer: Dictionary, garment: String) -> Dictionary:
	var held := str(_entry(equipped).get("item", ""))
	var base := float(Items.BOW_DAMAGE) if held == "bow" else Items.melee_damage(held)
	return {
		"level": Heroes.level(wearer),
		"attack": base * Clans.bonus(clan, "damage") * (1.0 + Heroes.gain(wearer, "might") + Gear.total(wearer, "damage")),
		"armor": minf(Gear.total(wearer, "armor"), Gear.MAX_ARMOR),
		"health": Heroes.max_health(wearer),
		"stamina": 100.0,
		"speed": 100.0 * (1.0 + Heroes.gain(wearer, "stride") + Gear.total(wearer, "speed")),
		"breath": 100.0 * (1.0 - Heroes.gain(wearer, "breath") - Gear.total(wearer, "breath")),
		"warmth": 100.0 * float(Services.GARMENT_CHILL.get(garment, 1.0)) * (1.0 - Gear.total(wearer, "warmth")),
	}

## Shows the numbers of the hero and how the selected thing would change them.
func _refresh_stats(item: String) -> void:
	var now := _stats(hero, worn_clothing)
	var trial := hero.duplicate()
	var garment := worn_clothing
	if Gear.ITEMS.has(item) and item not in worn_gear.values():
		trial.gear = worn_gear.duplicate()
		trial.gear[Gear.slot_for(item, worn_gear)] = item
	elif item in PACK.GARMENTS:
		garment = item
	var then := _stats(trial, garment)
	for id in stat_values:
		var value := float(now[id])
		var shown := str(roundi(value))
		match id:
			"attack": shown = String.num(value, 1).trim_suffix(".0")
			"health": shown = "%d / %d" % [ceili(float(hero.get("health", value))), roundi(value)]
			"stamina": shown = "%d / 100" % floori(float(hero.get("stamina", 100.0)))
			"armor", "speed", "breath", "warmth": shown += "%"
		stat_values[id].text = shown
		var change := float(then[id]) - value
		var label := stat_changes[id]
		label.visible = absf(change) >= 0.05
		if label.visible:
			label.text = ("+" if change > 0.0 else "−") + String.num(absf(change), 1).trim_suffix(".0")
			label.add_theme_color_override("font_color", BETTER if (change > 0.0) != (id in LESS_IS_BETTER) else WORSE)
	stats_hint.visible = not clothing_button.visible
	stats_hint.text = _t("Перетащите броню из сумки в слот или щёлкните по ней дважды.", "Drag armour from the bag to a slot or double-click it.")

func _wear_from(index: int) -> void:
	var item := str(_entry(index).get("item", ""))
	if Gear.ITEMS.has(item) or item in PACK.GARMENTS:
		action_requested.emit("wear", [index])

func _change_clothing() -> void:
	var garment := str(_entry(selected).get("item", ""))
	if Gear.ITEMS.has(garment) or garment in PACK.GARMENTS and garment != worn_clothing:
		action_requested.emit("wear", [selected])
	elif worn_gear.has(selected_gear):
		action_requested.emit("unwear", [selected_gear])
	elif not worn_clothing.is_empty():
		action_requested.emit("unwear", [])

func _show_recipes(show: bool) -> void:
	mode_tabs.visible = station_id.is_empty()
	use_hint.visible = station_id.is_empty()
	equipment_tab.set_pressed_no_signal(not show)
	crafting_tab.set_pressed_no_signal(show)
	equipment_page.visible = not show
	recipe_page.visible = show
	recipe_scroll.scroll_vertical = 0
	_refresh_preview()

func _build_garden(parent: Control) -> void:
	garden_panel = _plate(CELL, EDGE, Vector4(12, 9, 12, 9))
	parent.add_child(garden_panel)
	var contents := _column(6)
	garden_panel.add_child(contents)
	garden_status = _label("", 15, GOLD)
	contents.add_child(garden_status)
	plant_herbs = _button(_t("Посеять травы · 1 семя", "Sow herbs · 1 seed"), true)
	plant_herbs.pressed.connect(func() -> void: action_requested.emit("plant", ["herbs", station_id]))
	contents.add_child(plant_herbs)
	plant_cotton = _button(_t("Посеять хлопок · семя и хлопок", "Sow cotton · 1 seed and 1 cotton"), true)
	plant_cotton.pressed.connect(func() -> void: action_requested.emit("plant", ["cotton", station_id]))
	contents.add_child(plant_cotton)
	gather_crop = _button(_t("Собрать урожай", "Harvest crop"), true)
	gather_crop.pressed.connect(func() -> void: action_requested.emit("harvest_crop", [station_id]))
	contents.add_child(gather_crop)
	garden_panel.hide()

func _build_recipe(parent: Control, item: String, cost: Dictionary) -> void:
	var card := _plate(CELL, EDGE, Vector4(12, 9, 12, 9))
	recipe_cards[item] = card
	parent.add_child(card)
	var column := _column(6)
	card.add_child(column)
	var body := _row(9)
	column.add_child(body)
	var icon := _item_texture(item, Vector2(43, 43))
	body.add_child(icon)
	var details := _column(2)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(details)
	var result := _item_name(item)
	var output_amount := PACK.output_amount(item)
	if output_amount > 1:
		result += " ×%d" % output_amount
	details.add_child(_label(result, 17, BONE, true))
	var use := _label(_item_use(item), 13, DIM)
	use.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(use)
	var bar := _row(6)
	column.add_child(bar)
	var cost_bar := _row(10)
	cost_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(cost_bar)
	for ingredient in cost:
		var amount := _row(3)
		amount.mouse_filter = Control.MOUSE_FILTER_PASS
		amount.tooltip_text = _item_name(ingredient)
		amount.add_child(_item_texture(ingredient, Vector2(19, 20)))
		var quantity := str(cost[ingredient])
		if ingredient == "log":
			quantity = "%s × %s" % [quantity, _item_name(ingredient)]
		amount.add_child(_label(quantity, 15, BONE))
		cost_bar.add_child(amount)
	var button_text := _t("Создать", "Craft")
	match item:
		"wood":
			button_text = _t("Распилить", "Saw")
		"firewood":
			button_text = _t("Расколоть", "Split")
		"plank":
			button_text = _t("Распилить", "Saw")
		"iron_ingot":
			button_text = _t("Выплавить", "Smelt")
		"animal_fat":
			button_text = _t("Обменять", "Trade")
	var craft_button := _button(button_text, true)
	craft_button.custom_minimum_size = Vector2(93, 31)
	craft_button.pressed.connect(func() -> void:
		if recipe_page.visible and card.visible:
			var args := [item]
			if not station_id.is_empty():
				args.append(station_id)
			action_requested.emit("craft", args))
	recipe_buttons[item] = craft_button
	bar.add_child(craft_button)

func _emit_amount_action(action: String) -> void:
	if amount_box.get_line_edit().has_focus():
		amount_box.apply()
	if not _entry(selected).is_empty():
		action_requested.emit(action, [selected, int(amount_box.value)])

func _slot(index: int, minimum: Vector2, key: String) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.index = index
	slot.key_label = key
	slot.custom_minimum_size = minimum
	slot.focus_mode = Control.FOCUS_NONE
	slot.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	skin_slot(slot)
	slot.pressed.connect(func() -> void: slot.chosen.emit(slot.index))
	slot.moved.connect(func(source: int, target: int) -> void:
		select_slot(target)
		action_requested.emit("slot_move", [source, target]))
	return slot

static func skin_slot(slot: Button) -> void:
	for state in ["normal", "disabled"]:
		slot.add_theme_stylebox_override(state, Royal.cell())
	for state in ["hover", "pressed", "hover_pressed"]:
		slot.add_theme_stylebox_override(state, Royal.cell("hover"))
	slot.add_theme_stylebox_override("focus", Royal.flat(Color.TRANSPARENT, GOLD, 1, Vector4.ZERO, Royal.SLOT_RADIUS))

func _entry(index: int) -> Dictionary:
	if index < 0 or index >= bag.size() or not bag[index] is Dictionary:
		return {}
	return bag[index]

func _item_name(item: String) -> String:
	return item_name(item, language)

static func item_name(item: String, selected_language: String) -> String:
	var base := Items.base_item(item)
	var names: Array = ITEM_NAMES.get(base, [base, base])
	var label: String = names[0 if selected_language == "ru" else 1]
	var level := Items.weapon_level(item)
	return "%s %s" % [label, "II" if level == 2 else "III"] if level > 1 else label

func open_station(id: String, frame: Dictionary, own_id: String) -> void:
	if frame.get("craft_stations", {}).has(id):
		station_id = id
		_show_recipes(true)
		refresh(frame, own_id)

func _item_use(item: String) -> String:
	if Gear.ITEMS.has(item):
		return _gear_note(item)
	match item:
		"axe": return _t("Рубит деревья. Ветки можно заменить древесиной.", "Fells trees. Timber can replace branches in this recipe.")
		"wood": return _t("Из бревна. Для строительства и крафта.", "From a log. Used to build and craft.")
		"firewood": return _t("Расколоть бревно на дрова.", "Split a log into firewood.")
		"pickaxe": return _t("Добывает камень и железную руду из залежей", "Mines deposits of stone and iron ore")
		"bow": return _t("Выберите лук на панели быстрого доступа. На выстрел нужна одна стрела.",
			"Select the bow on the hotbar. Each shot requires one arrow.")
		"arrow": return _t("Боеприпас для лука.", "Ammunition for the bow.")
		"iron_pickaxe": return _t("Металлический инструмент для камня и руды", "Metal tool for stone and ore deposits")
		"camp_meal", "fried_eggs", "roast_chicken", "roast_meat", "roast_venison", "meal": return _t("Утоляет голод, восстанавливает здоровье и выносливость", "Satisfies hunger and restores health and stamina")
		"cloth": return _t("Ткань из хлопка", "Cotton fabric")
		"clothing": return _t("Портной шьёт одежду из ткани", "The tailor sews clothing from cloth")
		"metal_parts": return _t("Металлические детали из слитка", "Metal parts forged from an ingot")
		"shovel", "iron_shovel": return _t("Выкапывает глину и рвы у воды", "Digs clay and trenches beside water")
		"stone_knife": return _t("Лёгкое оружие ближнего боя", "Light melee weapon")
		"stone_sword": return _t("Бьёт сильнее ножа", "Strikes harder than a knife")
		"iron_knife", "iron_sword": return _t("Урон в ближнем бою: %d", "Melee damage: %d") % int(Items.melee_damage(item))
		"dawn_blade": return _t("Урон в ближнем бою: %d. Такой не выковать, его нашли в шахте Падшего короля.", "Melee damage: %d. No smith can forge it, it was found in the Mine of the Lost King.") % int(Items.melee_damage(item))
		"iron_shield": return _t("Выберите на панели и удерживайте ПКМ для усиленного блока.", "Select on the hotbar and hold RMB to strengthen your block.")
		"rope": return _t("Свивается вручную из волокон", "Twist by hand from plant fibers")
		"plank": return _t("Из бревна на плотницком дворе", "Saw a log at the timber yard")
		"iron_ingot": return _t("Из железной руды", "Smelt from iron ore")
		"nails": return _t("Из железного слитка", "Forge from an iron ingot")
		"raw_meat": return _t("Добывается с диких свиней. Жарится на костре или на кухне.", "Hunted from wild pigs. Roast over a campfire or at the kitchen.")
		"raw_chicken": return _t("Добывается с диких кур. Жарится на костре или на кухне.", "Hunted from wild chickens. Roast over a campfire or at the kitchen.")
		"raw_venison": return _t("Добывается с оленей. Жарится на костре или на кухне.", "Hunted from deer. Roast over a campfire or at the kitchen.")
		"eggs": return _t("Жарятся на костре или на кухне.", "Fry over a campfire or at the kitchen.")
		"wolf_hide": return _t("Портной шьёт из шкур стёганую одежду, накидку и амулет.", "The tailor makes padded clothing, a mantle and an amulet from pelts.")
		"bear_hide": return _t("Из двух шкур портной шьёт плащ медвежатника, самый тёплый. Шкуры лежат в Медвежьем распадке.", "The tailor makes a bear hunter’s cloak, the warmest one, from two pelts. They lie in Bear hollow.")
		"pig_hide", "deer_hide": return _t("Портной выделывает шкуру с водой.", "The tailor cures the hide with water.")
		"chicken_skin", "feather": return _t("Для стёганой одежды у портного.", "Used for padded clothing at the tailor.")
		"animal_fat": return _t("Добывается со свиней, волков и медведя или меняется на верёвки у торговца.", "Obtain from pigs, wolves and the bear or barter for rope at the trader.")
		"remedy": return _t("Из лечебных трав", "Prepare from medicinal herbs")
		"bandage": return _t("Восстанавливает здоровье", "Restores health")
	return ""

static func item_icon(item: String) -> Texture2D:
	return ICONS.texture(item)

func _item_texture(item: String, minimum: Vector2) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = item_icon(item)
	icon.custom_minimum_size = minimum
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon

func _pin(control: Control, anchor: Vector2, box: Rect2) -> void:
	add_child(control)
	control.anchor_left = anchor.x
	control.anchor_right = anchor.x
	control.anchor_top = anchor.y
	control.anchor_bottom = anchor.y
	control.offset_left = box.position.x
	control.offset_top = box.position.y
	control.offset_right = box.end.x
	control.offset_bottom = box.end.y
	if control is PanelContainer:
		Royal.keep_fit(control)

func _plate(fill: Color, line: Color, padding: Vector4) -> PanelContainer:
	var plate := PanelContainer.new()
	var style: StyleBox = Royal.card(padding) if fill == INK else Royal.inset(padding)
	plate.add_theme_stylebox_override("panel", style)
	return plate

func _button(title: String, accented: bool) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 35
	button.add_theme_font_size_override("font_size", 14)
	Royal.button(button, accented)
	return button

func _label(value: String, font_size: int, tint: Color, display := false) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	if display:
		label.add_theme_font_override("font", display_font)
	return label

func _row(gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", gap)
	return row

func _column(gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", gap)
	return column

func _t(ru: String, en: String) -> String:
	return ru if language == "ru" else en
