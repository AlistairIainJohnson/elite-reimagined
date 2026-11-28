class_name HyperspaceTunnel
extends Node3D

## 3D Hyperspace Warp Conduit Tunnel VFX for Elite Reimagined.
## Simulates relativistic witchspace conduit with streaming concentric energy rings,
## longitudinal warp filament cylinder, chromatic emission, and warning interdiction flicker.

@export var ring_count: int = 16
@export var tunnel_length: float = 420.0
@export var tunnel_radius: float = 26.0

var _rings: Array[MeshInstance3D] = []
var _vortex_cylinder: MeshInstance3D = null
var _is_active: bool = false
var _stream_speed: float = 140.0
var _pulse_phase: float = 0.0
var _mat_ring: StandardMaterial3D = null
var _mat_vortex: StandardMaterial3D = null
var _target_player: Node3D = null


func _ready() -> void:
	_setup_tunnel()
	visible = false


func setup_player(p_player: Node3D) -> void:
	_target_player = p_player


func _setup_tunnel() -> void:
	# 1. Ring Material (Luminous cyan-cobalt-violet glowing rings)
	_mat_ring = StandardMaterial3D.new()
	_mat_ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_ring.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_ring.albedo_color = Color(0.25, 0.88, 1.0, 0.85)
	_mat_ring.emission_enabled = true
	_mat_ring.emission = Color(0.12, 0.78, 1.0)
	_mat_ring.emission_energy_multiplier = 4.5

	# Torus Mesh for conduit rings
	var torus := TorusMesh.new()
	torus.inner_radius = tunnel_radius - 0.45
	torus.outer_radius = tunnel_radius + 0.45
	torus.rings = 24
	torus.ring_segments = 12

	for i in range(ring_count):
		var ring := MeshInstance3D.new()
		ring.mesh = torus
		ring.material_override = _mat_ring
		ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		add_child(ring)
		var z_dist: float = -float(i) * (tunnel_length / float(ring_count))
		ring.position = Vector3(0.0, 0.0, z_dist)
		_rings.append(ring)

	# 2. Longitudinal Warp Filament Cylinder
	_mat_vortex = StandardMaterial3D.new()
	_mat_vortex.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_vortex.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_vortex.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_vortex.albedo_color = Color(0.08, 0.35, 0.85, 0.16)

	var cyl := CylinderMesh.new()
	cyl.top_radius = tunnel_radius * 1.22
	cyl.bottom_radius = tunnel_radius * 1.22
	cyl.height = tunnel_length
	cyl.radial_segments = 24
	cyl.rings = 6

	_vortex_cylinder = MeshInstance3D.new()
	_vortex_cylinder.mesh = cyl
	_vortex_cylinder.material_override = _mat_vortex
	_vortex_cylinder.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_vortex_cylinder.position = Vector3(0.0, 0.0, -tunnel_length * 0.5)
	add_child(_vortex_cylinder)


func start_transit() -> void:
	_is_active = true
	visible = true
	_pulse_phase = 0.0
	set_warning_flicker(false)


func end_transit() -> void:
	_is_active = false
	visible = false


func set_warning_flicker(flicker: bool) -> void:
	if _mat_ring != null:
		if flicker:
			_mat_ring.emission = Color(1.0, 0.15, 0.35)
			_mat_ring.albedo_color = Color(1.0, 0.2, 0.3, 0.9)
			if _mat_vortex != null:
				_mat_vortex.albedo_color = Color(0.65, 0.08, 0.45, 0.35)
		else:
			_mat_ring.emission = Color(0.12, 0.78, 1.0)
			_mat_ring.albedo_color = Color(0.25, 0.88, 1.0, 0.85)
			if _mat_vortex != null:
				_mat_vortex.albedo_color = Color(0.08, 0.35, 0.85, 0.22)


func _process(delta: float) -> void:
	if not _is_active:
		return

	_pulse_phase += delta * 6.5

	# Align tunnel with player orientation and position
	if _target_player != null and is_instance_valid(_target_player):
		global_position = _target_player.global_position
		global_transform.basis = _target_player.global_transform.basis

	# Stream rings backward toward the camera along +Z to create rushing sensation
	for i in range(_rings.size()):
		var ring: MeshInstance3D = _rings[i]
		ring.position.z += _stream_speed * delta
		if ring.position.z > 15.0:
			ring.position.z -= tunnel_length

		# Pulsing scale and ripple
		var r_scale: float = 1.0 + sin(_pulse_phase + float(i) * 0.55) * 0.08
		ring.scale = Vector3(r_scale, r_scale, 1.0)
		ring.rotate_object_local(Vector3.UP, 0.40 * delta)

	if _vortex_cylinder != null:
		_vortex_cylinder.rotate_y(0.55 * delta)
