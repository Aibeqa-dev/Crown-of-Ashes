extends SceneTree

const Hud = preload("res://scripts/game_ui.gd")
const Inventory = preload("res://scripts/inventory_ui.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Menu = preload("res://scripts/launch_menu.gd")
const Ledger = preload("res://scripts/resident_book_ui.gd")
const Royal = preload("res://art/royal/royal.gd")

var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(valid: bool, reason: String) -> void:
	if not valid:
		printerr("REALM_UI_FAILED ", reason)
		failed = true

func _run() -> void:
	_check_assets()
	for language in ["ru", "en"]:
		for viewport_size in [Vector2(1440, 900), Vector2(1280, 720), Vector2(1152, 720)]:
			await _check_language(language, viewport_size)
	if not failed:
		print("REALM_UI_OK 111 transparent thumbnails, RU/EN, materials, 24 bag slots, hotbars, slot moves, panel bounds, hints, needs, notices, bow icons, ledger tasks, center rebuilding and Porthole")
	quit(1 if failed else 0)

func _check_assets() -> void:
	var count := 0
	for asset in DirAccess.get_files_at("res://art/royal/relief"):
		if not asset.ends_with(".png"):
			continue
		var texture := Royal.relief(asset.get_basename())
		check(texture != null, asset + " is imported")
		if texture != null:
			var image := texture.get_image()
			check(image.get_used_rect().has_area(), asset + " has visible pixels")
			check(image.get_size() == Vector2i(144, 144) and image.detect_alpha() != Image.ALPHA_NONE,
				asset + " preserves its transparent 144 × 144 canvas")
		count += 1
	check(count == 111, "complete icon set")
	for item in ["bow", "arrow"]:
		var texture := Inventory.item_icon(item)
		check(texture != null and texture.get_image().get_used_rect().has_area(), item + " keeps its fallback icon")

func _check_language(language: String, viewport_size: Vector2) -> void:
	var stage := Control.new()
	root.add_child(stage)
	stage.size = viewport_size
	await _check_menu(stage, language)
	var hud := Hud.new()
	stage.add_child(hud)
	hud.setup(language)
	var inv := Inventory.new()
	hud.add_child(inv)
	inv.setup(language)
	var bag := Pack.new_bag()
	check(bag.size() == 32, "the snapshot uses 32 slots")
	if bag.size() != 32:
		stage.free()
		return
	bag[0] = {"item": "bow", "qty": 1}
	bag[7] = {"item": "camp_meal", "qty": 4}
	var contents := ["stone", "log", "wood", "iron_sword", "clothing"]
	for index in contents.size():
		bag[8 + index] = {"item": contents[index], "qty": 1}
	bag[31] = {"item": "bandage", "qty": 4}
	var frame := {
		"players": {"a": {"name": "Alexandra", "x": 0, "y": 0}},
		"bag": bag, "equipped": 7, "inventory": {"wood": 1, "stone": 1, "log": 1},
		"needs": {"hunger": true, "cold_damage": true},
	}
	hud.refresh(frame, "a")
	frame.equipped = 0
	bag[0].durabilities = [2]
	inv.refresh(frame, "a")
	check(inv.quick_slots[0].durability == 2 and inv.held_slot.durability == 2, "a worn bow in both views " + language)
	Pack.wear_weapon(bag, 0)
	inv.refresh(frame, "a")
	inv.select_slot(0)
	check(inv.quick_slots[0].durability == 1 and inv.inventory_quick_slots[0].durability == 1
		and inv.held_slot.durability == 1 and inv.quick_slots[0].tooltip_text.contains("1 / 75"),
		"a change in wear alone updates the hotbar, inventory, hand and tooltip " + language)
	inv.select_slot(11)
	check(inv.bag_slots[3].durability == Pack.remaining_durability(bag[11]) and inv.inventory_quick_slots[0].durability == 1
		and inv.bag_slots[0].durability == 0, "selection preserves weapon bars and leaves stone unmarked " + language)
	inv.select_slot(-1)
	frame.equipped = 7
	inv.refresh(frame, "a")
	check(inv.capacity_label.text.contains("6 / 24"), "occupied slots count only the backpack " + language)
	check(hud.build_buttons.settlement_center.icon != null, "town hall thumbnail " + language)
	var price: Label = hud.build_costs.settlement_center.wood
	check(price.text == "1 / 8", "material ratio " + language)
	var short_color := price.get_theme_color("font_color")
	frame.available_materials = {"wood": 8, "stone": 1, "log": 1}
	hud.refresh(frame, "a")
	check(price.text == "8 / 8" and short_color != price.get_theme_color("font_color"),
		"construction uses available supplies and distinguishes affordable material " + language)
	hud.set_starter_hint("Approach the branches and stones.")
	hud.notify("Исследуйте окрестности. Разведанные лагеря с пленными отмечаются на карте (M).")
	for key in ["inventory", "map", "build", "settlement", ""]:
		hud.show_panel(key)
		inv.show_inventory(key == "inventory")
		if key == "inventory":
			inv.select_slot(11)
		await process_frame
		await process_frame
		check(hud.starter_tip.visible == key.is_empty(), "hint visibility " + key + " " + language)
		check(inv.quick_slots[0].is_visible_in_tree() != (key == "inventory"),
			"world hotbar is visible only outside inventory " + key + " " + language)
		if key in ["inventory", "map", "build", "settlement"]:
			var panel: Control = inv.pane if key == "inventory" else hud.panel_views[key]
			var bounds := panel.get_global_rect()
			var context := "%s %s %s" % [key, language, viewport_size]
			check(Rect2(Vector2.ZERO, stage.size).encloses(bounds), "bounds " + context)
			check(not bounds.intersects(hud.toast.get_global_rect()), "toast over " + context)
			if key == "inventory":
				_check_player_slots(inv, language, viewport_size)
			else:
				check(not bounds.intersects(inv.quick_slots[0].get_global_rect()), "quick slots over " + context)
		var alerts_visible := hud.needs_alerts_plate.is_visible_in_tree()
		check(alerts_visible == (key not in ["inventory", "map"]), "needs visibility " + key + " " + language)
		if alerts_visible:
			var hungry: Label = hud.needs_alerts.get_child(0)
			var cold: Label = hud.needs_alerts.get_child(1)
			check(hungry.is_visible_in_tree() and cold.is_visible_in_tree()
				and hungry.text.contains("Вы голодны" if language == "ru" else "You are hungry")
				and cold.text.contains("Холод отнимает здоровье" if language == "ru" else "Cold is draining health"),
				"simultaneous private needs messages " + language)
			check(not hud.needs_alerts_plate.get_global_rect().intersects(hud.mini_map.get_global_rect()),
				"needs clear the minimap " + language)
	check(hud.toast.visible and hud.toast_label.text.begins_with("Исследуйте"), "ordinary toast survives panel changes " + language)
	check(not inv.inventory_quick_slots[0].is_visible_in_tree() and inv.quick_slots[7].is_visible_in_tree(),
		"closing inventory restores the world hotbar " + language)
	var equips: Array = []
	inv.action_requested.connect(func(action: String, args: Array) -> void: equips.append([action, args]))
	inv.quick_slots[7].pressed.emit()
	check(equips == [["equip", [7]]], "the world hotbar still equips slot 8 " + language)
	_check_center_rebuilding(hud, frame, language)
	await _check_hints_and_notice(hud, language, viewport_size)
	_check_ledger(stage, language)
	stage.free()

func _check_center_rebuilding(hud: Control, initial_frame: Dictionary, language: String) -> void:
	var paused := "Строительство приостановлено" if language == "ru" else "Construction is paused"
	check(hud.build_rows.campfire.visible and hud.found_option.visible and not hud.placement_hint.text.contains(paused),
		"first founding keeps the normal catalog and hint " + language)
	var frame := initial_frame.duplicate(true)
	frame.own_settlement = {"name": "Existing village", "x": 0, "y": 0}
	# A recorded settlement and old outposts must not imply that its main center is ready.
	frame.build_counts = {"settlement_center": 1}
	frame.completed = {"settlement_center": 1}
	frame.center_rebuild_required = true
	frame.center_rebuild_placed = false
	hud.refresh(frame, "a")
	hud.show_panel("build")
	check(hud.placement_hint.is_visible_in_tree() and hud.placement_hint.text.contains(paused)
		and hud.build_rows.settlement_center.is_visible_in_tree() and not hud.build_buttons.settlement_center.disabled,
		"the catalog explains the lock and offers a new council yard " + language)
	for kind: String in hud.build_rows:
		if kind != "settlement_center":
			check(not hud.build_rows[kind].visible and hud.build_buttons[kind].disabled,
				"other construction is blocked during reconstruction " + language + " " + kind)
	hud.show_panel("settlement")
	var actions: Array = []
	var record := func(action: String, value: String) -> void: actions.append([action, value])
	hud.ui_action.connect(record)
	check(hud.founding_hint.is_visible_in_tree() and hud.founding_hint.text.contains(paused)
		and hud.found_option.is_visible_in_tree() and not hud.found_option.disabled,
		"the settlement panel explains the lock and offers placement " + language)
	hud.found_option.pressed.emit()
	check(actions == [["select_build", "settlement_center"]], "placement still selects the normal center building " + language)
	hud.ui_action.disconnect(record)
	frame.center_rebuild_placed = true
	hud.set_bindings({"interact": "F"})
	hud.refresh(frame, "a")
	var finish := "Достройте вечевой двор" if language == "ru" else "Finish rebuilding the council yard"
	var shortcut := "нажмите F" if language == "ru" else "press F"
	check(hud.placement_hint.text.contains(paused) and hud.placement_hint.text.contains(finish)
		and hud.founding_hint.text.contains(finish) and hud.founding_hint.text.contains(shortcut),
		"both panels explain how to finish the foundation and use the rebound key " + language)
	check(not hud.found_option.visible and not hud.build_rows.settlement_center.visible,
		"an existing foundation prevents a second replacement " + language)
	frame.center_rebuild_required = false
	frame.center_rebuild_placed = false
	hud.refresh(frame, "a")
	check(not hud.placement_hint.text.contains(paused) and not hud.founding_hint.visible and hud.build_rows.campfire.visible,
		"completed rebuilding clears the notice and restores the catalog " + language)
	hud.refresh(initial_frame, "a")
	hud.show_panel("")

func _check_player_slots(inv: Control, language: String, viewport_size: Vector2) -> void:
	var context := "%s %s" % [language, viewport_size]
	var quick: Array = inv.inventory_quick_slots
	var bag_slots: Array = inv.bag_slots
	check(inv.quick_slots.size() == 8 and quick.size() == 8 and bag_slots.size() == 24,
		"the inventory shows 8 quick slots and 24 backpack slots " + context)
	if quick.size() != 8 or bag_slots.size() != 24:
		return
	var caption := inv.pane.find_child("InventoryQuickLabel", true, false) as Label
	check(caption != null and caption.is_visible_in_tree()
		and caption.text == ("Быстрый доступ" if language == "ru" else "Hotbar"), "localized hotbar heading " + context)
	var footer_y: float = quick[0].get_global_rect().position.y
	var pane_bounds: Rect2 = inv.pane.get_global_rect()
	for index in quick.size():
		var inner_slot: Inventory.ItemSlot = quick[index]
		var world_slot: Inventory.ItemSlot = inv.quick_slots[index]
		var rect := inner_slot.get_global_rect()
		check(inner_slot.index == index and inner_slot.kind == world_slot.kind and inner_slot.quantity == world_slot.quantity,
			"both hotbars show the same quick slot %d %s" % [index, context])
		check(inv.pane.is_ancestor_of(inner_slot) and not inv.pane.is_ancestor_of(world_slot)
			and inner_slot.is_visible_in_tree() and not world_slot.is_visible_in_tree()
			and pane_bounds.encloses(rect) and is_equal_approx(rect.position.y, footer_y),
			"quick slot %d fits in the single visible inventory row %s" % [index, context])
	for index in bag_slots.size():
		var slot: Inventory.ItemSlot = bag_slots[index]
		check(slot.index == index + 8 and slot.key_label.is_empty(), "backpack uses only slots 8–31 " + context)
	check(footer_y >= bag_slots[0].get_global_rect().end.y, "hotbar sits under the inventory columns " + context)
	check(quick[0].kind == "bow" and quick[7].kind == "camp_meal" and quick[7].held
		and bag_slots[0].kind == "stone" and bag_slots[23].kind == "bandage", "items and equipped slot use their actual indexes " + context)
	inv.set_bindings({"hotbar_1": "F6", "hotbar_8": "K"})
	check(quick[0].key_label == "F6" and inv.quick_slots[0].key_label == "F6"
		and quick[7].key_label == "K" and inv.quick_slots[7].key_label == "K"
		and quick[0].tooltip_text.begins_with("F6") and inv.quick_slots[0].tooltip_text.begins_with("F6"),
		"both rows update after remapping the first and last shortcut " + context)
	var actions: Array = []
	var record := func(action: String, args: Array) -> void: actions.append([action, args])
	inv.action_requested.connect(record)
	for slot in [quick[7], bag_slots[23]]:
		slot.pressed.emit()
		check(inv.selected == slot.index and slot.highlighted, "click selects slot %d %s" % [slot.index, context])
		inv.amount_box.value = 2
		check(not inv.split_button.disabled and not inv.drop_button.disabled and inv.use_consumable.visible,
			"stack actions are available on slot %d %s" % [slot.index, context])
		inv.split_button.pressed.emit()
		inv.drop_button.pressed.emit()
		inv.use_consumable.pressed.emit()
	inv.held_slot.pressed.emit()
	check(inv.selected == 7, "the held-item preview selects the actual equipped quick slot " + context)
	_check_slot_move(bag_slots[0], quick[6], context)
	_check_slot_move(quick[7], bag_slots[0], context)
	check(actions == [["slot_split", [7, 2]], ["slot_drop", [7, 2]], ["use_item", ["camp_meal"]],
		["slot_split", [31, 2]], ["slot_drop", [31, 2]], ["use_item", ["bandage"]],
		["slot_move", [8, 6]], ["slot_move", [7, 8]]], "stack actions and moves send their real slot indexes " + context)
	inv.action_requested.disconnect(record)

func _check_slot_move(source: Inventory.ItemSlot, destination: Inventory.ItemSlot, context: String) -> void:
	var drag := {"crown_bag_slot": source.index, "crown_bag_item": source.kind}
	check(source.can_drag and destination.can_drag and not source._can_drop_data(Vector2.ZERO, drag)
		and destination._can_drop_data(Vector2.ZERO, drag), "can move %d to %d %s" % [source.index, destination.index, context])
	destination._drop_data(Vector2.ZERO, drag)

func _check_hints_and_notice(hud: Control, language: String, viewport_size: Vector2) -> void:
	var context := "%s %s" % [language, viewport_size]
	var long_hint := "Подойдите к веткам и камням. Нажмите E, чтобы подобрать материалы для первого инструмента." if language == "ru" \
		else "Approach the branches and stones. Press E to collect enough material for your first tool."
	hud.set_starter_hint(long_hint)
	await process_frame
	await process_frame
	check(hud.starter_label.get_line_count() >= 2, "starter hint wraps " + context)
	hud.set_starter_hint("")
	check(not hud.starter_tip.visible, "the hint panel hides without a hint " + context)
	hud.show_placement("settlement_center", {}, "Choose a free cell.", false)
	await process_frame
	check(not hud.toast.get_global_rect().intersects(hud.preview_info.get_global_rect()),
		"notice clears placement help " + context)
	hud.show_placement("", {}, "", false)

func _check_menu(stage: Control, language: String) -> void:
	var menu := Menu.new()
	stage.add_child(menu)
	menu.setup(language)
	menu.set_continue_available(true)
	await process_frame
	await process_frame
	check(menu.play_button.text == ("Играть" if language == "ru" else "Play"), "menu language " + language)
	check(menu.title_page.get_rect().end.y <= stage.size.y, "title controls fit " + language)
	menu.show_network_setup([], PackedStringArray(["127.0.0.1"]), 24680)
	menu.set_porthole_available(false)
	check(menu.porthole_download_button.is_visible_in_tree(), "Porthole download action can be shown " + language)
	var requests: Array = []
	menu.porthole_join_requested.connect(func(code: String) -> void: requests.append(["invite", code]))
	menu.network_join_requested.connect(func(address: String, port: int) -> void: requests.append([address, port]))
	menu.address.text = "porthole: realm-test-invite"
	menu._submit_direct()
	menu.address.text = "127.0.0.1:24680"
	menu._submit_direct()
	check(requests == [["invite", "realm-test-invite"], ["127.0.0.1", 24680]], "both join paths dispatch " + language)
	menu.set_porthole_available(true)
	menu.show_lobby({"title": "Realm", "host": true, "self": 1, "started": false, "rows": []}, "127.0.0.1:24680")
	menu.set_porthole_invite("porthole:realm-test-invite", "")
	check(menu.lobby_endpoint_row.is_visible_in_tree() and menu.lobby_invite_row.is_visible_in_tree()
		and menu.invite_copy_button.text == ("Копировать приглашение" if language == "ru" else "Copy invite"),
		"host can still share both endpoint and invite " + language)
	menu.show_lobby({"title": "Realm", "host": false, "self": 2, "started": false, "rows": []}, "")
	check(not menu.lobby_invite_row.is_visible_in_tree(), "guests do not see a host invite action " + language)
	menu.free()

func _check_ledger(stage: Control, language: String) -> void:
	var ledger := Ledger.new()
	stage.add_child(ledger)
	ledger.setup(language)
	ledger.refresh({"residents": {"worker": {"name": "Alexandra"}}}, {})
	ledger.show()
	var orders: Array = []
	ledger.action_requested.connect(func(action: String, arguments: Array) -> void: orders.append([action, arguments]))
	var gather := _choose(ledger.job_picker, "gather")
	check(gather >= 0, "ledger offers resource harvest " + language)
	if gather >= 0:
		check(ledger.job_picker.get_item_text(gather) == ("Добывать ресурсы" if language == "ru" else "Harvest resources"),
			"harvest terminology preserved " + language)
		check(not ledger.zone_row.visible and not ledger.source_row.visible and not ledger.destination_row.visible,
			"harvest has no manual fields " + language)
		check(_choose(ledger.item_picker, "log") >= 0, "harvest offers logs " + language)
		ledger.amount.value = 3
		ledger.submit.pressed.emit()
		check(orders == [["resident_task", ["worker", {"kind": "gather", "item": "log", "amount": 3}]]],
			"harvest sends the current action payload " + language)
	var pickup := _choose(ledger.job_picker, "pickup")
	check(pickup >= 0, "ledger offers a separate ground-pickup order " + language)
	if pickup >= 0:
		check(ledger.job_picker.get_item_text(pickup) == ("Подбирать предметы с земли" if language == "ru" else "Pick up items from the ground")
			and ledger.zone_row.visible and ledger.source_row.visible, "ground pickup keeps its fields " + language)
		check(_choose(ledger.item_picker, "branch") >= 0 and _choose(ledger.item_picker, "log") >= 0 and _choose(ledger.item_picker, "deer_hide") >= 0,
			"pickup offers what the land gives " + language)
		for made: String in ["iron_ingot", "iron_sword", "stone_sword_2", "meal", "shorts", "might_ring"]:
			check(_choose(ledger.item_picker, made) < 0, "pickup hides %s that nobody dropped %s" % [made, language])
		var residents := {"residents": {"worker": {"name": "Alexandra"}}}
		ledger.refresh(residents, {"d1": {"item": "iron_sword", "qty": 1, "x": 1.0, "y": 1.0}, "starter_axe": {"item": "axe", "qty": 1, "x": 1.0, "y": 1.0}})
		check(_choose(ledger.item_picker, "iron_sword") >= 0 and _choose(ledger.item_picker, "axe") < 0, "a dropped sword can be picked up " + language)
		_choose(ledger.item_picker, "iron_sword")
		ledger.refresh(residents, {})
		check(ledger.item_picker.get_selected_metadata() == "iron_sword", "the choice stays when the sword is gone " + language)
		_choose(ledger.job_picker, "guard")
		_choose(ledger.job_picker, "pickup")
		check(_choose(ledger.item_picker, "iron_sword") < 0, "a new order forgets the sword " + language)
		ledger.refresh({"residents": {"other": {"name": "Boris", "task": {"kind": "pickup", "item": "rope", "amount": 2}}}}, {})
		check(ledger.item_picker.get_selected_metadata() == "rope", "an order in progress shows its item " + language)
	ledger.free()

func _choose(picker: OptionButton, value: String) -> int:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == value:
			picker.select(index)
			picker.item_selected.emit(index)
			return index
	return -1
