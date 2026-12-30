extends SceneTree
## Draws every window of the interface into PNG files, to look at the style and to compare two versions.
## Prepare a world with tests/winter_worlds.gd in the user folder first, then:
## godot --path . --rendering-driver opengl3 --resolution 1440x900 -s tests/interface_views.gd -- --out=/some/folder [--only=hud,map]

const Network = preload("res://scripts/network_system.gd")
const PATIENCE := 1200

var client: Node
var out := ""
var only := PackedStringArray()
var extent := Vector2i(1440, 900)

func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		elif argument.begins_with("--only="):
			only = argument.trim_prefix("--only=").split(",")
		elif argument.begins_with("--size="):
			var parts := argument.trim_prefix("--size=").split("x")
			extent = Vector2i(int(parts[0]), int(parts[1]))
	if out.is_empty():
		printerr("INTERFACE_VIEWS_FAILED pass -- --out=folder")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()

func _run() -> void:
	root.size = extent
	var session := Network.new()
	session.name = "Session"
	root.add_child(session)
	client = load("res://Client.tscn").instantiate()
	client.bind(session, {"skip-prologue": true})
	root.add_child(client)
	root.size = extent
	if only.is_empty() or only.has("menu"):
		await _menus()
	if await _enter_world():
		await _windows()
		print("INTERFACE_VIEWS_OK ", out)
		quit(0)
	else:
		printerr("INTERFACE_VIEWS_FAILED no world opened")
		quit(1)

func _shot(id: String, frames := 6) -> void:
	if not only.is_empty() and id not in only:
		return
	for _index in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(id + ".png"))
	print("view %s %.0f s" % [id, Time.get_ticks_msec() * 0.001])

func _menus() -> void:
	await _shot("menu")
	client.menu.show_worlds("solo", client.profiles.list_worlds("solo"))
	client.menu.world_list.select(0)
	client.menu._refresh_controls()
	await _shot("worlds")
	client.menu._request_delete(client.menu.worlds[0])
	await _shot("dialog")
	client.menu.delete_dialog.hide()
	client._show_network_setup()
	await _shot("network")
	client.menu.show_lobby({"title": "Застава", "host": true, "started": false, "self": 1, "rows": [
		{"peer": 1, "name": "Ярина", "playing": false}, {"peer": 2, "name": "Мирон", "playing": false}]}, "192.168.0.12:24680")
	await _shot("lobby")
	client.menu.show_character_editor("solo", {"name": "Ярина"})
	await _shot("character", 20)
	client.menu.show_title_screen()

func _enter_world() -> bool:
	var worlds: Array = client.profiles.list_worlds("solo")
	if worlds.is_empty():
		return false
	worlds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.title) < str(b.title))
	# The world is drawn for a few frames only: a computer without a video card needs seconds for each.
	root.disable_3d = true
	client.settings.values.effects = "low"
	client.settings.values.reduce_motion = true
	client._world_requested("solo", worlds[0].id, worlds[0].title)
	for _index in PATIENCE:
		await process_frame
		if is_instance_valid(client.hud) and not client.frame.is_empty():
			break
	if not is_instance_valid(client.hud):
		return false
	for _index in 25:
		await process_frame
	await _freeze_world()
	return true

## One picture of the world stays behind the windows, so that only the interface is drawn from here on.
func _freeze_world() -> void:
	client.layer.hide()
	client.overlay.hide()
	root.disable_3d = false
	for _index in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var picture := TextureRect.new()
	picture.texture = ImageTexture.create_from_image(root.get_texture().get_image())
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var behind := CanvasLayer.new()
	behind.layer = 1
	behind.add_child(picture)
	root.add_child(behind)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.disable_3d = true
	client.layer.show()
	client.overlay.show()

func _open(id: String) -> void:
	if client.panel != id:
		client.toggle_panel(id)

func _windows() -> void:
	client.toggle_panel("")
	await _shot("hud")
	# From here on the server no longer changes what the windows show.
	client.session.snapshot_received.disconnect(client._snapshot)
	client.hud.notify("Постройка завершена: дом")
	client.hud._refresh_bosses({"state": "active", "bosses": [{"variant": "boss_gundar", "health": 190.0, "max_health": 260.0}]})
	client.hud.raid_badge.show()
	client.hud.raid_count.text = "Серых Плащей осталось 5 из 9"
	client.hud.needs_alerts_plate.show()
	client.hud.needs_alerts.get_child(0).show()
	client.hud.needs_alerts.get_child(0).text = "Вы голодны · Поешьте"
	client.hud.xp_bar.value = client.hud.xp_bar.max_value * 0.6
	client.hud.xp_bar.modulate.a = 1.0
	await _shot("raid", 1)
	client.hud.toast.hide()
	for id in ["build", "settlement", "map", "inventory", "hero", "clan"]:
		_open(id)
		if id == "inventory":
			client.inventory_view.select_slot(0)
		await _shot(id, 12)
		if id == "build":
			for category: String in client.hud.build_tabs:
				client.hud.open_build_tab(category)
				await _shot("build_" + category)
	client.clan_view.refresh({})
	await _shot("clan_choice", 1)
	_open("inventory")
	client.inventory_view._show_recipes(true)
	await _shot("crafting")
	var buildings: Dictionary = client.frame.buildings
	for id: String in buildings:
		if buildings[id].type == "warehouse":
			client.active_storage_id = id
			client.chest_view.refresh("Склад", client.frame.bag, buildings[id].get("stock", {"firewood": 90, "camp_meal": 8}), 0)
	_open("storage")
	await _shot("storage", 1)
	for id: String in buildings:
		if buildings[id].type == "settlement_center":
			client._open_building_use(id)
	await _shot("building")
	client._refresh_resident_book()
	_open("resident_book")
	await _shot("ledger")
	client.resident_inventory_view.refresh("resident", {"name": "Мирон", "health": 90.0, "max_health": 100.0, "role": "lumberjack",
		"state": "working", "tool": "axe", "bag": [{"item": "log", "qty": 3}]}, client.frame.bag)
	_open("resident_inventory")
	await _shot("resident")
	client.toggle_panel("")
	client.pause_view.show()
	await _shot("pause")
	client.pause_view.hide()
	client._open_settings()
	for tab: String in ["graphics", "sound", "controls"]:
		client.settings_view._switch_tab(tab)
		await _shot("settings_" + tab)
		if tab == "graphics":
			var chooser: OptionButton = client.settings_view.form.find_children("*", "OptionButton", true, false)[0]
			chooser.show_popup()
			await _shot("popup")
			chooser.get_popup().hide()
	client.settings_view.dismiss()
	client.death_screen.present("ru", true, true)
	await _shot("death", 25)
