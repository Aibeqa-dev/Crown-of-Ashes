extends "res://tests/siege_views.gd"
## Draws the raiders with a trade: all three side by side, a shield between two heroes, an arrow over the fence and a thrown torch.
## godot --path . --resolution 960x540 --fixed-fps 20 -s tests/raid_warriors_views.gd -- --out=/some/folder [--only=portrait,hold,shield,arrow,torch] [--film]
## With --film every frame of a scene is saved as well.

const Warriors = preload("res://scripts/raid_warriors.gd")
const FPS := 20.0
const FRIEND_KEY := "cccccccccccccccccccccccccccccccccccccccccccccccc"
const SCENES := {"portrait": 2.4, "hold": 1.9, "shield": 2.8, "arrow": 4.6, "torch": 5.4}
const SECONDS := {"hold": 9.0, "shield": 4.0, "arrow": 4.5, "torch": 4.5}

var film := false
var friend := ""

func _run() -> void:
	var only := PackedStringArray(SCENES.keys())
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		elif argument.begins_with("--only="):
			only = argument.trim_prefix("--only=").split(",")
		elif argument == "--film":
			film = true
	if out.is_empty():
		printerr("RAID_WARRIORS_VIEWS_FAILED pass -- --out=folder")
		quit(1)
		return
	# A stronger raid than the one of the engines, with every kind in it.
	wave = 5
	DirAccess.make_dir_recursive_absolute(out)
	for id in only:
		_begin()
		friend = sim.login(2, FRIEND_KEY, "Лада")
		if view != null:
			view.queue_free()
			await process_frame
		view = load("res://World3D.tscn").instantiate()
		root.add_child(view)
		view.setup(sim.world)
		view.set_display_preferences("high", false, "E")
		await call("_" + id)
		print("view %s %.0f s" % [id, Time.get_ticks_msec() * 0.001])
	print("RAID_WARRIORS_VIEWS_OK ", out)
	quit(0)

func _portrait() -> void:
	_keep(Warriors.KINDS.keys())
	var spot := _meadow()
	var index := -1
	for kind: String in Warriors.KINDS:
		_put(_engine(kind), spot + Vector2(1.0, -1.0) * index * 0.9, Vector2(1.0, 1.0))
		index += 1
	for id: String in [hero, friend]:
		_put(sim.data.players[id], spot + Vector2(5.0, 5.0), Vector2.DOWN)
	await _look(spot, "portrait")
	await _save("portrait", 8)

## The shieldman alone: he turns around, walks, takes a blow on the shield and strikes.
func _hold() -> void:
	_keep(["shieldman"])
	var spot := _meadow()
	var foe := _engine("shieldman")
	for id: String in [hero, friend]:
		_put(sim.data.players[id], spot + Vector2(6.0, 6.0), Vector2.DOWN)
	_put(foe, spot, Vector2(1.0, 1.0))
	await _look(spot, "hold")
	var key: String = sim.data.bandits.find_key(foe)
	var base := _picture()
	var last := int(FPS * float(SECONDS.hold))
	for index in last:
		var seconds := index / FPS
		var frame := base.duplicate(true)
		frame.game_time = base.game_time + seconds
		var man: Dictionary = frame.bandits[key]
		# Four seconds on the spot, then a circle on foot, then he faces the camera and fights.
		var angle := PI * 0.25 + TAU * minf(seconds, 4.0) / 4.0
		var at := spot
		if seconds >= 4.0 and seconds < 7.0:
			angle += TAU * (seconds - 4.0) / 3.0
			at += (Vector2.from_angle(angle - PI * 0.5) - Vector2.from_angle(PI * 0.25 - PI * 0.5)) * 0.35
		_put(man, at, Vector2.from_angle(angle))
		if seconds > 7.4 and seconds < 7.8:
			man.blocked = true
		if seconds > 7.4:
			man.health = float(man.health) - 3.0
		if seconds > 8.1 and seconds < 8.5:
			man.swing_until = frame.game_time + 0.2
		view.set_snapshot(frame, "")
		var still: bool = index % 10 == 5
		RenderingServer.render_loop_enabled = film or still
		await process_frame
		if film or still:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(out.path_join("hold_%04d.jpg" % index), 0.93)
	RenderingServer.render_loop_enabled = true

## The first hero draws the shield, the second one strikes from behind.
func _shield() -> void:
	_keep(["shieldman"])
	var foe := _engine("shieldman")
	var spot := _meadow()
	_put(foe, spot, Vector2(1.0, 1.0))
	foe.health = 78.0
	var side := Vector2(1.0, 1.0).normalized()
	await _look(spot, "shield")
	await _play("shield", func(step: int) -> void:
		for id: String in [hero, friend]:
			var player: Dictionary = sim.data.players[id]
			player.health = player.max_health if player.has("max_health") else 100.0
			player.held_item = "stone_sword"
			_put(player, spot + side * (1.1 if id == hero else -1.1), side * (-1.0 if id == hero else 1.0))
		var at := step % 12
		if at == 3:
			_strike(hero, foe)
		elif at == 9 and step > 12:
			_strike(friend, foe))

