extends Node3D
## Shows the end of a fight hand to hand: cracks and pieces of a shield, a raider on his knees, the last blow of a hero
## and the close view of it. The server decides everything, see finishers.gd. The close view is only for the hero who strikes.

const Motion = preload("res://scripts/asset_motion_3d.gd")
const FinishMotion = preload("res://scripts/finish_motion_3d.gd")
const Shards = preload("res://scripts/shield_shards_3d.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")

const CRACKED_BELOW := 0.5
const CRACKED := "raid_shield_cracked"
## Seconds of the close view: how fast it comes, when it starts to leave and when it is over.
const CLOSE_IN := 0.24
const CLOSE_HOLD := 0.95
const CLOSE_END := 1.45
const CLOSE_EXTENT := 2.1
## In a fight the close view hides the other raiders, so it does not come after every blow.
const CLOSE_PAUSE := 8.0
## A hero who walks away or is hurt wants to see the field again.
const CLOSE_LEASH := 0.5
const STRIKE_BOUND := 0.6
## How far the hero has to stand from the raider for the blade to land on him, and the longest steps back and ahead.
const BLADE_REACH := 0.80
const STEP_BACK := -0.30
const STEP_AHEAD := 0.65
const LOOT_WAIT := 1.0
const MARK_RANGE := 7.0
const MARK_COLOR := Color("ffd05a")
const SPLINTERS := Color("a58a6670")

var language := "ru"
## The player may turn the close view off.
var close_view := true

var _view: Node3D
var _reduced := false
var _low := false
var _close := {}
var _quiet_until := 0.0
var _clock := 0.0
var _extent := 0.0
# Blades that are still on their way down: seconds left, where they land and whether the player strikes.
var _blows: Array[Array] = []
var _dying := {}

func setup(view: Node3D) -> void:
	name = "Finishers"
	_view = view

func preferences(low: bool, reduced: bool, close: bool) -> void:
	_low = low
	_reduced = reduced
	close_view = close
	if reduced or not close:
		end_close()

# -- what the snapshots tell ------------------------------------------------------

## Before the fallen leave the picture: the raider waits on his knees until the blade comes down.
func observe(frame: Dictionary, entities: Dictionary, own_id: String) -> void:
	_dying.clear()
	for id: String in frame.get("players", {}):
		var data: Dictionary = frame.players[id]
		var hero: Dictionary = entities.get("players:" + id, {})
		if hero.is_empty():
			continue
		var finishing: Dictionary = data.get("finishing", {})
		if finishing.is_empty() or float(finishing.at) == float(hero.get("finished_at", -1.0)):
			continue
		hero.finished_at = float(finishing.at)
		var victim: Dictionary = entities.get("bandits:" + str(finishing.id), {})
		if victim.is_empty() or not victim.has("dying"):
			continue
		var way: Vector2 = Vector2(victim.target) - Vector2(hero.target)
		victim.blow = {"push": way.normalized(), "delay": FinishMotion.BLOW, "strength": 1.3}
		_view.sounds.late[str(finishing.id)] = FinishMotion.BLOW
		_dying[str(finishing.id)] = true
		hero.finish_way = way
		hero.finish_now = true
		if not _reduced:
			_land(Vector2(victim.target))
			_blows.append([FinishMotion.BLOW, victim.node.position, id == own_id])
		if id == own_id:
			_look_close(hero, Vector2(victim.target), bool(finishing.get("grand", false)))

## Seconds until the raider of this loot has fallen, when the last snapshot has told of it. Until then it would hide him.
func blade_wait(raider: String) -> float:
	return LOOT_WAIT if _dying.has(raider) and not _reduced else 0.0

func _land(at: Vector2) -> void:
	_view.sounds.play_at("swing-heavy", at, -1.0, _view.sounds.FIGHT, 0.20)
	_view.sounds.play_at("sword", at, -2.0, _view.sounds.FIGHT, FinishMotion.BLOW)
	_view.sounds.play_at("hit", at, 2.0, _view.sounds.FIGHT, FinishMotion.BLOW, 0.82)

