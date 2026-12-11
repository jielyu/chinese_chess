extends SceneTree
## 中国象棋规则无头测试：godot --headless --path . --script res://tests/run_tests.gd

const LogicScript := preload("res://scripts/game_logic.gd")
const AIScript := preload("res://scripts/ai.gd")

var pass_count := 0
var fail_count := 0


func _init() -> void:
	_t_initial_setup()
	_t_piece_movement()
	_t_horse_leg()
	_t_elephant_rules()
	_t_advisor_and_king()
	_t_pawn_rules()
	_t_cannon_rules()
	_t_flying_general()
	_t_king_capture_blocked()
	_t_checkmate()
	_t_stalemate()
	_t_playout_undo()
	_t_repetition_draw()
	_t_ai()
	print("")
	print("======== 测试结果：%d 通过 / %d 失败 ========" % [pass_count, fail_count])
	quit(1 if fail_count > 0 else 0)


func check(name: String, cond: bool) -> void:
	if cond:
		pass_count += 1
		print("  [PASS] %s" % name)
	else:
		fail_count += 1
		print("  [FAIL] %s" % name)


## 用 {Vector2i(col,row): piece} 快速摆盘；side 为行棋方
func _setup(entries: Dictionary, side: int = 1):
	var g = LogicScript.new()
	for r in 10:
		for c in 9:
			g.board[r][c] = 0
	for key in entries:
		var v: Vector2i = key
		g.board[v.y][v.x] = entries[key]
	g.turn = side
	g.history.clear()
	g._rep.clear()
	return g


# ---------------------------------------------------------------- 测试组

func _t_initial_setup() -> void:
	print("[初始摆盘]")
	var g = LogicScript.new()
	var n := 0
	for r in 10:
		for c in 9:
			if g.board[r][c] != 0:
				n += 1
	check("棋子总数 32", n == 32)
	check("黑车在角 (0,0)", g.board[0][0] == -5)
	check("黑马 (0,1)", g.board[0][1] == -4)
	check("红帅居中 (9,4)", g.board[9][4] == 1)
	check("红炮位置 (7,1)(7,7)", g.board[7][1] == 6 and g.board[7][7] == 6)
	check("黑炮位置 (2,1)(2,7)", g.board[2][1] == -6 and g.board[2][7] == -6)
	check("红兵线 (6,*)", g.board[6][0] == 7 and g.board[6][4] == 7 and g.board[6][8] == 7)
	check("黑卒线 (3,*)", g.board[3][0] == -7 and g.board[3][8] == -7)
	check("先手为红", g.turn == 1)


func _t_piece_movement() -> void:
	print("[初始局面各子走法数]")
	var g = LogicScript.new()
	check("红车 (9,0) 有 2 步", g.moves_from(9, 0).size() == 2)
	check("红马 (9,1) 有 2 步", g.moves_from(9, 1).size() == 2)
	check("红相 (9,2) 有 2 步", g.moves_from(9, 2).size() == 2)
	check("红仕 (9,3) 有 1 步", g.moves_from(9, 3).size() == 1)
	check("红帅 (9,4) 可前进 1 步", g.moves_from(9, 4).size() == 1)
	check("红兵 (6,0) 有 1 步", g.moves_from(6, 0).size() == 1)
	check("红炮 (7,1) 有 12 步", g.moves_from(7, 1).size() == 12)
	check("黑车 (0,8) 有 2 步", g.moves_from(0, 8).size() == 2)
	check("黑炮 (2,7) 有 12 步", g.moves_from(2, 7).size() == 12)


func _t_horse_leg() -> void:
	print("[马] 蹩马腿")
	var g = _setup({Vector2i(5, 5): 4})  # 红马位于 (row5,col5)
	check("空旷时马有 8 步", g.moves_from(5, 5).size() == 8)
	g.board[4][5] = 7  # 正上方 (row4,col5) 塞腿 → 挡 (3,4)(3,6) 两个方向
	check("塞正上方腿后剩 6 步", g.moves_from(5, 5).size() == 6)
	g.board[4][5] = 0
	g.board[4][4] = -7  # 斜前方的子不是马腿，不影响
	check("斜前方棋子不影响马腿", g.moves_from(5, 5).size() == 8)


func _t_elephant_rules() -> void:
	print("[象/相] 塞象眼与河界")
	var g = _setup({Vector2i(4, 5): 3})  # 红相 (row5,col4)
	check("骑河相不能过河，剩 2 步", g.moves_from(5, 4).size() == 2)
	g.board[6][3] = 7  # 塞 (row6,col3) 象眼 → 挡 (7,2)
	check("塞象眼后剩 1 步", g.moves_from(5, 4).size() == 1)
	var g2 = _setup({Vector2i(4, 4): -3})  # 黑象 (row4,col4) 在河界线上
	check("黑象不能过河，只能退回本侧 2 步", g2.moves_from(4, 4).size() == 2)


