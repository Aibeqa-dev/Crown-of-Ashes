extends "res://tests/two_games.gd"
## Two whole games side by side over ENet: the friends throw each other onto a wall, one carries the other, and both push raiders.
## Everything goes through the key and the network, as the players do it.
## godot --path . --fixed-fps 30 -s tests/friends_fun_view.gd -- --port=24741 [--out=/folder] [--only=135] [--part=wall|wounded|push] [--close] [--film] [--size=1280x760]   (needs a window)

const Foes = preload("res://tests/foe_fixture.gd")
const SnowMotion = preload("res://scripts/snow_motion_3d.gd")
const Teamwork = preload("res://scripts/teamwork.gd")

var middle := Vector2.ZERO

func _run() -> void:
	if not await _start("Веселье", "friends-fun-view", 24741):
		_finish()
		return
	middle = _meet(2.0)
	# Nobody from the camps comes into the picture unasked.
	for raider: Dictionary in sim.data.bandits.values():
		raider.merge({"x": middle.x + 400.0, "y": middle.y, "base_x": middle.x + 400.0, "base_y": middle.y}, true)
	if options.has("close"):
		for game in [host, guest]:
			game.client.view.close_up(5.0)
	for part: Array in [["wall", _look_at_wall], ["wounded", _look_at_wounded], ["push", _look_at_push]]:
		if options.get("part", part[0]) == part[0]:
			await part[1].call()
	_finish()

## The guest throws the host up, and the host the guest.
func _look_at_wall() -> void:
	var owner: String = sim.settlement_owner(host.client.own_id)
	for x in range(-2, 3):
		var id: String = sim.place_building(owner, "stone_fence", Vector2i(middle) + Vector2i(x, -1), {}, 0, host.client.own_id)
		sim.data.buildings[id].progress = 100.0
		sim.building_finished(sim.data.buildings[id])
	_place(host, middle + Vector2(-1.2, 0.0))
	_place(guest, middle)
	await _until(func() -> bool: return "Подкинуть" in host.client.hud.interaction_hint and "Подкинуть" in guest.client.hud.interaction_hint, "both read the hint")
	await _pass(20)
	print("  ", host.client.hud.interaction_hint.replace("\n", " | "))
	await _shoot("1-u-steny")
	for pair: Array in [[guest, host], [host, guest]]:
		var thrower: Dictionary = pair[0]
		var flyer: Dictionary = pair[1]
		var id: String = flyer.client.own_id
		_press(thrower)
		await _until(func() -> bool: return host.client.view._entities["players:" + id].has("fort_climb") and guest.client.view._entities["players:" + id].has("fort_climb"),
			"both see the flight")
		await _pass(6)
		await _shoot("2-letit" if thrower == host else "2-letit-hozyain")
		await _until(func() -> bool: return flyer.client.player_record().has("fort_stand"), "the friend is up there")
		await _pass(12)
		var high: Array = [host, guest].map(func(game: Dictionary) -> float:
			var body: Dictionary = game.client.view._entities["players:" + id]
			return body.node.position.y - game.client.view._ground(Vector2(body.node.position.x, body.node.position.z)).y)
		_check(high.min() > 1.2 and absf(high[0] - high[1]) < 0.15, "both see the friend on the wall: %s" % [high])
		_check("Спрыгнуть" in flyer.client.hud.interaction_hint, "the one above may jump down: " + flyer.client.hud.interaction_hint)
		await _shoot("3-na-stene" if thrower == host else "3-na-stene-hozyain")
		_press(flyer)
		await _until(func() -> bool: return not flyer.client.player_record().has("fort_stand") and not flyer.client.player_record().has("fort_climb"), "and jumps off")
		await _pass(20)
		_place(host, middle + Vector2(-1.2, 0.0))
		_place(guest, middle)
		await _pass(30)

