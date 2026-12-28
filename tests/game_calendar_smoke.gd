extends SceneTree

const Calendar = preload("res://scripts/game_calendar.gd")
const Simulation = preload("res://scripts/simulation.gd")
const Saves = preload("res://scripts/save_system.gd")
const Hud = preload("res://scripts/game_ui.gd")
const PROFILE := "calendar-smoke-resident"
const SEED := 1848

var save_path := "user://calendar-smoke-%d.json" % Time.get_ticks_usec()
var cold_save_path := "user://cold-smoke-%d.json" % Time.get_ticks_usec()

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
	if not _check_temperature_schedule():
		return
	var sim := Simulation.new()
	if not _check(sim.open(SEED, save_path).is_empty(), "open a fresh world"):
		return
	var owner := sim.login(1, PROFILE, "Алёна")
	var hud: Control = Hud.new()
	root.add_child(hud)
	hud.setup("ru")
	var initial := sim.snapshot(owner)
	hud.refresh(initial, owner)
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
	hud.refresh(frame, owner)
	if not _check(migrated.clock == 360.0 and migrated.calendar_time() == 720.0 and frame.game_time == 360.0 and frame.calendar_time == 720.0,
			"the simulation clock is untouched and the displayed calendar keeps the old phase"):
		return
	if not _check(hud.world_time.text.contains("День 2") and hud.world_time.text.contains("20:29"), "the migrated world's HUD still shows day two at 20:29"):
		return
	if not _check(hud.weather_value.text.contains("+17 °C"), "the HUD shows outdoor temperature using the migrated calendar"):
		return
	hud.refresh({"calendar_time": _elapsed_at(6)}, owner)
	if not _check(hud.weather_value.text.contains("-8 °C"), "the HUD shows negative temperatures at dawn"):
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
	if not _check_cold_exposure():
		return
	for path in [save_path, cold_save_path]:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("GAME_CALENDAR_OK eight-minute days, HUD, cold nights, fire warmth, dawn recovery and stable reload")
	quit(0)

func _elapsed_at(hour: int, minute := 0) -> float:
	var shifted_minutes := posmod(hour * 60 + minute - Calendar.START_MINUTE, Calendar.MINUTES_PER_DAY)
	return shifted_minutes * Calendar.DAY_SECONDS / Calendar.MINUTES_PER_DAY

func _check_temperature_schedule() -> bool:
	var sunset := _elapsed_at(20)
	var midnight := _elapsed_at(0)
	var dawn := _elapsed_at(6)
	if not _check(not Calendar.is_night(_elapsed_at(19, 59)) and Calendar.is_night(sunset)
			and Calendar.is_night(midnight) and Calendar.is_night(_elapsed_at(5, 59))
			and not Calendar.is_night(dawn), "night runs from 20:00 through 05:59"):
		return false
	var evening_temperature := Calendar.air_temperature(sunset)
	var midnight_temperature := Calendar.air_temperature(midnight)
	var dawn_temperature := Calendar.air_temperature(dawn)
	if not _check(is_equal_approx(evening_temperature, 18.0) and is_equal_approx(dawn_temperature, -8.0)
			and evening_temperature > midnight_temperature and midnight_temperature > dawn_temperature,
			"outdoor temperature falls from 20:00 to 06:00 across midnight"):
		return false
	return _check(Calendar.air_temperature(_elapsed_at(7)) > dawn_temperature
		and is_equal_approx(Calendar.air_temperature(sunset + Calendar.DAY_SECONDS), evening_temperature),
		"outdoor temperature rises after dawn and repeats every game day")

