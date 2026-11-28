class_name GuidedMissile
extends Node3D

## Visual 3D Homing / Guided Missile for Elite Reimagined.
## Spawns the authentic 3D missile model with rocket flame exhaust and smoke trail.

@export var initial_speed: float = 35.0
@export var max_speed: float = 130.0
@export var acceleration: float = 45.0
@export var lifetime: float = 5.5

var current_speed: float = 35.0
var flight_direction: Vector3 = Vector3.FORWARD
var target_node: Node3D = null
var _elapsed: float = 0.0
var _flame_mesh: MeshInstance3D


func _ready() -> void:
	add_to_group("guided_missiles")
	current_speed = initial_speed
	_setup_visuals()


func detonate_ecm() -> void:
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("shield_impact")
	queue_free()


func take_damage(_amount: float, _from_dir: Vector3 = Vector3.ZERO) -> void:
	detonate_ecm()


func setup(p_origin: Vector3, p_direction: Vector3, p_initial_speed: float, p_target: Node3D = null) -> void:
	global_position = p_origin
	flight_direction = p_direction.normalized()
	current_speed = maxf(p_initial_speed + 15.0, initial_speed)
	target_node = p_target

	if flight_direction.length_squared() > 0.001:
		look_at(global_position + flight_direction, Vector3.UP)


func _setup_visuals() -> void:
	# 1. Load canonical 3D missile GLB
	var glb_path := "res://assets/ships/missile.glb"
	if ResourceLoader.exists(glb_path):
		var scn := load(glb_path) as PackedScene
		if scn:
			var model := scn.instantiate() as Node3D
			model.scale = Vector3(0.28, 0.28, 0.28)
			model.rotation_degrees = Vector3(0.0, 180.0, 0.0) # Orient forward
			for child in model.get_children():
				if child is MeshInstance3D and child.name.to_lower().contains("wireframe"):
					child.visible = false
			add_child(model)

	# 2. Glowing rocket thruster flame disc
	_flame_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.02
	cyl.bottom_radius = 0.18
	cyl.height = 1.2
	cyl.radial_segments = 6
	_flame_mesh.mesh = cyl

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.65, 0.15)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.5, 0.1)
	mat.emission_energy_multiplier = 8.0
	_flame_mesh.material_override = mat

	# Position exhaust flame behind missile
	_flame_mesh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_flame_mesh.position = Vector3(0.0, 0.0, 1.2)
	add_child(_flame_mesh)


func _process(delta: float) -> void:
	_elapsed += delta

	# Track target if assigned
	if target_node != null and is_instance_valid(target_node):
		var to_tgt: Vector3 = (target_node.global_position - global_position).normalized()
		flight_direction = flight_direction.slerp(to_tgt, 5.0 * delta).normalized()
		if flight_direction.length_squared() > 0.001:
			look_at(global_position + flight_direction, Vector3.UP)

		# Proximity detonation
		if global_position.distance_to(target_node.global_position) <= 12.0:
			if target_node.has_method("take_damage"):
				target_node.take_damage(120.0)
			var md: Node = get_node_or_null("/root/MusicDirector")
			if md and md.has_method("play_sfx"):
				md.play_sfx("hull_hit")
			queue_free()
			return

	# Accelerate forward
	current_speed = move_toward(current_speed, max_speed, acceleration * delta)
	global_position += flight_direction * (current_speed * delta)

	# Flicker rocket exhaust flame
	if _flame_mesh != null:
		var jitter: float = 1.0 + randf_range(-0.15, 0.15)
		_flame_mesh.scale = Vector3(jitter, jitter, 1.0 + randf_range(-0.25, 0.25))

	if _elapsed >= lifetime:
		queue_free()
