class_name PlayerShip
extends Node3D

## Player Ship controller for Elite Reimagined.
## Drives 6DOF flight physics, multi-directional cockpit views, and camera orientation.

signal view_changed(new_view: FlightController.CockpitView)
signal mode_changed(new_mode: FlightController.FlightMode)
signal speed_changed(speed: float, max_speed: float)

@export var ship_id: String = "cobra_mk_3"
@export var mouse_sensitivity: float = 0.003
@export var mouse_flight_enabled: bool = true
@export var fov: float = 58.0 # 58.0 deg vertical FOV (~89 deg horizontal) eliminates wide-angle fisheye lens distortion

var controller: FlightController
var camera: Camera3D
var ship_visual: ShipVisual
var camera_pivot: Node3D
var controls_locked: bool = false
var cockpit_hud: CockpitHUD = null

# Tactical Combat & Equipment State
var is_ecm_active: bool = false
var _ecm_pulse_timer: float = 0.0
var laser_temp: float = 0.0
var laser_overheated: bool = false

var _mouse_input: Vector2 = Vector2.ZERO
var _target_camera_rotation_y: float = 0.0


func _init() -> void:
	controller = FlightController.new()


func _ready() -> void:
	add_to_group("targetable_ships")
	_setup_nodes()
	_update_view_rotation(true)


func set_ship_id(p_ship_id: String) -> void:
	ship_id = p_ship_id
	if ship_visual != null and is_instance_valid(ship_visual):
		ship_visual.load_ship(ship_id)



func _setup_nodes() -> void:
	# Camera Pivot and Camera3D
	camera_pivot = Node3D.new()
	camera_pivot.name = "CameraPivot"
	add_child(camera_pivot)

	camera = Camera3D.new()
	camera.name = "CockpitCamera"
	camera.current = true
	camera.fov = fov
	camera.near = 0.1
	camera.far = 10000.0
	camera_pivot.add_child(camera)
	# Position camera at cockpit position (Z is forward/back, Y is up/down)
	camera.position = Vector3(0.0, 1.2, -0.5)

	# Ship Visual Model (hidden in first-person cockpit view to prevent hull clipping)
	ship_visual = ShipVisual.new()
	ship_visual.name = "ShipVisual"
	add_child(ship_visual)
	ship_visual.load_ship(ship_id)
	ship_visual.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if mouse_flight_enabled and event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		_mouse_input += motion.relative * mouse_sensitivity

	# View Switching (1 = Front, 2 = Rear, 3 = Left, 4 = Right)
	if event.is_action_pressed("view_front"):
		set_view(FlightController.CockpitView.FRONT)
	elif event.is_action_pressed("view_rear"):
		set_view(FlightController.CockpitView.REAR)
	elif event.is_action_pressed("view_left"):
		set_view(FlightController.CockpitView.LEFT)
	elif event.is_action_pressed("view_right"):
		set_view(FlightController.CockpitView.RIGHT)

	# Flight Mode Toggle ('M' key)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M:
		toggle_flight_mode()

	# ECM Toggle ('E' key)
	if event.is_action_pressed("ecm_cycle") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E):
		trigger_ecm()

	# Energy Bomb ('TAB' key)
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB:
		trigger_energy_bomb()

	# Laser Firing: Left Mouse Button or 'F' key (never Spacebar which is throttle up, and never 'A' key which is steer left)
	var should_fire_laser: bool = false
	if event.is_action_pressed("fire_laser"):
		should_fire_laser = true
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F:
			should_fire_laser = true

	if should_fire_laser:
		fire_laser()

	# Missile Firing: 'T' key
	if event.is_action_pressed("missile_fire") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T):
		fire_missile()


func trigger_ecm() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var has_ecm: bool = bool(ustate.equipment.get("ecm_system", false)) if ustate != null else true
	if not has_ecm:
		if cockpit_hud != null:
			cockpit_hud.docking_banner = "NO ECM SYSTEM INSTALLED"
			cockpit_hud.docking_banner_color = Color("#FFD030")
		return

	is_ecm_active = not is_ecm_active
	if cockpit_hud != null:
		if is_ecm_active:
			cockpit_hud.docking_banner = "ECM SYSTEM ENGAGED — PULSING JAMMER"
			cockpit_hud.docking_banner_color = Color("#40D8FF")
		else:
			cockpit_hud.docking_banner = "ECM SYSTEM DISENGAGED"
			cockpit_hud.docking_banner_color = Color("#828B99")


