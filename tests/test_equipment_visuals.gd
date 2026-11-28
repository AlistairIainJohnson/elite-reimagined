extends GutTest

## Tests for Modular Visual Equipment Attachment System & Weapons.

func before_each() -> void:
	GameData.ensure_loaded()


func test_equipment_visuals_config_loaded() -> void:
	var visuals: Dictionary = GameData.get_equipment_visuals()
	assert_gt(visuals.size(), 0, "Equipment visuals config should not be empty")
	assert_true(visuals.has("pulse_laser"), "Should contain pulse_laser visual definition")
	assert_true(visuals.has("beam_laser"), "Should contain beam_laser visual definition")
	assert_true(visuals.has("missile"), "Should contain missile visual definition")
	assert_true(visuals.has("large_cargo_bay"), "Should contain large_cargo_bay visual definition")
	assert_true(visuals.has("ecm_system"), "Should contain ecm_system visual definition")
	assert_true(visuals.has("fuel_scoops"), "Should contain fuel_scoops visual definition")


func test_equipment_attachment_to_ship() -> void:
	var visual := ShipVisual.new()
	add_child_autofree(visual)
	var loaded := visual.load_ship("cobra_mk_3")
	assert_true(loaded, "Cobra Mk III should load")

	var equip := {
		"front_laser": "beam_laser",
		"missiles": 3,
		"large_cargo_bay": true,
		"ecm_system": true,
		"fuel_scoops": true
	}
	visual.apply_equipment(equip)

	var attach_root: Node = visual.model_root.get_node_or_null(EquipmentVisualAttacher.ATTACHMENT_ROOT_NAME)
	assert_not_null(attach_root, "Attachment root node should exist under model")
	assert_gt(attach_root.get_child_count(), 0, "Attachments should be created")

	# Verify missiles mounted
	var missile_0: Node = attach_root.get_node_or_null("MountedMissile_0")
	var missile_1: Node = attach_root.get_node_or_null("MountedMissile_1")
	var missile_2: Node = attach_root.get_node_or_null("MountedMissile_2")
	var missile_3: Node = attach_root.get_node_or_null("MountedMissile_3")

	assert_not_null(missile_0, "Missile 0 should be mounted")
	assert_not_null(missile_1, "Missile 1 should be mounted")
	assert_not_null(missile_2, "Missile 2 should be mounted")
	assert_null(missile_3, "Missile 3 should NOT be mounted (only 3 carried)")


func test_missile_firing_depletion_updates_visuals() -> void:
	var visual := ShipVisual.new()
	add_child_autofree(visual)
	visual.load_ship("cobra_mk_3")

	# Start with 2 missiles
	var equip := {"missiles": 2, "front_laser": "pulse_laser"}
	visual.apply_equipment(equip)
	var root: Node = visual.model_root.get_node_or_null(EquipmentVisualAttacher.ATTACHMENT_ROOT_NAME)
	assert_not_null(root.get_node_or_null("MountedMissile_1"), "Missile 1 present")
	assert_null(root.get_node_or_null("MountedMissile_2"), "Missile 2 absent")

	# Fire one missile -> 1 remaining
	equip["missiles"] = 1
	visual.apply_equipment(equip)
	root = visual.model_root.get_node_or_null(EquipmentVisualAttacher.ATTACHMENT_ROOT_NAME)
	assert_not_null(root.get_node_or_null("MountedMissile_0"), "Missile 0 still present")
	assert_null(root.get_node_or_null("MountedMissile_1"), "Missile 1 now absent")


func test_laser_bolt_and_missile_instantiation() -> void:
	var bolt := LaserBolt.new()
	add_child_autofree(bolt)
	bolt.setup(Vector3.ZERO, Vector3.FORWARD, Color(0.2, 0.85, 1.0), 800.0)
	assert_eq(bolt.laser_color, Color(0.2, 0.85, 1.0))
	assert_eq(bolt.speed, 800.0)

	var missile := GuidedMissile.new()
	add_child_autofree(missile)
	missile.setup(Vector3.ZERO, Vector3.FORWARD, 20.0)
	assert_gt(missile.current_speed, 20.0)
