class_name VelocityStardust
extends Node3D

## Local velocity stardust particle system for Elite Reimagined.
## Simulates retro 1984 Elite 3D stardust streaming past the cockpit.
## Invariant: Desaturated cool grey (alpha <= 0.35), unshaded, zero bloom.
## Features:
## 1. Tapered needle cross-mesh with soft lateral alpha feathering (no grey rectangular bars).
## 2. Bright pinpoint leading dust speck with smooth trailing light decay.
## 3. Cockpit proximity fade to prevent particle clipping across camera lens.
## 4. Streak length and alpha dynamically scaled by forward velocity.

@export var particle_count: int = 380
@export var bounds_half_size: Vector3 = Vector3(28.0, 28.0, 28.0)
@export var base_color: Color = Color(0.72, 0.78, 0.88, 0.35)

var _multimesh_instance: MultiMeshInstance3D
var _shader_mat: ShaderMaterial = null
var _travel_offset: Vector3 = Vector3.ZERO
var _target_player: Node3D = null
var _flight_controller: FlightController = null

var is_warp_boosted: bool = false
var _warp_mult: float = 1.0


func set_warp_boost(enabled: bool) -> void:
	is_warp_boosted = enabled


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if OS.has_feature("web") and particle_count > 200:
		particle_count = 200
	_setup_particles()


func setup_tracking(player: Node3D, controller: FlightController) -> void:
	_target_player = player
	_flight_controller = controller


func _setup_particles() -> void:
	_multimesh_instance = MultiMeshInstance3D.new()
	_multimesh_instance.name = "StardustMultiMesh"
	_multimesh_instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_multimesh_instance)

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.instance_count = particle_count

	# Build ultra-fine tapered cross-quad needle mesh
	# Head is at z = +0.02, tail trails backward to z = -0.70
	# Width is 6mm (half_w = 0.003m)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half_w: float = 0.003
	var z_tail: float = -0.70
	var z_head: float = 0.02

	# Plane 1: Horizontal (X-Z)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(Vector3(-half_w, 0.0, z_tail))
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(Vector3(half_w, 0.0, z_tail))
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(Vector3(half_w, 0.0, z_head))

	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(Vector3(-half_w, 0.0, z_tail))
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(Vector3(half_w, 0.0, z_head))
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(Vector3(-half_w, 0.0, z_head))

	# Plane 2: Vertical (Y-Z)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(Vector3(0.0, -half_w, z_tail))
	st.set_uv(Vector2(1.0, 0.0))
	st.add_vertex(Vector3(0.0, half_w, z_tail))
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(Vector3(0.0, half_w, z_head))

	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(Vector3(0.0, -half_w, z_tail))
	st.set_uv(Vector2(1.0, 1.0))
	st.add_vertex(Vector3(0.0, half_w, z_head))
	st.set_uv(Vector2(0.0, 1.0))
	st.add_vertex(Vector3(0.0, -half_w, z_head))

	var needle_mesh: ArrayMesh = st.commit()

	# Custom stardust streak shader material
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = load("res://game/shaders/stardust_streak.gdshader")
	_shader_mat.set_shader_parameter("stardust_base_color", base_color)
	_shader_mat.set_shader_parameter("bounds_half", bounds_half_size)
	needle_mesh.surface_set_material(0, _shader_mat)

	mm.mesh = needle_mesh
	mm.custom_aabb = AABB(-bounds_half_size - Vector3.ONE * 25.0, bounds_half_size * 2.0 + Vector3.ONE * 50.0)
	_multimesh_instance.multimesh = mm

	# Initialize random positions within local bounding volume (stored once in INSTANCE_CUSTOM)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1984
	for i: int in range(particle_count):
		var p: Vector3 = Vector3(
			rng.randf_range(-bounds_half_size.x, bounds_half_size.x),
			rng.randf_range(-bounds_half_size.y, bounds_half_size.y),
			rng.randf_range(-bounds_half_size.z, bounds_half_size.z)
		)
		# Ensure initial spawn doesn't clip immediately inside cockpit bubble
		if p.length() < 3.0:
			p += Vector3(0.0, 0.0, 4.0)

		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(p.x, p.y, p.z, 1.0))


func _process(delta: float) -> void:
	if _flight_controller == null or _multimesh_instance == null or _shader_mat == null:
		return

	var speed: float = _flight_controller.speed
	var max_speed: float = _flight_controller.max_speed
	var speed_ratio: float = clampf(speed / maxf(max_speed, 1.0), 0.0, 1.0)

	# Fade stardust alpha based on velocity ratio (strictly <= 0.35 in normal space, up to 0.85 in warp)
	var active_alpha: float = 0.0
	if is_warp_boosted:
		_warp_mult = lerpf(_warp_mult, 32.0, 4.0 * delta)
		active_alpha = lerpf(active_alpha, 0.85, 4.0 * delta)
	else:
		_warp_mult = lerpf(_warp_mult, 1.0, 3.0 * delta)
		if speed_ratio > 0.005:
			active_alpha = lerpf(0.08, 0.35, speed_ratio)

	# Center stardust volume on player/camera position
	if _target_player != null and is_instance_valid(_target_player):
		global_position = _target_player.global_position

	# Relative particle velocity moves backward along ship +Z
	var forward_dir: Vector3 = -_flight_controller.transform.basis.z
	var effective_speed: float = maxf(speed, 22.0) if is_warp_boosted else speed
	var velocity_offset: Vector3 = -forward_dir * (effective_speed * _warp_mult * delta)

	_travel_offset += velocity_offset
	var span: Vector3 = bounds_half_size * 2.0
	_travel_offset = Vector3(
		fposmod(_travel_offset.x, span.x),
		fposmod(_travel_offset.y, span.y),
		fposmod(_travel_offset.z, span.z)
	)

	# Dynamic streak scale: 0.08 at crawl, up to 1.8 at full burn, up to 24.0 in warp
	var streak_scale: float = lerpf(0.08, 1.8, speed_ratio)
	if is_warp_boosted:
		streak_scale = lerpf(1.8, 24.0, clampf((_warp_mult - 1.0) / 30.0, 0.0, 1.0))

	var streak_basis: Basis = _flight_controller.transform.basis.scaled(Vector3(1.0, 1.0, streak_scale))
	var current_col: Color = Color(0.35, 0.85, 1.0) if is_warp_boosted else base_color

	_shader_mat.set_shader_parameter("travel_offset", _travel_offset)
	_shader_mat.set_shader_parameter("streak_basis", streak_basis)
	_shader_mat.set_shader_parameter("particle_color", Color(current_col.r, current_col.g, current_col.b, active_alpha))
