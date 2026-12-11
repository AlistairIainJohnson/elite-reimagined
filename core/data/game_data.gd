class_name GameData
extends RefCounted

## Static type-safe loader and cache for externalized JSON game data.
## Zero hardcoded domain tables in core engine GDScript.

static var _commodities: Array = []
static var _commodities_by_id: Dictionary = {}
static var _name_tokens: Array = []
static var _universe_config: Dictionary = {}
static var _equipment: Array = []
static var _equipment_by_id: Dictionary = {}
static var _ratings: Array = []
static var _legal_statuses: Array = []
static var _gameplay_rules: Dictionary = {}
static var _cockpit_config: Dictionary = {}
static var _docking_config: Dictionary = {}
static var _music_manifest: Dictionary = {}
static var _equipment_visuals: Dictionary = {}
static var _missions: Array = []
static var _tactical_combat_config: Dictionary = {}
static var _solar_system_config: Dictionary = {}
static var _goat_soup_tokens: Dictionary = {}
static var _keybindings: Dictionary = {}
static var _gnn_bulletins: Dictionary = {}
static var _initialized: bool = false

static func ensure_loaded() -> void:
	if _initialized:
		return
	_initialized = true
	_load_commodities()
	_load_name_tokens()
	_load_universe_config()
	_load_equipment()
	_load_ranks()
	_load_gameplay_rules()
	_load_cockpit_configurations()
	_load_docking_config()
	_load_music_manifest()
	_load_equipment_visuals()
	_load_missions()
	_load_tactical_combat_config()
	_load_solar_system_config()
	_load_goat_soup_tokens()
	_load_keybindings()
	_load_gnn_bulletins()

static func _load_json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_error("GameData: File not found at path: %s" % path)
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		push_error("GameData: Failed to open file: %s" % path)
		return null
	var text := file.get_as_text()
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		push_error("GameData: JSON parse error in %s: %s (line %d)" % [path, json.get_error_message(), json.get_error_line()])
		return null
	return json.data

static func _load_commodities() -> void:
	var data: Variant = _load_json_file("res://data/commodities.json")
	if data and data is Dictionary and data.has("commodities"):
		_commodities = data["commodities"]
		_commodities_by_id.clear()
		for item in _commodities:
			_commodities_by_id[item["id"]] = item

static func _load_name_tokens() -> void:
	var data: Variant = _load_json_file("res://data/name_tokens.json")
	if data and data is Dictionary and data.has("tokens"):
		_name_tokens = data["tokens"]

static func _load_universe_config() -> void:
	var data: Variant = _load_json_file("res://data/universe_config.json")
	if data and data is Dictionary:
		_universe_config = data

static func _load_equipment() -> void:
	var data: Variant = _load_json_file("res://data/equipment.json")
	if data and data is Dictionary and data.has("equipment"):
		_equipment = data["equipment"]
		_equipment_by_id.clear()
		for item in _equipment:
			_equipment_by_id[item["id"]] = item

static func _load_ranks() -> void:
	var data: Variant = _load_json_file("res://data/ranks.json")
	if data and data is Dictionary:
		if data.has("ratings"):
			_ratings = data["ratings"]
		if data.has("legal_statuses"):
			_legal_statuses = data["legal_statuses"]

static func _load_gameplay_rules() -> void:
	var data: Variant = _load_json_file("res://data/gameplay_rules.json")
	if data and data is Dictionary:
		_gameplay_rules = data

static func _load_cockpit_configurations() -> void:
	var data: Variant = _load_json_file("res://data/cockpit_configurations.json")
	if data and data is Dictionary:
		_cockpit_config = data

static func _load_docking_config() -> void:
	var data: Variant = _load_json_file("res://data/station_docking_config.json")
	if data and data is Dictionary:
		_docking_config = data

static func _load_music_manifest() -> void:
	var data: Variant = _load_json_file("res://data/music_manifest.json")
	if data and data is Dictionary:
		_music_manifest = data