func _fire_ecm_pulse(p_range: float) -> void:
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("alert_klaxon")

	var missiles := get_tree().get_nodes_in_group("guided_missiles")
	var detonated_count: int = 0
	for m in missiles:
		if m != null and is_instance_valid(m) and (m is Node3D):
			if global_position.distance_to((m as Node3D).global_position) <= p_range:
				if m.has_method("detonate_ecm"):
					m.detonate_ecm()
				else:
					m.queue_free()
				detonated_count += 1

	if detonated_count > 0 and cockpit_hud != null:
		cockpit_hud.docking_banner = "ECM PULSE: %d INCOMING MISSILE(S) DESTROYED" % detonated_count
		cockpit_hud.docking_banner_color = Color("#00FF58")


func trigger_energy_bomb() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var bomb_count: int = int(ustate.equipment.get("energy_bomb", 0)) if ustate != null else 1
	if bomb_count <= 0:
		if cockpit_hud != null:
			cockpit_hud.docking_banner = "NO ENERGY BOMBS REMAINING"
			cockpit_hud.docking_banner_color = Color("#FFD030")
		return

	if ustate != null:
		ustate.equipment["energy_bomb"] = bomb_count - 1

	var eb_cfg: Dictionary = GameData.get_tactical_combat_config().get("energy_bomb", {})
	var eb_range: float = float(eb_cfg.get("range_meters", 2500.0))
	var eb_dmg: float = float(eb_cfg.get("damage", 220.0))

	# Detonate all incoming missiles
	for m in get_tree().get_nodes_in_group("guided_missiles"):
		if m != null and is_instance_valid(m) and (m is Node3D):
			if global_position.distance_to((m as Node3D).global_position) <= eb_range:
				if m.has_method("detonate_ecm"):
					m.detonate_ecm()
				else:
					m.queue_free()

	# Devastate all hostile and targetable ships
	var ships := get_tree().get_nodes_in_group("targetable_ships")
	for s in ships:
		if s != null and is_instance_valid(s) and s != self and (s is Node3D):
			if global_position.distance_to((s as Node3D).global_position) <= eb_range:
				if s.has_method("take_damage"):
					s.take_damage(eb_dmg)

	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("hull_hit")

	if cockpit_hud != null:
		cockpit_hud.trigger_energy_bomb_flash()
		cockpit_hud.docking_banner = "ENERGY BOMB DETONATED: SECTOR PURGED"
		cockpit_hud.docking_banner_color = Color("#00FF58")


