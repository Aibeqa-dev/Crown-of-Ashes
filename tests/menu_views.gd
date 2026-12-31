extends "res://tests/checks.gd"
## Pictures of the main menu, page by page:
## godot --path . -s tests/menu_views.gd -- --out=/some/folder [--size=1600x900] [--lang=en]   (needs a window)

const Menu = preload("res://scripts/launch_menu.gd")
const Summary = preload("res://scripts/world_summary.gd")

func _run() -> void:
	var given := {"out": "user://", "size": "1600x900", "lang": "ru"}
	for argument in OS.get_cmdline_user_args():
		given[argument.get_slice("=", 0).trim_prefix("--")] = argument.get_slice("=", 1)
	root.size = Vector2i(int(given.size.get_slice("x", 0)), int(given.size.get_slice("x", 1)))
	DirAccess.make_dir_recursive_absolute(given.out)
	var now := int(Time.get_unix_time_from_system())
	var worlds := [
		{"id": "a", "title": "Зимняя застава", "name": "Ярослав", "mode": "solo", "path": "a", "saved_at": now - 600},
		{"id": "b", "title": "Волчий брод", "name": "Рогнеда", "mode": "network", "path": "b", "saved_at": now - 86400},
		{"id": "c", "title": "Мир 1", "name": "Ярослав", "mode": "solo", "path": "c", "saved_at": now - 86400 * 3},
	]
	var menu: Control = Menu.new()
	menu.setup(given.lang)
	root.add_child(menu)
	await _shot(given.out, "title-first-start")
	var told := {"a": ["winter", 14, 7], "b": ["autumn", 6, 3], "c": ["spring", 2, 1]}
	for id: String in told:
		menu.summaries._known[id] = {"saved_at": Summary.saved_at(id),
			"facts": {"season": told[id][0], "day": told[id][1], "wave": told[id][2], "over": false}}
	menu.set_worlds(worlds)
	await _shot(given.out, "title")
	menu.show_worlds(worlds)
	await _shot(given.out, "worlds")
	menu.show_new_world("Ярослав", "Мир 2")
	await _shot(given.out, "new-world")
	menu.show_network_setup([worlds[1]], PackedStringArray(["192.168.0.12"]), 24680, "b")
	menu.set_steam_worlds([{"name": "Застава у реки", "friend": "Мирон", "lobby": 1}])
	menu.set_discovered_servers([{"name": "Лесной стан", "address": "192.168.0.14", "port": 24680}])
	await _shot(given.out, "friends")
	menu.set_steam_worlds([])
	menu.set_discovered_servers([])
	menu._show_host_details(true)
	await _shot(given.out, "friends-empty")
	menu.show_lobby({"title": "Волчий брод", "host": true, "started": false, "self": 1, "rows": [
		{"peer": 1, "name": "Рогнеда", "playing": false}, {"peer": 2, "name": "Мирон", "playing": false}]}, "192.168.0.12:24680")
	menu.set_friend_code("7K3QD-0XW5M")
	menu.set_steam_friends([{"id": 1, "name": "Мирон", "playing": true}], true, "Друзья в Steam видят ваш мир на странице «Сетевая игра».")
	await _shot(given.out, "lobby")
	print("MENU_VIEWS_OK ", given.out)
	quit()

func _shot(out: String, id: String) -> void:
	for _frame in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(id + ".png"))
