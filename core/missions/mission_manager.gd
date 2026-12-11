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
		var req_prev: String = str(m.get("requires_completed_mission", ""))

		var kills_ok: bool = state.kill_count >= req_kills
		var jump_ok: bool = not req_jump or state.current_galaxy > 0
		var prev_ok: bool = req_prev.is_empty() or (req_prev in completed)

		if kills_ok and jump_ok and prev_ok:
			return m

	return {}


static func accept_mission(mission_id: String, state: UniverseStateNode) -> bool:
	var missions: Array = GameData.get_missions()
	for m in missions:
		if str(m["id"]) == mission_id:
			state.equipment["active_mission_id"] = mission_id
			if mission_id == "mission_3_supernova":
				state.supernova_active_system = state.current_system_index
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
			if mission_id == "mission_3_supernova":
				state.supernova_active_system = -1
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


static func generate_contracts_for_system(state: UniverseStateNode) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var data: Variant = GameData._load_json_file("res://data/missions.json")
	if not (data is Dictionary) or not data.has("procedural_contracts"):
		return out
	var templates: Array = data["procedural_contracts"]
	if templates.is_empty():
		return out

	var cur_sys: Dictionary = state.get_current_system()
	var cur_coords: Vector2i = cur_sys.get("coordinates", Vector2i.ZERO)
	var candidates: Array[Dictionary] = []
	for sys in state.current_galaxy_systems:
		if int(sys.get("index", -1)) == state.current_system_index:
			continue
		var sys_coords: Vector2i = sys.get("coordinates", Vector2i.ZERO)
		var d_ly: float = GalaxyGenerator.calculate_distance_ly(cur_coords, sys_coords)
		if d_ly >= 1.5 and d_ly <= state.max_fuel_light_years:
			candidates.append({"sys": sys, "dist": d_ly})

	if candidates.is_empty():
		return out

	for i in range(mini(templates.size(), 2)):
		var tmpl: Dictionary = templates[(state.current_system_index + i) % templates.size()]
		var pick: Dictionary = candidates[(state.current_system_index * 7 + i * 13) % candidates.size()]
		var tgt_sys: Dictionary = pick["sys"]
		var d_ly: float = float(pick["dist"])
		var reward: float = roundf(float(tmpl.get("reward_base_credits", 500.0)) + d_ly * float(tmpl.get("reward_per_ly", 120.0)))
		var tgt_name: String = str(tgt_sys.get("name", "UNKNOWN"))
		var faction: String = str(tmpl.get("faction", "GalCop"))
		var contact: String = str(tmpl.get("contact_name", "Station Liaison"))
		var brief: String = str(tmpl.get("briefing_template", "")).replace("{TARGET_SYSTEM}", tgt_name).replace("{DISTANCE_LY}", "%.1f" % d_ly).replace("{FACTION}", faction).replace("{CONTACT}", contact)
		var comp: String = str(tmpl.get("completion_template", "CONTRACT DELIVERED: {REWARD} Cr transferred.")).replace("{TARGET_SYSTEM}", tgt_name).replace("{REWARD}", "%.0f" % reward)
		out.append({
			"id": str(tmpl.get("id", "contract")) + "_" + str(tgt_sys.get("index", 0)),
			"title": str(tmpl.get("title", "Contract")),
			"type": str(tmpl.get("type", "courier")),
			"faction": faction,
			"contact_name": contact,
			"target_system_index": int(tgt_sys.get("index", 0)),
			"target_system_name": tgt_name,
			"distance_ly": d_ly,
			"reward_credits": reward,
			"cargo_tonnes": int(tmpl.get("cargo_tonnes", 0)),
			"briefing_text": brief,
			"completion_text": comp
		})
	return out


static func accept_contract(contract: Dictionary, state: UniverseStateNode) -> bool:
	if not state.active_contract.is_empty():
		return false
	state.active_contract = contract.duplicate(true)
	return true


static func check_contract_completion(state: UniverseStateNode) -> Dictionary:
	if state.active_contract.is_empty():
		return {}
	if state.current_system_index != int(state.active_contract.get("target_system_index", -1)):
		return {}
	var done: Dictionary = state.active_contract.duplicate(true)
	var reward: float = float(done.get("reward_credits", 0.0))
	state.credits += reward
	state.active_contract.clear()
	var eb: Node = state.get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("credits_changed"):
		eb.credits_changed.emit(state.credits)
	return done


static func advance_trumbles_on_jump(state: UniverseStateNode) -> void:
	if state.trumble_count <= 0:
		return
	var t_rules: Dictionary = GameData.get_trumble_rules()
	var max_t: int = int(t_rules.get("max_trumbles", 24))
	var food_eat: int = int(t_rules.get("food_consumed_per_jump", 1))
	state.trumble_count = mini(max_t, state.trumble_count * 2)
	var cur_food: int = int(state.cargo_inventory.get("food", 0))
	if cur_food > 0 and food_eat > 0:
		state.cargo_inventory["food"] = maxi(0, cur_food - food_eat)
	var eb: Node = state.get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("trumbles_changed"):
		eb.trumbles_changed.emit(state.trumble_count)


