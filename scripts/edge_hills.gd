extends RefCounted
## Rocky hills behind the border of the map, for world_terrain_3d.gd. They stand on cells that nobody can enter,
## so they only close the view: the land inside, its paths and the saved worlds stay as they are.

## The camera looks down at 0.69 per cell. The hills rise slower from the border, so they never hide a hero in front of them.
const RISE := 0.62
const LOWEST_CREST := 3.6
const HIGHEST_CREST := 8.2
## No point outside the map is higher, with the usual relief under the hills.
const CEILING := 9.0
## The usual hills fade out over this many cells behind the border.
const FOOT := 6.0
## Grass and small plants grow only on the slope that people see from close by. Trees and boulders reach a little farther.
const MEADOW_REACH := 7.0
const WOOD_REACH := 17.0
const TREES := ["spruce", "spruce_b", "pine", "pine_b"]
const BOULDERS := ["rock", "rock_b", "rock_c"]

var _low := Vector2.ZERO
var _high := Vector2.ZERO
var _crest := FastNoiseLite.new()
var _crag := FastNoiseLite.new()
var _patch := FastNoiseLite.new()

func setup(world_seed: int, bounds: Rect2i) -> void:
	_low = Vector2(bounds.position) - Vector2(0.5, 0.5)
	_high = Vector2(bounds.end) - Vector2(0.5, 0.5)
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

## Cells between this point and the border, 0 inside the map.
func beyond(point: Vector2) -> float:
	return (_low - point).max(point - _high).max(Vector2.ZERO).length()

func lift(point: Vector2, away: float) -> float:
	var crest := lerpf(LOWEST_CREST, HIGHEST_CREST, smoothstep(-0.35, 0.35, _crest.get_noise_2dv(point)))
	var spur := smoothstep(-0.5, 0.75, _crag.get_noise_2dv(point))
	# The foot is steep all along the border, so nobody takes it for a way out. Hollows open higher up.
	var hollow := lerpf(0.82, 0.50, smoothstep(1.0, 11.0, away))
	return crest * (1.0 - exp(-RISE * away / crest)) * lerpf(hollow, 1.0, spur)

## How bare the slope is: 0 for turf, 1 for rock.
func rock(point: Vector2, away: float) -> float:
	var patches := _patch.get_noise_2dv(point)
	var bare := smoothstep(-0.25, 0.30, _crag.get_noise_2dv(point) * 0.7 + patches)
	# A ragged belt of rock marks the foot.
	var belt := (1.0 - smoothstep(2.0, 5.0, away)) * smoothstep(-0.75, -0.15, patches)
	return maxf(bare, belt) * smoothstep(0.1, 1.3, away)

func has_turf(point: Vector2) -> bool:
	var away := beyond(point)
	return away <= 0.0 or (away < MEADOW_REACH and rock(point, away) < 0.42)

## How thick the wood stands here, from 0 to 1.
func wood(point: Vector2) -> float:
	return smoothstep(-0.10, 0.35, -_patch.get_noise_2dv(point))

## Trees and boulders of one chunk by model: place in the chunk, size and turn. They keep off the border,
## where a crown would hide the hero.
func stand(origin: Vector2i, side: int) -> Dictionary:
	var found := {}
	if beyond(Vector2(origin)) <= 0.0 and beyond(Vector2(origin + Vector2i.ONE * (side - 1))) <= 0.0:
		return found
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_crest.seed, origin, "edge"])
	for z in range(0, side, 2):
		for x in range(0, side, 2):
			var at := Vector2(x, z) + Vector2(rng.randf(), rng.randf()) * 1.4
			var chance := rng.randf()
			var shape := rng.randi()
			var size := rng.randf()
			var turn := rng.randf() * TAU
			var point := Vector2(origin) + at
			var away := beyond(point)
			if away > WOOD_REACH:
				continue
			var bare := rock(point, away)
			if away > 2.2 and bare < 0.75 and chance < 0.08 + 0.55 * wood(point):
				_add(found, TREES[shape % TREES.size()], at, lerpf(0.85, 1.35, size), turn)
			elif away > 0.9 and chance > 0.93 - 0.10 * bare:
				# The nearest boulders are small, for the same reason.
				_add(found, BOULDERS[shape % BOULDERS.size()], at, lerpf(0.9, 2.6, size * size) * lerpf(0.6, 1.0, minf(1.0, away / 5.0)), turn)
	return found

static func _add(found: Dictionary, id: String, at: Vector2, size: float, turn: float) -> void:
	if not found.has(id):
		found[id] = []
	found[id].append([at, size, turn])
