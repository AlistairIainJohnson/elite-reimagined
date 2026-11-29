class_name InflightNavChart
extends CanvasLayer

## Interactive In-Flight Navigation Chart overlay for selecting hyperspace targets
## from the Short-Range or Galactic Charts while undocked.

signal target_system_changed(system: Dictionary)
signal hyperspace_requested()
signal visibility_toggled(is_open: bool)

var active_tab: int = 0
var selected_target: Dictionary = {}

var short_chart: ShortRangeChart
var long_chart: LongRangeChart
var search_input: LineEdit
var header_label: Label
var target_info: RichTextLabel
var btn_short_tab: Button
var btn_long_tab: Button
var btn_jump: Button
var btn_close: Button

var _short_container: Control
var _long_container: VBoxContainer


func _ready() -> void:
	layer = 3
	visible = false
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0.01, 0.02, 0.04, 0.72)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var panel := PanelContainer.new()
	panel.name = "ChartPanel"
	panel.anchor_left = 0.08
	panel.anchor_top = 0.06
	panel.anchor_right = 0.92
	panel.anchor_bottom = 0.86
	panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var style := StyleBoxFlat.new()
	style.bg_color = Color("#0A0E16")
	style.border_color = Color("#2E7EA8")
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	backdrop.add_child(panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	panel.add_child(root_vbox)

	# Top Header Bar
	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 8)
	root_vbox.add_child(top_hbox)

	header_label = Label.new()
	header_label.text = "IN-FLIGHT NAVIGATION CHART"
	header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_label.add_theme_font_size_override("font_size", 16)
	header_label.add_theme_color_override("font_color", Color("#40D8FF"))
	top_hbox.add_child(header_label)

	btn_short_tab = Button.new()
	btn_short_tab.text = "[5] SHORT-RANGE"
	btn_short_tab.pressed.connect(func(): open_chart(0))
	top_hbox.add_child(btn_short_tab)

	btn_long_tab = Button.new()
	btn_long_tab.text = "[6] GALACTIC"
	btn_long_tab.pressed.connect(func(): open_chart(1))
	top_hbox.add_child(btn_long_tab)

	btn_close = Button.new()
	btn_close.text = "[ESC] CLOSE"
	btn_close.pressed.connect(close_chart)
	top_hbox.add_child(btn_close)

	# Body Row
	var body_hbox := HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override("separation", 12)
	root_vbox.add_child(body_hbox)

	# Left Chart Container
	var chart_stack := Control.new()
	chart_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_child(chart_stack)

	_short_container = Control.new()
	_short_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	chart_stack.add_child(_short_container)

	short_chart = ShortRangeChart.new()
	short_chart.set_anchors_preset(Control.PRESET_FULL_RECT)
	short_chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	short_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	short_chart.system_selected.connect(select_system)
	_short_container.add_child(short_chart)

	_long_container = VBoxContainer.new()
	_long_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_long_container.add_theme_constant_override("separation", 6)
	chart_stack.add_child(_long_container)

	search_input = LineEdit.new()
	search_input.placeholder_text = "Search star system by name (Enter to lock)..."
	search_input.text_changed.connect(_on_search_text_changed)
	search_input.text_submitted.connect(_on_search_submitted)
	_long_container.add_child(search_input)

	long_chart = LongRangeChart.new()
	long_chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	long_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	long_chart.system_selected.connect(select_system)
	_long_container.add_child(long_chart)

	# Right Target Data Sidebar
	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size.x = 290.0
	sidebar.add_theme_constant_override("separation", 8)
	body_hbox.add_child(sidebar)

	target_info = RichTextLabel.new()
	target_info.bbcode_enabled = true
	target_info.fit_content = false
	target_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	target_info.add_theme_font_size_override("normal_font_size", 13)
	sidebar.add_child(target_info)

	btn_jump = Button.new()
	btn_jump.text = "ENGAGE HYPERDRIVE [H]"
	btn_jump.pressed.connect(func():
		close_chart()
		hyperspace_requested.emit()
	)
	sidebar.add_child(btn_jump)

	var btn_close_side := Button.new()
	btn_close_side.text = "CLOSE CHART [ESC]"
	btn_close_side.pressed.connect(close_chart)
	sidebar.add_child(btn_close_side)


func is_open() -> bool:
	return visible


func is_search_focused() -> bool:
	return search_input != null and search_input.has_focus()


