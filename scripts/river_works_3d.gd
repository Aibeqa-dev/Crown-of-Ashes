extends Node3D
## The bridges, the fords and the old dams on the screen, and the water that a dam lets loose.

const Sites = preload("res://scripts/river_sites.gd")
const Works = preload("res://scripts/river_works.gd")
const World = preload("res://scripts/world_system.gd")
const Bridge3D = preload("res://scripts/drawbridge_3d.gd")
const DeckFade = preload("res://scripts/deck_fade_3d.gd")
const GroundFx = preload("res://scripts/ground_fx_3d.gd")
const FLOOD_SHADER = preload("res://art/nature/flood.gdshader")
const WAVES = preload("res://art/nature/water_waves.png")
## Places farther from the camera than this have no model.
const SIGHT := 64.0
const PLANK := 0.26
const DECK_WIDTH := 3.0
const RAIL := 0.52
## The logs that each end rests on.
const SILL := 0.2
const SILL_LOGS := 3
const BED := -1.0
const LOG := 0.25
const CREST := 0.42
const SLUICE := 1.25
const FLOOD_HEIGHT := 0.62
const SPILL_HEIGHT := 0.42
const UNDER_BRIDGE := 0.08
const POND_REACH := 9
const SUB := 2
const FROTH := Color("d5dccfd8")
const TIMBER := Color(0.27, 0.21, 0.155)
const OLD := Color(0.20, 0.17, 0.14)
const DARK := Color(0.13, 0.10, 0.075)
const ROPE := Color(0.42, 0.34, 0.22)

## The places that the host has told about, see river_works.gd.
var sites: Dictionary[String, Dictionary] = {}
var states := {}

var _terrain: Node3D
var _models: RefCounted
var _fx: Node3D
var _is_explored: Callable
var _timber: Material
var _shown: Dictionary[String, Dictionary] = {}
var _ages: Dictionary[String, float] = {}
var _doors: Dictionary[String, Node3D] = {}
var _waters: Dictionary[String, MeshInstance3D] = {}
var _fades: Dictionary[String, DeckFade] = {}
var _calm := false
var _froth := 0.0

func setup(terrain: Node3D, models: RefCounted, fx: Node3D, is_explored: Callable) -> void:
	_terrain = terrain
	_models = models
	_fx = fx
	_is_explored = is_explored

## Takes the public states of the host. `world` gives the places, which follow from its seed.
func learn(world: World, news: Dictionary) -> void:
	if not _knows(news):
		sites = {}
		var known := Sites.plan(world)
		for id: String in news:
			if known.has(id):
				sites[id] = known[id]
				if known[id].kind == Sites.DAM:
					sites[known[id].ford] = known[known[id].ford]
	states = news
	for id: String in news:
		if news[id].get("state", "") != Works.FLOOD:
			_ages.erase(id)
		elif absf(float(news[id].age) - float(_ages.get(id, -INF))) > 0.5:
			_ages[id] = float(news[id].age)

func _knows(news: Dictionary) -> bool:
	return news.keys().all(func(id: String) -> bool: return sites.has(id)) \
		and sites.keys().all(func(id: String) -> bool: return news.has(id) or sites[id].kind == Sites.FORD)

## The decks that people walk on, by cell, in the form of a lowered drawbridge.
func decks() -> Dictionary[Vector2i, Dictionary]:
	var cells: Dictionary[Vector2i, Dictionary] = {}
	for id in sites:
		var site := sites[id]
		if site.kind != Sites.BRIDGE or states.get(id, {}).get("broken", false):
			continue
		var line := {"from": Vector2(site.near), "out": Vector2(site.along), "length": site.length}
		var across := Vector2i(site.along.y, site.along.x)
		for lane: int in Sites.LANES:
			for step in range(0, site.length + 2):
				cells[site.near + across * lane + site.along * step] = line
	return cells