func _look_at_wounded() -> void:
	middle += Vector2(0.0, 2.0)
	_place(host, middle + Vector2(-1.1, 0.0))
	_place(guest, middle)
	await _pass(25)
	for pair: Array in [[host, guest], [guest, host]]:
		var bearer: Dictionary = pair[0]
		var id: String = pair[1].client.own_id
		sim.damage_player(id, 500.0)
		await _until(func() -> bool: return "Взять на руки" in bearer.client.hud.interaction_hint, "the friend reads how to carry")
		await _pass(45)
		print("  ", bearer.client.hud.interaction_hint.replace("\n", " | "))
		_press(bearer)
		await _until(func() -> bool: return bearer.client.player_record().has("carrying") and pair[1].client.player_record().has("carried_by"), "both hear of it")
		await _pass(20)
		await _shoot("4-beryot" if bearer == host else "4-beryot-gost")
		# The keys of the players are not pressed here, so the server walks the hero.
		for step in 50:
			sim.data.players[bearer.client.own_id].x -= 0.05
			await _pass(1)
			if step == 30:
				await _shoot("5-neset" if bearer == host else "5-neset-gost")
		for game in [host, guest]:
			var top: Vector3 = game.client.view._entities["players:" + id].node.position
			var under: Vector3 = game.client.view._entities["players:" + bearer.client.own_id].node.position
			_check(Vector2(top.x, top.z).distance_to(Vector2(under.x, under.z)) < 0.3 and top.y - under.y > 0.5, "the body lies on the shoulders: %s" % [top - under])
		_check(pair[1].client.fallen_view.records[id].carried, "the wounded one reads that a friend carries them")
		_press(bearer)
		await _until(func() -> bool: return not bearer.client.player_record().has("carrying"), "the same key lays them down")
		await _pass(20)
		var body: Dictionary = bearer.client.view._entities["players:" + id]
		_check(body.node.position.y - bearer.client.view._ground(Vector2(body.node.position.x, body.node.position.z)).y < 0.2, "on the ground again")
		await _shoot("6-polozhil" if bearer == host else "6-polozhil-gost")
		bearer.client.interaction.gather()
		await _until(func() -> bool: return not sim.fallen.has(id), "and the other key helps them up")
		await _until(func() -> bool: return sim.clock > float(sim.intents[id].get("grace_until", 0.0)), "the shelter ends")
		middle.x = Sim.position(sim.data.players[bearer.client.own_id]).x
		_place(host, middle + Vector2(-1.1, 0.0))
		_place(guest, middle)
		await _pass(25)

## West of the heroes the camera sees the trench; to the east a house of the village hides it.
func _look_at_push() -> void:
	var ditch: Array[Vector2i] = []
	var edge := Vector2i(middle.round()) - Vector2i(2, 0)
	for y in range(-1, 2):
		for x in 2:
			ditch.append(edge + Vector2i(-x, y))
	for cell in ditch:
		sim.data.excavations[Sim.cell_key(cell)] = {"x": cell.x, "y": cell.y, "water": true}
	sim.world.set_trenches(ditch)
	sim.land_changed()
	_place(host, Vector2(edge) + Vector2(2.0, 1.0))
	_place(guest, Vector2(edge) + Vector2(2.0, 0.0))
	await _until(func() -> bool: return guest.client.world.is_trench(edge), "the guest knows the trench")
	await _pass(60)
	for game: Dictionary in [guest, host]:
		var lane := 0 if game == guest else 1
		_place(game, Vector2(edge) + Vector2(2.0, lane))
		var foe := Foes.post(sim, Vector2(edge) + Vector2(1.0, lane))
		sim.data.bandits[foe].merge({"variant": "", "max_health": 100.0}, true)
		await _until(func() -> bool: return "Толкнуть" in game.client.hud.interaction_hint, "the hint names the push")
		await _shoot("7-vrag-u-rva" if game == guest else "7-vrag-u-rva-hozyain")
		_press(game)
		await _until(func() -> bool: return sim.teamwork.is_thrown(foe), "the raider flies")
		await _pass(5)
		await _shoot("8-tolknul" if game == guest else "8-tolknul-hozyain")
		await _until(func() -> bool: return sim.sunk.has(foe), "into the water")
		await _pass(25)
		_check(guest.client.world.is_water(Vector2i(guest.client.point(guest.client.frame.bandits[foe]).round())), "the guest sees him in the trench")
		await _shoot("9-vo-rvu" if game == guest else "9-vo-rvu-hozyain")
		sim.data.bandits[foe].merge({"x": middle.x + 30.0, "y": middle.y}, true)
		sim.sunk.erase(foe)
		await _pass(80)

func _press(game: Dictionary) -> void:
	_check(game.client._play_key(game.client.settings.key("team")), "the key works")
