extends RefCounted
## Shared character art for the editor and the isometric world.

const GENDERS := 2
const HAIR_STYLES := 8
## From this one on the hair is a part of its own on a shaved head.
const LOOSE_HAIR := 5
## Stubble, moustache, short, full, long and braided. Only men grow them.
const BEARDS := 6
## None, scar, war stripes, woad and soot.
const FACE_PAINTS := 5
## The first colour is the one that the face is painted with.
const EYE_COLORS := ["8296a0", "3f78b8", "5c8a4a", "6e4425", "b3782c", "2b1c14"]
## The first cloth keeps the colour of the coat.
const CLOTH_COLORS := ["5f7371", "843a33", "465a86", "586b42", "93763f", "6a4d76", "9a968c", "36373b"]
## Three men and then three women. Any hero may take any of them.
const VOICES := 6
const VOICES_OF_ONE := 3
const SKIN_COLORS := ["efc49e", "dca97f", "bf885f", "9b684d", "774a39", "59382e"]
const HAIR_COLORS := ["302a2b", "50362d", "84543b", "ac6f4b", "cfac74", "a3aaa6", "6b2f20", "8d7d6c", "ddd7ca", "17181d"]
## Residents are born with one of these.
const NATURAL_HAIR := 6
const MOSAIC_COLORS := ["464148", "75686a", "a28e83", "584e56", "867a7d"]
const BANDIT_OUTFIT := "bandit"
const OUTFITS := {
	"clothing": {"legs": Color("514d41"), "legs_dark": Color("3b4037"),
		"torso": Color("777052"), "torso_dark": Color("595842"), "torso_light": Color("a09872")},
	"shorts": {"legs": Color("6a4f36"), "legs_dark": Color("4c3827"),
		"torso": Color("dca97f"), "torso_dark": Color("b98a63"), "torso_light": Color("efc49e")},
	"leather_clothing": {"legs": Color("65503e"), "legs_dark": Color("4c392f"),
		"torso": Color("9c6841"), "torso_dark": Color("6b432e"), "torso_light": Color("bd8856")},
	"padded_clothing": {"legs": Color("645f71"), "legs_dark": Color("404152"),
		"torso": Color("64697d"), "torso_dark": Color("484e65"), "torso_light": Color("8e92a1")},
	BANDIT_OUTFIT: {"legs": Color("4c4240"), "legs_dark": Color("353237"),
		"torso": Color("714644"), "torso_dark": Color("4b3638"), "torso_light": Color("a16c54")},
}
const SIZE := Vector2i(21, 26)
const MIDDLE := 10
const CACHE_LIMIT := 256

static var _textures: Dictionary = {}


static func normalized(appearance: Variant) -> Dictionary:
	var values: Dictionary = appearance if appearance is Dictionary else {}
	var gender := _bounded(values.get("gender"), GENDERS - 1, 0)
	# Whatever an older save does not know gets the value that changes nothing.
	return {
		"gender": gender,
		"build": _bounded(values.get("build"), 100, 50),
		"skin": _bounded(values.get("skin"), SKIN_COLORS.size() - 1, 1),
		"hair_style": _bounded(values.get("hair_style"), HAIR_STYLES - 1, 0),
		"hair_color": _bounded(values.get("hair_color"), HAIR_COLORS.size() - 1, 1),
		"height": _bounded(values.get("height"), 100, 50),
		"beard": 0 if gender == 1 else _bounded(values.get("beard"), BEARDS - 1, 0),
		"eyes": _bounded(values.get("eyes"), EYE_COLORS.size() - 1, 0),
		"paint": _bounded(values.get("paint"), FACE_PAINTS - 1, 0),
		"cloth": _bounded(values.get("cloth"), CLOTH_COLORS.size() - 1, 0),
		"voice": _bounded(values.get("voice"), VOICES - 1, gender * VOICES_OF_ONE),
		"pitch": _bounded(values.get("pitch"), 100, 50),
	}


static func _bounded(value: Variant, highest: int, fallback: int) -> int:
	if not (value is int or value is float) or not is_finite(float(value)):
		return fallback
	return roundi(clampf(float(value), 0.0, float(highest)))


static func texture(appearance: Variant, frame: int = 0, back: bool = false, garment := "") -> Texture2D:
	var look := normalized(appearance)
	var stride := clampi(frame, 0, 2)
	var outfit := garment if OUTFITS.has(garment) else ""
	var key := "%d:%d:%d:%d:%d:%d:%d:%d:%s" % [look.gender, roundi(look.build / 20.0), look.skin,
		look.hair_style, look.hair_color, look.beard, stride, int(back), outfit]
	if not _textures.has(key):
		if _textures.size() >= CACHE_LIMIT:
			_textures.erase(_textures.keys().front())
		_textures[key] = ImageTexture.create_from_image(frame_image(look, stride, back, outfit))
	return _textures[key]


