extends GutTest

## Headless test suite verifying TT151/GVL economy formulas, cargo trading, outfitting, and multi-slot saves.

var state: UniverseStateNode

func before_each() -> void:
	state = UniverseStateNode.new()
	add_child_autofree(state)
	state.reset_to_default_commander()
	state.refresh_galaxy_data()

func test_market_engine_pricing_formulas() -> void:
	var food := GameData.get_commodity("food")
	var textiles := GameData.get_commodity("textiles")
	var narcotics := GameData.get_commodity("narcotics")

	# Food: base_price=19, factor=-2, mask=1
	# Econ 0 (Rich Ind), market_rnd=0: raw_price = 19 -> 19*4/10 = 7.6 Cr
	var food_price_rich_ind := MarketEngine.calculate_price(food, 0, 0)
	assert_almost_eq(food_price_rich_ind, 7.6, 0.01, "Food in Rich Industrial should be 7.6 Cr")

	# Food: Econ 5 (Rich Agr), market_rnd=0: raw_price = 19 + 5*(-2) = 9 -> 9*4/10 = 3.6 Cr
	var food_price_rich_agr := MarketEngine.calculate_price(food, 5, 0)
	assert_almost_eq(food_price_rich_agr, 3.6, 0.01, "Food in Rich Agricultural should be 3.6 Cr")

	# Narcotics: base_price=235, factor=29, mask=120
	# Econ 0, market_rnd=0: 235*4/10 = 94.0 Cr
	var narcotics_ind := MarketEngine.calculate_price(narcotics, 0, 0)
	assert_almost_eq(narcotics_ind, 94.0, 0.01, "Narcotics in Rich Industrial should be 94.0 Cr")

	# Econ 7 (Poor Agr), market_rnd=0: (235 + 7*29) & 0xFF = (235 + 203) & 0xFF = 438 & 0xFF = 182 -> 182*4/10 = 72.8 Cr
	var narcotics_agr := MarketEngine.calculate_price(narcotics, 7, 0)
	assert_almost_eq(narcotics_agr, 72.8, 0.01, "Narcotics in Poor Agricultural should be 72.8 Cr")

func test_market_engine_quantity_clamping() -> void:
	var food := GameData.get_commodity("food")
	# Food: base_availability=6, factor=-2, mask=1
	# Econ 0, market_rnd=0: 6 - 0 = 6 tonnes
	var qty_ind := MarketEngine.calculate_quantity(food, 0, 0)
	assert_eq(qty_ind, 6, "Food availability in Rich Ind should be 6")

	# Econ 5, market_rnd=0: (6 - 5*(-2)) = 16 tonnes
	var qty_agr := MarketEngine.calculate_quantity(food, 5, 0)
	assert_eq(qty_agr, 16, "Food availability in Rich Agr should be 16")

	# Negative signed quantity clamping (raw_qty >= 128 clamped to 0)
	var synthetic_comm := {
		"base_availability": 2,
		"mask": 0,
		"economic_factor": 5
	}
	# Econ 1: (2 - 5) & 0xFF = 253 (>= 128) -> should clamp to 0
	var clamped := MarketEngine.calculate_quantity(synthetic_comm, 1, 0)
	assert_eq(clamped, 0, "Negative 8-bit stock must clamp to 0")

func test_trade_manager_buy_and_sell() -> void:
	state.credits = 100.0
	var econ: int = 5  # Lave Rich Agricultural
	var rnd: int = 0

	# 1. Buy Food
	var check := TradeManager.can_buy("food", 5, econ, rnd, state)
	assert_true(check.get("ok", false), "Should be able to buy 5 food")

	var ok := TradeManager.buy("food", 5, econ, rnd, state)
	assert_true(ok, "Buy food should succeed")
	assert_eq(state.cargo_inventory.get("food", 0), 5, "Hold should have 5 food")
	assert_almost_eq(state.credits, 100.0 - (3.6 * 5), 0.01, "Credits should deduct 18.0 Cr")
	assert_eq(TradeManager.get_current_tonnage(state), 5, "Current tonnage should be 5")

	# 2. Sell Food
	var sell_check := TradeManager.can_sell("food", 2, econ, rnd, state)
	assert_true(sell_check.get("ok", false), "Should be able to sell 2 food")

	var sell_ok := TradeManager.sell("food", 2, econ, rnd, state)
	assert_true(sell_ok, "Sell food should succeed")
	assert_eq(state.cargo_inventory.get("food", 0), 3, "Hold should now have 3 food")
	assert_almost_eq(state.credits, 82.0 + (3.6 * 2), 0.01, "Credits should increase by 7.2 Cr")
	assert_eq(TradeManager.get_current_tonnage(state), 3, "Current tonnage should be 3")

