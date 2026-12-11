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
var ui_input_blocked: bool = false
var cockpit_hud: CockpitHUD = null

# Tactical Combat & Equipment State
var is_ecm_active: bool = false
var _ecm_pulse_timer: float = 0.0
var is_cloaked: bool = false
var is_ecm_jammer_on: bool = false
var laser_temp: float = 0.0
var laser_overheated: bool = false
var _asteroid_collision_cooldown: float = 0.0
var _ship_collision_cooldown: float = 0.0
var missile_armed: bool = false
var missile_locked_target: Node3D = null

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
	camera.far = 30000.0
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
	if controls_locked or ui_input_blocked:
		return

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
	if event.is_action_pressed("toggle_flight_mode") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M):
		toggle_flight_mode()

	# ECM Toggle ('E' key)
	if event.is_action_pressed("ecm_cycle") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E):
		trigger_ecm()

	# Energy Bomb ('TAB' key)
	if event.is_action_pressed("energy_bomb") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB):
		trigger_energy_bomb()

	# Laser Firing: Left Mouse Button or 'F' key (never Spacebar which is throttle up, and never 'A' key which is steer left)
	var should_fire_laser: bool = false
	if event.is_action_pressed("fire_laser"):
		if not (event is InputEventMouseButton and _mouse_fire_safe_timer > 0.0):
			should_fire_laser = true
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_F:
			should_fire_laser = true

	if should_fire_laser:
		fire_laser()

	# Missile Arm / Fire ('T' key: 1st press arms & locks, 2nd press fires) & Unarm ('X' key)
	if event.is_action_pressed("missile_fire") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T):
		if not missile_armed:
			arm_missile()
		else:
			fire_missile()
	elif event.is_action_pressed("missile_unarm") or (event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_X or event.physical_keycode == KEY_U)):
		unarm_missile()
	elif event.is_action_pressed("escape_pod") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_P):
		eject_escape_pod(true)
	elif event.is_action_pressed("jettison_cargo") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B):
		jettison_cargo()
	elif event.is_action_pressed("toggle_cloak") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_L):
		toggle_cloak()
	elif event.is_action_pressed("toggle_ecm_jammer") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Z):
		toggle_ecm_jammer()


func toggle_cloak() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var has_cloak: bool = bool(ustate.equipment.get("cloaking_device", false)) if ustate != null else false
	if not has_cloak:
		if cockpit_hud != null:
			cockpit_hud.show_alert_banner("NO CLOAKING DEVICE INSTALLED", Color("#FFD030"), 2.0)
		return
	is_cloaked = not is_cloaked
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("cloak_toggled"):
		eb.cloak_toggled.emit(is_cloaked)
	if cockpit_hud != null:
		cockpit_hud.show_alert_banner("CLOAKING DEVICE ENGAGED" if is_cloaked else "CLOAKING DEVICE DISENGAGED", Color("#B088FF") if is_cloaked else Color("#828B99"), 2.0)


func toggle_ecm_jammer() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var has_jammer: bool = bool(ustate.equipment.get("ecm_jammer", false)) if ustate != null else false
	if not has_jammer:
		if cockpit_hud != null:
			cockpit_hud.show_alert_banner("NO E.C.M. JAMMER INSTALLED", Color("#FFD030"), 2.0)
		return
	is_ecm_jammer_on = not is_ecm_jammer_on
	if cockpit_hud != null:
		cockpit_hud.show_alert_banner("E.C.M. JAMMER ACTIVE" if is_ecm_jammer_on else "E.C.M. JAMMER STANDBY", Color("#40D8FF") if is_ecm_jammer_on else Color("#828B99"), 2.0)


func is_ecm_jammer_active() -> bool:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null and not bool(ustate.equipment.get("ecm_jammer", false)):
		return false
	return is_ecm_jammer_on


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

	# Load weapon-specific stats from externalized config
	var weapons_cfg: Dictionary = cfg.get("weapons", {})
	var w_cfg: Dictionary = weapons_cfg.get(laser_id, {})
	var heat_per_shot: float = float(w_cfg.get("heat_per_shot", lt_cfg.get("heat_per_shot", 0.12)))
	var bolt_damage: float = float(w_cfg.get("damage", 25.0))
	var bolt_speed: float = float(w_cfg.get("bolt_speed", 800.0))
	var can_mine: bool = bool(w_cfg.get("can_mine_asteroids", false))

	# Add thermal heat
	laser_temp = minf(1.0, laser_temp + heat_per_shot)
	if laser_temp >= overheat_th:
		laser_overheated = true
		if cockpit_hud != null:
			cockpit_hud.docking_banner = "LASER OVERHEATED!"
			cockpit_hud.docking_banner_color = Color("#FF4040")

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		eb.player_fired_laser.emit(0, true)

	var laser_col := Color(str(w_cfg.get("color", "#FF4040")))
	if not w_cfg.has("color"):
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
		bolt.setup(spawn_pos, bolt_dir, laser_col, bolt_speed, self, bolt_damage, can_mine)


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


