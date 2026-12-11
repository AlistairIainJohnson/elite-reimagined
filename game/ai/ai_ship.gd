class_name AIShip
extends Node3D

## Autonomous local bubble AI ship for Elite Reimagined.
## Simulates ambient station traffic (Police patrols, Traders, Hunters).
## Features:
## 1. Uses ShipVisual for authentic 3D PBR hulls, glowing thrusters, and wireframe toggle.
## 2. Orthonormal Basis flight simulation (prevents rounding drift).
## 3. Autonomous 3D flight trajectories (orbital station patrols, trade lane transits).
## 4. Combat interception, police safe-zone engagement, and weapon firing.

enum AIState {
	ORBIT,
	COMBAT,
	LAUNCHING,
	APPROACHING_SLOT,
	DOCKING,
	INERT
}

@export var ship_id: String = "viper"
@export var ship_role: String = "cop" # "cop", "trader", "hunter", "pirate", "cougar", "thargoid", "thargon"
@export var cruise_speed: float = 32.0
@export var scanner_color: Color = Color("#00FF58")
@export var hull_strength: float = 80.0

var visual: ShipVisual
var ai_state: AIState = AIState.ORBIT
var orbit_center: Vector3 = Vector3(0, 40, -950)
var orbit_radius: float = 550.0
var orbit_angle: float = 0.0
var orbit_speed: float = 0.06
var altitude_bob_freq: float = 0.12
var _time_elapsed: float = 0.0

var is_hostile: bool = false
var target_node: Node3D = null
var fire_cooldown: float = 0.0
var is_breaking_off: bool = false
var break_off_dir: Vector3 = Vector3.UP
var break_off_timer: float = 0.0
var pursuit_duration: float = 0.0

var missiles_remaining: int = 0
var missile_cooldown: float = 4.0
var has_ecm: bool = false
var has_ejected_pod: bool = false
var max_hull_strength: float = 80.0

# Cloaking & Special Port Behaviors
var has_cloaking_device: bool = false
var is_cloaked: bool = false
var _cloak_timer: float = 0.0
var _decloak_lock_timer: float = 0.0

# Inert Thargon & Station Launch/Docking
var is_inert: bool = false
var parent_mothership: Node3D = null
var _station_ref: Node3D = null
var _launch_timer: float = 0.0
var _last_attacker_is_player: bool = true


func _ready() -> void:
	add_to_group("targetable_ships")
	max_hull_strength = hull_strength
	_setup_visual()


func _setup_visual() -> void:
	visual = ShipVisual.new()
	visual.name = "ShipVisual"
	add_child(visual)
	visual.load_ship(ship_id)
	var bp: ShipBlueprint = ShipCatalog.get_ship(ship_id)
	if bp != null:
		missiles_remaining = mini(bp.missiles, 2) if ship_role in ["pirate", "hunter", "cop", "constrictor", "thargoid", "cougar"] else 0
	has_ecm = ship_id in ["viper", "python", "python_p", "anaconda", "fer_de_lance", "constrictor", "thargoid", "cougar"]
	has_cloaking_device = (ship_id == "cougar")
	if has_cloaking_device:
		var rare_cfg: Dictionary = GameData.get_tactical_combat_config().get("rare_encounters", {})
		_cloak_timer = float(rare_cfg.get("cloak_toggle_interval_sec", 6.0))
		set_cloaked(true)


func set_cloaked(cloaked: bool) -> void:
	is_cloaked = cloaked
	if visual != null and is_instance_valid(visual):
		visual.visible = not is_cloaked


func setup_launch_from_station(station: Node3D, center: Vector3, radius: float, role: String, col: Color) -> void:
	_station_ref = station
	orbit_center = center
	orbit_radius = radius
	orbit_angle = randf_range(0.0, TAU)
	orbit_speed = 0.06 if role == "cop" else 0.04
	ship_role = role
	scanner_color = col
	ai_state = AIState.LAUNCHING
	_launch_timer = 4.0
	if station != null and is_instance_valid(station):
		global_position = station.global_position + station.global_transform.basis.z * 35.0
		transform.basis = Basis.looking_at(station.global_transform.basis.z, Vector3.UP).orthonormalized()