func fire_laser() -> void:
	var cfg: Dictionary = GameData.get_tactical_combat_config()
	var lt_cfg: Dictionary = cfg.get("laser_thermal", {})
	var overheat_th: float = float(lt_cfg.get("overheat_threshold", 1.0))

	if laser_overheated:
		if cockpit_hud != null:
			cockpit_hud.docking_banner = "LASER OVERHEATED — WAITING FOR COOLDOWN"
			cockpit_hud.docking_banner_color = Color("#FF4040")
		return

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var mount_keys := ["front_laser", "rear_laser", "left_laser", "right_laser"]
	var active_mount: String = mount_keys[clamp(controller.current_view, 0, 3)]
	var laser_id: String = "pulse_laser"
	if ustate != null:
		laser_id = str(ustate.equipment.get(active_mount, "none"))
		if laser_id == "none" or laser_id.is_empty():
			if cockpit_hud != null:
				cockpit_hud.docking_banner = "NO LASER MOUNTED ON %s VIEW" % ["FORWARD", "REAR", "LEFT", "RIGHT"][controller.current_view]
				cockpit_hud.docking_banner_color = Color("#FFD030")
			return

	# Add thermal heat
	var heat_per_shot: float = float(lt_cfg.get("heat_per_shot", 0.12))
	laser_temp = minf(1.0, laser_temp + heat_per_shot)
	if laser_temp >= overheat_th:
		laser_overheated = true
		if cockpit_hud != null:
			cockpit_hud.docking_banner = "LASER OVERHEATED!"
			cockpit_hud.docking_banner_color = Color("#FF4040")

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		eb.player_fired_laser.emit(0, true)

	var laser_col := Color(1.0, 0.25, 0.25)
	if laser_id == "beam_laser":
		laser_col = Color(0.2, 0.85, 1.0)
	elif laser_id == "mining_laser":
		laser_col = Color(1.0, 0.7, 0.1)
	elif laser_id == "military_laser":
		laser_col = Color(0.95, 0.1, 0.95)

	# Calculate view forward direction based on current cockpit view
	var view_fwd: Vector3 = -global_transform.basis.z
	var view_wings: Vector3 = global_transform.basis.x
	match controller.current_view:
		FlightController.CockpitView.REAR:
			view_fwd = global_transform.basis.z
			view_wings = -global_transform.basis.x
		FlightController.CockpitView.LEFT:
			view_fwd = -global_transform.basis.x
			view_wings = -global_transform.basis.z
		FlightController.CockpitView.RIGHT:
			view_fwd = global_transform.basis.x
			view_wings = global_transform.basis.z
		_:
			view_fwd = -global_transform.basis.z
			view_wings = global_transform.basis.x

	var aim_target: Vector3 = global_position + (view_fwd * 800.0)
	if camera != null and controller.current_view == FlightController.CockpitView.FRONT:
		var xhair_pos: Vector2 = cockpit_hud.get_crosshair_screen_pos() if (cockpit_hud != null and is_instance_valid(cockpit_hud)) else Vector2(1280.0 * 0.5, 720.0 * 0.62 * 0.55)
		var ray_normal: Vector3 = camera.project_ray_normal(xhair_pos)
		aim_target = camera.global_position + ray_normal * 800.0

	var world_parent: Node = get_parent()
	if world_parent == null:
		world_parent = self

	# Twin laser beams from wing hardpoints converging at crosshair target
	for side in [-1.5, 1.5]:
		var bolt := LaserBolt.new()
		world_parent.add_child(bolt)
		var spawn_pos: Vector3 = global_position + (view_fwd * 3.0) + (view_wings * side) - (global_transform.basis.y * 0.3)
		var bolt_dir: Vector3 = (aim_target - spawn_pos).normalized()
		bolt.setup(spawn_pos, bolt_dir, laser_col, 800.0, self)


func find_missile_target() -> Node3D:
	var candidates := get_tree().get_nodes_in_group("targetable_ships")
	var best_target: Node3D = null
	var best_score: float = -999999.0

	var cam_pos: Vector3 = camera.global_position if camera != null else global_position
	var fwd: Vector3 = -camera.global_transform.basis.z if camera != null else -global_transform.basis.z

	for node in candidates:
		if not (node is Node3D) or node == self or not is_instance_valid(node):
			continue
		var n3d := node as Node3D
		var to_node: Vector3 = n3d.global_position - cam_pos
		var dist: float = to_node.length()
		if dist < 5.0 or dist > 5000.0:
			continue
		var dir: Vector3 = to_node / dist
		var dot: float = fwd.dot(dir)
		# Score based on alignment with crosshair view and proximity
		if dot > 0.30: # within ~72 degree frontal cone
			var score: float = dot * 2000.0 - dist
			if score > best_score:
				best_score = score
				best_target = n3d

	# If none in frontal cone, fallback to closest target within 2500m
	if best_target == null:
		var closest_dist: float = 2500.0
		for node in candidates:
			if not (node is Node3D) or node == self or not is_instance_valid(node):
				continue
			var n3d := node as Node3D
			var dist: float = cam_pos.distance_to(n3d.global_position)
			if dist < closest_dist and dist > 5.0:
				closest_dist = dist
				best_target = n3d

	return best_target


func fire_missile() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var missiles_count: int = 3
	if ustate != null:
		missiles_count = int(ustate.equipment.get("missiles", 0))

	if missiles_count <= 0:
		var eb: Node = get_node_or_null("/root/EventBus")
		if eb and eb.has_signal("docking_failed"):
			eb.docking_failed.emit("NO MISSILES REMAINING")
		return

	# Decrement missiles carried and update visual equipment
	if ustate != null:
		ustate.equipment["missiles"] = missiles_count - 1
		if ship_visual != null:
			ship_visual.apply_equipment(ustate.equipment)

	# Acquire target lock
	var target: Node3D = find_missile_target()

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		eb.missile_fired.emit(target)

	# Update HUD status banner
	if cockpit_hud != null:
		if target != null:
			var t_name: String = target.name.replace("_", " ").to_upper()
			cockpit_hud.docking_banner = "MISSILE LOCK ACQUIRED: %s" % t_name
			cockpit_hud.docking_banner_color = Color("#FF9020")
		else:
			cockpit_hud.docking_banner = "MISSILE FIRED (NO TARGET LOCK)"
			cockpit_hud.docking_banner_color = Color("#FFD030")

	# Play missile launch sound
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("missile_launch")

	# Spawn visible 3D missile model accelerating forward and homing on target
	var world_parent: Node = get_parent()
	if world_parent == null:
		world_parent = self

	var missile := GuidedMissile.new()
	world_parent.add_child(missile)
	var spawn_pos: Vector3 = global_position - (global_transform.basis.y * 1.0) - (global_transform.basis.z * 1.5)
	missile.setup(spawn_pos, -global_transform.basis.z, controller.speed, target)