func _t_advisor_and_king() -> void:
	print("[士/将] 九宫限制")
	var g = _setup({Vector2i(4, 1): -2})  # 黑士 (row1,col4) 九宫中心
	check("黑士有 4 步", g.moves_from(1, 4).size() == 4)
	g = _setup({Vector2i(3, 7): 1})  # 红帅 (row7,col3) 九宫左角
	check("红帅在宫角有 2 步", g.moves_from(7, 3).size() == 2)
	g = _setup({Vector2i(4, 9): 1})  # 红帅 (row9,col4) 底线中央
	check("红帅底线中央有 3 步", g.moves_from(9, 4).size() == 3)


func _t_pawn_rules() -> void:
	print("[兵/卒] 过河前后")
	var g = _setup({Vector2i(4, 5): 7})  # 红兵 (row5,col4) 未过河
	check("未过河兵只有 1 步（前进）", g.moves_from(5, 4).size() == 1)
	g = _setup({Vector2i(4, 4): 7})  # 红兵 (row4,col4) 已过河
	check("过河兵有 3 步（前进+左右）", g.moves_from(4, 4).size() == 3)
	g = _setup({Vector2i(4, 5): -7})  # 黑卒 (row5,col4) 已过河
	check("过河黑卒有 3 步", g.moves_from(5, 4).size() == 3)
	g = _setup({Vector2i(4, 4): -7})  # 黑卒 (row4,col4) 未过河
	check("未过河黑卒只有 1 步", g.moves_from(4, 4).size() == 1)
	# 兵永远不能后退
	g = _setup({Vector2i(4, 5): 7})
	var can_back := false
	for m in g.moves_from(5, 4):
		if m.y > 5:
			can_back = true
	check("兵不能后退", not can_back)


func _t_cannon_rules() -> void:
	print("[炮] 平移与隔子吃")
	# 红炮 (row5,col5)；同行有黑卒 (row5,col3) 作炮架、黑车 (row5,col1) 为目标
	var g = _setup({
		Vector2i(5, 5): 6,
		Vector2i(3, 5): -7,
		Vector2i(1, 5): -5,
	})
	var moves: Array = g.moves_from(5, 5)
	var has_capture := false
	for m in moves:
		if m.x == 1 and m.y == 5:
			has_capture = true
	# 左：空位 (5,4) + 隔架吃 (5,1) = 2；右：(5,6)(5,7)(5,8) = 3
	# 上：(4,5)(3,5)(2,5)(1,5)(0,5) 全空 = 5；下：(6,5)(7,5)(8,5)(9,5) = 4
	check("炮走法总数 14", moves.size() == 14)
	check("炮可隔子吃车", has_capture)
	# 无炮架时不能隔子吃
	var g2 = _setup({Vector2i(5, 5): 6, Vector2i(1, 5): -5})
	var can_capture_no_screen := false
	for m in g2.moves_from(5, 5):
		if m.x == 1 and m.y == 5:
			can_capture_no_screen = true
	check("无炮架不能越子吃", not can_capture_no_screen)


func _t_flying_general() -> void:
	print("[白脸将] 将帅照面规则")
	var g = _setup({
		Vector2i(4, 0): -1,   # 黑将 (row0,col4)
		Vector2i(4, 9): 1,   # 红帅 (row9,col4)
		Vector2i(4, 5): 5,   # 红车 (row5,col4) 挡在中间
	})
	g.turn = 1
	var moves: Array = g.legal_moves_from(5, 4)
	# 横移会导致照面 → 非法；仅剩沿列：上 (4,4)(3,4)(2,4)(1,4)，下 (6,4)(7,4)(8,4)
	check("横移被照面规则禁止，仅剩 7 步", moves.size() == 7)
	var all_vertical := true
	for m in moves:
		if m.fc != m.tc:
			all_vertical = false
	check("合法车走法全部保持同列", all_vertical)
	# 手动模拟横移 → 红方被判照面（将军）
	g.apply_move({"fr": 5, "fc": 4, "tr": 5, "tc": 2, "piece": 5, "captured": 0})
	check("移开遮挡后红方被照面（视为将军）", g.is_in_check(1))
	g.undo_move()
	check("悔棋后照面解除", not g.is_in_check(1))


func _t_king_capture_blocked() -> void:
	print("[禁吃王] 走法生成不允许消灭王")
	var g = _setup({Vector2i(4, 0): -1, Vector2i(3, 0): 5})  # 黑将被红车贴脸将军
	g.turn = 1
	var has_king_target := false
	for m in g.legal_moves(1):
		if m.tr == 0 and m.tc == 4:
			has_king_target = true
	check("红方没有“吃掉黑将”的走法", not has_king_target)
	check("黑方此时被将军", g.is_in_check(-1))


