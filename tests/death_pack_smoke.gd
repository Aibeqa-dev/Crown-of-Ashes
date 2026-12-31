extends "res://tests/checks.gd"

const Sim = preload("res://scripts/simulation.gd")
const Saves = preload("res://scripts/save_system.gd")
const Pack = preload("res://scripts/pack_inventory.gd")
const World = preload("res://scripts/world_system.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Models = preload("res://scripts/world_models_3d.gd")
const SEED := 1848
const TOKEN := "death-pack-smoke-profile"
const VILLAGE := Vector2i(0, 0)
const FALL := Vector2(6.15, 4.25)

class ClearWorld extends World:
	func _terrain_value(_cell: Vector2i) -> int:
		return Tile.PLAIN

	func resource_at(_cell: Vector2i) -> String:
		return ""

var path := "user://death-pack-smoke-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]

func _run() -> void:
	var passed := _verify() and _verify_avatar()
	for suffix: String in ["", ".bak", ".tmp"]:
		var file := ProjectSettings.globalize_path(path + suffix)
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	if passed:
		print("DEATH_PACK_OK location, quick slots, worn clothes, durability, saved contents, partial recovery, fallback and preview")
	quit(0 if passed else 1)

func _verify() -> bool:
	var initial := Sim.new()
	if not _check(initial.open(SEED, path).is_empty(), "open a fresh world"):
		return false
	var old: Dictionary = initial.data.duplicate(true)
	old.version = Saves.QUICK_ACCESS_VERSION
	old.erase("death_packs")
	if not _check(Saves.write_world(path, old) == OK, "write a version 14 save without death packs"):
		return false
	var sim := Sim.new()
	if not _check(sim.open(SEED, path).is_empty() and sim.data.death_packs.is_empty(), "migrate previous saves"):
		return false
	sim.world = ClearWorld.new(SEED)
	var id := sim.login(1, TOKEN, "Елшибек")
	var player: Dictionary = sim.data.players[id]
	sim.data.settlements[sim.settlement_owner(id)] = {"owner": sim.settlement_owner(id), "x": VILLAGE.x, "y": VILLAGE.y, "name": "Ashvale"}
	player.spawn_x = 3
	player.spawn_y = 2
	player.x = FALL.x
	player.y = FALL.y
	player.equipped = 5
	player.clothing = "leather_clothing"
	player.bag[5] = {"item": "bow", "qty": 2, "durabilities": [3]}
	player.bag[Pack.SLOT_COUNT - 1] = {"item": "wood", "qty": 23}
	var worn_bag: Array = player.bag.duplicate(true)
	if not _check(sim._apply_player_damage(id, player, 100.0), "lethal damage uses the normal death path"):
		return false
	if not _check(Sim.position(player).is_equal_approx(FALL) and player.bag == worn_bag and sim.data.death_packs.is_empty()
			and sim.command(1, "return_home", []) == "", "stay there until the player returns"):
		return false
	if not _check(Sim.position(player) == Vector2(VILLAGE) and player.health == 100.0 and player.respawns == 1
			and player.bag == Pack.new_bag() and player.clothing == "" and player.equipped == 0,
			"respawn at the village with empty bags, quickbar and equipment"):
		return false
	if not _check(sim.data.death_packs.size() == 1, "spawn one backpack"):
		return false
	var pack_id: String = sim.data.death_packs.keys()[0]
	var lost: Dictionary = sim.data.death_packs[pack_id]
	if not _check(Sim.position(lost).is_equal_approx(FALL) and lost.bag == worn_bag and lost.clothing == "leather_clothing",
			"preserve location, both inventories and the garment"):
		return false
	if not _check(sim.command(1, "pickup", [pack_id]) == "too_far" and sim.save() == OK,
			"reject remote pickup and persist the backpack"):
		return false
	var restored := Sim.new()
	if not _check(restored.open(SEED, path).is_empty() and restored.data.version == Saves.VERSION
			and restored.data.death_packs.has(pack_id), "reload the saved backpack"):
		return false
	restored.world = ClearWorld.new(SEED)
	if not _check(restored.login(1, TOKEN, "Елшибек") == id, "reconnect as the empty player"):
		return false
	player = restored.data.players[id]
	player.x = FALL.x
	player.y = FALL.y
	restored.refresh_spatial()
	var public: Dictionary = restored.snapshot(id).drops.get(pack_id, {})
	if not _check(public.get("item") == "death_backpack" and not public.has("bag"), "publish a ground marker without its private contents"):
		return false
	for slot: int in range(Pack.SLOT_COUNT - 1):
		player.bag[slot] = {"item": "stone", "qty": Pack.STACK_LIMIT}
	var first_recovery := restored.command(1, "pickup", [pack_id])
	var first_slot: Dictionary = player.bag.back()
	if not _check(first_recovery == "picked_up:2"
			and first_slot.get("item") == "bow" and Pack.remaining_durability(first_slot) == 3
			and restored.data.death_packs[pack_id].clothing == "leather_clothing",
			"recover the worn tools, leaving anything that does not fit (%s, %s)" % [first_recovery, first_slot]):
		return false
	for slot: int in range(2):
		player.bag[slot] = {}
	restored.clock += 1.0
	var recovery := restored.command(1, "pickup", [pack_id])
	var carried := Pack.summary(player.bag)
	if not _check(recovery == "picked_up:24" and not restored.data.death_packs.has(pack_id)
			and player.clothing == "" and carried.wood == 23 and carried.leather_clothing == 1,
			"recover remaining items and clothing into slots, removing the depleted backpack"):
		return false
	restored.data.settlements.erase(restored.settlement_owner(id))
	player.bag = Pack.new_bag()
	restored.respawn(id, player)
	return _check(Sim.position(player) == Vector2(3, 2) and player.respawns == 2
		and restored.data.death_packs.is_empty(), "use the original spawn before founding a village and skip empty backpacks")

func _verify_avatar() -> bool:
	var models := Models.new()
	var visual := models.instantiate_model("player", true)
	root.add_child(visual)
	Avatar.apply(visual, {}, "", "", false, true)
	var bare := visual.find_child("AvatarPart_Bare", true, false) as MeshInstance3D
	var reaches_ground := bare != null and bare.mesh.get_aabb().position.y < 0.05
	var surfaces := []
	for index in bare.mesh.get_surface_count() if bare != null else 0:
		surfaces.append(bare.mesh.surface_get_material(index).resource_name)
	var has_linen := "skin" in surfaces and "legs" in surfaces
	Avatar.apply(visual, {}, "leather_clothing")
	var dressed := visual.find_child("AvatarPart_Bare", true, false) == null
	visual.free()
	return _check(reaches_ground and has_linen and dressed, "show the undressed rig and restore the clothed mesh")
