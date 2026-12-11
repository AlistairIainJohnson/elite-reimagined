class_name LaserBolt
extends Node3D

## Visual 3D Laser Bolt projectile for Elite Reimagined.
## Spawns twin glowing high-velocity energy bolts that streak toward crosshairs.

@export var speed: float = 750.0
@export var lifetime: float = 1.2
@export var laser_color: Color = Color(1.0, 0.25, 0.25) # Default red pulse
@export var damage: float = 25.0
@export var can_mine_asteroids: bool = false

static var _shared_bolt_mesh: CylinderMesh = null
static var _mat_cache: Dictionary = {}

var direction: Vector3 = Vector3.FORWARD
var shooter: Node3D = null
var _elapsed: float = 0.0
var _mesh_instance: MeshInstance3D


func _ready() -> void:
	add_to_group("laser_bolts")
	_create_bolt_mesh()


func setup(p_origin: Vector3, p_direction: Vector3, p_color: Color, p_speed: float = 750.0, p_shooter: Node3D = null, p_damage: float = 25.0, p_can_mine: bool = false) -> void:
	global_position = p_origin
	direction = p_direction.normalized()
	laser_color = p_color
	speed = p_speed
	shooter = p_shooter
	damage = p_damage
	can_mine_asteroids = p_can_mine

	# Orient along flight direction
	if direction.length_squared() > 0.001:
		look_at(global_position + direction, Vector3.UP)


static func _get_bolt_mesh() -> CylinderMesh:
	if _shared_bolt_mesh == null:
		_shared_bolt_mesh = CylinderMesh.new()
		_shared_bolt_mesh.top_radius = 0.06
		_shared_bolt_mesh.bottom_radius = 0.06
		_shared_bolt_mesh.height = 5.0
		_shared_bolt_mesh.radial_segments = 6
	return _shared_bolt_mesh


static func _get_bolt_material(col: Color) -> StandardMaterial3D:
	var key: int = col.to_rgba32()
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 5.0
	_mat_cache[key] = mat
	return mat


func _create_bolt_mesh() -> void:
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.mesh = _get_bolt_mesh()
	_mesh_instance.material_override = _get_bolt_material(laser_color)

	# Align cylinder with forward direction (-Z)
	_mesh_instance.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	add_child(_mesh_instance)


func _check_target_list(targets: Array, step_len: float) -> bool:
	var max_step_sq: float = (step_len + 10.0) * (step_len + 10.0)
	for t in targets:
		if not is_instance_valid(t) or t == shooter or not (t is Node3D):
			continue
		var n3d := t as Node3D
		var to_tgt: Vector3 = n3d.global_position - global_position
		var dist_sq: float = to_tgt.length_squared()
		if dist_sq <= 256.0 or (dist_sq <= max_step_sq and to_tgt.dot(direction) > 0.0):
			if n3d is SpaceAsteroid and (n3d as SpaceAsteroid).asteroid_size == "asteroid" and not can_mine_asteroids:
				if is_instance_valid(shooter) and shooter is PlayerShip:
					var ps := shooter as PlayerShip
					if ps.cockpit_hud != null:
						ps.cockpit_hud.show_alert_banner("MINING LASER OR MISSILE REQUIRED TO CRACK ASTEROID", Color("#FFD030"), 2.0)
				var md_deflect: Node = get_node_or_null("/root/MusicDirector")
				if md_deflect and md_deflect.has_method("play_sfx"):
					md_deflect.play_sfx("shield_impact")
				queue_free()
				return true
			if n3d is AIShip:
				(n3d as AIShip).take_damage(damage, direction, shooter)
			elif n3d.has_method("take_damage"):
				n3d.take_damage(damage, direction)
			var md: Node = get_node_or_null("/root/MusicDirector")
			if md and md.has_method("play_sfx"):
				md.play_sfx("shield_impact")
			queue_free()
			return true
	return false


func _process(delta: float) -> void:
	var move_step: Vector3 = direction * (speed * delta)
	var new_pos: Vector3 = global_position + move_step
	var step_len: float = move_step.length()

	# Hit detection against targetable ships and mineable asteroids
	var tree := get_tree()
	if _check_target_list(tree.get_nodes_in_group("targetable_ships"), step_len):
		return
	if _check_target_list(tree.get_nodes_in_group("mineable_asteroids"), step_len):
		return

	# Check hits against space stations (triggers hostile station state & police scramble)
	if is_instance_valid(shooter) and shooter is PlayerShip:
		for st in tree.get_nodes_in_group("space_stations"):
			if st != null and is_instance_valid(st) and (st is Node3D):
				if global_position.distance_squared_to((st as Node3D).global_position) <= 3025.0:
					for sdc in tree.get_nodes_in_group("station_docking_controllers"):
						if sdc != null and sdc.has_method("set_station_hostile"):
							sdc.set_station_hostile(true)
					var md_st: Node = get_node_or_null("/root/MusicDirector")
					if md_st and md_st.has_method("play_sfx"):
						md_st.play_sfx("alert_klaxon")
					queue_free()
					return

	global_position = new_pos
	_elapsed += delta

	# Taper scale near end of life (preserves shared material without mutating alpha)
	if _elapsed > (lifetime - 0.2):
		var fade: float = clampf((lifetime - _elapsed) / 0.2, 0.05, 1.0)
		if _mesh_instance != null:
			_mesh_instance.scale = Vector3(fade, fade, 1.0)

	if _elapsed >= lifetime:
		queue_free()
