extends Control

signal ui_action(action: String, value: String)

const Royal = preload("res://art/royal/royal.gd")
const INK := Royal.INK
const SURFACE := Royal.SURFACE
const EDGE := Royal.EDGE
const GOLD := Royal.GOLD
const BONE := Royal.BONE
const DIM := Royal.DIM
const DEFAULT_SIZE := 16
const Economy = preload("res://scripts/economy_catalog.gd")
const InventoryUI = preload("res://scripts/inventory_ui.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const World = preload("res://scripts/world_system.gd")
const Fog = preload("res://scripts/fog_of_war_manager.gd")
const MAP_FOG_SHADER = preload("res://art/map_fog.gdshader")
const BUILD_CATEGORIES := {
	"village": ["Деревня", "Village"], "production": ["Производство", "Production"],
	"farming": ["Фермерство", "Farming"], "social": ["Общественные", "Social"], "decor": ["Декор", "Decor"],
}
class TerrainMap extends Control:
	const LAND := {
		"plain": Color("6e7752"), "forest": Color("3f6149"), "hill": Color("8a8460"),
		"mountain": Color("777970"), "river": Color("436c70"), "water": Color("35585d"),
		"swamp": Color("5d7057"),
	}
	var world: RefCounted
	var center := Vector2i.ZERO
	var known: Dictionary = {}
	var warnings: Dictionary = {}
	var camps: Dictionary = {}
	var identity := ""
	var radius := 26
	var show_world := false
	var overview_texture: ImageTexture
	var overview_area := Rect2i()
	var fog: Fog
	var fog_revision := -1
	var fog_overlay: TextureRect
	var fog_material: ShaderMaterial

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		fog_overlay = TextureRect.new()
		fog_overlay.name = "FogOfWar"
		fog_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fog_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fog_overlay.stretch_mode = TextureRect.STRETCH_SCALE
		fog_material = ShaderMaterial.new()
		fog_material.shader = MAP_FOG_SHADER
		fog_overlay.material = fog_material
		add_child(fog_overlay)
		fog_overlay.hide()

	func update_map(source: RefCounted, frame: Dictionary, own_id: String, visibility: Fog = null) -> void:
		var player: Dictionary = frame.get("players", {}).get(own_id, {})
		var next_center := Vector2i(roundi(float(player.get("x", 0))), roundi(float(player.get("y", 0))))
		var next_known: Dictionary = frame.get("known_settlements", {})
		var next_warnings: Dictionary = frame.get("map_marks", {})
		var next_camps: Dictionary = frame.get("camps", {})
		if not frame.has("map_marks"):
			for id: String in frame.get("buildings", {}):
				var building: Dictionary = frame.buildings[id]
				if building.get("type") == "warning_sign" and float(building.get("progress", 0.0)) >= 100.0 and building.get("marked", true):
					next_warnings[id] = building
		var next_fog_revision := visibility.revision if visibility != null else -1
		if world == source and center == next_center and known == next_known and warnings == next_warnings \
				and camps == next_camps and identity == own_id and fog == visibility and fog_revision == next_fog_revision:
			return
		if world != source:
			overview_texture = null
		world = source
		center = next_center
		known = next_known
		warnings = next_warnings
		camps = next_camps
		identity = own_id
		fog = visibility
		fog_revision = next_fog_revision
		queue_redraw()

	func _draw() -> void:
		if world == null or size.x < 2.0 or size.y < 2.0:
			return
		var count := radius * 2 + 1
		var area := Rect2i(center - Vector2i(radius, radius), Vector2i(count, count))
		var compact: bool = show_world and world.layout_revision >= World.COMPACT_LAYOUT
		if compact:
			area = World.COMPACT_BOUNDS
		var cell_size := minf(size.x / area.size.x, size.y / area.size.y)
		var board := Vector2(area.size) * cell_size
		var origin := (size - board) * 0.5
		var board_rect := Rect2(origin, board)
		var map_zero := origin + (Vector2.ONE * 0.5 - Vector2(area.position)) * cell_size
		if overview_texture == null or overview_area != area:
			var terrain_image := Image.create_empty(area.size.x, area.size.y, false, Image.FORMAT_RGB8)
			for y in range(area.size.y):
				for x in range(area.size.x):
					terrain_image.set_pixel(x, y, tile_color(area.position + Vector2i(x, y)))
			if overview_texture != null and overview_texture.get_size() == Vector2(area.size):
				overview_texture.update(terrain_image)
			else:
				overview_texture = ImageTexture.create_from_image(terrain_image)
			overview_area = area
		draw_texture_rect(overview_texture, board_rect, false)
		if not compact:
			for offset in range(0, count + 1, 8):
				var line := float(offset) * cell_size
				var grid := Color(0.07, 0.08, 0.06, 0.20)
				draw_line(origin + Vector2(line, 0), origin + Vector2(line, board.y), grid)
				draw_line(origin + Vector2(0, line), origin + Vector2(board.x, line), grid)
		for id in known:
			var settlement: Dictionary = known[id]
			var marker := map_zero + Placement.point(settlement) * cell_size
			if not board_rect.has_point(marker):
				continue
			var tint := Color("f6d291") if id == identity else Color("dd946e")
			draw_circle(marker, 5.5, Color("252820"))
			draw_circle(marker, 3.3, tint)
		for warning: Dictionary in warnings.values():
			var marker := map_zero + Placement.point(warning) * cell_size
			if not board_rect.has_point(marker):
				continue
			draw_colored_polygon(PackedVector2Array([marker + Vector2(0, -7), marker + Vector2(-6, 4), marker + Vector2(6, 4)]), Color("ed9d72"))
			draw_line(marker + Vector2(0, -3), marker + Vector2(0, 1), Color("4a302a"), 1.4)
		for camp: Dictionary in camps.values():
			if int(camp.get("captives", 0)) <= 0:
				continue
			var marker := (map_zero + Placement.point(camp) * cell_size).round()
			if not board_rect.has_point(marker):
				continue
			var outline := PackedVector2Array([marker + Vector2.UP * 7.0, marker + Vector2.RIGHT * 7.0,
				marker + Vector2.DOWN * 7.0, marker + Vector2.LEFT * 7.0])
			var tint := Color("e18d74") if int(camp.get("remaining", 0)) > 0 else Color("f6d291")
			draw_colored_polygon(outline, Color("2c211c"))
			draw_polyline(PackedVector2Array([outline[0], outline[1], outline[2], outline[3], outline[0]]), tint, 1.5, true)
			draw_line(marker + Vector2(-1.5, -2.0), marker + Vector2(-1.5, 2.0), tint)
			draw_line(marker + Vector2(1.5, -2.0), marker + Vector2(1.5, 2.0), tint)
		var avatar := map_zero + Vector2(center) * cell_size
		draw_arc(avatar, 7.0, 0.0, TAU, 16, Color("282a1d"), 2.4, true)
		draw_arc(avatar, 5.6, 0.0, TAU, 16, Color("faefc8"), 1.8, true)
		draw_rect(board_rect, Color("91845d"), false, 1.0)
		_draw_fog(area, board_rect)

	func _draw_fog(area: Rect2i, board_rect: Rect2) -> void:
		fog_overlay.visible = fog != null and fog.texture != null
		if not fog_overlay.visible:
			return
		fog_overlay.position = board_rect.position
		fog_overlay.size = board_rect.size
		fog_overlay.texture = fog.texture
		fog_material.set_shader_parameter("board_origin", Vector2(area.position))
		fog_material.set_shader_parameter("board_size", Vector2(area.size))
		fog_material.set_shader_parameter("fog_origin", Vector2(fog.bounds.position))
		fog_material.set_shader_parameter("fog_size", Vector2(fog.bounds.size))

	func tile_color(tile: Vector2i) -> Color:
		var terrain: String = world.terrain(tile)
		var tint: Color = LAND.get(terrain, Color("515747"))
		return tint.darkened(0.10) if posmod(tile.x * 13 + tile.y * 7, 5) == 0 else tint

var language := "ru"
var display_font := Royal.FACE
var panel_buttons: Dictionary = {}
var panel_views: Dictionary = {}
var active_panel := ""
var health_bar: ProgressBar
var stamina_bar: ProgressBar
var health_value: Label
var stamina_value: Label
var survivor: Label
var needs: Label
var timber: Label
var stone: Label
var world_time: Label
var raid_badge: PanelContainer
var raid_count: Label
var coords: Label
var settled_name: Label
var settlement_stock: Label
var settlement_status: Label
var settlement_controls: VBoxContainer
var founding_hint: Label
var founding_cost: Label
var placement_hint: Label
var build_buttons: Dictionary = {}
var build_rows: Dictionary = {}
var build_category_sections: Dictionary = {}
var build_costs: Dictionary = {}
var preview_info: PanelContainer
var preview_title: Label
var preview_cost: Label
var preview_status: Label
var found_option: Button
var rescue_option: Button
var ledger_option: Button
var stock_picker: OptionButton
var stock_amount: Label
var stock_values: Dictionary = {}
var nearby_storage_id := ""
var open_storage_button: Button
var interaction_panel: VBoxContainer
var interaction_title: Label
var interaction_status: Label
var interaction_actions: VBoxContainer
var interaction_stock: VBoxContainer
var interaction_keys: Array = []
var strategy_button: Button
var invite_button: Button
var bindings := {}
var strategy_active := false
var steam_actions: HBoxContainer
var map_summary: Label
var mini_map: TerrainMap
var main_map: TerrainMap
var map_source: RefCounted
var map_frame: Dictionary = {}
var map_player := ""
var map_fog: Fog
var starter_tip: PanelContainer
var starter_label: Label
var starter_hint := ""
var interaction_hint := ""
var toast: PanelContainer
var toast_label: Label
var toast_remaining := 0.0

func setup(selected_language: String) -> void:
	language = selected_language
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Royal.theme()
	set_process(false)
	_build_header()
	_build_vitals()
	_build_minimap()
	_build_navigation()
	_build_panels()
	_build_preview_info()
	starter_tip = _plate(INK, EDGE, Vector4(14, 6, 14, 6))
	_pin(starter_tip, 0.5, 0, Rect2(-298, 91, 596, 33))
	starter_label = _label("", 14, BONE)
	starter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	starter_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	starter_tip.add_child(starter_label)
	starter_tip.hide()
	toast = _plate(INK, EDGE, Vector4(18, 9, 18, 9))
	toast.z_index = 10
	_pin(toast, 0.5, 1.0, Rect2(-245, -208, 490, 49))
	toast_label = _label("", 15, BONE)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast.add_child(toast_label)
	toast.hide()

func refresh(frame: Dictionary, own_id: String, strategy: bool) -> void:
	var player: Dictionary = frame.get("players", {}).get(own_id, {})
	var pocket: Dictionary = frame.get("inventory", {})
	var available_materials: Dictionary = frame.get("available_materials", pocket)
	var stock: Dictionary = frame.get("stock", {})
	var settlement: Dictionary = frame.get("own_settlement", {})
	var has_settlement := not settlement.is_empty()
	var center_placed := has_settlement or int(frame.get("build_counts", {}).get("settlement_center", 0)) > 0
	var center_ready := bool(frame.get("completed", {}).get("settlement_center", false)) if frame.has("completed") else has_settlement
	var wood_count := int(pocket.get("wood", 0))
	var stone_count := int(pocket.get("stone", 0))
	var population := int(frame.get("population", 0))
	timber.text = "%s  %d" % [_t("Древесина", "Timber"), wood_count]
	var logs := int(pocket.get("log", 0))
	if logs > 0:
		timber.text += " · %s %d" % [_t("Брёвна", "Logs"), logs]
	stone.text = "%s  %d" % [_t("Камень", "Stone"), stone_count]
	survivor.text = str(player.get("name", _t("Выживший", "Survivor")))
	health_bar.value = float(player.get("health", 100))
	stamina_bar.value = float(player.get("stamina", 100))
	health_value.text = str(roundi(health_bar.value))
	stamina_value.text = str(roundi(stamina_bar.value))
	needs.text = _t("Тепло %d · Гигиена %d · Мораль %d", "Warmth %d · Hygiene %d · Morale %d") % [
		roundi(float(player.get("warmth", 70))), roundi(float(player.get("hygiene", 90))), roundi(float(player.get("morale", 50)))]
	var game_minutes := Calendar.minutes(float(frame.get("calendar_time", frame.get("game_time", 0.0))))
	var day_minutes := posmod(game_minutes, Calendar.MINUTES_PER_DAY)
	var clock_label := "%02d:%02d" % [floori(day_minutes / 60.0), day_minutes % 60]
	world_time.text = _t("День %d  ·  %s", "Day %d  ·  %s") % [floori(float(game_minutes) / Calendar.MINUTES_PER_DAY) + 1, clock_label]
	var raid: Dictionary = frame.get("raid", {})
	raid_badge.visible = raid.get("state") == "active"
	if raid_badge.visible:
		raid_count.text = _t("Бандитов осталось %d из %d", "Bandits remaining %d of %d") % [int(raid.get("remaining", 0)), int(raid.get("size", 0))]
	starter_tip.offset_top = 121 if raid_badge.visible else 91
	starter_tip.offset_bottom = 154 if raid_badge.visible else 124
	coords.text = "%d, %d" % [roundi(float(player.get("x", 0))), roundi(float(player.get("y", 0)))]
	if strategy != strategy_active:
		strategy_active = strategy
		_update_strategy_label()
	settled_name.text = str(settlement.get("name", _t("Поселение не основано", "No settlement founded")))
	settlement_status.text = _t("Жители %d · Доставлено %d\nСанитария %d%%", "Residents %d · Delivered %d\nSanitation %d%%") % [population, int(frame.get("delivered", 0)), roundi(float(settlement.get("sanitation", 75.0)))]
	settlement_stock.text = _t("Склад   %d древесины  /  %d камня", "Warehouse   %d timber  /  %d stone") % [int(stock.get("wood", 0)), int(stock.get("stone", 0))]
	found_option.visible = not center_placed
	founding_hint.visible = not center_ready
	founding_hint.text = _t("Подойдите ко входу и достройте центр.", "Approach the entrance and finish the center.") if center_placed else _t("Разместите центр на свободном участке.", "Place the center on an open footprint.")
	founding_cost.visible = not center_placed
	if not center_placed:
		var center_cost := cost_text(Economy.BUILDINGS.settlement_center.cost(), available_materials, "\n")
		founding_cost.text = _t("Центр деревни · есть / нужно", "Village center · have / need") + "\n" + center_cost
		found_option.tooltip_text = center_cost
	settlement_controls.visible = center_ready
	var settlement_panel: Control = panel_views["settlement"]
	settlement_panel.offset_bottom = 615 if center_ready else (295 if center_placed else 395)
	ledger_option.disabled = not bool(frame.get("resident_book", {}).get("available", false))
	found_option.disabled = center_placed
	_refresh_buildings(frame, available_materials, center_ready, center_placed)
	nearby_storage_id = _near_storage(frame, player)
	open_storage_button.visible = not nearby_storage_id.is_empty()
	if open_storage_button.visible:
		open_storage_button.text = _t("Открыть склад", "Open warehouse") if frame.storages[nearby_storage_id].type == "warehouse" else _t("Открыть сундук", "Open chest")
	map_summary.text = _t("Позиция  %s  ·  Поселения  %d", "Position  %s  ·  Settlements  %d") % [coords.text, frame.get("known_settlements", {}).size()]

func _refresh_buildings(frame: Dictionary, pocket: Dictionary, settled: bool, center_placed: bool) -> void:
	var open_categories := {}
	for kind: String in build_buttons:
		var definition: Resource = Economy.BUILDINGS[kind]
		var unlocked := Placement.progression_code(frame, definition).is_empty()
		build_rows[kind].visible = unlocked
		var button: Button = build_buttons[kind]
		button.disabled = not unlocked
		if not unlocked:
			continue
		open_categories[definition.category] = true
		var available := _has_cost(pocket, definition.cost())
		button.modulate = Color.WHITE if available else Color("b4b6a6")
		var details := cost_text(definition.cost(), pocket)
		button.tooltip_text = details
		var cost: Label = build_costs[kind]
		if cost.text != details:
			cost.text = details
	for category: String in build_category_sections:
		build_category_sections[category].visible = open_categories.has(category)
	if settled:
		placement_hint.text = _t("Выберите доступную постройку. Цены показаны в формате «есть / нужно».", "Choose an unlocked building. Costs show what you have and need.")
	elif center_placed:
		placement_hint.text = _t("Достройте центр деревни, чтобы открыть дома и другие постройки.", "Finish the village center to unlock houses and other buildings.")
	else:
		placement_hint.text = _t("Постройте центр деревни, чтобы основать поселение.", "Build the village center to found a settlement.")

func _has_cost(pocket: Dictionary, cost: Dictionary) -> bool:
	for item in cost:
		if int(pocket.get(item, 0)) < int(cost[item]):
			return false
	return true

func cost_text(cost: Dictionary, pocket: Dictionary = {}, separator := " · ") -> String:
	var parts := PackedStringArray()
	for item: String in cost:
		var label := InventoryUI.item_name(item, language)
		parts.append("%s %d / %d" % [label, int(pocket.get(item, 0)), int(cost[item])])
	return separator.join(parts)

func building_name(kind: String) -> String:
	return _building_name(kind)

func _building_name(kind: String) -> String:
	var definition: Resource = Economy.BUILDINGS.get(kind)
	if definition == null:
		return kind
	return _t(definition.name_ru, definition.name_en)

func set_map(world: RefCounted, frame: Dictionary, own_id: String, visibility: Fog = null) -> void:
	map_source = world
	map_frame = frame
	map_player = own_id
	map_fog = visibility
	if mini_map:
		mini_map.update_map(world, frame, own_id, map_fog)
	if main_map and active_panel == "map":
		main_map.update_map(world, frame, own_id, map_fog)

func show_panel(which: String) -> void:
	active_panel = which if panel_views.has(which) else ""
	starter_tip.visible = active_panel.is_empty() and not starter_label.text.is_empty()
	for key in panel_views:
		var view: Control = panel_views[key]
		view.visible = key == active_panel
	for key in panel_buttons:
		var button: Button = panel_buttons[key]
		button.add_theme_color_override("font_color", BONE if key == active_panel else DIM)
		button.add_theme_stylebox_override("normal", _button_face(Color("414234") if key == active_panel else SURFACE, GOLD if key == active_panel else EDGE))
	if active_panel == "map" and map_source != null:
		main_map.update_map(map_source, map_frame, map_player, map_fog)

func set_steam_lobby(active: bool) -> void:
	steam_actions.visible = active

func set_starter_hint(value: String) -> void:
	starter_hint = value
	_refresh_hint()

func set_interaction_hint(value: String) -> void:
	interaction_hint = value
	_refresh_hint()

func _refresh_hint() -> void:
	var hint := interaction_hint if not interaction_hint.is_empty() else starter_hint
	if starter_label.text != hint:
		starter_label.text = hint
	starter_tip.visible = active_panel.is_empty() and not hint.is_empty()

func set_bindings(labels: Dictionary) -> void:
	bindings = labels
	_set_shortcut(panel_buttons.inventory, _t("Инвентарь", "Inventory"), "inventory", "I")
	_set_shortcut(panel_buttons.build, _t("Строить", "Build"), "build", "B")
	_set_shortcut(panel_buttons.settlement, _t("Поселение", "Settlement"), "settlement", "O")
	_set_shortcut(panel_buttons.map, _t("Карта", "Map"), "map", "M")
	_set_shortcut(invite_button, _t("Пригласить", "Invite"), "invite", "F6")
	_update_strategy_label()

func _update_strategy_label() -> void:
	var caption := _t("Стратегия", "Strategy") if strategy_active else _t("Персонаж", "Character")
	_set_shortcut(strategy_button, caption, "mode", "Tab")

func _set_shortcut(button: Button, caption: String, action: String, fallback: String) -> void:
	var key: String = bindings.get(action, fallback)
	button.clip_text = true
	button.text = "%s  %s" % [caption, key]
	button.tooltip_text = "%s (%s)" % [caption, key]

func notify(message: String) -> void:
	if not toast or message.is_empty():
		return
	toast_label.text = message
	toast_remaining = 3.7
	toast.show()
	set_process(true)

func _process(delta: float) -> void:
	toast_remaining -= delta
	if toast_remaining <= 0.0:
		toast.hide()
		set_process(false)

func _build_header() -> void:
	var identity := _plate(INK, EDGE, Vector4(17, 10, 17, 10))
	_pin(identity, 0, 0, Rect2(20, 20, 248, 61))
	var brand := _row(9)
	brand.add_child(Royal.image("crest", Vector2(32, 27)))
	brand.add_child(_label("CROWN OF ASHES", 17, BONE, true))
	identity.add_child(brand)

	var resource_plate := _plate(INK, EDGE, Vector4(17, 8, 17, 8))
	_pin(resource_plate, 0.5, 0, Rect2(-222, 20, 444, 54))
	var resources := _row(10)
	resource_plate.add_child(resources)
	resources.add_child(Royal.image("wood", Vector2(28, 28)))
	timber = _label("", 16, BONE)
	timber.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resources.add_child(timber)
	var line := VSeparator.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resources.add_child(line)
	resources.add_child(Royal.image("stone", Vector2(28, 28)))
	stone = _label("", 16, BONE)
	stone.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resources.add_child(stone)
	raid_badge = _plate(Color("342019"), Color("966350"), Vector4(14, 5, 14, 5))
	_pin(raid_badge, 0.5, 0, Rect2(-174, 82, 348, 32))
	raid_count = _label("", 16, Color("ffd0b5"))
	raid_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	raid_badge.add_child(raid_count)
	raid_badge.hide()

	var clock := _plate(INK, EDGE, Vector4(13, 7, 13, 7))
	_pin(clock, 1, 0, Rect2(-299, 20, 160, 54))
	world_time = _label("", 15, BONE)
	world_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var time_row := _row(7)
	time_row.add_child(Royal.image("clock", Vector2(18, 18)))
	time_row.add_child(world_time)
	clock.add_child(time_row)
	var pause := _button(_t("Меню  Esc", "Menu  Esc"), "pause_menu", "")
	_pin(pause, 1, 0, Rect2(-127, 20, 107, 54))
	steam_actions = _row(9)
	_pin(steam_actions, 1, 0, Rect2(-299, 82, 279, 38))
	invite_button = _button(_t("Пригласить  F6", "Invite  F6"), "steam_invite", "")
	invite_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	steam_actions.add_child(invite_button)
	steam_actions.add_child(_button(_t("Копировать ID", "Copy lobby ID"), "steam_copy_lobby", ""))
	steam_actions.hide()

func _build_vitals() -> void:
	var plate := _plate(INK, EDGE, Vector4(14, 10, 14, 13))
	_pin(plate, 0, 1, Rect2(20, -163, 289, 137))
	var stack := _column(5)
	plate.add_child(stack)
	survivor = _label(_t("Выживший", "Survivor"), 18, BONE, true)
	survivor.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stack.add_child(survivor)
	var row := _row(8)
	stack.add_child(row)
	row.add_child(Royal.image("heart", Vector2(14, 14)))
	row.add_child(_label(_t("Здоровье", "Health"), 13, DIM))
	health_value = _small_amount(row)
	health_bar = _bar(Color("a15b4d"))
	stack.add_child(health_bar)
	row = _row(8)
	stack.add_child(row)
	row.add_child(Royal.image("bolt", Vector2(14, 14)))
	row.add_child(_label(_t("Выносливость", "Stamina"), 13, DIM))
	stamina_value = _small_amount(row)
	stamina_bar = _bar(Color("ad975b"))
	stack.add_child(stamina_bar)
	needs = _label("", 12, DIM)
	stack.add_child(needs)

func _build_minimap() -> void:
	var plate := _plate(INK, EDGE, Vector4(9, 7, 9, 8))
	_pin(plate, 1, 1, Rect2(-221, -252, 201, 226))
	var stack := _column(6)
	plate.add_child(stack)
	var row := _row(5)
	stack.add_child(row)
	row.add_child(Royal.image("compass", Vector2(16, 16)))
	var title := _label(_t("Окрестности", "Vicinity"), 16, BONE, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	coords = _label("", 13, DIM)
	row.add_child(coords)
	mini_map = TerrainMap.new()
	mini_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_map.custom_minimum_size = Vector2(180, 180)
	mini_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(mini_map)

func _build_navigation() -> void:
	var plate := _plate(INK, EDGE, Vector4(8, 7, 8, 7))
	_pin(plate, 0.5, 1, Rect2(-382, -80, 764, 54))
	var bar := _row(6)
	plate.add_child(bar)
	_nav(bar, _t("Инвентарь  I", "Inventory  I"), "inventory")
	_nav(bar, _t("Строить  B", "Build  B"), "build")
	_nav(bar, _t("Поселение  O", "Settlement  O"), "settlement")
	_nav(bar, _t("Карта  M", "Map  M"), "map")
	strategy_button = _button(_t("Персонаж  TAB", "Character  TAB"), "mode", "")
	strategy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strategy_button.size_flags_stretch_ratio = 1.18
	strategy_button.add_theme_font_size_override("font_size", 14)
	Royal.symbol(strategy_button, "mode", 14)
	bar.add_child(strategy_button)

func _build_panels() -> void:
	var building := _menu("build", _t("Строительство", "Construction"), Rect2(20, 101, 386, 594))
	placement_hint = _label("", 14, DIM)
	placement_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	building.add_child(placement_hint)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	building.add_child(scroll)
	var list := _column(7)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var ordered: Array[String] = ["settlement_center", "house", "player_house"]
	for kind: String in Economy.BUILDINGS:
		if kind not in ordered:
			ordered.append(kind)
	for category: String in BUILD_CATEGORIES:
		var names: Array = BUILD_CATEGORIES[category]
		var section := _column(7)
		list.add_child(section)
		build_category_sections[category] = section
		section.add_child(_label(_t(names[0], names[1]), 17, GOLD, true))
		for kind: String in ordered:
			var definition: Resource = Economy.BUILDINGS[kind]
			if definition.category != category or definition.function_id == "fence_upgrade":
				continue
			var block := _column(2)
			section.add_child(block)
			build_rows[kind] = block
			var option := _button(_building_name(kind), "select_build", kind)
			block.add_child(option)
			build_buttons[kind] = option
			var cost := _label(cost_text(definition.cost()), 13, DIM)
			cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			block.add_child(cost)
			build_costs[kind] = cost

	var village := _menu("settlement", _t("Поселение", "Settlement"), Rect2(20, 101, 390, 402))
	settled_name = _label(_t("Поселение не основано", "No settlement founded"), 20, GOLD, true)
	settled_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	village.add_child(settled_name)
	founding_hint = _label("", 14, DIM)
	founding_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	village.add_child(founding_hint)
	founding_cost = _label("", 15, BONE)
	village.add_child(founding_cost)
	found_option = _button(_t("Разместить центр деревни", "Place the village center"), "select_build", "settlement_center")
	village.add_child(found_option)
	settlement_controls = _column(10)
	village.add_child(settlement_controls)
	settlement_status = _label("", 15, DIM)
	settlement_controls.add_child(settlement_status)
	rescue_option = _button(_t("Найти пленных на карте", "Find captives on the map"), "panel", "map")
	rescue_option.tooltip_text = _t("Освободите людей в лагерях разбойников. Для новых жителей понадобятся свободные дома.", "Free people at bandit camps. New residents will need spare homes.")
	settlement_controls.add_child(rescue_option)
	ledger_option = _button(_t("Открыть книгу поселения", "Open the settlement ledger"), "resident_book", "")
	ledger_option.tooltip_text = _t("Книга находится у алтаря в центре деревни.", "The ledger is at the village altar.")
	settlement_controls.add_child(ledger_option)
	settlement_controls.add_child(HSeparator.new())
	settlement_stock = _label("", 15, BONE)
	settlement_controls.add_child(settlement_stock)
	open_storage_button = _button(_t("Открыть хранилище", "Open storage"), "open_storage", "")
	settlement_controls.add_child(open_storage_button)
	settlement_controls.add_child(_label(_t("Подойдите ко входу склада или сундука.", "Approach the entrance of a warehouse or chest."), 14, DIM))

	interaction_panel = _menu("building_use", _t("Постройка", "Building"), Rect2(20, 101, 396, 520))
	interaction_title = _label("", 21, GOLD, true)
	interaction_panel.add_child(interaction_title)
	interaction_status = _label("", 14, BONE)
	interaction_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	interaction_panel.add_child(interaction_status)
	interaction_actions = _column(7)
	interaction_panel.add_child(interaction_actions)
	interaction_stock = _column(6)
	interaction_panel.add_child(interaction_stock)
	_build_stock_selector(interaction_stock)
	interaction_stock.hide()

	var chart := _menu("map", _t("Карта региона", "Regional map"), Rect2(-295, 95, 590, 566), true)
	map_summary = _label("", 15, DIM)
	chart.add_child(map_summary)
	main_map = TerrainMap.new()
	main_map.radius = 35
	main_map.show_world = true
	main_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	main_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_map.custom_minimum_size = Vector2(450, 430)
	chart.add_child(main_map)
	chart.add_child(_label(_t("Круг — вы · Ромб — лагерь с пленными · Треугольник — опасность", "Circle — you · Diamond — camp with captives · Triangle — warning"), 14, DIM))

func _build_preview_info() -> void:
	preview_info = _plate(INK, EDGE, Vector4(14, 10, 14, 10))
	preview_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(preview_info, 0.5, 1.0, Rect2(-350, -209, 700, 101))
	var stack := _column(4)
	preview_info.add_child(stack)
	preview_title = _label("", 20, GOLD, true)
	preview_cost = _label("", 15, BONE)
	preview_status = _label("", 15, BONE)
	for line in [preview_title, preview_cost, preview_status]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		stack.add_child(line)
	preview_info.hide()

func show_placement(kind: String, pocket: Dictionary, reason: String, valid: bool) -> void:
	preview_info.visible = not kind.is_empty()
	if kind.is_empty():
		return
	var definition: Resource = Economy.BUILDINGS[kind]
	var title := _building_name(kind)
	var cost := cost_text(definition.cost(), pocket)
	if title != preview_title.text:
		preview_title.text = title
	if cost != preview_cost.text:
		preview_cost.text = cost
	if reason != preview_status.text:
		preview_status.text = reason
		preview_status.add_theme_color_override("font_color", Color("b4d193") if valid else Color("f2ae93"))

func _near_storage(frame: Dictionary, player: Dictionary) -> String:
	var closest := INF
	var target := ""
	for id: String in frame.get("storages", {}):
		var storage: Dictionary = frame.storages[id]
		if storage.get("type") not in ["chest", "warehouse"] or float(storage.get("progress", 0.0)) < 100.0 or not storage.get("near", false):
			continue
		var record: Dictionary = frame.get("buildings", {}).get(id, {})
		var distance := Placement.point(player).distance_squared_to(Vector2(Placement.entrance_of(record)))
		if distance < closest:
			closest = distance
			target = id
	return target

func update_interaction(kind: String, detail: String, actions: Array, storage: Variant = null, title := "") -> void:
	interaction_title.text = _building_name(kind) if title.is_empty() else title
	interaction_status.text = detail
	if actions != interaction_keys:
		interaction_keys = actions.duplicate(true)
		for widget in interaction_actions.get_children():
			interaction_actions.remove_child(widget)
			widget.queue_free()
		for action: Array in actions:
			var button := _button(action[0], "building_action", action[1])
			button.disabled = action.size() > 2 and bool(action[2])
			interaction_actions.add_child(button)
	var show_storage := storage is Dictionary
	if show_storage:
		stock_values = storage
		_update_stock_selection()
	interaction_stock.visible = show_storage

func close_interaction() -> void:
	interaction_stock.hide()

func _menu(key: String, title: String, box: Rect2, centered := false) -> VBoxContainer:
	var pane := _plate(INK, EDGE, Vector4(17, 14, 17, 14))
	pane.mouse_filter = Control.MOUSE_FILTER_STOP
	_pin(pane, 0.5 if centered else 0.0, 0.0, box)
	var contents := _column(10)
	pane.add_child(contents)
	var heading := _row(13)
	contents.add_child(heading)
	var caption := _label(title, 25, BONE, true)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(caption)
	var close := _button("×", "panel", "")
	close.custom_minimum_size = Vector2(37, 33)
	heading.add_child(close)
	var divider := HSeparator.new()
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contents.add_child(divider)
	panel_views[key] = pane
	pane.hide()
	return contents

func _build_stock_selector(parent: VBoxContainer) -> void:
	stock_picker = OptionButton.new()
	stock_picker.custom_minimum_size.y = 32.0
	for kind: String in Items.STORABLE:
		stock_picker.add_item(InventoryUI.item_name(kind, language))
		stock_picker.set_item_metadata(stock_picker.item_count - 1, kind)
	stock_picker.select(0)
	stock_picker.item_selected.connect(func(_index: int) -> void: _update_stock_selection())
	parent.add_child(stock_picker)
	var row := _row(6)
	parent.add_child(row)
	stock_amount = _label("", 15, DIM)
	stock_amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(stock_amount)
	for action: String in ["deposit", "withdraw"]:
		var label := _t("Внести", "Deposit") if action == "deposit" else _t("Забрать", "Take")
		var button := _button(label, "", "")
		button.pressed.connect(func() -> void: ui_action.emit(action, _selected_stock_kind()))
		row.add_child(button)

func _selected_stock_kind() -> String:
	return str(stock_picker.get_item_metadata(stock_picker.selected))

func _update_stock_selection() -> void:
	var kind := _selected_stock_kind()
	stock_amount.text = _t("На складе  %d", "Stored  %d") % int(stock_values.get(kind, 0))

func _nav(parent: HBoxContainer, title: String, key: String) -> void:
	var control := _button(title, "panel", key)
	control.add_theme_font_size_override("font_size", 14)
	Royal.symbol(control, key, 14)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(control)
	panel_buttons[key] = control

func _pin(control: Control, horizontal: float, vertical: float, box: Rect2) -> void:
	add_child(control)
	control.anchor_left = horizontal
	control.anchor_right = horizontal
	control.anchor_top = vertical
	control.anchor_bottom = vertical
	control.offset_left = box.position.x
	control.offset_top = box.position.y
	control.offset_right = box.end.x
	control.offset_bottom = box.end.y

func _row(gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", gap)
	return row

func _column(gap: int) -> VBoxContainer:
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", gap)
	return stack

func _label(value: String, font_size: int, tint: Color, display := false) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	if display:
		label.add_theme_font_override("font", display_font)
	return label

func _small_amount(parent: HBoxContainer) -> Label:
	var text := _label("100", 13, BONE)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(text)
	return text

func _bar(tint: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.max_value = 100
	bar.value = 100
	bar.custom_minimum_size = Vector2(0, 7)
	bar.add_theme_stylebox_override("background", _style(Color("343a30"), Color.TRANSPARENT, 0, Vector4.ZERO))
	bar.add_theme_stylebox_override("fill", _style(tint, Color.TRANSPARENT, 0, Vector4.ZERO))
	return bar

func _plate(fill: Color, line: Color, padding: Vector4) -> PanelContainer:
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var design := Royal.card(padding) if fill == INK else Royal.flat(fill, line, 1, padding)
	plate.add_theme_stylebox_override("panel", design)
	return plate

func _button(title: String, action: String, value: String) -> Button:
	var button := Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(0, 37)
	button.add_theme_font_size_override("font_size", DEFAULT_SIZE)
	button.add_theme_color_override("font_color", BONE)
	button.add_theme_color_override("font_hover_color", Color("fff6df"))
	button.add_theme_color_override("font_pressed_color", Color("fff6df"))
	button.add_theme_color_override("font_disabled_color", Color("868678"))
	button.add_theme_stylebox_override("normal", _button_face(SURFACE, EDGE))
	button.add_theme_stylebox_override("hover", _button_face(Royal.ACTIVE, GOLD))
	button.add_theme_stylebox_override("pressed", _button_face(Royal.INK, GOLD))
	button.add_theme_stylebox_override("disabled", _button_face(Color("21251e"), Color("444636")))
	if not action.is_empty():
		button.pressed.connect(func() -> void: ui_action.emit(action, value))
	return button

func _button_face(fill: Color, line: Color) -> StyleBoxFlat:
	return _style(fill, line, 1, Vector4(10, 4, 10, 4))

func _style(fill: Color, line: Color, border: int, padding: Vector4) -> StyleBoxFlat:
	var appearance := StyleBoxFlat.new()
	appearance.bg_color = fill
	appearance.border_color = line
	appearance.set_border_width_all(border)
	appearance.set_corner_radius_all(3)
	appearance.content_margin_left = padding.x
	appearance.content_margin_top = padding.y
	appearance.content_margin_right = padding.z
	appearance.content_margin_bottom = padding.w
	return appearance

func _t(russian: String, english: String) -> String:
	return russian if language == "ru" else english