static func _load_equipment_visuals() -> void:
	var data: Variant = _load_json_file("res://data/equipment_visuals.json")
	if data and data is Dictionary and data.has("visual_attachments"):
		_equipment_visuals = data["visual_attachments"]

static func _load_missions() -> void:
	var data: Variant = _load_json_file("res://data/missions.json")
	if data and data is Dictionary and data.has("missions"):
		_missions = data["missions"]

# Public Static Getters
static func get_commodities() -> Array:
	ensure_loaded()
	return _commodities

static func get_commodity(id: String) -> Dictionary:
	ensure_loaded()
	return _commodities_by_id.get(id, {})

static func get_name_tokens() -> Array:
	ensure_loaded()
	return _name_tokens

static func get_universe_config() -> Dictionary:
	ensure_loaded()
	return _universe_config

static func get_equipment_list() -> Array:
	ensure_loaded()
	return _equipment

static func get_equipment(id: String) -> Dictionary:
	ensure_loaded()
	return _equipment_by_id.get(id, {})

static func get_ratings() -> Array:
	ensure_loaded()
	return _ratings

static func get_legal_statuses() -> Array:
	ensure_loaded()
	return _legal_statuses

static func get_gameplay_rules() -> Dictionary:
	ensure_loaded()
	return _gameplay_rules

static func get_cockpit_config(ship_id: String) -> Dictionary:
	ensure_loaded()
	var default_key: String = str(_cockpit_config.get("default_configuration", "faulcon_delacy_classic"))
	var mapping: Dictionary = _cockpit_config.get("ship_mapping", {})
	var cockpits: Dictionary = _cockpit_config.get("cockpits", {})

	var target_key: String = str(mapping.get(ship_id, default_key))
	var config: Dictionary = cockpits.get(target_key, cockpits.get(default_key, {}))
	return config

static func get_docking_config() -> Dictionary:
	ensure_loaded()
	return _docking_config

static func get_music_manifest() -> Dictionary:
	ensure_loaded()
	return _music_manifest

static func get_equipment_visuals() -> Dictionary:
	ensure_loaded()
	return _equipment_visuals

static func get_missions() -> Array:
	ensure_loaded()
	return _missions

static func _load_tactical_combat_config() -> void:
	var data: Variant = _load_json_file("res://data/tactical_combat_config.json")
	if data and data is Dictionary:
		_tactical_combat_config = data

static func get_tactical_combat_config() -> Dictionary:
	ensure_loaded()
	return _tactical_combat_config

static func _load_solar_system_config() -> void:
	var data: Variant = _load_json_file("res://data/solar_system_config.json")
	if data and data is Dictionary:
		_solar_system_config = data

static func get_solar_system_config() -> Dictionary:
	ensure_loaded()
	return _solar_system_config


static func _load_goat_soup_tokens() -> void:
	var data: Variant = _load_json_file("res://data/goat_soup_tokens.json")
	if data and data is Dictionary:
		_goat_soup_tokens = data


static func get_goat_soup_tokens() -> Dictionary:
	ensure_loaded()
	return _goat_soup_tokens


static func _load_keybindings() -> void:
	var data: Variant = _load_json_file("res://data/keybindings.json")
	if data and data is Dictionary:
		_keybindings = data


static func get_keybindings() -> Dictionary:
	ensure_loaded()
	return _keybindings


static func get_easy_mode_rules() -> Dictionary:
	ensure_loaded()
	return _gameplay_rules.get("easy_mode", {})


static func get_trumble_rules() -> Dictionary:
	ensure_loaded()
	return _gameplay_rules.get("trumbles", {})


static func _load_gnn_bulletins() -> void:
	var data: Variant = _load_json_file("res://data/gnn_bulletins.json")
	if data and data is Dictionary:
		_gnn_bulletins = data


static func get_gnn_bulletins() -> Dictionary:
	ensure_loaded()
	return _gnn_bulletins



