extends "res://tests/two_games.gd"
## Two whole games over ENet: the village wins, both players get the results, and one of them plays on.
## godot --path . --fixed-fps 30 -s tests/victory_view.gd -- --port=24752 [--out=/folder] [--size=1280x760] [--language=en]

const NAMES := ["Мирон", "Савва", "Лада"]

func _run() -> void:
	if not await _start("Победа", "victory-view", 24752):
		_finish()
		return
	if options.has("language"):
		guest.client.language = options.language
	Village.settle(sim, host.client.own_id, 0.0, {"log": 6})
	var owner: String = sim.settlement_owner(host.client.own_id)
	sim.data.raids_repelled[owner] = 15
	sim.data.td_records = {owner: {"wave": 15, "days": 30, "kills": 412, "bosses": 21, "best_kills": 74, "best_bosses": 4}}
	sim.data.chronicle.deeds = {
		host.client.own_id: {"kills": 163, "built": 18, "walls": 54, "saved": 7, "fell": 3},
		guest.client.own_id: {"kills": 121, "built": 25, "walls": 12, "saved": 9, "fell": 5},
		sim.Chronicle.VILLAGE: {"kills": 128, "built": 6, "walls": 31}}
	for name: String in NAMES:
		sim.Chronicle.lose(sim, name)
	sim.calendar_offset = 29.8 * Sim.GAME_DAY_SECONDS - sim.clock
	var raid: Dictionary = sim.data.first_raid
	raid.merge({"state": "completed", "repelled": true, "scenario": "final", "owner": owner, "wave": 15, "serial": 15, "day": 30, "completed_at": sim.clock}, true)
	await _pass(10)
	host.client.toggle_panel("build")
	_check(_screens().all(func(screen: Control) -> bool: return not screen.visible), "nobody sees the end yet")
	await _until(func() -> bool: return _screens().all(func(screen: Control) -> bool: return screen.visible), "both see the victory")
	await _pass(10)
	for game: Dictionary in [host, guest]:
		var client: Node = game.client
		_check(client.panel.is_empty() and client._modal_open() and int(client.frame.victory.kills) == 412, "nothing else is open")
		var button: Button = client.game_over_screen.menu_button
		_check(Rect2(Vector2.ZERO, Vector2(extent)).encloses(button.get_global_rect()), "everything fits: %s" % button.get_global_rect())
	await _until(func() -> bool: return not guest.client.game_over_screen.play_on_button.disabled, "the buttons wait a moment")
	await _shoot("1-victory")
	await _click(guest.client.game_over_screen.play_on_button, guest)
	await _until(func() -> bool: return not guest.client.game_over_screen.visible, "the guest plays on")
	await _until(func() -> bool: return host.client.news.others_play_on, "the host hears of it")
	_check(host.client.game_over_screen.visible and not host.client.frame.has("victory"), "and still reads the results")
	await _click(host.client.game_over_screen.play_on_button, host)
	_check(not host.client.game_over_screen.visible and not host.client._modal_open(), "until the host comes back as well")
	sim.ruins._damage_building(sim.altar_id(owner), 1.0e6)
	await _until(func() -> bool: return _screens().all(func(screen: Control) -> bool: return screen.visible and not screen.play_on_button.visible), "a later defeat ends the game")
	await _pass(10)
	await _shoot("2-defeat")
	_finish()

func _screens() -> Array:
	return [host.client.game_over_screen, guest.client.game_over_screen]

# A click goes the whole way, as the player makes it.
func _click(button: Button, game: Dictionary) -> void:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = button.get_global_rect().get_center()
		click.global_position = click.position
		game.window.push_input(click, true)
	await _pass(1)
