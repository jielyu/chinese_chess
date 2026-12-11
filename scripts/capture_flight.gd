extends Control
## 吃子飞行动画：被吃棋子从棋盘原格沿弧线飞到右侧缴获行槽位，落地发出 landed。

const FontScript := preload("res://scripts/cjk_font.gd")
const RED_G := ["", "帥", "仕", "相", "馬", "車", "炮", "兵"]
const BLK_G := ["", "將", "士", "象", "馬", "車", "砲", "卒"]

signal landed

var piece: int = 0
var from: Vector2 = Vector2.ZERO
var to: Vector2 = Vector2.ZERO
var duration: float = 0.55

var _t: float = 0.0
var _font: Font


func _ready() -> void:
	_font = FontScript.make()
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	if _t >= duration:
		landed.emit()
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _font == null or piece == 0:
		return
	var e: float = clampf(_t / duration, 0.0, 1.0)
	var b: float = e * e * (3.0 - 2.0 * e)  # smoothstep 缓动
	var mid: Vector2 = (from + to) * 0.5 + Vector2(0.0, -140.0)
	var p: Vector2 = from.lerp(mid, b).lerp(mid.lerp(to, b), b)
	var r: float = lerpf(26.0, 17.0, b)
	var is_red: bool = piece > 0
	var ring := Color(0.70, 0.16, 0.12) if is_red else Color(0.45, 0.47, 0.54)
	var ink := Color(0.55, 0.10, 0.08) if is_red else Color(0.12, 0.12, 0.16)
	# 飞行尾迹残影
	draw_circle(p, r + 4.0, Color(ring.r, ring.g, ring.b, 0.18))
	draw_circle(p, r, Color(0.97, 0.93, 0.84))
	draw_circle(p, r, ring, false, 2.5)
	var g: String = (BLK_G if piece < 0 else RED_G)[absi(piece)]
	var fs: int = int(r * 1.18)
	var s: Vector2 = _font.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs)
	draw_string(_font, Vector2(p.x - s.x * 0.5, p.y + fs * 0.36), g,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, ink)