class_name FlightSandbox
extends Node3D

## Flight Sandbox Scene for Elite Reimagined.
## Demonstrates orthonormal 6DOF flight, floating origin rebasing at 2,500m,
## figure-ground starscape shader with 360° galaxies and nebulae, and authentic opaque Cockpit HUD.

@onready var player: PlayerShip = $PlayerShip
@onready var floating_origin: FloatingOrigin = $FloatingOrigin
@onready var stardust: VelocityStardust = $VelocityStardust
@onready var cockpit_hud: CockpitHUD = $CockpitCanvas/CockpitHUD
@onready var coriolis: ShipVisual = $CoriolisStation
@onready var origin_label: Label = $DiagHUD/Margin/TopBox/OriginLabel

var docking_controller: StationDockingController
var traffic_manager: TrafficManager
var nav_chart: InflightNavChart = null
var nav_buoy: Node3D = null
var _nav_buoy_pbr: Node3D = null
var _nav_buoy_wireframe: MeshInstance3D = null
var sun: SpaceSun = null
var planet: SpacePlanet = null
var settings_menu: SettingsMenu = null

var launch_sequence_active: bool = false
var _launch_clearance_timer: float = 0.0

enum HyperspaceState { IDLE, CHARGING, TRANSIT }
var hyperspace_state: HyperspaceState = HyperspaceState.IDLE
var hyperspace_timer: float = 0.0
var hyperspace_dist: float = 4.1
var hyperspace_target_name: String = "DISO"
var hyperspace_will_misjump: bool = false
var hyperspace_tunnel: HyperspaceTunnel = null

var is_in_witchspace: bool = false
var _thargoid_ships: Array[AIShip] = []
var active_mission_target: AIShip = null
var _exploration_site_marker: Node3D = null
var _exploration_site_completed: bool = false
var _witchspace_sky_orig_ambient: Color = Color(0.18, 0.22, 0.28, 1.0)
var _witchspace_sky_orig_energy: float = 0.2
var _wireframe_banner_timer: float = 0.0
var _origin_label_timer: float = 0.0


func _ready() -> void:
	var env_ship := OS.get_environment("ELITE_PLAYER_SHIP")
	if env_ship != "" and player != null:
		player.set_ship_id(env_ship)

	var env_speed := OS.get_environment("ELITE_FLIGHT_SPEED")
	if env_speed != "" and player != null and player.controller != null:
		player.controller.speed = env_speed.to_float()

	if player != null:
		floating_origin.set_target_player(player)
		stardust.setup_tracking(player, player.controller)
		if cockpit_hud != null:
			cockpit_hud.setup_player(player)
			player.cockpit_hud = cockpit_hud
			if env_ship != "":
				cockpit_hud.apply_ship_config(env_ship)
			if coriolis != null:
				cockpit_hud.target_pos_world = coriolis.global_position

		var env_view := OS.get_environment("ELITE_FLIGHT_VIEW")
		if env_view == "right":
			player.set_view(FlightController.CockpitView.RIGHT)
		elif env_view == "rear":
			player.set_view(FlightController.CockpitView.REAR)
		elif env_view == "left":
			player.set_view(FlightController.CockpitView.LEFT)
		elif env_view == "galaxy":
			player.rotation_degrees = Vector3(22.0, -38.0, 0.0)

	# Wire Docking Controller and AI Traffic Manager
	var ustate_init: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var init_sys: Dictionary = ustate_init.get_current_system() if ustate_init != null else {}
	if coriolis != null and player != null:
		coriolis.add_to_group("space_stations")
		var st_name: String = _configure_station_for_system(init_sys)
		docking_controller = StationDockingController.new()
		docking_controller.name = "StationDockingController"
		add_child(docking_controller)
		docking_controller.setup(coriolis, player)

		traffic_manager = TrafficManager.new()
		traffic_manager.name = "TrafficManager"
		traffic_manager.station_display_name = st_name
		add_child(traffic_manager)
		traffic_manager.setup(coriolis, cockpit_hud, player)

	# Spawn Witchspace Navigation Buoy outside station perimeter
	_spawn_nav_buoy()

	# Spawn Mineable Asteroid Field
	_spawn_asteroid_field()

	# Spawn Celestial Bodies (Sun, Planet) & Initialize Space Compass Targets
	_spawn_celestial_bodies()
	_check_and_spawn_mission_encounter()
	_check_and_spawn_exploration_site()

	if OS.get_environment("ELITE_FLIGHT_VIEW") == "planet" and player != null and planet != null:
		var look_dir: Vector3 = (planet.global_position - player.global_position).normalized()
		player.controller.transform.basis = Basis.looking_at(look_dir, Vector3.UP).orthonormalized()
		player.global_transform = player.controller.transform
	elif OS.get_environment("ELITE_FLIGHT_VIEW") == "sun" and player != null and sun != null:
		var look_sun: Vector3 = (sun.global_position - player.global_position).normalized()
		player.controller.transform.basis = Basis.looking_at(look_sun, Vector3.UP).orthonormalized()
		player.global_transform = player.controller.transform

	# Initialize 3D Hyperspace Warp Conduit Tunnel
	hyperspace_tunnel = HyperspaceTunnel.new()
	hyperspace_tunnel.name = "HyperspaceTunnel"
	add_child(hyperspace_tunnel)
	if player != null:
		hyperspace_tunnel.setup_player(player)

	# Check for Station Launch Sequence
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var skip_launch := OS.get_environment("ELITE_SKIP_LAUNCH") == "1"
	if ustate != null and ustate.is_launching_from_station and not skip_launch and coriolis != null and player != null:
		_initiate_launch_sequence()

	# Start flight with Cruise music movement
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("switch_state"):
		md.switch_state("cruise", false)

	var env_node: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if env_node != null and env_node.environment != null:
		env_node.environment = env_node.environment.duplicate()
		if OS.has_feature("web"):
			env_node.environment.glow_enabled = false
			if env_node.environment.sky != null and env_node.environment.sky.sky_material is ShaderMaterial:
				(env_node.environment.sky.sky_material as ShaderMaterial).set_shader_parameter("fast_mode", true)
			if DisplayServer.screen_get_scale() > 1.25:
				get_viewport().scaling_3d_scale = 0.75

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		if eb.has_signal("ship_destroyed") and not eb.ship_destroyed.is_connected(_on_ship_destroyed):
			eb.ship_destroyed.connect(_on_ship_destroyed)
		if eb.has_signal("rank_promoted") and not eb.rank_promoted.is_connected(_on_rank_promoted):
			eb.rank_promoted.connect(_on_rank_promoted)
		if eb.has_signal("wireframe_mode_toggled") and not eb.wireframe_mode_toggled.is_connected(_apply_starscape_visibility):
			eb.wireframe_mode_toggled.connect(_apply_starscape_visibility)

	_apply_starscape_visibility(ustate.classic_wireframe_mode if ustate != null else false)

	KeybindingsManager.ensure_initialized()
	settings_menu = preload("res://game/ui/settings_menu.tscn").instantiate() as SettingsMenu
	settings_menu.visible = false
	settings_menu.closed.connect(_on_settings_menu_closed)
	var c_canvas: Node = get_node_or_null("CockpitCanvas")
	if c_canvas:
		c_canvas.add_child(settings_menu)
	else:
		add_child(settings_menu)

	nav_chart = InflightNavChart.new()
	nav_chart.name = "InflightNavChart"
	add_child(nav_chart)
	nav_chart.visibility_toggled.connect(_on_nav_chart_visibility_toggled)
	nav_chart.target_system_changed.connect(_on_nav_target_selected)
	nav_chart.hyperspace_requested.connect(_trigger_hyperspace_jump)

	if OS.get_environment("ELITE_FLIGHT_NAV_CHART") == "1":
		nav_chart.open_chart(0)

	if OS.get_environment("ELITE_FORCE_WIREFRAME") == "1":
		_toggle_wireframe_mode()

	if OS.get_environment("ELITE_FORCE_WITCHSPACE") == "1":
		_trigger_witchspace_ambush()
	elif OS.get_environment("ELITE_FORCE_HYPERSPACE_TRANSIT") == "1":
		hyperspace_state = HyperspaceState.TRANSIT
		hyperspace_timer = 4.0
		if hyperspace_tunnel != null:
			hyperspace_tunnel.start_transit()
		if stardust != null:
			stardust.set_warp_boost(true)
		if cockpit_hud != null:
			cockpit_hud.docking_banner = "WITCHSPACE CONDUIT: TRANSIT TO DISO (4.1 LY)"
			cockpit_hud.docking_banner_color = Color("#00E5FF")
		if coriolis != null: coriolis.visible = false
		if sun != null: sun.visible = false
		if planet != null: planet.visible = false
		if nav_buoy != null: nav_buoy.visible = false
		var ast_f: Node = get_node_or_null("AsteroidField")
		if ast_f != null: ast_f.visible = false


