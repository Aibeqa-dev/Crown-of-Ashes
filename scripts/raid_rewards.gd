extends RefCounted

const Placement = preload("res://scripts/building_placement.gd")
const Economy = preload("res://scripts/economy_catalog.gd")

const SCHOOLS := ["defense", "army", "economy"]
const RARITY_SCALE := [1.0, 1.25, 1.5, 1.8]
const MAX_PERCENT := 60
const SIMPLE := ["guard_slots", "recruit", "wall_stock", "army_stock", "wood_stock"]
const STOCK := {"wall_stock": "stone", "army_stock": "iron_ingot", "wood_stock": "wood"}
const CARDS := {
	"wall_hp": ["defense", "Крепкие стены", "Sturdy walls", 12],
	"gate_hp": ["defense", "Укреплённые ворота", "Reinforced gates", 14],
	"trap_power": ["defense", "Мощные ловушки", "Stronger traps", 16],
	"ballista_range": ["defense", "Дальнобойные баллисты", "Longer ballista range", 10],
	"repair_speed": ["defense", "Быстрый ремонт", "Faster repairs", 16],
	"reload_speed": ["defense", "Быстрая перезарядка", "Faster reload", 12],
	"guard_hp": ["army", "Здоровье защитников", "Defender health", 13],
	"archer_power": ["army", "Урон лучников", "Archer damage", 12],
	"guard_speed": ["army", "Темп атак защитников", "Defender attack speed", 10],
	"guard_slots": ["army", "Лимит бойцов", "Fighter capacity", 1],
	"healing": ["army", "Лечение защитников", "Defender healing", 13],
	"recruit": ["army", "Бесплатный наём бойца у алтаря", "Free fighter at the altar", 1],
	"wood_yield": ["economy", "Добыча дерева", "Wood yield", 14],
	"stone_yield": ["economy", "Добыча камня", "Stone yield", 14],
	"industry": ["economy", "Скорость производства", "Production speed", 13],
	"build_price": ["economy", "Скидка на строительство", "Construction discount", 10],
	"build_speed": ["economy", "Скорость строительства", "Construction speed", 15],
	"repair_price": ["economy", "Скидка на ремонт", "Repair discount", 10],
	"wall_stock": ["defense", "Камень для стен", "Stone for walls", 14],
	"army_stock": ["army", "Железо для защитников", "Iron for the guard", 6],
	"wood_stock": ["economy", "Древесина для строительства", "Wood for construction", 22],
}

static func state(data: Dictionary, owner: String) -> Dictionary:
	return data.get_or_add("raid_rewards", {}).get_or_add(owner, {"offers": [], "perks": {}, "last_serial": 0, "vouchers": 0})

static func rank(data: Dictionary, owner: String, perk: String) -> int:
	return int(data.get("raid_rewards", {}).get(owner, {}).get("perks", {}).get(perk, 0))

static func factor(data: Dictionary, owner: String, perk: String) -> float:
	return 1.0 + rank(data, owner, perk) / 100.0

static func label(perk: String, language: String) -> String:
	return CARDS[perk][1 if language == "ru" else 2]

static func award(sim: RefCounted, raid: Dictionary) -> void:
	var rewards := state(sim.data, raid.owner)
	var serial := int(raid.get("serial", 1))
	if int(rewards.last_serial) >= serial:
		return
	rewards.last_serial = serial
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([sim.data.seed, raid.owner, raid.id, "reward"])
	var choices: Array[Dictionary] = []
	for school in SCHOOLS:
		var eligible: Array[String] = []
		var supply := ""
		for id: String in CARDS:
			if CARDS[id][0] != school:
				continue
			if STOCK.has(id):
				supply = id
			elif rank(sim.data, raid.owner, id) < _limit(id):
				eligible.append(id)
		var perk := supply if eligible.is_empty() else eligible[rng.randi_range(0, eligible.size() - 1)]
		var rarity := rng.rand_weighted(PackedFloat32Array([0.57, 0.28, 0.12, 0.03]))
		var amount := mini(_limit(perk) - rank(sim.data, raid.owner, perk), roundi(CARDS[perk][3] * RARITY_SCALE[rarity]))
		if perk in SIMPLE:
			amount = int(CARDS[perk][3])
			rarity = 0
		choices.append({"id": perk, "rarity": rarity, "amount": amount})
	rewards.offers.append({"raid": str(raid.id), "wave": int(raid.get("wave", 1)), "choices": choices, "votes": {}})

