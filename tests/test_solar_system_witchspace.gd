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

