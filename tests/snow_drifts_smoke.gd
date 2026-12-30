extends SceneTree

const Sim = preload("res://scripts/simulation.gd")
const Drifts = preload("res://scripts/snow_drifts.gd")
const Calendar = preload("res://scripts/game_calendar.gd")
const Scene = preload("res://World3D.tscn")
const SnowMotion = preload("res://scripts/snow_motion_3d.gd")
const Services = preload("res://scripts/settlement_services.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const STEP := 0.05
const SNOWY := Calendar.YEAR_SECONDS - Calendar.SEASON_SECONDS + 350.0
const CLEAR := 38.0

var sim: Sim
var id: String
var player: Dictionary
var drift: Dictionary
var view: Node3D
var _passed := true

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	sim = Sim.new()
	_check(sim.open(1848, "user://snow-drifts-smoke-%d.json" % Time.get_ticks_usec()).is_empty(), "A fresh world opens")
	id = sim.login(1, "drift-check", "Путник")
	player = sim.data.players[id]
	_set_phase(SNOWY)
	_check_places()
	if drift.is_empty():
		_check(false, "No drift near the start")
	else:
		_check_crossing()
		_check_edge()
		_check_melting()
		_check_cold()
		_check_resident()
		_check_enemy()
		_check_view("high", false)
		_check_enemy_view()
		_check_view("low", true)
	if _passed:
		print("SNOW_DRIFTS_OK random places, wading, fall, crawl, rise, busy hands, melting, clips, furrows, cold, residents and enemies")
	quit(0 if _passed else 1)

func _check_places() -> void:
	var area := Rect2(Sim.position(player), Vector2.ZERO).grow(24.0)
	sim.drifts.select_day(sim.calendar_time())
	var today := sim.drifts.around(area)
	_check(today.size() > 6 and today.size() < 45, "A walk meets some drifts: %d" % today.size())
	for candidate in today:
		if drift.is_empty() and Drifts.is_clear(candidate, sim.footprint) and candidate.center.distance_to(Sim.position(player)) > 4.0:
			drift = candidate
		for cell: Vector2i in candidate.cells:
			_check(sim.world.is_walkable(cell), "Drifts lie on dry open ground")
	var twin := Drifts.new()
	twin.setup(sim.world)
	twin.select_day(sim.calendar_time())
	_check(twin.around(area) == today, "The server and a client place the same drifts")
	twin.select_day(sim.calendar_time() + Calendar.DAY_SECONDS)
	_check(twin.around(area) != today, "The next snowfall leaves other drifts")
	if drift.is_empty():
		return
	var center: Vector2 = drift.center
	_check(sim.drifts.depth_at(center, sim.calendar_time(), {}) >= Drifts.LOW_PEAK * 0.7, "The middle is knee-deep")
	_check(sim.drifts.depth_at(center, sim.calendar_time(), {drift.cells[0]: "house"}) == 0.0, "Snow is cleared near buildings")
	_check(sim.drifts.depth_at(center, CLEAR, {}) == 0.0, "No drifts without snow")

func _check_crossing() -> void:
	_place(Vector2(-3.4, 0.0))
	var stages: Array[String] = []
	var slowest := INF
	for step in 400:
		var before := Sim.position(player)
		_walk(Vector2.RIGHT, true)
		var stage := _stage()
		var pace := Sim.position(player).distance_to(before) / STEP
		if stages.is_empty() or stages[-1] != stage:
			stages.append(stage)
		match stage:
			Drifts.WADE:
				slowest = minf(slowest, pace)
				_check(not sim.intents[id].running, "Nobody runs in deep snow")
			Drifts.FALL, Drifts.RISE:
				_check(pace < 0.01, "A fallen person stays in place")
			Drifts.CRAWL:
				_check(pace <= Drifts.CRAWL_SPEED + 0.01, "Crawling is slow")
				sim.intents[id].erase("attack")
				_check(sim.command(1, "attack", [Vector2.RIGHT]) == "in_snow", "Hands are busy while crawling")
		if stages.size() > 1 and stage.is_empty() and stages.has(Drifts.RISE):
			break
	_check(stages == ["", Drifts.WADE, Drifts.FALL, Drifts.CRAWL, Drifts.RISE, ""], "The stages follow each other: %s" % [stages])
	_check(slowest < 1.3, "Deep snow slows the walk: %.2f" % slowest)
	_check(sim.command(1, "attack", [Vector2.RIGHT]) != "in_snow", "Hands are free again")

func _check_edge() -> void:
	_place(Vector2.ZERO)
	for step in 80:
		_walk(Vector2.ZERO, false)
	_check(_stage() == Drifts.WADE, "Standing in a drift does not bring anyone down")

func _check_melting() -> void:
	_fall()
	_set_phase(CLEAR)
	for step in 30:
		_walk(Vector2.ZERO, false)
	_check(_stage().is_empty(), "People get up when the snow melts")
	_set_phase(SNOWY)

func _check_cold() -> void:
	_check(Calendar.is_night(sim.calendar_time()), "It snows at night")
	var lost: Array[float] = []
	for offset: Vector2 in [Vector2(0.0, 9.0), Vector2.ZERO]:
		_place(offset)
		_walk(Vector2.ZERO, false)
		_check(_stage() == ("" if lost.is_empty() else Drifts.WADE), "One place is clear, the other is a drift")
		player.warmth = 60.0
		Services.advance(sim, 1.0)
		lost.append(60.0 - float(player.warmth))
	_check(lost[0] > 0.0 and is_equal_approx(lost[1], lost[0] * 2.0), "A drift is twice as cold: %s" % [lost])

func _check_resident() -> void:
	_place(Vector2(0.0, 9.0))
	var center := Vector2i(drift.center.round())
	sim.data.npcs.snow_resident = {"name": "Мира", "owner": sim.settlement_owner(id), "x": center.x - 4.0, "y": float(center.y), "health": 100.0, "state": "idle", "carried": 0}
	_check(sim.worker_system.send_to("snow_resident", center + Vector2i(4, 0)), "A resident finds a way through the drift")
	var npc: Dictionary = sim.data.npcs.snow_resident
	var seen: Array[String] = []
	for step in 900:
		var before := Sim.position(npc)
		_walk(Vector2.ZERO, false)
		var stage := sim.snow_stage("snow_resident")
		if seen.is_empty() or seen[-1] != stage:
			seen.append(stage)
		if stage in [Drifts.FALL, Drifts.RISE]:
			_check(Sim.position(npc) == before, "A fallen resident stays in place")
		if npc.arrived:
			break
	_check(npc.arrived and seen.slice(0, 6) == ["", Drifts.WADE, Drifts.FALL, Drifts.CRAWL, Drifts.RISE, ""], "A resident crawls through the drift: %s" % [seen])
	sim.data.npcs.erase("snow_resident")
	_walk(Vector2.ZERO, false)
	_check(not sim.snowbound.has("snow_resident"), "Nobody who left is remembered")

# The enemy comes for a player who stands on the other side of the drift.
func _raise_enemy() -> Dictionary:
	_place(Vector2(1.0, 0.0))
	sim.data.captives.clear()
	sim.data.rescue_camps.clear()
	sim.data.bandits.clear()
	sim.data.rescue_camps.snow_camp = {"x": drift.center.x, "y": drift.center.y, "guards": ["snow_enemy"], "captives": [], "loot_pending": {}}
	sim.data.bandits.snow_enemy = {"camp_id": "snow_camp", "variant": "sentry", "x": drift.center.x - 3.6, "y": drift.center.y, "base_x": drift.center.x,
		"base_y": drift.center.y, "health": 500.0, "max_health": 500.0, "held_item": "stone_knife", "state": "waiting", "attack_at": 0.0, "swing_until": 0.0}
	return sim.data.bandits.snow_enemy

func _check_enemy() -> void:
	var enemy := _raise_enemy()
	var hurt := false
	for step in 400:
		# A step away keeps the player out of reach until the enemy has fallen.
		if not sim.is_prone("snow_enemy"):
			player.x = maxf(drift.center.x + 1.0, enemy.x + 2.5)
		else:
			player.x = enemy.x + 0.9
			player.y = enemy.y
		_walk(Vector2.ZERO, false)
		if player.health < 100.0:
			_check(sim.snow_stage("snow_enemy") == Drifts.CRAWL, "An enemy strikes only after the fall")
			hurt = true
	_check(hurt, "An enemy strikes from the ground")
	_check(sim.snow_stage("snow_enemy") == Drifts.CRAWL, "An enemy who fights stays down")
	player.x = drift.center.x + 20.0
	enemy.base_x = enemy.x
	enemy.base_y = enemy.y
	for step in 80:
		_walk(Vector2.ZERO, false)
	_check(sim.snow_stage("snow_enemy") == Drifts.WADE, "A lonely enemy gets up: %s" % sim.snow_stage("snow_enemy"))

func _check_enemy_view() -> void:
	view = Scene.instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_process(false)
	view.set_display_preferences("high", false, "E")
	view.snap_focus(drift.center)
	var enemy := _raise_enemy()
	var clips := {}
	for step in 260:
		player.x = enemy.x + (0.9 if sim.is_prone("snow_enemy") else 2.5)
		player.y = enemy.y
		_walk(Vector2.ZERO, false)
		_show()
		if not view._entities.has("bandits:snow_enemy"):
			continue
		var actor: Dictionary = view._entities["bandits:snow_enemy"]
		actor.animation.advance(STEP)
		clips[actor.animation.current_animation] = true
		if actor.animation.current_animation == SnowMotion.STRIKE:
			_check(not Avatar.held_node(actor.visual).shown.is_empty(), "The enemy strikes with a weapon")
	for clip in [SnowMotion.WADE, SnowMotion.FALL, SnowMotion.STRIKE]:
		_check(clips.has(clip), "An enemy shows %s: %s" % [clip, clips.keys()])
	view.free()
	sim.data.bandits.clear()
	sim.data.rescue_camps.clear()

func _check_view(quality: String, reduced: bool) -> void:
	view = Scene.instantiate()
	root.add_child(view)
	view.setup(sim.world)
	view.set_process(false)
	view.set_display_preferences(quality, reduced, "E")
	_place(Vector2(-3.4, 0.0))
	view.snap_focus(drift.center)
	var clips := {}
	var lowest := INF
	for step in 400:
		_walk(Vector2.RIGHT, false)
		_show()
		var actor: Dictionary = view._entities["players:" + id]
		clips[actor.animation.current_animation] = true
		var rig: Skeleton3D = actor.visual.find_children("*", "Skeleton3D", true, false)[0]
		if _stage() == Drifts.CRAWL and actor.animation.current_animation == SnowMotion.CRAWL:
			var head := rig.to_global(rig.get_bone_global_pose(rig.find_bone("Head")).origin)
			lowest = minf(lowest, head.y - actor.node.position.y)
			_check(actor.held_item.is_empty() or actor.visual.get_meta(&"world_avatar_item", "") == "", "Hands are empty while crawling")
		if _stage().is_empty() and clips.has(SnowMotion.RISE):
			break
	for step in 40:
		_walk(Vector2.ZERO, false)
		_show()
	for clip in [SnowMotion.WADE, SnowMotion.FALL, SnowMotion.CRAWL, SnowMotion.RISE]:
		_check(clips.has(clip), "%s is shown with %s effects" % [clip, quality])
	if quality == "high":
		_check_grip()
		_check_skirt()
	var visual: Node3D = view._entities["players:" + id].visual
	_check(lowest < 0.62, "A crawling person lies on the snow: %.2f" % lowest)
	_check(absf(visual.rotation.x) < 0.02 and absf(visual.position.y) < 0.02, "The person stands straight again")
	var drifts: Node3D = view.motion.drifts
	_check(drifts.count() > 0, "Drifts are drawn")
	var pressed := 0
	for mark: Vector4 in drifts._furrow:
		pressed += int(mark.w > 0.0)
	_check(pressed > 8, "People leave a furrow")
	_check(view.motion.drifts.DRIFT_SHADER.code.contains("furrow[%d]" % drifts.FURROW_POINTS), "The furrow fits the shader")
	_set_phase(CLEAR)
	_walk(Vector2.ZERO, false)
	_show()
	_check(drifts.count() == 0, "Drifts melt with the snow")
	_set_phase(SNOWY)
	view.free()

# A planted hand must stay on its place in the snow while the body crawls over it.
func _check_grip() -> void:
	var actor: Dictionary = view._entities["players:" + id]
	var animation: AnimationPlayer = actor.animation
	var rig: Skeleton3D = actor.visual.find_children("*", "Skeleton3D", true, false)[0]
	animation.play(SnowMotion.CRAWL, 0.0)
	for side: String in ["L", "R"]:
		var start := 0.0 if side == "R" else 0.5
		var places: Array[Vector3] = []
		for step in 9:
			var phase := start + 0.05 + 0.05 * step
			animation.seek(fposmod(phase, 1.0) * SnowMotion.CRAWL_SECONDS, true)
			var hand := rig.get_bone_global_pose(rig.find_bone("Palm" + side)).origin
			hand.z += Drifts.CRAWL_SPEED * phase * SnowMotion.CRAWL_SECONDS / SnowMotion.RIG_SCALE
			places.append(hand)
		for place in places:
			_check(place.distance_to(places[0]) < 0.05, "Hand %s slides over the snow by %.3f" % [side, place.distance_to(places[0])])
			_check(place.y < 0.08, "Hand %s presses into the snow" % side)

# The middle of a thigh and the knee must stay behind the skirt, however far the leg is bent.
func _check_skirt() -> void:
	var actor: Dictionary = view._entities["players:" + id]
	var animation: AnimationPlayer = actor.animation
	var rig: Skeleton3D = actor.visual.find_children("*", "Skeleton3D", true, false)[0]
	for clip: StringName in [SnowMotion.WADE, SnowMotion.FALL, SnowMotion.CRAWL, SnowMotion.REST, SnowMotion.STRIKE, SnowMotion.RISE]:
		var worst := 0.0
		animation.play(clip, 0.0)
		for step in 20:
			animation.seek(animation.get_animation(clip).length * step / 20.0, true)
			var from_body := rig.get_bone_global_pose(rig.find_bone("Pelvis")).affine_inverse()
			for side: String in ["L", "R"]:
				var hip := from_body * rig.get_bone_global_pose(rig.find_bone("Thigh" + side)).origin
				var knee := from_body * rig.get_bone_global_pose(rig.find_bone("Shin" + side)).origin
				for share: float in [0.4, 0.6, 0.8, 1.0]:
					for chain in 8:
						var out := Vector3(sin(TAU * chain / 8.0), 0.0, cos(TAU * chain / 8.0))
						var top := from_body * rig.get_bone_global_pose(rig.find_bone("Skirt%da" % chain))
						var middle := from_body * rig.get_bone_global_pose(rig.find_bone("Skirt%db" % chain))
						var place := hip.lerp(knee, share) - top.origin
						var far := place.length()
						if absf(place.dot(Vector3(out.z, 0.0, -out.x))) > 0.06 or far > 0.3:
							continue
						var upper := top.origin.distance_to(middle.origin)
						var cloth := (middle.origin - top.origin) * minf(far / upper, 1.0) - middle.basis.y * maxf(far - upper, 0.0)
						worst = maxf(worst, atan2(place.dot(out), -place.y) - atan2(cloth.dot(out), -cloth.y))
		_check(worst < 0.1, "The leg goes through the skirt in %s by %.2f rad" % [clip, worst])

func _show() -> void:
	sim.refresh_spatial()
	view.set_snapshot(sim.snapshot(id).duplicate(true), id)
	view._entities["players:" + id].animation.advance(STEP)
	view._process(STEP)

func _fall() -> void:
	_place(Vector2(-1.2, 0.0))
	for step in 120:
		_walk(Vector2.RIGHT, false)
		if _stage() == Drifts.CRAWL:
			return
	_check(false, "The player falls")

func _place(offset: Vector2) -> void:
	_set_phase(SNOWY)
	player.x = drift.center.x + offset.x
	player.y = drift.center.y + offset.y
	sim.intents[id].erase("snow")

func _walk(direction: Vector2, sprint: bool) -> void:
	player.stamina = 100.0
	player.health = 100.0
	sim.input_for(1, direction, sprint, false)
	sim.advance(STEP)

func _stage() -> String:
	return sim.intents[id].snow.stage

func _set_phase(phase: float) -> void:
	var day := floori(phase / Calendar.DAY_SECONDS)
	sim.calendar_offset = phase + Calendar.weather_shift(day, sim.weather_seed()) - sim.clock

func _check(condition: bool, message: String) -> void:
	if not condition:
		if _passed:
			printerr("SNOW_DRIFTS_FAILED " + message)
		_passed = false
