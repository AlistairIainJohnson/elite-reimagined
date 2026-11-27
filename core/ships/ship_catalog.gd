class_name ShipCatalog
extends RefCounted

## Static Loader and Cache for Ship Blueprints in Elite Reimagined.
## Loads data dynamically from data/ships/*.json with zero hardcoding.

const CATALOG_PATH := "res://data/ships/ship_catalog.json"
const SHIPS_DIR := "res://data/ships/"

static var _catalog_cache: Dictionary = {}
static var _ship_cache: Dictionary = {}


static func get_catalog() -> Dictionary:
	if not _catalog_cache.is_empty():
		return _catalog_cache
	
	if not FileAccess.file_exists(CATALOG_PATH):
		push_error("ShipCatalog: Catalog file missing at %s" % CATALOG_PATH)
		return {}
	
	var file := FileAccess.open(CATALOG_PATH, FileAccess.READ)
	if not file:
		push_error("ShipCatalog: Could not open %s" % CATALOG_PATH)
		return {}
	
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		_catalog_cache = parsed as Dictionary
	else:
		push_error("ShipCatalog: Failed to parse catalog JSON")
	return _catalog_cache


static func get_all_ship_ids() -> Array[String]:
	var catalog := get_catalog()
	var ships_list: Array = catalog.get("ships", [])
	var ids: Array[String] = []
	for entry in ships_list:
		if entry is Dictionary and entry.has("id"):
			ids.append(str(entry["id"]))
	return ids


static func get_ship(ship_id: String) -> ShipBlueprint:
	if _ship_cache.has(ship_id):
		return _ship_cache[ship_id] as ShipBlueprint
	
	var path := "%s%s.json" % [SHIPS_DIR, ship_id]
	if not FileAccess.file_exists(path):
		push_error("ShipCatalog: Ship blueprint not found for id '%s' at %s" % [ship_id, path])
		return null
	
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		push_error("ShipCatalog: Could not read ship file %s" % path)
		return null
	
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary):
		push_error("ShipCatalog: Invalid JSON in ship file %s" % path)
		return null
	
	var bp := ShipBlueprint.from_dict(parsed as Dictionary)
	_ship_cache[ship_id] = bp
	return bp


static func clear_cache() -> void:
	_catalog_cache.clear()
	_ship_cache.clear()