func take_damage(amount: float, from_dir: Vector3 = Vector3.ZERO) -> void:
	var is_front_hit: bool = true
	if from_dir.length_squared() > 0.01:
		var ship_fwd: Vector3 = -global_transform.basis.z
		is_front_hit = from_dir.dot(ship_fwd) < 0.0 # opposing vectors = hit from ahead

	var shield_drain: float = amount / 70.0
	if cockpit_hud != null:
		if is_front_hit:
			if cockpit_hud.forward_shield > 0.0:
				cockpit_hud.forward_shield = maxf(0.0, cockpit_hud.forward_shield - shield_drain)
			else:
				_drain_energy(amount)
		else:
			if cockpit_hud.aft_shield > 0.0:
				cockpit_hud.aft_shield = maxf(0.0, cockpit_hud.aft_shield - shield_drain)
			else:
				_drain_energy(amount)

		cockpit_hud.trigger_damage_flash()

	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		if (is_front_hit and cockpit_hud != null and cockpit_hud.forward_shield > 0.0) or (!is_front_hit and cockpit_hud != null and cockpit_hud.aft_shield > 0.0):
			md.play_sfx("shield_impact")
		else:
			md.play_sfx("hull_hit")


func _drain_energy(amount: float) -> void:
	if cockpit_hud != null:
		cockpit_hud.energy_banks = maxf(0.0, cockpit_hud.energy_banks - (amount / 120.0))
		if cockpit_hud.energy_banks <= 0.0:
			_explode()


func _explode() -> void:
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("player_took_damage"):
		eb.player_took_damage.emit(0.0, 100.0)
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("hull_hit")
	if cockpit_hud != null:
		cockpit_hud.show_game_over_destruction()



func toggle_flight_mode() -> void:
	if controller.flight_mode == FlightController.FlightMode.ARCADE_SIM:
		controller.flight_mode = FlightController.FlightMode.CLASSIC_1984
	else:
		controller.flight_mode = FlightController.FlightMode.ARCADE_SIM
	mode_changed.emit(controller.flight_mode)


func set_view(view: FlightController.CockpitView) -> void:
	controller.set_view(view)
	_target_camera_rotation_y = controller.get_view_rotation_y()
	view_changed.emit(view)


func _physics_process(delta: float) -> void:
	# Read user input axes (locked during automated station launch)
	var pitch_in: float = 0.0
	var roll_in: float = 0.0
	var yaw_in: float = 0.0
	var throttle_in: float = 0.0

	if not controls_locked:
		pitch_in = Input.get_axis("pitch_down", "pitch_up")
		roll_in = Input.get_axis("roll_left", "roll_right")
		yaw_in = Input.get_axis("yaw_left", "yaw_right")
		throttle_in = Input.get_axis("throttle_down", "throttle_up")

		# Merge mouse flight inputs if enabled
		if mouse_flight_enabled and controller.flight_mode == FlightController.FlightMode.ARCADE_SIM:
			pitch_in += _mouse_input.y
			yaw_in += -_mouse_input.x
			_mouse_input = Vector2.ZERO
	else:
		_mouse_input = Vector2.ZERO

	# Tick the flight simulation
	controller.tick_flight(delta, pitch_in, roll_in, yaw_in, throttle_in)

	# Apply controller transform to this node
	global_transform = controller.transform

	# Smoothly align camera pivot to view orientation
	camera_pivot.rotation.y = lerp_angle(camera_pivot.rotation.y, _target_camera_rotation_y, 14.0 * delta)

	# Tactical Combat: Laser cooling, ECM power drain & pulses
	var t_cfg: Dictionary = GameData.get_tactical_combat_config()
	var lt_cfg: Dictionary = t_cfg.get("laser_thermal", {})
	var cool_rate: float = float(lt_cfg.get("cooling_rate_per_sec", 0.26))
	laser_temp = maxf(0.0, laser_temp - cool_rate * delta)
	if laser_overheated and laser_temp <= float(lt_cfg.get("cooldown_threshold", 0.60)):
		laser_overheated = false

	if is_ecm_active:
		var ecm_cfg: Dictionary = t_cfg.get("ecm", {})
		var drain: float = float(ecm_cfg.get("energy_drain_per_sec", 0.08))
		if cockpit_hud != null:
			cockpit_hud.energy_banks = maxf(0.0, cockpit_hud.energy_banks - drain * delta)
			if cockpit_hud.energy_banks <= 0.0:
				is_ecm_active = false
				cockpit_hud.docking_banner = "ECM OFFLINE: ENERGY DEPLETED"
				cockpit_hud.docking_banner_color = Color("#FF4040")
		_ecm_pulse_timer += delta
		var p_interval: float = float(ecm_cfg.get("pulse_interval_sec", 0.45))
		if _ecm_pulse_timer >= p_interval:
			_ecm_pulse_timer = 0.0
			_fire_ecm_pulse(float(ecm_cfg.get("range_meters", 1500.0)))

	# Check fuel scooping of floating space cargo
	_check_cargo_scooping()

	if cockpit_hud != null:
		cockpit_hud.laser_temp = laser_temp

	speed_changed.emit(controller.speed, controller.max_speed)


