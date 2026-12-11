extends GutTest

## test_ship_blueprints.gd - Unit Tests for 34 Canonical Ship Blueprints & 3D Visuals.


func before_each() -> void:
	ShipCatalog.clear_cache()


func test_catalog_contains_all_34_ships() -> void:
	var catalog := ShipCatalog.get_catalog()
	assert_false(catalog.is_empty(), "Ship catalog should not be empty")
	assert_eq(int(catalog.get("total_ships", 0)), 34, "Ship catalog must contain exactly 34 ships")
	
	var ids := ShipCatalog.get_all_ship_ids()
	assert_eq(ids.size(), 34, "Must retrieve exactly 34 ship IDs")
	
	var expected_keys := [
		"missile", "coriolis", "escape_pod", "plate", "canister",
		"boulder", "asteroid", "splinter", "shuttle", "transporter",
		"cobra_mk_3", "python", "boa", "anaconda", "rock_hermit",
		"viper", "sidewinder", "mamba", "krait", "adder",
		"gecko", "cobra_mk_1", "worm", "cobra_mk_3_p", "asp_mk_2",
		"python_p", "fer_de_lance", "moray", "thargoid", "thargon",
		"constrictor", "logo", "cougar", "dodo"
	]
	for key in expected_keys:
		assert_true(ids.has(key), "Catalog should contain ship ID '%s'" % key)


func test_cobra_mk_3_canonical_stats() -> void:
	var cobra := ShipCatalog.get_ship("cobra_mk_3")
	assert_not_null(cobra, "Cobra Mk III blueprint must exist")
	assert_eq(cobra.name, "Cobra Mk III")
	assert_eq(cobra.ship_class, "player")
	assert_eq(cobra.vertex_count, 28, "Cobra Mk III has 28 canonical vertices")
	assert_eq(cobra.edge_count, 38, "Cobra Mk III has 38 canonical edges")
	assert_eq(cobra.face_count, 13, "Cobra Mk III has 13 canonical faces")
	assert_eq(cobra.canisters_max, 3, "Demise canisters is 3")
	assert_eq(cobra.max_energy, 150, "Cobra Mk III max energy is 150")
	assert_eq(cobra.max_speed, 28, "Cobra Mk III max speed is 28")
	assert_eq(cobra.laser_power, 2, "Laser power is 2")
	assert_eq(cobra.missiles, 3, "Initial missiles byte value is 3")
	assert_true(cobra.newb_flags.get("escape_pod", false), "Cobra Mk III has escape pod flag")
	assert_true(cobra.newb_flags.get("innocent", false), "Cobra Mk III has innocent bystander flag")


func test_coriolis_and_dodo_stations() -> void:
	var coriolis := ShipCatalog.get_ship("coriolis")
	assert_not_null(coriolis, "Coriolis blueprint must exist")
	assert_eq(coriolis.ship_class, "station")
	assert_eq(coriolis.vertex_count, 16)
	assert_eq(coriolis.edge_count, 28)
	assert_eq(coriolis.face_count, 14)
	
	var dodo := ShipCatalog.get_ship("dodo")
	assert_not_null(dodo, "Dodo blueprint must exist")
	assert_eq(dodo.ship_class, "station")
	assert_eq(dodo.vertex_count, 24)
	assert_eq(dodo.edge_count, 34)
	assert_eq(dodo.face_count, 12)


func test_all_34_ships_load_valid_blueprints() -> void:
	var ids := ShipCatalog.get_all_ship_ids()
	for ship_id in ids:
		var bp := ShipCatalog.get_ship(ship_id)
		assert_not_null(bp, "Blueprint for '%s' should load" % ship_id)
		assert_gt(bp.vertex_count, 0, "%s must have vertices" % ship_id)
		assert_gt(bp.edge_count, 0, "%s must have edges" % ship_id)
		assert_gt(bp.face_count, 0, "%s must have faces" % ship_id)
		assert_true(ResourceLoader.exists(bp.mesh_path), "Mesh path %s must exist for %s" % [bp.mesh_path, ship_id])


