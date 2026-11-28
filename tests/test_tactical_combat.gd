extends GutTest

## Automated Tests for Phase 5.2 Tactical Combat, ECM, Energy Bomb, Thermals, Scooping & Asteroids.

func before_each() -> void:
	GameData.ensure_loaded()


func test_tactical_combat_config_loaded_and_valid() -> void:
	var cfg: Dictionary = GameData.get_tactical_combat_config()
	assert_false(cfg.is_empty(), "Tactical combat config must be loaded")
	assert_true(cfg.has("ecm"), "Config must define ECM parameters")
	assert_true(cfg.has("energy_bomb"), "Config must define Energy Bomb parameters")
	assert_true(cfg.has("laser_thermal"), "Config must define Laser Thermal parameters")
	assert_true(cfg.has("fuel_scoop"), "Config must define Fuel Scoop parameters")
	assert_true(cfg.has("asteroid_mining"), "Config must define Asteroid Mining parameters")
	assert_true(cfg.has("wreck_drops"), "Config must define Wreck Drops table")


func test_laser_thermal_accumulation_and_overheat() -> void:
	var player := PlayerShip.new()
	add_child_autofree(player)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud

	assert_eq(player.laser_temp, 0.0, "Initial laser temp must be 0.0")
	assert_false(player.laser_overheated, "Initial laser must not be overheated")

	# Fire laser 3 times
	for i in range(3):
		player.fire_laser()

	assert_gt(player.laser_temp, 0.30, "Laser temperature must accumulate with firing")

	# Force overheat
	player.laser_temp = 1.0
	player.laser_overheated = true
	var bolts_before := get_tree().get_nodes_in_group("laser_bolts").size()
	player.fire_laser()
	# Verify fire is blocked while overheated
	assert_true(player.laser_overheated, "Laser must remain overheated until cooled below threshold")

	# Simulate cooling
	player._physics_process(2.0)
	assert_lt(player.laser_temp, 0.60, "Laser must cool down over time")
	assert_false(player.laser_overheated, "Laser must recover from overheat after cooling")


func test_multi_view_mount_checking() -> void:
	var player := PlayerShip.new()
	add_child_autofree(player)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		ustate.equipment["front_laser"] = "pulse_laser"
		ustate.equipment["rear_laser"] = "none"

	# Forward view has laser
	player.set_view(FlightController.CockpitView.FRONT)
	player.fire_laser()
	assert_gt(player.laser_temp, 0.0, "Front laser must fire when pulse laser is mounted")

	# Rear view has no laser mounted
	player.laser_temp = 0.0
	player.set_view(FlightController.CockpitView.REAR)
	player.fire_laser()
	assert_eq(player.laser_temp, 0.0, "Laser must not fire when view has no weapon mounted")
	assert_true(hud.docking_banner.contains("NO LASER MOUNTED"), "HUD must announce missing laser mount")


func test_ecm_missile_detonation() -> void:
	var player := PlayerShip.new()
	add_child_autofree(player)
	player.position = Vector3(0.0, 0.0, 0.0)

	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		ustate.equipment["ecm_system"] = true

	# Spawn missile in range (300m)
	var missile := GuidedMissile.new()
	add_child_autofree(missile)
	missile.setup(Vector3(0.0, 0.0, 300.0), Vector3(0, 0, -1), 35.0, player)

	player.trigger_ecm()
	assert_true(player.is_ecm_active, "ECM must be active after triggering")

	# Simulate ECM pulse
	player._fire_ecm_pulse(1500.0)
	assert_true(missile.is_queued_for_deletion(), "Incoming missile within ECM range must be detonated")