func _t_checkmate() -> void:
	print("[将杀] 双车错杀局")
	# 黑将 (0,4) 被 (8,4) 红车沿 col4 将军；(1,0) 控 row1、(0,8) 控 row0、(5,3) 控 col3
	var g = _setup({
		Vector2i(4, 0): -1,  # 黑将
		Vector2i(0, 1): 5,
		Vector2i(8, 0): 5,
		Vector2i(3, 5): 5,
		Vector2i(4, 8): 5,
		Vector2i(4, 9): 1,   # 红帅被 (8,4) 车挡住，不构成照面
	}, -1)
	check("黑方无合法走法", g.legal_moves(-1).is_empty())
	check("局面判负（将杀）", g.is_over())
	check("红方获胜", g.winner() == 1)
	check("黑方处于将军状态", g.is_in_check(-1))


func _t_stalemate() -> void:
	print("[困毙] 未被将军却无子可动")
	# 黑将 (0,4) 未被将军，但所有出路均被红车控制
	var g = _setup({
		Vector2i(4, 0): -1,
		Vector2i(0, 1): 5,   # 控 row1
		Vector2i(3, 5): 5,   # 控 col3
		Vector2i(5, 5): 5,   # 控 col5
		Vector2i(3, 9): 1,   # 红帅避开照面列
	}, -1)
	check("黑方未被将军", not g.is_in_check(-1))
	check("黑方无合法走法", g.legal_moves(-1).is_empty())
	check("困毙判负，红胜", g.is_over() and g.winner() == 1)


func _t_playout_undo() -> void:
	print("[随机对局] 随机走子 + 悔棋还原")
	var g = LogicScript.new()
	var initial := g.board_ascii()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261211
	var plies := 0
	var kings_ok := true
	for i in 150:
		if g.is_over():
			break
		var moves := g.legal_moves(g.turn)
		if moves.is_empty():
			break
		var m: Dictionary = moves[rng.randi_range(0, moves.size() - 1)]
		g.apply_move(m)
		plies += 1
		if g.find_king(1).x < 0 or g.find_king(-1).x < 0:
			kings_ok = false
			break
	check("随机对局正常进行（%d 步，双王始终在场）" % plies, plies > 0 and kings_ok)
	while not g.history.is_empty():
		g.undo_move()
	check("悔棋后回到初始局面", g.board_ascii() == initial)
	check("悔棋后轮到红方", g.turn == 1)
	check("悔棋后历史清空", g.history.is_empty())


func _t_repetition_draw() -> void:
	print("[重复局面] 三次重复判和")
	# 红车在 (5,0)<->(5,1) 往返，黑将在 (0,3)<->(0,4) 往返
	var g = _setup({
		Vector2i(5, 9): 1,   # 红帅 col5，避免照面
		Vector2i(4, 0): -1,  # 黑将
		Vector2i(0, 5): 5,   # 红车
	})
	g.turn = 1
	var drew := false
	for i in 12:
		if g.draw_by_repetition():
			drew = true
			break
		var moves := g.legal_moves(g.turn)
		if moves.is_empty():
			break
		var pick: Dictionary = moves[0]
		if g.turn == 1:
			for m in moves:
				if m.piece == 5 and m.tr == 5 and (m.tc == 0 or m.tc == 1):
					pick = m
					break
		else:
			for m in moves:
				if m.piece == -1 and m.tr == 0 and (m.tc == 3 or m.tc == 4):
					pick = m
					break
		g.apply_move(pick)
	check("往返循环触发三次重复判和", drew or g.draw_by_repetition())
	check("判和后对局结束", g.is_over())


func _t_ai() -> void:
	print("[AI] 吃子与合法性")
	# 黑马 (3,3) 可踩红车 (5,4)；红车正沿 col4 将军黑将 (0,4)
	var g = _setup({
		Vector2i(4, 0): -1,   # 黑将
		Vector2i(3, 3): -4,   # 黑马
		Vector2i(3, 9): 1,    # 红帅 col3（与黑将不同列，无照面）
		Vector2i(4, 5): 5,    # 红车 col4，将军中
	}, -1)
	var mv := AIScript.best_move(g, 2)
	check("AI 返回了走法", not mv.is_empty())
	check("AI 选择马踩车 (row5,col4)", mv.get("tr", -1) == 5 and mv.get("tc", -1) == 4)
	check("AI 吃到的正是红车", mv.get("captured", 0) == 5)
	# 开局 AI 应返回合法走法
	var g2 = LogicScript.new()
	var mv2 := AIScript.best_move(g2, 2)
	check("AI 开局有合法走法", not mv2.is_empty() and mv2.piece > 0)
	var legal := false
	for m in g2.legal_moves(1):
		if m.fr == mv2.fr and m.fc == mv2.fc and m.tr == mv2.tr and m.tc == mv2.tc:
			legal = true
	check("AI 开局走法在合法列表内", legal)