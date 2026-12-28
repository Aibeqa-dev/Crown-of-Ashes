extends RefCounted

const Royal = preload("res://art/royal/royal.gd")
const Items = preload("res://scripts/inventory_system.gd")
const ROYAL_ITEMS := [
	"wood", "stone", "log", "firewood", "branch", "axe", "pickaxe", "shovel", "stone_knife", "stone_sword",
	"iron_shovel", "iron_sword", "iron_knife", "iron_shield",
]

const COLORS := {
	"k": Color("211914"), "d": Color("614731"), "b": Color("936c43"),
	"h": Color("c7975b"), "l": Color("e6ba7f"), "s": Color("404945"),
	"m": Color("76847d"), "w": Color("a5b4a7"), "a": Color("d4dac7"),
	"g": Color("415941"), "v": Color("768954"), "y": Color("aeb476"),
	"r": Color("9b654c"), "t": Color("c28469"), "p": Color("e2a085"),
	"u": Color("527572"), "q": Color("83a5a1"),
}
const PIXELS := {
	"wood": [
		"................", ".....kkkkkk.....", "....kmhhhhlk....",
		"...kdbbhlllkk...", "..kdbdhdhllhk...", ".kdbdhdhhhlbk...",
		".kdbdhdbbbdk....", ".kbhdbdbddk.....", "..kkdbdbdk......",
		"...kkkddk.......", "..kdbkkkkkk.....", ".kdbhhbhllk.....",
		".khhbbhhbbk.....", ".klhhhhbkdk.....", "..kkkkkkdk......",
		".......kk.......",
	],
	"stone": [
		"................", "................", "......kkkkk.....",
		".....kwwaamk....", "....kwawwmmsk...", "...kmwwmmmsmsk..",
		"..kmwmmwmsmmmsk.", "..kmmwmmssmmskk.", ".kmwmmsmmsmsk...",
		".kmwmmssmmsmk...", ".kmsmmskksmskk..", "..ksskksmmssmk..",
		"...kkksmmsmmsk..", ".....kkkkkkkkk..", "................",
		"................",
	],
	"branch": [
		"................", "................", "............kk..",
		"...........khk..", "..kk......khk...", "..khk....khk....",
		"...khk..khk.....", "....khkkhk......", ".....kbhk...kk..",
		".....khk...khk..", "....khk..kkhk...", "...khbkkkhhk....",
		"..khbbhhbkk.....", ".klhbbkkk.......", ".kkkkk..........",
		"................",
	],
	"log": [
		"................", "................", "................",
		".........kkkkk..", ".......kkhhbbkk.", ".....kkhhhbdbdk.",
		"...kklllbbdbddk.", "..klhhhlbbddddk.", ".klhhhhkbdddk...",
		".klhbbhkbddk....", ".khbbhhkddk.....", ".khhhhlkdk......",
		"..kllhkkk.......", "...kkk..........", "................",
		"................",
	],
	"firewood": [
		"................", "................", "................",
		".........kk.....", ".......kkllkk...", ".....kklhhbbkk..",
		"...kklhbbdkddk..", "..kllbbddkkkk...", ".klbbddkklhkk...",
		".khddkklhhbbbkk.", "..kkklhhbbdddkk.", "...kllbbddkkk...",
		"..klbbddkk......", "..khddkk........", "...kkk..........",
		"................",
	],
	"axe": [
		"................", "..........kkk...", ".........kmwk...",
		"........ksmwak..", ".....kkksmwwaak.", "....klhbsmwaaak.",
		".....khbswwamk..", "....klbkswwsmk..", "....khbksmsmk...",
		"...klbk.kkkk....", "...khbk.........", "..klbk..........",
		"..khbk..........", ".khbk...........", ".kdk............",
		"..k.............",
	],
	"pickaxe": [
		"................", "........kkkk....", "......kkwaamk...",
		".....kwawwmmmk..", "....kmwmkksmsmk.", "...ksmkklhksmsk.",
		"...kkk.khbkksk..", "......klbk..kk..", ".....khbk.......",
		"....klbk........", "...klbk.........", "...khk..........",
		"..klbk..........", ".khbk...........", ".kdk............",
		"..k.............",
	],
	"shovel": [
		"................", ".........kkkk...", ".........kwamk..",
		"........kwawmsk.", ".......kwawmmsk.", "......kswwmsmsk.",
		".....klhmmsmsk..", ".....khbsmsk....", "....klbkkkk.....",
		"....khbk........", "...klbk.........", "...khbk.........",
		"..klbk..........", ".khbk...........", ".kdk............",
		"..k.............",
	],
	"stone_knife": [
		"................", "................", "............kk..",
		"...........kmk..", "..........kwwk..", ".........kawmk..",
		"........kawsk...", ".......kawsk....", "......kwmsk.....",
		".....ksmsk......", "....klbkk.......", "...klbk.........",
		"..klbk..........", "..kdk...........", "...k............",
		"................",
	],
	"stone_sword": [
		"..............k.", ".............kwk", "............kawk",
		"...........kawsk", "..........kawsk.", ".........kawsk..",
		"........kawsk...", ".......kawsk....", ".....kkawsk.....",
		".....klbsk......", "......khbkk.....", ".....klbkhk.....",
		"....klbk.kk.....", "...klbk.........", "..khbk..........",
		"...kk...........",
	],
	"bow": [
		"................", "...........kk...", "..........kbhk..",
		"..........wkkhk.", ".........w..khk.", "........w....klk",
		"........w....khk", ".......w....khk.", "......w.....khk.",
		".....w.....klk..", ".....w....kdk...", "....w....kdk....",
		"..kw...kkdk.....", ".kbkkkkhlk......", "..khlhhkk.......",
		"...kkkk.........",
	],
	"arrow": [
		"................", "............kkk.", "..........kkaawk",
		".........kaaakmk", "..........kakmmk", ".........kakmmk.",
		"........khksmk..", ".......khk.kk...", "......khk.......",
		"...k.khk........", "..kwkhk.........", ".kwkhk..........",
		".kwhwwk.........", ".kmmmk..........", "..kkk...........",
		"................",
	],
	"fiber": [
		".............kk", ".......kk...kyk", "..kk..kyk..kvk", "..kyk.kvk.kvk.",
		"...kvkkvkkvk..", "....kvkvkvk...", ".....kyyvk....", "....kkllk.....",
		"...kykkvk.....", "..kyk.kvk.....", ".kvk..kvk.....", ".kk...kk......",
	],
	"reed": [
		"........kk....", "....kk.klk....", "...klk.klk..kk", "...klk.kyk.klk",
		"....kyk.y.kly.", "....kyk.y..y..", ".....v..v.v...", ".....v.v.v....",
		"....kyvvvk....", ".....kllk.....", ".....kyvk.....", "....kyvvk.....", "....kkkk......",
	],
	"clay": [
		"................", "................", ".......kkk......", ".....kkpppkk....",
		"...kkppptttkk...", "..kptttttrrrrk..", ".kptttttrrrdrk..", ".ktttrrrrddrdk..",
		".krrrrddrrddk...", "..kddrrrrddk....", "...kkdddddkk....", ".....kkkkk......",
	],
	"iron_ore": [
		"................", ".......kkk......", ".....kkmmwkk....", "....kwmrpmmmk...",
		"..kkmmrrwmsmk...", ".kmmsmmpwmsmmk..", ".ksmwrmsswmsmk..", ".kmsprrmstmmsk..",
		"..ksswmstrmsk...", "..kmmssrmsssk...", "...kkssmsskk....", ".....kkkkk......",
	],
	"cotton": [
		".......kkk......", "......kawak.....", "...kkkawawwkk...", "..kawwawwwaawk..",
		"..kaaaawaaaaak..", "...kwaaaaawkk...", "....kwwwwkk.....", ".....kvvgk......",
		".....kgvkk......", "......kgk.......", ".....kygk.......", ".....kkk........",
	],
	"seeds": [
		"................", "...kk....kk.....", "..klhk..klhk....", "..kbhk..khbk....",
		"...kk..kkbk.....", "......kbhk..kk..", "...kk..kk..klhk.", "..klhk.....kbhk.",
		"..kbhk......kk..", "...kk...kk......", ".......khbk.....", ".......klhk.....", "........kk......",
	],
	"herbs": [
		".........kk.....", "........kptk....", ".......ktpk.kk..", "......kkgkkkptk.",
		"....kkkvgkktkk..", "...kyvvkvvgk....", "..kyvgkvggk.....", "...kkgkygk......",
		"....kvvgk.......", "...kvvgk........", "..kyvgk.........", "..kkk...........",
	],
	"animal_fat": [
		"................", "......kkk.......", "....kkaaakk.....", "...kaalalaaak...",
		"..kaallllhllk...", ".kallllhhhlllk..", ".klllhhhhlhhhk..", ".khhhhlhhhhhbk..",
		"..khhhhhhhbbk...", "...kkhbbbbkk....", ".....kkkkk......",
	],
	"rope": [
		"................", ".....kkkkkk.....", "...kklhblhbkk...", "..klhkbkhkbhhk..",
		".klbkkhbbhklhbk.", ".khkbhkbhkkbhkk.", ".kbkkbhhhbklhkk.", ".klbkbbhbhklbbb.",
		"..kbhkbkkklhkk..", "...kkbhblhhkk...", ".....kkkkbbk....", "........klbk....", ".........kk.....",
	],
	"plank": [
		"................", ".........kkkk...", ".......kklhhkk..", ".....kkllhhbbk..",
		"...kkllhhbbbk...", "..kllhhbbbbk....", ".kllhhbbbbkk....", ".kbhbbbbkkbhk...",
		".kkbbbkkhhbbk...", "..kkkkllhbbk....", "...kllhhbbk.....", "...khhbbkk......",
		"...kkkkk........",
	],
	"iron_ingot": [
		"................", ".........kkkk...", ".......kkwwwkk..", ".....kkwwwaamk..",
		"...kkwwaammmsk..", "..kwaammmsmsk...", ".kwaammmsmsk....", ".kmmssmsssk.....",
		"..kmmsmssk......", "...kssskk.......", "....kkk.........",
	],
	"nails": [
		"................", "..........kk....", "....kk...kwk....", "...kwwk...kmk...",
		"....kmk....kmk..", ".....kmk....kk..", "......kmk.......", ".......kk..kk...",
		"..kk......kwwk..", ".kwwk......kmk..", "..kmk.......kmk.", "...kmk.......kk.", "....kk..........",
	],
	"remedy": [
		".......kkk......", "......khhk......", "......kllk......", "......kwak......",
		".....kwawk......", "....kwaawwkk....", "...kwwaaaaawk...", "...kwyvvvvywk...",
		"...kvyylvyvvk...", "...kvylvvvvgk...", "...kvvvvggvgk...", "....kggvgggk....",
		".....kkkkkk.....",
	],
	"water": [
		"......kkkk......", ".....kwqqk......", ".....kquuk......", ".....kquuk......",
		"....kqquuqk.....", "...kqqqquuuk....", "...kqqqquuuk....", "...kquuuuuuk....",
		"...kquuquuuk....", "...kquuuuuuk....", "....kquuuuk.....", ".....kkkkk......",
	],
	"eggs": [
		"....kkk.........", "...kllhk........", "..klhllhk.kkk...", "..klhhlhkklhkk..",
		"..klhhhkklhhhkk.", "...kkkkklhhhhhk.", ".....kklhhhhhkk.", "......kkkkkkk...",
	],
	"camp_meal": [
		"................", ".....kkk.kk.....", "....kllkkyyk....", "...khlhkygvrk...",
		"..kllhpphhhtkk..", ".kkhhhhhhhhhkkk.", ".klkkhhhhhhkklk.", "..kbkkkkkkkkbk..",
		"...kbhhhhbbk....", "....kkkkkkk.....",
	],
	"meal": [
		"................", ".....k..k.......", "......k..k......", "....kk...kkk....",
		"...kvvkkkltk....", "..kvyyhhhlttkk..", ".kkhhltghllhkkk.", ".kwwkkkhhkkkwwk.",
		"..kawwkkkkwwak..", "...kkwaawakk....", ".....kkkkk......",
	],
	"cloth": [
		"................", "..........kkk...", ".......kkkqqk...", ".....kkqqqqqk...",
		"...kkqqqqkuuk...", "..kqqqqkquuk....", ".kqqqkkuuuuk....", ".kuqqkuuuuk.....",
		".kkkkuuqkk......", "...kqqkk........", "...kkk..........",
	],
	"clothing": [
		"................", "....kk....kk....", "...kvkk..kkvk...", "..kvvvkkkkvvvk..",
		".kyyvvyvyyvvvyk.", ".kvvvvvyvvyvvvk.", "..kkkvvvvkkk....",
		"....kvvvvvk.....", "....kvvvvvk.....", "....kyvvvyk.....", "....kkkkkkk.....",
	],
	"metal_parts": [
		"................", ".......kk.......", "....kkkwwkk.....", "...kwwmwmsk.....",
		"..kwmkkkmmsk....", "..kmks..ksmk....", "..kmsk..kwmk....", "...kmskkwmk.....",
		"....kmswmmk.....", ".....kkkkk......", "..........kkk...", ".........kwwmk..",
		"..........kkk...",
	],
	"raw_meat": [
		"................", ".......kkkk.....", ".....kkppppkk...", "....kppttttttk..",
		"...kpttrrptttk..", "..kttrrpptrrtk..", ".kptrrpptrrrtk..", ".kpttrrrrttk....",
		"..kptttttkk.....", "...kkkkkk.......",
	],
	"pig_hide": [
		"..kk.........kk.", "..ktkk.....kktk.", "...kttkkkkktkk..", "....ktrrrttk....",
		"...ktrrrrrrtk...", "..ktttrrrtttk...", "..ktrrrrttttk...", "...ktrrttttk....",
		"..kkttkktkk.....", ".ktkkk..ktkk....", ".kk......kkk....",
	],
	"chicken_skin": [
		"................", "....kkkkkk......", "...kullllhk.....", "..khlllhlhhk....",
		"..kllhllhhhhk...", "...khhhlhhhk....", "....khhhhhhkk...", ".....kkkhhhk....",
		"........kkk.....",
	],
	"feather": [
		"..........kkk...", "........kkawk...", ".......kawawk...", "......kawaawk...",
		".....kawaawwk...", "....kawawwwk....", "....kwwwwwk.....", "...kkwwwkk......",
		"..khkkkk........", ".khk............", ".kk.............",
	],
}