func open_chart(tab_index: int = 0) -> void:
	active_tab = clampi(tab_index, 0, 1)
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null:
		selected_target = ustate.get_system_by_index(ustate.target_system_index)
	visible = true
	refresh()
	visibility_toggled.emit(true)


func close_chart() -> void:
	if search_input != null and search_input.has_focus():
		search_input.release_focus()
	visible = false
	visibility_toggled.emit(false)


func toggle_chart(tab_index: int = 0) -> void:
	if visible and active_tab == tab_index:
		close_chart()
	else:
		open_chart(tab_index)


func select_system(system: Dictionary) -> void:
	if system.is_empty():
		return
	selected_target = system
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate != null and system.has("index"):
		ustate.target_system_index = int(system.get("index", ustate.current_system_index))
	refresh()
	target_system_changed.emit(system)


func select_by_search_text(query: String) -> bool:
	var q: String = query.strip_edges().to_lower()
	if q.is_empty():
		return false
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate == null:
		return false

	var substring_match: Dictionary = {}
	for sys in ustate.current_galaxy_systems:
		var sys_name: String = str(sys.get("name", "")).to_lower()
		if sys_name.begins_with(q):
			select_system(sys)
			return true
		if substring_match.is_empty() and q in sys_name:
			substring_match = sys

	if not substring_match.is_empty():
		select_system(substring_match)
		return true
	return false


func _on_search_text_changed(text: String) -> void:
	if long_chart != null:
		long_chart.set_search_filter(text)


func _on_search_submitted(text: String) -> void:
	select_by_search_text(text)
	if search_input != null and search_input.has_focus():
		search_input.release_focus()


func refresh() -> void:
	var ustate: UniverseStateNode = get_node_or_null("/root/UniverseState")
	if ustate == null:
		return

	var cur: Dictionary = ustate.get_current_system()
	if selected_target.is_empty():
		selected_target = ustate.get_system_by_index(ustate.target_system_index)
		if selected_target.is_empty():
			selected_target = cur

	if header_label != null:
		header_label.text = "IN-FLIGHT NAVIGATION CHART — GALAXY %d (%s)" % [ustate.current_galaxy, str(cur.get("name", "LAVE")).to_upper()]

	if _short_container != null:
		_short_container.visible = (active_tab == 0)
	if _long_container != null:
		_long_container.visible = (active_tab == 1)

	if btn_short_tab != null:
		btn_short_tab.disabled = (active_tab == 0)
	if btn_long_tab != null:
		btn_long_tab.disabled = (active_tab == 1)

	if short_chart != null:
		short_chart.setup(cur, selected_target, ustate.current_galaxy_systems, ustate.fuel_light_years)
	if long_chart != null:
		long_chart.setup(cur, selected_target, ustate.current_galaxy_systems)

	var cur_coords: Vector2i = cur.get("coordinates", Vector2i.ZERO)
	var tgt_coords: Vector2i = selected_target.get("coordinates", Vector2i.ZERO)
	var dist_ly: float = GalaxyGenerator.calculate_distance_ly(cur_coords, tgt_coords)

	var status_line: String = ""
	var can_jump: bool = false
	if dist_ly <= 0.05:
		status_line = "[color=#40D8FF]CURRENT SYSTEM[/color]"
	elif dist_ly <= ustate.fuel_light_years:
		status_line = "[color=#00FF58]IN RANGE (Fuel %.1f / %.1f LY)[/color]" % [ustate.fuel_light_years, ustate.max_fuel_light_years]
		can_jump = true
	else:
		status_line = "[color=#FF4040]OUT OF RANGE (Fuel %.1f / %.1f LY)[/color]" % [ustate.fuel_light_years, ustate.max_fuel_light_years]

	if btn_jump != null:
		btn_jump.disabled = not can_jump

	if target_info != null:
		var t_text := "[b]%s[/b]\n" % str(selected_target.get("name", "Unknown")).to_upper()
		t_text += "Distance: %.1f LY\n" % dist_ly
		t_text += "Status: %s\n\n" % status_line
		t_text += "Economy: %s\n" % str(selected_target.get("economy", ""))
		t_text += "Government: %s\n" % str(selected_target.get("government", ""))
		t_text += "Tech Level: %d\n" % int(selected_target.get("tech_level_displayed", 1))
		t_text += "Inhabitants: %s\n" % str(selected_target.get("species", ""))
		var soup: String = GoatSoup.generate_description(selected_target)
		if not soup.is_empty():
			t_text += "\n[color=#C8D6E5]%s[/color]\n" % soup
		target_info.text = t_text
