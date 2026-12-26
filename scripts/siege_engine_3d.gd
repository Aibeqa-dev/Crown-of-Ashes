extends Node3D
## The moving parts of a siege engine: wheels, the log of the ram, the arm of the catapult, and how it falls apart.
## The server decides when it strikes. This only shows the blow.

const WHEEL_RADIUS := {"ram": 0.165, "catapult": 0.19}
## Box for the cursor, the name and the health bar.
const EXTENT := {"ram": Vector3(1.1, 1.15, 1.1), "catapult": Vector3(1.15, 0.95, 1.15)}
const NAME_HEIGHT := {"ram": 1.52, "catapult": 1.34}
const ARM_REST := 0.10
const ARM_THROWN := 1.78
const ARM_THROW_SECONDS := 0.16
## The crew winds the arm down this long.
const ARM_WIND_SECONDS := 5.0
const LOG_SWING := 0.30
const COLLAPSE_SECONDS := 6.0
const SINK_SECONDS := 1.4
const GRAVITY := 7.5

var kind := ""
var _model: Node3D
var _parts := {}
var _reduced := false
var _struck := INF
var _bump := 0.0
var _wreck: Array[Dictionary] = []
var _age := 0.0

func setup(model: Node3D, variant: String, reduced: bool) -> void:
	kind = variant
	_reduced = reduced
	_model = model
	add_child(model)
	for part: String in ["Body", "Log", "AxleF", "AxleB", "Arm", "Stone"]:
		var node := model.find_child(part, true, false) as Node3D
		if node != null:
			_parts[part] = node
	if _parts.has("Stone"):
		var stone: Node3D = _parts.Stone
		var place := stone.position - Vector3(_parts.Arm.position)
		stone.get_parent().remove_child(stone)
		stone.owner = null
		_parts.Arm.add_child(stone)
		stone.position = place
	_pose()

## Godot turns _process on when a node becomes ready, but only a wreck moves by itself.
func _ready() -> void:
	set_process(false)

## The blow of the ram or the throw of the catapult.
func strike() -> void:
	_struck = 0.0

func hurt() -> void:
	_bump = 1.0

func roll(distance: float, turn: float) -> void:
	for axle: String in ["AxleF", "AxleB"]:
		_parts[axle].rotate_x((distance + absf(turn) * 0.2) / float(WHEEL_RADIUS[kind]))

func advance(delta: float) -> void:
	_struck += delta
	_bump = maxf(0.0, _bump - delta * 3.0)
	_pose()

func _pose() -> void:
	if kind == "ram":
		# Forward into the gate, then it swings out on its chains.
		var swing := 0.0
		if _struck < 0.09:
			swing = sin(_struck / 0.09 * PI * 0.5)
		elif _struck < 4.0:
			var after := _struck - 0.09
			swing = cos(after * 4.6) * exp(-after * 1.15)
		_parts.Log.position.z = LOG_SWING * swing * (0.0 if _reduced else 1.0)
		_parts.Log.position.y = 0.47 + 0.07 * swing * swing
	else:
		_parts.Arm.rotation.x = _arm_angle()
		_parts.Stone.visible = _struck > ARM_THROW_SECONDS + ARM_WIND_SECONDS
	_model.rotation.z = sin(_bump * 17.0) * 0.035 * _bump if not _reduced else 0.0
	_model.rotation.x = -0.05 * exp(-_struck * 5.0) * sin(_struck * 22.0) if _struck < 1.5 and not _reduced else 0.0

func _arm_angle() -> float:
	if _struck < ARM_THROW_SECONDS:
		return lerpf(ARM_REST, ARM_THROWN, pow(_struck / ARM_THROW_SECONDS, 2.0))
	var after := _struck - ARM_THROW_SECONDS
	if after < 0.8:
		return ARM_THROWN - absf(sin(after * 15.0)) * 0.12 * exp(-after * 6.0)
	return lerpf(ARM_THROWN, ARM_REST, smoothstep(0.8, ARM_WIND_SECONDS, after))

## The parts fly apart, lie on the ground and sink into it.
func collapse(ground: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	for part: String in _parts:
		if part == "Stone":
			continue
		var node: Node3D = _parts[part]
		var place := node.global_transform
		node.get_parent().remove_child(node)
		node.owner = null
		add_child(node)
		node.global_transform = place
		var out := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)).normalized()
		var body := part == "Body"
		_wreck.append({"node": node, "speed": out * (0.15 if body else 1.3) + Vector3.UP * (0.4 if body else 1.9),
			"spin": Vector3(rng.randf_range(-2.0, 2.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-2.0, 2.0)) * (0.0 if body else 1.0),
			"tip": rng.randf_range(0.20, 0.30) * (1.0 if rng.randf() < 0.5 else -1.0) if body else 0.0, "rest": 0.0 if body else 0.10})
	_ground = ground
	set_process(true)

var _ground: Callable

func _process(delta: float) -> void:
	_age += delta
	var sinking := maxf(0.0, _age - COLLAPSE_SECONDS) / SINK_SECONDS
	if sinking >= 1.0:
		queue_free()
		return
	for piece in _wreck:
		var node: Node3D = piece.node
		var speed: Vector3 = piece.speed
		speed.y -= GRAVITY * delta
		var at := node.global_position + speed * delta
		var floor_y: float = _ground.call(Vector2(at.x, at.z)).y + float(piece.rest)
		if at.y <= floor_y:
			at.y = floor_y
			speed = Vector3(speed.x * 0.5, -speed.y * 0.22 if speed.y < -0.8 else 0.0, speed.z * 0.5)
			piece.spin = Vector3(piece.spin) * 0.4
		piece.speed = speed
		node.global_position = at - Vector3.UP * sinking * 0.9 * delta / SINK_SECONDS * (4.0 if sinking > 0.0 else 0.0)
		var spin: Vector3 = piece.spin
		if spin.length_squared() > 0.001:
			node.global_basis = Basis(spin.normalized(), spin.length() * delta) * node.global_basis
		if piece.tip != 0.0:
			# The frame breaks down onto one side.
			node.rotation.z = lerpf(node.rotation.z, piece.tip, 1.0 - exp(-7.0 * delta))