func test_trade_manager_cargo_capacity_limit() -> void:
	state.credits = 5000.0
	state.cargo_capacity_tonnes = 20
	var econ: int = 5  # Rich Agr (Food avail: 16t, Textiles avail: 15t)
	var rnd: int = 0

	# Try to buy 25 tonnes when capacity is 20
	var check := TradeManager.can_buy("textiles", 25, econ, rnd, state)
	assert_false(check.get("ok", false), "Cannot buy 25 tonnes in a 20t hold")

	# Buy 15 tonnes of food and 5 tonnes of textiles (total 20t)
	var ok_food := TradeManager.buy("food", 15, econ, rnd, state)
	assert_true(ok_food, "Can buy 15 tonnes of food")
	var ok_textiles := TradeManager.buy("textiles", 5, econ, rnd, state)
	assert_true(ok_textiles, "Can buy 5 tonnes of textiles")
	assert_eq(TradeManager.get_current_tonnage(state), 20, "Hold is at max 20 tonnes")

	# Subsequent 1 tonne purchase must fail
	var check_extra := TradeManager.can_buy("food", 1, econ, rnd, state)
	assert_false(check_extra.get("ok", false), "Cannot buy any more food when hold is full")

	# Non-tonne goods (gold in kg, gem-stones in g) do NOT consume tonnage capacity
	# Gold availability in econ 5: (66 - 5*(-1)) = 71 & 0x3F = 7
	var check_gold := TradeManager.can_buy("gold", 1, econ, rnd, state)
	assert_true(check_gold.get("ok", false), "Kilogram items (gold) do not consume tonne cargo hold space")

func test_trade_manager_contraband_penalties() -> void:
	state.credits = 1000.0
	state.legal_status = 0
	var econ: int = 5  # Narcotics has 55 tonnes available at econ 5, rnd 0
	var rnd: int = 0

	# Narcotics: illegal contraband
	# Penalty is 4 points per tonne -> 8 points
	var ok := TradeManager.buy("narcotics", 2, econ, rnd, state)
	assert_true(ok, "Narcotics purchase should succeed if credits and availability allow")
	assert_eq(state.legal_status, 8, "Legal status should increase by 8 points (Offender)")
	assert_eq(state.get_legal_status_string(), "Offender", "Legal status label should be Offender")

