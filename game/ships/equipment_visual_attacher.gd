class_name EquipmentVisualAttacher
extends RefCounted

## Modular Visual Equipment Attachment System for Elite Reimagined.
## Dynamically attaches 3D weapon muzzles, missile racks with live depleting ordnance,
## ventral cargo expansion pods, dorsal ECM blades, and scoop cowls to ship hulls.
## Fully data-driven from data/equipment_visuals.json via GameData.

const ATTACHMENT_ROOT_NAME = "_EquipmentAttachments"


static func update_attachments(parent_node: Node3D, equipment_dict: Dictionary, blueprint: ShipBlueprint = null) -> void:
	if parent_node == null:
		return

	# Remove existing attachments
	var existing: Node = parent_node.get_node_or_null(ATTACHMENT_ROOT_NAME)
	if existing != null:
		existing.queue_free()
		parent_node.remove_child(existing)

	var attach_root := Node3D.new()
	attach_root.name = ATTACHMENT_ROOT_NAME
	parent_node.add_child(attach_root)

	var visuals_cfg: Dictionary = GameData.get_equipment_visuals()
	if visuals_cfg.is_empty():
		return

	# 1. Front Laser Muzzle
	var front_laser: String = str(equipment_dict.get("front_laser", "pulse_laser"))
	if front_laser != "none" and visuals_cfg.has(front_laser):
		_attach_laser_muzzle(parent_node, attach_root, visuals_cfg[front_laser], blueprint)

	# 2. Missiles & Ventral Pylons
	var missile_cfg: Dictionary = visuals_cfg.get("missile", {})
	if not missile_cfg.is_empty():
		var missiles_carried: int = int(equipment_dict.get("missiles", 0))
		_attach_missiles(parent_node, attach_root, missile_cfg, missiles_carried, blueprint)

	# 3. Large Cargo Bay Pod
	if bool(equipment_dict.get("large_cargo_bay", false)):
		var cargo_cfg: Dictionary = visuals_cfg.get("large_cargo_bay", {})
		if not cargo_cfg.is_empty():
			_attach_cargo_pod(parent_node, attach_root, cargo_cfg, blueprint)

	# 4. ECM Telemetry Blade
	if bool(equipment_dict.get("ecm_system", false)):
		var ecm_cfg: Dictionary = visuals_cfg.get("ecm_system", {})
		if not ecm_cfg.is_empty():
			_attach_ecm_antenna(parent_node, attach_root, ecm_cfg, blueprint)

	# 5. Ventral Fuel Scoops
	if bool(equipment_dict.get("fuel_scoops", false)):
		var scoop_cfg: Dictionary = visuals_cfg.get("fuel_scoops", {})
		if not scoop_cfg.is_empty():
			_attach_fuel_scoop(parent_node, attach_root, scoop_cfg, blueprint)


static func _attach_laser_muzzle(parent_node: Node3D, attach_root: Node3D, cfg: Dictionary, blueprint: ShipBlueprint = null) -> void:
	var muzzle_node: Node3D = null
	if parent_node is ShipVisual and parent_node.laser_muzzle_node != null:
		muzzle_node = parent_node.laser_muzzle_node
	else:
		muzzle_node = parent_node.find_child("*LaserMuzzle*", true, false) as Node3D

	var mount_pos: Vector3 = Vector3(0.0, 0.0, 5.0)
	if muzzle_node != null:
		mount_pos = muzzle_node.position
	elif blueprint != null and blueprint.dimensions.z > 0.0:
		mount_pos = Vector3(0.0, 0.0, blueprint.dimensions.z * 0.25 * 0.45)

	var is_wireframe: bool = (parent_node is ShipVisual and parent_node.wireframe_mode)

	var b_len: float = float(cfg.get("barrel_length", 1.5))
	var b_rad: float = float(cfg.get("barrel_radius", 0.15))
	var emit_col_arr: Array = cfg.get("emitter_color", [1.0, 0.2, 0.2, 1.0])
	var emit_color := Color(emit_col_arr[0], emit_col_arr[1], emit_col_arr[2], emit_col_arr[3])
	var det_col_arr: Array = cfg.get("detail_color", [0.18, 0.20, 0.24, 1.0])
	var det_color := Color(det_col_arr[0], det_col_arr[1], det_col_arr[2], det_col_arr[3])

	# Twin laser barrel geometry
	for x_side in [-0.4, 0.4]:
		var barrel := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = b_rad * 0.85
		cyl.bottom_radius = b_rad
		cyl.height = b_len
		cyl.radial_segments = 8
		barrel.mesh = cyl

		var mat := StandardMaterial3D.new()
		if is_wireframe:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color("#00FF58")
		else:
			mat.albedo_color = det_color
			mat.metallic = 0.85
			mat.roughness = 0.25
		barrel.material_override = mat

		# Rotate cylinder so it points forward along -Z
		barrel.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		barrel.position = mount_pos + Vector3(x_side, 0.0, -b_len * 0.45)
		attach_root.add_child(barrel)

		# Glowing emitter tip disc
		var tip := MeshInstance3D.new()
		var tip_mesh := CylinderMesh.new()
		tip_mesh.top_radius = b_rad * 0.75
		tip_mesh.bottom_radius = b_rad * 0.75
		tip_mesh.height = 0.08
		tip_mesh.radial_segments = 8
		tip.mesh = tip_mesh

		var tip_mat := StandardMaterial3D.new()
		tip_mat.albedo_color = emit_color
		tip_mat.emission_enabled = true
		tip_mat.emission = emit_color
		tip_mat.emission_energy_multiplier = 4.0
		tip.material_override = tip_mat

		tip.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		tip.position = mount_pos + Vector3(x_side, 0.0, -b_len * 0.95)
		attach_root.add_child(tip)


