extends RefCounted

const World = preload("res://scripts/world_system.gd")
const SIDE := World.CHUNK_SIZE
const CHUNK_BYTES := SIDE * SIDE / 8
const LEGACY_RADIUS := 64
const PLAYER_RADIUS := 24
const RESIDENT_RADIUS := 9
## The outline of the sight circles follows the cells. Shrinking the mask and stretching it back this often
## smears it over several of them. More passes make the slope longer and the circle rounder.
const SOFT_PASSES := 4
const MOVING_GROUPS := ["players", "npcs", "bandits", "animals", "drops", "captives"]

var bounds := Rect2i()
var texture: ImageTexture
var revision := 0
var _image: Image
var _memory: Image
var _explored: Dictionary = {}
var _sight: Array = []
var _softening := -1
var _pending: Image

func apply_snapshot(fog: Dictionary, overlap_rendering := false) -> bool:
	finish_texture()
	var area: Rect2i = fog.get("bounds", Rect2i())
	var explored: Dictionary = fog.get("explored", {})
	var sight: Array = fog.get("sight", [])
	if bounds == area and _explored == explored and _sight == sight:
		return false
	var recentered := bounds != area
	bounds = area
	revision += 1
	if not area.has_area():
		_explored = explored
		_sight = sight
		_memory = null
		_image = null
		texture = null
		return true
	# Keep remembered ground (R) separate from the moving sight circles (R + G).
	# Only new or edited chunks need unpacking. A legacy window may move between snapshots.
	if recentered or _memory == null:
		_memory = Image.create(area.size.x, area.size.y, false, Image.FORMAT_RG8)
		_explored = {}
	for chunk: Vector2i in _explored:
		if not explored.has(chunk):
			_memory.fill_rect(Rect2i(chunk * SIDE - area.position, Vector2i.ONE * SIDE), Color.BLACK)
	for chunk: Vector2i in explored:
		var bitmap: PackedByteArray = explored[chunk]
		if _explored.get(chunk) != bitmap:
			_remember(chunk, bitmap)
	_explored = explored.duplicate()
	_sight = sight.duplicate()
	_image = _memory.duplicate()
	for disc: Vector3i in sight:
		var center := Vector2i(disc.x, disc.y)
		var radius := disc.z
		var clipped := area.intersection(_disc_bounds(center, radius))
		for y in range(clipped.position.y, clipped.end.y):
			var reach := _reach(radius, y - center.y)
			_image.fill_rect(Rect2i(center.x - reach - area.position.x, y - area.position.y, 2 * reach + 1, 1), Color.WHITE)
	# The rules already have the exact mask. Blur a private copy while the
	# main thread places actors, then publish both maps in the same frame.
	if overlap_rendering and not recentered:
		_pending = _image.duplicate()
		_softening = WorkerThreadPool.add_task(_blur.bind(_pending), true, "Fog edges")
	else:
		texture = ImageTexture.create_from_image(_softened(_image))
	return true

func finish_texture() -> void:
	if _softening == -1:
		return
	WorkerThreadPool.wait_for_task_completion(_softening)
	_softening = -1
	texture = ImageTexture.create_from_image(_pending)
	_pending = null

func _remember(chunk: Vector2i, bitmap: PackedByteArray) -> void:
	var pixels := PackedByteArray()
	pixels.resize(SIDE * SIDE * 2)
	for byte in CHUNK_BYTES:
		var bits := bitmap[byte]
		if bits == 0:
			continue
		for bit in 8:
			if bits & (1 << bit):
				pixels[(byte * 8 + bit) * 2] = 255
	var patch := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RG8, pixels)
	_memory.blit_rect(patch, Rect2i(0, 0, SIDE, SIDE), chunk * SIDE - bounds.position)

## Half of a horizontal row through a sight circle, excluding the centre.
static func _reach(radius: int, offset: int) -> int:
	return floori(sqrt(radius * radius - offset * offset))

## A copy without steps along its outlines. Half the size is enough for it. The rules keep the exact cells.
static func _softened(exact: Image) -> Image:
	var soft: Image = exact.duplicate()
	_blur(soft)
	return soft

static func _blur(soft: Image) -> void:
	var size := Vector2(soft.get_size())
	var half := Vector2i((size * 0.5).ceil())
	var quarter := Vector2i((size * 0.25).ceil())
	soft.resize(half.x, half.y, Image.INTERPOLATE_BILINEAR)
	for _index in SOFT_PASSES:
		soft.resize(quarter.x, quarter.y, Image.INTERPOLATE_BILINEAR)
		soft.resize(half.x, half.y, Image.INTERPOLATE_CUBIC)

