extends SceneTree
## What a player can choose about a hero: old saves keep their look, parts and voices exist, the editor and the server agree.

const Looks = preload("res://art/character_sprites.gd")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")
const Editor = preload("res://scripts/character_editor.gd")
const Voices = preload("res://scripts/world_voices.gd")
const Library = preload("res://scripts/sound_library.gd")
const Network = preload("res://scripts/network_system.gd")
const OLD := {"gender": 0, "build": 40, "skin": 3, "hair_style": 2, "hair_color": 5}
const TOKEN := "0123456789abcdef0123456789abcdef0123456789abcdef"

var failed := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_old_heroes()
	_check_avatar()
	_check_voices()
	_check_battle_cry()
	_check_residents()
	_check_editor()
	_check_server()
	if not failed:
		print("HERO_CREATION_OK old heroes, beards, haircuts, paint, eyes, cloth, height, voices, editor and server")
	quit(int(failed))

func _check(okay: bool, description: String) -> void:
	if not okay:
		failed = true
		printerr("HERO_CREATION_FAILED ", description)

func _check_old_heroes() -> void:
	var look := Looks.normalized(OLD)
	for field: String in OLD:
		_check(look[field] == OLD[field], "an old hero keeps " + field)
	_check(look.beard == 0 and look.eyes == 0 and look.paint == 0 and look.cloth == 0, "an old hero gets no new marks")
	_check(is_equal_approx(Avatar.visual_scale(OLD).y, Avatar.HEIGHT_SCALE), "an old hero is as tall as before")
	_check(look.voice == 0 and Looks.normalized({"gender": 1}).voice == 3, "an old hero speaks with a voice of their gender")
	_check(is_equal_approx(Voices.pitch_of(OLD), 1.0), "an old hero has the plain pitch")
	_check(Looks.normalized({"gender": 1, "beard": 4}).beard == 0, "women grow no beard")
	var wild := Looks.normalized({"voice": 99, "pitch": -3, "beard": INF, "paint": "x", "cloth": 50, "eyes": -1, "height": 1e9})
	_check(wild.voice == Looks.VOICES - 1 and wild.pitch == 0 and wild.beard == 0 and wild.paint == 0
		and wild.cloth == Looks.CLOTH_COLORS.size() - 1 and wild.eyes == 0 and wild.height == 100, "wrong values stay in their bounds")

func _dressed(look: Dictionary, gear := {}, bare := false) -> Node3D:
	var model := (load(Motion.model_path("player", true)) as PackedScene).instantiate() as Node3D
	root.add_child(model)
	Avatar.apply(model, look, "", "", false, bare, "", gear)
	return model

func _parts(model: Node3D) -> Array:
	return model.find_children("AvatarPart_Hair*", "MeshInstance3D", true, false)

func _override(model: Node3D, surface: String) -> BaseMaterial3D:
	var body := model.find_children("AvatarPart_Body", "MeshInstance3D", true, false)[0] as MeshInstance3D
	for index in body.mesh.get_surface_count():
		if body.mesh.surface_get_material(index).resource_name == surface:
			return body.get_surface_override_material(index) as BaseMaterial3D
	return null

func _check_avatar() -> void:
	var plain := _dressed(OLD)
	_check(_parts(plain).is_empty() and _override(plain, "cloth") == null, "an old hero has the same meshes and cloth as before")
	_check(not _override(plain, "skin").detail_enabled, "an old hero has a clean face")
	plain.free()
	for beard in range(1, Looks.BEARDS):
		var model := _dressed({"beard": beard})
		var parts := _parts(model)
		_check(parts.size() == 1 and parts[0].get_surface_override_material(0) != null, "beard %d is worn and dyed" % beard)
		model.free()
	for gender in Looks.GENDERS:
		for style in range(Looks.LOOSE_HAIR, Looks.HAIR_STYLES):
			var look := {"gender": gender, "hair_style": style}
			for bare in [false, true]:
				var model := _dressed(look, {}, bare)
				_check(_parts(model).size() == 1, "haircut %d of gender %d, bare %s" % [style, gender, bare])
				model.free()
	var crested := {"hair_style": 6, "beard": 3}
	var armoured := _dressed(crested, {"chest": "iron_armor"})
	_check(_parts(armoured).size() == 2, "armour leaves the beard and the crest")
	armoured.free()
	var helmeted := _dressed(crested, {"head": "iron_helmet"})
	_check(_parts(helmeted).size() == 1, "a helmet hides the crest but not the beard")
	helmeted.free()
	for gender in Looks.GENDERS:
		for paint in Looks.FACE_PAINTS:
			var model := _dressed({"gender": gender, "paint": paint, "eyes": paint, "cloth": 2})
			var skin := _override(model, "skin")
			_check(skin.detail_enabled == (paint > 0) and (paint == 0 or skin.detail_albedo != null), "paint %d of gender %d" % [paint, gender])
			_check(_override(model, "cloth") != null, "the coat takes the chosen colour")
			model.free()
	_check(Avatar.visual_scale({"height": 100}).y > Avatar.visual_scale({"height": 0}).y * 1.1, "the height shows")
	var keys := {}
	for change: Dictionary in [{}, {"height": 60}, {"beard": 1}, {"eyes": 1}, {"paint": 1}, {"cloth": 1}, {"hair_style": 7}]:
		keys[Avatar.appearance_key(change)] = true
	_check(keys.size() == 7, "every change dresses the hero anew")