func _initiate_launch_sequence() -> void:
	launch_sequence_active = true
	var slot_xf: Transform3D = coriolis.get_docking_slot_global_transform()
	var slot_outward: Vector3 = -slot_xf.basis.z.normalized()

	# Interior Station Docking Bay Fill Lighting
	var bay_light := OmniLight3D.new()
	bay_light.name = "StationBayLight"
	bay_light.light_color = Color(0.9, 0.95, 1.0)
	bay_light.light_energy = 3.5
	bay_light.omni_range = 60.0
	bay_light.position = slot_xf.origin - (slot_outward * 15.0)
	add_child(bay_light)

	# Spawn player inside the illuminated docking bay tunnel
	var tunnel_start: Vector3 = slot_xf.origin - (slot_outward * 22.0)
	player.controller.transform.origin = tunnel_start
	player.global_position = tunnel_start
	player.controller.speed = 18.0
	player.controller.target_speed = 18.0
	player.controls_locked = true
	# Align orientation with station frame
	player.controller.transform.basis = Basis(slot_xf.basis.x, slot_xf.basis.y, slot_xf.basis.z).orthonormalized()

	if cockpit_hud != null:
		cockpit_hud.docking_banner = "AUTOMATED LAUNCH SEQUENCE IN PROGRESS"
		cockpit_hud.docking_banner_color = Color("#00FF58")

	# Play pleasant departure chime
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("docking_chime")


func _spawn_nav_buoy() -> void:
	nav_buoy = Node3D.new()
	nav_buoy.name = "WitchspaceNavBuoy"
	nav_buoy.position = Vector3(380.0, 110.0, -650.0)
	add_child(nav_buoy)

	# 1. Modern PBR Visuals (Amber cylinder + glowing cyan crown)
	_nav_buoy_pbr = Node3D.new()
	_nav_buoy_pbr.name = "PBRVisual"
	nav_buoy.add_child(_nav_buoy_pbr)

	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.0
	cyl.bottom_radius = 2.4
	cyl.height = 7.0
	cyl.radial_segments = 8
	mi.mesh = cyl

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.65, 0.12) # High visibility navigation amber
	mat.metallic = 0.85
	mat.roughness = 0.30
	mi.material_override = mat
	_nav_buoy_pbr.add_child(mi)

	# Beacon light crown
	var crown := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	crown.mesh = sphere
	var crown_mat := StandardMaterial3D.new()
	crown_mat.albedo_color = Color(0.2, 0.9, 1.0)
	crown_mat.emission_enabled = true
	crown_mat.emission = Color(0.2, 0.9, 1.0)
	crown_mat.emission_energy_multiplier = 6.0
	crown.material_override = crown_mat
	crown.position = Vector3(0.0, 4.2, 0.0)
	_nav_buoy_pbr.add_child(crown)

	# 2. Retro 1984 Wireframe Visual
	_nav_buoy_wireframe = MeshInstance3D.new()
	_nav_buoy_wireframe.name = "WireframeVisual"
	_nav_buoy_wireframe.mesh = _build_nav_buoy_wireframe_mesh()
	var wf_mat := StandardMaterial3D.new()
	wf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wf_mat.albedo_color = Color("#00FFCC")
	_nav_buoy_wireframe.material_override = wf_mat
	_nav_buoy_wireframe.visible = false
	nav_buoy.add_child(_nav_buoy_wireframe)


func _build_nav_buoy_wireframe_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var top_r: float = 2.0
	var bot_r: float = 2.4
	var half_h: float = 3.5
	var segs: int = 8

	# Octagonal body frustum (top ring, bottom ring, vertical ribs)
	for i in range(segs):
		var a0: float = (float(i) / float(segs)) * TAU
		var a1: float = (float(i + 1) / float(segs)) * TAU
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		verts.append(Vector3(c0 * top_r, half_h, s0 * top_r))
		verts.append(Vector3(c1 * top_r, half_h, s1 * top_r))
		verts.append(Vector3(c0 * bot_r, -half_h, s0 * bot_r))
		verts.append(Vector3(c1 * bot_r, -half_h, s1 * bot_r))
		verts.append(Vector3(c0 * top_r, half_h, s0 * top_r))
		verts.append(Vector3(c0 * bot_r, -half_h, s0 * bot_r))

	# Octahedral beacon crown at (0, 4.2, 0)
	var center := Vector3(0.0, 4.2, 0.0)
	var r_c: float = 1.0
	var top_pt: Vector3 = center + Vector3(0.0, r_c, 0.0)
	var bot_pt: Vector3 = center + Vector3(0.0, -r_c, 0.0)
	var eq: Array[Vector3] = [
		center + Vector3(r_c, 0.0, 0.0),
		center + Vector3(0.0, 0.0, r_c),
		center + Vector3(-r_c, 0.0, 0.0),
		center + Vector3(0.0, 0.0, -r_c)
	]
	for i in range(4):
		var cur_v: Vector3 = eq[i]
		var next_v: Vector3 = eq[(i + 1) % 4]
		verts.append(cur_v)
		verts.append(next_v)
		verts.append(cur_v)
		verts.append(top_pt)
		verts.append(cur_v)
		verts.append(bot_pt)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return mesh


func _configure_station_for_system(sys_data: Dictionary) -> String:
	var jcfg: Dictionary = GameData.get_solar_system_config().get("in_system_jump", {})
	var dodo_tl: int = int(jcfg.get("dodo_min_tech_level", 9))
	var tl: int = int(sys_data.get("tech_level", 4))
	var use_dodo: bool = (tl >= dodo_tl)
	var target_id: String = "dodo" if use_dodo else "coriolis"
	if coriolis != null and is_instance_valid(coriolis):
		coriolis.load_ship(target_id)
	return "DODECAHEDRON STATION" if use_dodo else "CORIOLIS STATION"


