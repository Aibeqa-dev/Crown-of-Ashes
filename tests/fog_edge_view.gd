extends SceneTree
## Pictures of the dark edge of the known land: a fresh world, a few steps and the way back.
## godot --path . --resolution 960x540 -s tests/fog_edge_view.gd -- --out=/folder [--quality=high]   (needs a window)

const Sim = preload("res://scripts/simulation.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const Village = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const TOKEN := "cccccccccccccccccccccccccccccccccccccccccccccccc"

var _sim: Sim
var _hero: String
var _view: Node3D
var _out := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var quality := "high"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			DirAccess.make_dir_recursive_absolute(_out)
		elif argument.begins_with("--quality="):
			quality = argument.trim_prefix("--quality=")
	_sim = Sim.new()
	_sim.open(Worlds.SEED, "user://fog-edge-%d.json" % Time.get_ticks_usec())
	_hero = _sim.login(1, TOKEN, "Мирон")
	Village.settle(_sim, _hero, 0.0, {"log": 6})
	_view = load("res://World3D.tscn").instantiate()
	root.add_child(_view)
	_view.setup(_sim.world)
	_view.set_display_preferences(quality, false, "E")
	Overhaul.apply(_view)
	_view.zoom_by(0.1)
	var home := Sim.position(_sim.data.players[_hero])
	print("home ", home)
	await _stand(home)
	await _shoot("1-start")
	for step in 3:
		await _stand(home + Vector2(step + 1, 0))
		await _shoot("2-step-%d" % step)
	# Far from home the first circle stays known, but nobody watches it.
	await _stand(home + Vector2(34, 8))
	await _shoot("3-far")
	_view.snap_focus(home + Vector2(14, 4))
	await _shoot("4-between")
	print("FOG_EDGE_VIEW_OK")
	quit(0)

func _stand(place: Vector2) -> void:
	_sim.data.players[_hero].merge({"x": place.x, "y": place.y}, true)
	_sim.refresh_spatial()
	_view.set_snapshot(_sim.snapshot(_hero), _hero)
	_view.snap_focus(place)
	await create_timer(0.5).timeout

func _shoot(id: String) -> void:
	for _index in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_out.path_join(id + ".jpg"), 0.92)
