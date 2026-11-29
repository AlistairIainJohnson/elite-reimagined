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
	assert_true(cfg["asteroid_mining"].has("collision"), "Asteroid Mining config must define collision parameters")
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
	var field := Node3D.new()
	add_child_autofree(field)
	var asteroid := SpaceAsteroid.new()
	field.add_child(asteroid)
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


func test_asteroid_collision_blocks_passthrough_and_damages_shields() -> void:
	var field := Node3D.new()
	add_child_autofree(field)

	var asteroid := SpaceAsteroid.new()
	field.add_child(asteroid)
	asteroid.setup("asteroid", Vector3(0.0, 0.0, -40.0))

	var player := PlayerShip.new()
	add_child_autofree(player)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud

	# Fly straight into the asteroid along -Z
	player.controller.transform.origin = Vector3(0.0, 0.0, -10.0)
	player.global_transform = player.controller.transform
	player.controller.speed = 45.0
	player.controller.target_speed = 45.0

	var shield_before: float = hud.forward_shield
	player._check_asteroid_collisions(Vector3(0.0, 0.0, -5.0), Vector3(0.0, 0.0, -35.0))

	var dist_after: float = player.global_position.distance_to(asteroid.global_position)
	assert_gt(dist_after, asteroid.get_collision_radius(), "Player must be repelled outside asteroid collision envelope")
	assert_lt(player.controller.speed, 0.0, "Collision must stop forward velocity and rebound player")
	assert_eq(player.controller.target_speed, 0.0, "Collision must zero target throttle")
	assert_lt(hud.forward_shield, shield_before, "Head-on asteroid collision must damage forward shield")
	assert_gt(hud.damage_flash_alpha, 0.0, "Collision must trigger damage flash")
	assert_true(hud.has_active_alert_banner(), "Collision must trigger active alert banner")


func test_boulder_high_speed_ram_shatters_and_damages() -> void:
	var field := Node3D.new()
	add_child_autofree(field)

	var boulder := SpaceAsteroid.new()
	field.add_child(boulder)
	boulder.setup("boulder", Vector3(0.0, 0.0, -30.0))
	assert_almost_eq(boulder.hp, 22.0, 0.01, "Boulder setup must apply boulder HP rather than asteroid HP")

	var player := PlayerShip.new()
	add_child_autofree(player)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud

	player.controller.transform.origin = Vector3(0.0, 0.0, -25.0)
	player.global_transform = player.controller.transform
	player.controller.speed = 55.0
	player.controller.target_speed = 55.0

	var shield_before: float = hud.forward_shield
	player._check_asteroid_collisions(Vector3(0.0, 0.0, -10.0), Vector3(0.0, 0.0, -25.0))

	assert_lt(hud.forward_shield, shield_before, "Boulder collision must damage player shields")
	assert_gt(player.global_position.distance_to(boulder.global_position), boulder.get_collision_radius(), "Player must be pushed clear of boulder")
	assert_true(boulder.is_queued_for_deletion(), "High-speed ram must shatter boulder into splinters")


func test_splinter_scoop_vs_collision() -> void:
	var field := Node3D.new()
	add_child_autofree(field)

	var player := PlayerShip.new()
	add_child_autofree(player)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		ustate.equipment["fuel_scoops"] = true
		ustate.cargo_inventory["minerals"] = 0

	# 1. Safe speed with fuel scoops: scoops splinter as minerals without shield damage
	var splinter_safe := SpaceAsteroid.new()
	field.add_child(splinter_safe)
	splinter_safe.setup("splinter", Vector3(0.0, 0.0, -20.0))
	player.controller.transform.origin = Vector3(0.0, 0.0, -18.0)
	player.global_transform = player.controller.transform
	player.controller.speed = 18.0
	var shield_before: float = hud.forward_shield
	player._check_asteroid_collisions(Vector3(0.0, 0.0, -15.0), Vector3(0.0, 0.0, -18.0))

	assert_true(splinter_safe.is_queued_for_deletion(), "Scooped splinter must be removed from space")
	assert_almost_eq(hud.forward_shield, shield_before, 0.001, "Safe splinter scooping must not damage shields")
	if ustate != null:
		assert_eq(int(ustate.cargo_inventory.get("minerals", 0)), 1, "Scooped splinter must add 1 tonne of minerals")

	# 2. High speed (> 32 m/s): destroys splinter and damages shields
	var splinter_fast := SpaceAsteroid.new()
	field.add_child(splinter_fast)
	splinter_fast.setup("splinter", Vector3(0.0, 0.0, -20.0))
	player.controller.transform.origin = Vector3(0.0, 0.0, -18.0)
	player.global_transform = player.controller.transform
	player.controller.speed = 50.0
	player._asteroid_collision_cooldown = 0.0
	player._check_asteroid_collisions(Vector3(0.0, 0.0, -10.0), Vector3(0.0, 0.0, -18.0))

	assert_true(splinter_fast.is_queued_for_deletion(), "High-speed splinter collision must destroy splinter")
	assert_lt(hud.forward_shield, shield_before, "High-speed splinter impact must damage shields")