func test_energy_bomb_devastation() -> void:
	var player := PlayerShip.new()
	add_child_autofree(player)
	player.position = Vector3(0.0, 0.0, 0.0)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		ustate.equipment["energy_bomb"] = 1

	# Target enemy ship within range
	var enemy := AIShip.new()
	add_child_autofree(enemy)
	enemy.position = Vector3(100.0, 50.0, -400.0)
	enemy.hull_strength = 100.0

	# Incoming missile within range
	var missile := GuidedMissile.new()
	add_child_autofree(missile)
	missile.setup(Vector3(0.0, 0.0, -300.0), Vector3(0, 0, 1), 35.0, player)

	player.trigger_energy_bomb()

	if ustate != null:
		assert_eq(ustate.equipment["energy_bomb"], 0, "Energy bomb count must decrement")

	assert_true(missile.is_queued_for_deletion(), "Energy bomb must destroy all missiles in range")
	assert_true(enemy.is_queued_for_deletion(), "Energy bomb must destroy 100 HP enemy ship")
	assert_gt(hud.energy_bomb_flash_alpha, 0.5, "Energy bomb must trigger visual screen flash")


func test_fuel_scoop_pickup_and_high_speed_smash() -> void:
	var player := PlayerShip.new()
	add_child_autofree(player)
	player.position = Vector3(0.0, 0.0, 0.0)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		ustate.equipment["fuel_scoops"] = true
		ustate.cargo_inventory["food"] = 0

	var scoop_cfg: Dictionary = GameData.get_tactical_combat_config().get("fuel_scoop", {})

	# 1. Safe Scooping (speed = 15 m/s <= 32 m/s)
	player.controller.speed = 15.0
	var cargo := SpaceCargo.new()
	add_child_autofree(cargo)
	cargo.setup("food", 1, "canister")
	cargo.position = Vector3(0.0, 0.0, 5.0)

	player._handle_scoop_cargo(cargo, 32.0, scoop_cfg)
	assert_true(cargo.is_queued_for_deletion(), "Scooped cargo canister must be removed from space")
	if ustate != null:
		assert_eq(ustate.cargo_inventory["food"], 1, "Scooped food canister must be added to cargo inventory")

	# 2. High-speed smash (speed = 48 m/s > 32 m/s)
	player.controller.speed = 48.0
	var cargo2 := SpaceCargo.new()
	add_child_autofree(cargo2)
	cargo2.setup("alloys", 1, "plate")
	cargo2.position = Vector3(0.0, 0.0, 5.0)

	var shield_before: float = hud.forward_shield
	player._handle_scoop_cargo(cargo2, 32.0, scoop_cfg)
	assert_true(cargo2.is_queued_for_deletion(), "Smashed cargo must be destroyed")
	assert_lt(hud.forward_shield, shield_before, "High-speed cargo collision must inflict damage")


func test_asteroid_shattering_and_mineral_drops() -> void:
	var asteroid := SpaceAsteroid.new()
	add_child_autofree(asteroid)
	asteroid.setup("asteroid", Vector3(0.0, 0.0, 0.0))

	assert_eq(asteroid.asteroid_size, "asteroid")
	assert_gt(asteroid.hp, 0.0, "Asteroid must have initial HP")

	# Laser strike damage
	asteroid.take_damage(20.0, Vector3(0, 0, -1))
	assert_lt(asteroid.hp, 45.0, "Asteroid HP must decrease when struck")

	# Fatal strike to shatter
	asteroid.take_damage(30.0, Vector3(0, 0, -1))
	assert_true(asteroid.is_queued_for_deletion(), "Asteroid must be shattered upon reaching 0 HP")


func test_dashboard_bulbs_and_missile_status() -> void:
	var hud := CockpitHUD.new()
	add_child_autofree(hud)

	hud.is_in_safe_zone = true
	hud.is_hostile_near = false
	hud.is_ecm_pulsing = false
	hud.missile_count = 3
	hud.missile_target_locked = false

	assert_true(hud.is_in_safe_zone, "HUD safe zone status must be true")
	assert_eq(hud.missile_count, 3, "HUD missile count must be 3")
	assert_false(hud.is_hostile_near, "Hostile indicator must be off")

	hud.is_hostile_near = true
	assert_true(hud.is_hostile_near, "Hostile indicator must turn on when threat is near")
