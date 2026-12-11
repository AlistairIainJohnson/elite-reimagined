class_name StationDockingController
extends Node

## Station Docking Controller & Autopilot for Elite Reimagined.
## Implements authentic 1984 BBC Micro docking checks & Docking Computer autopilot:
## 1. Approach Corridor detection along the station's rotating docking axis.
## 2. Slot roll alignment checks (ship wings must match rotating slot aperture).
## 3. Speed limit enforcement (caution at 15 m/s, max 25 m/s, collision bounce if too fast).
## 4. 4-Stage Autopilot State Machine (Waypoint -> Align Corridor -> Match Roll -> Glide Slot).
## 5. Seamless transition to Station UI upon entering the docking bay tunnel.
## All tolerances and parameters are externalized in data/station_docking_config.json.

enum AutopilotState {
	OFF,
	APPROACH_WAYPOINT,
	ALIGN_CORRIDOR,
	GLIDE_SLOT,
	DOCKED
}

signal docking_status_updated(status: Dictionary)
signal docking_succeeded()
signal hermit_docking_succeeded(hermit_node: Node3D)
signal docking_failed(reason: String)
signal autopilot_toggled(active: bool)

@export var station_node: Node3D
@export var player_node: PlayerShip

# Docking Configuration (Loaded from GameData)
var safe_zone_radius: float = 1500.0
var approach_corridor_length: float = 800.0
var slot_width: float = 24.0
var slot_height: float = 8.0
var tunnel_depth: float = 25.0
var max_docking_speed: float = 25.0
var docking_caution_speed: float = 15.0
var max_angle_tolerance_classic_deg: float = 12.0
var max_angle_tolerance_arcade_deg: float = 25.0
var max_roll_tolerance_classic_deg: float = 15.0
var max_roll_tolerance_arcade_deg: float = 35.0
var autopilot_config: Dictionary = {}
var rock_hermit_config: Dictionary = {}

# Live State
var is_in_safe_zone: bool = false
var is_in_corridor: bool = false
var is_aligned: bool = false
var corridor_distance: float = 9999.0
var lateral_offset: float = 9999.0
var angle_offset_deg: float = 0.0
var roll_offset_deg: float = 0.0
var roll_match_ratio: float = 0.0
var status_banner: String = ""
var status_color: Color = Color(0.5, 0.5, 0.5)

# Autopilot State
var autopilot_active: bool = false
var autopilot_state: AutopilotState = AutopilotState.OFF
var station_hostile: bool = false
var _docking_complete: bool = false
var _cooldown_timer: float = 0.0


func set_station_hostile(hostile: bool) -> void:
	station_hostile = hostile
	if station_hostile and autopilot_active:
		autopilot_failed("STATION HOSTILE — DOCKING CLEARANCE REVOKED")


func _ready() -> void:
	add_to_group("station_docking_controllers")
	_load_config()


func _load_config() -> void:
	var cfg: Dictionary = GameData.get_docking_config()
	if cfg.is_empty():
		return
	safe_zone_radius = float(cfg.get("safe_zone_radius", safe_zone_radius))
	approach_corridor_length = float(cfg.get("approach_corridor_length", approach_corridor_length))
	slot_width = float(cfg.get("slot_width", slot_width))
	slot_height = float(cfg.get("slot_height", slot_height))
	tunnel_depth = float(cfg.get("tunnel_depth", tunnel_depth))
	max_docking_speed = float(cfg.get("max_docking_speed", max_docking_speed))
	docking_caution_speed = float(cfg.get("docking_caution_speed", docking_caution_speed))
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		var dock_mult: float = ustate.get_docking_speed_multiplier()
		max_docking_speed *= dock_mult
		docking_caution_speed *= dock_mult
	max_angle_tolerance_classic_deg = float(cfg.get("max_angle_tolerance_classic_deg", max_angle_tolerance_classic_deg))
	max_angle_tolerance_arcade_deg = float(cfg.get("max_angle_tolerance_arcade_deg", max_angle_tolerance_arcade_deg))
	max_roll_tolerance_classic_deg = float(cfg.get("max_roll_tolerance_classic_deg", max_roll_tolerance_classic_deg))
	max_roll_tolerance_arcade_deg = float(cfg.get("max_roll_tolerance_arcade_deg", max_roll_tolerance_arcade_deg))
	autopilot_config = cfg.get("autopilot", {})
	rock_hermit_config = cfg.get("rock_hermit", {})


