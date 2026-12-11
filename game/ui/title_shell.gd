class_name TitleShell
extends Node3D

## Main Title Shell & Navigation Hub for Elite Reimagined.
## Features the rotating 3D winged Elite emblem, main menu navigation,
## settings modal with audio buses, and live dependencies/credits viewer.

@onready var logo_visual: ShipVisual = $LogoAnchor/ShipVisual
@onready var settings_menu: SettingsMenu = $Canvas/SettingsMenu
@onready var credits_modal: PanelContainer = $Canvas/CreditsModal
@onready var credits_text_edit: RichTextLabel = $Canvas/CreditsModal/VBox/CreditsText

# Buttons
@onready var btn_new_game: Button = $Canvas/MenuPanel/VBox/BtnNewGame
@onready var btn_continue: Button = $Canvas/MenuPanel/VBox/BtnContinue
@onready var btn_training: Button = $Canvas/MenuPanel/VBox/BtnTraining
@onready var btn_hangar: Button = $Canvas/MenuPanel/VBox/BtnHangar
@onready var btn_settings: Button = $Canvas/MenuPanel/VBox/BtnSettings
@onready var btn_credits: Button = $Canvas/MenuPanel/VBox/BtnCredits
@onready var btn_quit: Button = $Canvas/MenuPanel/VBox/BtnQuit
@onready var btn_close_credits: Button = $Canvas/CreditsModal/VBox/BtnCloseCredits
var _cmdr_name_input: LineEdit = null


func _ready() -> void:
	if logo_visual != null:
		logo_visual.load_ship("logo")
		# Scale 75m logo down to fit comfortably in title camera frame
		logo_visual.scale = Vector3(0.032, 0.032, 0.032)
		logo_visual.rotation_degrees = Vector3(14.0, -28.0, 4.0)

	_setup_button_signals()
	_setup_settings()
	_load_credits()

	# Start menu with Docked ambient music movement
	var md: Node = get_node_or_null("/root/MusicDirector")
	if md and md.has_method("switch_state"):
		md.switch_state("docked", false)

	var env_node: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if env_node != null and env_node.environment != null:
		env_node.environment = env_node.environment.duplicate()
		if OS.has_feature("web"):
			env_node.environment.glow_enabled = false
			if env_node.environment.sky != null and env_node.environment.sky.sky_material is ShaderMaterial:
				(env_node.environment.sky.sky_material as ShaderMaterial).set_shader_parameter("fast_mode", true)

	var eb: Node = get_node_or_null("/root/EventBus")
	if eb != null and eb.has_signal("wireframe_mode_toggled") and not eb.wireframe_mode_toggled.is_connected(_apply_starscape_visibility):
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
	if logo_visual != null and is_instance_valid(logo_visual):
		logo_visual.rotation_degrees.y += 16.0 * delta


func _setup_button_signals() -> void:
	if btn_new_game:
		btn_new_game.pressed.connect(_on_new_game_pressed)
		var parent_box := btn_new_game.get_parent()
		if parent_box != null and _cmdr_name_input == null:
			_cmdr_name_input = LineEdit.new()
			_cmdr_name_input.name = "CommanderNameInput"
			_cmdr_name_input.placeholder_text = "Commander Name (Default: Jameson)"
			_cmdr_name_input.max_length = 20
			parent_box.add_child(_cmdr_name_input)
			parent_box.move_child(_cmdr_name_input, btn_new_game.get_index())
	if btn_continue:
		btn_continue.pressed.connect(_on_continue_pressed)
	if btn_training:
		btn_training.pressed.connect(_on_training_pressed)
	if btn_hangar:
		btn_hangar.pressed.connect(_on_hangar_pressed)
	if btn_settings:
		btn_settings.pressed.connect(func():
			if settings_menu != null: settings_menu.show_menu()
		)
	if btn_credits:
		btn_credits.pressed.connect(func(): credits_modal.visible = true)
	if btn_quit:
		btn_quit.pressed.connect(func(): get_tree().quit())

	if btn_close_credits:
		btn_close_credits.pressed.connect(func(): credits_modal.visible = false)


func _setup_settings() -> void:
	pass


func _load_credits() -> void:
	if credits_text_edit == null:
		return

	var file_path := "res://data/dependencies_and_attributions.json"
	if not FileAccess.file_exists(file_path):
		credits_text_edit.text = "Dependencies file not found."
		return

	var file := FileAccess.open(file_path, FileAccess.READ)
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		credits_text_edit.text = "Failed to parse dependencies."
		return

	var data: Dictionary = json.data as Dictionary
	var text: String = "[b][color=#40D8FF]ELITE REIMAGINED // DEPENDENCIES & ATTRIBUTIONS[/color][/b]\n\n"

	var categories: Array = data.get("categories", [])
	for cat in categories:
		text += "[b][color=#00FF58]=== %s ===[/color][/b]\n" % str(cat.get("name", "")).to_upper()
		text += "%s\n\n" % cat.get("description", "")
		for entry in cat.get("entries", []):
			text += "[b]%s[/b] ([color=#FFD030]%s[/color])\n" % [entry.get("name", ""), entry.get("author", "")]
			text += "  License: %s\n" % entry.get("license", "")
			text += "  Source: [url=%s]%s[/url]\n" % [entry.get("url", ""), entry.get("url", "")]
			text += "  Usage: %s\n\n" % entry.get("usage_in_project", "")

	credits_text_edit.text = text


func _on_new_game_pressed() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		ustate.reset_to_default_commander()
		if _cmdr_name_input != null and not _cmdr_name_input.text.strip_edges().is_empty():
			ustate.commander_name = _cmdr_name_input.text.strip_edges()
		ustate.is_launching_from_station = true
	get_tree().change_scene_to_file("res://game/station/station_ui.tscn")


func _on_continue_pressed() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		SaveManager.load_game("1", ustate)
		ustate.is_launching_from_station = true
	get_tree().change_scene_to_file("res://game/station/station_ui.tscn")


func _on_training_pressed() -> void:
	get_tree().change_scene_to_file("res://game/training/training_simulator.tscn")


func _on_hangar_pressed() -> void:
	get_tree().change_scene_to_file("res://game/ships/ship_viewer.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1: _on_new_game_pressed()
			KEY_2: _on_continue_pressed()
			KEY_3: _on_training_pressed()
			KEY_4: _on_hangar_pressed()
			KEY_5:
				if settings_menu != null:
					if settings_menu.visible: settings_menu.hide_menu()
					else: settings_menu.show_menu()
			KEY_6: credits_modal.visible = not credits_modal.visible
			KEY_7: get_tree().quit()
			KEY_V, KEY_O:
				var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
				if ustate != null:
					ustate.cycle_render_mode()
			KEY_ESCAPE:
				if settings_menu != null and settings_menu.visible:
					settings_menu.hide_menu()
				elif credits_modal != null and credits_modal.visible:
					credits_modal.visible = false
