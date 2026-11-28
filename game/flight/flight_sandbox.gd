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
var nav_buoy: Node3D = null
var sun: SpaceSun = null
var planet: SpacePlanet = null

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
var _witchspace_sky_orig_ambient: Color = Color(0.18, 0.22, 0.28, 1.0)
var _witchspace_sky_orig_energy: float = 0.2
var _wireframe_banner_timer: float = 0.0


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
	if coriolis != null and player != null:
		docking_controller = StationDockingController.new()
		docking_controller.name = "StationDockingController"
		add_child(docking_controller)
		docking_controller.setup(coriolis, player)

		traffic_manager = TrafficManager.new()
		traffic_manager.name = "TrafficManager"
		add_child(traffic_manager)
		traffic_manager.setup(coriolis, cockpit_hud, player)

	# Spawn Witchspace Navigation Buoy outside station perimeter
	_spawn_nav_buoy()

	# Spawn Mineable Asteroid Field
	_spawn_asteroid_field()

	# Spawn Celestial Bodies (Sun, Planet) & Initialize Space Compass Targets
	_spawn_celestial_bodies()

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

	# Nav Buoy PBR Cylinder with flashing beacons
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
	nav_buoy.add_child(mi)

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
	nav_buoy.add_child(crown)


func _spawn_asteroid_field() -> void:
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

	# 2. Planet Lave
	var planet_cfg: Dictionary = cfg.get("planet", {})
	planet = SpacePlanet.new()
	planet.name = "SpacePlanet"
	var planet_p: Array = planet_cfg.get("position", [-4800.0, 650.0, -5500.0])
	planet.position = Vector3(float(planet_p[0]), float(planet_p[1]), float(planet_p[2]))
	planet.player_target = player
	planet.cockpit_hud = cockpit_hud
	add_child(planet)

	# Update HUD Compass Targets with actual node references
	if cockpit_hud != null:
		cockpit_hud.compass_targets = [
			{"name": "CORIOLIS STATION", "pos": coriolis.global_position if coriolis else Vector3(0, 40, -950), "id": "station", "tag": "STN"},
			{"name": "PLANET LAVE", "pos": planet.global_position, "id": "planet", "tag": "PLN"},
			{"name": "SYSTEM SUN", "pos": sun.global_position, "id": "sun", "tag": "SUN"},
			{"name": "WITCHSPACE BUOY", "pos": nav_buoy.global_position if nav_buoy else Vector3(380, 110, -650), "id": "buoy", "tag": "BUY"}
		]


func _unhandled_input(event: InputEvent) -> void:
	# Hyperspace Jump Key ('J')
	if event.is_action_pressed("hyperspace_jump") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_J):
		_trigger_hyperspace_jump()

	# Space Compass Mode Cycle Key ('\' or 'U')
	elif event.is_action_pressed("cycle_compass") or (event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_BACKSLASH or event.physical_keycode == KEY_U)):
		if cockpit_hud != null:
			cockpit_hud.cycle_compass_target()

	# Retro Wireframe Mode Toggle ('V' or 'O')
	elif (event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_V or event.physical_keycode == KEY_O)) or (InputMap.has_action("toggle_wireframe") and event.is_action_pressed("toggle_wireframe")):
		_toggle_wireframe_mode()

	# Witchspace Interdiction Ambush Test Trigger ('K')
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_K:
		_trigger_witchspace_ambush()


func _trigger_hyperspace_jump() -> void:
	if hyperspace_state != HyperspaceState.IDLE or launch_sequence_active or is_in_witchspace:
		return

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate == null:
		return

	var cur_sys: Dictionary = ustate.get_current_system()
	var tgt_sys: Dictionary = ustate.get_system_by_index(ustate.target_system_index)
	hyperspace_target_name = tgt_sys.get("name", "DISO")

	hyperspace_dist = 4.1
	if cur_sys.has("x") and tgt_sys.has("x"):
		var dx: float = float(tgt_sys["x"]) - float(cur_sys["x"])
		var dy: float = float(tgt_sys["y"]) - float(cur_sys["y"])
		hyperspace_dist = sqrt(dx * dx + dy * dy) * 0.4

	if ustate.fuel_light_years < hyperspace_dist:
		if cockpit_hud != null:
			cockpit_hud.docking_banner = "HYPERDRIVE: INSUFFICIENT FUEL (NEED %.1f LY)" % hyperspace_dist
			cockpit_hud.docking_banner_color = Color("#FF4040")
		return

	# Roll for Witchspace Misjump
	var wcfg: Dictionary = GameData.get_solar_system_config().get("witchspace", {})
	var misjump_chance: float = float(wcfg.get("misjump_chance", 0.05))
	hyperspace_will_misjump = (randf() < misjump_chance) or (OS.get_environment("ELITE_FORCE_WITCHSPACE") == "1")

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
	ustate.classic_wireframe_mode = not ustate.classic_wireframe_mode
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb != null and eb.has_signal("wireframe_mode_toggled"):
		eb.wireframe_mode_toggled.emit(ustate.classic_wireframe_mode)

	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("docking_chime")

	if cockpit_hud != null:
		if ustate.classic_wireframe_mode:
			cockpit_hud.docking_banner = "RENDER MODE: RETRO 1984 WIREFRAME"
			cockpit_hud.docking_banner_color = Color("#00FF66")
		else:
			cockpit_hud.docking_banner = "RENDER MODE: MODERN FACETED PBR"
			cockpit_hud.docking_banner_color = Color("#40D8FF")
		_wireframe_banner_timer = 2.5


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
		elif docking_controller != null and cockpit_hud != null:
			cockpit_hud.docking_banner = docking_controller.status_banner
			cockpit_hud.docking_banner_color = docking_controller.status_color

	if player == null or not is_instance_valid(player):
		return

	var pos: Vector3 = player.global_position
	var dist: float = pos.length()
	var total_rebased: Vector3 = floating_origin.accumulated_offset
	if origin_label:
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
			sm.set_shader_parameter("space_void_color", Color(0.06, 0.015, 0.09, 1.0))
			sm.set_shader_parameter("nebula_tint_violet", Color(0.38, 0.08, 0.48, 1.0))
			sm.set_shader_parameter("nebula_intensity", 0.45)
	else:
		env_node.environment.ambient_light_color = _witchspace_sky_orig_ambient
		env_node.environment.ambient_light_energy = _witchspace_sky_orig_energy
		if env_node.environment.sky != null and env_node.environment.sky.sky_material is ShaderMaterial:
			var sm: ShaderMaterial = env_node.environment.sky.sky_material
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