func test_ship_visual_instantiation_and_sockets() -> void:
	var visual := ShipVisual.new()
	add_child_autofree(visual)
	var loaded := visual.load_ship("cobra_mk_3")
	assert_true(loaded, "Cobra Mk III visual must load successfully")
	assert_not_null(visual.model_root, "Model root must be instantiated")
	assert_not_null(visual.hull_node, "Hull mesh node must be present")
	assert_not_null(visual.wireframe_node, "Wireframe line mesh node must be present")
	assert_not_null(visual.laser_muzzle_node, "LaserMuzzle socket must be present")
	assert_not_null(visual.engine_glow_node, "EngineGlow socket must be present")


func test_ship_visual_wireframe_toggle() -> void:
	var visual := ShipVisual.new()
	add_child_autofree(visual)
	visual.load_ship("cobra_mk_3")
	
	# PBR standard mode
	visual.set_model_detail(UniverseStateNode.ModelDetail.STANDARD)
	visual.set_wireframe_mode(false)
	assert_true(visual.hull_node.visible, "Hull node should be visible in PBR Standard mode")
	assert_false(visual.wireframe_node.visible, "Wireframe node should be hidden in PBR mode")
	if visual.engine_glow_node != null:
		assert_true(visual.engine_glow_node.visible, "Engine glow should be visible in PBR mode")
	
	# Classic 1984 wireframe mode
	visual.set_wireframe_mode(true)
	assert_false(visual.hull_node.visible, "Hull node should be hidden in Wireframe mode")
	assert_true(visual.wireframe_node.visible, "Wireframe node should be visible in Wireframe mode")
	if visual.engine_glow_node != null:
		assert_false(visual.engine_glow_node.visible, "Engine glow should be hidden in Wireframe mode")


func test_ship_visual_event_bus_wireframe_toggle() -> void:
	var visual := ShipVisual.new()
	add_child_autofree(visual)
	visual.load_ship("cobra_mk_3")

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb != null and eb.has_signal("wireframe_mode_toggled"):
		eb.wireframe_mode_toggled.emit(true)
		assert_true(visual.wireframe_mode, "ShipVisual wireframe_mode should update to true on EventBus signal")
		assert_true(visual.wireframe_node.visible, "Wireframe node should be visible")
		assert_false(visual.hull_node.visible, "Hull node should be hidden")

		eb.wireframe_mode_toggled.emit(false)
		assert_false(visual.wireframe_mode, "ShipVisual wireframe_mode should update to false on EventBus signal")
		assert_false(visual.wireframe_node.visible, "Wireframe node should be hidden")
		var any_hull_visible: bool = visual.hull_node.visible or (visual.hull_high_node != null and visual.hull_high_node.visible)
		assert_true(any_hull_visible, "A hull node should be visible in PBR mode")


func test_station_docking_slot_socket() -> void:
	var visual := ShipVisual.new()
	add_child_autofree(visual)
	var loaded := visual.load_ship("coriolis")
	assert_true(loaded, "Coriolis station visual must load")
	assert_not_null(visual.docking_slot_node, "DockingSlot socket must be present on Coriolis")


func test_ship_visual_high_poly_detail_toggle() -> void:
	for sid in ["cobra_mk_3", "coriolis", "asteroid", "thargoid", "thargon"]:
		var visual := ShipVisual.new()
		add_child_autofree(visual)
		assert_true(visual.load_ship(sid), "%s should load" % sid)
		assert_not_null(visual.hull_node, "%s must have Hull" % sid)
		assert_not_null(visual.hull_high_node, "%s must have HullHigh" % sid)

		visual.set_render_mode(UniverseStateNode.RenderMode.PBR)
		visual.set_model_detail(UniverseStateNode.ModelDetail.STANDARD)
		assert_true(visual.hull_node.visible)
		assert_false(visual.hull_high_node.visible)

		visual.set_model_detail(UniverseStateNode.ModelDetail.HIGH_POLY)
		assert_false(visual.hull_node.visible)
		assert_true(visual.hull_high_node.visible)

		# HIDDEN_LINE must always use standard Hull occluder and hide HullHigh
		visual.set_render_mode(UniverseStateNode.RenderMode.HIDDEN_LINE)
		assert_true(visual.hull_node.visible)
		assert_false(visual.hull_high_node.visible)
