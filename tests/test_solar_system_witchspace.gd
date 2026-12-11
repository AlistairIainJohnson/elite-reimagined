extends GutTest

## Automated Tests for Phase 5.3: Solar System Scale, Celestial Bodies, HUD Gauges & Witchspace Ambush.

func before_each() -> void:
	GameData.ensure_loaded()


func test_solar_system_config_loaded_and_valid() -> void:
	var cfg: Dictionary = GameData.get_solar_system_config()
	assert_false(cfg.is_empty(), "Solar system config must be loaded")
	assert_true(cfg.has("sun"), "Config must define Sun properties")
	assert_true(cfg.has("planet"), "Config must define Planet properties")
	assert_true(cfg.has("witchspace"), "Config must define Witchspace parameters")
	assert_true(cfg.has("compass_targets"), "Config must define compass targets list")

	var sun_cfg: Dictionary = cfg.get("sun", {})
	assert_gt(float(sun_cfg.get("radius_meters", 0.0)), 1000.0, "Sun radius must be >= 1000m")
	assert_gt(float(sun_cfg.get("heat_start_distance", 0.0)), 4000.0, "Sun heat start distance must be >= 4000m")

	var planet_cfg: Dictionary = cfg.get("planet", {})
	assert_gt(float(planet_cfg.get("radius_meters", 0.0)), 2000.0, "Planet radius must be >= 2000m")
	assert_gt(float(planet_cfg.get("atmosphere_height_meters", 0.0)), 200.0, "Atmosphere height must be >= 200m")
	assert_true(planet_cfg.has("rendering"), "Planet config must define procedural rendering parameters")
	assert_true(planet_cfg.has("biomes"), "Planet config must define planetary biomes")
	assert_eq((planet_cfg.get("economy_biome_map", []) as Array).size(), 8, "Economy biome map must cover all 8 BBC economies")

	var wcfg: Dictionary = cfg.get("witchspace", {})
	assert_gt(int(wcfg.get("thargoid_mothership_count", 0)), 0, "Thargoid mothership count must be > 0")
	assert_gt(int(wcfg.get("thargon_drones_per_mothership", 0)), 0, "Thargon drone count must be > 0")


func test_space_sun_heat_and_solar_scooping() -> void:
	var sun := SpaceSun.new()
	add_child_autofree(sun)
	var player := Node3D.new()
	add_child_autofree(player)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)

	sun.player_target = player
	sun.cockpit_hud = hud

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		ustate.fuel_light_years = 3.0
		ustate.equipment["fuel_scoops"] = true

	# Position player far away (15,000m)
	player.global_position = sun.global_position + Vector3(0, 0, 15000.0)
	sun._process(0.1)
	assert_almost_eq(hud.cabin_temp, 0.15, 0.05, "Cabin temp far from sun must be ambient (0.15)")

	# Position player in safe corona scooping zone (heat ~ 0.60)
	# Surface dist: radius = 1600m, heat_start = 6500m, crit = 2200m
	# Distance where surf_dist = 4000m -> dist = 5600m
	player.global_position = sun.global_position + Vector3(0, 0, 5600.0)
	sun._process(1.0)
	assert_gt(hud.cabin_temp, 0.40, "Cabin temp must rise when approaching sun")
	assert_lt(hud.cabin_temp, 0.90, "Cabin temp in scooping band must be below critical limit")

	if ustate != null:
		assert_gt(ustate.fuel_light_years, 3.0, "Fuel scoops must replenish fuel while skimming solar corona")


