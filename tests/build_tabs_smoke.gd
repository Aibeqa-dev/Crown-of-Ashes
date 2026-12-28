extends SceneTree
## The construction catalog is split into tabs: every building is under one of them, and no tab has to be scrolled.
## godot --headless --path . -s tests/build_tabs_smoke.gd

const Hud = preload("res://scripts/game_ui.gd")
const Economy = preload("res://scripts/economy_catalog.gd")

var failed := false
var hud: Control
var frame := {"players": {"a": {"name": "Ярина", "x": 0, "y": 0}}, "bag": [], "inventory": {}}

func _initialize() -> void:
	_run.call_deferred()

func check(valid: bool, reason: String) -> void:
	if not valid:
		printerr("BUILD_TABS_FAILED ", reason)
		failed = true

func _run() -> void:
	_check_catalog()
	for language in ["ru", "en"]:
		var stage := Control.new()
		root.add_child(stage)
		stage.size = Vector2(1440, 900)
		hud = Hud.new()
		stage.add_child(hud)
		hud.setup(language)
		await _check_start(language)
		await _check_village(language)
		await _check_rebuilding(language)
		stage.free()
	if not failed:
		print("BUILD_TABS_OK every building has a tab, clicks and the wheel switch them, locked tabs, no scrolling, lost center")
	quit(1 if failed else 0)

func _refresh() -> void:
	hud.refresh(frame, "a")
	hud.show_panel("build")
	for _index in 3:
		await process_frame

func _check_catalog() -> void:
	for kind: String in Economy.BUILDINGS:
		check(Hud.BUILD_CATEGORIES.has(Economy.BUILDINGS[kind].category), "%s has no tab" % kind)

## Before the village exists only the buildings of the first day are offered.
func _check_start(language: String) -> void:
	await _refresh()
	check(hud.build_rows.shelter.is_visible_in_tree() and hud.build_rows.settlement_center.is_visible_in_tree(),
		"the catalog opens on the homes " + language)
	check(not hud.build_rows.campfire.is_visible_in_tree(), "the campfire waits under its own tab " + language)
	for category: String in hud.build_tabs:
		var tab: Button = hud.build_tabs[category]
		check(tab.disabled == (category not in ["homes", "hearth"]), "tab %s before the village %s" % [category, language])
		check(tab.icon != null and not tab.tooltip_text.is_empty(), "picture and name of tab %s %s" % [category, language])
	check(hud.build_control("campfire") == hud.build_tabs.hearth, "the tutorial points at the tab first " + language)
	await _click(hud.build_tabs.hearth)
	check(hud.build_rows.campfire.is_visible_in_tree() and not hud.build_rows.shelter.is_visible_in_tree(), "a click opens the tab " + language)
	check(hud.build_control("campfire") == hud.build_buttons.campfire, "then the tutorial points at the building " + language)
	await _wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(hud.build_tab == "hearth", "the wheel does not open locked tabs " + language)
	await _click(hud.build_tabs.hearth)
	check(hud.build_tabs.hearth.button_pressed, "a second click leaves the tab chosen " + language)

func _check_village(language: String) -> void:
	frame.own_settlement = {"name": "Застава", "x": 0, "y": 0}
	frame.build_counts = {"settlement_center": 1}
	frame.completed = {}
	for kind: String in Economy.BUILDINGS:
		frame.completed[kind] = 1
	frame.completed.ballista_plan = 1
	await _refresh()
	check(hud.build_tab == "hearth", "the chosen tab is remembered " + language)
	await _wheel(MOUSE_BUTTON_WHEEL_UP)
	var shown := {}
	for category: String in hud.build_tabs:
		check(hud.build_tab == category, "the wheel reaches tab %s %s" % [category, language])
		var viewport: Rect2 = hud.build_scroll.get_global_rect()
		for kind: String in hud.build_rows:
			var row: Control = hud.build_rows[kind]
			if row.is_visible_in_tree():
				shown[kind] = true
				check(viewport.grow(0.5).encloses(row.get_global_rect()), "%s fits without scrolling %s" % [kind, language])
		var pane: Control = hud.panel_views.build
		check(absf(pane.size.y - pane.get_combined_minimum_size().y) < 0.5, "the window is as tall as tab %s %s" % [category, language])
		await _wheel(MOUSE_BUTTON_WHEEL_DOWN)
	check(hud.build_tab == hud.build_tabs.keys().back(), "the wheel stops at the last tab " + language)
	for kind: String in hud.build_rows:
		check(shown.has(kind) or kind == "settlement_center", "%s can be found %s" % [kind, language])

func _check_rebuilding(language: String) -> void:
	frame.center_rebuild_required = true
	frame.center_rebuild_placed = false
	await _refresh()
	check(hud.build_rows.settlement_center.is_visible_in_tree(), "a lost center brings its tab forward " + language)
	frame = {"players": frame.players, "bag": [], "inventory": {}}

func _click(tab: Button) -> void:
	await _press(tab.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)

func _wheel(button: MouseButton) -> void:
	await _press(hud.build_tabs.farming.get_global_rect().get_center(), button)

func _press(place: Vector2, button: MouseButton) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = place
		event.global_position = place
		event.button_index = button
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await process_frame