## The land that carries the ends of the bridges or lies below their planks. All of it gets one level for each bridge,
## so that the deck is not askew and no hump sticks out of it.
func banks(world: World) -> Dictionary[Vector2i, String]:
	var cells: Dictionary[Vector2i, String] = {}
	for id in sites:
		var site := sites[id]
		if site.kind != Sites.BRIDGE:
			continue
		var across := Vector2i(site.along.y, site.along.x)
		for lane: int in Sites.LANES:
			for step in range(0, site.length + 2):
				var cell: Vector2i = site.near + across * lane + site.along * step
				if not world.is_water(cell):
					cells[cell] = id
	return cells

## Builds what is near the camera and has changed. `revision` grows whenever the ground gets another shape.
func survey(center: Vector2, revision: int, reduced_motion: bool) -> void:
	_calm = reduced_motion
	for id in _shown.keys():
		if not sites.has(id) or _distance(sites[id], center) > SIGHT + 8.0:
			_drop(id)
	for id in sites:
		var site := sites[id]
		if _distance(site, center) > SIGHT or not (_is_explored.call(site.near) or _is_explored.call(site.far)) \
				or not _terrain.has_ground(Vector2(site.near)) or not _terrain.has_ground(Vector2(site.far)):
			continue
		var state: Dictionary = states.get(id, {})
		var look := [state.get("broken", false), state.get("state", "") == Works.RUIN,
			_terrain.height_at(Vector2(site.near)), _terrain.height_at(Vector2(site.far)), revision if site.kind == Sites.DAM else 0]
		if _shown.get(id, {}).get("look") != look:
			_drop(id)
			_shown[id] = {"look": look, "node": _build(id, site, state)}
			if site.kind == Sites.BRIDGE and not state.get("broken", false):
				_fades[id] = DeckFade.new(_shown[id].node, DECK_WIDTH, site.length + 1.0)
		if site.kind == Sites.DAM:
			_fill(id, site, state, center)

static func _distance(site: Dictionary, center: Vector2) -> float:
	return (Vector2(site.near + site.far) * 0.5).distance_to(center)

func _drop(id: String) -> void:
	if _shown.has(id):
		_shown[id].node.queue_free()
		_shown.erase(id)
	_doors.erase(id)
	_fades.erase(id)
	if _waters.has(id):
		_waters[id].queue_free()
		_waters.erase(id)

func advance(delta: float) -> void:
	_froth -= delta
	for id in _ages:
		_ages[id] += delta
		var door: Node3D = _doors.get(id)
		if door != null:
			door.position.y = door.get_meta("shut") + 1.0 * smoothstep(0.0, 0.9, _ages[id])
		if _waters.has(id) and _waters[id].get_meta("flood"):
			(_waters[id].material_override as ShaderMaterial).set_shader_parameter("age", _ages[id])
			if _froth <= 0.0 and not _calm:
				_spray(sites[id], _ages[id])
	if _froth <= 0.0:
		_froth = 0.05

## The bridges over these swimmers are see-through.
func reveal(swimmers: Array[Vector3], toward_camera: Vector3, delta: float) -> void:
	for fade: DeckFade in _fades.values():
		fade.advance(swimmers, toward_camera, delta, _calm)

func _spray(site: Dictionary, age: float) -> void:
	var bed: Dictionary = site.flood.bed
	for cell: Vector2i in bed:
		var since := age - Works.arrival(bed[cell])
		if since > 0.05 and since < 0.38 and randf() < 0.5:
			_fx.puff(GroundFx.WATER, Vector3(cell.x, World.WATER_SURFACE_Y + FLOOD_HEIGHT * 1.3, cell.y), 3, FROTH, 0.5)
		elif bed[cell] <= 1 and since > 0.0 and since < Works.HIGH_SECONDS - 2.0 and randf() < 0.35:
			_fx.puff(GroundFx.WATER, Vector3(cell.x, World.WATER_SURFACE_Y + FLOOD_HEIGHT, cell.y), 3, FROTH, 0.5)

