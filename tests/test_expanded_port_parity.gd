class_name TestExpandedPortParity
extends GutTest

## Unit & integration tests for Expanded Port Parity:
## 1. 3-Mode Render Cycling (PBR -> Wireframe -> Hidden-Line) & SaveManager roundtrip
## 2. Expanded NPC Traffic Pool, Cougar Cloaking, Inert Thargons
## 3. Player Cloaking Device & ECM Jammer
## 4. Supernova Mission, Procedural Contracts, Trumbles & Multi-Hop Route Planner


func before_each() -> void:
	GameData.ensure_loaded()


func test_render_mode_cycling_and_hlr_occluder() -> void:
	var ustate := UniverseStateNode.new()
	add_child_autofree(ustate)
	assert_eq(ustate.render_mode, UniverseStateNode.RenderMode.PBR)

	assert_eq(ustate.cycle_render_mode(), UniverseStateNode.RenderMode.WIREFRAME)
	assert_true(ustate.classic_wireframe_mode)
	assert_eq(ustate.cycle_render_mode(), UniverseStateNode.RenderMode.HIDDEN_LINE)
	assert_true(ustate.classic_wireframe_mode)
	assert_eq(ustate.cycle_render_mode(), UniverseStateNode.RenderMode.PBR)
	assert_false(ustate.classic_wireframe_mode)

	var sv := ShipVisual.new()
	add_child_autofree(sv)
	assert_true(sv.load_ship("cobra_mk_3"))

	sv.set_render_mode(UniverseStateNode.RenderMode.HIDDEN_LINE)
	assert_true(sv.hull_node.visible, "HLR mode must keep hull visible as black occluder")
	assert_not_null(sv.hull_node.material_override, "HLR mode must apply black occluder material")
	assert_true(sv.wireframe_node.visible, "HLR mode must show wireframe lines")
	assert_lt(sv.hull_node.scale.x, 1.0, "HLR occluder should be slightly inset to prevent Z-fighting")

	sv.set_render_mode(UniverseStateNode.RenderMode.PBR)
	assert_null(sv.hull_node.material_override, "PBR mode must restore default materials")
	assert_false(sv.wireframe_node.visible, "PBR mode must hide wireframe")


func test_cougar_cloaking_and_inert_thargon() -> void:
	var cougar := AIShip.new()
	cougar.ship_id = "cougar"
	cougar.ship_role = "cougar"
	add_child_autofree(cougar)
	assert_true(cougar.has_cloaking_device, "Cougar must have cloaking device")
	assert_true(cougar.is_cloaked, "Cougar should start cloaked")

	cougar.take_damage(10.0, Vector3.ZERO)
	assert_false(cougar.is_cloaked, "Cougar must decloak when taking damage")

	var mother := AIShip.new()
	mother.ship_id = "thargoid"
	mother.ship_role = "thargoid"
	add_child_autofree(mother)

	var drone := AIShip.new()
	drone.ship_id = "thargon"
	drone.ship_role = "thargon"
	drone.parent_mothership = mother
	add_child_autofree(drone)
	assert_false(drone.is_inert)

	drone.become_inert()
	assert_true(drone.is_inert, "Orphaned Thargon must become inert and scoopable")
	assert_false(drone.is_hostile)
	assert_true(drone.is_in_group("inert_thargons"))


func test_player_cloak_and_ecm_jammer() -> void:
	var ustate := get_node_or_null("/root/UniverseState") as UniverseStateNode
	assert_not_null(ustate)
	ustate.reset_to_default_commander()
	ustate.equipment["cloaking_device"] = true
	ustate.equipment["ecm_jammer"] = true

	var ps := PlayerShip.new()
	add_child_autofree(ps)
	ps.toggle_cloak()
	assert_true(ps.is_cloaked, "Player cloak should engage when installed")

	ps.toggle_ecm_jammer()
	assert_true(ps.is_ecm_jammer_active(), "Player ECM jammer should activate when installed")

	# Verify jammer blocks AI ECM countermeasure
	var ai := AIShip.new()
	ai.ship_id = "viper"
	add_child_autofree(ai)
	ai.has_ecm = true

	var missile := GuidedMissile.new()
	add_child_autofree(missile)
	missile.shooter = ps
	assert_false(ai.try_ecm_countermeasure(missile, true), "ECM Jammer must block enemy ECM")