## What the record of a raider says about the shield and the knees.
func update_raider(entity: Dictionary, data: Dictionary, spawned: bool) -> void:
	if data.has("shield"):
		_update_shield(entity, float(data.shield), spawned)
	var kneels: bool = data.get("kneels", false)
	if kneels != bool(entity.get("kneels", false)):
		entity.kneels = kneels
		entity.knee_age = INF if spawned else 0.0
		if kneels and not spawned and not _reduced:
			_view.motion.ground_fx.puff(&"dust", entity.node.position + Vector3.UP * 0.05, 8, Color("8c7c58a0"), 0.25)
	var reels: bool = data.get("reels", false)
	if reels and not entity.get("reels", false) and not spawned and not _reduced:
		entity.shielded = false
		_view.motion.play_hit(entity)
	entity.reels = reels
	_mark(entity)

func _update_shield(entity: Dictionary, share: float, spawned: bool) -> void:
	var stage := 2 if share <= 0.0 else (1 if share < CRACKED_BELOW else 0)
	var before := int(entity.get("shield_stage", 0))
	if stage == before:
		return
	entity.shield_stage = stage
	var held := Avatar.held_node(entity.visual)
	var seen := not spawned and not _reduced
	if seen:
		_break_off(entity, held, stage, before)
	if held != null:
		held.change_offhand("" if stage == 2 else CRACKED)
	if stage == 2:
		entity.guard = false
		if entity.get("body_motion") != null:
			entity.body_motion.guarding = false

func _break_off(entity: Dictionary, held: Node3D, stage: int, before: int) -> void:
	var node: Node3D = entity.node
	var place := Vector2(node.position.x, node.position.z)
	var at := node.transform * Transform3D(Basis.from_scale(Vector3.ONE * 0.55), Vector3(0.0, 0.55, 0.28))
	if held != null and held.guard_node() != null and held.is_inside_tree():
		at = held.guard_node().global_transform
	# The pieces fly to both sides and back over the raider, away from the blow.
	var push := -node.basis.z * 0.5
	var land := func(point: Vector3) -> void:
		if not _low:
			_view.motion.ground_fx.puff(&"dust", point, 2, Color("8c7c58a0"), 0.08)
	if before == 0:
		Shards.scatter(self, at, push, true, _view._ground, land)
	if stage == 2:
		Shards.scatter(self, at, push, false, _view._ground, land)
	if not _low:
		_view.motion.ground_fx.puff(&"dust", at.origin, 5 if stage == 2 else 3, SPLINTERS, 0.22, Vector3.UP * 0.2)
	_view.sounds.play_at("shield-block", place, 2.0, _view.sounds.FIGHT, 0.0, 0.85)
	_view.sounds.play_at("gate-break" if stage == 2 else "wood-chop", place, 0.0 if stage == 2 else -2.0, _view.sounds.FIGHT, 0.0, 1.55 if stage == 2 else 0.9)
	if stage == 2:
		_view._shake(0.35, place)

func _mark(entity: Dictionary) -> void:
	var mark: Label3D = entity.get("finish_mark")
	if not entity.get("kneels", false):
		if is_instance_valid(mark):
			mark.queue_free()
		entity.erase("finish_mark")
		return
	if not is_instance_valid(mark):
		mark = _view._label("", MARK_COLOR, 34)
		mark.no_depth_test = true
		mark.outline_size = 10
		entity.node.add_child(mark)
		entity.finish_mark = mark
	mark.text = "Finish him!" if language == "en" else "Добить!"

# -- poses ------------------------------------------------------------------------

