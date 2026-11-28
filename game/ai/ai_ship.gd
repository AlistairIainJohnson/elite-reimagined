class_name AIShip
extends Node3D

## Autonomous local bubble AI ship for Elite Reimagined.
## Simulates ambient station traffic (Police patrols, Traders, Hunters).
## Features:
## 1. Uses ShipVisual for authentic 3D PBR hulls, glowing thrusters, and wireframe toggle.
## 2. Orthonormal Basis flight simulation (prevents rounding drift).
## 3. Autonomous 3D flight trajectories (orbital station patrols, trade lane transits).
## 4. Combat interception, police safe-zone engagement, and weapon firing.

@export var ship_id: String = "viper"
@export var ship_role: String = "cop" # "cop", "trader", "hunter"
@export var cruise_speed: float = 32.0
@export var scanner_color: Color = Color("#00FF58")
@export var hull_strength: float = 80.0

var visual: ShipVisual
var orbit_center: Vector3 = Vector3(0, 40, -950)
var orbit_radius: float = 550.0
var orbit_angle: float = 0.0
var orbit_speed: float = 0.06
var altitude_bob_freq: float = 0.12
var _time_elapsed: float = 0.0

var is_hostile: bool = false
var target_node: Node3D = null
var fire_cooldown: float = 0.0
var is_breaking_off: bool = false
var break_off_dir: Vector3 = Vector3.UP
var break_off_timer: float = 0.0
var pursuit_duration: float = 0.0


func _ready() -> void:
	add_to_group("targetable_ships")
	_setup_visual()


func _setup_visual() -> void:
	visual = ShipVisual.new()
	visual.name = "ShipVisual"
	add_child(visual)
	visual.load_ship(ship_id)


func setup_orbit(center: Vector3, radius: float, start_angle: float, speed_rad: float, role: String, col: Color) -> void:
	orbit_center = center
	orbit_radius = radius
	orbit_angle = start_angle
	orbit_speed = speed_rad
	ship_role = role
	scanner_color = col
	_update_position(0.0)


func engage_target(target: Node3D) -> void:
	is_hostile = true
	target_node = target
	pursuit_duration = 0.0
	is_breaking_off = false
	scanner_color = Color("#FF4040")


func disengage_target() -> void:
	is_hostile = false
	target_node = null
	is_breaking_off = false
	pursuit_duration = 0.0
	scanner_color = Color("#00FF58") if ship_role == "cop" else Color("#FFD030")


func _physics_process(delta: float) -> void:
	if is_hostile and target_node != null and is_instance_valid(target_node):
		_process_combat_intercept(delta)
	else:
		_time_elapsed += delta
		orbit_angle += orbit_speed * delta
		_update_position(delta)


func _process_combat_intercept(delta: float) -> void:
	var to_tgt: Vector3 = target_node.global_position - global_position
	var dist: float = to_tgt.length()
	var to_tgt_dir: Vector3 = to_tgt.normalized() if dist > 0.1 else -transform.basis.z

	pursuit_duration += delta

	# Break-off evaluation: peel away or overshoot if closing within 200m or tailing for >2.5s
	# This guarantees the AI never glues itself to the player's tail and allows the player to turn and fight
	if not is_breaking_off and (dist < 200.0 or pursuit_duration > 2.5):
		is_breaking_off = true
		pursuit_duration = 0.0
		break_off_timer = randf_range(3.0, 4.2)
		var side_axis: Vector3 = transform.basis.x if randf() > 0.5 else -transform.basis.x
		var vert_axis: Vector3 = transform.basis.y if randf() > 0.4 else -transform.basis.y
		# If behind the target, push forward to overshoot past the player into their forward view
		var target_fwd: Vector3 = -target_node.global_transform.basis.z
		if to_tgt_dir.dot(target_fwd) > 0.2:
			break_off_dir = (target_fwd * 0.85 + side_axis * 0.35 + vert_axis * 0.25).normalized()
		else:
			break_off_dir = (side_axis * 0.7 + vert_axis * 0.6 - to_tgt_dir * 0.4).normalized()

	if is_breaking_off:
		break_off_timer -= delta
		if break_off_timer <= 0.0 or dist > 380.0:
			is_breaking_off = false
			pursuit_duration = 0.0

	var desired_dir: Vector3 = break_off_dir if is_breaking_off else to_tgt_dir
	var cur_fwd: Vector3 = -transform.basis.z
	var steer_rate: float = 2.2 if is_breaking_off else 1.8
	var next_fwd: Vector3 = cur_fwd.slerp(desired_dir, steer_rate * delta).normalized()
	var up_vec: Vector3 = Vector3.UP
	if absf(next_fwd.dot(up_vec)) > 0.96:
		up_vec = Vector3.RIGHT
	transform.basis = Basis.looking_at(next_fwd, up_vec).orthonormalized()

	# Flight speed: high-speed 78 m/s overshoot during break-off, steady 54 m/s tactical approach
	var speed: float = 78.0 if is_breaking_off else 54.0
	global_position += -transform.basis.z * (speed * delta)

	# Combat firing (fires in the 100m - 480m attack bracket when facing the target)
	fire_cooldown -= delta
	if not is_breaking_off and fire_cooldown <= 0.0 and dist <= 480.0 and dist >= 100.0 and cur_fwd.dot(to_tgt_dir) > 0.80:
		fire_cooldown = randf_range(1.1, 1.7)
		_fire_laser_bolt()