func _spawn_asteroid_field() -> void:
	var old_field: Node = get_node_or_null("AsteroidField")
	if old_field != null:
		old_field.queue_free()

	var asteroid_cluster := Node3D.new()
	asteroid_cluster.name = "AsteroidField"
	add_child(asteroid_cluster)

	# 6 asteroids and boulders scattered 700m to 1400m from station approach
	var spawn_points: Array[Vector3] = [
		Vector3(-550.0, 80.0, -450.0),
		Vector3(-720.0, -120.0, -600.0),
		Vector3(620.0, 90.0, -500.0),
		Vector3(780.0, -60.0, -750.0),
		Vector3(-400.0, 160.0, -850.0),
		Vector3(500.0, -140.0, -920.0)
	]

	for i in range(spawn_points.size()):
		var pt: Vector3 = spawn_points[i]
		var ast := SpaceAsteroid.new()
		asteroid_cluster.add_child(ast)
		var size_id: String = "asteroid" if i % 2 == 0 else "boulder"
		ast.setup(size_id, pt, Vector3(randf_range(-0.4, 0.4), randf_range(-0.3, 0.3), randf_range(-0.4, 0.4)))

	# Deterministic Rock Hermit outpost in asteroid field (anarchy/frontier or seed match)
	var ustate_rh: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var cur_sys_rh: Dictionary = ustate_rh.get_current_system() if ustate_rh != null else {}
	var seeds_rh: Array = cur_sys_rh.get("seeds", [0])
	var s0_rh: int = int(seeds_rh[0]) if seeds_rh.size() > 0 else 0
	var gov_rh: int = int(cur_sys_rh.get("government_index", 3))
	if gov_rh <= 1 or ((s0_rh & 0x03) == 0):
		var hermit := ShipVisual.new()
		hermit.name = "RockHermitOutpost"
		hermit.add_to_group("rock_hermits")
		asteroid_cluster.add_child(hermit)
		hermit.load_ship("rock_hermit")
		hermit.position = Vector3(-680.0, 40.0, -720.0)



func _spawn_celestial_bodies() -> void:
	var cfg: Dictionary = GameData.get_solar_system_config()

	# 1. System Sun
	var sun_cfg: Dictionary = cfg.get("sun", {})
	sun = SpaceSun.new()
	sun.name = "SpaceSun"
	var sun_p: Array = sun_cfg.get("position", [0.0, -1200.0, 7800.0])
	sun.position = Vector3(float(sun_p[0]), float(sun_p[1]), float(sun_p[2]))
	sun.player_target = player
	sun.cockpit_hud = cockpit_hud
	add_child(sun)

	# 2. Planet (linked to System Sun for realistic day/night terminator)
	var planet_cfg: Dictionary = cfg.get("planet", {})
	planet = SpacePlanet.new()
	planet.name = "SpacePlanet"
	var planet_p: Array = planet_cfg.get("position", [-4800.0, 650.0, -5500.0])
	planet.position = Vector3(float(planet_p[0]), float(planet_p[1]), float(planet_p[2]))
	planet.player_target = player
	planet.cockpit_hud = cockpit_hud
	planet.sun_node = sun
	add_child(planet)

	# Update HUD Compass Targets with actual node references
	var ustate_cur: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var sys_name: String = "LAVE"
	var station_lbl: String = "CORIOLIS STATION"
	if ustate_cur != null:
		var cur_sys: Dictionary = ustate_cur.get_current_system()
		sys_name = str(cur_sys.get("name", "LAVE")).to_upper()
		station_lbl = _configure_station_for_system(cur_sys)
		_sync_sun_lighting(cur_sys)
	else:
		_sync_sun_lighting({})
	if cockpit_hud != null:
		cockpit_hud.compass_targets = [
			{"name": station_lbl, "pos": coriolis.global_position if coriolis else Vector3(0, 40, -950), "id": "station", "tag": "STN"},
			{"name": "PLANET %s" % sys_name, "pos": planet.global_position, "id": "planet", "tag": "PLN"},
			{"name": "SYSTEM SUN", "pos": sun.global_position, "id": "sun", "tag": "SUN"},
			{"name": "WITCHSPACE BUOY", "pos": nav_buoy.global_position if nav_buoy else Vector3(380, 110, -650), "id": "buoy", "tag": "BUY"}
		]
		var hermits := get_tree().get_nodes_in_group("rock_hermits")
		if not hermits.is_empty() and hermits[0] is Node3D:
			cockpit_hud.compass_targets.append({"name": "ROCK HERMIT", "pos": (hermits[0] as Node3D).global_position, "id": "hermit", "tag": "HRM"})


func _sync_sun_lighting(sys_data: Dictionary) -> void:
	if sun == null or not is_instance_valid(sun):
		return
	sun.configure_for_system(sys_data)
	var ustate_sn: UniverseStateNode = get_node_or_null("/root/UniverseState")
	sun.supernova_mode = (ustate_sn != null and ustate_sn.supernova_active_system == ustate_sn.current_system_index)
	var sun_light := get_node_or_null("SunLight") as DirectionalLight3D
	if sun_light != null:
		sun_light.light_color = sun.star_light_color
		var to_origin: Vector3 = -sun.global_position
		if to_origin.length_squared() > 0.01:
			var dir: Vector3 = to_origin.normalized()
			var up_ref := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
			sun_light.global_transform.basis = Basis.looking_at(dir, up_ref).orthonormalized()


func _check_and_spawn_mission_encounter() -> AIShip:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate == null or player == null:
		return null
	var cur_sys: Dictionary = ustate.get_current_system()
	var active_m: Dictionary = MissionManager.should_spawn_mission_target(str(cur_sys.get("name", "")), ustate)
	if active_m.is_empty():
		return null
	if str(active_m.get("target_system_hint", "")).to_upper() == "WITCHSPACE":
		return null
	if active_mission_target != null and is_instance_valid(active_mission_target):
		return active_mission_target

	var target_ship_id: String = str(active_m.get("target_ship_id", "constrictor"))
	var target_ship := AIShip.new()
	target_ship.name = "MissionTarget_%s" % target_ship_id.capitalize()
	target_ship.ship_id = target_ship_id
	target_ship.ship_role = "pirate"
	var bp: ShipBlueprint = ShipCatalog.get_ship(target_ship_id)
	target_ship.hull_strength = float(bp.max_energy) if bp != null else 255.0
	target_ship.cruise_speed = 46.0
	target_ship.scanner_color = Color("#FF20FF")
	add_child(target_ship)
	var fwd: Vector3 = -player.global_transform.basis.z
	target_ship.global_position = player.global_position + fwd * 450.0 + Vector3(80.0, 25.0, 0.0)
	target_ship.engage_target(player)
	active_mission_target = target_ship
	if cockpit_hud != null and is_instance_valid(cockpit_hud):
		cockpit_hud.show_alert_banner("MISSION TARGET DETECTED: %s" % target_ship_id.to_upper(), Color("#FF40FF"), 4.0)
	return target_ship


