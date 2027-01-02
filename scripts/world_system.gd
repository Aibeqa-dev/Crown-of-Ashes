extends RefCounted

const CHUNK_SIZE := 16
## The size is a power of two, so the place in a chunk is in the low bits, also left of zero.
const CHUNK_MASK := CHUNK_SIZE - 1
## No chunk starts here.
const NOWHERE := Vector2i.ONE
const WATER_SURFACE_Y := -0.21
const SWIM_SPEED := 1.9
## Water of no more cells than this is a puddle. People wade through it and never swim.
const PUDDLE_CELLS := 6
const PUDDLE_SPEED := 1.2
# Players far apart keep the whole land in use. When it did not fit, every step built the same chunks again.
const CHUNK_CACHE_LIMIT := 384
const SPAWN_SPACING := 22
const LEGACY_LAYOUT := 1
const RESOURCE_LAYOUT := 2
const SETTLEMENT_LAYOUT := 3
const COMPACT_LAYOUT := 4
const LARGE_LAYOUT := 5
const CURRENT_LAYOUT := LARGE_LAYOUT
const COMPACT_BOUNDS := Rect2i(-48, -32, 128, 112)
const LARGE_BOUNDS := Rect2i(-48, -32, 224, 176)
const TEAM_STARTS := {
	1: Vector2i(22, 44),
	2: Vector2i(132, 44),
	3: Vector2i(22, 110),
	4: Vector2i(132, 110),
}
const COMPACT_SPAWN_SLOTS := 16
const GROUP_SIDE := 5
const CANDIDATE_CACHE_LIMIT := 480
const STARTER_REACH := 12
const NO_START := Vector2i(1000000, 1000000)
const Resources = preload("res://scripts/resource_rules.gd")
const Economy = preload("res://scripts/economy_catalog.gd")
const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const START_WOOD: Array[Vector2i] = [Vector2i(-2, -1), Vector2i(-3, 0), Vector2i(-2, 2)]
const START_STONE: Array[Vector2i] = [Vector2i(2, 1), Vector2i(3, 0)]
const START_REED: Array[Vector2i] = [Vector2i(4, -4), Vector2i(6, -4), Vector2i(3, -5), Vector2i(7, -5)]
const RESOURCE_LAYOUT_BUDGET := {"branch": 3, "stone": 18, "fiber": 2, "reed": 4, "wood": 11, "loose_stone": 7}
const WEST_IRON: Array[Vector2i] = [Vector2i(-35, -2), Vector2i(-37, -2)]
const WEST_COTTON: Array[Vector2i] = [Vector2i(-43, 2), Vector2i(-46, 2)]

enum Tile { PLAIN, FOREST, WATER, RIVER, SWAMP, HILL, MOUNTAIN }
enum Deposit { EMPTY, WOOD, STONE }

const TERRAIN_NAMES: Array[String] = ["plain", "forest", "water", "river", "swamp", "hill", "mountain"]
const RESOURCE_NAMES := Resources.IDS

var _world_seed: int
var layout_revision: int
var _elevation: FastNoiseLite
var _moisture: FastNoiseLite
var _channels: FastNoiseLite
var _chunks: Dictionary = {}
var _last_access: Dictionary = {}
var _access_serial := 0
var _near_corner := NOWHERE
var _near_terrain := PackedByteArray()
var _starting_sources := {}
var _candidate_blocks := {}
var _resource_margin := 1
## Cells that people have turned into water, see trench_system.gd.
var _trenches: Dictionary[Vector2i, bool] = {}
var _trench_list := PackedInt32Array()
## Water under a lowered drawbridge, see drawbridge.gd. People walk over it.
var _bridged: Dictionary[Vector2i, bool] = {}
## Water that has taken the place of a road under a bridge, and the beds of the fords, see river_sites.gd.
var _cuts: Dictionary[Vector2i, bool] = {}
var _shallows: Dictionary[Vector2i, bool] = {}
## What river_works.gd says about the water right now: the decks of the bridges, the fords one can walk through and the dams.
var _decks: Dictionary[Vector2i, bool] = {}
var _fords: Dictionary[Vector2i, bool] = {}
var _dams: Dictionary[Vector2i, bool] = {}
var _survey: Survey
## Answers of is_puddle for the water seen so far.
var _puddles: Dictionary[Vector2i, bool] = {}
var _by_puddles: Dictionary[Vector2i, bool] = {}

## Chunks that a worker thread prepares for this world.
class Survey extends RefCounted:
	var scout: RefCounted
	var wanted: Array[Vector2i] = []
	var job := -1
	var _records := {}
	var _lock := Mutex.new()
	var _cancelled := false

	func run() -> void:
		for chunk in wanted:
			_lock.lock()
			var stop := _cancelled
			_lock.unlock()
			if stop:
				return
			var record: Dictionary = scout._generate_chunk(chunk)
			_lock.lock()
			_records[chunk] = record
			_lock.unlock()

	func take(chunk: Vector2i) -> Dictionary:
		_lock.lock()
		var record: Dictionary = _records.get(chunk, {})
		_lock.unlock()
		return record

	func cancel() -> void:
		_lock.lock()
		_cancelled = true
		_lock.unlock()


