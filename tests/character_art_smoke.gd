extends SceneTree

const Art = preload("res://art/character_sprites.gd")


func _initialize() -> void:
	var palette: Array[int] = []
	for color: String in Art.MOSAIC_COLORS:
		palette.append(Color(color).to_rgba32())
	for gender in range(Art.GENDERS):
		for build in range(101):
			var look := Art.normalized({"gender": gender, "build": build, "skin": build % Art.SKIN_COLORS.size(),
				"hair_style": build % Art.HAIR_STYLES, "hair_color": build % Art.HAIR_COLORS.size()})
			var bounds := Art.mosaic_bounds(look)
			for back in [false, true]:
				for frame in range(3):
					if not _verify_view(look, bounds, palette, frame, back):
						printerr("CHARACTER_ART_FAILED: opaque region %s %s %s" % [look, frame, back])
						quit(1)
						return
	if not _verify_appearance():
		printerr("CHARACTER_ART_FAILED: appearance differences or bounds")
		quit(1)
		return
	print("CHARACTER_ART_OK opaque mosaics and clothing, all poses and directions")
	quit(0)


func _verify_view(look: Dictionary, bounds: Rect2i, palette: Array[int], frame: int, back: bool) -> bool:
	var base := Art.frame_image(look, frame, back)
	var outfits: Array[Image] = []
	for garment in Art.OUTFITS:
		outfits.append(Art.frame_image(look, frame, back, garment))
	var mirrored := base.duplicate() as Image
	mirrored.flip_x()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			if base.get_pixel(x, y).to_rgba32() not in palette:
				return false
			if mirrored.get_pixel(Art.SIZE.x - 1 - x, y).to_rgba32() not in palette:
				return false
			for outfit in outfits:
				var clothed := outfit.get_pixel(x, y)
				if clothed.a < 1.0 or clothed.to_rgba32() in palette:
					return false
	return true


func _verify_appearance() -> bool:
	var reference := Art.frame_image({}).get_data()
	for look in [{"build": 0}, {"build": 100}, {"gender": 1}, {"skin": 5}, {"hair_style": 3}, {"hair_color": 4}]:
		if Art.frame_image(look).get_data() == reference:
			return false
	var invalid := Art.normalized({"build": INF, "skin": -15, "gender": 99, "hair_color": "not a color"})
	return invalid.build == 50 and invalid.skin == 0 and invalid.gender == 1 and invalid.hair_color == 1