func test_space_planet_altitude_gauge() -> void:
	var planet := SpacePlanet.new()
	add_child_autofree(planet)
	var player := Node3D.new()
	add_child_autofree(player)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)

	planet.player_target = player
	planet.cockpit_hud = hud

	# Far from planet (10,000m)
	player.global_position = planet.global_position + Vector3(0, 0, 10000.0)
	planet._process(0.1)
	assert_eq(hud.altitude_m, 0.0, "Altitude gauge must be 0 when far above planetary atmosphere")

	# In low orbit (600m above surface: radius = 3200m -> dist = 3800m)
	player.global_position = planet.global_position + Vector3(0, 0, 3800.0)
	planet._process(0.1)
	assert_gt(hud.altitude_m, 0.0, "Altitude gauge must activate in low planetary atmosphere")
	assert_almost_eq(hud.altitude_m, 0.5, 0.15, "Altitude gauge must scale with proximity to planet surface")


func test_cockpit_hud_compass_cycling_and_witchspace() -> void:
	var hud := CockpitHUD.new()
	add_child_autofree(hud)

	assert_eq(hud.compass_targets.size(), 4, "Cockpit HUD must have 4 default compass targets")
	assert_eq(hud.compass_target_index, 0, "Initial compass target must be station (index 0)")
	assert_eq(hud.compass_targets[0].get("tag"), "STN", "Target 0 tag must be STN")

	# Cycle to Planet (index 1)
	hud.cycle_compass_target()
	assert_eq(hud.compass_target_index, 1, "Cycling must advance target index to 1")
	assert_eq(hud.compass_targets[1].get("tag"), "PLN", "Target 1 tag must be PLN")
	assert_true(hud.docking_banner.contains("PLANET"), "HUD banner must announce compass lock on planet")

	# Cycle to Sun (index 2)
	hud.cycle_compass_target()
	assert_eq(hud.compass_target_index, 2, "Cycling must advance target index to 2")
	assert_eq(hud.compass_targets[2].get("tag"), "SUN", "Target 2 tag must be SUN")

	# Cycle to Buoy (index 3)
	hud.cycle_compass_target()
	assert_eq(hud.compass_target_index, 3, "Cycling must advance target index to 3")
	assert_eq(hud.compass_targets[3].get("tag"), "BUY", "Target 3 tag must be BUY")

	# Cycle back to Station (index 0)
	hud.cycle_compass_target()
	assert_eq(hud.compass_target_index, 0, "Cycling must wrap back to index 0")

	# Witchspace Mode
	assert_false(hud.is_in_witchspace, "Initial state must not be in witchspace")
	hud.is_in_witchspace = true
	assert_true(hud.is_in_witchspace, "Witchspace flag must be enabled")


func test_thargoid_and_thargon_wreck_drop_configuration() -> void:
	var cfg: Dictionary = GameData.get_tactical_combat_config().get("wreck_drops", {})
	assert_true(cfg.has("thargoid"), "Wreck drops must include thargoid pool")
	assert_true(cfg.has("thargon"), "Wreck drops must include thargon pool")

	var thargoid_drops: Array = cfg.get("thargoid", [])
	assert_true(thargoid_drops.has("luxuries"), "Destroyed Thargoid motherships must drop Alien Artifacts (luxuries)")


func test_hyperspace_transition_config_and_tunnel() -> void:
	var cfg: Dictionary = GameData.get_solar_system_config()
	assert_true(cfg.has("transition"), "Solar system config must define hyperspace transition parameters")

	var trans: Dictionary = cfg.get("transition", {})
	assert_gt(float(trans.get("countdown_duration_sec", 0.0)), 0.0, "Countdown duration must be > 0s")
	assert_gt(float(trans.get("transit_duration_sec", 0.0)), 0.0, "Transit duration must be > 0s")
	assert_gt(float(trans.get("warp_fov", 0.0)), 60.0, "Warp FOV must be > 60 deg")

	# Test HyperspaceTunnel node
	var tunnel := HyperspaceTunnel.new()
	add_child_autofree(tunnel)
	assert_false(tunnel.visible, "Hyperspace tunnel must be hidden initially")

	tunnel.start_transit()
	assert_true(tunnel.visible, "Hyperspace tunnel must be visible during transit")

	tunnel.set_warning_flicker(true)
	tunnel.end_transit()
	assert_false(tunnel.visible, "Hyperspace tunnel must hide on transit completion")


