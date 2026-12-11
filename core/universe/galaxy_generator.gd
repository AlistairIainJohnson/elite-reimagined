class_name GalaxyGenerator

## Pure procedural star system and galaxy generator for BBC Micro Elite.
## Implements routine TT24, cpl name generation, and system descriptions.

## Generates a single star system dictionary from three 16-bit seeds.
static func generate_system(seeds: PackedInt32Array, galaxy_index: int, system_index: int, name_tokens: Array, universe_config: Dictionary) -> Dictionary:
	var s0: int = seeds[0] & 0xFFFF
	var s1: int = seeds[1] & 0xFFFF
	var s2: int = seeds[2] & 0xFFFF

	var s0_lo: int = s0 & 0xFF
	var s0_hi: int = (s0 >> 8) & 0xFF
	var s1_lo: int = s1 & 0xFF
	var s1_hi: int = (s1 >> 8) & 0xFF
	var s2_lo: int = s2 & 0xFF
	var s2_hi: int = (s2 >> 8) & 0xFF

	# 1. System Name (cpl routine)
	var four_pairs: bool = (s0_lo & 0x40) != 0
	var pair_count: int = 4 if four_pairs else 3
	var cur_seeds: PackedInt32Array = seeds.duplicate()
	var raw_name: String = ""

	for i in range(pair_count):
		var hi: int = (cur_seeds[2] >> 8) & 0xFF
		var token_idx: int = hi & 0x1F
		if token_idx != 0 and token_idx < name_tokens.size():
			var token: String = str(name_tokens[token_idx])
			if token != "??" and token != "A?":
				raw_name += token
			elif token == "A?":
				raw_name += "A"
		cur_seeds = EliteSeed.twist_once(cur_seeds)

	var system_name: String = raw_name.capitalize()

	# 2. Coordinates (TT24)
	var x_coord: int = s1_hi
	var y_coord: int = s0_hi

	# 3. Economy (0..7) and Government (0..7)
	var economy_index: int = s0_hi & 0x07
	var government_index: int = (s1_lo >> 3) & 0x07
	# Anarchy (0) or Feudal (1) cannot have a rich economy
	if government_index <= 1:
		economy_index |= 0x02

	# 4. Tech Level (0..14 internal, 1..15 displayed on screen)
	var flipped_economy: int = economy_index ^ 7
	var tech_level: int = flipped_economy + (s1_hi & 0x03) + ((government_index + 1) >> 1)

	# 5. Population (0.1 to 7.1 billion)
	var population_tenth_billions: int = (tech_level * 4) + economy_index + government_index + 1

	# 6. Productivity (96 to 62480 M Cr)
	var productivity_m_cr: int = (flipped_economy + 3) * (government_index + 4) * population_tenth_billions * 8

	# 7. Average Radius (2816 to 6911 km)
	var radius_km: int = ((s2_hi & 0x0F) + 11) * 256 + s1_hi

	# 8. Species / Inhabitants
	var species_label: String = ""
	if (s2_lo & 0x80) == 0:
		species_label = "Human Colonials"
	else:
		var adj1_arr: Array = universe_config.get("species_adjectives_1", [])
		var adj2_arr: Array = universe_config.get("species_adjectives_2", [])
		var adj3_arr: Array = universe_config.get("species_adjectives_3", [])
		var names_arr: Array = universe_config.get("species_names", [])

		var adj1_idx: int = (s2_hi >> 2) & 0x07
		var adj2_idx: int = (s2_hi >> 5) & 0x07
		var adj3_idx: int = (s0_hi ^ s1_hi) & 0x07
		var name_idx: int = (adj3_idx + (s2_hi & 0x03)) & 0x07

		var species_parts: Array[String] = []
		if adj1_idx < adj1_arr.size():
			species_parts.append(str(adj1_arr[adj1_idx]).strip_edges())
		if adj2_idx < adj2_arr.size():
			species_parts.append(str(adj2_arr[adj2_idx]).strip_edges())
		if adj3_idx < adj3_arr.size():
			species_parts.append(str(adj3_arr[adj3_idx]).strip_edges())
		if name_idx < names_arr.size():
			species_parts.append(str(names_arr[name_idx]).strip_edges())

		species_label = " ".join(species_parts)

	var economies: Array = universe_config.get("economies", [])
	var governments: Array = universe_config.get("governments", [])

	var economy_str: String = economies[economy_index] if economy_index < economies.size() else "Unknown"
	var government_str: String = governments[government_index] if government_index < governments.size() else "Unknown"

	return {
		"name": system_name,
		"galaxy": galaxy_index,
		"index": system_index,
		"seeds": [s0, s1, s2],
		"coordinates": Vector2i(x_coord, y_coord),
		"economy_index": economy_index,
		"economy": economy_str,
		"government_index": government_index,
		"government": government_str,
		"tech_level": tech_level,
		"tech_level_displayed": tech_level + 1,
		"population_billions": population_tenth_billions / 10.0,
		"productivity_m_cr": productivity_m_cr,
		"radius_km": radius_km,
		"species": species_label
	}

