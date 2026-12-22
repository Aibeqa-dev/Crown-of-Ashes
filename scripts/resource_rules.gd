extends RefCounted

const DAY_SECONDS := preload("res://scripts/game_calendar.gd").DAY_SECONDS
const IDS := ["", "wood", "stone", "branch", "loose_stone", "fiber", "reed", "clay", "iron_ore", "cotton", "seeds", "herbs"]
const TOOL_BASES := {"iron_pickaxe": "pickaxe", "iron_shovel": "shovel"}

# Weights are per thousand suitable tiles. Group size is the number of candidates
# sharing a seeded patch, before spacing, terrain, and occupancy are applied.
const RULES := {
	"wood": {
		"item": "log", "tool": "axe", "tiles": ["forest", "plain", "swamp"],
		"break_hits": Vector2i(4, 5),
		"density": {"forest": 260, "plain": 32, "swamp": 38}, "group": Vector2i(4, 7),
		"spacing": 2, "amount": Vector2i(3, 5), "respawn_days": Vector2i(3, 5),
	},
	"stone": {
		"item": "stone", "tool": "pickaxe", "tiles": ["hill", "plain"],
		"break_hits": Vector2i(4, 5),
		"density": {"hill": 170, "plain": 32}, "group": Vector2i(2, 4), "rocky": true,
		"spacing": 2, "amount": Vector2i(3, 5), "respawn_days": Vector2i(3, 5),
	},
	"branch": {
		"item": "branch", "tool": "", "tiles": ["forest", "plain", "swamp", "hill"],
		"density": {"forest": 57, "plain": 23, "swamp": 25, "hill": 12}, "group": Vector2i.ONE,
		"spacing": 2, "amount": Vector2i(1, 2), "respawn_days": Vector2i(2, 3),
	},
	"loose_stone": {
		"item": "stone", "tool": "", "tiles": ["hill", "plain", "forest", "swamp"],
		"density": {"hill": 68, "plain": 38, "forest": 23, "swamp": 13}, "group": Vector2i.ONE,
		"spacing": 2, "amount": Vector2i(1, 3), "respawn_days": Vector2i(2, 3),
	},
	"fiber": {
		"item": "fiber", "tool": "", "tiles": ["plain", "forest", "hill"],
		"density": {"plain": 100, "forest": 64, "hill": 25}, "group": Vector2i.ONE,
		"spacing": 2, "amount": Vector2i(2, 4), "respawn_days": Vector2i(1, 2),
	},
	"reed": {
		"item": "reed", "tool": "", "tiles": ["plain", "forest", "swamp", "hill"],
		"density": {"plain": 340, "forest": 155, "swamp": 440, "hill": 80}, "group": Vector2i(2, 5), "shore": true,
		"spacing": 1, "amount": Vector2i(2, 4), "respawn_days": Vector2i(1, 2),
	},
	"clay": {
		"item": "clay", "tool": "shovel", "tiles": ["plain", "swamp", "forest", "hill"],
		"density": {"plain": 94, "swamp": 107, "forest": 35, "hill": 52}, "group": Vector2i(2, 4), "wet": true,
		"spacing": 2, "amount": Vector2i(2, 4), "respawn_days": Vector2i(3, 5),
	},
	"iron_ore": {
		"item": "iron_ore", "tool": "pickaxe", "tiles": ["hill", "plain"],
		"break_hits": Vector2i(4, 5),
		"density": {"hill": 32, "plain": 10}, "group": Vector2i(2, 3), "rocky": true, "min_distance": 28,
		"min_from_clearing": 15,
		"spacing": 2, "amount": Vector2i(2, 4), "respawn_days": Vector2i(3, 5),
	},
	"cotton": {
		"item": "cotton", "tool": "", "tiles": ["plain"],
		"density": {"plain": 19}, "group": Vector2i(1, 3), "min_distance": 34,
		"min_from_clearing": 15,
		"spacing": 3, "amount": Vector2i(1, 3), "respawn_days": Vector2i(2, 3),
	},
	"seeds": {
		"item": "seeds", "tool": "", "tiles": ["plain", "forest"],
		"density": {"plain": 31, "forest": 22}, "group": Vector2i(1, 2),
		"spacing": 2, "amount": Vector2i(1, 3), "respawn_days": Vector2i(1, 2),
	},
	"herbs": {
		"item": "herbs", "tool": "", "tiles": ["plain", "forest", "swamp"],
		"density": {"plain": 38, "forest": 38, "swamp": 29}, "group": Vector2i(1, 3),
		"spacing": 2, "amount": Vector2i(1, 3), "respawn_days": Vector2i(1, 2),
	},
}

static func tool_matches(required: String, held: String) -> bool:
	return required.is_empty() or TOOL_BASES.get(held, held) == required