func test_warp_flash_and_stardust_boost() -> void:
	var hud := CockpitHUD.new()
	add_child_autofree(hud)

	assert_eq(hud.warp_flash_alpha, 0.0, "Initial warp flash must be 0")
	hud.trigger_warp_flash(Color.CYAN)
	assert_eq(hud.warp_flash_alpha, 1.0, "Warp flash must trigger with alpha 1.0")

	hud._process(0.5)
	assert_lt(hud.warp_flash_alpha, 1.0, "Warp flash must fade out over time")

	# Test VelocityStardust warp boost mode
	var stardust := VelocityStardust.new()
	add_child_autofree(stardust)

	assert_eq(stardust.physics_interpolation_mode, Node.PHYSICS_INTERPOLATION_MODE_OFF, "VelocityStardust must disable physics interpolation")
	assert_eq(stardust._multimesh_instance.physics_interpolation_mode, Node.PHYSICS_INTERPOLATION_MODE_OFF, "Stardust MultiMeshInstance3D must disable physics interpolation")
	assert_false(stardust.is_warp_boosted, "Stardust must not be warp-boosted initially")
	stardust.set_warp_boost(true)
	assert_true(stardust.is_warp_boosted, "Stardust warp boost must be enabled")
	stardust.set_warp_boost(false)
	assert_false(stardust.is_warp_boosted, "Stardust warp boost must be disable-able")


func test_hyperspace_sfx_and_manifest_registered() -> void:
	var manifest: Dictionary = GameData.get_music_manifest()
	var sfx_dict: Dictionary = manifest.get("sfx", {})
	assert_true(sfx_dict.has("hyperspace_charge"), "Manifest must register hyperspace_charge SFX")
	assert_true(sfx_dict.has("hyperspace_exit"), "Manifest must register hyperspace_exit SFX")

	var movs: Dictionary = manifest.get("movements", {})
	assert_true(movs.has("hyperspace"), "Manifest must register hyperspace movement")
	var hs: Dictionary = movs.get("hyperspace", {})
	assert_eq(hs.get("bpm"), 96.0, "Hyperspace movement must be 96 BPM")


func test_space_planet_procedural_shaders_biomes_and_wireframe() -> void:
	var planet := SpacePlanet.new()
	add_child_autofree(planet)

	assert_true(planet._surface_mat is ShaderMaterial, "Planet surface must use procedural ShaderMaterial")
	assert_true(planet._cloud_mat is ShaderMaterial, "Planet clouds must use procedural ShaderMaterial")
	assert_true(planet._atmo_mat is ShaderMaterial, "Planet atmosphere must use procedural ShaderMaterial")
	assert_not_null(planet._wireframe_mesh, "Planet must build retro wireframe mesh")

	# Lave (economy_index = 5, galaxy = 0, index = 7) -> terrestrial_rich, no rings
	planet.configure_for_system({"economy_index": 5, "galaxy": 0, "index": 7, "seeds": [23114, 584, 46931], "population_billions": 2.5, "tech_level": 4})
	assert_eq(planet.active_biome_id, "terrestrial_rich", "Rich Agricultural system (Lave) must use terrestrial_rich biome")
	assert_false(planet.has_rings, "Lave must not spawn rings")

	# Industrial system (economy_index = 0) -> industrial_smog
	planet.configure_for_system({"economy_index": 0, "galaxy": 0, "index": 12, "seeds": [100, 200, 300], "population_billions": 5.0, "tech_level": 12})
	assert_eq(planet.active_biome_id, "industrial_smog", "Rich Industrial system must use industrial_smog biome")

	# Sun direction updates shader uniform
	var sun := Node3D.new()
	add_child_autofree(sun)
	sun.global_position = planet.global_position + Vector3(0.0, 0.0, 5000.0)
	planet.sun_node = sun
	planet._process(0.1)
	var u_sun: Vector3 = planet._surface_mat.get_shader_parameter("sun_direction")
	assert_almost_eq(u_sun, Vector3(0.0, 0.0, 1.0), Vector3(0.01, 0.01, 0.01), "Surface shader sun_direction must track sun_node")

	# Retro wireframe toggle hides PBR/atmosphere/clouds and reveals wireframe mesh
	planet._on_wireframe_mode_toggled(true)
	assert_false(planet._planet_mesh.visible, "Surface mesh must hide in retro wireframe mode")
	assert_false(planet._cloud_mesh.visible, "Cloud mesh must hide in retro wireframe mode")
	assert_false(planet._atmo_mesh.visible, "Atmosphere mesh must hide in retro wireframe mode")
	assert_true(planet._wireframe_mesh.visible, "Wireframe mesh must show in retro wireframe mode")
	planet._on_wireframe_mode_toggled(false)
	assert_true(planet._planet_mesh.visible, "Surface mesh must restore in modern PBR mode")


