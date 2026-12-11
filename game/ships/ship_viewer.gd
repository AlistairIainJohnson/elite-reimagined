class_name ShipViewer
extends Node3D

## Interactive 3D Ship Viewer for Elite Reimagined.
## Cycles through all 34 canonical 1984 ships with live PBR/Wireframe toggle and stats readout.

@onready var visual: ShipVisual = $ShipVisual
@onready var camera: Camera3D = $Camera3D
@onready var ship_name_label: Label = $UI/Panel/VBox/ShipName
@onready var stats_label: Label = $UI/Panel/VBox/Stats
@onready var mode_button: Button = $UI/Panel/VBox/HBoxNav/ModeButton
@onready var flip_button: Button = $UI/Panel/VBox/HBoxNav/FlipButton
@onready var prev_button: Button = $UI/Panel/VBox/HBoxNav/PrevButton
@onready var next_button: Button = $UI/Panel/VBox/HBoxNav/NextButton
@onready var index_label: Label = $UI/Panel/VBox/HBoxNav/IndexLabel
@onready var station_button: Button = $UI/TopBar/StationButton

var ship_ids: Array[String] = []
var current_index: int = 10 # Default to Cobra Mk III (index 10 in XX21)
var is_dragging: bool = false
var drag_start_mouse: Vector2 = Vector2.ZERO
var base_rotation: Vector3 = Vector3(15.0, -35.0, 10.0)
var current_rotation: Vector3 = Vector3(15.0, -35.0, 10.0)
var auto_rotate: bool = true


func _ready() -> void:
	ship_ids = ShipCatalog.get_all_ship_ids()
	if ship_ids.is_empty():
		push_error("ShipViewer: No ships found in catalog")
		return
	
	# Find Cobra Mk III default index, or override via ELITE_VIEWER_SHIP env
	var env_ship := OS.get_environment("ELITE_VIEWER_SHIP")
	if not env_ship.is_empty():
		var env_idx := ship_ids.find(env_ship)
		if env_idx >= 0:
			current_index = env_idx
	else:
		var cobra_idx := ship_ids.find("cobra_mk_3")
		if cobra_idx >= 0:
			current_index = cobra_idx
	
	if prev_button:
		prev_button.pressed.connect(_on_prev_pressed)
	if next_button:
		next_button.pressed.connect(_on_next_pressed)
	if mode_button:
		mode_button.pressed.connect(_on_mode_toggle_pressed)
	if flip_button:
		flip_button.pressed.connect(_toggle_underside_view)
	if station_button:
		station_button.pressed.connect(_on_station_pressed)
	
	var env_mode := OS.get_environment("ELITE_VIEWER_MODE")
	if env_mode == "wireframe" and visual != null:
		visual.set_wireframe_mode(true)

	var env_node: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if env_node != null and env_node.environment != null:
		env_node.environment = env_node.environment.duplicate()
		if OS.has_feature("web"):
			env_node.environment.glow_enabled = false

	_display_ship()


func _process(delta: float) -> void:
	if auto_rotate and not is_dragging and visual != null:
		visual.rotation_degrees.y += 20.0 * delta


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				is_dragging = true
				auto_rotate = false
				drag_start_mouse = mb.position
				if visual != null:
					current_rotation = visual.rotation_degrees
			else:
				is_dragging = false
	
	elif event is InputEventMouseMotion and is_dragging:
		var mm := event as InputEventMouseMotion
		var delta := mm.relative
		if visual != null:
			visual.rotation_degrees.y += delta.x * 0.4
			visual.rotation_degrees.x += delta.y * 0.4
	
	elif event is InputEventKey and event.is_pressed():
		var key := event as InputEventKey
		if key.physical_keycode == KEY_LEFT or key.physical_keycode == KEY_A:
			_on_prev_pressed()
		elif key.physical_keycode == KEY_RIGHT or key.physical_keycode == KEY_D:
			_on_next_pressed()
		elif key.physical_keycode == KEY_SPACE or key.physical_keycode == KEY_W or key.physical_keycode == KEY_V or key.physical_keycode == KEY_O:
			_on_mode_toggle_pressed()
		elif key.physical_keycode == KEY_ESCAPE:
			get_tree().change_scene_to_file("res://game/ui/title_shell.tscn")
		elif key.physical_keycode == KEY_R:
			auto_rotate = not auto_rotate
		elif key.physical_keycode == KEY_F or key.physical_keycode == KEY_U:
			_toggle_underside_view()


func _on_prev_pressed() -> void:
	if ship_ids.is_empty():
		return
	current_index = (current_index - 1 + ship_ids.size()) % ship_ids.size()
	_display_ship()