func test_supernova_contracts_trumbles_and_route_planner() -> void:
	var ustate := UniverseStateNode.new()
	add_child_autofree(ustate)

	# 1. Multi-hop route planner beyond 7.0 LY
	var far_idx: int = 0
	var lave_pos: Vector2i = ustate.current_galaxy_systems[7].get("coordinates", Vector2i.ZERO)
	for i in range(ustate.current_galaxy_systems.size()):
		var p: Vector2i = ustate.current_galaxy_systems[i].get("coordinates", Vector2i.ZERO)
		if GalaxyGenerator.calculate_distance_ly(lave_pos, p) > 15.0:
			far_idx = i
			break
	var route: Array[int] = GalaxyGenerator.find_hyperspace_route(ustate.current_galaxy_systems, 7, far_idx, 7.0)
	assert_gt(route.size(), 2, "Route between Lave (7) and far system (%d) should plan multiple hops" % far_idx)
	assert_eq(route[0], 7)
	assert_eq(route[route.size() - 1], far_idx)

	# 2. Supernova mission eligibility & completion
	ustate.equipment["completed_missions"] = ["mission_1_constrictor", "mission_2_thargoid_plans"]
	ustate.kill_count = 1600
	var avail: Dictionary = MissionManager.get_available_mission(ustate)
	assert_eq(str(avail.get("id", "")), "mission_3_supernova")
	assert_true(MissionManager.accept_mission("mission_3_supernova", ustate))
	assert_eq(ustate.supernova_active_system, ustate.current_system_index)
	var done_sn: Dictionary = MissionManager.complete_mission("mission_3_supernova", ustate)
	assert_eq(str(done_sn.get("id", "")), "mission_3_supernova")
	assert_true(bool(ustate.equipment.get("cloaking_device", false)))

	# 3. Procedural contracts
	var contracts: Array[Dictionary] = MissionManager.generate_contracts_for_system(ustate)
	assert_gt(contracts.size(), 0, "Should generate procedural contracts")
	assert_true(MissionManager.accept_contract(contracts[0], ustate))
	ustate.current_system_index = int(contracts[0]["target_system_index"])
	var done_c: Dictionary = MissionManager.check_contract_completion(ustate)
	assert_false(done_c.is_empty(), "Contract should complete upon arriving at target system")

	# 4. Trumbles reproduction & food consumption
	ustate.trumble_count = 2
	ustate.cargo_inventory["food"] = 3
	MissionManager.advance_trumbles_on_jump(ustate)
	assert_eq(ustate.trumble_count, 4)
	assert_eq(int(ustate.cargo_inventory["food"]), 2)

	# 5. GNN bulletins loaded
	var gnn: Dictionary = GameData.get_gnn_bulletins()
	assert_true(gnn.has("general_templates"))


func test_bulletin_board_market_rumors_and_exploration_leads() -> void:
	var ustate := UniverseStateNode.new()
	add_child_autofree(ustate)

	# 1. Generate market shortage rumors & verify live price spike at target system
	var rumors: Array[Dictionary] = MissionManager.generate_market_rumors_for_system(ustate)
	assert_gt(rumors.size(), 0, "Should generate dockside shortage rumors")
	var r0: Dictionary = rumors[0]
	var comm_id: String = str(r0["commodity_id"])
	var tgt_idx: int = int(r0["target_system_index"])
	var mult: float = float(r0["price_multiplier"])
	assert_gt(mult, 1.2, "Shortage rumor must apply a meaningful price multiplier")

	var comm_dict: Dictionary = GameData.get_commodity(comm_id)
	var base_price: float = MarketEngine.calculate_price(comm_dict, 2, 42)
	ustate.current_system_index = tgt_idx
	var eff_price: float = TradeManager.get_effective_price(comm_dict, 2, 42, ustate)
	assert_gt(eff_price, base_price, "Effective price at rumor target system should exceed base market price")

	# 2. Generate, accept, and complete an exploration lead
	var leads: Array[Dictionary] = MissionManager.generate_exploration_leads_for_system(ustate)
	assert_gt(leads.size(), 0, "Should generate exploration/salvage leads")
	assert_true(MissionManager.accept_exploration_lead(leads[0], ustate))
	assert_false(ustate.active_exploration_lead.is_empty())
	var prev_cr: float = ustate.credits
	var done_lead: Dictionary = MissionManager.complete_exploration_lead(ustate)
	assert_false(done_lead.is_empty(), "Exploration lead should complete and pay bonus")
	assert_gt(ustate.credits, prev_cr, "Credits should increase by survey bonus")
	assert_true(ustate.active_exploration_lead.is_empty())
