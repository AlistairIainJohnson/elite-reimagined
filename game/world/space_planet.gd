class_name SpacePlanet
extends Node3D

## 3D Procedural Planet with Multi-Layer Continents, Clouds, Rayleigh Atmosphere,
## Optional Planetary Rings, and Retro Wireframe Mode for Elite Reimagined.
## Drives the classic Altitude (ALT) status ladder gauge when in low planetary orbit.

const SURFACE_SHADER_PATH := "res://game/shaders/planet_surface.gdshader"
const CLOUD_SHADER_PATH := "res://game/shaders/planet_clouds.gdshader"
const ATMO_SHADER_PATH := "res://game/shaders/planet_atmosphere.gdshader"
const RING_SHADER_PATH := "res://game/shaders/planet_rings.gdshader"

@export var radius: float = 3200.0
@export var player_target: Node3D = null
@export var cockpit_hud: CockpitHUD = null
@export var sun_node: Node3D = null

var active_biome_id: String = "terrestrial_rich"
var planet_seed: float = 7.0
var has_rings: bool = false
var wireframe_mode: bool = false
var render_mode: int = UniverseStateNode.RenderMode.PBR

var _planet_mesh: MeshInstance3D
var _cloud_mesh: MeshInstance3D
var _atmo_mesh: MeshInstance3D
var _ring_mesh: MeshInstance3D
var _wireframe_mesh: MeshInstance3D
var _hlr_occluder_mesh: MeshInstance3D

var _surface_mat: ShaderMaterial
var _cloud_mat: ShaderMaterial
var _atmo_mat: ShaderMaterial
var _ring_mat: ShaderMaterial

var _cfg: Dictionary = {}
var _render_cfg: Dictionary = {}
var _cloud_offset: float = 0.0
var _surface_rot_speed: float = 0.008
var _cloud_rot_speed: float = 0.013


func _ready() -> void:
	add_to_group("celestial_bodies")
	_cfg = GameData.get_solar_system_config().get("planet", {})
	_render_cfg = _cfg.get("rendering", {})
	radius = float(_cfg.get("radius_meters", 3200.0))
	_surface_rot_speed = float(_render_cfg.get("surface_rotation_speed", 0.008))
	_cloud_rot_speed = float(_render_cfg.get("cloud_rotation_speed", 0.013))

	_setup_visuals()

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		render_mode = ustate.render_mode
		wireframe_mode = (render_mode != UniverseStateNode.RenderMode.PBR)
		configure_for_system(ustate.get_current_system())
	else:
		configure_for_system({})

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb != null:
		if eb.has_signal("render_mode_changed") and not eb.render_mode_changed.is_connected(_on_render_mode_changed):
			eb.render_mode_changed.connect(_on_render_mode_changed)
		elif eb.has_signal("wireframe_mode_toggled") and not eb.wireframe_mode_toggled.is_connected(_on_wireframe_mode_toggled):
			eb.wireframe_mode_toggled.connect(_on_wireframe_mode_toggled)

	_update_render_mode()


