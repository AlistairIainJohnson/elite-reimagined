class_name CockpitHUD
extends Control

## Authentic Opaque Cockpit Dashboard, Canopy Frame & 3D Scanner for Elite Reimagined.
## Fulfills Phase 4 Cockpit HUD specifications:
## 1. Ship-Specific Canopy Frame variations loaded externally from GameData.get_cockpit_config(ship_id).
## 2. 100% Opaque Dashboard Console occluding stars & space below the canopy window.
## 3. Beveled canopy window framing struts (trapezoid, armored slit, greenhouse, panoramic, hexagonal).
## 4. 3D Elliptical Wireframe Scanner (SCAN) with altitude stalks.
## 5. Dual-hemisphere Target Space Compass.
## 6. Classic 1984 status bar ladders (Shields, Fuel, Cabin Temp, Laser Temp, Altitude, Speed, Energy Banks).
## 7. Dynamic weapon targeting reticle styles (crosshair, chevron, circle-dot, diamond, brackets).

# Player & Ship identity
var player: Node3D
var ship_id: String = "cobra_mk_3"
var current_view: int = 0 # 0=Front, 1=Rear, 2=Left, 3=Right
var flight_mode_name: String = "ARCADE-SIM"
var speed: float = 0.0
var max_speed: float = 60.0
var forward_shield: float = 1.0
var aft_shield: float = 1.0
var energy_banks: float = 1.0 # 4 banks = 1.0
var fuel_ly: float = 7.0
var laser_temp: float = 0.0
var cabin_temp: float = 0.15
var altitude_m: float = 0.0
var target_pos_world: Vector3 = Vector3(0.0, 40.0, -950.0) # Station or celestial target
var docking_banner: String = ""
var docking_banner_color: Color = Color("#00FF58")
var scanner_contacts: Array[Dictionary] = [] # Array of {"pos": Vector3, "color": Color}
var is_destroyed: bool = false
var damage_flash_alpha: float = 0.0
var energy_bomb_flash_alpha: float = 0.0
var warp_flash_alpha: float = 0.0
var warp_flash_color: Color = Color(0.85, 0.95, 1.0)
var _alert_banner_timer: float = 0.0

# Compass Target & Witchspace Navigation
var is_in_witchspace: bool = false
var compass_target_index: int = 0
var compass_targets: Array[Dictionary] = [
	{"name": "CORIOLIS STATION", "pos": Vector3(0.0, 40.0, -950.0), "id": "station", "tag": "STN"},
	{"name": "PLANET LAVE", "pos": Vector3(-4800.0, 650.0, -5500.0), "id": "planet", "tag": "PLN"},
	{"name": "SYSTEM SUN", "pos": Vector3(0.0, -1200.0, 7800.0), "id": "sun", "tag": "SUN"},
	{"name": "WITCHSPACE BUOY", "pos": Vector3(380.0, 110.0, -650.0), "id": "buoy", "tag": "BUY"}
]

# Indicator Bulbs and Missile Status
var is_in_safe_zone: bool = true
var is_hostile_near: bool = false
var is_ecm_pulsing: bool = false
var missile_count: int = 3
var missile_target_locked: bool = false


# Active Cockpit Geometry (Externalized in data/cockpit_configurations.json)
var canopy_style: String = "trapezoid"
var dashboard_y_pct: float = 0.62
var strut_top_w: float = 45.0
var strut_bot_w: float = 70.0
var has_center_mullion: bool = false
var has_transom_strut: bool = false
var reticle_style: String = "crosshair"

# Active Shipyard Palette Colors
var col_dashboard_bg: Color = Color("#12151C")
var col_dashboard_panel: Color = Color("#171C26")
var col_frame_strut: Color = Color("#1E2430")
var col_bezel: Color = Color("#242838")
var col_bezel_hi: Color = Color("#384560")
var col_hud_primary: Color = Color("#00FF58")
var col_hud_secondary: Color = Color("#FFD030")
var col_scanner: Color = Color("#40D8FF")
var col_alert: Color = Color("#FF4040")
var col_hud_dim: Color = Color(0.18, 0.35, 0.25, 0.7)


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	apply_ship_config(ship_id)


func setup_player(p_player: Node3D) -> void:
	player = p_player
	if player != null:
		if "ship_id" in player and not str(player.get("ship_id")).is_empty():
			ship_id = str(player.get("ship_id"))
			apply_ship_config(ship_id)

		if player.has_signal("view_changed"):
			player.view_changed.connect(_on_view_changed)
		if player.has_signal("mode_changed"):
			player.mode_changed.connect(_on_mode_changed)
		if player.has_signal("speed_changed"):
			player.speed_changed.connect(_on_speed_changed)


func apply_ship_config(p_ship_id: String) -> void:
	ship_id = p_ship_id
	var cfg: Dictionary = GameData.get_cockpit_config(ship_id)
	if cfg.is_empty():
		return

	canopy_style = str(cfg.get("canopy_style", "trapezoid"))
	dashboard_y_pct = float(cfg.get("dashboard_y", 0.62))
	strut_top_w = float(cfg.get("strut_top_w", 45.0))
	strut_bot_w = float(cfg.get("strut_bot_w", 70.0))
	has_center_mullion = bool(cfg.get("has_center_mullion", false))
	has_transom_strut = bool(cfg.get("has_transom_strut", false))
	reticle_style = str(cfg.get("reticle_style", "crosshair"))

	var theme_dict: Dictionary = cfg.get("theme", {})
	if not theme_dict.is_empty():
		col_dashboard_bg = Color(theme_dict.get("dashboard_bg", "#12151C"))
		col_dashboard_panel = Color(theme_dict.get("dashboard_panel", "#171C26"))
		col_frame_strut = Color(theme_dict.get("frame_strut", "#1E2430"))
		col_bezel = Color(theme_dict.get("bezel", "#242838"))
		col_bezel_hi = Color(theme_dict.get("bezel_hi", "#384560"))
		col_hud_primary = Color(theme_dict.get("hud_primary", "#00FF58"))
		col_hud_secondary = Color(theme_dict.get("hud_secondary", "#FFD030"))
		col_scanner = Color(theme_dict.get("scanner_color", "#40D8FF"))
		col_alert = Color(theme_dict.get("hud_alert", "#FF4040"))
		col_hud_dim = Color(col_hud_primary.r * 0.28, col_hud_primary.g * 0.28, col_hud_primary.b * 0.28, 0.7)

	queue_redraw()


