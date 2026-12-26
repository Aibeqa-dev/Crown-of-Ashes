extends Node3D
## A chest in a barbarian camp. Its lid turns on the back edge.

const WIDTH := 0.74
const OPEN_ANGLE := deg_to_rad(-112.0)
const OPEN_SECONDS := 0.55
# The hollow under the lid, in the space of the model.
const HOLLOW := Vector3(0.54, 0.012, 0.28)
const RIM := 0.303

var _model: Node3D
var _lid: Node3D
var _hollow: MeshInstance3D
var _open := false

func setup(model: Node3D) -> void:
	_model = model
	add_child(model)
	model.scale = Vector3.ONE * WIDTH / 0.67
	_lid = model.find_child("Lid", true, false)
	_hollow = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = HOLLOW
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("1a120d")
	dark.roughness = 1.0
	box.material = dark
	_hollow.mesh = box
	_hollow.position.y = RIM
	_hollow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hollow.hide()
	model.add_child(_hollow)

func set_open(open: bool, animated: bool) -> void:
	if open == _open:
		return
	_open = open
	_hollow.visible = open
	var angle := OPEN_ANGLE if open else 0.0
	if animated:
		create_tween().tween_property(_lid, "rotation:x", angle, OPEN_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_lid.rotation.x = angle
