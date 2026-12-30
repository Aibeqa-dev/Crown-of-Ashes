extends SceneTree
## Shows the traps in a ready village: set, sprung, lit by an arrow and burning. Checks what the view makes of them.
## godot --path . --fixed-fps 30 -s tests/trap_view_smoke.gd -- [--out=/folder] [--quality=high] [--only=ready,caught]   (needs a window)

const Sim = preload("res://scripts/simulation.gd")
const Traps = preload("res://scripts/trap_system.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Village = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const TOKEN := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
const STATES := ["ready", "caught", "arrow", "fire"]
const STEP := 1.0 / 30.0

var sim: Sim
var view: Node3D
var hero: String
var ground: Vector2
var options := {}
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	sim = Sim.new()
	sim.open(Worlds.SEED, "user://trap-view-%d.json" % Time.get_ticks_usec())
	hero = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(options.get("quality", "high"), false, "E")
	Overhaul.apply(view)
	_calendar(2 * Calendar.DAY_SECONDS + 12.0)
	ground = _open_ground()
	sim.data.bandits.clear()
	for state: String in options.get("only", ",".join(PackedStringArray(STATES))).split(","):
		print("%.0f s, %s" % [Time.get_ticks_msec() * 0.001, state])
		for id: String in sim.data.buildings.keys():
			if sim.data.buildings[id].type in Traps.Placement.TRAP_KINDS:
				sim._destroy_building(id, sim.data.buildings[id])
		sim.data.bandits.clear()
		_put(sim.data.players[hero], ground + Vector2(0.0, 2.0))
		await call("_show_" + state)
	print("TRAP_VIEW_OK" if _passed else "TRAP_VIEW_FAILED")
	quit(0 if _passed else 1)

func _show_ready() -> void:
	_build(Traps.PIT, Vector2(-2, 0))
	_build(Traps.JAWS, Vector2(0, 0))
	_build(Traps.TAR, Vector2(2, 0))
	await _frames(12, 5.0, ground)
	_check(_spec(Vector2(-2, 0)) == "spike_pit" and _spec(Vector2(0, 0)) == "jaw_trap" and _spec(Vector2(2, 0)) == "tar_patch", "Every trap has its own model")
	await _shoot("ready")

func _show_caught() -> void:
	_build(Traps.PIT, Vector2(-1, 0))
	_build(Traps.JAWS, Vector2(1, 0))
	var first := _foe(Vector2(-1.0, -1.5))
	var second := _foe(Vector2(1.0, -1.5))
	await _frames(3, 4.2, ground, false)
	for _step in 26:
		for foe: String in [first, second]:
			if not sim.data.bandits[foe].has("held_by"):
				sim.data.bandits[foe].y += 0.06
		await _frames(1, 4.2, ground, false)
	await _frames(14, 4.2, ground)
	_check(_spec(Vector2(-1, 0)) == "spike_pit_open" and _spec(Vector2(1, 0)) == "jaw_trap_shut", "Sprung traps look different")
	var pit_height: float = view._entities["bandits:" + first].node.position.y
	var bare_surface: float = view._surface(ground + Vector2(-1, 0)).y
	_check(pit_height < bare_surface - 0.4, "The enemy stands in the pit, %.2f below the ground" % (bare_surface - pit_height))
	_check(absf(view._entities["bandits:" + second].node.position.y - view._ground(ground + Vector2(1, 0)).y) < 0.02, "The jaws hold the other one on the ground")
	await _shoot("caught")
	sim.data.bandits.clear()
	await _frames(6, 2.6, ground + Vector2(-1, 0))
	await _shoot("open_pit")
	var pit: Dictionary = _trap(Vector2(-1, 0))
	pit.hp = float(Economy.BUILDINGS[Traps.PIT].hit_points)
	await _frames(6, 4.2, ground, false)
	var cell := ground + Vector2(-1, 0)
	_check(_spec(Vector2(-1, 0)) == "spike_pit" and is_equal_approx(view._ground(cell).y, view._surface(cell).y),
		"A covered pit rests at the current terrain surface")

func _show_arrow() -> void:
	_calendar(2 * Calendar.DAY_SECONDS + 225.0)
	for x in range(-1, 3):
		_build(Traps.TAR, Vector2(x, -2))
	var player: Dictionary = sim.data.players[hero]
	_put(player, ground + Vector2(-1.0, 2.6))
	Pack.add(player.bag, "bow", 1)
	Pack.add(player.bag, "arrow", 10)
	for index in player.bag.size():
		if player.bag[index].get("item") == "bow":
			player.equipped = index
	for x in 3:
		_foe(Vector2(x * 1.1 - 0.9, -2.0 - 0.3 * (x % 2)))
	await _frames(9, 7.0, ground, false)
	var tar: String = sim.footprint[Vector2i(ground + Vector2(-1, -2))]
	var way := Vector2(0.0, -1.0)
	sim.intents[hero].merge({"aim": way, "facing": way}, true)
	_check(sim.attack(hero, player, way, tar) == "tar_lit", "The hero shoots at the tar")
	await _frames(4, 7.0, ground)
	var arrows := view.find_children("Arrow*", "Node3D", true, false)
	_check(arrows.any(func(arrow: Node) -> bool: return arrow.get("_lamp") != null), "A burning arrow flies")
	await _shoot("arrow")
	await _frames(12, 7.0, ground, false)
	_check(view._trap_fires.count() >= 1, "The tar burns: %d" % view._trap_fires.count())

func _show_fire() -> void:
	_calendar(2 * Calendar.DAY_SECONDS + 225.0)
	for x in range(-1, 3):
		_build(Traps.TAR, Vector2(x, -1))
	for x in 3:
		_foe(Vector2(x * 1.1 - 0.9, -1.0 - 0.3 * (x % 2)), 1000.0)
	var runner := _foe(Vector2(0.4, -1.0), 1000.0)
	sim.traps.ignite(sim.footprint[Vector2i(ground + Vector2(-1, -1))])
	await _frames(55, 6.0, ground, false)
	for _step in 20:
		sim.data.bandits[runner].y += 0.08
		await _frames(1, 6.0, ground, false)
	await _frames(4, 6.0, ground)
	_check(view._trap_fires.count() == 8, "Four patches and four enemies burn: %d" % view._trap_fires.count())
	await _shoot("fire")
	sim.data.bandits.clear()
	await _frames(roundi(Traps.TAR_SECONDS / STEP), 6.0, ground, false)
	_check(view._trap_fires.count() == 0 and _spec(Vector2(-1, -1)).is_empty(), "The fire dies and the tar is gone")

func _build(kind: String, at: Vector2) -> void:
	var name: String = sim.place_building(sim.settlement_owner(hero), kind, Vector2i(ground + at), {})
	sim.data.buildings[name].progress = 100.0
	sim.data.buildings[name].hp = float(Economy.BUILDINGS[kind].hit_points)

func _trap(at: Vector2) -> Dictionary:
	return sim.data.buildings.get(sim.footprint.get(Vector2i(ground + at), ""), {})

func _spec(at: Vector2) -> String:
	return view._entities.get("buildings:" + str(sim.footprint.get(Vector2i(ground + at), "")), {}).get("spec", "")

func _foe(at: Vector2, health := 300.0) -> String:
	var name := "view-foe-%d" % sim.data.bandits.size()
	var place := ground + at
	sim.data.bandits[name] = {"raid_id": "", "camp_id": sim.data.rescue_camps.keys()[0], "variant": "", "x": place.x, "y": place.y,
		"health": health, "max_health": health, "state": "advance", "swing_until": 0.0, "attack_at": 1.0e9, "facing_x": 0.0, "facing_y": 1.0}
	return name

func _put(actor: Dictionary, at: Vector2) -> void:
	actor.x = at.x
	actor.y = at.y

func _frames(count: int, size: float, focus: Vector2, drawn := true) -> void:
	for index in count:
		sim.clock += STEP
		sim.traps.advance(STEP)
		if index % 3 == 0 or count < 3:
			sim.refresh_spatial()
			view.set_snapshot(sim.snapshot(hero).duplicate(true), "")
		view._zoom = size
		view.camera.size = size
		view.snap_focus(focus)
		# Only the last frames are drawn, the rest just let time pass.
		RenderingServer.render_loop_enabled = drawn and index >= count - 3
		await process_frame

func _shoot(id: String) -> void:
	if not options.has("out"):
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(options.out)
	root.get_texture().get_image().save_png(str(options.out).path_join(id + ".png"))

func _calendar(second: float) -> void:
	sim.calendar_offset = second - sim.clock

func _open_ground() -> Vector2:
	var middle := Vector2i(sim.position(sim.data.settlements.values()[0]).round())
	for ring in range(4, 20):
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				var free := true
				for down in range(-3, 4):
					for right in range(-3, 4):
						var cell := middle + Vector2i(x + right, y + down)
						free = free and sim.can_move(Vector2(cell)) and sim._obstacle_radius(cell) <= 0.0 and not sim.footprint.has(cell)
				if free:
					return Vector2(middle + Vector2i(x, y))
	return Vector2(middle)

func _check(condition: bool, message: String) -> void:
	print("  ", "ok   " if condition else "FAIL ", message)
	_passed = _passed and condition
