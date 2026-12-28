extends Node3D
## The moving parts of a ballista: the frame turns to the enemy, kicks back and gets a new bolt. The server decides when it shoots.

const TURN_PACE := 7.0
const KICK := 0.12
const KICK_SECONDS := 0.5
## The crew puts the next bolt in shortly before the ballista is ready again.
const LOADED_AFTER := 3.6

var _turret: Node3D
var _bolt: Node3D
var _wanted := 0.0
var _since := INF
var _reduced := false
var _last := ""
var _rest := Vector3.ZERO

func setup(model: Node3D, reduced: bool) -> void:
	_reduced = reduced
	add_child(model)
	_turret = model.find_child("Turret", true, false) as Node3D
	_bolt = model.find_child("Bolt", true, false) as Node3D
	_rest = _turret.position
	var place := _bolt.position - _turret.position
	_bolt.get_parent().remove_child(_bolt)
	_bolt.owner = null
	_turret.add_child(_bolt)
	_bolt.position = place

func _ready() -> void:
	set_process(false)

## `way` is the direction of the shot on the ground. The same shot comes with many snapshots.
func shoot(shot: String, way: Vector2) -> void:
	if shot == _last or way.is_zero_approx():
		return
	_last = shot
	_wanted = atan2(way.x, way.y) - global_rotation.y
	_since = 0.0
	if _reduced:
		_turret.rotation.y = _wanted
	set_process(true)

func _process(delta: float) -> void:
	_since += delta
	_turret.rotation.y = lerp_angle(_turret.rotation.y, _wanted, 1.0 - exp(-TURN_PACE * 3.0 * delta))
	_bolt.visible = _since >= LOADED_AFTER
	var kick := 0.0 if _reduced else KICK * exp(-_since * 9.0)
	_turret.position = _rest - Vector3(sin(_turret.rotation.y), 0.0, cos(_turret.rotation.y)) * kick
	if _since >= LOADED_AFTER:
		_turret.position = _rest
		set_process(false)