func _check_cold_exposure() -> bool:
	var sim := Simulation.new()
	if not _check(sim.open(SEED, cold_save_path).is_empty(), "open a fresh world for cold exposure"):
		return false
	var owner := sim.login(1, PROFILE, "Алёна")
	if not _check(not owner.is_empty(), "join the world for cold exposure"):
		return false
	var player: Dictionary = sim.data.players[owner]
	var origin := Vector2i(Simulation.position(player).round())
	var fire: String = sim.place_building("other-owner", "campfire", origin + Vector2i.RIGHT, {})
	var distant_fire: String = sim.place_building(sim.settlement_owner(owner), "campfire", origin + Vector2i(-4, 0), {})
	sim.data.buildings[distant_fire].progress = 100.0
	var before_health := float(player.health)
	sim.calendar_offset = _elapsed_at(20) - float(sim.clock)
	player.warmth = 50.0
	sim.advance(1.0)
	if not _check(float(player.warmth) < 50.0 and is_equal_approx(float(player.health), before_health),
			"night cools a warm player without immediately damaging health"):
		return false

	player.warmth = 20.0
	sim.advance(1.0)
	if not _check(is_equal_approx(float(player.health), before_health - 1.0),
			"cold drains health when the nearby fire is unfinished and the completed fire is out of range"):
		return false

	player.hygiene = 0.0
	player.satiety = 0.0
	sim.advance(1.0)
	if not _check(is_equal_approx(float(player.health), before_health - 4.0),
			"damage from cold, hunger, and zero hygiene adds together"):
		return false

	player.hygiene = 90.0
	player.satiety = 100.0
	player.warmth = 5.0
	sim.data.buildings[fire].progress = 100.0
	sim.advance(1.0)
	if not _check(is_equal_approx(float(player.warmth), 9.0) and is_equal_approx(float(player.health), before_health - 4.0),
			"a completed fire from another owner warms the player and immediately stops cold damage"):
		return false

	sim.data.buildings[fire].progress = 0.0
	sim.calendar_offset = _elapsed_at(6) - float(sim.clock)
	sim.advance(1.0)
	if not _check(float(player.warmth) > 9.0 and is_equal_approx(float(player.health), before_health - 4.0),
			"dawn stops cold damage and restores body warmth away from a fire"):
		return false

	sim.calendar_offset = _elapsed_at(21) - float(sim.clock)
	var respawns := int(player.respawns)
	player.health = 0.5
	player.warmth = 1.0
	sim.advance(1.0)
	if not _check(int(player.respawns) == respawns + 1 and is_equal_approx(float(player.health), 100.0)
			and is_equal_approx(float(player.warmth), 70.0), "lethal cold triggers normal respawn with restored body warmth"):
		return false
	sim.advance(1.0)
	return _check(is_equal_approx(float(player.health), 100.0), "restored warmth prevents immediate cold damage after respawn")

func _write_version_six(sim: RefCounted, owner: String) -> bool:
	var origin := Vector2i(Simulation.position(sim.data.players[owner]))
	var garden: String = sim.place_building(sim.settlement_owner(owner), "garden", origin + Vector2i(4, 0), {})
	var pen: String = sim.place_building(sim.settlement_owner(owner), "pen", origin + Vector2i(8, 0), {})
	var tower: String = sim.place_building(sim.settlement_owner(owner), "watchtower", origin + Vector2i(12, 0), {})
	var fire: String = sim.place_building(sim.settlement_owner(owner), "campfire", origin + Vector2i(16, 0), {})
	var church: String = sim.place_building(sim.settlement_owner(owner), "church", origin + Vector2i(20, 0), {})
	var buildings: Dictionary = sim.data.buildings
	buildings[garden].crop = {"item": "herbs", "ready_at": 540.0}
	buildings[pen].fed_until = 480.0
	buildings[tower].guard_until = 372.0
	buildings[fire].service_ready_at = 373.0
	buildings[church].service_ready_at = 400.0
	var wild := {"species": "pig", "x": origin.x, "y": origin.y, "home_x": origin.x, "home_y": origin.y,
		"hp": 0.0, "state": "dead", "respawn_at": 510.0, "decision_at": 371.0, "flee_until": 370.0}
	var resident := {"owner": sim.settlement_owner(owner), "name": "Надежда", "x": origin.x, "y": origin.y, "delivered": 0, "carried": 0,
		"production": {"item": "rope", "station": "", "started_at": 355.0, "ready_at": 367.0}}
	var players: Dictionary = sim.data.players.duplicate(true)
	for player: Dictionary in players.values():
		player.bag = player.bag.slice(0, Simulation.Pack.LEGACY_SLOT_COUNT)
	var legacy := {
		"version": 6, "layout": sim.data.layout, "seed": SEED, "next_id": sim.data.next_id,
		"world_id": sim.data.world_id, "clock": 360.0, "players": players,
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
		if not building.owner.is_empty():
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