static func _attach_missiles(parent_node: Node3D, attach_root: Node3D, cfg: Dictionary, missiles_carried: int, blueprint: ShipBlueprint) -> void:
	var glb_path: String = cfg.get("glb_path", "res://assets/ships/missile.glb")
	var scale_arr: Array = cfg.get("scale", [0.18, 0.18, 0.18])
	var m_scale := Vector3(scale_arr[0], scale_arr[1], scale_arr[2])
	var rail_dim_arr: Array = cfg.get("rail_dimensions", [0.12, 0.10, 1.8])
	var rail_dim := Vector3(rail_dim_arr[0], rail_dim_arr[1], rail_dim_arr[2])

	var missile_scene: PackedScene = null
	if ResourceLoader.exists(glb_path):
		missile_scene = load(glb_path) as PackedScene

	var is_wireframe: bool = false
	if parent_node is ShipVisual:
		is_wireframe = parent_node.wireframe_mode

	# Derive pylon placement snugly under the wings/hull of this specific ship model
	var half_w: float = 8.0
	var belly_y: float = -1.2
	var belly_z: float = 0.0

	if blueprint != null and blueprint.dimensions.x > 0.0:
		half_w = blueprint.dimensions.x * 0.25 * 0.5
		belly_y = -maxf(0.8, blueprint.dimensions.y * 0.25 * 0.35)
		belly_z = -blueprint.dimensions.z * 0.25 * 0.05

	var pylon_positions: Array[Vector3] = [
		Vector3(-half_w * 0.40, belly_y, belly_z),
		Vector3(half_w * 0.40, belly_y, belly_z),
		Vector3(-half_w * 0.65, belly_y + 0.1, belly_z - 0.4),
		Vector3(half_w * 0.65, belly_y + 0.1, belly_z - 0.4)
	]

	for i in range(pylon_positions.size()):
		var base_pos: Vector3 = pylon_positions[i]

		# Hardpoint launch rail
		var rail := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = rail_dim
		rail.mesh = box
		var rail_mat := StandardMaterial3D.new()
		if is_wireframe:
			rail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			rail_mat.albedo_color = Color("#00FF58")
		else:
			rail_mat.albedo_color = Color(0.20, 0.22, 0.26)
			rail_mat.metallic = 0.80
			rail_mat.roughness = 0.35
		rail.material_override = rail_mat
		rail.position = base_pos
		attach_root.add_child(rail)

		# If missile is loaded in this pylon slot, instantiate 3D missile model
		if i < missiles_carried and missile_scene != null:
			var m_inst: Node3D = missile_scene.instantiate() as Node3D
			m_inst.name = "MountedMissile_%d" % i
			m_inst.scale = m_scale
			m_inst.position = base_pos + Vector3(0.0, -0.15, 0.0)
			# Point missile forward
			m_inst.rotation_degrees = Vector3(0.0, 180.0, 0.0)

			# Ensure proper visibility for PBR vs Wireframe modes
			for child in m_inst.get_children():
				if child is MeshInstance3D:
					var c_name := child.name.to_lower()
					if c_name.contains("wireframe"):
						child.visible = is_wireframe
					elif c_name.contains("hull"):
						child.visible = not is_wireframe

			attach_root.add_child(m_inst)


static func _attach_cargo_pod(parent_node: Node3D, attach_root: Node3D, cfg: Dictionary, blueprint: ShipBlueprint) -> void:
	var dim_arr: Array = cfg.get("dimensions", [3.4, 0.8, 6.2])
	var pod_dim := Vector3(dim_arr[0], dim_arr[1], dim_arr[2])
	var off_arr: Array = cfg.get("offset", [0.0, -1.0, -0.5])
	var pod_pos := Vector3(off_arr[0], off_arr[1], off_arr[2])

	if blueprint != null and blueprint.dimensions.y > 0.0:
		pod_pos.y = -maxf(0.9, blueprint.dimensions.y * 0.25 * 0.40)
		pod_pos.z = -blueprint.dimensions.z * 0.25 * 0.10

	var is_wireframe: bool = (parent_node is ShipVisual and parent_node.wireframe_mode)

	var pod := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = pod_dim
	pod.mesh = box

	var mat := StandardMaterial3D.new()
	if is_wireframe:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("#00FF58")
	else:
		mat.albedo_color = Color(0.18, 0.20, 0.24)
		mat.metallic = 0.75
		mat.roughness = 0.40
	pod.material_override = mat
	pod.position = pod_pos
	attach_root.add_child(pod)

	# Ventral cargo lock clamps (Detail metal)
	for cz in [-pod_dim.z * 0.35, pod_dim.z * 0.35]:
		var clamp_mesh := MeshInstance3D.new()
		var clamp_box := BoxMesh.new()
		clamp_box.size = Vector3(pod_dim.x + 0.2, 0.2, 0.4)
		clamp_mesh.mesh = clamp_box
		var c_mat := StandardMaterial3D.new()
		if is_wireframe:
			c_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			c_mat.albedo_color = Color("#00FF58")
		else:
			c_mat.albedo_color = Color(0.85, 0.65, 0.10) # Hazard gold clamp
			c_mat.metallic = 0.90
			c_mat.roughness = 0.30
		clamp_mesh.material_override = c_mat
		clamp_mesh.position = pod_pos + Vector3(0.0, -0.1, cz)
		attach_root.add_child(clamp_mesh)


