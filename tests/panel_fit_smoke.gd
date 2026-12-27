extends SceneTree
## The frame of every free-standing window holds all of its content, also when the window is closed, changed and opened again.
## godot --headless --path . -s tests/panel_fit_smoke.gd

const Hud = preload("res://scripts/game_ui.gd")
const RECIPES := ["Открыть рецепты", "recipes"]
const LONG := "Стройка здесь невозможна: слишком близко к другой постройке. Подойдите ближе, поверните её и попробуйте поставить ещё раз."

var failed := false
var hud: Control

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage := Control.new()
	root.add_child(stage)
	stage.size = Vector2(1440, 900)
	hud = Hud.new()
	stage.add_child(hud)
	hud.setup("ru")
	await _reopen_building()
	await _change_building()
	await _change_plates()
	if not failed:
		print("PANEL_FIT_OK building window reopened and changed, placement plate, notice and hint")
	quit(1 if failed else 0)

func _settle() -> void:
	for _index in 3:
		await process_frame

func _close() -> void:
	hud.show_panel("")
	hud.close_interaction()
	await _settle()

func _reopen_building() -> void:
	for attempt in 3:
		hud.show_panel("building_use")
		hud.update_interaction("smith", "Состояние 155 / 155", [RECIPES], {"wood": 5})
		await _settle()
		_check(hud.panel_views.building_use, "building opened %d" % attempt, true)
		await _close()

func _change_building() -> void:
	for storage: Variant in [{}, null, {}]:
		for count in [1, 4, 2]:
			for detail: String in ["Уровень 1", LONG]:
				var actions := []
				actions.resize(count)
				actions.fill(RECIPES)
				hud.show_panel("building_use")
				hud.update_interaction("smith", detail, actions, storage)
				await _settle()
				_check(hud.panel_views.building_use, "building %s %d" % [storage, count], true)
				if count != 4:
					await _close()

func _change_plates() -> void:
	await _close()
	for text: String in [LONG, "Да", LONG]:
		hud.show_placement("smith", {}, text, false)
		hud.notify(text)
		hud.set_starter_hint(text)
		await _settle()
		for plate: Control in [hud.preview_info, hud.toast, hud.starter_tip]:
			_check(plate, "plate with %d letters" % text.length(), false)
		hud.show_placement("", {}, "", false)
		hud.toast.hide()
		hud.set_starter_hint("")
		await _settle()

func _check(pane: Control, moment: String, snug: bool) -> void:
	var frame := pane.get_global_rect()
	for part: Control in pane.find_children("*", "Control", true, false):
		if part.is_visible_in_tree() and part.size.y > 0.0 and not frame.grow(0.5).encloses(part.get_global_rect()):
			_fail("%s: %s hangs out of the frame" % [moment, part])
			return
	if snug and absf(pane.size.y - pane.get_combined_minimum_size().y) > 0.5:
		_fail("%s: the frame is %s high, the content needs %s" % [moment, pane.size.y, pane.get_combined_minimum_size().y])

func _fail(reason: String) -> void:
	printerr("PANEL_FIT_FAILED ", reason)
	failed = true