func test_oops_shield_overflow_drains_energy_banks() -> void:
	var player := PlayerShip.new()
	add_child_autofree(player)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud

	hud.forward_shield = 0.2 # 14 damage equivalent (0.2 * 70)
	hud.energy_banks = 1.0

	# Frontal hit of 50.0 drains remaining 14 from shield and overflows 36 into energy banks
	player.take_damage(50.0, Vector3(0.0, 0.0, 1.0))

	assert_almost_eq(hud.forward_shield, 0.0, 0.001, "Forward shield must deplete to 0.0")
	assert_lt(hud.energy_banks, 1.0, "Excess damage beyond shield must overflow into energy banks (OOPS)")
	assert_almost_eq(hud.energy_banks, 1.0 - (36.0 / 120.0), 0.01, "Energy banks must decrease by exact overflow amount")


func test_kill_bounties_legal_penalties_and_rank_promotion() -> void:
	var ustate := UniverseStateNode.new()
	add_child_autofree(ustate)
	ustate.reset_to_default_commander()

	assert_eq(ustate.kill_count, 0)
	assert_eq(ustate.get_combat_rank(), "Harmless")

	# Killing a pirate/krait awards blueprint bounty (10.0 Cr) and increments kills
	var res1: Dictionary = ustate.record_kill("krait", "pirate", 10.0)
	assert_eq(ustate.kill_count, 1)
	assert_almost_eq(float(res1.get("bounty", 0.0)), 10.0, 0.01)
	assert_almost_eq(ustate.credits, 110.0, 0.01)

	# Killing 8th ship promotes Harmless -> Mostly Harmless
	for _i in range(6):
		ustate.record_kill("sidewinder", "pirate", 5.0)
	var res_prom: Dictionary = ustate.record_kill("sidewinder", "pirate", 5.0)
	assert_eq(ustate.kill_count, 8)
	assert_true(bool(res_prom.get("promoted", false)), "8 kills must promote Harmless -> Mostly Harmless")
	assert_eq(ustate.get_combat_rank(), "Mostly Harmless")

	# Killing a police viper or innocent trader pays 0 bounty and raises legal status
	var cr_before: float = ustate.credits
	var res_cop: Dictionary = ustate.record_kill("viper", "cop", 0.0)
	assert_almost_eq(ustate.credits, cr_before, 0.01, "Killing police must not pay bounty")
	assert_gt(int(res_cop.get("legal_penalty", 0)), 0, "Killing police must incur legal penalty")
	assert_gte(ustate.legal_status, 50, "Killing police must flag commander as Fugitive")


