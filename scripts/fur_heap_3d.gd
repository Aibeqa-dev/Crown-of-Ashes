extends Node3D
## The furs on the bed of the bear. The bed of branches stays when somebody has taken them.

const WIDTH := 1.05

var _furs: Node3D

func setup(model: Node3D) -> void:
	add_child(model)
	model.scale = Vector3.ONE * WIDTH
	_furs = model.find_child("Furs", true, false)

func set_open(open: bool, _animated: bool) -> void:
	_furs.visible = not open
