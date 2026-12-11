class_name SettingsMenu
extends PanelContainer

## Comprehensive in-game Settings Menu for Elite Reimagined.
## Provides full interactive key remapping, Easy Mode controls (damage reduction,
## doubled station clearance speeds, and 100,000 Cr cash grant), and audio volume sliders.

signal closed

# Active remap tracking
var _active_remap_action: String = ""
var _active_remap_button: Button = null

# Easy mode UI elements
var _check_easy_mode: CheckBox
var _check_damage_reduction: CheckBox
var _check_station_speed: CheckBox
var _btn_grant_cash: Button
var _lbl_cash_status: Label
var _lbl_current_cash: Label

# Simulation controls
var _check_classic_mode: CheckBox
var _option_render_mode: OptionButton
var _option_model_detail: OptionButton

# Audio sliders
var _slider_master: HSlider
var _slider_music: HSlider
var _slider_sfx: HSlider

# Action buttons map for refreshing labels
var _action_buttons: Dictionary = {}  # action_id -> Button


func _ready() -> void:
	KeybindingsManager.ensure_initialized()
	_build_ui()
	_sync_values_from_state()


func _build_ui() -> void:
	custom_minimum_size = Vector2(760, 520)

	var main_vbox := VBoxContainer.new()
	main_vbox.name = "MainVBox"
	main_vbox.add_theme_constant_override("separation", 12)
	add_child(main_vbox)

	# 1. Header
	var header_hbox := HBoxContainer.new()
	var title_lbl := Label.new()
	title_lbl.text = "SYSTEM CONFIGURATION & SETTINGS"
	title_lbl.add_theme_color_override("font_color", Color("#00E5FF"))
	title_lbl.add_theme_font_size_override("font_size", 18)
	header_hbox.add_child(title_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_hbox.add_child(spacer)

	var btn_close := Button.new()
	btn_close.text = "CLOSE [ESC]"
	btn_close.pressed.connect(hide_menu)
	header_hbox.add_child(btn_close)
	main_vbox.add_child(header_hbox)

	# 2. Tab Container
	var tabs := TabContainer.new()
	tabs.name = "Tabs"
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(tabs)

	# Tab 0: Controls & Key Remapping
	tabs.add_child(_create_controls_tab())

	# Tab 1: Gameplay & Easy Mode
	tabs.add_child(_create_gameplay_tab())

	# Tab 2: Audio Settings
	tabs.add_child(_create_audio_tab())


func _create_controls_tab() -> Control:
	var panel := PanelContainer.new()
	panel.name = "Controls & Key Remapping"

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var tip_lbl := Label.new()
	tip_lbl.text = "Click any key button below and press a new key to remap. Press ESC while remapping to cancel."
	tip_lbl.add_theme_color_override("font_color", Color("#8BA3C7"))
	tip_lbl.add_theme_font_size_override("font_size", 12)
	vbox.add_child(tip_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var list_vbox := VBoxContainer.new()
	list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(list_vbox)

	var kb_data: Dictionary = GameData.get_keybindings()
	var categories: Array = kb_data.get("categories", [])
	var actions: Array = kb_data.get("actions", [])

	for cat in categories:
		var cat_id: String = str(cat.get("id", ""))
		var cat_name: String = str(cat.get("name", "")).to_upper()

		var cat_lbl := Label.new()
		cat_lbl.text = "=== %s ===" % cat_name
		cat_lbl.add_theme_color_override("font_color", Color("#00FF58"))
		cat_lbl.add_theme_font_size_override("font_size", 14)
		list_vbox.add_child(cat_lbl)

		for act in actions:
			if str(act.get("category", "")) != cat_id:
				continue

			var act_id: String = str(act.get("id", ""))
			var row := HBoxContainer.new()
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

			var name_lbl := Label.new()
			name_lbl.text = str(act.get("label", act_id))
			name_lbl.tooltip_text = str(act.get("description", ""))
			name_lbl.custom_minimum_size.x = 280
			row.add_child(name_lbl)

			var desc_lbl := Label.new()
			desc_lbl.text = str(act.get("description", ""))
			desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			desc_lbl.add_theme_color_override("font_color", Color("#6C829E"))
			desc_lbl.add_theme_font_size_override("font_size", 12)
			row.add_child(desc_lbl)

			var btn_key := Button.new()
			btn_key.text = "[ %s ]" % KeybindingsManager.get_bound_key_string(act_id)
			btn_key.custom_minimum_size.x = 140
			btn_key.pressed.connect(_on_remap_button_pressed.bind(act_id, btn_key))
			row.add_child(btn_key)

			_action_buttons[act_id] = btn_key
			list_vbox.add_child(row)

	# Reset defaults button
	var btn_reset := Button.new()
	btn_reset.text = "RESET ALL KEYBINDINGS TO DEFAULT"
	btn_reset.pressed.connect(_on_reset_keybindings_pressed)
	vbox.add_child(btn_reset)

	return panel


func _create_gameplay_tab() -> Control:
	var panel := PanelContainer.new()
	panel.name = "Difficulty & Simulation"

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	# --- Easy Mode Section ---
	var easy_header := Label.new()
	easy_header.text = "=== EASY MODE ASSIST ==="
	easy_header.add_theme_color_override("font_color", Color("#00E5FF"))
	easy_header.add_theme_font_size_override("font_size", 14)
	vbox.add_child(easy_header)

	_check_easy_mode = CheckBox.new()
	_check_easy_mode.text = "ENABLE EASY MODE (Applies Damage Reduction & Doubled Station Speeds)"
	_check_easy_mode.toggled.connect(_on_easy_mode_toggled)
	vbox.add_child(_check_easy_mode)

	_check_damage_reduction = CheckBox.new()
	_check_damage_reduction.text = "Reduce Incoming Ship Damage by 50% When Attacked"
	_check_damage_reduction.toggled.connect(func(v: bool):
		var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
		if ustate != null: ustate.easy_damage_reduction_enabled = v
	)
	vbox.add_child(_check_damage_reduction)

	_check_station_speed = CheckBox.new()
	_check_station_speed.text = "Double Allowable Speed Near Station (70 m/s Safe Zone, 44 m/s Docking)"
	_check_station_speed.toggled.connect(func(v: bool):
		var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
		if ustate != null: ustate.easy_station_speed_enabled = v
	)
	vbox.add_child(_check_station_speed)

	var cash_hbox := HBoxContainer.new()
	cash_hbox.add_theme_constant_override("separation", 12)
	_btn_grant_cash = Button.new()
	_btn_grant_cash.text = "SET CASH ON HAND TO 100,000 CR"
	_btn_grant_cash.pressed.connect(_on_grant_cash_pressed)
	cash_hbox.add_child(_btn_grant_cash)

	_lbl_current_cash = Label.new()
	_lbl_current_cash.text = "Current Cash: ---"
	_lbl_current_cash.add_theme_color_override("font_color", Color("#FFD060"))
	cash_hbox.add_child(_lbl_current_cash)

	_lbl_cash_status = Label.new()
	_lbl_cash_status.text = ""
	_lbl_cash_status.add_theme_color_override("font_color", Color("#00FF58"))
	cash_hbox.add_child(_lbl_cash_status)
	vbox.add_child(cash_hbox)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	# --- Simulation Modes Section ---
	var sim_header := Label.new()
	sim_header.text = "=== CANONICAL SIMULATION MODES ==="
	sim_header.add_theme_color_override("font_color", Color("#FFD060"))
	sim_header.add_theme_font_size_override("font_size", 14)
	vbox.add_child(sim_header)

	_check_classic_mode = CheckBox.new()
	_check_classic_mode.text = "CLASSIC 1984 MODE (PITCH/ROLL ONLY, STRICT BBC TOLERANCES)"
	_check_classic_mode.toggled.connect(func(v: bool):
		var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
		if ustate != null: ustate.classic_1984_mode = v
	)
	vbox.add_child(_check_classic_mode)

	var render_hbox := HBoxContainer.new()
	render_hbox.add_theme_constant_override("separation", 12)
	var render_lbl := Label.new()
	render_lbl.text = "RENDER MODE:"
	render_hbox.add_child(render_lbl)
	_option_render_mode = OptionButton.new()
	_option_render_mode.add_item("MODERN FACETED PBR", 0)
	_option_render_mode.add_item("CLASSIC 1984 WIREFRAME", 1)
	_option_render_mode.add_item("HIDDEN-LINE WIREFRAME", 2)
	_option_render_mode.item_selected.connect(func(idx: int):
		var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
		if ustate != null:
			ustate.set_render_mode(idx)
	)
	render_hbox.add_child(_option_render_mode)
	vbox.add_child(render_hbox)

	var detail_hbox := HBoxContainer.new()
	detail_hbox.add_theme_constant_override("separation", 12)
	var detail_lbl := Label.new()
	detail_lbl.text = "3D MODEL DETAIL:"
	detail_hbox.add_child(detail_lbl)
	_option_model_detail = OptionButton.new()
	_option_model_detail.add_item("STANDARD (CLASSIC FACETED)", 0)
	_option_model_detail.add_item("HIGH-POLY (DETAILED & BEVELED)", 1)
	_option_model_detail.item_selected.connect(func(idx: int):
		var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
		if ustate != null:
			ustate.set_model_detail(idx)
	)
	detail_hbox.add_child(_option_model_detail)
	vbox.add_child(detail_hbox)

	return panel


func _create_audio_tab() -> Control:
	var panel := PanelContainer.new()
	panel.name = "Audio Volumes"

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	vbox.add_child(grid)

	# Master
	var lbl_m := Label.new()
	lbl_m.text = "Master Volume:"
	grid.add_child(lbl_m)
	_slider_master = HSlider.new()
	_slider_master.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider_master.max_value = 1.0
	_slider_master.step = 0.05
	_slider_master.value = 1.0
	_wire_bus_slider(_slider_master, "Master")
	grid.add_child(_slider_master)

	# Music
	var lbl_mu := Label.new()
	lbl_mu.text = "Music Volume:"
	grid.add_child(lbl_mu)
	_slider_music = HSlider.new()
	_slider_music.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider_music.max_value = 1.0
	_slider_music.step = 0.05
	_slider_music.value = 1.0
	_wire_bus_slider(_slider_music, "Music")
	grid.add_child(_slider_music)

	# SFX
	var lbl_s := Label.new()
	lbl_s.text = "SFX Volume:"
	grid.add_child(lbl_s)
	_slider_sfx = HSlider.new()
	_slider_sfx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider_sfx.max_value = 1.0
	_slider_sfx.step = 0.05
	_slider_sfx.value = 1.0
	_wire_bus_slider(_slider_sfx, "SFX")
	grid.add_child(_slider_sfx)

	return panel


func _wire_bus_slider(slider: HSlider, bus_name: String) -> void:
	if slider == null:
		return
	var bus_idx := AudioServer.get_bus_index(bus_name)
	if bus_idx >= 0:
		slider.value = db_to_linear(AudioServer.get_bus_volume_db(bus_idx))
		slider.value_changed.connect(func(val: float):
			AudioServer.set_bus_volume_db(bus_idx, linear_to_db(clampf(val, 0.001, 1.0)))
		)


func _on_remap_button_pressed(action_id: String, btn: Button) -> void:
	if not _active_remap_action.is_empty() and _active_remap_button != null:
		_active_remap_button.text = "[ %s ]" % KeybindingsManager.get_bound_key_string(_active_remap_action)

	_active_remap_action = action_id
	_active_remap_button = btn
	btn.text = "[ PRESS KEY... ]"


func _on_reset_keybindings_pressed() -> void:
	KeybindingsManager.reset_to_defaults()
	_refresh_all_action_buttons()


func _refresh_all_action_buttons() -> void:
	for act_id in _action_buttons.keys():
		var btn: Button = _action_buttons[act_id]
		if btn != null and is_instance_valid(btn):
			btn.text = "[ %s ]" % KeybindingsManager.get_bound_key_string(str(act_id))


func _on_easy_mode_toggled(enabled: bool) -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		ustate.easy_mode_enabled = enabled
		if enabled:
			ustate.easy_damage_reduction_enabled = true
			ustate.easy_station_speed_enabled = true
			if _check_damage_reduction: _check_damage_reduction.button_pressed = true
			if _check_station_speed: _check_station_speed.button_pressed = true


func _on_grant_cash_pressed() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		ustate.grant_easy_mode_cash()
		_update_cash_label()
		if _lbl_cash_status != null:
			_lbl_cash_status.text = "[ CASH SET TO %.1f CR ]" % ustate.credits


func _update_cash_label() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if _lbl_current_cash != null and ustate != null:
		_lbl_current_cash.text = "Current Cash: %.1f CR" % ustate.credits


func _sync_values_from_state() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		if _check_easy_mode: _check_easy_mode.button_pressed = ustate.easy_mode_enabled
		if _check_damage_reduction: _check_damage_reduction.button_pressed = ustate.easy_damage_reduction_enabled
		if _check_station_speed: _check_station_speed.button_pressed = ustate.easy_station_speed_enabled
		if _check_classic_mode: _check_classic_mode.button_pressed = ustate.classic_1984_mode
		if _option_render_mode: _option_render_mode.select(ustate.render_mode)
		if _option_model_detail: _option_model_detail.select(ustate.model_detail)
		_update_cash_label()

	_refresh_all_action_buttons()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return

	if not _active_remap_action.is_empty():
		if event is InputEventKey and event.pressed and not event.echo:
			var key_code: Key = event.physical_keycode
			if key_code == KEY_NONE:
				key_code = event.keycode

			if key_code == KEY_ESCAPE:
				# Cancel remap
				if _active_remap_button != null:
					_active_remap_button.text = "[ %s ]" % KeybindingsManager.get_bound_key_string(_active_remap_action)
			else:
				KeybindingsManager.remap_action(_active_remap_action, key_code)
				if _active_remap_button != null:
					_active_remap_button.text = "[ %s ]" % KeybindingsManager.get_bound_key_string(_active_remap_action)

			_active_remap_action = ""
			_active_remap_button = null
			get_viewport().set_input_as_handled()
			return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			hide_menu()
			get_viewport().set_input_as_handled()


func show_menu() -> void:
	visible = true
	_sync_values_from_state()


func hide_menu() -> void:
	visible = false
	if not _active_remap_action.is_empty() and _active_remap_button != null:
		_active_remap_button.text = "[ %s ]" % KeybindingsManager.get_bound_key_string(_active_remap_action)
		_active_remap_action = ""
		_active_remap_button = null
	closed.emit()