func arm_missile() -> bool:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var missiles_count: int = int(ustate.equipment.get("missiles", 0)) if ustate != null else 3
	if missiles_count <= 0:
		if cockpit_hud != null:
			cockpit_hud.show_alert_banner("NO MISSILES REMAINING", Color("#FFD030"), 2.0)
		return false

	missile_armed = true
	missile_locked_target = find_missile_target()
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("missile_armed"):
		eb.missile_armed.emit()
	if cockpit_hud != null:
		cockpit_hud.missile_target_locked = (missile_locked_target != null)
		if missile_locked_target != null:
			var t_name: String = missile_locked_target.name.replace("_", " ").to_upper()
			cockpit_hud.show_alert_banner("MISSILE LOCKED: %s — [T] FIRE / [X] UNARM" % t_name, Color("#FF9020"), 2.5)
		else:
			cockpit_hud.show_alert_banner("MISSILE ARMED (NO TARGET LOCK) — [T] FIRE / [X] UNARM", Color("#FFD030"), 2.5)
	return true


func unarm_missile() -> void:
	if not missile_armed:
		return
	missile_armed = false
	missile_locked_target = null
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("missile_unarmed"):
		eb.missile_unarmed.emit()
	if cockpit_hud != null:
		cockpit_hud.missile_target_locked = false
		cockpit_hud.show_alert_banner("MISSILE DISARMED", Color("#828B99"), 1.5)


func fire_missile() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var missiles_count: int = 3
	if ustate != null:
		missiles_count = int(ustate.equipment.get("missiles", 0))

	if missiles_count <= 0:
		missile_armed = false
		missile_locked_target = null
		var eb: Node = get_node_or_null("/root/EventBus")
		if eb and eb.has_signal("docking_failed"):
			eb.docking_failed.emit("NO MISSILES REMAINING")
		return

	# Decrement missiles carried and update visual equipment
	if ustate != null:
		ustate.equipment["missiles"] = missiles_count - 1
		if ship_visual != null:
			ship_visual.apply_equipment(ustate.equipment)

	# Use pre-acquired lock if valid, otherwise acquire target lock
	var target: Node3D = missile_locked_target if (missile_locked_target != null and is_instance_valid(missile_locked_target)) else find_missile_target()
	missile_armed = false
	missile_locked_target = null
	if cockpit_hud != null:
		cockpit_hud.missile_target_locked = false

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		eb.missile_fired.emit(target)

	# Update HUD status banner
	if cockpit_hud != null:
		if target != null:
			var t_name: String = target.name.replace("_", " ").to_upper()
			cockpit_hud.show_alert_banner("MISSILE LAUNCHED AT %s" % t_name, Color("#FF9020"), 2.0)
		else:
			cockpit_hud.show_alert_banner("MISSILE FIRED (NO TARGET LOCK)", Color("#FFD030"), 2.0)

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
	missile.setup(spawn_pos, -global_transform.basis.z, controller.speed, target, self, false)


func take_damage(amount: float, from_dir: Vector3 = Vector3.ZERO) -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		amount *= ustate.get_incoming_damage_multiplier()

	var is_front_hit: bool = true
	if from_dir.length_squared() > 0.01:
		var ship_fwd: Vector3 = -global_transform.basis.z
		is_front_hit = from_dir.dot(ship_fwd) < 0.0 # opposing vectors = hit from ahead

	var shield_drain: float = amount / 70.0
	var shield_absorbed: bool = false
	if cockpit_hud != null:
		if is_front_hit:
			var prev_shield: float = cockpit_hud.forward_shield
			if prev_shield > 0.0:
				shield_absorbed = prev_shield >= shield_drain
				cockpit_hud.forward_shield = maxf(0.0, prev_shield - shield_drain)
				if shield_drain > prev_shield:
					_drain_energy((shield_drain - prev_shield) * 70.0)
			else:
				_drain_energy(amount)
		else:
			var prev_shield: float = cockpit_hud.aft_shield
			if prev_shield > 0.0:
				shield_absorbed = prev_shield >= shield_drain
				cockpit_hud.aft_shield = maxf(0.0, prev_shield - shield_drain)
				if shield_drain > prev_shield:
					_drain_energy((shield_drain - prev_shield) * 70.0)
			else:
				_drain_energy(amount)

		cockpit_hud.trigger_damage_flash()

	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		if shield_absorbed:
			md.play_sfx("shield_impact")
		else:
			md.play_sfx("hull_hit")