# -- models -------------------------------------------------------------------

func _build(id: String, site: Dictionary, state: Dictionary) -> Node3D:
	var holder := Node3D.new()
	# Z leads over the water and X along the river. The node stands over the middle of the near bank.
	holder.position = Vector3(site.near.x, 0.0, site.near.y)
	holder.rotation.y = 0.0 if site.along.y != 0 else PI * 0.5
	add_child(holder)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var banks := Vector2(_terrain.height_at(Vector2(site.near)), _terrain.height_at(Vector2(site.far)))
	match site.kind:
		Sites.BRIDGE: _build_bridge(holder, site, bool(state.get("broken", false)), banks, rng)
		Sites.FORD: _build_ford(holder, site, rng)
		Sites.DAM: _build_dam(id, holder, site, state.get("state", Works.RUIN) == Works.RUIN, banks, rng)
	return holder

func _build_bridge(holder: Node3D, site: Dictionary, broken: bool, banks: Vector2, rng: RandomNumberGenerator) -> void:
	var tool := _begin()
	var reach := Bridge3D.reach_of(site.length)
	var begin := Bridge3D.HINGE
	var slope := atan2(banks.y - banks.x, reach)
	var level := func(z: float) -> float: return lerpf(banks.x, banks.y, (z - begin) / reach) + Bridge3D.LIFT
	# A broken bridge keeps a stump on each bank.
	var stump := clampf(reach * 0.2, 0.55, 1.3)
	var count := roundi(reach / PLANK)
	var step := reach / count
	for index in count:
		var z := begin + (index + 0.5) * step
		var from_edge := minf(z - begin, begin + reach - z)
		if broken and (from_edge > stump or (from_edge > stump * 0.45 and rng.randf() < 0.35)):
			continue
		var sag := 0.0
		var turn := 0.0
		if broken and from_edge > stump * 0.5:
			sag = rng.randf_range(0.03, 0.10)
			turn = rng.randf_range(-0.16, 0.16)
		var basis := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -slope)
		_slab(tool, Transform3D(basis, Vector3(0.0, level.call(z) - 0.04 - sag, z)),
			Vector3(DECK_WIDTH - rng.randf_range(0.0, 0.03), 0.075, step * 0.93), TIMBER * rng.randf_range(0.78, 1.15), rng)
	# Both ends rest on logs that reach into the bank, also where the shore leaves a corner over the water.
	for end: float in [begin + SILL * 0.5, begin + reach - SILL * 0.5]:
		for index in SILL_LOGS:
			var y: float = level.call(end) - 0.08 - SILL * (index + 0.5)
			_beam(tool, Vector3(-DECK_WIDTH * 0.5, y, end), Vector3(DECK_WIDTH * 0.5, y, end), SILL, DARK * rng.randf_range(1.0, 1.4), rng)
	# Piles in the water carry the beams, and the rails stand on top of them.
	var spans := maxi(1, roundi(reach / 2.0))
	for side: float in [-1.0, 1.0]:
		var x := side * (DECK_WIDTH * 0.5 - 0.09)
		var previous := Vector3.INF
		for pile in spans + 1:
			var z := begin + reach * pile / spans
			var deck: float = level.call(z)
			var near_bank := minf(z - begin, begin + reach - z) <= stump
			var top := deck + RAIL
			if broken and not near_bank:
				top = World.WATER_SURFACE_Y + rng.randf_range(-0.05, 0.26)
			var head := Vector3(x, top, z)
			_beam(tool, Vector3(x, BED, z), head, 0.17, DARK * rng.randf_range(1.0, 1.5), rng)
			if previous.is_finite() and not broken:
				_beam(tool, previous + Vector3.DOWN * 0.07, head + Vector3.DOWN * 0.07, 0.085, TIMBER * 0.9, rng)
				_beam(tool, previous + Vector3.DOWN * (RAIL + 0.14), head + Vector3.DOWN * (RAIL + 0.14), 0.15, DARK * 1.2, rng)
				_beam(tool, previous + Vector3.DOWN * RAIL * 0.5, head + Vector3.DOWN * RAIL * 0.5, 0.06, TIMBER * 0.8, rng)
			previous = head
		if broken:
			for end: float in [0.0, 1.0]:
				var foot := begin + reach * end
				var tip := foot + (stump + 0.35) * (1.0 - 2.0 * end)
				_beam(tool, Vector3(x, level.call(foot) - 0.14, foot), Vector3(x, level.call(foot) - 0.36, tip), 0.14, DARK * 1.2, rng)
	if broken:
		# Some timber still hangs between the piles.
		for index in 3:
			var z := begin + reach * rng.randf_range(0.3, 0.7)
			var at := Vector3(rng.randf_range(-1.1, 1.1), World.WATER_SURFACE_Y + 0.02, z)
			var way := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.12, 0.2), rng.randf_range(-0.5, 0.5)).normalized() * rng.randf_range(0.5, 0.9)
			_beam(tool, at - way, at + way, 0.11, OLD, rng)
	_finish(holder, tool)

