extends Node2D
## 棋盘绘制与鼠标交互。纯展示层：规则状态全部来自 game（XiangqiGame）。

signal cell_clicked(r: int, c: int)
signal cancel_requested()

const FontScript := preload("res://scripts/cjk_font.gd")

const EMPTY := 0
const COL_PANEL := Color(0.945, 0.835, 0.620)
const COL_LINE := Color(0.330, 0.200, 0.110)
const COL_FRAME := Color(0.450, 0.270, 0.130)
const COL_RED := Color(0.700, 0.150, 0.110)
const COL_BLACK := Color(0.130, 0.130, 0.150)
const COL_FACE := Color(0.985, 0.945, 0.835)
const COL_HINT := Color(0.220, 0.540, 0.280)
const COL_SEL := Color(0.950, 0.720, 0.180)

## 炮位与兵位的角标记：[row, col]
const MARK_POINTS := [
	[2, 1], [2, 7], [7, 1], [7, 7],
	[3, 0], [3, 2], [3, 4], [3, 6], [3, 8],
	[6, 0], [6, 2], [6, 4], [6, 6], [6, 8],
]

@export var spacing: float = 76.0
@export var margin: float = 56.0

var game  # XiangqiGame，由主控制器注入
var sel := Vector2i(-1, -1)          # 选中格 (x=col, y=row)，(-1,-1) 表示无
var hints: Array = []                # 当前选中棋子的合法走法字典数组
var check_cell := Vector2i(-1, -1)   # 被将军的王所在格 (x=col, y=row)
var hover := Vector2i(-1, -1)

var _font: Font
var _anim := {}  # {piece, from:Vector2, to:Vector2, hide:Vector2i, t, dur, cb}


func _ready() -> void:
	_font = FontScript.make()
	queue_redraw()


# ---------------------------------------------------------------- 坐标

func cell_pos(col: int, row: int) -> Vector2:
	return Vector2(margin + col * spacing, margin + row * spacing)


func panel_size() -> Vector2:
	return Vector2(8.0 * spacing + 2.0 * margin, 9.0 * spacing + 2.0 * margin)


func _cell_at(p: Vector2) -> Vector2i:
	var c: float = round((p.x - margin) / spacing)
	var r: float = round((p.y - margin) / spacing)
	if c < 0 or c > 8 or r < 0 or r > 9:
		return Vector2i(-1, -1)
	var d := (p - cell_pos(int(c), int(r))).length()
	if d > spacing * 0.45:
		return Vector2i(-1, -1)
	return Vector2i(int(c), int(r))


# ---------------------------------------------------------------- 输入

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		var cell := _cell_at(to_local(mb.position))
		if cell.x < 0:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			cell_clicked.emit(cell.y, cell.x)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			cancel_requested.emit()
	elif event is InputEventMouseMotion:
		var h := _cell_at(to_local((event as InputEventMouseMotion).position))
		if h != hover:
			hover = h
			queue_redraw()


# ---------------------------------------------------------------- 动画

func play_move_anim(m: Dictionary, cb: Callable) -> void:
	_anim = {
		"piece": m.piece,
		"from": cell_pos(m.fc, m.fr),
		"to": cell_pos(m.tc, m.tr),
		"hide": Vector2i(m.tc, m.tr),
		"t": 0.0,
		"dur": 0.16,
		"cb": cb,
	}
	queue_redraw()


