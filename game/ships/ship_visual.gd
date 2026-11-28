class_name ShipVisual
extends Node3D

## ShipVisual Node for Elite Reimagined.
## Manages 3D faceted PBR hulls, toggleable Classic 1984 Wireframe mode,
## socket markers (LaserMuzzle, EngineGlow, DockingSlot), and throttle glow.

signal ship_loaded(ship_id: String)

@export var ship_id: String = "":
	set(val):
		if ship_id == val:
			return
		ship_id = val
		if is_inside_tree() and not ship_id.is_empty():
			_internal_load_ship()

@export var wireframe_mode: bool = false:
	set(val):
		if wireframe_mode == val:
			return
		wireframe_mode = val
		_update_render_mode()

var blueprint: ShipBlueprint = null
var model_root: Node3D = null
var hull_node: MeshInstance3D = null
var wireframe_node: MeshInstance3D = null
var laser_muzzle_node: Node3D = null
var engine_glow_node: Node3D = null
var docking_slot_node: Node3D = null

var _engine_material: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("ship_visuals")
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		wireframe_mode = ustate.classic_wireframe_mode
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb != null and eb.has_signal("wireframe_mode_toggled"):
		if not eb.wireframe_mode_toggled.is_connected(set_wireframe_mode):
			eb.wireframe_mode_toggled.connect(set_wireframe_mode)
	if not ship_id.is_empty() and model_root == null:
		_internal_load_ship()


func load_ship(p_ship_id: String) -> bool:
	if ship_id == p_ship_id and model_root != null:
		return true
	ship_id = p_ship_id
	return _internal_load_ship()


func _internal_load_ship() -> bool:
	if ship_id.is_empty():
		return false
	blueprint = ShipCatalog.get_ship(ship_id)
	if blueprint == null:
		push_error("ShipVisual: Failed to load blueprint for ship '%s'" % ship_id)
		return false
	
	# Clear previous model
	if model_root != null:
		model_root.queue_free()
		model_root = null
		hull_node = null
		wireframe_node = null
		laser_muzzle_node = null
		engine_glow_node = null
		docking_slot_node = null
		_engine_material = null

	var glb_path := blueprint.mesh_path
	if not ResourceLoader.exists(glb_path):
		push_error("ShipVisual: GLB asset does not exist at %s" % glb_path)
		return false

	var scene_res := load(glb_path) as PackedScene
	if scene_res == null:
		push_error("ShipVisual: Failed to load PackedScene from %s" % glb_path)
		return false

	model_root = scene_res.instantiate() as Node3D
	add_child(model_root)

	_discover_nodes(model_root)
	_update_render_mode()

	# Apply initial equipment attachments (missile racks, laser barrels, etc.)
	if blueprint != null and blueprint.ship_class != "station" and blueprint.ship_class != "mineral" and blueprint.id != "logo" and blueprint.id != "missile" and blueprint.id != "plate" and blueprint.id != "canister":
		var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
		if ustate != null and blueprint.id == "cobra_mk_3":
			apply_equipment(ustate.equipment)
		else:
			var default_equip := {
				"front_laser": "military_laser" if blueprint.laser_power > 100 else "pulse_laser",
				"missiles": mini(blueprint.missiles, 4),
				"large_cargo_bay": blueprint.canisters_max >= 30,
				"ecm_system": blueprint.ship_class in ["police", "heavy_trader"],
				"fuel_scoops": blueprint.ship_class in ["medium_trader", "heavy_trader"]
			}
			apply_equipment(default_equip)

	ship_loaded.emit(ship_id)
	return true


func apply_equipment(equipment_dict: Dictionary) -> void:
	if model_root == null:
		return
	EquipmentVisualAttacher.update_attachments(model_root, equipment_dict, blueprint)
	_update_render_mode()



func _discover_nodes(node: Node) -> void:
	for child in node.get_children():
		var cname := child.name.to_lower()
		if "hull" in cname and child is MeshInstance3D:
			hull_node = child as MeshInstance3D
		elif "wire" in cname and child is MeshInstance3D:
			wireframe_node = child as MeshInstance3D
		elif "laser" in cname or "muzzle" in cname:
			laser_muzzle_node = child as Node3D
		elif "engine" in cname or "glow" in cname:
			engine_glow_node = child as Node3D
		elif "dock" in cname or "slot" in cname:
			docking_slot_node = child as Node3D
		
		# Recurse
		if child.get_child_count() > 0:
			_discover_nodes(child)


func set_wireframe_mode(enabled: bool) -> void:
	wireframe_mode = enabled


func _update_render_mode() -> void:
	if hull_node != null:
		hull_node.visible = not wireframe_mode
	if wireframe_node != null:
		wireframe_node.visible = wireframe_mode
	if engine_glow_node != null:
		engine_glow_node.visible = not wireframe_mode
	if model_root != null:
		var attachments := model_root.get_node_or_null(EquipmentVisualAttacher.ATTACHMENT_ROOT_NAME) as Node3D
		if attachments != null:
			attachments.visible = not wireframe_mode


func set_engine_glow(intensity: float) -> void:
	# Clamped 0.0 to 1.0 throttle scale
	var glow := clampf(intensity, 0.0, 1.0)
	if engine_glow_node != null and engine_glow_node is MeshInstance3D:
		var mi := engine_glow_node as MeshInstance3D
		var mat := mi.get_surface_override_material(0) as StandardMaterial3D
		if mat != null:
			mat.emission_energy_multiplier = 1.0 + (glow * 4.0)


func get_laser_muzzle_global_position() -> Vector3:
	if laser_muzzle_node != null:
		return laser_muzzle_node.global_position
	return global_position


func get_engine_glow_global_position() -> Vector3:
	if engine_glow_node != null:
		return engine_glow_node.global_position
	return global_position


func get_docking_slot_global_transform() -> Transform3D:
	if docking_slot_node != null:
		return docking_slot_node.global_transform
	return global_transform
