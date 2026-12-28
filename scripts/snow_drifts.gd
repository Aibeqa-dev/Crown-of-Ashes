extends RefCounted
## Deep snow that the wind piles up in random places while snow lies on the ground.
## The server and every client work out the same drifts from the world seed and the day, so none are sent or saved.

const World = preload("res://scripts/world_system.gd")
const Calendar = preload("res://scripts/game_calendar.gd")

const BLOCK := 8
const CHANCE := 52
const LEAST := Vector2(1.7, 1.25)
const MOST := Vector2(2.6, 1.8)
# Furthest that a drift reaches from its center.
const REACH := 3.0
# A knee is 0.26 above the ground.
const LOW_PEAK := 0.29
const HIGH_PEAK := 0.35

# Snow that slows a step, and snow deep enough to bring a person down.
const SHALLOW := 0.08
const DEEP := 0.20
const WALK_SPEED := 3.0
const WADE_SPEED := 0.85
const CRAWL_SPEED := 0.48
# Seconds of walking in deep snow before the fall.
const WADE_SECONDS := 1.5
const FALL_SECONDS := 1.35
const RISE_SECONDS := 1.15
# A new hero comes to and gets up from the bare ground.
const WAKE_SECONDS := 4.6
# Residents and enemies move in jumps between decisions, so a short stop is still walking.
const STEP_GAP := 0.4
# Seconds without a step after which they give up crawling and get up.
const IDLE_SECONDS := 0.8

const WADE := "wade"
const FALL := "fall"
const CRAWL := "crawl"
const RISE := "rise"
const SLEEP := "sleep"
const WAKE := "wake"
const PRONE := [FALL, CRAWL, RISE, SLEEP, WAKE]

var _world: World
var _seed := 0
var _day := -1
# The drift of each block, or an empty dictionary.
var _blocks: Dictionary[Vector2i, Dictionary] = {}

func setup(world: World) -> void:
	_world = world
	_seed = int(world.get("_world_seed"))
	_day = -1
	_blocks.clear()

## Share of the full height, from 0 to 1. The wind needs time to pile the snow up.
static func growth(snow: float) -> float:
	return smoothstep(0.35, 0.95, snow)

## Every snowfall leaves its drifts in new places.
func select_day(calendar: float) -> bool:
	var day := floori(calendar / Calendar.DAY_SECONDS)
	if day == _day:
		return false
	_day = day
	_blocks.clear()
	return true

func lie(calendar: float) -> bool:
	return growth(Calendar.snow_cover(calendar, _seed)) > 0.0

func depth_at(point: Vector2, calendar: float, occupied: Dictionary) -> float:
	var grown := growth(Calendar.snow_cover(calendar, _seed))
	if grown <= 0.0:
		return 0.0
	select_day(calendar)
	var depth := 0.0
	for drift in around(Rect2(point, Vector2.ZERO)):
		var share := shape(drift, point - drift.center)
		if share > 0.0 and is_clear(drift, occupied):
			depth = maxf(depth, share * float(drift.peak))
	return depth * grown

func around(area: Rect2) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var reached := area.grow(REACH)
	var first := Vector2i((reached.position / BLOCK).floor())
	var last := Vector2i((reached.end / BLOCK).floor())
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var block := Vector2i(x, y)
			if not _blocks.has(block):
				_blocks[block] = _pile(block)
			if not _blocks[block].is_empty():
				found.append(_blocks[block])
	return found

## People keep the snow around their buildings cleared.
static func is_clear(drift: Dictionary, occupied: Dictionary) -> bool:
	for cell: Vector2i in drift.cells:
		if occupied.has(cell):
			return false
	return true

## Height at an offset from the center, as a share of the peak.
static func shape(drift: Dictionary, offset: Vector2) -> float:
	if offset.length_squared() >= REACH * REACH:
		return 0.0
	var local := offset.rotated(-float(drift.turn)) / Vector2(drift.size)
	var angle := local.angle()
	var edge := 1.0 + 0.07 * sin(angle * 2.0 + float(drift.bend)) + 0.06 * sin(angle * 3.0 - 2.0 * float(drift.bend))
	return 1.0 - smoothstep(0.30, 1.0, local.length() / edge)

func _pile(block: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, _day, block, "drift"])
	if rng.randi_range(0, 99) >= CHANCE:
		return {}
	var center := Vector2(block * BLOCK) + Vector2(rng.randf_range(2.0, BLOCK - 2.0), rng.randf_range(2.0, BLOCK - 2.0))
	var drift := {
		"center": center, "turn": rng.randf() * TAU, "bend": rng.randf() * TAU,
		"size": Vector2(rng.randf_range(LEAST.x, MOST.x), rng.randf_range(LEAST.y, MOST.y)),
		"peak": rng.randf_range(LOW_PEAK, HIGH_PEAK), "cells": [],
	}
	var limit := ceili(REACH)
	var middle := Vector2i(center.round())
	for y in range(-limit, limit + 1):
		for x in range(-limit, limit + 1):
			var cell := middle + Vector2i(x, y)
			var nearest := center.clamp(Vector2(cell) - Vector2.ONE * 0.5, Vector2(cell) + Vector2.ONE * 0.5)
			if shape(drift, nearest - center) <= 0.0 and shape(drift, Vector2(cell) - center) <= 0.0:
				continue
			if not _world.contains_cell(cell) or not _world.is_walkable(cell) or _world.is_bridged(cell):
				return {}
			drift.cells.append(cell)
	return drift

## Moves a person's struggle with the snow one step on: wading, falling, crawling and getting up.
static func struggle(state: Dictionary, depth: float, walking: bool, now: float, delta: float) -> void:
	if not state.has("stage"):
		_enter(state, "", now)
	var stage: String = state.stage
	var spent := now - float(state.since)
	match stage:
		FALL:
			if spent >= FALL_SECONDS:
				_enter(state, CRAWL, now)
		CRAWL:
			if depth < SHALLOW:
				_enter(state, RISE, now)
		RISE:
			if spent >= RISE_SECONDS:
				_enter(state, WADE if depth >= SHALLOW else "", now)
		_:
			var wading := WADE if depth >= SHALLOW else ""
			if stage != wading:
				_enter(state, wading, now)
			if walking and depth >= DEEP:
				state.toil = float(state.toil) + delta
				if float(state.toil) >= WADE_SECONDS:
					_enter(state, FALL, now)

## The same for residents and enemies, whose steps are known only from their places.
## One who is busy, such as an enemy striking from the ground, stays down.
static func trudge(state: Dictionary, depth: float, point: Vector2, busy: bool, now: float, delta: float) -> void:
	if state.get("at", Vector2.INF) != point:
		state.at = point
		state.moved = now
	state.depth = depth
	if state.get("stage", "") == CRAWL and not busy and now - maxf(state.moved, state.since) > IDLE_SECONDS:
		_enter(state, RISE, now)
	struggle(state, depth, now - float(state.moved) < STEP_GAP, now, delta)

static func _enter(state: Dictionary, stage: String, now: float) -> void:
	state.stage = stage
	state.since = now
	state.toil = 0.0

static func speed(stage: String, depth: float) -> float:
	match stage:
		WADE:
			return lerpf(WALK_SPEED, WADE_SPEED, smoothstep(0.0, DEEP, depth))
		CRAWL:
			return CRAWL_SPEED
		FALL, RISE:
			return 0.0
	return WALK_SPEED