## Flat stones show the way through the shallow water, and a post with a rag stands on each bank.
func _build_ford(holder: Node3D, site: Dictionary, rng: RandomNumberGenerator) -> void:
	var tool := _begin()
	for end: int in [0, 1]:
		var z: float = 0.15 if end == 0 else site.length + 0.85
		for side: float in [-1.0, 1.0]:
			var x := side * 1.62
			var spot := holder.transform * Vector3(x, 0.0, z)
			var ground: float = _terrain.height_at(Vector2(spot.x, spot.z))
			var head := Vector3(x + rng.randf_range(-0.08, 0.08), ground + rng.randf_range(0.85, 1.05), z + rng.randf_range(-0.08, 0.08))
			_beam(tool, Vector3(x, ground - 0.4, z), head, 0.09, TIMBER, rng)
			_slab(tool, Transform3D(Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)) * Basis(Vector3.BACK, 0.25 * side), head + Vector3(0.14, -0.14, 0.0)),
				Vector3(0.28, 0.17, 0.015), Color(0.44, 0.10, 0.07), rng)
	_finish(holder, tool)
	for step in range(0, site.length * 2 + 1):
		for side: float in [-1.0, 1.0]:
			if rng.randf() < 0.3:
				continue
			_rock(holder, Vector3(side * rng.randf_range(1.25, 1.75), World.WATER_SURFACE_Y - 0.06, 0.8 + step * 0.5 + rng.randf_range(-0.2, 0.2)), rng.randf_range(0.26, 0.5), rng)