func _setup_visuals() -> void:
	var is_web: bool = OS.has_feature("web")
	var segs: int = 32 if is_web else int(_render_cfg.get("surface_radial_segments", 96))
	var rings: int = 16 if is_web else int(_render_cfg.get("surface_rings", 48))
	var cloud_ratio: float = float(_render_cfg.get("cloud_height_ratio", 1.022))
	var atmo_height: float = float(_cfg.get("atmosphere_height_meters", 450.0))

	# 1. Procedural Planetary Surface Sphere
	_planet_mesh = MeshInstance3D.new()
	_planet_mesh.name = "SurfaceMesh"
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = segs
	sphere.rings = rings
	_planet_mesh.mesh = sphere

	var surf_shader := load(SURFACE_SHADER_PATH) as Shader
	if surf_shader != null:
		_surface_mat = ShaderMaterial.new()
		_surface_mat.shader = surf_shader
		if is_web:
			_surface_mat.set_shader_parameter("fast_mode", true)
		_planet_mesh.material_override = _surface_mat
	add_child(_planet_mesh)

	# 2. Translucent Drifting Cloud Deck
	_cloud_mesh = MeshInstance3D.new()
	_cloud_mesh.name = "CloudMesh"
	var cloud_sphere := SphereMesh.new()
	cloud_sphere.radius = radius * cloud_ratio
	cloud_sphere.height = radius * cloud_ratio * 2.0
	cloud_sphere.radial_segments = maxi(48, int(segs * 0.75))
	cloud_sphere.rings = maxi(24, int(rings * 0.75))
	_cloud_mesh.mesh = cloud_sphere

	var cloud_shader := load(CLOUD_SHADER_PATH) as Shader
	if cloud_shader != null:
		_cloud_mat = ShaderMaterial.new()
		_cloud_mat.shader = cloud_shader
		_cloud_mat.render_priority = 1
		if is_web:
			_cloud_mat.set_shader_parameter("fast_mode", true)
		_cloud_mesh.material_override = _cloud_mat
	add_child(_cloud_mesh)

	# 3. Rayleigh Fresnel Atmosphere Limb
	_atmo_mesh = MeshInstance3D.new()
	_atmo_mesh.name = "AtmosphereMesh"
	var atmo_sphere := SphereMesh.new()
	atmo_sphere.radius = radius + atmo_height
	atmo_sphere.height = (radius + atmo_height) * 2.0
	atmo_sphere.radial_segments = maxi(48, int(segs * 0.75))
	atmo_sphere.rings = maxi(24, int(rings * 0.75))
	_atmo_mesh.mesh = atmo_sphere

	var atmo_shader := load(ATMO_SHADER_PATH) as Shader
	if atmo_shader != null:
		_atmo_mat = ShaderMaterial.new()
		_atmo_mat.shader = atmo_shader
		_atmo_mat.render_priority = 2
		_atmo_mat.set_shader_parameter("rim_power", float(_render_cfg.get("atmosphere_rim_power", 3.4)))
		_atmo_mat.set_shader_parameter("atmosphere_intensity", float(_render_cfg.get("atmosphere_intensity", 0.85)))
		_atmo_mesh.material_override = _atmo_mat
	add_child(_atmo_mesh)

	# 4. Optional Planetary Ring Disc
	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.name = "RingMesh"
	_ring_mesh.mesh = _build_ring_mesh(
		radius * float(_render_cfg.get("ring_inner_ratio", 1.38)),
		radius * float(_render_cfg.get("ring_outer_ratio", 2.05)),
		96
	)
	_ring_mesh.rotation_degrees = Vector3(14.0, 0.0, 22.0)
	var ring_shader := load(RING_SHADER_PATH) as Shader
	if ring_shader != null:
		_ring_mat = ShaderMaterial.new()
		_ring_mat.shader = ring_shader
		_ring_mat.render_priority = 1
		_ring_mat.set_shader_parameter("planet_radius", radius)
		_ring_mesh.material_override = _ring_mat
	_ring_mesh.visible = false
	add_child(_ring_mesh)

	# 5. Retro 1984 Vector Wireframe Sphere
	_wireframe_mesh = MeshInstance3D.new()
	_wireframe_mesh.name = "WireframeMesh"
	_wireframe_mesh.mesh = _build_wireframe_sphere(radius, 18, 12)
	var wf_mat := StandardMaterial3D.new()
	wf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wf_mat.albedo_color = Color("#00FF66")
	_wireframe_mesh.material_override = wf_mat
	_wireframe_mesh.visible = false
	add_child(_wireframe_mesh)

	# 6. Hidden-Line Removal Black Sphere Occluder (exact same polyhedron tessellation, inset 1.5%)
	_hlr_occluder_mesh = MeshInstance3D.new()
	_hlr_occluder_mesh.name = "HlrOccluderMesh"
	_hlr_occluder_mesh.mesh = _build_occluder_sphere(radius * 0.996, 18, 12)
	var occ_mat := StandardMaterial3D.new()
	occ_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	occ_mat.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
	occ_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_hlr_occluder_mesh.material_override = occ_mat
	_hlr_occluder_mesh.visible = false
	add_child(_hlr_occluder_mesh)