## Calculates distance between two system coordinates in authentic BBC Light Years.
## Uses the canonical formula: dx = |x1 - x2|, dy = |y1 - y2| / 2.0, dist_ly = sqrt(dx^2 + dy^2) * 0.4.
static func calculate_distance_ly(pos_a: Vector2i, pos_b: Vector2i) -> float:
	var dx: float = float(abs(pos_a.x - pos_b.x))
	var dy: float = float(abs(pos_a.y - pos_b.y)) / 2.0
	var coord_dist: float = sqrt(dx * dx + dy * dy)
	return (coord_dist * 4.0) / 10.0

## Generates all 256 systems for a given galaxy index (0..7).
static func generate_galaxy(galaxy_index: int, universe_config: Dictionary, name_tokens: Array) -> Array:
	var seed_arr: Array = universe_config.get("galaxy_0_seed", [23114, 584, 46931])
	var cur_seeds: PackedInt32Array = PackedInt32Array([seed_arr[0], seed_arr[1], seed_arr[2]])

	# Advance to requested galaxy
	for g in range(galaxy_index):
		cur_seeds = EliteSeed.galactic_hyperdrive(cur_seeds)

	var systems: Array = []
	for i in range(256):
		var sys_data: Dictionary = generate_system(cur_seeds, galaxy_index, i, name_tokens, universe_config)
		systems.append(sys_data)
		cur_seeds = EliteSeed.twist_system(cur_seeds)

	return systems


## Finds the shortest multi-hop hyperspace route (list of system indices) within max_range_ly per jump.
static func find_hyperspace_route(systems: Array, from_idx: int, to_idx: int, max_range_ly: float = 7.0) -> Array[int]:
	var route: Array[int] = []
	if from_idx < 0 or from_idx >= systems.size() or to_idx < 0 or to_idx >= systems.size():
		return route
	if from_idx == to_idx:
		return [from_idx]

	var queue: Array[int] = [from_idx]
	var parent: Dictionary = {from_idx: -1}
	var found: bool = false

	while not queue.is_empty():
		var cur: int = queue.pop_front()
		if cur == to_idx:
			found = true
			break
		var cur_pos: Vector2i = systems[cur].get("coordinates", Vector2i.ZERO)
		for nxt in range(systems.size()):
			if parent.has(nxt):
				continue
			var nxt_pos: Vector2i = systems[nxt].get("coordinates", Vector2i.ZERO)
			if calculate_distance_ly(cur_pos, nxt_pos) <= max_range_ly:
				parent[nxt] = cur
				queue.append(nxt)

	if not found:
		return route

	var step: int = to_idx
	while step != -1:
		route.push_front(step)
		step = int(parent.get(step, -1))
	return route
