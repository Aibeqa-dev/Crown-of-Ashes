extends SceneTree
## Pictures of the hero editor, tab by tab:
## godot --path . -s tests/hero_creation_views.gd -- --out=/some/folder [--size=1600x900] [--lang=en]

const Menu = preload("res://scripts/launch_menu.gd")
const HEROES := [
	["body", {"name": "Ярослав", "build": 70, "height": 70, "hair_style": 7, "hair_color": 4, "beard": 5, "paint": 3, "cloth": 2, "eyes": 1}],
	["face", {"name": "Ратибор", "hair_style": 6, "hair_color": 3, "beard": 4, "paint": 2, "eyes": 2, "cloth": 1}],
	["voice", {"name": "Рогнеда", "gender": 1, "hair_style": 7, "hair_color": 6, "paint": 1, "cloth": 3, "voice": 5}],
	["face", {"name": "Ярина", "gender": 1, "hair_style": 5, "hair_color": 1, "paint": 4, "eyes": 4}],
]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var given := {"out": "user://", "size": "1440x900", "lang": "ru"}
	for argument in OS.get_cmdline_user_args():
		given[argument.get_slice("=", 0).trim_prefix("--")] = argument.get_slice("=", 1)
	root.size = Vector2i(int(given.size.get_slice("x", 0)), int(given.size.get_slice("x", 1)))
	var menu: Control = Menu.new()
	menu.setup(given.lang)
	root.add_child(menu)
	for index in HEROES.size():
		menu.show_character_editor("solo", HEROES[index][1])
		menu.editor.show_tab(HEROES[index][0])
		if HEROES[index][0] == "voice":
			menu.editor.preview_3d.gesture(&"Cast")
		for _frame in 14:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(str(given.out).path_join("hero-%d.png" % index))
	print("HERO_CREATION_VIEWS_OK ", given.out)
	quit()