func _check_and_spawn_exploration_site() -> void:
	if _exploration_site_marker != null and is_instance_valid(_exploration_site_marker):
		_exploration_site_marker.queue_free()
		_exploration_site_marker = null
	_exploration_site_completed = false

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate == null or player == null or ustate.active_exploration_lead.is_empty():
		return
	var lead: Dictionary = ustate.active_exploration_lead
	if int(lead.get("target_system_index", -1)) != ustate.current_system_index:
		return

	var site_pos: Vector3 = player.global_position + Vector3(320.0, 45.0, -580.0)
	_exploration_site_marker = Node3D.new()
	_exploration_site_marker.name = "ExplorationSite"
	add_child(_exploration_site_marker)
	_exploration_site_marker.global_position = site_pos

	var salvage_list: Array = lead.get("salvage_commodities", ["alloys", "luxuries", "gold"])
	for i in range(3):
		var c_id: String = str(salvage_list[i % salvage_list.size()])
		var cargo := SpaceCargo.new()
		add_child(cargo)
		var off := Vector3(cos(float(i) * 2.1) * 28.0, sin(float(i) * 1.7) * 14.0, sin(float(i) * 2.1) * 28.0)
		cargo.setup(c_id, 1, "plate" if c_id == "alloys" else "canister", Vector3(randf_range(-1.5, 1.5), randf_range(-1.0, 1.0), randf_range(-1.5, 1.5)))
		cargo.global_position = site_pos + off

	if bool(lead.get("spawn_pirate_guard", false)):
		var guard := AIShip.new()
		guard.name = "Cache_Lookout"
		guard.ship_id = "sidewinder"
		guard.ship_role = "pirate"
		guard.hull_strength = 60.0
		guard.scanner_color = Color("#FF4040")
		add_child(guard)
		guard.global_position = site_pos + Vector3(60.0, 20.0, -40.0)
		if traffic_manager != null:
			traffic_manager.ai_ships.append(guard)

	if cockpit_hud != null and is_instance_valid(cockpit_hud):
		var found_exp: bool = false
		for t in cockpit_hud.compass_targets:
			if str(t.get("code", "")) == "EXP":
				t["pos"] = site_pos
				t["name"] = str(lead.get("title", "EXPLORATION SITE")).to_upper()
				found_exp = true
				break
		if not found_exp:
			cockpit_hud.compass_targets.append({
				"code": "EXP",
				"name": str(lead.get("title", "EXPLORATION SITE")).to_upper(),
				"pos": site_pos
			})
		cockpit_hud.show_alert_banner("EXPLORATION SIGNAL DETECTED [EXP]: %s" % str(lead.get("title", "DISCOVERY")).to_upper(), Color("#00FF58"), 4.5)


func _on_ship_destroyed(destroyed_ship_id: String, bounty_cr: float) -> void:
	if cockpit_hud != null and is_instance_valid(cockpit_hud):
		var s_label: String = destroyed_ship_id.replace("_", " ").to_upper()
		if bounty_cr > 0.0:
			cockpit_hud.show_alert_banner("%s DESTROYED: +%.1f CR BOUNTY" % [s_label, bounty_cr], Color("#00FF58"), 2.5)
		else:
			cockpit_hud.show_alert_banner("%s DESTROYED" % s_label, Color("#FFD030"), 2.0)

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		var active_m: Dictionary = MissionManager.get_active_mission(ustate)
		if not active_m.is_empty():
			var m_hint: String = str(active_m.get("target_system_hint", "")).to_upper()
			var m_ship: String = str(active_m.get("target_ship_id", ""))
			if m_hint != "WITCHSPACE" and m_ship == destroyed_ship_id:
				var completed_m: Dictionary = MissionManager.complete_mission(str(active_m["id"]), ustate)
				active_mission_target = null
				if not completed_m.is_empty() and cockpit_hud != null and is_instance_valid(cockpit_hud):
					var m_title: String = str(completed_m.get("title", "MISSION")).to_upper()
					var reward_cr: float = float(completed_m.get("reward_credits", 0.0))
					cockpit_hud.show_alert_banner("MISSION COMPLETE: %s (+%.0f CR)" % [m_title, reward_cr], Color("#FFD030"), 5.0)


func _on_rank_promoted(new_rank: String) -> void:
	if cockpit_hud != null and is_instance_valid(cockpit_hud):
		cockpit_hud.show_alert_banner("RIGHT ON, COMMANDER! RANK: %s" % new_rank.to_upper(), Color("#00E5FF"), 4.0)


func _on_nav_chart_visibility_toggled(is_open: bool) -> void:
	if player != null and is_instance_valid(player):
		player.ui_input_blocked = is_open
	if is_open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_nav_target_selected(sys_data: Dictionary) -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate == null or cockpit_hud == null:
		return
	var cur_sys: Dictionary = ustate.get_current_system()
	var dist_ly: float = GalaxyGenerator.calculate_distance_ly(
		cur_sys.get("coordinates", Vector2i.ZERO),
		sys_data.get("coordinates", Vector2i.ZERO)
	)
	var tgt_name: String = str(sys_data.get("name", "UNKNOWN")).to_upper()
	var banner_col: Color = Color("#00FF58") if dist_ly <= ustate.fuel_light_years else Color("#FFD030")
	cockpit_hud.show_alert_banner("HYPERSPACE TARGET: %s (%.1f LY)" % [tgt_name, dist_ly], banner_col, 2.5)
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("docking_chime")


func _on_settings_menu_closed() -> void:
	if player != null and (cockpit_hud == null or not cockpit_hud.is_destroyed):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		player.controls_locked = false


