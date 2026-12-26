extends "res://tests/wind_view_smoke.gd"
## Films short scenes of a real world with everything that is heard in them.
## godot --path . --fixed-fps 15 --write-movie /folder/day.avi -s tests/sound_film.gd -- --scene=day|storm|night|raid [--quality=medium] [--detail=0.5] [--music=0]
## --detail=0 records the sound alone, which is much faster.

const GameAudio = preload("res://scripts/game_audio.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const World = preload("res://scripts/world_system.gd")
const FPS := 15
const FRAME := 1.0 / FPS
const SNAPSHOT_FRAMES := 2

var audio: Node
var log := {}
var _frame_index := 0

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	var scene: String = options.get("scene", "day")
	sim = Sim.new()
	sim.open(Worlds.SEED, "user://sound-film-%s.json" % scene)
	hero = sim.login(1, TOKEN, "Мирон")
	call("_prepare_" + scene)
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(options.get("quality", "medium"), false, "E")
	view.zoom_by(2.4)
	var detail := float(options.get("detail", "0.5"))
	root.disable_3d = detail <= 0.0
	root.scaling_3d_scale = maxf(0.1, detail)
	view.sounds.heard.connect(func(cue: String, _place: Vector2) -> void: log[cue] = int(log.get(cue, 0)) + 1)
	audio = GameAudio.new()
	root.add_child(audio)
	audio.set_in_world(true)
	audio.field = view.sounds
	if options.get("music", "1") == "0":
		for player: AudioStreamPlayer in audio._music:
			player.stream = null
	view.camera.size = view._zoom
	view.snap_focus(_here())
	_show(true)
	view.follow_player()
	await call("_play_" + scene)
	print("SOUND_FILM_OK ", scene, " ", log)
	audio.stop_playback()
	quit()

func _here() -> Vector2:
	return sim.position(sim.data.players[hero])

func _show(initial := false) -> void:
	sim.refresh_spatial()
	var frame: Dictionary = sim.snapshot(hero)
	view.set_snapshot(frame.duplicate(true), hero)
	audio.observe_world_sounds(frame.get("sound_events", []), _here(), initial)
	var raid: Dictionary = frame.get("raid", {})
	var active: bool = raid.get("state") == "active"
	audio.observe_danger(active and not raid.engaged, active and raid.engaged, false, float(frame.get("game_time", 0.0)))

func _tick(direction := Vector2.ZERO, sprint := false, block := false) -> void:
	sim.input_for(1, direction, sprint, block)
	sim.advance(FRAME)
	_frame_index += 1
	if _frame_index % SNAPSHOT_FRAMES == 0:
		_show()
	await process_frame

func _stay(seconds: float) -> void:
	for _index in roundi(seconds / FRAME):
		await _tick()

func _walk(to: Vector2, near := 0.3, sprint := false, limit := 9.0) -> void:
	for _index in roundi(limit / FRAME):
		var way := to - _here()
		if way.length() < near:
			return
		await _tick(way.normalized(), sprint)

func _equip(item: String) -> void:
	var player: Dictionary = sim.data.players[hero]
	Pack.add(player.bag, item, 1)
	for slot in player.bag.size():
		if player.bag[slot].get("item") == item:
			var other: Dictionary = player.bag[0]
			player.bag[0] = player.bag[slot]
			player.bag[slot] = other
	player.equipped = 0

func _animal(species: String, at: Vector2) -> void:
	var id := "film-%s-%d" % [species, sim.data.animals.size()]
	sim.data.animals[id] = sim.wildlife._new_animal(sim, species, Vector2i(at.round()), 0)

func _work(action: String, cell: Vector2i, blows: int) -> void:
	for _index in blows:
		sim.command(1, action, [cell])
		await _stay(0.7)

func _prepare_day() -> void:
	_calendar(_windiest(1, "clear", true))
	var from := _here()
	_animal("pig", from + Vector2(3.0, 4.0))
	_animal("chicken", from + Vector2(-1.0, 4.0))
	_animal("chicken", from + Vector2(-2.0, 5.0))

func _play_day() -> void:
	var from := Vector2i(_here().round())
	await _walk(Vector2(from) + Vector2(1.0, 4.0))
	await _stay(2.0)
	_equip("axe")
	var tree := from + World.START_WOOD[2]
	await _walk(Vector2(tree) + Vector2(1.0, 0.4), 0.3)
	await _work("gather", tree, 6)
	await _stay(2.0)
	_equip("pickaxe")
	var rock := from + World.START_STONE[0]
	await _walk(Vector2(rock) + Vector2(-0.9, 0.3), 0.3)
	await _work("mine", rock, 6)
	await _stay(1.0)

func _prepare_storm() -> void:
	Village.settle(sim, hero, 0.0, {"log": 6})
	_calendar(2 * Calendar.DAY_SECONDS + Calendar.weather_shift(2, sim.weather_seed()) + Calendar.STORM.x - 4.0)

func _play_storm() -> void:
	await _stay(4.0)
	await _walk(_here() + Vector2(3.0, 3.0), 0.3, false, 4.0)
	sim.storms.strike(sim, _here() + Vector2(6.0, -3.0))
	await _walk(_here() + Vector2(-4.0, 0.0), 0.3, true, 4.0)
	await _stay(8.0)

func _prepare_night() -> void:
	Village.settle(sim, hero, 0.0, {"log": 6})
	_calendar(2 * Calendar.DAY_SECONDS + 305.0)
	for id: String in sim.data.buildings:
		if sim.data.buildings[id].type == "campfire":
			sim.data.players[hero].merge({"x": sim.data.buildings[id].x + 1.5, "y": sim.data.buildings[id].y + 1.5}, true)

func _play_night() -> void:
	view.sounds._far_wait = 2.0
	await _stay(5.0)
	view.sounds.play_at("wolf-howl", _here() + Vector2(-13.0, -4.0), -3.0)
	await _stay(7.0)

func _prepare_raid() -> void:
	Worlds.settle(sim, hero, int(options.get("wave", "4")), "oakwood")
	_equip("iron_sword")

func _nearest(reach: float) -> Vector2:
	var best := Vector2.INF
	for bandit: Dictionary in sim.data.bandits.values():
		var at: Vector2 = sim.position(bandit)
		if float(bandit.health) > 0.0 and at.distance_to(_here()) < reach:
			reach = at.distance_to(_here())
			best = at
	return best

func _play_raid() -> void:
	var player: Dictionary = sim.data.players[hero]
	var pause := 0
	await _stay(3.0)
	# The raid comes at once instead of a minute later.
	sim.calendar_offset += float(sim.data.first_raid.due_at) - sim.calendar_time() + 0.1
	for index in roundi(24.0 / FRAME):
		player.health = maxf(float(player.health), 60.0)
		player.stamina = 100.0
		var foe := _nearest(14.0)
		var way := foe - _here() if foe != Vector2.INF else Vector2.ZERO
		pause -= 1
		if foe != Vector2.INF and way.length() < 1.5 and pause <= 0:
			sim.command(1, "attack", [way.normalized()])
			pause = roundi(0.7 / FRAME)
		await _tick(way.normalized() if way.length() > 1.2 else Vector2.ZERO, way.length() > 4.0, fmod(index * FRAME, 4.0) > 3.3)