func _on_next_pressed() -> void:
	if ship_ids.is_empty():
		return
	current_index = (current_index + 1) % ship_ids.size()
	_display_ship()


func _on_mode_toggle_pressed() -> void:
	if visual == null:
		return
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var next_mode: int = (visual.render_mode + 1) % 3
	if ustate != null:
		next_mode = ustate.cycle_render_mode()
	else:
		visual.set_render_mode(next_mode)
	_update_mode_button_text()


func _on_station_pressed() -> void:
	get_tree().change_scene_to_file("res://game/station/station_ui.tscn")


func _display_ship() -> void:
	if ship_ids.is_empty() or current_index < 0 or current_index >= ship_ids.size():
		return
	
	var sid := ship_ids[current_index]
	var bp := ShipCatalog.get_ship(sid)
	if bp == null:
		return
	
	if visual != null:
		visual.load_ship(sid)
		if OS.get_environment("ELITE_VIEWER_EQUIPMENT") == "full":
			var full_equip := {
				"front_laser": "military_laser",
				"missiles": 4,
				"large_cargo_bay": true,
				"ecm_system": true,
				"fuel_scoops": true
			}
			visual.apply_equipment(full_equip)

		var env_angle := OS.get_environment("ELITE_VIEWER_ANGLE")
		if env_angle == "underside":
			visual.rotation_degrees = Vector3(-160.0, 35.0, 10.0)
			auto_rotate = false
		elif env_angle == "rear":
			visual.rotation_degrees = Vector3(12.0, 0.0, 0.0)
			auto_rotate = false
		elif env_angle == "front":
			visual.rotation_degrees = Vector3(10.0, 180.0, 0.0)
			auto_rotate = false
		elif env_angle == "top":
			visual.rotation_degrees = Vector3(65.0, 0.0, 0.0)
			auto_rotate = false
		else:
			visual.rotation_degrees = Vector3(15.0, -35.0, 10.0)
	
	if camera != null:
		var max_dim := maxf(bp.dimensions.x, maxf(bp.dimensions.y, bp.dimensions.z)) * 0.25
		var target_dist := maxf(35.0, max_dim * 2.3)
		camera.position = Vector3(0.0, target_dist * 0.35, target_dist)
	
	if ship_name_label != null:
		ship_name_label.text = bp.name.to_upper()
	
	if index_label != null:
		index_label.text = "%d / %d" % [current_index + 1, ship_ids.size()]
	
	if stats_label != null:
		var newb_role := "Independent"
		if bp.newb_flags.get("cop", false):
			newb_role = "Police / Patrol"
		elif bp.newb_flags.get("pirate", false):
			newb_role = "Hostile / Pirate"
		elif bp.newb_flags.get("bounty_hunter", false):
			newb_role = "Bounty Hunter"
		elif bp.newb_flags.get("trader", false):
			newb_role = "Merchant / Cargo"
		elif bp.ship_class == "station":
			newb_role = "Orbital Station"

		stats_label.text = (
			"CLASS: %s  |  ROLE: %s\n" % [bp.ship_class.to_upper(), newb_role] +
			"SPEED: %d  |  ENERGY: %d  |  LASER: %d  |  MISSILES: %d\n" % [bp.max_speed, bp.max_energy, bp.laser_power, bp.missiles] +
			"VERTICES: %d  |  EDGES: %d  |  FACES: %d  |  BOUNTY: %.1f Cr\n" % [bp.vertex_count, bp.edge_count, bp.face_count, bp.bounty] +
			"DIMENSIONS: %.1fm (W) x %.1fm (H) x %.1fm (L)" % [bp.dimensions.x * 0.25, bp.dimensions.y * 0.25, bp.dimensions.z * 0.25]
		)
	
	_update_mode_button_text()


func _update_mode_button_text() -> void:
	if mode_button != null and visual != null:
		match visual.render_mode:
			UniverseStateNode.RenderMode.WIREFRAME:
				mode_button.text = "MODE: CLASSIC 1984 WIREFRAME"
			UniverseStateNode.RenderMode.HIDDEN_LINE:
				mode_button.text = "MODE: HIDDEN-LINE WIREFRAME"
			_:
				mode_button.text = "MODE: MODERN FACETED PBR"


func _toggle_underside_view() -> void:
	if visual == null:
		return
	if absf(visual.rotation_degrees.x) < 90.0:
		visual.rotation_degrees = Vector3(-160.0, 35.0, 10.0)
		auto_rotate = false
	else:
		visual.rotation_degrees = Vector3(15.0, -35.0, 10.0)
		auto_rotate = true