## Returns true while the clip of a raider on his knees or of a hero at the last blow is on.
func pose(entity: Dictionary, moving: bool, delta: float, blend: float) -> bool:
	var animation: AnimationPlayer = entity.animation
	if entity.has("finish_now"):
		entity.erase("finish_now")
		_view.motion.aim(entity, entity.finish_way)
		entity.finish_step = clampf(Vector2(entity.finish_way).length() - BLADE_REACH, STEP_BACK, STEP_AHEAD)
		animation.speed_scale = 1.0
		return Motion.play(animation, FinishMotion.STRIKE, false, 0.05, 1.0, true)
	if animation.current_animation == FinishMotion.STRIKE and animation.is_playing():
		# The hero may walk on as soon as the blade is down.
		if animation.current_animation_position < STRIKE_BOUND or not moving:
			_step_closer(entity, animation.current_animation_position)
			return true
	_step_closer(entity, FinishMotion.STRIKE_SECONDS)
	if not entity.has("knee_age"):
		return false
	entity.knee_age += delta
	var mark: Label3D = entity.get("finish_mark")
	if is_instance_valid(mark):
		mark.pixel_size = _view.camera.size * 0.00068
		mark.position.y = 0.98 + 0.03 * sin(_clock * 5.0)
		mark.visible = entity.node.position.distance_squared_to(_hero_at()) < MARK_RANGE * MARK_RANGE
	animation.speed_scale = 1.0
	if entity.kneels:
		if float(entity.knee_age) < FinishMotion.DROP_SECONDS and not _reduced:
			return Motion.play(animation, FinishMotion.DROP, false, 0.05)
		return Motion.play(animation, FinishMotion.KNEEL, true, minf(blend, 0.12))
	if float(entity.knee_age) < FinishMotion.RISE_SECONDS and not _reduced:
		return Motion.play(animation, FinishMotion.RISE, false, 0.10)
	entity.erase("knee_age")
	return false

# Only the picture of the hero steps up to the raider and back. The place on the server stays.
func _step_closer(entity: Dictionary, at: float) -> void:
	if not entity.has("finish_step"):
		return
	var share := smoothstep(0.12, FinishMotion.BLOW, at) * (1.0 - smoothstep(0.72, FinishMotion.STRIKE_SECONDS, at))
	entity.visual.position.z = entity.stagger.y + float(entity.finish_step) * share
	if at >= FinishMotion.STRIKE_SECONDS:
		entity.erase("finish_step")

func _hero_at() -> Vector3:
	var hero: Dictionary = _view._entities.get("players:" + _view._own_id, {})
	return hero.node.position if not hero.is_empty() else Vector3.INF

# -- the close view -----------------------------------------------------------------

func _look_close(hero: Dictionary, victim: Vector2, grand: bool) -> void:
	if _reduced or not close_view or not _view._follow_player or _view.quiet or (_clock < _quiet_until and not grand):
		return
	_quiet_until = _clock + CLOSE_PAUSE
	_close = {"age": 0.0, "from": Vector2(hero.target), "middle": Vector2(hero.target).lerp(victim, 0.55), "health": float(hero.health), "top": 1.0}

func end_close() -> void:
	if not _close.is_empty() and float(_close.age) < CLOSE_HOLD:
		# It leaves from where it is, so that the picture does not jump.
		_close.top = closeness()
		_close.age = CLOSE_HOLD

## How close the view is, from 0 to 1.
func closeness() -> float:
	if _close.is_empty():
		return 0.0
	return minf(smoothstep(0.0, CLOSE_IN, _close.age), _close.top) * (1.0 - smoothstep(CLOSE_HOLD, CLOSE_END, _close.age))

func middle() -> Vector2:
	return _close.get("middle", Vector2.ZERO)

## The view that the player has chosen comes back before the next step of the camera.
func restore(camera: Camera3D) -> void:
	if _extent > 0.0:
		camera.size = _extent
		_extent = 0.0

func forget_extent() -> void:
	_extent = 0.0
	_close = {}

func advance(delta: float, camera: Camera3D) -> void:
	_clock += delta
	for index in range(_blows.size() - 1, -1, -1):
		_blows[index][0] -= delta
		if _blows[index][0] <= 0.0:
			var at: Vector3 = _blows[index][1]
			if not _low:
				_view.motion.ground_fx.puff(&"dust", at + Vector3.UP * 0.08, 6, Color("8c7c5880"), 0.34)
			if _blows[index][2]:
				_view._shake(0.45, Vector2(at.x, at.z))
			_blows.remove_at(index)
	if _close.is_empty():
		return
	_close.age += delta
	var hero: Dictionary = _view._entities.get("players:" + _view._own_id, {})
	if hero.is_empty() or Vector2(hero.target).distance_to(_close.from) > CLOSE_LEASH or float(hero.health) < float(_close.health) or not _view._follow_player:
		end_close()
	if float(_close.age) >= CLOSE_END:
		_close = {}
		return
	_extent = camera.size
	camera.size = lerpf(camera.size, minf(camera.size, CLOSE_EXTENT), closeness())
