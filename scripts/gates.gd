extends RefCounted
## Gates and the bridges in them: how a fence becomes one, who may open it, and who must not be shut in it.

const Placement = preload("res://scripts/building_placement.gd")
const Drawbridge = preload("res://scripts/drawbridge.gd")
const Fortifications = preload("res://scripts/fortifications.gd")

var _simulation: WeakRef

func _init(simulation: RefCounted) -> void:
	_simulation = weakref(simulation)

func upgrade_fence(owner: String, player: Dictionary, id: String) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var building: Dictionary = sim.data.buildings.get(id, {})
	if building.get("owner") != owner or building.get("type") != "wood_fence":
		return "denied"
	if sim.center_rebuild_required(owner):
		return "rebuild_center_first"
	if float(building.progress) < 100.0 or building.has("upgrade_to"):
		return "build_in_progress"
	if not sim.near_entrance(player, building):
		return "near_entrance"
	var design: Resource = sim.BUILDINGS.stone_fence
	for requirement: String in design.requires:
		if not sim.has_completed_building(owner, requirement):
			return "prerequisite"
	var payment: Dictionary = sim.prepare_payment(owner, player, design.cost())
	if payment.is_empty():
		return "cost"
	sim.commit_payment(player, payment)
	building.upgrade_to = design.kind
	building.upgrade_progress = 0.0
	return "fence_upgrade_started"

func convert_gate(owner: String, player: Dictionary, id: String) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var building: Dictionary = sim.data.buildings.get(id, {})
	if building.get("owner") != owner or not Placement.is_fence(str(building.get("type", ""))) or Placement.gate_span(building) > 1:
		return "denied"
	if sim.center_rebuild_required(owner):
		return "rebuild_center_first"
	if float(building.progress) < 100.0 or building.has("upgrade_to"):
		return "build_in_progress"
	if not sim.near_entrance(player, building):
		return "near_entrance"
	var axis := Placement.gate_axis(building, sim.data.buildings, sim.footprint)
	if axis.is_empty():
		return "gate_straight_required"
	var blocked := _gate_conversion_problem(building, axis)
	if not blocked.is_empty():
		return blocked
	if Placement.is_gate(building):
		_widen_gate(id, axis)
		return "gate_widened"
	var payment: Dictionary = sim.prepare_payment(owner, player, Placement.GATE_COSTS[building.type])
	if payment.is_empty():
		return "cost"
	sim.commit_payment(player, payment)
	building.gate_open = false
	_widen_gate(id, axis)
	return "gate_converted"

## A manual conversion and the automatic upgrade of old saves must protect the same three sections.
func _gate_conversion_problem(building: Dictionary, axis: String) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var center := Vector2i(sim.position(building))
	var along := Placement.gate_along(axis)
	for cell: Vector2i in [center - along, center, center + along]:
		var section: String = sim.footprint[cell]
		if Fortifications.wall_armed(sim.data.buildings[section]):
			return "gate_armed"
		if not Fortifications.guards_at(sim.data.npcs, building.owner, section).is_empty():
			return "fort_guard_busy"
		for hero: Dictionary in sim.data.players.values():
			if hero.get("fort_stand") == section or hero.get("fort_climb", {}).get("wall") == section:
				return "gate_deck_busy"
	return ""

## Some older saves have a paid mount firing from the road after a conversion.
## Return it once at the gate, without also counting it towards the demolition refund.
func _recover_gate_mount(id: String, gate: Dictionary) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var refund := {}
	if gate.erase("mounted_ballista"):
		refund = Fortifications.MOUNT_COST.duplicate()
		var paid: Dictionary = gate.get("fort_paid", {})
		for item: String in refund:
			var remaining := int(paid.get(item, 0)) - int(refund[item])
			if remaining > 0:
				paid[item] = remaining
			else:
				paid.erase(item)
	if gate.get("fort_project", {}).get("mount", false):
		refund = gate.fort_project.cost.duplicate()
		gate.erase("fort_project")
		gate.erase("upgrade_to")
		gate.erase("upgrade_progress")
	sim.ruins.leave_goods("gate-mount:" + id, Vector2(sim.entrance_of(gate)), refund)

func _widen_saved_gates() -> void:
	var sim: RefCounted = _simulation.get_ref()
	for id: String in sim.data.buildings.keys():
		var building: Dictionary = sim.data.buildings.get(id, {})
		if not Placement.is_gate(building):
			continue
		if Fortifications.wall_armed(building):
			_recover_gate_mount(id, building)
		if Placement.gate_span(building) > 1 or float(building.get("progress", 0.0)) < 100.0 or building.has("upgrade_to"):
			continue
		var axis := Placement.gate_axis(building, sim.data.buildings, sim.footprint)
		if not axis.is_empty() and _gate_conversion_problem(building, axis).is_empty():
			_widen_gate(id, axis)

