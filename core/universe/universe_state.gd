class_name UniverseStateNode
extends Node

## Autoload holding persistent universe state, active galaxy/system, and Commander Jameson profile.

var current_galaxy: int = 0
var current_system_index: int = 7  # Starts at Lave (index 7)
var target_system_index: int = 129 # Default target system (Diso in Galaxy 0)
var current_galaxy_systems: Array = []
var is_launching_from_station: bool = true

# Commander State
var commander_name: String = "Jameson"
var credits: float = 100.0
var fuel_light_years: float = 7.0
var max_fuel_light_years: float = 7.0
var cargo_capacity_tonnes: int = 20
var cargo_inventory: Dictionary = {}  # commodity_id -> count
var legal_status: int = 0  # 0 = Clean, 1..49 = Offender, 50+ = Fugitive
var kill_count: int = 0
var equipment: Dictionary = {}

# Settings Toggles
var classic_1984_mode: bool = false
var classic_wireframe_mode: bool = false
var expanded_equipment_enabled: bool = true

func _ready() -> void:
	reset_to_default_commander()
	refresh_galaxy_data()

func reset_to_default_commander() -> void:
	var rules: Dictionary = GameData.get_gameplay_rules()
	var starting: Dictionary = rules.get("starting_commander", {})

	commander_name = starting.get("name", "Jameson")
	credits = starting.get("credits", 100.0)
	fuel_light_years = starting.get("fuel_light_years", 7.0)
	max_fuel_light_years = starting.get("max_fuel_light_years", 7.0)
	cargo_capacity_tonnes = starting.get("cargo_capacity_tonnes", 20)
	current_galaxy = starting.get("galaxy", 0)
	current_system_index = starting.get("system_index", 7)
	legal_status = starting.get("legal_status", 0)
	kill_count = starting.get("kills", 0)
	equipment = starting.get("equipment", {}).duplicate(true)

	# Initialize empty cargo
	cargo_inventory.clear()
	for comm in GameData.get_commodities():
		cargo_inventory[comm["id"]] = 0

func refresh_galaxy_data() -> void:
	current_galaxy_systems = GalaxyGenerator.generate_galaxy(
		current_galaxy,
		GameData.get_universe_config(),
		GameData.get_name_tokens()
	)

func get_current_system() -> Dictionary:
	if current_system_index >= 0 and current_system_index < current_galaxy_systems.size():
		return current_galaxy_systems[current_system_index]
	return {}

func get_system_by_index(idx: int) -> Dictionary:
	if idx >= 0 and idx < current_galaxy_systems.size():
		return current_galaxy_systems[idx]
	return {}

func get_combat_rank() -> String:
	for r in GameData.get_ratings():
		if kill_count >= int(r["min_kills"]) and kill_count <= int(r["max_kills"]):
			return str(r["rank"])
	return "ELITE"

func get_legal_status_string() -> String:
	for s in GameData.get_legal_statuses():
		if legal_status >= int(s["min_legal"]) and legal_status <= int(s["max_legal"]):
			return str(s["status"])
	return "Fugitive"
