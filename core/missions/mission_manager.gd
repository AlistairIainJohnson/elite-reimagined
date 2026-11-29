class_name MissionManager
extends RefCounted

## Mission Manager for Elite Reimagined.
## Manages canonical special missions:
## 1. Mission 1: The Constrictor Hunt (Kill count >= 256)
## 2. Mission 2: Thargoid Invasion & Classified Plans (Kill count >= 1280)
## Zero hardcoded mission parameters; data loaded from data/missions.json.

signal mission_briefing_triggered(mission: Dictionary)
signal mission_completed(mission: Dictionary)


static func get_available_mission(state: UniverseStateNode) -> Dictionary:
	var missions: Array = GameData.get_missions()
	var completed: Array = state.equipment.get("completed_missions", [])
	var active: String = str(state.equipment.get("active_mission_id", ""))

	if active != "":
		return {}

	for m in missions:
		var m_id: String = str(m["id"])
		if m_id in completed:
			continue
		var req_kills: int = int(m.get("min_kills", 0))
		var req_jump: bool = bool(m.get("requires_galactic_jump", false))

		var kills_ok: bool = state.kill_count >= req_kills
		var jump_ok: bool = not req_jump or state.current_galaxy > 0

		if kills_ok and jump_ok:
			return m

	return {}


static func accept_mission(mission_id: String, state: UniverseStateNode) -> bool:
	var missions: Array = GameData.get_missions()
	for m in missions:
		if str(m["id"]) == mission_id:
			state.equipment["active_mission_id"] = mission_id
			var eb: Node = state.get_node_or_null("/root/EventBus")
			if eb and eb.has_signal("mission_accepted"):
				eb.mission_accepted.emit(mission_id)
			return true
	return false


static func get_active_mission(state: UniverseStateNode) -> Dictionary:
	var active_id: String = str(state.equipment.get("active_mission_id", ""))
	if active_id == "":
		return {}
	for m in GameData.get_missions():
		if str(m["id"]) == active_id:
			return m
	return {}


static func complete_mission(mission_id: String, state: UniverseStateNode) -> Dictionary:
	var missions: Array = GameData.get_missions()
	for m in missions:
		if str(m["id"]) == mission_id:
			state.equipment["active_mission_id"] = ""
			var completed: Array = state.equipment.get("completed_missions", [])
			if mission_id not in completed:
				completed.append(mission_id)
			state.equipment["completed_missions"] = completed

			# Award credits & equipment
			var reward_cr: float = float(m.get("reward_credits", 0.0))
			state.credits += reward_cr

			var reward_item: String = str(m.get("reward_item", ""))
			if reward_item != "":
				state.equipment[reward_item] = true

			var eb: Node = state.get_node_or_null("/root/EventBus")
			if eb:
				if eb.has_signal("credits_changed"):
					eb.credits_changed.emit(state.credits)
				if eb.has_signal("mission_completed"):
					eb.mission_completed.emit(mission_id, reward_cr)

			return m
	return {}


static func should_spawn_mission_target(system_name: String, state: UniverseStateNode) -> Dictionary:
	var active: Dictionary = get_active_mission(state)
	if active.is_empty():
		return {}

	var target_hint: String = str(active.get("target_system_hint", "")).to_upper()
	if target_hint == "ANY" or target_hint == "WITCHSPACE" or target_hint == system_name.to_upper():
		return active

	return {}


static func check_witchspace_interdiction(state: UniverseStateNode) -> bool:
	# Chance of Thargoid Witchspace ambush during hyperspace jumps
	var active: Dictionary = get_active_mission(state)
	if not active.is_empty() and str(active.get("target_system_hint", "")) == "WITCHSPACE":
		return true

	# Small ambient probability (5% chance in dangerous/anarchy systems, 1% elsewhere)
	var cur_sys: Dictionary = state.get_current_system()
	var gov: int = int(cur_sys.get("government_index", 0))
	var base_chance: float = 0.05 if gov == 0 else 0.01
	return randf() < base_chance