func _build_dam(id: String, holder: Node3D, site: Dictionary, ruined: bool, banks: Vector2, rng: RandomNumberGenerator) -> void:
	var tool := _begin()
	var length := float(site.length + 1)
	var top := maxf(banks.x, banks.y) + CREST
	var middle := length * 0.5
	var down := float(site.flood.side)
	for row: float in [-0.34, 0.34]:
		var z := 0.18
		while z < length - 0.1:
			var in_sluice := absf(z - middle) < SLUICE * 0.5
			var height := top + rng.randf_range(-0.07, 0.07)
			var lean := Vector3(rng.randf_range(-0.03, 0.03), 0.0, rng.randf_range(-0.03, 0.03))
			var tone := OLD if ruined else TIMBER
			if ruined:
				# The river has torn a hole in the middle.
				var gap := absf(z - middle) / (length * 0.5)
				height = lerpf(World.WATER_SURFACE_Y - 0.25, top, smoothstep(0.22, 0.72, gap + rng.randf_range(-0.12, 0.12)))
				lean = Vector3(down * rng.randf_range(0.0, 0.34) * (1.0 - gap), 0.0, rng.randf_range(-0.10, 0.10))
			elif in_sluice:
				z += LOG
				continue
			_beam(tool, Vector3(row, BED, z), Vector3(row, height, z) + lean, LOG * rng.randf_range(0.86, 1.0), tone * rng.randf_range(0.8, 1.2), rng)
			z += LOG
	var stretches := [[0.0, length]] if not ruined else [[0.0, length * 0.24], [length * 0.78, length]]
	for stretch: Array in stretches:
		for row: float in [-0.52, 0.52]:
			_beam(tool, Vector3(row, top - 0.16, stretch[0]), Vector3(row, top - 0.16, stretch[1]), 0.13, DARK * 1.3, rng)
		var z: float = stretch[0] + 0.1
		while z < stretch[1]:
			_slab(tool, Transform3D(Basis(Vector3.UP, rng.randf_range(-0.03, 0.03)), Vector3(0.0, top - 0.02, z)),
				Vector3(0.98, 0.06, 0.2), TIMBER * rng.randf_range(0.8, 1.1), rng)
			z += 0.22
	# Props on the side where the water falls.
	for share: float in [0.14, 0.3, 0.7, 0.86]:
		if ruined and share in [0.3, 0.7]:
			continue
		var z := length * share
		_beam(tool, Vector3(down * 1.35, BED * 0.6, z), Vector3(down * 0.42, top - 0.2, z), 0.16, DARK * 1.4, rng)
	# The frame of the sluice, a lever at each end.
	if not ruined:
		for side: float in [-1.0, 1.0]:
			_beam(tool, Vector3(0.0, BED, middle + side * SLUICE * 0.55), Vector3(0.0, top + 1.05, middle + side * SLUICE * 0.55), 0.19, DARK * 1.5, rng)
		_beam(tool, Vector3(0.0, top + 0.98, middle - SLUICE * 0.8), Vector3(0.0, top + 0.98, middle + SLUICE * 0.8), 0.17, TIMBER, rng)
		for end: float in [0.0, 1.0]:
			var z := lerpf(0.42, length - 0.42, end)
			var out := 1.0 - 2.0 * end
			_beam(tool, Vector3(-down * 0.5, top - 0.1, z), Vector3(-down * 0.5, top + 0.62, z), 0.15, DARK * 1.5, rng)
			_beam(tool, Vector3(-down * 0.62, top + 0.42, z + out * 0.10), Vector3(-down * 0.62, top + 1.02, z - out * 0.36), 0.075, TIMBER * 1.2, rng)
			_beam(tool, Vector3(-down * 0.5, top + 0.52, z), Vector3(0.0, top + 0.94, middle - out * SLUICE * 0.5), 0.035, ROPE, rng)
	_finish(holder, tool)
	for index in site.length * 4:
		var z := rng.randf_range(0.4, length - 0.4)
		if absf(z - middle) < SLUICE * 0.62 and not ruined:
			continue
		_rock(holder, Vector3(down * rng.randf_range(0.65, 1.3), World.WATER_SURFACE_Y - rng.randf_range(0.05, 0.22), z), rng.randf_range(0.34, 0.62), rng)
	if ruined:
		return
	var door := Node3D.new()
	var boards := _begin()
	for index in 5:
		_slab(boards, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, (index - 2) * SLUICE * 0.2)), Vector3(0.09, top - BED - 0.05, SLUICE * 0.19), TIMBER * rng.randf_range(0.75, 1.0), rng)
	for height: float in [-0.35, 0.35]:
		_slab(boards, Transform3D(Basis.IDENTITY, Vector3(down * 0.06, height, 0.0)), Vector3(0.05, 0.12, SLUICE), DARK * 1.3, rng)
	_finish(door, boards)
	holder.add_child(door)
	door.position = Vector3(0.0, (top + BED) * 0.5 - 0.02, middle)
	door.set_meta("shut", door.position.y)
	_doors[id] = door