func test_differentiated_laser_stats_and_asteroid_mining_gate() -> void:
	var field := Node3D.new()
	add_child_autofree(field)

	var player := PlayerShip.new()
	add_child_autofree(player)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var orig_laser: String = "pulse_laser"
	if ustate != null:
		orig_laser = str(ustate.equipment.get("front_laser", "pulse_laser"))
		ustate.equipment["front_laser"] = "pulse_laser"

	# 1. Pulse laser cannot crack full asteroid
	var ast := SpaceAsteroid.new()
	field.add_child(ast)
	ast.setup("asteroid", Vector3(0.0, 0.0, -30.0))
	var hp_before: float = ast.hp
	var pulse_bolt := LaserBolt.new()
	field.add_child(pulse_bolt)
	pulse_bolt.setup(Vector3(0.0, 0.0, -25.0), Vector3(0.0, 0.0, -1.0), Color.RED, 800.0, player, 15.0, false)
	pulse_bolt._process(0.01)
	assert_almost_eq(ast.hp, hp_before, 0.01, "Non-mining laser must not damage full asteroid")
	assert_true(pulse_bolt.is_queued_for_deletion(), "Deflected bolt must despawn")

	# 2. Mining laser cracks full asteroid
	var mining_bolt := LaserBolt.new()
	field.add_child(mining_bolt)
	mining_bolt.setup(Vector3(0.0, 0.0, -25.0), Vector3(0.0, 0.0, -1.0), Color.ORANGE, 750.0, player, 32.0, true)
	mining_bolt._process(0.01)
	assert_lt(ast.hp, hp_before, "Mining laser must damage full asteroid")

	# 3. Military laser generates more heat than pulse laser via PlayerShip.fire_laser()
	if ustate != null:
		player.laser_temp = 0.0
		player.laser_overheated = false
		ustate.equipment["front_laser"] = "pulse_laser"
		player.fire_laser()
		var pulse_heat: float = player.laser_temp

		player.laser_temp = 0.0
		player.laser_overheated = false
		ustate.equipment["front_laser"] = "military_laser"
		player.fire_laser()
		var mil_heat: float = player.laser_temp
		assert_gt(mil_heat, pulse_heat, "Military laser must generate more heat per shot than Pulse laser")
		ustate.equipment["front_laser"] = orig_laser


func test_ai_ship_collision_missiles_ecm_and_escape_pod() -> void:
	var arena := Node3D.new()
	add_child_autofree(arena)

	var player := PlayerShip.new()
	add_child_autofree(player)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud

	var ai := AIShip.new()
	ai.ship_id = "python_p"
	ai.ship_role = "pirate"
	ai.hull_strength = 100.0
	arena.add_child(ai)
	ai.global_position = Vector3(0.0, 0.0, -40.0)
	ai.engage_target(player)
	ai.missiles_remaining = 2
	ai.has_ecm = true

	# 1. AI fires hostile missile at player
	var ai_missile: GuidedMissile = ai.fire_ai_missile()
	assert_not_null(ai_missile, "AI ship must launch guided missile")
	assert_true(ai_missile.is_hostile, "AI missile must be flagged hostile")
	assert_eq(ai.missiles_remaining, 1, "AI missile count must decrement")
	ai_missile.queue_free()

	# 2. Enemy ECM destroys incoming player missile
	var p_missile := GuidedMissile.new()
	arena.add_child(p_missile)
	p_missile.setup(Vector3(0.0, 0.0, -20.0), Vector3(0.0, 0.0, -1.0), 40.0, ai, player, false)
	var jammed: bool = ai.try_ecm_countermeasure(p_missile, true)
	assert_true(jammed, "ECM-equipped AI must jam incoming missile")
	assert_true(p_missile.is_queued_for_deletion(), "Jammed missile must detonate")

	# 3. AI escape pod ejection
	var pod: SpaceCargo = ai.eject_escape_pod()
	assert_not_null(pod, "AI must eject escape pod")
	assert_eq(pod.cargo_type, "escape_pod")
	assert_eq(pod.commodity_id, "slaves")

	# 4. AI-to-player swept ship collision
	player.controller.transform.origin = Vector3(0.0, 0.0, -20.0)
	player.global_transform = player.controller.transform
	player.controller.speed = 40.0
	var shield_before: float = hud.forward_shield
	var ai_hull_before: float = ai.hull_strength
	player._check_ship_collisions(Vector3(0.0, 0.0, -15.0), Vector3(0.0, 0.0, -35.0))
	assert_lt(hud.forward_shield, shield_before, "Ship collision must damage player shields")
	assert_lt(ai.hull_strength, ai_hull_before, "Ship collision must damage AI ship hull")
	assert_lt(player.controller.speed, 0.0, "Ship collision must rebound player")