func _drain_energy(amount: float) -> void:
	if cockpit_hud != null:
		cockpit_hud.energy_banks = maxf(0.0, cockpit_hud.energy_banks - (amount / 120.0))
		if cockpit_hud.energy_banks <= 0.0:
			_explode()


func jettison_cargo(commodity_id: String = "") -> bool:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate == null:
		return false

	var chosen_id: String = commodity_id
	if chosen_id.is_empty():
		for k in ustate.cargo_inventory.keys():
			if int(ustate.cargo_inventory[k]) > 0:
				chosen_id = str(k)
				break

	if chosen_id.is_empty() or int(ustate.cargo_inventory.get(chosen_id, 0)) <= 0:
		if cockpit_hud != null:
			cockpit_hud.show_alert_banner("CARGO HOLD EMPTY — NOTHING TO JETTISON", Color("#FFD030"), 2.0)
		return false

	ustate.cargo_inventory[chosen_id] = int(ustate.cargo_inventory[chosen_id]) - 1
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("cargo_changed"):
		eb.cargo_changed.emit(chosen_id, int(ustate.cargo_inventory[chosen_id]))

	var world_parent: Node = get_parent()
	if world_parent == null:
		world_parent = self
	var canister := SpaceCargo.new()
	world_parent.add_child(canister)
	var spawn_pos: Vector3 = global_position + (global_transform.basis.z * 14.0) - (global_transform.basis.y * 2.0)
	var drift: Vector3 = global_transform.basis.z * 4.0
	var c_type: String = "plate" if chosen_id == "alloys" else "canister"
	canister.setup(chosen_id, 1, c_type, drift)
	canister.global_position = spawn_pos

	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("docking_chime")
	if cockpit_hud != null:
		cockpit_hud.show_alert_banner("JETTISONED: 1 TONNE %s" % chosen_id.to_upper().replace("_", " "), Color("#40D8FF"), 2.0)
	return true


func eject_escape_pod(transition_scene: bool = true) -> bool:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate == null or not bool(ustate.equipment.get("escape_pod", false)):
		if cockpit_hud != null:
			cockpit_hud.show_alert_banner("NO ESCAPE POD INSTALLED", Color("#FFD030"), 2.0)
		return false

	ustate.equipment["escape_pod"] = false
	for k in ustate.cargo_inventory.keys():
		ustate.cargo_inventory[k] = 0
	ustate.legal_status = 0
	ustate.is_launching_from_station = true

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("legal_status_changed"):
		eb.legal_status_changed.emit(0, ustate.get_legal_status_string())

	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("docking_chime")

	if cockpit_hud != null:
		cockpit_hud.is_destroyed = false
		cockpit_hud.forward_shield = 1.0
		cockpit_hud.aft_shield = 1.0
		cockpit_hud.energy_banks = 1.0
		cockpit_hud.show_alert_banner("ESCAPE POD EJECTED — TRANSFERRING TO STATION", Color("#00FF58"), 2.5)

	if transition_scene and is_inside_tree():
		get_tree().call_deferred("change_scene_to_file", "res://game/station/station_ui.tscn")
	return true


func _explode() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null and bool(ustate.equipment.get("escape_pod", false)):
		eject_escape_pod(true)
		return

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("player_took_damage"):
		eb.player_took_damage.emit(0.0, 100.0)
	if eb and eb.has_signal("player_destroyed"):
		eb.player_destroyed.emit()
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("hull_hit")
	if cockpit_hud != null:
		cockpit_hud.show_game_over_destruction()
	controls_locked = true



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


var _cached_tactical_cfg: Dictionary = {}
var _cached_ustate: UniverseStateNode = null
var _scoop_tick_counter: int = 0
var _mouse_fire_safe_timer: float = 0.0


