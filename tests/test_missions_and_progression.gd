extends GutTest

## Tests for Canonical Missions, Combat Rank Progression & Story Encounters.

var state: UniverseStateNode


func before_each() -> void:
	GameData.ensure_loaded()
	state = UniverseStateNode.new()
	add_child_autofree(state)
	state.reset_to_default_commander()


func test_missions_data_loaded_and_valid() -> void:
	var missions: Array = GameData.get_missions()
	assert_gt(missions.size(), 0, "Missions data should contain canonical missions")
	assert_eq(missions[0]["id"], "mission_1_constrictor", "Mission 1 should be Constrictor Hunt")
	assert_eq(missions[1]["id"], "mission_2_thargoid_plans", "Mission 2 should be Thargoid Plans")


func test_mission_1_eligibility_and_progression() -> void:
	# Initial state: 0 kills -> no mission available
	var avail: Dictionary = MissionManager.get_available_mission(state)
	assert_true(avail.is_empty(), "No mission should be available at 0 kills")

	# Set kills to 300 (Competent) -> Mission 1 becomes available
	state.kill_count = 300
	avail = MissionManager.get_available_mission(state)
	assert_false(avail.is_empty(), "Mission 1 should be available at 300 kills")
	assert_eq(avail.get("id"), "mission_1_constrictor")

	# Accept Mission 1
	var accepted: bool = MissionManager.accept_mission("mission_1_constrictor", state)
	assert_true(accepted, "Mission 1 should be accepted")
	assert_eq(MissionManager.get_active_mission(state).get("id"), "mission_1_constrictor")

	# Check encounter trigger
	var encounter: Dictionary = MissionManager.should_spawn_mission_target("DISO", state)
	assert_false(encounter.is_empty(), "Encounter should trigger at DISO")
	assert_eq(encounter.get("target_ship_id"), "constrictor")

	# Complete Mission 1
	var credits_before: float = state.credits
	var completed: Dictionary = MissionManager.complete_mission("mission_1_constrictor", state)
	assert_eq(completed.get("id"), "mission_1_constrictor")
	assert_eq(state.credits, credits_before + 5000.0, "Should award 5000 Cr reward")
	assert_true("mission_1_constrictor" in state.equipment.get("completed_missions", []))


func test_mission_2_eligibility_and_rewards() -> void:
	# Mark Mission 1 complete and set kills to 1500 (Dangerous) and Galaxy 1
	state.equipment["completed_missions"] = ["mission_1_constrictor"]
	state.kill_count = 1500
	state.current_galaxy = 1

	var avail: Dictionary = MissionManager.get_available_mission(state)
	assert_false(avail.is_empty(), "Mission 2 should be available")
	assert_eq(avail.get("id"), "mission_2_thargoid_plans")

	MissionManager.accept_mission("mission_2_thargoid_plans", state)
	var credits_before: float = state.credits
	MissionManager.complete_mission("mission_2_thargoid_plans", state)

	assert_eq(state.credits, credits_before + 10000.0, "Should award 10,000 Cr reward")
	assert_true(bool(state.equipment.get("energy_unit", false)), "Should award Naval Energy Unit")


func test_mission_witchspace_interdiction_uses_government_index_and_mission_2() -> void:
	state.equipment["completed_missions"] = ["mission_1_constrictor"]
	state.kill_count = 1500
	state.current_galaxy = 1
	MissionManager.accept_mission("mission_2_thargoid_plans", state)
	assert_true(MissionManager.check_witchspace_interdiction(state), "Mission 2 active must force Witchspace interdiction")

	# Verify non-mission call reads government_index (0 = Anarchy) cleanly
	state.equipment["active_mission_id"] = ""
	state.current_galaxy = 0
	state.refresh_galaxy_data()
	state.current_system_index = 46  # Riedquat (government_index = 0)
	var cur_sys: Dictionary = state.get_current_system()
	assert_eq(int(cur_sys.get("government_index", -1)), 0, "Riedquat must expose government_index 0")
	var interdict_res: Variant = MissionManager.check_witchspace_interdiction(state)
	assert_true(interdict_res is bool, "check_witchspace_interdiction must return bool")


func test_flight_sandbox_mission_1_and_2_completion() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	assert_not_null(ustate, "UniverseState autoload must exist")
	ustate.reset_to_default_commander()
	ustate.refresh_galaxy_data()

	# Setup Mission 1 in Diso (system 147)
	ustate.kill_count = 300
	ustate.current_system_index = 147  # Diso
	MissionManager.accept_mission("mission_1_constrictor", ustate)
	var cr_before_m1: float = ustate.credits

	var sandbox := (load("res://game/flight/flight_sandbox.tscn") as PackedScene).instantiate() as FlightSandbox
	add_child_autofree(sandbox)

	assert_not_null(sandbox.active_mission_target, "FlightSandbox must spawn active mission target in Diso")
	assert_eq(sandbox.active_mission_target.ship_id, "constrictor", "Mission 1 target must be constrictor")

	sandbox._on_ship_destroyed("constrictor", 0.0)
	assert_true("mission_1_constrictor" in ustate.equipment.get("completed_missions", []), "Destroying Constrictor must complete Mission 1")
	assert_almost_eq(ustate.credits, cr_before_m1 + 5000.0, 0.01, "Mission 1 completion must award 5000 Cr")

	# Setup Mission 2 & verify Witchspace victory completion
	ustate.kill_count = 1500
	ustate.current_galaxy = 1
	MissionManager.accept_mission("mission_2_thargoid_plans", ustate)
	var cr_before_m2: float = ustate.credits
	sandbox._exit_witchspace()
	assert_true("mission_2_thargoid_plans" in ustate.equipment.get("completed_missions", []), "Exiting Witchspace must complete Mission 2")
	assert_true(bool(ustate.equipment.get("energy_unit", false)), "Mission 2 completion must award Naval Energy Unit")
	assert_almost_eq(ustate.credits, cr_before_m2 + 10000.0, 0.01, "Mission 2 completion must award 10000 Cr")

	ustate.reset_to_default_commander()
	ustate.refresh_galaxy_data()