func setup(p_station: Node3D, p_player: PlayerShip) -> void:
	station_node = p_station
	player_node = p_player


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_C:
			toggle_autopilot()


func toggle_autopilot() -> void:
	if _docking_complete:
		return
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null and not bool(ustate.equipment.get("docking_computer", false)):
		autopilot_failed("NO DOCKING COMPUTER INSTALLED")
		if player_node != null and player_node.cockpit_hud != null:
			player_node.cockpit_hud.show_alert_banner("NO DOCKING COMPUTER INSTALLED", Color("#FFD030"), 2.0)
		return
	if not is_in_safe_zone:
		autopilot_failed("OUT OF SAFE ZONE")
		return

	autopilot_active = not autopilot_active
	if autopilot_active:
		autopilot_state = AutopilotState.APPROACH_WAYPOINT
		# Request docking waltz in audio director
		var eb: Node = get_node_or_null("/root/EventBus")
		if eb:
			eb.docking_approach_started.emit()
			eb.music_state_requested.emit("docking_approach")
	else:
		autopilot_state = AutopilotState.OFF
		var eb: Node = get_node_or_null("/root/EventBus")
		if eb:
			eb.music_state_requested.emit("cruising")

	autopilot_toggled.emit(autopilot_active)


func autopilot_failed(reason: String) -> void:
	autopilot_active = false
	autopilot_state = AutopilotState.OFF
	autopilot_toggled.emit(false)
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		eb.docking_failed.emit(reason)


func _physics_process(delta: float) -> void:
	if _docking_complete or station_node == null or player_node == null:
		return

	if _cooldown_timer > 0.0:
		_cooldown_timer -= delta

	_evaluate_docking_alignment()

	if autopilot_active:
		_tick_autopilot(delta)

	_check_docking_entry()