static func offer(sim: RefCounted, owner: String) -> Dictionary:
	var record: Dictionary = sim.data.get("raid_rewards", {}).get(owner, {})
	var offers: Array = record.get("offers", [])
	if offers.is_empty():
		return {}
	var first: Dictionary = offers[0].duplicate(true)
	for card: Dictionary in first.choices:
		card.amount = int(card.amount)
		card.rarity = int(card.rarity)
	first.wave = int(first.wave)
	var eligible := _voters(sim, owner)
	first.needed = floori(eligible.size() * 0.5) + 1
	for voter: String in first.votes.keys():
		if voter not in eligible:
			first.votes.erase(voter)
	return first

static func vote(sim: RefCounted, owner: String, player: String, raid_id: String, perk: String) -> String:
	var rewards := state(sim.data, owner)
	var offers: Array = rewards.offers
	var voters := _voters(sim, owner)
	if offers.is_empty() or offers[0].raid != raid_id or player not in voters:
		return "denied"
	var pending: Dictionary = offers[0]
	for card: Dictionary in pending.choices:
		if card.id != perk:
			continue
		pending.votes[player] = perk
		var agree := 0
		for id in voters:
			agree += int(pending.votes.get(id, "") == perk)
		if agree * 2 <= voters.size():
			return "td_vote_waiting"
		offers.pop_front()
		_apply(sim, owner, perk, int(card.amount))
		_refresh_pending(sim.data, owner, offers)
		return "td_reward_chosen"
	return "denied"

static func _voters(sim: RefCounted, owner: String) -> Array[String]:
	var members: Array[String] = []
	for player: String in sim.sessions.values():
		if sim.settlement_owner(player) == owner and player not in members:
			members.append(player)
	return members

static func _limit(perk: String) -> int:
	return 3 if perk == "guard_slots" else (5 if perk == "recruit" else MAX_PERCENT)

static func _apply(sim: RefCounted, owner: String, perk: String, amount: int) -> void:
	var rewards := state(sim.data, owner)
	if STOCK.has(perk):
		var altar: String = sim.altar_id(owner)
		if not altar.is_empty():
			sim.ruins.leave_goods(sim.next_id("r"), sim.position(sim.data.buildings[altar]), {STOCK[perk]: amount})
		return
	var previous := rank(sim.data, owner, perk)
	rewards.perks[perk] = mini(_limit(perk), previous + amount)
	if perk == "recruit":
		rewards.vouchers = int(rewards.vouchers) + 1
	if perk in ["wall_hp", "gate_hp", "repair_price"]:
		for id: String in sim.by_owner.get(owner, []):
			apply_to_structure(sim.data, sim.data.buildings[id])
	if perk == "guard_hp":
		for id: String in sim.fighter_ids(owner):
			var guard: Dictionary = sim.data.npcs[id]
			var prior := float(guard.get("max_health", 100.0))
			var maximum := prior / (1.0 + previous / 100.0) * factor(sim.data, owner, perk)
			guard.max_health = maximum
			guard.health = minf(maximum, float(guard.health) + maximum - prior)

static func apply_to_structure(data: Dictionary, record: Dictionary) -> void:
	var owner := str(record.owner)
	var repair := rank(data, owner, "repair_price")
	if repair > 0:
		record.raid_repair_cut = repair / 100.0
	if not Placement.is_fence(record.type):
		return
	var perk := "gate_hp" if Placement.is_gate(record) else "wall_hp"
	var addition := rank(data, owner, perk) / 100.0
	var old := float(record.get("raid_fort_bonus", 0.0))
	if is_equal_approx(old, addition):
		return
	var prior := float(record.get("max_hp", Economy.BUILDINGS[record.type].hit_points))
	var maximum := roundf(prior / (1.0 + old) * (1.0 + addition))
	record.raid_fort_bonus = addition
	record.max_hp = maximum
	record.hp = clampf(float(record.hp) + maximum - prior, 1.0, maximum)

static func _refresh_pending(data: Dictionary, owner: String, offers: Array) -> void:
	for pending: Dictionary in offers:
		for card: Dictionary in pending.choices:
			var perk := str(card.id)
			if STOCK.has(perk):
				continue
			var room := _limit(perk) - rank(data, owner, perk)
			if room <= 0:
				for replacement: String in STOCK:
					if CARDS[replacement][0] == CARDS[perk][0]:
						card.id = replacement
						card.amount = int(CARDS[replacement][3])
						card.rarity = 0
						break
			else:
				card.amount = mini(int(card.amount), room)