func test_equipment_manager_outfitting() -> void:
	state.credits = 2000.0
	var lave_tl: int = 4  # Lave is TL 4 (displayed 5)

	# 1. Fuel Top-up
	state.fuel_light_years = 5.0
	var fuel_check := EquipmentManager.can_buy_equipment("fuel", lave_tl, state)
	assert_true(fuel_check.get("ok", false), "Should be able to buy fuel")
	# Missing 2.0 LY * 20 Cr/LY = 40.0 Cr
	assert_almost_eq(float(fuel_check.get("cost", 0.0)), 40.0, 0.01, "Fuel cost for 2.0 LY should be 40.0 Cr")

	var fuel_ok := EquipmentManager.buy_equipment("fuel", lave_tl, state)
	assert_true(fuel_ok, "Buying fuel should succeed")
	assert_almost_eq(state.fuel_light_years, 7.0, 0.01, "Fuel should be full (7.0 LY)")

	# 2. Large Cargo Bay (400 Cr, TL 0)
	assert_eq(state.cargo_capacity_tonnes, 20, "Initial cargo capacity should be 20")
	var bay_ok := EquipmentManager.buy_equipment("large_cargo_bay", lave_tl, state)
	assert_true(bay_ok, "Buying cargo bay should succeed")
	assert_eq(state.cargo_capacity_tonnes, 35, "Cargo capacity should expand to 35 tonnes")
	assert_true(bool(state.equipment.get("large_cargo_bay", false)), "Cargo bay flag should be set")

	# Cannot buy cargo bay twice
	var bay_repeat := EquipmentManager.can_buy_equipment("large_cargo_bay", lave_tl, state)
	assert_false(bay_repeat.get("ok", false), "Cannot buy large cargo bay twice")

	# 3. Missiles (max 4)
	state.equipment["missiles"] = 3
	var mis_ok := EquipmentManager.buy_equipment("missile", lave_tl, state)
	assert_true(mis_ok, "Buying 4th missile should succeed")
	assert_eq(int(state.equipment.get("missiles", 0)), 4, "Missiles should be 4")

	var mis_exceed := EquipmentManager.can_buy_equipment("missile", lave_tl, state)
	assert_false(mis_exceed.get("ok", false), "Cannot exceed 4 missiles")

	# 4. Tech Level Restriction
	# Military Laser requires TL 11, Lave is TL 4
	var mil_check := EquipmentManager.can_buy_equipment("military_laser", lave_tl, state, "front")
	assert_false(mil_check.get("ok", false), "Military laser should be restricted in TL 4 system")

	# Beam Laser requires TL 4, Lave is TL 4 -> allowed
	# Pulse Laser (400 Cr) is already on front mount -> trade-in reduces net cost from 1000 to 600 Cr
	var beam_check := EquipmentManager.can_buy_equipment("beam_laser", lave_tl, state, "front")
	assert_true(beam_check.get("ok", false), "Beam laser should be available at TL 4")
	assert_almost_eq(float(beam_check.get("trade_in", 0.0)), 400.0, 0.01, "Trade-in for pulse_laser should be 400 Cr")
	assert_almost_eq(float(beam_check.get("cost", 0.0)), 600.0, 0.01, "Net cost of Beam Laser replacing Pulse Laser should be 600 Cr")

	var cr_before_beam: float = state.credits
	var beam_ok := EquipmentManager.buy_equipment("beam_laser", lave_tl, state, "front")
	assert_true(beam_ok, "Equipping beam laser to front mount should succeed")
	assert_eq(state.equipment.get("front_laser", ""), "beam_laser", "Front laser should now be beam_laser")
	assert_almost_eq(state.credits, cr_before_beam - 600.0, 0.01, "Credits must deduct net 600 Cr after trade-in")

	# Downgrading Beam Laser (1000 Cr) -> Pulse Laser (400 Cr) refunds +600 Cr
	var cr_before_down: float = state.credits
	var down_ok := EquipmentManager.buy_equipment("pulse_laser", lave_tl, state, "front")
	assert_true(down_ok, "Downgrading laser mount should succeed")
	assert_almost_eq(state.credits, cr_before_down + 600.0, 0.01, "Downgrading laser must refund difference")


func test_galactic_hyperdrive_jump_execution() -> void:
	assert_false(state.execute_galactic_jump(), "Galactic jump must fail when no drive is fitted")
	state.equipment["galactic_hyperdrive"] = 1
	state.current_galaxy = 0
	var ok := state.execute_galactic_jump()
	assert_true(ok, "Galactic jump must succeed with drive installed")
	assert_eq(int(state.equipment.get("galactic_hyperdrive", 0)), 0, "Galactic hyperdrive must be consumed")
	assert_eq(state.current_galaxy, 1, "Galaxy must advance 0 -> 1")
	assert_eq(state.current_system_index, 0, "Arrival system in new galaxy must be index 0")

	# Wrap 7 -> 0
	state.equipment["galactic_hyperdrive"] = 1
	state.current_galaxy = 7
	assert_true(state.execute_galactic_jump())
	assert_eq(state.current_galaxy, 0, "8th galactic jump must wrap back to Galaxy 0")