func _evaluate_docking_alignment() -> void:
	var player_pos: Vector3 = player_node.global_position
	var station_pos: Vector3 = station_node.global_position
	var dist_to_station: float = player_pos.distance_to(station_pos)

	is_in_safe_zone = dist_to_station <= safe_zone_radius

	# Get Slot Transform
	var slot_xf: Transform3D = station_node.global_transform
	if station_node is ShipVisual and station_node.docking_slot_node != null:
		slot_xf = station_node.docking_slot_node.global_transform

	var slot_pos: Vector3 = slot_xf.origin
	# Outward normal of the docking aperture (facing out into space toward approaching ships)
	var slot_outward_fwd: Vector3 = -slot_xf.basis.z
	var slot_width_axis: Vector3 = slot_xf.basis.x

	var to_player: Vector3 = player_pos - slot_pos
	corridor_distance = to_player.dot(slot_outward_fwd)

	var lateral_vec: Vector3 = to_player - (slot_outward_fwd * corridor_distance)
	lateral_offset = lateral_vec.length()

	is_in_corridor = (corridor_distance > 0.0 and corridor_distance <= approach_corridor_length and lateral_offset <= 120.0)

	# Angular alignment: Ship's nose should point directly into the slot (-slot_outward_fwd)
	var player_fwd: Vector3 = -player_node.global_transform.basis.z
	var target_entry_dir: Vector3 = -slot_outward_fwd
	var dot_angle: float = clampf(player_fwd.dot(target_entry_dir), -1.0, 1.0)
	angle_offset_deg = rad_to_deg(acos(dot_angle))

	# Roll alignment: Ship's wings (X-axis) should align with slot width (X-axis)
	var player_wings: Vector3 = player_node.global_transform.basis.x
	var dot_roll: float = absf(player_wings.dot(slot_width_axis))
	roll_offset_deg = rad_to_deg(acos(clampf(dot_roll, -1.0, 1.0)))
	roll_match_ratio = clampf(1.0 - (roll_offset_deg / 45.0), 0.0, 1.0)

	# Determine active tolerances based on flight mode
	var max_angle_tol: float = max_angle_tolerance_arcade_deg
	var max_roll_tol: float = max_roll_tolerance_arcade_deg
	if player_node.controller != null and player_node.controller.flight_mode == FlightController.FlightMode.CLASSIC_1984:
		max_angle_tol = max_angle_tolerance_classic_deg
		max_roll_tol = max_roll_tolerance_classic_deg

	var speed: float = player_node.controller.speed if player_node.controller != null else 0.0
	var speed_ok: bool = speed <= max_docking_speed

	is_aligned = (angle_offset_deg <= max_angle_tol) and (roll_offset_deg <= max_roll_tol) and (lateral_offset <= slot_width * 0.55) and speed_ok

	# Determine HUD Status Banner text & color
	if station_hostile and is_in_safe_zone:
		status_banner = "STATION HOSTILE: DOCKING CLEARANCE REVOKED"
		status_color = Color("#FF4040")
	elif autopilot_active:
		status_banner = "AUTOPILOT: %s" % _get_autopilot_state_name()
		status_color = Color("#40D8FF")
	elif not is_in_safe_zone:
		status_banner = ""
		status_color = Color(0.5, 0.5, 0.5)
	elif is_in_corridor:
		if not speed_ok:
			status_banner = "DOCK: SPEED WARNING (MAX %d m/s)" % int(max_docking_speed)
			status_color = Color("#FF4040")
		elif is_aligned:
			status_banner = "DOCK: CORRIDOR ALIGNED (ENTRY CLEAR)"
			status_color = Color("#00FF58")
		elif roll_offset_deg > max_roll_tol:
			status_banner = "DOCK: MISALIGNED ROLL (%d° OFF)" % int(roll_offset_deg)
			status_color = Color("#FFD030")
		else:
			status_banner = "DOCK: ALIGN WITH SLOT"
			status_color = Color("#FFD030")
	else:
		status_banner = "STATION SAFE ZONE: %s" % station_node.name
		status_color = Color("#40D8FF")

	var status_dict: Dictionary = {
		"is_in_safe_zone": is_in_safe_zone,
		"is_in_corridor": is_in_corridor,
		"is_aligned": is_aligned,
		"corridor_distance": corridor_distance,
		"lateral_offset": lateral_offset,
		"angle_offset_deg": angle_offset_deg,
		"roll_offset_deg": roll_offset_deg,
		"roll_match_ratio": roll_match_ratio,
		"status_banner": status_banner,
		"status_color": status_color,
		"autopilot_active": autopilot_active
	}
	docking_status_updated.emit(status_dict)