func _unhandled_input(event: InputEvent) -> void:
	if settings_menu != null and settings_menu.visible:
		return

	if cockpit_hud != null and cockpit_hud.is_destroyed:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_R:
				var ustate_r: UniverseStateNode = get_node_or_null("/root/UniverseState")
				if ustate_r != null:
					if SaveManager.has_save("autosave"):
						SaveManager.load_game("autosave", ustate_r)
					else:
						ustate_r.reset_to_default_commander()
					ustate_r.is_launching_from_station = true
				get_tree().change_scene_to_file("res://game/station/station_ui.tscn")
				return
			elif event.physical_keycode == KEY_ESCAPE:
				get_tree().change_scene_to_file("res://game/ui/title_shell.tscn")
				return

	# In-Flight Settings Menu Toggle ('F1' or 'ESC' when nav chart closed)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F1 or (event.physical_keycode == KEY_ESCAPE and (nav_chart == null or not nav_chart.is_open())):
			if settings_menu != null:
				settings_menu.show_menu()
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				if player != null:
					player.controls_locked = true
				get_viewport().set_input_as_handled()
				return

	# In-Flight Navigation Charts ('5' / 'N' / F6 = Short-Range, '6' / F7 = Galactic)
	if nav_chart != null and nav_chart.is_open():
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_ESCAPE:
				nav_chart.close_chart()
				get_viewport().set_input_as_handled()
				return
			if not nav_chart.is_search_focused():
				if event.physical_keycode in [KEY_5, KEY_F6, KEY_N]:
					nav_chart.toggle_chart(0)
					return
				elif event.physical_keycode in [KEY_6, KEY_F7]:
					nav_chart.toggle_chart(1)
					return
				elif event.physical_keycode in [KEY_1, KEY_2, KEY_3, KEY_4] and player != null:
					nav_chart.close_chart()
					var views := [
						FlightController.CockpitView.FRONT,
						FlightController.CockpitView.REAR,
						FlightController.CockpitView.LEFT,
						FlightController.CockpitView.RIGHT
					]
					player.set_view(views[event.physical_keycode - KEY_1])
					return
				elif event.physical_keycode == KEY_H:
					nav_chart.close_chart()
					_trigger_hyperspace_jump()
					return
		return
	elif event is InputEventKey and event.pressed and not event.echo and nav_chart != null:
		if event.physical_keycode in [KEY_5, KEY_F6, KEY_N]:
			nav_chart.open_chart(0)
			return
		elif event.physical_keycode in [KEY_6, KEY_F7]:
			nav_chart.open_chart(1)
			return

	# In-System Jump Drive (in_system_jump / 'J' key — blocked by mass-lock)
	if (InputMap.has_action("in_system_jump") and event.is_action_pressed("in_system_jump")) or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_J):
		trigger_in_system_jump()

	# Hyperspace Jump Key ('H' / hyperspace_jump)
	elif (InputMap.has_action("hyperspace_jump") and event.is_action_pressed("hyperspace_jump")) or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_H):
		_trigger_hyperspace_jump()

	# Space Compass Mode Cycle Key ('\' or 'U')
	elif (InputMap.has_action("cycle_compass") and event.is_action_pressed("cycle_compass")) or (event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_BACKSLASH or event.physical_keycode == KEY_U)):
		if cockpit_hud != null:
			cockpit_hud.cycle_compass_target()

	# Retro Wireframe Mode Toggle ('V' or 'O')
	elif (event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_V or event.physical_keycode == KEY_O)) or (InputMap.has_action("toggle_wireframe") and event.is_action_pressed("toggle_wireframe")):
		_toggle_wireframe_mode()

	# Witchspace Interdiction Ambush Test Trigger ('K')
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_K:
		_trigger_witchspace_ambush()

	# Galactic Hyperdrive Jump ('G')
	elif (InputMap.has_action("galactic_jump") and event.is_action_pressed("galactic_jump")) or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_G):
		_trigger_galactic_jump()


func _trigger_galactic_jump() -> void:
	if hyperspace_state != HyperspaceState.IDLE or launch_sequence_active or is_in_witchspace:
		return
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate == null:
		return
	if not ustate.execute_galactic_jump():
		if cockpit_hud != null:
			cockpit_hud.show_alert_banner("NO GALACTIC HYPERDRIVE INSTALLED", Color("#FFD030"), 2.0)
		return

	var dest_sys: Dictionary = ustate.get_current_system()
	var dest_name: String = str(dest_sys.get("name", "TIBEDIED")).to_upper()
	var st_lbl: String = _configure_station_for_system(dest_sys)
	if docking_controller != null:
		docking_controller.set_station_hostile(false)
	if traffic_manager != null:
		traffic_manager.station_display_name = st_lbl
		traffic_manager.respawn_for_system(dest_sys)
	_spawn_asteroid_field()
	if planet != null:
		planet.configure_for_system(dest_sys)
	_sync_sun_lighting(dest_sys)
	if nav_chart != null and nav_chart.is_open():
		nav_chart.refresh()
	if cockpit_hud != null:
		cockpit_hud.trigger_warp_flash(Color(0.95, 0.85, 1.0))
		if cockpit_hud.compass_targets.size() > 1:
			cockpit_hud.compass_targets[0]["name"] = st_lbl
			cockpit_hud.compass_targets[1]["name"] = "PLANET %s" % dest_name
		cockpit_hud.show_alert_banner("GALACTIC HYPERDRIVE: ENTERED GALAXY %d (%s)" % [ustate.current_galaxy, dest_name], Color("#00E5FF"), 4.0)
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("hyperspace_exit")


func trigger_in_system_jump() -> Dictionary:
	if hyperspace_state != HyperspaceState.IDLE or launch_sequence_active or is_in_witchspace or player == null:
		return {"ok": false, "blocker": "UNAVAILABLE"}

	var jcfg: Dictionary = GameData.get_solar_system_config().get("in_system_jump", {})
	var jump_dist: float = float(jcfg.get("jump_distance_meters", 1200.0))
	var ship_ml: float = float(jcfg.get("ship_mass_lock_meters", 1200.0))
	var station_ml: float = float(jcfg.get("station_mass_lock_meters", 1800.0))
	var sun_buf: float = float(jcfg.get("sun_mass_lock_buffer_meters", 2500.0))
	var planet_buf: float = float(jcfg.get("planet_mass_lock_buffer_meters", 1200.0))

	var p_pos: Vector3 = player.global_position
	var blocker: String = ""

	for node in get_tree().get_nodes_in_group("targetable_ships"):
		if node is AIShip and is_instance_valid(node) and not node.is_queued_for_deletion():
			if p_pos.distance_to((node as AIShip).global_position) <= ship_ml:
				blocker = (node as AIShip).name.replace("_", " ").to_upper()
				break

	if blocker.is_empty() and coriolis != null and is_instance_valid(coriolis):
		if p_pos.distance_to(coriolis.global_position) <= station_ml:
			blocker = "SPACE STATION"

	if blocker.is_empty() and sun != null and is_instance_valid(sun):
		if p_pos.distance_to(sun.global_position) - sun.radius <= sun_buf:
			blocker = "SYSTEM SUN"

	if blocker.is_empty() and planet != null and is_instance_valid(planet):
		if p_pos.distance_to(planet.global_position) - planet.radius <= planet_buf:
			blocker = "PLANET"

	if not blocker.is_empty():
		if cockpit_hud != null:
			cockpit_hud.show_alert_banner("JUMP DRIVE MASS-LOCKED: %s NEARBY" % blocker, Color("#FFD030"), 2.0)
		return {"ok": false, "blocker": blocker}

	var fwd: Vector3 = -player.global_transform.basis.z
	if player.controller != null:
		player.controller.transform.origin += fwd * jump_dist
		player.global_transform = player.controller.transform
	else:
		player.global_position += fwd * jump_dist

	if cockpit_hud != null:
		cockpit_hud.trigger_warp_flash(Color(0.75, 0.92, 1.0))
		cockpit_hud.show_alert_banner("IN-SYSTEM JUMP: +%.1f KM" % (jump_dist / 1000.0), Color("#40D8FF"), 2.0)
	var md_j: Node = get_node_or_null("/root/MusicDirector")
	if md_j and md_j.has_method("play_sfx"):
		md_j.play_sfx("docking_chime")

	# Rare deep-space pirate ambush upon in-system jump
	var rare_cfg: Dictionary = GameData.get_tactical_combat_config().get("rare_encounters", {})
	var ambush_chance: float = float(rare_cfg.get("deep_space_ambush_chance", 0.45))
	if traffic_manager != null and randf() < ambush_chance:
		var ustate_j: UniverseStateNode = get_node_or_null("/root/UniverseState")
		var gov: int = int(ustate_j.get_current_system().get("government_index", 3)) if ustate_j != null else 3
		var spawned: int = traffic_manager.spawn_deep_space_ambush(player.global_position, player, gov)
		if spawned > 0 and cockpit_hud != null:
			cockpit_hud.show_alert_banner("MASS-LOCK ALERT: %d PIRATE VESSELS DETECTED!" % spawned, Color("#FF4040"), 3.0)
	return {"ok": true, "blocker": ""}