func _process(delta: float) -> void:
	if _anim.is_empty():
		return
	_anim.t += delta
	if _anim.t >= float(_anim.dur):
		var cb: Callable = _anim.cb
		_anim = {}
		queue_redraw()
		if cb.is_valid():
			cb.call()
	else:
		queue_redraw()


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	if game == null:
		return
	var ps := panel_size()
	# 底色与外框
	draw_rect(Rect2(Vector2.ZERO, ps), COL_PANEL)
	draw_rect(Rect2(Vector2.ZERO, ps), COL_FRAME, false, 5.0)
	# 横线
	var lw := 2.0
	for r in 10:
		draw_line(cell_pos(0, r), cell_pos(8, r), COL_LINE, lw)
	# 竖线（兄弟们过河处断开）
	for c in 9:
		if c == 0 or c == 8:
			draw_line(cell_pos(c, 0), cell_pos(c, 9), COL_LINE, lw)
		else:
			draw_line(cell_pos(c, 0), cell_pos(c, 4), COL_LINE, lw)
			draw_line(cell_pos(c, 5), cell_pos(c, 9), COL_LINE, lw)
	# 九宫斜线
	draw_line(cell_pos(3, 0), cell_pos(5, 2), COL_LINE, lw)
	draw_line(cell_pos(5, 0), cell_pos(3, 2), COL_LINE, lw)
	draw_line(cell_pos(3, 7), cell_pos(5, 9), COL_LINE, lw)
	draw_line(cell_pos(5, 7), cell_pos(3, 9), COL_LINE, lw)
	# 楚河汉界
	_draw_glyph("楚 河", cell_pos(2, 4) + Vector2(0, spacing * 0.5), COL_LINE, spacing * 0.5, 0.8)
	_draw_glyph("漢 界", cell_pos(6, 4) + Vector2(0, spacing * 0.5), COL_LINE, spacing * 0.5, 0.8)
	# 炮位 / 兵位标记
	for mk in MARK_POINTS:
		_draw_corner_marks(cell_pos(mk[1], mk[0]), COL_LINE)
	# 最近一步标记
	if not game.history.is_empty():
		var last: Dictionary = game.history[game.history.size() - 1]
		_draw_corner_marks(cell_pos(last.fc, last.fr), COL_SEL)
		_draw_corner_marks(cell_pos(last.tc, last.tr), COL_SEL)
	# 合法点提示
	for h in hints:
		var tp := cell_pos(h.tc, h.tr)
		if game.board[h.tr][h.tc] == EMPTY:
			draw_circle(tp, spacing * 0.13, COL_HINT)
		else:
			draw_circle(tp, spacing * 0.44, COL_HINT, false, 3.0)
	# 悬停提示
	if hover.x >= 0 and (game.board[hover.y][hover.x] != EMPTY or _is_hint_target(hover.x, hover.y)):
		draw_circle(cell_pos(hover.x, hover.y), spacing * 0.47, Color(1, 1, 1, 0.45), false, 2.0)
	# 棋子
	var animating := not _anim.is_empty()
	for r in 10:
		for c in 9:
			var p: int = game.board[r][c]
			if p == EMPTY:
				continue
			if animating and Vector2i(c, r) == _anim.hide:
				continue
			_draw_piece(p, cell_pos(c, r))
	if animating:
		var t := clampf(float(_anim.t) / float(_anim.dur), 0.0, 1.0)
		var ipos: Vector2 = (_anim.from as Vector2).lerp(_anim.to as Vector2, t)
		_draw_piece(int(_anim.piece), ipos)
	# 选中圈
	if sel.x >= 0:
		draw_circle(cell_pos(sel.x, sel.y), spacing * 0.47, COL_SEL, false, 3.5)
	# 将军提示圈
	if check_cell.x >= 0:
		var cc := cell_pos(check_cell.x, check_cell.y)
		draw_circle(cc, spacing * 0.5, Color(0.90, 0.15, 0.10, 0.85), false, 4.0)
		draw_circle(cc, spacing * 0.5, Color(0.90, 0.15, 0.10, 0.15))


func _draw_piece(p: int, center: Vector2) -> void:
	var rad := spacing * 0.42
	var col := COL_RED if p > 0 else COL_BLACK
	draw_circle(center, rad, COL_FACE)
	draw_circle(center, rad, col, false, 3.0)
	draw_circle(center, rad * 0.8, col, false, 1.5)
	_draw_glyph(game.piece_name(p), center, col, spacing * 0.5, 1.0)


func _draw_glyph(text: String, center: Vector2, col: Color, size: float, alpha: float) -> void:
	var fs := int(size)
	var s := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs)
	var c := col
	c.a = alpha
	# draw_string 的 pos 是基线位置：CJK 字形视觉中心约在基线上方 0.36em，
	# 故基线应落在圆心下方 0.36em 处，才能与圆心对齐。
	var pos := Vector2(center.x - s.x * 0.5, center.y + fs * 0.36)
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fs, c)


func _draw_corner_marks(at: Vector2, col: Color) -> void:
	var g := spacing * 0.10
	var l := spacing * 0.16
	var left_bound := margin
	var right_bound := margin + 8.0 * spacing
	for sx in [-1.0, 1.0]:
		if sx < 0.0 and at.x <= left_bound + 1.0:
			continue
		if sx > 0.0 and at.x >= right_bound - 1.0:
			continue
		for sy in [-1.0, 1.0]:
			var p0 := at + Vector2(sx * g, sy * g)
			draw_line(p0, p0 + Vector2(sx * l, 0), col, 1.6)
			draw_line(p0, p0 + Vector2(0, sy * l), col, 1.6)


func _is_hint_target(col: int, row: int) -> bool:
	for h in hints:
		if h.tc == col and h.tr == row:
			return true
	return false