func _init(seed: int = 742190, revision: int = CURRENT_LAYOUT) -> void:
	_world_seed = posmod(seed, 2147483647)
	layout_revision = revision
	_elevation = _make_noise(_world_seed, 0.027, 4)
	_moisture = _make_noise(_world_seed ^ 104729, 0.046, 3)
	_channels = _make_noise(_world_seed ^ 130363, 0.016, 2)
	for rule: Dictionary in Resources.RULES.values():
		_resource_margin = maxi(_resource_margin, int(rule.spacing) - 1)
	if layout_revision >= RESOURCE_LAYOUT:
		_fill_starting_sources()


func _make_noise(noise_seed: int, frequency: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	return noise


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _survey != null:
		_survey.cancel()
		WorkerThreadPool.wait_for_task_completion(_survey.job)


## Builds the whole land on a worker thread, the nearest chunks first, so that nobody waits for it during the game.
func survey_ahead(near: Vector2i) -> void:
	var bounds := map_bounds()
	if _survey != null or not bounds.has_area():
		return
	_survey = Survey.new()
	_survey.scout = get_script().new(_world_seed, layout_revision)
	var first := chunk_coord(bounds.position)
	var last := chunk_coord(bounds.end - Vector2i.ONE)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			if not _chunks.has(Vector2i(x, y)):
				_survey.wanted.append(Vector2i(x, y))
	var heart := chunk_coord(near)
	_survey.wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(heart) < b.distance_squared_to(heart))
	_survey.job = WorkerThreadPool.add_task(_survey.run, false, "Survey the land")


func chunk_coord(cell: Vector2i) -> Vector2i:
	return (cell - Vector2i(cell.x & CHUNK_MASK, cell.y & CHUNK_MASK)) / CHUNK_SIZE


func get_chunk(chunk: Vector2i) -> Dictionary:
	_access_serial += 1
	if not _chunks.has(chunk):
		_make_room()
		# The surveyor knows the land without the trenches.
		var ready := _survey.take(chunk) if _survey != null else {}
		_chunks[chunk] = _flooded(chunk, _generate_chunk(chunk) if ready.is_empty() else ready)
	_last_access[chunk] = _access_serial
	return _chunks[chunk]


# Records depend only on the seed, the layout and the trenches, so another copy of this world can prepare them on a worker thread.
func adopt_chunk(chunk: Vector2i, record: Dictionary) -> void:
	if _chunks.has(chunk):
		return
	_access_serial += 1
	_make_room()
	_chunks[chunk] = record
	_last_access[chunk] = _access_serial


func _make_room() -> void:
	if _chunks.size() < CHUNK_CACHE_LIMIT:
		return
	var oldest_chunk := NO_START
	var oldest_access := _access_serial
	for candidate: Vector2i in _last_access:
		var access: int = _last_access[candidate]
		if access < oldest_access:
			oldest_access = access
			oldest_chunk = candidate
	_chunks.erase(oldest_chunk)
	_last_access.erase(oldest_chunk)


## Replaces all trenches. Returns the cells that turned into water or into land.
func set_trenches(cells: Array[Vector2i]) -> Array[Vector2i]:
	var next: Dictionary[Vector2i, bool] = {}
	_trench_list = PackedInt32Array()
	for cell in cells:
		next[cell] = true
		_trench_list.append_array(PackedInt32Array([cell.x, cell.y]))
	var changed: Array[Vector2i] = []
	for cell in next:
		if not _trenches.has(cell):
			changed.append(cell)
	for cell in _trenches:
		if not next.has(cell):
			changed.append(cell)
	_trenches = next
	_soak(changed, next)
	return changed


## Replaces the channels under the bridges and the beds of the fords. Returns the cells whose land has to be shaped anew.
func set_river(channels: Dictionary[Vector2i, bool], shallows: Dictionary[Vector2i, bool]) -> Array[Vector2i]:
	var changed: Array[Vector2i] = []
	for pair: Array in [[_cuts, channels], [_shallows, shallows]]:
		for cell: Vector2i in pair[0]:
			if not pair[1].has(cell):
				changed.append(cell)
		for cell: Vector2i in pair[1]:
			if not pair[0].has(cell):
				changed.append(cell)
	if changed.is_empty():
		return changed
	_cuts = channels.duplicate()
	_shallows = shallows.duplicate()
	_puddles.clear()
	_by_puddles.clear()
	_soak(changed.filter(func(cell: Vector2i) -> bool: return not shallows.has(cell)), channels)
	return changed


## Gives this copy of the world the same water as another one. Returns whether anything changed.
func follow(other: RefCounted) -> bool:
	var dug := not set_trenches(trench_cells(other.trench_list())).is_empty()
	return not set_river(other._cuts, other._shallows).is_empty() or dug


func channels() -> Dictionary[Vector2i, bool]:
	return _cuts


func shallows() -> Dictionary[Vector2i, bool]:
	return _shallows