func _trigger_hyperspace_jump() -> void:
	if hyperspace_state != HyperspaceState.IDLE or launch_sequence_active or is_in_witchspace:
		return

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate == null:
		return

	var cur_sys: Dictionary = ustate.get_current_system()
	var tgt_sys: Dictionary = ustate.get_system_by_index(ustate.target_system_index)
	hyperspace_target_name = tgt_sys.get("name", "DISO")

	var cur_coords: Vector2i = cur_sys.get("coordinates", Vector2i.ZERO)
	var tgt_coords: Vector2i = tgt_sys.get("coordinates", Vector2i.ZERO)
	hyperspace_dist = GalaxyGenerator.calculate_distance_ly(cur_coords, tgt_coords)
	if hyperspace_dist <= 0.05:
		if cockpit_hud != null:
			cockpit_hud.show_alert_banner("SELECT A DIFFERENT TARGET SYSTEM ON GALACTIC CHART", Color("#FFD030"), 2.5)
		return

	if ustate.fuel_light_years < hyperspace_dist:
		if cockpit_hud != null:
			cockpit_hud.docking_banner = "HYPERDRIVE: INSUFFICIENT FUEL (NEED %.1f LY)" % hyperspace_dist
			cockpit_hud.docking_banner_color = Color("#FF4040")
		return

	# Roll for Witchspace Misjump or Mission 2 Interdiction
	var wcfg: Dictionary = GameData.get_solar_system_config().get("witchspace", {})
	var misjump_chance: float = float(wcfg.get("misjump_chance", 0.05))
	hyperspace_will_misjump = MissionManager.check_witchspace_interdiction(ustate) or (randf() < misjump_chance) or (OS.get_environment("ELITE_FORCE_WITCHSPACE") == "1")

	# Phase A: CHARGING (Warp Spool-up & Resonant Sound)
	var trans_cfg: Dictionary = GameData.get_solar_system_config().get("transition", {})
	var countdown_dur: float = float(trans_cfg.get("countdown_duration_sec", 5.0))
	hyperspace_state = HyperspaceState.CHARGING
	hyperspace_timer = countdown_dur

	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("hyperspace_charge")


func _toggle_wireframe_mode() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate == null:
		return
	var new_mode: int = ustate.cycle_render_mode()

	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("docking_chime")

	if cockpit_hud != null:
		cockpit_hud.docking_banner = "RENDER MODE: " + ustate.get_render_mode_label()
		if new_mode == UniverseStateNode.RenderMode.WIREFRAME:
			cockpit_hud.docking_banner_color = Color("#00FF66")
		elif new_mode == UniverseStateNode.RenderMode.HIDDEN_LINE:
			cockpit_hud.docking_banner_color = Color("#FFD030")
		else:
			cockpit_hud.docking_banner_color = Color("#40D8FF")
		_wireframe_banner_timer = 2.5


func _apply_starscape_visibility(wireframe_enabled: bool) -> void:
	if _nav_buoy_pbr != null and is_instance_valid(_nav_buoy_pbr):
		_nav_buoy_pbr.visible = not wireframe_enabled
	if _nav_buoy_wireframe != null and is_instance_valid(_nav_buoy_wireframe):
		_nav_buoy_wireframe.visible = wireframe_enabled
	var env_node: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if env_node == null or env_node.environment == null:
		return
	if wireframe_enabled:
		env_node.environment.background_mode = Environment.BG_COLOR
		env_node.environment.background_color = Color(0.0, 0.0, 0.0, 1.0)
	else:
		env_node.environment.background_mode = Environment.BG_SKY


