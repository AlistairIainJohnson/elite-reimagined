class_name EquipmentVisualAttacher
extends RefCounted

## Modular Visual Equipment Attachment System for Elite Reimagined.
## Dynamically attaches 3D weapon muzzles, missile racks with live depleting ordnance,
## ventral cargo expansion pods, dorsal ECM blades, and scoop cowls to ship hulls.
## Fully data-driven from data/equipment_visuals.json via GameData.

const ATTACHMENT_ROOT_NAME = "_EquipmentAttachments"

static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _scene_cache: Dictionary = {}


static func _get_cyl_mesh(top_r: float, bot_r: float, h: float) -> CylinderMesh:
	var key := "cyl_%.3f_%.3f_%.3f" % [top_r, bot_r, h]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as CylinderMesh
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_r
	cyl.bottom_radius = bot_r
	cyl.height = h
	cyl.radial_segments = 8
	_mesh_cache[key] = cyl
	return cyl


static func _get_box_mesh(sz: Vector3) -> BoxMesh:
	var key := "box_%.3f_%.3f_%.3f" % [sz.x, sz.y, sz.z]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as BoxMesh
	var box := BoxMesh.new()
	box.size = sz
	_mesh_cache[key] = box
	return box


static func _get_sphere_mesh(r: float, h: float) -> SphereMesh:
	var key := "sph_%.3f_%.3f" % [r, h]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as SphereMesh
	var sph := SphereMesh.new()
	sph.radius = r
	sph.height = h
	_mesh_cache[key] = sph
	return sph


static func _get_pbr_mat(col: Color, metallic: float, roughness: float, is_wireframe: bool) -> StandardMaterial3D:
	if is_wireframe:
		if _mat_cache.has("wire"):
			return _mat_cache["wire"] as StandardMaterial3D
		var wmat := StandardMaterial3D.new()
		wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wmat.albedo_color = Color("#00FF58")
		_mat_cache["wire"] = wmat
		return wmat
	var key := "pbr_%d_%.2f_%.2f" % [col.to_rgba32(), metallic, roughness]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = metallic
	mat.roughness = roughness
	_mat_cache[key] = mat
	return mat


static func _get_emit_mat(col: Color, energy: float) -> StandardMaterial3D:
	var key := "emit_%d_%.2f" % [col.to_rgba32(), energy]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = energy
	_mat_cache[key] = mat
	return mat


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
	var barrel_mesh := _get_cyl_mesh(b_rad * 0.85, b_rad, b_len)
	var barrel_mat := _get_pbr_mat(det_color, 0.85, 0.25, is_wireframe)
	var tip_mesh := _get_cyl_mesh(b_rad * 0.75, b_rad * 0.75, 0.08)
	var tip_mat := _get_emit_mat(emit_color, 4.0)
	var x_spread: float = 0.22 if absf(mount_pos.x) < 0.15 else 0.4
	for x_side in [-x_spread, x_spread]:
		var barrel := MeshInstance3D.new()
		barrel.mesh = barrel_mesh
		barrel.material_override = barrel_mat

		# Rotate cylinder so it points forward along -Z
		barrel.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		barrel.position = mount_pos + Vector3(x_side, 0.0, -b_len * 0.45)
		attach_root.add_child(barrel)

		# Glowing emitter tip disc
		var tip := MeshInstance3D.new()
		tip.mesh = tip_mesh
		tip.material_override = tip_mat

		tip.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		tip.position = mount_pos + Vector3(x_side, 0.0, -b_len * 0.95)
		attach_root.add_child(tip)


static func _find_hull_belly_y(hull_mesh: Mesh, px: float, pz: float) -> Dictionary:
	if hull_mesh == null:
		return {"hit": false, "y": -1.2}
	var faces: PackedVector3Array = hull_mesh.get_faces()
	var ray_orig := Vector3(px, -100.0, pz)
	var ray_dir := Vector3.UP
	var best_y: float = INF
	var found: bool = false
	var i: int = 0
	while i + 2 < faces.size():
		var hit: Variant = Geometry3D.ray_intersects_triangle(ray_orig, ray_dir, faces[i], faces[i + 1], faces[i + 2])
		if hit is Vector3:
			var hy: float = (hit as Vector3).y
			if hy < best_y:
				best_y = hy
				found = true
		i += 3
	return {"hit": found, "y": best_y if found else -1.2}


