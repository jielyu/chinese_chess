extends Control
## 单方状态卡：棋子徽章 + 方名。
## 金环 = 轮到该方；红色脉冲环 + 感叹角标 = 被将军；旋转弧 = AI 思考中。

const FontScript := preload("res://scripts/cjk_font.gd")

var side: int = 1
var glyph: String = "帥"
var active: bool = false
var checked: bool = false
var thinking: bool = false
var _t: float = 0.0
var _font: Font


func _ready() -> void:
	_font = FontScript.make()


func _process(delta: float) -> void:
	if checked or thinking:
		_t += delta
		queue_redraw()


func _draw() -> void:
	if _font == null:
		return
	var accent := Color(0.70, 0.16, 0.12) if side == 1 else Color(0.52, 0.55, 0.62)
	var center := Vector2(size.x * 0.5, 52.0)
	var rad := 38.0
	# 徽章底与环
	draw_circle(center, rad, Color(0.97, 0.93, 0.84))
	draw_circle(center, rad, accent, false, 3.0)
	draw_circle(center, rad * 0.78, accent, false, 1.2)
	# 将/帅字
	var fs := 40
	var s: Vector2 = _font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs)
	var ink := Color(0.55, 0.10, 0.08) if side == 1 else Color(0.13, 0.13, 0.17)
	draw_string(_font, Vector2(center.x - s.x * 0.5, center.y + fs * 0.36), glyph,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, ink)
	# 方名
	var nfs := 18
	var nm := "红方" if side == 1 else "黑方"
	var ns: Vector2 = _font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1.0, nfs)
	var nc := Color(0.88, 0.83, 0.72) if active else Color(0.52, 0.49, 0.44)
	draw_string(_font, Vector2(center.x - ns.x * 0.5, 116.0 + nfs * 0.36), nm,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, nfs, nc)
	# 轮到该方：金色双环
	if active:
		draw_circle(center, rad + 6.0, Color(0.95, 0.72, 0.18, 0.95), false, 3.0)
		draw_circle(center, rad + 10.0, Color(0.95, 0.72, 0.18, 0.25), false, 2.0)
	# 被将军：红色脉冲环 + 右上感叹角标
	if checked:
		var pulse := 0.55 + 0.45 * sin(_t * 7.0)
		draw_circle(center, rad + 6.0, Color(0.90, 0.15, 0.10, pulse), false, 4.0)
		var bc := Vector2(size.x - 16.0, 14.0)
		draw_circle(bc, 10.0, Color(0.90, 0.15, 0.10, 0.55 + 0.45 * pulse))
		var bfs := 15
		var bs: Vector2 = _font.get_string_size("!", HORIZONTAL_ALIGNMENT_LEFT, -1.0, bfs)
		draw_string(_font, Vector2(bc.x - bs.x * 0.5, bc.y + bfs * 0.36), "!",
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, bfs, Color(1.0, 0.95, 0.85))
	# AI 思考：旋转弧
	if thinking:
		var a0 := _t * 5.0
		draw_arc(center, rad + 12.0, a0, a0 + 1.6, 12, Color(0.95, 0.72, 0.18, 0.9), 3.0)