func set_post_launch_weapons_safe(duration: float = 1.5) -> void:
	_mouse_fire_safe_timer = maxf(_mouse_fire_safe_timer, duration)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_mouse_fire_safe_timer = maxf(_mouse_fire_safe_timer, 0.25)


func _get_tactical_cfg() -> Dictionary:
	if _cached_tactical_cfg.is_empty():
		_cached_tactical_cfg = GameData.get_tactical_combat_config()
	return _cached_tactical_cfg


func _get_ustate() -> UniverseStateNode:
	if _cached_ustate == null:
		_cached_ustate = get_node_or_null("/root/UniverseState")
	return _cached_ustate


func _physics_process(delta: float) -> void:
	if _mouse_fire_safe_timer > 0.0:
		_mouse_fire_safe_timer = maxf(0.0, _mouse_fire_safe_timer - delta)
	# Read user input axes (locked during automated station launch)
	var pitch_in: float = 0.0
	var roll_in: float = 0.0
	var yaw_in: float = 0.0
	var throttle_in: float = 0.0

	if not controls_locked and not ui_input_blocked:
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
	var prev_pos: Vector3 = controller.transform.origin
	controller.tick_flight(delta, pitch_in, roll_in, yaw_in, throttle_in)

	# Apply controller transform to this node
	global_transform = controller.transform

	# Swept collision check against solid asteroids, boulders, splinters, and AI ships
	_asteroid_collision_cooldown = maxf(0.0, _asteroid_collision_cooldown - delta)
	_ship_collision_cooldown = maxf(0.0, _ship_collision_cooldown - delta)
	_check_asteroid_collisions(prev_pos, controller.transform.origin)
	_check_ship_collisions(prev_pos, controller.transform.origin)

	# Smoothly align camera pivot to view orientation
	camera_pivot.rotation.y = lerp_angle(camera_pivot.rotation.y, _target_camera_rotation_y, 14.0 * delta)

	# Tactical Combat: Laser cooling, ECM power drain & pulses
	var t_cfg: Dictionary = _get_tactical_cfg()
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

	if is_cloaked and cockpit_hud != null:
		cockpit_hud.energy_banks = maxf(0.0, cockpit_hud.energy_banks - 0.10 * delta)
		if cockpit_hud.energy_banks <= 0.0:
			is_cloaked = false
			var eb_clk: Node = get_node_or_null("/root/EventBus")
			if eb_clk and eb_clk.has_signal("cloak_toggled"):
				eb_clk.cloak_toggled.emit(false)
			cockpit_hud.show_alert_banner("CLOAK OFFLINE: ENERGY DEPLETED", Color("#FF4040"), 2.0)

	# Check fuel scooping of floating space cargo (every 3rd physics tick)
	_scoop_tick_counter += 1
	if _scoop_tick_counter >= 3:
		_scoop_tick_counter = 0
		_check_cargo_scooping()

	if cockpit_hud != null:
		cockpit_hud.laser_temp = laser_temp

	speed_changed.emit(controller.speed, controller.max_speed)


func _check_asteroid_collisions(prev_pos: Vector3, cur_pos: Vector3) -> void:
	if controls_locked or _asteroid_collision_cooldown > 0.0:
		return

	var asteroids := get_tree().get_nodes_in_group("mineable_asteroids")
	if asteroids.is_empty():
		return

	for node in asteroids:
		if node == null or not is_instance_valid(node) or node.is_queued_for_deletion() or not (node is SpaceAsteroid):
			continue
		var ast := node as SpaceAsteroid
		var seg: Vector3 = cur_pos - prev_pos
		var seg_len_sq: float = seg.length_squared()
		var closest_pt: Vector3 = cur_pos
		if seg_len_sq > 1e-6:
			var t: float = clampf((ast.global_position - prev_pos).dot(seg) / seg_len_sq, 0.0, 1.0)
			closest_pt = prev_pos + seg * t
		var rad: float = ast.get_collision_radius()
		if closest_pt.distance_squared_to(ast.global_position) <= rad * rad:
			_handle_asteroid_collision(ast, closest_pt)
			break


