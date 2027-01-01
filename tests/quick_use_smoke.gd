extends "res://tests/world_physics_smoke.gd"
## A bandage and food used from the hotbar: how long it takes, what stops it, what it costs, and what the others see.
## godot --headless --path . -s tests/quick_use_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const QuickUse = preload("res://scripts/quick_use.gd")
const UseMotion = preload("res://scripts/use_motion_3d.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const KEY := "cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd"
const TICK := 0.05

var sim := Sim.new()
var hero := ""
var player: Dictionary

func _run() -> void:
	_check(sim.open(1848, "user://quick-use-%d.json" % Time.get_ticks_usec()).is_empty(), "open a world")
	hero = sim.login(1, KEY, "Мира")
	player = sim.data.players[hero]
	Worlds.clear_glade(sim, Vector2i(Sim.position(player).round()))
	sim.data.animals.clear()
	_check_rules()
	_check_stops()
	await _open()
	_check_picture()
	if _passed:
		print("QUICK_USE_OK time, price, pace, what stops it, clips and the thing in the hand")
	quit(0 if _passed else 1)

func _ready_with(item: String) -> void:
	for slot in player.bag.size():
		player.bag[slot] = {}
	player.bag[0] = {"item": item, "qty": 2}
	player.health = 50.0
	player.stamina = 100.0
	sim.intents[hero].erase("using")
	sim.intents[hero].erase("used")
	_wait(1.0)

func _wait(seconds: float, direction := Vector2.ZERO, sprint := false, block := false) -> void:
	for _step in roundi(seconds / TICK):
		sim.input_for(1, direction, sprint, block)
		sim.advance(TICK)

func _left(item: String) -> int:
	return int(Pack.summary(player.bag).get(item, 0))

func _check_rules() -> void:
	for item: String in ["bandage", "remedy", "camp_meal"]:
		_ready_with(item)
		var before := float(player.health)
		_check(sim.command(1, "use_slot", [0]).begins_with("using_"), item + " starts")
		_wait(QuickUse.seconds(item) - 0.2)
		_check(_left(item) == 2 and float(player.health) < before + 1.0, item + " does not help at once")
		sim.refresh_spatial()
		_check(sim.snapshot(hero).players[hero].get("using", "") == item, "everyone sees the " + item)
		_wait(0.4)
		_check(_left(item) == 1 and float(player.health) > before + 3.0, item + " helps and is spent at the end")
		_check(str(sim.snapshot(hero).get("used", {}).get("code", "")) in ["healed:15", "healed:25", "meal_eaten"], "the hero is told")
	_ready_with("bandage")
	player.health = player.get("max_health", 100.0)
	_check(sim.command(1, "use_slot", [0]) == "healthy" and _left("bandage") == 2, "a healthy hero keeps the bandage")
	_ready_with("bandage")
	_check(sim.command(1, "use_slot", [3]) == "denied", "an empty slot has nothing to use")

func _check_stops() -> void:
	for reason: String in ["equip", "block", "hands"]:
		_ready_with("bandage")
		sim.command(1, "use_slot", [0])
		_wait(0.5)
		match reason:
			"equip": sim.command(1, "equip", [2])
			"hands": sim.command(1, "attack", [Vector2.RIGHT])
		_wait(2.5, Vector2.ZERO, false, reason == "block")
		_check(_left("bandage") == 2 and not sim.intents[hero].has("using"), reason + " stops it and the bandage stays")
	_ready_with("bandage")
	sim.command(1, "use_slot", [0])
	var from := Sim.position(player)
	_wait(1.0, Vector2.RIGHT, true)
	_check(sim.intents[hero].has("using") and Sim.position(player).distance_to(from) < Sim.BLOCK_SPEED * 1.1, "the hero walks slowly meanwhile")

func _check_picture() -> void:
	var rival: Dictionary = frame.players.rival
	for item: String in ["bandage", "remedy", "meal", "roast_meat"]:
		rival.using = item
		_sync()
		_advance(0.4)
		var entity: Dictionary = view._entities["players:rival"]
		var animation: AnimationPlayer = entity.animation
		_check(animation.current_animation == UseMotion.clip(item, false), item + " has a clip, not " + animation.current_animation)
		var held := Avatar.held_node(entity.visual)
		held._process(0.1)
		_check(held.shown == item and is_instance_valid(held._model), item + " is in the hand")
		for _index in 8:
			rival.x += 0.2
			_sync()
			_advance(0.15)
		_check(animation.current_animation == UseMotion.clip(item, true), item + " goes on during a walk, not " + animation.current_animation)
	rival.erase("using")
	_sync()
	_advance(0.6)
	_check(view._entities["players:rival"].animation.current_animation == &"Idle", "then the hero rests")
	_check(Avatar.held_node(view._entities["players:rival"].visual).using == "", "with empty hands again")