static var cache: Dictionary = {}

static func texture(item: String) -> Texture2D:
	if cache.has(item):
		return cache[item]
	var model := Royal.relief(item)
	if model != null:
		cache[item] = model
		return model
	item = Items.base_item(item)
	var base: String = {"iron_pickaxe": "pickaxe", "bandage": "cloth", "roast_meat": "raw_meat", "raw_venison": "raw_meat", "roast_venison": "raw_meat",
		"deer_hide": "pig_hide", "wolf_hide": "pig_hide", "bear_hide": "pig_hide", "leather": "pig_hide",
		"leather_clothing": "clothing", "padded_clothing": "clothing"}.get(item, item)
	if base in ROYAL_ITEMS:
		if not cache.has(item):
			cache[item] = Royal.icon(base)
		return cache[item] as Texture2D
	if not PIXELS.has(base):
		return null
	if not cache.has(item):
		var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		var rows: Array = PIXELS[base]
		for y in range(rows.size()):
			var row: String = rows[y]
			for x in range(row.length()):
				var pixel := row[x]
				if COLORS.has(pixel):
					var pigment: Color = COLORS[pixel]
					if pixel != "k":
						match item:
							"leather", "leather_clothing": pigment = pigment.lerp(Color("9b654c"), 0.55)
							"roast_meat": pigment = pigment.lerp(Color("865030"), 0.6)
							"padded_clothing": pigment = pigment.lerp(Color("d0bca2"), 0.48)
					image.set_pixel(x, y, pigment)
		cache[item] = ImageTexture.create_from_image(image)
	return cache[item] as Texture2D
