extends SceneTree
## Draws the Graphics page of the settings, at the top and scrolled down, into PNG files.
## godot --path . --resolution 1440x900 -s tests/settings_view.gd -- --out=/some/folder [--language=en]

const Settings = preload("res://scripts/settings_system.gd")
const Page = preload("res://scripts/settings_ui.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := ""
	var language := "ru"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		elif argument.begins_with("--language="):
			language = argument.trim_prefix("--language=")
	if out.is_empty():
		printerr("SETTINGS_VIEW_FAILED pass -- --out=folder")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	var settings := Settings.new()
	root.add_child(settings)
	# Nothing here is applied or saved.
	settings.values = settings.defaults()
	settings.values.language = language
	var page := Page.new()
	root.add_child(page)
	page.setup(settings)
	page.open()
	page._switch_tab("graphics")
	await _shot(out.path_join("graphics-top.png"))
	page._edit("water_reflections", false)
	page._edit("shadows", "medium")
	page._edit("fps_limit", 97)
	page._refill()
	page.scroll.scroll_vertical = 330
	await _shot(out.path_join("graphics-middle.png"))
	page.scroll.scroll_vertical = 9999
	await _shot(out.path_join("graphics-end.png"))
	print("SETTINGS_VIEW_OK ", out)
	quit()

func _shot(path: String) -> void:
	for _index in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