func start_docking_at_station(station: Node3D) -> void:
	if station == null or not is_instance_valid(station) or is_hostile or is_inert:
		return
	_station_ref = station
	ai_state = AIState.APPROACHING_SLOT


func setup_orbit(center: Vector3, radius: float, start_angle: float, speed_rad: float, role: String, col: Color) -> void:
	orbit_center = center
	orbit_radius = radius
	orbit_angle = start_angle
	orbit_speed = speed_rad
	ship_role = role
	scanner_color = col
	_update_position(0.0)


func engage_target(target: Node3D) -> void:
	if is_inert:
		return
	var hostile_to_player: bool = (target is PlayerShip) or (ship_role in ["pirate", "thargoid", "thargon", "cougar"])
	is_hostile = hostile_to_player
	ai_state = AIState.COMBAT
	target_node = target
	pursuit_duration = 0.0
	is_breaking_off = false
	if hostile_to_player:
		scanner_color = Color("#FF4040")


func disengage_target() -> void:
	is_hostile = false
	ai_state = AIState.ORBIT
	target_node = null
	is_breaking_off = false
	pursuit_duration = 0.0
	if ship_role == "cop":
		scanner_color = Color("#00FF58")
	elif ship_role == "hunter":
		scanner_color = Color("#FF9020")
	elif ship_role in ["pirate", "thargoid", "thargon"]:
		scanner_color = Color("#FF4040")
	else:
		scanner_color = Color("#FFD030")


func _physics_process(delta: float) -> void:
	# Check orphaned Thargon mothership -> inert transition
	if ship_id == "thargon" and not is_inert and parent_mothership != null:
		if not is_instance_valid(parent_mothership):
			become_inert()
			return

	if is_inert or ai_state == AIState.INERT:
		global_position += -transform.basis.z * (4.0 * delta)
		rotate_y(0.35 * delta)
		return

	# Periodic Cougar cloaking cycle
	if has_cloaking_device:
		if _decloak_lock_timer > 0.0:
			_decloak_lock_timer -= delta
		else:
			_cloak_timer -= delta
			if _cloak_timer <= 0.0:
				var rare_cfg: Dictionary = GameData.get_tactical_combat_config().get("rare_encounters", {})
				_cloak_timer = float(rare_cfg.get("cloak_toggle_interval_sec", 6.0))
				set_cloaked(not is_cloaked)

	if ai_state == AIState.LAUNCHING:
		_process_station_launch(delta)
	elif ai_state == AIState.APPROACHING_SLOT or ai_state == AIState.DOCKING:
		_process_station_docking(delta)
	elif is_hostile and target_node != null and is_instance_valid(target_node):
		# Player cloaking breaks AI lock
		if target_node is PlayerShip and bool(target_node.get("is_cloaked")):
			disengage_target()
			return
		_process_combat_intercept(delta)
	else:
		_time_elapsed += delta
		orbit_angle += orbit_speed * delta
		_update_position(delta)


func become_inert() -> void:
	is_inert = true
	is_hostile = false
	ai_state = AIState.INERT
	target_node = null
	scanner_color = Color("#FFD030")
	add_to_group("inert_thargons")


func _process_station_launch(delta: float) -> void:
	_launch_timer -= delta
	global_position += -transform.basis.z * (cruise_speed * 0.9 * delta)
	if _launch_timer <= 0.0:
		ai_state = AIState.ORBIT