func test_in_system_jump_and_mass_lock() -> void:
	var sandbox := (load("res://game/flight/flight_sandbox.tscn") as PackedScene).instantiate() as FlightSandbox
	add_child_autofree(sandbox)
	sandbox.launch_sequence_active = false
	sandbox.hyperspace_state = FlightSandbox.HyperspaceState.IDLE
	sandbox.is_in_witchspace = false

	# Clear space far from station/sun/planet/ships
	var far_pos := Vector3(15000.0, 15000.0, 15000.0)
	sandbox.player.controller.transform = Transform3D(Basis.IDENTITY, far_pos)
	sandbox.player.global_transform = sandbox.player.controller.transform

	var clear_res: Dictionary = sandbox.trigger_in_system_jump()
	assert_true(bool(clear_res.get("ok", false)), "In-system jump must succeed when clear of mass locks")
	assert_almost_eq(sandbox.player.global_position.z, far_pos.z - 1200.0, 1.0, "In-system jump must advance player 1200m forward")

	# Mass lock by station
	sandbox.player.controller.transform.origin = sandbox.coriolis.global_position + Vector3(0.0, 0.0, 500.0)
	sandbox.player.global_transform = sandbox.player.controller.transform
	var st_res: Dictionary = sandbox.trigger_in_system_jump()
	assert_false(bool(st_res.get("ok", true)), "Station proximity must mass-lock in-system jump")
	assert_eq(st_res.get("blocker"), "SPACE STATION", "Station mass-lock must identify SPACE STATION")

	# Mass lock by nearby AI ship
	sandbox.player.controller.transform.origin = far_pos
	sandbox.player.global_transform = sandbox.player.controller.transform
	var blocker_ship := AIShip.new()
	blocker_ship.name = "Pirate_Sidewinder"
	add_child_autofree(blocker_ship)
	blocker_ship.add_to_group("targetable_ships")
	blocker_ship.global_position = far_pos + Vector3(0.0, 0.0, -400.0)
	var ship_res: Dictionary = sandbox.trigger_in_system_jump()
	assert_false(bool(ship_res.get("ok", true)), "Nearby ship must mass-lock in-system jump")

	# Mass lock by sun & planet
	blocker_ship.queue_free()
	await get_tree().process_frame
	sandbox.player.controller.transform.origin = sandbox.sun.global_position + Vector3(sandbox.sun.radius + 500.0, 0.0, 0.0)
	sandbox.player.global_transform = sandbox.player.controller.transform
	var sun_res: Dictionary = sandbox.trigger_in_system_jump()
	assert_false(bool(sun_res.get("ok", true)), "Sun proximity must mass-lock in-system jump")
	assert_eq(sun_res.get("blocker"), "SYSTEM SUN")

	sandbox.player.controller.transform.origin = sandbox.planet.global_position + Vector3(sandbox.planet.radius + 400.0, 0.0, 0.0)
	sandbox.player.global_transform = sandbox.player.controller.transform
	var pln_res: Dictionary = sandbox.trigger_in_system_jump()
	assert_false(bool(pln_res.get("ok", true)), "Planet proximity must mass-lock in-system jump")
	assert_eq(pln_res.get("blocker"), "PLANET")