## The water behind a shut dam and the flood below an open one.
func _fill(id: String, site: Dictionary, state: Dictionary, center: Vector2) -> void:
	var name_of_state := str(state.get("state", ""))
	var flooding := name_of_state == Works.FLOOD
	var water: MeshInstance3D = _waters.get(id)
	if name_of_state == Works.RUIN or name_of_state.is_empty():
		if water != null:
			water.queue_free()
			_waters.erase(id)
		return
	if water == null or water.get_meta("flood") != flooding:
		if water != null:
			water.queue_free()
		water = MeshInstance3D.new()
		water.set_meta("flood", flooding)
		water.mesh = _flood_mesh(site) if flooding else _pond_mesh(site)
		water.material_override = _water(flooding)
		water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(water)
		_waters[id] = water
	if not flooding:
		(water.material_override as ShaderMaterial).set_shader_parameter("pond", float(state.get("share", 1.0)))
	water.visible = _distance(site, center) <= SIGHT

func _water(flooding: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FLOOD_SHADER
	material.set_shader_parameter("waves", WAVES)
	material.set_shader_parameter("front_speed", Works.FRONT_SPEED)
	material.set_shader_parameter("high_seconds", Works.HIGH_SECONDS)
	material.set_shader_parameter("pond", -1.0 if flooding else 0.0)
	material.render_priority = 1
	_terrain.add_surface(material)
	return material

func _flood_mesh(site: Dictionary) -> ArrayMesh:
	var steps := {}
	var rises := {}
	for cell: Vector2i in site.flood.bed:
		steps[cell] = float(site.flood.bed[cell])
		rises[cell] = FLOOD_HEIGHT
	for cell: Vector2i in site.flood.banks:
		steps[cell] = float(site.flood.banks[cell])
		rises[cell] = SPILL_HEIGHT
	# The water runs under the planks of a bridge, because whoever stands on them stays dry.
	for other: Dictionary in sites.values():
		if other.kind == Sites.BRIDGE:
			for cell: Vector2i in other.cells:
				for side: Vector2i in [Vector2i.ZERO] + World.DIRECTIONS:
					if site.flood.bed.has(cell + side):
						rises[cell + side] = UNDER_BRIDGE
	return _sheet(steps, rises, float(Sites.FLOOD_REACH))

func _pond_mesh(site: Dictionary) -> ArrayMesh:
	var behind: Vector2i = Vector2i(site.along.y, site.along.x) * -int(site.flood.side)
	var level := minf(_terrain.height_at(Vector2(site.near)), _terrain.height_at(Vector2(site.far))) - 0.02
	var steps := {}
	var rises := {}
	var wall := {}
	var queue: Array[Vector2i] = []
	for cell: Vector2i in site.cells:
		wall[cell] = true
		steps[cell + behind] = 0.0
		queue.append(cell + behind)
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		rises[cell] = maxf(0.05, level - World.WATER_SURFACE_Y) * (1.0 - smoothstep(POND_REACH * 0.4, float(POND_REACH), steps[cell]))
		if steps[cell] >= POND_REACH:
			continue
		for side: Vector2i in World.DIRECTIONS:
			var next := cell + side
			if not steps.has(next) and not wall.has(next) and _is_wet(next):
				steps[next] = steps[cell] + 1.0
				queue.append(next)
	return _sheet(steps, rises, float(POND_REACH))

func _is_wet(cell: Vector2i) -> bool:
	return _terrain.has_ground(Vector2(cell)) and _terrain.bed_at(Vector2(cell)) < World.WATER_SURFACE_Y

## A sheet over these cells. It reaches half a cell farther and sinks into the ground there.
func _sheet(steps: Dictionary, rises: Dictionary, last: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := {}
	var cells := {}
	for cell: Vector2i in steps:
		for y in range(-1, 2):
			for x in range(-1, 2):
				cells[cell + Vector2i(x, y)] = true
	for cell: Vector2i in cells:
		for y in SUB:
			for x in SUB:
				var corners := []
				for corner: Vector2i in [Vector2i.ZERO, Vector2i.DOWN, Vector2i.ONE, Vector2i.RIGHT]:
					var key := cell * SUB + Vector2i(x, y) + corner
					if not points.has(key):
						points[key] = _sheet_point(tool, Vector2(key) / SUB - Vector2.ONE * 0.5, steps, rises, last, points.size())
					corners.append(points[key])
				if corners.any(func(index: int) -> bool: return index < 0):
					continue
				for index: int in [0, 2, 1, 0, 3, 2]:
					tool.add_index(corners[index])
	return tool.commit()

func _sheet_point(tool: SurfaceTool, at: Vector2, steps: Dictionary, rises: Dictionary, last: float, index: int) -> int:
	var step := 0.0
	var rise := 0.0
	var weight := 0.0
	var share := 0.0
	var slope := Vector2.ZERO
	var home := Vector2i(at.round())
	for y in range(-1, 2):
		for x in range(-1, 2):
			var cell := home + Vector2i(x, y)
			var pull := maxf(0.0, 1.25 - at.distance_to(Vector2(cell)))
			share += pull
			if steps.has(cell):
				step += steps[cell] * pull
				rise += rises[cell] * pull
				weight += pull
	step = step / weight if weight > 0.0 else last
	for x in range(-2, 3):
		for y in range(-2, 3):
			var cell := home + Vector2i(x, y)
			if steps.has(cell):
				slope += Vector2(x, y) * (steps[cell] - step)
	var ground: float = _terrain.height_at(at) if _terrain.has_ground(at) else World.WATER_SURFACE_Y
	tool.set_normal(Vector3.UP)
	tool.set_uv(slope.normalized())
	tool.set_uv2(Vector2(step, rise / maxf(share, 0.001) * (1.0 - 0.6 * smoothstep(last - 6.0, last, step))))
	# On the banks the water starts a little below the grass.
	tool.add_vertex(Vector3(at.x, maxf(World.WATER_SURFACE_Y + 0.012, ground - 0.16), at.y))
	return index

# -- timber and stone ---------------------------------------------------------

func _begin() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool

func _finish(holder: Node3D, tool: SurfaceTool) -> void:
	tool.generate_tangents()
	var part := MeshInstance3D.new()
	part.mesh = tool.commit()
	part.mesh.surface_set_material(0, _wood())
	holder.add_child(part)

## The same timber as in the gates.
func _wood() -> Material:
	if _timber == null:
		var gate: Node3D = _models.instantiate_model("gate_wide")
		for part: MeshInstance3D in gate.find_children("*", "MeshInstance3D", true, false):
			for surface in part.mesh.get_surface_count():
				var material := part.mesh.surface_get_material(surface)
				if material != null and material.resource_name == "timber":
					_timber = material
		gate.free()
	return _timber

func _rock(holder: Node3D, at: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	var rock: Node3D = _models.instantiate_model("rock")
	_models.fit_model(rock, Vector2.ONE * size, size * rng.randf_range(0.5, 0.8))
	var turned := Node3D.new()
	turned.add_child(rock)
	turned.position = at
	turned.rotation.y = rng.randf_range(0.0, TAU)
	holder.add_child(turned)

func _beam(tool: SurfaceTool, from: Vector3, to: Vector3, thick: float, color: Color, rng: RandomNumberGenerator) -> void:
	var way := to - from
	var up := Vector3.UP if absf(way.normalized().y) < 0.9 else Vector3.BACK
	var basis := Basis.looking_at(way, up)
	_slab(tool, Transform3D(basis, (from + to) * 0.5), Vector3(thick, thick, way.length()), color, rng)

## A box with the grain of the texture along its longest side.
func _slab(tool: SurfaceTool, place: Transform3D, size: Vector3, color: Color, rng: RandomNumberGenerator) -> void:
	var long := size.max_axis_index()
	var shift := rng.randf()
	color.a = 1.0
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
