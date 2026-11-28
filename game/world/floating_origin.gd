class_name FloatingOrigin
extends Node

## Floating Origin Manager for Elite Reimagined.
## Prevents single-precision floating point jitter by rebasing the local simulation
## coordinate origin when the player exceeds 2,500.0 meters from (0, 0, 0).

signal origin_rebased(rebase_delta: Vector3, total_accumulated_offset: Vector3)

# Threshold in meters loaded from externalized GameData
var rebase_threshold: float = 2500.0
var accumulated_offset: Vector3 = Vector3.ZERO
var rebase_count: int = 0

var _registered_entities: Array[Node3D] = []
var _target_player: Node3D = null


func _ready() -> void:
	load_threshold()


func load_threshold() -> void:
	var rules: Dictionary = GameData.get_gameplay_rules()
	if rules.has("flight_physics"):
		var fp: Dictionary = rules["flight_physics"]
		rebase_threshold = float(fp.get("floating_origin_threshold_meters", 2500.0))


func set_target_player(player: Node3D) -> void:
	_target_player = player
	register_entity(player)


func register_entity(entity: Node3D) -> void:
	if entity != null and not _registered_entities.has(entity):
		_registered_entities.append(entity)


func unregister_entity(entity: Node3D) -> void:
	_registered_entities.erase(entity)


func _physics_process(_delta: float) -> void:
	if _target_player == null or not is_instance_valid(_target_player):
		return
	
	check_and_rebase(_target_player.global_position)


## Checks if the player position exceeds threshold and performs rebase if needed.
func check_and_rebase(player_pos: Vector3) -> bool:
	var dist: float = player_pos.length()
	if dist < rebase_threshold:
		return false

	# Rebase vector: shift everything back by player_pos so player is at (0, 0, 0)
	var shift_vector: Vector3 = player_pos
	accumulated_offset += shift_vector
	rebase_count += 1

	# Shift all registered spatial entities
	for entity in _registered_entities:
		if is_instance_valid(entity):
			if entity.is_inside_tree():
				entity.global_position -= shift_vector
			else:
				entity.position -= shift_vector

	origin_rebased.emit(shift_vector, accumulated_offset)
	return true


## Converts a local bubble coordinate to the true global universe coordinate.
func to_universe_coords(local_pos: Vector3) -> Vector3:
	return local_pos + accumulated_offset


## Converts a true global universe coordinate to current local bubble coordinates.
func to_local_coords(universe_pos: Vector3) -> Vector3:
	return universe_pos - accumulated_offset
