extends "res://tests/checks.gd"
## Three heroes who do anything at any time: in a raid, in the black winter, at night, in water. Nobody has thought of these orders
## of actions, so this finds what the other checks do not ask about. Every mistake of a script also fails the check.
## godot --headless --path . -s tests/chaos_smoke.gd -- [--seed=1] [--seconds=45] [--only=raid,black]

const Sim = preload("res://scripts/simulation.gd")
const Stream = preload("res://scripts/snapshot_stream.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Heroes = preload("res://scripts/heroes.gd")
const Gear = preload("res://scripts/hero_gear.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const TICK := 0.05
const WINTER := Calendar.YEAR_SECONDS - Calendar.SEASON_SECONDS
## Name, moment of the calendar and the raid that is about to start, or none.
const SCENES := [
	["raid", Calendar.DAY_SECONDS * 2.4, 7], ["black", WINTER + Calendar.YEAR_SECONDS + 200.0, 0],
	["night", Calendar.DAY_SECONDS * 0.8, 0], ["army", WINTER + 260.0, 14],
]
const THINGS := ["bandage", "remedy", "camp_meal", "bow", "arrow", "axe", "iron_pickaxe", "iron_sword", "shovel", "hand_torch", "wood", "stone", "iron_armor", "war_axe"]
const JOBS := ["idle", "lumberjack", "guard", "builder"]
const VERBS := ["ascend_fort", "descend_fort", "install_fort_ladder", "remove_fort_ladder", "break_ladder", "fortify", "mount_ballista", "install_oil", "pour_oil", "post_wall_guard",
	"recall_wall_guard", "oil_guard", "sleep", "wash", "eat", "drink", "upgrade", "repair"]
## What no honest player sends. The host has to refuse it.
const JUNK := [null, -1, 1 << 40, INF, "", "nobody", [], {}, [null, null], {"kind": 5}, {"kind": "gather", "item": [], "amount": "x"}, Vector2(NAN, 0.0), Vector2i(1 << 30, 0), true]

var sim: Sim
var view: Node3D
var heroes: Array[String] = []
var senders := {}
var receivers := {}
var frames := {}
var random := RandomNumberGenerator.new()
var answers := {}
var ways := {}

func _run() -> void:
	var options := {"seed": "1", "seconds": "45", "only": ""}
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--") and "=" in argument:
			options[argument.get_slice("=", 0).trim_prefix("--")] = argument.get_slice("=", 1)
	random.seed = int(options.seed)
	seed(int(options.seed))
	for scene: Array in SCENES:
		if str(options.only).is_empty() or scene[0] in str(options.only).split(","):
			await _play(scene, float(options.seconds))
	print(answers.size(), " different answers: ", answers)
	_finish()

func _play(scene: Array, seconds: float) -> void:
	var path := "user://chaos-%s-%d.json" % [scene[0], Time.get_ticks_usec()]
	sim = Sim.new()
	_check(sim.open(random.randi_range(1, 100000), path).is_empty(), "open a world")
	heroes.clear()
	for index in 3:
		heroes.append(sim.login(index + 1, str(index).repeat(48), "Герой %d" % index))
	Worlds.settle(sim, heroes[0], maxi(1, int(scene[2])), "oakwood")
	for id in heroes:
		sim.data.players[id].x = sim.data.players[heroes[0]].x
		sim.data.players[id].y = sim.data.players[heroes[0]].y
		sim.data.players[id].xp = Heroes.xp_for(10)
		for thing: String in THINGS:
			Pack.add(sim.data.players[id].bag, thing, 1)
	sim.calendar_offset = float(scene[1]) - sim.clock
	sim.data.mild_until = 0.0
	sim.data.first_raid.due_at = sim.calendar_time() + 5.0 if int(scene[2]) > 0 else 1.0e12
	if int(scene[2]) == 0:
		sim.data.first_raid.due_minute = 1 << 40
	for index in 3:
		senders[index + 1] = Stream.Sender.new()
		receivers[index + 1] = Stream.Receiver.new()
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	Overhaul.apply(view)
	view.set_process(false)
	var slowest := 0.0
	var spent := PackedFloat32Array()
	for step in roundi(seconds / TICK):
		for peer in [1, 2, 3]:
			# The dead and the poor do little.
			if step % 120 == 0:
				_supply(peer)
			if random.randf() < 0.35:
				_act(peer)
			if step % 12 == 0:
				sim.input_for(peer, _somewhere(heroes[peer - 1]), random.randf() < 0.3, random.randf() < 0.2, step, random.randf() < 0.1)
		var from := Time.get_ticks_usec()
		sim.advance(TICK)
		spent.append((Time.get_ticks_usec() - from) / 1000.0)
		slowest = maxf(slowest, spent[-1])
		if step % 4 == 0:
			_look(step)
		view._process(TICK)
		if step % 100 == 0:
			_check_people("%s, step %d" % [scene[0], step])
			if random.randf() < 0.3:
				view.set_display_preferences(["low", "medium", "high"].pick_random(), random.randf() < 0.3, "E")
		if step % 20 == 0:
			await process_frame
	spent.sort()
	print("%s: step %.1f ms usual, %.1f ms 99%%, %.0f ms longest" % [scene[0], spent[spent.size() >> 1], spent[floori(spent.size() * 0.99)], slowest])
	_check(sim.save() == OK, "save after " + str(scene[0]))
	var again := Sim.new()
	_check(again.open(1, path).is_empty(), "open the world again after " + str(scene[0]))
	_check(again.data.players.size() == sim.data.players.size() and again.data.npcs.size() == sim.data.npcs.size(), "everybody is still there after " + str(scene[0]))
	for _index in 20:
		again.advance(TICK)
	view.queue_free()
	await process_frame

func _supply(peer: int) -> void:
	var player: Dictionary = sim.data.players[heroes[peer - 1]]
	sim.command(peer, "return_home", [])
	player.health = sim.Heroes.max_health(player)
	for thing: String in THINGS:
		Pack.add(player.bag, thing, 1)
	# Two of them look for a fight, the third one stays at home.
	var foes: Array = sim.data.bandits.values().filter(func(foe: Dictionary) -> bool: return float(foe.health) > 0.0)
	if peer < 3 and not foes.is_empty() and not player.has("fort_stand") and not player.has("fort_climb"):
		var foe: Dictionary = foes[random.randi() % foes.size()]
		var spot: Vector2i = sim._clear_standing_cell(Vector2i(Sim.position(foe).round()) + Vector2i.RIGHT, Vector2i.ZERO)
		player.merge({"x": spot.x, "y": spot.y}, true)
	for building: Dictionary in sim.data.buildings.values():
		if building.type == "settlement_center":
			building.hp = 1000.0
		if sim.storage_capacity(building) > 0:
			building.stock.merge({"wood": 60, "stone": 60, "rope": 10, "iron": 10, "firewood": 20}, true)

func _look(step: int) -> void:
	sim.refresh_spatial()
	for peer in [1, 2, 3]:
		var frame: Dictionary = sim.snapshot(heroes[peer - 1])
		var update: Dictionary = senders[peer].pack(frame)
		var got: Dictionary = receivers[peer].restore(update.serial, update.bytes)
		if step % 40 == 0:
			_check(got == frame, "a guest gets the same world")
		senders[peer].confirm(update.serial)
		if peer == 1:
			view.set_snapshot(got.duplicate(true), heroes[0])

func _somewhere(id: String) -> Vector2:
	var way := Vector2.from_angle(random.randf() * TAU)
	# Most of the time they go to somebody, or the three would only walk about.
	var others: Array = sim.data.bandits.values() + sim.data.animals.values() + sim.data.buildings.values()
	if random.randf() < 0.6 and not others.is_empty():
		var here := Sim.position(sim.data.players[id])
		others.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Sim.position(a).distance_squared_to(here) < Sim.position(b).distance_squared_to(here))
		way = (Sim.position(others[random.randi() % mini(6, others.size())]) - here).normalized()
	return way

func _check_people(when: String) -> void:
	for kind in ["players", "npcs", "bandits", "animals"]:
		for id: String in sim.data[kind]:
			var one: Dictionary = sim.data[kind][id]
			_check(Sim.position(one).is_finite(), "%s: the place of %s" % [when, id])
			_check(is_finite(float(one.get("health", one.get("hp", 0.0)))), "%s: the health of %s" % [when, id])
			if one.has("bag"):
				_check(Pack.valid(one.bag), "%s: the bag of %s" % [when, id])
	for id: String in sim.data.buildings:
		_check(is_finite(float(sim.data.buildings[id].hp)), "%s: the strength of %s" % [when, id])

func _to_foe(id: String, otherwise: Vector2) -> Vector2:
	var here := Sim.position(sim.data.players[id])
	for foe: Dictionary in sim.data.bandits.values() + sim.data.animals.values():
		if float(foe.get("health", foe.get("hp", 0.0))) > 0.0 and Sim.position(foe).distance_to(here) < 2.5:
			return (Sim.position(foe) - here).normalized()
	return otherwise

func _any(kind: String) -> String:
	var known: Dictionary = sim.data.get(kind, {})
	return str(known.keys()[random.randi() % known.size()]) if not known.is_empty() and random.randf() < 0.95 else "nobody"

func _near(id: String, reach := 2) -> Vector2i:
	return Vector2i(Sim.position(sim.data.players[id]).round()) + Vector2i(random.randi_range(-reach, reach), random.randi_range(-reach, reach))

func _act(peer: int) -> void:
	var id := heroes[peer - 1]
	var friend := heroes[random.randi() % 3]
	var way := _somewhere(id)
	var slot := random.randi_range(0, 9)
	var kinds: Array = Sim.BUILDINGS.keys()
	var action: String
	var args: Array
	# Fighting and the things in the hands come most often.
	if random.randf() < 0.5:
		action = ["attack", "use_slot", "equip", "use_skill", "push", "attack", "carry", "lift", "boost"][random.randi() % 9]
	else:
		action = (Sim.COMMAND_INTERVALS.keys() + ["bow_draw", "bow_release", "bow_cancel", "play_on"])[random.randi() % (Sim.COMMAND_INTERVALS.size() + 4)]
	if action == "demolish" and random.randf() < 0.8:
		return
	match action:
		"attack": args = [_to_foe(id, way)] if random.randf() < 0.7 else [way, _any("bandits")]
		"use_slot", "equip", "wear": args = [slot]
		"use_skill": args = [Heroes.SKILLS.keys()[random.randi() % Heroes.SKILLS.size()], way]
		"learn_skill": args = [Heroes.SKILLS.keys()[random.randi() % Heroes.SKILLS.size()]]
		"push": args = [way, [friend, _any("bandits")][random.randi() % 2]]
		"carry", "lift", "boost": args = [[friend, _any("npcs")][random.randi() % 2]]
		"jump_down": args = [way]
		"gather", "mine", "dig", "dig_cancel": args = [_near(id)]
		"dig_line": args = [[_near(id, 5), _near(id, 5)], random.randf() < 0.5]
		"build": args = [kinds[random.randi() % kinds.size()], _near(id, 4), random.randi() % 4]
		"fence_line": args = ["fence", [_near(id, 5), _near(id, 5)], random.randf() < 0.5]
		"demolish", "work", "upgrade_fence", "convert_gate", "harvest_crop": args = [_any("buildings")]
		"set_gate": args = [_any("buildings"), random.randf() < 0.5]
		"use_building": args = [_any("buildings"), VERBS[random.randi() % VERBS.size()]]
		"job": args = [_any("npcs"), JOBS[random.randi() % JOBS.size()]]
		"order": args = [_any("npcs"), _near(id, 4)]
		"resident_task": args = [_any("npcs"), {"kind": ["gather", "craft", "guard", "haul", "build"][random.randi() % 5], "item": ["wood", "stone", "axe"][random.randi() % 3], "amount": 5}]
		"resident_cancel": args = [_any("npcs")]
		"resident_gear", "resident_post": args = [_any("npcs"), random.randf() < 0.5]
		"resident_item_move": args = [_any("npcs"), random.randf() < 0.5, slot, THINGS[random.randi() % THINGS.size()], 1]
		"rescue", "open_chest": args = [_any("rescue_camps")]
		"light_brazier": args = [_any("rescue_camps"), random.randi() % 4]
		"tend", "welcome", "talk": args = [_any("refugees") if action == "welcome" else _any("bandits")]
		"transfer": args = [["wood", "stone", "axe"][random.randi() % 3], random.randf() < 0.5]
		"stock_move": args = [_any("buildings"), [[slot, "wood"], ["wood", slot]][random.randi() % 2], random.randi_range(1, 3)]
		"home_store": args = [_any("buildings"), ["all", "top_up"][random.randi() % 2]]
		"slot_move": args = [slot, random.randi_range(0, 9)]
		"slot_split", "slot_drop": args = [slot, random.randi_range(0, 2)]
		"craft": args = [Pack.RECIPES.keys()[random.randi() % Pack.RECIPES.size()]]
		"upgrade_weapon": args = [slot, _any("buildings")]
		"unwear": args = [Gear.SLOTS[random.randi() % Gear.SLOTS.size()]] if random.randf() < 0.5 else []
		"pickup": args = [_any("drops")]
		"river": args = ["bridge"]
		"plant": args = ["grain"]
		"use_item": args = [THINGS[random.randi() % THINGS.size()]]
		"choose_clan": args = ["oakwood"]
		"choose_raid_reward": args = ["", ""]
		"bow_draw", "bow_cancel":
			ways[peer] = int(ways.get(peer, 0)) + 1 if action == "bow_draw" else int(ways.get(peer, 1))
			args = [ways[peer]]
		"bow_release": args = [way, "", int(ways.get(peer, 1))]
		_: args = []
	if random.randf() < 0.04:
		args = args.duplicate()
		args.append("more")
		for index in args.size():
			if random.randf() < 0.6:
				args[index] = JUNK[random.randi() % JUNK.size()]
		args.resize(random.randi_range(0, args.size()))
	var answer := sim.command(peer, action, args).get_slice(":", 0)
	answers[answer] = int(answers.get(answer, 0)) + 1