func test_hyperspace_distance_and_chart_selection() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	assert_not_null(ustate, "UniverseState autoload must exist")
	var saved_target: int = ustate.target_system_index
	var saved_fuel: float = ustate.fuel_light_years

	var ui := (load("res://game/station/station_ui.tscn") as PackedScene).instantiate() as StationUINode
	add_child_autofree(ui)
	var target_sys: Dictionary = ustate.get_system_by_index(147)
	ui._on_system_selected(target_sys)
	assert_eq(ustate.target_system_index, 147, "Selecting system on StationUINode chart must update UniverseState.target_system_index")

	# Find a reachable target system within 7.0 LY (e.g. Diso from Lave)
	var cur_sys: Dictionary = ustate.get_current_system()
	var cur_coords: Vector2i = cur_sys.get("coordinates", Vector2i.ZERO)
	var found_idx: int = -1
	var expected_dist: float = 0.0
	for i in range(ustate.current_galaxy_systems.size()):
		if i == ustate.current_system_index:
			continue
		var sys: Dictionary = ustate.current_galaxy_systems[i]
		var d: float = GalaxyGenerator.calculate_distance_ly(cur_coords, sys.get("coordinates", Vector2i.ZERO))
		if d > 0.5 and d <= 7.0 and not is_equal_approx(d, 4.1):
			found_idx = i
			expected_dist = d
			break
	assert_gt(found_idx, -1, "Must find reachable neighbor system within 7.0 LY")

	ustate.target_system_index = found_idx
	ustate.fuel_light_years = 7.0
	var sandbox := (load("res://game/flight/flight_sandbox.tscn") as PackedScene).instantiate() as FlightSandbox
	add_child_autofree(sandbox)
	sandbox.launch_sequence_active = false
	sandbox.hyperspace_state = FlightSandbox.HyperspaceState.IDLE
	sandbox._trigger_hyperspace_jump()
	assert_almost_eq(sandbox.hyperspace_dist, expected_dist, 0.05, "Hyperspace jump must compute real distance from coordinates")
	assert_eq(sandbox.hyperspace_state, FlightSandbox.HyperspaceState.CHARGING, "Hyperspace jump must enter CHARGING state")

	ustate.target_system_index = saved_target
	ustate.fuel_light_years = saved_fuel


func test_dodo_station_and_system_traffic_profiles() -> void:
	var sandbox := (load("res://game/flight/flight_sandbox.tscn") as PackedScene).instantiate() as FlightSandbox
	add_child_autofree(sandbox)

	var low_tl_lbl: String = sandbox._configure_station_for_system({"tech_level": 4})
	assert_eq(low_tl_lbl, "CORIOLIS STATION", "Tech level < 9 must configure Coriolis station")
	assert_eq(sandbox.coriolis.ship_id, "coriolis", "Coriolis ship blueprint must load at low tech level")

	var high_tl_lbl: String = sandbox._configure_station_for_system({"tech_level": 10})
	assert_eq(high_tl_lbl, "DODECAHEDRON STATION", "Tech level >= 9 must configure Dodecahedron station")
	assert_eq(sandbox.coriolis.ship_id, "dodo", "Dodo ship blueprint must load at high tech level")

	sandbox.traffic_manager.respawn_for_system({"government_index": 0, "seeds": [1, 2, 3]})
	var anarchy_pirates: int = 0
	for s in sandbox.traffic_manager.ai_ships:
		if is_instance_valid(s) and s.ship_role == "pirate":
			anarchy_pirates += 1
	assert_gt(anarchy_pirates, 0, "Anarchy system must spawn pirate ships")

	sandbox.traffic_manager.respawn_for_system({"government_index": 7, "seeds": [1, 2, 3]})
	var corp_pirates: int = 0
	var corp_cops: int = 0
	for s in sandbox.traffic_manager.ai_ships:
		if is_instance_valid(s):
			if s.ship_role == "pirate":
				corp_pirates += 1
			elif s.ship_role == "cop":
				corp_cops += 1
	assert_eq(corp_pirates, 0, "Corporate State system must spawn zero local pirates")
	assert_gte(corp_cops, 2, "Corporate State system must spawn enhanced police patrol")