func _process_station_docking(delta: float) -> void:
	if _station_ref == null or not is_instance_valid(_station_ref):
		ai_state = AIState.ORBIT
		return
	var slot_entry: Vector3 = _station_ref.global_position + _station_ref.global_transform.basis.z * 260.0
	var dest: Vector3 = slot_entry if ai_state == AIState.APPROACHING_SLOT else _station_ref.global_position
	var to_dest: Vector3 = dest - global_position
	var dist: float = to_dest.length()
	if dist < 24.0:
		if ai_state == AIState.APPROACHING_SLOT:
			ai_state = AIState.DOCKING
			return
		else:
			queue_free()
			return
	var dir: Vector3 = to_dest.normalized()
	var up_vec: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
	transform.basis = Basis.looking_at(dir, up_vec).orthonormalized()
	global_position += dir * (22.0 * delta)


func _process_combat_intercept(delta: float) -> void:
	var to_tgt: Vector3 = target_node.global_position - global_position
	var dist: float = to_tgt.length()
	var to_tgt_dir: Vector3 = to_tgt.normalized() if dist > 0.1 else -transform.basis.z

	pursuit_duration += delta

	# Break-off evaluation: peel away or overshoot if closing within 200m or tailing for >2.5s
	# This guarantees the AI never glues itself to the player's tail and allows the player to turn and fight
	if not is_breaking_off and (dist < 200.0 or pursuit_duration > 2.5):
		is_breaking_off = true
		pursuit_duration = 0.0
		break_off_timer = randf_range(3.0, 4.2)
		var side_axis: Vector3 = transform.basis.x if randf() > 0.5 else -transform.basis.x
		var vert_axis: Vector3 = transform.basis.y if randf() > 0.4 else -transform.basis.y
		# If behind the target, push forward to overshoot past the player into their forward view
		var target_fwd: Vector3 = -target_node.global_transform.basis.z
		if to_tgt_dir.dot(target_fwd) > 0.2:
			break_off_dir = (target_fwd * 0.85 + side_axis * 0.35 + vert_axis * 0.25).normalized()
		else:
			break_off_dir = (side_axis * 0.7 + vert_axis * 0.6 - to_tgt_dir * 0.4).normalized()

	if is_breaking_off:
		break_off_timer -= delta
		if break_off_timer <= 0.0 or dist > 380.0:
			is_breaking_off = false
			pursuit_duration = 0.0

	var desired_dir: Vector3 = break_off_dir if is_breaking_off else to_tgt_dir
	var cur_fwd: Vector3 = -transform.basis.z
	var steer_rate: float = 2.2 if is_breaking_off else 1.8
	var next_fwd: Vector3 = cur_fwd.slerp(desired_dir, steer_rate * delta).normalized()
	var up_vec: Vector3 = Vector3.UP
	if absf(next_fwd.dot(up_vec)) > 0.96:
		up_vec = Vector3.RIGHT
	transform.basis = Basis.looking_at(next_fwd, up_vec).orthonormalized()

	# Flight speed: high-speed 78 m/s overshoot during break-off, steady 54 m/s tactical approach
	var speed: float = 78.0 if is_breaking_off else 54.0
	global_position += -transform.basis.z * (speed * delta)

	# Combat firing (fires in the 100m - 480m attack bracket when facing the target)
	fire_cooldown -= delta
	if not is_breaking_off and fire_cooldown <= 0.0 and dist <= 480.0 and dist >= 100.0 and cur_fwd.dot(to_tgt_dir) > 0.80:
		fire_cooldown = randf_range(1.1, 1.7)
		_fire_laser_bolt()

	# AI Missile Launch (within tactical missile range bracket)
	var ai_cfg: Dictionary = GameData.get_tactical_combat_config().get("ai_tactics", {})
	var m_min: float = float(ai_cfg.get("missile_fire_range_min", 180.0))
	var m_max: float = float(ai_cfg.get("missile_fire_range_max", 900.0))
	missile_cooldown = maxf(0.0, missile_cooldown - delta)
	if not is_breaking_off and missiles_remaining > 0 and missile_cooldown <= 0.0 and dist >= m_min and dist <= m_max and cur_fwd.dot(to_tgt_dir) > 0.70:
		missile_cooldown = float(ai_cfg.get("missile_cooldown_sec", 9.0))
		fire_ai_missile()


