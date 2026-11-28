class_name LaserBolt
extends Node3D

## Visual 3D Laser Bolt projectile for Elite Reimagined.
## Spawns twin glowing high-velocity energy bolts that streak toward crosshairs.

@export var speed: float = 750.0
@export var lifetime: float = 1.2
@export var laser_color: Color = Color(1.0, 0.25, 0.25) # Default red pulse
@export var damage: float = 25.0

var direction: Vector3 = Vector3.FORWARD
var shooter: Node3D = null
var _elapsed: float = 0.0
var _mesh_instance: MeshInstance3D


func _ready() -> void:
	_create_bolt_mesh()


func setup(p_origin: Vector3, p_direction: Vector3, p_color: Color, p_speed: float = 750.0, p_shooter: Node3D = null) -> void:
	global_position = p_origin
	direction = p_direction.normalized()
	laser_color = p_color
	speed = p_speed
	shooter = p_shooter

	# Orient along flight direction
	if direction.length_squared() > 0.001:
		look_at(global_position + direction, Vector3.UP)


func _create_bolt_mesh() -> void:
	_mesh_instance = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.06
	cyl.bottom_radius = 0.06
	cyl.height = 5.0
	cyl.radial_segments = 6
	_mesh_instance.mesh = cyl

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = laser_color
	mat.emission_enabled = true
	mat.emission = laser_color
	mat.emission_energy_multiplier = 5.0
	_mesh_instance.material_override = mat

	# Align cylinder with forward direction (-Z)
	_mesh_instance.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	add_child(_mesh_instance)


func _process(delta: float) -> void:
	var move_step: Vector3 = direction * (speed * delta)
	var new_pos: Vector3 = global_position + move_step

	# Hit detection against targetable ships and mineable asteroids
	var targets: Array = []
	targets.append_array(get_tree().get_nodes_in_group("targetable_ships"))
	targets.append_array(get_tree().get_nodes_in_group("mineable_asteroids"))
	for t in targets:
		if not is_instance_valid(t) or t == shooter or not (t is Node3D):
			continue
		var n3d := t as Node3D
		var to_tgt: Vector3 = n3d.global_position - global_position
		# Check if target is close to path
		if to_tgt.length() <= 16.0 or (to_tgt.length() <= move_step.length() + 10.0 and to_tgt.dot(direction) > 0.0):
			if n3d.has_method("take_damage"):
				n3d.take_damage(damage, direction)
			var md: Node = get_node_or_null("/root/MusicDirector")
			if md and md.has_method("play_sfx"):
				md.play_sfx("shield_impact")
			queue_free()
			return

	global_position = new_pos
	_elapsed += delta

	# Fade out near end of life
	if _elapsed > (lifetime - 0.2):
		var fade: float = clampf((lifetime - _elapsed) / 0.2, 0.0, 1.0)
		if _mesh_instance != null and _mesh_instance.material_override is StandardMaterial3D:
			var mat: StandardMaterial3D = _mesh_instance.material_override as StandardMaterial3D
			mat.albedo_color.a = fade

	if _elapsed >= lifetime:
		queue_free()
