extends "res://tests/two_games.gd"
## Two whole games side by side over ENet: one hero finishes a raider and sees it close, the friend keeps the whole field in view.
## godot --path . --fixed-fps 30 -s tests/finishers_network_smoke.gd -- --port=24751 [--out=/folder] [--only=12] [--size=960x600]   (needs a window)

const FinishMotion = preload("res://scripts/finish_motion_3d.gd")
const Foes = preload("res://tests/foe_fixture.gd")

var middle := Vector2.ZERO
var foe := ""

func _run() -> void:
	if not await _start("Добивание", "finishers-network", 24751):
		_finish()
		return
	middle = _meet(2.0)
	_place(host, middle + Vector2(-1.0, 0.0))
	_place(guest, middle + Vector2(-0.6, 2.0))
	_add_raider()
	await _until(func() -> bool: return _sees(host) and _sees(guest), "both see the raider")
	await _pass(30)
	var wide: Dictionary = {"host": host.client.view.camera.size, "guest": guest.client.view.camera.size}
	await _strike("bandit_kneels")
	await _until(func() -> bool: return _clip(guest) == FinishMotion.KNEEL and _clip(host) == FinishMotion.KNEEL, "both see him on his knees")
	_check(absf(host.client.view.camera.size - wide.host) < 0.01, "the view stays wide while he kneels")
	await _shoot("1-na-kolenyah")

	var guest_at: Vector2 = guest.client.view._camera_center
	await _strike("bandit_defeated")
	var least := {"host": INF, "guest": INF}
	var strayed := 0.0
	var struck := false
	var shown := false
	var began: float = host.client.view.finishers._clock
	while host.client.view.finishers._clock < began + 2.5:
		await _pass(1)
		least.host = minf(least.host, host.client.view.camera.size)
		least.guest = minf(least.guest, guest.client.view.camera.size)
		strayed = maxf(strayed, guest_at.distance_to(guest.client.view._camera_center))
		var hero: Dictionary = guest.client.view._entities["players:" + host.client.own_id]
		struck = struck or hero.animation.current_animation == FinishMotion.STRIKES[sim.intents[host.client.own_id].finishing.blow]
		if not shown and host.client.view.finishers._clock > began + 0.55:
			shown = true
			await _shoot("2-posledniy-udar")
	_check(least.host < 2.6, "the one who strikes sees it close: %.1f" % least.host)
	_check(absf(least.guest - wide.guest) < 0.01 and strayed < 0.01, "the view of the friend does not move: %.2f, %.3f" % [least.guest, strayed])
	_check(struck, "but the friend sees the same blow")
	_check(absf(host.client.view.camera.size - wide.host) < 0.05, "the view comes back: %.1f" % host.client.view.camera.size)

	# Whoever does not like it turns it off.
	host.client.settings.values.finisher_camera = false
	var prefs: Dictionary = host.client.settings.values
	host.client.view.set_display_preferences(prefs.effects, prefs.reduce_motion, "E", prefs)
	_add_raider()
	await _until(func() -> bool: return _sees(host), "another raider")
	host.client.view.finishers._quiet_until = 0.0
	await _until(func() -> bool: return absf(host.client.view.camera.size - wide.host) < 0.01, "the view is wide again")
	await _strike("bandit_kneels")
	await _until(func() -> bool: return _clip(host) == FinishMotion.KNEEL, "he kneels again")
	await _strike("bandit_defeated")
	least.host = INF
	began = host.client.view.finishers._clock
	while host.client.view.finishers._clock < began + 1.5:
		await _pass(1)
		least.host = minf(least.host, host.client.view.camera.size)
	_check(absf(least.host - wide.host) < 0.05, "with the setting off the view stays: %.1f" % least.host)
	_finish()

## A guard of a far camp who stands here quietly.
func _add_raider() -> void:
	foe = Foes.post(sim, middle, 1.0)
	sim.data.bandits[foe].variant = "enforcer"

func _strike(expected: String) -> void:
	sim.data.bandits[foe].merge({"x": middle.x, "y": middle.y}, true)
	_place(host, middle + Vector2(-1.0, 0.0))
	sim.data.players[host.client.own_id].stamina = 100.0
	var result: String = sim.attack_bandit(sim.data.players[host.client.own_id], foe, Vector2.RIGHT, "iron_sword")
	sim.intents[host.client.own_id].swing_until = sim.clock + 0.38
	_check(result == expected, "%s: %s" % [expected, result])

func _sees(game: Dictionary) -> bool:
	return game.client.view._entities.has("bandits:" + foe)

func _clip(game: Dictionary) -> StringName:
	return game.client.view._entities["bandits:" + foe].animation.current_animation if _sees(game) else &""
