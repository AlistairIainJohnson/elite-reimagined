class_name SpaceSun
extends Node3D

## 3D Procedural Glowing Star with Boiling Photosphere, Limb Darkening, Sunspots,
## Camera-Facing Volumetric Radial Corona & Starlight Spikes, and Retro Wireframe Mode.
## Enables deep-space solar fuel scooping with Fuel Scoops, and drives the Cabin Temp (CT) gauge.

const SURFACE_SHADER_PATH := "res://game/shaders/sun_surface.gdshader"
const CORONA_SHADER_PATH := "res://game/shaders/sun_corona.gdshader"

@export var radius: float = 1600.0
@export var player_target: Node3D = null
@export var cockpit_hud: CockpitHUD = null

var active_spectral_class: String = "G_yellow"
var star_seed: float = 7.0
var wireframe_mode: bool = false
var render_mode: int = UniverseStateNode.RenderMode.PBR
var star_light_color: Color = Color("#FFF8E6")

var _sun_mesh: MeshInstance3D
var _corona_mesh: MeshInstance3D
var _wireframe_mesh: MeshInstance3D
var _hlr_occluder_mesh: MeshInstance3D
var _surface_mat: ShaderMaterial
var _corona_mat: ShaderMaterial

var _cfg: Dictionary = {}
var _render_cfg: Dictionary = {}
var _rot_speed: float = 0.015
var _chime_cooldown: float = 0.0
var supernova_mode: bool = false
var _supernova_pulse_t: float = 0.0


