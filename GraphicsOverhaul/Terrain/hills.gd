extends RefCounted
## Gentle hills for world_terrain_3d.gd. They only lift the picture: cells, paths, water and rules know nothing about them.
## Shores stay low, and every building but a fence stands on a level terrace cut into its slope.

const SUB := 4
const STEP := 1.0 / SUB
const HIGHEST := 2.3
## How much of a hill is left on a cell by the squared distance to the nearest water. Farther cells carry all of it.
const DRY := {0: 0.0, 1: 0.0, 2: 0.12, 4: 0.42, 5: 0.58, 8: 0.85}

var _rolls := FastNoiseLite.new()
var _folds := FastNoiseLite.new()
## Height of the terrace and its hold, from 0 to 1, by quarter of a cell.
var _terraces: Dictionary[Vector2i, Vector2] = {}
var _dry := PackedFloat32Array()
var _side := 0

func setup(world_seed: int) -> void:
	_rolls.seed = world_seed ^ 4177
	_rolls.frequency = 0.040
	_rolls.fractal_octaves = 2
	_folds.seed = world_seed ^ 809
	_folds.frequency = 0.092
	_folds.fractal_octaves = 1

## What one chunk needs. The worker reads its own copy, while the terraces of the original may be replaced.
func outline() -> RefCounted:
	var copy: RefCounted = get_script().new()
	copy._rolls = _rolls
	copy._folds = _folds
	copy._terraces = _terraces
	return copy

## Finds the level of every building. pads: id of the building by cell.
func settle(pads: Dictionary, world: RefCounted) -> void:
	var plots := {}
	for cell: Vector2i in pads:
		if not plots.has(pads[cell]):
			plots[pads[cell]] = []
		plots[pads[cell]].append(cell)
	var sums: Dictionary[Vector2i, Vector3] = {}
	for cells: Array in plots.values():
		var level := 0.0
		for cell: Vector2i in cells:
			level += _height(Vector2(cell)) * _dryness(world, cell)
		level /= cells.size()
		for cell: Vector2i in cells:
			for dz in range(1 - SUB, SUB):
				for dx in range(1 - SUB, SUB):
					var hold := 1.0 - smoothstep(0.5, 1.0, maxi(absi(dx), absi(dz)) * STEP)
					var sample := cell * SUB + Vector2i(dx, dz)
					var sum: Vector3 = sums.get(sample, Vector3.ZERO)
					sums[sample] = Vector3(sum.x + level * hold, sum.y + hold, maxf(sum.z, hold))
	var terraces: Dictionary[Vector2i, Vector2] = {}
	for sample in sums:
		var sum := sums[sample]
		if sum.y > 0.0:
			terraces[sample] = Vector2(sum.x / sum.y, sum.z)
	_terraces = terraces

## Reads the cells around a chunk. fields: water in R and mountains in G, side: cells in a row.
func survey(fields: PackedColorArray, side: int) -> void:
	_side = side
	_dry.resize(side * side)
	for z in side:
		for x in side:
			var least := 9
			for dz in range(-2, 3):
				for dx in range(-2, 3):
					var there := Vector2i(x + dx, z + dz)
					if there.x >= 0 and there.y >= 0 and there.x < side and there.y < side and fields[there.y * side + there.x].r > 0.5:
						least = mini(least, dx * dx + dz * dz)
			# A mountain has its own height and must stay below the ceiling of the terrain.
			_dry[z * side + x] = float(DRY.get(least, 1.0)) * (1.0 - 0.8 * fields[z * side + x].g)

## point: place on the map, at: the same place in the cells of the survey.
func lift(point: Vector2, at: Vector2) -> float:
	var terrace: Vector2 = _terraces.get(Vector2i((point * SUB).round()), Vector2.ZERO)
	if terrace.y >= 1.0:
		return terrace.x
	var cell := Vector2i(at.floor())
	var part := at - Vector2(cell)
	var i := cell.y * _side + cell.x
	var dry := lerpf(lerpf(_dry[i], _dry[i + 1], part.x), lerpf(_dry[i + _side], _dry[i + _side + 1], part.x), part.y)
	return lerpf(_height(point) * dry * dry * (3.0 - 2.0 * dry), terrace.x, terrace.y)

func _height(point: Vector2) -> float:
	var roll := smoothstep(-0.18, 0.62, _rolls.get_noise_2dv(point) + 0.10 * _folds.get_noise_2dv(point))
	return HIGHEST * roll

func _dryness(world: RefCounted, cell: Vector2i) -> float:
	var least := 9
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			# Water below a bridge counts too, or the level would change with every bridge that is raised or broken.
			if world.is_water(cell + Vector2i(dx, dz)):
				least = mini(least, dx * dx + dz * dz)
	var dry: float = DRY.get(least, 1.0)
	return dry * dry * (3.0 - 2.0 * dry)
