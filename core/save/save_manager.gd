class_name SaveManager
extends RefCounted

## Manages multi-slot JSON commander save files and auto-save persistence.

const SAVE_DIR: String = "user://saves/"

static func _ensure_save_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)

static func get_slot_path(slot_id: String) -> String:
	return SAVE_DIR + "slot_%s.json" % slot_id

static func has_save(slot_id: String) -> bool:
	return FileAccess.file_exists(get_slot_path(slot_id))

static func save_game(slot_id: String, state: UniverseStateNode) -> bool:
	_ensure_save_dir()
	var path := get_slot_path(slot_id)

	var cur_sys: Dictionary = state.get_current_system()
	var save_data: Dictionary = {
		"version": 1,
		"timestamp": Time.get_datetime_string_from_system(true),
		"commander_name": state.commander_name,
		"credits": state.credits,
		"fuel_light_years": state.fuel_light_years,
		"max_fuel_light_years": state.max_fuel_light_years,
		"cargo_capacity_tonnes": state.cargo_capacity_tonnes,
		"cargo_inventory": state.cargo_inventory.duplicate(true),
		"galaxy": state.current_galaxy,
		"system_index": state.current_system_index,
		"system_name": cur_sys.get("name", "Unknown"),
		"legal_status": state.legal_status,
		"kill_count": state.kill_count,
		"combat_rank": state.get_combat_rank(),
		"equipment": state.equipment.duplicate(true),
		"trumble_count": state.trumble_count,
		"active_contract": state.active_contract.duplicate(true),
		"active_market_rumors": state.active_market_rumors.duplicate(true),
		"active_exploration_lead": state.active_exploration_lead.duplicate(true),
		"supernova_active_system": state.supernova_active_system,
		"settings": {
			"classic_1984_mode": state.classic_1984_mode,
			"classic_wireframe_mode": state.classic_wireframe_mode,
			"render_mode": state.render_mode,
			"model_detail": state.model_detail,
			"expanded_equipment_enabled": state.expanded_equipment_enabled,
			"easy_mode_enabled": state.easy_mode_enabled,
			"easy_damage_reduction_enabled": state.easy_damage_reduction_enabled,
			"easy_station_speed_enabled": state.easy_station_speed_enabled
		}
	}

	var json_str := JSON.stringify(save_data, "  ")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		push_error("SaveManager: Failed to open save file for writing at %s" % path)
		return false

	file.store_string(json_str)
	return true

static func load_game(slot_id: String, state: UniverseStateNode) -> bool:
	var path := get_slot_path(slot_id)
	if not FileAccess.file_exists(path):
		push_error("SaveManager: No save found at %s" % path)
		return false

	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		push_error("SaveManager: Failed to open save file at %s" % path)
		return false

	var text := file.get_as_text()
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK or not (json.data is Dictionary):
		push_error("SaveManager: Invalid JSON save at %s" % path)
		return false

	var data: Dictionary = json.data
	state.commander_name = data.get("commander_name", "Jameson")
	state.credits = float(data.get("credits", 100.0))
	state.fuel_light_years = float(data.get("fuel_light_years", 7.0))
	state.max_fuel_light_years = float(data.get("max_fuel_light_years", 7.0))
	state.cargo_capacity_tonnes = int(data.get("cargo_capacity_tonnes", 20))
	state.cargo_inventory = data.get("cargo_inventory", {}).duplicate(true)
	state.current_galaxy = int(data.get("galaxy", 0))
	state.current_system_index = int(data.get("system_index", 7))
	state.legal_status = int(data.get("legal_status", 0))
	state.kill_count = int(data.get("kill_count", 0))
	state.equipment = data.get("equipment", {}).duplicate(true)
	state.trumble_count = int(data.get("trumble_count", 0))
	state.active_contract = data.get("active_contract", {}).duplicate(true)
	state.active_market_rumors.clear()
	for r in data.get("active_market_rumors", []):
		if r is Dictionary:
			state.active_market_rumors.append((r as Dictionary).duplicate(true))
	state.active_exploration_lead = data.get("active_exploration_lead", {}).duplicate(true)
	state.supernova_active_system = int(data.get("supernova_active_system", -1))

	var settings: Dictionary = data.get("settings", {})
	state.classic_1984_mode = bool(settings.get("classic_1984_mode", false))
	if settings.has("render_mode"):
		state.render_mode = int(settings.get("render_mode", UniverseStateNode.RenderMode.PBR))
	else:
		state.classic_wireframe_mode = bool(settings.get("classic_wireframe_mode", false))
	if settings.has("model_detail"):
		state.set_model_detail(int(settings.get("model_detail", UniverseStateNode.ModelDetail.STANDARD)))
	state.expanded_equipment_enabled = bool(settings.get("expanded_equipment_enabled", true))
	state.easy_mode_enabled = bool(settings.get("easy_mode_enabled", false))
	state.easy_damage_reduction_enabled = bool(settings.get("easy_damage_reduction_enabled", true))
	state.easy_station_speed_enabled = bool(settings.get("easy_station_speed_enabled", true))

	state.refresh_galaxy_data()

	var eb: Node = state.get_node_or_null("/root/EventBus")
	if eb:
		eb.credits_changed.emit(state.credits)
		eb.system_changed.emit(state.current_galaxy, state.current_system_index)
		eb.legal_status_changed.emit(state.legal_status, state.get_legal_status_string())
		eb.rank_promoted.emit(state.get_combat_rank())

	return true

static func get_slot_metadata(slot_id: String) -> Dictionary:
	var path := get_slot_path(slot_id)
	if not FileAccess.file_exists(path):
		return {}

	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return {}

	var text := file.get_as_text()
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {}

	var d: Dictionary = json.data
	return {
		"slot_id": slot_id,
		"commander_name": d.get("commander_name", "Unknown"),
		"credits": float(d.get("credits", 0.0)),
		"system_name": d.get("system_name", "Unknown"),
		"combat_rank": d.get("combat_rank", "Harmless"),
		"timestamp": d.get("timestamp", "")
	}

static func list_slots() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for slot_id in ["1", "2", "3", "autosave"]:
		var meta := get_slot_metadata(slot_id)
		if not meta.is_empty():
			list.append(meta)
		else:
			list.append({"slot_id": slot_id, "empty": true})
	return list