static func _attach_ecm_antenna(parent_node: Node3D, attach_root: Node3D, cfg: Dictionary, blueprint: ShipBlueprint) -> void:
	var h: float = float(cfg.get("height", 1.6))
	var off_arr: Array = cfg.get("offset", [0.0, 1.3, -2.5])
	var fin_pos := Vector3(off_arr[0], off_arr[1], off_arr[2])

	if blueprint != null and blueprint.dimensions.y > 0.0:
		fin_pos.y = maxf(1.1, blueprint.dimensions.y * 0.25 * 0.45)
		fin_pos.z = -blueprint.dimensions.z * 0.25 * 0.15

	var is_wireframe: bool = (parent_node is ShipVisual and parent_node.wireframe_mode)

	# Swept blade antenna fin
	var fin := MeshInstance3D.new()
	var prism := BoxMesh.new()
	prism.size = Vector3(0.08, h, 0.6)
	fin.mesh = prism

	var mat := StandardMaterial3D.new()
	if is_wireframe:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("#00FF58")
	else:
		mat.albedo_color = Color(0.12, 0.14, 0.18)
		mat.metallic = 0.85
		mat.roughness = 0.25
	fin.material_override = mat

	fin.position = fin_pos
	fin.rotation_degrees = Vector3(-20.0, 0.0, 0.0) # Aerodynamic backward sweep
	attach_root.add_child(fin)

	# Active ECM telemetry beacon at tip
	var tip := MeshInstance3D.new()
	var tip_sphere := SphereMesh.new()
	tip_sphere.radius = 0.08
	tip_sphere.height = 0.16
	tip.mesh = tip_sphere

	var tip_mat := StandardMaterial3D.new()
	tip_mat.albedo_color = Color(0.2, 0.9, 1.0)
	tip_mat.emission_enabled = true
	tip_mat.emission = Color(0.2, 0.9, 1.0)
	tip_mat.emission_energy_multiplier = 5.0
	tip.material_override = tip_mat

	tip.position = fin_pos + Vector3(0.0, h * 0.52, -0.2)
	attach_root.add_child(tip)


static func _attach_fuel_scoop(parent_node: Node3D, attach_root: Node3D, cfg: Dictionary, blueprint: ShipBlueprint) -> void:
	var dim_arr: Array = cfg.get("dimensions", [2.6, 0.5, 2.2])
	var cowl_dim := Vector3(dim_arr[0], dim_arr[1], dim_arr[2])
	var off_arr: Array = cfg.get("offset", [0.0, -0.85, 3.2])
	var cowl_pos := Vector3(off_arr[0], off_arr[1], off_arr[2])

	if blueprint != null and blueprint.dimensions.y > 0.0:
		cowl_pos.y = -maxf(0.8, blueprint.dimensions.y * 0.25 * 0.35)
		cowl_pos.z = blueprint.dimensions.z * 0.25 * 0.20

	var is_wireframe: bool = (parent_node is ShipVisual and parent_node.wireframe_mode)

	# Scoop intake cowl housing
	var cowl := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = cowl_dim
	cowl.mesh = box

	var mat := StandardMaterial3D.new()
	if is_wireframe:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("#00FF58")
	else:
		mat.albedo_color = Color(0.22, 0.24, 0.28)
		mat.metallic = 0.80
		mat.roughness = 0.35
	cowl.material_override = mat
	cowl.position = cowl_pos
	attach_root.add_child(cowl)

	# Front magnetic intake grille (glowing intake aperture)
	var grille := MeshInstance3D.new()
	var g_box := BoxMesh.new()
	g_box.size = Vector3(cowl_dim.x * 0.8, cowl_dim.y * 0.6, 0.1)
	grille.mesh = g_box

	var g_mat := StandardMaterial3D.new()
	g_mat.albedo_color = Color(0.1, 0.8, 0.9)
	g_mat.emission_enabled = true
	g_mat.emission = Color(0.1, 0.8, 0.9)
	g_mat.emission_energy_multiplier = 3.0
	grille.material_override = g_mat
	grille.position = cowl_pos + Vector3(0.0, 0.0, -cowl_dim.z * 0.52)
	attach_root.add_child(grille)
