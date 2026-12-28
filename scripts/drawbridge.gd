extends RefCounted
## Drawbridges. A gate with water in front of it has one by itself: it lies over the water while the gate is open
## and stands upright while it is closed. Nothing is saved or sent, because the host and the guests work out
## the same bridges from the land and the gates.

const World = preload("res://scripts/world_system.gd")
const Placement = preload("res://scripts/building_placement.gd")

## The longest bridge in cells, from the gate to the far bank.
const LONGEST := 4
## Between the gate and the water there may be so many dry cells.
const DRY_START := 1
## How near the end of a bridge a hero on the far bank has to be to open or close the gate.
const CALL_REACH := 1.5
const NONE := 0
const TOO_WIDE := -1

## The bridges of all gates: the id of a gate and its decks, at most one on each side.
## `occupied` holds the cells of the buildings.
static func all(world: World, buildings: Dictionary, occupied: Dictionary) -> Dictionary[String, Array]:
	var found: Dictionary[String, Array] = {}
	for id: String in buildings:
		if Placement.is_gate(buildings[id]):
			var decks := of_gate(world, buildings[id], occupied)
			if not decks.is_empty():
				found[id] = decks
	return found

## A deck is {"side", "length", "cells", "landing"}: 1 or -1 along Placement.gate_across, the number of cells to the far bank,
## those cells, and the cells of the bank behind them.
static func of_gate(world: World, gate: Dictionary, occupied: Dictionary) -> Array[Dictionary]:
	var decks: Array[Dictionary] = []
	for side: int in [1, -1]:
		var length := _length(world, gate, side)
		if length < 1:
			continue
		var out := Placement.gate_across(gate.gate_axis) * side
		var deck := {"side": side, "length": length, "cells": [] as Array[Vector2i], "landing": [] as Array[Vector2i]}
		for tile in Placement.building_cells(gate):
			for step in range(1, length + 1):
				deck.cells.append(tile + out * step)
			deck.landing.append(tile + out * (length + 1))
		if not deck.cells.any(func(cell: Vector2i) -> bool: return occupied.has(cell)):
			decks.append(deck)
	return decks

## Whether water in front of the gate is too wide for a bridge.
static func is_out_of_reach(world: World, gate: Dictionary) -> bool:
	return [1, -1].any(func(side: int) -> bool: return _length(world, gate, side) == TOO_WIDE)

## The middle of the gate has to reach the far bank. The other lanes may make the bridge longer where the bank is uneven.
static func _length(world: World, gate: Dictionary, side: int) -> int:
	var out := Placement.gate_across(gate.gate_axis) * side
	var length := _reach(world, Vector2i(Placement.point(gate)), out)
	if length > 0:
		for tile in Placement.building_cells(gate):
			length = maxi(length, _reach(world, tile, out))
	return length

static func _reach(world: World, tile: Vector2i, out: Vector2i) -> int:
	var wet := false
	for step in range(1, LONGEST + 2):
		var cell := tile + out * step
		if world.is_water(cell):
			wet = true
		elif wet:
			return step - 1 if world.contains_cell(cell) and world.is_walkable(cell) else TOO_WIDE
		elif step > DRY_START:
			return NONE
	return TOO_WIDE

## The water that lies under the bridges of open gates.
static func covered(world: World, buildings: Dictionary, bridges: Dictionary[String, Array]) -> Dictionary[Vector2i, bool]:
	var cells: Dictionary[Vector2i, bool] = {}
	for id in bridges:
		if not Placement.gate_open(buildings.get(id, {})):
			continue
		for deck: Dictionary in bridges[id]:
			for cell: Vector2i in deck.cells:
				if world.is_water(cell):
					cells[cell] = true
	return cells

## Whether somebody stands on the far bank by the end of one of these decks.
static func is_at_far_end(decks: Array, place: Vector2) -> bool:
	return decks.any(func(deck: Dictionary) -> bool:
		return deck.landing.any(func(cell: Vector2i) -> bool: return place.distance_to(Vector2(cell)) <= CALL_REACH))
