class_name SpaceAsteroid
extends Node3D

## Breakable 3D Asteroid & Mineral Boulder for Asteroid Mining in Elite Reimagined.
## Shatters under laser fire into smaller fragments, eventually yielding scoopable minerals.

@export var asteroid_size: String = "asteroid" # "asteroid", "boulder", or "splinter"
@export var hp: float = 45.0

var visual: ShipVisual
var rotation_axis: Vector3 = Vector3.UP
var tumble_speed: float = 0.3
var drift_velocity: Vector3 = Vector3.ZERO


func _ready() -> void:
	add_to_group("mineable_asteroids")
	add_to_group("targetable_ships")

	visual = ShipVisual.new()
	visual.name = "AsteroidVisual"
	add_child(visual)
	visual.load_ship(asteroid_size)

	rotation_axis = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
	if rotation_axis.length_squared() < 0.1:
		rotation_axis = Vector3.UP
	tumble_speed = randf_range(0.1, 0.4)

	_apply_size_stats()


func _apply_size_stats() -> void:
	var cfg: Dictionary = GameData.get_tactical_combat_config().get("asteroid_mining", {})
	if asteroid_size == "asteroid":
		hp = float(cfg.get("asteroid_hp", 45.0))
	elif asteroid_size == "boulder":
		hp = float(cfg.get("boulder_hp", 22.0))
	else:
		hp = float(cfg.get("splinter_hp", 10.0))


func get_collision_radius() -> float:
	var col_cfg: Dictionary = GameData.get_tactical_combat_config().get("asteroid_mining", {}).get("collision", {})
	if asteroid_size == "asteroid":
		return float(col_cfg.get("asteroid_radius_meters", 26.0))
	elif asteroid_size == "boulder":
		return float(col_cfg.get("boulder_radius_meters", 13.5))
	return float(col_cfg.get("splinter_radius_meters", 12.0))


func get_collision_base_damage() -> float:
	var col_cfg: Dictionary = GameData.get_tactical_combat_config().get("asteroid_mining", {}).get("collision", {})
	if asteroid_size == "asteroid":
		return float(col_cfg.get("asteroid_base_damage", 42.0))
	elif asteroid_size == "boulder":
		return float(col_cfg.get("boulder_base_damage", 34.0))
	return float(col_cfg.get("splinter_base_damage", 16.0))


func is_scoopable() -> bool:
	return asteroid_size == "splinter"


func setup(p_size: String, p_pos: Vector3, p_drift: Vector3 = Vector3.ZERO) -> void:
	asteroid_size = p_size
	global_position = p_pos
	drift_velocity = p_drift
	_apply_size_stats()
	if visual != null:
		visual.load_ship(asteroid_size)


func _physics_process(delta: float) -> void:
	rotate(rotation_axis, tumble_speed * delta)
	global_position += drift_velocity * delta


func take_damage(amount: float, from_dir: Vector3 = Vector3.ZERO) -> void:
	hp -= amount
	# Rock impact impulse
	if from_dir.length_squared() > 0.01:
		drift_velocity += from_dir.normalized() * 1.5

	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("hull_hit")

	if hp <= 0.0:
		_shatter()


func _shatter() -> void:
	var world_parent: Node = get_parent()
	if world_parent == null:
		world_parent = self

	var cfg: Dictionary = GameData.get_tactical_combat_config().get("asteroid_mining", {})
	var frag_count: int = int(cfg.get("shatter_fragment_count", 3))

	if asteroid_size == "asteroid":
		# Shatter into smaller boulders
		for i in range(frag_count):
			var b := SpaceAsteroid.new()
			world_parent.add_child(b)
			var offset := Vector3(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0), randf_range(-8.0, 8.0))
			var spread := offset.normalized() * randf_range(8.0, 18.0)
			b.setup("boulder", global_position + offset, drift_velocity + spread)

	elif asteroid_size == "boulder":
		# Shatter into splinters
		for i in range(frag_count):
			var s := SpaceAsteroid.new()
			world_parent.add_child(s)
			var offset := Vector3(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))
			var spread := offset.normalized() * randf_range(6.0, 14.0)
			s.setup("splinter", global_position + offset, drift_velocity + spread)

	elif asteroid_size == "splinter":
		# Drop scoopable minerals / alloys
		var minerals: Array = cfg.get("mineral_commodities", ["minerals", "alloys"])
		var c_id: String = str(minerals[randi() % minerals.size()])
		var drop := SpaceCargo.new()
		world_parent.add_child(drop)
		drop.setup(c_id, 1, "plate" if c_id == "alloys" else "canister", drift_velocity * 0.5)
		drop.global_position = global_position

	queue_free()
