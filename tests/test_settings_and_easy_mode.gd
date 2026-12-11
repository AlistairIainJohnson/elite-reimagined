extends GutTest

## Tests for KeybindingsManager, dynamic key remapping, SettingsMenu, and Easy Mode mechanics.

var ustate: UniverseStateNode


func before_each() -> void:
	ustate = UniverseStateNode.new()
	ustate.name = "UniverseState"
	get_tree().root.add_child(ustate)
	GameData.ensure_loaded()
	KeybindingsManager.ensure_initialized()


func after_each() -> void:
	if is_instance_valid(ustate):
		ustate.queue_free()
	KeybindingsManager.reset_to_defaults()


func test_keybindings_config_loaded() -> void:
	var kb_data: Dictionary = GameData.get_keybindings()
	assert_gt(kb_data.size(), 0, "Keybindings config should not be empty")
	assert_true(kb_data.has("categories"), "Config must have categories")
	assert_true(kb_data.has("actions"), "Config must have actions")

	var actions: Array = kb_data.get("actions", [])
	assert_gt(actions.size(), 20, "Should have more than 20 defined actions")

	var action_ids: Array = []
	for act in actions:
		action_ids.append(act.get("id", ""))

	assert_true(action_ids.has("pitch_up"), "Must have pitch_up")
	assert_true(action_ids.has("fire_laser"), "Must have fire_laser")
	assert_true(action_ids.has("in_system_jump"), "Must have in_system_jump")
	assert_true(action_ids.has("hyperspace_jump"), "Must have hyperspace_jump")
	assert_true(action_ids.has("docking_computer"), "Must have docking_computer")
	assert_true(action_ids.has("toggle_wireframe"), "Must have toggle_wireframe")


func test_keybindings_manager_query_and_remap() -> void:
	var laser_key: String = KeybindingsManager.get_bound_key_string("fire_laser")
	assert_eq(laser_key, "F", "Default laser key should be F")

	var jump_key: String = KeybindingsManager.get_bound_key_string("in_system_jump")
	assert_eq(jump_key, "J", "Default in-system jump key should be J")

	# Remap in_system_jump to 'Y'
	KeybindingsManager.remap_action("in_system_jump", KEY_Y)
	assert_eq(KeybindingsManager.get_bound_key_string("in_system_jump"), "Y", "Remapped key should be Y")

	# Verify InputMap action event
	var events: Array[InputEvent] = InputMap.action_get_events("in_system_jump")
	assert_gt(events.size(), 0, "Action should have an event in InputMap")
	assert_true(events[0] is InputEventKey)
	assert_eq((events[0] as InputEventKey).physical_keycode, KEY_Y)

	# Reset to defaults
	KeybindingsManager.reset_to_defaults()
	assert_eq(KeybindingsManager.get_bound_key_string("in_system_jump"), "J", "Reset should restore default J")


func test_easy_mode_rules_loaded() -> void:
	var rules: Dictionary = GameData.get_easy_mode_rules()
	assert_gt(rules.size(), 0, "Easy mode rules should be loaded from gameplay_rules.json")
	assert_almost_eq(float(rules.get("incoming_damage_multiplier", 1.0)), 0.5, 0.001)
	assert_almost_eq(float(rules.get("station_speed_limit_multiplier", 1.0)), 2.0, 0.001)
	assert_almost_eq(float(rules.get("docking_speed_multiplier", 1.0)), 2.0, 0.001)
	assert_almost_eq(float(rules.get("bonus_cash_grant", 0.0)), 100000.0, 0.001)


func test_easy_mode_cash_grant() -> void:
	assert_almost_eq(ustate.credits, 100.0, 0.01, "Starting credits should be 100.0")

	ustate.grant_easy_mode_cash()
	assert_almost_eq(ustate.credits, 100000.0, 0.01, "Cash grant should set credits to 100,000 Cr")


func test_easy_mode_damage_and_speed_multipliers() -> void:
	ustate.easy_mode_enabled = false
	assert_almost_eq(ustate.get_incoming_damage_multiplier(), 1.0, 0.001)
	assert_almost_eq(ustate.get_station_speed_multiplier(), 1.0, 0.001)
	assert_almost_eq(ustate.get_docking_speed_multiplier(), 1.0, 0.001)

	# Enable Easy Mode
	ustate.easy_mode_enabled = true
	ustate.easy_damage_reduction_enabled = true
	ustate.easy_station_speed_enabled = true

	assert_almost_eq(ustate.get_incoming_damage_multiplier(), 0.5, 0.001, "Incoming damage should be halved")
	assert_almost_eq(ustate.get_station_speed_multiplier(), 2.0, 0.001, "Station speed limit should be doubled")
	assert_almost_eq(ustate.get_docking_speed_multiplier(), 2.0, 0.001, "Docking speed limit should be doubled")


func test_easy_mode_player_damage_reduction() -> void:
	var player := PlayerShip.new()
	get_tree().root.add_child(player)

	var hud_packed := load("res://game/cockpit/cockpit_hud.tscn") as PackedScene
	var hud: CockpitHUD = hud_packed.instantiate() as CockpitHUD
	get_tree().root.add_child(hud)
	player.cockpit_hud = hud

	# 1. Normal mode damage
	ustate.easy_mode_enabled = false
	hud.forward_shield = 1.0
	hud.aft_shield = 1.0
	player.take_damage(35.0, Vector3.FORWARD) # hit from front
	var normal_shield_loss: float = 1.0 - hud.forward_shield

	# 2. Easy mode damage
	ustate.easy_mode_enabled = true
	ustate.easy_damage_reduction_enabled = true
	hud.forward_shield = 1.0
	player.take_damage(35.0, Vector3.FORWARD)
	var easy_shield_loss: float = 1.0 - hud.forward_shield

	assert_almost_eq(easy_shield_loss, normal_shield_loss * 0.5, 0.005, "Easy mode damage loss should be exactly 50% of normal")

	player.queue_free()
	hud.queue_free()


func test_settings_menu_instantiation_and_tabs() -> void:
	var settings_packed := load("res://game/ui/settings_menu.tscn") as PackedScene
	assert_not_null(settings_packed, "SettingsMenu scene should load")

	var menu: SettingsMenu = settings_packed.instantiate() as SettingsMenu
	assert_not_null(menu, "SettingsMenu should instantiate")
	get_tree().root.add_child(menu)

	var tabs: TabContainer = menu.get_node_or_null("MainVBox/Tabs")
	assert_not_null(tabs, "Tabs should exist")
	assert_eq(tabs.get_tab_count(), 3, "Should have 3 configuration tabs")

	menu.show_menu()
	assert_true(menu.visible, "Menu should be visible after show_menu")

	menu.hide_menu()
	assert_false(menu.visible, "Menu should be hidden after hide_menu")

	menu.queue_free()


func test_model_detail_setting_and_persistence() -> void:
	ustate.set_model_detail(UniverseStateNode.ModelDetail.HIGH_POLY)
	assert_eq(ustate.model_detail, UniverseStateNode.ModelDetail.HIGH_POLY)
	assert_true(SaveManager.save_game("slot_1", ustate))

	ustate.set_model_detail(UniverseStateNode.ModelDetail.STANDARD)
	assert_eq(ustate.model_detail, UniverseStateNode.ModelDetail.STANDARD)

	assert_true(SaveManager.load_game("slot_1", ustate))
	assert_eq(ustate.model_detail, UniverseStateNode.ModelDetail.HIGH_POLY, "SaveManager should persist model_detail")
