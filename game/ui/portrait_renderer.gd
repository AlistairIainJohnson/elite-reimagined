class_name PortraitRenderer
extends Control

## Procedural stylized Commander & Contact portrait renderer (NES/BBC Master homage).
## Draws deterministic retro-vector/pixel portraits seeded by contact role and system seed.

var portrait_seed: int = 7
var portrait_role: String = "naval" # "naval", "hermit", "trader", "commander"


func configure(p_seed: int, p_role: String = "naval") -> void:
	portrait_seed = p_seed
	portrait_role = p_role
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 2.0 or h <= 2.0:
		return

	# Background & frame
	var bg_col := Color("#0A1220") if portrait_role != "hermit" else Color("#1A1008")
	var frame_col := Color("#00E5FF") if portrait_role == "naval" else (Color("#FFB31A") if portrait_role == "hermit" else Color("#00FF58"))
	draw_rect(Rect2(0, 0, w, h), bg_col, true)
	draw_rect(Rect2(1, 1, w - 2, h - 2), frame_col, false, 1.5)

	var cx: float = w * 0.5
	var cy: float = h * 0.46
	var skin_pal := [Color("#E0B088"), Color("#C68B63"), Color("#8D5524"), Color("#9EC4B8")]
	var suit_pal := [Color("#1E3A5F"), Color("#5C2E2E"), Color("#2E4A36"), Color("#3D2B56")]
	var skin_col: Color = skin_pal[abs(portrait_seed) % skin_pal.size()]
	var suit_col: Color = suit_pal[abs(portrait_seed * 3 + 1) % suit_pal.size()]

	# Shoulders / Uniform
	draw_rect(Rect2(cx - w * 0.30, h * 0.68, w * 0.60, h * 0.30), suit_col, true)
	draw_line(Vector2(cx - w * 0.30, h * 0.68), Vector2(cx + w * 0.30, h * 0.68), frame_col, 1.0)

	# Head
	draw_circle(Vector2(cx, cy), minf(w, h) * 0.22, skin_col)

	# Visor / Eyes
	if portrait_role == "naval":
		draw_rect(Rect2(cx - w * 0.15, cy - 3.0, w * 0.30, 6.0), Color("#00E5FF"), true)
	else:
		draw_circle(Vector2(cx - 5.0, cy - 2.0), 2.0, Color.BLACK)
		draw_circle(Vector2(cx + 5.0, cy - 2.0), 2.0, Color.BLACK)

	# Hair / Helmet crest
	var hair_col := Color("#2B2B38") if (portrait_seed % 2 == 0) else Color("#A06030")
	draw_rect(Rect2(cx - w * 0.19, cy - minf(w, h) * 0.24, w * 0.38, 6.0), hair_col, true)
