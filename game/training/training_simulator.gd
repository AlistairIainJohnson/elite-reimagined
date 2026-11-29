class_name TrainingSimulator
extends Node3D

## Combat & Flight Training Simulator for Elite Reimagined.
## Provides an authentic combat proving ground for laser calibration,
## missile targeting, and docking maneuvers.

@onready var player: PlayerShip = $PlayerShip
@onready var target_ship: Node3D = $TargetShip
@onready var cockpit_hud: CockpitHUD = $CockpitCanvas/CockpitHUD
@onready var objective_label: Label = $DiagHUD/Margin/TopBox/ObjectiveLabel
@onready var menu_button: Button = $DiagHUD/Margin/TopBox/MenuButton

var drones_destroyed: int = 0


func _ready() -> void:
	if player != null:
		if cockpit_hud != null:
			cockpit_hud.setup_player(player)
			player.cockpit_hud = cockpit_hud
			cockpit_hud.docking_banner = "TRAINING SIMULATOR: ENGAGE TARGET DRONE"
			cockpit_hud.docking_banner_color = Color("#40D8FF")

	if menu_button != null:
		menu_button.pressed.connect(func():
			get_tree().change_scene_to_file("res://game/ui/title_shell.tscn")
		)

	# Setup target drone with ShipVisual
	if target_ship != null:
		target_ship.add_to_group("targetable_ships")
		var visual := ShipVisual.new()
		visual.name = "DroneVisual"
		target_ship.add_child(visual)
		visual.load_ship("krait")

	var env_node: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if env_node != null and env_node.environment != null:
		env_node.environment = env_node.environment.duplicate()
		if OS.has_feature("web"):
			env_node.environment.glow_enabled = false
			if env_node.environment.sky != null and env_node.environment.sky.sky_material is ShaderMaterial:
				(env_node.environment.sky.sky_material as ShaderMaterial).set_shader_parameter("fast_mode", true)

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		eb.player_fired_laser.connect(_on_laser_fired)
		eb.missile_fired.connect(_on_missile_fired)
		if eb.has_signal("wireframe_mode_toggled") and not eb.wireframe_mode_toggled.is_connected(_apply_starscape_visibility):
			eb.wireframe_mode_toggled.connect(_apply_starscape_visibility)

	var ustate_wf: UniverseStateNode = get_node_or_null("/root/UniverseState")
	_apply_starscape_visibility(ustate_wf.classic_wireframe_mode if ustate_wf != null else false)


func _apply_starscape_visibility(wireframe_enabled: bool) -> void:
	var env_node: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if env_node == null or env_node.environment == null:
		return
	if wireframe_enabled:
		env_node.environment.background_mode = Environment.BG_COLOR
		env_node.environment.background_color = Color(0.0, 0.0, 0.0, 1.0)
	else:
		env_node.environment.background_mode = Environment.BG_SKY


func _process(delta: float) -> void:
	# Gently orbit target drone around training perimeter
	if target_ship != null and is_instance_valid(target_ship):
		target_ship.rotate_y(0.20 * delta)
		target_ship.position += -target_ship.transform.basis.z * (18.0 * delta)
		if cockpit_hud != null:
			cockpit_hud.target_pos_world = target_ship.global_position


func _on_laser_fired(_mount: int, _hit: bool) -> void:
	if target_ship == null or not is_instance_valid(target_ship):
		return

	# Simulate hit check if aiming close to drone
	var to_drone: Vector3 = target_ship.global_position - player.global_position
	var fwd: Vector3 = -player.global_transform.basis.z
	if fwd.dot(to_drone.normalized()) > 0.96 and to_drone.length() < 350.0:
		_destroy_drone()


func _on_missile_fired(_tgt: Node3D) -> void:
	# Missile tracks and destroys target drone after brief delay
	get_tree().create_timer(1.8).timeout.connect(func():
		if target_ship != null and is_instance_valid(target_ship):
			_destroy_drone()
	)


func _destroy_drone() -> void:
	drones_destroyed += 1
	if cockpit_hud != null:
		cockpit_hud.docking_banner = "TARGET DESTROYED! COMBAT DRILL COMPLETE (%d)" % drones_destroyed
		cockpit_hud.docking_banner_color = Color("#00FF58")

	if objective_label != null:
		objective_label.text = "TARGETS ELIMINATED: %d | PRESS [ESC] FOR MAIN MENU" % drones_destroyed

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb:
		eb.ship_destroyed.emit("krait", 50.0)

	# Respawn drone in new position
	if target_ship != null and is_instance_valid(target_ship):
		target_ship.global_position = player.global_position + Vector3(randf_range(-150.0, 150.0), randf_range(20.0, 60.0), -280.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			get_tree().change_scene_to_file("res://game/ui/title_shell.tscn")
		elif event.physical_keycode == KEY_V or event.physical_keycode == KEY_O or (InputMap.has_action("toggle_wireframe") and event.is_action_pressed("toggle_wireframe")):
			var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
			if ustate != null:
				ustate.classic_wireframe_mode = not ustate.classic_wireframe_mode
				var eb: Node = get_node_or_null("/root/EventBus")
				if eb != null and eb.has_signal("wireframe_mode_toggled"):
					eb.wireframe_mode_toggled.emit(ustate.classic_wireframe_mode)
