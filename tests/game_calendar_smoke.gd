extends SceneTree

const Calendar = preload("res://scripts/game_calendar.gd")
const Simulation = preload("res://scripts/simulation.gd")
const Saves = preload("res://scripts/save_system.gd")
const Hud = preload("res://scripts/game_ui.gd")
const PROFILE := "calendar-smoke-resident"
const SEED := 1848

var save_path := "user://calendar-smoke-%d.json" % Time.get_ticks_usec()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not _check(Calendar.DAY_SECONDS == 480 and Calendar.minutes(0.0) == 509, "a fresh day starts at 08:29 and lasts eight real minutes"):
		return
	if not _check(Calendar.minutes(60.0) == 689 and Calendar.minutes(480.0) == 1949, "elapsed time advances three game minutes per second and adds one day after 480 seconds"):
		return
	var noon := (720.0 - 509.0) / 3.0
	var midnight := (1440.0 - 509.0) / 3.0
	if not _check(Calendar.daylight(noon) > Calendar.daylight(midnight) and is_equal_approx(Calendar.daylight(noon), Calendar.daylight(noon + 480.0)), "daylight is brighter at noon and repeats with the same daily period"):
		return
	var sim := Simulation.new()
	if not _check(sim.open(SEED, save_path).is_empty(), "open a fresh world"):
		return
	var owner := sim.login(1, PROFILE, "Алёна")
	var hud: Control = Hud.new()
	root.add_child(hud)
	hud.setup("ru")
	var initial := sim.snapshot(owner)
	hud.refresh(initial, owner, false)
	if not _check(initial.game_time == 0.0 and initial.calendar_time == 0.0 and hud.world_time.text.contains("08:29"), "publish both clocks and show the morning start in the HUD"):
		return
	if not _write_version_six(sim, owner):
		return
	var migrated := Simulation.new()
	if not _check(migrated.open(SEED, save_path).is_empty(), "load a version-six world"):
		return
	if not _check(migrated.login(1, PROFILE, "Алёна") == owner, "keep the existing player when migrating the save"):
		return
	var frame := migrated.snapshot(owner)
	hud.refresh(frame, owner, false)
	if not _check(migrated.clock == 360.0 and migrated.calendar_time() == 720.0 and frame.game_time == 360.0 and frame.calendar_time == 720.0,
			"the simulation clock is untouched and the displayed calendar keeps the old phase"):
		return
	if not _check(hud.world_time.text.contains("День 2") and hud.world_time.text.contains("20:29"), "the migrated world's HUD still shows day two at 20:29"):
		return
	if not _check_deadlines(migrated):
		return
	if not _check(migrated.save() == OK, "persist the migrated world"):
		return
	var stored: Dictionary = Saves.load_world(save_path).get("data", {})
	if not _check(int(stored.get("version", 0)) == Saves.VERSION, "write the updated save version"):
		return
	var reloaded := Simulation.new()
	if not _check(reloaded.open(SEED, save_path).is_empty() and reloaded.clock == 360.0 and reloaded.calendar_time() == 720.0,
			"reload with the same simulation time and calendar phase"):
		return
	if not _check_deadlines(reloaded):
		return
	reloaded.advance(1.0)
	if not _check(reloaded.clock == 361.0 and reloaded.calendar_time() == 721.0, "both clocks advance normally without reapplying migration"):
		return
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
	print("GAME_CALENDAR_OK eight-minute days, HUD, continued day phase, selected deadline conversion, and stable reload")
	quit(0)

func _write_version_six(sim: RefCounted, owner: String) -> bool:
	var origin := Vector2i(Simulation.position(sim.data.players[owner]))
	var garden: String = sim.place_building(owner, "garden", origin + Vector2i(4, 0), {})
	var pen: String = sim.place_building(owner, "pen", origin + Vector2i(8, 0), {})
	var tower: String = sim.place_building(owner, "watchtower", origin + Vector2i(12, 0), {})
	var fire: String = sim.place_building(owner, "campfire", origin + Vector2i(16, 0), {})
	var church: String = sim.place_building(owner, "church", origin + Vector2i(20, 0), {})
	var buildings: Dictionary = sim.data.buildings
	buildings[garden].crop = {"item": "herbs", "ready_at": 540.0}
	buildings[pen].fed_until = 480.0
	buildings[tower].guard_until = 372.0
	buildings[fire].service_ready_at = 373.0
	buildings[church].service_ready_at = 400.0
	var wild := {"species": "pig", "x": origin.x, "y": origin.y, "home_x": origin.x, "home_y": origin.y,
		"hp": 0.0, "state": "dead", "respawn_at": 510.0, "decision_at": 371.0, "flee_until": 370.0}
	var resident := {"owner": owner, "name": "Надежда", "x": origin.x, "y": origin.y, "delivered": 0, "carried": 0,
		"production": {"item": "rope", "station": "", "started_at": 355.0, "ready_at": 367.0}}
	var legacy := {
		"version": 6, "layout": sim.data.layout, "seed": SEED, "next_id": sim.data.next_id,
		"world_id": sim.data.world_id, "clock": 360.0, "players": sim.data.players,
		"settlements": {}, "buildings": buildings, "npcs": {"craftsperson": resident},
		"deposits": {
			"20,20": {"x": 20, "y": 20, "kind": "reed", "left": 0, "regrow_at": 420.0},
			"21,20": {"x": 21, "y": 20, "kind": "fiber", "left": 0, "regrow_at": 300.0},
		},
		"drops": {}, "excavations": {}, "animals": {"wild-pig": wild}, "wildlife_regions": {},
	}
	return _check(Saves.write_world(save_path, legacy) == OK, "write an actual old-format save with both day-based and real-time deadlines")

func _check_deadlines(sim: RefCounted) -> bool:
	var deposits: Dictionary = sim.data.deposits
	if not _check(deposits["20,20"].regrow_at == 480.0 and deposits["21,20"].regrow_at == 300.0,
			"double the remaining regrowth delay and keep the elapsed one overdue"):
		return false
	var wild: Dictionary = sim.data.animals["wild-pig"]
	if not _check(wild.respawn_at == 660.0 and wild.decision_at == 371.0 and wild.flee_until == 370.0,
			"double remaining animal respawn delay while leaving near-term behaviour in real seconds"):
		return false
	var buildings := {}
	for building: Dictionary in sim.data.buildings.values():
		buildings[building.type] = building
	if not _check(buildings.garden.crop.ready_at == 720.0 and buildings.pen.fed_until == 600.0 and buildings.church.service_ready_at == 440.0,
			"double the remaining crop, pen, and prayer deadlines"):
		return false
	var batch: Dictionary = sim.data.npcs.craftsperson.production
	return _check(buildings.watchtower.guard_until == 372.0 and buildings.campfire.service_ready_at == 373.0
			and batch.started_at == 355.0 and batch.ready_at == 367.0,
			"guard, ordinary service, and workshop batch timers keep their real-second deadlines")

func _check(okay: bool, description: String) -> bool:
	if not okay:
		printerr("GAME_CALENDAR_FAILED ", description)
		quit(1)
	return okay
