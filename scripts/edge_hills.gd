extends RefCounted
## The land behind the border of the map, for world_terrain_3d.gd: mountains, cliffs, woods, chasms and rivers between rocks.
## Nobody can enter its cells and nothing on them takes part in the game. It only continues the picture
## until the mist hides it, see mist_at in art/nature/fog.gdshaderinc.

## The camera looks down at 0.69 per cell. The land rises slower from the border, so it never hides a hero in front of it.
const RISE := 0.62
const LOWEST_CREST := 3.6
const HIGHEST_CREST := 8.2
## No point outside the map is higher, with the usual relief under the hills.
const CEILING := 9.0
const CHASM_DEPTH := 4.4
## The usual hills fade out over this many cells behind the border.
const FOOT := 6.0
## Grass and small plants grow only on the slope that people see from close by.
const MEADOW_REACH := 9.0
const WOOD_REACH := 23.0
const RIVER_REACH := 27.0
## Under the thick mist the land flattens to one level, so that whole chunks of it become a single square.
const FLAT := Vector2(25.0, 31.0)
const PLATEAU := 3.0
## Chunks this far from the map are only a flat square.
const FLAT_RING := 3
## Water of the rivers in the rules, see _natural_tile in world_system.gd.
const CHANNEL := 0.035
const LOWLAND := 0.18
const SPRUCES := ["spruce", "spruce_b", "spruce_d"]
const PINES := ["pine", "pine_b", "pine_c"]
const NEEDLES := SPRUCES + PINES
const LEAVES := ["tree", "tree_b", "tree_c", "tree_d", "birch", "birch_b", "birch_d"]
const TREES := NEEDLES + LEAVES
const BOULDERS := ["rock_b", "rock_d", "rock_e", "rock_f", "rock_g", "rock_h"]

var _bounds := Rect2i()
var _low := Vector2.ZERO
var _high := Vector2.ZERO
var _crest := FastNoiseLite.new()
var _crag := FastNoiseLite.new()
var _patch := FastNoiseLite.new()
var _woods := FastNoiseLite.new()
var _rifts := FastNoiseLite.new()
var _channels: FastNoiseLite
var _elevation: FastNoiseLite

func setup(world: RefCounted) -> void:
	var world_seed := int(world._world_seed)
	_bounds = world.map_bounds()
	_low = Vector2(_bounds.position) - Vector2(0.5, 0.5)
	_high = Vector2(_bounds.end) - Vector2(0.5, 0.5)
	# Rivers run on behind the border where the land inside ends.
	_channels = world._channels
	_elevation = world._elevation
	_crest.seed = world_seed ^ 7717
	_crest.frequency = 0.045
	_crest.fractal_octaves = 2
	_crag.seed = world_seed ^ 3301
	_crag.frequency = 0.085
	_crag.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_crag.fractal_octaves = 4
	_patch.seed = world_seed ^ 5519
	_patch.frequency = 0.11
	_patch.fractal_octaves = 2
	_woods.seed = world_seed ^ 9241
	_woods.frequency = 0.021
	_woods.fractal_octaves = 1
	_rifts.seed = world_seed ^ 6067
	_rifts.frequency = 0.021
	_rifts.fractal_octaves = 1

## Cells between this point and the border, 0 inside the map.
func beyond(point: Vector2) -> float:
	return (_low - point).max(point - _high).max(Vector2.ZERO).length()

## How many chunks away from the map this one lies, 0 inside.
func ring(chunk: Vector2i, side: int) -> int:
	var first := _bounds.position / side
	var last := _bounds.end / side - Vector2i.ONE
	var out := (first - chunk).max(chunk - last).max(Vector2i.ZERO)
	return maxi(out.x, out.y)

## What kind of land this is: woods in X, a chasm in Y and cliffs in Z. The rest is mountains.
func kind(point: Vector2) -> Vector3:
	var woods := smoothstep(0.08, 0.24, _woods.get_noise_2dv(point))
	var rift := _rifts.get_noise_2dv(point)
	return Vector3(woods, (1.0 - woods) * smoothstep(0.08, 0.24, rift), (1.0 - woods) * smoothstep(0.04, 0.20, -rift))

func is_river(cell: Vector2i) -> bool:
	return beyond(Vector2(cell)) < RIVER_REACH and _elevation.get_noise_2dv(Vector2(cell)) < LOWLAND \
		and absf(_channels.get_noise_2dv(Vector2(cell))) < CHANNEL

## 0 in the bed of a river and 1 where its valley ends.
func _valley(point: Vector2) -> float:
	var side := smoothstep(CHANNEL + 0.004, CHANNEL + 0.055, absf(_channels.get_noise_2dv(point)))
	return maxf(side, smoothstep(LOWLAND, LOWLAND + 0.08, _elevation.get_noise_2dv(point)))

