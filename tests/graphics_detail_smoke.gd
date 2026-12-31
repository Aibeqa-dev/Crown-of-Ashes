extends "res://tests/checks.gd"
## The single parts of the picture: levels, hand-picked values, files of earlier versions, the settings page
## and, with a window on Forward+, what the world does with them.
## godot --path . -s tests/graphics_detail_smoke.gd (the settings alone also with --headless)

const Detail = preload("res://scripts/graphics_detail.gd")
const Settings = preload("res://scripts/settings_system.gd")
const Page = preload("res://scripts/settings_ui.gd")
const Look = preload("res://scripts/forward_look_3d.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const Sim = preload("res://scripts/simulation.gd")

var settings: Node

func _run() -> void:
	var kept := FileAccess.get_file_as_bytes(Settings.CONFIG_PATH)
	settings = Settings.new()
	root.add_child(settings)
	_check_old_files()
	_check_levels()
	await _check_page()
	_check_frame_limit()
	await _check_resolution()
	var seen := Look.active()
	if seen:
		await _check_world()
	if kept.is_empty():
		DirAccess.remove_absolute(Settings.CONFIG_PATH)
	else:
		FileAccess.open(Settings.CONFIG_PATH, FileAccess.WRITE).store_buffer(kept)
	if _passed:
		print("GRAPHICS_DETAIL_OK old files, levels, page, frame limit, resolution%s" % (", world" if seen else " (no Forward+, the world is not checked)"))
	quit(0 if _passed else 1)

func _check_old_files() -> void:
	for quality: String in Settings.EFFECT_LEVELS:
		var file := ConfigFile.new()
		file.set_value(Settings.SECTION, "effects", quality)
		file.save(Settings.CONFIG_PATH)
		settings.load_settings()
		_check(settings.values.effects == quality and Detail.matches(settings.values, quality), "an old file with %s changes the picture" % quality)
	var broken := ConfigFile.new()
	broken.set_value(Settings.SECTION, "effects", "low")
	broken.set_value(Settings.SECTION, "render_scale", "100")
	broken.set_value(Settings.SECTION, "shadows", 3)
	broken.set_value(Settings.SECTION, "glow", "yes")
	broken.save(Settings.CONFIG_PATH)
	settings.load_settings()
	_check(Detail.matches(settings.values, "low"), "broken values get through")
	# Edge smoothing used to be a switch, and every file holds its state.
	for case: Array in [["high", true, "high"], ["high", false, "off"], ["medium", false, "high"], ["low", false, "off"], ["low", true, "medium"]]:
		var file := ConfigFile.new()
		file.set_value(Settings.SECTION, "effects", case[0])
		file.set_value(Settings.SECTION, "smooth_edges", case[1])
		file.save(Settings.CONFIG_PATH)
		settings.load_settings()
		_check(settings.values.smooth_edges == case[2], "the old switch %s on %s becomes %s" % [case[1], case[0], settings.values.smooth_edges])

func _check_levels() -> void:
	settings.apply({"effects": "high"}, false)
	settings.apply({"water_reflections": false, "shadows": "medium"}, false)
	settings.load_settings()
	_check(not settings.values.water_reflections and settings.values.shadows == "medium", "hand-picked values are not saved")
	_check(settings.values.effects == "high" and not Detail.matches(settings.values, "high"), "hand-picked values pass for a level")
	settings.apply({"effects": "low"}, false)
	_check(Detail.matches(settings.values, "low"), "a new level keeps old values")

func _check_page() -> void:
	settings.apply({"effects": "high"}, false)
	var page := Page.new()
	root.add_child(page)
	page.setup(settings)
	page.open()
	page._switch_tab("graphics")
	await process_frame
	_check(_level(page) == "high", "the page does not show the level")
	page._edit("water_reflections", false)
	_check(_level(page) == "custom" and not page.apply_button.disabled, "a changed detail does not show as custom")
	page._edit("water_reflections", true)
	_check(_level(page) == "high" and page.level_chooser.item_count == 3, "the level does not come back")
	page._edit("grass", "off")
	page._edit("effects", "low")
	await process_frame
	await process_frame
	_check(_level(page) == "low" and Detail.matches(page.draft, "low"), "the level does not set the details")
	page._edit("haze", true)
	page._apply()
	_check(settings.values.haze and settings.values.effects == "low" and _level(page) == "custom", "the page does not save details")
	page._restore_defaults()
	_check(_level(page) == "high", "the defaults are not the high level")
	page.free()

func _check_frame_limit() -> void:
	for limit: int in [60, 120, 144, 97, 240, 0]:
		settings.apply({"fps_limit": limit}, false)
		settings.load_settings()
		_check(settings.values.fps_limit == limit and Engine.max_fps == limit, "a limit of %d does not work" % limit)
	for broken: Variant in [5, 1000, -60, "60", 60.5]:
		_check(settings._normalize({"fps_limit": broken}).fps_limit == 0, "a limit of %s gets through" % broken)
	var page := Page.new()
	root.add_child(page)
	page.setup(settings)
	page.open()
	page._switch_tab("graphics")
	var chooser: OptionButton = page.frame_limit[0]
	var slider: HSlider = page.frame_limit[1]
	_check(chooser.get_selected_metadata() == 0 and page.frame_limit[2].text == "—", "no limit is not shown")
	slider.value = 97
	_check(page.draft.fps_limit == 97 and chooser.item_count == 5 and chooser.get_selected_metadata() == 97, "the slider sets no own number")
	slider.value = 98
	_check(chooser.item_count == 5 and chooser.get_selected_metadata() == 98, "the own number does not follow the slider")
	for index in 4:
		chooser.select(index)
		chooser.item_selected.emit(index)
		var limit: int = Settings.FPS_LIMITS[index]
		_check(page.draft.fps_limit == limit and chooser.item_count == 4 and chooser.selected == index, "the list does not set %d" % limit)
		_check(limit == 0 or slider.value == limit, "the slider does not follow the list")
	slider.value = 75
	page._apply()
	_check(Engine.max_fps == 75 and settings.values.fps_limit == 75, "the page does not apply its limit")
	page.free()
	settings.apply({"fps_limit": 0}, false)

func _check_resolution() -> void:
	var screen := Vector2i(2560, 1440)
	_check(Settings.share_of("native", screen) == 1.0 and Settings.share_of("3840x2160", screen) == 1.0, "a full screen loses pixels")
	_check(is_equal_approx(Settings.share_of("1280x720", screen), 0.5), "1280x720 is not half of the display")
	_check(settings._normalize({"world_resolution": "junk"}).world_resolution == "native", "a broken resolution gets through")
	_check(settings._normalize({"window_mode": "borderless", "resolution": "1280x800"}).world_resolution == "native", "an old file blurs a full screen")
	var page := Page.new()
	root.add_child(page)
	page.setup(settings)
	page.open()
	page._switch_tab("screen")
	_check("resolution" in _rows(page) and "world_resolution" not in _rows(page), "a window has no size")
	page._edit("window_mode", "borderless")
	await process_frame
	await process_frame
	_check("world_resolution" in _rows(page) and "resolution" not in _rows(page), "a full screen has no resolution")
	page.free()

## Which of the two resolutions the page offers.
func _rows(page: Control) -> Array:
	var found := []
	for chooser: OptionButton in page.form.find_children("*", "OptionButton", true, false):
		if chooser.item_count > 4:
			found.append("resolution" if chooser.get_item_metadata(0) != "native" else "world_resolution")
		elif chooser.item_count > 0 and chooser.get_item_metadata(0) == "native":
			found.append("world_resolution")
	return found

func _level(page: Control) -> String:
	return page.level_chooser.get_item_metadata(page.level_chooser.selected)

func _check_world() -> void:
	var sim := Sim.new()
	sim.open(1848, "user://graphics-detail-%d.json" % Time.get_ticks_usec())
	var view: Node3D = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	Overhaul.apply(view)
	var air: Environment = view.get_node("WorldEnvironment").environment
	for quality: String in Settings.EFFECT_LEVELS:
		view.set_display_preferences(quality, false, "E", Detail.level(quality))
		_expect(view, air, Detail.level(quality), quality)
	# Every part changes alone and leaves the others as they are.
	for option: String in Detail.LEVELS.high:
		var detail := Detail.level("high")
		detail[option] = Detail.CHOICES[option][-1] if Detail.CHOICES.has(option) else false
		view.set_display_preferences("high", false, "E", detail)
		_expect(view, air, detail, option)
		await process_frame
	# Half the resolution of the display and the sharpness of the world multiply.
	var halved := Detail.level("high")
	halved.world_share = 0.5
	view.set_display_preferences("high", false, "E", halved)
	_check(is_equal_approx(root.scaling_3d_scale, 0.5) and root.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2, "a lower resolution changes nothing")
	halved.render_scale = 50
	view.set_display_preferences("high", false, "E", halved)
	_check(is_equal_approx(root.scaling_3d_scale, 0.25), "resolution and sharpness do not multiply")
	view.free()

func _expect(view: Node3D, air: Environment, detail: Dictionary, name: String) -> void:
	var rain: Node3D = view.weather.rain
	rain.amount = 1.0
	rain.glass = 1.0
	rain._show_parts()
	var found := {
		"render_scale": roundi(root.scaling_3d_scale * 100.0),
		"shadows": "off" if not view._light.shadow_enabled else view._look._shadows,
		"corner_shading": "high" if air.ssil_enabled else ("medium" if air.ssao_enabled else "off"),
		"grass": view._terrain.GRASS_SHARE.find_key(view._terrain._grass_share),
		"water_reflections": view._terrain._water_material.get_shader_parameter(&"reflections"),
		"haze": air.volumetric_fog_enabled and view._look._mist.visible,
		"glow": air.glow_enabled,
		"smooth_edges": "high" if root.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2 else ("medium" if root.screen_space_aa == Viewport.SCREEN_SPACE_AA_SMAA else "off"),
		"dense_weather": rain._splashes.visible and view.weather.flakes.amount > 1000,
		"screen_drops": rain._pane.visible,
	}
	for option: String in detail:
		_check(found[option] == detail[option], "%s: %s is %s instead of %s" % [name, option, found[option], detail[option]])