func _on_view_changed(view_idx: int) -> void:
	current_view = view_idx
	queue_redraw()


func _on_mode_changed(mode_idx: int) -> void:
	flight_mode_name = "ARCADE-SIM (YAW ON)" if mode_idx == 0 else "CLASSIC 1984 (PITCH/ROLL)"
	queue_redraw()


var _redraw_accum: float = 0.0
var _cached_ustate: UniverseStateNode = null
var _cached_er_cfg: Dictionary = {}


func _on_speed_changed(cur_spd: float, p_max_spd: float) -> void:
	speed = cur_spd
	max_speed = p_max_spd


func trigger_damage_flash() -> void:
	damage_flash_alpha = 0.55
	queue_redraw()


func trigger_energy_bomb_flash() -> void:
	energy_bomb_flash_alpha = 1.0
	queue_redraw()


func trigger_warp_flash(col: Color = Color(0.85, 0.95, 1.0)) -> void:
	warp_flash_alpha = 1.0
	warp_flash_color = col
	queue_redraw()


func show_alert_banner(text: String, color: Color, duration: float = 2.0) -> void:
	docking_banner = text
	docking_banner_color = color
	_alert_banner_timer = maxf(_alert_banner_timer, duration)
	queue_redraw()


func has_active_alert_banner() -> bool:
	return _alert_banner_timer > 0.0


func show_game_over_destruction() -> void:
	is_destroyed = true
	forward_shield = 0.0
	aft_shield = 0.0
	energy_banks = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if _alert_banner_timer > 0.0:
		_alert_banner_timer = maxf(0.0, _alert_banner_timer - delta)
		if _alert_banner_timer <= 0.0:
			docking_banner = ""
	if damage_flash_alpha > 0.0:
		damage_flash_alpha = maxf(0.0, damage_flash_alpha - 2.8 * delta)
	if energy_bomb_flash_alpha > 0.0:
		energy_bomb_flash_alpha = maxf(0.0, energy_bomb_flash_alpha - 1.2 * delta)
	if warp_flash_alpha > 0.0:
		warp_flash_alpha = maxf(0.0, warp_flash_alpha - 1.5 * delta)

	if _cached_ustate == null:
		_cached_ustate = get_node_or_null("/root/UniverseState")
	var ustate: UniverseStateNode = _cached_ustate

	# Canonical BBC Micro Energy Bank -> Shield recharge
	if not is_destroyed:
		if _cached_er_cfg.is_empty():
			_cached_er_cfg = GameData.get_tactical_combat_config().get("energy_recharge", {})
		var er_cfg: Dictionary = _cached_er_cfg
		var base_e: float = float(er_cfg.get("base_energy_per_sec", 0.06))
		var unit_mult: float = float(er_cfg.get("energy_unit_multiplier", 2.0))
		var sh_rate: float = float(er_cfg.get("shield_recharge_per_sec", 0.04))
		var sh_cost_ratio: float = float(er_cfg.get("shield_energy_cost_ratio", 0.65))
		var min_e: float = float(er_cfg.get("min_energy_for_shields", 0.15))

		var has_unit: bool = bool(ustate.equipment.get("energy_unit", false)) if ustate != null else false
		var mult: float = unit_mult if has_unit else 1.0

		energy_banks = minf(1.0, energy_banks + base_e * mult * delta)
		if forward_shield < 1.0 and energy_banks > min_e:
			var d_fwd: float = minf(1.0 - forward_shield, sh_rate * mult * delta)
			var e_cost_fwd: float = d_fwd * sh_cost_ratio
			if energy_banks - e_cost_fwd >= 0.0:
				forward_shield += d_fwd
				energy_banks = maxf(0.0, energy_banks - e_cost_fwd)
		if aft_shield < 1.0 and energy_banks > min_e:
			var d_aft: float = minf(1.0 - aft_shield, sh_rate * mult * delta)
			var e_cost_aft: float = d_aft * sh_cost_ratio
			if energy_banks - e_cost_aft >= 0.0:
				aft_shield += d_aft
				energy_banks = maxf(0.0, energy_banks - e_cost_aft)

	# Update live missile count from universe state
	if ustate != null:
		missile_count = int(ustate.equipment.get("missiles", 0))

	# Update ECM state from player
	if player != null and is_instance_valid(player) and "is_ecm_active" in player:
		is_ecm_pulsing = bool(player.get("is_ecm_active"))

	# Real-time redraw for scanner and compass tracking (throttled to 30 Hz on Web)
	var redraw_interval: float = (1.0 / 30.0) if OS.has_feature("web") else 0.0
	_redraw_accum += delta
	if _redraw_accum >= redraw_interval or damage_flash_alpha > 0.0 or energy_bomb_flash_alpha > 0.0 or warp_flash_alpha > 0.0:
		_redraw_accum = 0.0
		queue_redraw()


