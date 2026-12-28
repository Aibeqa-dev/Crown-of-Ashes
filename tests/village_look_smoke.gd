extends SceneTree
## The trodden ground, the smoke, the windows and the flames of a village.

const Sim = preload("res://scripts/simulation.gd")
const Placement = preload("res://scripts/building_placement.gd")
const Ground = preload("res://scripts/village_ground.gd")
const Hearths = preload("res://scripts/hearths_3d.gd")
const Winter = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const NIGHT := Calendar.DAY_SECONDS * 2.0 + 290.0
const NOON := Calendar.DAY_SECONDS * 2.0 + 40.0
const DRAW_LIMIT_MSEC := 250.0

var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var sim := Sim.new()
	sim.open(Worlds.SEED, "user://village_look_smoke.json")
	var hero: String = sim.login(1, "cccccccccccccccccccccccccccccccccccccccccccccccc", "Мирон")
	Winter.settle(sim, hero, 0.0, {"log": 6})
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(hero)
	_check_ground(sim, frame.buildings)
	_check_view(sim, frame)
	if _passed:
		print("VILLAGE_LOOK_OK yards, footpaths, gates, same paths for everyone, smoke, windows, flames of old and new fires, low quality, reduced motion")
	quit(0 if _passed else 1)

func _check_ground(sim: RefCounted, buildings: Dictionary) -> void:
	var ground := Ground.new()
	var began := Time.get_ticks_usec()
	_check(ground.survey(sim.world, buildings), "A new village is surveyed")
	var center := Vector2.ZERO
	for building: Dictionary in buildings.values():
		if building.type == "settlement_center":
			center = Placement.point(building)
	_check(ground.follow(center), "The mask is drawn around the camera")
	var spent := (Time.get_ticks_usec() - began) / 1000.0
	print("village ground: %.1f ms, %d paths" % [spent, ground.paths.size()])
	_check(spent < DRAW_LIMIT_MSEC, "Drawing the ground takes %.0f ms" % spent)
	_check(not ground.survey(sim.world, buildings) and not ground.follow(center + Vector2.ONE * 0.1), "Nothing is drawn twice")
	var occupied := {}
	for building: Dictionary in buildings.values():
		for cell in Placement.building_cells(building):
			occupied[cell] = true
	for building: Dictionary in buildings.values():
		if building.type not in Ground.GREEN:
			_check(ground.wear_at(Vector2(Placement.entrance_of(building))) > 0.9, "The door of %s is trodden" % building.type)
	_check(ground.paths.size() >= buildings.size() - 3, "The paths join the doors: %d" % ground.paths.size())
	for path in ground.paths:
		for point in path:
			var cell := Vector2i(point.round())
			_check(not occupied.has(cell) and sim.world.is_walkable(cell), "A path goes around houses and water: %s" % cell)
	_check(ground.wear_at(center + Vector2(26, 26)) == 0.0 and ground.wear_at(Vector2(9000, 0)) == 0.0, "The meadow stays green")

	var gated: Dictionary = buildings.duplicate(true)
	var spot := Vector2i(center) + Vector2i(0, 8)
	while occupied.has(spot) or not sim.world.is_walkable(spot):
		spot.y += 1
	gated.gate = {"type": "wood_fence", "x": spot.x, "y": spot.y, "progress": 100.0, "gate_axis": "x"}
	var fenced := Ground.new()
	fenced.survey(sim.world, gated)
	fenced.follow(center)
	_check(Placement.is_gate(gated.gate) and fenced.paths.size() == ground.paths.size() + 1
		and fenced.wear_at(Vector2(spot)) > 0.9, "A path leads to the gate")

	var reversed := {}
	var ids := buildings.keys()
	ids.reverse()
	for id in ids:
		reversed[id] = buildings[id]
	var twin := Ground.new()
	twin.survey(sim.world, reversed)
	_check(twin.paths == ground.paths, "Every player sees the same paths")

	var site: Dictionary = buildings.duplicate(true)
	for id: String in site:
		site[id].progress = 40.0
	var bare := Ground.new()
	bare.survey(sim.world, site)
	_check(not bare.follow(center) and bare.wear_at(center) == 0.0, "A building site has no yard yet")
	_check(ground.survey(sim.world, {}) and ground.follow(center) and ground.wear_at(center) == 0.0, "The grass returns after the village")

