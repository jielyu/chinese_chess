extends Button
## 游戏风格按钮：深木底 + 金边，悬停提亮、按下压暗。

func _ready() -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.24, 0.15, 0.09)
	n.border_color = Color(0.72, 0.55, 0.25)
	n.set_border_width_all(2)
	n.set_corner_radius_all(8)
	n.content_margin_left = 12.0
	n.content_margin_right = 12.0
	n.content_margin_top = 6.0
	n.content_margin_bottom = 6.0
	var hov: StyleBoxFlat = n.duplicate()
	hov.bg_color = Color(0.33, 0.21, 0.12)
	hov.border_color = Color(0.92, 0.74, 0.36)
	var pres: StyleBoxFlat = n.duplicate()
	pres.bg_color = Color(0.15, 0.09, 0.05)
	pres.border_color = Color(0.55, 0.42, 0.20)
	add_theme_stylebox_override("normal", n)
	add_theme_stylebox_override("hover", hov)
	add_theme_stylebox_override("pressed", pres)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	add_theme_color_override("font_color", Color(0.93, 0.85, 0.68))
	add_theme_color_override("font_hover_color", Color(1.00, 0.95, 0.80))
	add_theme_color_override("font_pressed_color", Color(0.80, 0.70, 0.52))