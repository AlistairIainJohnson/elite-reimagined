class_name TrafficManager
extends Node

## Local Bubble Ambient Traffic Manager for Elite Reimagined.
## Spawns canonical 1984 ships (Police Viper, Trader Transporter, Hunter Krait)
## orbiting or approaching the space station, feeding contacts to the 3D scanner.
## Also monitors the space station safe zone (5,000m) for illegal weapons discharge
## and scrambles System Authority police interceptors against offenders.

@export var station_node: Node3D
@export var cockpit_hud: CockpitHUD
@export var player: Node3D

var ai_ships: Array[AIShip] = []
var station_display_name: String = "CORIOLIS STATION"
var _safe_zone_violation_active: bool = false
var _speeding_timer: float = 0.0
var _speed_warning_active: bool = false
var _speed_violation_active: bool = false
var _speed_compliance_timer: float = 0.0
var _weapons_warning_count: int = 0
var _banner_clear_timer: float = 0.0
var _faction_scan_timer: float = 1.0
var _docking_cycle_timer: float = 18.0


func _ready() -> void:
	call_deferred("_spawn_initial_traffic")


func setup(p_station: Node3D, p_hud: CockpitHUD, p_player: Node3D = null) -> void:
	station_node = p_station
	cockpit_hud = p_hud
	player = p_player

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		if not eb.player_fired_laser.is_connected(_on_player_fired_laser):
			eb.player_fired_laser.connect(_on_player_fired_laser)
		if not eb.missile_fired.is_connected(_on_missile_fired):
			eb.missile_fired.connect(_on_missile_fired)


func _on_player_fired_laser(_mount: int, _hit: bool) -> void:
	_check_weapons_discharge()


func _on_missile_fired(_tgt: Node3D) -> void:
	_check_weapons_discharge()


var _scanner_accum: float = 0.0
var _cached_safe_radius: float = -1.0
var _cached_speed_limit: float = -1.0
var _cached_grace_sec: float = 5.0
var _cached_deescalate_sec: float = 3.0
var _cached_ustate: UniverseStateNode = null


func _ensure_rules_cached() -> void:
	if _cached_safe_radius < 0.0:
		var fp: Dictionary = GameData.get_gameplay_rules().get("flight_physics", {})
		_cached_safe_radius = float(fp.get("safe_zone_radius_meters", 5000.0))
		_cached_speed_limit = float(fp.get("safe_zone_speed_limit_mps", 35.0))
		_cached_grace_sec = float(fp.get("speeding_grace_seconds", 5.0))
		_cached_deescalate_sec = float(fp.get("speeding_deescalate_seconds", 3.0))
	if _cached_ustate == null:
		_cached_ustate = get_node_or_null("/root/UniverseState")


func _check_weapons_discharge() -> void:
	if station_node == null or player == null or not is_instance_valid(player):
		return
	_ensure_rules_cached()
	var dist_sq: float = player.global_position.distance_squared_to(station_node.global_position)
	if dist_sq <= _cached_safe_radius * _cached_safe_radius:
		_trigger_safe_zone_violation()


