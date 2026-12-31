extends Node3D
## The fear before a raid: a horn far away, dogs that bark at the houses, and the torches of scouts between the trees.
## The snapshot tells when the raid comes and from which side, so the server and the network carry nothing else for it.

const Torch = preload("res://art/ash/tools/torch.glb")

const HORN_CUE := "war-horn"
const HORN_PITCH := 0.80
const HORN_DB := -7.0
## Seconds before the raid when the horn sounds. The alarm of the village itself is louder and comes earlier.
const HORNS := [78.0, 31.0]
const DOG_CUE := "dog-bark"
const DOG_DB := -8.0
const DOGS_FROM := 100.0
const DOG_PAUSE := Vector2(7.0, 15.0)
const DOG_HOMES := ["house", "player_house", "settlement_center", "warehouse", "campfire"]
## How far from the watched place a sound from the horizon is played.
const FAR := 17.0
const TORCHES_FROM := 95.0
const TORCHES := 9
const TORCHES_LOW := 5
const LAMPS := 3
## Cells from the middle of the village, and the angle to both sides of the way that the raiders take.
const DISTANCE := Vector2(14.0, 21.0)
const SPREAD := 0.62
const HAND := 0.85
const SWAY := 0.28
## A scout who sees a hero so near puts the torch out.
const SHY := 7.0
const FADE := 1.6

## Called as heard.call(cue, place, gain_db, kind, delay, pitch).
var heard: Callable
var horn_kind := 0
var dog_kind := 0
var _world: RefCounted
var _hearths: RefCounted
var _ground: Callable
var _raid := {}
var _left := INF
var _middle := Vector2.ZERO
var _side := Vector2.ZERO
var _homes: Array[Vector2] = []
var _heroes: Array[Vector2] = []
var _dog_in := 0.0
var _lit_for := ""
var _torches: Array[Dictionary] = []
var _time := 0.0
var _low := false
var _calm := false
var _rng := RandomNumberGenerator.new()

func setup(world: RefCounted, hearths: RefCounted, ground: Callable) -> void:
	name = "RaidOmens"
	_world = world
	_hearths = hearths
	_ground = ground
	_rng.randomize()

func preferences(low: bool, calm: bool) -> void:
	_low = low
	_calm = calm

func observe(frame: Dictionary) -> void:
	_raid = frame.get("raid", {})
	var side: Array = _raid.get("side", [])
	var before := _left
	_left = float(_raid.get("due_at", INF)) - float(frame.get("calendar_time", 0.0))
	if _raid.get("state") != "scheduled" or side.size() != 4 or _left <= 0.0:
		_left = INF
		return
	_side = Vector2(side[0], side[1])
	_middle = Vector2(side[2], side[3])
	_homes.clear()
	for building: Dictionary in frame.get("buildings", {}).values():
		if building.type in DOG_HOMES and float(building.progress) >= 100.0:
			_homes.append(Vector2(building.x, building.y))
	_heroes.clear()
	for hero: Dictionary in frame.get("players", {}).values():
		_heroes.append(Vector2(hero.x, hero.y))
	for moment: float in HORNS:
		# A jump of the calendar passes over the horn.
		if before > moment and _left <= moment and before - _left < 5.0:
			heard.call(HORN_CUE, _heard_from(), HORN_DB, horn_kind, 0.0, HORN_PITCH)

func advance(delta: float, focus: Vector2) -> void:
	_time += delta
	if _left == INF:
		_put_out(delta)
		return
	if _left < DOGS_FROM and not _homes.is_empty():
		_dog_in -= delta
		if _dog_in <= 0.0:
			_dog_in = _rng.randf_range(DOG_PAUSE.x, DOG_PAUSE.y)
			heard.call(DOG_CUE, _homes[_rng.randi() % _homes.size()], DOG_DB, dog_kind)
	if _left < TORCHES_FROM and _lit_for != str(_raid.id) and focus.distance_to(_middle) < DISTANCE.y * 3.0:
		_light_up()
	for torch in _torches:
		var near := _heroes.any(func(hero: Vector2) -> bool: return hero.distance_to(torch.at) < SHY)
		if near:
			torch.gone = true
		_carry(torch, delta, not torch.gone and _left < torch.from)

## From the side of the enemy, but near enough to be heard.
func _heard_from() -> Vector2:
	var focus := _heroes[0] if not _heroes.is_empty() else _middle
	return focus + _side * FAR

func _light_up() -> void:
	_clear()
	_lit_for = str(_raid.id)
	var rng := RandomNumberGenerator.new()
	rng.seed = _lit_for.hash()
	for _attempt in TORCHES * 8:
		if _torches.size() >= (TORCHES_LOW if _low else TORCHES):
			break
		var place := _middle + _side.rotated(rng.randf_range(-SPREAD, SPREAD)) * rng.randf_range(DISTANCE.x, DISTANCE.y)
		var cell := Vector2i(place.round())
		if not _world.is_walkable(cell) or _world.is_water(cell) or not _world.resource_at(cell).is_empty() \
				or _homes.any(func(home: Vector2) -> bool: return home.distance_to(place) < SHY) \
				or _torches.any(func(other: Dictionary) -> bool: return other.at.distance_to(place) < 1.6):
			continue
		_torches.append(_torch(place, rng))

func _torch(place: Vector2, rng: RandomNumberGenerator) -> Dictionary:
	var root := Node3D.new()
	root.name = "ScoutTorch"
	var stick := Torch.instantiate() as Node3D
	stick.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))
	root.add_child(stick)
	_hearths.blaze(root, Vector3(0.0, 0.42, 0.0), Vector2(0.27, 0.42))
	if not _low and not _calm:
		_hearths.smolder(root, Vector3(0.0, 0.6, 0.0), 0.7)
	if not _low and _torches.size() < LAMPS:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color("ff8b3a")
		lamp.light_energy = 1.7
		lamp.omni_range = 4.2
		lamp.light_volumetric_fog_energy = 0.5
		lamp.position.y = 0.7
		root.add_child(lamp)
	add_child(root)
	root.hide()
	return {"root": root, "at": place, "share": 0.0, "turn": rng.randf() * TAU, "gone": false,
		"from": rng.randf_range(TORCHES_FROM * 0.45, TORCHES_FROM)}

## A torch of a scout, for the driver to build its shaders before the evening of a raid.
func sample() -> Node3D:
	var root: Node3D = _torch(Vector2.ZERO, RandomNumberGenerator.new()).root
	remove_child(root)
	root.show()
	return root

## The torch moves a little with the hand that holds it.
func _carry(torch: Dictionary, delta: float, burns: bool) -> void:
	torch.share = move_toward(torch.share, 1.0 if burns else 0.0, delta / FADE)
	torch.root.visible = torch.share > 0.0
	if not torch.root.visible:
		return
	var phase := 0.0 if _calm else _time * 0.55 + float(torch.turn)
	var place: Vector2 = torch.at + Vector2(sin(phase), cos(phase * 0.7)) * SWAY
	torch.root.position = _ground.call(place) + Vector3.UP * (HAND + 0.05 * sin(phase * 3.1))
	torch.root.scale = Vector3.ONE * maxf(0.05, torch.share)

func _put_out(delta: float) -> void:
	if _torches.is_empty():
		return
	for torch in _torches:
		_carry(torch, delta, false)
	if _torches.all(func(torch: Dictionary) -> bool: return torch.share <= 0.0):
		_clear()

func _clear() -> void:
	for torch in _torches:
		torch.root.queue_free()
	_torches.clear()
