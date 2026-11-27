class_name LongRangeChart
extends Control

## Full galaxy 256-system galactic chart.
## Maps 256x128 coordinate space to screen rectangle with target search/selection.

signal system_selected(system: Dictionary)

var current_system: Dictionary = {}
var target_system: Dictionary = {}
var all_systems: Array = []
var search_filter: String = ""

func setup(current: Dictionary, target: Dictionary, systems: Array) -> void:
	current_system = current
	target_system = target
	all_systems = systems
	queue_redraw()

func set_search_filter(filter_text: String) -> void:
	search_filter = filter_text.strip_edges().to_lower()
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var nearest: Dictionary = find_nearest_system_to_screen(event.position)
		if not nearest.is_empty():
			target_system = nearest
			system_selected.emit(nearest)
			queue_redraw()

func get_chart_rect() -> Rect2:
	var margin: float = 24.0
	var avail_w: float = size.x - margin * 2.0
	var avail_h: float = size.y - margin * 2.0

	# 2:1 aspect ratio (256 units wide by 128 units tall)
	var chart_w: float = avail_w
	var chart_h: float = avail_w * 0.5
	if chart_h > avail_h:
		chart_h = avail_h
		chart_w = avail_h * 2.0

	var origin: Vector2 = Vector2(margin + (avail_w - chart_w) * 0.5, margin + (avail_h - chart_h) * 0.5)
	return Rect2(origin, Vector2(chart_w, chart_h))

func find_nearest_system_to_screen(screen_pos: Vector2) -> Dictionary:
	var rect := get_chart_rect()
	if not rect.has_point(screen_pos):
		return {}

	var best_dist_px: float = 16.0
	var best_sys: Dictionary = {}

	for sys in all_systems:
		var coords: Vector2i = sys.get("coordinates", Vector2i.ZERO)
		var sx: float = rect.position.x + (float(coords.x) / 256.0) * rect.size.x
		var sy: float = rect.position.y + ((float(coords.y) * 0.5) / 128.0) * rect.size.y
		var pos := Vector2(sx, sy)

		var d: float = screen_pos.distance_to(pos)
		if d < best_dist_px:
			best_dist_px = d
			best_sys = sys

	return best_sys

func _draw() -> void:
	var rect := get_chart_rect()

	# 1. Background & Border
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.04, 0.06, 0.95), true)
	draw_rect(rect, Color(0.05, 0.07, 0.1, 0.9), true)
	draw_rect(rect, Color(0.15, 0.6, 0.3, 0.8), false, 2.0)

	# Grid ticks
	for i in range(1, 4):
		var gx: float = rect.position.x + rect.size.x * (i / 4.0)
		var gy: float = rect.position.y + rect.size.y * (i / 4.0)
		draw_line(Vector2(gx, rect.position.y), Vector2(gx, rect.end.y), Color(0.1, 0.25, 0.15, 0.3), 1.0)
		draw_line(Vector2(rect.position.x, gy), Vector2(rect.end.x, gy), Color(0.1, 0.25, 0.15, 0.3), 1.0)

	var cur_name: String = str(current_system.get("name", ""))
	var tgt_name: String = str(target_system.get("name", ""))

	# 2. Draw 256 Systems
	for sys in all_systems:
		var coords: Vector2i = sys.get("coordinates", Vector2i.ZERO)
		var sx: float = rect.position.x + (float(coords.x) / 256.0) * rect.size.x
		var sy: float = rect.position.y + ((float(coords.y) * 0.5) / 128.0) * rect.size.y
		var pos := Vector2(sx, sy)

		var sys_name: String = str(sys.get("name", ""))
		var is_cur: bool = (sys_name == cur_name)
		var is_tgt: bool = (sys_name == tgt_name)
		var matches_search: bool = (search_filter != "" and sys_name.to_lower().begins_with(search_filter))

		var dot_color: Color = Color(0.2, 0.8, 0.3, 0.7)
		var dot_radius: float = 2.0

		if is_tgt:
			dot_color = Color(1.0, 0.75, 0.1)
			dot_radius = 4.0
		elif is_cur:
			dot_color = Color(0.2, 0.9, 1.0)
			dot_radius = 4.0
		elif matches_search:
			dot_color = Color(1.0, 0.3, 0.9)
			dot_radius = 3.5

		draw_circle(pos, dot_radius, dot_color)

		if is_cur:
			draw_arc(pos, 6.0, 0, TAU, 16, Color(0.2, 0.9, 1.0), 1.5)
			draw_string(ThemeDB.fallback_font, pos + Vector2(7, 3), sys_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.2, 0.9, 1.0))

		if is_tgt:
			draw_arc(pos, 8.0, 0, TAU, 16, Color(1.0, 0.75, 0.1), 1.5)
			if not is_cur:
				draw_string(ThemeDB.fallback_font, pos + Vector2(9, 3), sys_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.75, 0.1))

		if matches_search and not is_cur and not is_tgt:
			draw_string(ThemeDB.fallback_font, pos + Vector2(6, 3), sys_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.3, 0.9))
