extends Control

signal transfer_requested(entry: Array, qty: int)
signal home_store_requested(mode: String)
signal rest_requested
signal closed

const Inventory = preload("res://scripts/inventory_ui.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Homes = preload("res://scripts/homes.gd")
const STACK_SIZE := Pack.STACK_LIMIT
const SLOT_SIZE := 52
const GAP := 5
const Royal = preload("res://art/royal/royal.gd")
const GOLD := Royal.GOLD
const BONE := Royal.BONE
const DIM := Royal.DIM


class Slot extends Button:
	var panel: Control
	var entry := {}
	var is_bag := false
	var selected := false
	var equipped := false

	func show_entry(value: Dictionary, highlighted: bool, held: bool) -> void:
		if entry == value and selected == highlighted and equipped == held:
			return
		entry = value
		selected = highlighted
		equipped = held
		queue_redraw()

	func _get_drag_data(_point: Vector2) -> Variant:
		if int(entry.get("qty", 0)) <= 0:
			return null
		var preview := TextureRect.new()
		preview.texture = Inventory.item_icon(entry.item)
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.size = Vector2(38, 38)
		preview.modulate.a = 0.9
		set_drag_preview(preview)
		return {"chest_panel": panel.get_instance_id(), "entry": entry.duplicate()}

	func _can_drop_data(_point: Vector2, data: Variant) -> bool:
		return panel.drag_quantity(data, is_bag, int(entry.get("slot", -1))) > 0

	func _drop_data(_point: Vector2, data: Variant) -> void:
		panel.transfer_drag(data, is_bag, int(entry.get("slot", -1)))

	func _draw() -> void:
		var area := Rect2(Vector2(2, 2), size - Vector2(4, 4))
		if selected or equipped:
			draw_style_box(Royal.cell("picked" if selected else "held"), area)
		var count := int(entry.get("qty", 0))
		if count <= 0:
			return
		var icon := Inventory.item_icon(entry.item)
		if icon != null:
			var bounds := Rect2(((size - Vector2(36, 36)) * 0.5).floor(), Vector2(36, 36))
			draw_texture_rect(icon, bounds, false)
		var font := get_theme_default_font()
		var text_value := str(count)
		var width := ceilf(font.get_string_size(text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
		var remaining := int(entry.get("durability", 0))
		var badge := Vector2(size.x - width - 8, size.y - (24 if remaining > 0 else 17))
		draw_string_outline(font, badge + Vector2(2, 11), text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 6, Color("120f0ee0"))
		draw_string(font, badge + Vector2(2, 11), text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, BONE)
		if remaining > 0:
			Inventory.ItemSlot.draw_durability(self, entry.item, remaining)


class StockArea extends Control:
	var panel: Control

	func _can_drop_data(_point: Vector2, data: Variant) -> bool:
		return panel.drag_quantity(data, false, -1) > 0

	func _drop_data(_point: Vector2, data: Variant) -> void:
		panel.transfer_drag(data, false, -1)


var _language := "ru"
var _frame: PanelContainer
var _title: Label
var _selection_text: Label
var _message: Label
var _amount: SpinBox
var _store: Button
var _withdraw: Button
var _rest: Button
var _home_actions: HBoxContainer
var _store_all: Button
var _top_up: Button
var _bag_scroll: ScrollContainer
var _bag_grid: GridContainer
var _bag_slots: Array[Slot] = []
var _stock_area: StockArea
var _stock_bar: VScrollBar
var _stock_grid: GridContainer
var _stock_slots: Array[Slot] = []
var _bag := []
var _stock := {}
var _next_uses := {}
var _spans: Array[Dictionary] = []
var _stack_count := 0
var _equipped := -1
var _selected := {}
var _bag_destination := -1
var _stock_columns := 1
var _stock_rows := 1


func setup(language: String) -> void:
	_language = language
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	theme = _theme()
	var shade := ColorRect.new()
	shade.color = Color("090908b9")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame = PanelContainer.new()
	_frame.add_theme_stylebox_override("panel", Royal.card(Vector4(24,18,24,20)))
	center.add_child(_frame)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 8)
	_frame.add_child(page)
	var heading := HBoxContainer.new()
	page.add_child(heading)
	_title = _label("", 25, GOLD)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_override("font", Royal.FACE)
	heading.add_child(Royal.image("inventory", Vector2(25,25)))
	heading.add_child(_title)
	var close := _button(heading, "", func() -> void: closed.emit())
	Royal.close(close)
	close.tooltip_text = _t("Закрыть", "Close")
	page.add_child(HSeparator.new())
	_build_grids(page)
	_selection_text = _label("", 14, DIM)
	page.add_child(_selection_text)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	page.add_child(actions)
	_store = _button(actions, _t("В хранилище →", "Store →"), func() -> void: _submit(true))
	_amount = SpinBox.new()
	_amount.min_value = 1
	_amount.max_value = STACK_SIZE
	_amount.step = 1
	_amount.value = 1
	_amount.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_amount.tooltip_text = _t("Количество", "Quantity")
	_amount.custom_minimum_size.x = 68
	actions.add_child(_amount)
	_withdraw = _button(actions, _t("← В сумку", "← Take"), func() -> void: _submit(false))
	_rest = _button(actions, _t("Отдохнуть", "Rest"), func() -> void: rest_requested.emit())
	_rest.tooltip_text = _t("Восстановить силы и закрепить кровать. После гибели вы вернётесь сюда.", "Recover and claim the bed. After death you return here.")
	_home_actions = HBoxContainer.new()
	_home_actions.add_theme_constant_override("separation", 8)
	page.add_child(_home_actions)
	_store_all = _button(_home_actions, _t("Перенести всё", "Store all"), func() -> void: home_store_requested.emit("all"))
	_store_all.tooltip_text = _t("Перенести вещи из сумки в дом, кроме предметов на панели быстрого доступа.",
		"Move backpack items into the house, leaving the hotbar untouched.")
	_top_up = _button(_home_actions, _t("Пополнить стопки", "Top up stacks"), func() -> void: home_store_requested.emit("top_up"))
	_top_up.tooltip_text = _t("Заполнить начатые стопки в доме. Лишнее оставить в сумке.",
		"Fill partial stacks in the house. Keep the excess in your backpack.")
	var hint := _label(_t("Вещи на панели и надетое снаряжение останутся у вас.", "Your hotbar and equipped gear stay with you."), 13, DIM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_home_actions.add_child(hint)
	_home_actions.hide()
	_message = _label("", 13, GOLD)
	page.add_child(_message)
	resized.connect(_fit_frame)
	visibility_changed.connect(_on_visibility_changed)
	_fit_frame()
	_update_controls()
	hide()


func _build_grids(page: VBoxContainer) -> void:
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(columns)
	var bag_side := VBoxContainer.new()
	bag_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(bag_side)
	bag_side.add_child(_label(_t("Сумка", "Bag"), 17, GOLD))
	_bag_scroll = ScrollContainer.new()
	_bag_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_bag_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bag_scroll.resized.connect(_layout_grids)
	bag_side.add_child(_bag_scroll)
	_bag_grid = _grid()
	_bag_scroll.add_child(_bag_grid)
	for index in Pack.SLOT_COUNT:
		var slot := _new_slot(_bag_grid, true)
		slot.entry = {"side": "bag", "slot": index, "qty": 0}
		_bag_slots.append(slot)
	var stock_side := VBoxContainer.new()
	stock_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(stock_side)
	stock_side.add_child(_label(_t("Хранилище", "Storage"), 17, GOLD))
	var stock_row := HBoxContainer.new()
	stock_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stock_side.add_child(stock_row)
	_stock_area = StockArea.new()
	_stock_area.panel = self
	_stock_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stock_area.clip_contents = true
	_stock_area.mouse_filter = Control.MOUSE_FILTER_PASS
	_stock_area.gui_input.connect(_stock_scroll_input)
	_stock_area.resized.connect(_layout_grids)
	stock_row.add_child(_stock_area)
	_stock_grid = _grid()
	_stock_grid.mouse_filter = Control.MOUSE_FILTER_PASS
	_stock_area.add_child(_stock_grid)
	_stock_bar = VScrollBar.new()
	_stock_bar.step = 1.0
	_stock_bar.value_changed.connect(func(_value: float) -> void: _draw_stock_slots())
	stock_row.add_child(_stock_bar)


func refresh(title: String, bag: Array, stock: Dictionary, equipped: int, home := false,
		capacity := -1, next_uses := {}) -> void:
	_rest.visible = home
	_home_actions.visible = home
	_title.text = title
	_bag = bag
	_equipped = equipped
	_next_uses = next_uses
	var totals := Items.stock_totals(stock)
	if _stock != totals:
		_stock = totals
		_index_stock()
	if home:
		_update_home_actions(capacity)
	_revalidate_selection()
	_refresh_slots()


func _update_home_actions(capacity: int) -> void:
	var can_store := false
	var can_top_up := false
	if _bag.size() == Pack.SLOT_COUNT and (capacity < 0 or Items.count(_stock) < capacity):
		for index in range(Pack.HOTBAR_COUNT, Pack.SLOT_COUNT):
			if index == _equipped or Homes.deposit_limit(_bag[index], _stock, false) <= 0:
				continue
			can_store = true
			if Homes.deposit_limit(_bag[index], _stock, true) > 0:
				can_top_up = true
				break
	# Snapshots can arrive between pressing and releasing a button.
	_store_all.disabled = not can_store
	_top_up.disabled = not can_top_up


func set_message(text: String) -> void:
	_message.text = text


func _index_stock() -> void:
	_spans.clear()
	_stack_count = 0
	var items := _stock.keys()
	items.sort()
	for item in items:
		var count := int(_stock[item])
		if count <= 0:
			continue
		var stacks := ceili(float(count) / STACK_SIZE)
		_spans.append({"item": str(item), "first": _stack_count, "stacks": stacks})
		_stack_count += stacks
	_update_scroll_limit()


func _fit_frame() -> void:
	_frame.custom_minimum_size = Vector2(minf(810.0, maxf(0.0, size.x - 24.0)), minf(490.0, maxf(0.0, size.y - 24.0)))
	_layout_grids()


func _layout_grids() -> void:
	if not is_instance_valid(_stock_bar):
		return
	_bag_grid.columns = clampi(floori((_bag_scroll.size.x - 12.0 + GAP) / (SLOT_SIZE + GAP)), 1, 6)
	_stock_columns = clampi(floori((_stock_area.size.x + GAP) / (SLOT_SIZE + GAP)), 1, 6)
	_stock_rows = clampi(floori((_stock_area.size.y + GAP) / (SLOT_SIZE + GAP)), 1, 7)
	_stock_grid.columns = _stock_columns
	while _stock_slots.size() < _stock_columns * _stock_rows:
		_stock_slots.append(_new_slot(_stock_grid, false))
	for index in _stock_slots.size():
		_stock_slots[index].visible = index < _stock_columns * _stock_rows
	_update_scroll_limit()
	_draw_stock_slots()


func _update_scroll_limit() -> void:
	var rows := ceili(float(_stack_count + _stock_columns) / _stock_columns)
	_stock_bar.page = float(_stock_rows)
	_stock_bar.max_value = float(maxi(rows, _stock_rows))


func _stock_scroll_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_stock_bar.value += -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
		accept_event()


func _refresh_slots() -> void:
	for index in _bag_slots.size():
		var entry := _bag_entry(index)
		var selected: bool = _selected.get("side") == "bag" and int(_selected.get("slot", -1)) == index
		_set_slot(_bag_slots[index], entry, selected or _bag_destination == index, _equipped == index)
	_draw_stock_slots()
	_update_controls()


func _draw_stock_slots() -> void:
	var first := int(_stock_bar.value) * _stock_columns
	for index in mini(_stock_slots.size(), _stock_columns * _stock_rows):
		var entry := _stock_entry(first + index)
		var selected: bool = not entry.is_empty() and _selected.get("side") == "chest"
		selected = selected and entry.item == _selected.get("item") and entry.stack == _selected.get("stack")
		_set_slot(_stock_slots[index], entry, selected, false)


func _set_slot(slot: Slot, entry: Dictionary, selected: bool, held: bool) -> void:
	slot.show_entry(entry, selected, held)
	var item := str(entry.get("item", ""))
	if item.is_empty():
		slot.tooltip_text = _t("Пустая ячейка", "Empty slot")
	else:
		slot.tooltip_text = "%s ×%d" % [Inventory.item_name(item, _language), entry.qty]
		var durability := int(entry.get("durability", 0))
		if durability > 0:
			var format_text := _t("Прочность %d / %d", "Durability %d / %d") if slot.is_bag else \
				_t("Прочность при выдаче %d / %d", "Next item durability %d / %d")
			slot.tooltip_text += "\n" + format_text % [durability, Items.weapon_max_uses(item)]
		if _home_actions.visible and slot.is_bag and int(entry.slot) < Pack.HOTBAR_COUNT:
			slot.tooltip_text += "\n" + _t("Быстрый доступ. Переносится только вручную.", "Hotbar. Move this item manually.")


func _stock_entry(index: int) -> Dictionary:
	if index < _stack_count:
		for span in _spans:
			if index >= int(span.first) + int(span.stacks):
				continue
			var stack := index - int(span.first)
			return {"side": "chest", "item": span.item, "stack": stack, "qty": _stock_quantity(span.item, stack),
				"durability": int(_next_uses.get(span.item, Items.weapon_max_uses(span.item)))}
	return {}


func _bag_entry(index: int) -> Dictionary:
	var slot: Dictionary = _bag[index] if index >= 0 and index < _bag.size() else {}
	return {"side": "bag", "slot": index, "item": str(slot.get("item", "")),
		"qty": int(slot.get("qty", 0)), "durability": Pack.remaining_durability(slot)}


func _stock_quantity(item: String, stack: int) -> int:
	return clampi(int(_stock.get(item, 0)) - stack * STACK_SIZE, 0, STACK_SIZE)


func _source_quantity(entry: Dictionary) -> int:
	if entry.get("side") == "bag":
		var slot := _bag_entry(int(entry.get("slot", -1)))
		return int(slot.qty) if slot.item == entry.get("item") else 0
	if entry.get("side") == "chest":
		return _stock_quantity(str(entry.get("item", "")), int(entry.get("stack", 0)))
	return 0


func _bag_space(item: String, index: int) -> int:
	if item.is_empty() or _bag.size() != Pack.SLOT_COUNT:
		return 0
	var space := Pack.capacity(_bag, item)
	if index < 0:
		return space
	var slot := _bag_entry(index)
	if index >= _bag.size() or (not str(slot.item).is_empty() and slot.item != item):
		return 0
	return mini(space, maxi(0, Pack.stack_limit(item) - int(slot.qty)))


func _pick(slot: Slot) -> void:
	var entry := slot.entry
	var can_target: bool = slot.is_bag and _selected.get("side") == "chest" \
		and (str(entry.get("item", "")).is_empty() or _selected.item == entry.item)
	if can_target:
		_bag_destination = -1 if _bag_destination == int(entry.slot) else int(entry.slot)
	else:
		_selected = entry.duplicate() if int(entry.get("qty", 0)) > 0 else {}
		_bag_destination = -1
	_message.text = ""
	_update_controls(true)
	_refresh_slots()


func _revalidate_selection() -> void:
	if _source_quantity(_selected) <= 0:
		_selected.clear()
		_bag_destination = -1
	elif _bag_destination >= 0:
		var target := _bag_entry(_bag_destination)
		if not str(target.item).is_empty() and target.item != _selected.item:
			_bag_destination = -1


func _update_controls(reset_amount := false) -> void:
	var quantity := _source_quantity(_selected)
	var deposit: bool = _selected.get("side") == "bag"
	var maximum := mini(quantity, STACK_SIZE) if deposit else mini(quantity, _bag_space(str(_selected.get("item", "")), _bag_destination))
	var limit := maxi(1, maximum)
	_amount.max_value = limit
	if reset_amount:
		_amount.value = limit
	_amount.editable = maximum > 0
	_store.disabled = not deposit or maximum <= 0
	_withdraw.disabled = deposit or maximum <= 0
	if quantity <= 0:
		_selection_text.text = _t("Перетащите предмет или выберите его для переноса.", "Drag an item or select it to move it.")
		return
	_selection_text.text = "%s ×%d" % [Inventory.item_name(_selected.item, _language), quantity]
	if _bag_destination >= 0:
		_selection_text.text += _t("  →  ячейка %d", "  →  slot %d") % (_bag_destination + 1)
	if maximum <= 0:
		_selection_text.text += _t("  ·  Нет места", "  ·  No space")


func _submit(deposit: bool) -> void:
	if (deposit and _store.disabled) or (not deposit and _withdraw.disabled):
		return
	_send(_selected, deposit, _bag_destination, clampi(int(_amount.value), 1, STACK_SIZE))


func drag_quantity(data: Variant, onto_bag: bool, target: int) -> int:
	if not data is Dictionary or data.get("chest_panel") != get_instance_id():
		return 0
	var entry: Dictionary = data.get("entry", {})
	if entry.get("side") != ("chest" if onto_bag else "bag"):
		return 0
	var quantity := mini(int(entry.get("qty", 0)), _source_quantity(entry))
	if onto_bag:
		quantity = mini(quantity, _bag_space(str(entry.get("item", "")), target))
	return clampi(quantity, 0, STACK_SIZE)


func transfer_drag(data: Variant, onto_bag: bool, target: int) -> void:
	var quantity := drag_quantity(data, onto_bag, target)
	if quantity > 0:
		_send(data.entry, not onto_bag, target, quantity)


func _send(source: Dictionary, deposit: bool, target: int, quantity: int) -> void:
	_message.text = ""
	if deposit:
		transfer_requested.emit([int(source.slot), str(source.item)], quantity)
	else:
		transfer_requested.emit([str(source.item), target], quantity)


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_selected = {}
		_bag_destination = -1
		_stock_bar.value = 0.0
		_message.text = ""
		_refresh_slots()


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.add_theme_constant_override("h_separation", GAP)
	grid.add_theme_constant_override("v_separation", GAP)
	return grid


func _new_slot(parent: GridContainer, is_bag: bool) -> Slot:
	var slot := Slot.new()
	slot.panel = self
	slot.is_bag = is_bag
	slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	Inventory.skin_slot(slot)
	slot.pressed.connect(_pick.bind(slot))
	parent.add_child(slot)
	return slot


func _label(text: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label


func _button(parent: HBoxContainer, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 35
	Royal.button(button)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _theme() -> Theme:
	return Royal.theme()

func _t(ru: String, en: String) -> String:
	return ru if _language == "ru" else en