func _draw() -> void:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var w: float = vp_size.x
	var h: float = vp_size.y

	# Canopy split line: dashboard_y_pct canopy window (top), remainder opaque console (bottom)
	var dash_y: float = h * dashboard_y_pct

	# 1. CANOPY VIEWPORT OVERLAYS (Framing struts & reticle)
	_draw_canopy_framing(w, h, dash_y)
	_draw_laser_reticle(w, dash_y)

	# Docking Status / Safe Zone Banner
	if not docking_banner.is_empty():
		var font := ThemeDB.fallback_font
		var banner_size := font.get_string_size(docking_banner, HORIZONTAL_ALIGNMENT_CENTER, -1, 14)
		var banner_pos := Vector2((w - banner_size.x) * 0.5, dash_y - 25.0)
		draw_rect(Rect2(banner_pos.x - 12.0, banner_pos.y - 14.0, banner_size.x + 24.0, 22.0), Color(0.05, 0.07, 0.10, 0.85), true)
		draw_rect(Rect2(banner_pos.x - 12.0, banner_pos.y - 14.0, banner_size.x + 24.0, 22.0), docking_banner_color, false, 1.2)
		draw_string(font, banner_pos, docking_banner, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, docking_banner_color)

	# 2. SOLID OPAQUE DASHBOARD CONSOLE (Bottom portion)
	_draw_opaque_dashboard(w, h, dash_y)

	# 3. 3D ELLIPTICAL SCANNER (Center Console)
	var scanner_center := Vector2(w * 0.5, dash_y + (h - dash_y) * 0.52)
	var scanner_radius_x: float = minf(w * 0.17, 180.0)
	var scanner_radius_y: float = scanner_radius_x * 0.40
	_draw_3d_scanner(scanner_center, scanner_radius_x, scanner_radius_y)

	# 4. TARGET SPACE COMPASS (Flanking Scanner Left)
	var compass_center := Vector2(scanner_center.x - scanner_radius_x - 55.0, scanner_center.y)
	_draw_space_compass(compass_center, 26.0)

	# 5. DASHBOARD FLIGHT GAUGES & STATUS METERS
	_draw_dashboard_meters(w, h, dash_y, compass_center.x - 45.0, scanner_center.x + scanner_radius_x + 35.0)

	# 6. INDICATOR BULBS (S / E) & 4-SLOT MISSILE STATUS METER
	_draw_indicator_bulbs_and_missiles(w, h, dash_y, compass_center.x - 45.0)

	# 7. RADAR CONTACT IDENTIFICATION READOUT & LEGEND (Underneath speed, flanking scanner)
	_draw_scanner_contacts_legend(w, h, dash_y)

	# 8. COCKPIT VIEW & FLIGHT READOUTS
	_draw_cockpit_text(w, h, dash_y)

	# 8b. TRUMBLES (Classic C64/Amiga pest infestation peeking along dashboard)
	_draw_trumbles(w, dash_y)

	# 9. DAMAGE FLASH & ENERGY BOMB SCREEN FLASH OVERLAYS
	if damage_flash_alpha > 0.01:
		draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.08, 0.08, damage_flash_alpha * 0.45), true)
	if energy_bomb_flash_alpha > 0.01:
		draw_rect(Rect2(0, 0, w, h), Color(0.85, 0.95, 1.0, energy_bomb_flash_alpha * 0.75), true)
	if warp_flash_alpha > 0.01:
		draw_rect(Rect2(0, 0, w, h), Color(warp_flash_color.r, warp_flash_color.g, warp_flash_color.b, warp_flash_alpha * 0.88), true)

	if is_destroyed:
		var font := ThemeDB.fallback_font
		var box_rect := Rect2(w * 0.18, h * 0.30, w * 0.64, 128.0)
		draw_rect(box_rect, Color(0.06, 0.04, 0.05, 0.96), true)
		draw_rect(box_rect, Color("#FF4040"), false, 2.0)
		draw_string(font, Vector2(w * 0.5, h * 0.30 + 38.0), "COMMANDER KILLED — SHIP DESTROYED", HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color("#FF4040"))
		draw_string(font, Vector2(w * 0.5, h * 0.30 + 70.0), "[R] RELOAD LAST SAVE / RESTART AT LAVE", HORIZONTAL_ALIGNMENT_CENTER, -1, 13, Color("#00FF58"))
		draw_string(font, Vector2(w * 0.5, h * 0.30 + 98.0), "[ESC] RETURN TO TITLE SHELL", HORIZONTAL_ALIGNMENT_CENTER, -1, 12, Color("#C0CAD8"))


## Draws ship-specific canopy framing struts (trapezoid, armored slit, greenhouse, panoramic, hexagonal)
func _draw_canopy_framing(w: float, _h: float, dash_y: float) -> void:
	# Top Header Arch Strut
	var top_h: float = 24.0 if canopy_style != "armored_slit" else 42.0
	draw_rect(Rect2(0, 0, w, top_h), col_frame_strut, true)
	draw_line(Vector2(0, top_h), Vector2(w, top_h), col_bezel, 2.0)

	# Left Canopy A-Pillar
	var left_pillar := PackedVector2Array([
		Vector2(0, 0),
		Vector2(strut_top_w, 0),
		Vector2(strut_bot_w, dash_y),
		Vector2(0, dash_y)
	])
	draw_colored_polygon(left_pillar, col_frame_strut)
	draw_line(Vector2(strut_top_w, 0), Vector2(strut_bot_w, dash_y), col_bezel, 2.5)

	# Right Canopy A-Pillar
	var right_pillar := PackedVector2Array([
		Vector2(w, 0),
		Vector2(w - strut_top_w, 0),
		Vector2(w - strut_bot_w, dash_y),
		Vector2(w, dash_y)
	])
	draw_colored_polygon(right_pillar, col_frame_strut)
	draw_line(Vector2(w - strut_top_w, 0), Vector2(w - strut_bot_w, dash_y), col_bezel, 2.5)

	# Center Vertical Mullion (Viper armored blast spine, Lakon industrial greenhouse)
	if has_center_mullion:
		var mw: float = 18.0 if canopy_style == "armored_slit" else 10.0
		var m_left: float = w * 0.5 - mw * 0.5
		draw_rect(Rect2(m_left, top_h, mw, dash_y - top_h), col_frame_strut, true)
		draw_line(Vector2(m_left, top_h), Vector2(m_left, dash_y), col_bezel, 1.5)
		draw_line(Vector2(m_left + mw, top_h), Vector2(m_left + mw, dash_y), col_bezel, 1.5)

	# Horizontal Upper Transom Strut (Lakon multi-pane industrial greenhouse)
	if has_transom_strut:
		var trans_y: float = top_h + (dash_y - top_h) * 0.45
		draw_line(Vector2(strut_bot_w * 0.7, trans_y), Vector2(w - strut_bot_w * 0.7, trans_y), col_frame_strut, 8.0)
		draw_line(Vector2(strut_bot_w * 0.7, trans_y), Vector2(w - strut_bot_w * 0.7, trans_y), col_bezel, 1.5)

	# Hexagonal Chamfers (Zorgon Peterson luxury)
	if canopy_style == "hexagonal_sleek":
		draw_line(Vector2(strut_bot_w, dash_y - 80.0), Vector2(strut_bot_w + 35.0, dash_y), col_bezel_hi, 2.0)
		draw_line(Vector2(w - strut_bot_w, dash_y - 80.0), Vector2(w - strut_bot_w - 35.0, dash_y), col_bezel_hi, 2.0)


