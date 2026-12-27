extends SceneTree
## Buildings must wear the scanned materials and keep them after fading in front of the hero.
## godot --path . -s GraphicsOverhaul/DemoScenes/material_overhaul_smoke.gd   (needs a window and Forward+)

const Sim = preload("res://scripts/simulation.gd")
const Village = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const MaterialOverhaul = preload("res://GraphicsOverhaul/Materials/material_overhaul.gd")

var _view: Node3D
var _problems := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var sim := Sim.new()
	DirAccess.make_dir_recursive_absolute("user://graphics_overhaul")
	sim.open(Worlds.SEED, "user://graphics_overhaul/smoke_village.json")
	var hero: String = sim.login(1, "dddddddddddddddddddddddddddddddddddddddddddddddd", "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	sim.refresh_spatial()
	_view = load("res://World3D.tscn").instantiate()
	root.add_child(_view)
	_view.setup(sim.world)
	_view.set_display_preferences("low", true, "E")
	_view.snap_focus(Sim.position(sim.data.players[hero]))
	_view.set_snapshot(sim.snapshot(hero), "")
	await _wait()
	var before := _surfaces()
	var materials := MaterialOverhaul.attach(_view)
	if materials == null:
		printerr("MATERIAL_OVERHAUL_FAILED needs Forward+")
		quit(1)
		return
	await _wait()
	var changed := 0
	var now := _surfaces()
	for key: String in before:
		changed += int(now[key] != before[key])
	_check(changed > 30, "only %d surfaces changed" % changed)
	# The hero stands behind a house, which turns transparent and solid again.
	var fade: Object
	for entity: Dictionary in _view._entities.values():
		if entity.group == "buildings" and entity.get("fade") != null:
			fade = entity.fade
			break
	_check(fade != null, "no building can fade")
	if fade != null:
		fade._install_fade_materials()
		await _wait()
		for entry: Dictionary in fade._materials:
			fade._set_material(entry.mesh, entry.surface, entry.original)
		_check(_surfaces() == now, "a faded house loses the material")
	_view.queue_free()
	await process_frame
	for problem in _problems:
		printerr("MATERIAL_OVERHAUL_FAILED ", problem)
	if _problems.is_empty():
		print("MATERIAL_OVERHAUL_OK %d surfaces, kept behind a faded house" % changed)
	quit(0 if _problems.is_empty() else 1)

func _wait() -> void:
	for _index in 4:
		await process_frame

func _check(passed: bool, problem: String) -> void:
	if not passed:
		_problems.append(problem)

func _surfaces() -> Dictionary:
	var result := {}
	for id: String in _view._entities:
		var entity: Dictionary = _view._entities[id]
		if entity.group == "buildings":
			for part in MaterialOverhaul._parts(entity.visual):
				for surface in part.mesh.get_surface_count():
					result["%s/%s/%d" % [id, part.name, surface]] = part.get_surface_override_material(surface)
	return result
