extends MeshInstance3D
## An arrow over the ground beside the tree that the hero is about to chop. It lies where the trunk will fall,
## as long as the trunk itself, and turns red when the hero stands in its way.

const Falls = preload("res://scripts/tree_falls.gd")
const SAFE := Color("e0a23a")
const DANGER := Color("d92f1a")
const FOOT := 0.55
const HEAD := 0.75
const SHAFT_WIDTH := 0.13
const HEAD_WIDTH := 0.40
const LIFT := 0.34
const THICKNESS := 0.11
const PARTS := 6

## Returns the place on the ground under a point of the map.
var ground: Callable
var _shown := []
var _paint := StandardMaterial3D.new()

func _init() -> void:
	mesh = ImmediateMesh.new()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.vertex_color_use_as_albedo = true
	_paint.vertex_color_is_srgb = true
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = _paint
	hide()

func point_from(cell: Vector2i, angle: float, length: float, hero: Vector2, revision: int) -> void:
	var danger := _threatens(Vector2(cell), Vector2.from_angle(angle), length, hero)
	# A turn of half a degree cannot be seen, so the mesh rests while the hero stands still.
	var wanted := [cell, roundi(angle * 114.0), danger, revision]
	show()
	if wanted == _shown:
		return
	_shown = wanted
	position = ground.call(Vector2(cell))
	_shape(Vector2(cell), Vector2.from_angle(angle), length, DANGER if danger else SAFE)

func clear() -> void:
	hide()

static func _threatens(cell: Vector2, way: Vector2, length: float, hero: Vector2) -> bool:
	var along := (hero - cell).dot(way)
	return along > Falls.CLEAR_OF_STUMP and Geometry2D.get_closest_point_to_segment(hero, cell, cell + way * length).distance_to(hero) <= Falls.WIDTH

## It follows the slope along its length and has thick sides, so it reads as a solid thing.
func _shape(cell: Vector2, way: Vector2, length: float, tint: Color) -> void:
	var side := way.orthogonal()
	var neck := length - HEAD
	var rows: Array[Vector2] = []
	for index in PARTS + 1:
		rows.append(Vector2(lerpf(FOOT, neck, float(index) / PARTS), SHAFT_WIDTH))
	rows.append(Vector2(neck, HEAD_WIDTH))
	rows.append(Vector2(lerpf(neck, length, 0.5), HEAD_WIDTH * 0.5))
	rows.append(Vector2(length, 0.0))
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for row in rows:
		var middle := cell + way * row.x
		var height: Vector3 = ground.call(middle) - position + Vector3.UP * LIFT
		var aside := Vector3(side.x, 0.0, side.y) * row.y
		left.append(height + aside)
		right.append(height - aside)
	var sheet := mesh as ImmediateMesh
	sheet.clear_surfaces()
	sheet.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var shade := tint.darkened(0.5)
	var down := Vector3.DOWN * THICKNESS
	_quad(sheet, left[0], right[0], left[0] + down, right[0] + down, shade)
	for index in rows.size() - 1:
		_quad(sheet, left[index], left[index + 1], left[index] + down, left[index + 1] + down, shade)
		_quad(sheet, right[index], right[index + 1], right[index] + down, right[index + 1] + down, shade)
		_quad(sheet, left[index], left[index + 1], right[index], right[index + 1], tint)
	sheet.surface_end()

func _quad(sheet: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	sheet.surface_set_color(tint)
	for corner: Vector3 in [a, b, c, b, d, c]:
		sheet.surface_add_vertex(corner)
