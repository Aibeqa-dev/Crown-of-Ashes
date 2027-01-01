extends "res://tests/sound_film.gd"
## Films a hero who splits a shield and finishes two raiders, in a real world with sound.
## godot --path . --fixed-fps 24 --write-movie /folder/finish.avi -s tests/finishers_film.gd -- --scene=finish|blows [--quality=high] [--detail=1] [--music=0]
## --preview=12 --out=/folder saves only every twelfth picture, which is much faster, and --from=7.3 none before that second.   (needs a window)

const STEP := 1.0 / 24.0

var _moment := 0
var _foes: Array[String] = []
var _spare := ""

func _prepare_finish() -> void:
	seed(11)
	Worlds.settle(sim, hero, 4, "oakwood")
	sim.data.npcs.clear()
	_equip("iron_sword")

func _play_finish() -> void:
	var player: Dictionary = sim.data.players[hero]
	sim.calendar_offset += float(sim.data.first_raid.due_at) - sim.calendar_time() + 0.1
	sim.advance(0.05)
	# On the trodden ground before the town hall no grass hides a raider on his knees.
	var middle := _here()
	var left := {"shieldman": Vector2(3.6, -0.6), "brute": Vector2(5.6, -0.9)}
	for id: String in sim.data.bandits.keys():
		var foe: Dictionary = sim.data.bandits[id]
		if foe.get("raid_id", "") != sim.data.first_raid.id:
			continue
		if not left.has(foe.variant):
			sim.data.bandits.erase(id)
			continue
		foe.merge({"x": middle.x + left[foe.variant].x, "y": middle.y + left[foe.variant].y}, true)
		left.erase(foe.variant)
		_foes.append(id)
	_check(left.is_empty(), "both raiders are here, without %s" % [left.keys()])
	player.x = middle.x
	player.y = middle.y
	view.snap_focus(middle)
	view.close_up(float(options.get("extent", "5.0")))
	_show(true)
	var wait := 1.2
	var calm := 0.0
	for _index in roundi(float(options.get("seconds", "30")) / STEP):
		player.health = maxf(float(player.health), 70.0)
		player.stamina = 100.0
		var target := _target()
		var foe: Dictionary = sim.data.bandits.get(target, {})
		if foe.is_empty():
			calm += STEP
			if calm > 3.0:
				break
			await _tick()
			continue
		var way: Vector2 = sim.position(foe) - _here()
		wait -= STEP
		# The film is about the shield, so the hero lets him turn and strikes only its front.
		var covered: bool = not sim.raid.Finishers.has_shield(foe) or sim.raid.Warriors.blocks(sim, target, foe, _here())
		if way.length() < 1.45 and wait <= 0.0 and covered:
			var result: String = sim.command(1, "attack", [way.normalized(), target])
			print("  %.1f s %s %s" % [_moment * STEP, foe.variant, result])
			# A moment to look at a raider who has just dropped to his knees.
			wait = 1.5 if result == "bandit_kneels" else (1.9 if result == "bandit_defeated" else 0.85)
		var near: bool = way.length() < 1.15
		await _tick(Vector2.ZERO if near or wait > 1.0 else way.normalized() * 0.6, false)

func _prepare_blows() -> void:
	_prepare_finish()