func _ready() -> void:
	add_to_group("celestial_bodies")
	_cfg = GameData.get_solar_system_config().get("sun", {})
	_render_cfg = _cfg.get("rendering", {})
	radius = float(_cfg.get("radius_meters", 1600.0))
	_rot_speed = float(_render_cfg.get("surface_rotation_speed", 0.015))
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
	var segs: int = 32 if is_web else int(_render_cfg.get("surface_radial_segments", 64))
	var rings: int = 16 if is_web else int(_render_cfg.get("surface_rings", 32))
	var corona_scale: float = float(_render_cfg.get("corona_scale", 3.4))
	var corona_intensity: float = float(_render_cfg.get("corona_intensity", 1.15))
	var turb_speed: float = float(_render_cfg.get("turbulence_speed", 0.14))
	var gran_scale: float = float(_render_cfg.get("granulation_scale", 6.5))
	var hdr_energy: float = float(_render_cfg.get("hdr_peak_energy", 2.4))

	# 1. Procedural Boiling Photosphere Sphere
	_sun_mesh = MeshInstance3D.new()
	_sun_mesh.name = "PhotosphereMesh"
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = segs
	sphere.rings = rings
	_sun_mesh.mesh = sphere

	var surf_shader := load(SURFACE_SHADER_PATH) as Shader
	if surf_shader != null:
		_surface_mat = ShaderMaterial.new()
		_surface_mat.shader = surf_shader
		_surface_mat.set_shader_parameter("granulation_scale", gran_scale)
		_surface_mat.set_shader_parameter("turbulence_speed", turb_speed)
		_surface_mat.set_shader_parameter("hdr_peak_energy", hdr_energy)
		if is_web:
			_surface_mat.set_shader_parameter("fast_mode", true)
		_sun_mesh.material_override = _surface_mat
	add_child(_sun_mesh)

	# 2. Seamless Camera-Facing Volumetric Radial Corona Quad
	_corona_mesh = MeshInstance3D.new()
	_corona_mesh.name = "CoronaMesh"
	var quad := QuadMesh.new()
	quad.size = Vector2(radius * corona_scale * 2.0, radius * corona_scale * 2.0)
	_corona_mesh.mesh = quad

	var corona_shader := load(CORONA_SHADER_PATH) as Shader
	if corona_shader != null:
		_corona_mat = ShaderMaterial.new()
		_corona_mat.shader = corona_shader
		_corona_mat.render_priority = 2
		_corona_mat.set_shader_parameter("sun_radius", radius)
		_corona_mat.set_shader_parameter("corona_scale", corona_scale)
		_corona_mat.set_shader_parameter("corona_intensity", corona_intensity)
		_corona_mat.set_shader_parameter("turbulence_speed", turb_speed)
		if is_web:
			_corona_mat.set_shader_parameter("fast_mode", true)
		_corona_mesh.material_override = _corona_mat
	add_child(_corona_mesh)

	# 3. Retro 1984 Golden Vector Wireframe Sphere
	_wireframe_mesh = MeshInstance3D.new()
	_wireframe_mesh.name = "WireframeMesh"
	_wireframe_mesh.mesh = _build_wireframe_sphere(radius, 16, 10)
	var wf_mat := StandardMaterial3D.new()
	wf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wf_mat.albedo_color = Color("#FFD030")
	_wireframe_mesh.material_override = wf_mat
	_wireframe_mesh.visible = false
	add_child(_wireframe_mesh)

	# 4. Hidden-Line Removal Black Sphere Occluder (exact same polyhedron tessellation, inset 1.5%)
	_hlr_occluder_mesh = MeshInstance3D.new()
	_hlr_occluder_mesh.name = "HlrOccluderMesh"
	_hlr_occluder_mesh.mesh = _build_occluder_sphere(radius * 0.996, 16, 10)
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
	var seeds: Array = sys_data.get("seeds", [44344, 5276, 5405])
	var s0: int = int(seeds[0]) if seeds.size() > 0 else 44344
	var s1: int = int(seeds[1]) if seeds.size() > 1 else 5276
	var s2: int = int(seeds[2]) if seeds.size() > 2 else 5405
	star_seed = float((s0 & 0xFF) * 0.91 + (s1 & 0xFF) * 0.43 + (s2 & 0xFF) * 0.67 + 1.0)

	var galaxy_idx: int = int(sys_data.get("galaxy", 0))
	var sys_idx: int = int(sys_data.get("index", 7))
	var spectral_order: Array = _cfg.get("spectral_order", ["G_yellow"])
	var spectral_classes: Dictionary = _cfg.get("spectral_classes", {})

	if galaxy_idx == 0 and sys_idx == 7:
		active_spectral_class = "G_yellow"
	elif not spectral_order.is_empty():
		var class_idx: int = ((s0 ^ s1 ^ (s2 >> 4)) & 0xFF) % spectral_order.size()
		active_spectral_class = str(spectral_order[class_idx])
	else:
		active_spectral_class = "G_yellow"

	var sc: Dictionary = spectral_classes.get(active_spectral_class, spectral_classes.get("G_yellow", {}))
	var col_core := Color(str(sc.get("color_core", "#FFFDF2")))
	var col_mid := Color(str(sc.get("color_mid", "#FFBC36")))
	var col_dark := Color(str(sc.get("color_dark", "#B83406")))
	var col_corona := Color(str(sc.get("color_corona", "#FF9624")))
	star_light_color = Color(str(sc.get("light_color", "#FFF8E6")))

	if _surface_mat != null:
		_surface_mat.set_shader_parameter("color_core", col_core)
		_surface_mat.set_shader_parameter("color_mid", col_mid)
		_surface_mat.set_shader_parameter("color_dark", col_dark)
		_surface_mat.set_shader_parameter("star_seed", star_seed)
		_surface_mat.set_shader_parameter("granulation_scale", float(_render_cfg.get("granulation_scale", 6.5)))
		_surface_mat.set_shader_parameter("turbulence_speed", float(_render_cfg.get("turbulence_speed", 0.14)))
		_surface_mat.set_shader_parameter("hdr_peak_energy", float(_render_cfg.get("hdr_peak_energy", 2.4)))

	if _corona_mat != null:
		_corona_mat.set_shader_parameter("color_core", col_core)
		_corona_mat.set_shader_parameter("color_corona", col_corona)
		_corona_mat.set_shader_parameter("sun_radius", radius)
		_corona_mat.set_shader_parameter("corona_scale", float(_render_cfg.get("corona_scale", 3.4)))
		_corona_mat.set_shader_parameter("corona_intensity", float(_render_cfg.get("corona_intensity", 1.15)))
		_corona_mat.set_shader_parameter("turbulence_speed", float(_render_cfg.get("turbulence_speed", 0.14)))
		_corona_mat.set_shader_parameter("star_seed", star_seed)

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
	if _sun_mesh != null:
		_sun_mesh.visible = is_pbr
	if _corona_mesh != null:
		_corona_mesh.visible = is_pbr
	if _wireframe_mesh != null:
		_wireframe_mesh.visible = not is_pbr
	if _hlr_occluder_mesh != null:
		_hlr_occluder_mesh.visible = is_hlr


