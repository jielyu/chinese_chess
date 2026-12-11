extends RefCounted
## 简单 AI：α-β 剪枝的极大极小搜索 + 子力估值。
## 支持迭代加深与时间预算（budget_ms），难度通过深度与预算调节。
## 棋局对象 duck-typing 依赖 XiangqiGame 的接口：
##   board / turn / legal_moves / sim_apply / sim_undo / RED

const VALUE := {1: 0, 2: 20, 3: 20, 4: 90, 5: 200, 6: 100, 7: 20}
const VAL_ARR := [0, 0, 20, 20, 90, 200, 100, 20]
const MATE := 100000.0


static func piece_value(p: int) -> float:
	return float(VALUE.get(absi(p), 0))


static func evaluate(game) -> float:
	## 红方视角的形势分：越大越利于红方。
	var s := 0.0
	var b: Array = game.board
	for r in 10:
		var row: Array = b[r]
		for c in 9:
			var p: int = row[c]
			if p == 0:
				continue
			var t: int = absi(p)
			var v: float = float(VAL_ARR[t])
			if t == 7:
				# 过河兵价值提升
				if (p > 0 and r <= 4) or (p < 0 and r >= 5):
					v += 16.0
			if t == 4 and c >= 2 and c <= 6 and r >= 2 and r <= 7:
				# 马居中路略优
				v += 4.0
			if p > 0:
				s += v
			else:
				s -= v
	return s


static func best_move(game, depth: int = 2, budget_ms: int = 0) -> Dictionary:
	## 迭代加深：依次搜 1..depth，采用最后一个完整层的结果；
	## budget_ms > 0 时若某层超时则丢弃该层、退回上一层结果（budget_ms = 0 表示不限时）。
	var moves: Array = game.legal_moves(game.turn)
	if moves.is_empty():
		return {}
	_order(moves)
	var maximizing: bool = game.turn == 1  # 红方最大化，黑方最小化（红方视角估值）
	var best: Dictionary = {}
	var t0: int = Time.get_ticks_msec()
	for d in range(1, depth + 1):
		var iter_best: Dictionary = {}
		var iter_score := -INF if maximizing else INF
		var aborted := false
		for m in moves:
			game.sim_apply(m)
			var sc := _search(game, d - 1, -INF, INF) + randf_range(-1.0, 1.0)
			game.sim_undo(m)
			var take: bool = (sc > iter_score) if maximizing else (sc < iter_score)
			if take:
				iter_score = sc
				iter_best = m
			if budget_ms > 0 and Time.get_ticks_msec() - t0 >= budget_ms:
				aborted = true
				break
		if aborted:
			break
		best = iter_best
	if best.is_empty() and not moves.is_empty():
		best = moves[0]
	return best


static func _search(game, depth: int, alpha: float, beta: float) -> float:
	if depth <= 0:
		return evaluate(game)
	var moves: Array = game.legal_moves(game.turn)
	if moves.is_empty():
		# 当前走子方无棋可走：将杀或困毙，均判负
		if game.turn == -1:
			return MATE + depth
		return -(MATE + depth)
	_order(moves)
	if game.turn == 1:
		# 红方（最大化）
		var v := -INF
		for m in moves:
			game.sim_apply(m)
			v = maxf(v, _search(game, depth - 1, alpha, beta))
			game.sim_undo(m)
			alpha = maxf(alpha, v)
			if alpha >= beta:
				break
		return v
	# 黑方（最小化）
	var v2 := INF
	for m in moves:
		game.sim_apply(m)
		v2 = minf(v2, _search(game, depth - 1, alpha, beta))
		game.sim_undo(m)
		beta = minf(beta, v2)
		if beta <= alpha:
			break
	return v2


static func _order(moves: Array) -> void:
	## 吃子走法优先（MVV-LVA 的简化版），提高 α-β 剪枝效率。
	moves.sort_custom(_cmp_capture_value)


static func _cmp_capture_value(a, b) -> bool:
	return piece_value(a["captured"]) > piece_value(b["captured"])