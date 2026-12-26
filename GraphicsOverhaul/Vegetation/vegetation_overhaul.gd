extends Node
## Experimental trees and grass for World3D: open crowns in nine shapes, and a thicker meadow that waves in the wind.
## The cells, the size of a tree for picking and the wood in it stay the same, only the look changes.
## Removing the node brings the plants of the game back.
##
## var vegetation := VegetationOverhaul.attach(view)

const VegetationOverhaul = preload("res://GraphicsOverhaul/Vegetation/vegetation_overhaul.gd")
const GRASS_SHADER = preload("res://GraphicsOverhaul/Vegetation/overhaul_grass.gdshader")
const MODELS := "res://GraphicsOverhaul/Vegetation/models/%s.glb"
const OWN_MODELS := "res://art/ash/nature/%s.glb"
const TREES := ["tree", "tree_b", "tree_c", "birch", "birch_b", "spruce", "spruce_b", "pine", "pine_b"]
## The tall tufts of the game are straw yellow and look like separate plants. These colors let them grow out of the turf.
const TALL_GRASS := {
	&"deep": Vector3(0.024, 0.036, 0.011), &"bright": Vector3(0.150, 0.180, 0.056), &"warm": Vector3(0.235, 0.205, 0.080),
}
const BENT_BLADES := 7
const SHORT_BLADES := 9

var enabled := true:
	set(value):
		if enabled == value:
			return
		enabled = value
		if _view != null:
			_swap()

var _view: Node3D
# What the other look needs: tree scenes by path, crown materials, the tuft, its shader and the colors of tall grass.
var _scenes: Dictionary = {}
var _crowns: Dictionary[String, ShaderMaterial] = {}
var _tuft: ArrayMesh
var _shader: Shader
var _paint: Dictionary = {}

static func attach(view: Node3D) -> Node:
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return null
	var node := VegetationOverhaul.new()
	node.name = "VegetationOverhaul"
	node._view = view
	for tree: String in TREES:
		node._scenes[OWN_MODELS % tree] = load(MODELS % tree)
	node._shader = GRASS_SHADER
	node._tuft = _grow_tuft(view._terrain._grass_material)
	node._paint = TALL_GRASS.duplicate()
	# The terrain makes its own tuft on demand. It has to exist before it can be put aside.
	view._terrain._tuft()
	view.add_child(node)
	node._swap()
	return node

func _exit_tree() -> void:
	if enabled:
		_swap()

## Exchanges both looks. A second call undoes the first.
func _swap() -> void:
	_swap_trees()
	_swap_grass()

func _swap_trees() -> void:
	var models: RefCounted = _view._models
	for path: String in _scenes:
		# An empty place in the cache makes the game load its own tree when it needs one.
		var other: PackedScene = models._scenes.get(path)
		if _scenes[path] == null:
			models._scenes.erase(path)
		else:
			models._scenes[path] = _scenes[path]
		_scenes[path] = other
	for tree: String in TREES:
		var other: ShaderMaterial = models._crowns.get(tree)
		if _crowns.has(tree):
			models._crowns[tree] = _crowns[tree]
		else:
			models._crowns.erase(tree)
		if other != null:
			_crowns[tree] = other
		else:
			_crowns.erase(tree)
	# Standing trees are planted again with the next look of the view at its resources.
	for record: Dictionary in _view._resources.values():
		if record.source == "wood" and record.available:
			record.asset = "replaced"

func _swap_grass() -> void:
	var terrain: Node3D = _view._terrain
	var tuft: ArrayMesh = terrain._grass_mesh
	terrain._grass_mesh = _tuft
	_tuft = tuft
	var shader: Shader = terrain._grass_material.shader
	terrain._grass_material.shader = _shader
	_shader = shader
	for chunk: Node3D in terrain._chunks.values():
		var field := chunk.get_node_or_null(^"Grass") as MultiMeshInstance3D
		if field != null:
			field.multimesh.mesh = terrain._grass_mesh
	if terrain._plants.has("tall_grass"):
		var material: ShaderMaterial = terrain._plants.tall_grass[1]
		for key: StringName in _paint:
			var other: Variant = material.get_shader_parameter(key)
			material.set_shader_parameter(key, _paint[key])
			_paint[key] = other

## UV.x runs from the root to the tip, UV.y differs from blade to blade.
static func _grow_tuft(material: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 73
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.UP)
	for blade in BENT_BLADES + SHORT_BLADES:
		var bent := blade < BENT_BLADES
		var angle := blade * 2.399963 + rng.randf_range(-0.3, 0.3)
		var lean := Vector3(cos(angle), 0.0, sin(angle))
		# Short blades fill the gaps to the next tuft.
		var foot := lean * (rng.randf_range(0.05, 0.75) if bent else rng.randf_range(0.6, 1.5))
		var turn := angle + rng.randf_range(-0.9, 0.9)
		var side := Vector3(-sin(turn), 0.0, cos(turn)) * (0.072 if bent else 0.085)
		var rise := rng.randf_range(0.95, 1.55) if bent else rng.randf_range(0.5, 0.95)
		var out := lean * rng.randf_range(0.35, 0.95) * rise * 0.7
		var tone := rng.randf()
		if not bent:
			_blade(surface, [foot - side, foot + side, foot + out + Vector3.UP * rise], [0.0, 0.0, 1.0], tone)
			continue
		var middle := foot + out * 0.32 + Vector3.UP * rise * 0.62
		var tip := foot + out + Vector3.UP * rise
		_blade(surface, [foot - side, foot + side, middle + side * 0.7], [0.0, 0.0, 0.6], tone)
		_blade(surface, [foot - side, middle + side * 0.7, middle - side * 0.7], [0.0, 0.6, 0.6], tone)
		_blade(surface, [middle - side * 0.7, middle + side * 0.7, tip], [0.6, 0.6, 1.0], tone)
	surface.set_material(material)
	return surface.commit()

static func _blade(surface: SurfaceTool, points: Array, heights: Array, tone: float) -> void:
	for index in 3:
		surface.set_uv(Vector2(heights[index], tone))
		surface.add_vertex(points[index])
