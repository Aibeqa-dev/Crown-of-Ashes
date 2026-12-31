extends RefCounted
## Boxes of wood, stone and iron that the bridges and the dams are put together from.

static func box(tool: SurfaceTool, center: Vector3, size: Vector3, color: Color, shift: float) -> void:
	slab(tool, Transform3D(Basis.IDENTITY, center), size, color, shift)

## A box with the grain of the texture along its longest side.
static func slab(tool: SurfaceTool, place: Transform3D, size: Vector3, color: Color, shift: float) -> void:
	var long := size.max_axis_index()
	for axis in 3:
		for sign: float in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			normal[axis] = sign
			var u := long if long != axis else (axis + 1) % 3
			var v := 3 - axis - u
			var right := Vector3.ZERO
			var up := Vector3.ZERO
			right[u] = size[u] * 0.5
			up[v] = size[v] * 0.5
			if right.cross(up).dot(normal) < 0.0:
				up = -up
			var face := normal * size * 0.5
			var corners := [face - right - up, face - right + up, face + right + up, face + right - up]
			var marks := [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]
			for index: int in [0, 1, 2, 0, 2, 3]:
				tool.set_normal(place.basis * normal)
				tool.set_color(color)
				tool.set_uv(Vector2(marks[index].y * size[v] * 0.5 + shift, marks[index].x * size[u] * 0.5 + shift))
				tool.add_vertex(place * corners[index])

static func finish(tool: SurfaceTool, material: Material, holder: Node3D) -> void:
	tool.generate_tangents()
	var part := MeshInstance3D.new()
	part.mesh = tool.commit()
	part.mesh.surface_set_material(0, material)
	holder.add_child(part)
