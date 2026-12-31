extends "res://tests/checks.gd"
## The torch in the hand: the recipe, three minutes of light, water, warmth by season, the save and residents.

const Sim = preload("res://scripts/simulation.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Services = preload("res://scripts/settlement_services.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Inventory = preload("res://scripts/inventory_ui.gd")
const Models = preload("res://scripts/world_models_3d.gd")
const Icons = preload("res://art/item_icons.gd")
const HeldItem = preload("res://scripts/held_item_3d.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const KEY := "cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd"
const WINTER := Calendar.YEAR_SECONDS - Calendar.SEASON_SECONDS

var sim := Sim.new()
var id := ""
var player: Dictionary

func _run() -> void:
	var path := "user://hand-torch-%d.json" % Time.get_ticks_usec()
	_check(sim.open(1848, path).is_empty(), "open a world")
	id = sim.login(1, KEY, "Мира")
	player = sim.data.players[id]
	Worlds.clear_glade(sim, Vector2i(Sim.position(player).round()))
	check_craft()
	check_burning()
	check_dark_hands()
	check_warmth()
	check_resident()
	check_look()
	check_save(path)
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	_finish()

func hold(count: int) -> void:
	player.bag.assign(Pack.new_bag())
	if count > 0:
		player.bag[0] = {"item": Items.TORCH, "qty": count}
	player.equipped = 0
	sim.intents[id].erase("torch_burned")

func left() -> int:
	return Pack.remaining_durability(player.bag[0])

func burn(seconds: float) -> void:
	for _step in roundi(seconds * 2.0):
		sim._burn_torches(0.5)

func check_craft() -> void:
	hold(0)
	_check(Pack.craft(player.bag, Items.TORCH) == "cost", "a torch needs materials")
	Pack.add(player.bag, "branch", 1)
	Pack.add(player.bag, "fiber", 2)
	_check(Pack.craft(player.bag, Items.TORCH) == "crafted:" + Items.TORCH, "a torch is made by hand")
	_check(player.bag[0].get("item") == Items.TORCH and left() == 180, "it goes to the hotbar and is fresh")

func check_burning() -> void:
	hold(2)
	# The real clock of the world, not only the step of the torch.
	var before := sim.clock
	for _step in 100:
		sim.advance(0.1)
	_check(absi(left() - (180 - roundi(sim.clock - before))) <= 1, "it burns a second for a second, left %d" % left())
	hold(2)
	burn(170.0)
	_check(left() == 10 and int(player.bag[0].qty) == 2, "ten seconds are left")
	player.equipped = 1
	burn(60.0)
	player.equipped = 0
	_check(left() == 10, "put away, it does not burn")
	burn(10.0)
	_check(int(player.bag[0].qty) == 1 and left() == 180, "after three minutes the next torch is lit")
	burn(180.0)
	_check(player.bag[0].is_empty(), "the last torch burns out")

func check_dark_hands() -> void:
	hold(1)
	_check(sim.is_torch_lit(id), "it shines in the hand")
	var place := Sim.position(player)
	var water := _deep_water()
	player.x = water.x
	player.y = water.y
	_check(sim.is_swimming(player) and not sim.is_torch_lit(id), "it is out in deep water")
	burn(20.0)
	_check(left() == 180, "and does not burn down there")
	player.x = place.x
	player.y = place.y

func _deep_water() -> Vector2:
	for ring in range(2, 160):
		for turn in 24:
			var cell := Vector2i((Sim.position(player) + Vector2.from_angle(TAU * turn / 24.0) * ring).round())
			if sim.is_swimming({"x": cell.x, "y": cell.y}):
				return Vector2(cell)
	_check(false, "deep water nearby")
	return Vector2.ZERO

## How much warmth the hero gains in ten seconds.
func warmed(torch: bool, moment: float) -> float:
	hold(1 if torch else 0)
	sim.calendar_offset = moment - sim.clock
	player.warmth = 50.0
	for _step in 20:
		Services.advance(sim, 0.5)
	return float(player.warmth) - 50.0

func check_warmth() -> void:
	var night := Calendar.DAY_SECONDS * 0.5
	while not Calendar.is_night(night):
		night += 5.0
	night += 20.0
	_check(Calendar.is_night(night) and not Calendar.is_winter(night), "a warm night")
	var summer_gain := warmed(true, night) - warmed(false, night)
	var winter_night := night + WINTER
	_check(Calendar.is_winter(winter_night) and Calendar.is_night(winter_night), "a winter night")
	var winter_gain := warmed(true, winter_night) - warmed(false, winter_night)
	_check(warmed(false, night) < 0.0 and warmed(true, night) > 0.0, "it warms on a cool night")
	_check(warmed(true, winter_night) < 0.0, "in winter the hero still gets cold")
	_check(winter_gain > 0.0 and winter_gain < summer_gain * 0.5, "the torch gives less in winter: %.1f and %.1f" % [winter_gain, summer_gain])
	_check(summer_gain < Services.FIRE_WARMING * 10.0 * 0.5, "and much less than a fire")
	sim.calendar_offset = 0.0

func check_resident() -> void:
	var resident := {"tool": "", "bag": Pack.new_bag(), "task": {}, "clothing": ""}
	var carrier := {"cargo": {Items.TORCH: 1}}
	sim.worker_system.jobs.equip_delivered(carrier, resident, Items.TORCH)
	_check(resident.tool == "", "a resident does not take a torch for a tool")

func check_look() -> void:
	_check(Icons.texture(Items.TORCH) != null, "an icon")
	_check(Models.new().item_model(Items.TORCH) == Items.TORCH, "a model on the ground")
	_check(Inventory.condition_text(Items.TORCH, 155, "ru") == "Гореть ещё 2:35", "the time that is left")
	var torch := HeldItem.torch()
	_check(torch.get_node_or_null("Light") != null, "a light")
	torch.free()

func check_save(path: String) -> void:
	hold(1)
	burn(33.0)
	_check(sim.save() == OK, "save")
	var again := Sim.new()
	_check(again.open(1848, path).is_empty(), "open it again")
	_check(Pack.remaining_durability(again.data.players[id].bag[0]) == 147, "the torch keeps the time it has left")