func test_space_sun_procedural_shaders_spectral_classes_and_wireframe() -> void:
	var sun := SpaceSun.new()
	add_child_autofree(sun)

	assert_true(sun._surface_mat is ShaderMaterial, "Sun photosphere must use procedural ShaderMaterial")
	assert_true(sun._corona_mat is ShaderMaterial, "Sun corona must use procedural ShaderMaterial")
	assert_true(sun._corona_mesh.mesh is QuadMesh, "Sun corona must use billboard QuadMesh")
	assert_not_null(sun._wireframe_mesh, "Sun must build retro wireframe mesh")

	# Lave (Galaxy 0, Index 7) pinned to canonical G_yellow star
	sun.configure_for_system({"galaxy": 0, "index": 7, "seeds": [44344, 5276, 5405]})
	assert_eq(sun.active_spectral_class, "G_yellow", "Lave must use G_yellow spectral class")

	# Alternate seed selects valid spectral class from solar_system_config.json
	var valid_classes: Dictionary = GameData.get_solar_system_config().get("sun", {}).get("spectral_classes", {})
	sun.configure_for_system({"galaxy": 0, "index": 12, "seeds": [101, 204, 309]})
	assert_true(valid_classes.has(sun.active_spectral_class), "Deterministic star spectral class must exist in config")

	# Retro wireframe toggle hides procedural photosphere/corona and reveals wireframe sphere
	sun._on_wireframe_mode_toggled(true)
	assert_false(sun._sun_mesh.visible, "Sun photosphere mesh must hide in retro wireframe mode")
	assert_false(sun._corona_mesh.visible, "Sun corona mesh must hide in retro wireframe mode")
	assert_true(sun._wireframe_mesh.visible, "Sun wireframe mesh must show in retro wireframe mode")
	sun._on_wireframe_mode_toggled(false)
	assert_true(sun._sun_mesh.visible, "Sun photosphere mesh must restore in modern mode")
	assert_true(sun._corona_mesh.visible, "Sun corona mesh must restore in modern mode")


func test_wireframe_mode_hides_starscape_skybox() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	assert_not_null(ustate, "UniverseState autoload must exist")
	var saved_wf: bool = ustate.classic_wireframe_mode
	ustate.classic_wireframe_mode = false

	var sandbox := (load("res://game/flight/flight_sandbox.tscn") as PackedScene).instantiate() as FlightSandbox
	add_child_autofree(sandbox)
	var env_node := sandbox.get_node_or_null("WorldEnvironment") as WorldEnvironment
	assert_not_null(env_node, "FlightSandbox must have WorldEnvironment")
	assert_eq(env_node.environment.background_mode, Environment.BG_SKY, "Starscape skybox must be visible in modern mode")

	sandbox._toggle_wireframe_mode()
	assert_true(ustate.classic_wireframe_mode, "Toggle must enable wireframe mode")
	assert_eq(env_node.environment.background_mode, Environment.BG_COLOR, "Starscape skybox must switch to solid black in retro wireframe mode")
	assert_eq(env_node.environment.background_color, Color.BLACK, "Retro wireframe background must be pure black")

	sandbox._toggle_wireframe_mode()
	assert_eq(ustate.render_mode, UniverseStateNode.RenderMode.HIDDEN_LINE, "Second toggle must enter hidden-line wireframe mode")
	assert_eq(env_node.environment.background_mode, Environment.BG_COLOR, "Starscape skybox must stay pure black in hidden-line mode")

	sandbox._toggle_wireframe_mode()
	assert_false(ustate.classic_wireframe_mode, "Third toggle must restore modern mode")
	assert_eq(env_node.environment.background_mode, Environment.BG_SKY, "Starscape skybox must restore when exiting retro wireframe mode")

	ustate.classic_wireframe_mode = saved_wf


