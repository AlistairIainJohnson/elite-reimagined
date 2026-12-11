class_name UniverseStateNode
extends Node

## Autoload holding persistent universe state, active galaxy/system, and Commander Jameson profile.

enum RenderMode {
	PBR = 0,
	WIREFRAME = 1,
	HIDDEN_LINE = 2
}

enum ModelDetail {
	STANDARD = 0,
	HIGH_POLY = 1
}

var current_galaxy: int = 0
var current_system_index: int = 7  # Starts at Lave (index 7)
var target_system_index: int = 129 # Default target system (Diso in Galaxy 0)
var current_galaxy_systems: Array = []
var is_launching_from_station: bool = true
var docked_at_hermit: bool = false

# Commander State
var commander_name: String = "Jameson"
var credits: float = 100.0
var fuel_light_years: float = 7.0
var max_fuel_light_years: float = 7.0
var cargo_capacity_tonnes: int = 20
var cargo_inventory: Dictionary = {}  # commodity_id -> count
var station_market_stock: Dictionary = {}  # commodity_id -> remaining units in current station market
var legal_status: int = 0  # 0 = Clean, 1..49 = Offender, 50+ = Fugitive
var kill_count: int = 0
var equipment: Dictionary = {}
var trumble_count: int = 0
var active_contract: Dictionary = {}
var active_market_rumors: Array[Dictionary] = []
var active_exploration_lead: Dictionary = {}
var supernova_active_system: int = -1

# Settings Toggles
var classic_1984_mode: bool = false
var render_mode: int = RenderMode.PBR:
	set(val):
		render_mode = clampi(val, RenderMode.PBR, RenderMode.HIDDEN_LINE)
		classic_wireframe_mode = (render_mode != RenderMode.PBR)
var classic_wireframe_mode: bool = false:
	set(val):
		classic_wireframe_mode = val
		var expected_non_pbr: bool = (render_mode != RenderMode.PBR)
		if val != expected_non_pbr:
			render_mode = RenderMode.WIREFRAME if val else RenderMode.PBR
var expanded_equipment_enabled: bool = true
var model_detail: int = ModelDetail.STANDARD if OS.has_feature("web") else ModelDetail.HIGH_POLY

# Easy Mode Toggles
var easy_mode_enabled: bool = false
var easy_damage_reduction_enabled: bool = true
var easy_station_speed_enabled: bool = true


func set_model_detail(level: int) -> void:
	model_detail = clampi(level, ModelDetail.STANDARD, ModelDetail.HIGH_POLY)
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb != null and eb.has_signal("model_detail_changed"):
		eb.model_detail_changed.emit(model_detail)


func cycle_render_mode() -> int:
	set_render_mode((render_mode + 1) % 3)
	return render_mode


func set_render_mode(new_mode: int) -> void:
	render_mode = clampi(new_mode, RenderMode.PBR, RenderMode.HIDDEN_LINE)
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb != null:
		if eb.has_signal("render_mode_changed"):
			eb.render_mode_changed.emit(render_mode)
		if eb.has_signal("wireframe_mode_toggled"):
			eb.wireframe_mode_toggled.emit(render_mode != RenderMode.PBR)


func get_render_mode_label() -> String:
	match render_mode:
		RenderMode.WIREFRAME:
			return "RETRO 1984 WIREFRAME"
		RenderMode.HIDDEN_LINE:
			return "HIDDEN-LINE WIREFRAME"
		_:
			return "MODERN FACETED PBR"


func grant_easy_mode_cash() -> void:
	var rules: Dictionary = GameData.get_easy_mode_rules()
	var cash_grant: float = float(rules.get("bonus_cash_grant", 100000.0))
	credits = maxf(credits, cash_grant)
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb != null and eb.has_signal("credits_changed"):
		eb.credits_changed.emit(credits)


func get_incoming_damage_multiplier() -> float:
	if easy_mode_enabled and easy_damage_reduction_enabled:
		var rules: Dictionary = GameData.get_easy_mode_rules()
		return float(rules.get("incoming_damage_multiplier", 0.5))
	return 1.0


func get_station_speed_multiplier() -> float:
	if easy_mode_enabled and easy_station_speed_enabled:
		var rules: Dictionary = GameData.get_easy_mode_rules()
		return float(rules.get("station_speed_limit_multiplier", 2.0))
	return 1.0


func get_docking_speed_multiplier() -> float:
	if easy_mode_enabled and easy_station_speed_enabled:
		var rules: Dictionary = GameData.get_easy_mode_rules()
		return float(rules.get("docking_speed_multiplier", 2.0))
	return 1.0


