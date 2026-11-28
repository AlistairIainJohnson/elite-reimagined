class_name SpacePlanet
extends Node3D

## 3D Procedural Planet with Atmosphere Shell for Elite Reimagined.
## Drives the classic Altitude (ALT) status ladder gauge when in low planetary orbit.

@export var radius: float = 3200.0
@export var player_target: Node3D = null
@export var cockpit_hud: CockpitHUD = null

var _planet_mesh: MeshInstance3D
var _atmo_mesh: MeshInstance3D
var _cfg: Dictionary = {}


func _ready() -> void:
	add_to_group("celestial_bodies")
	_cfg = GameData.get_solar_system_config().get("planet", {})
	radius = float(_cfg.get("radius_meters", 3200.0))
	_setup_visuals()


func _setup_visuals() -> void:
	# 1. Surface Sphere
	_planet_mesh = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 36
	sphere.rings = 18
	_planet_mesh.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(_cfg.get("color_ocean", "#0C2440"))
	mat.roughness = 0.65
	mat.metallic = 0.10
	_planet_mesh.material_override = mat
	add_child(_planet_mesh)

	# 2. Translucent Atmosphere Rim
	var atmo_height: float = float(_cfg.get("atmosphere_height_meters", 450.0))
	_atmo_mesh = MeshInstance3D.new()
	var atmo_sphere := SphereMesh.new()
	atmo_sphere.radius = radius + atmo_height
	atmo_sphere.height = (radius + atmo_height) * 2.0
	atmo_sphere.radial_segments = 32
	atmo_sphere.rings = 16
	_atmo_mesh.mesh = atmo_sphere

	var atmo_mat := StandardMaterial3D.new()
	atmo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	atmo_mat.albedo_color = Color(_cfg.get("color_atmosphere", "#40A8FF"))
	atmo_mat.albedo_color.a = 0.22
	atmo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_atmo_mesh.material_override = atmo_mat
	add_child(_atmo_mesh)


func _process(delta: float) -> void:
	rotate_y(0.008 * delta)

	if player_target == null or not is_instance_valid(player_target):
		return

	var dist: float = global_position.distance_to(player_target.global_position)
	var surf_alt: float = dist - radius
	var atmo_h: float = float(_cfg.get("atmosphere_height_meters", 450.0))

	# Update HUD altitude gauge when within atmospheric vicinity (< 1200m above surface)
	if cockpit_hud != null and is_instance_valid(cockpit_hud):
		if surf_alt <= 1200.0 and surf_alt > 0.0:
			cockpit_hud.altitude_m = clampf(surf_alt / 1200.0, 0.0, 1.0)
		elif surf_alt > 1200.0:
			cockpit_hud.altitude_m = 0.0

	# Planetary collision / crust impact
	if surf_alt <= 15.0:
		if cockpit_hud != null and is_instance_valid(cockpit_hud):
			cockpit_hud.docking_banner = "WARNING: IMPACT WITH PLANETARY CRUST"
			cockpit_hud.docking_banner_color = Color("#FF4040")
		if player_target.has_method("take_damage"):
			player_target.take_damage(180.0)
