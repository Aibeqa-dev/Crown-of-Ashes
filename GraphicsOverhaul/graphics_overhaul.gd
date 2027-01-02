extends RefCounted
## Lays light, materials, hills and life of the village over World3D. client.gd calls `apply` once for every new view.
## Each part is a child of the view and disappears with it.

const Lighting = preload("res://GraphicsOverhaul/Lighting/lighting_overhaul.gd")
const Materials = preload("res://GraphicsOverhaul/Materials/material_overhaul.gd")
const Ground = preload("res://GraphicsOverhaul/Terrain/ground_overhaul.gd")
const Relief = preload("res://GraphicsOverhaul/Terrain/relief_overhaul.gd")
const People = preload("res://GraphicsOverhaul/People/people_overhaul.gd")
const VillageLife = preload("res://GraphicsOverhaul/Village/village_overhaul.gd")
const Air = preload("res://GraphicsOverhaul/Air/air_overhaul.gd")
const PARTS := {
	"LightingOverhaul": Lighting, "MaterialOverhaul": Materials, "GroundOverhaul": Ground, "ReliefOverhaul": Relief,
	"PeopleOverhaul": People, "VillageOverhaul": VillageLife, "AirOverhaul": Air,
}

## Without a window, or while nothing is drawn, there is no picture to prepare.
static func is_drawn() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.render_loop_enabled

## Call it after view.setup(). A repeated call changes nothing.
static func apply(view: Node3D) -> void:
	for part: String in PARTS:
		if not view.has_node(NodePath(part)):
			# A part returns null and stays away where the renderer is not Forward+.
			PARTS[part].attach(view)