## Returns the 2D screen coordinates of the cockpit crosshair reticle
func get_crosshair_screen_pos() -> Vector2:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size if get_viewport() != null else (size if size.x > 0 else Vector2(1280.0, 720.0))
	var w: float = vp_size.x
	var h: float = vp_size.y
	var dash_y: float = h * dashboard_y_pct
	return Vector2(w * 0.5, dash_y * 0.55)


## Draws the central laser targeting reticle based on the ship reticle style
func _draw_laser_reticle(w: float, dash_y: float) -> void:
	var c := get_crosshair_screen_pos()

	match reticle_style:
		"chevron": # Tactical military inverted chevron + range bars (Viper)
			var ch_pts := PackedVector2Array([
				c + Vector2(-16, 10),
				c + Vector2(0, -6),
				c + Vector2(16, 10)
			])
			draw_polyline(ch_pts, col_hud_primary, 2.4)
			draw_circle(c, 2.5, col_hud_secondary)
			# Flanking range brackets
			draw_line(c + Vector2(-28, -6), c + Vector2(-28, 6), col_hud_primary, 1.6)
			draw_line(c + Vector2(28, -6), c + Vector2(28, 6), col_hud_primary, 1.6)

		"circle_dot": # Fine circular target ring with center pipper (Sidewinder, Cougar)
			draw_arc(c, 16.0, 0, TAU, 32, col_hud_primary, 1.8)
			draw_circle(c, 2.0, col_hud_secondary)
			draw_line(c - Vector2(24, 0), c - Vector2(16, 0), col_hud_primary, 1.5)
			draw_line(c + Vector2(16, 0), c + Vector2(24, 0), col_hud_primary, 1.5)
			draw_line(c - Vector2(0, 24), c - Vector2(0, 16), col_hud_primary, 1.5)
			draw_line(c + Vector2(0, 16), c + Vector2(0, 24), col_hud_primary, 1.5)

		"diamond": # Diamond targeting ring with lead ticks (Fer-de-Lance, Mamba)
			var d_pts := PackedVector2Array([
				c + Vector2(0, -18),
				c + Vector2(18, 0),
				c + Vector2(0, 18),
				c + Vector2(-18, 0),
				c + Vector2(0, -18)
			])
			draw_polyline(d_pts, col_hud_primary, 1.8)
			draw_circle(c, 2.0, col_hud_secondary)

		"brackets": # Heavy industrial targeting box (Lakon Transporter/Asp)
			var b: float = 22.0
			var l: float = 7.0
			draw_line(c + Vector2(-b, -b), c + Vector2(-b + l, -b), col_hud_primary, 2.0)
			draw_line(c + Vector2(-b, -b), c + Vector2(-b, -b + l), col_hud_primary, 2.0)
			draw_line(c + Vector2(b, -b), c + Vector2(b - l, -b), col_hud_primary, 2.0)
			draw_line(c + Vector2(b, -b), c + Vector2(b, -b + l), col_hud_primary, 2.0)
			draw_line(c + Vector2(-b, b), c + Vector2(-b + l, b), col_hud_primary, 2.0)
			draw_line(c + Vector2(-b, b), c + Vector2(-b, b - l), col_hud_primary, 2.0)
			draw_line(c + Vector2(b, b), c + Vector2(b - l, b), col_hud_primary, 2.0)
			draw_line(c + Vector2(b, b), c + Vector2(b, b - l), col_hud_primary, 2.0)
			draw_circle(c, 2.0, col_hud_primary)

		_: # Default "crosshair": Classic 1984 vector crosshairs with corner brackets (Cobra)
			var r_size: float = 18.0
			draw_line(c - Vector2(r_size, 0), c - Vector2(4, 0), col_hud_primary, 1.8)
			draw_line(c + Vector2(4, 0), c + Vector2(r_size, 0), col_hud_primary, 1.8)
			draw_line(c - Vector2(0, r_size), c - Vector2(0, 4), col_hud_primary, 1.8)
			draw_line(c + Vector2(0, 4), c + Vector2(0, r_size), col_hud_primary, 1.8)
			var b_gap: float = 28.0
			var b_len: float = 8.0
			draw_line(c + Vector2(-b_gap, -b_gap), c + Vector2(-b_gap + b_len, -b_gap), col_hud_primary, 1.5)
			draw_line(c + Vector2(-b_gap, -b_gap), c + Vector2(-b_gap, -b_gap + b_len), col_hud_primary, 1.5)
			draw_line(c + Vector2(b_gap, -b_gap), c + Vector2(b_gap - b_len, -b_gap), col_hud_primary, 1.5)
			draw_line(c + Vector2(b_gap, -b_gap), c + Vector2(b_gap, -b_gap + b_len), col_hud_primary, 1.5)
			draw_line(c + Vector2(-b_gap, b_gap), c + Vector2(-b_gap + b_len, b_gap), col_hud_primary, 1.5)
			draw_line(c + Vector2(-b_gap, b_gap), c + Vector2(-b_gap, b_gap - b_len), col_hud_primary, 1.5)
			draw_line(c + Vector2(b_gap, b_gap), c + Vector2(b_gap - b_len, b_gap), col_hud_primary, 1.5)
			draw_line(c + Vector2(b_gap, b_gap), c + Vector2(b_gap, b_gap - b_len), col_hud_primary, 1.5)


## Draws the 100% opaque dashboard console occluding all stars below the window sill
func _draw_opaque_dashboard(w: float, h: float, dash_y: float) -> void:
	# Main Opaque Console Block (Solid, alpha 1.0)
	draw_rect(Rect2(0, dash_y, w, h - dash_y), col_dashboard_bg, true)

	# Multi-tiered Console Instrument Wells
	var panel_margin: float = 16.0
	var panel_rect := Rect2(panel_margin, dash_y + 10.0, w - panel_margin * 2.0, h - dash_y - 18.0)
	draw_rect(panel_rect, col_dashboard_panel, true)

	# Main Window Sill Bevel Edge (Beveled 3D horizon bar)
	draw_line(Vector2(0, dash_y), Vector2(w, dash_y), col_bezel_hi, 3.5)
	draw_line(Vector2(0, dash_y + 4.0), Vector2(w, dash_y + 4.0), col_bezel, 2.0)

	# Left/Right Console Divider Flanges
	draw_line(Vector2(w * 0.28, dash_y + 6.0), Vector2(w * 0.28, h - 8.0), col_bezel, 1.5)
	draw_line(Vector2(w * 0.72, dash_y + 6.0), Vector2(w * 0.72, h - 8.0), col_bezel, 1.5)