func _handle_asteroid_collision(ast: SpaceAsteroid, hit_pos: Vector3) -> void:
	var t_cfg: Dictionary = GameData.get_tactical_combat_config()
	var mining_cfg: Dictionary = t_cfg.get("asteroid_mining", {})
	var col_cfg: Dictionary = mining_cfg.get("collision", {})
	var scoop_cfg: Dictionary = t_cfg.get("fuel_scoop", {})

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")

	# Canonical BBC Micro Elite Part 7-8: Splinters can be scooped if fuel scoops are fitted & speed is safe
	if ast.is_scoopable():
		var has_scoop: bool = bool(ustate.equipment.get("fuel_scoops", false)) if ustate != null else false
		var max_safe_spd: float = float(scoop_cfg.get("max_safe_scoop_speed_mps", 32.0))
		if has_scoop and controller != null and controller.speed <= max_safe_spd:
			var commodity: String = str(col_cfg.get("splinter_scoop_commodity", "minerals"))
			if ustate != null:
				var current_cargo_hold: int = 0
				for k in ustate.cargo_inventory.keys():
					current_cargo_hold += int(ustate.cargo_inventory[k])
				if current_cargo_hold + 1 <= ustate.cargo_capacity_tonnes:
					ustate.cargo_inventory[commodity] = int(ustate.cargo_inventory.get(commodity, 0)) + 1
				else:
					ustate.credits += 15.0

			var md_scoop: Node = get_node_or_null("/root/MusicDirector")
			if md_scoop and md_scoop.has_method("play_sfx"):
				md_scoop.play_sfx("docking_chime")

			if cockpit_hud != null:
				cockpit_hud.show_alert_banner("SCOOPED: 1 TONNE %s" % commodity.to_upper().replace("_", " "), Color("#00FF58"), 2.0)

			ast.queue_free()
			return

	# Solid impact (Asteroid, Boulder, or unscooped / high-speed Splinter)
	_asteroid_collision_cooldown = float(col_cfg.get("collision_cooldown_sec", 0.45))

	var impact_normal: Vector3 = hit_pos - ast.global_position
	if impact_normal.length_squared() < 1e-4:
		impact_normal = global_transform.basis.z
	impact_normal = impact_normal.normalized()

	var player_spd: float = controller.speed if controller != null else 0.0
	var player_vel: Vector3 = -global_transform.basis.z * player_spd
	var rel_vel: Vector3 = player_vel - ast.drift_velocity
	var closing_speed: float = maxf(maxf(0.0, -rel_vel.dot(impact_normal)), absf(player_spd) * 0.5)

	# Physical repulsion & rebound outside collision envelope
	var sep_margin: float = float(col_cfg.get("separation_margin_meters", 4.0))
	var rebound_spd: float = float(col_cfg.get("rebound_speed_mps", -8.0))
	var pushed_pos: Vector3 = ast.global_position + impact_normal * (ast.get_collision_radius() + sep_margin)
	if controller != null:
		controller.transform.origin = pushed_pos
		controller.speed = rebound_spd
		controller.target_speed = 0.0
		global_transform = controller.transform
	else:
		global_position = pushed_pos

	# Canonical OOPS damage scaled by relative closing velocity
	var vel_ref: float = float(col_cfg.get("velocity_reference_mps", 35.0))
	var vel_scale: float = clampf(0.5 + (closing_speed / vel_ref), 0.5, 2.0)
	var damage: float = ast.get_collision_base_damage() * vel_scale
	take_damage(damage, impact_normal)

	if ast.is_scoopable():
		var md_hit: Node = get_node_or_null("/root/MusicDirector")
		if md_hit and md_hit.has_method("play_sfx"):
			md_hit.play_sfx("hull_hit")
		if cockpit_hud != null:
			cockpit_hud.show_alert_banner("SPLINTER IMPACT: HULL DAMAGE", Color("#FF4040"), 2.0)
		ast.queue_free()
	else:
		var rock_mult: float = float(col_cfg.get("rock_ram_damage_multiplier", 1.2))
		var rock_dmg: float = maxf(5.0, closing_speed * rock_mult)
		ast.take_damage(rock_dmg, -impact_normal)
		if cockpit_hud != null:
			cockpit_hud.show_alert_banner("WARNING: %s COLLISION!" % ast.asteroid_size.to_upper(), Color("#FF4040"), 2.0)


