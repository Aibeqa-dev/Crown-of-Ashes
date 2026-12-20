extends Resource

@export var kind := ""
@export var name_ru := ""
@export var name_en := ""
@export var category := ""
@export var sprite := ""
@export var footprint := Vector2i.ONE
@export var entrance := Vector2i.DOWN
@export var materials: Dictionary = {}
@export var requires: PackedStringArray = []
@export var before_settlement := false
@export var blocking := true
@export var limit := 0
@export var function_id := ""
@export var hit_points := 100
@export var build_seconds := 4.5
@export var storage := 0
@export var beds := 0

func cost() -> Dictionary:
	return materials.duplicate()
