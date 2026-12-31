extends "res://tests/two_games.gd"
## Two whole games side by side over ENet: both hear of an event, see its mark, reach it and share the outcome.
## godot --path . --fixed-fps 30 -s tests/map_events_view.gd -- --port=24741 [--only=trader] [--out=/folder] [--size=1280x760]   (needs a window)


func _run() -> void:
	if not await _start("События", "map-events-view", 24741):
		_finish()
		return
	Village.settle(sim, host.client.own_id, 0.0, {"bandage": 2})
	sim.calendar_offset = 30.0 - sim.clock
	_clear_screens(1.6)
	await _pass(20)
	for kind: String in ["caravan", "trader", "wolves"]:
		if options.get("only", kind) == kind:
			await call("_" + kind)
	_finish()

func _begin(kind: String) -> Dictionary:
	sim.data.map_events.active.clear()
	_check(sim.map_events.begin(kind), kind + " begins")
	var id: String = sim.data.map_events.active.keys()[0]
	await _until(func() -> bool: return guest.client.news.known_events.has(id) and host.client.news.known_events.has(id), "both hear of it")
	var notice: String = guest.client.hud.toast_label.text
	_check(not notice.is_empty() and not notice.contains("%"), "the guest reads: " + notice)
	_check(guest.client.hud.mini_map.events.has(id) and host.client.hud.mini_map.events.has(id), "it is on the small maps")
	return sim.data.map_events.active[id]

func _visit(event: Dictionary, away: Vector2) -> void:
	var place := Vector2(event.x, event.y)
	# Wild wolves of the neighbourhood would spoil the picture.
	for id: String in sim.data.animals.keys():
		if not id.begins_with("event_"):
			sim.wildlife.remove(id)
	for hero: Dictionary in sim.data.players.values():
		hero.health = 100.0
	_place(host, place + away)
	_place(guest, place + away + Vector2(1.2, 0.6))
	await _pass(45)

func _caravan() -> void:
	var event := await _begin("caravan")
	guest.client.toggle_panel("map")
	await _pass(30)
	var marks: Dictionary = guest.client.hud.main_map.events
	_check(marks.size() == 1 and marks.values()[0].title.begins_with("Караван с добычей · 7:"), "the big map tells how long it waits")
	await _shoot("map")
	guest.client.toggle_panel("")
	await _visit(event, Vector2(0.4, 6.0))
	await _shoot("caravan-guarded")
	for guard: String in sim.data.rescue_camps[event.camp].guards.duplicate():
		sim.rescue.hit(guard, 999.0, Vector2.ZERO, true)
	await _visit(event, Vector2(0.0, 1.1))
	var target: Dictionary = guest.client.interaction._interaction_target()
	_check(target.get("action") == "open_chest", "the guest is offered the chest")
	guest.client.interaction.gather()
	await _until(func() -> bool: return sim.data.rescue_camps[event.camp].chest.opened, "the guest opens it")
	await _pass(40)
	await _shoot("caravan-open")

func _trader() -> void:
	var event := await _begin("trader")
	await _visit(event, Vector2(0.0, 1.2))
	for game in [host, guest]:
		game.client.view.zoom_by(2.2)
	await _pass(20)
	_check(guest.client.interaction._interaction_target().get("action") == "tend", "the guest is offered to help")
	await _shoot("trader-hurt")
	guest.client.interaction.gather()
	await _until(func() -> bool: return guest.client.hud.toast_label.text.contains("бинт"), "without a bandage the guest learns what to bring")
	host.client.interaction.gather()
	await _until(func() -> bool: return event.get("result") == "won", "the host helps")
	await _until(func() -> bool: return guest.client.news.known_events.values().has("won"), "the guest hears of it")
	await _pass(60)
	await _shoot("trader-saved")

func _wolves() -> void:
	var event := await _begin("wolves")
	await _visit(event, Vector2(0.0, 7.0))
	_check(guest.client.frame.animals.keys().any(func(id: String) -> bool: return id.begins_with("event_")), "the guest sees the pack")
	await _shoot("wolves")
	for wolf: String in event.pack.duplicate():
		sim.wildlife.hit(wolf, 999.0, Vector2.ZERO)
	await _until(func() -> bool: return guest.client.hud.toast_label.text.contains("перебита"), "the guest hears that the pack is beaten")
