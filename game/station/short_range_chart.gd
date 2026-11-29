class_name ShortRangeChart
extends Control

## 2D Vector radar chart plotting systems within 7.0 Light Years hyperspace range.
## Preserves authentic BBC Micro coordinate scaling (Y axis halved).

signal system_selected(system: Dictionary)

var current_system: Dictionary = {}
var target_system: Dictionary = {}
var all_systems: Array = []
var max_fuel_ly: float = 7.0
var current_fuel_ly: float = 7.0

# Chart view scale
const RANGE_LY: float = 8.0  # Show up to 8.0 LY on radar


func _ready() -> void:
	clip_contents = true


func setup(current: Dictionary, target: Dictionary, systems: Array, current_fuel: float) -> void:
	current_system = current
	target_system = target
	all_systems = systems
	current_fuel_ly = current_fuel
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var click_pos: Vector2 = event.position
		var nearest: Dictionary = find_nearest_system_to_screen(click_pos)
		if not nearest.is_empty():
			target_system = nearest
			system_selected.emit(nearest)
			queue_redraw()

func find_nearest_system_to_screen(screen_pos: Vector2) -> Dictionary:
	var center: Vector2 = size * 0.5
	var radius_px: float = minf(center.x, center.y) * 0.88
	var px_per_ly: float = radius_px / RANGE_LY
	var cur_coords: Vector2i = current_system.get("coordinates", Vector2i.ZERO)

	var best_dist_px: float = 24.0  # Click threshold
	var best_sys: Dictionary = {}

	for sys in all_systems:
		var coords: Vector2i = sys.get("coordinates", Vector2i.ZERO)
		var dist_ly: float = GalaxyGenerator.calculate_distance_ly(cur_coords, coords)
		if dist_ly > RANGE_LY:
			continue

		var dx: float = float(coords.x - cur_coords.x)
		var dy: float = float(coords.y - cur_coords.y) * 0.5  # Halved Y axis
		var sys_screen: Vector2 = center + Vector2(dx * 0.4 * px_per_ly, dy * 0.4 * px_per_ly)

		var d: float = screen_pos.distance_to(sys_screen)
		if d < best_dist_px:
			best_dist_px = d
			best_sys = sys

	return best_sys

func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radius_px: float = minf(center.x, center.y) * 0.88
	var px_per_ly: float = radius_px / RANGE_LY

	# 1. Background Grid & Radar Rings
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.04, 0.06, 0.95), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.12, 0.45, 0.2, 0.7), false, 2.0)

	# Crosshairs
	draw_line(Vector2(center.x, 10), Vector2(center.x, size.y - 10), Color(0.1, 0.35, 0.15, 0.5), 1.0)
	draw_line(Vector2(10, center.y), Vector2(size.x - 10, center.y), Color(0.1, 0.35, 0.15, 0.5), 1.0)

	# 3.5 LY inner ring
	draw_arc(center, 3.5 * px_per_ly, 0, TAU, 64, Color(0.15, 0.5, 0.25, 0.4), 1.0)

	# Fuel range ring (based on current remaining fuel)
	var fuel_r: float = current_fuel_ly * px_per_ly
	draw_arc(center, fuel_r, 0, TAU, 64, Color(0.18, 0.85, 1.0, 0.7), 1.5)

	# Max 7.0 LY hyperspace ring
	draw_arc(center, 7.0 * px_per_ly, 0, TAU, 64, Color(0.2, 1.0, 0.4, 0.8), 2.0)

	# Labels for rings
	draw_string(ThemeDB.fallback_font, center + Vector2(6, -fuel_r + 14), "Fuel: %.1f LY" % current_fuel_ly, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.18, 0.85, 1.0, 0.9))
	draw_string(ThemeDB.fallback_font, center + Vector2(6, -(7.0 * px_per_ly) - 4), "7.0 LY Max", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.2, 1.0, 0.4, 0.9))

	var cur_coords: Vector2i = current_system.get("coordinates", Vector2i.ZERO)
	var target_name: String = str(target_system.get("name", ""))

	# 2. Draw Systems
	for sys in all_systems:
		var coords: Vector2i = sys.get("coordinates", Vector2i.ZERO)
		var dist_ly: float = GalaxyGenerator.calculate_distance_ly(cur_coords, coords)
		if dist_ly > RANGE_LY:
			continue

		var dx: float = float(coords.x - cur_coords.x)
		var dy: float = float(coords.y - cur_coords.y) * 0.5
		var sys_screen: Vector2 = center + Vector2(dx * 0.4 * px_per_ly, dy * 0.4 * px_per_ly)

		var name_str: String = str(sys.get("name", ""))
		var is_cur: bool = (name_str == str(current_system.get("name", "")))
		var is_tgt: bool = (name_str == target_name)
		var in_fuel_range: bool = (dist_ly <= current_fuel_ly)

		var dot_color: Color = Color(0.2, 1.0, 0.4)
		if is_tgt:
			dot_color = Color(1.0, 0.75, 0.1)
		elif is_cur:
			dot_color = Color(0.2, 0.9, 1.0)
		elif not in_fuel_range:
			dot_color = Color(0.6, 0.6, 0.65, 0.5)

		# Draw system dot
		draw_circle(sys_screen, 4.0 if (is_tgt or is_cur) else 3.0, dot_color)

		if is_cur:
			draw_arc(sys_screen, 7.0, 0, TAU, 16, Color(0.2, 0.9, 1.0), 1.5)

		if is_tgt:
			draw_arc(sys_screen, 9.0, 0, TAU, 16, Color(1.0, 0.75, 0.1), 2.0)
			# Line from current to target
			draw_dashed_line(center, sys_screen, Color(1.0, 0.75, 0.1, 0.8), 1.5, 4.0)

		# Name label
		var label_text: String = name_str
		if not is_cur:
			label_text += " (%.1f)" % dist_ly
		var label_color: Color = dot_color
		draw_string(ThemeDB.fallback_font, sys_screen + Vector2(6, 4), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, label_color)
