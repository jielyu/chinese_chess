extends RefCounted
## 棋谱记谱：把内部走法字典转成中文纵线记谱。
## 红方用汉字数字(一..九)，黑方用阿拉伯数字(1..9)；
## 走法形如「炮二平五」「马8进7」「车九进一」。

const GameScript := preload("res://scripts/game_logic.gd")
const CN := ["一", "二", "三", "四", "五", "六", "七", "八", "九"]


## 红方纵线号(列→1..9，红方视角右起)
static func file_red(c: int) -> String:
	return CN[8 - c]


## 黑方纵线号(列→1..9，黑方视角右起)
static func file_black(c: int) -> int:
	return c + 1


## 单着棋谱文本；all_moves 为该着时同方的全部合法着(用于同路子力区分)
static func move_text(m: Dictionary, all_moves: Array, side: int) -> String:
	var red: bool = side == 1
	var p: int = m.piece
	var nm: String = piece_name_str(p)
	var fc: int = m.fc
	var fr: int = m.fr
	var tc: int = m.tc
	var tr: int = m.tr

	# 同纵线有多个同类子且都可动 → 前/中/后 区分(按出发点行序)
	var origins := {}
	for mv in all_moves:
		if mv.piece == p and mv.fc == fc:
			origins[mv.fr] = true
	var prefix := ""
	if origins.size() > 1:
		var frs: Array = origins.keys()
		frs.sort()
		if not red:
			frs.reverse()
		var idx: int = frs.find(fr)
		if frs.size() == 2:
			prefix = "前" if idx == 0 else "後"
		elif idx == 0:
			prefix = "前"
		elif idx == frs.size() - 1:
			prefix = "後"
		else:
			prefix = "中"

	# 有前/中/後前缀时省略原纵线号
	var origin: String = ""
	if prefix == "":
		origin = file_red(fc) if red else str(file_black(fc))
	var action: String
	var tail: String
	if tr == fr:
		action = "平"
		tail = file_red(tc) if red else str(file_black(tc))
	else:
		var forward: bool = (tr < fr) if red else (tr > fr)
		action = "进" if forward else "退"
		if tc != fc:
			# 马/士/象：落在目标纵线
			tail = file_red(tc) if red else str(file_black(tc))
		else:
			# 车/炮/兵/帅：纵行数步
			var steps: int = absi(tr - fr)
			tail = CN[steps - 1] if red else str(steps)
	return prefix + nm + origin + action + tail


## 棋子中文名(带侧别字形)；0 返回空串
static func piece_name_str(p: int) -> String:
	if p == 0:
		return ""
	if p > 0:
		return GameScript.RED_NAMES[absi(p)]
	return GameScript.BLACK_NAMES[absi(p)]


## 导出字典(JSON 可序列化)：元信息 + 逐着细节(记谱文本与坐标并存)
static func game_dict(history_moves: Array, meta: Dictionary) -> Dictionary:
	var replay = GameScript.new()
	replay.reset()
	var moves: Array = []
	var no := 0
	for m in history_moves:
		var side: int = replay.turn
		var allm: Array = replay.legal_moves(side)
		var hit: Dictionary = {}
		for mv in allm:
			if mv.fr == m.fr and mv.fc == m.fc and mv.tr == m.tr and mv.tc == m.tc:
				hit = mv
				break
		var use: Dictionary = hit
		var notation := "(?)"
		if hit.is_empty():
			use = m
		else:
			notation = move_text(hit, allm, side)
		no += 1
		moves.append({
			"no": no,
			"side": "red" if side == 1 else "black",
			"notation": notation,
			"from": [use.fr, use.fc],
			"to": [use.tr, use.tc],
			"piece": piece_name_str(use.piece),
			"captured": piece_name_str(use.captured),
		})
		replay.apply_move(use)
	return {
		"format": "xiangqi-record",
		"version": 1,
		"date": str(meta.get("date", "")),
		"mode": str(meta.get("mode", "")),
		"difficulty": str(meta.get("diff", "")),
		"result": str(meta.get("result", "")),
		"move_count": moves.size(),
		"moves": moves,
	}