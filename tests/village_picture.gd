extends "res://tests/checks_aloud.gd"
## A ready village drawn by the view alone, without a client, for the checks that look at one thing in it.

const Sim = preload("res://scripts/simulation.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Village = preload("res://tests/winter_worlds.gd")
const Worlds = preload("res://tests/boss_worlds.gd")
const Overhaul = preload("res://GraphicsOverhaul/graphics_overhaul.gd")
const TOKEN := "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

var sim: Sim
var view: Node3D
var hero: String
var options := {}

func _open_village(file: String) -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	sim = Sim.new()
	sim.open(Worlds.SEED, "user://%s-%d.json" % [file, Time.get_ticks_usec()])
	hero = sim.login(1, TOKEN, "Мирон")
	Village.settle(sim, hero, 0.0, {"log": 6})
	view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_display_preferences(options.get("quality", "high"), false, "E")
	Overhaul.apply(view)

func _shoot(id: String) -> void:
	if not options.has("out"):
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(options.out)
	root.get_texture().get_image().save_png(str(options.out).path_join(id + ".png"))

func _calendar(second: float) -> void:
	sim.calendar_offset = second - sim.clock

func _open_ground() -> Vector2:
	var middle := Vector2i(sim.position(sim.data.settlements.values()[0]).round())
	for ring in range(4, 20):
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				var free := true
				for down in range(-3, 4):
					for right in range(-3, 4):
						var cell := middle + Vector2i(x + right, y + down)
						free = free and sim.can_move(Vector2(cell)) and sim._obstacle_radius(cell) <= 0.0 and not sim.footprint.has(cell)
				if free:
					return Vector2(middle + Vector2i(x, y))
	return Vector2(middle)