func _check_speed_limit(delta: float) -> void:
	if station_node == null or player == null or not is_instance_valid(player):
		return
	_ensure_rules_cached()
	var dist: float = player.global_position.distance_to(station_node.global_position)
	var safe_radius: float = _cached_safe_radius
	var speed_limit: float = _cached_speed_limit
	if _cached_ustate != null:
		speed_limit *= _cached_ustate.get_station_speed_multiplier()
	var grace_sec: float = _cached_grace_sec
	var deescalate_sec: float = _cached_deescalate_sec

	if dist > safe_radius:
		if _speed_warning_active:
			_speed_warning_active = false
			_speeding_timer = 0.0
			if cockpit_hud != null and is_instance_valid(cockpit_hud) and cockpit_hud.docking_banner.begins_with("STATION CONTROL"):
				cockpit_hud.docking_banner = ""
		return

	var cur_speed: float = 0.0
	if player is PlayerShip and (player as PlayerShip).controller != null:
		cur_speed = (player as PlayerShip).controller.speed

	# Speed & Safe Zone Compliance Checking
	if cur_speed > speed_limit:
		_speed_compliance_timer = 0.0
		if not _speed_violation_active and not _safe_zone_violation_active:
			_speed_warning_active = true
			_speeding_timer += delta
			var remaining: int = maxi(1, int(ceil(grace_sec - _speeding_timer)))
			if cockpit_hud != null and is_instance_valid(cockpit_hud):
				cockpit_hud.docking_banner = "STATION CONTROL: REDUCE SPEED (< %d m/s) — %ds TO COMPLY" % [int(speed_limit), remaining]
				cockpit_hud.docking_banner_color = Color("#FFD030")

			if _speeding_timer >= grace_sec:
				_trigger_speeding_violation()
	else:
		# Player is under speed limit
		if _speed_warning_active and not _speed_violation_active:
			_speed_warning_active = false
			_speeding_timer = 0.0
			if cockpit_hud != null and is_instance_valid(cockpit_hud):
				cockpit_hud.docking_banner = "STATION CONTROL: SPEED COMPLIANT — WARNING CLEARED"
				cockpit_hud.docking_banner_color = Color("#00FF58")
				_banner_clear_timer = 3.5

		# De-escalation when complying: low speed (< 5 m/s) or complete stop for 3 seconds
		if _speed_violation_active or _safe_zone_violation_active:
			if cur_speed <= 5.0:
				_speed_compliance_timer += delta
				var comp_sec: int = mini(3, int(_speed_compliance_timer) + 1)
				if cockpit_hud != null and is_instance_valid(cockpit_hud):
					if _safe_zone_violation_active:
						cockpit_hud.docking_banner = "STATION CONTROL: HOLD POSITION TO STAND DOWN (%d/3s)" % comp_sec
					else:
						cockpit_hud.docking_banner = "STATION CONTROL: MAINTAIN LOW SPEED TO STAND DOWN (%d/3s)" % comp_sec
					cockpit_hud.docking_banner_color = Color("#40D8FF")
				if _speed_compliance_timer >= deescalate_sec:
					_deescalate_police()
			else:
				# Reset compliance countdown if player accelerates away
				_speed_compliance_timer = 0.0


func _trigger_speeding_violation() -> void:
	_speed_violation_active = true
	_speed_warning_active = false
	var rules: Dictionary = GameData.get_gameplay_rules()
	var penalty: int = int(rules.get("contraband_penalties", {}).get("speeding_penalty", 5))

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		ustate.legal_status = mini(255, ustate.legal_status + penalty)
		var eb: Node = get_node_or_null("/root/EventBus")
		if eb and eb.has_signal("legal_status_changed"):
			eb.legal_status_changed.emit(ustate.legal_status, ustate.get_legal_status_string())

	var md: Node = get_node_or_null("/root/MusicDirector")
	if md:
		if md.has_method("play_sfx"):
			md.play_sfx("alert_klaxon")
		if md.has_method("request_state"):
			md.request_state("combat")

	if cockpit_hud != null and is_instance_valid(cockpit_hud):
		cockpit_hud.docking_banner = "STATION ALERT: SPEED LIMIT EXCEEDED! INTERCEPTORS DISPATCHED"
		cockpit_hud.docking_banner_color = Color("#FF4040")

	var active_police: int = 0
	for ship in ai_ships:
		if ship != null and is_instance_valid(ship) and ship.ship_role == "cop":
			ship.engage_target(player)
			active_police += 1

	if active_police < 2:
		_scramble_police_interceptor()


func _deescalate_police() -> void:
	_speed_violation_active = false
	_speed_warning_active = false
	_speeding_timer = 0.0
	_speed_compliance_timer = 0.0
	_safe_zone_violation_active = false

	for ship in ai_ships:
		if ship != null and is_instance_valid(ship) and ship.ship_role == "cop":
			ship.disengage_target()

	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("request_state"):
		md.request_state("cruise")

	if cockpit_hud != null and is_instance_valid(cockpit_hud):
		cockpit_hud.docking_banner = "STATION CONTROL: COMPLIANCE ACKNOWLEDGED — PATROL STANDING DOWN"
		cockpit_hud.docking_banner_color = Color("#00FF58")
		_banner_clear_timer = 4.0


