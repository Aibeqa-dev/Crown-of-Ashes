extends SceneTree
## Events on the map: their order and pauses, the caravan, the trader and the wolves, saving, two heroes and the marks.
## godot --headless --path . -s tests/map_events_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Events = preload("res://scripts/map_events.gd")
const Rescues = preload("res://scripts/rescue_system.gd")
const Stream = preload("res://scripts/snapshot_stream.gd")
const Gear = preload("res://scripts/hero_gear.gd")
const KEY := "cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd"
const GUEST := "efefefefefefefefefefefefefefefefefefefefefefefef"

var failed := false
var paths: Array[String] = []
var slowest := 0.0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	check_schedule()
	check_caravan()
	check_trader()
	check_wolves()
	check_old_world()
	for path in paths:
		for suffix in ["", ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	if not failed:
		print("MAP_EVENTS_SMOKE_OK schedule, caravan, trader, wolves, saves, an older world and snapshots")
	quit(1 if failed else 0)

func start(seed_value := 1848) -> Sim:
	var path := "user://map-events-%d-%d.json" % [Time.get_ticks_usec(), paths.size()]
	paths.append(path)
	var sim := Sim.new()
	check(sim.open(seed_value, path).is_empty(), "open a world")
	sim.login(1, KEY, "Мира")
	return sim

## Lets only the clock and the events go on.
func wait(sim: Sim, seconds: float) -> void:
	sim.clock += seconds
	for _step in 400:
		var before := Time.get_ticks_usec()
		sim.map_events.advance()
		slowest = maxf(slowest, (Time.get_ticks_usec() - before) * 0.001)
		if sim.map_events._search.is_empty():
			break

func active(sim: Sim) -> Dictionary:
	return sim.data.map_events.active

func hero(sim: Sim) -> Dictionary:
	return sim.data.players[sim.sessions[1]]

func put(sim: Sim, where: Vector2) -> void:
	hero(sim).x = where.x
	hero(sim).y = where.y

func check_schedule() -> void:
	for seed_value in [1848, 7, 99, 31337]:
		var sim := start(seed_value)
		wait(sim, Events.FIRST_AT - 5.0)
		check(active(sim).is_empty(), "the first day is quiet")
		var kinds := {}
		var last := ""
		var home := Vector2(Rescues._home(sim))
		slowest = 0.0
		for turn in 6:
			for _step in 40:
				if not active(sim).is_empty():
					break
				wait(sim, 30.0)
			check(active(sim).size() == 1, "seed %d: event %d comes" % [seed_value, turn])
			if active(sim).is_empty():
				return
			var event: Dictionary = active(sim).values()[0]
			check(event.kind != last, "never the same twice in a row")
			last = event.kind
			kinds[last] = true
			var place := Rescues.point(event)
			var days := (float(event.until) - sim.clock) / Events.DAY
			check(days >= 1.0 and days <= 2.0, "it waits one or two days")
			check(place.distance_to(home) > 16.0 and not Events._seen(Events._eyes(sim), place), "it begins out of sight")
			print("  seed %d  %s  %.0f cells from home, slowest step of the search %.0f ms" % [seed_value, last, place.distance_to(home), slowest])
			slowest = 0.0
			var before_guards: int = sim.data.bandits.size()
			var had_guards: bool = event.kind == "caravan"
			wait(sim, float(event.until) - sim.clock + 1.0)
			check(event.get("result") == "lost", "nobody came, so it is over")
			check(not had_guards or (sim.data.bandits.size() < before_guards and not sim.data.rescue_camps.has(event.camp)), "the caravan takes its guards away")
			wait(sim, Events.OUTCOME_SHOWN + 1.0)
			check(active(sim).is_empty(), "nothing is left of it")
			check(not sim.data.animals.keys().any(func(id: String) -> bool: return id.begins_with("event_")), "no wolves are left")
			var pause: float = float(sim.data.map_events.next_at) - sim.clock
			check(pause > 0.4 * Events.DAY and pause <= Events.DAY, "a pause of half a day to a day")
		check(kinds.size() == 3, "all three kinds come: %s" % [kinds.keys()])

func begin(sim: Sim, kind: String) -> String:
	check(sim.map_events.begin(kind), kind + " begins")
	return active(sim).keys()[0]

func check_caravan() -> void:
	var sim := start()
	var id := begin(sim, "caravan")
	var event: Dictionary = active(sim)[id]
	var camp: Dictionary = sim.data.rescue_camps[event.camp]
	check(camp.guards.size() == 3, "three guards for one hero")
	var shown: Dictionary = sim.snapshot(sim.sessions[1]).events[id]
	check(shown.kind == "caravan" and shown.result == "", "a far hero knows of it")
	# A hero who watches keeps it from vanishing.
	put(sim, Rescues.point(event) + Vector2(12, 0))
	wait(sim, float(event.until) + 5.0)
	check(Events.is_open(event), "it does not vanish before the eyes")
	put(sim, Rescues.point(event))
	check(sim.command(1, "open_chest", [event.camp]) == "captive_guarded", "guards first")
	sim.save()
	var again := Sim.new()
	check(again.open(1848, sim.save_path).is_empty(), "reload")
	again.login(1, KEY, "Мира")
	sim = again
	event = active(sim)[id]
	camp = sim.data.rescue_camps[event.camp]
	check(camp.guards.size() == 3 and event.kind == "caravan", "the event survives a reload")
	check(sim.snapshot(sim.sessions[1]).camps[event.camp].carts.size() == 2, "two carts")
	check(sim._landmark_cells().has(Vector2i(event.x, event.y) + Vector2i(2, 0)), "a cart is in the way")
	for guard: String in camp.guards.duplicate():
		sim.rescue.hit(guard, 999.0, Rescues.point(sim.data.bandits[guard]), true)
	var xp: int = hero(sim).xp
	sim.clock += 1.0
	check(sim.command(1, "open_chest", [event.camp]) == "chest_opened", "open the chest")
	var loot := {}
	for drop: Dictionary in sim.data.drops.values():
		if drop.get("group") == "chest_" + str(event.camp):
			loot[drop.item] = drop.qty
	check(loot.size() == 8 and loot.keys().any(func(item: String) -> bool: return Gear.ITEMS.has(item)), "seven kinds of goods and armour: %s" % loot)
	wait(sim, 2.0)
	check(event.result == "won" and int(hero(sim).xp) >= xp + sim.Heroes.XP.event, "the event is won")
	wait(sim, 60.0)
	check(active(sim).is_empty() and sim.data.rescue_camps.has("camp_" + id), "the open chest stays for a while")

func check_trader() -> void:
	var sim := start()
	var id := begin(sim, "trader")
	var event: Dictionary = active(sim)[id]
	hero(sim).bag = Pack.new_bag()
	check(sim.command(1, "tend", [id]) == "too_far", "too far")
	put(sim, Rescues.point(event))
	sim.clock += 1.0
	check(sim.command(1, "tend", [id]) == "trader_needs_bandage", "a bandage is needed")
	Pack.add(hero(sim).bag, "bandage", 2)
	sim.clock += 1.0
	check(sim.command(1, "tend", [id]) == "trader_tended", "dress his wounds")
	check(int(Pack.summary(hero(sim).bag).bandage) == 1, "one bandage is spent")
	check(sim.data.drops.values().any(func(drop: Dictionary) -> bool: return drop.item in Events.TRINKETS), "he gives a trinket")
	sim.clock += 1.0
	check(sim.command(1, "tend", [id]) == "trader_gone", "only once")
	sim.clock += 1.0
	check(sim.command(1, "tend", [7]) == "denied", "bad requests")
	wait(sim, 100.0)
	check(active(sim).has(id), "he stays while the hero looks")
	put(sim, Vector2(Rescues._home(sim)))
	wait(sim, 2.0)
	check(active(sim).has(id), "he waits for an invitation")
	wait(sim, float(event.stays_until) - sim.clock + 2.0)
	check(not active(sim).has(id), "then he goes on")

func check_wolves() -> void:
	var sim := start()
	sim.login(2, GUEST, "Лада")
	var id := begin(sim, "wolves")
	var event: Dictionary = active(sim)[id]
	check(event.pack.size() == 4, "four wolves for two heroes")
	sim.save()
	var again := Sim.new()
	check(again.open(1848, sim.save_path).is_empty(), "reload")
	again.login(1, KEY, "Мира")
	sim = again
	event = active(sim)[id]
	check(event.pack.size() == 4, "the pack survives a reload")
	# The pack is alive: it notices a hero at the den and bites.
	put(sim, Rescues.point(event))
	hero(sim).health = 100.0
	for _step in 80:
		sim.advance(0.1)
		if float(hero(sim).health) < 100.0:
			break
	check(float(hero(sim).health) < 100.0, "the wolves attack")
	for wolf: String in event.pack.duplicate():
		check(sim.wildlife.hit(wolf, 999.0, Rescues.point(event)) == "animal_killed", "kill a wolf")
		check(sim.snapshot(sim.sessions[1]).events[id].left == event.pack.size(), "the number of wolves is known")
	wait(sim, 2.0)
	check(event.result == "won", "the pack is beaten")
	check(sim.data.drops.values().any(func(drop: Dictionary) -> bool: return drop.get("group") == id), "spoils in the den")
	check(not sim.data.animals.keys().any(func(wolf: String) -> bool: return wolf.begins_with("event_")), "dead wolves do not return")
	for _step in 30:
		sim.advance(0.1)
	# A guest gets the event over the wire and hears of its end.
	var sender := Stream.Sender.new()
	var receiver := Stream.Receiver.new()
	var update: Dictionary = sender.pack(sim.snapshot(sim.sessions[1]))
	check(receiver.restore(update.serial, update.bytes).events[id].result == "won", "the outcome travels")

func check_old_world() -> void:
	var sim := start()
	sim.clock = 9000.0
	sim.data.erase("map_events")
	sim.save()
	var again := Sim.new()
	check(again.open(1848, sim.save_path).is_empty(), "open an older world")
	check(is_equal_approx(float(again.data.map_events.next_at), 9060.0), "its first event comes in a minute")

func check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		printerr("MAP_EVENTS_SMOKE_FAILED ", message)
