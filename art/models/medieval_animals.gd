extends RefCounted

const MeshBuilder = preload("res://art/models/medieval_body_mesh.gd")


static func pig_body() -> ArrayMesh:
	var mesh := MeshBuilder.new()
	var spine := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.50, 0))
	mesh.loft([
		Vector4(-0.78, 0.12, 0.16, -0.018), Vector4(-0.63, 0.31, 0.27, -0.008),
		Vector4(-0.34, 0.40, 0.32, -0.008), Vector4(0.00, 0.41, 0.32, -0.009),
		Vector4(0.29, 0.34, 0.29, -0.02), Vector4(0.48, 0.22, 0.21, -0.034),
	], Color("60483a"), spine)
	for side: float in [-1.0, 1.0]:
		mesh.oval(Vector3(side * 0.238, 0.437, -0.500), Vector3(0.116, 0.21, 0.194), Color("523b31"), 0.24)
		mesh.oval(Vector3(side * 0.256, 0.456, 0.272), Vector3(0.095, 0.176, 0.145), Color("684e41"), -0.29)
	# Dark guard hairs follow the back. Each tuft tapers towards the tail.
	for row in range(3):
		for j in range(12):
			var at := Vector3(0.045 * (row - 1), 0.797 - 0.024 * absf(row - 1), -0.41 + j * 0.064)
			mesh.sleeve(at, at + Vector3(0, 0.047 + 0.015 * sin(j * 1.6), -0.054), 0.024, 0.003, 0.86, Color("45332d"))
	var base := Vector3(0, 0.60, -0.745)
	var previous := base
	for step in range(1, 10):
		var angle := float(step) * 0.53
		var next := base + Vector3(sin(angle) * 0.065, (1.0 - cos(angle)) * 0.063, -float(step) * 0.017)
		mesh.sleeve(previous, next, 0.020, 0.018, 0.9, Color("aa796d"))
		previous = next
	return mesh.build_mesh()


static func pig_head() -> ArrayMesh:
	var mesh := MeshBuilder.new()
	mesh.oval(Vector3(0, 0.564, 0.465), Vector3(0.265, 0.255, 0.282), Color("78574c"), -0.31)
	var muzzle := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.49, 0.52))
	mesh.loft([
		Vector4(0.0, 0.214, 0.159, 0.001), Vector4(0.153, 0.174, 0.113, 0.026),
		Vector4(0.296, 0.139, 0.078, 0.036), Vector4(0.357, 0.147, 0.085, 0.036),
	], Color("876557"), muzzle)
	mesh.oval(Vector3(0, 0.454, 0.858), Vector3(0.152, 0.087, 0.044), Color("a17868"))
	mesh.oval(Vector3(0, 0.366, 0.679), Vector3(0.171, 0.058, 0.135), Color("8d655e"), -0.11)
	for side: float in [-1.0, 1.0]:
		var ear := Transform3D(Basis.from_euler(Vector3(-0.21, 0.04 * side, -0.34 * side)),
			Vector3(side * 0.168, 0.728, 0.449))
		mesh.loft([
			Vector4(0.0, 0.065, 0.048, 0.0), Vector4(0.064, 0.092, 0.039, -0.006),
			Vector4(0.146, 0.058, 0.021, 0.0), Vector4(0.224, 0.009, 0.008, 0.029),
		], Color("92655e"), ear)
		mesh.oval(Vector3(side * 0.203, 0.831, 0.492), Vector3(0.045, 0.060, 0.018), Color("b2817a"), -0.20)
		mesh.oval(Vector3(side * 0.220, 0.623, 0.644), Vector3(0.027, 0.022, 0.023), Color("302721"))
		mesh.oval(Vector3(side * 0.056, 0.460, 0.895), Vector3(0.028, 0.022, 0.010), Color("71514a"))
	return mesh.build_mesh()