## Draws the authentic 1984 3D Elliptical Scanner with altitude stalks
func _draw_3d_scanner(c: Vector2, rx: float, ry: float) -> void:
	# Scanner Bevel Housing Well
	var housing_rect := Rect2(c.x - rx - 16.0, c.y - ry - 22.0, (rx + 16.0) * 2.0, (ry + 22.0) * 2.0)
	draw_rect(housing_rect, Color(0.04, 0.05, 0.08, 1.0), true)
	draw_rect(housing_rect, col_bezel, false, 1.5)

	# Outer Ellipse
	var pts_outer := PackedVector2Array()
	var pts_inner := PackedVector2Array()
	var segments: int = 48
	for i in range(segments + 1):
		var theta: float = float(i) / float(segments) * TAU
		pts_outer.append(c + Vector2(cos(theta) * rx, sin(theta) * ry))
		pts_inner.append(c + Vector2(cos(theta) * (rx * 0.5), sin(theta) * (ry * 0.5)))
	draw_polyline(pts_outer, col_scanner, 1.8)
	draw_polyline(pts_inner, Color(col_scanner.r, col_scanner.g, col_scanner.b, 0.45), 1.0)

	# Scanner Center Crosshairs & Axis Lines
	draw_line(c - Vector2(rx, 0), c + Vector2(rx, 0), Color(col_scanner.r, col_scanner.g, col_scanner.b, 0.40), 1.0)
	draw_line(c - Vector2(0, ry), c + Vector2(0, ry), Color(col_scanner.r, col_scanner.g, col_scanner.b, 0.40), 1.0)

	# Own Ship Center Marker
	var ship_v := PackedVector2Array([
		c + Vector2(0, -6),
		c + Vector2(5, 5),
		c + Vector2(0, 2),
		c + Vector2(-5, 5)
	])
	draw_colored_polygon(ship_v, col_hud_secondary)

	# Projected Space Entities (Stations, Asteroids, Contacts)
	_draw_scanner_contacts(c, rx, ry)


## Projects nearby 3D world entities onto the 3D elliptical scanner with altitude stalks
func _draw_scanner_contacts(c: Vector2, rx: float, ry: float) -> void:
	var max_scan_range: float = 3500.0

	var contacts_to_draw: Array[Dictionary] = []
	if scanner_contacts.size() > 0:
		contacts_to_draw = scanner_contacts
	else:
		contacts_to_draw = [{"pos": target_pos_world, "color": col_scanner}]

	for contact in contacts_to_draw:
		var c_world: Vector3 = contact.get("pos", target_pos_world)
		var c_col: Color = contact.get("color", col_hud_primary)

		var rel_pos: Vector3 = c_world
		if player != null and is_instance_valid(player):
			rel_pos = player.global_transform.basis.inverse() * (c_world - player.global_position)

		# In player coordinates: X is right, Y is up, -Z is forward
		var nx: float = clampf(rel_pos.x / max_scan_range, -1.0, 1.0)
		var nz: float = clampf(-rel_pos.z / max_scan_range, -1.0, 1.0)
		var ny: float = clampf(rel_pos.y / (max_scan_range * 0.5), -1.0, 1.0)

		# Check if within unit scanning circle on ground plane
		if (nx * nx + nz * nz) <= 1.0:
			var ground_pt := c + Vector2(nx * rx, -nz * ry)
			var altitude_px: float = -ny * (ry * 0.9)
			var contact_pt := ground_pt + Vector2(0, altitude_px)

			# Vertical Altitude Stalk
			var stalk_col: Color = c_col
			draw_line(ground_pt, contact_pt, Color(stalk_col.r, stalk_col.g, stalk_col.b, 0.75), 1.4)
			draw_circle(ground_pt, 2.0, Color(col_scanner.r, col_scanner.g, col_scanner.b, 0.6))

			# Contact Blip (Square pip)
			draw_rect(Rect2(contact_pt.x - 3.0, contact_pt.y - 3.0, 6.0, 6.0), stalk_col, true)



## Cycle active compass target between Station, Planet, Sun, and Nav Buoy
func cycle_compass_target() -> void:
	if compass_targets.is_empty():
		return
	compass_target_index = (compass_target_index + 1) % compass_targets.size()
	var cur: Dictionary = compass_targets[compass_target_index]
	target_pos_world = cur.get("pos", Vector3.ZERO)
	docking_banner = "COMPASS LOCKED: %s (%s)" % [cur.get("name", "TARGET"), cur.get("tag", "TGT")]
	docking_banner_color = Color("#40D8FF")
	queue_redraw()


