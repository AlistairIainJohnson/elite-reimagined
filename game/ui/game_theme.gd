class_name GameThemeNode
extends Node

## Mutates the global Godot theme in-place to establish a retro-futuristic vector cockpit aesthetic.
## Enforces the Godot 4.7.2 ThemeDB invariant: ThemeDB.set_project_theme() does not exist.

# Classic BBC & Vector HUD Palette
const COLOR_SPACE_BG := Color(0.04, 0.05, 0.08, 0.95)
const COLOR_PANEL_BG := Color(0.06, 0.08, 0.12, 0.92)
const COLOR_VECTOR_GREEN := Color(0.2, 1.0, 0.4, 1.0)
const COLOR_VECTOR_GREEN_DIM := Color(0.12, 0.6, 0.24, 0.8)
const COLOR_AMBER := Color(1.0, 0.72, 0.1, 1.0)
const COLOR_CYAN := Color(0.18, 0.85, 1.0, 1.0)
const COLOR_WHITE := Color(0.95, 0.95, 0.98, 1.0)
const COLOR_DANGER_RED := Color(1.0, 0.22, 0.22, 1.0)

func _ready() -> void:
	apply_theme_overrides()

func apply_theme_overrides() -> void:
	var theme: Theme = ThemeDB.get_project_theme()
	if not theme:
		theme = Theme.new()

	# 1. Base Panel StyleBox
	var panel_box := StyleBoxFlat.new()
	panel_box.bg_color = COLOR_PANEL_BG
	panel_box.border_color = COLOR_VECTOR_GREEN_DIM
	panel_box.border_width_left = 2
	panel_box.border_width_top = 2
	panel_box.border_width_right = 2
	panel_box.border_width_bottom = 2
	panel_box.corner_radius_top_left = 4
	panel_box.corner_radius_top_right = 4
	panel_box.corner_radius_bottom_left = 4
	panel_box.corner_radius_bottom_right = 4
	theme.set_stylebox("panel", "Panel", panel_box)
	theme.set_stylebox("panel", "PanelContainer", panel_box)

	# 2. Button Normal
	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.08, 0.11, 0.16, 0.9)
	btn_normal.border_color = COLOR_VECTOR_GREEN_DIM
	btn_normal.border_width_left = 1
	btn_normal.border_width_top = 1
	btn_normal.border_width_right = 1
	btn_normal.border_width_bottom = 1
	btn_normal.corner_radius_top_left = 3
	btn_normal.corner_radius_top_right = 3
	btn_normal.corner_radius_bottom_left = 3
	btn_normal.corner_radius_bottom_right = 3
	btn_normal.content_margin_left = 8
	btn_normal.content_margin_right = 8
	btn_normal.content_margin_top = 4
	btn_normal.content_margin_bottom = 4
	theme.set_stylebox("normal", "Button", btn_normal)

	# 3. Button Hover
	var btn_hover := btn_normal.duplicate() as StyleBoxFlat
	btn_hover.bg_color = Color(0.12, 0.18, 0.25, 0.95)
	btn_hover.border_color = COLOR_VECTOR_GREEN
	theme.set_stylebox("hover", "Button", btn_hover)

	# 4. Button Pressed
	var btn_pressed := btn_normal.duplicate() as StyleBoxFlat
	btn_pressed.bg_color = Color(0.15, 0.28, 0.2, 0.95)
	btn_pressed.border_color = COLOR_CYAN
	theme.set_stylebox("pressed", "Button", btn_pressed)

	# 5. Button Focus & Disabled
	var btn_disabled := btn_normal.duplicate() as StyleBoxFlat
	btn_disabled.bg_color = Color(0.04, 0.05, 0.07, 0.6)
	btn_disabled.border_color = Color(0.2, 0.25, 0.3, 0.4)
	theme.set_stylebox("disabled", "Button", btn_disabled)

	# Text Colors
	theme.set_color("font_color", "Button", COLOR_WHITE)
	theme.set_color("font_hover_color", "Button", COLOR_CYAN)
	theme.set_color("font_pressed_color", "Button", COLOR_VECTOR_GREEN)
	theme.set_color("font_disabled_color", "Button", Color(0.4, 0.45, 0.5, 0.7))
	theme.set_color("font_color", "Label", COLOR_WHITE)
