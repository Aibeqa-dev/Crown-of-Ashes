extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const World = preload("res://scripts/world_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const Items = preload("res://scripts/inventory_system.gd")
const Mixer = preload("res://scripts/game_audio.gd")
const PROFILE := "world-sound-smoke-profile"
const SEED := 1848

class HeadlessMixer extends Mixer:
	var recorded_gain := 0.0

	func play_cue(cue: String, gain_db := 0.0) -> void:
		_last_cue[cue] = Time.get_ticks_msec()
		recorded_gain = gain_db

var save_path := "user://world-sound-smoke-%s.json" % Time.get_ticks_usec()
var sim: RefCounted
var owner := ""
var player: Dictionary
var last_id := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	sim = Sim.new()
	if not check(sim.open(SEED, save_path).is_empty(), "open the test world"):
		return
	owner = sim.login(1, PROFILE, "Алёна")
	player = sim.data.players[owner]
	var start := Vector2i(int(player.spawn_x), int(player.spawn_y))
	var tree := start + World.START_WOOD[0]
	var rock := start + World.START_STONE[0]
	if not check(sim.world.resource_at(tree) == "wood" and sim.world.resource_at(rock) == "stone", "find live starter deposits"):
		return
	if not check_resource(tree, "gather", "axe", "chopped", "tree_felled", "wood-chop", "tree-fall"):
		return
	if not check_resource(rock, "mine", "pickaxe", "rock_hit", "rock_broken", "stone-hit", "stone-break"):
		return
	if not check_proximity(rock) or not check_construction(start) or not check_reload() or not await check_mixer():
		return
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
	print("WORLD_SOUND_OK committed axe and pickaxe cues, proximity, building progress and completion, snapshot deduplication and clean reload")
	quit(0)

func check_resource(cell: Vector2i, action: String, tool: String, hit_result: String,
		break_result: String, hit_cue: String, break_cue: String) -> bool:
	var kind: String = sim.world.resource_at(cell)
	sim.advance(0.60)
	move(player, Vector2(cell))
	player.equipped = Pack.HOTBAR_COUNT - 1
	var before := float(player.stamina)
	if not check(sim.command(1, action, [cell]).ends_with("_required") and new_events().is_empty(),
			"a barehanded attempt neither strikes nor emits a work cue"):
		return false
	if not check(float(player.stamina) == before, "an attempt without the required tool is free"):
		return false
	var tool_uses := 4 + posmod(hash(cell), 2)
	if not check(Pack.add_with_durability(player.bag, tool, tool_uses) == 1, "put the required tool in the inventory"):
		return false
	if not check(Pack.add(player.bag, tool, 1) == 1, "keep a pristine replacement behind the worn tool"):
		return false
	for slot in Pack.HOTBAR_COUNT:
		if player.bag[slot].get("item") == tool:
			player.equipped = slot
			break
	sim.clock += 0.60
	var key := Sim.cell_key(cell)
	var swing_before: float = sim.intents[owner].get("swing_until", 0.0)
	var too_little := Sim.HARVEST_STRIKE_STAMINA - 1.0
	player.stamina = too_little
	if not check(sim.command(1, action, [cell]) == "tired" and float(player.stamina) == too_little
			and not sim.data.deposits.has(key) and new_events().is_empty()
			and Pack.remaining_durability(player.bag[player.equipped]) == tool_uses
			and sim.intents[owner].get("swing_until", 0.0) == swing_before,
			"an exhausted player cannot damage a source, swing, spend stamina, or make a work sound"):
		return false
	sim.advance(1.2)
	if not check(float(player.stamina) >= Sim.HARVEST_STRIKE_STAMINA, "waiting restores enough stamina for another hit"):
		return false
	player.stamina = 100.0
	var hits := 0
	for _attempt in 8:
		sim.advance(0.60)
		before = float(player.stamina)
		var result: String = sim.command(1, action, [cell]).get_slice(":", 0)
		if not check(result in [hit_result, break_result] and is_equal_approx(player.stamina, before - Sim.HARVEST_STRIKE_STAMINA),
				"each successful strike, including the final one, spends stamina once"):
			return false
		var events := new_events()
		var cue := break_cue if result == break_result else hit_cue
		if not check(events.size() == 1 and events[0].cue == cue and events[0].position == Vector2(cell),
				"one %s cue is placed at its source" % cue):
			return false
		if not check(new_events() == events, "repeated host snapshots retain the same event IDs"):
			return false
		last_id = int(events[0].id)
		hits += 1
		var slot: Dictionary = player.bag[player.equipped]
		var remaining := tool_uses - hits
		var expected := remaining if remaining > 0 else Items.weapon_max_uses(tool)
		if not check(Pack.remaining_durability(slot) == expected and int(slot.qty) == (2 if remaining > 0 else 1),
				"each successful strike wears the %s and the final use breaks it after harvesting" % tool):
			return false
		if result == break_result:
			if not check(hits in [4, 5] and sim.resource_left(cell, kind) == 0,
					"the final cue coincides with depletion on the normal last hit"):
				return false
			sim.clock += 0.60
			before = float(player.stamina)
			return check(sim.command(1, action, [cell]) == "depleted" and player.stamina == before and new_events().is_empty()
				and Pack.remaining_durability(slot) == expected, "a depleted source costs no stamina or durability")
	return check(false, "the source breaks within the allowed strikes")

func check_proximity(source: Vector2i) -> bool:
	var listener: String = sim.login(2, "world-sound-observer-profile", "Мира")
	var observer: Dictionary = sim.data.players[listener]
	move(observer, Vector2(source) + Vector2(30.0, 0.0))
	if not check(events_for(listener).is_empty(), "a distant player receives no nearby work cues"):
		return false
	move(observer, Vector2(source) + Vector2(3.0, 0.0))
	if not check(events_for(listener).any(func(event: Dictionary) -> bool: return event.id == last_id and event.cue == "stone-break"),
			"someone beside the rock receives the same event ID as the miner"):
		return false
	sim.advance(2.5)
	return check(events_for(listener).is_empty() and events_for(owner).is_empty(), "old sounds expire")

func check_construction(start: Vector2i) -> bool:
	var house_id: String = sim.place_building(sim.settlement_owner(owner), "house", start + Vector2i(3, 2), {})
	var house: Dictionary = sim.data.buildings[house_id]
	move(player, Vector2(sim.entrance_of(house)))
	if not check(sim.command(1, "work", [house_id]) == "working" and new_events().is_empty(),
			"arming the build action does not emit an impact until progress advances"):
		return false
	sim.advance(0.25)
	var first := new_events()
	if not check(first.size() == 1 and first[0].cue == "construction-work" and float(house.progress) > 0.0,
			"real work on the house produces a construction sound"):
		return false
	last_id = int(first[0].id)
	sim.advance(0.25)
	if not check(new_events().is_empty(), "one site does not play a hit every simulation step"):
		return false
	sim.command(1, "work_stop", [])
	var paused := float(house.progress)
	sim.advance(1.0)
	if not check(new_events().is_empty() and is_equal_approx(float(house.progress), paused), "a stopped site stays quiet"):
		return false
	if not check(sim.command(1, "work", [house_id]) == "working", "resume normal work on the same site"):
		return false
	var finished := 0
	for step in 24:
		sim.advance(0.25)
		for event: Dictionary in new_events():
			if event.cue == "construction-complete":
				finished += 1
			last_id = maxi(last_id, int(event.id))
		if float(house.progress) >= 100.0:
			break
	return check(finished == 1 and is_equal_approx(float(house.progress), 100.0),
		"one finishing sound plays when the house is complete")

func check_reload() -> bool:
	if not check(events_for(owner).any(func(event: Dictionary) -> bool: return event.cue == "construction-complete"),
			"the just-finished event is still live when saving") or not check(sim.save() == OK, "save the built house"):
		return false
	var loaded := Sim.new()
	if not check(loaded.open(SEED, save_path).is_empty(), "load the built house"):
		return false
	var returning := loaded.login(1, PROFILE, "Алёна")
	loaded.refresh_spatial()
	return check(not returning.is_empty() and loaded.snapshot(returning).sound_events.is_empty(),
		"past resource and construction sounds are absent after reload")

func check_mixer() -> bool:
	var graphical := DisplayServer.get_name() != "headless"
	var bus := -1
	var effect_slot := -1
	var capture: AudioEffectCapture
	if graphical:
		bus = AudioServer.get_bus_index(&"SFX")
		if bus < 0:
			AudioServer.add_bus()
			bus = AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(bus, &"SFX")
		capture = AudioEffectCapture.new()
		capture.buffer_length = 0.5
		effect_slot = AudioServer.get_bus_effect_count(bus)
		AudioServer.add_bus_effect(bus, capture)
	var mixer: Node = Mixer.new() if graphical else HeadlessMixer.new()
	root.add_child(mixer)
	var cue_player: AudioStreamPlayer = mixer._cues.get("wood-chop")
	if graphical:
		for cue in ["wood-chop", "tree-fall", "stone-hit", "stone-break", "construction-work", "construction-complete"]:
			var loaded_cue: AudioStreamPlayer = mixer._cues.get(cue)
			if not check(loaded_cue != null and loaded_cue.bus == &"SFX" and loaded_cue.stream != null, "load %s on the effects bus" % cue):
				return false
		await create_timer(0.20).timeout
	var old := {"id": 10, "cue": "wood-chop", "position": Vector2.ZERO}
	var farther := {"id": 11, "cue": "wood-chop", "position": Vector2(8.0, 0.0)}
	var nearest := {"id": 12, "cue": "wood-chop", "position": Vector2.ZERO}
	mixer.observe_world_sounds([old], Vector2.ZERO, true)
	if not check(mixer._last_world_sound == 10 and not mixer._last_cue.has("wood-chop"), "joining seeds the cursor silently"):
		return false
	if graphical:
		capture.clear_buffer()
	mixer.observe_world_sounds([old, farther, nearest], Vector2.ZERO, false)
	var applied_gain: float = cue_player.volume_db - Mixer.DEFAULT_CUE_DB if graphical else mixer.recorded_gain
	if not check(mixer._last_world_sound == 12 and mixer._last_cue.has("wood-chop")
			and is_zero_approx(applied_gain), "simultaneous strikes use the nearest audible source"):
		return false
	var started: int = mixer._last_cue["wood-chop"]
	if graphical and not check(await captured_audio(capture), "wood-chop reaches the actual effects bus"):
		return false
	await create_timer(0.11).timeout
	mixer.observe_world_sounds([old, farther, nearest], Vector2.ZERO, false)
	if not check(mixer._last_cue["wood-chop"] == started, "repeated frames stay silent after the normal cue cooldown"):
		return false
	if graphical:
		for cue in ["tree-fall", "stone-hit", "stone-break", "construction-work", "construction-complete"]:
			cue_player.stop()
			await create_timer(0.06).timeout
			capture.clear_buffer()
			var event := {"id": int(mixer._last_world_sound) + 1, "cue": cue, "position": Vector2.ZERO}
			mixer.observe_world_sounds([event], Vector2.ZERO, false)
			if not check(mixer._last_cue.has(cue) and await captured_audio(capture), "%s reaches the actual effects bus" % cue):
				return false
			cue_player = mixer._cues[cue]
		print("WORLD_SOUND_AUDIO_OK nonzero PCM from each of the six clips on the SFX bus")
	mixer.stop_playback()
	mixer.queue_free()
	if graphical:
		AudioServer.remove_bus_effect(bus, effect_slot)
		capture = null
	await create_timer(0.10).timeout
	return true

func captured_audio(capture: AudioEffectCapture) -> bool:
	var deadline := Time.get_ticks_msec() + 550
	while Time.get_ticks_msec() < deadline:
		await create_timer(0.025).timeout
		var count := capture.get_frames_available()
		if count > 0:
			var frames := capture.get_buffer(count)
			if Array(frames).any(func(sample: Vector2) -> bool: return sample.length_squared() > 0.000001):
				return true
	return false

func events_for(id: String) -> Array:
	sim.refresh_spatial()
	return sim.snapshot(id).sound_events

func new_events() -> Array:
	return events_for(owner).filter(func(event: Dictionary) -> bool: return int(event.id) > last_id)

func move(actor: Dictionary, where: Vector2) -> void:
	actor.x = where.x
	actor.y = where.y

func check(condition: bool, label: String) -> bool:
	if not condition:
		printerr("WORLD_SOUND_FAILED ", label)
		quit(1)
	return condition
