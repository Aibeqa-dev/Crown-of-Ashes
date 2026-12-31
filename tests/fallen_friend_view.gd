extends "res://tests/two_games.gd"
## Two whole games side by side over ENet: one hero falls, the other helps, then time runs out for the second fall.
## godot --path . --fixed-fps 30 -s tests/fallen_friend_view.gd -- --port=24731 [--out=/folder] [--only=135] [--film] [--size=1280x760]   (needs a window)

const SnowMotion = preload("res://scripts/snow_motion_3d.gd")
const Fallen = preload("res://scripts/fallen_heroes.gd")
const GameOver = preload("res://scripts/game_over.gd")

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
	await _pass(75)
	var place: Vector2 = guest.client.player_position()
	lying = host.client.view._entities["players:" + id]
	_check(sim.fallen.is_dead(id) and place.distance_to(middle) < 3.0 and guest.client.camera_anchor == place and lying.prone, "the body and the camera stay there")
	_check(not host.client.fallen_view.visible, "the friend is not called for help any more")
	await _shoot("5-ne-uspeli")
	await _return()
	_check(guest.client.camera_anchor == guest.client.player_position() and guest.client.player_position().distance_to(place) > 1.0, "the camera comes along")
	await _pass(20)
	_check(not guest.client.death_screen.visible, "and the words are gone")
	await _shoot("6-v-derevne")

	var deep := _deep_water(middle)
	if deep.is_finite():
		await _until(func() -> bool: return sim.clock > float(sim.intents[id].get("grace_until", 0.0)), "the shelter ends")
		_place(guest, deep)
		await _pass(40)
		sim.damage_player(id, 500.0)
		await _until(func() -> bool: return guest.client.death_screen.is_open, "in deep water nobody can help")
		await _pass(75)
		var body: Dictionary = guest.client.view._entities["players:" + id]
		_check(body.animation.current_animation == SnowMotion.REST and not body.swim_pose, "the body lies in the water: %s" % body.animation.current_animation)
		await _shoot("7-v-vode")
		GameOver.declare_victory(sim, {"owner": sim.settlement_owner(id), "wave": 15})
		await _until(func() -> bool: return guest.client.game_over_screen.visible, "the village wins meanwhile")
		_check(not guest.client.death_screen.visible, "the results take the place of the death screen")
		guest.client.news._play_on()
		await _until(func() -> bool: return guest.client.death_screen.is_open and not guest.client.game_over_screen.visible, "and the button comes back after them")
		await _return()
	_finish()

## Presses the button with the mouse.
func _return() -> void:
	var button: Button = guest.client.death_screen.return_button
	await _until(func() -> bool: return not button.disabled, "the button wakes up")
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = button.get_global_rect().get_center()
		click.global_position = click.position
		guest.window.push_input(click, true)
	await _until(func() -> bool: return float(guest.client.player_record().health) > 0.0 and not guest.client.death_screen.is_open, "the hero is back in the village")

func _deep_water(from: Vector2) -> Vector2:
	for ring in range(4, 60):
		for turn in 48:
			var cell := Vector2i((from + Vector2.from_angle(TAU * turn / 48.0) * ring).round())
			if sim.is_swimming({"x": cell.x, "y": cell.y}):
				return Vector2(cell)
	return Vector2.INF