func _build_occluder_sphere(r: float, lon_segs: int, lat_segs: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	for lat_i in range(lat_segs + 1):
		var theta: float = (float(lat_i) / float(lat_segs)) * PI
		var y: float = cos(theta) * r
		var ring_r: float = sin(theta) * r
		for lon_i in range(lon_segs + 1):
			var phi: float = (float(lon_i) / float(lon_segs)) * TAU
			verts.append(Vector3(cos(phi) * ring_r, y, sin(phi) * ring_r))
	var stride: int = lon_segs + 1
	for lat_i in range(lat_segs):
		for lon_i in range(lon_segs):
			var a: int = lat_i * stride + lon_i
			var b: int = a + stride
			indices.append_array([a, a + 1, b, a + 1, b + 1, b])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_ring_mesh(inner_r: float, outer_r: float, segments: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	for i in range(segments + 1):
		var angle: float = (float(i) / float(segments)) * TAU
		var c: float = cos(angle)
		var s: float = sin(angle)
		verts.append(Vector3(c * inner_r, 0.0, s * inner_r))
		uvs.append(Vector2(0.0, float(i) / float(segments)))
		verts.append(Vector3(c * outer_r, 0.0, s * outer_r))
		uvs.append(Vector2(1.0, float(i) / float(segments)))

	for i in range(segments):
		var b: int = i * 2
		indices.append_array([b, b + 2, b + 1, b + 1, b + 2, b + 3])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_wireframe_sphere(r: float, lon_segs: int, lat_segs: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	for lat_i in range(1, lat_segs):
		var theta: float = (float(lat_i) / float(lat_segs)) * PI
		var y: float = cos(theta) * r
		var ring_r: float = sin(theta) * r
		for lon_i in range(lon_segs):
			var a0: float = (float(lon_i) / float(lon_segs)) * TAU
			var a1: float = (float(lon_i + 1) / float(lon_segs)) * TAU
			verts.append(Vector3(cos(a0) * ring_r, y, sin(a0) * ring_r))
			verts.append(Vector3(cos(a1) * ring_r, y, sin(a1) * ring_r))

	for lon_i in range(0, lon_segs, 2):
		var phi: float = (float(lon_i) / float(lon_segs)) * TAU
		var cx: float = cos(phi)
		var sz: float = sin(phi)
		for lat_i in range(lat_segs):
			var t0: float = (float(lat_i) / float(lat_segs)) * PI
			var t1: float = (float(lat_i + 1) / float(lat_segs)) * PI
			verts.append(Vector3(cx * sin(t0) * r, cos(t0) * r, sz * sin(t0) * r))
			verts.append(Vector3(cx * sin(t1) * r, cos(t1) * r, sz * sin(t1) * r))

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return mesh


func configure_for_system(sys_data: Dictionary) -> void:
	var econ_idx: int = clampi(int(sys_data.get("economy_index", 5)), 0, 7)
	var biome_map: Array = _cfg.get("economy_biome_map", [])
	if econ_idx < biome_map.size():
		active_biome_id = str(biome_map[econ_idx])
	else:
		active_biome_id = "terrestrial_rich"

	var seeds: Array = sys_data.get("seeds", [23114, 584, 46931])
	var s0: int = int(seeds[0]) if seeds.size() > 0 else 23114
	var s1: int = int(seeds[1]) if seeds.size() > 1 else 584
	var s2: int = int(seeds[2]) if seeds.size() > 2 else 46931
	planet_seed = float((s0 & 0xFF) * 1.13 + (s1 & 0xFF) * 0.37 + (s2 & 0xFF) * 0.71 + 1.0)

	var galaxy_idx: int = int(sys_data.get("galaxy", 0))
	var sys_idx: int = int(sys_data.get("index", 7))
	has_rings = not (galaxy_idx == 0 and sys_idx == 7) and (((s0 ^ s2) & 0x03) == 0)

	var biomes: Dictionary = _cfg.get("biomes", {})
	var b: Dictionary = biomes.get(active_biome_id, biomes.get("terrestrial_rich", {}))

	var pop_b: float = float(sys_data.get("population_billions", 2.5))
	var tech: int = int(sys_data.get("tech_level", 4))
	var base_city_scale: float = float(b.get("city_lights_scale", 1.0))
	var city_intensity: float = clampf((pop_b / 4.0 + float(tech) / 14.0) * 0.55 * base_city_scale, 0.0, 1.5)

	var col_deep := Color(str(b.get("color_deep_ocean", "#071E3D")))
	var col_shallow := Color(str(b.get("color_shallow_ocean", "#145374")))
	var col_land := Color(str(b.get("color_land", "#2B6A37")))
	var col_high := Color(str(b.get("color_highland", "#7D7844")))
	var col_mtn := Color(str(b.get("color_mountain", "#5B544B")))
	var col_ice := Color(str(b.get("color_ice", "#CFDCE6")))
	var col_atmo := Color(str(b.get("color_atmosphere", _cfg.get("color_atmosphere", "#42A8FF"))))
	var col_sunset := Color(str(b.get("color_sunset", "#E07838")))
	var col_clouds := Color(str(b.get("color_clouds", "#DCE4EC")))
	var col_ring := Color(str(b.get("color_ring", "#8F8577")))

	var sea_lvl: float = float(b.get("sea_level", 0.48))
	var cloud_cov: float = float(b.get("cloud_coverage", 0.46))
	var ice_cap: float = float(b.get("ice_cap_size", 0.22))

	if _surface_mat != null:
		_surface_mat.set_shader_parameter("planet_seed", planet_seed)
		_surface_mat.set_shader_parameter("sea_level", sea_lvl)
		_surface_mat.set_shader_parameter("ice_cap_size", ice_cap)
		_surface_mat.set_shader_parameter("cloud_coverage", cloud_cov)
		_surface_mat.set_shader_parameter("city_lights_intensity", city_intensity)
		_surface_mat.set_shader_parameter("color_deep_ocean", col_deep)
		_surface_mat.set_shader_parameter("color_shallow_ocean", col_shallow)
		_surface_mat.set_shader_parameter("color_land", col_land)
		_surface_mat.set_shader_parameter("color_highland", col_high)
		_surface_mat.set_shader_parameter("color_mountain", col_mtn)
		_surface_mat.set_shader_parameter("color_ice", col_ice)
		_surface_mat.set_shader_parameter("color_atmosphere", col_atmo)
		_surface_mat.set_shader_parameter("color_sunset", col_sunset)

	if _cloud_mat != null:
		_cloud_mat.set_shader_parameter("planet_seed", planet_seed)
		_cloud_mat.set_shader_parameter("cloud_coverage", cloud_cov)
		_cloud_mat.set_shader_parameter("color_clouds", col_clouds)
		_cloud_mat.set_shader_parameter("color_sunset", col_sunset)

	if _atmo_mat != null:
		_atmo_mat.set_shader_parameter("color_atmosphere", col_atmo)
		_atmo_mat.set_shader_parameter("color_sunset", col_sunset)

	if _ring_mat != null:
		_ring_mat.set_shader_parameter("planet_seed", planet_seed)
		_ring_mat.set_shader_parameter("color_ring", col_ring)

	_update_render_mode()


func _on_render_mode_changed(mode: int) -> void:
	render_mode = clampi(mode, UniverseStateNode.RenderMode.PBR, UniverseStateNode.RenderMode.HIDDEN_LINE)
	wireframe_mode = (render_mode != UniverseStateNode.RenderMode.PBR)
	_update_render_mode()


func _on_wireframe_mode_toggled(enabled: bool) -> void:
	_on_render_mode_changed(UniverseStateNode.RenderMode.WIREFRAME if enabled else UniverseStateNode.RenderMode.PBR)


func _update_render_mode() -> void:
	var is_pbr: bool = (render_mode == UniverseStateNode.RenderMode.PBR)
	var is_hlr: bool = (render_mode == UniverseStateNode.RenderMode.HIDDEN_LINE)
	if _planet_mesh != null:
		_planet_mesh.visible = is_pbr
	if _cloud_mesh != null:
		_cloud_mesh.visible = is_pbr
	if _atmo_mesh != null:
		_atmo_mesh.visible = is_pbr
	if _ring_mesh != null:
		_ring_mesh.visible = has_rings and is_pbr
	if _wireframe_mesh != null:
		_wireframe_mesh.visible = not is_pbr
	if _hlr_occluder_mesh != null:
		_hlr_occluder_mesh.visible = is_hlr


func _get_sun_direction() -> Vector3:
	if sun_node != null and is_instance_valid(sun_node):
		var to_sun: Vector3 = sun_node.global_position - global_position
		if to_sun.length_squared() > 0.01:
			return to_sun.normalized()
	return Vector3(0.45, 0.18, 0.87).normalized()


func _process(delta: float) -> void:
	if _planet_mesh != null:
		_planet_mesh.rotate_y(_surface_rot_speed * delta)
	if _wireframe_mesh != null:
		_wireframe_mesh.rotate_y(_surface_rot_speed * delta)
	if _hlr_occluder_mesh != null:
		_hlr_occluder_mesh.rotate_y(_surface_rot_speed * delta)
	if _cloud_mesh != null:
		_cloud_mesh.rotate_y(_cloud_rot_speed * delta)
	_cloud_offset += (_cloud_rot_speed - _surface_rot_speed) * delta

	var sun_dir: Vector3 = _get_sun_direction()
	if _surface_mat != null:
		_surface_mat.set_shader_parameter("sun_direction", sun_dir)
		_surface_mat.set_shader_parameter("cloud_offset", _cloud_offset)
	if _cloud_mat != null:
		_cloud_mat.set_shader_parameter("sun_direction", sun_dir)
	if _atmo_mat != null:
		_atmo_mat.set_shader_parameter("sun_direction", sun_dir)
	if _ring_mat != null and has_rings:
		_ring_mat.set_shader_parameter("sun_direction", sun_dir)
		_ring_mat.set_shader_parameter("planet_center", global_position)

	if player_target == null or not is_instance_valid(player_target):
		return

	var dist: float = global_position.distance_to(player_target.global_position)
	var surf_alt: float = dist - radius

	# Update HUD altitude gauge when within atmospheric vicinity (< 1200m above surface)
	if cockpit_hud != null and is_instance_valid(cockpit_hud):
		if surf_alt <= 1200.0 and surf_alt > 0.0:
			cockpit_hud.altitude_m = clampf(surf_alt / 1200.0, 0.0, 1.0)
		elif surf_alt > 1200.0:
			cockpit_hud.altitude_m = 0.0

	# Planetary collision / crust impact
	if surf_alt <= 15.0:
		if cockpit_hud != null and is_instance_valid(cockpit_hud):
			cockpit_hud.docking_banner = "WARNING: IMPACT WITH PLANETARY CRUST"
			cockpit_hud.docking_banner_color = Color("#FF4040")
		if player_target.has_method("take_damage"):
			player_target.take_damage(180.0)
