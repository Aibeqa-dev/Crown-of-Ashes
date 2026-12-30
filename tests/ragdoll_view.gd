extends SceneTree
## Pictures of loose falls in the real world view: animals, raiders and a wounded hero who rolls over and crawls on.
## godot --path . --fixed-fps 60 -s tests/ragdoll_view.gd -- --out=/folder [--only=animals|raiders|hero] [--quality=high]   (needs a window)

const World = preload("res://scripts/world_system.gd")
const Scene = preload("res://World3D.tscn")
const STEP := 1.0 / 60.0
const KINDS := ["pig", "chicken", "wolf", "deer", "bear"]
const RAIDERS := ["", "shieldman", "archer", "leader", ""]

var view: Node3D
var frame := {}
var options := {"out": "user://", "quality": "high"}
# A meadow in this world.
var middle := Vector2(6.0, -1.6)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(options.out)
	seed(3)
	for scene: String in str(options.get("only", "animals,raiders,hero")).split(","):
		await _open()
		await call("_show_" + scene)
	print("RAGDOLL_VIEW_OK")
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
	view.set_display_preferences(options.quality, false, "E")
	view.snap_focus(middle)
	view.zoom_by(float(options.get("zoom", "4.5")))
	frame = {"game_time": 0.0, "calendar_time": 60.0, "players": {}, "npcs": {}, "bandits": {}, "animals": {}, "drops": {}}

func _show_animals() -> void:
	for index in KINDS.size():
		frame.animals[KINDS[index]] = {"x": middle.x + (index - 2) * 1.6, "y": middle.y, "species": KINDS[index], "hp": 40.0}
	frame.players.hero = {"x": middle.x, "y": middle.y + 2.0, "health": 100.0, "held_item": "iron_sword", "appearance": {}}
	_sync()
	await _advance(0.5)
	await _shoot("animals-0")
	frame.slain = KINDS.duplicate()
	frame.animals.clear()
	_sync()
	await _film("animals", [0.25, 0.3, 0.45, 2.0])

func _show_raiders() -> void:
	for index in RAIDERS.size():
		frame.bandits["b%d" % index] = {"x": middle.x + (index - 2) * 1.3, "y": middle.y, "health": 60.0, "variant": RAIDERS[index], "held_item": "stone_knife", "facing_y": 1.0}
		frame.players["h%d" % index] = {"x": middle.x + (index - 2) * 1.3, "y": middle.y + 1.0, "health": 100.0, "held_item": "iron_sword", "appearance": {}, "facing_y": -1.0}
	_sync()
	await _advance(0.5)
	await _shoot("raiders-0")
	frame.slain = frame.bandits.keys()
	frame.bandits.clear()
	for id: String in frame.players:
		frame.players[id].swing = true
	_sync()
	await _film("raiders", [0.25, 0.3, 0.45, 2.0])

func _show_hero() -> void:
	for index in 3:
		frame.players["h%d" % index] = {"x": middle.x + (index - 1) * 1.7, "y": middle.y, "health": 100.0, "held_item": "", "appearance": {"gender": index % 2}}
	_sync()
	await _advance(0.5)
	await _shoot("hero-0")
	for index in 3:
		frame.bandits["b%d" % index] = {"x": middle.x + (index - 1) * 1.7 + [0.0, 1.0, 0.0][index], "y": middle.y + [1.0, 0.0, -1.0][index], "health": 60.0, "held_item": "stone_knife",
			"facing_x": [0.0, -1.0, 0.0][index], "facing_y": [-1.0, 0.0, 1.0][index]}
	_sync()
	await _advance(0.2)
	for index in 3:
		frame.players["h%d" % index].merge({"health": 0.0, "snow": "fall", "fallen": {"left": 20.0, "lifted": 0.0, "helped": false}}, true)
		frame.bandits["b%d" % index].swing_until = frame.game_time + 0.5
	_sync()
	await _film("hero", [0.2, 0.3, 0.4, 0.44])
	for index in 3:
		frame.players["h%d" % index].snow = "crawl"
	_sync()
	await _film("hero-crawl", [0.15, 0.2, 0.25, 0.8])

func _film(id: String, waits: Array) -> void:
	for index in waits.size():
		await _advance(waits[index])
		await _shoot("%s-%d" % [id, index + 1])

func _sync() -> void:
	frame.game_time += 0.16
	view.set_snapshot(frame.duplicate(true), "h1" if frame.players.has("h1") else "hero")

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