func _tick_autopilot(delta: float) -> void:
	if player_node.controller == null:
		return

	var slot_xf: Transform3D = station_node.global_transform
	if station_node is ShipVisual and station_node.docking_slot_node != null:
		slot_xf = station_node.docking_slot_node.global_transform

	var slot_pos: Vector3 = slot_xf.origin
	var slot_outward_fwd: Vector3 = -slot_xf.basis.z
	var waypoint_offset: float = float(autopilot_config.get("waypoint_offset_z", 450.0))
	var nav_speed: float = float(autopilot_config.get("nav_speed", 35.0))
	var glide_speed: float = float(autopilot_config.get("glide_speed", 14.0))

	var player_pos: Vector3 = player_node.global_position

	match autopilot_state:
		AutopilotState.APPROACH_WAYPOINT:
			var waypoint_pos: Vector3 = slot_pos + (slot_outward_fwd * waypoint_offset)
			var dist_to_wp: float = player_pos.distance_to(waypoint_pos)
			var to_wp: Vector3 = (waypoint_pos - player_pos).normalized()

			# Smooth SLERP orientation toward waypoint
			if to_wp.length_squared() > 0.001:
				var up_ref := Vector3.UP
				if absf(to_wp.dot(up_ref)) > 0.95:
					up_ref = Vector3.RIGHT
				var target_basis: Basis = Basis.looking_at(to_wp, up_ref).orthonormalized()
				var slerp_rate: float = float(autopilot_config.get("alignment_kp", 2.5))
				player_node.controller.transform.basis = player_node.controller.transform.basis.slerp(
					target_basis, clampf(slerp_rate * delta, 0.0, 1.0)
				).orthonormalized()

			player_node.controller.speed = move_toward(player_node.controller.speed, nav_speed, 15.0 * delta)

			# If already in front of the station in the approach corridor, transition directly to ALIGN_CORRIDOR
			if dist_to_wp < 35.0 or (corridor_distance > 50.0 and corridor_distance <= waypoint_offset + 50.0 and lateral_offset < 150.0):
				autopilot_state = AutopilotState.ALIGN_CORRIDOR

		AutopilotState.ALIGN_CORRIDOR:
			var target_pos: Vector3 = slot_pos + (slot_outward_fwd * maxf(corridor_distance - 40.0, 10.0))
			_smooth_align_corridor_and_slot(target_pos, slot_xf, delta, 3.2)

			# Centering along corridor axis to actively eliminate lateral drift
			var target_center: Vector3 = slot_pos + (slot_outward_fwd * corridor_distance)
			player_node.controller.transform.origin = player_node.controller.transform.origin.lerp(
				target_center, clampf(2.5 * delta, 0.0, 1.0)
			)

			player_node.controller.speed = move_toward(player_node.controller.speed, glide_speed, 12.0 * delta)

			if corridor_distance < 140.0 and lateral_offset < 15.0 and angle_offset_deg < 15.0 and roll_offset_deg < 20.0:
				autopilot_state = AutopilotState.GLIDE_SLOT

		AutopilotState.GLIDE_SLOT:
			# Guide directly down center line into the tunnel with slot synchronization
			var target_pos: Vector3 = slot_pos - (slot_outward_fwd * 15.0)
			_smooth_align_corridor_and_slot(target_pos, slot_xf, delta, 4.5)

			# Firmly center player position toward slot centerline
			var target_center: Vector3 = slot_pos + (slot_outward_fwd * corridor_distance)
			player_node.controller.transform.origin = player_node.controller.transform.origin.lerp(
				target_center, clampf(3.5 * delta, 0.0, 1.0)
			)

			player_node.controller.speed = move_toward(player_node.controller.speed, glide_speed * 0.85, 10.0 * delta)


func _smooth_align_corridor_and_slot(target_pos: Vector3, slot_xf: Transform3D, delta: float, align_rate: float) -> void:
	var to_target: Vector3 = (target_pos - player_node.global_position).normalized()
	if to_target.length_squared() < 0.001:
		to_target = -slot_xf.basis.z.normalized()

	# Match slot horizontal wing axis (+X or -X depending on closest orientation)
	var slot_wings: Vector3 = slot_xf.basis.x.normalized()
	if player_node.global_transform.basis.x.dot(slot_wings) < 0.0:
		slot_wings = -slot_wings

	# Construct orthonormal target basis with wings aligned to slot and facing target:
	# Right = slot_wings, Forward = to_target (-Z axis in Godot)
	# Right cross Forward = Up -> slot_wings.cross(to_target) = target_up
	var target_up: Vector3 = slot_wings.cross(to_target).normalized()
	if target_up.length_squared() < 0.01:
		target_up = slot_xf.basis.y.normalized()
	var target_right: Vector3 = to_target.cross(target_up).normalized()
	var target_back: Vector3 = -to_target
	var target_basis: Basis = Basis(target_right, target_up, target_back).orthonormalized()

	# Butter-smooth SLERP interpolation on SO(3)
	player_node.controller.transform.basis = player_node.controller.transform.basis.slerp(
		target_basis, clampf(align_rate * delta, 0.0, 1.0)
	).orthonormalized()


