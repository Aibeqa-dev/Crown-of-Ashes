extends "res://tests/checks.gd"
## Pictures of the clips and pieces that end a fight, in the real world view with made-up snapshots.
## godot --path . --fixed-fps 60 -s tests/finishers_view.gd -- --out=/folder [--only=shield,kneel,above,side,spin,leap]   (needs a window)

const World = preload("res://scripts/world_system.gd")
const Scene = preload("res://World3D.tscn")
const FinishMotion = preload("res://scripts/finish_motion_3d.gd")
const STEP := 1.0 / 60.0

var view: Node3D
var frame := {}
var options := {"out": "user://"}
var middle := Vector2(6.0, -1.6)

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(options.out)
	seed(3)
	for scene: String in str(options.get("only", "shield,kneel,above,side,spin,leap")).split(","):
		await _open()
		if FinishMotion.BLOWS.has(scene):
			await _show_last(scene)
		else:
			await call("_show_" + scene)
	print("FINISHERS_VIEW_OK")
	quit()

func _open() -> void:
	if view != null:
		view.queue_free()
		await process_frame
	view = Scene.instantiate()
	root.add_child(view)
	view.setup(World.new(1848))
	view.set_process(false)
	view.motion.set_process(false)
	view.set_display_preferences("high", false, "E")
	view.snap_focus(middle)
	view.follow_player()
	view.close_up(float(options.get("extent", "3.0")))
	frame = {"game_time": 0.0, "calendar_time": 60.0, "players": {}, "npcs": {}, "bandits": {}, "animals": {}, "drops": {}}
	frame.players.hero = {"x": middle.x - 0.6, "y": middle.y + 0.4, "health": 100.0, "held_item": "war_axe", "appearance": {}, "facing_x": 0.83, "facing_y": -0.55}
	frame.bandits.foe = {"x": middle.x + 0.6, "y": middle.y - 0.4, "health": 90.0, "max_health": 90.0, "variant": "shieldman", "held_item": "stone_knife",
		"facing_x": -0.83, "facing_y": 0.55, "shield": 1.0}

func _show_shield() -> void:
	_sync()
	await _advance(0.5)
	await _shoot("shield-0")
	frame.bandits.foe.shield = 0.4
	_strike()
	await _film("shield-chip", [0.15, 0.5])
	frame.players.hero.swing = false
	_sync()
	frame.bandits.foe.merge({"shield": 0.0, "reels": true}, true)
	_strike()
	await _film("shield-split", [0.1, 0.15, 0.3, 1.5])

func _show_kneel() -> void:
	frame.bandits.foe.shield = 0.0
	_sync()
	await _advance(0.5)
	frame.bandits.foe.merge({"kneels": true, "health": 1.0}, true)
	_strike()
	await _film("kneel", [0.12, 0.14, 0.14, 0.2, 0.8])
	frame.bandits.foe.erase("kneels")
	frame.players.hero.swing = false
	_sync()
	await _film("rise", [0.25, 0.25, 0.5])

func _show_last(blow: String) -> void:
	frame.bandits.foe.merge({"kneels": true, "health": 1.0, "shield": 0.0}, true)
	_sync()
	await _advance(0.9)
	frame.slain = ["foe"]
	frame.bandits.clear()
	frame.players.hero.finishing = {"id": "foe", "at": frame.game_time, "grand": true, "blow": blow}
	_strike()
	var landing: float = FinishMotion.BLOWS[blow]
	await _film(blow, [0.15, landing * 0.5 - 0.09, landing * 0.5 - 0.11, 0.05, 0.12, 0.25])

func _strike() -> void:
	frame.players.hero.swing = true
	_sync()

func _film(id: String, waits: Array) -> void:
	for index in waits.size():
		await _advance(waits[index])
		await _shoot("%s-%d" % [id, index + 1])

func _sync() -> void:
	frame.game_time += 0.16
	view.set_snapshot(frame.duplicate(true), "hero")

# The world itself is not drawn between the pictures, because without a video card one frame takes seconds.
func _advance(seconds: float) -> void:
	root.disable_3d = true
	for _index in roundi(seconds / STEP):
		view._process(STEP)
		view.motion._process(STEP)
		await process_frame
	root.disable_3d = false

func _shoot(id: String) -> void:
	for _index in 2:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(str(options.out).path_join(id + ".jpg"), 0.92)
	print("  ", id)