func _strike(id: String, foe: Dictionary) -> void:
	sim.data.players[id].swing_until = sim.clock + 0.38
	var foe_id: String = sim.data.bandits.find_key(foe) if sim.data.bandits.find_key(foe) != null else ""
	if not foe_id.is_empty():
		sim.raid.hit(foe_id, 22.0, Sim.position(sim.data.players[id]), true)

func _arrow() -> void:
	_keep(["bowman"])
	var way := _across()
	_put(sim.data.players[hero], way[0], way[1] - way[0])
	_put(sim.data.players[friend], _middle(), Vector2.DOWN)
	_put(_engine("bowman"), way[1], way[0] - way[1])
	await _look((way[0] + way[1]) * 0.5, "arrow")
	await _play("arrow", func(step: int) -> void:
		if step > 30:
			# He has understood and steps aside.
			_put(sim.data.players[hero], way[0] + (way[1] - way[0]).normalized().orthogonal() * minf(1.6, (step - 30) * 0.3), way[1] - way[0]))

func _torch() -> void:
	_keep(["arsonist"])
	var way := _across()
	_put(sim.data.players[hero], way[0], way[1] - way[0])
	_put(sim.data.players[friend], _middle(), Vector2.DOWN)
	_put(_engine("arsonist"), way[1], way[0] - way[1])
	await _look(way[0].lerp(way[1], 0.35), "torch")
	await _play("torch", func(_step: int) -> void: pass)

## Runs the scene by the clock of the server and draws it. The still is taken in the middle of a flight or a block.
func _play(id: String, act: Callable) -> void:
	var owed := 0.0
	var step := 0
	var still := false
	for index in int(FPS * float(SECONDS[id])):
		owed += 1.0 / FPS
		while owed >= Rules.SIM_STEP:
			owed -= Rules.SIM_STEP
			step += 1
			act.call(step)
			sim.refresh_spatial()
			_step(1)
			view.set_snapshot(_picture(), "")
		var taken: bool = not still and _is_moment(id, step)
		RenderingServer.render_loop_enabled = film or taken
		await process_frame
		if film or taken:
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			if film:
				image.save_jpg(out.path_join("%s_%04d.jpg" % [id, index]), 0.93)
			if taken:
				still = true
				image.save_png(out.path_join(id + ".png"))
	RenderingServer.render_loop_enabled = true
	if not still:
		printerr("RAID_WARRIORS_VIEWS the moment of %s did not come" % id)

func _is_moment(id: String, step: int) -> bool:
	if id == "shield":
		return step == 16
	return sim.data.first_raid.get("missiles", []).any(func(missile: Dictionary) -> bool: return sim.clock > float(missile.at) - float(missile.flight) * 0.55)

func _look(spot: Vector2, id: String) -> void:
	sim.refresh_spatial()
	view._zoom = float(SCENES[id])
	view.camera.size = view._zoom
	view.snap_focus(spot)
	view.set_snapshot(_picture(), "")
	for _index in 4:
		await process_frame

func _save(id: String, frames: int) -> void:
	for _index in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(id + ".png"))

func _picture() -> Dictionary:
	var frame: Dictionary = sim.snapshot(hero)
	frame.calendar_time = Calendar.DAY_SECONDS * 2.0 + 12.0
	return frame.duplicate(true)

func _put(actor: Dictionary, spot: Vector2, facing: Vector2) -> void:
	actor.x = spot.x
	actor.y = spot.y
	actor.facing_x = facing.normalized().x
	actor.facing_y = facing.normalized().y

## Open ground outside of the village.
func _meadow() -> Vector2:
	for distance in range(10, 26):
		for step in 24:
			var spot := (_middle() + Vector2.from_angle(TAU * step / 24.0) * distance).round()
			var clear: bool = sim.data.bandits.values().all(func(bandit: Dictionary) -> bool: return bandit.get("raid_id", "") != "" or Sim.position(bandit).distance_to(spot) > 9.0)
			for x in range(-3, 4):
				for y in range(-3, 4):
					clear = clear and sim.can_move(spot + Vector2(x, y))
			if clear:
				return spot
	return _middle()

## A place inside the fence and one outside of it, with a clear flight over the fence between them.
func _across() -> Array[Vector2]:
	# The fence on the near side of the picture comes first.
	for side: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		for along: int in [2, -2, 3, -3, 4, -4, 1, -1]:
			var inside := _middle() + side * (REACH - 2) + side.orthogonal() * along
			var outside := inside + side * 5.0
			if sim.can_move(inside) and sim.can_move(outside) and Warriors.line(sim, outside, inside) == {"clear": true, "high": true}:
				return [inside, outside]
	return [_middle(), _middle()]

func _keep(kinds: Array) -> void:
	var kept := {}
	for id: String in sim.data.bandits.keys():
		var bandit: Dictionary = sim.data.bandits[id]
		if bandit.get("raid_id", "") == "":
			continue
		if bandit.variant in kinds and not kept.has(bandit.variant):
			kept[bandit.variant] = true
		else:
			sim.data.bandits.erase(id)