func _widen_gate(id: String, axis: String) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var building: Dictionary = sim.data.buildings[id]
	var center := Vector2i(sim.position(building))
	var along := Placement.gate_along(axis)
	for cell: Vector2i in [center - along, center + along]:
		var section: String = sim.footprint[cell]
		sim.data.buildings.erase(section)
		sim.by_owner[building.owner].erase(section)
		for action: Dictionary in sim.intents.values():
			if action.get("work_on") == section:
				action.erase("work_on")
	building.gate_axis = axis
	building.gate_span = Placement.WIDE_GATE_SPAN
	var size := Placement.size_of(building)
	building.width = size.x
	building.height = size.y
	for cell in Placement.building_cells(building):
		sim.footprint[cell] = id
	_sync_gate_passage(building)

func set_gate(owner: String, player: Dictionary, id: String, open: bool) -> String:
	var sim: RefCounted = _simulation.get_ref()
	var building: Dictionary = sim.data.buildings.get(id, {})
	if building.get("owner") != owner or not Placement.is_gate(building):
		return "denied"
	_lay_bridges()
	var decks: Array = sim.bridges.get(id, [])
	if not sim.near_entrance(player, building) and not (Drawbridge.is_at_far_end(decks, sim.position(player)) and not sim.is_swimming(player)):
		return "near_entrance"
	if Placement.gate_open(building) == open:
		return ""
	if not open and (_gate_occupied(building) or _bridge_occupied(decks)):
		return "gate_occupied"
	building.gate_open = open
	_sync_gate_passage(building)
	_lay_bridges()
	if not decks.is_empty():
		return "bridge_lowered" if open else "bridge_raised"
	return "gate_opened" if open else "gate_closed"

## Lowers and raises the drawbridges after the gates, the buildings or the land have changed.
func _lay_bridges() -> void:
	var sim: RefCounted = _simulation.get_ref()
	if not sim._bridges_changed:
		return
	sim._bridges_changed = false
	sim.bridges = Drawbridge.all(sim.world, sim.data.buildings, sim.footprint)
	var before: Array[Vector2i] = sim.world.bridged_cells()
	var low: Dictionary = sim.river_people.people_in_river()
	if not sim.world.set_bridged(Drawbridge.covered(sim.world, sim.data.buildings, sim.bridges)):
		return
	sim.river_people.keep_below(low)
	if sim.raid != null:
		sim.raid.march.renew()
	var gone := {}
	for cell in before:
		if sim.world.is_swimmable(cell):
			gone[cell] = true
	_send_ashore(gone)

## The ways over the river have changed. `gone` holds the cells that nobody can walk on any more.
func crossings_changed(gone: Dictionary) -> void:
	var sim: RefCounted = _simulation.get_ref()
	sim._bridges_changed = true
	if sim.raid != null:
		sim.raid.march.renew()
	_send_ashore(gone)

## A bridge is gone. Heroes and raiders fall into the water, the others jump ashore.
func _send_ashore(gone: Dictionary) -> void:
	var sim: RefCounted = _simulation.get_ref()
	if gone.is_empty():
		return
	for group: String in ["npcs", "animals", "captives", "refugees"]:
		for actor: Dictionary in sim.data[group].values():
			var cell := Vector2i(sim.position(actor).round())
			if gone.has(cell):
				var shore: Vector2i = sim._clear_standing_cell(cell, cell)
				actor.x = float(shore.x)
				actor.y = float(shore.y)

func _bridge_occupied(decks: Array) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	for deck: Dictionary in decks:
		for id: String in sim.sessions.values():
			if Vector2i(sim.position(sim.data.players[id]).round()) in deck.cells and not sim.data.players[id].get("below_deck", false):
				return true
		for group: String in ["npcs", "animals", "bandits", "captives", "refugees"]:
			for actor: Dictionary in sim.data[group].values():
				if float(actor.get("health", actor.get("hp", 100.0))) > 0.0 and Vector2i(sim.position(actor).round()) in deck.cells:
					return true
	return false

func _sync_gate_passage(building: Dictionary) -> void:
	var sim: RefCounted = _simulation.get_ref()
	var open := Placement.gate_open(building)
	for cell in Placement.building_cells(building):
		if open:
			sim.open_gate_cells[cell] = true
		else:
			sim.open_gate_cells.erase(cell)
	sim._route_footprint_dirty = true
	sim._bridges_changed = true

func _gate_occupied(building: Dictionary) -> bool:
	var sim: RefCounted = _simulation.get_ref()
	var center: Vector2 = sim.position(building)
	var extent := Vector2(Placement.size_of(building)) * 0.5 + Vector2.ONE * 0.06
	for id: String in sim.sessions.values():
		if _actor_in_gate(sim.data.players[id], center, extent):
			return true
	for group in ["npcs", "animals", "bandits", "captives", "refugees"]:
		for actor: Dictionary in sim.data.get(group, {}).values():
			if _actor_in_gate(actor, center, extent):
				return true
	return false

static func _actor_in_gate(actor: Dictionary, center: Vector2, extent: Vector2) -> bool:
	if actor.has("fort_stand"):
		return false
	var offset := (Vector2(float(actor.x), float(actor.y)) - center).abs()
	return offset.x <= extent.x and offset.y <= extent.y and float(actor.get("health", actor.get("hp", 100.0))) > 0.0