static func pig_leg(center: Vector3) -> ArrayMesh:
	var mesh := MeshBuilder.new()
	mesh.sleeve(center + Vector3(0, 0.16, -0.020), center + Vector3(0, -0.109, 0.008),
		0.076, 0.052, 0.91, Color("4e382e"))
	for side: float in [-1.0, 1.0]:
		mesh.oval(center + Vector3(side * 0.027, -0.135, 0.028), Vector3(0.032, 0.045, 0.065), Color("453935"))
	return mesh.build_mesh()


static func chicken_body() -> ArrayMesh:
	var mesh := MeshBuilder.new()
	mesh.oval(Vector3(0, 0.349, -0.056), Vector3(0.211, 0.166, 0.287), Color("865039"), -0.18)
	mesh.oval(Vector3(0, 0.375, 0.103), Vector3(0.168, 0.151, 0.171), Color("ccaa7e"), -0.40)
	for side: float in [-1.0, 1.0]:
		mesh.oval(Vector3(side * 0.163, 0.369, -0.079), Vector3(0.080, 0.113, 0.209), Color("613d31"), 0.28)
		for plume in range(7):
			var p := Vector3(side * 0.218, 0.315 + plume * 0.016, -0.029 - 0.017 * plume)
			mesh.sleeve(p, p + Vector3(side * 0.005, -0.047, -0.168), 0.031, 0.006, 0.67, Color("49332d").lightened(plume * 0.026))
		for row in range(3):
			mesh.oval(Vector3(side * (0.181 + row * 0.008), 0.353 + row * 0.034, -0.128 - row * 0.047),
				Vector3(0.062, 0.034, 0.131), Color("a16844").darkened(row * 0.10), 0.36)
	for feather: float in [-1.0, 0.0, 1.0]:
		mesh.oval(Vector3(feather * 0.081, 0.506 + (1.0 - absf(feather)) * 0.053, -0.321),
			Vector3(0.053, 0.146, 0.052), Color("26342f").lightened(absf(feather) * 0.12), -0.58)
	return mesh.build_mesh()


static func chicken_head() -> ArrayMesh:
	var mesh := MeshBuilder.new()
	mesh.oval(Vector3(0, 0.474, 0.141), Vector3(0.112, 0.131, 0.099), Color("a26f43"), 0.38)
	mesh.oval(Vector3(0, 0.603, 0.188), Vector3(0.101, 0.089, 0.103), Color("98623c"))
	mesh.sleeve(Vector3(0, 0.580, 0.263), Vector3(0, 0.566, 0.351), 0.045, 0.011, 0.69, Color("cb9550"))
	mesh.oval(Vector3(0, 0.519, 0.242), Vector3(0.039, 0.051, 0.032), Color("9c4b41"), -0.28)
	for crest in range(3):
		mesh.oval(Vector3(0, 0.699 + crest * 0.015, 0.111 + crest * 0.050),
			Vector3(0.030, 0.046, 0.035), Color("a65347"), -0.32)
	for side: float in [-1.0, 1.0]:
		mesh.oval(Vector3(side * 0.087, 0.618, 0.219), Vector3(0.018, 0.020, 0.019), Color("d7a35d"))
		mesh.oval(Vector3(side * 0.099, 0.620, 0.224), Vector3(0.012, 0.012, 0.012), Color("342924"))
	return mesh.build_mesh()


static func chicken_leg(center: Vector3) -> ArrayMesh:
	var mesh := MeshBuilder.new()
	var foot := center + Vector3(0, -0.086, -0.006)
	var ochre := Color("a1814e")
	mesh.sleeve(center + Vector3(0, 0.091, -0.033), foot, 0.032, 0.021, 0.79, ochre)
	for toe: float in [-1.0, 0.0, 1.0]:
		mesh.sleeve(foot, foot + Vector3(toe * 0.029, -0.009, 0.051 - absf(toe) * 0.010),
			0.013, 0.006, 0.86, ochre)
	return mesh.build_mesh()