func _soak(changed: Array[Vector2i], wet: Dictionary[Vector2i, bool]) -> void:
	_near_corner = NOWHERE
	for cell in changed:
		var chunk := chunk_coord(cell)
		if not _chunks.has(chunk):
			continue
		if wet.has(cell):
			_chunks[chunk] = _flooded(chunk, _chunks[chunk])
		else:
			# The land that lay here before has to be generated again.
			_chunks.erase(chunk)
			_last_access.erase(chunk)


## Replaces everything that changes the ways over the water. Returns whether anything changed.
func set_crossings(decks: Dictionary[Vector2i, bool], fords: Dictionary[Vector2i, bool], dams: Dictionary[Vector2i, bool]) -> bool:
	if decks == _decks and fords == _fords and dams == _dams:
		return false
	_decks = decks
	_fords = fords
	_dams = dams
	return true


## A shallow place in a river. Everybody can walk through it, but slowly.
func is_ford(cell: Vector2i) -> bool:
	return _fords.has(cell)


## The bed of a ford, also while a flood runs over it.
func is_shallow(cell: Vector2i) -> bool:
	return _shallows.has(cell)


func is_trench(cell: Vector2i) -> bool:
	return _trenches.has(cell)


## Replaces the water that lies under bridges. Returns whether anything changed.
func set_bridged(cells: Dictionary[Vector2i, bool]) -> bool:
	if cells == _bridged:
		return false
	_bridged = cells
	return true


func is_bridged(cell: Vector2i) -> bool:
	return _bridged.has(cell) or _decks.has(cell)


## Whether somebody would have to climb between the water and a deck above it. A bridge is entered from the bank.
func is_deck_edge(from: Vector2i, to: Vector2i) -> bool:
	var above := _bridged.has(from) or _decks.has(from)
	return above != (_bridged.has(to) or _decks.has(to)) and is_water(to if above else from)


## Whether a hero is under a deck after this step. `below` tells where he was before it.
func is_below_deck(from: Vector2i, to: Vector2i, below: bool) -> bool:
	if not is_bridged(to):
		return false
	return below if is_bridged(from) else is_water(from)


func bridged_cells() -> Array[Vector2i]:
	return _bridged.keys()


func has_trenches() -> bool:
	return not _trenches.is_empty()


## The trenches as x and y in turn, which is cheap to compare and to send.
func trench_list() -> PackedInt32Array:
	return _trench_list


