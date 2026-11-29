extends GutTest

## Headless test suite verifying deterministic 1984 BBC Micro Elite universe generation.

func test_tribonacci_single_twist() -> void:
	var initial_seeds := PackedInt32Array([0x5A4A, 0x0248, 0xB753])
	var twisted := EliteSeed.twist_once(initial_seeds)

	assert_eq(twisted[0], 0x0248, "s0 should shift to s1")
	assert_eq(twisted[1], 0xB753, "s1 should shift to s2")
	var expected_s2: int = (0x5A4A + 0x0248 + 0xB753) & 0xFFFF
	assert_eq(twisted[2], expected_s2, "s2 should be sum of 3 seeds mod 65536")

func test_galactic_hyperdrive_eight_jumps_loop() -> void:
	var initial_seeds := PackedInt32Array([0x5A4A, 0x0248, 0xB753])
	var current := initial_seeds.duplicate()

	for g in range(8):
		current = EliteSeed.galactic_hyperdrive(current)

	assert_eq(current[0], initial_seeds[0], "Galaxy jump 8 must return s0 to initial")
	assert_eq(current[1], initial_seeds[1], "Galaxy jump 8 must return s1 to initial")
	assert_eq(current[2], initial_seeds[2], "Galaxy jump 8 must return s2 to initial")

func test_galaxy_0_system_0_is_tibedied() -> void:
	var config := GameData.get_universe_config()
	var tokens := GameData.get_name_tokens()
	var initial_seeds := PackedInt32Array([0x5A4A, 0x0248, 0xB753])

	var tibedied := GalaxyGenerator.generate_system(initial_seeds, 0, 0, tokens, config)

	assert_eq(tibedied["name"], "Tibedied", "System 0, Galaxy 0 must be Tibedied")
	assert_eq(tibedied["coordinates"], Vector2i(2, 90), "Tibedied coordinates must be (2, 90)")
	assert_eq(tibedied["economy_index"], 2, "Tibedied economy must be Poor Industrial (2)")
	assert_eq(tibedied["government_index"], 1, "Tibedied government must be Feudal (1)")
	assert_eq(tibedied["tech_level"], 8, "Tibedied internal tech level must be 8")
	assert_eq(tibedied["tech_level_displayed"], 9, "Tibedied displayed tech level must be 9")
	assert_almost_eq(tibedied["population_billions"], 3.6, 0.01, "Tibedied population must be 3.6 billion")
	assert_eq(tibedied["productivity_m_cr"], 11520, "Tibedied productivity must be 11520 M Cr")
	assert_eq(tibedied["radius_km"], 4610, "Tibedied radius must be 4610 km")

func test_starting_system_lave_attributes() -> void:
	var config := GameData.get_universe_config()
	var tokens := GameData.get_name_tokens()
	var systems := GalaxyGenerator.generate_galaxy(0, config, tokens)

	assert_eq(systems.size(), 256, "Galaxy 0 must contain exactly 256 systems")

	var lave: Dictionary = systems[7]
	assert_eq(lave["name"], "Lave", "System 7 in Galaxy 0 must be Lave")
	assert_eq(lave["coordinates"], Vector2i(20, 173), "Lave coordinates must be (20, 173)")
	assert_eq(lave["economy_index"], 5, "Lave economy must be Rich Agricultural (5)")
	assert_eq(lave["government_index"], 3, "Lave government must be Dictatorship (3)")
	assert_eq(lave["tech_level"], 4, "Lave internal tech level must be 4")
	assert_eq(lave["tech_level_displayed"], 5, "Lave displayed tech level must be 5")
	assert_almost_eq(lave["population_billions"], 2.5, 0.01, "Lave population must be 2.5 billion")
	assert_eq(lave["productivity_m_cr"], 7000, "Lave productivity must be 7000 M Cr")
	assert_eq(lave["radius_km"], 4116, "Lave radius must be 4116 km")
	assert_eq(lave["species"], "Human Colonials", "Lave inhabitants must be Human Colonials")