func _check_view(sim: RefCounted, frame: Dictionary) -> void:
	var view: Node3D = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_process(false)
	view.set_display_preferences("high", false, "E")
	var focus := Vector2.ZERO
	for building: Dictionary in frame.buildings.values():
		if building.type == "house":
			focus = Placement.point(building)
	view.snap_focus(focus)
	_show(view, frame, NOON)
	_check(view._terrain._ground_material.get_shader_parameter("trodden_size") == Ground.WINDOW
		and view._terrain._grass_material.get_shader_parameter("trodden_mask") == view._village.texture, "The ground and the grass share the mask")
	var house := {}
	var fire := {}
	for entity: Dictionary in view._entities.values():
		if entity.group != "buildings":
			continue
		if entity.spec == "house":
			house = entity
		elif entity.spec == "campfire":
			fire = entity
		for mouth: Vector3 in Hearths.CHIMNEYS.get(entity.spec, []):
			var top := 0.0
			for visual: MeshInstance3D in view._meshes(entity.visual):
				top = maxf(top, visual.get_aabb().end.y)
			_check(mouth.y <= top and mouth.y > top * 0.8, "Smoke of %s leaves the chimney" % entity.spec)
	_check(house.has("smoke") and house.smoke[0].visible, "A house smokes")
	_check(fire.has("flame") and fire.smoke.size() == 1, "A campfire has a flame and smoke")
	_check_new_fires(view, frame, fire)
	var window: BaseMaterial3D = view._hearths._windows.keys()[0]
	var by_day := window.emission_energy_multiplier
	_show(view, frame, NIGHT)
	_check(window.emission_energy_multiplier > by_day * 10.0, "Windows light up at night")
	view.set_display_preferences("low", false, "E")
	_check(not house.smoke[0].visible, "No smoke on low quality")
	view.set_display_preferences("high", true, "E")
	_check(not house.smoke[0].visible and view._hearths._flame.get_shader_parameter("pace") == 0.0, "Reduced motion stops smoke and flames")
	view.queue_free()

## A fire built before the player's eyes burns where the same fire burns after coming back.
func _check_new_fires(view: Node3D, frame: Dictionary, old: Dictionary) -> void:
	var pattern: Dictionary = frame.buildings[old.id]
	for kind: String in ["campfire", "bonfire", "floor_torch"]:
		var heights := []
		for steps: Array in [[100.0], [40.0, 100.0]]:
			var id := "%s%d" % [kind, steps.size()]
			var fires := frame.duplicate(true)
			var record := pattern.duplicate(true)
			record.type = kind
			for progress: float in steps:
				record.progress = progress
				fires.buildings[id] = record
				_show(view, fires, NOON)
			var entity: Dictionary = view._entities["buildings:" + id]
			heights.append(entity.flame.position.y)
			if entity.spec == "torch":
				_check(entity.flame.position.y > 0.8, "The flame of a torch is in its basket")
		_check(is_equal_approx(heights[0], heights[1]), "The flame of a new %s is at %.2f and not at %.2f" % [kind, heights[1], heights[0]])

func _show(view: Node3D, frame: Dictionary, moment: float) -> void:
	frame.calendar_time = moment
	view.set_snapshot(frame.duplicate(true), "")
	view._process(0.02)

func _check(condition: bool, message: String) -> void:
	if not condition and _passed:
		_passed = false
		printerr("VILLAGE_LOOK_FAILED ", message)
