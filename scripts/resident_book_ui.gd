extends Control

signal action_requested(action: String, arguments: Array)
signal close_requested
signal zone_requested
signal fighter_requested
signal clan_requested

const Economy = preload("res://scripts/economy_catalog.gd")
const Inventory = preload("res://scripts/inventory_ui.gd")
const Jobs = preload("res://scripts/resident_jobs.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Winter = preload("res://scripts/winter.gd")
const Resources = preload("res://scripts/resource_rules.gd")
const Wildlife = preload("res://scripts/wildlife_catalog.gd")
const Royal = preload("res://art/royal/royal.gd")
const Clans = preload("res://scripts/clans.gd")
const Newcomers = preload("res://scripts/newcomers.gd")
const ClanUI = preload("res://scripts/clan_ui.gd")
const GOLD := Royal.GOLD
const BONE := Royal.BONE
const DIM := Royal.DIM
const JOBS := {
	"pickup": ["Подбирать предметы с земли", "Pick up items from the ground"],
	"gather": ["Добывать ресурсы", "Harvest resources"],
	"transfer": ["Перевозить припасы", "Move supplies"],
	"farm": ["Ухаживать за грядкой", "Tend a garden"],
	"craft": ["Изготавливать", "Craft"],
	"build_assist": ["Помогать на стройке", "Assist construction"],
	"guard": ["Охранять поселение", "Guard the settlement"],
}
const ZONE_JOBS := ["pickup"]
const ROLES := {"builder": ["Зодчий", "Mason"], "lumberjack": ["Дровосек", "Woodcutter"], "guard": ["Дозорный", "Watchman"]}
const STATUS := {
	"idle": ["Нет поручения", "No assignment"], "working": ["Работает", "Working"],
	"moving": ["В пути", "On the way"], "arriving": ["Идёт в поселение", "Approaching the settlement"],
	"gathering": ["Добывает ресурс", "Gathering"], "picking_up": ["Подбирает предметы", "Picking up"],
	"delivering": ["Доставляет припасы", "Delivering"], "crafting": ["Изготавливает", "Crafting"],
	"hunting": ["Охотится", "Hunting"], "farming": ["Ухаживает за грядкой", "Tending the garden"],
	"building": ["Работает на стройке", "Building"], "repairing": ["Ремонтирует", "Repairing"],
	"build": ["Строит", "Building"], "repair": ["Ремонтирует", "Repairing"],
	"chop": ["Рубит деревья", "Chopping trees"], "guard": ["На посту", "On watch"],
	"defending": ["Защищает поселение", "Defending the settlement"],
	"guard_assigned": ["Назначен в охрану", "Assigned to guard duty"],
	"recovering_guard": ["Восстанавливается после боя", "Recovering after combat"],
	"seeking_shelter": ["Идёт в укрытие", "Heading to shelter"],
	"sheltered": ["Пережидает набег в укрытии", "Sheltering from the raid"],
	"shelter_unreachable": ["Нет доступного укрытия", "No reachable shelter"],
	"seeking_care": ["Идёт отдыхать после ранения", "Heading to rest after an injury"],
	"recovering_care": ["Восстанавливает здоровье", "Recovering health"],
	"care_unreachable": ["Нет доступного места для отдыха", "No reachable place to rest"],
	"to_fire": ["Идёт к костру", "Heading to the fire"], "at_fire": ["Ужинает у костра", "Having supper at the fire"],
	"to_bed": ["Идёт спать", "Going to bed"], "sleeping": ["Спит", "Asleep"],
	"wandering": ["Гуляет по поселению", "Walking around the settlement"],
	"deliver": ["Доставляет припасы", "Delivering"], "waiting": ["Ждёт работы", "Waiting for work"],
	"ordered": ["Идёт к указанному месту", "Moving to the ordered location"],
	"no_path": ["Нет прохода к цели", "No path to the target"],
	"no_resource": ["В зоне нет нужного ресурса", "No matching resource in the area"],
	"resource_busy": ["Подходящие источники заняты другими жителями", "Eligible resources are reserved by other residents"],
	"no_drops": ["В зоне нет подходящих предметов", "No eligible items on the ground"],
	"no_animals": ["В зоне нет подходящих животных", "No eligible animals in the area"],
	"missing_tool": ["Не хватает инструмента", "Required tool is missing"],
	"tool_broken": ["Инструмент сломался", "Tool broke"],
	"missing_materials": ["Не хватает материалов", "Missing materials"],
	"gathering_materials": ["Собирает материалы для инструмента", "Gathering tool materials"],
	"station_required": ["Нужна готовая мастерская", "A completed workshop is required"],
	"waiting_specialist": ["Ждёт снаряжение от мастерской", "Waiting for equipment from a workshop"],
	"unloading": ["Разгружает припасы перед сменой задания", "Unloading before changing assignments"],
	"destination_full": ["В месте доставки нет места", "Delivery destination is full"],
	"inventory_full": ["Сумка жителя заполнена", "Resident bag is full"],
	"waiting_source": ["Ждёт подходящий источник", "Waiting for an eligible source"],
	"waiting_storage": ["Ждёт подходящее хранилище", "Waiting for available storage"],
	"crop_growing": ["Ожидает созревания урожая", "Waiting for the crop"],
	"crop_occupied": ["Грядка занята", "Garden plot is occupied"],
	"stock_satisfied": ["Нужный запас на месте", "Target stock reached"],
	"waiting_player": ["Ждёт игрока у стройплощадки", "Waiting for the player at the construction site"],
	"invalid_target": ["Цель недоступна", "Target is unavailable"],
	"completed": ["Поручение выполнено", "Assignment completed"],
	"cancelled": ["Поручение отменено", "Assignment cancelled"],
}

var language := "ru"
var data: Dictionary = {}
var drops: Dictionary = {}
var last_resident := ""
var zone := Vector2i.ZERO
var has_zone := false
var resident_picker: OptionButton
var job_picker: OptionButton
var mode_picker: OptionButton
var item_picker: OptionButton
var source_picker: OptionButton
var destination_picker: OptionButton
var target_picker: OptionButton
var amount: SpinBox
var radius: SpinBox
var zone_button: Button
var mode_row: VBoxContainer
var item_row: VBoxContainer
var source_row: VBoxContainer
var destination_row: VBoxContainer
var target_row: VBoxContainer
var count_row: VBoxContainer
var zone_row: VBoxContainer
var guard_hint: Label
var gear_toggle: CheckButton
var post_button: Button
var details: Label
var progress: ProgressBar
var feedback: Label
var controls: VBoxContainer
var submit: Button
var cancel: Button
var clan := ""
var clan_crest: TextureRect
var fighter_line: Label
var fighter_status: Label
var fighter_button: Button

func setup(selected_language: String) -> void:
	language = selected_language
	theme = _palette()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color("090908b9")
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel", Royal.card(Vector4(24,18,24,20)))
	paper.custom_minimum_size = Vector2(880, 570)
	center.add_child(paper)
	var page := _column(9)
	paper.add_child(page)
	var heading := _row(page)
	var title := _label(_t("Книга поселения", "Settlement ledger"), 27, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font",Royal.FACE)
	heading.add_child(Royal.image("settlement",Vector2(27,27)))
	heading.add_child(title)
	var close := _button(heading, "", func() -> void: close_requested.emit())
	Royal.close(close)
	close.tooltip_text = _t("Закрыть", "Close")
	page.add_child(HSeparator.new())
	var columns := _row(page, 22)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var roster := _column(11)
	roster.custom_minimum_size = Vector2(334, 419)
	columns.add_child(roster)
	resident_picker = OptionButton.new()
	_field(roster, _t("Житель", "Resident"), resident_picker)
	resident_picker.item_selected.connect(func(_index: int) -> void: _resident_changed())
	var roster_scroll := ScrollContainer.new()
	roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roster.add_child(roster_scroll)
	details = _label("", 16, BONE)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_scroll.add_child(details)
	progress = ProgressBar.new()
	progress.custom_minimum_size.y = 16
	progress.max_value = 100.0
	roster.add_child(progress)
	gear_toggle = CheckButton.new()
	gear_toggle.text = _t("Пополнять снаряжение самостоятельно", "Maintain own equipment")
	gear_toggle.add_theme_font_size_override("font_size", 15)
	gear_toggle.toggled.connect(func(enabled: bool) -> void:
		if not _selected(resident_picker).is_empty():
			action_requested.emit("resident_gear", [_selected(resident_picker), enabled]))
	roster.add_child(gear_toggle)
	post_button = _button(roster, "", func() -> void:
		var id := _selected(resident_picker)
		if not id.is_empty():
			action_requested.emit("resident_post", [id, not _residents().get(id, {}).get("post", false)]))
	columns.add_child(VSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(455, 419)
	columns.add_child(scroll)
	controls = _column(7)
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(controls)
	job_picker = OptionButton.new()
	_options(job_picker, _translated_options(JOBS))
	_field(controls, _t("Поручение", "Assignment"), job_picker)
	job_picker.item_selected.connect(func(_index: int) -> void: _update_form())
	item_picker = OptionButton.new()
	item_row = _field(controls, _t("Предмет или рецепт", "Item or recipe"), item_picker)
	item_picker.item_selected.connect(func(_index: int) -> void: _update_locations())
	mode_picker = OptionButton.new()
	mode_row = _field(controls, _t("Режим", "Mode"), mode_picker)
	mode_picker.item_selected.connect(func(_index: int) -> void: _update_count())
	amount = _spin(1, 500, 5)
	count_row = _field(controls, _t("Количество", "Quantity"), amount)
	source_picker = OptionButton.new()
	source_row = _field(controls, _t("Откуда брать", "Source"), source_picker)
	destination_picker = OptionButton.new()
	destination_row = _field(controls, _t("Куда доставить или кому передать", "Delivery location or recipient"), destination_picker)
	target_picker = OptionButton.new()
	target_row = _field(controls, _t("Грядка или стройплощадка", "Garden plot or construction site"), target_picker)
	var zone_settings := HBoxContainer.new()
	zone_settings.add_theme_constant_override("separation", 8)
	zone_row = _field(controls, _t("Рабочая зона · радиус в клетках", "Work zone · radius in tiles"), zone_settings)
	zone_button = _button(zone_settings, "", func() -> void: zone_requested.emit())
	zone_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	radius = _spin(1, 48, 8)
	zone_settings.add_child(radius)
	guard_hint = _label("", 14, DIM)
	controls.add_child(guard_hint)
	_add_fighter_plate(page)
	var footer := _row(page)
	feedback = _label("", 14, GOLD)
	feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(feedback)
	cancel = _button(footer, _t("Отменить поручение", "Cancel assignment"), func() -> void:
		action_requested.emit("resident_cancel", [_selected(resident_picker)]))
	submit = _button(footer, _t("Назначить", "Assign"), _submit)
	Royal.button(submit, true)
	_update_form()
	hide()

func refresh(snapshot: Dictionary, visible_drops: Dictionary) -> void:
	data = snapshot
	drops = visible_drops
	var entries := {}
	for id: String in _residents():
		entries[id] = Newcomers.full_name(_residents()[id], language) + (_t(" · Вороний пост", " · Crow outpost") if _residents()[id].get("post", false) else "")
	_options(resident_picker, entries)
	if _selected(resident_picker) != last_resident:
		_resident_changed()
	else:
		if _selected(job_picker) == "pickup":
			_options(item_picker, _ground_items(_selected(item_picker)))
		_update_locations()
		_render_resident()

func _add_fighter_plate(page: VBoxContainer) -> void:
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", Royal.inset(Vector4(14, 8, 14, 8)))
	page.add_child(plate)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	plate.add_child(row)
	clan_crest = Royal.image("clan_oak", Vector2(36, 44))
	row.add_child(clan_crest)
	var lines := _column(1)
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(lines)
	fighter_line = _label("", 16, BONE)
	lines.add_child(fighter_line)
	fighter_status = _label("", 14, DIM)
	lines.add_child(fighter_status)
	fighter_button = _button(row, "", func() -> void:
		if clan.is_empty():
			clan_requested.emit()
		else:
			fighter_requested.emit())
	Royal.button(fighter_button, true)
	fighter_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	refresh_clan({}, {})

## The fighter's plate works without any residents: the first fighter often comes before them.
func refresh_clan(state: Dictionary, materials: Dictionary) -> void:
	clan = str(state.get("id", ""))
	clan_crest.visible = not clan.is_empty()
	if clan.is_empty():
		fighter_line.text = _t("Боец клана", "Clan fighter")
		fighter_status.text = _t("Сначала выберите клан: он пришлёт бойца на защиту поселения.", "Choose a clan first: it sends a fighter to defend the settlement.")
		fighter_button.text = _t("Выбрать клан", "Choose a clan")
		fighter_button.disabled = false
		return
	clan_crest.texture = Royal.icon("clan_" + str(Clans.CLANS[clan].crest))
	var hired := int(state.get("fighters", 0))
	var limit := int(state.get("limit", 1))
	fighter_line.text = _t("%s · в строю %d из %d", "%s · %d of %d in service") % [Clans.fighter_title(clan, language), hired, limit]
	fighter_button.text = _t("Призвать бойца", "Call a fighter")
	if hired >= limit:
		fighter_status.text = ClanUI.fighters_hint(state, language)
		fighter_button.disabled = true
		return
	var affordable := true
	var price := PackedStringArray()
	for item: String in Clans.FIGHTER_COST:
		var have := int(materials.get(item, 0))
		affordable = affordable and have >= int(Clans.FIGHTER_COST[item])
		price.append("%s %d / %d" % [_item(item), have, Clans.FIGHTER_COST[item]])
	fighter_status.text = _t("Есть / нужно: ", "Have / need: ") + " · ".join(price)
	fighter_button.disabled = not affordable

func show_message(value: String) -> void:
	feedback.text = value

func select_resident(id: String) -> void:
	_select(resident_picker, id)
	if _selected(resident_picker) != last_resident:
		_resident_changed()

func set_zone(cell: Vector2i) -> void:
	zone = cell
	has_zone = true
	_update_zone_caption()

func _resident_changed() -> void:
	last_resident = _selected(resident_picker)
	var resident: Dictionary = _residents().get(last_resident, {})
	var task: Dictionary = resident.get("pending_task", {})
	if task.is_empty() or task.get("kind") == "cancel":
		task = resident.get("task", {})
	var task_kind := _form_kind(str(task.get("kind", "guard" if resident.get("role") == "guard" else "")))
	has_zone = false
	if JOBS.has(task_kind):
		_select(job_picker, task_kind)
	_update_form()
	if JOBS.has(task_kind) and task_kind != "guard":
		_select(item_picker, str(task.get("item", "")))
		amount.value = int(task.get("amount", 5))
		if task_kind != "gather":
			_select(mode_picker, str(task.get("mode", "")))
			_update_locations()
			_select(source_picker, str(task.get("source", "")))
			_select(destination_picker, "" if task.get("auto_destination", false) else str(task.get("destination", "")))
			_select(target_picker, str(task.get("target", "")))
			radius.value = int(task.get("radius", 8))
			var cell: Variant = task.get("cell", null)
			if cell is Vector2i:
				set_zone(cell)
			elif cell is Array and cell.size() == 2:
				set_zone(Vector2i(int(cell[0]), int(cell[1])))
	_update_count()
	_update_zone_caption()
	_render_resident()

## What the land itself gives: loose finds, resources taken with a tool and spoils of the hunt.
func _natural_items() -> Dictionary:
	var choices := {}
	for source: Dictionary in Resources.RULES.values():
		choices[source.item] = _item(source.item)
	for species: Dictionary in Wildlife.SPECIES.values():
		if species.has("lone"):
			continue
		for item: String in species.loot:
			choices[item] = _item(item)
	return choices

## Crafted things and raiders' goods join the list only while some of them lie on the ground.
## `kept` stays in the list even after the last pile is gone, so that the choice does not change by itself.
func _ground_items(kept: String) -> Dictionary:
	var choices := _natural_items()
	for id: String in drops:
		var item := str(drops[id].get("item", ""))
		if item in Items.STORABLE and not id.begins_with("starter_"):
			choices[item] = _item(item)
	if kept in Items.STORABLE:
		choices[kept] = _item(kept)
	return choices

func _ordered_pickup() -> String:
	var resident: Dictionary = _residents().get(last_resident, {})
	for task: Dictionary in [resident.get("pending_task", {}), resident.get("task", {})]:
		if task.get("kind") == "pickup":
			return str(task.get("item", ""))
	return ""

func _update_form() -> void:
	var kind := _selected(job_picker)
	var collecting := kind == "gather"
	var zone_job := kind in ZONE_JOBS
	var items: Array = Items.STORABLE
	match kind:
		"farm": items = ["herbs", "cotton"]
		"craft": items = Pack.RECIPES.keys()
	var item_choices := {}
	match kind:
		"gather": item_choices = _natural_items()
		"pickup": item_choices = _ground_items(_ordered_pickup())
		_:
			for item: String in items:
				item_choices[item] = _item(item)
	_options(item_picker, item_choices)
	var modes := {
		"plant": ["Посадить", "Plant"], "harvest": ["Собрать", "Harvest"], "cycle": ["Выращивать и собирать", "Grow and harvest"],
	} if kind == "farm" else {"quota": ["До указанного количества", "Until the quota is met"], "maintain": ["Поддерживать запас", "Maintain stock"]}
	_options(mode_picker, _translated_options(modes))
	if kind == "farm":
		_select(mode_picker, "cycle")
	var item_label: Label = item_row.get_child(0)
	item_label.text = _t("Ресурс", "Resource") if collecting else _t("Предмет или рецепт", "Item or recipe")
	amount.max_value = 10000 if collecting else 500
	item_row.visible = kind not in ["build_assist", "guard"]
	mode_row.visible = zone_job or kind in ["transfer", "farm"]
	zone_row.visible = zone_job
	source_row.visible = kind in ["transfer", "craft", "pickup"]
	destination_row.visible = kind not in ["gather", "build_assist", "guard"]
	target_row.visible = kind in ["build_assist", "farm"]
	guard_hint.visible = kind == "guard"
	_update_count()
	_update_zone_caption()
	_update_locations()

func _update_count() -> void:
	var kind := _selected(job_picker)
	count_row.visible = kind not in ["farm", "build_assist", "guard"]
	var title: Label = count_row.get_child(0)
	if kind == "craft":
		title.text = _t("Число изготовлений по рецепту", "Number of recipe batches")
	elif mode_row.visible and _selected(mode_picker) == "maintain":
		title.text = _t("Целевой запас", "Target stock")
	else:
		title.text = _t("Количество", "Quantity")

func _update_zone_caption() -> void:
	zone_button.text = _t("Клетка %d, %d · изменить", "Tile %d, %d · change") % [zone.x, zone.y] if has_zone else _t("Выбрать на карте", "Choose on map")

func _update_locations() -> void:
	var kind := _selected(job_picker)
	if kind == "guard":
		guard_hint.text = _t("Житель будет защищать поселение.", "This resident will defend the settlement.") if _watchtower_ready() else _t("Для охраны поселения достройте смотровую башню.", "Finish a watchtower to assign a guard.")
		return
	if kind == "gather":
		return
	var item := _selected(item_picker)
	var recipe_stations: Array[String] = []
	if kind == "craft":
		recipe_stations = Pack.recipe_stations(item)
		source_row.visible = not recipe_stations.is_empty()
	var sites: Dictionary = data.get("sites", {})
	var storage := {}
	var workshops := {}
	var targets := {}
	for id: String in sites:
		var record: Dictionary = sites[id]
		var type := str(record.get("type", ""))
		var label := _site(id)
		var ready := float(record.get("progress", 100.0)) >= 100.0
		if int(record.get("capacity", 0)) > 0:
			storage[id] = label
		if ready and type in recipe_stations:
			workshops[id] = label
		if kind == "farm" and type == "garden" and ready or kind == "build_assist" and not ready:
			targets[id] = label
	match kind:
		"transfer": _options(source_picker, storage)
		"craft": _options(source_picker, workshops, _t("Подходящая мастерская", "Any suitable workshop"))
		"pickup":
			var matches := {}
			for id: String in drops:
				var drop: Dictionary = drops[id]
				if drop.get("item") == item and not id.begins_with("starter_"):
					matches[id] = "%s · %d, %d" % [_item(item), roundi(float(drop.x)), roundi(float(drop.y))]
			_options(source_picker, matches, _t("В пределах рабочей зоны", "Within the work zone"))
	if kind == "craft":
		for id: String in _residents():
			storage[id] = _t("Житель · %s", "Resident · %s") % str(_residents()[id].get("name", id))
	var destination_hint := ""
	if kind in ["craft", "farm"]:
		destination_hint = _t("Оставить жителю", "Keep in the resident's bag")
	elif kind in ZONE_JOBS:
		destination_hint = _t("Доставить в доступное хранилище", "Deliver to available storage")
	_options(destination_picker, storage, destination_hint)
	_options(target_picker, targets, _t("Текущая стройка игрока", "The player's active construction site") if kind == "build_assist" else "")

func _render_resident() -> void:
	var npc: Dictionary = _residents().get(_selected(resident_picker), {})
	controls.visible = not npc.is_empty()
	gear_toggle.visible = not npc.is_empty()
	post_button.visible = not npc.is_empty() and data.get("post", false)
	post_button.text = _t("Вернуть в деревню", "Bring back to the village") if npc.get("post", false) else _t("Отправить на Вороний пост", "Send to the Crow outpost")
	submit.disabled = npc.is_empty()
	var task: Dictionary = npc.get("task", {})
	var pending: Dictionary = npc.get("pending_task", {})
	var role: Array = ROLES.get(npc.get("role", "idle"), [])
	cancel.disabled = task.is_empty() and pending.is_empty() and role.is_empty()
	submit.text = _t("Назначить", "Assign") if cancel.disabled else _t("Сменить поручение", "Change assignment")
	if npc.is_empty():
		progress.hide()
		details.text = _t("Спасите людей из лагерей Серых Плащей. После отбитого набега наутро придут и беженцы. Каждому нужна своя изба поселенца.", "Rescue people from Greycloak camps. Refugees also come on the morning after a repelled raid. Everyone needs a settler’s cottage.")
		return
	gear_toggle.set_pressed_no_signal(bool(npc.get("auto_gear", false)))
	var lines := PackedStringArray()
	if npc.has("craft"):
		lines.append(_t("Ремесло · %s. %s", "Craft · %s. %s") % [Newcomers.craft_title(npc.craft, language), Newcomers.craft_about(npc.craft, language)])
	var tool := str(npc.get("tool", ""))
	var tool_label := _item(tool)
	var maximum := Items.weapon_max_uses(tool)
	var remaining := Jobs.weapon_remaining(npc)
	if remaining >= 0:
		tool_label += _t(" · прочность %d / %d", " · durability %d / %d") % [remaining, maximum]
	lines.append(_t("Инструмент · %s", "Tool · %s") % tool_label)
	lines.append(_t("Одежда · %s", "Clothing · %s") % _item(str(npc.get("clothing", ""))))
	var health := roundi(float(npc.get("health", 100.0)))
	var max_health := roundi(float(npc.get("max_health", 100.0)))
	if health < max_health:
		lines.append(_t("Здоровье · %d / %d", "Health · %d / %d") % [health, max_health])
	if npc.has("satiety"):
		var warmth := roundi(float(npc.get("warmth", 70.0)))
		var satiety := roundi(float(npc.satiety))
		lines.append(_t("Тепло · %d · Сытость · %d", "Warmth · %d · Satiety · %d") % [warmth, satiety])
		if Winter.pace(npc) < 1.0:
			lines.append(_t("Ослаб и работает медленнее", "Weak and works slower"))
	var bag := Pack.summary(npc.get("bag", []))
	var supplies := _amounts(bag)
	if not supplies.is_empty():
		lines.append(_t("В сумке · %s", "Bag · %s") % supplies)
	var cargo := _amounts(npc.get("cargo", {}))
	if not cargo.is_empty():
		lines.append(_t("К доставке · %s", "For delivery · %s") % cargo)
	var gear_state := str(npc.get("gear_status", ""))
	if not gear_state.is_empty():
		lines.append(_t("Снаряжение · %s", "Equipment · %s") % _status(gear_state))
	var gear_request := str(npc.get("gear_request", ""))
	if not gear_request.is_empty():
		lines.append(_t("Запрошено · %s", "Requested · %s") % _item(gear_request))
	lines.append("")
	var state := str(npc.get("job_status", "idle"))
	if state.is_empty():
		state = "idle"
	if task.is_empty() and not role.is_empty():
		lines.append(_t("Профессия · %s", "Role · %s") % _t(role[0], role[1]))
		if state == "idle":
			state = str(npc.get("state", state))
	if task.get("kind") == "guard" or npc.get("role") == "guard":
		if npc.get("state") == "downed":
			state = "recovering_guard"
		elif state == "idle":
			state = "guard_assigned"
	lines.append(_t("Состояние · %s", "Status · %s") % _status(state))
	var detail := str(npc.get("job_detail", ""))
	if not detail.is_empty():
		lines.append(_endpoint(detail))
	if task.is_empty() and state == "completed":
		task = npc.get("last_task", {})
	progress.visible = not task.is_empty() and task.get("kind") != "guard"
	progress.tooltip_text = _t("Ход поручения", "Assignment progress")
	if not task.is_empty():
		var kind := str(task.get("kind", ""))
		var form_kind := _form_kind(kind)
		var names: Array = JOBS.get(form_kind, [kind, kind])
		var item := str(task.get("item", ""))
		lines.append(_t(names[0], names[1]) + (" · " + _item(item) if not item.is_empty() else ""))
		var done := int(task.get("done", 0))
		var goal := int(task.get("amount", 0))
		if task.get("mode") == "maintain":
			var destination := str(task.get("destination", ""))
			var stock: Dictionary = data.get("sites", {}).get(destination, {}).get("stock", bag)
			done = int(stock.get(item, 0))
			lines.append(_t("Текущий запас %d / %d", "Current stock %d / %d") % [done, goal])
		elif goal > 0 and kind not in ["farm", "build_assist", "guard"]:
			lines.append(_t("Выполнено %d / %d", "Completed %d / %d") % [done, goal])
		var fraction := float(task.get("progress", 0.0))
		if kind == "build_assist":
			var active_site: String = task.get("target", "")
			if active_site.is_empty():
				active_site = str(npc.get("assist_target", ""))
			progress.value = float(data.get("sites", {}).get(active_site, {}).get("progress", 0.0))
		elif fraction > 0.0:
			progress.value = clampf(fraction if fraction > 1.0 else fraction * 100.0, 0.0, 100.0)
		else:
			progress.value = 100.0 * done / maxi(1, goal)
		if form_kind != "gather":
			var source := str(task.get("source", ""))
			if not source.is_empty():
				lines.append(_t("Источник · %s", "Source · %s") % _endpoint(source))
			var destination := str(npc.get("gear_delivery", task.get("destination", "")))
			if not destination.is_empty():
				lines.append(_t("Получатель · %s", "Recipient · %s") % _endpoint(destination))
			var target := str(task.get("target", ""))
			if not target.is_empty():
				lines.append(_t("Цель · %s", "Target · %s") % _endpoint(target))
		var missing_items: Dictionary = task.get("missing", npc.get("missing", {}))
		if missing_items.is_empty() and state == "missing_materials" and kind == "craft":
			missing_items = _missing_recipe(item, bag)
		var missing := _amounts(missing_items)
		if not missing.is_empty():
			lines.append(_t("Не хватает · %s", "Missing · %s") % missing)
	var production: Dictionary = npc.get("production", {})
	if not production.is_empty():
		var started := float(production.get("started_at", 0.0))
		var ready := float(production.get("ready_at", started + 1.0))
		var elapsed := float(production.get("paused_at", data.get("clock", started))) - started
		progress.visible = true
		progress.value = 100.0 * clampf(elapsed / maxf(ready - started, 0.001), 0.0, 1.0)
		progress.tooltip_text = _t("Готовность текущей партии", "Current batch progress")
		lines.append("")
		lines.append(_t("В работе · %s", "In production · %s") % _item(str(production.get("item", ""))))
		for field: String in ["executor", "recipient", "station"]:
			var endpoint := str(production.get(field, ""))
			if endpoint.is_empty():
				continue
			var captions := {"executor": ["Исполнитель", "Craftsperson"], "recipient": ["Получатель партии", "Batch recipient"], "station": ["Мастерская", "Workshop"]}
			lines.append("%s · %s" % [_t(captions[field][0], captions[field][1]), _endpoint(endpoint)])
	if not pending.is_empty():
		var pending_kind := _form_kind(str(pending.get("kind", "")))
		var names: Array = JOBS.get(pending_kind, ["Отмена", "Cancel"])
		lines.append(_t("Следующее поручение · %s", "Next assignment · %s") % _t(names[0], names[1]))
	details.text = "\n".join(lines)

func _submit() -> void:
	var id := _selected(resident_picker)
	if id.is_empty():
		return
	var kind := _selected(job_picker)
	if kind == "gather":
		var item := _selected(item_picker)
		var order_kind := "gather" if Jobs.resource_exists(item, "") else "hunt"
		action_requested.emit("resident_task", [id, {"kind": order_kind, "item": item, "amount": int(amount.value)}])
		return
	if kind == "guard":
		if _watchtower_ready():
			action_requested.emit("resident_task", [id, {"kind": "guard"}])
		else:
			show_message(guard_hint.text)
		return
	if kind in ZONE_JOBS and not has_zone:
		show_message(_t("Выберите рабочую зону на карте.", "Choose a work zone on the map."))
		return
	var source := _selected(source_picker) if source_row.visible else ""
	var destination := _selected(destination_picker) if destination_row.visible else ""
	var target := _selected(target_picker) if target_row.visible else ""
	if kind == "transfer" and (source.is_empty() or destination.is_empty() or source == destination):
		show_message(_t("Выберите разные здания для погрузки и доставки.", "Choose different source and destination buildings."))
		return
	if kind == "farm" and target.is_empty():
		show_message(_t("Выберите доступную грядку.", "Choose an available garden plot."))
		return
	var data_to_send := {
		"kind": kind, "item": _selected(item_picker) if item_row.visible else "",
		"amount": int(amount.value), "mode": _selected(mode_picker) if mode_row.visible else "quota",
		"source": source, "destination": destination, "target": target,
		"radius": int(radius.value),
	}
	if kind in ZONE_JOBS:
		data_to_send.cell = [zone.x, zone.y]
	action_requested.emit("resident_task", [id, data_to_send])

func _residents() -> Dictionary:
	return data.get("residents", {})

func _watchtower_ready() -> bool:
	for site: Dictionary in data.get("sites", {}).values():
		if site.get("type") == "watchtower" and float(site.get("progress", 0.0)) >= 100.0:
			return true
	return false

func _site(id: String) -> String:
	var record: Dictionary = data.get("sites", {}).get(id, {})
	var design: Resource = Economy.BUILDINGS.get(str(record.get("type", "")))
	if design == null:
		return id
	return "%s · %d, %d" % [_t(design.name_ru, design.name_en), roundi(float(record.get("x", 0))), roundi(float(record.get("y", 0)))]

func _endpoint(id: String) -> String:
	if _residents().has(id):
		return str(_residents()[id].get("name", id))
	if data.get("sites", {}).has(id):
		return _site(id)
	var building: Resource = Economy.BUILDINGS.get(id)
	if building != null:
		return _t(building.name_ru, building.name_en)
	match id:
		"pig": return _t("Дикая свинья", "Wild pig")
		"chicken": return _t("Курица", "Chicken")
		"wolf": return _t("Волк", "Wolf")
		"deer": return _t("Олень", "Deer")
		"bear": return _t("Медведь", "Bear")
	return _item(id)

func _form_kind(kind: String) -> String:
	return "gather" if kind == "hunt" else kind

func _missing_recipe(item: String, bag: Dictionary) -> Dictionary:
	var missing := {}
	for material: String in Pack.RECIPES.get(item, {}):
		var available := int(bag.get(material, 0))
		for site: Dictionary in data.get("sites", {}).values():
			if int(site.get("capacity", 0)) > 0:
				available += int(site.get("stock", {}).get(material, 0))
		var needed := int(Pack.RECIPES[item][material]) - available
		if needed > 0:
			missing[material] = needed
	return missing

func _status(key: String) -> String:
	var label: Array = STATUS.get(key, [key.replace("_", " "), key.replace("_", " ")])
	return _t(label[0], label[1])

func _amounts(items: Dictionary) -> String:
	var parts := PackedStringArray()
	for item: String in items:
		if int(items[item]) > 0:
			parts.append("%s × %d" % [_item(item), int(items[item])])
	return ", ".join(parts)

func _item(item: String) -> String:
	return _t("нет", "none") if item.is_empty() else Inventory.item_name(item, language)

func _translated_options(options: Dictionary) -> Dictionary:
	var result := {}
	for id: String in options:
		result[id] = _t(options[id][0], options[id][1])
	return result

func _options(picker: OptionButton, options: Dictionary, fallback := "") -> void:
	if not fallback.is_empty():
		var with_fallback := {"": fallback}
		with_fallback.merge(options)
		options = with_fallback
	if picker.get_meta("choices", {}) == options and picker.item_count == options.size():
		return
	var previous := _selected(picker)
	picker.clear()
	for id: String in options:
		picker.add_item(options[id])
		picker.set_item_metadata(picker.item_count - 1, id)
	picker.set_meta("choices", options)
	picker.disabled = options.is_empty()
	_select(picker, previous)

func _select(picker: OptionButton, value: String) -> void:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == value:
			picker.select(index)
			return

func _selected(picker: OptionButton) -> String:
	return str(picker.get_item_metadata(picker.selected)) if picker.selected >= 0 else ""

func _field(parent: VBoxContainer, text: String, input: Control) -> VBoxContainer:
	var field := _column(3)
	parent.add_child(field)
	field.add_child(_label(text, 14, DIM))
	input.custom_minimum_size.y = maxf(input.custom_minimum_size.y, 31.0)
	field.add_child(input)
	return field

func _row(parent: BoxContainer, gap := 9) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	parent.add_child(row)
	return row

func _column(gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", gap)
	return column

func _label(value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label

func _button(parent: BoxContainer, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 34
	Royal.button(button)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _spin(minimum: int, maximum: int, value: int) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = minimum
	spin.max_value = maximum
	spin.value = value
	spin.custom_minimum_size.x = 82
	return spin

func _palette() -> Theme:
	return Royal.theme()

func _t(ru: String, en: String) -> String:
	return ru if language == "ru" else en