func test_canonical_galaxy_0_spot_checks() -> void:
	var config := GameData.get_universe_config()
	var tokens := GameData.get_name_tokens()
	var systems := GalaxyGenerator.generate_galaxy(0, config, tokens)

	# Riedquat
	var riedquat: Dictionary = systems[46]
	assert_eq(riedquat["name"], "Riedquat", "System 46 must be Riedquat")
	assert_eq(riedquat["coordinates"], Vector2i(3, 181), "Riedquat coordinates must be (3, 181)")
	assert_eq(riedquat["government_index"], 0, "Riedquat must be Anarchy (0)")

	# Zaonce
	var zaonce: Dictionary = systems[129]
	assert_eq(zaonce["name"], "Zaonce", "System 129 must be Zaonce")
	assert_eq(zaonce["coordinates"], Vector2i(33, 185), "Zaonce coordinates must be (33, 185)")
	assert_eq(zaonce["government_index"], 7, "Zaonce must be Corporate State (7)")

	# Diso
	var diso: Dictionary = systems[147]
	assert_eq(diso["name"], "Diso", "System 147 must be Diso")
	assert_eq(diso["coordinates"], Vector2i(11, 174), "Diso coordinates must be (11, 174)")
	assert_eq(diso["government_index"], 6, "Diso must be Democracy (6)")

func test_eight_galaxies_total_count() -> void:
	var config := GameData.get_universe_config()
	var tokens := GameData.get_name_tokens()
	var total_systems: int = 0

	for g in range(8):
		var galaxy := GalaxyGenerator.generate_galaxy(g, config, tokens)
		assert_eq(galaxy.size(), 256, "Galaxy %d must contain 256 systems" % g)
		total_systems += galaxy.size()

	assert_eq(total_systems, 2048, "8 galaxies must total 2,048 star systems")

func test_starting_commander_state() -> void:
	var state := get_node_or_null("/root/UniverseState") as UniverseStateNode
	if not state:
		state = UniverseStateNode.new()
		add_child_autofree(state)

	state.reset_to_default_commander()
	state.refresh_galaxy_data()

	assert_eq(state.commander_name, "Jameson", "Default commander must be Jameson")
	assert_eq(state.credits, 100.0, "Starting credits must be 100.0 Cr")
	assert_eq(state.fuel_light_years, 7.0, "Starting fuel must be 7.0 LY")
	assert_eq(state.cargo_capacity_tonnes, 20, "Starting cargo capacity must be 20 tonnes")
	assert_eq(state.current_galaxy, 0, "Starting galaxy must be 0")
	assert_eq(state.current_system_index, 7, "Starting system index must be 7 (Lave)")
	assert_eq(state.get_combat_rank(), "Harmless", "Starting rank must be Harmless")
	assert_eq(state.get_legal_status_string(), "Clean", "Starting legal status must be Clean")

	var current_sys := state.get_current_system()
	assert_eq(current_sys.get("name", ""), "Lave", "Current system must be Lave")


func test_goat_soup_canonical_descriptions() -> void:
	var config := GameData.get_universe_config()
	var tokens := GameData.get_name_tokens()
	var systems := GalaxyGenerator.generate_galaxy(0, config, tokens)

	assert_eq(
		GoatSoup.generate_description(systems[7]),
		"Lave is most famous for its vast rain forests and the Lavian tree grub.",
		"Lave Goat Soup description must match 1984 BBC Micro text"
	)
	assert_eq(
		GoatSoup.generate_description(systems[191]),
		"Rigeti is a revolting dump.",
		"Rigeti Goat Soup description must match 1984 BBC Micro text"
	)
	assert_eq(
		GoatSoup.generate_description(systems[55]),
		"The planet Leesti is reasonably fabled for Zero-G Cricket and Leestian Evil Juice.",
		"Leesti Goat Soup description must match 1984 BBC Micro text"
	)
	assert_eq(
		GoatSoup.generate_description(systems[129]),
		"This planet is a tedious place.",
		"Zaonce Goat Soup description must match 1984 BBC Micro text"
	)

	var diso_1: String = GoatSoup.generate_description(systems[147])
	var diso_2: String = GoatSoup.generate_description(systems[147])
	assert_false(diso_1.is_empty(), "Diso must generate a non-empty Goat Soup description")
	assert_eq(diso_1, diso_2, "Goat Soup output must be deterministic across repeated calls")
