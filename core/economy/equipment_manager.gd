class_name EquipmentManager
extends RefCounted

## Handles equipment purchase validation, Tech Level gating, and outfitting.

## Validates if the commander can purchase the given equipment item.
static func can_buy_equipment(item_id: String, system_tech_level: int, state: UniverseStateNode, mount: String = "front") -> Dictionary:
	var item: Dictionary = GameData.get_equipment(item_id)
	if item.is_empty():
		return {"ok": false, "reason": "Item '%s' does not exist." % item_id}

	# Check expanded equipment toggle
	if item.get("expanded_only", false) and not state.expanded_equipment_enabled:
		return {"ok": false, "reason": "%s requires Expanded 6502 Equipment enabled." % item.get("name", "")}

	# Tech Level check (internal 0..14)
	var required_tl: int = int(item.get("tech_level", 0))
	if system_tech_level < required_tl:
		return {"ok": false, "reason": "Requires Tech Level %d (system is TL %d)." % [required_tl + 1, system_tech_level + 1]}

	var price: float = float(item.get("price_credits", 0.0))

	# Specific Item Type Rules
	var price_type: String = str(item.get("price_type", "upgrade"))
	if item_id == "fuel":
		var missing_fuel: float = state.max_fuel_light_years - state.fuel_light_years
		if missing_fuel <= 0.01:
			return {"ok": false, "reason": "Fuel tank is already full."}
		# 2.0 Cr per 0.1 LY = 20.0 Cr per LY
		var cost: float = missing_fuel * 20.0
		if state.credits < cost:
			return {"ok": false, "reason": "Insufficient credits to fill tank (costs %.1f Cr, have %.1f Cr)." % [cost, state.credits]}
		return {"ok": true, "cost": cost}

	if price_type == "weapon_mount":
		var valid_mounts: Array[String] = ["front", "rear", "left", "right"]
		if mount not in valid_mounts:
			return {"ok": false, "reason": "Invalid weapon mount '%s'." % mount}
		var current_laser: String = str(state.equipment.get(mount + "_laser", "none"))
		if current_laser == item_id:
			return {"ok": false, "reason": "%s already fitted to %s mount." % [item.get("name", ""), mount]}
		var trade_in: float = 0.0
		if current_laser != "none" and not current_laser.is_empty():
			var old_item: Dictionary = GameData.get_equipment(current_laser)
			trade_in = float(old_item.get("price_credits", 0.0))
		var net_cost: float = price - trade_in
		if state.credits < net_cost:
			return {"ok": false, "reason": "Insufficient credits (net cost %.1f Cr after %.1f Cr trade-in, have %.1f Cr)." % [net_cost, trade_in, state.credits]}
		return {"ok": true, "cost": net_cost, "trade_in": trade_in}

	if state.credits < price:
		return {"ok": false, "reason": "Insufficient credits (costs %.1f Cr, have %.1f Cr)." % [price, state.credits]}

	if item_id == "missile":
		var current_missiles: int = int(state.equipment.get("missiles", 0))
		if current_missiles >= 4:
			return {"ok": false, "reason": "Maximum 4 missiles already carried."}
		return {"ok": true, "cost": price}

	if item_id == "large_cargo_bay":
		if bool(state.equipment.get("large_cargo_bay", false)):
			return {"ok": false, "reason": "Large Cargo Bay already fitted."}
		return {"ok": true, "cost": price}

	# Other upgrades (single possession)
	if state.equipment.has(item_id):
		var val: Variant = state.equipment[item_id]
		if val is bool and val == true:
			return {"ok": false, "reason": "%s already fitted." % item.get("name", "")}
		elif val is int and val >= int(item.get("max_units", 1)):
			return {"ok": false, "reason": "%s already fitted." % item.get("name", "")}

	return {"ok": true, "cost": price}

## Purchases equipment upgrade. Returns true on success.
static func buy_equipment(item_id: String, system_tech_level: int, state: UniverseStateNode, mount: String = "front") -> bool:
	var check := can_buy_equipment(item_id, system_tech_level, state, mount)
	if not check.get("ok", false):
		return false

	var cost: float = float(check.get("cost", 0.0))
	state.credits -= cost

	var item: Dictionary = GameData.get_equipment(item_id)
	var price_type: String = str(item.get("price_type", "upgrade"))

	if item_id == "fuel":
		state.fuel_light_years = state.max_fuel_light_years
	elif item_id == "missile":
		var count: int = int(state.equipment.get("missiles", 0))
		state.equipment["missiles"] = count + 1
	elif item_id == "large_cargo_bay":
		state.equipment["large_cargo_bay"] = true
		state.cargo_capacity_tonnes = 35
	elif price_type == "weapon_mount":
		state.equipment[mount + "_laser"] = item_id
	else:
		if state.equipment.has(item_id) and state.equipment[item_id] is int:
			state.equipment[item_id] = int(state.equipment[item_id]) + 1
		else:
			state.equipment[item_id] = true

	var eb: Node = state.get_node_or_null("/root/EventBus")
	if eb:
		eb.credits_changed.emit(state.credits)
		eb.equipment_bought.emit(item_id)

	return true