static func trench_cells(list: PackedInt32Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for index in range(0, list.size() - 1, 2):
		cells.append(Vector2i(list[index], list[index + 1]))
	return cells


func _flooded(chunk: Vector2i, record: Dictionary) -> Dictionary:
	var in_chunk := func(cell: Vector2i) -> bool: return chunk_coord(cell) == chunk
	var dug := _trenches.keys().filter(in_chunk) + _cuts.keys().filter(in_chunk)
	if dug.is_empty():
		return record
	var tiles: PackedByteArray = record.terrain.duplicate()
	var deposits: PackedByteArray = record.resources.duplicate()
	for cell: Vector2i in dug:
		tiles[_local_index(cell)] = Tile.WATER
		deposits[_local_index(cell)] = Deposit.EMPTY
	var result := {"terrain": tiles, "resources": deposits}
	result.make_read_only()
	return result


func terrain(cell: Vector2i) -> String:
	return TERRAIN_NAMES[_terrain_value(cell)]


func map_tile(cell: Vector2i) -> int:
	# The overview needs terrain only. Avoid filling the chunk and resource caches for the whole map.
	if _trenches.has(cell) or _cuts.has(cell):
		return Tile.WATER
	return _base_tile(cell) if layout_revision == LARGE_LAYOUT else _terrain_value(cell)


## Land that a road makes in the middle of the water.
func is_causeway(cell: Vector2i) -> bool:
	return _is_road(cell) and _base_tile(cell) == Tile.PLAIN and _natural_tile(cell) in [Tile.WATER, Tile.RIVER]


func map_bounds() -> Rect2i:
	if layout_revision >= LARGE_LAYOUT:
		return LARGE_BOUNDS
	return COMPACT_BOUNDS if layout_revision == COMPACT_LAYOUT else Rect2i()


func contains_cell(cell: Vector2i) -> bool:
	var bounds := map_bounds()
	return not bounds.has_area() or bounds.has_point(cell)


func resource_at(cell: Vector2i) -> String:
	var chunk := get_chunk(chunk_coord(cell))
	return RESOURCE_NAMES[chunk["resources"][_local_index(cell)]]


func resource_amount(cell: Vector2i, kind: String) -> int:
	var rule: Dictionary = Resources.RULES.get(kind, {})
	if rule.is_empty():
		return 0
	return _within_range(cell, RESOURCE_NAMES.find(kind) * 607, rule.amount)


func resource_respawn_days(cell: Vector2i, kind: String, cycle: int = 0) -> int:
	var rule: Dictionary = Resources.RULES.get(kind, {})
	if rule.is_empty():
		return 0
	return _within_range(cell, RESOURCE_NAMES.find(kind) * 811 + cycle * 127, rule.respawn_days)


func is_walkable(cell: Vector2i) -> bool:
	var tile := _terrain_value(cell)
	return (tile != Tile.WATER and tile != Tile.RIVER and tile != Tile.MOUNTAIN) or _bridged.has(cell) or _decks.has(cell) or _fords.has(cell)

func is_swimmable(cell: Vector2i) -> bool:
	return is_water(cell) and not is_bridged(cell) and not _fords.has(cell) and not _dams.has(cell)


## Water, whether a bridge lies over it or not.
func is_water(cell: Vector2i) -> bool:
	return contains_cell(cell) and _terrain_value(cell) in [Tile.WATER, Tile.RIVER]


## Shallow water: a small body on its own. People dig a trench deep, and it does not make the puddle beside it any deeper.
func is_puddle(cell: Vector2i) -> bool:
	if not _natural_water(cell):
		return false
	if not _puddles.has(cell):
		var body: Dictionary[Vector2i, bool] = {cell: true}
		var queue: Array[Vector2i] = [cell]
		while not queue.is_empty() and body.size() <= PUDDLE_CELLS:
			var from: Vector2i = queue.pop_back()
			for side in DIRECTIONS:
				var next := from + side
				if not body.has(next) and _natural_water(next):
					body[next] = true
					queue.append(next)
		for wet in body:
			_puddles[wet] = body.size() <= PUDDLE_CELLS
	return _puddles[cell]


## Whether this cell or one beside it is a puddle or the bed of a ford. Everyone on the move asks in every frame, so the answers are kept.
func is_by_puddle(cell: Vector2i) -> bool:
	if not _by_puddles.has(cell):
		var found := false
		for y in range(-1, 2):
			for x in range(-1, 2):
				found = found or is_puddle(cell + Vector2i(x, y)) or is_shallow(cell + Vector2i(x, y))
		_by_puddles[cell] = found
	return _by_puddles[cell]


# The sea around the map counts too, so its last cells inside the border are no puddles.
func _natural_water(cell: Vector2i) -> bool:
	return not _trenches.has(cell) and _terrain_value(cell) in [Tile.WATER, Tile.RIVER]


## Any land a player can stand on. Marshes look like the ground around them, so they are not an exception.
func is_buildable(cell: Vector2i) -> bool:
	return is_walkable(cell) and not is_bridged(cell) and not _fords.has(cell)


func team_start(team: int) -> Vector2i:
	return TEAM_STARTS.get(team, NO_START) if layout_revision == LARGE_LAYOUT else NO_START


func find_spawn(ordinal: int) -> Vector2i:
	var index := maxi(ordinal, 0)
	if layout_revision >= COMPACT_LAYOUT:
		index %= COMPACT_SPAWN_SLOTS
	var ring := ceili(sqrt(float(index + 1))) - 1
	var offset := index - ring * ring
	if offset < ring:
		return Vector2i(ring, offset) * SPAWN_SPACING
	return Vector2i(offset - ring, ring) * SPAWN_SPACING


# Searches ask for thousands of neighboring cells in a row, so the last piece of land stays at hand.
func _terrain_value(cell: Vector2i) -> int:
	var inside := Vector2i(cell.x & CHUNK_MASK, cell.y & CHUNK_MASK)
	var corner := cell - inside
	if corner != _near_corner:
		_near_terrain = get_chunk(corner / CHUNK_SIZE)["terrain"]
		_near_corner = corner
	return _near_terrain[inside.y * CHUNK_SIZE + inside.x]


func _local_index(cell: Vector2i) -> int:
	return (cell.y & CHUNK_MASK) * CHUNK_SIZE + (cell.x & CHUNK_MASK)


func _generate_chunk(chunk: Vector2i) -> Dictionary:
	var tiles := PackedByteArray()
	var deposits := PackedByteArray()
	tiles.resize(CHUNK_SIZE * CHUNK_SIZE)
	deposits.resize(CHUNK_SIZE * CHUNK_SIZE)
	var origin := chunk * CHUNK_SIZE
	var bounds := map_bounds()
	if bounds.has_area() and not bounds.intersects(Rect2i(origin, Vector2i.ONE * CHUNK_SIZE)):
		tiles.fill(Tile.WATER)
		var ocean := {"terrain": tiles, "resources": deposits}
		ocean.make_read_only()
		return ocean
	var candidates := _resource_candidates(origin)
	for y in range(CHUNK_SIZE):
		for x in range(CHUNK_SIZE):
			var cell := origin + Vector2i(x, y)
			var local_index := y * CHUNK_SIZE + x
			var tile := _base_tile(cell)
			tiles[local_index] = tile
			var reserved := _reserved_source(cell, tile)
			if reserved != Deposit.EMPTY:
				deposits[local_index] = reserved
			elif candidates.has(cell) and _respects_spacing(cell, candidates):
				deposits[local_index] = candidates[cell]
	var result := {"terrain": tiles, "resources": deposits}
	result.make_read_only()
	return result


func _base_tile(cell: Vector2i) -> int:
	if not contains_cell(cell):
		return Tile.WATER
	var original := _starter_tile(cell)
	if layout_revision >= RESOURCE_LAYOUT:
		var offset := _starter_offset(cell)
		if _starting_sources.has(offset):
			var kind: int = _starting_sources[offset]
			if kind == Deposit.WOOD:
				return Tile.FOREST
			if kind == Deposit.STONE:
				return Tile.HILL
			return Tile.PLAIN
		if layout_revision >= SETTLEMENT_LAYOUT and starter_pond(offset):
			return Tile.WATER
		if layout_revision >= SETTLEMENT_LAYOUT and _manhattan(offset, Vector2i.ZERO) <= 9:
			return Tile.PLAIN
		if layout_revision == RESOURCE_LAYOUT:
			if absi(offset.x - 5) <= 1 and offset.y >= -7 and offset.y <= -5:
				return Tile.WATER
			if absi(offset.x - 5) <= 2 and offset.y >= -8 and offset.y <= -4:
				return Tile.PLAIN
		if cell.x <= -30 and cell.x >= -39 and cell.y >= -3 and cell.y <= -2:
			return Tile.HILL
		if cell.x <= -42 and cell.x >= -48 and cell.y >= 1 and cell.y <= 4:
			return Tile.PLAIN
		if _is_road(cell):
			return Tile.PLAIN
	return original if original >= 0 else _natural_tile(cell)


func _starter_offset(cell: Vector2i) -> Vector2i:
	var slot := Vector2i(roundi(float(cell.x) / SPAWN_SPACING), roundi(float(cell.y) / SPAWN_SPACING))
	if slot.x < 0 or slot.y < 0:
		return NO_START
	return cell - slot * SPAWN_SPACING


func _inside_clearing(offset: Vector2i) -> bool:
	return absi(offset.x) <= 4 and absi(offset.y) <= 4 and _manhattan(offset, Vector2i.ZERO) <= 6

func starter_pond(offset: Vector2i) -> bool:
	return offset.x >= 3 and offset.x <= 7 and offset.y >= -7 and offset.y <= -5

func _is_road(cell: Vector2i) -> bool:
	if _inside_clearing(_starter_offset(cell)):
		return false
	if cell.x >= 0 and cell.x <= SPAWN_SPACING and cell.y >= 0 and cell.y <= SPAWN_SPACING:
		if mini(cell.x, SPAWN_SPACING - cell.x) <= 1 or mini(cell.y, SPAWN_SPACING - cell.y) <= 1:
			return true
	if layout_revision < RESOURCE_LAYOUT:
		return false
	if cell.x < 0 and cell.x >= -48 and absi(cell.y) <= 1:
		return true
	return cell.x >= 0 and cell.y >= 0 and (posmod(cell.x, SPAWN_SPACING) == 0 or posmod(cell.y, SPAWN_SPACING) == 0)


func _starter_tile(cell: Vector2i) -> int:
	var offset := _starter_offset(cell)
	if _inside_clearing(offset):
		if offset in START_WOOD:
			return Tile.FOREST
		if offset in START_STONE:
			return Tile.HILL
		return Tile.PLAIN
	# Keep the four nearest clearings connected even when a river cuts through the region.
	if cell.x >= 0 and cell.x <= SPAWN_SPACING and cell.y >= 0 and cell.y <= SPAWN_SPACING:
		if mini(cell.x, SPAWN_SPACING - cell.x) <= 1 or mini(cell.y, SPAWN_SPACING - cell.y) <= 1:
			return Tile.PLAIN
	return -1


func _fill_starting_sources() -> void:
	for cell in START_WOOD:
		_starting_sources[cell] = Deposit.WOOD
	for cell in START_STONE:
		_starting_sources[cell] = Deposit.STONE
	var requirements: Dictionary = RESOURCE_LAYOUT_BUDGET if layout_revision == RESOURCE_LAYOUT else Economy.starter_requirements()
	var order := ["reed", "clay", "wood", "stone", "fiber", "branch", "loose_stone", "seeds", "herbs", "cotton", "iron_ore"]
	for kind in order:
		var code := RESOURCE_NAMES.find(kind)
		if not requirements.has(kind):
			continue
		var rule: Dictionary = Resources.RULES[kind]
		var required := ceili(float(requirements[kind]) / float(rule.amount.x))
		for claimed in _starting_sources.values():
			if int(claimed) == code:
				required -= 1
		var eligible := _starter_candidates(kind)
		for cell in eligible:
			if required <= 0:
				break
			if _starting_sources.has(cell) or not _start_spacing_free(cell, code, int(rule.spacing)):
				continue
			_starting_sources[cell] = code
			required -= 1


func _starter_candidates(kind: String) -> Array[Vector2i]:
	if layout_revision >= SETTLEMENT_LAYOUT:
		return _settlement_starter_candidates(kind)
	if kind in ["reed", "clay"]:
		return START_REED.duplicate()
	var eligible: Array[Vector2i] = []
	for y in range(-4, 7):
		for x in range(-6, 7):
			var offset := Vector2i(x, y)
			# Keep the axes open for access and for buildings near the entry point.
			if x == 0 or y == 0 or (not _inside_clearing(offset) and (absi(x) < 2 or absi(y) < 2
					or _manhattan(offset, Vector2i.ZERO) > 8)):
				continue
			if (kind == "wood" and x > 0) or (kind == "stone" and x < 0):
				continue
			eligible.append(offset)
	return _nearest_first(eligible, kind)

func _settlement_starter_candidates(kind: String) -> Array[Vector2i]:
	var eligible: Array[Vector2i] = []
	for y in range(-9, 10):
		for x in range(-9, 10):
			var offset := Vector2i(x, y)
			if kind in ["reed", "clay"]:
				if not starter_pond(offset) and DIRECTIONS.any(func(step: Vector2i) -> bool: return starter_pond(offset + step)):
					eligible.append(offset)
				continue
			if x == 0 or y == 0 or (x == 1 and absi(y) <= 4) or _manhattan(offset, Vector2i.ZERO) > 9:
				continue
			if starter_pond(offset) or (kind == "wood" and x > 0) or (kind == "stone" and x < 0):
				continue
			eligible.append(offset)
	return _nearest_first(eligible, kind)

func _nearest_first(eligible: Array[Vector2i], kind: String) -> Array[Vector2i]:
	var salt := RESOURCE_NAMES.find(kind) * 1439
	eligible.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _manhattan(a, Vector2i.ZERO) * 1000000 + _roll(a, salt, 1000000) < (
			_manhattan(b, Vector2i.ZERO) * 1000000 + _roll(b, salt, 1000000)))
	return eligible