func _check_voices() -> void:
	_check(Voices.HEROES.size() == Looks.VOICES, "every voice of the editor has a speaker")
	for index in Looks.VOICES:
		var voice := Voices.voice_of("players", "a", "", {"appearance": {"voice": index}})
		_check(voice == Voices.HEROES[index], "a hero speaks with the chosen voice")
		for kind in ["ready", "charge", "hurt", "death"]:
			_check(Library.cue("voice/%s-%s" % [voice, kind]) != null, "%s: %s" % [voice, kind])
	_check(Voices.pitch_of({"pitch": 0}) < 0.9 and Voices.pitch_of({"pitch": 100}) > 1.1, "the pitch changes the voice")

class Mouth extends Node3D:
	const VOICE := 4
	var players := {}
	var said := []

	func record_of(entity: Dictionary) -> Dictionary:
		return players[entity.id]

	func play_at(cue: String, _place: Vector2, _gain := 0.0, _kind := 0, delay := 0.0, pitch := 1.0) -> void:
		said.append([cue, delay, pitch])

func _check_battle_cry() -> void:
	var mouth := Mouth.new()
	mouth.players = {
		"me": {"health": 90.0, "appearance": {"voice": 2, "pitch": 100}},
		"friend": {"health": 90.0, "appearance": {"voice": 4}},
		"fallen": {"health": 0.0, "appearance": {"voice": 1}},
		"far": {"health": 90.0, "appearance": {"voice": 1}},
	}
	var actors := {}
	for id: String in mouth.players:
		actors["players:" + id] = {"group": "players", "id": id, "spec": "", "target": Vector2(100, 0) if id == "far" else Vector2.ZERO}
	for language in ["ru", "en"]:
		mouth.said.clear()
		var voices := Voices.new()
		voices.setup(mouth, actors)
		voices.observe({}, {"players": mouth.players}, "me", language)
		voices.observe({"players": mouth.players}, {"players": mouth.players, "raid": {"state": "active"}}, "me", language)
		if language == "en":
			_check(mouth.said.is_empty(), "no Russian words in English: %s" % [mouth.said])
			continue
		_check(mouth.said.size() == 2 and mouth.said[0][0] == "voice/gogi-charge" and mouth.said[1][0] == "voice/lumi-charge",
			"the heroes nearby shout when a raid begins: %s" % [mouth.said])
		_check(mouth.said.size() == 2 and mouth.said[0][2] > 1.1 and mouth.said[1][1] > mouth.said[0][1], "in turn and with their own pitch")
	mouth.free()

## Residents share the heads of the heroes, but only those that have a body of their own.
func _check_residents() -> void:
	var view = load("res://World3D.tscn").instantiate()
	root.add_child(view)
	view.setup(load("res://scripts/world_system.gd").new(1848))
	for index in 60:
		var look: Dictionary = view._resident_look("resident-%d" % index)
		_check(look.hair_style < Looks.LOOSE_HAIR and look.hair_color < Looks.NATURAL_HAIR, "a resident keeps the usual hair")
	view.free()
	for sex in ["m", "f"]:
		for style in Looks.LOOSE_HAIR:
			_check(ResourceLoader.exists(Avatar.ART % ("hero_%s%d" % [sex, style])), "a body for haircut %d" % style)

func _check_editor() -> void:
	var editor := Editor.new()
	root.add_child(editor)
	editor.setup("ru", OLD.merged({"name": "Мирон"}))
	_check(editor.draft() == Looks.normalized(OLD).merged({"name": "Мирон"}), "the editor opens with the saved hero")
	for id: String in Editor.CHOICES:
		_check(editor.options[id].size() == Editor.CHOICES[id].size(), "a button for every " + id)
		var limit := {}
		limit[id] = 9999
		_check(Looks.normalized(limit)[id] == Editor.CHOICES[id].size() - 1, "names for every " + id)
	for id: String in Editor.SWATCHES:
		_check(Editor.SWATCHES[id].size() == Editor.CHOICES[id].size(), "a colour for every " + id)
	editor.choose("gender", 1)
	_check(editor.draft().voice == 3, "the voice follows the gender")
	editor.choose("voice", 2)
	editor.choose("gender", 0)
	editor.choose("gender", 1)
	_check(editor.draft().gender == 1 and editor.voice_cue(editor.draft()).begins_with("voice/"), "any voice fits any gender")
	editor.choose("gender", 0)
	editor.choose("beard", 4)
	editor.choose("gender", 1)
	_check(editor.draft().beard == 0 and not editor._beard_row.visible, "no beard row for a woman")
	editor.choose("gender", 0)
	_check(editor.draft().beard == 4, "the beard comes back")
	editor.randomize_hero()
	_check(editor.name_field.text == "Мирон", "a random hero keeps the name that was typed")
	editor.name_field.text = ""
	var seen := {}
	for _index in 40:
		editor.randomize_hero()
		var hero: Dictionary = editor.draft()
		_check(not hero.name.is_empty() and floori(hero.voice / 3.0) == hero.gender, "a random hero has a name and a fitting voice")
		var look := hero.duplicate()
		look.erase("name")
		_check(Looks.normalized(look) == look, "a random hero is valid")
		seen[str(hero)] = true
	_check(seen.size() > 30, "random heroes differ")
	for language in ["en", "ru"]:
		editor.set_language(language)
		for tab: String in Editor.TABS:
			editor.show_tab(tab)
			_check(editor._pages[tab].visible, "open the tab " + tab)
	editor.free()

func _check_server() -> void:
	var network := Network.new()
	var look := Looks.normalized({"voice": 4, "beard": 2})
	_check(network._valid_profile("Мирон", TOKEN, look), "the server takes a hero with every field")
	var bloated := {}
	for index in 17:
		bloated["field%d" % index] = 1
	_check(not network._valid_profile("Мирон", TOKEN, bloated), "the server still refuses an endless list")
	network.free()
