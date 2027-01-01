extends RefCounted
## Builds the model of everything that the host tells about.

const Models = preload("res://scripts/world_models_3d.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")
const SwimMotion = preload("res://scripts/swim_motion_3d.gd")
const SnowMotion = preload("res://scripts/snow_motion_3d.gd")
const FinishMotion = preload("res://scripts/finish_motion_3d.gd")
const GuardMotion = preload("res://scripts/guard_motion_3d.gd")
const UseMotion = preload("res://scripts/use_motion_3d.gd")
const Placement = preload("res://scripts/building_placement.gd")
const FENCE_SCENE = preload("res://FenceSegment.tscn")
const GATE_SCENE = preload("res://GateSegment.tscn")
const BuildingFade = preload("res://scripts/building_fade_3d.gd")
const Clans = preload("res://scripts/clans.gd")
const Bosses = preload("res://scripts/raid_bosses.gd")
const Engines = preload("res://scripts/siege_engines.gd")
const CampChest = preload("res://scripts/camp_chest_3d.gd")
const FurHeap = preload("res://scripts/fur_heap_3d.gd")
const SiegeEngine = preload("res://scripts/siege_engine_3d.gd")
const Warriors = preload("res://scripts/raid_warriors.gd")
const RaidEquipment = preload("res://scripts/raid_equipment_3d.gd")
const Trail = preload("res://scripts/actor_trail_3d.gd")
const Places = preload("res://scripts/rare_places.gd")
const Village = preload("res://scripts/lost_village.gd")
const Elshibek = preload("res://scripts/elshibek.gd")
const Ballista = preload("res://scripts/ballista_3d.gd")
const Newcomers = preload("res://scripts/newcomers.gd")

const PLACE_WIDTH := 3.0
const PLACE_NAME_HEIGHT := 2.5
## With this width the pack is a little over a third of the height of a hero.
const BACKPACK_WIDTH := 0.28
# Work repeats these clips, a blow or a shot plays them once.
const WORK_CLIPS := [&"Chop", &"Mine", &"Shoot"]
## Light of a standing torch against the one of a campfire.
const TORCH_LIGHT := 0.6
const SPRUNG := {"spike_pit": "spike_pit_open", "jaw_trap": "jaw_trap_shut", "log_trap": "log_trap_spent"}
const TRAP_HEIGHT := 0.14
const RESIDENT_NAME_HEIGHT := 1.22
const BOSS_NAME_GAP := 0.42

var _view: Node3D

func _init(view: Node3D) -> void:
	_view = view

func _entity_spec(group: String, id: String, data: Dictionary) -> String:
	match group:
		"players": return "player"
		"npcs":
			if data.has("fighter"):
				return str(Clans.FIGHTERS[data.fighter].body)
			var role := str(data.get("role", ""))
			if data.has("persona"):
				return str(data.persona)
			# The clothes of a craft are worn until the hero gives another duty.
			if role in ["", "idle"] and data.has("craft"):
				return str(Newcomers.CRAFTS[data.craft].body)
			return _view._models.resident_model(role)
		"bandits":
			if _view._is_named(data.get("variant", "")) or Engines.is_engine(data.get("variant", "")) or Warriors.is_special(data.get("variant", "")):
				return str(data.variant)
			return "commander" if data.get("variant", "") in ["leader", "enforcer", "chief"] else "rival"
		"animals": return str(data.get("species", "pig"))
		"buildings":
			if Placement.is_gate(data):
				return "gate"
			if data.has("sprung") and SPRUNG.has(data.type):
				return SPRUNG[data.type]
			return _view._models.building_model(str(data.get("type", "")), float(data.get("progress", 0.0)) >= 100.0)
		"drops":
			var item := str(data.get("item", ""))
			return "loot_death_backpack" if item == "death_backpack" else _view._models.item_model(item)
		"settlements": return "banner"
		"camps": return "campfire"
		"chests": return "fur_heap" if data.get("place", "") == "den" else "chest"
		"captives": return "worker" if not str(data.get("owner", "")).is_empty() else "captive_cage"
		"sites": return str(data.kind)
		"places": return _view.PLACE_MODELS[data.kind]
		"strangers": return "merchant"
	return id

