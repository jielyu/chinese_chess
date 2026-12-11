class_name XiangqiGame
extends RefCounted
## 中国象棋核心规则：棋盘状态、走法生成、将军 / 杀棋 / 困毙 / 重复判和。
##
## 坐标约定：
##   - board[row][col]，row 0 为黑方底线（棋盘上方），row 9 为红方底线（下方）。
##   - 棋子用整数编码：正数 = 红方，负数 = 黑方；绝对值为兵种：
##       1 将/帅  2 士/仕  3 象/相  4 马  5 车  6 炮  7 兵/卒
##   - moves_from 返回 Array[Vector2i]，其中 x = col，y = row。
##   - 走法字典：{fr, fc, tr, tc, piece, captured}（f=起点 from，t=终点 to）。

const EMPTY := 0
const K := 1   # 将 / 帅
const A := 2   # 士 / 仕
const B := 3   # 象 / 相
const N := 4   # 马
const R := 5   # 车
const C := 6   # 炮
const P := 7   # 兵 / 卒
const RED := 1
const BLACK := -1

const RED_NAMES := {K: "帥", A: "仕", B: "相", N: "馬", R: "車", C: "炮", P: "兵"}
const BLACK_NAMES := {K: "將", A: "士", B: "象", N: "馬", R: "車", C: "砲", P: "卒"}
const CODE_CHARS := {K: "K", A: "A", B: "B", N: "N", R: "R", C: "C", P: "P"}