func test_wireframe_mode_nav_buoy_and_guided_missile() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	assert_not_null(ustate, "UniverseState autoload must exist")
	var saved_wf: bool = ustate.classic_wireframe_mode
	ustate.classic_wireframe_mode = false

	var sandbox := (load("res://game/flight/flight_sandbox.tscn") as PackedScene).instantiate() as FlightSandbox
	add_child_autofree(sandbox)
	assert_not_null(sandbox._nav_buoy_pbr, "Nav buoy must have PBR visuals container")
	assert_not_null(sandbox._nav_buoy_wireframe, "Nav buoy must have retro wireframe mesh")
	assert_true(sandbox._nav_buoy_pbr.visible, "Nav buoy PBR mesh must show in modern mode")
	assert_false(sandbox._nav_buoy_wireframe.visible, "Nav buoy wireframe must hide in modern mode")

	var missile := GuidedMissile.new()
	add_child_autofree(missile)
	assert_not_null(missile._ship_visual, "GuidedMissile must use ShipVisual for wireframe support")
	assert_not_null(missile._ship_visual.wireframe_node, "Missile ShipVisual must expose wireframe mesh")
	assert_false(missile._ship_visual.wireframe_node.visible, "Missile wireframe must hide in modern mode")
	assert_true(missile._flame_mesh.visible, "Missile flame must show in modern mode")

	sandbox._toggle_wireframe_mode()
	assert_false(sandbox._nav_buoy_pbr.visible, "Nav buoy PBR mesh must hide in retro wireframe mode")
	assert_true(sandbox._nav_buoy_wireframe.visible, "Nav buoy wireframe must show in retro wireframe mode")
	assert_true(missile.wireframe_mode, "Missile must enable wireframe mode on toggle")
	assert_false(missile._ship_visual.hull_node.visible, "Missile PBR hull must hide in wireframe mode")
	assert_true(missile._ship_visual.wireframe_node.visible, "Missile wireframe mesh must show in wireframe mode")
	assert_false(missile._flame_mesh.visible, "Missile flame plume must hide in wireframe mode")

	# Missile spawned while wireframe mode is active initializes directly in wireframe
	var wf_missile := GuidedMissile.new()
	add_child_autofree(wf_missile)
	assert_true(wf_missile.wireframe_mode, "New missile must inherit active classic_wireframe_mode")
	assert_true(wf_missile._ship_visual.wireframe_node.visible, "New missile must display wireframe immediately")
	assert_false(wf_missile._flame_mesh.visible, "New missile must hide flame plume immediately in wireframe mode")

	sandbox._toggle_wireframe_mode()
	ustate.classic_wireframe_mode = saved_wf


