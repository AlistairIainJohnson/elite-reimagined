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
var shooter: Node3D = null
var is_hostile: bool = false
var wireframe_mode: bool = false
var _elapsed: float = 0.0
var _ecm_checked: bool = false
var _ship_visual: ShipVisual = null
var _flame_mesh: MeshInstance3D


func _ready() -> void:
	add_to_group("guided_missiles")
	current_speed = initial_speed
	_setup_visuals()
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var initial_mode: int = ustate.render_mode if ustate != null else UniverseStateNode.RenderMode.PBR
	wireframe_mode = (initial_mode != UniverseStateNode.RenderMode.PBR)
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb != null:
		if eb.has_signal("render_mode_changed") and not eb.render_mode_changed.is_connected(_on_render_mode_changed):
			eb.render_mode_changed.connect(_on_render_mode_changed)
		elif eb.has_signal("wireframe_mode_toggled") and not eb.wireframe_mode_toggled.is_connected(_on_wireframe_mode_toggled):
			eb.wireframe_mode_toggled.connect(_on_wireframe_mode_toggled)
	_on_render_mode_changed(initial_mode)


func _on_render_mode_changed(mode: int) -> void:
	wireframe_mode = (mode != UniverseStateNode.RenderMode.PBR)
	if _ship_visual != null and is_instance_valid(_ship_visual):
		_ship_visual.set_render_mode(mode)
	if _flame_mesh != null and is_instance_valid(_flame_mesh):
		_flame_mesh.visible = (mode == UniverseStateNode.RenderMode.PBR)


func _on_wireframe_mode_toggled(enabled: bool) -> void:
	_on_render_mode_changed(UniverseStateNode.RenderMode.WIREFRAME if enabled else UniverseStateNode.RenderMode.PBR)


func detonate_ecm() -> void:
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("shield_impact")
	queue_free()


func take_damage(_amount: float, _from_dir: Vector3 = Vector3.ZERO) -> void:
	detonate_ecm()


func setup(p_origin: Vector3, p_direction: Vector3, p_initial_speed: float, p_target: Node3D = null, p_shooter: Node3D = null, p_hostile: bool = false) -> void:
	global_position = p_origin
	flight_direction = p_direction.normalized()
	current_speed = maxf(p_initial_speed + 15.0, initial_speed)
	target_node = p_target
	shooter = p_shooter
	is_hostile = p_hostile

	if flight_direction.length_squared() > 0.001:
		look_at(global_position + flight_direction, Vector3.UP)


func _setup_visuals() -> void:
	# 1. Load canonical 3D missile ShipVisual (PBR + Wireframe support)
	_ship_visual = ShipVisual.new()
	_ship_visual.name = "MissileVisual"
	_ship_visual.ship_id = "missile"
	_ship_visual.scale = Vector3(0.28, 0.28, 0.28)
	_ship_visual.rotation_degrees = Vector3(0.0, 180.0, 0.0) # Orient forward
	add_child(_ship_visual)

	# 2. Glowing rocket thruster flame disc (PBR mode only)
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

		# Enemy ECM check when closing within 350m of an ECM-equipped AI target
		var dist_to_tgt: float = global_position.distance_to(target_node.global_position)
		if not _ecm_checked and dist_to_tgt <= 350.0 and target_node.has_method("try_ecm_countermeasure"):
			_ecm_checked = true
			if bool(target_node.try_ecm_countermeasure(self)):
				return

		# Proximity detonation
		if dist_to_tgt <= 12.0:
			if target_node.has_method("take_damage"):
				target_node.take_damage(120.0, flight_direction)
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