func _start_spacing_free(cell: Vector2i, code: int, spacing: int) -> bool:
	for other: Vector2i in _starting_sources:
		if _starting_sources[other] == code and _manhattan(cell, other) < spacing:
			return false
	return true


func _reserved_source(cell: Vector2i, tile: int) -> int:
	if not contains_cell(cell):
		return Deposit.EMPTY
	if layout_revision >= RESOURCE_LAYOUT:
		if cell in WEST_IRON:
			return RESOURCE_NAMES.find("iron_ore")
		if cell in WEST_COTTON:
			return RESOURCE_NAMES.find("cotton")
		return int(_starting_sources.get(_starter_offset(cell), Deposit.EMPTY))
	var starter := _starter_tile(cell)
	if starter == Tile.FOREST:
		return Deposit.WOOD
	if starter == Tile.HILL:
		return Deposit.STONE
	if starter >= 0:
		return Deposit.EMPTY
	return _natural_deposit(cell, tile)


func _natural_tile(cell: Vector2i) -> int:
	var height := _elevation.get_noise_2d(cell.x, cell.y)
	if height < -0.37:
		return Tile.WATER
	if height > 0.48:
		return Tile.MOUNTAIN
	var channel := _channels.get_noise_2d(cell.x, cell.y)
	var moisture := _moisture.get_noise_2d(cell.x, cell.y)
	if absf(channel) < 0.035 and height < 0.18:
		return Tile.RIVER
	if height > 0.23:
		return Tile.HILL
	if height < -0.10 and moisture > 0.23:
		return Tile.SWAMP
	if moisture > 0.10:
		return Tile.FOREST
	return Tile.PLAIN


