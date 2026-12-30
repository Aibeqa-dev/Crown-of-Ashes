extends RefCounted
## Wild populations are assigned to seeded 32-by-32 tile regions.

const REGION_SIDE := 32
const DAY_SECONDS := preload("res://scripts/resource_rules.gd").DAY_SECONDS
## Worlds made before the other species keep what they have and get the newcomers in regions already visited.
const FIRST_SPECIES := ["pig", "chicken"]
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
	# wary: how close a hero may come before the animal runs. A running hero is noticed from twice as far.
	"deer": {
		"terrain": {"forest": 100, "plain": 70, "hill": 45},
		"chance": 0.60, "pack": Vector2i(1, 3), "limit": 3, "respawn_days": Vector2i(2, 3),
		"health": 40.0, "speed": 1.3, "flee_speed": 3.85, "roam": 9, "wary": 3.6,
		"loot": {"raw_venison": {"chance": 1.0, "amount": Vector2i(3, 5)},
			"deer_hide": {"chance": 1.0, "amount": Vector2i.ONE}},
	},
	# apart: distance between a den and settlements, starting places and heroes.
	# hunt: sight and leash in cells, a pace below the run of a hero, damage of one bite and the pause after it.
	"wolf": {
		"terrain": {"forest": 100, "hill": 60, "swamp": 40},
		"chance": 0.45, "pack": Vector2i(2, 3), "limit": 3, "respawn_days": Vector2i(2, 4),
		"health": 48.0, "speed": 1.4, "flee_speed": 4.2, "roam": 8, "apart": 16.0,
		"hunt": {"sight": 6.5, "leash": 15.0, "speed": 3.7, "damage": 6.0, "pause": 1.7},
		"loot": {"wolf_hide": {"chance": 1.0, "amount": Vector2i.ONE},
			"animal_fat": {"chance": 0.5, "amount": Vector2i.ONE}},
	},
	# The only bear of the world lives in the den, see den_bear.gd. Nobody finds one in the woods, and residents do not hunt it.
	"bear": {
		"terrain": {}, "chance": 0.0, "pack": Vector2i.ONE, "limit": 1, "respawn_days": Vector2i(8, 8), "lone": true,
		"health": 260.0, "speed": 1.5, "flee_speed": 3.6, "roam": 2,
		"hunt": {"sight": 7.0, "leash": 15.0, "speed": 3.6, "damage": 18.0, "pause": 1.7},
		"loot": {"bear_hide": {"chance": 1.0, "amount": Vector2i(2, 2)},
			"animal_fat": {"chance": 1.0, "amount": Vector2i(3, 5)}},
	},
}
