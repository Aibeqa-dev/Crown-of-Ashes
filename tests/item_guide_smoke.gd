extends SceneTree

const Inventory = preload("res://scripts/inventory_ui.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
var failed := false

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, why: String) -> void:
	if not ok:
		failed = true
		printerr("ITEM_GUIDE_FAILED ", why)

func _run() -> void:
	for locale in ["ru", "en"]:
		var stage := Control.new()
		root.add_child(stage)
		stage.size = Vector2(1152, 720)
		var inv := Inventory.new()
		stage.add_child(inv)
		inv.setup(locale)
		var bag := Pack.new_bag()
		bag[9] = {"item": "axe", "qty": 1}
		inv.refresh({"bag": bag, "clan": {"id": "emberforge"}})
		inv.show_inventory(true)
		inv.select_slot(9)
		inv.guide_button.pressed.emit()
		var book := inv.guide
		await process_frame
		await process_frame
		check(book.is_visible_in_tree() and not inv.inventory_page.visible and book.current == "axe", "open on selection")
		check(book.index.item_count == Items.STORABLE.size(), "complete index")
		check(book.get_global_rect().end.x <= stage.size.x and book.get_global_rect().end.y <= stage.size.y, "book fits " + locale)
		var labels := {}
		for item: String in Items.STORABLE:
			var label := Inventory.item_name(item, locale)
			check(label != item and not labels.has(label), "distinct title " + item)
			labels[label] = true
			var description := book.describe(item)
			check(not description.is_empty(), "source or recipe " + item)
			if Pack.RECIPES.has(item):
				for kind in Pack.recipe_stations(item):
					var data: Resource = Economy.BUILDINGS[kind]
					check(description.contains(data.name_ru if locale == "ru" else data.name_en), "station " + kind)
				for recipe in [Pack.RECIPES[item], Pack.ALTERNATE_RECIPES.get(item, {})]:
					for ingredient in recipe:
						check(description.contains("[url=%s]" % ingredient), "ingredient " + ingredient)
			elif not item in Items.WEAPON_VARIANTS:
				check(not book._sources(item).is_empty(), "obtainable " + item)
		check(book.describe("axe_3").contains("×4") and book.describe("axe_3").contains("[url=axe_2]"), "clan upgrade cost")
		book.detail.meta_clicked.emit("stone")
		check(book.current == "stone" and book.detail.text.contains("[url=pickaxe]"), "follow ingredient")
		book.previous.pressed.emit()
		check(book.current == "axe", "return to recipe")
		book.search.text_changed.emit("xyzxyz")
		check(book.index.item_count == 0 and book.detail.text.is_empty(), "empty results")
		book.search.text_changed.emit("железный меч" if locale == "ru" else "iron sword")
		check(book.index.item_count == 1 and book.current == "iron_sword", "find a named weapon by material and type")
		var smith: Resource = Economy.BUILDINGS.smith
		book.search.text_changed.emit(smith.name_ru if locale == "ru" else smith.name_en)
		check(book.index.item_count > 1 and "smith" in Pack.recipe_stations(book.current), "find recipes by station")
		book.search.text_changed.emit(Inventory.item_name("iron_ingot", locale).to_upper())
		check(book.index.item_count == 1 and book.current == "iron_ingot", "search")
		book.closed.emit()
		check(inv.inventory_page.visible and inv.selected == 9, "keep selection")
		inv.open_guide()
		check(book.index.item_count == Items.STORABLE.size() and book.current == "axe", "restore full list after search")
		book.open("axe_3", "emberforge")
		var clan_cost := book.detail.text
		book.open("axe_3", "")
		check(book.detail.text != clan_cost and book.current == "axe_3", "update clan cost with unchanged index")
		var row := book.index.get_selected_items()[0]
		check(book.index.get_item_metadata(row) == "axe_3", "select another item in reused list")
		inv.show_inventory(false)
		check(not book.visible and inv.world_hotbar.visible, "reset on close")
		stage.free()
	if not failed:
		print("ITEM_GUIDE_OK ", Items.STORABLE.size(), " entries, sources, stations, recipes, links, search and layout in RU/EN")
	quit(1 if failed else 0)
