extends Control
## 缴获棋子图标行：前缀圆点表示吃子方，随后逐枚迷你棋子图标（每行 11 枚，最多两行）。

const FontScript := preload("res://scripts/cjk_font.gd")
const RED_G := ["", "帥", "仕", "相", "馬", "車", "炮", "兵"]
const BLK_G := ["", "將", "士", "象", "馬", "車", "砲", "卒"]

var pieces: Array = []
var by_color: Color = Color(0.70, 0.16, 0.12)
var pending: Array = []  # 正在飞行中、暂不显示的槽位索引（hidden 是 CanvasItem 内置名，不可占用）
var _font: Font


func _ready() -> void:
	_font = FontScript.make()


## 第 i 枚棋子的图标中心（本节点局部坐标），与 _draw 布局保持一致。
func slot_center(i: int) -> Vector2:
	return Vector2(38.0 + float(i % 9) * 42.0, 20.0 + float(i / 9) * 46.0)


func _draw() -> void:
	if _font == null:
		return
	draw_circle(Vector2(12.0, 20.0), 6.0, by_color)
	var n := mini(pieces.size(), 18)
	for i in n:
		if pending.has(i):
			continue
		var p: int = pieces[i]
		var cx := 38.0 + float(i % 9) * 42.0
		var cy := 20.0 + float(i / 9) * 46.0
		var is_red: bool = p > 0
		var ring := Color(0.70, 0.16, 0.12) if is_red else Color(0.45, 0.47, 0.54)
		var ink := Color(0.55, 0.10, 0.08) if is_red else Color(0.12, 0.12, 0.16)
		draw_circle(Vector2(cx, cy), 17.0, Color(0.97, 0.93, 0.84))
		draw_circle(Vector2(cx, cy), 17.0, ring, false, 2.5)
		var g: String = (RED_G if is_red else BLK_G)[absi(p)]
		var fs := 20
		var s: Vector2 = _font.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs)
		draw_string(_font, Vector2(cx - s.x * 0.5, cy + fs * 0.36), g,
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, ink)