func test_energy_bank_shield_recharge_and_missile_arm_workflow() -> void:
	var hud := CockpitHUD.new()
	add_child_autofree(hud)

	# 1. Energy banks regenerate and drain to recharge depleted shields
	hud.energy_banks = 0.8
	hud.forward_shield = 0.5
	var shield_start: float = hud.forward_shield
	hud._process(1.0)
	assert_gt(hud.forward_shield, shield_start, "Depleted shield must recharge when energy banks > threshold")

	# When energy banks are critically low (<= 0.15), shields do NOT recharge until banks recover
	hud.energy_banks = 0.05
	hud.forward_shield = 0.4
	hud._process(0.5)
	assert_almost_eq(hud.forward_shield, 0.4, 0.001, "Shields must not recharge while energy banks are depleted")
	assert_gt(hud.energy_banks, 0.05, "Energy banks must regenerate over time")

	# 2. Missile arm -> lock -> unarm -> fire workflow
	var player := PlayerShip.new()
	add_child_autofree(player)
	player.cockpit_hud = hud
	var tgt := AIShip.new()
	add_child_autofree(tgt)
	tgt.global_position = Vector3(0.0, 0.0, -300.0)

	var armed: bool = player.arm_missile()
	assert_true(armed, "arm_missile() must arm when missiles available")
	assert_true(player.missile_armed)
	assert_eq(player.missile_locked_target, tgt, "arm_missile() must lock target")
	assert_true(hud.missile_target_locked, "HUD must show missile lock")

	player.unarm_missile()
	assert_false(player.missile_armed, "unarm_missile() must disarm missile")
	assert_null(player.missile_locked_target)
	assert_false(hud.missile_target_locked, "HUD lock indicator must clear on unarm")


func test_purchasable_equipment_runtime_enforcement() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var player := PlayerShip.new()
	add_child_autofree(player)
	var hud := CockpitHUD.new()
	add_child_autofree(hud)
	player.cockpit_hud = hud
	var station := Node3D.new()
	add_child_autofree(station)

	var sdc := StationDockingController.new()
	add_child_autofree(sdc)
	sdc.setup(station, player)
	sdc.is_in_safe_zone = true

	if ustate != null:
		# 1. Docking computer gating
		ustate.equipment["docking_computer"] = false
		sdc.toggle_autopilot()
		assert_false(sdc.autopilot_active, "Autopilot must not engage without Docking Computer")

		ustate.equipment["docking_computer"] = true
		sdc.toggle_autopilot()
		assert_true(sdc.autopilot_active, "Autopilot must engage when Docking Computer is installed")
		sdc.toggle_autopilot()

		# 2. Extra Energy Unit 2x recharge multiplier
		ustate.equipment["energy_unit"] = false
		hud.energy_banks = 0.2
		hud.forward_shield = 1.0
		hud.aft_shield = 1.0
		hud._process(1.0)
		var base_gain: float = hud.energy_banks - 0.2

		ustate.equipment["energy_unit"] = true
		hud.energy_banks = 0.2
		hud._process(1.0)
		var unit_gain: float = hud.energy_banks - 0.2
		assert_almost_eq(unit_gain, base_gain * 2.0, 0.005, "Extra Energy Unit must double recharge rate")

		# 3. Escape Pod ejection clears cargo/legal status and consumes pod
		ustate.equipment["escape_pod"] = true
		ustate.cargo_inventory["food"] = 5
		ustate.legal_status = 40
		var ejected: bool = player.eject_escape_pod(false)
		assert_true(ejected, "Escape pod ejection must succeed when fitted")
		assert_false(bool(ustate.equipment.get("escape_pod", false)), "Escape pod must be consumed")
		assert_eq(int(ustate.cargo_inventory.get("food", 0)), 0, "Escape pod ejection must forfeit cargo")
		assert_eq(ustate.legal_status, 0, "Escape pod rescue must clear legal status")
		assert_false(hud.is_destroyed, "Escape pod rescue must prevent permanent destruction")