func _fire_laser_bolt() -> void:
	var world_parent: Node = get_parent()
	if world_parent == null:
		world_parent = self
	var bolt := LaserBolt.new()
	world_parent.add_child(bolt)
	var spawn_pos: Vector3 = global_position - transform.basis.z * 3.0
	# Aim directly at target with small natural dispersion
	var aim_target: Vector3 = target_node.global_position if (target_node != null and is_instance_valid(target_node)) else (global_position - transform.basis.z * 200.0)
	var aim_dispersion: Vector3 = Vector3(randf_range(-1.2, 1.2), randf_range(-1.2, 1.2), randf_range(-1.2, 1.2))
	var bolt_dir: Vector3 = (aim_target + aim_dispersion - spawn_pos).normalized()
	bolt.setup(spawn_pos, bolt_dir, Color(1.0, 0.25, 0.25), 750.0, self)
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("laser_pulse")


func take_damage(amount: float, _from_dir: Vector3 = Vector3.ZERO) -> void:
	hull_strength -= amount
	if hull_strength <= 0.0:
		_explode()
	else:
		var md: Node = get_node_or_null("/root/MusicDirector")
		if md and md.has_method("play_sfx"):
			md.play_sfx("hull_hit")


func _explode() -> void:
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("ship_destroyed"):
		eb.ship_destroyed.emit(ship_id, 100.0)
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("hull_hit")

	_spawn_wreck_cargo()
	queue_free()


func _spawn_wreck_cargo() -> void:
	var world_parent: Node = get_parent()
	if world_parent == null:
		return
	var cfg: Dictionary = GameData.get_tactical_combat_config().get("wreck_drops", {})
	var drop_pool: Array = cfg.get(ship_role, ["alloys"])
	if drop_pool.is_empty():
		drop_pool = ["alloys"]

	var drop_count: int = randi_range(1, 2)
	for i in range(drop_count):
		var c_id: String = str(drop_pool[randi() % drop_pool.size()])
		var cargo := SpaceCargo.new()
		world_parent.add_child(cargo)
		var offset := Vector3(randf_range(-4.0, 4.0), randf_range(-3.0, 3.0), randf_range(-4.0, 4.0))
		var drift := offset.normalized() * randf_range(2.0, 6.0)
		cargo.setup(c_id, 1, "plate" if c_id == "alloys" else "canister", drift)
		cargo.global_position = global_position + offset


func _update_position(delta: float) -> void:
	var prev_pos: Vector3 = global_position

	# Calculate 3D orbital position around station
	var x: float = orbit_center.x + cos(orbit_angle) * orbit_radius
	var z: float = orbit_center.z + sin(orbit_angle) * orbit_radius
	var y: float = orbit_center.y + sin(_time_elapsed * altitude_bob_freq) * (orbit_radius * 0.22)

	global_position = Vector3(x, y, z)

	# Orient ship along direction of motion
	var motion_dir: Vector3 = (global_position - prev_pos).normalized() if delta > 0.0001 else Vector3(-sin(orbit_angle), 0, cos(orbit_angle))
	if motion_dir.length_squared() > 0.001:
		var target_basis: Basis = Basis.looking_at(motion_dir, Vector3.UP)
		# Invert Z because Godot forward is -Z
		target_basis = target_basis.scaled(Vector3(1, 1, 1))
		transform.basis = target_basis.orthonormalized()