func _trigger_safe_zone_violation() -> void:
	_safe_zone_violation_active = true
	_speed_compliance_timer = 0.0
	var rules: Dictionary = GameData.get_gameplay_rules()
	var penalty: int = int(rules.get("contraband_penalties", {}).get("weapons_discharge_penalty", 15))

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		ustate.legal_status = mini(255, ustate.legal_status + penalty)
		var eb: Node = get_node_or_null("/root/EventBus")
		if eb and eb.has_signal("legal_status_changed"):
			eb.legal_status_changed.emit(ustate.legal_status, ustate.get_legal_status_string())

	# Sound alert klaxon & switch soundtrack to combat
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md:
		if md.has_method("play_sfx"):
			md.play_sfx("alert_klaxon")
		if md.has_method("request_state"):
			md.request_state("combat")

	# Flash alert banner across HUD
	if cockpit_hud != null and is_instance_valid(cockpit_hud):
		cockpit_hud.docking_banner = "STATION ALERT: ILLEGAL WEAPONS DISCHARGE! POLICE SCRAMBLED"
		cockpit_hud.docking_banner_color = Color("#FF4040")

	# Scramble all existing police ships to intercept player
	var active_police: int = 0
	for ship in ai_ships:
		if ship != null and is_instance_valid(ship) and ship.ship_role == "cop":
			ship.engage_target(player)
			active_police += 1

	# If fewer than 2 police ships available, scramble an extra interceptor from the station
	if active_police < 2:
		_scramble_police_interceptor()


func _scramble_police_interceptor() -> void:
	if station_node == null:
		return

	var interceptor := AIShip.new()
	interceptor.name = "Police_Interceptor_%d" % (ai_ships.size() + 1)
	interceptor.ship_id = "viper"
	add_child(interceptor)

	# Launch directly out from station front docking approach
	var spawn_offset: Vector3 = station_node.global_transform.basis.z * 70.0 + Vector3(randf_range(-15.0, 15.0), randf_range(-10.0, 10.0), 0.0)
	interceptor.global_position = station_node.global_position + spawn_offset
	interceptor.ship_role = "cop"
	interceptor.scanner_color = Color("#FF4040")
	ai_ships.append(interceptor)

	if player != null and is_instance_valid(player):
		interceptor.engage_target(player)


func _spawn_initial_traffic() -> void:
	if station_node == null:
		return
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		respawn_for_system(ustate.get_current_system())
	else:
		respawn_for_system({"government_index": 3, "seeds": [23114, 584, 46931]})


func respawn_for_system(sys_data: Dictionary) -> void:
	if station_node == null:
		return

	for old_ship in ai_ships:
		if old_ship != null and is_instance_valid(old_ship):
			old_ship.queue_free()
	ai_ships.clear()

	var center: Vector3 = station_node.global_position
	var gov: int = int(sys_data.get("government_index", 3))
	var profile_key: String = "medium"
	if gov >= 5:
		profile_key = "safe"
	elif gov <= 1:
		profile_key = "dangerous"

	var profiles: Dictionary = GameData.get_tactical_combat_config().get("traffic_profiles", {})
	var profile: Dictionary = profiles.get(profile_key, {})

	var police_count: int = int(profile.get("police_count", 1))
	for i in range(police_count):
		var viper := AIShip.new()
		viper.name = "Patrol_Viper_%d" % (i + 1)
		viper.ship_id = "viper"
		add_child(viper)
		viper.setup_orbit(center, 420.0 + float(i) * 80.0, float(i) * 2.4, 0.08, "cop", Color("#00FF58"))
		ai_ships.append(viper)

	var trader_pool: Array = profile.get("trader_ships", ["transporter"])
	if not trader_pool.is_empty():
		var t_id: String = str(trader_pool[randi() % trader_pool.size()])
		var hauler := AIShip.new()
		hauler.name = "Trader_%s" % t_id.capitalize()
		hauler.ship_id = t_id
		var t_bp: ShipBlueprint = ShipCatalog.get_ship(t_id)
		if t_bp != null:
			hauler.hull_strength = float(t_bp.max_energy)
		add_child(hauler)
		hauler.setup_orbit(center, 780.0, 2.1, 0.04, "trader", Color("#FFD030"))
		ai_ships.append(hauler)

	var hunter_pool: Array = profile.get("hunter_ships", ["krait"])
	if not hunter_pool.is_empty():
		var h_id: String = str(hunter_pool[randi() % hunter_pool.size()])
		var hunter := AIShip.new()
		hunter.name = "Hunter_%s" % h_id.capitalize()
		hunter.ship_id = h_id
		var h_bp: ShipBlueprint = ShipCatalog.get_ship(h_id)
		if h_bp != null:
			hunter.hull_strength = float(h_bp.max_energy)
		add_child(hunter)
		hunter.setup_orbit(center, 600.0, 4.3, -0.05, "hunter", Color("#FF9020"))
		ai_ships.append(hunter)

	var pirate_count: int = int(profile.get("pirate_count", 0))
	var pirate_pool: Array = profile.get("pirate_ships", ["sidewinder", "adder"])
	if not pirate_pool.is_empty():
		for p_i in range(pirate_count):
			var p_id: String = str(pirate_pool[randi() % pirate_pool.size()])
			var pirate := AIShip.new()
			pirate.name = "Pirate_%s_%d" % [p_id.capitalize(), p_i + 1]
			pirate.ship_id = p_id
			pirate.ship_role = "pirate"
			var bp: ShipBlueprint = ShipCatalog.get_ship(p_id)
			pirate.hull_strength = float(bp.max_energy) if bp != null else 70.0
			add_child(pirate)
			pirate.setup_orbit(center, 950.0 + float(p_i) * 140.0, 1.0 + float(p_i) * 1.4, -0.06, "pirate", Color("#FF4040"))
			if gov <= 1 and player != null and is_instance_valid(player):
				pirate.engage_target(player)
			ai_ships.append(pirate)

	# Rare Cougar Stealth Encounter
	var rare_cfg: Dictionary = GameData.get_tactical_combat_config().get("rare_encounters", {})
	var cougar_chance: float = float(rare_cfg.get("cougar_spawn_chance", 0.08))
	if randf() < cougar_chance:
		var cougar := AIShip.new()
		cougar.name = "Stealth_Cougar"
		cougar.ship_id = "cougar"
		var c_bp: ShipBlueprint = ShipCatalog.get_ship("cougar")
		cougar.hull_strength = float(c_bp.max_energy) if c_bp != null else 160.0
		add_child(cougar)
		cougar.setup_orbit(center, 1150.0, randf_range(0.0, TAU), 0.05, "cougar", Color("#E040FF"))
		ai_ships.append(cougar)