func fire_ai_missile() -> GuidedMissile:
	if missiles_remaining <= 0 or target_node == null or not is_instance_valid(target_node):
		return null
	missiles_remaining -= 1
	var world_parent: Node = get_parent()
	if world_parent == null:
		world_parent = self
	var missile := GuidedMissile.new()
	world_parent.add_child(missile)
	var spawn_pos: Vector3 = global_position - transform.basis.z * 4.0 - transform.basis.y * 1.0
	missile.setup(spawn_pos, -transform.basis.z, cruise_speed, target_node, self, true)
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("alert_klaxon")
	if target_node is PlayerShip:
		var ps := target_node as PlayerShip
		if ps.cockpit_hud != null:
			ps.cockpit_hud.show_alert_banner("INCOMING MISSILE! ENGAGE ECM [E]", Color("#FF4040"), 2.5)
	return missile


func try_ecm_countermeasure(missile: GuidedMissile, force_trigger: bool = false) -> bool:
	if not has_ecm or is_inert or missile == null or not is_instance_valid(missile):
		return false
	if missile.shooter != null and is_instance_valid(missile.shooter) and missile.shooter.has_method("is_ecm_jammer_active"):
		if bool(missile.shooter.call("is_ecm_jammer_active")):
			return false
	var ai_cfg: Dictionary = GameData.get_tactical_combat_config().get("ai_tactics", {})
	var chance: float = float(ai_cfg.get("ai_ecm_chance", 0.45))
	if not force_trigger and randf() >= chance:
		return false
	missile.detonate_ecm()
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("alert_klaxon")
	if missile.shooter != null and missile.shooter is PlayerShip:
		var ps := missile.shooter as PlayerShip
		if ps.cockpit_hud != null:
			ps.cockpit_hud.show_alert_banner("TARGET ACTIVATED E.C.M. — MISSILE DESTROYED!", Color("#FFD030"), 2.0)
	return true


func eject_escape_pod() -> SpaceCargo:
	if has_ejected_pod:
		return null
	has_ejected_pod = true
	var world_parent: Node = get_parent()
	if world_parent == null:
		world_parent = self
	var pod := SpaceCargo.new()
	world_parent.add_child(pod)
	var drift := Vector3(randf_range(-4.0, 4.0), randf_range(2.0, 5.0), randf_range(-4.0, 4.0))
	pod.setup("slaves", 1, "escape_pod", drift)
	pod.global_position = global_position + Vector3(0.0, 2.5, 0.0)
	return pod


func _fire_laser_bolt() -> void:
	if has_cloaking_device and is_cloaked:
		set_cloaked(false)
		_decloak_lock_timer = 1.8
	var world_parent: Node = get_parent()
	if world_parent == null:
		world_parent = self
	var bolt := LaserBolt.new()
	world_parent.add_child(bolt)
	var spawn_pos: Vector3 = global_position - transform.basis.z * 3.0
	# Aim directly at target with small natural dispersion
	var aim_target: Vector3 = target_node.global_position if (target_node != null and is_instance_valid(target_node)) else (global_position - transform.basis.z * 200.0)
	var aim_dispersion: Vector3 = Vector3(randf_range(-1.2, 1.2), randf_range(-1.2, 1.2), randf_range(-1.2, 1.2))
	var bolt_dir: Vector3 = (aim_target + aim_dispersion - spawn_pos).normalized()
	bolt.setup(spawn_pos, bolt_dir, Color(1.0, 0.25, 0.25), 750.0, self)
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("laser_pulse")


