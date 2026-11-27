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