func _natural_deposit(cell: Vector2i, tile: int) -> int:
	var roll := posmod(hash(Vector3i(cell.x, cell.y, _world_seed)), 100)
	match tile:
		Tile.FOREST:
			if roll < 36:
				return Deposit.WOOD
		Tile.HILL:
			if roll < 25:
				return Deposit.STONE
		Tile.PLAIN:
			if roll < 3:
				return Deposit.WOOD
			if roll < 5:
				return Deposit.STONE
		Tile.SWAMP:
			if roll < 8:
				return Deposit.WOOD
	return Deposit.EMPTY


func _resource_candidates(origin: Vector2i) -> Dictionary:
	var candidates := {}
	var margin := Vector2i.ONE * _resource_margin
	var first := _group_coord(origin - margin)
	var last := _group_coord(origin + Vector2i.ONE * (CHUNK_SIZE - 1) + margin)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var block := Vector2i(x, y)
			if not _candidate_blocks.has(block):
				if _candidate_blocks.size() >= CANDIDATE_CACHE_LIMIT:
					_candidate_blocks.erase(_candidate_blocks.keys()[0])
				_candidate_blocks[block] = _build_candidate_block(block)
			candidates.merge(_candidate_blocks[block])
	return candidates


func _build_candidate_block(block: Vector2i) -> Dictionary:
	var candidates := {}
	var suitable: Array[Dictionary] = []
	var origin := block * GROUP_SIDE
	for y in range(GROUP_SIDE):
		for x in range(GROUP_SIDE):
			var cell := origin + Vector2i(x, y)
			var tile := _base_tile(cell)
			if not _walkable_tile(tile) or _is_road(cell) or _inside_clearing(_starter_offset(cell)):
				continue
			if _reserved_source(cell, tile) != Deposit.EMPTY:
				continue
			var wet := tile == Tile.SWAMP
			var rocky := tile == Tile.HILL
			var shore := false
			var accessible := false
			for direction in DIRECTIONS:
				var neighbor := _base_tile(cell + direction)
				shore = shore or neighbor in [Tile.WATER, Tile.RIVER] or (neighbor == Tile.SWAMP and tile != Tile.SWAMP)
				rocky = rocky or neighbor in [Tile.HILL, Tile.MOUNTAIN]
				accessible = accessible or _walkable_tile(neighbor)
			if accessible:
				suitable.append({"cell": cell, "terrain": TERRAIN_NAMES[tile], "rocky": rocky, "shore": shore, "wet": wet or shore})
	for code in range(1, RESOURCE_NAMES.size()):
		if layout_revision == LEGACY_LAYOUT and code in [Deposit.WOOD, Deposit.STONE]:
			continue
		_place_candidate_group(block, candidates, suitable, code)
	return candidates