func _spawn_entity(group: String, id: String, data: Dictionary, spec: String, target: Vector2, just_built: bool) -> Dictionary:
	var siege := group == "bandits" and Engines.is_engine(spec)
	var humanoid := group in ["players", "npcs", "bandits"] and not siege
	var boss: bool = group == "bandits" and _view._is_named(spec)
	var ambient: StringName = &"Ambient" if spec in ["campfire", "bonfire", "torch"] else &""
	var fence := group == "buildings" and Placement.is_fence(str(data.get("type", ""))) and spec in ["palisade", "stone_wall", "gate"]
	var trap := group == "buildings" and spec != "site" and Placement.is_trap(str(data.get("type", "")))
	var construct: bool = just_built and not _view._reduced_motion and spec != "gate"
	var visual: Node3D
	if fence:
		visual = (GATE_SCENE if spec == "gate" else FENCE_SCENE).instantiate()
	elif group == "animals":
		visual = _view._models.animal_model(spec)
	elif group == "chests":
		visual = FurHeap.new() if spec == "fur_heap" else CampChest.new()
		visual.setup(_view._models.instantiate_model(spec))
	elif siege:
		visual = SiegeEngine.new()
		visual.setup(_view._models.instantiate_model(spec), spec, _view._reduced_motion)
	elif spec == "ballista":
		visual = Ballista.new()
		visual.setup(_view._models.instantiate_model(spec), _view._reduced_motion)
	else:
		visual = _view._models.instantiate_model(spec, humanoid or group in ["captives", "strangers"] or ambient != &"" or construct)
	if visual == null:
		return {}
	var holder := Node3D.new()
	holder.name = "%s_%s" % [group, id.validate_node_name()]
	holder.position = _view._ground(target)
	if group == "camps":
		holder.position = _view._ground(_view._camp_fire_position(target, data))
	var extent := Vector3(0.70, 1.48, 0.70)
	var site_label: Label3D
	holder.add_child(visual)
	if group == "bandits":
		RaidEquipment.dress(visual, spec)
	if group == "buildings":
		var footprint := Placement.size_of(data)
		var kind := str(data.get("type", ""))
		var height: float = 0.0 if spec == "site" else _view._building_height(kind, footprint)
		holder.position = _view._surface(target if spec == "gate" else _view._foundation(target, footprint))
		if trap:
			holder.rotation.y = Placement.building_yaw(Placement.turns_of(data))
		elif not fence:
			var turns := Placement.turns_of(data)
			var original_size := Placement.rotated_size(footprint, turns)
			_view._models.fit_model(visual, Vector2(original_size) * 0.97, height, false, _view._largest_model(kind, spec))
			holder.rotation.y = Placement.building_yaw(turns)
		extent = Vector3(footprint.x, height if height > 0.0 else maxf(0.52, Vector2(footprint).length() * 0.88), footprint.y)
		if spec == "gate" and Placement.gate_span(data) > 1:
			extent.y = _view.WIDE_GATE_HEIGHT
			if data.gate_axis == "x":
				extent.z = 1.26
			else:
				extent.x = 1.26
		if spec == "site":
			extent.y = 0.43 * visual.scale.y
		elif trap:
			extent.y = TRAP_HEIGHT
	elif siege:
		extent = SiegeEngine.EXTENT[spec]
	elif humanoid:
		visual.scale = Avatar.visual_scale(data.get("appearance", {}) if group == "players" else {})
		extent = Vector3(0.58, Avatar.HERO_HEIGHT + 0.06, 0.58)
		if boss:
			var size := Elshibek.SIZE if spec == Elshibek.VARIANT else float(Bosses.BOSSES[spec].size)
			visual.scale *= size
			extent *= size
	elif group == "animals":
		visual.scale = Vector3.ONE * Models.ANIMAL_SCALE[spec]
		extent = Models.ANIMAL_EXTENT[spec]
	elif group == "sites":
		_view._models.fit_model(visual, Vector2.ONE * 2.1)
		visual.position.z -= 0.34
		site_label = _view._label(_view._site_title(spec), Color("f0cf91"), 20)
		site_label.name = "SiteTitle"
		site_label.position.y = 1.79
		holder.add_child(site_label)
	elif group == "places":
		_view._models.fit_model(visual, Vector2.ONE * PLACE_WIDTH)
		extent = Vector3(PLACE_WIDTH, 2.0, PLACE_WIDTH)
		site_label = _view._label(Places.text(data.kind, "title", _view._language), Color("f0cf91"), 32)
		site_label.name = "PlaceTitle"
		site_label.position.y = PLACE_NAME_HEIGHT
		holder.add_child(site_label)
	elif group == "camps" and data.has("village"):
		_view._models.fit_model(visual, Vector2.ONE * 0.88)
		site_label = _view._label(Village.text(Village.TITLE, _view._language), Color("f0cf91"), 32)
		site_label.name = "VillageTitle"
		site_label.position.y = PLACE_NAME_HEIGHT
		holder.add_child(site_label)
	elif group == "drops":
		_view._models.fit_model(visual, Vector2.ONE * (BACKPACK_WIDTH if spec == "loot_death_backpack" else 0.78 if str(data.get("item", "")) == "log" else 0.54))
		holder.rotation.y = _view._heading_for(Vector2i(target.round()))
		if spec == "loot_death_backpack":
			# The flap looks at the camera, a little to one side.
			holder.rotation.y = atan2(_view.CAMERA_OFFSET.x, _view.CAMERA_OFFSET.z) + (holder.rotation.y / TAU - 0.5) * 1.2
		else:
			_view._remove_shadows(visual)
	elif group == "chests":
		holder.rotation.y = _view._heading_for(Vector2i(target.round())) * 0.12
		extent = Vector3(0.74, 0.56, 0.46)
		_view._park_carts(holder, data.get("carts", []))
	elif group == "captives" and spec != "captive_cage":
		visual.scale = Avatar.visual_scale()
		extent = Vector3(0.58, Avatar.HERO_HEIGHT + 0.06, 0.58)
		Avatar.apply(visual, _view._resident_look(id), "", "captive")
	elif group == "strangers":
		visual.scale = Avatar.visual_scale()
		extent = Vector3(0.58, Avatar.HERO_HEIGHT + 0.06, 0.58)
		holder.rotation.y = _view._heading_for(Vector2i(target.round()))
		Avatar.apply(visual, _view._resident_look(id), "", "merchant")
	else:
		_view._models.fit_model(visual, Vector2.ONE * (1.1 if spec == "captive_cage" else 0.88))
		if spec == "captive_cage":
			var captive: Node3D = _view._models.instantiate_model("worker", true)
			captive.scale = Avatar.visual_scale()
			holder.add_child(captive)
			Avatar.apply(captive, _view._resident_look(id), "", "captive")
			Motion.play(Motion.player_for(captive), &"Idle", true)
	var motion_visual := visual
	if fence and spec != "gate":
		motion_visual = visual.setup(_view._models, spec, _view.FENCE_HEIGHT, construct)
	var animation := Motion.player_for(motion_visual)
	if humanoid and animation != null:
		# Keep all libraries installed before playback and transitions begin.
		# Raiders do not work, so none of their clips is played both once and in a loop.
		Motion.share_library(animation, &"", [] if group == "bandits" else WORK_CLIPS)
		if group in _view.SWIMMERS:
			SwimMotion.install(visual, animation)
		SnowMotion.install(visual, animation)
		FinishMotion.install(visual, animation)
		if group == "players":
			GuardMotion.install(visual, animation)
			UseMotion.install(visual, animation)
	var fire: OmniLight3D
	if group == "camps" or (group == "buildings" and spec in ["campfire", "bonfire", "torch"]):
		fire = OmniLight3D.new()
		fire.position.y = 0.88 if spec == "torch" else 0.46
		fire.light_color = Color("ffad60")
		fire.light_energy = 0.65
		fire.omni_range = 5.0 if data.get("type") == "bonfire" else (2.2 if spec == "torch" else 3.2)
		fire.visible = _view._quality != "low"
		holder.add_child(fire)
		if _view._look != null:
			_view._look.kindle(fire, visual, TORCH_LIGHT if spec == "torch" else 1.0)
	# A new building without a clip rises out of the ground. Its flame and smoke belong where it comes to rest.
	var rest_y := visual.position.y
	if group == "strangers":
		# He lies on his back until somebody helps him.
		if Motion.play(animation, &"Death", false, 0.0):
			animation.seek(animation.current_animation_length, true)
	elif humanoid or group in ["animals", "captives"]:
		Motion.play(animation, &"Idle", true)
	elif construct:
		if Motion.play(animation, &"Construct", false, 0.0, 1.4):
			if ambient != &"":
				animation.animation_finished.connect(func(_clip: StringName) -> void: Motion.play(animation, ambient, true), CONNECT_ONE_SHOT)
		else:
			var top_y := motion_visual.position.y
			motion_visual.position.y -= 0.24
			_view.create_tween().tween_property(motion_visual, "position:y", top_y, 0.24).set_trans(Tween.TRANS_SINE)
			Motion.play(animation, ambient, true)
	elif ambient != &"":
		Motion.play(animation, ambient, true)
	var nameplate: Label3D
	if group in ["players", "npcs", "bandits", "captives"] and (group != "players" or id != _view._own_id or _view._show_own_name):
		var hostile := group == "bandits"
		var text: String = _view._barbarian_name(str(data.get("variant", ""))) if hostile else Newcomers.full_name(data, _view._language)
		if data.has("fighter"):
			text = "%s · %s" % [text, Clans.fighter_title(data.fighter, _view._language)]
		if not text.is_empty():
			var tint := Color("f69c83") if hostile else Color("fff2d1")
			if boss:
				tint = _view.BOSS_NAME
			nameplate = _view._label(text, Color("9be0db") if group == "players" else tint, 28 if group == "players" or boss else 21)
			nameplate.name = "ActorName"
			nameplate.position.y = _view.PLAYER_NAME_HEIGHT if group == "players" else RESIDENT_NAME_HEIGHT
			if boss:
				nameplate.position.y = extent.y + BOSS_NAME_GAP
			elif siege:
				nameplate.position.y = SiegeEngine.NAME_HEIGHT[spec]
			holder.add_child(nameplate)
	_view.add_child(holder)
	if spec == "gate":
		var span := Placement.gate_span(data)
		visual.setup(_view._models, _view.WIDE_GATE_HEIGHT if span > 1 else _view.FENCE_HEIGHT, span)
	var fade: BuildingFade
	if group == "buildings" and spec != "site" and (fence or _view.BUILDING_HEIGHTS.has(data.get("type"))):
		fade = BuildingFade.new(_view._meshes(visual), not fence or spec == "gate")
	var entity := {"node": holder, "visual": visual, "rest_y": rest_y, "spec": spec, "id": id, "group": group, "look": "", "gate_span": Placement.gate_span(data),
		"target": target, "extent": extent, "animation": animation, "swing": false, "block": false, "crouch": false, "using": "",
		"labor": &"", "carry": false, "health": float(data.get("health", data.get("hp", 100.0))), "fire": fire, "fade": fade,
		"owner": str(data.get("owner", "")), "nameplate": nameplate, "site_label": site_label,
		"motion_at": float(_view._frame.get("game_time", 0.0)), "running": false, "swimming": false, "move_hold": 0.0,
		"motion_speed": 0.0, "hurry": false, "has_aim": false, "prone": false, "snow_depth": 0.0, "snow_age": 0.0, "delay": _view.FIGHTER_DELAY, "travel_from": holder.position, "travel_length": 0.0, "travel_elapsed": 0.0,
		"stand_name_height": nameplate.position.y if nameplate != null else _view.PLAYER_NAME_HEIGHT}
	if trap:
		entity.trap = true
	if group == "camps" or (group == "buildings" and spec != "site" and not fence and not trap and not _view._is_deserted(data)):
		_view._hearths.furnish(entity)
		entity.lived_in = true
	if spec == "shieldman":
		entity.guard = true
	if siege:
		entity.engine = visual
		entity.held_item = ""
	if group in _view.ACTORS:
		_view.motion.install(entity)
		if group != "players":
			entity.trail = Trail.new()
			entity.trail.reset(target)
	return entity
