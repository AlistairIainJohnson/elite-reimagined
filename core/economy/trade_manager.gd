class_name TradeManager
extends RefCounted

## Handles commodity purchasing and selling validation, hold capacity, and legal checks.

## Checks whether the commander can buy the specified amount of a commodity.
static func can_buy(commodity_id: String, amount: int, system_economy: int, market_rnd: int, state: UniverseStateNode) -> Dictionary:
	if amount <= 0:
		return {"ok": false, "reason": "Amount must be greater than zero."}

	var comm: Dictionary = GameData.get_commodity(commodity_id)
	if comm.is_empty():
		return {"ok": false, "reason": "Commodity '%s' does not exist."}

	var available: int = MarketEngine.calculate_quantity(comm, system_economy, market_rnd)
	if amount > available:
		return {"ok": false, "reason": "Station has only %d %s available." % [available, comm.get("unit", "t")]}

	var unit_price: float = MarketEngine.calculate_price(comm, system_economy, market_rnd)
	var total_cost: float = unit_price * amount
	if state.credits < total_cost:
		return {"ok": false, "reason": "Insufficient credits (costs %.1f Cr, have %.1f Cr)." % [total_cost, state.credits]}

	var unit: String = str(comm.get("unit", "t"))
	# Only tonnes consume cargo bay tonnage capacity; kilograms (k) and grams (g) do not
	if unit == "t":
		var current_tonnage: int = get_current_tonnage(state)
		if current_tonnage + amount > state.cargo_capacity_tonnes:
			var free_space: int = state.cargo_capacity_tonnes - current_tonnage
			return {"ok": false, "reason": "Cargo hold full (have %d tonnes free, need %d)." % [free_space, amount]}

	return {"ok": true, "cost": total_cost, "unit_price": unit_price}

## Executes commodity purchase. Returns true on success.
static func buy(commodity_id: String, amount: int, system_economy: int, market_rnd: int, state: UniverseStateNode) -> bool:
	var check := can_buy(commodity_id, amount, system_economy, market_rnd, state)
	if not check.get("ok", false):
		return false

	var total_cost: float = float(check.get("cost", 0.0))
	state.credits -= total_cost
	var current_held: int = int(state.cargo_inventory.get(commodity_id, 0))
	state.cargo_inventory[commodity_id] = current_held + amount

	# Contraband penalties
	var comm: Dictionary = GameData.get_commodity(commodity_id)
	if comm.get("illegal", false):
		var rules: Dictionary = GameData.get_gameplay_rules()
		var penalties: Dictionary = rules.get("contraband_penalties", {})
		var penalty_pts: int = int(penalties.get("legal_status_penalty_per_tonne", 4)) * amount
		state.legal_status = mini(255, state.legal_status + penalty_pts)

	var eb: Node = state.get_node_or_null("/root/EventBus")
	if eb:
		eb.credits_changed.emit(state.credits)
		eb.cargo_changed.emit(commodity_id, state.cargo_inventory[commodity_id])
		if comm.get("illegal", false):
			eb.legal_status_changed.emit(state.legal_status, state.get_legal_status_string())

	return true

## Checks whether the commander can sell the specified amount of a commodity.
static func can_sell(commodity_id: String, amount: int, system_economy: int, market_rnd: int, state: UniverseStateNode) -> Dictionary:
	if amount <= 0:
		return {"ok": false, "reason": "Amount must be greater than zero."}

	var current_held: int = int(state.cargo_inventory.get(commodity_id, 0))
	if amount > current_held:
		return {"ok": false, "reason": "You only have %d in your hold." % current_held}

	var comm: Dictionary = GameData.get_commodity(commodity_id)
	if comm.is_empty():
		return {"ok": false, "reason": "Commodity '%s' does not exist."}

	var unit_price: float = MarketEngine.calculate_price(comm, system_economy, market_rnd)
	var revenue: float = unit_price * amount
	return {"ok": true, "revenue": revenue, "unit_price": unit_price}

## Executes commodity sale. Returns true on success.
static func sell(commodity_id: String, amount: int, system_economy: int, market_rnd: int, state: UniverseStateNode) -> bool:
	var check := can_sell(commodity_id, amount, system_economy, market_rnd, state)
	if not check.get("ok", false):
		return false

	var revenue: float = float(check.get("revenue", 0.0))
	state.credits += revenue
	var current_held: int = int(state.cargo_inventory.get(commodity_id, 0))
	state.cargo_inventory[commodity_id] = current_held - amount

	var eb: Node = state.get_node_or_null("/root/EventBus")
	if eb:
		eb.credits_changed.emit(state.credits)
		eb.cargo_changed.emit(commodity_id, state.cargo_inventory[commodity_id])

	return true

## Calculates the current cargo tonnage stored in tonnes.
static func get_current_tonnage(state: UniverseStateNode) -> int:
	var total: int = 0
	for comm_id in state.cargo_inventory.keys():
		var comm: Dictionary = GameData.get_commodity(comm_id)
		if str(comm.get("unit", "t")) == "t":
			total += int(state.cargo_inventory[comm_id])
	return total
