class_name SpaceCargo
extends Node3D

## Floating 3D Cargo Canister or Alloy Ingot in space for Elite Reimagined.
## Can be scooped up with Fuel Scoops into the cargo hold, or destroyed by collision.

@export var commodity_id: String = "food"
@export var quantity: int = 1
@export var cargo_type: String = "canister" # "canister" or "plate"

var visual: ShipVisual
var drift_velocity: Vector3 = Vector3.ZERO
var rotation_axis: Vector3 = Vector3.UP
var tumble_speed: float = 0.8
var _lifetime: float = 180.0
var _elapsed: float = 0.0


func _ready() -> void:
	add_to_group("space_cargo")
	add_to_group("targetable_ships") # Targetable on scanner

	visual = ShipVisual.new()
	visual.name = "CargoVisual"
	add_child(visual)
	visual.load_ship(cargo_type)

	# Random tumble rotation and slow drift
	rotation_axis = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
	if rotation_axis.length_squared() < 0.1:
		rotation_axis = Vector3.UP
	tumble_speed = randf_range(0.4, 1.2)


func setup(p_commodity_id: String, p_quantity: int = 1, p_type: String = "canister", p_drift: Vector3 = Vector3.ZERO) -> void:
	commodity_id = p_commodity_id
	quantity = p_quantity
	cargo_type = p_type
	drift_velocity = p_drift
	if visual != null:
		visual.load_ship(cargo_type)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	rotate(rotation_axis, tumble_speed * delta)
	global_position += drift_velocity * delta

	# Slow natural drift damping
	drift_velocity = drift_velocity.move_toward(Vector3.ZERO, 0.5 * delta)

	if _elapsed >= _lifetime:
		queue_free()


func take_damage(_amount: float, _from_dir: Vector3 = Vector3.ZERO) -> void:
	# Taking laser damage vaporizes floating cargo
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("hull_hit")
	queue_free()
