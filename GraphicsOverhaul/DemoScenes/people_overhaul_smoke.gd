extends SceneTree
## Residents must differ, follow a change of trade and get the look of the game back.
## godot --path . -s GraphicsOverhaul/DemoScenes/people_overhaul_smoke.gd   (needs a window and Forward+)

const Sim = preload("res://scripts/simulation.gd")
const Village = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const PeopleOverhaul = preload("res://GraphicsOverhaul/People/people_overhaul.gd")
const TOKEN := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

var _view: Node3D
var _frame: Dictionary
var _problems := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check(PeopleOverhaul.is_woman("Лада") and not PeopleOverhaul.is_woman("Савва") and not PeopleOverhaul.is_woman("Тихон"), "names are misread")
	var sim := Sim.new()
	DirAccess.make_dir_recursive_absolute("user://graphics_overhaul")
	sim.open(Worlds.SEED, "user://graphics_overhaul/smoke_village.json")
	var hero: String = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	sim.refresh_spatial()
	_frame = sim.snapshot(hero)
	_view = load("res://World3D.tscn").instantiate()
	root.add_child(_view)
	_view.setup(sim.world)
	_view.set_display_preferences("high", false, "E")
	await _show()
	var own := _look()
	_check(own.size() >= 6, "the test sees too few residents")
	var people := PeopleOverhaul.attach(_view)
	if people == null:
		printerr("PEOPLE_OVERHAUL_FAILED needs Forward+")
		quit(1)
		return
	await _show()
	var new := _look()
	var kinds := {}
	for id: String in new:
		_check(new[id] != own[id], "a resident keeps the look of the game")
		_check(new[id].idle > own[id].idle, "a resident stands as before")
		kinds[hash(new[id])] = true
	_check(kinds.size() == new.size(), "two residents look the same")
	# A new trade brings its clothes, a guard keeps the look of the game.
	var id: String = own.keys()[1]
	var role: String = _frame.npcs[id].role
	for trade: String in ["guard", "farmer", role]:
		_frame.npcs[id].role = trade
		await _show()
		_check(_view._entities["npcs:" + id].spec == _view._models.resident_model(trade), "the trade does not change")
	_check(_look()[id] == new[id], "back in the old trade, the resident looks different")
	people.enabled = false
	await _show()
	_check(_look() == own, "switched off, the look of the game does not come back")
	people.enabled = true
	await _show()
	_check(_look() == new, "switched on again, the new look differs")
	people.queue_free()
	await _show()
	_check(_look() == own, "removed, the look of the game does not come back")
	_view.queue_free()
	await process_frame
	for problem in _problems:
		printerr("PEOPLE_OVERHAUL_FAILED ", problem)
	if _problems.is_empty():
		print("PEOPLE_OVERHAUL_OK %d residents: dressed, changed trades, switched off, on, removed" % own.size())
	quit(0 if _problems.is_empty() else 1)

func _show() -> void:
	await create_timer(0.4).timeout
	_view.set_snapshot(_frame.duplicate(true), "")
	await create_timer(0.4).timeout

func _look() -> Dictionary:
	var looks := {}
	for entity: Dictionary in _view._entities.values():
		if entity.group != "npcs":
			continue
		var worn := []
		for part: MeshInstance3D in entity.visual.find_children("AvatarPart_*", "MeshInstance3D", true, false):
			if part.is_queued_for_deletion():
				continue
			worn.append(part.mesh)
			for surface in part.get_surface_override_material_count():
				var material := part.get_surface_override_material(surface) as BaseMaterial3D
				worn.append(material.albedo_color if material != null else null)
		looks[entity.id] = {"worn": worn, "scale": entity.visual.scale, "idle": entity.animation.get_animation(&"Idle").length}
	return looks

func _check(passed: bool, problem: String) -> void:
	if not passed:
		_problems.append(problem)