static func mosaic_bounds(appearance: Variant) -> Rect2i:
	var look := normalized(appearance)
	look.build = roundi(float(look.build) / 20.0) * 20
	var width := _hip_half(look) + 1
	return Rect2i(MIDDLE - width, 16, width * 2 + 1, 5)


static func _hip_half(look: Dictionary) -> int:
	return 2 + roundi(float(look.build) / 40.0) + int(look.gender == 1)


static func frame_image(appearance: Variant, frame: int = 0, back: bool = false, garment := "") -> Image:
	var look := normalized(appearance)
	# Quantize only the silhouette to pixel steps, retaining the exact saved slider value.
	look.build = roundi(float(look.build) / 20.0) * 20
	var image := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	var ink := Color("332724")
	var skin := Color(SKIN_COLORS[look.skin])
	var shadow := skin.darkened(0.28)
	var light := skin.lightened(0.22)
	var hair := Color(HAIR_COLORS[look.hair_color])
	var outfit: Dictionary = OUTFITS.get(garment, {})
	var clothed := not outfit.is_empty()
	var legs: Color = outfit.get("legs", skin)
	var legs_dark: Color = outfit.get("legs_dark", shadow)
	var hips := _hip_half(look)
	var shoulders := clampi(3 + roundi(float(look.build) / 25.0) - int(look.gender == 1), 2, 7)
	var stride: int = [0, -1, 1][clampi(frame, 0, 2)]
	_leg(image, MIDDLE - 2 + stride, 24 - maxi(stride, 0), legs_dark, ink, clothed)
	_leg(image, MIDDLE + 2 - stride, 24 + mini(stride, 0), legs, ink, clothed)
	var torso: Color = outfit.get("torso", skin)
	var torso_dark: Color = outfit.get("torso_dark", shadow)
	var torso_light: Color = outfit.get("torso_light", light)
	var left := MIDDLE - shoulders
	var right := MIDDLE + shoulders
	var side := MIDDLE + hips
	_poly(image, [[left - 1, 11], [MIDDLE - 2, 9], [MIDDLE + 3, 9], [right + 1, 11],
		[right + 2, 15], [right, 16], [side + 1, 19], [MIDDLE - hips - 1, 19], [left, 17], [left - 2, 16]], ink)
	_poly(image, [[left + 1, 11], [MIDDLE - 2, 10], [MIDDLE + 3, 10], [right, 12], [right - 1, 15],
		[side, 18], [MIDDLE - hips, 18], [left + 1, 15]], torso_dark)
	_poly(image, [[left + 1, 11], [MIDDLE - 2, 10], [MIDDLE + 2, 10], [right - 1, 12], [MIDDLE + 2, 16],
		[MIDDLE - hips + 1, 17], [left + 1, 15]], torso)
	_rect(image, left, 12, 2, 4, torso_dark)
	_rect(image, left, 15, 2, 2, shadow)
	_rect(image, right - 1, 12, 2, 3, torso_light)
	_rect(image, right, 15, 1, 2, skin)
	_rect(image, left + 2, 11, 2, 1, torso_light)
	if garment == "padded_clothing":
		for x in range(left + 2, right - 1, 2):
			_rect(image, x, 12, 1, 3, torso_light)
	if clothed:
		_rect(image, MIDDLE - hips, 15, hips * 2 + 1, 1, Color("a18c63"))
	_rect(image, MIDDLE - 1, 8, 3, 3, shadow)
	if garment == BANDIT_OUTFIT:
		_bandit_hood(image, skin, back)
	else:
		_head(image, look, skin, shadow, light, hair, ink, back)
	var cover := mosaic_bounds(look)
	if clothed:
		_rect(image, cover.position.x, cover.position.y, cover.size.x, cover.size.y, ink)
		_rect(image, cover.position.x + 1, cover.position.y, cover.size.x - 2, 4, legs)
		_rect(image, cover.position.x + 1, cover.position.y, cover.size.x - 2, 1, legs_dark)
		_rect(image, MIDDLE + 1, 18, 1, 3, legs_dark)
	else:
		# The opaque patch is the final layer for every view and walking frame.
		_rect(image, cover.position.x, cover.position.y, cover.size.x, cover.size.y, Color(MOSAIC_COLORS[0]))
		for y in range(0, cover.size.y, 2):
			for x in range(0, cover.size.x, 2):
				var color_index := posmod(x * 3 + y * 4 + ((x + y) >> 1), MOSAIC_COLORS.size())
				_rect(image, cover.position.x + x, cover.position.y + y, mini(2, cover.size.x - x),
					mini(2, cover.size.y - y), Color(MOSAIC_COLORS[color_index]))
	return image


static func _leg(image: Image, center: int, foot: int, skin: Color, ink: Color, clothed: bool) -> void:
	_rect(image, center - 2, 18, 4, foot - 17, ink)
	_rect(image, center - 1, 18, 2, foot - 18, skin)
	_rect(image, center - 1, foot - 1, 3, 1, Color("786448") if clothed else skin.lightened(0.12))