func take_damage(amount: float, _from_dir: Vector3 = Vector3.ZERO, attacker: Node = null) -> void:
	_last_attacker_is_player = (attacker == null or attacker is PlayerShip)
	if has_cloaking_device and is_cloaked:
		set_cloaked(false)
		_decloak_lock_timer = 2.0
	hull_strength -= amount
	if hull_strength <= 0.0:
		_explode()
	else:
		var ai_cfg: Dictionary = GameData.get_tactical_combat_config().get("ai_tactics", {})
		var pod_thresh: float = float(ai_cfg.get("escape_pod_hull_threshold", 0.25))
		var pod_chance: float = float(ai_cfg.get("escape_pod_chance", 0.35))
		if not has_ejected_pod and hull_strength <= max_hull_strength * pod_thresh:
			var bp: ShipBlueprint = ShipCatalog.get_ship(ship_id)
			var can_eject: bool = bp != null and bool(bp.newb_flags.get("escape_pod", false))
			if can_eject and randf() < pod_chance:
				eject_escape_pod()
		var md: Node = get_node_or_null("/root/MusicDirector")
		if md and md.has_method("play_sfx"):
			md.play_sfx("hull_hit")


func _explode() -> void:
	var bp: ShipBlueprint = ShipCatalog.get_ship(ship_id)
	var actual_bounty: float = float(bp.bounty) / 10.0 if bp != null else 0.0

	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null and _last_attacker_is_player:
		var kill_info: Dictionary = ustate.record_kill(ship_id, ship_role, actual_bounty)
		actual_bounty = float(kill_info.get("bounty", actual_bounty))
		if ship_id == "cougar" and not bool(ustate.equipment.get("cloaking_device", false)):
			ustate.equipment["cloaking_device"] = true
			var eb_salvage: Node = get_node_or_null("/root/EventBus")
			if eb_salvage and eb_salvage.has_signal("equipment_bought"):
				eb_salvage.equipment_bought.emit("cloaking_device")
	elif not _last_attacker_is_player:
		actual_bounty = 0.0

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb and eb.has_signal("ship_destroyed"):
		eb.ship_destroyed.emit(ship_id, actual_bounty)
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("play_sfx"):
		md.play_sfx("hull_hit")

	_spawn_wreck_cargo()
	queue_free()


func _spawn_wreck_cargo() -> void:
	var world_parent: Node = get_parent()
	if world_parent == null:
		return
	var cfg: Dictionary = GameData.get_tactical_combat_config().get("wreck_drops", {})
	var drop_pool: Array = cfg.get(ship_role, ["alloys"])
	if drop_pool.is_empty():
		drop_pool = ["alloys"]

	var drop_count: int = randi_range(1, 2)
	for i in range(drop_count):
		var c_id: String = str(drop_pool[randi() % drop_pool.size()])
		var cargo := SpaceCargo.new()
		world_parent.add_child(cargo)
		var offset := Vector3(randf_range(-4.0, 4.0), randf_range(-3.0, 3.0), randf_range(-4.0, 4.0))
		var drift := offset.normalized() * randf_range(2.0, 6.0)
		cargo.setup(c_id, 1, "plate" if c_id == "alloys" else "canister", drift)
		cargo.global_position = global_position + offset


func _update_position(delta: float) -> void:
	var prev_pos: Vector3 = global_position

	# Calculate 3D orbital position around station
	var x: float = orbit_center.x + cos(orbit_angle) * orbit_radius
	var z: float = orbit_center.z + sin(orbit_angle) * orbit_radius
	var y: float = orbit_center.y + sin(_time_elapsed * altitude_bob_freq) * (orbit_radius * 0.22)

	global_position = Vector3(x, y, z)

	# Orient ship along direction of motion
	var motion_dir: Vector3 = (global_position - prev_pos).normalized() if delta > 0.0001 else Vector3(-sin(orbit_angle), 0, cos(orbit_angle))
	if motion_dir.length_squared() > 0.001:
		var target_basis: Basis = Basis.looking_at(motion_dir, Vector3.UP)
		# Invert Z because Godot forward is -Z
		target_basis = target_basis.scaled(Vector3(1, 1, 1))
		transform.basis = target_basis.orthonormalized()
