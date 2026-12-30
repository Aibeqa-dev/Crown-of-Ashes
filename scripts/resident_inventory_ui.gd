extends Control

signal action_requested(action: String, args: Array)
signal close_requested

const Inventory = preload("res://scripts/inventory_ui.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Royal = preload("res://art/royal/royal.gd")
const Book = preload("res://scripts/resident_book_ui.gd")
const TOOL_SLOT := -1
const CLOTHING_SLOT := -2
const NO_SLOT := -3
const SLOT_EXTENT := Vector2(48, 46)
const ACTIVITY := {
	"auto_build": ["Помогает на стройке", "Assisting construction"],
	"auto_dig": ["Помогает копать ров", "Helping with the trench"],
	"downed": ["Ранен", "Incapacitated"],
}

var player_slots: Array[Inventory.ItemSlot] = []
var resident_slots: Array[Inventory.ItemSlot] = []
var tool_slot: Inventory.ItemSlot
var clothing_slot: Inventory.ItemSlot
var status_label: Label
var close_button: Button
var amount: SpinBox
var transfer_button: Button

var _language := "ru"
var _resident_id := ""
var _player_bag: Array = []
var _resident_bag: Array = []
var _tool: Dictionary = {}
var _clothing: Dictionary = {}
var _selected_slot := NO_SLOT
var _giving := false
var _selected_item := ""
var _title: Label
var _tool_label: Label
var _clothing_label: Label
var _selection_label: Label
var _message: Label

func setup(language: String) -> void:
	_language = language
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = Royal.theme()
	var shade := ColorRect.new()
	shade.color = Color("090908b9")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Royal.card(Vector4(22, 16, 22, 16)))
	center.add_child(frame)
	var page := VBoxContainer.new()
	page.custom_minimum_size.x = 690
	page.add_theme_constant_override("separation", 9)
	frame.add_child(page)

	var heading := _row(page, 12)
	_title = _label("", 25, Royal.GOLD)
	_title.add_theme_font_override("font", Royal.FACE)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_title)
	close_button = Button.new()
	Royal.close(close_button)
	close_button.tooltip_text = _t("Закрыть", "Close")
	close_button.pressed.connect(func() -> void: close_requested.emit())
	heading.add_child(close_button)
	status_label = _label("", 15, Royal.DIM)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(status_label)
	page.add_child(HSeparator.new())

	var bags := _row(page, 16)
	_build_bag(bags, _t("Ваша сумка", "Your bag"), player_slots, true)
	bags.add_child(VSeparator.new())
	_build_bag(bags, _t("Сумка жителя", "Resident's bag"), resident_slots, false)
	page.add_child(HSeparator.new())
	var equipment := _row(page, 9)
	equipment.add_child(_label(_t("Снаряжение жителя", "Resident's equipment"), 15, Royal.GOLD))
	tool_slot = _new_slot(TOOL_SLOT, false)
	equipment.add_child(tool_slot)
	_tool_label = _label("", 14, Royal.BONE)
	_tool_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equipment.add_child(_tool_label)
	clothing_slot = _new_slot(CLOTHING_SLOT, false)
	equipment.add_child(clothing_slot)
	_clothing_label = _label("", 14, Royal.BONE)
	_clothing_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	equipment.add_child(_clothing_label)

	page.add_child(HSeparator.new())
	var controls := _row(page, 9)
	_selection_label = _label("", 15, Royal.BONE)
	_selection_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_selection_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_child(_selection_label)
	controls.add_child(_label(_t("Кол-во", "Qty"), 14, Royal.DIM))
	amount = SpinBox.new()
	amount.min_value = 1
	amount.max_value = 1
	amount.step = 1
	amount.value = 1
	amount.custom_minimum_size = Vector2(70, 36)
	amount.tooltip_text = _t("Количество", "Quantity")
	controls.add_child(amount)
	transfer_button = Button.new()
	transfer_button.custom_minimum_size = Vector2(122, 36)
	Royal.button(transfer_button, true)
	transfer_button.pressed.connect(_transfer)
	controls.add_child(transfer_button)
	_message = _label("", 14, Royal.GOLD)
	_message.custom_minimum_size.y = 19
	page.add_child(_message)
	_render_selection()
	visibility_changed.connect(_on_visibility_changed)
	hide()

func refresh(id: String, resident: Dictionary, player_bag: Array) -> void:
	if id != _resident_id:
		_resident_id = id
		_clear_selection()
		set_message("")
	_title.text = str(resident.get("name", ""))
	status_label.text = _status_text(resident)
	_player_bag = player_bag
	_resident_bag = resident.get("bag", [])
	var tool := str(resident.get("tool", ""))
	_tool = {"item": tool, "qty": 1} if not tool.is_empty() else {}
	if not _tool.is_empty() and resident.has("tool_durability"):
		_tool["tool_durability"] = int(resident.tool_durability)
	var clothing := str(resident.get("clothing", ""))
	_clothing = {"item": clothing, "qty": 1} if not clothing.is_empty() else {}
	_tool_label.text = _t("Орудие", "Tool") + "\n" + _equipment_name(_tool)
	_clothing_label.text = _t("Одежда", "Clothing") + "\n" + _equipment_name(_clothing)
	if _entry(_selected_slot, _giving).get("item", "") != _selected_item:
		_clear_selection()
	_render_slots()
	_render_selection()

func set_message(text: String) -> void:
	_message.text = text

func _build_bag(parent: HBoxContainer, title: String, slots: Array[Inventory.ItemSlot], give: bool) -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	parent.add_child(column)
	column.add_child(_label(title, 17, Royal.GOLD))
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	column.add_child(grid)
	for index in Pack.SLOT_COUNT:
		var slot := _new_slot(index, give)
		grid.add_child(slot)
		slots.append(slot)