static func generate_market_rumors_for_system(state: UniverseStateNode) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state == null:
		return out
	var gnn: Dictionary = GameData.get_gnn_bulletins()
	var cfg: Dictionary = gnn.get("shortage_rumors", {})
	var templates: Array = cfg.get("templates", [])
	var pool: Array = cfg.get("commodity_pool", [])
	if templates.is_empty() or pool.is_empty():
		return out

	var cur_sys: Dictionary = state.get_current_system()
	if cur_sys.is_empty():
		return out
	var cur_coords: Vector2i = cur_sys.get("coordinates", Vector2i.ZERO)

	var candidates: Array[Dictionary] = []
	for sys in state.current_galaxy_systems:
		var idx: int = int(sys.get("index", -1))
		if idx == state.current_system_index:
			continue
		var d_ly: float = GalaxyGenerator.calculate_distance_ly(cur_coords, sys.get("coordinates", Vector2i.ZERO))
		if d_ly >= 1.2 and d_ly <= state.max_fuel_light_years:
			candidates.append({"sys": sys, "dist": d_ly})
	if candidates.is_empty():
		return out

	var mult_min: float = float(cfg.get("price_multiplier_min", 1.35))
	var mult_max: float = float(cfg.get("price_multiplier_max", 1.65))
	for i in range(mini(2, candidates.size())):
		var pick: Dictionary = candidates[(state.current_system_index * 5 + i * 11 + state.current_galaxy * 3) % candidates.size()]
		var tgt_sys: Dictionary = pick["sys"]
		var d_ly: float = float(pick["dist"])
		var comm_id: String = str(pool[(state.current_system_index * 3 + i * 7) % pool.size()])
		var comm_dict: Dictionary = GameData.get_commodity(comm_id)
		var comm_name: String = str(comm_dict.get("name", comm_id.capitalize()))
		var frac: float = float((state.current_system_index * 17 + i * 29) % 100) / 100.0
		var mult: float = snappedf(lerpf(mult_min, mult_max, frac), 0.05)
		var pct: int = int(roundf((mult - 1.0) * 100.0))
		var tgt_name: String = str(tgt_sys.get("name", "UNKNOWN"))
		var tmpl: String = str(templates[(state.current_system_index + i) % templates.size()])
		var headline: String = tmpl.replace("{COMMODITY}", comm_name).replace("{SYSTEM}", tgt_name.to_upper()).replace("{DIST}", "%.1f" % d_ly).replace("{PCT}", str(pct))
		var rumor := {
			"target_system_index": int(tgt_sys.get("index", 0)),
			"target_system_name": tgt_name,
			"distance_ly": d_ly,
			"commodity_id": comm_id,
			"commodity_name": comm_name,
			"price_multiplier": mult,
			"premium_pct": pct,
			"headline": headline
		}
		state.register_market_rumor(rumor)
		out.append(rumor)
	return out


static func generate_exploration_leads_for_system(state: UniverseStateNode) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state == null:
		return out
	var leads: Array = GameData.get_gnn_bulletins().get("exploration_leads", [])
	if leads.is_empty():
		return out
	var cur_sys: Dictionary = state.get_current_system()
	if cur_sys.is_empty():
		return out
	var cur_coords: Vector2i = cur_sys.get("coordinates", Vector2i.ZERO)

	var candidates: Array[Dictionary] = []
	for sys in state.current_galaxy_systems:
		var idx: int = int(sys.get("index", -1))
		if idx == state.current_system_index:
			continue
		var d_ly: float = GalaxyGenerator.calculate_distance_ly(cur_coords, sys.get("coordinates", Vector2i.ZERO))
		if d_ly >= 1.2 and d_ly <= state.max_fuel_light_years:
			candidates.append({"sys": sys, "dist": d_ly})
	if candidates.is_empty():
		return out

	for i in range(mini(2, leads.size())):
		var tmpl: Dictionary = leads[(state.current_system_index + i) % leads.size()]
		var pick: Dictionary = candidates[(state.current_system_index * 11 + i * 17 + 3) % candidates.size()]
		var tgt_sys: Dictionary = pick["sys"]
		var d_ly: float = float(pick["dist"])
		var reward: float = roundf(float(tmpl.get("reward_base_credits", 350.0)) + d_ly * float(tmpl.get("reward_per_ly", 80.0)))
		var tgt_name: String = str(tgt_sys.get("name", "UNKNOWN"))
		var brief: String = str(tmpl.get("briefing_template", "")).replace("{SYSTEM}", tgt_name.to_upper()).replace("{DIST}", "%.1f" % d_ly).replace("{REWARD}", "%.0f" % reward)
		out.append({
			"id": str(tmpl.get("id", "lead")) + "_" + str(tgt_sys.get("index", 0)),
			"type": str(tmpl.get("type", "derelict")),
			"title": str(tmpl.get("title", "Exploration Lead")),
			"target_system_index": int(tgt_sys.get("index", 0)),
			"target_system_name": tgt_name,
			"distance_ly": d_ly,
			"reward_credits": reward,
			"salvage_commodities": tmpl.get("salvage_commodities", ["alloys"]).duplicate(),
			"spawn_pirate_guard": bool(tmpl.get("spawn_pirate_guard", false)),
			"briefing_text": brief
		})
	return out


static func accept_exploration_lead(lead: Dictionary, state: UniverseStateNode) -> bool:
	if state == null or not state.active_exploration_lead.is_empty():
		return false
	state.active_exploration_lead = lead.duplicate(true)
	return true


static func complete_exploration_lead(state: UniverseStateNode) -> Dictionary:
	if state == null or state.active_exploration_lead.is_empty():
		return {}
	var done: Dictionary = state.active_exploration_lead.duplicate(true)
	var reward: float = float(done.get("reward_credits", 0.0))
	state.credits += reward
	state.active_exploration_lead.clear()
	var eb: Node = state.get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("credits_changed"):
		eb.credits_changed.emit(state.credits)
	return done