## Four raiders come one after another, and every one of them gets another last blow.
func _play_blows() -> void:
	var player: Dictionary = sim.data.players[hero]
	sim.calendar_offset += float(sim.data.first_raid.due_at) - sim.calendar_time() + 0.1
	sim.advance(0.05)
	# Before the rain.
	sim.calendar_offset -= float(options.get("earlier", "20"))
	var middle := _here()
	var waiting: Array[Dictionary] = []
	var kinds := ["enforcer", "brute", "enforcer", "brute"]
	# Away from the wall, where the sun is.
	middle += Vector2(float(options.get("right", "2.6")), float(options.get("down", "0.5")))
	var pattern := {}
	for id: String in sim.data.bandits.keys():
		var foe: Dictionary = sim.data.bandits[id]
		if foe.get("raid_id", "") != sim.data.first_raid.id:
			continue
		sim.data.bandits.erase(id)
		if waiting.size() < kinds.size():
			if pattern.is_empty():
				pattern = foe
			foe = pattern.duplicate(true)
			foe.merge({"variant": kinds[waiting.size()], "health": 1.0, "x": middle.x + (3.0 if waiting.is_empty() else 4.4), "y": middle.y - 0.8}, true)
			waiting.append({"id": id, "foe": foe})
	# One far away keeps the raid going between them.
	_spare = "spare"
	sim.data.bandits[_spare] = pattern.duplicate(true)
	sim.data.bandits[_spare].merge({"x": middle.x + 60.0, "y": middle.y + 60.0}, true)
	_check(waiting.size() == kinds.size(), "four raiders are here: %d" % waiting.size())
	player.x = middle.x
	player.y = middle.y
	view.snap_focus(middle)
	view.close_up(float(options.get("extent", "4.0")))
	_show(true)
	var wait := 0.5
	var calm := 0.0
	for _index in roundi(float(options.get("seconds", "40")) / STEP):
		player.health = 100.0
		player.stamina = 100.0
		var target := _target()
		# The next one comes when the view is wide again. The loot would cover the ground.
		if target.is_empty():
			sim.data.drops.clear()
			wait -= STEP
			if not waiting.is_empty() and wait <= 0.0:
				var next: Dictionary = waiting.pop_front()
				sim.data.bandits[next.id] = next.foe
				_foes.append(next.id)
			elif waiting.is_empty():
				calm += STEP
				if calm > 2.5:
					break
		target = _target()
		if target.is_empty():
			var back := middle - _here()
			await _tick(back.normalized() * 0.5 if back.length() > 0.3 and wait < 0.1 else Vector2.ZERO)
			continue
		var foe: Dictionary = sim.data.bandits[target]
		var way: Vector2 = sim.position(foe) - _here()
		wait -= STEP
		if way.length() < 1.5 and wait <= 0.0:
			var result: String = sim.command(1, "attack", [way.normalized(), target])
			wait = 1.0 if result == "bandit_kneels" else (1.5 if result == "bandit_defeated" else 0.5)
			print("  %.1f s %s %s %s" % [_moment * STEP, foe.variant, result, sim.intents[hero].get("finishing", {}).get("blow", "")])
			# In the game the close view rests between the raiders, here every blow is to be seen.
			view.finishers._quiet_until = 0.0
		# The hero waits for them on the open ground and makes only the last steps himself.
		var home := middle - _here()
		var step := Vector2.ZERO
		if way.length() < 2.4:
			step = way.normalized() * 0.5 if way.length() > 1.35 and not foe.has("kneels_until") else Vector2.ZERO
		elif home.length() > 0.3 and wait <= 0.4:
			step = home.normalized() * 0.5
		await _tick(step)

func _target() -> String:
	var best := ""
	# Nobody else joins the scene.
	for id: String in sim.data.bandits.keys():
		if sim.data.bandits[id].get("raid_id", "") == sim.data.first_raid.id and id not in _foes and id != _spare:
			sim.data.bandits.erase(id)
	for id in _foes:
		if sim.data.bandits.has(id) and (best.is_empty() \
				or _here().distance_to(sim.position(sim.data.bandits[id])) < _here().distance_to(sim.position(sim.data.bandits[best]))):
			best = id
	return best

func _tick(direction := Vector2.ZERO, sprint := false, block := false) -> void:
	sim.input_for(1, direction, sprint, block)
	sim.advance(STEP)
	_moment += 1
	if _moment % SNAPSHOT_FRAMES == 0:
		_show()
	var every := int(options.get("preview", "0"))
	if every > 0:
		root.disable_3d = _moment % every != 0 or _moment * STEP < float(options.get("from", "0"))
	await process_frame
	if every > 0 and not root.disable_3d:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(str(options.get("out", "user://")).path_join("film-%04d.jpg" % _moment), 0.9)
