extends "res://tests/world_physics_smoke.gd"
## What the player sees of siege engines: the models, rolling wheels, blows, the flying stone, the wreck and the raid badge.

const Engines = preload("res://scripts/siege_engines.gd")
const Hud = preload("res://scripts/game_ui.gd")

func _run() -> void:
	await _open()
	for kind: String in Engines.KINDS:
		_check_engine(kind)
	await _open()
	_check_stone()
	await _open()
	_check_reduced()
	await _check_badge()
	if _passed:
		print("SIEGE_VIEW_OK models, wheels, blows, stone, wreck, reduced motion and badge")
	quit(0 if _passed else 1)

func _arrive(kind: String) -> Dictionary:
	frame.bandits[kind] = {"x": 3.0, "y": 0.0, "health": 200.0, "max_health": 200.0, "held_item": "", "variant": kind, "facing_x": 1.0, "facing_y": 0.0, "swing_until": 0.0}
	_sync()
	return view._entities["bandits:" + kind]

func _check_engine(kind: String) -> void:
	var entity := _arrive(kind)
	var engine: Node3D = entity.engine
	_check(entity.spec == kind and entity.nameplate.text == Engines.text(kind, "", "ru"), kind + " has a model and a name")
	_check(not engine.is_processing(), kind + " does not sink into the ground while it is whole")
	var axle: Node3D = engine._parts.AxleF
	var before := axle.basis
	for _index in 6:
		frame.bandits[kind].x += 0.15
		_sync()
		_advance(0.16)
	_check(entity.node.position.x > 3.3 and not axle.basis.is_equal_approx(before), kind + " rolls on its wheels")
	var part: Node3D = engine._parts.Log if kind == "ram" else engine._parts.Arm
	var rest := part.transform
	frame.bandits[kind].swing_until = frame.game_time + 0.5
	_sync()
	_advance(0.08)
	_check(not part.transform.is_equal_approx(rest), kind + " strikes")
	frame.bandits[kind].health = 100.0
	_sync()
	_advance(0.05)
	frame.bandits.erase(kind)
	frame.drops[kind + "_loot"] = {"x": 3.9, "y": 0.0, "item": "wood", "qty": 6, "group": kind}
	_sync()
	_check(is_instance_valid(engine) and engine.get_parent() == view and engine._wreck.size() >= 3, kind + " falls into parts")
	for _index in 600:
		engine._process(STEP)
	_check(engine.is_queued_for_deletion(), "the wreck of %s disappears" % kind)

func _check_stone() -> void:
	frame.raid = {"stones": [{"id": "s", "move": "stone", "at": frame.game_time + 2.2, "wind": 2.2, "radius": 1.5, "from": [9.0, 0.0], "spots": [[0.0, 0.0]]}]}
	_sync()
	_check(view._siege_stones.count() == 1 and view._boss_marks.count() == 1, "a stone from afar is seen with its mark")
	var stone: Node3D = view._siege_stones.get_child(0)
	view._siege_stones._process(1.0)
	_check(stone.position.y > 4.0 and stone.position.x < 6.0, "the stone flies high")
	view._siege_stones._process(1.2)
	_check(Vector2(stone.position.x, stone.position.z).length() < 0.3, "the stone comes down inside the mark")
	frame.raid = {}
	_sync()
	_check(view._siege_stones.count() == 0, "the stone is gone after the blow")

func _check_reduced() -> void:
	view.set_display_preferences("low", true, "E")
	_arrive("ram")
	frame.bandits.erase("ram")
	_sync()
	_check(not view._entities.has("bandits:ram"), "with reduced motion a broken engine just disappears")

func _check_badge() -> void:
	var hud := Hud.new()
	hud.setup("ru")
	root.add_child(hud)
	await process_frame
	hud._refresh_raid({"state": "active", "remaining": 5, "size": 9, "engines": [{"variant": "ram", "health": 50.0, "max_health": 200.0}]})
	_check(hud.raid_badge.visible and (Engines.text("ram", "", "ru") + " 25%") in hud.raid_count.text, "the badge tells the health of the ram: " + hud.raid_count.text)
	hud.queue_free()