func spawn_deep_space_ambush(center_pos: Vector3, target_player: Node3D, gov: int = 3) -> int:
	var profile_key: String = "medium"
	if gov >= 5:
		profile_key = "safe"
	elif gov <= 1:
		profile_key = "dangerous"
	var profiles: Dictionary = GameData.get_tactical_combat_config().get("traffic_profiles", {})
	var profile: Dictionary = profiles.get(profile_key, {})
	var pirate_pool: Array = profile.get("pirate_ships", ["sidewinder", "adder", "mamba", "gecko", "krait"])
	if pirate_pool.is_empty():
		return 0

	var count: int = randi_range(1, 3) if gov > 1 else randi_range(2, 4)
	for i in range(count):
		var p_id: String = str(pirate_pool[randi() % pirate_pool.size()])
		var pirate := AIShip.new()
		pirate.name = "Ambush_%s_%d" % [p_id.capitalize(), i + 1]
		pirate.ship_id = p_id
		var bp: ShipBlueprint = ShipCatalog.get_ship(p_id)
		pirate.hull_strength = float(bp.max_energy) if bp != null else 70.0
		add_child(pirate)
		var offset := Vector3(randf_range(-420.0, 420.0), randf_range(-160.0, 160.0), randf_range(-650.0, -350.0))
		pirate.global_position = center_pos + offset
		pirate.ship_role = "pirate"
		pirate.scanner_color = Color("#FF4040")
		if target_player != null and is_instance_valid(target_player):
			pirate.engage_target(target_player)
		ai_ships.append(pirate)
	return count