func _check_docking_entry() -> void:
	var player_pos: Vector3 = player_node.global_position
	var station_pos: Vector3 = station_node.global_position
	var dist_to_station: float = player_pos.distance_to(station_pos)

	# 1. Successful Docking or Misaligned Entry through the Slot Aperture
	if corridor_distance <= 4.0 and corridor_distance >= -tunnel_depth:
		if station_hostile:
			_handle_collision("DOCKING DENIED: STATION HOSTILE")
			return
		if autopilot_active:
			_complete_docking()
			return
		elif lateral_offset <= (slot_width * 0.55):
			if is_aligned:
				_complete_docking()
			else:
				_handle_collision("MISALIGNED SLOT ENTRY")
			return
		elif lateral_offset <= 42.0 and corridor_distance <= 0.0 and corridor_distance >= -6.0:
			# Direct impact with the solid metal front face flanking the slot
			_handle_collision("HULL COLLISION WITH STATION FACE")
			return

	# 2. General Hull Impact with Station Structure (only when within physical 42m radius)
	if dist_to_station <= 42.0 and corridor_distance < -2.0 and not autopilot_active:
		_handle_collision("HULL COLLISION WITH STATION STRUCTURE")
		return

	# 3. Rock Hermit Outpost Docking Check (allows Fugitives, simpler proximity+speed envelope)
	var rh_radius: float = float(rock_hermit_config.get("docking_radius_meters", 95.0))
	var rh_max_speed: float = float(rock_hermit_config.get("max_docking_speed", 28.0))
	var ustate_rh: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate_rh != null:
		rh_max_speed *= ustate_rh.get_docking_speed_multiplier()
	var p_speed: float = absf(player_node.controller.speed) if player_node.controller != null else 0.0
	for rh in get_tree().get_nodes_in_group("rock_hermits"):
		if rh != null and is_instance_valid(rh) and (rh is Node3D):
			var d_rh: float = player_pos.distance_to((rh as Node3D).global_position)
			if d_rh <= rh_radius:
				if p_speed <= rh_max_speed:
					_complete_hermit_docking(rh as Node3D)
					return
				elif player_node.cockpit_hud != null:
					player_node.cockpit_hud.show_alert_banner("ROCK HERMIT: REDUCE SPEED (< %d m/s) TO DOCK" % int(rh_max_speed), Color("#FFD030"), 1.5)


func _complete_hermit_docking(hermit_node: Node3D) -> void:
	if _docking_complete:
		return
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		ustate.docked_at_hermit = true
	hermit_docking_succeeded.emit(hermit_node)
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("hermit_docked"):
		eb.hermit_docked.emit()
	_complete_docking()


func _complete_docking() -> void:
	if _docking_complete:
		return
	_docking_complete = true
	autopilot_active = false
	autopilot_state = AutopilotState.DOCKED

	if player_node.controller != null:
		player_node.controller.speed = 0.0

	docking_succeeded.emit()
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate:
		ustate.is_launching_from_station = true
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		eb.player_docked.emit(ustate.current_system_index if ustate != null else 0)
		eb.music_state_requested.emit("docked")

	# Transition smoothly to Station UI
	get_tree().create_timer(1.2).timeout.connect(func():
		get_tree().change_scene_to_file("res://game/station/station_ui.tscn")
	)


func _handle_collision(reason: String) -> void:
	if _cooldown_timer > 0.0:
		return
	_cooldown_timer = 1.5

	# Collision consequences: Bounce back, take damage, disengage autopilot
	if autopilot_active:
		autopilot_failed("COLLISION: " + reason)

	var pre_speed: float = 0.0
	if player_node.controller != null:
		pre_speed = absf(player_node.controller.speed)
		player_node.controller.speed = -10.0 # Rebound backwards
		player_node.controller.target_speed = 0.0
		player_node.controller.transform.origin += player_node.global_transform.basis.z * 15.0

	var kill_rules: Dictionary = GameData.get_gameplay_rules().get("kill_rules", {})
	var fatal_spd: float = float(kill_rules.get("station_collision_fatal_speed_mps", 25.0))
	var ustate_coll: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate_coll != null:
		fatal_spd *= ustate_coll.get_station_speed_multiplier()
	var base_dmg: float = float(kill_rules.get("station_collision_base_damage", 35.0))
	var dmg: float = 250.0 if pre_speed >= fatal_spd else base_dmg
	if player_node != null and player_node.has_method("take_damage"):
		player_node.take_damage(dmg, player_node.global_transform.basis.z)

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		eb.player_took_damage.emit(0.35, 0.10)
		eb.docking_failed.emit(reason)


func _get_autopilot_state_name() -> String:
	match autopilot_state:
		AutopilotState.APPROACH_WAYPOINT: return "APPROACHING CORRIDOR"
		AutopilotState.ALIGN_CORRIDOR: return "ALIGNING WITH SLOT"
		AutopilotState.GLIDE_SLOT: return "FINAL ENTRY GLIDE"
		AutopilotState.DOCKED: return "DOCKING COMPLETE"
		_: return "OFF"
