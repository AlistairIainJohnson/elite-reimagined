extends GutTest

## Test Suite for Phase 3: 6DOF Orthonormal Basis Flight Model & Floating Origin.
## Verifies TIDY basis drift elimination (< 1e-5 error over 10,000 ticks),
## floating origin rebasing at 2,500m, cockpit views, and control modes.


func test_flight_controller_initial_basis_orthonormality() -> void:
	var fc := FlightController.new()
	assert_lt(fc.get_orthogonality_error(), 1e-6, "Initial basis should be strictly orthonormal")
	assert_almost_eq(fc.speed, 0.0, 0.001, "Initial speed should be zero")


func test_flight_controller_10000_ticks_soak_test_orthonormality() -> void:
	var fc := FlightController.new()
	var dt: float = 1.0 / 60.0 # 60 Hz physics tick

	# Run 10,000 physics ticks with aggressive mixed pitch, roll, and yaw inputs
	for tick in range(10000):
		var pitch_in: float = sin(tick * 0.05)
		var roll_in: float = cos(tick * 0.03)
		var yaw_in: float = sin(tick * 0.07)
		var throttle_delta: float = 0.1 if (tick % 200 < 100) else -0.1

		fc.tick_flight(dt, pitch_in, roll_in, yaw_in, throttle_delta)

	var error: float = fc.get_orthogonality_error()
	assert_lt(error, 1e-5, "10,000 continuous flight ticks must maintain basis orthogonality error < 1e-5 (measured: %.6f)" % error)


func test_control_modes_yaw_and_throttle() -> void:
	var fc := FlightController.new()
	var dt: float = 1.0 / 60.0

	# 1. Test Classic 1984 Mode (Pitch/Roll only, NO yaw, instant throttle)
	fc.flight_mode = FlightController.FlightMode.CLASSIC_1984
	fc.tick_flight(dt, 0.0, 0.0, 1.0, 1.0) # Full yaw input, throttle up
	assert_eq(fc.yaw_rate, 0.0, "Classic 1984 mode must strictly prohibit yaw rotation")
	assert_almost_eq(fc.speed, fc.target_speed, 0.001, "Classic 1984 mode has instantaneous throttle steps")

	# 2. Test Modern Arcade-Sim Mode (Yaw enabled, smooth throttle)
	fc.flight_mode = FlightController.FlightMode.ARCADE_SIM
	fc.tick_flight(dt, 0.0, 0.0, 1.0, 0.0) # Full yaw input
	assert_ne(fc.yaw_rate, 0.0, "Arcade-Sim mode must support yaw rotation")


func test_cockpit_view_switching() -> void:
	var fc := FlightController.new()
	var tol := Vector3(0.001, 0.001, 0.001)
	
	# Default Front View
	fc.set_view(FlightController.CockpitView.FRONT)
	assert_almost_eq(fc.get_view_direction(), -fc.transform.basis.z, tol, "Front view direction should be -basis.z")
	assert_almost_eq(fc.get_view_rotation_y(), 0.0, 0.001, "Front view rotation should be 0.0")

	# Rear View
	fc.set_view(FlightController.CockpitView.REAR)
	assert_almost_eq(fc.get_view_direction(), fc.transform.basis.z, tol, "Rear view direction should be +basis.z")
	assert_almost_eq(fc.get_view_rotation_y(), PI, 0.001, "Rear view rotation should be PI")

	# Left View
	fc.set_view(FlightController.CockpitView.LEFT)
	assert_almost_eq(fc.get_view_direction(), -fc.transform.basis.x, tol, "Left view direction should be -basis.x")
	assert_almost_eq(fc.get_view_rotation_y(), PI * 0.5, 0.001, "Left view rotation should be PI/2")

	# Right View
	fc.set_view(FlightController.CockpitView.RIGHT)
	assert_almost_eq(fc.get_view_direction(), fc.transform.basis.x, tol, "Right view direction should be +basis.x")
	assert_almost_eq(fc.get_view_rotation_y(), -PI * 0.5, 0.001, "Right view rotation should be -PI/2")


func test_speed_bounds_and_clamping() -> void:
	var fc := FlightController.new()
	var dt: float = 1.0 / 60.0

	# Accelerate past max speed
	for _i in range(300):
		fc.tick_flight(dt, 0.0, 0.0, 0.0, 1.0)
	assert_almost_eq(fc.speed, fc.max_speed, 0.001, "Speed should clamp at max_speed")

	# Decelerate past zero
	for _i in range(300):
		fc.tick_flight(dt, 0.0, 0.0, 0.0, -1.0)
	assert_almost_eq(fc.speed, 0.0, 0.001, "Speed should clamp at 0.0")