static func _attach_missiles(parent_node: Node3D, attach_root: Node3D, cfg: Dictionary, missiles_carried: int, blueprint: ShipBlueprint) -> void:
	var glb_path: String = cfg.get("glb_path", "res://assets/ships/missile.glb")
	var scale_arr: Array = cfg.get("scale", [0.18, 0.18, 0.18])
	var m_scale := Vector3(scale_arr[0], scale_arr[1], scale_arr[2])
	var rail_dim_arr: Array = cfg.get("rail_dimensions", [0.12, 0.10, 1.8])
	var rail_dim := Vector3(rail_dim_arr[0], rail_dim_arr[1], rail_dim_arr[2])

	var missile_scene: PackedScene = _scene_cache.get(glb_path, null) as PackedScene
	if missile_scene == null and ResourceLoader.exists(glb_path):
		missile_scene = load(glb_path) as PackedScene
		if missile_scene != null:
			_scene_cache[glb_path] = missile_scene

	var is_wireframe: bool = false
	if parent_node is ShipVisual:
		is_wireframe = parent_node.wireframe_mode

	var hull_mesh: Mesh = null
	var hull_mi: MeshInstance3D = null
	var high_mi := parent_node.get_node_or_null("HullHigh") as MeshInstance3D
	if high_mi == null:
		high_mi = parent_node.find_child("HullHigh", true, false) as MeshInstance3D
	if high_mi != null and high_mi.visible:
		hull_mi = high_mi
	else:
		hull_mi = parent_node.get_node_or_null("Hull") as MeshInstance3D
		if hull_mi == null:
			hull_mi = parent_node.find_child("Hull", true, false) as MeshInstance3D
	if hull_mi != null:
		hull_mesh = hull_mi.mesh

	# Derive pylon placement snugly under the forward-mid hull (-Z is forward) using exact mesh AABB & belly raycasts
	var half_w: float = 8.0
	var belly_y: float = -1.2
	var belly_z: float = -1.0

	if blueprint != null and blueprint.dimensions.x > 0.0:
		half_w = blueprint.dimensions.x * 0.25 * 0.5
		belly_y = -maxf(0.6, blueprint.dimensions.y * 0.25 * 0.28)
		belly_z = -blueprint.dimensions.z * 0.25 * 0.12

	if hull_mesh != null:
		var aabb: AABB = hull_mesh.get_aabb()
		if aabb.size.z > 0.5:
			# Place missile pylons on the forward-mid underside (~34% back from the -Z nose)
			belly_z = aabb.position.z + aabb.size.z * 0.34
		if aabb.size.x > 0.5:
			half_w = aabb.size.x * 0.5

	var raw_offsets: Array[Vector2] = [
		Vector2(-minf(half_w * 0.24, 3.0), belly_z),
		Vector2(minf(half_w * 0.24, 3.0), belly_z),
		Vector2(-minf(half_w * 0.42, 5.2), belly_z + 0.5),
		Vector2(minf(half_w * 0.42, 5.2), belly_z + 0.5),
		Vector2(0.0, belly_z - 0.6),
		Vector2(-minf(half_w * 0.32, 4.0), belly_z + 1.8),
		Vector2(minf(half_w * 0.32, 4.0), belly_z + 1.8)
	]

	var max_slots: int = maxi(missiles_carried, blueprint.missiles if blueprint != null else 4)
	max_slots = clampi(max_slots, 0, raw_offsets.size())

	var pylon_positions: Array[Vector3] = []
	for idx in range(max_slots):
		var off: Vector2 = raw_offsets[idx]
		var px: float = off.x
		var pz: float = off.y
		var py: float = belly_y
		if hull_mesh != null:
			var res: Dictionary = _find_hull_belly_y(hull_mesh, px, pz)
			var attempts: int = 0
			while not bool(res["hit"]) and attempts < 4:
				px *= 0.65
				res = _find_hull_belly_y(hull_mesh, px, pz)
				attempts += 1
			if bool(res["hit"]):
				py = float(res["y"]) - 0.10
		pylon_positions.append(Vector3(px, py, pz))

	var rail_mesh := _get_box_mesh(rail_dim)
	var rail_mat := _get_pbr_mat(Color(0.20, 0.22, 0.26), 0.80, 0.35, is_wireframe)
	for i in range(pylon_positions.size()):
		var base_pos: Vector3 = pylon_positions[i]

		# Hardpoint launch rail
		var rail := MeshInstance3D.new()
		rail.mesh = rail_mesh
		rail.material_override = rail_mat
		rail.position = base_pos
		attach_root.add_child(rail)

		# If missile is loaded in this pylon slot, instantiate 3D missile model
		if i < missiles_carried and missile_scene != null:
			var m_inst: Node3D = missile_scene.instantiate() as Node3D
			m_inst.name = "MountedMissile_%d" % i
			m_inst.scale = m_scale
			m_inst.position = base_pos + Vector3(0.0, -0.14, 0.0)
			# Missile GLB nose already points forward (-Z)
			m_inst.rotation_degrees = Vector3.ZERO

			# Ensure proper visibility for PBR vs Wireframe modes
			for child in m_inst.get_children():
				if child is MeshInstance3D:
					var c_name := child.name.to_lower()
					if c_name.contains("wireframe"):
						child.visible = is_wireframe
					elif c_name.contains("hullhigh") or c_name.contains("hull_high"):
						child.visible = false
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
	pod.mesh = _get_box_mesh(pod_dim)
	pod.material_override = _get_pbr_mat(Color(0.18, 0.20, 0.24), 0.75, 0.40, is_wireframe)
	pod.position = pod_pos
	attach_root.add_child(pod)

	# Ventral cargo lock clamps (Detail metal)
	var clamp_box := _get_box_mesh(Vector3(pod_dim.x + 0.2, 0.2, 0.4))
	var c_mat := _get_pbr_mat(Color(0.85, 0.65, 0.10), 0.90, 0.30, is_wireframe)
	for cz in [-pod_dim.z * 0.35, pod_dim.z * 0.35]:
		var clamp_mesh := MeshInstance3D.new()
		clamp_mesh.mesh = clamp_box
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
	fin.mesh = _get_box_mesh(Vector3(0.08, h, 0.6))
	fin.material_override = _get_pbr_mat(Color(0.12, 0.14, 0.18), 0.85, 0.25, is_wireframe)

	fin.position = fin_pos
	fin.rotation_degrees = Vector3(-20.0, 0.0, 0.0) # Aerodynamic backward sweep
	attach_root.add_child(fin)

	# Active ECM telemetry beacon at tip
	var tip := MeshInstance3D.new()
	tip.mesh = _get_sphere_mesh(0.08, 0.16)
	tip.material_override = _get_emit_mat(Color(0.2, 0.9, 1.0), 5.0)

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
	cowl.mesh = _get_box_mesh(cowl_dim)
	cowl.material_override = _get_pbr_mat(Color(0.22, 0.24, 0.28), 0.80, 0.35, is_wireframe)
	cowl.position = cowl_pos
	attach_root.add_child(cowl)

	# Front magnetic intake grille (glowing intake aperture)
	var grille := MeshInstance3D.new()
	grille.mesh = _get_box_mesh(Vector3(cowl_dim.x * 0.8, cowl_dim.y * 0.6, 0.1))
	grille.material_override = _get_emit_mat(Color(0.1, 0.8, 0.9), 3.0)
	grille.position = cowl_pos + Vector3(0.0, 0.0, -cowl_dim.z * 0.52)
	attach_root.add_child(grille)