const HORSE_OFFSETS := [
	Vector2i(2, 1), Vector2i(2, -1), Vector2i(-2, 1), Vector2i(-2, -1),
	Vector2i(1, 2), Vector2i(1, -2), Vector2i(-1, 2), Vector2i(-1, -2),
]
const ORTHO_OFFSETS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIAG_OFFSETS := [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const ELE_OFFSETS := [Vector2i(2, 2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(-2, -2)]

var board: Array = []       # board[row][col]
var turn: int = RED         # 当前走子方
var history: Array = []     # 历史走法（用于悔棋）
var _rep: Dictionary = {}   # 局面重复计数（三次重复判和）
var _kings: Dictionary = {} # side -> Vector2i(x=col, y=row)，随走子增量维护


func _init() -> void:
	reset()


func reset() -> void:
	board.clear()
	for r in 10:
		var row: Array = []
		row.resize(9)
		row.fill(EMPTY)
		board.append(row)
	var back := [R, N, B, A, K, A, B, N, R]
	for c in 9:
		board[0][c] = -back[c]
		board[9][c] = back[c]
	board[2][1] = -C
	board[2][7] = -C
	board[7][1] = C
	board[7][7] = C
	for c in [0, 2, 4, 6, 8]:
		board[3][c] = -P
		board[6][c] = P
	turn = RED
	history.clear()
	_rep.clear()
	_kings = {RED: Vector2i(4, 9), BLACK: Vector2i(4, 0)}


# ---------------------------------------------------------------- 基础查询

func in_board(r: int, c: int) -> bool:
	return r >= 0 and r < 10 and c >= 0 and c < 9


func side_of(p: int) -> int:
	if p > 0:
		return RED
	if p < 0:
		return BLACK
	return EMPTY


func piece_type(p: int) -> int:
	return absi(p)


func piece_name(p: int) -> String:
	var t := absi(p)
	return (RED_NAMES if p > 0 else BLACK_NAMES)[t]


func in_palace(r: int, c: int, sgn: int) -> bool:
	if c < 3 or c > 5:
		return false
	return (r >= 7) if sgn == RED else (r <= 2)


func find_king(side: int) -> Vector2i:
	## 返回 (x=col, y=row)；找不到返回 (-1,-1)。
	## 走子路径经 _kings 增量维护为 O(1)；若棋盘被外部直接修改导致缓存失效，则全盘重扫修复。
	var kp: Vector2i = _kings.get(side, Vector2i(-1, -1))
	if kp.x >= 0:
		var p: int = board[kp.y][kp.x]
		if p != EMPTY and side_of(p) == side and absi(p) == K:
			return kp
	for r in 10:
		for c in 9:
			var q: int = board[r][c]
			if q != EMPTY and side_of(q) == side and absi(q) == K:
				_kings[side] = Vector2i(c, r)
				return Vector2i(c, r)
	_kings[side] = Vector2i(-1, -1)
	return Vector2i(-1, -1)


# ---------------------------------------------------------------- 走法生成（伪合法，不考虑送将）

func moves_from(r: int, c: int) -> Array:
	var p: int = board[r][c]
	var res: Array = []
	if p == EMPTY:
		return res
	var sgn := 1 if p > 0 else -1
	match absi(p):
		K:
			_gen_steps(res, r, c, sgn, ORTHO_OFFSETS, true)
		A:
			_gen_steps(res, r, c, sgn, DIAG_OFFSETS, true)
		B:
			_gen_elephant(res, r, c, sgn)
		N:
			_gen_horse(res, r, c)
		R:
			_gen_ray(res, r, c, sgn, false)
		C:
			_gen_ray(res, r, c, sgn, true)
		P:
			_gen_pawn(res, r, c, sgn)
	return res


func _gen_steps(res: Array, r: int, c: int, sgn: int, offsets: Array, palace_only: bool) -> void:
	for o_raw in offsets:
		var o: Vector2i = o_raw
		var nr: int = r + o.y
		var nc: int = c + o.x
		if not in_board(nr, nc):
			continue
		if palace_only and not in_palace(nr, nc, sgn):
			continue
		var q: int = board[nr][nc]
		if q == EMPTY or side_of(q) != sgn:
			res.append(Vector2i(nc, nr))


func _gen_ray(res: Array, r: int, c: int, sgn: int, is_cannon: bool) -> void:
	## is_cannon=false：车的滑动；true：炮的滑动 + 隔子吃。
	for o_raw in ORTHO_OFFSETS:
		var o: Vector2i = o_raw
		var rr := r
		var cc := c
		var screened := false
		while true:
			rr += o.y
			cc += o.x
			if not in_board(rr, cc):
				break
			var q: int = board[rr][cc]
			if not is_cannon:
				if q == EMPTY:
					res.append(Vector2i(cc, rr))
				else:
					if side_of(q) != sgn:
						res.append(Vector2i(cc, rr))
					break
			else:
				if not screened:
					if q == EMPTY:
						res.append(Vector2i(cc, rr))
					else:
						screened = true
				else:
					if q != EMPTY:
						if side_of(q) != sgn:
							res.append(Vector2i(cc, rr))
						break


func _gen_horse(res: Array, r: int, c: int) -> void:
	var sgn := side_of(board[r][c])
	for o_raw in HORSE_OFFSETS:
		var o: Vector2i = o_raw
		var nr: int = r + o.y
		var nc: int = c + o.x
		if not in_board(nr, nc):
			continue
		# 蹩马腿：检查第一个正交格
		var lr := r
		var lc := c
		if absi(o.y) == 2:
			lr += int(o.y / 2)
		else:
			lc += int(o.x / 2)
		if board[lr][lc] != EMPTY:
			continue
		var q: int = board[nr][nc]
		if q == EMPTY or side_of(q) != sgn:
			res.append(Vector2i(nc, nr))


func _gen_elephant(res: Array, r: int, c: int, sgn: int) -> void:
	for o_raw in ELE_OFFSETS:
		var o: Vector2i = o_raw
		var nr: int = r + o.y
		var nc: int = c + o.x
		if not in_board(nr, nc):
			continue
		# 象不能过河
		if sgn == RED and nr < 5:
			continue
		if sgn == BLACK and nr > 4:
			continue
		# 塞象眼
		var er := r + int(o.y / 2)
		var ec := c + int(o.x / 2)
		if board[er][ec] != EMPTY:
			continue
		var q: int = board[nr][nc]
		if q == EMPTY or side_of(q) != sgn:
			res.append(Vector2i(nc, nr))


func _gen_pawn(res: Array, r: int, c: int, sgn: int) -> void:
	var dir := -1 if sgn == RED else 1
	var fr := r + dir
	if in_board(fr, c):
		var q: int = board[fr][c]
		if q == EMPTY or side_of(q) != sgn:
			res.append(Vector2i(c, fr))
	var crossed := (sgn == RED and r <= 4) or (sgn == BLACK and r >= 5)
	if crossed:
		for dc_raw in [-1, 1]:
			var dc: int = dc_raw
			var nc: int = c + dc
			if not in_board(r, nc):
				continue
			var q2: int = board[r][nc]
			if q2 == EMPTY or side_of(q2) != sgn:
				res.append(Vector2i(nc, r))


# ---------------------------------------------------------------- 攻击判定（用于将军检测）

func is_square_attacked(r: int, c: int, by: int) -> bool:
	## 判断格 (r,c) 是否被 by 方攻击。
	## 说明：将/帅与士永远不会攻击到对方王（九宫限制），象也不可能攻击到对方王
	## （河界限制），因此这里只检查 车/炮/马/兵；敌方将的“照面”在 is_in_check 单独处理。
	for o_raw in ORTHO_OFFSETS:
		var o: Vector2i = o_raw
		var rr := r
		var cc := c
		var seen := 0
		while true:
			rr += o.y
			cc += o.x
			if not in_board(rr, cc):
				break
			var q: int = board[rr][cc]
			if q == EMPTY:
				continue
			seen += 1
			if seen == 1:
				if absi(q) == R and side_of(q) == by:
					return true
			else:
				if absi(q) == C and side_of(q) == by:
					return true
				break
	for o_raw in HORSE_OFFSETS:
		var o: Vector2i = o_raw
		var nr: int = r + o.y
		var nc: int = c + o.x
		if not in_board(nr, nc):
			continue
		var qh: int = board[nr][nc]
		if qh == EMPTY or absi(qh) != N or side_of(qh) != by:
			continue
		# 马腿位于 (nr,nc) 与 (r,c) 之间的正交格
		var lr := nr
		var lc := nc
		if absi(o.y) == 2:
			lr += int((r - nr) / 2)
		else:
			lc += int((c - nc) / 2)
		if board[lr][lc] == EMPTY:
			return true
	# 兵：红兵向上攻击（位于 r+1 行），黑兵向下攻击（位于 r-1 行）
	var pd := 1 if by == RED else -1
	var pr := r + pd
	if in_board(pr, c):
		var qp: int = board[pr][c]
		if qp != EMPTY and absi(qp) == P and side_of(qp) == by:
			return true
	for dc_raw in [-1, 1]:
		var dc: int = dc_raw
		var nc2: int = c + dc
		if not in_board(r, nc2):
			continue
		var q2: int = board[r][nc2]
		if q2 != EMPTY and absi(q2) == P and side_of(q2) == by:
			# 只有已过河的兵才能横着攻击
			if (by == RED and r <= 4) or (by == BLACK and r >= 5):
				return true
	return false


func is_in_check(side: int) -> bool:
	var kp := find_king(side)
	if kp.x < 0:
		return true
	if is_square_attacked(kp.y, kp.x, -side):
		return true
	# 白脸将：双方将帅同列且中间无子，视为被攻击
	var okp := find_king(-side)
	if okp.x >= 0 and okp.x == kp.x:
		var lo := mini(kp.y, okp.y) + 1
		var hi := maxi(kp.y, okp.y)
		for rr in range(lo, hi):
			if board[rr][kp.x] != EMPTY:
				return false
		return true
	return false


# ---------------------------------------------------------------- 合法走法

func legal_moves(side: int) -> Array:
	var res: Array = []
	for r in 10:
		for c in 9:
			var p: int = board[r][c]
			if p == EMPTY or side_of(p) != side:
				continue
			for t in moves_from(r, c):
				var m := _try_move(r, c, t.y, t.x)
				if not m.is_empty():
					res.append(m)
	return res


func legal_moves_from(r: int, c: int) -> Array:
	var res: Array = []
	var p: int = board[r][c]
	if p == EMPTY or side_of(p) != turn:
		return res
	for t in moves_from(r, c):
		var m := _try_move(r, c, t.y, t.x)
		if not m.is_empty():
			res.append(m)
	return res


func _try_move(fr: int, fc: int, tr: int, tc: int) -> Dictionary:
	var p: int = board[fr][fc]
	var tgt: int = board[tr][tc]
	if tgt != EMPTY and absi(tgt) == K:
		return {}  # 不允许“吃王”，胜负通过将杀/困毙判定
	var m := {"fr": fr, "fc": fc, "tr": tr, "tc": tc, "piece": p, "captured": tgt}
	_board_apply(m)
	var bad := is_in_check(side_of(p))
	_board_undo(m)
	return {} if bad else m


# ---------------------------------------------------------------- 执行 / 悔棋

func _board_apply(m: Dictionary) -> void:
	## 纯棋盘执行（不碰 history / 重复计数），并维护王缓存。
	board[m.fr][m.fc] = EMPTY
	board[m.tr][m.tc] = m.piece
	if absi(m.piece) == K:
		_kings[side_of(m.piece)] = Vector2i(m.tc, m.tr)
	turn = -turn


func _board_undo(m: Dictionary) -> void:
	turn = -turn
	board[m.tr][m.tc] = m.captured
	board[m.fr][m.fc] = m.piece
	if absi(m.piece) == K:
		_kings[side_of(m.piece)] = Vector2i(m.fc, m.fr)


func _apply_raw(m: Dictionary) -> void:
	## 正式走子：棋盘 + history 记录（重复计数由 apply_move 另管）。
	_board_apply(m)
	history.append(m)


func _undo_raw() -> void:
	if history.is_empty():
		return
	_board_undo(history.pop_back())


func sim_apply(m: Dictionary) -> void:
	## 供 AI 搜索使用：只改棋盘与行棋方，不写 history / 重复计数。
	_board_apply(m)


func sim_undo(m: Dictionary) -> void:
	_board_undo(m)


func apply_move(m: Dictionary) -> void:
	_apply_raw(m)
	var key := _position_key()
	_rep[key] = _rep.get(key, 0) + 1


func undo_move() -> void:
	if history.is_empty():
		return
	var key := _position_key()  # 即将离开的那一刻（棋盘+行棋方）
	_undo_raw()
	if _rep.get(key, 0) > 0:
		_rep[key] = _rep.get(key, 0) - 1


func _position_key() -> String:
	var s := ""
	for r in 10:
		var line := ""
		for c in 9:
			line += "." if board[r][c] == EMPTY else str(board[r][c])
		s += line + "|"
	return s + str(turn)


# ---------------------------------------------------------------- 终局判定

func draw_by_repetition() -> bool:
	for v in _rep.values():
		if v >= 3:
			return true
	return false


func is_over() -> bool:
	if draw_by_repetition():
		return true
	return legal_moves(turn).is_empty()


func winner() -> int:
	## 当前走子方无棋可走则判负，返回对方。
	return -turn


# ---------------------------------------------------------------- 调试输出

func board_ascii() -> String:
	var lines := PackedStringArray()
	for r in 10:
		var line := ""
		for c in 9:
			var p: int = board[r][c]
			if p == EMPTY:
				line += " ."
			else:
				var ch: String = CODE_CHARS[absi(p)]
				line += " " + (ch if p > 0 else ch.to_lower())
		lines.append(line)
	return "\n".join(lines)