func _process(delta: float) -> void:
	if _sun_mesh != null:
		_sun_mesh.rotate_y(_rot_speed * delta)
	if _wireframe_mesh != null:
		_wireframe_mesh.rotate_y(_rot_speed * delta)
	if _hlr_occluder_mesh != null:
		_hlr_occluder_mesh.rotate_y(_rot_speed * delta)

	if player_target == null or not is_instance_valid(player_target):
		return

	if _chime_cooldown > 0.0:
		_chime_cooldown -= delta

	var dist: float = global_position.distance_to(player_target.global_position)
	var surf_dist: float = maxf(0.0, dist - radius)

	var heat_start: float = float(_cfg.get("heat_start_distance", 6500.0))
	var crit_dist: float = float(_cfg.get("critical_heat_distance", 2200.0))
	var scoop_min: float = float(_cfg.get("scoop_min_heat", 0.45))
	var scoop_max: float = float(_cfg.get("scoop_max_heat", 0.92))
	var scoop_rate: float = float(_cfg.get("fuel_scoop_rate_ly_per_sec", 0.50))
	var overheat_dmg: float = float(_cfg.get("overheat_damage_per_sec", 28.0))

	# Calculate normalized Cabin Temperature (CT: 0.15 ambient to 1.0 critical)
	var heat: float = 0.15
	if surf_dist <= heat_start:
		var t: float = clampf(1.0 - (surf_dist - crit_dist) / (heat_start - crit_dist), 0.0, 1.0)
		heat = lerpf(0.15, 1.0, t)

	if supernova_mode:
		_supernova_pulse_t += delta * 2.5
		heat = maxf(heat, 0.55 + 0.15 * sin(_supernova_pulse_t))
		if _surface_mat != null:
			_surface_mat.set_shader_parameter("hdr_peak_energy", 3.5 + 1.2 * sin(_supernova_pulse_t))

	if cockpit_hud != null and is_instance_valid(cockpit_hud):
		cockpit_hud.cabin_temp = heat

	# Fuel Scooping & Thermal Damage Logic
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null and ustate.trumble_count > 0:
		var purge_th: float = float(GameData.get_trumble_rules().get("purge_cabin_temp_threshold", 0.85))
		if heat >= purge_th:
			ustate.trumble_count = 0
			var eb_tr: Node = get_node_or_null("/root/EventBus")
			if eb_tr and eb_tr.has_signal("trumbles_changed"):
				eb_tr.trumbles_changed.emit(0)
			if cockpit_hud != null:
				cockpit_hud.show_alert_banner("CABIN THERMAL PURGE: TRUMBLES ERADICATED!", Color("#00FF58"), 3.0)
	var has_scoops: bool = bool(ustate.equipment.get("fuel_scoops", false)) if ustate != null else false

	if heat >= scoop_min and heat <= scoop_max:
		if has_scoops and ustate != null:
			if ustate.fuel_light_years < ustate.max_fuel_light_years:
				ustate.fuel_light_years = minf(ustate.max_fuel_light_years, ustate.fuel_light_years + scoop_rate * delta)
				if cockpit_hud != null:
					cockpit_hud.docking_banner = "SOLAR CORONA SKIMMING: SCOOPING FUEL (%.1f / 7.0 LY)" % ustate.fuel_light_years
					cockpit_hud.docking_banner_color = Color("#40D8FF")
				if _chime_cooldown <= 0.0:
					_chime_cooldown = 1.2
					var md: Node = get_node_or_null("/root/MusicDirector")
					if md and md.has_method("play_sfx"):
						md.play_sfx("docking_chime")
			else:
				if cockpit_hud != null and cockpit_hud.docking_banner.begins_with("SOLAR CORONA"):
					cockpit_hud.docking_banner = "SOLAR CORONA: FUEL TANKS FULL (7.0 LY)"
					cockpit_hud.docking_banner_color = Color("#00FF58")
		else:
			if cockpit_hud != null and not has_scoops:
				cockpit_hud.docking_banner = "CABIN HEATING UP (NO FUEL SCOOPS TO HARVEST PLASMA)"
				cockpit_hud.docking_banner_color = Color("#FFD030")

	elif heat > scoop_max:
		# Critical thermal limit reached!
		if cockpit_hud != null:
			cockpit_hud.docking_banner = "CRITICAL CABIN TEMPERATURE! PULL AWAY FROM SUN!"
			cockpit_hud.docking_banner_color = Color("#FF4040")
		if player_target.has_method("take_damage"):
			player_target.take_damage(overheat_dmg * delta)