func _process(delta: float) -> void:
	_check_speed_limit(delta)

	if _banner_clear_timer > 0.0:
		_banner_clear_timer -= delta
		if _banner_clear_timer <= 0.0 and not _speed_warning_active and not _speed_violation_active:
			if cockpit_hud != null and is_instance_valid(cockpit_hud):
				cockpit_hud.docking_banner = ""

	if cockpit_hud == null or not is_instance_valid(cockpit_hud):
		return

	# Clean up any destroyed ships
	ai_ships = ai_ships.filter(func(s): return s != null and is_instance_valid(s))

	_faction_scan_timer -= delta
	if _faction_scan_timer <= 0.0:
		_faction_scan_timer = 1.2
		_update_faction_combat()

	_docking_cycle_timer -= delta
	if _docking_cycle_timer <= 0.0:
		_docking_cycle_timer = 22.0
		_cycle_station_traffic()

	var scan_interval: float = (1.0 / 15.0) if OS.has_feature("web") else 0.05
	_scanner_accum += delta
	if _scanner_accum < scan_interval:
		return
	_scanner_accum = 0.0

	var contacts: Array[Dictionary] = []

	# Station contact (Cyan)
	if station_node != null and is_instance_valid(station_node):
		contacts.append({
			"pos": station_node.global_position,
			"color": Color("#40D8FF"),
			"name": station_display_name,
			"type": "STATION"
		})

	# Rock Hermit outposts on scanner
	for rh in get_tree().get_nodes_in_group("rock_hermits"):
		if rh != null and is_instance_valid(rh) and (rh is Node3D):
			contacts.append({
				"pos": (rh as Node3D).global_position,
				"color": Color("#B088FF"),
				"name": "ROCK HERMIT",
				"type": "OUTPOST"
			})

	# AI Ship contacts (cloaked Cougars are hidden from scanner)
	var has_hostiles: bool = false
	for ship in ai_ships:
		if ship != null and is_instance_valid(ship) and not ship.is_cloaked:
			var s_name: String = ship.name.replace("_", " ").to_upper()
			if ship.is_inert:
				s_name = "INERT THARGON"
			elif ship.is_hostile:
				s_name += " (HOSTILE)"
				has_hostiles = true
			contacts.append({
				"pos": ship.global_position,
				"color": ship.scanner_color,
				"name": s_name,
				"type": "INERT" if ship.is_inert else ship.ship_role.to_upper()
			})

	# Asteroids on scanner (Slate grey)
	var asteroids := get_tree().get_nodes_in_group("mineable_asteroids")
	for ast in asteroids:
		if ast != null and is_instance_valid(ast) and (ast is Node3D):
			contacts.append({
				"pos": (ast as Node3D).global_position,
				"color": Color("#909BAA"),
				"name": "ASTEROID",
				"type": "MINERAL"
			})

	# Floating cargo on scanner (Bright gold)
	var cargo_nodes := get_tree().get_nodes_in_group("space_cargo")
	for c in cargo_nodes:
		if c != null and is_instance_valid(c) and (c is SpaceCargo):
			contacts.append({
				"pos": (c as SpaceCargo).global_position,
				"color": Color("#FFE066"),
				"name": "CARGO: " + (c as SpaceCargo).commodity_id.to_upper(),
				"type": "CARGO"
			})

	# Check for incoming missiles
	if not has_hostiles:
		var missiles := get_tree().get_nodes_in_group("guided_missiles")
		has_hostiles = not missiles.is_empty()

	cockpit_hud.is_hostile_near = has_hostiles

	_ensure_rules_cached()
	var dist_to_st_sq: float = player.global_position.distance_squared_to(station_node.global_position) if (player != null and station_node != null) else 0.0
	cockpit_hud.is_in_safe_zone = (dist_to_st_sq <= _cached_safe_radius * _cached_safe_radius)

	cockpit_hud.scanner_contacts = contacts


func _update_faction_combat() -> void:
	for ship in ai_ships:
		if ship == null or not is_instance_valid(ship) or ship.is_hostile or ship.is_inert:
			continue
		if ship.ai_state != AIShip.AIState.ORBIT:
			continue
		if ship.ship_role in ["cop", "hunter"]:
			for other in ai_ships:
				if other != null and is_instance_valid(other) and not other.is_cloaked and other.ship_role == "pirate":
					if ship.global_position.distance_squared_to(other.global_position) <= 1960000.0:
						ship.engage_target(other)
						break
		elif ship.ship_role == "pirate":
			for other in ai_ships:
				if other != null and is_instance_valid(other) and other.ship_role == "trader":
					if ship.global_position.distance_to(other.global_position) <= 1100.0:
						ship.engage_target(other)
						break


func _cycle_station_traffic() -> void:
	if station_node == null or not is_instance_valid(station_node):
		return
	for ship in ai_ships:
		if ship != null and is_instance_valid(ship) and ship.ship_role == "trader" and not ship.is_hostile and ship.ai_state == AIShip.AIState.ORBIT:
			ship.start_docking_at_station(station_node)
			var replacement := AIShip.new()
			replacement.name = "Trader_Shuttle"
			replacement.ship_id = "shuttle"
			add_child(replacement)
			replacement.setup_launch_from_station(station_node, station_node.global_position, 760.0, "trader", Color("#FFD030"))
			ai_ships.append(replacement)
			break
