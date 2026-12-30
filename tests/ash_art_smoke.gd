extends SceneTree
const Gallery = preload("res://Atelier.tscn")
const Avatar = preload("res://scripts/world_avatar_3d.gd")
const View = preload("res://scripts/world_view_3d.gd")
const Motion = preload("res://scripts/asset_motion_3d.gd")
const Models = preload("res://scripts/world_models_3d.gd")
var passed := true

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, msg: String) -> void:
	if not ok:
		passed = false
		printerr("ASH_FAILED ", msg)

func _run() -> void:
	var viewer := Gallery.instantiate()
	root.add_child(viewer)
	viewer.compare.button_pressed = false
	var structures := 0
	var people := 0
	var checked := 0
	var main_height := 0.0
	for i in viewer.items.size():
		viewer.show_item(i)
		var name := str(viewer.items.keys()[i])
		var obj: Node3D = viewer.pivot.get_child(0)
		var human := name.begins_with("actor_") or name.begins_with("hero_")
		var bounds := AABB()
		for mesh in View._meshes(obj):
			var a := mesh.global_transform * mesh.get_aabb()
			bounds = bounds.merge(a) if bounds.has_volume() else a
		_check(bounds.has_volume(), name + " empty geometry")
		if human:
			people += 1
			var anim := Motion.player_for(obj)
			_check(anim != null and anim.get_animation_list().size() >= 12, name+" clips")
			for clip in ["Walk", "Run", "Attack", "Idle"]:
				_check(Motion.play(anim, StringName(clip)), name+" "+clip)
				anim.advance(0.15)
			if name == "hero_m0":
				main_height = bounds.size.y
				_check(absf(main_height - Avatar.HERO_HEIGHT)<0.002, name + " standing height")
			var role := name.trim_prefix("actor_") if name.begins_with("actor_") else ""
			var base := str({"lumberjack":"worker","sentry":"rival","enforcer":"commander","captive":"worker"}.get(role,role))
			var ingame: Node3D = viewer.models.instantiate_model(base if not base.is_empty() else "player",true)
			root.add_child(ingame)
			var look := {"gender": int(name.begins_with("hero_f")), "hair_style": int(name.right(1)) if role.is_empty() else 0}
			Avatar.apply(ingame,look,"",role)
			var sk := ingame.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
			var body := sk.get_node("AvatarPart_Body") as MeshInstance3D
			_check(body.skin != null and body.mesh == View._meshes(obj)[0].mesh, name + " skin")
			for j in body.skin.get_bind_count():
				_check(sk.find_bone(body.skin.get_bind_name(j)) >= 0, name + " missing joint")
			Avatar.set_held_item(ingame,"axe")
			Avatar.apply(ingame,look,"leather_clothing",role)
			_check(sk.get_node("AvatarPart_Body").is_visible_in_tree(),name + " clothes")
			var source := View._meshes(obj)[0] as MeshInstance3D
			var hair := _hair(source.mesh, source.skin)
			_check(hair.y == 0, name + " beard turns with the head, not with the neck")
			if role.is_empty():
				Avatar.apply(ingame, look, "shorts", role)
				var bare := sk.get_node("AvatarPart_Body") as MeshInstance3D
				_check(hair.x > 0 and _hair(bare.mesh, bare.skin).x == hair.x, name + " keeps the beard and long hair in shorts")
			ingame.free()
		elif name in Models.ANIMAL_SCALE:
			_check(Motion.player_for(obj).has_animation("Run") and bounds.size.y < float({"wolf":0.8,"deer":1.15,"bear":1.0}.get(name,0.6)), name+" animal motion and height "+str(bounds.size.y))
		elif name == "log_trap":
			_check(bounds.size.y > 0.5 and bounds.size.y < View.FENCE_HEIGHT and obj.get_child_count() >= 4,
				"Procedural log rig has rails and visible loads")
		else:
			_check(obj.scene_file_path.begins_with("res://art/ash/places/" if name == "ballista" else "res://art/ash/buildings/"),name+" asset")
			if View.BUILDING_HEIGHTS.has(name) or name in ["gate","gate_wide"]:
				structures += 1
				_check(absf(bounds.size.y-float(View.BUILDING_HEIGHTS.get(name,View.FENCE_HEIGHT)))<0.002,name+" height "+str(bounds.size.y))
				_check(absf(bounds.position.y)<0.002,name+" ground contact")
			else:
				_check(bounds.size.y<View.FENCE_HEIGHT,name+" prop")
			if name in ["gate","gate_wide"]:
				var ap := Motion.player_for(obj)
				var l := obj.get_node("LeafL") as Node3D
				var r := obj.get_node("LeafR") as Node3D
				ap.play("Open")
				ap.seek(ap.current_animation_length * 0.94,true)
				print(name, " wings ",l.rotation, " ",r.rotation)
				_check(absf(l.rotation.y)>1.4 and absf(r.rotation.y)>1.4 and l.rotation.y*r.rotation.y<0.0,name+" hinges")
		checked += 1
		await process_frame
	_check(checked==71 and structures==21 and people==30,"catalog coverage %d/%d/%d" % [checked, structures, people])
	if passed: print("ASH_ART_OK ",checked," models, ",structures," structures, ",people," skinned people, hero ",main_height)
	quit(0 if passed else 1)


## Corners of the hair triangles, and vertices of the beard that follow the neck joint.
func _hair(mesh: Mesh, skin: Skin) -> Vector2i:
	var found := Vector2i.ZERO
	for surface in mesh.get_surface_count():
		if mesh.surface_get_material(surface).resource_name != "hair":
			continue
		var arrays := mesh.surface_get_arrays(surface)
		found.x += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
		for entry in arrays[Mesh.ARRAY_BONES].size():
			if arrays[Mesh.ARRAY_WEIGHTS][entry] > 0.25 and arrays[Mesh.ARRAY_VERTEX][entry / 4].z > 0.06 \
					and absf(arrays[Mesh.ARRAY_VERTEX][entry / 4].x) < 0.04 and skin.get_bind_name(arrays[Mesh.ARRAY_BONES][entry]) == &"Neck":
				found.y += 1
	return found
