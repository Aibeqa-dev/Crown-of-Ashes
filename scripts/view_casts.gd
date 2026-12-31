extends RefCounted
## Shots, blows and leaps of a raid, its wrecks and its ladders.

const Motion = preload("res://scripts/asset_motion_3d.gd")
const WallLadder = preload("res://scripts/fort_ladder_path.gd")
const Rampart = preload("res://scripts/rampart_mesh_3d.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const SiegeEngine = preload("res://scripts/siege_engine_3d.gd")
const RaidEquipment = preload("res://scripts/raid_equipment_3d.gd")

var _raid_ladders := {}
var _view: Node3D

func _init(view: Node3D) -> void:
	_view = view

# The engine breaks into its parts. One that was left behind out of sight just disappears.
func _wreck_engine(entity: Dictionary) -> void:
	if not entity.has("dying") or _view._reduced_motion:
		return
	var engine: SiegeEngine = entity.engine
	var place: Transform3D = engine.global_transform
	engine.get_parent().remove_child(engine)
	_view.add_child(engine)
	engine.global_transform = place
	engine.collapse(_view._ground)
	for step in 4 if _view._quality == "low" else 12:
		var out := Vector2.from_angle(TAU * step / 12.0)
		_view.motion.ground_fx.puff(&"dust", place.origin + Vector3(out.x * 0.4, 0.15, out.y * 0.4), 2, Color("8f8068c0"), 0.2, Vector3(out.x, 0.5, out.y))

func _spin(entity: Dictionary) -> void:
	var visual: Node3D = entity.visual
	if _view._reduced_motion or entity.has("spin"):
		return
	entity.spin = true
	var turn := visual.create_tween()
	turn.tween_property(visual, "rotation:y", TAU, 0.42).from(0.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	turn.tween_callback(func() -> void:
		visual.rotation.y = 0.0
		entity.erase("spin"))

# A leader winds up in step with the mark on the ground, even for a player who has just come into view.
func _play_cast(entity: Dictionary, data: Dictionary, now: float) -> void:
	var cast: Dictionary = data.get("cast", {})
	var at := float(cast.get("at", 0.0))
	if cast.is_empty() or float(entity.get("cast_at", -1.0)) == at:
		return
	entity.cast_at = at
	var animation: AnimationPlayer = entity.animation
	if not is_instance_valid(animation):
		return
	animation.speed_scale = 1.0
	if Motion.play(animation, Bosses.CAST_CLIPS.get(cast.move, &"Attack"), false, 0.1, 1.0, true):
		animation.seek(clampf(float(cast.wind) - (at - now), 0.0, float(cast.wind)), true)

func _play_bear(entity: Dictionary, data: Dictionary, now: float) -> void:
	var state := str(data.get("state", ""))
	if state == "rise" and entity.get("bear_state", "") != "rise" and is_instance_valid(entity.animation):
		entity.animation.speed_scale = 1.0
		Motion.play(entity.animation, &"Howl", false, 0.15, 1.0, true)
	entity.bear_state = state
	_play_cast(entity, data, now)

func _observe_casts(snapshot: Dictionary) -> void:
	var casts := {}
	for id: String in snapshot.get("animals", {}):
		if snapshot.animals[id].has("cast") and _view._entities.has("animals:" + id):
			casts[id] = snapshot.animals[id].cast
	for id: String in snapshot.get("bandits", {}):
		var bandit: Dictionary = snapshot.bandits[id]
		if bandit.has("cast") and _view._entities.has("bandits:" + id):
			casts[id] = bandit.cast
		var entity: Dictionary = _view._entities.get("bandits:" + id, {})
		if entity.is_empty():
			continue
		var ladder: Dictionary = snapshot.get("raid", {}).get("ladders", {}).get(bandit.get("climb_wall", ""), {})
		if ladder.is_empty():
			entity.erase("raid_climb")
		else:
			entity.raid_climb = {
				"from": Vector2(float(ladder.x), float(ladder.y)), "to": Vector2(float(ladder.in_x), float(ladder.in_y)),
				"phase": clampf(1.0 - (float(bandit.climb_until) - float(snapshot.get("game_time", 0.0))) / 1.6, 0.0, 1.0),
			}
		var angry := bool(bandit.get("frenzy", false))
		if angry and _view._quality != "low" and not _view._reduced_motion:
			_view.motion.ground_fx.puff(&"leaf", entity.node.position + Vector3.UP * 0.5, 1, Color("ff5a2c"), 0.2)
		if angry != entity.get("angry", false) and is_instance_valid(entity.nameplate):
			entity.angry = angry
			entity.nameplate.modulate = Color("ff4b35") if angry else (_view.BOSS_NAME if _view._is_named(entity.spec) else Color("f69c83"))
	_view.raid_mist = bool(snapshot.get("raid", {}).get("mist", false))
	_observe_ladders(snapshot.get("raid", {}).get("ladders", {}))
	# Stones are known to everybody, even when their catapult is too far away to be seen.
	var stones: Array = snapshot.get("raid", {}).get("stones", [])
	for stone: Dictionary in stones:
		casts[str(stone.id)] = stone
	_view._siege_stones.observe(stones, float(snapshot.get("game_time", 0.0)))
	var missiles: Array = snapshot.get("raid", {}).get("missiles", [])
	_view._missiles.observe(missiles, float(snapshot.get("game_time", 0.0)))
	for missile: Dictionary in missiles:
		if missile.kind == "bolt":
			var ballista: Dictionary = _view._entities.get("buildings:" + str(missile.id).get_slice("@", 0), {})
			var direction := Vector2(missile.to[0] - missile.from[0], missile.to[1] - missile.from[1])
			if is_instance_valid(ballista.get("mounted_ballista")):
				ballista.mounted_ballista.shoot(str(missile.id), direction)
			elif ballista.get("spec", "") == "ballista":
				ballista.visual.shoot(str(missile.id), direction)
	_view._shrines.observe(snapshot.get("shrines", {}), snapshot.get("camps", {}), _view.fog.is_explored, _view.fog.is_visible)
	_view._boss_marks.observe(casts, float(snapshot.get("game_time", 0.0)))

func _observe_ladders(ladders: Dictionary) -> void:
	var visible_ladders := {}
	for wall: String in ladders:
		var ladder: Dictionary = ladders[wall]
		var at := Vector2(float(ladder.x), float(ladder.y))
		if not _view.fog.is_visible(Vector2i(at.round())) or at.distance_squared_to(_view._camera_center) > float((_view._radius + 4) * (_view._radius + 4)):
			continue
		visible_ladders[wall] = true
		if _raid_ladders.has(wall):
			continue
		var stand := Node3D.new()
		var end := Vector2(float(ladder.in_x), float(ladder.in_y))
		var rise: float = _view._deck_y((at + end) * 0.5, _view.FENCE_HEIGHT + Rampart.PARAPET) - _view._ground(at).y
		var reach := 1.0 - WallLadder.HALF_WIDTH
		var rungs := RaidEquipment.ladder(Vector2(reach, rise).length())
		stand.add_child(rungs)
		rungs.rotation.x = -atan2(reach, rise)
		_view.add_child(stand)
		stand.position = _view._ground(at)
		stand.look_at(stand.position + Vector3(end.x - at.x, 0.0, end.y - at.y))
		_raid_ladders[wall] = stand
	for wall: String in _raid_ladders.keys():
		if not visible_ladders.has(wall):
			_raid_ladders[wall].queue_free()
			_raid_ladders.erase(wall)