func _ready() -> void:
	var env_detail := OS.get_environment("ELITE_MODEL_DETAIL")
	if env_detail == "standard":
		model_detail = ModelDetail.STANDARD
	elif env_detail == "high":
		model_detail = ModelDetail.HIGH_POLY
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
	trumble_count = 0
	active_contract.clear()
	active_market_rumors.clear()
	active_exploration_lead.clear()
	supernova_active_system = -1
	docked_at_hermit = false

	# Initialize empty cargo
	cargo_inventory.clear()
	station_market_stock.clear()
	for comm in GameData.get_commodities():
		cargo_inventory[comm["id"]] = 0


func init_station_market(system_economy: int, market_rnd: int) -> void:
	station_market_stock.clear()
	for comm in GameData.get_commodities():
		var comm_id: String = str(comm.get("id", ""))
		if comm_id != "":
			station_market_stock[comm_id] = MarketEngine.calculate_quantity(comm, system_economy, market_rnd)


func register_market_rumor(rumor: Dictionary) -> void:
	var tgt_idx: int = int(rumor.get("target_system_index", -1))
	var comm_id: String = str(rumor.get("commodity_id", ""))
	if tgt_idx < 0 or comm_id.is_empty():
		return
	for i in range(active_market_rumors.size()):
		var r: Dictionary = active_market_rumors[i]
		if int(r.get("target_system_index", -1)) == tgt_idx and str(r.get("commodity_id", "")) == comm_id:
			active_market_rumors[i] = rumor.duplicate(true)
			return
	active_market_rumors.append(rumor.duplicate(true))
	while active_market_rumors.size() > 6:
		active_market_rumors.pop_front()


func get_market_price_multiplier(commodity_id: String, sys_idx: int = -1) -> float:
	var idx: int = current_system_index if sys_idx < 0 else sys_idx
	for r in active_market_rumors:
		if int(r.get("target_system_index", -1)) == idx and str(r.get("commodity_id", "")) == commodity_id:
			return float(r.get("price_multiplier", 1.0))
	return 1.0


func decay_legal_status() -> void:
	if legal_status > 0:
		legal_status = legal_status >> 1
		var eb: Node = get_node_or_null("/root/EventBus")
		if eb and eb.has_signal("legal_status_changed"):
			eb.legal_status_changed.emit(legal_status, get_legal_status_string())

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


func record_kill(_ship_id: String, ship_role: String, bounty_credits: float) -> Dictionary:
	var old_rank: String = get_combat_rank()
	kill_count += 1
	var new_rank: String = get_combat_rank()
	var promoted: bool = (new_rank != old_rank)

	var eb: Node = get_node_or_null("/root/EventBus")
	if promoted and eb and eb.has_signal("rank_promoted"):
		eb.rank_promoted.emit(new_rank)

	var rules: Dictionary = GameData.get_gameplay_rules().get("kill_rules", {})
	var legal_penalty: int = 0
	var paid_bounty: float = 0.0

	if ship_role == "cop":
		legal_penalty = int(rules.get("police_kill_legal_penalty", 64))
	elif ship_role == "trader" or ship_role == "innocent":
		legal_penalty = int(rules.get("innocent_kill_legal_penalty", 32))
	else:
		paid_bounty = maxf(0.0, bounty_credits)

	if legal_penalty > 0:
		legal_status = mini(255, legal_status + legal_penalty)
		if eb and eb.has_signal("legal_status_changed"):
			eb.legal_status_changed.emit(legal_status, get_legal_status_string())

	if paid_bounty > 0.0:
		credits += paid_bounty
		if eb and eb.has_signal("credits_changed"):
			eb.credits_changed.emit(credits)

	return {
		"bounty": paid_bounty,
		"promoted": promoted,
		"new_rank": new_rank,
		"legal_penalty": legal_penalty
	}


func execute_galactic_jump() -> bool:
	var drives: int = int(equipment.get("galactic_hyperdrive", 0))
	if drives <= 0:
		return false

	equipment["galactic_hyperdrive"] = drives - 1
	current_galaxy = (current_galaxy + 1) % 8
	refresh_galaxy_data()
	current_system_index = 0
	target_system_index = 1 if current_galaxy_systems.size() > 1 else 0
	var decay: int = int(GameData.get_gameplay_rules().get("kill_rules", {}).get("legal_decay_per_jump", 1))
	legal_status = maxi(0, legal_status - decay)

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		if eb.has_signal("galactic_jumped"):
			eb.galactic_jumped.emit(current_galaxy)
		if eb.has_signal("system_changed"):
			eb.system_changed.emit(current_galaxy, current_system_index)
		if eb.has_signal("legal_status_changed"):
			eb.legal_status_changed.emit(legal_status, get_legal_status_string())
	return true