func _process(delta: float) -> void:
	# Rotate Coriolis station slowly around its roll axis
	if coriolis != null and is_instance_valid(coriolis):
		coriolis.rotate_z(0.10 * delta)

	# Rotate Nav Buoy
	if nav_buoy != null and is_instance_valid(nav_buoy):
		nav_buoy.rotate_y(0.25 * delta)

	# Update active space compass target coordinate
	if not is_in_witchspace and cockpit_hud != null and is_instance_valid(cockpit_hud):
		if cockpit_hud.compass_target_index == 0 and coriolis != null and is_instance_valid(coriolis):
			cockpit_hud.target_pos_world = coriolis.global_position
		elif cockpit_hud.compass_target_index < cockpit_hud.compass_targets.size():
			cockpit_hud.target_pos_world = cockpit_hud.compass_targets[cockpit_hud.compass_target_index].get("pos", Vector3.ZERO)

	# Handle Launch Sequence (100% automated glide out of docking bay)
	if launch_sequence_active and coriolis != null and player != null:
		var slot_xf: Transform3D = coriolis.get_docking_slot_global_transform()
		var slot_outward: Vector3 = -slot_xf.basis.z.normalized()

		player.controller.speed = 22.0
		player.controller.target_speed = 22.0
		player.controller.transform.origin += slot_outward * (player.controller.speed * delta)
		player.controller.transform.basis = Basis(slot_xf.basis.x, slot_xf.basis.y, slot_xf.basis.z).orthonormalized()

		var dist_out: float = (player.global_position - slot_xf.origin).dot(slot_outward)
		if dist_out >= 65.0:
			launch_sequence_active = false
			player.controls_locked = false
			player.set_post_launch_weapons_safe(1.5)
			player.controller.speed = 22.0
			player.controller.target_speed = 22.0
			var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
			if ustate != null:
				ustate.is_launching_from_station = false
			_launch_clearance_timer = 2.5
			if cockpit_hud != null:
				cockpit_hud.docking_banner = "STATION CLEARANCE ACHIEVED - MANUAL FLIGHT ENGAGED"
				cockpit_hud.docking_banner_color = Color("#00FF58")

	# Clear launch clearance banner
	if _launch_clearance_timer > 0.0:
		_launch_clearance_timer -= delta
		if _launch_clearance_timer <= 0.0 and cockpit_hud != null and hyperspace_state == HyperspaceState.IDLE:
			cockpit_hud.docking_banner = ""

	# Handle Hyperspace State Machine (Charging -> 3D Conduit Transit -> Arrival / Misjump)
	if hyperspace_state == HyperspaceState.CHARGING:
		hyperspace_timer -= delta
		var sec: int = int(ceilf(hyperspace_timer))
		if sec > 0 and cockpit_hud != null:
			cockpit_hud.docking_banner = "HYPERDRIVE CHARGING: %d... (TARGET: %s)" % [sec, hyperspace_target_name]
			cockpit_hud.docking_banner_color = Color("#FFD030")
		elif hyperspace_timer <= 0.0:
			# WARP ENGAGE! Transition from countdown to 3D Witchspace Conduit Transit
			hyperspace_state = HyperspaceState.TRANSIT
			var trans_cfg: Dictionary = GameData.get_solar_system_config().get("transition", {})
			var transit_dur: float = float(trans_cfg.get("transit_duration_sec", 4.5))
			hyperspace_timer = transit_dur

			# Screen Warp Flash
			if cockpit_hud != null:
				cockpit_hud.trigger_warp_flash(Color(0.85, 0.95, 1.0))
				cockpit_hud.docking_banner = "WITCHSPACE CONDUIT: TRANSIT TO %s (%.1f LY)" % [hyperspace_target_name, hyperspace_dist]
				cockpit_hud.docking_banner_color = Color("#00E5FF")

			# Activate 3D Hyperspace Conduit Tunnel & Warp Stardust Boost
			if hyperspace_tunnel != null:
				hyperspace_tunnel.start_transit()
			if stardust != null:
				stardust.set_warp_boost(true)

			# Hide celestial bodies, station & asteroid field during tunnel transit
			if coriolis != null: coriolis.visible = false
			if sun != null: sun.visible = false
			if planet != null: planet.visible = false
			if nav_buoy != null: nav_buoy.visible = false
			var ast_f: Node = get_node_or_null("AsteroidField")
			if ast_f != null: ast_f.visible = false

			# Switch music to symphonic Hyperspace movement during transit
			var md: Node = get_node_or_null("/root/MusicDirector")
			if md and md.has_method("switch_state"):
				md.switch_state("hyperspace", false)

	elif hyperspace_state == HyperspaceState.TRANSIT:
		hyperspace_timer -= delta
		var trans_cfg: Dictionary = GameData.get_solar_system_config().get("transition", {})
		var target_fov: float = float(trans_cfg.get("warp_fov", 82.0))

		# Warp Camera FOV dilation and subtle warp rumble
		if player != null and player.camera != null:
			player.camera.fov = lerpf(player.camera.fov, target_fov, 4.0 * delta)
			player.camera.h_offset = randf_range(-0.03, 0.03)
			player.camera.v_offset = randf_range(-0.03, 0.03)

		if hyperspace_will_misjump:
			# Trajectory Interruption
			if hyperspace_timer <= 2.2 and hyperspace_timer > 1.0:
				if hyperspace_tunnel != null:
					hyperspace_tunnel.set_warning_flicker(true)
				if cockpit_hud != null:
					cockpit_hud.docking_banner = "WARNING: WITCHSPACE INTERDICTION DETECTED!"
					cockpit_hud.docking_banner_color = Color("#FF4040")
			elif hyperspace_timer <= 1.0:
				# Violent warp collapse into Thargoid ambush
				hyperspace_state = HyperspaceState.IDLE
				if hyperspace_tunnel != null:
					hyperspace_tunnel.end_transit()
				if stardust != null:
					stardust.set_warp_boost(false)
				if player != null and player.camera != null:
					player.camera.fov = 58.0
					player.camera.h_offset = 0.0
					player.camera.v_offset = 0.0
				if cockpit_hud != null:
					cockpit_hud.trigger_warp_flash(Color(0.85, 0.15, 0.95))
				_trigger_witchspace_ambush()
		else:
			# Normal successful arrival
			if hyperspace_timer <= 0.0:
				hyperspace_state = HyperspaceState.IDLE
				if hyperspace_tunnel != null:
					hyperspace_tunnel.end_transit()
				if stardust != null:
					stardust.set_warp_boost(false)
				if player != null and player.camera != null:
					player.camera.fov = 58.0
					player.camera.h_offset = 0.0
					player.camera.v_offset = 0.0

				# Deceleration warp exit flash & boom
				if cockpit_hud != null:
					cockpit_hud.trigger_warp_flash(Color(0.9, 0.98, 1.0))
				var md: Node = get_node_or_null("/root/MusicDirector")
				if md and md.has_method("play_sfx"):
					md.play_sfx("hyperspace_exit")

				# Restore celestial bodies & station
				if coriolis != null: coriolis.visible = true
				if sun != null: sun.visible = true
				if planet != null: planet.visible = true
				if nav_buoy != null: nav_buoy.visible = true
				var ast_f: Node = get_node_or_null("AsteroidField")
				if ast_f != null: ast_f.visible = true

				# Deduct fuel & update universe state
				var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
				if ustate != null:
					ustate.fuel_light_years = maxf(0.0, ustate.fuel_light_years - hyperspace_dist)
					ustate.current_system_index = ustate.target_system_index
					ustate.decay_legal_status()
					MissionManager.advance_trumbles_on_jump(ustate)
					var dest_sys: Dictionary = ustate.get_current_system()
					if sun != null:
						sun.supernova_mode = (ustate.supernova_active_system == ustate.current_system_index)
					var dest_st_lbl: String = _configure_station_for_system(dest_sys)
					if docking_controller != null:
						docking_controller.set_station_hostile(false)
					if traffic_manager != null:
						traffic_manager.station_display_name = dest_st_lbl
						traffic_manager.respawn_for_system(dest_sys)
					_spawn_asteroid_field()
					if planet != null:
						planet.configure_for_system(dest_sys)
					_sync_sun_lighting(dest_sys)
					if cockpit_hud != null and cockpit_hud.compass_targets.size() > 1:
						cockpit_hud.compass_targets[0]["name"] = dest_st_lbl
						cockpit_hud.compass_targets[1]["name"] = "PLANET %s" % str(dest_sys.get("name", hyperspace_target_name)).to_upper()
					active_mission_target = null
					_check_and_spawn_mission_encounter()
					_check_and_spawn_exploration_site()
					if nav_chart != null and nav_chart.is_open():
						nav_chart.refresh()

				if cockpit_hud != null:
					var fuel_rem: float = ustate.fuel_light_years if ustate != null else 0.0
					cockpit_hud.docking_banner = "HYPERSPACE ARRIVAL: ENTERED %s SYSTEM (%.1f LY REMAINING)" % [hyperspace_target_name, fuel_rem]
					cockpit_hud.docking_banner_color = Color("#00FF58")

				_launch_clearance_timer = 5.0

				# CRITICAL FIX: RETURN TO CRUISE SOUNDTRACK IN DESTINATION SYSTEM
				if md and md.has_method("switch_state"):
					md.switch_state("cruise", false)

	# Witchspace Combat & Threat Check
	if is_in_witchspace:
		_check_witchspace_victory()

	# Update docking HUD banner if not launching or jumping or in witchspace
	if not launch_sequence_active and hyperspace_state == HyperspaceState.IDLE and not is_in_witchspace and _launch_clearance_timer <= 0.0:
		if _wireframe_banner_timer > 0.0:
			_wireframe_banner_timer -= delta
		elif docking_controller != null and cockpit_hud != null and not cockpit_hud.has_active_alert_banner():
			cockpit_hud.docking_banner = docking_controller.status_banner
			cockpit_hud.docking_banner_color = docking_controller.status_color

	# Check Exploration Lead proximity completion
	if _exploration_site_marker != null and is_instance_valid(_exploration_site_marker) and not _exploration_site_completed and player != null and is_instance_valid(player):
		if player.global_position.distance_squared_to(_exploration_site_marker.global_position) <= 32400.0:
			_exploration_site_completed = true
			var ustate_exp: UniverseStateNode = get_node_or_null("/root/UniverseState")
			var done_exp: Dictionary = MissionManager.complete_exploration_lead(ustate_exp)
			if not done_exp.is_empty():
				var md_exp: Node = get_node_or_null("/root/MusicDirector")
				if md_exp and md_exp.has_method("play_sfx"):
					md_exp.play_sfx("docking_chime")
				if cockpit_hud != null and is_instance_valid(cockpit_hud):
					cockpit_hud.show_alert_banner("DISCOVERY LOGGED: %s (+%.0f CR) — SCOOP SALVAGE!" % [str(done_exp.get("title", "SURVEY")).to_upper(), float(done_exp.get("reward_credits", 0.0))], Color("#00FF58"), 5.0)

	if player == null or not is_instance_valid(player):
		return

	if origin_label:
		_origin_label_timer += delta
		if _origin_label_timer >= 0.2:
			_origin_label_timer = 0.0
			var pos: Vector3 = player.global_position
			var dist: float = pos.length()
			var total_rebased: Vector3 = floating_origin.accumulated_offset
			origin_label.text = "LOCAL DIST: %5.1f m | REBASES: %d | UNIVERSE: (%5.0f, %5.0f, %5.0f)" % [
				dist,
				floating_origin.rebase_count,
				pos.x + total_rebased.x,
				pos.y + total_rebased.y,
				pos.z + total_rebased.z
			]


