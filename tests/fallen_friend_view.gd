extends "res://tests/two_games.gd"
## Two whole games side by side over ENet: one hero falls, the other helps, then time runs out for the second fall.
## godot --path . --fixed-fps 30 -s tests/fallen_friend_view.gd -- --port=24731 [--out=/folder] [--only=135] [--film] [--size=1280x760]   (needs a window)

const SnowMotion = preload("res://scripts/snow_motion_3d.gd")
const Fallen = preload("res://scripts/fallen_heroes.gd")

func _run() -> void:
	if not await _start("Подъём", "fallen-view", 24731):
		_finish()
		return
	var middle := _meet(2.0)
	await _pass(40)
	await _shoot("0-ryadom")

	var id: String = guest.client.own_id
	sim.damage_player(id, 500.0)
	await _until(func() -> bool: return guest.client.news._is_down() and host.client.frame.get("fallen", {}).has(id), "both games learn of the fall")
	_check(guest.client.fallen_view.visible and guest.client.fallen_view.is_down(), "the fallen player sees the countdown")
	_check(not guest.client.death_screen.visible, "and no death screen")
	await _pass(75)
	var lying: Dictionary = host.client.view._entities["players:" + id]
	_check(lying.prone and lying.animation.current_animation == SnowMotion.REST, "the friend sees a lying hero: %s" % lying.animation.current_animation)
	_check(host.client.interaction._interaction_target() == {"action": "lift", "id": id} and "Ярослав" in host.client.hud.interaction_hint, "and a hint: " + host.client.hud.interaction_hint)
	await _shoot("1-upal")

	_place(host, middle + Vector2(-26.0, 0.0))
	await _pass(20)
	_check(host.client.fallen_view.visible, "the mark stays when the friend is far away")
	await _shoot("2-daleko")
	_place(host, middle + Vector2(-1.1, 0.0))
	await _pass(20)

	host.client.interaction.gather()
	await _until(func() -> bool: return host.client.player_record().has("lifting"), "the same key starts to help")
	await _pass(35)
	var helper: Dictionary = host.client.view._entities["players:" + host.client.own_id]
	_check(helper.animation.current_animation == SnowMotion.TEND, "the helper kneels: %s" % helper.animation.current_animation)
	_check(guest.client.frame.fallen[id].helped, "the fallen player sees that help has come")
	await _shoot("3-podnimaet")
	await _until(func() -> bool: return not guest.client.news._is_down(), "the hero gets up")
	_check(float(guest.client.player_record().health) > 0.0 and int(guest.client.player_record().respawns) == 0, "alive and in the same place")
	await _pass(8)
	await _shoot("4-vstal")
	await _pass(60)
	lying = host.client.view._entities["players:" + id]
	_check(not guest.client.fallen_view.visible and not lying.prone, "the countdown is gone and the hero stands")

	await _until(func() -> bool: return sim.clock > float(sim.intents[id].get("grace_until", 0.0)), "the shelter ends")
	sim.damage_player(id, 500.0)
	await _pass(60)
	sim.fallen._lying[id].left = 0.2
	await _until(func() -> bool: return guest.client.death_screen.visible, "without help the death screen comes")
	_check(not guest.client.fallen_view.visible, "instead of the countdown")
	await _pass(10)
	await _shoot("5-ne-uspeli")
	_finish()
