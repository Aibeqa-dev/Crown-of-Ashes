extends RefCounted
## Where mist gathers: over the water and between the trees. A small soft mask around the camera for the mist shader.
## The land is read a few rows a frame, so nobody notices when the mask moves.

const WINDOW := 96
const MOVE := 16
const STEP := 2
const SIDE := WINDOW / STEP
const ROWS_A_FRAME := 3
const WATER := 1.0
const FOREST := 0.62
## The mask is shrunk to this size and drawn smoothly again, which spreads the mist over the banks.
const SOFT := 12

var texture: ImageTexture
## The corner of the mask in cells.
var origin := Vector2.ZERO
var _corner := Vector2i.MAX
var _row := SIDE
var _image := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_R8)

## Returns whether a new mask is ready.
func follow(world: RefCounted, center: Vector2) -> bool:
	var corner := Vector2i((center / MOVE).round()) * MOVE - Vector2i.ONE * (WINDOW / 2)
	if corner != _corner:
		_corner = corner
		_row = 0
	if _row >= SIDE:
		return false
	for row in range(_row, mini(_row + ROWS_A_FRAME, SIDE)):
		for column in SIDE:
			_image.set_pixel(column, row, Color(_wet(world, corner + Vector2i(column, row) * STEP), 0.0, 0.0))
	_row += ROWS_A_FRAME
	if _row < SIDE:
		return false
	var soft := _image.duplicate() as Image
	soft.resize(SOFT * 2, SOFT * 2, Image.INTERPOLATE_BILINEAR)
	soft.resize(SOFT, SOFT, Image.INTERPOLATE_BILINEAR)
	soft.resize(SIDE, SIDE, Image.INTERPOLATE_CUBIC)
	if texture == null:
		texture = ImageTexture.create_from_image(soft)
	else:
		texture.update(soft)
	origin = Vector2(corner)
	return true

static func _wet(world: RefCounted, cell: Vector2i) -> float:
	if world.is_water(cell):
		return WATER
	match world.terrain(cell):
		"swamp": return WATER
		"forest": return FOREST
	return 0.0