## Draws the classic Target Space Compass (dual-hemisphere station homing)
func _draw_space_compass(c: Vector2, r: float) -> void:
	var font: Font = ThemeDB.fallback_font

	# Compass Housing Well
	draw_circle(c, r + 5.0, Color(0.04, 0.05, 0.08, 1.0))
	draw_circle(c, r, Color(0.07, 0.09, 0.13, 1.0))
	draw_arc(c, r, 0, TAU, 32, col_bezel, 1.8)

	# Crosshairs
	draw_line(c - Vector2(r - 4, 0), c + Vector2(r - 4, 0), Color(col_bezel.r, col_bezel.g, col_bezel.b, 0.5), 1.0)
	draw_line(c - Vector2(0, r - 4), c + Vector2(0, r - 4), Color(col_bezel.r, col_bezel.g, col_bezel.b, 0.5), 1.0)

	# Witchspace Mode: Compass pip spins erratically in red with ??? tag
	if is_in_witchspace:
		var spin_angle: float = fmod(float(Time.get_ticks_msec()) * 0.008, TAU)
		var pip_pos: Vector2 = c + Vector2(cos(spin_angle), sin(spin_angle)) * (r * 0.72)
		draw_circle(pip_pos, 4.5, Color("#FF4040"))
		draw_arc(pip_pos, 6.5, 0, TAU, 12, Color("#FF4040"), 1.2)
		draw_string(font, c + Vector2(-15.0, r + 13.0), "WITCH", HORIZONTAL_ALIGNMENT_CENTER, 30, 9, Color("#FF4040"))
		return

	# Target Tag string below compass (STN, PLN, SUN, BUY)
	var cur_tag: String = "STN"
	if compass_target_index < compass_targets.size():
		cur_tag = str(compass_targets[compass_target_index].get("tag", "STN"))
	draw_string(font, c + Vector2(-15.0, r + 13.0), cur_tag, HORIZONTAL_ALIGNMENT_CENTER, 30, 9, col_bezel_hi)

	# Calculate Target Direction Relative to Player
	var rel_dir: Vector3 = Vector3(0, 0, -1)
	if player != null and is_instance_valid(player):
		var target_vec: Vector3 = target_pos_world - player.global_position
		if target_vec.length_squared() > 1.0:
			rel_dir = player.global_transform.basis.inverse() * target_vec.normalized()

	# Compass Pip: In front (-Z) is solid green/amber dot; Behind (+Z) is hollow ring
	var is_ahead: bool = (rel_dir.z < 0.0)
	var pip_offset := Vector2(rel_dir.x, -rel_dir.y) * (r * 0.75)
	var pip_pos := c + pip_offset

	if is_ahead:
		draw_circle(pip_pos, 4.0, col_hud_primary)
	else:
		draw_circle(pip_pos, 4.0, Color(0.07, 0.09, 0.13, 1.0))
		draw_arc(pip_pos, 4.0, 0, TAU, 16, col_hud_primary, 1.8)


## Draws the classic 1984 flight meters & gauges
func _draw_dashboard_meters(_w: float, _h: float, dash_y: float, left_max_x: float, right_min_x: float) -> void:
	# Left Gauge Column: Forward Shield (FS), Aft Shield (AS), Fuel (FU), Cabin Temp (CT), Laser Temp (LT)
	var left_x: float = left_max_x - 140.0
	var gauge_w: float = 120.0
	var gauge_h: float = 9.0
	var start_y: float = dash_y + 24.0
	var row_spacing: float = 18.0

	_draw_meter_bar("FS", forward_shield, Vector2(left_x, start_y + row_spacing * 0), gauge_w, gauge_h, col_scanner)
	_draw_meter_bar("AS", aft_shield, Vector2(left_x, start_y + row_spacing * 1), gauge_w, gauge_h, col_scanner)
	_draw_meter_bar("FU", fuel_ly / 7.0, Vector2(left_x, start_y + row_spacing * 2), gauge_w, gauge_h, col_hud_secondary)
	_draw_meter_bar("CT", cabin_temp, Vector2(left_x, start_y + row_spacing * 3), gauge_w, gauge_h, col_hud_primary)
	_draw_meter_bar("LT", laser_temp, Vector2(left_x, start_y + row_spacing * 4), gauge_w, gauge_h, col_alert)

	# Right Gauge Column: Altitude (ALT), Speed (SP), Energy Banks (E1..E3)
	var right_x: float = right_min_x + 10.0
	_draw_meter_bar("ALT", altitude_m, Vector2(right_x, start_y + row_spacing * 0), gauge_w, gauge_h, col_scanner)
	_draw_meter_bar("SP", clampf(speed / maxf(max_speed, 1.0), 0.0, 1.0), Vector2(right_x, start_y + row_spacing * 1), gauge_w, gauge_h, col_hud_primary)
	# Live energy banks E1..E3 driven by energy_banks (0.0 to 1.0)
	var e1_val: float = clampf(energy_banks / 0.33, 0.0, 1.0)
	var e2_val: float = clampf((energy_banks - 0.33) / 0.33, 0.0, 1.0)
	var e3_val: float = clampf((energy_banks - 0.66) / 0.34, 0.0, 1.0)
	_draw_meter_bar("E1", e1_val, Vector2(right_x, start_y + row_spacing * 2), gauge_w, gauge_h, col_hud_secondary)
	_draw_meter_bar("E2", e2_val, Vector2(right_x, start_y + row_spacing * 3), gauge_w, gauge_h, col_hud_secondary)
	_draw_meter_bar("E3", e3_val, Vector2(right_x, start_y + row_spacing * 4), gauge_w, gauge_h, col_hud_secondary)


