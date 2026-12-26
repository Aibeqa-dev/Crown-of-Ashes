extends RefCounted
## The shorts of a new hero, cut from the linen of the bare body. They share its rig, so they bend with every clip.

# The linen ends here, and the shorts hang further down, almost to the knee.
const HEM := 0.66
const LEG_LENGTH := 0.10
const LEG_TOP := 0.76
const WAISTBAND := 0.925
# How far the cloth is from the body, and how much wider a leg gets at the hem.
const EASE := 0.012
const FLARE := 0.13
const THIGH_X := 0.103
const CLOTH := Color("7d5b3c")
const BAND := Color("4f3826")
const LINEN := "legs"

static var _worn: Dictionary[Mesh, ArrayMesh] = {}

## A copy of the drawers of a bare body that is worn over them. Made once per body.
static func worn(bare: Mesh) -> ArrayMesh:
	if not _worn.has(bare):
		_worn[bare] = _cut(bare)
	return _worn[bare]

static func _cut(bare: Mesh) -> ArrayMesh:
	var result := ArrayMesh.new()
	for surface in bare.get_surface_count():
		var material := bare.surface_get_material(surface) as BaseMaterial3D
		if material == null or material.resource_name != LINEN:
			continue
		var arrays := bare.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var above := PackedByteArray()
		above.resize(vertices.size())
		for index in vertices.size():
			var place := vertices[index]
			# A woman has a band of the same linen on the chest.
			above[index] = int(place.y > 1.0)
			var down := clampf((LEG_TOP - place.y) / (LEG_TOP - HEM), 0.0, 1.0)
			var out := place + normals[index] * EASE
			var leg := Vector2(signf(place.x) * THIGH_X, 0.0)
			var around := (Vector2(out.x, out.z) - leg) * (1.0 + FLARE * down) + leg
			# Folds that deepen toward the hem.
			around += Vector2(normals[index].x, normals[index].z) * 0.006 * down * sin(atan2(around.y, around.x - leg.x) * 7.0)
			vertices[index] = Vector3(around.x, out.y - LEG_LENGTH * down, around.y)
			var grain := clampf(colors[index].get_luminance() / 0.62, 0.72, 1.18)
			var paint := (BAND if place.y > WAISTBAND or place.y < HEM + 0.02 else CLOTH).srgb_to_linear()
			colors[index] = Color(paint.r * grain, paint.g * grain, paint.b * grain)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for corner in range(0, indices.size(), 3):
			if not (above[indices[corner]] or above[indices[corner + 1]] or above[indices[corner + 2]]):
				kept.append_array([indices[corner], indices[corner + 1], indices[corner + 2]])
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = kept
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var cloth := material.duplicate() as BaseMaterial3D
		cloth.resource_name = "shorts"
		# Both sides show, because the legs are open at the hem.
		cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
		result.surface_set_material(result.get_surface_count() - 1, cloth)
	return result

## The same shorts dropped on the ground: flat, wrinkled, with the legs apart.
static func on_the_ground(bare: Mesh) -> ArrayMesh:
	var source := worn(bare)
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		arrays[Mesh.ARRAY_BONES] = null
		arrays[Mesh.ARRAY_WEIGHTS] = null
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for index in vertices.size():
			var place := vertices[index]
			var down := clampf((0.78 - place.y) / 0.22, 0.0, 1.0)
			var wrinkle := 0.010 * sin(place.x * 41.0 + place.y * 23.0) + 0.007 * sin(place.y * 57.0 - place.x * 19.0)
			tool.set_color(colors[index])
			tool.add_vertex(Vector3(
				place.x * 1.12 + signf(place.x) * 0.10 * down,
				0.030 + (place.z + 0.16) * 0.16 + wrinkle,
				(0.76 - place.y) * 1.25))
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			tool.add_index(index)
		tool.generate_normals()
		tool.commit(result)
		result.surface_set_material(result.get_surface_count() - 1, source.surface_get_material(surface))
	return result
