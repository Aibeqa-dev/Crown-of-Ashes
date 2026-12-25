extends RefCounted
## Wild populations are assigned to seeded 32-by-32 tile regions.

const REGION_SIDE := 32
const DAY_SECONDS := preload("res://scripts/resource_rules.gd").DAY_SECONDS
const SPECIES := {
	"pig": {
		"terrain": {"forest": 100, "hill": 70, "plain": 45, "swamp": 35},
		"chance": 0.74, "pack": Vector2i(1, 3), "limit": 3, "respawn_days": Vector2i(2, 3),
		"health": 46.0, "speed": 1.55, "flee_speed": 3.05, "roam": 6,
		"loot": {"raw_meat": {"chance": 1.0, "amount": Vector2i(2, 4)},
			"pig_hide": {"chance": 1.0, "amount": Vector2i.ONE},
			"animal_fat": {"chance": 2.0 / 3.0, "amount": Vector2i(1, 2)}},
	},
	"chicken": {
		"terrain": {"plain": 100, "forest": 65, "hill": 30},
		"chance": 0.83, "pack": Vector2i(2, 4), "limit": 4, "respawn_days": Vector2i(1, 2),
		"health": 22.0, "speed": 1.35, "flee_speed": 3.55, "roam": 5,
		"loot": {"raw_chicken": {"chance": 1.0, "amount": Vector2i(1, 2)},
			"chicken_skin": {"chance": 1.0, "amount": Vector2i.ONE},
			"feather": {"chance": 1.0, "amount": Vector2i(2, 5)}},
	},
}