## Draws the authentic 1984 S (Safe Zone) & E (ECM/Hostile) indicator bulbs and 4-slot missile status boxes
func _draw_indicator_bulbs_and_missiles(_w: float, _h: float, dash_y: float, left_max_x: float) -> void:
	var font: Font = ThemeDB.fallback_font
	var left_x: float = left_max_x - 140.0
	var bulb_y: float = dash_y + 128.0

	# 1. S (Safe Zone) Indicator Bulb
	var s_pos := Vector2(left_x + 12.0, bulb_y)
	draw_circle(s_pos, 9.0, Color(0.04, 0.05, 0.08, 1.0))
	draw_arc(s_pos, 9.0, 0, TAU, 16, col_bezel, 1.2)
	var s_col: Color = col_hud_primary if is_in_safe_zone else Color(0.12, 0.18, 0.14)
	draw_circle(s_pos, 6.5, s_col)
	draw_string(font, s_pos + Vector2(-3.5, 3.5), "S", HORIZONTAL_ALIGNMENT_CENTER, -1, 9, Color.BLACK if is_in_safe_zone else Color(0.3, 0.4, 0.3))
	draw_string(font, s_pos + Vector2(-15.0, 16.0), "SAFE", HORIZONTAL_ALIGNMENT_CENTER, 30, 8, col_bezel_hi)

	# 2. E (Hostile / ECM) Indicator Bulb
	var e_pos := Vector2(left_x + 42.0, bulb_y)
	draw_circle(e_pos, 9.0, Color(0.04, 0.05, 0.08, 1.0))
	draw_arc(e_pos, 9.0, 0, TAU, 16, col_bezel, 1.2)
	var e_col: Color = Color(0.18, 0.12, 0.12)
	var e_txt_col: Color = Color(0.4, 0.3, 0.3)
	if is_ecm_pulsing:
		var flash: bool = fmod(Time.get_ticks_msec() / 150.0, 2.0) > 1.0
		e_col = Color("#40D8FF") if flash else Color("#FFD030")
		e_txt_col = Color.BLACK
	elif is_hostile_near:
		e_col = col_alert
		e_txt_col = Color.BLACK
	draw_circle(e_pos, 6.5, e_col)
	draw_string(font, e_pos + Vector2(-3.5, 3.5), "E", HORIZONTAL_ALIGNMENT_CENTER, -1, 9, e_txt_col)
	var e_lbl: String = "ECM" if is_ecm_pulsing else "HOSTILE"
	draw_string(font, e_pos + Vector2(-18.0, 16.0), e_lbl, HORIZONTAL_ALIGNMENT_CENTER, 36, 8, col_bezel_hi)

	# 3. 4-Slot Missile Status Meter
	var m_start_x: float = left_x + 72.0
	var m_y: float = dash_y + 116.0
	draw_string(font, Vector2(m_start_x, m_y - 3.0), "MISSILES", HORIZONTAL_ALIGNMENT_LEFT, 80, 9, col_bezel_hi)

	var slot_w: float = 12.0
	var slot_h: float = 16.0
	var slot_gap: float = 4.0
	for i in range(4):
		var slot_x: float = m_start_x + float(i) * (slot_w + slot_gap)
		var slot_rect := Rect2(slot_x, m_y, slot_w, slot_h)
		draw_rect(slot_rect, Color(0.04, 0.05, 0.08, 1.0), true)
		if i < missile_count:
			var fill_c: Color = col_alert if missile_target_locked else col_hud_primary
			draw_rect(Rect2(slot_x + 1.0, m_y + 1.0, slot_w - 2.0, slot_h - 2.0), fill_c, true)
			draw_rect(slot_rect, fill_c, false, 1.0)
			draw_string(font, Vector2(slot_x, m_y + 12.0), "M", HORIZONTAL_ALIGNMENT_CENTER, int(slot_w), 9, Color.BLACK)
		else:
			draw_rect(slot_rect, col_bezel, false, 1.0)
			draw_string(font, Vector2(slot_x, m_y + 12.0), "-", HORIZONTAL_ALIGNMENT_CENTER, int(slot_w), 9, col_bezel)

	# 4. Cloak (CLK) & ECM Jammer (JAM) status badges
	if player != null and is_instance_valid(player):
		var badge_x: float = m_start_x + 70.0
		if bool(player.get("is_cloaked")):
			draw_rect(Rect2(badge_x, m_y, 32.0, 16.0), Color("#B088FF"), true)
			draw_string(font, Vector2(badge_x, m_y + 12.0), "CLK", HORIZONTAL_ALIGNMENT_CENTER, 32, 9, Color.BLACK)
			badge_x += 36.0
		if player.has_method("is_ecm_jammer_active") and bool(player.call("is_ecm_jammer_active")):
			draw_rect(Rect2(badge_x, m_y, 32.0, 16.0), Color("#40D8FF"), true)
			draw_string(font, Vector2(badge_x, m_y + 12.0), "JAM", HORIZONTAL_ALIGNMENT_CENTER, 32, 9, Color.BLACK)


## Helper to draw an individual labeled segmented status meter bar
func _draw_meter_bar(label_str: String, fill_pct: float, pos: Vector2, w: float, h: float, fill_col: Color) -> void:
	var font: Font = ThemeDB.fallback_font
	draw_string(font, pos + Vector2(-36, h - 1), label_str, HORIZONTAL_ALIGNMENT_RIGHT, 30, 11, col_bezel_hi)

	draw_rect(Rect2(pos.x, pos.y, w, h), Color(0.04, 0.05, 0.08, 1.0), true)
	draw_rect(Rect2(pos.x, pos.y, w, h), col_bezel, false, 1.0)

	var filled_w: float = clampf(fill_pct, 0.0, 1.0) * (w - 2.0)
	if filled_w > 0.0:
		draw_rect(Rect2(pos.x + 1.0, pos.y + 1.0, filled_w, h - 2.0), fill_col, true)


## Draws view labels, missile status, and mode readouts
func _draw_cockpit_text(w: float, h: float, dash_y: float) -> void:
	var font: Font = ThemeDB.fallback_font
	var view_names := ["VIEW: FORWARD [1]", "VIEW: REAR [2]", "VIEW: LEFT [3]", "VIEW: RIGHT [4]"]
	var v_text: String = view_names[clamp(current_view, 0, 3)]

	# View indicator illuminated right above center console
	draw_string(font, Vector2(w * 0.5 - 75.0, dash_y - 12.0), v_text, HORIZONTAL_ALIGNMENT_CENTER, 150, 13, col_hud_primary)

	# Speed readout text positioned above meters
	var spd_text: String = "SPEED: %3.0f m/s" % speed
	draw_string(font, Vector2(w * 0.5 + minf(w * 0.17, 180.0) + 45.0, dash_y + 16.0), spd_text, HORIZONTAL_ALIGNMENT_LEFT, 160, 11, col_hud_primary)

	# Flight mode readout
	draw_string(font, Vector2(25.0, h - 12.0), flight_mode_name, HORIZONTAL_ALIGNMENT_LEFT, 240, 11, col_hud_secondary)