func _place_candidate_group(block: Vector2i, candidates: Dictionary, suitable: Array[Dictionary], code: int) -> void:
	var rule: Dictionary = Resources.RULES[RESOURCE_NAMES[code]]
	var grouping: Vector2i = rule.group
	var eligible: Array[Vector2i] = []
	var weight_total := 0
	var salt := code * 10007
	for entry in suitable:
		var weight := _placement_weight(entry, rule)
		if weight <= 0:
			continue
		var cell: Vector2i = entry.cell
		if grouping.y == 1:
			if _roll(cell, salt, 1000) < weight:
				_record_candidate(candidates, cell, code)
			continue
		eligible.append(cell)
		weight_total += weight
	if grouping.y == 1 or eligible.is_empty():
		return
	var quantity := _within_range(block, salt + 211, grouping)
	if _roll(block, salt + 35, 1000 * quantity) >= weight_total:
		return
	var center := block * GROUP_SIDE + Vector2i(_roll(block, salt + 613, GROUP_SIDE), _roll(block, salt + 877, GROUP_SIDE))
	eligible.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(center) * 10000 + _roll(a, salt + 73, 10000) < (
			b.distance_squared_to(center) * 10000 + _roll(b, salt + 73, 10000)))
	var selected: Array[Vector2i] = []
	var spacing := int(rule.spacing)
	for cell in eligible:
		if selected.any(func(other: Vector2i) -> bool: return _manhattan(cell, other) < spacing):
			continue
		_record_candidate(candidates, cell, code)
		selected.append(cell)
		if selected.size() >= quantity:
			break


func _placement_weight(entry: Dictionary, rule: Dictionary) -> int:
	if entry.terrain not in rule.tiles:
		return 0
	if rule.get("shore", false) and not entry.shore:
		return 0
	if rule.get("wet", false) and not entry.wet:
		return 0
	if rule.get("rocky", false) and not entry.rocky:
		return 0
	var cell := Vector2i(entry.cell)
	if cell.length() < float(rule.get("min_distance", 0)):
		return 0
	var spacing := int(rule.get("min_from_clearing", 0))
	if spacing > 0:
		var slot := Vector2i(maxi(0, roundi(float(cell.x) / SPAWN_SPACING)),
			maxi(0, roundi(float(cell.y) / SPAWN_SPACING)))
		if _manhattan(cell, slot * SPAWN_SPACING) < spacing:
			return 0
	return int(rule.density.get(entry.terrain, 0))


func _record_candidate(candidates: Dictionary, cell: Vector2i, code: int) -> void:
	if not candidates.has(cell) or _roll(cell, code * 941, 1000000) < _roll(cell, int(candidates[cell]) * 941, 1000000):
		candidates[cell] = code


func _respects_spacing(cell: Vector2i, candidates: Dictionary) -> bool:
	var code := int(candidates[cell])
	var spacing := int(Resources.RULES[RESOURCE_NAMES[code]].spacing)
	var priority := _roll(cell, 21991 + code, 1000000)
	for y in range(1 - spacing, spacing):
		for x in range(1 - spacing, spacing):
			var offset := Vector2i(x, y)
			if offset == Vector2i.ZERO or absi(x) + absi(y) >= spacing:
				continue
			var other := cell + offset
			if _reserved_source(other, _base_tile(other)) == code:
				return false
			if int(candidates.get(other, Deposit.EMPTY)) != code:
				continue
			var rival := _roll(other, 21991 + code, 1000000)
			if rival < priority or (rival == priority and (y < 0 or (y == 0 and x < 0))):
				return false
	return true


func _group_coord(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / GROUP_SIDE), floori(float(cell.y) / GROUP_SIDE))


func _walkable_tile(tile: int) -> bool:
	return tile not in [Tile.WATER, Tile.RIVER, Tile.MOUNTAIN]


func _roll(cell: Vector2i, salt: int, limit: int) -> int:
	return posmod(hash(Vector3i(cell.x, cell.y, _world_seed ^ salt)), limit)