static func _bandit_hood(image: Image, skin: Color, back: bool) -> void:
	_poly(image, [[4,9],[5,5],[7,2],[11,0],[15,1],[17,5],[17,8],[15,10],[7,11]], Color("27242a"))
	_poly(image, [[6,8],[7,4],[10,2],[14,2],[16,5],[15,8],[13,9],[7,9]], Color("4d4144"))
	_poly(image, [[7,4],[11,1],[14,2],[15,4],[10,3],[8,6]], Color("6c5350"))
	if not back:
		_poly(image, [[10,5],[14,4],[16,5],[15,8],[11,8]], skin.darkened(0.18))
		_rect(image, 14, 6, 1, 1, Color("30282c"))
	_poly(image, [[6,8],[10,8],[15,7],[16,8],[14,10],[8,10]], Color("8c5850"))
	_rect(image, 8, 9, 4, 1, Color("a66b59"))


static func _head(image: Image, look: Dictionary, skin: Color, shadow: Color, light: Color, hair: Color, ink: Color, back: bool) -> void:
	var hair_dark := hair.darkened(0.29)
	var hair_light := hair.lightened(0.17)
	if look.hair_style in [3, 7]:
		_rect(image, 6, 6, 2, 7, hair_dark)
		_rect(image, 12, 6, 2, 6, hair)
		_rect(image, 6, 8, 1, 3, hair_light)
	_poly(image, [[6, 4], [8, 1], [12, 1], [15, 4], [15, 8], [12, 10], [8, 10], [6, 8]], ink)
	_poly(image, [[7, 4], [9, 2], [12, 2], [14, 4], [14, 7], [12, 9], [9, 9], [7, 7]], shadow)
	_poly(image, [[8, 4], [10, 3], [13, 3], [14, 5], [14, 7], [12, 9], [9, 8], [8, 6]], skin)
	if not back:
		_rect(image, 13, 7, 2, 1, light)
		_rect(image, 12, 6, 1, 1, ink)
		if look.gender == 1:
			_rect(image, 10, 7, 1, 1, light)
		if look.beard > 0:
			_rect(image, 11, 7, 3, 1, hair_dark)
		if look.beard > 1:
			_poly(image, [[9,7],[11,8],[14,8],[13,10],[10,10]], hair)
		if look.beard > 3:
			_rect(image, 11, 10, 2, 2, hair_dark)
	else:
		_rect(image, 8, 7, 4, 1, shadow)
	match int(look.hair_style):
		0:
			_poly(image, [[6,4],[8,1],[12,1],[15,4],[12,5],[8,5],[7,7]], hair)
			_rect(image, 8, 2, 4, 1, hair_light)
		1:
			_poly(image, [[6,4],[9,0],[13,0],[15,3],[14,4],[10,4],[7,7]], hair)
			_rect(image, 9, 1, 4, 1, hair_light)
		5:
			_poly(image, [[8,3],[9,0],[13,0],[14,3],[11,4]], hair)
			_rect(image, 9, 1, 3, 1, hair_light)
		6:
			_rect(image, 8, 0, 5, 2, hair)
			_rect(image, 7, 1, 2, 6, hair_dark)
		2:
			_rect(image, 7, 2, 7, 3, hair)
			for tuft in [Vector2i(7, 2), Vector2i(9, 1), Vector2i(11, 1), Vector2i(13, 2)]:
				_rect(image, tuft.x, tuft.y, 2, 2, hair_light)
			_rect(image, 6, 4, 3, 2, hair_dark)
		3, 7:
			_poly(image, [[6,5],[8,1],[12,1],[14,3],[15,6],[13,5],[11,4],[8,5],[7,9]], hair)
			_rect(image, 8, 2, 4, 1, hair_light)
	if back and int(look.hair_style) not in [4, 5, 6]:
		_poly(image, [[7,4],[12,3],[14,5],[13,8],[11,9],[8,8],[7,7]], hair_dark)
		_rect(image, 9, 5, 4, 1, hair)


static func _rect(image: Image, x: int, y: int, width: int, height: int, color: Color) -> void:
	image.fill_rect(Rect2i(x, y, width, height).intersection(Rect2i(Vector2i.ZERO, SIZE)), color)


static func _poly(image: Image, vertices: Array, color: Color) -> void:
	for y in range(SIZE.y):
		var scan := float(y) + 0.5
		var crossings: Array[float] = []
		for i in range(vertices.size()):
			var point: Array = vertices[i]
			var next: Array = vertices[(i + 1) % vertices.size()]
			if (float(point[1]) <= scan and float(next[1]) > scan) or (float(next[1]) <= scan and float(point[1]) > scan):
				var factor := (scan - float(point[1])) / float(next[1] - point[1])
				crossings.append(lerpf(float(point[0]), float(next[0]), factor))
		crossings.sort()
		for i in range(0, crossings.size() - 1, 2):
			var first := ceili(crossings[i] - 0.5)
			var last := ceili(crossings[i + 1] - 0.5)
			if last > first:
				_rect(image, first, y, last - first, 1, color)
