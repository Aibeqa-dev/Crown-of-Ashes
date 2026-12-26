extends RefCounted
## The only door between the game and the experimental graphics: client.gd calls `apply` with the player's setting.
## Each part is a child of the view and gives the look of the game back when it is switched off.

const Lighting = preload("res://GraphicsOverhaul/Lighting/lighting_overhaul.gd")
const Materials = preload("res://GraphicsOverhaul/Materials/material_overhaul.gd")
const Ground = preload("res://GraphicsOverhaul/Terrain/ground_overhaul.gd")
const Relief = preload("res://GraphicsOverhaul/Terrain/relief_overhaul.gd")
const Vegetation = preload("res://GraphicsOverhaul/Vegetation/vegetation_overhaul.gd")
const People = preload("res://GraphicsOverhaul/People/people_overhaul.gd")
const VillageLife = preload("res://GraphicsOverhaul/Village/village_overhaul.gd")
const Air = preload("res://GraphicsOverhaul/Air/air_overhaul.gd")
const Mood = preload("res://GraphicsOverhaul/Mood/mood_overhaul.gd")
const PARTS := {
	"LightingOverhaul": Lighting, "MaterialOverhaul": Materials, "GroundOverhaul": Ground, "ReliefOverhaul": Relief, "VegetationOverhaul": Vegetation,
	"PeopleOverhaul": People, "VillageOverhaul": VillageLife, "AirOverhaul": Air,
}

## Call it after view.setup(). Repeated calls with the same value change nothing.
## The grim look is a setting of its own and works over the old graphics too.
static func apply(view: Node3D, wanted: bool, grim := false) -> void:
	var mood := view.get_node_or_null(^"MoodOverhaul")
	if mood != null:
		# It remembers the values below it, so it steps aside while the other parts change them.
		mood.enabled = false
	for part: String in PARTS:
		var node := view.get_node_or_null(NodePath(part))
		if node != null:
			node.enabled = wanted
		elif wanted:
			# A part returns null and stays away where the renderer is not Forward+.
			PARTS[part].attach(view)
	if not grim:
		return
	if mood != null:
		mood.enabled = true
	else:
		Mood.attach(view)