func _new_slot(index: int, give: bool) -> Inventory.ItemSlot:
	var slot := Inventory.ItemSlot.new()
	slot.index = index
	slot.custom_minimum_size = SLOT_EXTENT
	slot.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	Inventory.skin_slot(slot)
	slot.pressed.connect(func() -> void: slot.chosen.emit(index))
	slot.chosen.connect(func(selected: int) -> void: _select(selected, give))
	return slot

func _entry(index: int, give: bool) -> Dictionary:
	if index == TOOL_SLOT and not give:
		return _tool
	if index == CLOTHING_SLOT and not give:
		return _clothing
	var bag := _player_bag if give else _resident_bag
	if index >= 0 and index < bag.size():
		return bag[index]
	return {}

func _select(index: int, give: bool) -> void:
	var item := str(_entry(index, give).get("item", ""))
	if item.is_empty():
		_clear_selection()
	elif index != _selected_slot or give != _giving or item != _selected_item:
		_selected_slot = index
		_giving = give
		_selected_item = item
		amount.set_value_no_signal(1)
		set_message("")
	_render_slots()
	_render_selection()

func _clear_selection() -> void:
	_selected_slot = NO_SLOT
	_selected_item = ""
	_giving = false
	amount.set_value_no_signal(1)

func _render_slots() -> void:
	for index in Pack.SLOT_COUNT:
		_render_slot(player_slots[index], true, _entry(index, true))
		_render_slot(resident_slots[index], false, _entry(index, false))
	_render_slot(tool_slot, false, _tool)
	_render_slot(clothing_slot, false, _clothing)

func _render_slot(slot: Inventory.ItemSlot, give: bool, entry: Dictionary) -> void:
	var item := str(entry.get("item", ""))
	slot.refresh(item, int(entry.get("qty", 0)), _selected_slot == slot.index and _giving == give,
		slot.index < 0 and not item.is_empty(), int(entry.get("tool_durability", Pack.remaining_durability(entry))))
	slot.tooltip_text = _describe_item(entry) if not item.is_empty() else ""

func _render_selection() -> void:
	var entry := _entry(_selected_slot, _giving)
	var quantity := int(entry.get("qty", 0))
	_selection_label.text = _describe_item(entry) if quantity > 0 else _t("Выберите предмет в любой сумке или в снаряжении.", "Select an item from either bag or the resident's equipment.")
	amount.editable = quantity > 1
	if amount.max_value != maxi(1, quantity):
		amount.max_value = maxi(1, quantity)
	transfer_button.disabled = quantity <= 0
	transfer_button.text = _t("Отдать →", "Give →") if _giving else _t("← Взять", "← Take")

func _transfer() -> void:
	var entry := _entry(_selected_slot, _giving)
	if _resident_id.is_empty() or _selected_item.is_empty() or entry.get("item") != _selected_item:
		return
	if amount.get_line_edit().has_focus():
		amount.apply()
	var quantity := int(amount.value)
	if quantity < 1 or quantity > int(entry.get("qty", 0)):
		return
	action_requested.emit("resident_item_move", [_resident_id, _giving, _selected_slot, _selected_item, quantity])

func _describe_item(entry: Dictionary) -> String:
	var item: String = entry.item
	var title := Inventory.item_name(item, _language)
	var maximum := Items.weapon_max_uses(item)
	if maximum > 0:
		var remaining := int(entry.get("tool_durability", Pack.remaining_durability(entry)))
		title += _t(" · прочность %d / %d", " · durability %d / %d") % [remaining, maximum]
	var quantity := int(entry.get("qty", 1))
	return "%s × %d" % [title, quantity] if quantity > 1 else title

func _equipment_name(entry: Dictionary) -> String:
	return _t("Нет", "None") if entry.is_empty() else _describe_item(entry)

func _status_text(resident: Dictionary) -> String:
	var parts := PackedStringArray()
	if resident.has("health") and resident.has("max_health"):
		parts.append(_t("Здоровье %s / %s", "Health %s / %s") % [
			String.num(float(resident.health), 1).trim_suffix(".0"), String.num(float(resident.max_health), 1).trim_suffix(".0")])
	var role := str(resident.get("role", ""))
	if role == "idle":
		parts.append(_t("Без профессии", "No profession"))
	elif not role.is_empty():
		parts.append(_localized_value(Book.ROLES, role))
	var state := str(resident.get("state", ""))
	var job := str(resident.get("job_status", ""))
	if state not in ["", "idle"]:
		var terms: Dictionary = ACTIVITY if ACTIVITY.has(state) else Book.STATUS
		parts.append(_localized_value(terms, state))
	if job not in ["", "idle", state]:
		var details := _localized_value(Book.STATUS, job)
		if details not in parts:
			parts.append(details)
	elif state in ["", "idle"] and (job == "idle" or state == "idle"):
		parts.append(_localized_value(Book.STATUS, "idle"))
	return " · ".join(parts)

func _localized_value(terms: Dictionary, key: String) -> String:
	var fallback := key.replace("_", " ")
	var names: Array = terms.get(key, [fallback, fallback])
	return _t(names[0], names[1])

func _on_visibility_changed() -> void:
	if visible:
		return
	_resident_id = ""
	_player_bag = []
	_resident_bag = []
	_tool = {}
	_clothing = {}
	_clear_selection()
	set_message("")
	_render_slots()
	_render_selection()

func _row(parent: VBoxContainer, gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	parent.add_child(row)
	return row

func _label(value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label

func _t(ru: String, en: String) -> String:
	return ru if _language == "ru" else en
