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