func test_floating_origin_rebasing_at_2500m() -> void:
	var fo := FloatingOrigin.new()
	fo.rebase_threshold = 2500.0
	add_child_autofree(fo)

	var dummy_entity := Node3D.new()
	dummy_entity.position = Vector3(0.0, 0.0, -100.0)
	add_child_autofree(dummy_entity)
	fo.register_entity(dummy_entity)

	var tol := Vector3(0.001, 0.001, 0.001)

	# 1. Under threshold: no rebase
	var pos_below := Vector3(1200.0, 0.0, 1200.0) # Length ~1697m < 2500m
	var rebased_below: bool = fo.check_and_rebase(pos_below)
	assert_false(rebased_below, "Should not rebase when distance < 2500m")
	assert_eq(fo.rebase_count, 0, "Rebase count should be 0")

	# 2. Exceeds threshold: triggers rebase
	var pos_above := Vector3(2000.0, 0.0, 2000.0) # Length ~2828m > 2500m
	var rebased_above: bool = fo.check_and_rebase(pos_above)
	assert_true(rebased_above, "Must rebase when distance exceeds 2500m")
	assert_eq(fo.rebase_count, 1, "Rebase count should be 1")
	assert_almost_eq(fo.accumulated_offset, pos_above, tol, "Accumulated offset should track shifted distance")
	assert_almost_eq(dummy_entity.position, Vector3(-2000.0, 0.0, -2100.0), tol, "Registered entities must be shifted by -offset")

	# Verify universe coordinates preservation
	var universe_coord: Vector3 = fo.to_universe_coords(Vector3.ZERO)
	assert_almost_eq(universe_coord, pos_above, tol, "Origin coordinate in universe space equals accumulated offset")


func test_player_ship_instantiation_and_nodes() -> void:
	var player := PlayerShip.new()
	add_child_autofree(player)

	assert_not_null(player.controller, "PlayerShip must have a valid FlightController")
	assert_not_null(player.camera, "PlayerShip must have a CockpitCamera")
	assert_not_null(player.ship_visual, "PlayerShip must have a ShipVisual node")
	assert_true(player.camera.current, "Cockpit camera should be set as current")


func test_crosshair_convergence_and_missile_targeting() -> void:
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	var xhair: Vector2 = hud.get_crosshair_screen_pos()
	assert_gt(xhair.x, 0.0, "Crosshair X must be positive")
	assert_gt(xhair.y, 0.0, "Crosshair Y must be positive")

	var player := PlayerShip.new()
	add_child_autofree(player)
	player.cockpit_hud = hud

	# Spawn target ship in front of player
	var target := AIShip.new()
	target.name = "Test_Krait"
	add_child_autofree(target)
	target.global_position = player.global_position + Vector3(0.0, 0.0, -300.0)

	var found: Node3D = player.find_missile_target()
	assert_not_null(found, "Missile targeting must find front targetable ship")
	assert_eq(found, target, "Missile targeting should lock onto Test_Krait")


func test_safe_zone_weapons_discharge_scramble() -> void:
	var station := Node3D.new()
	station.name = "CoriolisStation"
	add_child_autofree(station)
	station.position = Vector3(0.0, 0.0, 0.0)

	var player := PlayerShip.new()
	add_child_autofree(player)
	player.position = Vector3(0.0, 0.0, 1000.0) # 1000m <= 5000m safe zone

	var hud := CockpitHUD.new()
	add_child_autofree(hud)

	var tm := TrafficManager.new()
	add_child_autofree(tm)
	tm.setup(station, hud, player)

	# Simulate initial police viper
	var viper := AIShip.new()
	viper.name = "Patrol_Viper"
	viper.ship_role = "cop"
	tm.add_child(viper)
	tm.ai_ships.append(viper)

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var initial_legal: int = ustate.legal_status if ustate != null else 0

	# Fire laser inside safe zone
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("player_fired_laser"):
		eb.player_fired_laser.emit(0, true)

	assert_true(viper.is_hostile, "Police Viper must become hostile when weapons are discharged in safe zone")
	assert_eq(viper.target_node, player, "Police Viper must engage player")
	if ustate != null:
		assert_gt(ustate.legal_status, initial_legal, "Legal status penalty must be applied for safe zone weapons discharge")

	# Now cut engines to 0 m/s and verify compliance de-escalation stands down police
	player.controller.speed = 0.0
	for i in range(35):
		tm._check_speed_limit(0.1)

	assert_false(viper.is_hostile, "Police Viper must stand down after player holds speed at 0 m/s")
	assert_null(viper.target_node, "Police Viper must disengage player target upon de-escalation")