func test_save_manager_roundtrip() -> void:
	state.commander_name = "Corbett"
	state.credits = 1234.5
	state.fuel_light_years = 6.2
	state.cargo_capacity_tonnes = 35
	state.cargo_inventory["food"] = 8
	state.cargo_inventory["textiles"] = 12
	state.current_galaxy = 0
	state.current_system_index = 147  # Diso
	state.legal_status = 15
	state.kill_count = 45
	state.equipment["large_cargo_bay"] = true
	state.equipment["front_laser"] = "beam_laser"

	# Save to Slot 2
	var saved := SaveManager.save_game("2", state)
	assert_true(saved, "Save to slot 2 should succeed")
	assert_true(SaveManager.has_save("2"), "Slot 2 file must exist")

	var meta := SaveManager.get_slot_metadata("2")
	assert_eq(meta.get("commander_name", ""), "Corbett", "Metadata commander should be Corbett")
	assert_almost_eq(float(meta.get("credits", 0.0)), 1234.5, 0.1, "Metadata credits should match")

	# Reset state
	state.reset_to_default_commander()
	assert_eq(state.commander_name, "Jameson", "Reset state should be Jameson")
	assert_eq(state.current_system_index, 7, "Reset system should be Lave")

	# Load from Slot 2
	var loaded := SaveManager.load_game("2", state)
	assert_true(loaded, "Load from slot 2 should succeed")

	assert_eq(state.commander_name, "Corbett", "Restored commander name must match")
	assert_almost_eq(state.credits, 1234.5, 0.01, "Restored credits must match")
	assert_almost_eq(state.fuel_light_years, 6.2, 0.01, "Restored fuel must match")
	assert_eq(state.cargo_capacity_tonnes, 35, "Restored cargo capacity must be 35")
	assert_eq(int(state.cargo_inventory.get("food", 0)), 8, "Restored food must be 8")
	assert_eq(int(state.cargo_inventory.get("textiles", 0)), 12, "Restored textiles must be 12")
	assert_eq(state.current_system_index, 147, "Restored system index must be 147 (Diso)")
	assert_eq(state.legal_status, 15, "Restored legal status must be 15")
	assert_eq(state.kill_count, 45, "Restored kill count must be 45")
	assert_eq(state.equipment.get("front_laser", ""), "beam_laser", "Restored front laser must be beam_laser")


func test_market_stock_depletion_and_replenishment() -> void:
	state.credits = 5000.0
	state.cargo_capacity_tonnes = 35
	var econ: int = 5  # Rich Agricultural (Lave)
	var rnd: int = 42
	state.init_station_market(econ, rnd)

	var init_avail: int = TradeManager.get_available_quantity("food", econ, rnd, state)
	assert_gt(init_avail, 3, "Initial station food stock should be > 3")

	assert_true(TradeManager.buy("food", 2, econ, rnd, state), "Buying 2 tonnes food must succeed")
	assert_eq(TradeManager.get_available_quantity("food", econ, rnd, state), init_avail - 2, "Station stock must deplete by bought amount")

	assert_true(TradeManager.sell("food", 1, econ, rnd, state), "Selling 1 tonne food must succeed")
	assert_eq(TradeManager.get_available_quantity("food", econ, rnd, state), init_avail - 1, "Station stock must replenish by sold amount")

	var too_much := TradeManager.can_buy("food", init_avail + 5, econ, rnd, state)
	assert_false(bool(too_much.get("ok", true)), "Buying more than depleted station stock must fail")


func test_legal_status_decay_and_contraband_audit() -> void:
	state.legal_status = 50
	state.decay_legal_status()
	assert_eq(state.legal_status, 25, "Hyperspace jump must halve legal status (50 -> 25)")
	state.decay_legal_status()
	assert_eq(state.legal_status, 12, "Second jump must halve integer legal status (25 -> 12)")

	state.cargo_inventory["narcotics"] = 3
	var penalty: int = TradeManager.audit_contraband(state)
	assert_eq(penalty, 12, "3t narcotics must incur 12 legal status points")
	assert_eq(state.legal_status, 24, "Contraband audit must add penalty to legal_status")