func _check_ship_collisions(prev_pos: Vector3, cur_pos: Vector3) -> void:
	if controls_locked or _ship_collision_cooldown > 0.0:
		return

	var sc_cfg: Dictionary = _get_tactical_cfg().get("ship_collision", {})
	var ship_radius: float = float(sc_cfg.get("default_ship_radius_meters", 14.0))
	var ship_radius_sq: float = ship_radius * ship_radius

	var ships := get_tree().get_nodes_in_group("targetable_ships")
	for node in ships:
		if node == null or not is_instance_valid(node) or node.is_queued_for_deletion() or not (node is AIShip):
			continue
		var ai := node as AIShip
		var seg: Vector3 = cur_pos - prev_pos
		var seg_len_sq: float = seg.length_squared()
		var closest_pt: Vector3 = cur_pos
		if seg_len_sq > 1e-6:
			var t: float = clampf((ai.global_position - prev_pos).dot(seg) / seg_len_sq, 0.0, 1.0)
			closest_pt = prev_pos + seg * t
		if closest_pt.distance_squared_to(ai.global_position) <= ship_radius_sq:
			if ai.is_inert:
				_handle_scoop_inert_thargon(ai)
				break
			_handle_ship_collision(ai, closest_pt, sc_cfg, ship_radius)
			break


func _handle_scoop_inert_thargon(ai: AIShip) -> void:
	var t_cfg: Dictionary = GameData.get_tactical_combat_config()
	var scoop_cfg: Dictionary = t_cfg.get("fuel_scoop", {})
	var rare_cfg: Dictionary = t_cfg.get("rare_encounters", {})
	var max_safe_spd: float = float(scoop_cfg.get("max_safe_scoop_speed_mps", 32.0))
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var has_scoop: bool = bool(ustate.equipment.get("fuel_scoops", false)) if ustate != null else false
	var cur_spd: float = controller.speed if controller != null else 0.0
	if not has_scoop or cur_spd > max_safe_spd:
		take_damage(10.0)
		ai.queue_free()
		if cockpit_hud != null:
			cockpit_hud.show_alert_banner("THARGON IMPACT: SCOOP FAILED", Color("#FFD030"), 2.0)
		return
	var comm_id: String = str(rare_cfg.get("inert_thargon_commodity", "alien_items"))
	if ustate != null:
		var hold_used: int = 0
		for k in ustate.cargo_inventory.keys():
			hold_used += int(ustate.cargo_inventory[k])
		if hold_used + 1 <= ustate.cargo_capacity_tonnes:
			ustate.cargo_inventory[comm_id] = int(ustate.cargo_inventory.get(comm_id, 0)) + 1
		else:
			ustate.credits += 50.0
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("docking_chime")
	if cockpit_hud != null:
		cockpit_hud.show_alert_banner("SCOOPED INERT THARGON: 1T %s" % comm_id.to_upper().replace("_", " "), Color("#00FF58"), 2.5)
	ai.queue_free()


func _handle_ship_collision(ai: AIShip, hit_pos: Vector3, sc_cfg: Dictionary, ship_radius: float) -> void:
	_ship_collision_cooldown = float(sc_cfg.get("cooldown_sec", 0.5))

	var impact_normal: Vector3 = hit_pos - ai.global_position
	if impact_normal.length_squared() < 1e-4:
		impact_normal = global_transform.basis.z
	impact_normal = impact_normal.normalized()

	var sep_margin: float = float(sc_cfg.get("separation_margin_meters", 6.0))
	var rebound_spd: float = float(sc_cfg.get("rebound_speed_mps", -10.0))
	var pushed_pos: Vector3 = ai.global_position + impact_normal * (ship_radius + sep_margin)
	if controller != null:
		controller.transform.origin = pushed_pos
		controller.speed = rebound_spd
		controller.target_speed = 0.0
		global_transform = controller.transform
	else:
		global_position = pushed_pos

	var base_dmg: float = float(sc_cfg.get("base_damage", 38.0))
	take_damage(base_dmg, impact_normal)
	ai.take_damage(50.0, -impact_normal)

	if cockpit_hud != null:
		cockpit_hud.show_alert_banner("WARNING: SHIP COLLISION!", Color("#FF4040"), 2.0)


func _check_cargo_scooping() -> void:
	var cargo_list := get_tree().get_nodes_in_group("space_cargo")
	if cargo_list.is_empty():
		return

	var scoop_cfg: Dictionary = _get_tactical_cfg().get("fuel_scoop", {})
	var s_radius: float = float(scoop_cfg.get("scoop_radius_meters", 14.0))
	var s_radius_sq: float = s_radius * s_radius
	var max_spd: float = float(scoop_cfg.get("max_safe_scoop_speed_mps", 32.0))

	for node in cargo_list:
		if node != null and is_instance_valid(node) and (node is SpaceCargo):
			var cargo := node as SpaceCargo
			if global_position.distance_squared_to(cargo.global_position) <= s_radius_sq:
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