func _check_cargo_scooping() -> void:
	var cargo_list := get_tree().get_nodes_in_group("space_cargo")
	if cargo_list.is_empty():
		return

	var scoop_cfg: Dictionary = GameData.get_tactical_combat_config().get("fuel_scoop", {})
	var s_radius: float = float(scoop_cfg.get("scoop_radius_meters", 14.0))
	var max_spd: float = float(scoop_cfg.get("max_safe_scoop_speed_mps", 32.0))

	for node in cargo_list:
		if node != null and is_instance_valid(node) and (node is SpaceCargo):
			var cargo := node as SpaceCargo
			var dist: float = global_position.distance_to(cargo.global_position)
			if dist <= s_radius:
				_handle_scoop_cargo(cargo, max_spd, scoop_cfg)
				break


func _handle_scoop_cargo(cargo: SpaceCargo, max_safe_spd: float, scoop_cfg: Dictionary) -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var has_scoop: bool = bool(ustate.equipment.get("fuel_scoops", false)) if ustate != null else false

	if not has_scoop:
		take_damage(5.0)
		cargo.drift_velocity += -global_transform.basis.z * 15.0
		if cockpit_hud != null:
			cockpit_hud.docking_banner = "CARGO IMPACT: NO FUEL SCOOPS INSTALLED"
			cockpit_hud.docking_banner_color = Color("#FFD030")
		return

	if controller != null and controller.speed > max_safe_spd:
		take_damage(float(scoop_cfg.get("damage_on_smash", 12.0)))
		cargo.take_damage(100.0)
		if cockpit_hud != null:
			cockpit_hud.docking_banner = "CARGO DESTROYED BY HIGH-SPEED IMPACT (MAX %d m/s)" % int(max_safe_spd)
			cockpit_hud.docking_banner_color = Color("#FF4040")
		return

	# Safely scooped!
	var c_id: String = cargo.commodity_id
	var qty: int = cargo.quantity
	if ustate != null:
		var current_cargo_hold: int = 0
		for k in ustate.cargo_inventory.keys():
			current_cargo_hold += int(ustate.cargo_inventory[k])
		if current_cargo_hold + qty <= ustate.cargo_capacity_tonnes:
			ustate.cargo_inventory[c_id] = int(ustate.cargo_inventory.get(c_id, 0)) + qty
		else:
			# Hold full, convert to scrap credits
			ustate.credits += 15.0

	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("docking_chime")

	if cockpit_hud != null:
		cockpit_hud.docking_banner = "SCOOPED: %d TONNE %s" % [qty, c_id.to_upper().replace("_", " ")]
		cockpit_hud.docking_banner_color = Color("#00FF58")

	cargo.queue_free()


func _update_view_rotation(immediate: bool = false) -> void:
	_target_camera_rotation_y = controller.get_view_rotation_y()
	if immediate and camera_pivot != null:
		camera_pivot.rotation.y = _target_camera_rotation_y