func _within_range(cell: Vector2i, salt: int, limits: Vector2i) -> int:
	return limits.x + _roll(cell, salt, limits.y - limits.x + 1)


func start_resources(spawn: Vector2i, survey_distance: int = 100) -> Dictionary:
	var nearby := {}
	var units := {}
	var survey_units := {}
	var nearest := {}
	var requirements: Dictionary = Economy.starter_requirements()
	var depths := {spawn: 0}
	var surveyed := {}
	var queue: Array[Vector2i] = [spawn]
	var visited := 0
	# Breadth-first terrain walk gives the actual route distance to an interacting neighbor.
	while visited < queue.size():
		var point := queue[visited]
		visited += 1
		var distance := int(depths[point])
		for direction in DIRECTIONS:
			var cell := point + direction
			if not _walkable_tile(_base_tile(cell)):
				continue
			if not surveyed.has(cell):
				surveyed[cell] = true
				var kind := resource_at(cell)
				if not kind.is_empty():
					var amount := resource_amount(cell, kind)
					survey_units[kind] = int(survey_units.get(kind, 0)) + amount
					if not nearest.has(kind):
						nearest[kind] = distance
					if distance <= STARTER_REACH:
						nearby[kind] = int(nearby.get(kind, 0)) + 1
						units[kind] = int(units.get(kind, 0)) + amount
			if distance < survey_distance and not depths.has(cell):
				depths[cell] = distance + 1
				queue.append(cell)
	var shortage := {}
	for kind in requirements:
		var missing := int(requirements[kind]) - int(units.get(kind, 0))
		if missing > 0:
			shortage[kind] = missing
	return {"counts": nearby, "units": units, "required": requirements, "shortage": shortage,
		"nearest": nearest, "survey_units": survey_units}


func find_path(
	start: Vector2i, goal: Vector2i, blocked: Dictionary = {}, max_nodes: int = 400,
	area_center := Vector2i.ZERO, area_radius := 0, ice: RefCounted = null, avoided := Callable()
) -> Array[Vector2i]:
	var distance := _manhattan(start, goal)
	# Who may cross the ice may also have to leave the water.
	if start == goal or distance > max_nodes or not (is_walkable(start) or (ice != null and is_swimmable(start))):
		return []
	if blocked.has(goal) or not (is_walkable(goal) or (ice != null and ice.is_trusted(goal))):
		return []
	var area_limit := area_radius * area_radius
	if area_radius > 0 and goal.distance_squared_to(area_center) > area_limit:
		return []
	var frontier: Array[Vector4i] = [_queue_entry(start, 0, distance)]
	var reached := {start: 0}
	var previous: Dictionary = {}
	var expanded := 0
	while not frontier.is_empty():
		var entry := _take_open(frontier)
		var cell := Vector2i(entry.x, entry.y)
		if entry.z != reached[cell]:
			continue
		if cell == goal:
			var path: Array[Vector2i] = []
			while cell != start:
				path.append(cell)
				cell = previous[cell]
			path.reverse()
			return path
		if expanded >= max_nodes:
			break
		expanded += 1
		var cost := entry.z + 1
		for direction in DIRECTIONS:
			var neighbor := cell + direction
			if area_radius > 0:
				var next_distance := neighbor.distance_squared_to(area_center)
				# A resident already outside the area can walk back toward it.
				if next_distance > area_limit and next_distance >= cell.distance_squared_to(area_center):
					continue
			if cost >= int(reached.get(neighbor, max_nodes + 1)):
				continue
			if blocked.has(neighbor) or not (is_walkable(neighbor) or (ice != null and ice.is_trusted(neighbor))):
				continue
			if avoided.is_valid() and neighbor != goal and avoided.call(neighbor):
				continue
			if is_deck_edge(cell, neighbor):
				continue
			reached[neighbor] = cost
			previous[neighbor] = cell
			_push_open(frontier, _queue_entry(neighbor, cost, _manhattan(neighbor, goal)))
	return []


func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _queue_entry(cell: Vector2i, cost: int, remaining: int) -> Vector4i:
	# The low bits break ties in favor of the node nearer the goal.
	return Vector4i(cell.x, cell.y, cost, (cost + remaining) * 256 + mini(remaining, 255))


func _push_open(heap: Array[Vector4i], entry: Vector4i) -> void:
	var index := heap.size()
	heap.append(entry)
	while index > 0:
		var parent := (index - 1) >> 1
		if heap[parent].w <= entry.w:
			break
		heap[index] = heap[parent]
		index = parent
	heap[index] = entry


func _take_open(heap: Array[Vector4i]) -> Vector4i:
	var first := heap[0]
	var last: Vector4i = heap.pop_back()
	if heap.is_empty():
		return first
	var index := 0
	var child := 1
	while child < heap.size():
		var right := child + 1
		if right < heap.size() and heap[right].w < heap[child].w:
			child = right
		if heap[child].w >= last.w:
			break
		heap[index] = heap[child]
		index = child
		child = 2 * index + 1
	heap[index] = last
	return first
