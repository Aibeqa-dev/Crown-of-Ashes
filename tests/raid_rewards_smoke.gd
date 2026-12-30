extends SceneTree

const Network = preload("res://scripts/network_system.gd")
const Sim = preload("res://scripts/simulation.gd")
const Rewards = preload("res://scripts/raid_rewards.gd")
const RewardPanel = preload("res://scripts/raid_reward_ui.gd")
const Worlds = preload("res://tests/boss_worlds.gd")

var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var path := "user://td-rewards-%d.json" % Time.get_ticks_usec()
	var sim := Sim.new()
	_check(sim.open(1848, path).is_empty(), "World opens")
	var hero := sim.login(1, "2".repeat(48), "Mason")
	Worlds.settle(sim, hero, 1, "oakwood")
	var owner := sim.settlement_owner(hero)
	var raid: Dictionary = sim.data.first_raid
	raid.state = "active"
	raid.owner = owner
	sim.raid.finish_raid(sim, raid, true)
	var offer := Rewards.offer(sim, owner)
	_check(offer.choices.size() == 3, "Three choices")
	var seen := {}
	for card: Dictionary in offer.choices:
		seen[Rewards.CARDS[card.id][0]] = true
	_check(seen.size() == 3, "One choice from each school")
	var host_ui := Control.new()
	root.add_child(host_ui)
	var panel := RewardPanel.new()
	host_ui.add_child(panel)
	panel.setup("ru")
	panel.refresh(offer, hero)
	_check(panel.visible and panel._cards.get_child_count() == 4, "Reward panel shows all options")
	var first_perk: String = offer.choices[0].id
	_check(sim.command(1, "choose_raid_reward", [raid.id, "bogus"]) == "denied", "Unknown reward denied")
	sim.clock += 0.5
	_check(sim.command(1, "choose_raid_reward", [raid.id, first_perk]) == "td_reward_chosen", "Solo selection")
	_check(Rewards.rank(sim.data, owner, first_perk) == int(offer.choices[0].amount), "Applied claimed bonus")
	_check(Rewards.vote(sim, owner, hero, raid.id, first_perk) == "denied", "Cannot claim twice")
	Rewards.award(sim, raid)
	_check(Rewards.offer(sim, owner).is_empty(), "A victory creates at most one offer")
	var other := sim.login(2, "4".repeat(48), "Archer")
	var next := {"serial": 2, "id": "second-raid", "wave": 2, "owner": owner}
	Rewards.award(sim, next)
	var pending := Rewards.offer(sim, owner)
	var coop_perk: String = pending.choices[1].id
	_check(Rewards.vote(sim, owner, hero, next.id, coop_perk) == "td_vote_waiting", "One vote cannot decide for two players")
	_check(sim.save() == OK, "Save an unclaimed offer")
	var resumed := Sim.new()
	_check(resumed.open(1848, path).is_empty(), "Load saved offer")
	_check(resumed.login(1, "2".repeat(48), "Mason") == hero and resumed.login(2, "4".repeat(48), "Archer") == other, "Restore both accounts")
	_check(Rewards.offer(resumed, owner).choices == pending.choices, "Reload preserves offered cards")
	_check(Rewards.vote(resumed, owner, other, next.id, coop_perk) == "td_reward_chosen", "Saved first vote combines with second vote")
	_check(Rewards.offer(resumed, owner).is_empty(), "Offer consumed for all players")
	# The buttons send votes through the network layer, which drops malformed commands without an answer.
	Rewards.award(resumed, {"serial": 3, "id": "third-raid", "wave": 3, "owner": owner})
	var shown := Rewards.offer(resumed, owner)
	var network := Network.new()
	network.simulation = resumed
	var ballot := [shown.raid, shown.choices[1].id]
	_check(network._apply_action(1, "choose_raid_reward", ballot) == "td_vote_waiting", "The host's vote reaches the simulation")
	_check(network._apply_action(2, "choose_raid_reward", ballot) == "td_reward_chosen", "A guest's vote reaches the simulation")
	_check(Rewards.offer(resumed, owner).is_empty(), "Votes sent by players settle the reward")
	for action: String in Sim.COMMAND_INTERVALS:
		_check(action.length() <= Network.MAX_ACTION_LENGTH, "Command %s passes the network limit" % action)
	network.free()
	for _index in range(8):
		Rewards._apply(resumed, owner, "build_price", 10)
	_check(Rewards.rank(resumed.data, owner, "build_price") == Rewards.MAX_PERCENT, "Bonus capped")
	_check(Sim.Placement.discounted({"stone": 10, "wood": 1}, 0.6) == {"stone": 4, "wood": 1}, "Construction prices remain positive")
	if failed == 0:
		print("RAID_REWARDS_SMOKE_OK three cards, real buffs, one-time claim, coop vote over the network and reload")
	quit(mini(failed, 1))

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed += 1
		printerr("TD_REWARDS_FAILED ", message)