func test_autopilot_slot_orientation_determinant() -> void:
	var station := Node3D.new()
	station.name = "Station"
	add_child_autofree(station)
	station.position = Vector3(0.0, 0.0, -900.0)

	var player := PlayerShip.new()
	add_child_autofree(player)
	player.position = Vector3(10.0, 5.0, -400.0)

	var sdc := StationDockingController.new()
	add_child_autofree(sdc)
	sdc.setup(station, player)

	# Verify smooth align constructs a right-handed SO(3) basis with det = 1.0
	var slot_xf := Transform3D(Basis.IDENTITY, station.position)
	sdc._smooth_align_corridor_and_slot(station.position, slot_xf, 0.1, 3.2)
	var det: float = player.controller.transform.basis.determinant()
	assert_almost_eq(det, 1.0, 0.001, "Target basis must have determinant +1.0 (valid rotation, no reflection)")


func test_station_collision_applies_player_damage() -> void:
	var station := Node3D.new()
	add_child_autofree(station)

	var player := PlayerShip.new()
	add_child_autofree(player)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud

	var sdc := StationDockingController.new()
	add_child_autofree(sdc)
	sdc.setup(station, player)

	# Low-speed scrape (< 25 m/s) damages shields without killing player
	player.controller.speed = 12.0
	var shield_before: float = hud.forward_shield
	sdc._handle_collision("LOW SPEED SCRAPE")
	assert_lt(hud.forward_shield, shield_before, "Station scrape must damage shields")
	assert_false(hud.is_destroyed, "Low-speed scrape must not destroy player")

	# High-speed crash (>= 25 m/s) triggers fatal destruction
	sdc._cooldown_timer = 0.0
	player.controller.speed = 40.0
	sdc._handle_collision("HIGH SPEED CRASH")
	assert_true(hud.is_destroyed, "High-speed station collision must destroy player ship")


func test_hostile_station_blocks_docking() -> void:
	var station := Node3D.new()
	station.name = "CoriolisStation"
	add_child_autofree(station)

	var player := PlayerShip.new()
	add_child_autofree(player)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud

	var sdc := StationDockingController.new()
	add_child_autofree(sdc)
	sdc.setup(station, player)

	# Align player directly in docking slot at safe speed
	player.controller.speed = 8.0
	player.controller.transform.origin = Vector3(0.0, 0.0, -2.0)
	player.global_transform = player.controller.transform
	sdc.corridor_distance = 1.0
	sdc.lateral_offset = 0.0
	sdc.is_aligned = true
	sdc.is_in_safe_zone = true
	sdc.is_in_corridor = true

	sdc.set_station_hostile(true)
	assert_true(sdc.station_hostile, "Station must mark hostile")
	sdc._check_docking_entry()
	assert_false(sdc._docking_complete, "Hostile station must deny docking completion even when aligned in slot")


func test_jettison_cargo_spawns_canister_and_decrements_hold() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	assert_not_null(ustate, "UniverseState autoload must exist")
	var saved_food: int = int(ustate.cargo_inventory.get("food", 0))
	ustate.cargo_inventory["food"] = 2

	var container := Node3D.new()
	add_child_autofree(container)
	var player := PlayerShip.new()
	container.add_child(player)

	var before_children: int = container.get_child_count()
	var did_jettison: bool = player.jettison_cargo("food")
	assert_true(did_jettison, "Jettisoning held commodity must succeed")
	assert_eq(int(ustate.cargo_inventory.get("food", 0)), 1, "Jettisoning must decrement cargo_inventory by 1 tonne")
	assert_eq(container.get_child_count(), before_children + 1, "Jettisoning must spawn a SpaceCargo canister in world")

	if saved_food == 0:
		ustate.cargo_inventory.erase("food")
	else:
		ustate.cargo_inventory["food"] = saved_food
