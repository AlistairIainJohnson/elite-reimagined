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

var _syncing_mode: bool = false

@export var wireframe_mode: bool = false:
	set(val):
		if wireframe_mode == val:
			return
		wireframe_mode = val
		if not _syncing_mode:
			_syncing_mode = true
			render_mode = UniverseStateNode.RenderMode.WIREFRAME if val else UniverseStateNode.RenderMode.PBR
			_syncing_mode = false
		_update_render_mode()

var render_mode: int = UniverseStateNode.RenderMode.PBR:
	set(val):
		var clamped: int = clampi(val, UniverseStateNode.RenderMode.PBR, UniverseStateNode.RenderMode.HIDDEN_LINE)
		if render_mode == clamped:
			return
		render_mode = clamped
		if not _syncing_mode:
			_syncing_mode = true
			wireframe_mode = (render_mode != UniverseStateNode.RenderMode.PBR)
			_syncing_mode = false
		_update_render_mode()

var model_detail: int = UniverseStateNode.ModelDetail.STANDARD:
	set(val):
		var clamped: int = clampi(val, UniverseStateNode.ModelDetail.STANDARD, UniverseStateNode.ModelDetail.HIGH_POLY)
		if model_detail == clamped:
			return
		model_detail = clamped
		_update_render_mode()

static var _hlr_occluder_mat: StandardMaterial3D = null
static var _scene_cache: Dictionary = {}

var blueprint: ShipBlueprint = null
var model_root: Node3D = null
var hull_node: MeshInstance3D = null
var hull_high_node: MeshInstance3D = null
var wireframe_node: MeshInstance3D = null
var laser_muzzle_node: Node3D = null
var engine_glow_node: Node3D = null
var docking_slot_node: Node3D = null

var _engine_material: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("ship_visuals")
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		render_mode = ustate.render_mode
		model_detail = ustate.model_detail
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb != null:
		if eb.has_signal("render_mode_changed") and not eb.render_mode_changed.is_connected(set_render_mode):
			eb.render_mode_changed.connect(set_render_mode)
		if eb.has_signal("wireframe_mode_toggled") and not eb.wireframe_mode_toggled.is_connected(set_wireframe_mode):
			eb.wireframe_mode_toggled.connect(set_wireframe_mode)
		if eb.has_signal("model_detail_changed") and not eb.model_detail_changed.is_connected(set_model_detail):
			eb.model_detail_changed.connect(set_model_detail)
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
		hull_high_node = null
		wireframe_node = null
		laser_muzzle_node = null
		engine_glow_node = null
		docking_slot_node = null
		_engine_material = null

	var glb_path := blueprint.mesh_path
	var scene_res: PackedScene = _scene_cache.get(glb_path, null) as PackedScene
	if scene_res == null:
		if not ResourceLoader.exists(glb_path):
			push_error("ShipVisual: GLB asset does not exist at %s" % glb_path)
			return false
		scene_res = load(glb_path) as PackedScene
		if scene_res == null:
			push_error("ShipVisual: Failed to load PackedScene from %s" % glb_path)
			return false
		_scene_cache[glb_path] = scene_res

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
				"front_laser": "none" if blueprint.laser_power <= 0 else ("military_laser" if blueprint.laser_power > 100 else "pulse_laser"),
				"missiles": blueprint.missiles,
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
		if ("hullhigh" in cname or "hull_high" in cname) and child is MeshInstance3D:
			hull_high_node = child as MeshInstance3D
		elif "hull" in cname and child is MeshInstance3D:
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


static func _get_hlr_occluder_material() -> StandardMaterial3D:
	if _hlr_occluder_mat == null:
		_hlr_occluder_mat = StandardMaterial3D.new()
		_hlr_occluder_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_hlr_occluder_mat.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
		_hlr_occluder_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_hlr_occluder_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	return _hlr_occluder_mat


func set_wireframe_mode(enabled: bool) -> void:
	set_render_mode(UniverseStateNode.RenderMode.WIREFRAME if enabled else UniverseStateNode.RenderMode.PBR)


func set_render_mode(mode: int) -> void:
	render_mode = clampi(mode, UniverseStateNode.RenderMode.PBR, UniverseStateNode.RenderMode.HIDDEN_LINE)


func set_model_detail(level: int) -> void:
	model_detail = clampi(level, UniverseStateNode.ModelDetail.STANDARD, UniverseStateNode.ModelDetail.HIGH_POLY)


func _update_render_mode() -> void:
	var is_pbr: bool = (render_mode == UniverseStateNode.RenderMode.PBR)
	var is_hlr: bool = (render_mode == UniverseStateNode.RenderMode.HIDDEN_LINE)
	var use_high: bool = (is_pbr and model_detail == UniverseStateNode.ModelDetail.HIGH_POLY and hull_high_node != null)
	if hull_node != null:
		hull_node.visible = (is_pbr and not use_high) or is_hlr
		hull_node.material_override = _get_hlr_occluder_material() if is_hlr else null
		hull_node.scale = Vector3.ONE * 0.985 if is_hlr else Vector3.ONE
	if hull_high_node != null:
		hull_high_node.visible = use_high
	if wireframe_node != null:
		wireframe_node.visible = not is_pbr
	if engine_glow_node != null:
		engine_glow_node.visible = is_pbr
	if model_root != null:
		var attachments := model_root.get_node_or_null(EquipmentVisualAttacher.ATTACHMENT_ROOT_NAME) as Node3D
		if attachments != null:
			attachments.visible = is_pbr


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