## Draws the radar contact identification readout & icon color legend
## Positioned directly underneath the speed & energy meter section, flanking the radar
func _draw_scanner_contacts_legend(w: float, _h: float, dash_y: float) -> void:
	var font: Font = ThemeDB.fallback_font
	var scanner_center_x: float = w * 0.5
	var scanner_radius_x: float = minf(w * 0.17, 180.0)
	var box_w: float = 236.0
	var box_h: float = 138.0
	var box_x: float = scanner_center_x + scanner_radius_x + 18.0
	var box_y: float = dash_y + 114.0

	# Background and Bezel Housing
	draw_rect(Rect2(box_x, box_y, box_w, box_h), Color(0.04, 0.05, 0.08, 0.95), true)
	draw_rect(Rect2(box_x, box_y, box_w, box_h), col_bezel, false, 1.0)

	# Header Bar
	draw_rect(Rect2(box_x, box_y, box_w, 18.0), Color(0.08, 0.10, 0.15, 1.0), true)
	draw_line(Vector2(box_x, box_y + 18.0), Vector2(box_x + box_w, box_y + 18.0), col_bezel, 1.0)
	draw_string(font, Vector2(box_x + 8.0, box_y + 13.0), "RADAR CONTACTS", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col_hud_primary)

	# Build & Sort Contacts by Distance from Player
	var sorted_contacts: Array[Dictionary] = []
	for c in scanner_contacts:
		var c_world: Vector3 = c.get("pos", target_pos_world)
		var dist: float = 0.0
		if player != null and is_instance_valid(player):
			dist = player.global_position.distance_to(c_world)
		var entry: Dictionary = c.duplicate()
		entry["dist"] = dist
		sorted_contacts.append(entry)

	sorted_contacts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("dist", 0.0)) < float(b.get("dist", 0.0))
	)

	# Draw up to 3 closest contacts
	var row_y: float = box_y + 32.0
	var count: int = 0
	for c in sorted_contacts:
		if count >= 3:
			break
		var c_col: Color = c.get("color", col_hud_primary)
		var dist: float = float(c.get("dist", 0.0))
		var is_known: bool = (dist < 1500.0)
		var raw_name: String = str(c.get("name", "TARGET"))
		var display_name: String = raw_name if is_known else "UNKNOWN CONTACT"

		# Contact Icon (Square pip with matching color)
		draw_rect(Rect2(box_x + 8.0, row_y - 7.0, 7.0, 7.0), c_col, true)

		# Name (High contrast crisp text)
		var name_col: Color = Color("#E0E6ED") if is_known else Color("#828B99")
		draw_string(font, Vector2(box_x + 22.0, row_y), display_name, HORIZONTAL_ALIGNMENT_LEFT, 140, 10, name_col)

		# Distance
		var dist_str: String = "%.1f km" % (dist / 1000.0)
		draw_string(font, Vector2(box_x + box_w - 65.0, row_y), dist_str, HORIZONTAL_ALIGNMENT_RIGHT, 58, 10, col_hud_secondary)

		row_y += 16.0
		count += 1

	if count == 0:
		draw_string(font, Vector2(box_x + 22.0, row_y), "NO CONTACTS IN RANGE", HORIZONTAL_ALIGNMENT_LEFT, 180, 10, Color(0.5, 0.55, 0.6))

	# Legend Divider
	var leg_y: float = box_y + 82.0
	draw_line(Vector2(box_x + 6.0, leg_y), Vector2(box_x + box_w - 6.0, leg_y), Color(col_bezel.r, col_bezel.g, col_bezel.b, 0.4), 1.0)

	# Comprehensive Color Key (High contrast, clearly labeled)
	var l_font_sz: int = 9
	var key_text_col: Color = Color("#C0CAD8")

	# Row 1: Station (Cyan), Police (Green)
	draw_rect(Rect2(box_x + 8.0, leg_y + 8.0, 5.0, 5.0), Color("#40D8FF"), true)
	draw_string(font, Vector2(box_x + 18.0, leg_y + 13.0), "STATION", HORIZONTAL_ALIGNMENT_LEFT, -1, l_font_sz, key_text_col)

	draw_rect(Rect2(box_x + 115.0, leg_y + 8.0, 5.0, 5.0), Color("#00FF58"), true)
	draw_string(font, Vector2(box_x + 125.0, leg_y + 13.0), "POLICE", HORIZONTAL_ALIGNMENT_LEFT, -1, l_font_sz, key_text_col)

	# Row 2: Trader (Yellow), Hunter (Orange)
	draw_rect(Rect2(box_x + 8.0, leg_y + 24.0, 5.0, 5.0), Color("#FFD030"), true)
	draw_string(font, Vector2(box_x + 18.0, leg_y + 29.0), "TRADER", HORIZONTAL_ALIGNMENT_LEFT, -1, l_font_sz, key_text_col)

	draw_rect(Rect2(box_x + 115.0, leg_y + 24.0, 5.0, 5.0), Color("#FF9020"), true)
	draw_string(font, Vector2(box_x + 125.0, leg_y + 29.0), "HUNTER", HORIZONTAL_ALIGNMENT_LEFT, -1, l_font_sz, key_text_col)

	# Row 3: Hostile (Red), Unknown (>1.5km)
	draw_rect(Rect2(box_x + 8.0, leg_y + 40.0, 5.0, 5.0), Color("#FF4040"), true)
	draw_string(font, Vector2(box_x + 18.0, leg_y + 45.0), "HOSTILE", HORIZONTAL_ALIGNMENT_LEFT, -1, l_font_sz, key_text_col)

	draw_rect(Rect2(box_x + 115.0, leg_y + 40.0, 5.0, 5.0), Color(0.5, 0.55, 0.6), false, 1.0)
	draw_string(font, Vector2(box_x + 125.0, leg_y + 45.0), ">1.5km UNKNOWN", HORIZONTAL_ALIGNMENT_LEFT, -1, l_font_sz, key_text_col)


func _draw_trumbles(w: float, dash_y: float) -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate == null or ustate.trumble_count <= 0:
		return
	var t_sec: float = float(Time.get_ticks_msec()) * 0.001
	var count: int = mini(ustate.trumble_count, 16)
	var palette := [Color("#D87A3C"), Color("#E6B86E"), Color("#B55A8E"), Color("#7EB09B"), Color("#C49464")]
	for i in range(count):
		var seed_x: float = fmod(float(i) * 0.6180339 + 0.13, 0.84) + 0.08
		var bob: float = absf(sin(t_sec * (2.2 + float(i % 3) * 0.6) + float(i))) * 8.0
		var sway: float = sin(t_sec * 1.4 + float(i) * 1.9) * 10.0
		var pos := Vector2(w * seed_x + sway, dash_y - 6.0 - bob)
		var r: float = 11.0 + float(i % 3) * 2.0
		var body_col: Color = palette[i % palette.size()]
		draw_circle(pos, r, body_col)
		draw_circle(pos + Vector2(-4.0, -3.0), 2.2, Color.WHITE)
		draw_circle(pos + Vector2(4.0, -3.0), 2.2, Color.WHITE)
		draw_circle(pos + Vector2(-4.0, -3.0), 1.0, Color.BLACK)
		draw_circle(pos + Vector2(4.0, -3.0), 1.0, Color.BLACK)
