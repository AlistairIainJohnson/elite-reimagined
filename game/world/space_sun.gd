class_name SpaceSun
extends Node3D

## 3D High-Luminance Incandescent Sun with Solar Corona & Heat Gradient for Elite Reimagined.
## Enables deep-space solar fuel scooping with Fuel Scoops, and drives the Cabin Temp (CT) gauge.

@export var radius: float = 1600.0
@export var player_target: Node3D = null
@export var cockpit_hud: CockpitHUD = null

var _sun_mesh: MeshInstance3D
var _corona_mesh: MeshInstance3D
var _cfg: Dictionary = {}
var _chime_cooldown: float = 0.0


func _ready() -> void:
	add_to_group("celestial_bodies")
	_cfg = GameData.get_solar_system_config().get("sun", {})
	radius = float(_cfg.get("radius_meters", 1600.0))
	_setup_visuals()


func _setup_visuals() -> void:
	# 1. Main Sun Emissive Sphere
	_sun_mesh = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 32
	sphere.rings = 16
	_sun_mesh.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.95, 0.75)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.40)
	mat.emission_energy_multiplier = 10.0
	_sun_mesh.material_override = mat
	add_child(_sun_mesh)

	# 2. Outer Corona Glow Sphere
	_corona_mesh = MeshInstance3D.new()
	var corona_sphere := SphereMesh.new()
	corona_sphere.radius = radius * 1.35
	corona_sphere.height = radius * 2.7
	corona_sphere.radial_segments = 24
	corona_sphere.rings = 12
	_corona_mesh.mesh = corona_sphere

	var corona_mat := StandardMaterial3D.new()
	corona_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	corona_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	corona_mat.albedo_color = Color(1.0, 0.65, 0.15, 0.28)
	_corona_mesh.material_override = corona_mat
	add_child(_corona_mesh)


func _process(delta: float) -> void:
	rotate_y(0.015 * delta)

	if player_target == null or not is_instance_valid(player_target):
		return

	if _chime_cooldown > 0.0:
		_chime_cooldown -= delta

	var dist: float = global_position.distance_to(player_target.global_position)
	var surf_dist: float = maxf(0.0, dist - radius)

	var heat_start: float = float(_cfg.get("heat_start_distance", 6500.0))
	var crit_dist: float = float(_cfg.get("critical_heat_distance", 2200.0))
	var scoop_min: float = float(_cfg.get("scoop_min_heat", 0.45))
	var scoop_max: float = float(_cfg.get("scoop_max_heat", 0.92))
	var scoop_rate: float = float(_cfg.get("fuel_scoop_rate_ly_per_sec", 0.50))
	var overheat_dmg: float = float(_cfg.get("overheat_damage_per_sec", 28.0))

	# Calculate normalized Cabin Temperature (CT: 0.15 ambient to 1.0 critical)
	var heat: float = 0.15
	if surf_dist <= heat_start:
		var t: float = clampf(1.0 - (surf_dist - crit_dist) / (heat_start - crit_dist), 0.0, 1.0)
		heat = lerpf(0.15, 1.0, t)

	if cockpit_hud != null and is_instance_valid(cockpit_hud):
		cockpit_hud.cabin_temp = heat

	# Fuel Scooping & Thermal Damage Logic
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	var has_scoops: bool = bool(ustate.equipment.get("fuel_scoops", false)) if ustate != null else false

	if heat >= scoop_min and heat <= scoop_max:
		if has_scoops and ustate != null:
			if ustate.fuel_light_years < ustate.max_fuel_light_years:
				ustate.fuel_light_years = minf(ustate.max_fuel_light_years, ustate.fuel_light_years + scoop_rate * delta)
				if cockpit_hud != null:
					cockpit_hud.docking_banner = "SOLAR CORONA SKIMMING: SCOOPING FUEL (%.1f / 7.0 LY)" % ustate.fuel_light_years
					cockpit_hud.docking_banner_color = Color("#40D8FF")
				if _chime_cooldown <= 0.0:
					_chime_cooldown = 1.2
					var md: Node = get_node_or_null("/root/MusicDirector")
					if md and md.has_method("play_sfx"):
						md.play_sfx("docking_chime")
			else:
				if cockpit_hud != null and cockpit_hud.docking_banner.begins_with("SOLAR CORONA"):
					cockpit_hud.docking_banner = "SOLAR CORONA: FUEL TANKS FULL (7.0 LY)"
					cockpit_hud.docking_banner_color = Color("#00FF58")
		else:
			if cockpit_hud != null and not has_scoops:
				cockpit_hud.docking_banner = "CABIN HEATING UP (NO FUEL SCOOPS TO HARVEST PLASMA)"
				cockpit_hud.docking_banner_color = Color("#FFD030")

	elif heat > scoop_max:
		# Critical thermal limit reached!
		if cockpit_hud != null:
			cockpit_hud.docking_banner = "CRITICAL CABIN TEMPERATURE! PULL AWAY FROM SUN!"
			cockpit_hud.docking_banner_color = Color("#FF4040")
		if player_target.has_method("take_damage"):
			player_target.take_damage(overheat_dmg * delta)