func test_inflight_nav_chart_target_selection_and_input_guard() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	assert_not_null(ustate, "UniverseState autoload must exist")
	var saved_target: int = ustate.target_system_index
	var saved_fuel: float = ustate.fuel_light_years
	ustate.current_galaxy = 0
	ustate.refresh_galaxy_data()
	ustate.current_system_index = 7  # Lave
	ustate.fuel_light_years = 7.0

	var sandbox := (load("res://game/flight/flight_sandbox.tscn") as PackedScene).instantiate() as FlightSandbox
	add_child_autofree(sandbox)
	assert_not_null(sandbox.nav_chart, "FlightSandbox must initialize InflightNavChart overlay")
	assert_false(sandbox.nav_chart.is_open(), "InflightNavChart must start closed")
	assert_false(sandbox.player.ui_input_blocked, "Flight input must be unblocked initially")

	# Open Short-Range Chart -> blocks player flight input
	sandbox.nav_chart.open_chart(0)
	assert_true(sandbox.nav_chart.is_open(), "Short-Range chart must open")
	assert_eq(sandbox.nav_chart.active_tab, 0, "Active tab must be 0 (Short-Range)")
	assert_true(sandbox.player.ui_input_blocked, "Opening chart must block player ship flight input")

	# Switch to Galactic Chart
	sandbox.nav_chart.toggle_chart(1)
	assert_true(sandbox.nav_chart.is_open(), "Switching to tab 1 must keep chart open")
	assert_eq(sandbox.nav_chart.active_tab, 1, "Active tab must switch to 1 (Galactic)")

	# Search & select Diso (147) while undocked
	var found_diso: bool = sandbox.nav_chart.select_by_search_text("Diso")
	assert_true(found_diso, "Searching 'Diso' in flight must find system")
	assert_eq(ustate.target_system_index, 147, "Selecting Diso in flight must update UniverseState.target_system_index")

	# Select Zaonce (129) via chart selection API
	var zaonce_sys: Dictionary = ustate.get_system_by_index(129)
	sandbox.nav_chart.select_system(zaonce_sys)
	assert_eq(ustate.target_system_index, 129, "Selecting Zaonce must update UniverseState.target_system_index")

	# Verify ShortRangeChart coordinate projection maps Diso inside chart bounds
	await get_tree().process_frame
	var sc: ShortRangeChart = sandbox.nav_chart.short_chart
	assert_gt(sc.size.x, 100.0, "ShortRangeChart must have laid-out width")
	var center_pt: Vector2 = sc.size * 0.5
	var px_per_ly: float = (minf(center_pt.x, center_pt.y) * 0.88) / ShortRangeChart.RANGE_LY
	var lave_c: Vector2i = ustate.get_system_by_index(7).get("coordinates", Vector2i.ZERO)
	var diso_sys: Dictionary = ustate.get_system_by_index(147)
	var diso_c: Vector2i = diso_sys.get("coordinates", Vector2i.ZERO)
	var expected_diso_pt: Vector2 = center_pt + Vector2(float(diso_c.x - lave_c.x) * 0.4 * px_per_ly, float(diso_c.y - lave_c.y) * 0.5 * 0.4 * px_per_ly)
	assert_true(Rect2(Vector2.ZERO, sc.size).has_point(expected_diso_pt), "Diso must plot inside ShortRangeChart bounds")
	var picked: Dictionary = sc.find_nearest_system_to_screen(expected_diso_pt)
	assert_eq(str(picked.get("name", "")), "Diso", "Clicking projected Diso position must select Diso")

	# Verify hyperdrive engages to newly selected target
	sandbox.nav_chart.select_system(diso_sys)
	sandbox.nav_chart.close_chart()
	assert_false(sandbox.nav_chart.is_open(), "Closing chart must hide overlay")
	assert_false(sandbox.player.ui_input_blocked, "Closing chart must restore player flight input")

	sandbox.launch_sequence_active = false
	sandbox.hyperspace_state = FlightSandbox.HyperspaceState.IDLE
	sandbox._trigger_hyperspace_jump()
	assert_eq(sandbox.hyperspace_target_name, str(diso_sys.get("name", "Diso")), "Hyperspace must target system chosen in InflightNavChart")
	assert_eq(sandbox.hyperspace_state, FlightSandbox.HyperspaceState.CHARGING, "Hyperspace must enter CHARGING state")

	ustate.target_system_index = saved_target
	ustate.fuel_light_years = saved_fuel