## Triggers Witchspace Interdiction Ambush (Mis-jump or manual test trigger)
func _trigger_witchspace_ambush() -> void:
	if is_in_witchspace:
		return
	is_in_witchspace = true
	if cockpit_hud != null:
		cockpit_hud.is_in_witchspace = true
		cockpit_hud.docking_banner = "WITCHSPACE INTERDICTION: THARGOID AMBUSH DETECTED!"
		cockpit_hud.docking_banner_color = Color("#FF4040")

	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("switch_state"):
		md.switch_state("thargoid", false)

	_apply_witchspace_sky(true)

	if coriolis != null:
		coriolis.visible = false
	if sun != null:
		sun.visible = false
	if planet != null:
		planet.visible = false
	if nav_buoy != null:
		nav_buoy.visible = false

	# Spawn Thargoid Motherships and Thargon Drones
	_thargoid_ships.clear()
	var wcfg: Dictionary = GameData.get_solar_system_config().get("witchspace", {})
	var mothership_count: int = int(wcfg.get("thargoid_mothership_count", 2))
	var drones_per_mother: int = int(wcfg.get("thargon_drones_per_mothership", 3))

	for m in range(mothership_count):
		var mother := AIShip.new()
		mother.ship_id = "thargoid"
		mother.ship_role = "thargoid"
		mother.hull_strength = 140.0
		mother.cruise_speed = 36.0
		mother.scanner_color = Color("#FF2040")
		add_child(mother)
		var angle: float = float(m) * PI + 0.4
		var m_pos: Vector3 = player.global_position + Vector3(cos(angle) * 380.0, randf_range(-60.0, 60.0), sin(angle) * 380.0 - 200.0)
		mother.global_position = m_pos
		mother.engage_target(player)
		_thargoid_ships.append(mother)

		for d in range(drones_per_mother):
			var drone := AIShip.new()
			drone.ship_id = "thargon"
			drone.ship_role = "thargon"
			drone.hull_strength = 35.0
			drone.cruise_speed = 52.0
			drone.scanner_color = Color("#FF8020")
			drone.parent_mothership = mother
			add_child(drone)
			var d_angle: float = float(d) * (TAU / float(drones_per_mother))
			drone.global_position = m_pos + Vector3(cos(d_angle) * 45.0, randf_range(-15.0, 15.0), sin(d_angle) * 45.0)
			drone.engage_target(player)
			_thargoid_ships.append(drone)


func _apply_witchspace_sky(active: bool) -> void:
	var env_node: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if env_node == null or env_node.environment == null:
		return
	if active:
		_witchspace_sky_orig_ambient = env_node.environment.ambient_light_color
		_witchspace_sky_orig_energy = env_node.environment.ambient_light_energy
		env_node.environment.ambient_light_color = Color(0.28, 0.06, 0.38)
		env_node.environment.ambient_light_energy = 0.65
		if env_node.environment.sky != null and env_node.environment.sky.sky_material is ShaderMaterial:
			var sm: ShaderMaterial = env_node.environment.sky.sky_material
			sm.set_shader_parameter("witchspace_mix", 1.0)
			sm.set_shader_parameter("space_void_color", Color(0.06, 0.015, 0.09, 1.0))
			sm.set_shader_parameter("nebula_tint_violet", Color(0.38, 0.08, 0.48, 1.0))
			sm.set_shader_parameter("nebula_intensity", 0.45)
	else:
		env_node.environment.ambient_light_color = _witchspace_sky_orig_ambient
		env_node.environment.ambient_light_energy = _witchspace_sky_orig_energy
		if env_node.environment.sky != null and env_node.environment.sky.sky_material is ShaderMaterial:
			var sm: ShaderMaterial = env_node.environment.sky.sky_material
			sm.set_shader_parameter("witchspace_mix", 0.0)
			sm.set_shader_parameter("space_void_color", Color(0.008, 0.012, 0.022, 1.0))
			sm.set_shader_parameter("nebula_tint_violet", Color(0.09, 0.04, 0.11, 1.0))
			sm.set_shader_parameter("nebula_intensity", 0.08)


func _check_witchspace_victory() -> void:
	if not is_in_witchspace:
		return
	var any_alive: bool = false
	for ship in _thargoid_ships:
		if is_instance_valid(ship) and not ship.is_queued_for_deletion():
			any_alive = true
			break
	if not any_alive:
		_exit_witchspace()


func _exit_witchspace() -> void:
	is_in_witchspace = false
	if cockpit_hud != null:
		cockpit_hud.is_in_witchspace = false
		cockpit_hud.docking_banner = "THARGOID INTERDICTION DEFEATED: WITCHSPACE COLLAPSED"
		cockpit_hud.docking_banner_color = Color("#00FF58")
	_apply_witchspace_sky(false)
	if coriolis != null:
		coriolis.visible = true
	if sun != null:
		sun.visible = true
	if planet != null:
		planet.visible = true
	if nav_buoy != null:
		nav_buoy.visible = true
	var ast_f: Node = get_node_or_null("AsteroidField")
	if ast_f != null:
		ast_f.visible = true
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("switch_state"):
		md.switch_state("cruise", false)
	_launch_clearance_timer = 4.0

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		var active_m: Dictionary = MissionManager.get_active_mission(ustate)
		if not active_m.is_empty() and str(active_m.get("target_system_hint", "")).to_upper() == "WITCHSPACE":
			var completed_m: Dictionary = MissionManager.complete_mission(str(active_m["id"]), ustate)
			if not completed_m.is_empty() and cockpit_hud != null and is_instance_valid(cockpit_hud):
				var reward_cr: float = float(completed_m.get("reward_credits", 0.0))
				cockpit_hud.show_alert_banner("MISSION COMPLETE: THARGOID PLANS RECOVERED (+%.0f CR & NAVAL ENERGY UNIT)" % reward_cr, Color("#FFD030"), 5.0)

