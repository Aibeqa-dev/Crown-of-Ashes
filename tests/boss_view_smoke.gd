extends "res://tests/world_physics_smoke.gd"
## What the player sees of a raid leader: the figure, the circle on the ground, the wind-up and the health bar.

const Bosses = preload("res://scripts/raid_bosses.gd")
const Hud = preload("res://scripts/game_ui.gd")

func _run() -> void:
	await _open()
	_check_figures()
	for kind: String in Bosses.BOSSES:
		await _open()
		_check_move(kind)
	await _open()
	_check_cut_short()
	await _check_health_bar()
	if _passed:
		print("BOSS_VIEW_OK figures, marks, wind-ups, cancelled moves and health bars")
	quit(0 if _passed else 1)

func _arrive(kind: String) -> Dictionary:
	frame.bandits[kind] = {"x": 2.0, "y": 1.0, "health": 200.0, "held_item": Bosses.BOSSES[kind].weapon, "variant": kind, "facing_x": -1.0}
	_sync()
	return view._entities["bandits:" + kind]

func _check_figures() -> void:
	for kind: String in Bosses.BOSSES:
		var entity := _arrive(kind)
		_check(entity.spec == kind and entity.nameplate.text == Bosses.title(kind, "ru"), kind + " has an own body and name")
		var clips: AnimationPlayer = entity.animation
		_check(clips.has_animation(Bosses.CAST_CLIPS[Bosses.BOSSES[kind].move]), kind + " knows the move")
	_check(view._entities["bandits:thief"].spec == "rival", "a common barbarian keeps the usual body")

func _check_move(kind: String) -> void:
	var boss: Dictionary = Bosses.BOSSES[kind]
	var entity := _arrive(kind)
	var land: float = frame.game_time + 0.16 + float(boss.wind)
	frame.bandits[kind].cast = {"move": boss.move, "at": land, "wind": boss.wind, "radius": boss.radius, "spots": [[2.0, 1.0]]}
	_sync()
	_check(view._boss_marks.count() == 1, kind + " marks the ground")
	var clip: StringName = Bosses.CAST_CLIPS[boss.move]
	_check(entity.animation.current_animation == clip, "%s winds up with %s, plays %s" % [kind, clip, entity.animation.current_animation])
	frame.bandits[kind].health -= 10.0
	_sync()
	_check(entity.animation.current_animation == clip, kind + " does not flinch while winding up")
	while frame.game_time < land - 0.1:
		_sync()
	frame.bandits[kind].erase("cast")
	_sync()
	for _index in 90:
		view._boss_marks._process(STEP)
	_check(view._boss_marks.count() == 0, kind + " leaves no mark behind")

func _check_cut_short() -> void:
	var landed := [0]
	view._boss_marks.shaken = func(_strength: float, _at: Vector2) -> void: landed[0] += 1
	_arrive("boss_gundar")
	frame.bandits.boss_gundar.cast = {"move": "slam", "at": frame.game_time + 1.36, "wind": 1.2, "radius": 2.5, "spots": [[2.0, 1.0]]}
	_sync()
	frame.bandits.erase("boss_gundar")
	_sync()
	_check(landed[0] == 0, "the blow of a fallen leader never lands")

func _check_health_bar() -> void:
	var hud := Hud.new()
	hud.setup("ru")
	root.add_child(hud)
	await process_frame
	hud._refresh_bosses({"state": "active", "bosses": [{"variant": "boss_ulf", "health": 60.0, "max_health": 180.0}]})
	_check(hud.boss_plates[0].plate.visible and not hud.boss_plates[1].plate.visible, "one leader has one bar")
	_check(is_equal_approx(hud.boss_plates[0].health.value, 60.0) and Bosses.title("boss_ulf", "ru") in hud.boss_plates[0].title.text, "the bar shows name and health")
	hud._refresh_bosses({"state": "repelled", "bosses": []})
	_check(not hud.boss_plates[0].plate.visible, "the bar leaves with the raid")
	hud.queue_free()