func is_explored(tile: Vector2i) -> bool:
	return _image == null or (bounds.has_point(tile) and _image.get_pixelv(tile - bounds.position).r > 0.5)

func is_visible(tile: Vector2i) -> bool:
	return _image == null or (bounds.has_point(tile) and _image.get_pixelv(tile - bounds.position).g > 0.5)

static func snapshot_bounds(world: RefCounted, center: Vector2i) -> Rect2i:
	var area: Rect2i = world.map_bounds()
	return area if area.has_area() else _disc_bounds(center, LEGACY_RADIUS)

static func world_limits(world: RefCounted) -> Rect2i:
	var area: Rect2i = world.map_bounds()
	return area if area.has_area() else Rect2i(-20000, -20000, 40001, 40001)

static func is_in_sight(tile: Vector2i, sight: Array) -> bool:
	for disc: Vector3i in sight:
		if tile.distance_squared_to(Vector2i(disc.x, disc.y)) <= disc.z * disc.z:
			return true
	return false

static func has_explored(tile: Vector2i, explored: Dictionary) -> bool:
	var chunk := _chunk(tile)
	var bitmap: PackedByteArray = explored.get(chunk, PackedByteArray())
	return bitmap.size() == CHUNK_BYTES and is_marked(bitmap, tile - chunk * SIDE)

## Marks everything in sight as known and tells whether any of it is new.
static func survey(history: Dictionary, sight: Array, limits: Rect2i) -> bool:
	var learned := false
	for disc: Vector3i in sight:
		var center := Vector2i(disc.x, disc.y)
		var disc_bounds := _disc_bounds(center, disc.z).intersection(limits)
		if not disc_bounds.has_area():
			continue
		var first := _chunk(disc_bounds.position)
		var last := _chunk(disc_bounds.end - Vector2i.ONE)
		for cy in range(first.y, last.y + 1):
			for cx in range(first.x, last.x + 1):
				var chunk := Vector2i(cx, cy)
				var key := _key(chunk)
				var bitmap := _decode(history.get(key, ""))
				bitmap.resize(CHUNK_BYTES)
				var dirty := false
				var origin := chunk * SIDE
				var area := disc_bounds.intersection(Rect2i(origin, Vector2i(SIDE, SIDE)))
				for y in range(area.position.y, area.end.y):
					var reach := _reach(disc.z, y - center.y)
					var left := maxi(center.x - reach, area.position.x) - origin.x
					var right := mini(center.x + reach + 1, area.end.x) - origin.x
					if left >= right:
						continue
					# One row of the saved 16×16 chunk bitmap occupies two bytes.
					var offset := (y - origin.y) * 2
					var row := bitmap.decode_u16(offset)
					var mask := (1 << right) - (1 << left)
					if (row | mask) != row:
						bitmap.encode_u16(offset, row | mask)
						dirty = true
				if dirty:
					history[key] = Marshalls.raw_to_base64(bitmap)
					learned = true
	return learned

static func chunks_in(history: Dictionary, area: Rect2i) -> Dictionary:
	var result := {}
	var first := _chunk(area.position)
	var last := _chunk(area.end - Vector2i.ONE)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var chunk := Vector2i(x, y)
			var bitmap := _decode(history.get(_key(chunk), ""))
			if bitmap.size() == CHUNK_BYTES:
				result[chunk] = bitmap
	return result

static func _disc_bounds(center: Vector2i, radius: int) -> Rect2i:
	return Rect2i(center - Vector2i.ONE * radius, Vector2i.ONE * (radius * 2 + 1))

static func _chunk(tile: Vector2i) -> Vector2i:
	return Vector2i(floori(float(tile.x) / SIDE), floori(float(tile.y) / SIDE))

static func _key(chunk: Vector2i) -> String:
	return "%d,%d" % [chunk.x, chunk.y]

static func _decode(value: Variant) -> PackedByteArray:
	if value is String and not value.is_empty():
		var bitmap := Marshalls.base64_to_raw(value)
		if bitmap.size() == CHUNK_BYTES:
			return bitmap
	return PackedByteArray()

## Whether the bitmap of a chunk knows a tile, counted from the corner of the chunk.
static func is_marked(bitmap: PackedByteArray, local: Vector2i) -> bool:
	var index := local.y * SIDE + local.x
	return (bitmap[index >> 3] & (1 << (index & 7))) != 0
