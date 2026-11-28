class_name MarketEngine
extends RefCounted

## Pure 8-bit modular commodity market pricing and availability engine.
## Replicates routines TT151 and GVL from BBC Micro Elite (1984).

## Calculates the display price in credits (tenths of Cr / 10.0) for a commodity.
static func calculate_price(commodity: Dictionary, economy_index: int, market_rnd: int) -> float:
	var base_price: int = int(commodity.get("base_price", 0))
	var mask: int = int(commodity.get("mask", 0))
	var econ_factor: int = int(commodity.get("economic_factor", 0))

	# 8-bit modular price: (base_price + (market_rnd & mask) + (economy * factor)) & 0xFF
	var raw_price: int = (base_price + (market_rnd & mask) + (economy_index * econ_factor)) & 0xFF
	# Price in tenths of a Credit, multiplied by 4 as in TT151
	var price_tenths: int = raw_price * 4
	return price_tenths / 10.0

## Calculates the available quantity for a commodity.
## Negative 8-bit signed quantities clamp to 0. Otherwise masked to 0..63 (& 0x3F).
static func calculate_quantity(commodity: Dictionary, economy_index: int, market_rnd: int) -> int:
	var base_qty: int = int(commodity.get("base_availability", 0))
	var mask: int = int(commodity.get("mask", 0))
	var econ_factor: int = int(commodity.get("economic_factor", 0))

	# 8-bit modular quantity: (base_availability + (market_rnd & mask) - (economy * factor)) & 0xFF
	var raw_qty: int = (base_qty + (market_rnd & mask) - (economy_index * econ_factor)) & 0xFF

	# In 6502 assembly, if raw_qty >= 128 (bit 7 set, signed negative), quantity is 0
	if raw_qty >= 128:
		return 0
	return raw_qty & 0x3F

## Generates full market records for all 17 commodities in a star system.
static func get_market_for_system(economy_index: int, market_rnd: int) -> Array[Dictionary]:
	var items: Array = GameData.get_commodities()
	var market: Array[Dictionary] = []

	for item in items:
		var comm_dict: Dictionary = item
		var price: float = calculate_price(comm_dict, economy_index, market_rnd)
		var qty: int = calculate_quantity(comm_dict, economy_index, market_rnd)

		market.append({
			"id": comm_dict.get("id", ""),
			"name": comm_dict.get("name", ""),
			"price": price,
			"quantity": qty,
			"unit": comm_dict.get("unit", "t"),
			"illegal": bool(comm_dict.get("illegal", false)),
			"icon": comm_dict.get("icon", "")
		})

	return market
