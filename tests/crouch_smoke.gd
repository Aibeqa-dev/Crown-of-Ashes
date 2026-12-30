extends SceneTree
## Crouching: pace, what forbids it, who notices a sneaking hero, and a guest who predicts the same steps.
## godot --headless --path . -s tests/crouch_smoke.gd

const Sim = preload("res://scripts/simulation.gd")
const Prediction = preload("res://scripts/player_prediction.gd")
const Settings = preload("res://scripts/settings_system.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const KEY := "cdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcdcd"
const STEP := 0.05

var sim := Sim.new()
var hero := ""
var player: Dictionary
var field: Vector2i
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check(sim.open(1848, "user://crouch-%d.json" % Time.get_ticks_usec()).is_empty(), "open a world")
	hero = sim.login(1, KEY, "Мира")
	player = sim.data.players[hero]
	field = Vector2i(Sim.position(player).round())
	Worlds.clear_glade(sim, field)
	sim.data.animals.clear()
	sim.wildlife._region_members.clear()
	sim.data.first_raid.due_minute = 1 << 40
	sim.data.first_raid.due_at = 1.0e12
	sim.calendar_offset = 20.0 - sim.clock
	_pace()
	_limits()
	_deer()
	_wolf()
	_guard()
	_keys()
	print("CROUCH_SMOKE_OK pace, prediction, limits, deer, wolves, camp guards and keys" if _passed else "CROUCH_SMOKE_FAILED")
	quit(0 if _passed else 1)

func _walk(seconds: float, direction: Vector2, sprint: bool, block: bool, crouch: bool) -> float:
	_home()
	player.stamina = 100.0
	var from := Sim.position(player)
	for _step in roundi(seconds / STEP):
		sim.input_for(1, direction, sprint, block, 0, crouch)
		sim.advance(STEP)
	return Sim.position(player).distance_to(from)

func _home() -> void:
	player.x = float(field.x)
	player.y = float(field.y)

func _pace() -> void:
	var walk := _walk(1.0, Vector2.RIGHT, false, false, false)
	var sprint := _walk(1.0, Vector2.RIGHT, true, false, false)
	_check(absf(sprint / walk - Sim.RUN_SPEED / 3.0) < 0.04 and sprint > walk,
		"running covers the tuned distance: %.2f versus %.2f" % [sprint, walk])
	var sneak := _walk(1.0, Vector2.RIGHT, false, false, true)
	var share := sneak / walk
	_check(absf(share - Sim.CROUCH_SPEED / 3.0) < 0.04, "sneaking is slower: %.2f of %.2f" % [sneak, walk])
	_check(absf(_walk(1.0, Vector2.RIGHT, true, false, true) - sneak) < 0.1 and not sim.intents[hero].running, "a crouching hero does not run")
	_check(float(player.stamina) == 100.0, "and does not tire")
	sim.refresh_spatial()
	_check(bool(sim.snapshot(hero).players[hero].crouch), "everyone sees the crouch")
	for mode: String in ["sprint", "crouch", "block"]:
		var crouch := mode != "sprint"
		var block := mode == "block"
		var guest := Prediction.new()
		guest.setup(sim.world)
		_home()
		player.stamina = 100.0
		sim.input_for(1, Vector2.RIGHT, true, block, 1, crouch)
		sim.refresh_spatial()
		var frame: Dictionary = sim.snapshot(hero)
		guest.sent(1, Vector2.RIGHT, true, block, crouch)
		guest.observe(frame, frame.players[hero])
		for _step in 14:
			sim.input_for(1, Vector2.RIGHT, true, block, 1, crouch)
			sim.advance(STEP)
			guest.advance(STEP)
		_check(guest.position.distance_to(Sim.position(player)) < 0.05, "the guest predicts %s: %s and %s" % [mode, guest.position, Sim.position(player)])

func _limits() -> void:
	_home()
	sim.input_for(1, Vector2.ZERO, false, false, 0, true)
	_check(sim.is_crouching(hero), "sit still")
	var ground: Dictionary = sim.intents[hero].snow
	sim.intents[hero].snow = {"stage": "wade"}
	_check(not sim.is_crouching(hero), "not in deep snow")
	sim.intents[hero].snow = ground
	sim.intents[hero].dash = {"direction": Vector2.RIGHT, "until": sim.clock + 0.2}
	_check(not sim.is_crouching(hero), "not during a dash")
	sim.intents[hero].erase("dash")
	sim.advance(0.5)
	_check(not sim.is_crouching(hero), "a lost connection ends it")

func _animal(species: String, distance: int) -> Dictionary:
	sim.data.animals.clear()
	for owned in [sim.wildlife._region_members, sim.wildlife._routes, sim.wildlife._hunts, sim.wildlife._angry]:
		owned.clear()
	_home()
	sim.intents[hero].erase("grace_until")
	var cell := field + Vector2i(distance, 0)
	var animal: Dictionary = sim.wildlife._new_animal(sim, species, cell, 0)
	# It would otherwise wander off by itself.
	animal.decision_at = 1.0e12
	sim.data.animals.test = animal
	sim.wildlife._index("test", cell)
	return animal

func _wait(seconds: float, crouch: bool) -> void:
	for _step in roundi(seconds / STEP):
		sim.input_for(1, Vector2.ZERO, false, false, 0, crouch)
		sim.advance(STEP)

func _deer() -> void:
	var deer := _animal("deer", 3)
	_wait(1.0, true)
	_check(deer.state != "flee", "a deer does not notice a sneaking hero")
	_wait(0.5, false)
	_check(deer.state == "flee", "but runs once the hero stands up")
	deer = _animal("deer", 1)
	_wait(0.5, true)
	_check(deer.state == "flee", "and from a sneaking hero up close")

func _wolf() -> void:
	var wolf := _animal("wolf", 5)
	_wait(1.0, true)
	_check(wolf.state != "hunt", "a wolf does not notice a sneaking hero")
	_wait(0.4, false)
	_check(wolf.state == "hunt", "but hunts a standing one")
	_wait(0.4, true)
	_check(wolf.state == "hunt", "and does not lose a hero who sits down")

func _guard() -> void:
	sim.data.animals.clear()
	sim.wildlife._region_members.clear()
	sim.data.bandits.clear()
	sim.data.rescue_camps.clear()
	sim.data.captives.clear()
	var post := field + Vector2i(5, 0)
	sim.data.rescue_camps.camp = {"x": post.x, "y": post.y, "guards": ["sentry"], "captives": [], "loot_pending": {}}
	sim.data.bandits.sentry = {"raid_id": "", "camp_id": "camp", "variant": "sentry", "x": post.x, "y": post.y,
		"base_x": post.x, "base_y": post.y, "health": 34.0, "max_health": 34.0, "held_item": "stone_knife",
		"state": "waiting", "attack_at": 0.0, "swing_until": 0.0}
	var sentry: Dictionary = sim.data.bandits.sentry
	_home()
	_wait(1.0, true)
	_check(sentry.state == "waiting", "a camp guard does not notice a sneaking hero: " + sentry.state)
	_wait(0.3, false)
	_check(sentry.state == "chase", "but chases a standing one: " + sentry.state)
	_wait(0.3, true)
	_check(sentry.state in ["chase", "attack"], "and does not lose a hero who sits down: " + sentry.state)

func _keys() -> void:
	var settings := Settings.new()
	_check(settings.key("crouch") == KEY_CTRL, "Ctrl by default")
	# Settings saved by an earlier version know nothing of this key.
	var old := Settings.DEFAULT_KEYS.duplicate()
	old.erase("crouch")
	_check(settings._normalize_keys(old).crouch == KEY_CTRL, "and with older settings")
	settings.free()

func _check(condition: bool, label: String) -> void:
	if not condition:
		_passed = false
		printerr("FAIL: " + label)
