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
var _explored: Dictionary = {}
var _sight: Array = []

func apply_snapshot(fog: Dictionary) -> bool:
	var area: Rect2i = fog.get("bounds", Rect2i())
	var explored: Dictionary = fog.get("explored", {})
	var sight: Array = fog.get("sight", [])
	if bounds == area and _explored == explored and _sight == sight:
		return false
	bounds = area
	_explored = explored
	_sight = sight
	revision += 1
	if not area.has_area():
		_image = null
		texture = null
		return true
	# R is remembered terrain and G is the view shared by the player and residents.
	var pixels := PackedByteArray()
	pixels.resize(area.size.x * area.size.y * 2)
	for chunk: Vector2i in explored:
		var bitmap: PackedByteArray = explored[chunk]
		var tile_origin := chunk * SIDE
		var clipped := area.intersection(Rect2i(tile_origin, Vector2i(SIDE, SIDE)))
		for y in range(clipped.position.y, clipped.end.y):
			for x in range(clipped.position.x, clipped.end.x):
				var tile := Vector2i(x, y)
				if _marked(bitmap, tile - tile_origin):
					pixels[_pixel_index(tile)] = 255
	for disc: Vector3i in sight:
		var center := Vector2i(disc.x, disc.y)
		var radius := disc.z
		var clipped := area.intersection(_disc_bounds(center, radius))
		for y in range(clipped.position.y, clipped.end.y):
			for x in range(clipped.position.x, clipped.end.x):
				var tile := Vector2i(x, y)
				if tile.distance_squared_to(center) <= radius * radius:
					var index := _pixel_index(tile)
					pixels[index] = 255
					pixels[index + 1] = 255
	_image = Image.create_from_data(area.size.x, area.size.y, false, Image.FORMAT_RG8, pixels)
	# A new texture every time: the world fades from the old one to it.
	texture = ImageTexture.create_from_image(_softened(_image))
	return true

## A copy without steps along its outlines. Half the size is enough for it. The rules keep the exact cells.
static func _softened(exact: Image) -> Image:
	var size := Vector2(exact.get_size())
	var half := Vector2i((size * 0.5).ceil())
	var quarter := Vector2i((size * 0.25).ceil())
	var soft: Image = exact.duplicate()
	soft.resize(half.x, half.y, Image.INTERPOLATE_BILINEAR)
	for _index in SOFT_PASSES:
		soft.resize(quarter.x, quarter.y, Image.INTERPOLATE_BILINEAR)
		soft.resize(half.x, half.y, Image.INTERPOLATE_CUBIC)
	return soft

func is_explored(tile: Vector2i) -> bool:
	return _image == null or (bounds.has_point(tile) and _image.get_pixelv(tile - bounds.position).r > 0.5)

func is_visible(tile: Vector2i) -> bool:
	return _image == null or (bounds.has_point(tile) and _image.get_pixelv(tile - bounds.position).g > 0.5)

func _pixel_index(tile: Vector2i) -> int:
	var pixel := tile - bounds.position
	return (pixel.y * bounds.size.x + pixel.x) * 2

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
	return bitmap.size() == CHUNK_BYTES and _marked(bitmap, tile - chunk * SIDE)

static func survey(history: Dictionary, sight: Array, limits: Rect2i) -> void:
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
					for x in range(area.position.x, area.end.x):
						var tile := Vector2i(x, y)
						if tile.distance_squared_to(center) > disc.z * disc.z:
							continue
						var local := tile - origin
						var index := local.y * SIDE + local.x
						var byte := index >> 3
						var mask := 1 << (index & 7)
						if (bitmap[byte] & mask) == 0:
							bitmap[byte] |= mask
							dirty = true
				if dirty:
					history[key] = Marshalls.raw_to_base64(bitmap)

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

static func _marked(bitmap: PackedByteArray, local: Vector2i) -> bool:
	var index := local.y * SIDE + local.x
	return (bitmap[index >> 3] & (1 << (index & 7))) != 0