func lift(point: Vector2, away: float) -> float:
	if away >= FLAT.y:
		return PLATEAU
	var land := kind(point)
	var valley := _valley(point)
	var rift := _rift(point, away, land, valley)
	var crest := lerpf(LOWEST_CREST, HIGHEST_CREST, smoothstep(-0.35, 0.35, _crest.get_noise_2dv(point)))
	crest *= 1.0 - 0.45 * land.x
	var spur := smoothstep(-0.5, 0.75, _crag.get_noise_2dv(point))
	# The foot is steep all along the border, so nobody takes it for a way out. Hollows open higher up.
	var hollow := lerpf(0.82, 0.50, smoothstep(1.0, 11.0, away))
	var height := crest * (1.0 - exp(-RISE * away / crest)) * lerpf(hollow, 1.0, spur)
	# Cliffs climb in steps. A step is never higher than the slope that it replaces.
	var step := height / 1.7
	height = lerpf(height, 1.7 * (floorf(step) + smoothstep(0.62, 1.0, step - floorf(step))), land.z)
	height = lerpf(height * valley, -CHASM_DEPTH, rift)
	return lerpf(height, PLATEAU, smoothstep(FLAT.x, FLAT.y, away))

## The chasm runs along the border a few steps behind it: 1 on its floor.
func _rift(point: Vector2, away: float, land: Vector3, valley: float) -> float:
	if land.y <= 0.0 or away > 14.0:
		return 0.0
	var patches := _patch.get_noise_2dv(point)
	var middle := 4.2 + 2.2 * _crest.get_noise_2dv(point)
	var width := (2.5 + 1.1 * patches) * smoothstep(0.1, 0.7, land.y) * valley
	return 1.0 - smoothstep(width * 0.55, width + 0.05, absf(away - middle))

## How bare the slope is: 0 for turf, 1 for rock.
func rock(point: Vector2, away: float) -> float:
	var land := kind(point)
	var patches := _patch.get_noise_2dv(point)
	var bare := smoothstep(-0.25, 0.30, _crag.get_noise_2dv(point) * 0.7 + patches - 0.45 * land.x + 0.3 * land.z)
	# A ragged belt of rock marks the foot. In the woods the trees do.
	var belt := (1.0 - smoothstep(2.0, 5.0, away)) * smoothstep(-0.75, -0.15, patches) * (1.0 - 0.6 * land.x)
	return maxf(maxf(bare, belt) * smoothstep(0.1, 1.3, away), smoothstep(0.02, 0.35, _rift(point, away, land, _valley(point))))

func has_turf(point: Vector2) -> bool:
	var away := beyond(point)
	return away <= 0.0 or (away < MEADOW_REACH and rock(point, away) < 0.42)

## How thick the wood stands here, from 0 to 1.
func wood(point: Vector2) -> float:
	return maxf(smoothstep(-0.10, 0.35, -_patch.get_noise_2dv(point)), 0.85 * kind(point).x)

## Trees and boulders of one chunk by model: place in the chunk, size and turn. They keep off the border,
## where a crown would hide the hero.
func stand(origin: Vector2i, side: int) -> Dictionary:
	var found := {}
	var distance := ring(origin / side, side)
	if distance == 0 or distance >= FLAT_RING:
		return found
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_crest.seed, origin, "edge"])
	# Every kind of tree costs a draw, so one chunk grows only a few of them.
	var leaves: String = LEAVES[rng.randi() % LEAVES.size()]
	var needles := [SPRUCES[rng.randi() % SPRUCES.size()], PINES[rng.randi() % PINES.size()]]
	var boulder: String = BOULDERS[rng.randi() % BOULDERS.size()]
	for z in range(0, side, 2):
		for x in range(0, side, 2):
			var at := Vector2(x, z) + Vector2(rng.randf(), rng.randf()) * 1.4
			var chance := rng.randf()
			var shape := rng.randf()
			var size := rng.randf()
			var turn := rng.randf() * TAU
			var point := Vector2(origin) + at
			var away := beyond(point)
			if away > WOOD_REACH:
				continue
			if is_river(Vector2i(point.round())):
				# Rocks close the mouth of a river.
				if away < 3.0:
					_add(found, boulder, at, lerpf(1.3, 1.9, size), turn)
				continue
			var land := kind(point)
			if _rift(point, away, land, _valley(point)) > 0.0:
				continue
			var bare := rock(point, away)
			# The mist hides most of what stands far away.
			var share := (0.08 + 0.55 * wood(point) + 0.25 * land.x) * (1.0 - 0.5 * smoothstep(12.0, 16.0, away))
			if away > lerpf(2.2, 1.5, land.x) and bare < 0.75 and chance < share:
				var id: String = leaves if shape < 0.12 + 0.40 * land.x else needles[int(size * 7.0) % 2]
				_add(found, id, at, lerpf(0.85, 1.35, size), turn)
			elif away > 0.9 and chance > 0.93 - 0.10 * bare - 0.06 * land.z:
				# The nearest boulders are small, for the same reason.
				_add(found, boulder, at, lerpf(0.9, 2.6, size * size) * lerpf(0.6, 1.0, minf(1.0, away / 5.0)), turn)
	return found

static func _add(found: Dictionary, id: String, at: Vector2, size: float, turn: float) -> void:
	if not found.has(id):
		found[id] = []
	found[id].append([at, size, turn])
